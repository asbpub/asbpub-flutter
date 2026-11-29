'use strict';

const fs = require('node:fs');
const path = require('node:path');

const WORKER = path.join(__dirname, '..', 'asb-backend', 'src', 'index.js');

const json = (body, status = 200) => new Response(JSON.stringify(body), {
    status,
    headers: { 'Content-Type': 'application/json' }
});

const empty = (status = 204) => new Response(null, { status });

const clone = (value) => (value === undefined ? undefined : JSON.parse(JSON.stringify(value)));

const loadWorker = () => {
    const src = fs.readFileSync(WORKER, 'utf8')
        .replace(/^import .*$/gm, '')
        .replace(/export class /g, 'class ')
        .replace('export default {', 'const worker = {');
    const factory = new Function(
        'DurableObject', 'renderAdminNotice', 'isTwinRename',
        src + `
fcmAccessToken = async () => "test-fcm-access";
return {
    worker,
    sendWebPushToUser,
    PushBroadcastDO,
    fcmFailLabel: typeof fcmFailLabel === "function" ? fcmFailLabel : null,
    finalBroadcastReport: typeof finalBroadcastReport === "function" ? finalBroadcastReport : null
};
`
    );
    return factory(
        class { constructor(ctx, env) { this.ctx = ctx; this.env = env; } },
        () => ({}),
        () => false
    );
};

const makeKV = (seed = {}) => {
    const store = new Map(Object.entries(seed));
    const puts = [];
    return {
        async get(key) { return store.has(key) ? store.get(key) : null; },
        async put(key, value) { puts.push(key); store.set(key, value); },
        async delete(key) { store.delete(key); },
        store,
        puts
    };
};

const makeEnv = (options = {}) => ({
    BOT_TOKEN: 'test-bot',
    CHAT_ID: 'test-chat',
    SUPABASE_URL: 'https://supa.test',
    SUPABASE_ANON_KEY: 'anon',
    SUPABASE_SERVICE_KEY: 'service',
    NOTIFICATIONS_BOT_TOKEN: 'notif-bot',
    ASB_DATA: makeKV({
        'notifications:admin:chat': options.adminChat === undefined ? 'admin-chat' : options.adminChat
    }),
    COMMENTS_DO: {
        idFromName(name) { return name; },
        get() { return { async fetch() { return json({}); } }; }
    }
});

const makeHarness = (options = {}) => {
    const calls = [];
    const subs = options.subs || [];
    const user = options.user || { id: 'user-1', user_metadata: { full_name: 'Reader One' } };
    const deleteCalls = [];
    let deleteIndex = 0;
    const fetchImpl = async (input, init = {}) => {
        const raw = String(input);
        const parsed = new URL(raw);
        const method = String(init.method || 'GET').toUpperCase();
        const bodyText = init.body == null ? null : String(init.body);
        calls.push({ url: raw, method, body: bodyText });
        if (parsed.hostname === 'api.telegram.org') return json({ ok: true });
        if (parsed.hostname === 'fcm.googleapis.com') {
            const payload = JSON.parse(bodyText || '{}');
            const tokenValue = payload && payload.message ? payload.message.token : '';
            const answer = options.fcm ? options.fcm(tokenValue, payload && payload.message) : { status: 200, body: { name: 'ok' } };
            if (answer.body === undefined) return empty(answer.status || 200);
            return new Response(typeof answer.body === 'string' ? answer.body : JSON.stringify(answer.body), {
                status: answer.status || 200,
                headers: { 'Content-Type': 'application/json' }
            });
        }
        if (parsed.hostname === 'oauth2.googleapis.com') return json({ access_token: 'test-access', expires_in: 3600 });
        if (parsed.pathname === '/auth/v1/user') return json(user);
        if (parsed.pathname === '/rest/v1/push_prefs') return json(options.prefs || []);
        if (parsed.pathname === '/rest/v1/push_subscriptions') {
            if (method === 'DELETE') {
                deleteCalls.push(raw);
                deleteIndex += 1;
                const answer = options.deleteResponder
                    ? options.deleteResponder(raw, deleteIndex)
                    : { status: 204 };
                return answer && answer.body !== undefined
                    ? json(answer.body, answer.status || 200)
                    : empty((answer && answer.status) || 204);
            }
            if (method === 'POST') return json({}, 201);
            const tokenFilter = parsed.searchParams.get('fcm_token');
            if (tokenFilter && tokenFilter.startsWith('eq.')) {
                const wanted = tokenFilter.slice(3);
                return json(subs.filter(row => row.fcm_token === wanted));
            }
            const userFilter = parsed.searchParams.get('user_id');
            if (userFilter && userFilter.startsWith('eq.')) {
                const wanted = userFilter.slice(3);
                return json(subs.filter(row => row.user_id === wanted));
            }
            return json(subs);
        }
        return json([]);
    };
    return {
        env: makeEnv(options),
        calls,
        deleteCalls,
        subs,
        fetch: fetchImpl,
        logs: [],
        errors: [],
        ctx: { waits: [], waitUntil(promise) { this.waits.push(promise); } }
    };
};

const withFetch = async (harness, run) => {
    const originalFetch = globalThis.fetch;
    const originalLog = console.log;
    const originalError = console.error;
    globalThis.fetch = harness.fetch;
    console.log = (...args) => { harness.logs.push(args.map(String).join(' ')); };
    console.error = (...args) => {
        harness.errors.push(args.map(a => (a && a.stack) ? a.stack : String(a)).join(' '));
    };
    try {
        return await run(harness);
    } finally {
        globalThis.fetch = originalFetch;
        console.log = originalLog;
        console.error = originalError;
    }
};

const runEndpoint = async (pathName, body, options = {}) => {
    const loaded = loadWorker();
    const harness = makeHarness(options);
    return withFetch(harness, async () => {
        const hasBody = body !== undefined;
        const request = new Request('https://www.asbpub.ir' + pathName, {
            method: 'POST',
            headers: hasBody
                ? { 'Authorization': 'Bearer test-token', 'Content-Type': 'application/json' }
                : { 'Authorization': 'Bearer test-token' },
            body: hasBody ? JSON.stringify(body) : undefined
        });
        const response = await loaded.worker.fetch(request, harness.env, harness.ctx);
        await Promise.allSettled(harness.ctx.waits);
        const data = await response.clone().json().catch(() => null);
        return {
            status: response.status,
            data,
            calls: harness.calls,
            deleteCalls: harness.deleteCalls,
            upsert: findUpsert(harness.calls),
            logs: harness.logs,
            errors: harness.errors,
            puts: harness.env.ASB_DATA.puts
        };
    });
};

const runSend = async (options = {}) => {
    const loaded = loadWorker();
    const harness = makeHarness(options);
    return withFetch(harness, async () => {
        await loaded.sendWebPushToUser(
            harness.env,
            options.userId === undefined ? 'user-1' : options.userId,
            options.title || 'test title',
            options.body || 'test body',
            options.link || 'https://www.asbpub.ir/main/test',
            options.kind === undefined ? 'comments' : options.kind
        );
        return {
            calls: harness.calls,
            deleteCalls: harness.deleteCalls,
            logs: harness.logs,
            errors: harness.errors,
            puts: harness.env.ASB_DATA.puts
        };
    });
};

const runDo = async (options = {}) => {
    const loaded = loadWorker();
    const harness = makeHarness(options);
    const storageData = new Map();
    const snapshots = [];
    const alarms = [];
    const storage = {
        async get(key) { return clone(storageData.get(key)); },
        async put(key, value) {
            storageData.set(key, clone(value));
            if (key === 'job') snapshots.push(clone(value));
        },
        async delete(key) { storageData.delete(key); },
        async setAlarm(at) { alarms.push(at); }
    };
    const ctx = { storage };
    return withFetch(harness, async () => {
        const durable = new loaded.PushBroadcastDO(ctx, harness.env);
        await durable.fetch(new Request('https://do/start', {
            method: 'POST',
            body: JSON.stringify({
                title: options.title === undefined ? 'test title' : options.title,
                body: options.body === undefined ? 'test body' : options.body,
                link: options.link === undefined ? 'https://www.asbpub.ir/main/test' : options.link,
                entries: options.entries || [],
                adminChat: 'admin-chat'
            })
        }));
        const maxAlarms = options.maxAlarms || 10;
        for (let i = 0; i < maxAlarms && storageData.has('job'); i += 1) {
            await durable.alarm();
        }
        return {
            calls: harness.calls,
            deleteCalls: harness.deleteCalls,
            snapshots,
            alarms,
            job: storageData.get('job'),
            hasJob: storageData.has('job'),
            logs: harness.logs,
            errors: harness.errors,
            puts: harness.env.ASB_DATA.puts
        };
    });
};

const findUpsert = (calls) => {
    const call = calls.find(c => c.method === 'POST' && c.url.includes('/rest/v1/push_subscriptions?on_conflict=fcm_token'));
    if (!call || !call.body) return null;
    try { return JSON.parse(call.body); } catch (e) { return null; }
};

const subscriptionDeletes = (calls) => calls.filter(c => c.method === 'DELETE' && c.url.includes('/rest/v1/push_subscriptions'));

const queryOf = (url) => new URL(url).searchParams;

module.exports = {
    loadWorker,
    runEndpoint,
    runSend,
    runDo,
    subscriptionDeletes,
    queryOf
};
