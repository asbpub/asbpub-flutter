'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

const TEMPLATE = path.join(__dirname, '..', 'templates', 'profile_template.html');

const html = fs.readFileSync(TEMPLATE, 'utf8');
const BLOCK = html.match(/\/\* --- START: Profile identity rows --- \*\/([\s\S]*?)\/\* --- END: Profile identity rows --- \*\//);

const load = () => {
    assert.ok(BLOCK, 'the profile identity rows block is missing');
    const context = vm.createContext({});
    vm.runInContext(
        BLOCK[1]
        + '\n;globalThis.__identity = { profileIdentity, paintProfileIdentity };',
        context,
        { filename: 'profile-identity.js' }
    );
    return context.__identity;
};

const makeDoc = () => {
    const elements = {};
    for (const id of [
        'profile-phone-line', 'profile-display-phone',
        'profile-email-line', 'profile-display-email'
    ]) {
        elements[id] = { id, textContent: '', hidden: false };
    }
    return { elements, getElementById: (id) => elements[id] || null };
};

const PHONE = '+989121234567';
const LOCAL = '09121234567';
const PERSIAN = '۰۹۱۲۱۲۳۴۵۶۷';

test('a phone-only user gets a phone row and no email row', () => {
    const { profileIdentity, paintProfileIdentity } = load();
    const user = { phone: PHONE };

    const identity = profileIdentity(user);
    assert.equal(identity.phone, PERSIAN);
    assert.equal(identity.email, '');
    assert.equal(identity.showPhone, true);
    assert.equal(identity.showEmail, false);

    const doc = makeDoc();
    paintProfileIdentity(user, doc);
    assert.equal(doc.elements['profile-phone-line'].hidden, false);
    assert.equal(doc.elements['profile-email-line'].hidden, true);
    assert.equal(doc.elements['profile-display-phone'].textContent, PERSIAN);
    assert.equal(doc.elements['profile-display-email'].textContent, '');
});

test('an email-only user keeps the email row and hides the phone row', () => {
    const { profileIdentity, paintProfileIdentity } = load();
    const user = { email: 'reader@example.test' };

    const identity = profileIdentity(user);
    assert.equal(identity.phone, '');
    assert.equal(identity.email, 'reader@example.test');
    assert.equal(identity.showPhone, false);
    assert.equal(identity.showEmail, true);

    const doc = makeDoc();
    paintProfileIdentity(user, doc);
    assert.equal(doc.elements['profile-phone-line'].hidden, true);
    assert.equal(doc.elements['profile-email-line'].hidden, false);
    assert.equal(doc.elements['profile-display-email'].textContent, 'reader@example.test');
});

test('a user with both sees both rows, phone above email in the markup', () => {
    const { profileIdentity, paintProfileIdentity } = load();
    const user = { phone: PHONE, email: 'reader@example.test' };

    const identity = profileIdentity(user);
    assert.equal(identity.showPhone, true);
    assert.equal(identity.showEmail, true);

    const doc = makeDoc();
    paintProfileIdentity(user, doc);
    assert.equal(doc.elements['profile-phone-line'].hidden, false);
    assert.equal(doc.elements['profile-email-line'].hidden, false);

    const phoneIndex = html.indexOf('id="profile-phone-line"');
    const emailIndex = html.indexOf('id="profile-email-line"');
    assert.ok(phoneIndex !== -1 && emailIndex !== -1, 'both row ids exist');
    assert.ok(phoneIndex < emailIndex, 'the phone row comes before the email row');
});

test('a user with neither value gets no rows at all', () => {
    const { profileIdentity, paintProfileIdentity } = load();
    const doc = makeDoc();
    const identity = paintProfileIdentity({}, doc);

    assert.equal(identity.phone, '');
    assert.equal(identity.email, '');
    assert.equal(identity.showPhone, false);
    assert.equal(identity.showEmail, false);
    assert.equal(doc.elements['profile-phone-line'].hidden, true);
    assert.equal(doc.elements['profile-email-line'].hidden, true);
    assert.equal(doc.elements['profile-display-phone'].textContent, '');
    assert.equal(doc.elements['profile-display-email'].textContent, '');
});

test('the phone display is the local 0-prefixed number in Persian digits', () => {
    const { profileIdentity } = load();
    const identity = profileIdentity({ phone: PHONE });

    assert.equal(identity.phone, PERSIAN);
    assert.equal(identity.phone.length, 11);
    assert.match(identity.phone, /^۰۹[۰-۹]{9}$/);
    assert.equal(/[0-9]/.test(identity.phone), false);

    assert.equal(profileIdentity({ phone: LOCAL }).phone, PERSIAN);
    assert.equal(profileIdentity({ phone: '+1 555 010 9999' }).showPhone, false);
});

test('the phone value is wrapped for left-to-right display', () => {
    const tag = html.match(/<bdi[^>]*id="profile-display-phone"[^>]*>/);
    assert.ok(tag, 'the phone bdi exists');
    assert.match(tag[0], /dir="ltr"/);
});
