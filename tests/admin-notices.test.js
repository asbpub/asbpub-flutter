'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const path = require('node:path');
const { pathToFileURL } = require('node:url');

const MODULE_URL = pathToFileURL(
    path.join(__dirname, '..', 'asb-backend', 'src', 'admin-notices.mjs')
).href;

const clockOf = () => '۱۲:۳۴:۵۶';
const dayOf = () => '۱۴۰۵/۰۸/۰۴';

test('a deletion notice carries only the clock and the calendar', async () => {
    const { renderAdminNotice } = await import(MODULE_URL);
    const text = renderAdminNotice({
        kind: 'account_deleted',
        created_at: '2026-10-26T09:04:56Z',
        email: 'reader@example.com',
        old_name: 'نام قدیمی',
        new_name: 'نام تازه'
    }, clockOf, dayOf);

    assert.equal(
        text,
        '🗑 <b>حذف حساب کاربری</b>\n\n🕒 ساعت: ۱۲:۳۴:۵۶\n📅 تاریخ: ۱۴۰۵/۰۸/۰۴'
    );
    assert.ok(!text.includes('reader@example.com'));
    assert.ok(!text.includes('نام قدیمی'));
    assert.ok(!text.includes('نام تازه'));
    assert.ok(!text.includes('📧'));
});

test('a rename notice carries both names but never an email', async () => {
    const { renderAdminNotice } = await import(MODULE_URL);
    const text = renderAdminNotice({
        kind: 'name_changed',
        created_at: '2026-10-26T09:04:56Z',
        email: 'reader@example.com',
        old_name: 'کاربر نخست',
        new_name: 'کاربر تازه'
    }, clockOf, dayOf);

    assert.equal(
        text,
        '✏️ <b>کاربری تغییر نام داد</b>\n\n' +
        '👤 نام قدیمی: کاربر نخست\n' +
        '🆕 نام جدید: <b>کاربر تازه</b>\n' +
        '🕒 ساعت: ۱۲:۳۴:۵۶\n📅 تاریخ: ۱۴۰۵/۰۸/۰۴'
    );
    assert.ok(!text.includes('reader@example.com'));
    assert.ok(!text.includes('📧'));
});

test('null names become a dash, not an empty label', async () => {
    const { renderAdminNotice } = await import(MODULE_URL);
    const text = renderAdminNotice({
        kind: 'name_changed',
        created_at: '2026-10-26T09:04:56Z',
        email: null,
        old_name: null,
        new_name: null
    }, clockOf, dayOf);

    assert.equal(
        text,
        '✏️ <b>کاربری تغییر نام داد</b>\n\n' +
        '👤 نام قدیمی: —\n' +
        '🆕 نام جدید: <b>—</b>\n' +
        '🕒 ساعت: ۱۲:۳۴:۵۶\n📅 تاریخ: ۱۴۰۵/۰۸/۰۴'
    );
});

test('names are escaped before they reach Telegram HTML', async () => {
    const { renderAdminNotice } = await import(MODULE_URL);
    const text = renderAdminNotice({
        kind: 'name_changed',
        created_at: '2026-10-26T09:04:56Z',
        old_name: '<b>قدیم</b>',
        new_name: 'تازه & بهتر'
    }, clockOf, dayOf);

    assert.ok(text.includes('&lt;b&gt;قدیم&lt;/b&gt;'));
    assert.ok(text.includes('تازه &amp; بهتر'));
    assert.ok(!text.includes('<b>قدیم</b>'));
});

test('an unknown kind renders nothing', async () => {
    const { renderAdminNotice } = await import(MODULE_URL);
    assert.equal(renderAdminNotice({ kind: 'something_else' }, clockOf, dayOf), '');
    assert.equal(renderAdminNotice(null, clockOf, dayOf), '');
});

test('twin renames pair on names and time, with null emails', async () => {
    const { isTwinRename } = await import(MODULE_URL);
    const first = {
        kind: 'name_changed',
        old_name: 'کاربر نخست',
        new_name: 'کاربر تازه',
        email: null,
        created_at: '2026-10-26T09:00:00Z'
    };
    const twin = {
        kind: 'name_changed',
        old_name: 'کاربر نخست',
        new_name: 'کاربر تازه',
        email: null,
        created_at: '2026-10-26T09:04:00Z'
    };

    assert.equal(isTwinRename(twin, [first]), true);
    assert.equal(isTwinRename(twin, []), false);
});

test('twin matching survives legacy rows whose emails disagree', async () => {
    const { isTwinRename } = await import(MODULE_URL);
    const first = {
        kind: 'name_changed',
        old_name: 'کاربر نخست',
        new_name: 'کاربر تازه',
        email: 'one@example.com',
        created_at: '2026-10-26T09:00:00Z'
    };
    const twin = {
        kind: 'name_changed',
        old_name: 'کاربر نخست',
        new_name: 'کاربر تازه',
        email: 'two@example.com',
        created_at: '2026-10-26T09:04:00Z'
    };

    assert.equal(isTwinRename(twin, [first]), true);
});

test('a rename outside the five-minute window is not a twin', async () => {
    const { isTwinRename } = await import(MODULE_URL);
    const first = {
        kind: 'name_changed',
        old_name: 'کاربر نخست',
        new_name: 'کاربر تازه',
        created_at: '2026-10-26T09:00:00Z'
    };
    const later = {
        kind: 'name_changed',
        old_name: 'کاربر نخست',
        new_name: 'کاربر تازه',
        created_at: '2026-10-26T09:06:00Z'
    };

    assert.equal(isTwinRename(later, [first]), false);
});

test('different names or a different kind are not twins', async () => {
    const { isTwinRename } = await import(MODULE_URL);
    const first = {
        kind: 'name_changed',
        old_name: 'کاربر نخست',
        new_name: 'کاربر تازه',
        created_at: '2026-10-26T09:00:00Z'
    };

    assert.equal(isTwinRename({
        kind: 'name_changed',
        old_name: 'کاربر دیگر',
        new_name: 'کاربر تازه',
        created_at: '2026-10-26T09:01:00Z'
    }, [first]), false);

    assert.equal(isTwinRename({
        kind: 'account_deleted',
        old_name: 'کاربر نخست',
        new_name: 'کاربر تازه',
        created_at: '2026-10-26T09:01:00Z'
    }, [first]), false);
});
