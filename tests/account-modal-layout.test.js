'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const ROOT = path.join(__dirname, '..');
// The sources are CRLF on Windows; one newline shape keeps every slice below
// readable and the selectors spelled normally.
const read = (rel) => fs.readFileSync(path.join(ROOT, rel), 'utf8').replace(/\r\n/g, '\n');

const PROFILE_CSS = 'css/src/35-profile.css';
const GIFT_CSS = 'css/src/40-gift.css';
const TEMPLATE = 'templates/profile_template.html';

const BOX = '#edit-profile-modal .auth-modal-box:has(.auth-modal-body)';

const ruleBlock = (css, selector) => {
    const start = css.indexOf(selector);
    assert.notEqual(start, -1, `selector not found: ${selector}`);
    const open = css.indexOf('{', start);
    const close = css.indexOf('}', open);
    assert.notEqual(open, -1, `opening brace not found: ${selector}`);
    assert.notEqual(close, -1, `closing brace not found: ${selector}`);
    return css.slice(open + 1, close);
};

const modalMarkup = () => {
    const html = read(TEMPLATE);
    const start = html.indexOf('<!-- --- START: Account Information Modal --- -->');
    const end = html.indexOf('<!-- --- END: Account Information Modal --- -->');
    assert.notEqual(start, -1, 'account modal start marker missing');
    assert.notEqual(end, -1, 'account modal end marker missing');
    return html.slice(start, end);
};

// Two consecutive max-height lines: the first one any browser understands, the
// second the dynamic viewport. A single dvh declaration leaves the dialog
// uncapped wherever dvh is unsupported.
const capped = (block) =>
    assert.match(
        block,
        /max-height:\s*calc\(100vh - (\d+)px\);\n\s*max-height:\s*calc\(100dvh - (\d+)px\);/,
        'expected a vh fallback immediately followed by the same dvh cap'
    );

test('the account modal is split into a fixed head and a scrolling body', () => {
    const modal = modalMarkup();
    const head = modal.indexOf('<div class="auth-modal-head">');
    const body = modal.indexOf('<div class="auth-modal-body">');
    assert.notEqual(head, -1, 'no .auth-modal-head in the account modal');
    assert.notEqual(body, -1, 'no .auth-modal-body in the account modal');
    assert.ok(head < body, 'the head must come before the body');
    assert.ok(modal.indexOf('</div>', head) < body, 'the head is not closed before the body opens');

    const close = modal.indexOf('id="close-profile-modal"');
    const title = modal.indexOf('id="account-modal-title"');
    assert.ok(close > head && close < body, 'the close button is not in the head');
    assert.ok(title > head && title < body, 'the title is not in the head');
});

test('every account field stays inside the body so it can scroll to the reader', () => {
    const modal = modalMarkup();
    const body = modal.indexOf('<div class="auth-modal-body">');
    for (const id of [
        'profile-name-input',
        'save-profile-name-btn',
        'profile-modal-msg',
        'profile-email-section',
        'profile-email-otp',
        'profile-phone-section',
        'profile-phone-otp'
    ]) {
        assert.ok(modal.indexOf(`id="${id}"`) > body, `${id} is outside the scrolling body`);
    }
});

test('the account modal keeps the shared auth shell classes instead of inventing new ones', () => {
    const modal = modalMarkup();
    assert.match(modal, /<div id="edit-profile-modal" class="auth-modal-overlay"/);
    assert.match(modal, /<div class="auth-modal-box" role="dialog"/);
    assert.match(modal, /class="auth-modal-title"/);
    assert.match(modal, /class="btn-icon close-modal-btn"/);
});

test('the account modal box is a capped flex column with overflow hidden', () => {
    const box = ruleBlock(read(PROFILE_CSS), BOX);
    assert.match(box, /display:\s*flex;/);
    assert.match(box, /flex-direction:\s*column;/);
    assert.match(box, /box-sizing:\s*border-box;/);
    assert.match(box, /margin:\s*auto;/);
    assert.match(box, /overflow:\s*hidden;/);
    assert.doesNotMatch(box, /\n\s*height:/, 'a fixed height would stretch a short dialog');
    capped(box);
});

test('the head is pinned and the body is the only thing that scrolls', () => {
    const css = read(PROFILE_CSS);
    assert.match(ruleBlock(css, '#edit-profile-modal .auth-modal-head'), /flex:\s*none;/);

    const body = ruleBlock(css, '#edit-profile-modal .auth-modal-body');
    assert.match(body, /min-height:\s*0;/);
    assert.match(body, /overflow-y:\s*auto;/);
    assert.match(body, /overscroll-behavior:\s*contain;/);
});

test('the account modal is a bottom sheet on phones, with the gift grip', () => {
    const css = read(PROFILE_CSS);
    assert.match(ruleBlock(css, '  #edit-profile-modal {'), /align-items:\s*flex-end;/);

    const sheet = ruleBlock(css, `  ${BOX} {`);
    assert.match(sheet, /width:\s*100%;/);
    assert.match(sheet, /max-width:\s*none;/);
    assert.match(sheet, /margin:\s*0;/);
    assert.match(sheet, /border-radius:\s*20px 20px 0 0;/);
    assert.match(sheet, /env\(safe-area-inset-bottom, 0px\)/);
    assert.match(sheet, /transform:\s*translateY\(100%\);/);
    capped(sheet);

    const open = ruleBlock(css, `  #edit-profile-modal.active .auth-modal-box:has(.auth-modal-body) {`);
    assert.match(open, /transform:\s*translateY\(0\);/);

    const grip = ruleBlock(css, `${BOX}::before`);
    assert.match(grip, /content:\s*'';/);
    assert.match(grip, /flex:\s*none;/);
    assert.match(grip, /align-self:\s*center;/);
    assert.match(grip, /width:\s*40px;/);
    assert.match(grip, /height:\s*4px;/);
    assert.match(grip, /border-radius:\s*999px;/);
    assert.match(grip, /background:\s*var\(--border-subtle\);/);
});

test('the account modal uses viewport caps the gift dialog already uses', () => {
    const css = read(PROFILE_CSS);
    const gift = read(GIFT_CSS);
    const values = [];
    for (const match of css.matchAll(/max-height:\s*calc\(100dvh - (\d+)px\);/g)) {
        values.push(match[1]);
    }
    assert.equal(values.length, 2, 'expected one desktop cap and one phone cap');
    for (const value of values) {
        assert.match(gift, new RegExp(`max-height: calc\\(100dvh - ${value}px\\);`), `${value}px is not a cap the gift dialog uses`);
    }
});

test('the dialog does not stack two opinions about the same gap', () => {
    const css = read(PROFILE_CSS);
    const foundation = read('css/src/02-foundation.css');
    const group = ruleBlock(css, '#edit-profile-modal .auth-modal-body .form-group');
    const shell = Number(ruleBlock(foundation, '.form-group').match(/margin-bottom:\s*([\d.]+)rem/)[1]);
    const here = Number(group.match(/margin-bottom:\s*([\d.]+)rem/)[1]);
    assert.ok(here < shell, `${here}rem is not smaller than the shell's ${shell}rem`);

    // The name field carried its own 15px under it on top of the group's, so
    // the gap between the field and «ذخیره» was three declarations wide.
    assert.match(ruleBlock(css, '#edit-profile-modal .auth-modal-body .profile-name-input'), /margin-bottom:\s*0;/);
});

test('an unwritten status line reserves no room', () => {
    const css = read(PROFILE_CSS);
    assert.match(
        ruleBlock(css, '#edit-profile-modal .auth-modal-body .auth-status-msg:empty'),
        /display:\s*none;/
    );
});

test('the new rules can only ever reach the account modal', () => {
    const css = read(PROFILE_CSS);
    const selectors = css
        .split('\n')
        .filter((line) => /\.auth-modal-(head|body)/.test(line) && !line.trim().startsWith('/*'))
        .map((line) => line.replace(/\s*\{.*$/, '').trim())
        .filter(Boolean);
    assert.ok(selectors.length >= 4, `expected the frame, the head, the body and the sheet, got ${selectors.length}`);
    for (const selector of selectors) {
        assert.ok(
            selector.includes('#edit-profile-modal'),
            `${selector} would restyle every auth modal on the site`
        );
    }
});
