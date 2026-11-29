'use strict';

/* Option B tick: scoped overrides in 12-comments.css outrank the later-loading horizon group in 17 without !important. */

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const ROOT = path.join(__dirname, '..');
const comments = fs.readFileSync(path.join(ROOT, 'css', 'src', '12-comments.css'), 'utf8')
    .replace(/\/\*[\s\S]*?\*\//g, '');

const ruleBody = (selector) => {
    const rule = /([^{}]+)\{([^}]*)\}/g;
    let m;
    while ((m = rule.exec(comments))) {
        if (m[1].split(',').map((s) => s.trim()).includes(selector)) return m[2];
    }
    return null;
};

test('the author tick is a 32px ochre mark on cards and in the sheet', () => {
    for (const selector of ['.comment-preview .comment-header::after', '.sheet-message .comment-header::after']) {
        const body = ruleBody(selector);
        assert.ok(body, `${selector} override missing from 12-comments.css`);
        assert.match(body, /width:\s*2rem;/, `${selector} must stay 32px wide`);
        assert.match(body, /height:\s*2px;/, `${selector} must stay 2px tall`);
        assert.match(body, /inset-inline-start:\s*0;/, `${selector} must anchor to the inline start`);
        assert.match(body, /inset-inline-end:\s*auto;/, `${selector} must not stretch to the inline end`);
        assert.match(body, /bottom:\s*-0\.45rem;/, `${selector} must sit below the header box`);
        assert.match(body, /opacity:\s*0\.55;/, `${selector} must stay quiet at 0.55`);
        assert.match(body, /background:\s*var\(--clr-ochre\);/, `${selector} must wear the site ochre`);
        assert.doesNotMatch(body, /!important/, `${selector} must win on specificity, not force`);
    }
});

test('the sheet header leaves 4.8px between the tick and the body', () => {
    const body = ruleBody('.sheet-message .comment-header');
    assert.ok(body, '.sheet-message .comment-header margin rule missing from 12-comments.css');
    assert.match(body, /margin-bottom:\s*0\.75rem;/);
});

test('the card header keeps the tick clear of the preview body', () => {
    const body = ruleBody('.comment-preview .comment-header');
    assert.ok(body, '.comment-preview .comment-header margin rule missing from 12-comments.css');
    assert.match(body, /margin-bottom:\s*0\.9rem;/);
});
