'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { makeHarness } = require('./auth-harness');

/* The helper's contract is deliberately string-in/string-out: a canonical
   +98 number, or '' for anything that is not an Iranian mobile. */
const normalize = (h, raw) => h.evaluate(
    `typeof normalizeIranMobile === 'function' ? normalizeIranMobile(${JSON.stringify(raw)}) : undefined`
);

const CANONICAL = '+989121234567';

const accepted = [
    ['local number with trunk prefix', '09121234567'],
    ['local number without trunk prefix', '9121234567'],
    ['international form with plus', '+989121234567'],
    ['international form with double zero', '00989121234567'],
    ['bare country code', '989121234567'],
    ['Persian digits', '۰۹۱۲۱۲۳۴۵۶۷'],
    ['Arabic-Indic digits', '٠٩١٢١٢٣٤٥٦٧'],
    ['spaces as separators', '0912 123 4567'],
    ['hyphens as separators', '0912-123-4567'],
    ['parentheses and dots as separators', '(0912) 123.4567'],
    ['surrounding whitespace', '  +98 912 123 4567  ']
];

const rejected = [
    ['empty string', ''],
    ['whitespace only', '   '],
    ['Tehran landline', '02123456789'],
    ['local number one digit short', '0912123456'],
    ['local number one digit long', '091212345678'],
    ['international landline', '+982123456789'],
    ['international number one digit short', '+98912123456'],
    ['international number one digit long', '+9891212345678'],
    ['international form with a trunk prefix after 98', '+9809121234567'],
    ['double-zero form with a trunk prefix after 98', '009809121234567'],
    ['another country code', '+971501234567'],
    ['letters mixed into the number', '0912abc4567'],
    ['bare country code with a short national number', '98912123456'],
    ['bare 99 prefix that is not 98', '99121234567']
];

for (const [name, input] of accepted) {
    test(`normalises ${name}`, () => {
        const h = makeHarness();
        assert.equal(normalize(h, input), CANONICAL);
    });
}

for (const [name, input] of rejected) {
    test(`rejects ${name}`, () => {
        const h = makeHarness();
        assert.equal(normalize(h, input), '');
    });
}

test('normalisation is idempotent', () => {
    const h = makeHarness();
    const once = normalize(h, '09121234567');
    assert.equal(once, CANONICAL);
    assert.equal(normalize(h, once), once);
});

test('invisible direction marks are stripped and the number is accepted', () => {
    const h = makeHarness();
    const marked = '\uFEFF'
        + '\u200E0912'
        + '\u200F123'
        + '\u202A4567'
        + '\u202B'
        + '\u202C'
        + '\u200B'
        + '\u200C';
    assert.equal(normalize(h, marked), CANONICAL);
});

test('non-string input returns an empty string and never throws', () => {
    const h = makeHarness();
    for (const value of [null, undefined, 9121234567, {}, []]) {
        assert.equal(
            h.evaluate(`normalizeIranMobile(${JSON.stringify(value)})`),
            ''
        );
    }
});

test('a national number after 98 that does not start with 9 is rejected', () => {
    const h = makeHarness();
    assert.equal(normalize(h, '+988121234567'), '');
});

