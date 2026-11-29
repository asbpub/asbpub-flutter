'use strict';

/* Work-card alignment: title and author stay one unit, the stretched
   card pushes the access pill to its bottom with a 7px minimum gap, the
   author stays on one line, and phone grid cards fill their column.
   Magazine article cards keep the two-line title reserve and their own
   sizing; home shelves keep their card width. These are stylesheet
   contracts; the rendered proof runs in the scratch browser harness. */

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const ROOT = path.join(__dirname, '..');
const read = (rel) => fs.readFileSync(path.join(ROOT, rel), 'utf8');

/* The body of the first rule whose selector matches exactly. */
const ruleBody = (css, selector) => {
    const escaped = selector.replace(/[.*+?^${}()|[\]\\]/g, '\\$&').replace(/\s+/g, '\\s*');
    const m = css.match(new RegExp(escaped + '\\s*\\{([^}]*)\\}'));
    return m ? m[1] : null;
};

/* Every rule inside the first @media (max-width: 768px) block, as
   { selectors, body } pairs. The block's closing brace sits at column
   zero; inner rules are indented. */
const phoneRules = (css) => {
    const block = css.match(/@media\s*\(max-width:\s*768px\)\s*\{([\s\S]*?)\n\}/);
    assert.ok(block, 'a max-width: 768px block exists');
    const rules = [];
    const re = /([^{}]+)\{([^}]*)\}/g;
    let m;
    const source = block[1].replace(/\/\*[\s\S]*?\*\//g, '');
    while ((m = re.exec(source))) {
        rules.push({
            selectors: m[1].split(',').map((s) => s.trim()).filter(Boolean),
            body: m[2]
        });
    }
    return rules;
};

/* Exact property lookup: 'width' must not answer for 'max-width',
   and comments are stripped so they cannot glue onto a declaration. */
const decl = (body, prop) => {
    for (const part of body.replace(/\/\*[\s\S]*?\*\//g, '').split(';')) {
        const m = part.match(/^\s*([a-z-]+)\s*:\s*([^]+)$/);
        if (m && m[1] === prop) return m[2].trim();
    }
    return null;
};

test('A1: the card title no longer reserves an empty second line', () => {
    const body = ruleBody(read('css/src/06-cards-carousels.css'), '.book-title');
    assert.ok(body, '.book-title has its own rule');
    assert.equal(decl(body, 'min-height'), null,
        'the author sits directly under a one-line title');
    assert.match(body, /-webkit-line-clamp:\s*2/, 'the two-line clamp stays');
    assert.equal(decl(body, 'line-height'), '1.6',
        'the line box leaves room for a vowel mark above a tall letter');
});

test('A8: work cards fill the card with text and pin the pill to the bottom', () => {
    const css = read('css/src/06-cards-carousels.css');
    const info = ruleBody(css, '.book-card:not(.article-card) .book-info');
    assert.ok(info, 'the work-card text block has its own rule');
    assert.equal(decl(info, 'flex-grow'), '1', 'the text block fills the stretched card');
    const pill = ruleBody(css, '.book-card:not(.article-card) .access-pill');
    assert.ok(pill, 'the work-card pill has its own rule');
    assert.equal(decl(pill, 'margin-top'), 'auto', 'spare height falls above the pill');
    const author = ruleBody(css, '.book-card:not(.article-card) .book-author');
    assert.ok(author, 'the work-card author has its own rule');
    assert.equal(decl(author, 'margin-bottom'), '7px',
        'the author keeps the 7px minimum distance to the pill');
});

test('A9: magazine article titles keep the two-line reserve', () => {
    const body = ruleBody(read('css/src/06-cards-carousels.css'), '.article-card .book-title');
    assert.ok(body, 'article cards keep their own title reserve');
    assert.equal(decl(body, 'min-height'), '3.2em',
        'two lines at 1.6 keep magazine rows aligned');
});

test('A2: the author line stays on one line and trails off', () => {
    const body = ruleBody(read('css/src/06-cards-carousels.css'), '.book-author');
    assert.ok(body, '.book-author has its own rule');
    assert.equal(decl(body, 'white-space'), 'nowrap');
    assert.equal(decl(body, 'overflow'), 'hidden');
    assert.equal(decl(body, 'text-overflow'), 'ellipsis');
});

test('A3: phone grid work cards fill their column, no 140px cap', () => {
    const rules = phoneRules(read('css/src/17-magazine-auth.css'));
    const book = rules.filter((r) => r.selectors.includes('.content-grid .book-card'));
    assert.ok(book.length, 'the phone block still sizes grid work cards');
    assert.ok(book.some((r) => decl(r.body, 'max-width') === 'none'),
        'the work card has no width cap inside the phone grid');
    assert.ok(!book.some((r) => /^\d/.test(decl(r.body, 'max-width') || '')),
        'no numeric cap remains on the work card');
});

/* --- guards: sizing that must hold before and after the change --- */

test('A4: guard — magazine article cards keep their phone cap', () => {
    const rules = phoneRules(read('css/src/17-magazine-auth.css'));
    const article = rules.filter((r) => r.selectors.includes('.content-grid .article-card'));
    assert.ok(article.length, 'the phone block still sizes article cards');
    for (const r of article) {
        assert.equal(decl(r.body, 'max-width'), '140px');
    }
});

test('A5: guard — the desktop grid cap is unchanged', () => {
    const body = ruleBody(read('css/src/17-magazine-auth.css'),
        '.content-grid .book-card, .content-grid .article-card');
    assert.ok(body, 'the shared base rule still exists');
    assert.equal(decl(body, 'max-width'), '180px');
    assert.equal(decl(body, 'width'), '100%');
});

test('A6: guard — shelf cards keep their fixed carousel width', () => {
    const css = read('css/src/06-cards-carousels.css');
    const body = ruleBody(css, '.book-card');
    assert.ok(body);
    assert.match(body, /flex:\s*0 0 140px/);
    /* Several min-width: 768px blocks exist; the shelf one carries .book-card. */
    const blocks = [...css.matchAll(/@media\s*\(min-width:\s*768px\)\s*\{([\s\S]*?)\n\}/g)];
    const wide = blocks.find((b) => /\.book-card\s*\{/.test(b[1]));
    assert.ok(wide, 'a min-width: 768px block sizes .book-card');
    assert.match(wide[1], /\.book-card\s*\{[^}]*flex:\s*0 0 180px/);
});

test('A7: guard — the access pill keeps its design and wrap', () => {
    const body = ruleBody(read('css/src/06-cards-carousels.css'), '.access-pill');
    assert.ok(body);
    assert.equal(decl(body, 'align-self'), 'flex-start');
    assert.equal(decl(body, 'flex-wrap'), 'wrap');
    assert.equal(decl(body, 'max-width'), '100%');
});

test('A10: guard — magazine article cards keep today\'s pill spacing', () => {
    const css = read('css/src/06-cards-carousels.css');
    assert.equal(decl(ruleBody(css, '.access-pill'), 'margin-top'), '7px',
        'the base pill margin is untouched for article cards');
    assert.equal(decl(ruleBody(css, '.book-info'), 'flex-grow'), null,
        'the base text block does not grow');
    assert.equal(decl(ruleBody(css, '.book-author'), 'margin-bottom'), null,
        'the base author carries no extra margin');
});

test('A11: guard — grid and shelf rows stretch cards to one height', () => {
    const css = read('css/src/06-cards-carousels.css');
    for (const sel of ['.carousel-container', '.content-grid']) {
        const body = ruleBody(css, sel);
        assert.ok(body, sel + ' has its own rule');
        assert.equal(decl(body, 'align-items'), null,
            sel + ' keeps the default stretch, so a row is one height');
    }
    assert.equal(decl(ruleBody(css, '.book-card'), 'align-self'), null,
        'no card opts out of the row stretch');
});