'use strict';

/* Home on phones and the denser phone grid. These are stylesheet and
   source contracts; the rendered proof was taken in a browser against the
   live page with the same rules applied. */

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const ROOT = path.join(__dirname, '..');
const read = (rel) => fs.readFileSync(path.join(ROOT, rel), 'utf8');
const strip = (css) => css.replace(/\/\*[\s\S]*?\*\//g, '');

/* The last @media block opened with exactly this condition. */
const lastBlock = (css, condition) => {
    const marker = '@media (' + condition + ') {';
    const at = css.lastIndexOf(marker);
    assert.ok(at >= 0, 'block ' + marker + ' exists');
    const end = css.indexOf('\n}', at);
    return css.slice(at, end);
};

const hero = strip(read('css/src/26-home-hero.css'));
const grid = strip(read('css/src/17-magazine-auth.css'));
const cards = strip(read('css/src/06-cards-carousels.css'));
const loader = read('js/src/08-homepage-top-stats-loader.js');

test('H1 the phone hero is shorter and reserves two summary lines', () => {
    const block = lastBlock(hero, 'max-width: 860px');
    assert.match(block, /\.hero-carousel\s*\{\s*min-height:\s*520px/);
    assert.match(block, /\.hero-summary\s*\{[^}]*line-clamp:\s*2;[^}]*min-height:\s*3\.6em/);
});

test('H2 the hero arrows are hidden on phones only', () => {
    assert.match(lastBlock(hero, 'max-width: 860px'), /\.hero-nav\s*\{\s*display:\s*none/);
    assert.match(read('js/src/23-home-hero-carousel.js'), /touchstart/, 'a swipe still changes the slide');
});

test('H3 phones show three latest works', () => {
    assert.match(lastBlock(hero, 'max-width: 899px'), /\.story-list \.story-row:nth-child\(n\+4\)\s*\{\s*display:\s*none/);
});

test('H4 the ranked-list switch exists only below 900px', () => {
    assert.match(hero, /\n\.side-switch\s*\{\s*display:\s*none/);
    const block = lastBlock(hero, 'max-width: 899px');
    assert.match(block, /\.side-switch\s*\{\s*display:\s*flex/);
    assert.match(block, /\.side-block\.is-ranked\.is-off\s*\{\s*display:\s*none/);
});

test('H5 the switch is built from the two headings and keeps aria-pressed', () => {
    assert.match(loader, /className = 'side-switch'/);
    assert.match(loader, /heading \? heading\.textContent : ''/);
    assert.match(loader, /setAttribute\('aria-pressed'/);
    assert.match(loader, /classList\.add\('has-switch'\)/);
});

test('H6 topics run on one row without widening the page', () => {
    const block = lastBlock(hero, 'max-width: 899px');
    assert.match(block, /\.editorial-sidebar \.mag-topics\s*\{[^}]*flex-wrap:\s*nowrap;[^}]*overflow-x:\s*auto/);
    assert.match(block, /\.editorial-grid > \*\s*\{\s*min-width:\s*0/);
});

test('H7 phone grids fit three work cards and leave the magazine grid alone', () => {
    const block = lastBlock(grid, 'max-width: 599px');
    assert.match(block, /\.content-grid:not\(\.magazine-grid\)\s*\{[^}]*minmax\(98px, 1fr\)/);
    assert.doesNotMatch(block, /\.article-card/);
});

test('H8 the card title uses the text face at its regular weight', () => {
    const m = cards.match(/\n\.book-title\s*\{([^}]*)\}/);
    assert.ok(m);
    assert.match(m[1], /font-family:\s*var\(--font-primary\)/);
    assert.match(m[1], /font-weight:\s*var\(--fw-regular\)/);
});

test('H9 phone shelves and the footer links are tightened below 900px only', () => {
    const sections = strip(read('css/src/32-home-sections.css'));
    const block = lastBlock(sections, 'max-width: 899px');
    assert.match(block, /\.shelf\.container\s*\{[^}]*margin-bottom:\s*24px/);
    assert.match(block, /\.footer-link\s*\{[^}]*display:\s*inline-block/);
});
