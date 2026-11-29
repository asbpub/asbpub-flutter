'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { pathToFileURL } = require('node:url');

const WORKER = path.join(__dirname, '..', 'asb-backend', 'src', 'index.js');
const NOTICES_URL = pathToFileURL(
    path.join(__dirname, '..', 'asb-backend', 'src', 'admin-notices.mjs')
).href;

const SECRET = 'test-hook-secret';
const ENV = {
    HOOK_SECRET: SECRET,
    BOT_TOKEN: 'test-bot',
    CHAT_ID: '-200',
    NOTICE_CHAT_ID: '-100',
    SUPABASE_URL: 'https://supabase.test',
    SUPABASE_SERVICE_KEY: 'service-key',
    ASB_DATA: {
        async get() { return null; },
        async put() { },
        async delete() { }
    }
};

const loadWorker = async () => {
    const { renderAdminNotice, isTwinRename, isFirstNamingRename } = await import(NOTICES_URL);
    const src = fs.readFileSync(WORKER, 'utf8')
        .replace(/^import .*$/gm, '')
        .replace(/export class /g, 'class ')
        .replace('export default {', 'const worker = {');
    const factory = new Function(
        'DurableObject', 'renderAdminNotice', 'isTwinRename', 'isFirstNamingRename',
        src + '\nreturn worker;'
    );
    return factory(class { }, renderAdminNotice, isTwinRename, isFirstNamingRename);
};

const makeCtx = () => {
    const pending = [];
    return { pending, waitUntil: (promise) => pending.push(promise) };
};

const callNewUserHook = async (worker, body) => {
    const sends = [];
    const original = globalThis.fetch;
    globalThis.fetch = async (input, init = {}) => {
        const url = String(input);
        if (url.includes('api.telegram.org')) {
            sends.push(JSON.parse(init.body));
            return new Response(JSON.stringify({ ok: true }), { status: 200 });
        }
        return new Response('{}', { status: 200 });
    };
    try {
        const ctx = makeCtx();
        const response = await worker.fetch(new Request('https://asbpub.test/api/hooks/new-user', {
            method: 'POST',
            headers: { 'X-Asb-Hook-Secret': SECRET, 'Content-Type': 'application/json' },
            body: JSON.stringify(body)
        }), ENV, ctx);
        await Promise.all(ctx.pending);
        assert.equal(response.status, 200);
    } finally {
        globalThis.fetch = original;
    }
    return sends;
};

const callDrain = async (worker, rows) => {
    const sends = [];
    const patches = [];
    const original = globalThis.fetch;
    globalThis.fetch = async (input, init = {}) => {
        const url = String(input);
        const method = String(init.method || 'GET').toUpperCase();
        if (url.includes('/rest/v1/bot_admin_notices')) {
            if (method === 'PATCH') {
                patches.push({ url, body: JSON.parse(init.body) });
                return new Response('{}', { status: 200 });
            }
            if (url.includes('select=id')) {
                return new Response(JSON.stringify(rows.map((row) => ({ id: row.id }))), { status: 200 });
            }
            return new Response(JSON.stringify(rows), { status: 200 });
        }
        if (url.includes('api.telegram.org')) {
            sends.push(JSON.parse(init.body));
            return new Response(JSON.stringify({ ok: true }), { status: 200 });
        }
        return new Response('{}', { status: 200 });
    };
    try {
        const response = await worker.fetch(
            new Request(`https://asbpub.test/api/bot/admin-notices/drain?secret=${SECRET}`, { method: 'POST' }),
            ENV,
            makeCtx()
        );
        assert.equal(response.status, 200);
    } finally {
        globalThis.fetch = original;
    }
    return { sends, patches };
};

const clockOf = (t) => new Date(t).toLocaleTimeString('fa-IR', {
    timeZone: 'Asia/Tehran', hour12: false
});
const dayOf = (t) => new Date(t).toLocaleDateString('fa-IR', { timeZone: 'Asia/Tehran' });

test('the first-name hook omits the email line when the address is empty', async () => {
    const worker = await loadWorker();
    const sends = await callNewUserHook(worker, { kind: 'named', email: '', name: 'کاربر تازه' });

    assert.equal(sends.length, 1);
    assert.equal(
        sends[0].text,
        '✍️ <b>عضو تازه نامش را گذاشت</b>\n\n<b>نام:</b> کاربر تازه'
    );
    assert.ok(!sends[0].text.includes('ایمیل'));
});

test('the first-name hook keeps its exact text when an address exists', async () => {
    const worker = await loadWorker();
    const sends = await callNewUserHook(worker, {
        kind: 'named', email: 'reader@example.test', name: 'کاربر تازه'
    });

    assert.equal(sends.length, 1);
    assert.equal(
        sends[0].text,
        '✍️ <b>عضو تازه نامش را گذاشت</b>\n\n<b>نام:</b> کاربر تازه\n' +
        '<b>ایمیل:</b> <code>reader@example.test</code>'
    );
});

test('the signup hook keeps its text and gains no name line', async () => {
    const worker = await loadWorker();
    const sends = await callNewUserHook(worker, { kind: 'signup', email: 'reader@example.test' });

    assert.equal(sends.length, 1);
    assert.match(
        sends[0].text,
        /^🎉 <b>عضو تازه‌ی نشر اسب<\/b>\n\n<b>ایمیل:<\/b> <code>reader@example\.test<\/code>\n<b>تاریخ:<\/b> .+$/s
    );
    assert.ok(!sends[0].text.includes('نام:'));
});

test('a first naming is not sent as a rename and is marked handled', async () => {
    const worker = await loadWorker();
    const rows = [
        { id: 1, kind: 'name_changed', old_name: '', new_name: 'کاربر تازه', created_at: '2026-10-26T09:00:00Z' },
        { id: 2, kind: 'name_changed', old_name: null, new_name: 'کاربر تازه', created_at: '2026-10-26T09:01:00Z' },
        { id: 3, kind: 'name_changed', old_name: '   ', new_name: 'کاربر تازه', created_at: '2026-10-26T09:02:00Z' },
        { id: 4, kind: 'name_changed', old_name: '—', new_name: 'کاربر تازه', created_at: '2026-10-26T09:03:00Z' }
    ];

    const { sends, patches } = await callDrain(worker, rows);

    assert.equal(sends.length, 0);
    assert.equal(patches.length, 1);
    assert.match(patches[0].url, /bot_admin_notices\?id=in\.\(1,2,3,4\)/);
    assert.ok(patches[0].body.sent_at);
});

test('a genuine rename keeps its exact text', async () => {
    const worker = await loadWorker();
    const created = '2026-10-26T09:04:56Z';
    const rows = [{
        id: 10,
        kind: 'name_changed',
        old_name: 'کاربر نخست',
        new_name: 'کاربر تازه',
        created_at: created
    }];

    const { sends } = await callDrain(worker, rows);

    assert.equal(sends.length, 1);
    assert.equal(
        sends[0].text,
        '✏️ <b>کاربری تغییر نام داد</b>\n\n' +
        '👤 نام قدیمی: کاربر نخست\n' +
        '🆕 نام جدید: <b>کاربر تازه</b>\n' +
        `🕒 ساعت: ${clockOf(created)}\n📅 تاریخ: ${dayOf(created)}`
    );
});

test('a deletion notice keeps its exact text', async () => {
    const worker = await loadWorker();
    const created = '2026-10-26T09:04:56Z';
    const rows = [{ id: 20, kind: 'account_deleted', created_at: created }];

    const { sends } = await callDrain(worker, rows);

    assert.equal(sends.length, 1);
    assert.equal(
        sends[0].text,
        '🗑 <b>حذف حساب کاربری</b>\n\n' +
        `🕒 ساعت: ${clockOf(created)}\n📅 تاریخ: ${dayOf(created)}`
    );
});

test('a phone-only signup renders the local phone and no empty email line', async () => {
    const worker = await loadWorker();
    const sends = await callNewUserHook(worker, { kind: 'signup', email: '', phone: '989121234567' });

    assert.equal(sends.length, 1);
    assert.match(
        sends[0].text,
        /^🎉 <b>عضو تازه‌ی نشر اسب<\/b>\n\n<b>شماره‌ی همراه:<\/b> <code>09121234567<\/code>\n<b>تاریخ:<\/b> .+$/s
    );
    assert.ok(!sends[0].text.includes('ایمیل'));
    assert.ok(!sends[0].text.includes('<code></code>'));
});

test('a signup with both identities shows email before phone', async () => {
    const worker = await loadWorker();
    const sends = await callNewUserHook(worker, {
        kind: 'signup', email: 'reader@example.test', phone: '989121234567'
    });

    assert.equal(sends.length, 1);
    assert.match(
        sends[0].text,
        /^🎉 <b>عضو تازه‌ی نشر اسب<\/b>\n\n<b>ایمیل:<\/b> <code>reader@example\.test<\/code>\n<b>شماره‌ی همراه:<\/b> <code>09121234567<\/code>\n<b>تاریخ:<\/b> .+$/s
    );
});

test('the first-name hook carries the local phone and omits the email line', async () => {
    const worker = await loadWorker();
    const sends = await callNewUserHook(worker, {
        kind: 'named', email: '', phone: '989121234567', name: 'کاربر تازه'
    });

    assert.equal(sends.length, 1);
    assert.equal(
        sends[0].text,
        '✍️ <b>عضو تازه نامش را گذاشت</b>\n\n<b>نام:</b> کاربر تازه\n' +
        '<b>شماره‌ی همراه:</b> <code>09121234567</code>'
    );
    assert.ok(!sends[0].text.includes('ایمیل'));
});

test('a hook payload with no identity fields sends nothing', async () => {
    const worker = await loadWorker();
    const sends = await callNewUserHook(worker, { kind: 'signup' });

    assert.equal(sends.length, 0);
});

test('a wrong hook secret is rejected before Telegram', async () => {
    const worker = await loadWorker();
    const calls = [];
    const original = globalThis.fetch;
    globalThis.fetch = async (input) => {
        calls.push(String(input));
        return new Response('{}', { status: 200 });
    };
    try {
        const response = await worker.fetch(new Request('https://asbpub.test/api/hooks/new-user', {
            method: 'POST',
            headers: { 'X-Asb-Hook-Secret': 'wrong', 'Content-Type': 'application/json' },
            body: JSON.stringify({ kind: 'signup', phone: '989121234567' })
        }), ENV, makeCtx());
        assert.equal(response.status, 403);
    } finally {
        globalThis.fetch = original;
    }
    assert.equal(calls.filter((url) => url.includes('api.telegram.org')).length, 0);
});
