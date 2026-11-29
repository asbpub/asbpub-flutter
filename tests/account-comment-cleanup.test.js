'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const WORKER = path.join(__dirname, '..', 'asb-backend', 'src', 'index.js');
const MIGRATION = path.join(__dirname, '..', 'supabase', 'migrations', '44_account_cleanup_queue.sql');

const json = (body, status = 200) => new Response(JSON.stringify(body), {
    status,
    headers: { 'Content-Type': 'application/json' }
});

const loadWorker = () => {
    const src = fs.readFileSync(WORKER, 'utf8')
        .replace(/^import .*$/gm, '')
        .replace(/export class /g, 'class ')
        .replace('export default {', 'const worker = {');
    const factory = new Function(
        'DurableObject', 'renderAdminNotice', 'isTwinRename', 'isFirstNamingRename',
        src + '\nreturn { worker, CommentsDO };'
    );
    return factory(
        class { constructor(ctx, env) { this.ctx = ctx; this.env = env; } },
        () => ({}),
        () => false,
        () => false
    );
};

const makeKV = (seed = {}) => {
    const store = new Map(Object.entries(seed));
    return {
        async get(key) { return store.has(key) ? store.get(key) : null; },
        async put(key, value) { store.set(key, value); },
        async delete(key) { store.delete(key); },
        store
    };
};

test('the cron scrubs a deleted account from its comments and drops the index', async () => {
    const uid = '11111111-1111-4111-8111-111111111111';
    const articleUrl = '/main/flash-fiction/single/example-work';
    const env = {
        BOT_TOKEN: 'test-bot',
        CHAT_ID: 'test-chat',
        SUPABASE_URL: 'https://supa.test',
        SUPABASE_ANON_KEY: 'anon',
        SUPABASE_SERVICE_KEY: 'service',
        ASB_DATA: makeKV({
            [`myc:${uid}`]: JSON.stringify([{ u: articleUrl, i: '100', at: 1 }])
        })
    };
    const doCalls = [];
    env.COMMENTS_DO = {
        idFromName(name) { return name; },
        get() {
            return {
                async fetch(input, init = {}) {
                    doCalls.push({ url: String(input), body: JSON.parse(init.body) });
                    return json({ changed: 1 });
                }
            };
        }
    };
    const queueDeletes = [];
    const originalFetch = globalThis.fetch;
    globalThis.fetch = async (input, init = {}) => {
        const parsed = new URL(String(input));
        const method = String(init.method || 'GET').toUpperCase();
        if (parsed.hostname === 'api.telegram.org') return json({ ok: true });
        if (parsed.pathname === '/rest/v1/bot_admin_notices') return json([]);
        if (parsed.pathname === '/rest/v1/account_cleanup_queue') {
            if (method === 'GET') return json([{ user_id: uid }]);
            if (method === 'DELETE') {
                queueDeletes.push(String(input));
                return new Response(null, { status: 204 });
            }
        }
        return json([]);
    };
    const waits = [];
    const ctx = { waitUntil(p) { waits.push(Promise.resolve(p)); } };

    try {
        const { worker } = loadWorker();
        await worker.scheduled({ cron: '* * * * *' }, env, ctx);
        await Promise.all(waits);
    } finally {
        globalThis.fetch = originalFetch;
    }

    assert.equal(doCalls.length, 1);
    assert.equal(doCalls[0].body.op, 'scrubUser');
    assert.equal(doCalls[0].body.userId, uid);
    assert.equal(doCalls[0].body.url, articleUrl);
    assert.equal(env.ASB_DATA.store.has(`myc:${uid}`), false);
    assert.equal(queueDeletes.length, 1);
    assert.ok(queueDeletes[0].includes(`user_id=eq.${uid}`));
});

const runCleanup = async ({ rawIndex = null, kvReadFails = false, doStatus = 200 } = {}) => {
    const uid = '11111111-1111-4111-8111-111111111111';
    const articleUrl = '/main/flash-fiction/single/example-work';
    const kv = makeKV(rawIndex === null ? {} : { [`myc:${uid}`]: rawIndex });
    const indexDeletes = [];
    const deleteKey = kv.delete.bind(kv);
    kv.delete = async (key) => {
        indexDeletes.push(key);
        await deleteKey(key);
    };
    if (kvReadFails) kv.get = async () => { throw new Error('KV read failed'); };

    const env = {
        BOT_TOKEN: 'test-bot',
        CHAT_ID: 'test-chat',
        SUPABASE_URL: 'https://supa.test',
        SUPABASE_ANON_KEY: 'anon',
        SUPABASE_SERVICE_KEY: 'service',
        ASB_DATA: kv
    };
    const doCalls = [];
    env.COMMENTS_DO = {
        idFromName(name) { return name; },
        get() {
            return {
                async fetch(input, init = {}) {
                    doCalls.push({ url: String(input), body: JSON.parse(init.body) });
                    return json({ changed: 1 }, doStatus);
                }
            };
        }
    };
    const queueDeletes = [];
    const originalFetch = globalThis.fetch;
    globalThis.fetch = async (input, init = {}) => {
        const parsed = new URL(String(input));
        const method = String(init.method || 'GET').toUpperCase();
        if (parsed.hostname === 'api.telegram.org') return json({ ok: true });
        if (parsed.pathname === '/rest/v1/bot_admin_notices') return json([]);
        if (parsed.pathname === '/rest/v1/account_cleanup_queue') {
            if (method === 'GET') return json([{ user_id: uid }]);
            if (method === 'DELETE') {
                queueDeletes.push(String(input));
                return new Response(null, { status: 204 });
            }
        }
        return json([]);
    };
    const waits = [];
    const ctx = { waitUntil(p) { waits.push(Promise.resolve(p)); } };

    try {
        const { worker } = loadWorker();
        await worker.scheduled({ cron: '* * * * *' }, env, ctx);
        await Promise.all(waits);
    } finally {
        globalThis.fetch = originalFetch;
    }
    return { uid, kv, doCalls, indexDeletes, queueDeletes };
};

test('a KV read failure keeps the queue row and index for retry', async () => {
    const result = await runCleanup({ kvReadFails: true });
    assert.equal(result.doCalls.length, 0);
    assert.equal(result.indexDeletes.length, 0);
    assert.equal(result.queueDeletes.length, 0);
});

test('a malformed KV index keeps the queue row and index for retry', async () => {
    const result = await runCleanup({ rawIndex: '{not-json' });
    assert.equal(result.doCalls.length, 0);
    assert.equal(result.indexDeletes.length, 0);
    assert.equal(result.queueDeletes.length, 0);
});

test('an absent KV index completes cleanup and deletes the queue row', async () => {
    const result = await runCleanup();
    assert.equal(result.doCalls.length, 0);
    assert.deepEqual(result.indexDeletes, [`myc:${result.uid}`]);
    assert.equal(result.queueDeletes.length, 1);
    assert.equal(result.kv.store.has(`myc:${result.uid}`), false);
});

test('a non-ok scrub response keeps the queue row and index for retry', async () => {
    const result = await runCleanup({ rawIndex: JSON.stringify([{ u: '/a', i: '100', at: 1 }]), doStatus: 503 });
    assert.equal(result.doCalls.length, 1);
    assert.equal(result.indexDeletes.length, 0);
    assert.equal(result.queueDeletes.length, 0);
    assert.equal(result.kv.store.has(`myc:${result.uid}`), true);
});

test('scrubbing a user clears user_id but keeps the comment and its author name', async () => {
    const uid = '11111111-1111-4111-8111-111111111111';
    const stored = new Map([['comments', [
        { id: '100', url: '/a', name: 'Reader One', content: 'first', user_id: uid, status: 'approved' },
        { id: '200', url: '/a', name: 'Other Reader', content: 'second', user_id: 'other-user', status: 'approved' }
    ]]]);
    const ctx = {
        storage: {
            async get(key) { return stored.get(key); },
            async put(key, value) { stored.set(key, value); }
        }
    };
    const { CommentsDO } = loadWorker();
    const instance = new CommentsDO(ctx, { ASB_DATA: makeKV() });

    const response = await instance.fetch(new Request('https://do/', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ url: '/a', op: 'scrubUser', userId: uid })
    }));
    const data = await response.json();

    assert.equal(data.changed, 1);
    const saved = stored.get('comments');
    assert.equal(saved[0].user_id, null);
    assert.equal(saved[0].name, 'Reader One');
    assert.equal(saved[0].content, 'first');
    assert.equal(saved[1].user_id, 'other-user');
});

test('account deletion enqueues the cleanup in the database, not in the browser', () => {
    assert.equal(fs.existsSync(MIGRATION), true, 'migration 44_account_cleanup_queue.sql should exist');
    const sql = fs.readFileSync(MIGRATION, 'utf8');
    assert.match(sql, /create table if not exists public\.account_cleanup_queue/i);
    assert.match(sql, /after delete on auth\.users/i);
    assert.match(sql, /security definer/i);
});
