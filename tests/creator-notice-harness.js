'use strict';

const fs = require('node:fs');
const path = require('node:path');

const WORKER = path.join(__dirname, '..', 'asb-backend', 'src', 'index.js');

const WORK_URL = '/main/short-story/creator-notice-sample';
const WORK_TITLE = 'Creator Notice Sample Work';
const CHAT_ID = '9000';
const TELEGRAM_SECRET = 'telegram-test-secret';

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
        'DurableObject', 'renderAdminNotice', 'isTwinRename',
        src + `
const __pushCalls = [];
sendWebPushToUser = async (...args) => { __pushCalls.push(args); };
return {
    worker,
    pushCalls: __pushCalls,
    notifyCreatorsOfComment: typeof notifyCreatorsOfComment === 'function' ? notifyCreatorsOfComment : null,
    creatorUserIdsForRole: typeof creatorUserIdsForRole === 'function' ? creatorUserIdsForRole : null,
    replyParentContext: typeof replyParentContext === 'function' ? replyParentContext : null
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
                return json({ comment: target });
            }
            return json({ comments: list });
        }
    };
    return { stub, byUrl };
};

const makeEnv = ({ commentsStub }) => ({
    BOT_TOKEN: 'test-bot',
    CHAT_ID,
    TELEGRAM_SECRET_TOKEN: TELEGRAM_SECRET,
    CREATOR_BOT_TOKEN: 'creator-bot',
    PANEL_TOKEN: 'panel-test-token',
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

const defaultWorkRows = () => [{
    url: WORK_URL,
    slug: 'creator-notice-sample',
    title: WORK_TITLE,
    author: 'Sample Author',
    translator: 'Sample Translator',
    editor: null
}];

const makeFetch = ({ workRows, people, creatorAccounts, telegramSends }) => async (input, init = {}) => {
    const raw = String(input);
    const parsed = new URL(raw);
    if (parsed.hostname === 'api.telegram.org') {
        if (parsed.pathname.endsWith('/sendMessage') && init.body) {
            try { telegramSends.push(JSON.parse(init.body)); } catch (e) { /* not a send */ }
        }
        return json({ ok: true, result: {} });
    }
    if (parsed.pathname === '/rest/v1/work_creators') {
        const filter = parsed.searchParams.get('url') || '';
        const wanted = filter.startsWith('eq.') ? filter.slice(3) : filter;
        return json(workRows.filter(row => row.url === wanted));
    }
    if (parsed.pathname === '/rest/v1/creators') return json(people);
    if (parsed.pathname === '/rest/v1/creator_accounts') {
        const filter = parsed.searchParams.get('creator_name') || '';
        const wanted = filter.startsWith('eq.') ? filter.slice(3) : filter;
        return json(creatorAccounts.filter(row => row.creator_name === wanted));
    }
    if (parsed.pathname === '/rest/v1/creator_bot_access') return json([]);
    if (parsed.pathname === '/rest/v1/push_prefs') return json([]);
    if (parsed.pathname === '/rest/v1/push_subscriptions') return json([]);
    return json([]);
};

const withFetch = async (fetchImpl, run) => {
    const originalFetch = globalThis.fetch;
    globalThis.fetch = fetchImpl;
    try {
        return await run();
    } finally {
        globalThis.fetch = originalFetch;
    }
};

/* Drive the real office approval callback (A_<id>) for the reply comment, so
   the stage-2 web-push block runs exactly as it does in production. */
const runApproval = async (comments, options = {}) => {
    const workRows = options.workRows || defaultWorkRows();
    const people = options.people || [];
    const creatorAccounts = options.creatorAccounts || [];
    const telegramSends = [];
    const store = makeCommentsStore(comments);
    const env = makeEnv({ commentsStub: store.stub });
    const loaded = loadWorker();
    const target = comments.find(c => c.parent_id) || comments[0];
    const code = `کد: comment:${WORK_URL}:${target.id}`;
    const update = {
        callback_query: {
            id: 'cq-1',
            data: `A_${target.id}`,
            message: { message_id: 11, chat: { id: CHAT_ID }, text: code },
            from: { id: 1 }
        }
    };
    const ctxPromises = [];
    const ctx = { waitUntil(promise) { ctxPromises.push(promise); } };
    return withFetch(makeFetch({ workRows, people, creatorAccounts, telegramSends }), async () => {
        const request = new Request('https://www.asbpub.ir/webhook/telegram', {
            method: 'POST',
            headers: { 'X-Telegram-Bot-Api-Secret-Token': TELEGRAM_SECRET, 'Content-Type': 'application/json' },
            body: JSON.stringify(update)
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
            telegramSends,
            comments: store.byUrl.get(WORK_URL)
        };
    });
};

/* Call notifyCreatorsOfComment directly and capture the Telegram messages it
   sends to each matched creator. */
const callNotify = async (comment, options = {}) => {
    const workRows = options.workRows || defaultWorkRows();
    const people = options.people || [{ full_name: 'Sample Translator', telegram_user_id: 777 }];
    const creatorAccounts = options.creatorAccounts || [];
    const telegramSends = [];
    const store = makeCommentsStore(options.comments || []);
    const env = makeEnv({ commentsStub: store.stub });
    const loaded = loadWorker();
    return withFetch(makeFetch({ workRows, people, creatorAccounts, telegramSends }), async () => {
        await loaded.notifyCreatorsOfComment(env, WORK_URL, comment);
        return { telegramSends, pushCalls: loaded.pushCalls };
    });
};

const callReplyParentContext = (parent) => {
    const loaded = loadWorker();
    if (typeof loaded.replyParentContext !== 'function') return { missing: true, value: null };
    return { missing: false, value: loaded.replyParentContext(parent) };
};

const callCreatorUserIds = async (work, role, creatorAccounts = []) => {
    const loaded = loadWorker();
    if (typeof loaded.creatorUserIdsForRole !== 'function') return { missing: true, value: null };
    const env = makeEnv({ commentsStub: makeCommentsStore().stub });
    const value = await withFetch(
        makeFetch({ workRows: [], people: [], creatorAccounts, telegramSends: [] }),
        () => loaded.creatorUserIdsForRole(env, work, role)
    );
    return { missing: false, value };
};

module.exports = {
    WORK_URL,
    WORK_TITLE,
    CHAT_ID,
    runApproval,
    callNotify,
    callReplyParentContext,
    callCreatorUserIds
};