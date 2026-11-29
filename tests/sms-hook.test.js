'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const path = require('node:path');
const { pathToFileURL } = require('node:url');

const CORE = path.join(__dirname, '..', 'asb-backend', 'src', 'sms-hook-core.mjs');
const loadCore = () => import(pathToFileURL(CORE).href);

const HOOK_PATH = '/api/hooks/send-sms';
const STATS_PATH = '/api/hooks/send-sms/stats';
const STATS_HEADER = 'X-Asb-Sms-Stats-Secret';
const BASE_MS = 1_700_000_000_000;
const BASE_TS = Math.floor(BASE_MS / 1000);
const SECRET = 'v1,whsec_' + Buffer.from('integration-test-hook-secret').toString('base64');
const STATS_SECRET = 'stats-secret-for-tests';
const API_KEY = 'sandbox-api-key-never-log';
const HASH_SECRET = 'phone-hash-secret-never-log';
const PHONE = '+989121234567';
const PHONE_LOCAL = '9121234567';
const OTP = '87654321';

const clone = (value) => JSON.parse(JSON.stringify(value));

class MemoryStorage {
    constructor() {
        this.map = new Map();
        this.writes = 0;
        this.reads = 0;
        this.listCalls = [];
    }

    async get(key) {
        this.reads += 1;
        return this.map.has(key) ? clone(this.map.get(key)) : null;
    }

    async put(key, value) {
        this.writes += 1;
        this.map.set(key, clone(value));
    }

    async delete(key) {
        this.writes += 1;
        this.map.delete(key);
    }

    async list({ prefix = '' } = {}) {
        this.reads += 1;
        const out = new Map();
        for (const [key, value] of this.map.entries()) {
            if (key.startsWith(prefix)) out.set(key, clone(value));
        }
        this.listCalls.push({ prefix, size: out.size });
        return out;
    }
}

const makeEnv = (overrides = {}) => ({
    SMS_HOOK_ENABLED: 'true',
    SMS_HOOK_SECRET: SECRET,
    SMS_IR_API_KEY: API_KEY,
    SMS_PHONE_HASH_SECRET: HASH_SECRET,
    SMS_IR_TEMPLATE_ID: '123456',
    SMS_HOOK_STATS_SECRET: STATS_SECRET,
    SMS_HOOK_DO: {
        idFromName: () => 'sms-hook-test',
        get: () => ({})
    },
    ...overrides
});

const sign = (raw, id, timestamp, secret = SECRET) => {
    const bare = secret.startsWith('v1,') ? secret.slice(3) : secret;
    const key = Buffer.from(bare.slice('whsec_'.length), 'base64');
    return 'v1,' + crypto.createHmac('sha256', key).update(`${id}.${timestamp}.${raw}`).digest('base64');
};

const signedRequest = ({
    body,
    id = 'msg_1',
    timestamp = BASE_TS,
    secret = SECRET,
    method = 'POST',
    pathName = HOOK_PATH,
    headers = {}
}) => {
    const raw = typeof body === 'string' ? body : JSON.stringify(body);
    return new Request(`https://staging.example${pathName}`, {
        method,
        headers: {
            'Content-Type': 'application/json',
            'webhook-id': id,
            'webhook-timestamp': String(timestamp),
            'webhook-signature': sign(raw, id, timestamp, secret),
            ...headers
        },
        body: method === 'POST' ? raw : undefined
    });
};

const statsRequest = ({ secret = STATS_SECRET, method = 'GET' } = {}) => {
    const headers = secret === null ? {} : { [STATS_HEADER]: secret };
    return new Request(`https://staging.example${STATS_PATH}`, { method, headers });
};

const phoneBody = (phone = PHONE) => ({
    user: { id: 'user-1', phone },
    sms: { otp: OTP }
});

const makeHarness = (options = {}) => {
    const storage = new MemoryStorage();
    const state = {
        nowMs: BASE_MS,
        transportCalls: [],
        logs: [],
        transportResult: { kind: 'sent', httpStatus: 200 }
    };

    return (async () => {
        const { SmsHookStore } = await loadCore();
        const store = new SmsHookStore(storage);
        const env = makeEnv(options.env);
        const deps = {
            store,
            now: () => state.nowMs,
            sendSms: async (args) => {
                state.transportCalls.push(args);
                if (typeof options.transport === 'function') return options.transport(args, state);
                return state.transportResult;
            },
            log: (entry) => state.logs.push(entry)
        };
        return { storage, store, env, deps, state };
    })();
};

const callHook = async (harness, options = {}) => {
    const { routeSmsHook } = await loadCore();
    const request = signedRequest({ body: phoneBody(), ...options });
    return routeSmsHook(request, harness.env, harness.deps);
};

const errorBody = async (response) => {
    assert.match(response.headers.get('content-type') || '', /application\/json/);
    return response.json();
};

const expectJson = async (response, status, label) => {
    assert.equal(response.status, status, label);
    const contentType = response.headers.get('content-type') || '';
    assert.match(
        contentType,
        /^application\/json\b/,
        `${label}: Content-Type must be application/json, got ${JSON.stringify(contentType)}`
    );
    const text = await response.text();
    try {
        return JSON.parse(text);
    } catch {
        assert.fail(`${label}: body must be JSON, got ${JSON.stringify(text)}`);
    }
};

test('Standard Webhooks reference vector verifies, tampering fails', async () => {
    const { verifyStandardWebhook } = await loadCore();
    const vector = {
        secret: 'whsec_MfKQ9r8GKYqrTwjUPD8ILPZIo2LaLaSw',
        id: 'msg_p5jXN8AQM9LWM0D4loKWxJek',
        timestamp: '1614265330',
        body: '{"test": 2432232314}',
        signature: 'v1,g0hM9SsE+OTPJTGt/tmIKtSyZlE3uFJELVlNIOLJ1OE='
    };
    const headers = new Headers({
        'webhook-id': vector.id,
        'webhook-timestamp': vector.timestamp,
        'webhook-signature': vector.signature
    });

    assert.equal(await verifyStandardWebhook({
        headers,
        rawBody: vector.body,
        secret: vector.secret,
        nowMs: Number(vector.timestamp) * 1000
    }), true);

    assert.equal(await verifyStandardWebhook({
        headers,
        rawBody: vector.body + ' ',
        secret: vector.secret,
        nowMs: Number(vector.timestamp) * 1000
    }), false);

    assert.equal(await verifyStandardWebhook({
        headers,
        rawBody: vector.body,
        secret: 'whsec_' + Buffer.from('wrong-key').toString('base64'),
        nowMs: Number(vector.timestamp) * 1000
    }), false);
});

test('signature accepts the v1,whsec_ form, multiple entries and a five-minute boundary', async () => {
    const { verifyStandardWebhook } = await loadCore();
    const body = '{"hello":"world"}';
    const id = 'msg_boundary';
    const timestamp = String(BASE_TS);
    const headers = new Headers({
        'webhook-id': id,
        'webhook-timestamp': timestamp,
        'webhook-signature': 'v1,AAAA ' + sign(body, id, timestamp)
    });

    assert.equal(await verifyStandardWebhook({
        headers, rawBody: body, secret: SECRET, nowMs: BASE_MS
    }), true);

    assert.equal(await verifyStandardWebhook({
        headers, rawBody: body, secret: SECRET, nowMs: (BASE_TS + 300) * 1000
    }), true);

    assert.equal(await verifyStandardWebhook({
        headers, rawBody: body, secret: SECRET, nowMs: (BASE_TS + 301) * 1000
    }), false);

    assert.equal(await verifyStandardWebhook({
        headers, rawBody: body, secret: SECRET, nowMs: (BASE_TS - 301) * 1000
    }), false);

    const missing = new Headers({ 'webhook-id': id, 'webhook-timestamp': timestamp });
    assert.equal(await verifyStandardWebhook({
        headers: missing, rawBody: body, secret: SECRET, nowMs: BASE_MS
    }), false);
});

test('phone normalization accepts both stored shapes and rejects everything else', async () => {
    const { normalizeIranPhone, hashPhone } = await loadCore();

    const plus = normalizeIranPhone('+989121234567');
    const bare = normalizeIranPhone('989121234567');
    assert.deepEqual(plus, { e164: PHONE, mobile: PHONE_LOCAL });
    assert.deepEqual(bare, plus);

    const firstHash = await hashPhone(plus.e164, HASH_SECRET);
    const secondHash = await hashPhone(bare.e164, HASH_SECRET);
    assert.equal(firstHash, secondHash);
    assert.notEqual(firstHash, plus.e164);

    for (const refused of [
        '+14155550101',
        '+981234567890',
        '98912123456',
        '00989121234567',
        ' 989121234567 ',
        '+98 912 123 4567',
        '',
        null,
        undefined
    ]) {
        assert.equal(normalizeIranPhone(refused), null, String(refused));
    }
});

test('caps read overrides and invalid values fall back to defaults, never to no cap', async () => {
    const { readCaps, DEFAULT_CAPS } = await loadCore();

    assert.deepEqual(readCaps({}), DEFAULT_CAPS);

    const overridden = readCaps({
        SMS_CAP_PHONE_MINUTE: '7',
        SMS_CAP_PHONE_HOUR: '8',
        SMS_CAP_PHONE_DAY: '9',
        SMS_CAP_TOTAL_HOUR: '10',
        SMS_CAP_TOTAL_DAY: '11'
    });
    assert.deepEqual(overridden, {
        phoneMinute: 7,
        phoneHour: 8,
        phoneDay: 9,
        totalHour: 10,
        totalDay: 11
    });

    const capKeys = [
        ['SMS_CAP_PHONE_MINUTE', 'phoneMinute'],
        ['SMS_CAP_PHONE_HOUR', 'phoneHour'],
        ['SMS_CAP_PHONE_DAY', 'phoneDay'],
        ['SMS_CAP_TOTAL_HOUR', 'totalHour'],
        ['SMS_CAP_TOTAL_DAY', 'totalDay']
    ];
    for (const [envName, key] of capKeys) {
        for (const invalid of ['0', '-1', 'abc', '1.5', '01', '', '2x', '999999999999999999999']) {
            const caps = readCaps({ [envName]: invalid });
            assert.equal(caps[key], DEFAULT_CAPS[key], `${envName}=${invalid}`);
            assert.ok(caps[key] > 0, `${envName}=${invalid}`);
        }
    }

    assert.equal(readCaps({ SMS_CAP_PHONE_MINUTE: ' 7 ' }).phoneMinute, 7);
    assert.equal(readCaps({ SMS_CAP_PHONE_MINUTE: 7 }).phoneMinute, 7);
});

test('the sms.ir template parameter name defaults to CODE and ignores invalid values', async () => {
    const { readTemplateParam } = await loadCore();

    assert.equal(readTemplateParam({}), 'CODE');
    assert.equal(readTemplateParam({ SMS_IR_TEMPLATE_PARAM: 'OTP' }), 'OTP');
    assert.equal(readTemplateParam({ SMS_IR_TEMPLATE_PARAM: '  otp_2  ' }), 'otp_2');

    for (const invalid of ['', '   ', 'bad name', 'a-b', 'کد', 'x'.repeat(65), 'CODE!']) {
        assert.equal(
            readTemplateParam({ SMS_IR_TEMPLATE_PARAM: invalid }),
            'CODE',
            JSON.stringify(invalid)
        );
    }
});

test('the hook sends the configured sms.ir template parameter name', async () => {
    const calls = [];
    const fakeFetch = async (url, init) => {
        calls.push({ url: String(url), body: JSON.parse(init.body) });
        return new Response(JSON.stringify({ status: 1, message: 'ok', data: { messageId: 1, cost: 0 } }), {
            status: 200,
            headers: { 'content-type': 'application/json' }
        });
    };

    const custom = await makeHarness({ env: { SMS_IR_TEMPLATE_PARAM: 'OTP' } });
    delete custom.deps.sendSms;
    custom.deps.fetchImpl = fakeFetch;
    assert.equal((await callHook(custom, { id: 'param_custom' })).status, 200);
    assert.equal(calls[0].url, 'https://api.sms.ir/v1/send/verify');
    assert.deepEqual(calls[0].body.parameters, [{ name: 'OTP', value: OTP }]);

    const fallback = await makeHarness({ env: { SMS_IR_TEMPLATE_PARAM: 'bad name' } });
    delete fallback.deps.sendSms;
    fallback.deps.fetchImpl = fakeFetch;
    assert.equal((await callHook(fallback, { id: 'param_fallback' })).status, 200);
    assert.deepEqual(calls[1].body.parameters, [{ name: 'CODE', value: OTP }]);
});

test('per-phone minute, hour and day windows are exact', async () => {
    const { SmsHookStore, DEFAULT_CAPS } = await loadCore();
    const capsWith = (overrides) => ({ ...DEFAULT_CAPS, ...overrides });

    {
        const store = new SmsHookStore(new MemoryStorage());
        const caps = capsWith({ phoneMinute: 1, phoneHour: 100, phoneDay: 100, totalHour: 100, totalDay: 100 });
        assert.equal((await store.reserve({ webhookId: 'a', phoneHash: 'h1', caps, nowMs: BASE_MS })).ok, true);
        assert.deepEqual(
            await store.reserve({ webhookId: 'b', phoneHash: 'h1', caps, nowMs: BASE_MS }),
            { ok: false, reason: 'cap_phone' }
        );
        assert.equal((await store.reserve({
            webhookId: 'c', phoneHash: 'h1', caps, nowMs: BASE_MS + 60_000
        })).ok, true);
    }

    {
        const store = new SmsHookStore(new MemoryStorage());
        const caps = capsWith({ phoneMinute: 100, phoneHour: 1, phoneDay: 100, totalHour: 100, totalDay: 100 });
        assert.equal((await store.reserve({ webhookId: 'a', phoneHash: 'h1', caps, nowMs: BASE_MS })).ok, true);
        assert.deepEqual(
            await store.reserve({ webhookId: 'b', phoneHash: 'h1', caps, nowMs: BASE_MS + 60_000 }),
            { ok: false, reason: 'cap_phone' }
        );
        assert.equal((await store.reserve({
            webhookId: 'c', phoneHash: 'h1', caps, nowMs: BASE_MS + 3_600_001
        })).ok, true);
    }

    {
        const store = new SmsHookStore(new MemoryStorage());
        const caps = capsWith({ phoneMinute: 100, phoneHour: 100, phoneDay: 1, totalHour: 100, totalDay: 100 });
        assert.equal((await store.reserve({ webhookId: 'a', phoneHash: 'h1', caps, nowMs: BASE_MS })).ok, true);
        assert.deepEqual(
            await store.reserve({ webhookId: 'b', phoneHash: 'h1', caps, nowMs: BASE_MS + 3_600_001 }),
            { ok: false, reason: 'cap_phone' }
        );
        assert.equal((await store.reserve({
            webhookId: 'c', phoneHash: 'h1', caps, nowMs: BASE_MS + 86_400_001
        })).ok, true);
    }
});

test('total hour and day windows are exact and count every phone', async () => {
    const { SmsHookStore, DEFAULT_CAPS } = await loadCore();
    const capsWith = (overrides) => ({ ...DEFAULT_CAPS, ...overrides });

    {
        const store = new SmsHookStore(new MemoryStorage());
        const caps = capsWith({ phoneMinute: 100, phoneHour: 100, phoneDay: 100, totalHour: 1, totalDay: 100 });
        assert.equal((await store.reserve({ webhookId: 'a', phoneHash: 'h1', caps, nowMs: BASE_MS })).ok, true);
        assert.deepEqual(
            await store.reserve({ webhookId: 'b', phoneHash: 'h2', caps, nowMs: BASE_MS }),
            { ok: false, reason: 'cap_total' }
        );
        assert.equal((await store.reserve({
            webhookId: 'c', phoneHash: 'h2', caps, nowMs: BASE_MS + 3_600_001
        })).ok, true);
    }

    {
        const store = new SmsHookStore(new MemoryStorage());
        const caps = capsWith({ phoneMinute: 100, phoneHour: 100, phoneDay: 100, totalHour: 100, totalDay: 1 });
        assert.equal((await store.reserve({ webhookId: 'a', phoneHash: 'h1', caps, nowMs: BASE_MS })).ok, true);
        assert.deepEqual(
            await store.reserve({ webhookId: 'b', phoneHash: 'h2', caps, nowMs: BASE_MS + 3_600_001 }),
            { ok: false, reason: 'cap_total' }
        );
        assert.equal((await store.reserve({
            webhookId: 'c', phoneHash: 'h2', caps, nowMs: BASE_MS + 86_400_001
        })).ok, true);
    }
});

test('windows expire exactly at their boundary', async () => {
    const { SmsHookStore, DEFAULT_CAPS } = await loadCore();
    const HOUR = 3_600_000;
    const DAY = 86_400_000;

    {
        const store = new SmsHookStore(new MemoryStorage());
        const caps = { ...DEFAULT_CAPS, phoneMinute: 100, phoneHour: 1, totalHour: 100, totalDay: 100 };
        assert.equal((await store.reserve({ webhookId: 'a', phoneHash: 'h1', caps, nowMs: BASE_MS })).ok, true);
        assert.equal((await store.reserve({
            webhookId: 'b', phoneHash: 'h1', caps, nowMs: BASE_MS + HOUR
        })).ok, true);
    }

    {
        const store = new SmsHookStore(new MemoryStorage());
        const caps = { ...DEFAULT_CAPS, phoneMinute: 100, phoneHour: 100, phoneDay: 1, totalHour: 100, totalDay: 100 };
        assert.equal((await store.reserve({ webhookId: 'a', phoneHash: 'h1', caps, nowMs: BASE_MS })).ok, true);
        assert.equal((await store.reserve({
            webhookId: 'b', phoneHash: 'h1', caps, nowMs: BASE_MS + DAY
        })).ok, true);
    }

    {
        const store = new SmsHookStore(new MemoryStorage());
        const caps = { ...DEFAULT_CAPS, phoneMinute: 100, phoneHour: 100, phoneDay: 100, totalHour: 1, totalDay: 100 };
        assert.equal((await store.reserve({ webhookId: 'a', phoneHash: 'h1', caps, nowMs: BASE_MS })).ok, true);
        assert.equal((await store.reserve({
            webhookId: 'b', phoneHash: 'h2', caps, nowMs: BASE_MS + HOUR
        })).ok, true);
    }
});

test('two simultaneous reservations cannot both pass the same cap', async () => {
    const { SmsHookStore, DEFAULT_CAPS } = await loadCore();
    const store = new SmsHookStore(new MemoryStorage());
    const caps = { ...DEFAULT_CAPS, phoneMinute: 1 };

    const results = await Promise.all([
        store.reserve({ webhookId: 'a', phoneHash: 'h1', caps, nowMs: BASE_MS }),
        store.reserve({ webhookId: 'b', phoneHash: 'h1', caps, nowMs: BASE_MS })
    ]);

    assert.equal(results.filter((result) => result.ok).length, 1);
    assert.equal(results.filter((result) => result.reason === 'cap_phone').length, 1);
});

test('10,000 blocked requests stay bounded and reserve scans only spent rows', async () => {
    const { SmsHookStore, DEFAULT_CAPS } = await loadCore();
    const storage = new MemoryStorage();
    const store = new SmsHookStore(storage);
    const reasons = ['cap_phone', 'cap_total', 'unsupported_number'];
    const HOUR = 3_600_000;
    const MINUTE = 60_000;

    for (let index = 0; index < 10_000; index += 1) {
        const nowMs = BASE_MS + (index % 23) * HOUR + (index % 37) * MINUTE;
        await store.recordBlocked({
            webhookId: `blocked_${index}`,
            reason: reasons[index % reasons.length],
            nowMs
        });
    }

    assert.ok(storage.map.size < 100, `storage keys grew to ${storage.map.size}`);
    assert.ok(![...storage.map.keys()].some((key) => (
        key.startsWith('spent:') || key.startsWith('id:')
    )), 'blocked requests must not leave a slot row or an id index');

    const nowEnd = BASE_MS + 23 * HOUR;
    const stats = await store.stats(nowEnd);
    assert.equal(stats.last_24h.blocked_total, 10_000);
    assert.equal(
        stats.last_24h.blocked_by_reason.cap_phone
        + stats.last_24h.blocked_by_reason.cap_total
        + stats.last_24h.blocked_by_reason.unsupported_number,
        10_000
    );

    storage.listCalls.length = 0;
    const caps = { ...DEFAULT_CAPS, phoneMinute: 100, phoneHour: 100, phoneDay: 100, totalHour: 100, totalDay: 100 };
    assert.equal((await store.reserve({
        webhookId: 'after_flood',
        phoneHash: 'h1',
        caps,
        nowMs: nowEnd
    })).ok, true);

    const spentScans = storage.listCalls.filter((call) => call.prefix === 'spent:');
    assert.ok(spentScans.length > 0, 'reserve must look at the spent prefix');
    assert.ok(spentScans.every((call) => call.size === 0), JSON.stringify(spentScans));
    assert.ok(storage.listCalls.every((call) => call.prefix), 'every scan must be prefix-scoped');
});

test('the hook sends one SMS, normalizes both phone shapes and returns JSON 200', async () => {
    const harness = await makeHarness({ env: { SMS_CAP_PHONE_MINUTE: '1' } });

    const first = await callHook(harness, { body: phoneBody('+989121234567'), id: 'msg_a' });
    assert.deepEqual(await expectJson(first, 200, 'sent'), {});
    assert.equal(harness.state.transportCalls.length, 1);
    assert.equal(harness.state.transportCalls[0].mobile, PHONE_LOCAL);
    assert.equal(harness.state.transportCalls[0].otp, OTP);
    assert.equal(harness.state.transportCalls[0].apiKey, API_KEY);

    const second = await callHook(harness, { body: phoneBody('989121234567'), id: 'msg_b' });
    assert.equal(second.status, 400);
    assert.equal((await errorBody(second)).error.message, 'cap_phone');
    assert.equal(harness.state.transportCalls.length, 1, 'same canonical phone must hit the same cap');
});

test('unsupported numbers are refused before a slot is reserved', async () => {
    const harness = await makeHarness();

    const response = await callHook(harness, { body: phoneBody('+14155550101') });
    assert.equal(response.status, 400);
    assert.equal((await errorBody(response)).error.message, 'phone_not_supported');
    assert.equal(harness.state.transportCalls.length, 0);
    assert.ok(harness.storage.writes >= 1, 'the blocked counter is written');
    assert.ok(![...harness.storage.map.keys()].some((key) => (
        key.startsWith('spent:') || key.startsWith('id:')
    )), 'a blocked number must not leave a slot row or an id index');
});

test('phone_change payloads send to new_phone when the current phone is empty', async () => {
    const harness = await makeHarness();
    const response = await callHook(harness, {
        body: { user: { phone: '', new_phone: PHONE }, sms: { otp: OTP } },
        id: 'msg_new_phone'
    });
    assert.deepEqual(await expectJson(response, 200, 'sent'), {});
    assert.equal(harness.state.transportCalls.length, 1);
    assert.equal(harness.state.transportCalls[0].mobile, PHONE_LOCAL);
});

test('the same number in both fields sends once', async () => {
    const harness = await makeHarness();
    const response = await callHook(harness, {
        body: { user: { phone: PHONE, new_phone: PHONE }, sms: { otp: OTP } },
        id: 'msg_both_same'
    });
    assert.deepEqual(await expectJson(response, 200, 'sent'), {});
    assert.equal(harness.state.transportCalls.length, 1);
    assert.equal(harness.state.transportCalls[0].mobile, PHONE_LOCAL);
});

test('two different phone fields are refused before a slot or a send', async () => {
    const harness = await makeHarness();
    const response = await callHook(harness, {
        body: { user: { phone: PHONE, new_phone: '+989351234567' }, sms: { otp: OTP } },
        id: 'msg_both_different'
    });
    assert.equal(response.status, 400);
    assert.equal((await errorBody(response)).error.message, 'phone_not_supported');
    assert.equal(harness.state.transportCalls.length, 0);
    assert.ok(harness.storage.writes >= 1, 'the blocked counter is written');
    assert.ok(![...harness.storage.map.keys()].some((key) => (
        key.startsWith('spent:') || key.startsWith('id:')
    )), 'a rejected number must not leave a slot row or an id index');
});

test('a non-Iranian number in either field is still refused', async () => {
    const badNew = await makeHarness();
    const first = await callHook(badNew, {
        body: { user: { phone: PHONE, new_phone: '+14155550101' }, sms: { otp: OTP } },
        id: 'msg_bad_new_phone'
    });
    assert.equal(first.status, 400);
    assert.equal((await errorBody(first)).error.message, 'phone_not_supported');
    assert.equal(badNew.state.transportCalls.length, 0);

    const badCurrent = await makeHarness();
    const second = await callHook(badCurrent, {
        body: { user: { phone: '+14155550101', new_phone: PHONE }, sms: { otp: OTP } },
        id: 'msg_bad_current_phone'
    });
    assert.equal(second.status, 400);
    assert.equal((await errorBody(second)).error.message, 'phone_not_supported');
    assert.equal(badCurrent.state.transportCalls.length, 0);
});

test('a warm cap returns 400, and a definitive sms.ir failure refunds the slot', async () => {
    let attempt = 0;
    const harness = await makeHarness({
        env: { SMS_CAP_PHONE_MINUTE: '1' },
        transport: async () => {
            attempt += 1;
            return attempt === 1
                ? { kind: 'definite_failure', httpStatus: 429 }
                : { kind: 'sent', httpStatus: 200 };
        }
    });

    const first = await callHook(harness, { id: 'msg_cap_1' });
    assert.equal(first.status, 400);
    assert.equal((await errorBody(first)).error.message, 'sms_ir_failure');
    assert.equal(harness.state.transportCalls.length, 1);

    const second = await callHook(harness, { id: 'msg_cap_2' });
    assert.equal(second.status, 200, 'the failed send must free the minute slot');
    assert.equal(harness.state.transportCalls.length, 2);

    const third = await callHook(harness, { id: 'msg_cap_3' });
    assert.equal(third.status, 400);
    assert.equal((await errorBody(third)).error.message, 'cap_phone');
    assert.equal(harness.state.transportCalls.length, 2);
});

test('a refunded slot deletes its row and index, frees capacity and forgets its id', async () => {
    const { SmsHookStore, DEFAULT_CAPS } = await loadCore();
    const storage = new MemoryStorage();
    const store = new SmsHookStore(storage);
    const caps = { ...DEFAULT_CAPS, phoneMinute: 1, phoneHour: 100, phoneDay: 100, totalHour: 100, totalDay: 100 };

    assert.equal((await store.reserve({
        webhookId: 'refund_1', phoneHash: 'h1', caps, nowMs: BASE_MS
    })).ok, true);
    assert.ok([...storage.map.keys()].some((key) => key.startsWith('spent:')));
    assert.ok([...storage.map.keys()].some((key) => key.startsWith('id:')));

    assert.equal(await store.markOutcome({
        webhookId: 'refund_1',
        outcome: 'blocked',
        reason: 'sms_ir_failure',
        nowMs: BASE_MS
    }), true);

    assert.ok(![...storage.map.keys()].some((key) => (
        key.startsWith('spent:') || key.startsWith('id:')
    )), 'a refund must remove the slot and its id index');
    const buckets = [...storage.map.entries()].filter(([key]) => key.startsWith('blocked:'));
    assert.equal(buckets.length, 1);
    assert.equal(buckets[0][1], 1);

    assert.equal((await store.reserve({
        webhookId: 'refund_1', phoneHash: 'h1', caps, nowMs: BASE_MS
    })).ok, true, 'the refunded id must be evaluated again, not stored as a duplicate');

    const stats = await store.stats(BASE_MS);
    assert.equal(stats.last_24h.blocked_by_reason.sms_ir_failure, 1);
});

test('an ambiguous sms.ir result keeps the slot spent and still returns 200', async () => {
    const harness = await makeHarness({
        env: { SMS_CAP_PHONE_MINUTE: '1' },
        transport: async () => ({ kind: 'ambiguous', httpStatus: 500 })
    });

    const first = await callHook(harness, { id: 'msg_amb_1' });
    assert.deepEqual(await expectJson(first, 200, 'ambiguous'), {});
    assert.equal(harness.state.transportCalls.length, 1);

    const second = await callHook(harness, { id: 'msg_amb_2' });
    assert.equal(second.status, 400);
    assert.equal((await errorBody(second)).error.message, 'cap_phone');
    assert.equal(harness.state.transportCalls.length, 1);
});

test('a repeated webhook-id never sends twice', async () => {
    const harness = await makeHarness();
    const first = await callHook(harness, { id: 'msg_same' });
    const second = await callHook(harness, { id: 'msg_same' });

    assert.equal(first.status, 200);
    assert.deepEqual(await expectJson(second, 200, 'duplicate'), {});
    assert.equal(harness.state.transportCalls.length, 1);
    const stats = await harness.store.stats(BASE_MS);
    assert.equal(stats.last_hour.sent, 1);
});

test('every hook response is JSON with a parseable body', async () => {
    const sentHarness = await makeHarness();
    assert.deepEqual(await expectJson(await callHook(sentHarness, { id: 'shape_sent' }), 200, 'sent'), {});
    assert.deepEqual(await expectJson(await callHook(sentHarness, { id: 'shape_sent' }), 200, 'duplicate'), {});

    const ambiguousHarness = await makeHarness({
        transport: async () => ({ kind: 'ambiguous', httpStatus: 500 })
    });
    assert.deepEqual(
        await expectJson(await callHook(ambiguousHarness, { id: 'shape_ambiguous' }), 200, 'ambiguous'),
        {}
    );

    const capHarness = await makeHarness({ env: { SMS_CAP_PHONE_MINUTE: '1' } });
    await callHook(capHarness, { id: 'shape_cap_first' });
    const capBody = await expectJson(await callHook(capHarness, { id: 'shape_cap' }), 400, 'cap');
    assert.equal(capBody.error.message, 'cap_phone');

    const unsupportedBody = await expectJson(
        await callHook(await makeHarness(), {
            id: 'shape_unsupported',
            body: phoneBody('+14155550101')
        }),
        400,
        'unsupported'
    );
    assert.equal(unsupportedBody.error.message, 'phone_not_supported');

    const failureHarness = await makeHarness({
        transport: async () => ({ kind: 'definite_failure', httpStatus: 429 })
    });
    const failureBody = await expectJson(
        await callHook(failureHarness, { id: 'shape_failure' }),
        400,
        'sms_ir_failure'
    );
    assert.equal(failureBody.error.message, 'sms_ir_failure');

    const unauthorizedBody = await expectJson(
        await callHook(await makeHarness(), {
            id: 'shape_unauthorized',
            secret: 'v1,whsec_' + Buffer.from('wrong-key').toString('base64')
        }),
        401,
        'unauthorized'
    );
    assert.equal(unauthorizedBody.error.message, 'unauthorized');

    const broken = await makeHarness();
    broken.deps.store.reserve = async () => {
        throw new Error('storage down');
    };
    const internalBody = await expectJson(
        await callHook(broken, { id: 'shape_internal' }),
        500,
        'internal_error'
    );
    assert.equal(internalBody.error.message, 'internal_error');

    const statsHarness = await makeHarness();
    const { routeSmsHook } = await loadCore();
    const statsBody = await expectJson(
        await routeSmsHook(statsRequest(), statsHarness.env, statsHarness.deps),
        200,
        'stats'
    );
    assert.ok(statsBody.last_hour);
    assert.ok(statsBody.last_24h);
});

test('a blocked webhook-id is re-evaluated after the cap frees, never 200 without a send', async () => {
    const harness = await makeHarness({
        env: {
            SMS_CAP_PHONE_MINUTE: '1',
            SMS_CAP_PHONE_HOUR: '100',
            SMS_CAP_PHONE_DAY: '100',
            SMS_CAP_TOTAL_HOUR: '100',
            SMS_CAP_TOTAL_DAY: '100'
        }
    });

    assert.equal((await callHook(harness, { id: 'blocked_replay_first' })).status, 200);
    assert.equal(harness.state.transportCalls.length, 1);

    const blocked = await callHook(harness, { id: 'blocked_replay_key' });
    assert.equal(blocked.status, 400);
    assert.equal((await errorBody(blocked)).error.message, 'cap_phone');
    assert.equal(harness.state.transportCalls.length, 1);

    harness.state.nowMs = BASE_MS + 60_000;
    const replay = await callHook(harness, {
        id: 'blocked_replay_key',
        timestamp: Math.floor((BASE_MS + 60_000) / 1000)
    });
    assert.equal(replay.status, 200);
    assert.equal(harness.state.transportCalls.length, 2, 'the replay must be evaluated and sent, not deduplicated');
});

test('disabled or incomplete configuration is 404 and has no side effects', async () => {
    const disabled = await makeHarness({ env: { SMS_HOOK_ENABLED: 'false' } });
    const disabledResponse = await callHook(disabled);
    assert.equal(disabledResponse.status, 404);
    assert.equal(disabled.state.transportCalls.length, 0);
    assert.equal(disabled.storage.writes, 0);
    assert.equal(disabled.state.logs.length, 0);

    for (const missing of ['SMS_HOOK_SECRET', 'SMS_IR_API_KEY', 'SMS_PHONE_HASH_SECRET', 'SMS_IR_TEMPLATE_ID', 'SMS_HOOK_DO']) {
        const env = { ...makeEnv(), [missing]: undefined };
        const harness = await makeHarness({ env });
        const response = await callHook(harness);
        assert.equal(response.status, 404, missing);
        assert.equal(harness.storage.writes, 0, missing);
        assert.equal(harness.state.transportCalls.length, 0, missing);
    }
});

test('bad signatures, bad JSON and missing OTP are refused without a send', async () => {
    const harness = await makeHarness();

    const badSignature = await callHook(harness, { secret: 'v1,whsec_' + Buffer.from('wrong').toString('base64') });
    assert.equal(badSignature.status, 401);
    assert.equal(harness.storage.writes, 0);
    assert.equal(harness.state.transportCalls.length, 0);

    const badJson = await callHook(harness, { body: '{', id: 'msg_bad_json' });
    assert.equal(badJson.status, 400);
    assert.equal((await errorBody(badJson)).error.message, 'invalid_request');
    assert.equal(harness.state.transportCalls.length, 0);

    const missingOtp = await callHook(harness, {
        body: { user: { phone: PHONE }, sms: {} },
        id: 'msg_missing_otp'
    });
    assert.equal(missingOtp.status, 400);
    assert.equal((await errorBody(missingOtp)).error.message, 'invalid_request');
    assert.equal(harness.state.transportCalls.length, 0);
});

test('the post-send path never returns 429 or 503', async () => {
    const harness = await makeHarness({
        transport: async () => ({ kind: 'definite_failure', httpStatus: 429 })
    });
    const failed = await callHook(harness, { id: 'msg_429' });
    assert.equal(failed.status, 400);
    assert.notEqual(failed.status, 429);
    assert.notEqual(failed.status, 503);

    const ambiguous = await makeHarness({
        transport: async () => ({ kind: 'ambiguous', httpStatus: 503 })
    });
    const response = await callHook(ambiguous, { id: 'msg_503' });
    assert.equal(response.status, 200);
    assert.notEqual(response.status, 503);
});

test('stats reports only last-hour and last-24-hour counts grouped by reason', async () => {
    const harness = await makeHarness();
    const { store } = harness;
    const { DEFAULT_CAPS, routeSmsHook } = await loadCore();
    const caps = { ...DEFAULT_CAPS, phoneMinute: 1, totalHour: 1, totalDay: 100 };

    await store.reserve({ webhookId: 'old', phoneHash: 'h1', caps: { ...DEFAULT_CAPS }, nowMs: BASE_MS - 2 * 3_600_000 });
    await store.markOutcome({ webhookId: 'old', outcome: 'sent' });

    await store.reserve({ webhookId: 'sent', phoneHash: 'h1', caps: { ...DEFAULT_CAPS }, nowMs: BASE_MS });
    await store.markOutcome({ webhookId: 'sent', outcome: 'sent' });
    await store.recordBlocked({ webhookId: 'unsupported', reason: 'unsupported_number', nowMs: BASE_MS + 1 });
    await store.reserve({ webhookId: 'cap_phone', phoneHash: 'h1', caps, nowMs: BASE_MS + 2 });
    await store.reserve({ webhookId: 'cap_total', phoneHash: 'h2', caps, nowMs: BASE_MS + 3 });
    await store.reserve({ webhookId: 'failure', phoneHash: 'h3', caps: { ...DEFAULT_CAPS }, nowMs: BASE_MS + 4 });
    await store.markOutcome({ webhookId: 'failure', outcome: 'blocked', reason: 'sms_ir_failure', nowMs: BASE_MS + 4 });
    await store.reserve({ webhookId: 'ambiguous', phoneHash: 'h4', caps: { ...DEFAULT_CAPS }, nowMs: BASE_MS + 5 });
    await store.markOutcome({ webhookId: 'ambiguous', outcome: 'ambiguous' });

    harness.state.nowMs = BASE_MS + 10_000;
    const writesBefore = harness.storage.writes;
    const response = await routeSmsHook(statsRequest(), harness.env, harness.deps);
    assert.equal(response.status, 200);
    const payload = await response.json();

    assert.deepEqual(payload, {
        last_hour: {
            sent: 2,
            blocked_total: 4,
            blocked_by_reason: {
                cap_phone: 1,
                cap_total: 1,
                unsupported_number: 1,
                sms_ir_failure: 1
            }
        },
        last_24h: {
            sent: 3,
            blocked_total: 4,
            blocked_by_reason: {
                cap_phone: 1,
                cap_total: 1,
                unsupported_number: 1,
                sms_ir_failure: 1
            }
        }
    });
    assert.equal(harness.storage.writes, writesBefore, 'stats is read-only');
    const serialized = JSON.stringify(payload);
    for (const secretValue of ['h1', 'h2', 'h3', 'h4', PHONE, OTP]) {
        assert.ok(!serialized.includes(secretValue), secretValue);
    }
});

test('blocked stats keep hour-bucketed totals across an hour boundary', async () => {
    const { SmsHookStore, DEFAULT_CAPS } = await loadCore();
    const storage = new MemoryStorage();
    const store = new SmsHookStore(storage);
    const HOUR = 3_600_000;
    const MINUTE = 60_000;
    const start = Math.floor(BASE_MS / HOUR) * HOUR;
    const highCaps = {
        ...DEFAULT_CAPS,
        phoneMinute: 100,
        phoneHour: 100,
        phoneDay: 100,
        totalHour: 100,
        totalDay: 100
    };

    await store.recordBlocked({ webhookId: 'hour_a', reason: 'cap_phone', nowMs: start + 5 * MINUTE });
    await store.recordBlocked({ webhookId: 'hour_b', reason: 'cap_total', nowMs: start + HOUR + 5 * MINUTE });
    await store.reserve({ webhookId: 'sent_a', phoneHash: 's1', caps: highCaps, nowMs: start + 20 * MINUTE });
    await store.markOutcome({ webhookId: 'sent_a', outcome: 'sent', nowMs: start + 20 * MINUTE });
    await store.reserve({ webhookId: 'sent_b', phoneHash: 's2', caps: highCaps, nowMs: start + HOUR + 5 * MINUTE });
    await store.markOutcome({ webhookId: 'sent_b', outcome: 'sent', nowMs: start + HOUR + 5 * MINUTE });

    const stats = await store.stats(start + HOUR + 30 * MINUTE);
    assert.equal(stats.last_hour.sent, 1);
    assert.equal(stats.last_hour.blocked_by_reason.cap_total, 1);
    assert.equal(stats.last_hour.blocked_by_reason.cap_phone, 0);
    assert.equal(stats.last_24h.sent, 2);
    assert.equal(stats.last_24h.blocked_by_reason.cap_phone, 1);
    assert.equal(stats.last_24h.blocked_by_reason.cap_total, 1);
    assert.equal(stats.last_24h.blocked_total, 2);
});

test('the stats route needs its own header and is otherwise 404', async () => {
    const harness = await makeHarness();
    const { routeSmsHook } = await loadCore();

    for (const request of [
        statsRequest({ secret: null }),
        statsRequest({ secret: 'wrong' }),
        statsRequest({ method: 'POST' }),
        new Request(`https://staging.example${STATS_PATH}`)
    ]) {
        const response = await routeSmsHook(request, harness.env, harness.deps);
        assert.equal(response.status, 404);
    }

    const disabled = await makeHarness({ env: { SMS_HOOK_ENABLED: 'false' } });
    const response = await routeSmsHook(statsRequest(), disabled.env, disabled.deps);
    assert.equal(response.status, 404);

    const missingSecret = await makeHarness();
    delete missingSecret.env.SMS_HOOK_STATS_SECRET;
    const noSecret = await routeSmsHook(statsRequest(), missingSecret.env, missingSecret.deps);
    assert.equal(noSecret.status, 404);
});

test('non-POST hook requests and unknown paths are 404', async () => {
    const harness = await makeHarness();
    const { routeSmsHook } = await loadCore();

    const getHook = await routeSmsHook(
        new Request(`https://staging.example${HOOK_PATH}`, { method: 'GET' }),
        harness.env,
        harness.deps
    );
    assert.equal(getHook.status, 404);

    const unknown = await routeSmsHook(
        new Request('https://staging.example/anything', { method: 'POST', body: '{}' }),
        harness.env,
        harness.deps
    );
    assert.equal(unknown.status, 404);
});

test('logs contain the webhook id and outcome but never the phone, OTP or keys', async () => {
    const harness = await makeHarness({ env: { SMS_CAP_PHONE_MINUTE: '1' } });

    await callHook(harness, { id: 'msg_log_sent' });
    await callHook(harness, { id: 'msg_log_cap' });
    await callHook(harness, { id: 'msg_log_unsupported', body: phoneBody('+14155550101') });

    const serialized = JSON.stringify(harness.state.logs);
    for (const secretValue of [PHONE, PHONE_LOCAL, OTP, API_KEY, HASH_SECRET]) {
        assert.ok(!serialized.includes(secretValue), secretValue);
    }
    assert.ok(harness.state.logs.some((entry) => entry.webhook_id === 'msg_log_sent'));
    assert.ok(harness.state.logs.some((entry) => entry.reason === 'cap_phone'));
    assert.ok(harness.state.logs.some((entry) => entry.reason === 'unsupported_number'));
});

test('sms.ir transport maps success, rejection, 429, 500 and timeout correctly', async () => {
    const { sendSmsIr } = await loadCore();

    const calls = [];
    const successFetch = async (url, init) => {
        calls.push({ url: String(url), init });
        return new Response(JSON.stringify({ status: 1, message: 'موفق' }), {
            status: 200,
            headers: { 'content-type': 'application/json' }
        });
    };
    const sent = await sendSmsIr({
        apiKey: API_KEY,
        templateId: 123456,
        mobile: PHONE_LOCAL,
        otp: OTP,
        fetchImpl: successFetch,
        timeoutMs: 1000
    });
    assert.equal(sent.kind, 'sent');
    assert.equal(calls[0].url, 'https://api.sms.ir/v1/send/verify');
    assert.equal(calls[0].init.method, 'POST');
    assert.equal(calls[0].init.headers['x-api-key'], API_KEY);
    assert.deepEqual(JSON.parse(calls[0].init.body), {
        mobile: PHONE_LOCAL,
        templateId: 123456,
        parameters: [{ name: 'CODE', value: OTP }]
    });

    const statusOf = async (status, body) => sendSmsIr({
        apiKey: API_KEY,
        templateId: 123456,
        mobile: PHONE_LOCAL,
        otp: OTP,
        fetchImpl: async () => new Response(JSON.stringify(body), {
            status,
            headers: { 'content-type': 'application/json' }
        }),
        timeoutMs: 1000
    });

    assert.equal((await statusOf(400, { status: 12, message: 'bad' })).kind, 'definite_failure');
    assert.equal((await statusOf(429, { status: 13, message: 'rate' })).kind, 'definite_failure');
    assert.equal((await statusOf(200, { status: 0, message: 'bad' })).kind, 'definite_failure');
    assert.equal((await statusOf(500, { message: 'down' })).kind, 'ambiguous');
    assert.equal((await statusOf(200, null)).kind, 'ambiguous');

    const network = await sendSmsIr({
        apiKey: API_KEY,
        templateId: 123456,
        mobile: PHONE_LOCAL,
        otp: OTP,
        fetchImpl: async () => { throw new Error('network down'); },
        timeoutMs: 1000
    });
    assert.equal(network.kind, 'ambiguous');

    let aborted = false;
    const slowFetch = (url, init) => new Promise((resolve, reject) => {
        const abort = () => {
            aborted = true;
            const error = new Error('aborted');
            error.name = 'AbortError';
            reject(error);
        };
        if (init.signal.aborted) abort();
        else init.signal.addEventListener('abort', abort);
    });
    const started = Date.now();
    const timeout = await sendSmsIr({
        apiKey: API_KEY,
        templateId: 123456,
        mobile: PHONE_LOCAL,
        otp: OTP,
        fetchImpl: slowFetch,
        timeoutMs: 20
    });
    assert.equal(timeout.kind, 'ambiguous');
    assert.equal(aborted, true);
    assert.ok(Date.now() - started < 500, 'timeout must abort promptly');
});
