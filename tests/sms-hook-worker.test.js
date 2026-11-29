'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const fs = require('node:fs');
const path = require('node:path');
const { registerHooks } = require('node:module');
const { pathToFileURL } = require('node:url');

const ROOT = path.join(__dirname, '..');
const WORKER_DIR = path.join(ROOT, 'asb-sms-hook');
const CONFIG = path.join(WORKER_DIR, 'wrangler.toml');
const ENTRY = path.join(WORKER_DIR, 'index.mjs');
const README = path.join(WORKER_DIR, 'README.md');
const STAGING_CONFIG = path.join(ROOT, 'tools', 'sms-hook-staging', 'wrangler.toml');
const STAGING_README = path.join(ROOT, 'tools', 'sms-hook-staging', 'README.md');
const CORE = path.join(ROOT, 'asb-backend', 'src', 'sms-hook-core.mjs');

const HOOK_URL = 'https://asb-sms-hook.asbpub.workers.dev';
const HOOK_PATH = '/api/hooks/send-sms';
const STATS_PATH = '/api/hooks/send-sms/stats';
const SMS_IR_URL = 'https://api.sms.ir/v1/send/verify';

// The real hook secret and API key never appear here; every value below is a
// placeholder built for this process only.
const SECRET = 'v1,whsec_' + Buffer.from('worker-entry-test-secret').toString('base64');
const STATS_SECRET = 'stats-secret-for-tests';
const API_KEY = 'sandbox-api-key-never-log';
const HASH_SECRET = 'phone-hash-secret-never-log';
const TEMPLATE_ID = '123456';
const PHONE = '+989121234567';
const OTP = '87654321';

// The Durable Object class in sms-hook.js extends cloudflare:workers. The entry
// is loaded for real, so only the runtime base class is replaced; the object is
// still exercised through the env binding, never constructed here.
registerHooks({
    resolve(specifier, context, nextResolve) {
        if (specifier === 'cloudflare:workers') {
            return {
                url: 'data:text/javascript,export class DurableObject { constructor(ctx, env) { this.ctx = ctx; this.env = env; } }',
                shortCircuit: true
            };
        }
        return nextResolve(specifier, context);
    }
});

const read = (file) => {
    assert.ok(fs.existsSync(file), 'missing ' + file);
    return fs.readFileSync(file, 'utf8');
};

const clone = (value) => JSON.parse(JSON.stringify(value));

class MemoryStorage {
    constructor() {
        this.map = new Map();
    }

    async get(key) {
        return this.map.has(key) ? clone(this.map.get(key)) : null;
    }

    async put(key, value) {
        this.map.set(key, clone(value));
    }

    async delete(key) {
        this.map.delete(key);
    }

    async list({ prefix = '' } = {}) {
        const out = new Map();
        for (const [key, value] of this.map.entries()) {
            if (key.startsWith(prefix)) out.set(key, clone(value));
        }
        return out;
    }
}

const sign = (raw, id, timestamp) => {
    const bare = SECRET.startsWith('v1,') ? SECRET.slice(3) : SECRET;
    const key = Buffer.from(bare.slice('whsec_'.length), 'base64');
    return 'v1,' + crypto.createHmac('sha256', key).update(`${id}.${timestamp}.${raw}`).digest('base64');
};

const makeEnv = (overrides = {}) => {
    const env = {
        SMS_HOOK_ENABLED: 'true',
        SMS_HOOK_SECRET: SECRET,
        SMS_IR_API_KEY: API_KEY,
        SMS_PHONE_HASH_SECRET: HASH_SECRET,
        SMS_IR_TEMPLATE_ID: TEMPLATE_ID,
        SMS_HOOK_STATS_SECRET: STATS_SECRET,
        ...overrides
    };
    if (env.SMS_HOOK_ENABLED === undefined) delete env.SMS_HOOK_ENABLED;
    return env;
};

const hookRequest = ({
    pathName = HOOK_PATH,
    method = 'POST',
    body = { user: { id: 'user-1', phone: PHONE }, sms: { otp: OTP } },
    id = 'msg_worker_1',
    headers = {}
} = {}) => {
    const raw = typeof body === 'string' ? body : JSON.stringify(body);
    const timestamp = Math.floor(Date.now() / 1000);
    return new Request(HOOK_URL + pathName, {
        method,
        headers: {
            'Content-Type': 'application/json',
            'webhook-id': id,
            'webhook-timestamp': String(timestamp),
            'webhook-signature': sign(raw, id, timestamp),
            ...headers
        },
        body: method === 'POST' ? raw : undefined
    });
};

const statsRequest = ({ secret = STATS_SECRET, method = 'GET', pathName = STATS_PATH } = {}) =>
    new Request(HOOK_URL + pathName, {
        method,
        headers: secret === null ? {} : { 'x-asb-sms-stats-secret': secret }
    });

const loadWorker = async () => {
    const [{ SmsHookStore }, entry] = await Promise.all([
        import(pathToFileURL(CORE).href),
        import(pathToFileURL(ENTRY).href)
    ]);

    const store = new SmsHookStore(new MemoryStorage());
    const state = { doCalls: [], sendCalls: [] };

    // Mirrors SmsHookDO.fetch: the entry has no way to reach the store except
    // through the env binding, which is what this stub stands in for.
    const doStub = {
        idFromName: () => 'sms-hook-worker-test',
        get: () => ({
            fetch: async (url, init) => {
                const pathname = new URL(url).pathname;
                state.doCalls.push(pathname);
                const body = JSON.parse(init.body);
                let result;
                if (pathname === '/reserve') result = await store.reserve(body);
                else if (pathname === '/record-blocked') result = await store.recordBlocked(body);
                else if (pathname === '/mark-outcome') result = await store.markOutcome(body);
                else if (pathname === '/stats') result = await store.stats(body.nowMs);
                else throw new Error('unexpected DO path ' + pathname);
                return new Response(JSON.stringify(result), {
                    status: 200,
                    headers: { 'Content-Type': 'application/json; charset=utf-8' }
                });
            }
        })
    };

    const REAL_FETCH = globalThis.fetch;
    const call = async (env, request) => {
        // Installed per call and restored in the finally block, so no request
        // can ever leave this process.
        globalThis.fetch = async (url, init = {}) => {
            state.sendCalls.push({ url: String(url), init });
            return new Response(JSON.stringify({ status: 1 }), {
                status: 200,
                headers: { 'Content-Type': 'application/json' }
            });
        };
        try {
            const doStart = state.doCalls.length;
            const sendStart = state.sendCalls.length;
            const response = await entry.default.fetch(request, env);
            const body = await response.text();
            // Counts are per call, so an earlier request in the same test can
            // never hide a send that should not have happened.
            return {
                response,
                body,
                state,
                doCalls: state.doCalls.slice(doStart),
                sends: state.sendCalls.length - sendStart,
                sendsDetail: state.sendCalls.slice(sendStart)
            };
        } finally {
            globalThis.fetch = REAL_FETCH;
        }
    };

    return { call, makeEnv: (overrides = {}) => ({ ...makeEnv(overrides), SMS_HOOK_DO: doStub }), state };
};

test('the hook is its own Worker with one binding and its own v1 migration', () => {
    const config = read(CONFIG);

    assert.match(config, /^name = "asb-sms-hook"$/m);
    assert.match(config, /^main = "index\.mjs"$/m);
    assert.match(config, /^workers_dev = true$/m);
    assert.match(config, /^\[observability\.logs\]$/m);
    assert.match(config, /^enabled = true$/m);

    assert.match(config, /^name = "SMS_HOOK_DO"$/m);
    assert.match(config, /^class_name = "SmsHookDO"$/m);
    assert.match(config, /^tag = "v1"$/m);
    assert.match(config, /^new_sqlite_classes = \["SmsHookDO"\]$/m);

    // The hook owns its migration history. It is not appended to the forms log.
    assert.equal((config.match(/\[\[durable_objects\.bindings\]\]/g) || []).length, 1);
    assert.equal((config.match(/\[\[migrations\]\]/g) || []).length, 1);

    // Same runtime knobs as the staging Worker, read from that file, not guessed.
    const line = /^\s*compatibility_date\s*=.*$/m;
    assert.match(config, line);
    assert.equal(line.exec(config)[0].trim(), line.exec(read(STAGING_CONFIG))[0].trim());
});

test('the production config holds no KV, no cron trigger and no vars section', () => {
    const config = read(CONFIG);

    for (const forbidden of ['[vars]', 'kv_namespaces', '[[kv_namespaces]]', '[triggers]', 'crons']) {
        assert.ok(!config.includes(forbidden), 'production config must not contain ' + forbidden);
    }
});

test('the Worker folder carries no forms bindings, no test switches, no secret shapes', () => {
    const files = fs.readdirSync(WORKER_DIR).filter((name) => !name.startsWith('.')).sort();
    assert.deepEqual(files, ['README.md', 'index.mjs', 'wrangler.toml']);

    const forbidden = [
        'SUPABASE_URL',
        'SUPABASE_ANON_KEY',
        'SUPABASE_SERVICE_KEY',
        'ASB_DATA',
        'ARTICLE_STATS_DO',
        'SITE_STATS_DO',
        'COMMENTS_DO',
        'PUSH_BROADCAST_DO',
        'name = "forms"',
        'wwngxntkhaaplbtxhnuf',
        'sb_publishable_',
        'FORCE_503',
        'FAKE_SMS'
    ];

    for (const name of files) {
        const text = read(path.join(WORKER_DIR, name));
        for (const needle of forbidden) {
            assert.ok(!text.includes(needle), name + ' must not contain ' + needle);
        }
        // Anything that looks like a live credential or a real subscriber number.
        assert.ok(!/whsec_/.test(text), name + ' must not contain a webhook secret');
        assert.ok(!/eyJ[A-Za-z0-9_-]{8,}\./.test(text), name + ' must not contain a JWT');
        assert.ok(!/x-api-key\s*:\s*[A-Za-z0-9-]{8,}/i.test(text), name + ' must not contain an API key');
        assert.ok(!/\+989\d{9}/.test(text), name + ' must not contain a phone number');
    }
});

test('a flag that is not exactly "true" answers 404 on both hook paths', async () => {
    const { call, makeEnv: build } = await loadWorker();

    for (const flag of [undefined, '', 'false', 'TRUE', 'True', '1', 'yes', 'true ', 'true\n']) {
        const env = build({ SMS_HOOK_ENABLED: flag });
        const posted = await call(env, hookRequest());
        const stats = await call(env, statsRequest());

        assert.equal(posted.response.status, 404, 'POST with flag ' + JSON.stringify(flag));
        assert.equal(stats.response.status, 404, 'GET stats with flag ' + JSON.stringify(flag));
        assert.equal(posted.body, '');
        assert.equal(posted.sends, 0, 'no send may be attempted with the flag off');
        assert.equal(posted.doCalls.length, 0, 'no reservation may be made with the flag off');
    }
});

test('with the flag on, only the two exact hook paths are routed', async () => {
    const { call, makeEnv: build } = await loadWorker();

    const posted = await call(build(), hookRequest());
    assert.equal(posted.response.status, 200);
    assert.equal(posted.body, '{}');
    assert.deepEqual(posted.doCalls, ['/reserve', '/mark-outcome']);
    assert.equal(posted.sends, 1);

    const stats = await call(build(), statsRequest());
    assert.equal(stats.response.status, 200);
    assert.deepEqual(JSON.parse(stats.body).last_hour.sent, 1, 'the send is counted');

    const nearMisses = [
        { pathName: HOOK_PATH + '/', method: 'POST' },
        { pathName: '/API/hooks/send-sms', method: 'POST' },
        { pathName: '/api/hooks//send-sms', method: 'POST' },
        { pathName: '/api/hooks/send-smsx', method: 'POST' },
        { pathName: '/api/hooks/new-user', method: 'POST' },
        { pathName: '/api/hooks/send-sms/stats/extra', method: 'GET' },
        { pathName: '/', method: 'GET' },
        { pathName: '/api/payment/init', method: 'POST' }
    ];

    for (const near of nearMisses) {
        const result = await call(build(), hookRequest({ ...near, id: 'msg_' + near.pathName }));
        assert.equal(result.response.status, 404, near.method + ' ' + near.pathName);
        assert.equal(result.body, '');
        assert.equal(result.sends, 0, 'no send for ' + near.pathName);
    }
});

test('the router still refuses the wrong method on the two live paths', async () => {
    const { call, makeEnv: build } = await loadWorker();
    const env = build();

    const wrong = [
        await call(env, hookRequest({ method: 'GET' })),
        await call(env, statsRequest({ method: 'POST' })),
        await call(env, statsRequest({ secret: 'wrong-secret' }))
    ];

    for (const result of wrong) {
        assert.equal(result.response.status, 404);
        assert.equal(result.body, '');
        assert.equal(result.sends, 0);
    }
});

test('a 404 from this Worker leaks no CORS headers and no hint', async () => {
    const { call, makeEnv: build } = await loadWorker();
    const cases = [
        await call(build({ SMS_HOOK_ENABLED: 'false' }), hookRequest()),
        await call(build(), hookRequest({ pathName: '/api/hooks/send-smsx' })),
        await call(build(), statsRequest({ secret: null, pathName: '/api/hooks/send-sms/stats' }))
    ];

    for (const result of cases) {
        assert.equal(result.response.status, 404);
        assert.equal(result.body, '');

        const names = [...result.response.headers.keys()].map((name) => name.toLowerCase());
        assert.deepEqual(names.filter((name) => name.startsWith('access-control')), [], 'CORS: ' + names);
        assert.deepEqual(names.filter((name) => name.includes('asb')), [], 'hint: ' + names);
        assert.ok(!names.includes('content-type'), 'a 404 must not describe a body');
    }
});

test('the staging test switches cannot steer the production entry', async () => {
    const { call, makeEnv: build } = await loadWorker();

    // One number per fake value: the per-number minute cap is real here, and a
    // second send to the same number would be refused for the wrong reason.
    const FAKES = {
        ok: { fake: 'ok', phone: '+989000000001' },
        fail: { fake: 'fail', phone: '+989000000002' },
        slow: { fake: 'slow', phone: '+989000000003' }
    };

    for (const { fake, phone } of Object.values(FAKES)) {
        const env = build({ SMS_HOOK_FAKE_SMS: fake, SMS_HOOK_FORCE_503: 'true' });
        const result = await call(env, hookRequest({
            id: 'msg_fake_' + fake,
            body: { user: { id: 'user-1', phone }, sms: { otp: OTP } }
        }));

        // SMS_HOOK_FORCE_503 is read nowhere in this Worker: no early 503.
        assert.equal(result.response.status, 200, 'FAKE_SMS=' + fake);

        // SMS_HOOK_FAKE_SMS is read nowhere: the real client still calls sms.ir.
        assert.equal(result.sends, 1, 'FAKE_SMS=' + fake + ' must not replace the client');
        assert.equal(result.sendsDetail[0].url, SMS_IR_URL);
        assert.equal(result.sendsDetail[0].init.headers['x-api-key'], API_KEY);
        assert.deepEqual(JSON.parse(result.sendsDetail[0].init.body).parameters, [{ name: 'CODE', value: OTP }]);
        assert.ok(result.doCalls.includes('/reserve'), 'FAKE_SMS=' + fake + ' must still reserve');
    }
});

test('the entry mounts the shared router and never imports the forms Worker', () => {
    const entry = read(ENTRY);

    assert.match(entry, /from ['"]\.\.\/asb-backend\/src\/sms-hook\.js['"]/);
    assert.match(entry, /export \{ SmsHookDO \}/);
    assert.match(entry, /routeSmsHook\(\s*request,\s*env\s*\)/, 'no deps argument');
    assert.ok(!entry.includes('src/index.js'), 'must not import the forms entry');
    assert.ok(!entry.includes('SUPABASE'), 'must not reach for the database');
    assert.ok(!entry.includes('BOT_TOKEN') && !entry.includes('CHAT_ID'), 'must not touch the bot');
});

test('the README lists the secrets, the kill switch and the DO warning', () => {
    const readme = read(README);

    for (const needed of [
        'SMS_HOOK_ENABLED',
        'SMS_HOOK_SECRET',
        'SMS_HOOK_STATS_SECRET',
        'SMS_IR_API_KEY',
        'SMS_IR_TEMPLATE_ID',
        'SMS_PHONE_HASH_SECRET',
        'SMS_IR_TEMPLATE_PARAM',
        'SMS_CAP_PHONE_MINUTE',
        'SMS_CAP_TOTAL_DAY',
        'asb-sms-hook.asbpub.workers.dev/api/hooks/send-sms'
    ]) {
        assert.ok(readme.includes(needed), 'README is missing ' + needed);
    }

    assert.match(readme, /never delete[^\n]*SmsHookDO/i);
    assert.match(readme, /npx\.cmd wrangler secret put SMS_HOOK_SECRET/);
    assert.ok(readme.includes('SMS_HOOK_ENABLED=false') || readme.includes('SMS_HOOK_ENABLED "false"'));
});

test('the README deploys before it sets secrets and writes no build output in the folder', () => {
    const readme = read(README);

    const deployAt = readme.indexOf('## Deploy');
    const secretsAt = readme.indexOf('## Secrets');
    assert.ok(deployAt >= 0 && secretsAt >= 0, 'both headings must exist');
    assert.ok(deployAt < secretsAt, 'the deploy section must come before the secrets section');

    // A dry-run inside this folder would add a fourth entry and dirty git.
    const outdirs = [...readme.matchAll(/--outdir\s+([^\s#]+)/g)].map((match) => match[1]);
    assert.ok(outdirs.length > 0, 'the README should show a dry-run');
    for (const outdir of outdirs) {
        assert.match(outdir, /%TEMP%|[A-Z]:[\\\/].*Temp/i, 'dry-run output must stay outside the repo: ' + outdir);
    }

    // PowerShell blocks npx.ps1 here, so only the .cmd shim is runnable.
    assert.ok(!/^npx wrangler/m.test(readme), 'every command must use npx.cmd');
    assert.match(readme, /^npx\.cmd wrangler deploy/m);
});

test('the documented list says only what Cloudflare says, and staging points at the new Worker', () => {
    const readme = read(README);

    const marker = 'What the platform documents';
    assert.ok(readme.includes(marker), 'the docs list must exist');

    // The bullet block that follows the marker, and nothing else from the section.
    const lines = readme.slice(readme.indexOf(marker)).split(/\r?\n/);
    const bullets = [];
    for (const line of lines) {
        if (/^- /.test(line) || (bullets.length && /^[ \t]+\S/.test(line))) bullets.push(line);
        else if (bullets.length) break;
    }
    const list = bullets.join('\n');
    assert.ok(bullets.length >= 4, 'expected four bullets, saw ' + bullets.length);

    // Inference is not documentation.
    assert.ok(!list.includes('Removing the Worker'), 'not stated in the docs: ' + list);
    assert.ok(!list.includes('left behind'), 'not stated in the docs: ' + list);

    // The four quotes the pages actually carry.
    for (const quote of [
        'Running a Delete migration',
        'After a Rename or Transfer migration',
        'Each migration can only be applied once per environment',
        'Rollbacks cannot cross a lifecycle change'
    ]) {
        assert.ok(list.includes(quote), 'the docs list lost ' + quote);
    }

    // Anything inferred must be labelled as inferred.
    assert.match(readme, /Our understanding \(not stated in the docs\)/);
    assert.ok(readme.includes('rate-limit bypass'));

    // The deploy-first reason must not describe unverified secret put behaviour.
    assert.ok(!readme.includes('nothing to attach to'), 'unverified wrangler claim');
    assert.ok(!readme.includes('must already exist'), 'unverified wrangler claim');

    const staging = read(STAGING_README);
    assert.ok(!staging.includes('tag = "v4"'), 'staging must no longer propose a v4 tag');
    assert.ok(!staging.includes('new_sqlite_classes'), 'staging must not describe a forms migration');
    assert.ok(staging.includes('asb-sms-hook'), 'staging must point at the production Worker folder');
});
