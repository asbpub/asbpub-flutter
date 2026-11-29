'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const TEMPLATES = path.join(__dirname, '..', 'templates');
const FOOTER = path.join(TEMPLATES, '_footer.html');
const OTP_CSS = path.join(__dirname, '..', 'css', 'src', '33-prelaunch-otp.css');
const PHONE_CSS = path.join(__dirname, '..', 'css', 'src', '34-phone-login.css');

const read = (file) => fs.readFileSync(file, 'utf8');

const ruleBody = (text, selector) => {
    const escaped = selector.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
    const match = text.match(new RegExp(`(?:^|[\\s}])${escaped}\\s*\\{([^}]*)\\}`));
    assert.ok(match, `missing rule: ${selector}`);
    return match[1];
};

const IDS = [
    'auth-tabs', 'auth-tab-email', 'auth-tab-phone', 'auth-phone-input',
    'otp-resend-btn', 'magic-link-form', 'otp-verify-form', 'auth-otp-input',
    'otp-grid', 'auth-status-msg'
];

const countId = (text, id) => (text.match(new RegExp(`id="${id}"`, 'g')) || []).length;

test('the shared footer defines every auth id exactly once', () => {
    const footer = read(FOOTER);
    for (const id of IDS) {
        assert.equal(countId(footer, id), 1, id);
    }
});

test('the real OTP grid defaults to six digits and draws six boxes over one input', () => {
    const footer = read(FOOTER);
    const gridTag = footer.match(/<div[^>]*id="otp-grid"[^>]*>/);
    assert.ok(gridTag);
    assert.match(gridTag[0], /data-otp-length="6"/);
    assert.equal((footer.match(/class="otp-box"/g) || []).length, 6);
    const inputTag = footer.match(/<input[^>]*id="auth-otp-input"[^>]*>/);
    assert.ok(inputTag);
    assert.match(inputTag[0], /type="text"/);
    assert.match(inputTag[0], /autocomplete="one-time-code"/);
});

test('the OTP grid keeps six boxes in one row on a phone', () => {
    const css = read(OTP_CSS);
    /* One flex row, not a wrapping grid: the six boxes stay on a single line. */
    const boxes = ruleBody(css, '.otp-boxes');
    assert.match(boxes, /display:\s*flex/);
    /* A box may shrink below its preferred width so all six fit a 320px phone. */
    const box = ruleBody(css, '.otp-box');
    assert.match(box, /min-width:\s*0/);

    const mobileStart = css.indexOf('@media (max-width: 520px)');
    assert.notEqual(mobileStart, -1, 'no mobile breakpoint for the OTP grid');
    const mobileBoxesStart = css.indexOf('.otp-boxes', mobileStart);
    assert.notEqual(mobileBoxesStart, -1, 'no .otp-boxes rule inside the mobile breakpoint');
    const open = css.indexOf('{', mobileBoxesStart);
    const close = css.indexOf('}', open);
    const mobileBoxes = css.slice(open + 1, close);
    assert.match(mobileBoxes, /gap:\s*8px/);
});

test('an empty phone field renders its Persian placeholder right to left', () => {
    const body = ruleBody(read(PHONE_CSS), '.auth-phone-input:placeholder-shown');
    assert.match(body, /direction:\s*rtl/);
    assert.match(body, /text-align:\s*right/);
});

test('a typed phone number keeps the field left to right', () => {
    const footer = read(FOOTER);
    const tag = footer.match(/<input[^>]*id="auth-phone-input"[^>]*>/);
    assert.ok(tag);
    assert.match(tag[0], /dir="ltr"/);

    const body = ruleBody(read(PHONE_CSS), '.auth-phone-input');
    assert.match(body, /direction:\s*ltr/);
    assert.match(body, /text-align:\s*left/);
});

test('the phone flag is in the footer and every footer include is before main.js', () => {
    const footer = read(FOOTER);
    const flag = 'window.ASB_PHONE_LOGIN = true;';
    const flagIndex = footer.indexOf(flag);
    assert.notEqual(flagIndex, -1);

    /* The footer is a partial and does not load main.js itself; the page
       template includes it ahead of the main.js tag. Check both layouts. */
    const footerMainIndex = footer.indexOf('js/main.js');
    if (footerMainIndex !== -1) assert.ok(flagIndex < footerMainIndex);

    const pages = fs.readdirSync(TEMPLATES)
        .filter((name) => name.endsWith('.html') && name !== '_footer.html');
    const checked = [];
    for (const page of pages) {
        const text = read(path.join(TEMPLATES, page));
        const includeIndex = text.indexOf("{% include '_footer.html' %}");
        if (includeIndex === -1) continue;
        checked.push(page);
        const mainIndex = text.indexOf('js/main.js');
        assert.notEqual(
            mainIndex,
            -1,
            `${page} includes the footer but has no main.js; checked: ${checked.join(', ')}`
        );
        assert.ok(
            includeIndex < mainIndex,
            `footer include must precede main.js in ${page}; checked: ${checked.join(', ')}`
        );
    }
    assert.ok(checked.length > 0, 'no page template includes the footer');
});

test('the phone tab starts unfocusable and the tab row starts hidden in markup', () => {
    const footer = read(FOOTER);
    const tabsTag = footer.match(/<div[^>]*id="auth-tabs"[^>]*>/);
    const phoneTabTag = footer.match(/<button[^>]*id="auth-tab-phone"[^>]*>/);
    assert.ok(tabsTag);
    assert.ok(phoneTabTag);
    assert.match(tabsTag[0], /hidden-element/);
    assert.match(phoneTabTag[0], /tabindex="-1"/);
});

test('no page template defines its own copy of the shared auth ids', () => {
    const pages = fs.readdirSync(TEMPLATES)
        .filter((name) => name.endsWith('.html') && name !== '_footer.html');
    for (const page of pages) {
        const text = read(path.join(TEMPLATES, page));
        for (const id of IDS) {
            assert.equal(countId(text, id), 0, `${page}: ${id}`);
        }
    }
});
