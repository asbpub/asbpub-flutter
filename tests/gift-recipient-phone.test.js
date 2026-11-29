// A gift can be addressed to a mobile number as well as an email.
const test = require('node:test');
const assert = require('node:assert');
const fs = require('fs');
const path = require('path');
const read = (p) => fs.readFileSync(path.join(__dirname, '..', p), 'utf8');
const w = read('asb-backend/src/index.js');
const tpl = read('templates/template.html');

test('migration 47 adds recipient_phone to gift_codes', () => {
    assert.match(read('supabase/migrations/47_gift_recipient_phone.sql'), /ADD COLUMN IF NOT EXISTS recipient_phone TEXT/);
});

test('the Worker normalizes a mobile into 98 and ten digits', () => {
    const src = w.slice(w.indexOf('const giftPhoneOf'), w.indexOf('};', w.indexOf('const giftPhoneOf')) + 2);
    const giftPhoneOf = new Function(src + '; return giftPhoneOf;')();
    assert.strictEqual(giftPhoneOf('0912 345 6789'), '989123456789');
    assert.strictEqual(giftPhoneOf('۰۹۱۲۳۴۵۶۷۸۹'), '989123456789');
    assert.strictEqual(giftPhoneOf('+989123456789'), '989123456789');
    assert.strictEqual(giftPhoneOf('reader@mail.com'), '');
});

test('the phone is kept with the intent, minted on the code and matched for waiting gifts', () => {
    assert.match(w, /recipientPhone: giftRecipientPhone \|\| ""/);
    assert.match(w, /recipient_phone: gift\.recipientPhone/);
    assert.match(w, /recipient_phone=eq\.\$\{encodeURIComponent\(giftPhoneOf\(giftsUser\.phone\)\)\}/);
    assert.match(w, /recipientPhoneAlreadyHolds\(slug, giftRecipientPhone\)/);
});

test('the gift box has one empty field for email or phone', () => {
    assert.match(tpl, /ایمیل یا شماره‌ی گیرنده \(اختیاری\)<\/label>\s*<input type="text" id="gift-recipient-email"[^>]*>/);
    assert.doesNotMatch(tpl, /id="gift-recipient-email"[^>]*placeholder/);
});

test('a phone gift sends one SMS through the configured template, never twice', () => {
    assert.match(w, /if \(gift && gift\.recipient_phone\) await sendGiftSms\(gift\)/);
    assert.match(w, /const once = `giftsms:\$\{gift\.code\}`/);
    assert.match(w, /parameters: \[\{ name: "SENDER", value: sender \}\]/);
    const toml = read('asb-backend/wrangler.toml');
    assert.match(toml, /SMS_GIFT_TEMPLATE_ID = "656053"/);
    assert.match(toml, /SMS_GIFT_NAME_MAX = "20"/);
});
