'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const ROOT = path.join(__dirname, '..');
const read = (rel) => fs.readFileSync(path.join(ROOT, rel), 'utf8');
const h1s = (html) => (html.match(/<h1[\s>]/g) || []).length;

/* One h1 per indexable page. The gift stub is a noindex redirect with no
   content and no stylesheet, so it keeps zero headings by design. */

const SINGLE_H1_TEMPLATES = [
    'templates/about_template.html',
    'templates/collab_template.html',
    'templates/contact_template.html',
    'templates/creator_profile_template.html',
    'templates/creators_index_template.html',
    'templates/library_template.html',
    'templates/magazine_template.html',
    'templates/preorder_template.html',
    'templates/privacy_template.html',
    'templates/profile_template.html',
    'templates/support_template.html',
];

test('each single-heading page template produces exactly one h1', () => {
    for (const rel of SINGLE_H1_TEMPLATES) {
        assert.equal(h1s(read(rel)), 1, `${rel} must carry exactly one h1`);
    }
});

test('the work page produces exactly one h1', () => {
    assert.equal(h1s(read('templates/template.html')), 1,
        'the landing title is the only h1; the reader cover title is not a second one');
});

test('the reader cover title is an h2 under the work h1', () => {
    assert.match(read('templates/template.html'),
        /<h2 class="ereader-title">\{\{ title \}\}(\{% if title_note %\}.*?\{% endif %\})?<\/h2>/);
});

test('the home page produces exactly one h1', () => {
    assert.equal(h1s(read('templates/home_template.html')), 1,
        'the first hero slide carries the page h1');
});

test('the home h1 names the site and is visually hidden at the start of main', () => {
    const html = read('templates/home_template.html');
    const h1 = html.indexOf('<h1 class="visually-hidden">نشر اسب</h1>');
    assert.ok(h1 !== -1, 'the site name, not a rotating story title, is the home h1');
    assert.ok(h1 > html.indexOf('<main'), 'the h1 lives inside main');
    assert.ok(h1 < html.indexOf('hero-carousel'), 'the h1 comes before the hero carousel');
});

test('no hero title is an h1', () => {
    const html = read('templates/home_template.html');
    assert.doesNotMatch(html, /<h1[^>]*hero-title/);
    assert.match(html, /<h2 class="hero-title">\{\{ post\.title \}\}<\/h2>/);
    assert.doesNotMatch(html, /\{% if loop\.first %\}\s*<h1/);
});

test('the visually-hidden class hides the site h1 without taking it out of the tree', () => {
    const css = read('css/src/18-utilities.css');
    assert.match(css, /\.visually-hidden\s*\{[^}]*position:\s*absolute[^}]*clip[^}]*\}/);
    assert.doesNotMatch(css, /\.visually-hidden\s*\{[^}]*display:\s*none/);
});

test('the archive headline keeps one h1 per mutually exclusive branch', () => {
    const html = read('templates/index_template.html');
    const marks = [...html.matchAll(/<h1[\s>]/g)].map((m) => m.index);
    assert.equal(marks.length, 3, 'tag, magazine and section branches each own one h1');
    assert.match(html.slice(0, marks[0]), /\{% if is_tag_page %\}/);
    assert.match(html.slice(marks[0], marks[1]),
        /\{% else %\}[\s\S]*\{% if category == 'magazine' %\}/);
    assert.match(html.slice(marks[1], marks[2]), /\{% else %\}/);
    assert.match(html.slice(marks[2]), /\{% endif %\}\s*\{% endif %\}/);
});

test('the shared header and footer add no h1 to any page', () => {
    assert.equal(h1s(read('templates/_header.html')), 0);
    assert.equal(h1s(read('templates/_footer.html')), 0);
});

test('the gift redirect stub stays noindex with no heading', () => {
    const gift = read('templates/gift_template.html');
    assert.match(gift, /<meta name="robots" content="noindex, nofollow">/);
    assert.equal(h1s(gift), 0);
});

test('hero title styling lives on the class, never on the heading tag', () => {
    const cssDir = path.join(ROOT, 'css', 'src');
    for (const file of fs.readdirSync(cssDir)) {
        const css = fs.readFileSync(path.join(cssDir, file), 'utf8');
        assert.doesNotMatch(css,
            /h[1-6]\.hero-title|\.hero-(?:slide|text|inner|carousel)\s+h[1-6]/,
            `${file} couples the hero title to a heading tag`);
    }
    assert.match(read('css/src/26-home-hero.css'),
        /\.hero-title\s*\{[^}]*font-size:[^}]*\}/,
        'the class itself carries the size, so the tag swap cannot change the look');
});

test('the reader cover title is class-styled in reading mode and hidden otherwise', () => {
    const core = read('css/src/16-reader-core.css');
    assert.match(core, /\.ereader-cover-page\s*\{\s*display:\s*none;?\s*\}/,
        'normal mode never paints the cover page');
    assert.match(core, /body\.reading-mode-active\s+\.ereader-title\s*\{[^}]*font-size:/,
        'reading mode styles the title by class, outranking the tag rules');
});

test('the work landing title keeps its h1 rule', () => {
    assert.match(read('css/src/34-content-pages.css'), /\.content-info h1\s*\{/);
});