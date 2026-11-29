'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { registerHooks } = require('node:module');
const { pathToFileURL } = require('node:url');

const WORKER = path.join(__dirname, '..', 'asb-backend', 'src', 'index.js');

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

const RAW_URL = '/main/short-story/single/quim-monz\u00f3/dos-ramos-de-rosas';
const ENCODED_URL = '/main/short-story/single/quim-monz%C3%B3/dos-ramos-de-rosas';
const CREATOR = '\u0622\u0631\u0645\u0627\u0646 \u0627\u0645\u06cc\u0646';
const PANEL_TOKEN = 'panel-token-for-tests';

const loadWorker = () => import(pathToFileURL(WORKER).href);

function commentStub() {
    return {
        idFromName: (name) => name,
        get: () => ({
            fetch: async (input, init = {}) => {
                const body = JSON.parse(init.body || '{}');
                if (body.op === 'list') {
                    return new Response(JSON.stringify({ comments: [{ id: '1718', name: 'مریم', content: 'سؤال' }] }), {
                        status: 200,
                        headers: { 'Content-Type': 'application/json' }
                    });
                }
                return new Response(JSON.stringify({ ok: true }), {
                    status: 200,
                    headers: { 'Content-Type': 'application/json' }
                });
            }
        })
    };
}

/* The table stores the path exactly as build.py read it from the markdown,
   which for a non-ASCII slug is the raw letter. The worker asks with
   encodeURIComponent applied, so the stub decodes once like PostgREST does. */
function installFetch(tableRows) {
    const calls = [];
    const previous = globalThis.fetch;
    globalThis.fetch = async (input, init = {}) => {
        const url = String(input);
        calls.push(url);
        if (url.includes('/rest/v1/work_creators?')) {
            const wanted = (new URL(url).searchParams.get('url') || '').replace(/^eq\./, '');
            const rows = tableRows.filter((row) => row.url === wanted);
            return new Response(JSON.stringify(rows), {
                status: 200,
                headers: { 'Content-Type': 'application/json' }
            });
        }
        return new Response('{}', { status: 200, headers: { 'Content-Type': 'application/json' } });
    };
    return { calls, restore: () => { globalThis.fetch = previous; } };
}

async function postReply(worker, body) {
    const req = new Request('https://worker.test/api/creator/reply', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', 'X-Panel-Token': PANEL_TOKEN },
        body: JSON.stringify(body)
    });
    const env = {
        PANEL_TOKEN,
        BOT_TOKEN: 'bot-token-for-tests',
        CHAT_ID: '-1001234567890',
        SUPABASE_URL: 'https://supabase.test',
        SUPABASE_SERVICE_KEY: 'service-key-for-tests',
        ASB_DATA: { get: async () => null, put: async () => {}, delete: async () => {} },
        COMMENTS_DO: commentStub()
    };
    const res = await worker.fetch(req, env, { waitUntil() {} });
    return { status: res.status, body: await res.json() };
}

const ROWS = [{ url: RAW_URL, title: 'دو دسته‌گل رز', author: 'کیم مونزو', translator: CREATOR }];

test('a reply under a plain ASCII path still resolves its work', async () => {
    const worker = (await loadWorker()).default;
    const world = installFetch([{ url: '/main/magazine/rahgozar', title: 'رهگذر', author: CREATOR, translator: '' }]);
    try {
        const out = await postReply(worker, {
            url: '/main/magazine/rahgozar',
            parent_id: '1718',
            creator_name: CREATOR,
            content: 'پاسخ آزمایشی'
        });
        assert.equal(out.status, 200);
        assert.ok(out.body.id);
    } finally {
        world.restore();
    }
});

test('a reply under a non-ASCII path resolves the work stored raw', async () => {
    const worker = (await loadWorker()).default;
    const world = installFetch(ROWS);
    try {
        const out = await postReply(worker, {
            url: RAW_URL,
            parent_id: '1718',
            creator_name: CREATOR,
            content: 'پاسخ آزمایشی'
        });
        assert.equal(out.status, 200);
    } finally {
        world.restore();
    }
});

test('the percent-encoded spelling a request carries still finds the work', async () => {
    const worker = (await loadWorker()).default;
    const world = installFetch(ROWS);
    try {
        const out = await postReply(worker, {
            url: ENCODED_URL,
            parent_id: '1718',
            creator_name: CREATOR,
            content: 'پاسخ آزمایشی'
        });
        assert.equal(out.status, 200);
        assert.ok(out.body.id);
    } finally {
        world.restore();
    }
});

test('the ownership check still refuses a name that is not beside the work', async () => {
    const worker = (await loadWorker()).default;
    const world = installFetch(ROWS);
    try {
        const out = await postReply(worker, {
            url: ENCODED_URL,
            parent_id: '1718',
            creator_name: 'کسی دیگر',
            content: 'پاسخ آزمایشی'
        });
        assert.equal(out.status, 403);
        assert.match(out.body.error, /فهرست آثار شما/);
    } finally {
        world.restore();
    }
});

test('workByUrl asks with both spellings, raw first', () => {
    const src = fs.readFileSync(WORKER, 'utf8');
    const fn = src.slice(src.indexOf('async function workByUrl'), src.indexOf('/* The gate.'));
    assert.match(fn, /decodeURIComponent\(workUrl\)/);
    assert.match(fn, /encodeURIComponent\(candidate\)/);
});
