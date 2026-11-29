'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { makeHarness } = require('./auth-harness');

const open = (h) => h.el('global-auth-btn').fire('click');
const phoneTab = (h) => h.el('auth-tab-phone').fire('click');
const emailTab = (h) => h.el('auth-tab-email').fire('click');

const SAMPLE = 'Test notice sentence.';
const OWNER_NOTICE = 'اگر پیش\u200cتر با ایمیل عضو شده\u200cاید، از بخش ایمیل وارد شوید. ورود با شماره\u200cی همراه، حساب کاربری مجزایی می\u200cسازد.';

test('the owner notice constant renders on the active phone tab', () => {
    const h = makeHarness({ phoneLogin: true });
    assert.equal(h.evaluate('PHONE_TAB_NOTICE_TEXT'), OWNER_NOTICE);

    open(h);
    phoneTab(h);
    const notice = h.el('auth-phone-notice');
    assert.equal(notice.textContent, OWNER_NOTICE);
    assert.equal(notice.classList.contains('hidden-element'), false);
});

test('a non-empty notice renders exactly its text in the phone panel only', () => {
    const h = makeHarness({ phoneLogin: true });
    open(h);
    phoneTab(h);
    h.evaluate(`paintPhoneNotice(${JSON.stringify(SAMPLE)}, true)`);

    const notice = h.el('auth-phone-notice');
    assert.equal(notice.textContent, SAMPLE);
    assert.equal(notice.classList.contains('hidden-element'), false);

    emailTab(h);
    assert.equal(notice.classList.contains('hidden-element'), true);
});

test('flag off leaves the notice hidden and the phone tab unreachable', () => {
    const h = makeHarness({ phoneLogin: false });
    open(h);

    const notice = h.el('auth-phone-notice');
    assert.equal(notice.classList.contains('hidden-element'), true);
    assert.equal(h.el('auth-tab-phone').getAttribute('tabindex'), '-1');

    phoneTab(h);
    assert.equal(h.el('auth-phone-input').classList.contains('hidden-element'), true);
    assert.equal(notice.classList.contains('hidden-element'), true);
});

test('the email panel is unchanged and never shows the notice', () => {
    const h = makeHarness({ phoneLogin: true });
    h.evaluate(`paintPhoneNotice(${JSON.stringify(SAMPLE)}, true)`);
    open(h);

    assert.equal(h.el('auth-email-input').classList.contains('hidden-element'), false);
    assert.equal(h.el('auth-phone-input').classList.contains('hidden-element'), true);
    assert.equal(h.el('auth-phone-notice').classList.contains('hidden-element'), true);

    phoneTab(h);
    h.evaluate(`paintPhoneNotice(${JSON.stringify(SAMPLE)}, true)`);
    assert.equal(h.el('auth-email-input').classList.contains('hidden-element'), true);
    assert.equal(h.el('auth-phone-notice').classList.contains('hidden-element'), false);

    emailTab(h);
    assert.equal(h.el('auth-email-input').classList.contains('hidden-element'), false);
    assert.equal(h.el('auth-phone-notice').classList.contains('hidden-element'), true);
});
