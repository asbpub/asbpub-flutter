// Phone-only accounts: the office sees a number where an email is missing.
const test = require('node:test');
const assert = require('node:assert');
const fs = require('fs');
const path = require('path');
const read = (p) => fs.readFileSync(path.join(__dirname, '..', p), 'utf8');

test('contact form notice falls back to the phone line', () => {
    const w = read('asb-backend/src/index.js');
    assert.match(w, /const accountPhone = accountEmail \? "" : enforceLimit\(contactUser && contactUser\.phone, 20\)/);
    assert.match(w, /\$\{accountPhone \? `📱 شماره: <code>/);
});

test('billing help message names the phone when there is no email', () => {
    assert.match(read('js/src/16-premium-content-payments.js'), /\(!email && phone\) \? `شماره‌ی من: \$\{phone\}`/);
});

test('profile asks a phone-only reader to add an email for the newsletter', () => {
    assert.ok(read('templates/profile_template.html').includes('برای استفاده از خبرنامه لطفاً در قسمت اطلاعات حساب ایمیل خود را اضافه کنید.'));
});
