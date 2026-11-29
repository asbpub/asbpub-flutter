'use strict';

const fs = require('node:fs');
const path = require('node:path');

const WORKER = path.join(__dirname, '..', 'asb-backend', 'src', 'index.js');

const WORK_URL = '/main/short-story/push-privacy-sample';
const WORK_TITLE = 'Push Privacy Sample Work';
const MARKER = 'MARKER-COMMENT-TEXT-2e6c9d';
const CREATOR_ID = 777;
const CHAT_ID = '9000';
const PANEL_TOKEN = 'panel-test-token';
const TELEGRAM_SECRET = 'telegram-test-secret';

const json = (body, status = 200) => new Response(JSON.stringify(body), {
    status,
    headers: { 'Content-Type': 'application/json' }
});

const codeLabel = () => '\u06a9\u062f:';

const loadWorker = () => {
    const src = fs.readFileSync(WORKER, 'utf8')
        .replace(/^import .*$/gm, '')
        .replace(/export class /g, 'class ')
        .replace('export default {', 'const worker = {');
    const factory = new Function(
        'DurableObject', 'renderAdminNotice', 'isTwinRename',
        src + `
const __pushCalls = [];
sendWebPushToUser = async (...args) => { __pushCalls.push(args); };
return {
    worker,
    pushCalls: __pushCalls,
    workTitleForPush: typeof workTitleForPush === 'function' ? workTitleForPush : null
};
`
    );
    return factory(
        class { constructor(ctx, env) { this.ctx = ctx; this.env = env; } },
        () => ({}),
        () => false
    );
};

const makeKV = () => {
    const store = new Map();
    return {
        async get(key) { return store.has(key) ? store.get(key) : null; },
        async put(key, value) { store.set(key, value); },
        async delete(key) { store.delete(key); },
        store
    };
};

const makeCommentsStore = (seed = []) => {
    const byUrl = new Map();
    byUrl.set(WORK_URL, seed.map(c => ({ ...c })));
    const listOf = (url) => {
        if (!byUrl.has(url)) byUrl.set(url, []);
        return byUrl.get(url);
    };
    const stub = {
        async fetch(_url, init = {}) {
            const body = JSON.parse(init.body || '{}');
            const list = listOf(body.url);
            if (body.op === 'list' || !body.op) return json({ comments: list });
            if (body.op === 'add') {
                list.push(body.comment);
                return json({ success: true, comment: body.comment });
            }
            if (body.op === 'patch') {
                const target = list.find(c => c.id === body.id);
                if (!target) return json({ error: 'not_found' });
                if (typeof body.status === 'string') target.status = body.status;
                if (typeof body.content === 'string') target.content = body.content;
                return json({ comment: target });
            }
            if (body.op === 'deleteById') {
                const index = list.findIndex(c => c.id === body.id);
                if (index !== -1) list.splice(index, 1);
                return json({ success: index !== -1 });
            }
            return json({ comments: list });
        }
    };
    return { stub, byUrl };
};

const makeEnv = ({ commentsStub, workRows }) => ({
    BOT_TOKEN: 'test-bot',
    CHAT_ID,
    TELEGRAM_SECRET_TOKEN: TELEGRAM_SECRET,
    CREATOR_BOT_TOKEN: 'creator-bot',
    CREATOR_BOT_WEBHOOK_SECRET: 'creator-secret',
    PANEL_TOKEN,
    SUPABASE_URL: 'https://supa.test',
    SUPABASE_ANON_KEY: 'anon',
    SUPABASE_SERVICE_KEY: 'service',
    ASB_DATA: makeKV(),
    COMMENTS_DO: {
        idFromName(name) { return name; },
        get() { return commentsStub; }
    },
    ARTICLE_STATS_DO: {
        idFromName(name) { return name; },
        get() { return { async fetch() { return json({}); } }; }
    }
});

const makeFetch = ({ workRows, workLookup, access, counters }) => async (input, init = {}) => {
    const raw = String(input);
    if (raw.startsWith('https://api.telegram.org/')) return json({ ok: true, result: {} });
    const parsed = new URL(raw);
    if (parsed.pathname === '/rest/v1/work_creators') {
        counters.workLookups += 1;
        if (workLookup === 'fail') return json({ message: 'lookup failed' }, 500);
        if (workLookup === 'first-ok-then-fail' && counters.workLookups > 1) {
            return json({ message: 'lookup failed' }, 500);
        }
        const filter = parsed.searchParams.get('url') || '';
        const wanted = filter.startsWith('eq.') ? filter.slice(3) : filter;
        return json(workRows.filter(row => row.url === wanted));
    }
    if (parsed.pathname === '/rest/v1/creator_bot_access') return json([access]);
    if (parsed.pathname === '/rest/v1/creators') return json([]);
    if (parsed.pathname === '/rest/v1/push_prefs') return json([]);
    if (parsed.pathname === '/rest/v1/push_subscriptions') return json([]);
    return json([]);
};

const requestFor = (lane, comments) => {
    const first = comments[0] || {};
    const code = `${codeLabel()} comment:${WORK_URL}:`;
    if (lane === 'comment-approved') {
        const update = {
            callback_query: {
                id: 'cq-1',
                data: `A_${first.id}`,
                message: { message_id: 11, chat: { id: CHAT_ID }, text: `${code}${first.id}` },
                from: { id: 1 }
            }
        };
        return {
            url: 'https://www.asbpub.ir/webhook/telegram',
            headers: { 'X-Telegram-Bot-Api-Secret-Token': TELEGRAM_SECRET },
            body: update
        };
    }
    if (lane === 'reader-reply') {
        const reply = comments.find(c => c.parent_id);
        const update = {
            callback_query: {
                id: 'cq-2',
                data: `A_${reply.id}`,
                message: { message_id: 12, chat: { id: CHAT_ID }, text: `${code}${reply.id}` },
                from: { id: 1 }
            }
        };
        return {
            url: 'https://www.asbpub.ir/webhook/telegram',
            headers: { 'X-Telegram-Bot-Api-Secret-Token': TELEGRAM_SECRET },
            body: update
        };
    }
    if (lane === 'panel-reply') {
        return {
            url: 'https://www.asbpub.ir/api/creator/reply',
            headers: { 'X-Panel-Token': PANEL_TOKEN, 'Content-Type': 'application/json' },
            body: {
                url: WORK_URL,
                parent_id: first.id,
                content: MARKER,
                creator_name: 'Sample Creator',
                telegram_user_id: String(CREATOR_ID)
            }
        };
    }
    if (lane === 'creator-private') {
        const update = {
            message: {
                message_id: 13,
                text: `/reply ${MARKER}`,
                chat: { id: CREATOR_ID, type: 'private' },
                from: { id: CREATOR_ID },
                reply_to_message: {
                    text: `${code}${first.id}`,
                    from: { is_bot: true }
                }
            }
        };
        return {
            url: 'https://www.asbpub.ir/webhook/telegram',
            headers: { 'X-Telegram-Bot-Api-Secret-Token': TELEGRAM_SECRET },
            body: update
        };
    }
    if (lane === 'office-reply') {
        const update = {
            message: {
                message_id: 14,
                text: `/admin ${MARKER}`,
                chat: { id: Number(CHAT_ID) },
                from: { id: 1 },
                reply_to_message: {
                    text: `${code}${first.id}`,
                    from: { is_bot: true }
                }
            }
        };
        return {
            url: 'https://www.asbpub.ir/webhook/telegram',
            headers: { 'X-Telegram-Bot-Api-Secret-Token': TELEGRAM_SECRET },
            body: update
        };
    }
    throw new Error('unknown lane: ' + lane);
};

const runLane = async (lane, options = {}) => {
    const workLookup = options.workLookup || 'ok';
    const workRows = options.workRows || [{
        url: WORK_URL,
        slug: 'push-privacy-sample',
        title: WORK_TITLE,
        author: 'Sample Creator',
        translator: null,
        editor: null
    }];
    const access = options.access || {
        creator_name: 'Sample Creator',
        role: 'author',
        telegram_user_id: CREATOR_ID,
        enabled: true
    };
    const counters = { workLookups: 0 };
    const comments = (options.comments || [{ id: 'p1', url: WORK_URL, name: 'Reader', content: MARKER, user_id: 'user-a', status: 'pending' }]);
    const commentsStore = makeCommentsStore(comments);
    const env = makeEnv({ commentsStub: commentsStore.stub, workRows });
    const loaded = loadWorker();
    const requestSpec = requestFor(lane, commentsStore.byUrl.get(WORK_URL));
    const ctxPromises = [];
    const ctx = { waitUntil(promise) { ctxPromises.push(promise); } };
    const originalFetch = globalThis.fetch;
    globalThis.fetch = makeFetch({ workRows, workLookup, access, counters });
    try {
        const request = new Request(requestSpec.url, {
            method: 'POST',
            headers: requestSpec.headers,
            body: JSON.stringify(requestSpec.body)
        });
        const response = await loaded.worker.fetch(request, env, ctx);
        let index = 0;
        while (index < ctxPromises.length) {
            const batch = ctxPromises.slice(index);
            index = ctxPromises.length;
            await Promise.allSettled(batch);
        }
        return {
            response,
            status: response.status,
            pushCalls: loaded.pushCalls,
            workTitleForPush: loaded.workTitleForPush,
            env,
            counters,
            comments: commentsStore.byUrl.get(WORK_URL)
        };
    } finally {
        globalThis.fetch = originalFetch;
    }
};

const callWorkTitleForPush = async (pageUrl, options = {}) => {
    const workRows = options.workRows || [{
        url: WORK_URL,
        slug: 'push-privacy-sample',
        title: WORK_TITLE,
        author: 'Sample Creator',
        translator: null,
        editor: null
    }];
    const loaded = loadWorker();
    if (typeof loaded.workTitleForPush !== 'function') return { value: null, missing: true };
    const originalFetch = globalThis.fetch;
    const counters = { workLookups: 0 };
    globalThis.fetch = makeFetch({
        workRows,
        workLookup: options.workLookup || 'ok',
        access: { creator_name: 'Sample Creator', role: 'author', telegram_user_id: CREATOR_ID, enabled: true },
        counters
    });
    const env = makeEnv({ commentsStub: makeCommentsStore().stub, workRows });
    try {
        return { value: await loaded.workTitleForPush(env, pageUrl), missing: false };
    } finally {
        globalThis.fetch = originalFetch;
    }
};

module.exports = {
    WORK_URL,
    WORK_TITLE,
    MARKER,
    CHAT_ID,
    runLane,
    callWorkTitleForPush
};
