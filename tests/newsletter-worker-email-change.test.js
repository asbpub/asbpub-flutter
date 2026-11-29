'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');

const { loadWorker } = require('./push-worker-harness.js');

const PREPARE = '/api/newsletter/prepare-email-change';
const FINISH = '/api/newsletter/finish-email-change';

const OLD = 'old@example.test';
const NEW = 'new@example.test';
const OLD_TOKEN = '11111111-1111-4111-8111-111111111111';
const TAKEN_TOKEN = '22222222-2222-4222-8222-222222222222';
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

const READER_A = { id: 'user-a', email: OLD };
const READER_A_MOVED = { id: 'user-a', email: NEW };
const READER_B = { id: 'user-b', email: 'bee@example.test' };

const json = (body, status = 200) => new Response(JSON.stringify(body), {
    status,
    headers: { 'Content-Type': 'application/json' }
});

const record = (email, token) => JSON.stringify({ email, at: 1700000000000, token });

const seedList = (entries) => {
    const seed = {};
    for (const [email, token] of entries) {
        seed[`news:${email}`] = record(email, token);
        seed[`newstoken:${token}`] = email;
    }
    return seed;
};

/* KV hands back nothing once a written TTL has run out, and the clock here
   belongs to the test so an hour can pass between two requests. */
const makeKV = (clock, seed = {}) => {
    const store = new Map(Object.entries(seed).map(([key, value]) => [key, { value, expires: null }]));
    const puts = [];
    const live = (key) => {
        const row = store.get(key);
        if (!row) return null;
        if (row.expires !== null && clock() >= row.expires) {
            store.delete(key);
            return null;
        }
        return row.value;
    };
    return {
        puts,
        async get(key) { return live(key); },
        async put(key, value, options) {
            const ttl = options && options.expirationTtl;
            puts.push({ key, value, ttl });
            store.set(key, { value, expires: ttl ? clock() + ttl * 1000 : null });
        },
        async delete(key) { store.delete(key); },
        read(key) { return live(key); },
        list() {
            const out = {};
            for (const key of [...store.keys()].sort()) {
                if (/^(rl:|rlc:|ban:)/.test(key)) continue;
                const value = live(key);
                if (value !== null) out[key] = value;
            }
            return out;
        }
    };
};

const makeHarness = (options = {}) => {
    let millis = 1700000000000;
    const kv = makeKV(() => millis, options.seed || {});
    const users = options.users || { 'token-a': READER_A, 'token-a-new': READER_A_MOVED };
    const env = {
        BOT_TOKEN: 'test-bot',
        CHAT_ID: 'test-chat',
        NOTICE_CHAT_ID: 'notice-chat',
        SUPABASE_URL: 'https://supa.test',
        SUPABASE_ANON_KEY: 'anon',
        SUPABASE_SERVICE_KEY: 'service',
        ASB_DATA: kv
    };
    const worker = loadWorker().worker;
    const ctx = { waits: [], waitUntil(promise) { this.waits.push(promise); } };
    const authLookups = [];
    const telegram = [];
    const logs = [];
    const errors = [];

    const fetchImpl = async (input, init = {}) => {
        const raw = String(input);
        const parsed = new URL(raw);
        if (parsed.hostname === 'api.telegram.org') {
            telegram.push(JSON.parse(String(init.body)));
            return json({ ok: true });
        }
        if (parsed.pathname === '/auth/v1/user') {
            const header = (init.headers && (init.headers.Authorization || init.headers.authorization)) || '';
            const token = header.replace(/^Bearer\s+/i, '');
            authLookups.push(token);
            const user = users[token];
            return user ? json(user) : json({ message: 'invalid token' }, 401);
        }
        return json([]);
    };

    const call = async (route, opts = {}) => {
        const headers = { 'Content-Type': 'application/json', 'cf-connecting-ip': opts.ip || '203.0.113.7' };
        if (opts.token !== null) headers['Authorization'] = `Bearer ${opts.token === undefined ? 'token-a' : opts.token}`;
        const request = new Request('https://www.asbpub.ir' + route, {
            method: 'POST',
            headers,
            body: JSON.stringify(opts.body === undefined ? {} : opts.body)
        });
        const response = await worker.fetch(request, env, ctx);
        await Promise.allSettled(ctx.waits);
        return { status: response.status, data: await response.clone().json().catch(() => null) };
    };

    return {
        kv, env, call, authLookups, telegram, logs, errors,
        fetch: fetchImpl,
        advance: (seconds) => { millis += seconds * 1000; }
    };
};

const withWorker = async (options, run) => {
    const h = makeHarness(options);
    const originalFetch = globalThis.fetch;
    const originalLog = console.log;
    const originalError = console.error;
    globalThis.fetch = (...args) => h.fetch(...args);
    console.log = (...args) => { h.logs.push(args.map(String).join(' ')); };
    console.error = (...args) => { h.errors.push(args.map(String).join(' ')); };
    try {
        return await run(h);
    } finally {
        globalThis.fetch = originalFetch;
        console.log = originalLog;
        console.error = originalError;
    }
};

const movedRecord = (h, email) => {
    const raw = h.kv.read(`news:${email}`);
    return raw ? JSON.parse(raw) : null;
};

test('prepare records the subscriber\'s address under their own user id', async () => {
    await withWorker({ seed: seedList([[OLD, OLD_TOKEN]]) }, async (h) => {
        const answer = await h.call(PREPARE);

        assert.equal(answer.status, 200);
        assert.deepEqual(answer.data, { ok: true });
        assert.equal(h.kv.read('nlmove:user-a'), '{"email":"old@example.test"}');
        assert.equal(h.kv.read(`news:${OLD}`), record(OLD, OLD_TOKEN));
    });
});

test('prepare writes nothing for an address that is not on the list', async () => {
    await withWorker({}, async (h) => {
        const answer = await h.call(PREPARE);

        assert.equal(answer.status, 200);
        assert.deepEqual(answer.data, { ok: true });
        assert.deepEqual(h.kv.list(), {});
        assert.equal(h.kv.puts.some((put) => put.key.startsWith('nlmove:')), false);
    });
});

test('prepare takes the address from the token and ignores the body', async () => {
    await withWorker({ seed: seedList([[OLD, OLD_TOKEN]]) }, async (h) => {
        const answer = await h.call(PREPARE, { body: { email: 'victim@example.test', id: 'user-b' } });

        assert.equal(answer.status, 200);
        assert.equal(h.kv.read('nlmove:user-a'), '{"email":"old@example.test"}');
        assert.equal(h.kv.read('nlmove:user-b'), null);
        assert.equal(h.kv.read('news:victim@example.test'), null);
    });
});

test('prepare finds the list key when Supabase reports the address in mixed case', async () => {
    await withWorker({
        seed: seedList([[OLD, OLD_TOKEN]]),
        users: { 'token-a': { id: 'user-a', email: 'Old@Example.Test' } }
    }, async (h) => {
        await h.call(PREPARE);

        assert.equal(h.kv.read('nlmove:user-a'), '{"email":"old@example.test"}');
    });
});

test('finish moves the subscription to the new address with a fresh unsubscribe token', async () => {
    await withWorker({ seed: seedList([[OLD, OLD_TOKEN]]) }, async (h) => {
        await h.call(PREPARE);
        const answer = await h.call(FINISH, { token: 'token-a-new' });

        assert.equal(answer.status, 200);
        assert.deepEqual(answer.data, { ok: true });

        const moved = movedRecord(h, NEW);
        assert.ok(moved, 'the new address is on the list');
        assert.equal(moved.email, NEW);
        assert.match(moved.token, UUID);
        assert.notEqual(moved.token, OLD_TOKEN);
        assert.equal(h.kv.read(`newstoken:${moved.token}`), NEW);

        assert.equal(h.kv.read(`news:${OLD}`), null);
        assert.equal(h.kv.read(`newstoken:${OLD_TOKEN}`), null);
        assert.equal(h.kv.read('nlmove:user-a'), null);
    });
});

test('finish without prepare leaves the list alone', async () => {
    await withWorker({ seed: seedList([[OLD, OLD_TOKEN]]) }, async (h) => {
        const answer = await h.call(FINISH, { token: 'token-a-new', body: { email: OLD } });

        assert.equal(answer.status, 200);
        assert.deepEqual(h.kv.list(), seedList([[OLD, OLD_TOKEN]]));
    });
});

test('one reader cannot move another reader\'s subscription', async () => {
    await withWorker({
        seed: seedList([[OLD, OLD_TOKEN]]),
        users: { 'token-a': READER_A, 'token-b': READER_B }
    }, async (h) => {
        await h.call(PREPARE);
        const answer = await h.call(FINISH, { token: 'token-b' });

        assert.equal(answer.status, 200);
        assert.equal(h.kv.read(`news:${OLD}`), record(OLD, OLD_TOKEN));
        assert.equal(h.kv.read(`newstoken:${OLD_TOKEN}`), OLD);
        assert.equal(h.kv.read('news:bee@example.test'), null);
        assert.equal(h.kv.read('nlmove:user-a'), '{"email":"old@example.test"}');
        assert.equal(h.kv.read('nlmove:user-b'), null);
    });
});

test('a note left for more than an hour no longer moves anything', async () => {
    await withWorker({ seed: seedList([[OLD, OLD_TOKEN]]) }, async (h) => {
        await h.call(PREPARE);
        h.advance(3601);
        const answer = await h.call(FINISH, { token: 'token-a-new' });

        assert.equal(answer.status, 200);
        assert.deepEqual(h.kv.list(), seedList([[OLD, OLD_TOKEN]]));
    });
});

test('a note still moves the subscription after five minutes of waiting for the code', async () => {
    await withWorker({ seed: seedList([[OLD, OLD_TOKEN]]) }, async (h) => {
        await h.call(PREPARE);
        h.advance(300);
        await h.call(FINISH, { token: 'token-a-new' });

        assert.ok(movedRecord(h, NEW), 'the new address is on the list');
        assert.equal(h.kv.read(`news:${OLD}`), null);
    });
});

test('finish keeps the subscription the new address already has', async () => {
    await withWorker({ seed: seedList([[OLD, OLD_TOKEN], [NEW, TAKEN_TOKEN]]) }, async (h) => {
        await h.call(PREPARE);
        const answer = await h.call(FINISH, { token: 'token-a-new' });

        assert.equal(answer.status, 200);
        assert.deepEqual(movedRecord(h, NEW), { email: NEW, at: 1700000000000, token: TAKEN_TOKEN });
        assert.equal(h.kv.read(`newstoken:${TAKEN_TOKEN}`), NEW);
        assert.equal(h.kv.read(`news:${OLD}`), null);
        assert.equal(h.kv.read(`newstoken:${OLD_TOKEN}`), null);
        assert.equal(h.kv.read('nlmove:user-a'), null);
    });
});

test('finish does not resurrect a subscription cancelled while the code was in the air', async () => {
    await withWorker({ seed: seedList([[OLD, OLD_TOKEN]]) }, async (h) => {
        await h.call(PREPARE);
        await h.kv.delete(`news:${OLD}`);
        await h.kv.delete(`newstoken:${OLD_TOKEN}`);
        const answer = await h.call(FINISH, { token: 'token-a-new' });

        assert.equal(answer.status, 200);
        assert.deepEqual(h.kv.list(), {});
    });
});

test('a second finish changes nothing', async () => {
    await withWorker({ seed: seedList([[OLD, OLD_TOKEN]]) }, async (h) => {
        await h.call(PREPARE);
        await h.call(FINISH, { token: 'token-a-new' });
        const afterFirst = h.kv.list();

        const answer = await h.call(FINISH, { token: 'token-a-new', ip: '203.0.113.8' });

        assert.equal(answer.status, 200);
        assert.deepEqual(h.kv.list(), afterFirst);
    });
});

test('finish changes nothing when the token still carries the old address', async () => {
    await withWorker({ seed: seedList([[OLD, OLD_TOKEN]]) }, async (h) => {
        await h.call(PREPARE);
        const answer = await h.call(FINISH, { token: 'token-a' });

        assert.equal(answer.status, 200);
        assert.deepEqual(h.kv.list(), seedList([[OLD, OLD_TOKEN]]));
    });
});

test('prepare refuses a caller Supabase does not recognise', async () => {
    await withWorker({ seed: seedList([[OLD, OLD_TOKEN]]) }, async (h) => {
        const strangers = [null, 'token-stranger'];
        for (let i = 0; i < strangers.length; i += 1) {
            const answer = await h.call(PREPARE, { token: strangers[i], ip: `203.0.113.${20 + i}` });
            assert.equal(answer.status, 401);
        }
        assert.deepEqual(h.kv.list(), seedList([[OLD, OLD_TOKEN]]));
    });
});

test('finish refuses a caller Supabase does not recognise', async () => {
    await withWorker({ seed: seedList([[OLD, OLD_TOKEN]]) }, async (h) => {
        await h.call(PREPARE);
        const strangers = [null, 'token-stranger'];
        for (let i = 0; i < strangers.length; i += 1) {
            const answer = await h.call(FINISH, { token: strangers[i], ip: `203.0.113.${20 + i}` });
            assert.equal(answer.status, 401);
        }
        assert.equal(h.kv.read(`news:${OLD}`), record(OLD, OLD_TOKEN));
        assert.equal(h.kv.read(`news:${NEW}`), null);
        assert.equal(h.kv.read('nlmove:user-a'), '{"email":"old@example.test"}');
    });
});

test('a second prepare from the same address inside the brake is refused', async () => {
    await withWorker({ seed: seedList([[OLD, OLD_TOKEN]]) }, async (h) => {
        const first = await h.call(PREPARE);
        const second = await h.call(PREPARE);

        assert.equal(first.status, 200);
        assert.equal(second.status, 429);
        assert.deepEqual(second.data, { error: 'Rate limit exceeded.' });
    });
});

test('a second finish from the same address inside the brake is refused', async () => {
    await withWorker({ seed: seedList([[OLD, OLD_TOKEN]]) }, async (h) => {
        await h.call(PREPARE);
        const first = await h.call(FINISH, { token: 'token-a-new' });
        const second = await h.call(FINISH, { token: 'token-a-new' });

        assert.equal(first.status, 200);
        assert.equal(second.status, 429);
    });
});

test('the prepare brake does not swallow the finish that follows it', async () => {
    await withWorker({ seed: seedList([[OLD, OLD_TOKEN]]) }, async (h) => {
        const prepared = await h.call(PREPARE);
        const finished = await h.call(FINISH, { token: 'token-a-new' });

        assert.equal(prepared.status, 200);
        assert.equal(finished.status, 200);
        assert.ok(movedRecord(h, NEW), 'the new address is on the list');
    });
});

test('the public newsletter brake does not swallow prepare', async () => {
    await withWorker({ seed: seedList([[OLD, OLD_TOKEN]]) }, async (h) => {
        const subscribed = await h.call('/api/newsletter', { body: { email: 'reader@example.test' } });
        const prepared = await h.call(PREPARE);

        assert.equal(subscribed.status, 200);
        assert.equal(prepared.status, 200);
        assert.equal(h.kv.read('nlmove:user-a'), '{"email":"old@example.test"}');
    });
});