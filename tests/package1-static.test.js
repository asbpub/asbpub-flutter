'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const fs = require('node:fs');
const path = require('node:path');

const ROOT = path.join(__dirname, '..');
const read = (rel) => fs.readFileSync(path.join(ROOT, rel), 'utf8');
const readBytes = (rel) => fs.readFileSync(path.join(ROOT, rel));

const FOUNDATION = 'css/src/02-foundation.css';
const HEADER_NAV = 'css/src/03-header-nav.css';
const PROFILE = 'css/src/35-profile.css';

const VENDOR = 'vendor/supabase-js-2.118.0.min.js';
const VENDOR_URL = '/js/vendor/supabase-js-2.118.0.min.js';
const CDN_SDK = 'https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2';
const VENDOR_SHA256 = 'bee24fc29228ed5a370f76a2ba1ca3c399549edad2fef23453c80148856a49af';

const SDK_PAGES = [
    'templates/about_template.html',
    'templates/collab_template.html',
    'templates/contact_template.html',
    'templates/creator_profile_template.html',
    'templates/creators_index_template.html',
    'templates/home_template.html',
    'templates/index_template.html',
    'templates/library_template.html',
    'templates/magazine_template.html',
    'templates/preorder_template.html',
    'templates/privacy_template.html',
    'templates/profile_template.html',
    'templates/support_template.html',
    'templates/template.html',
    'payment-return.html'
];

const SDK_REFERENCE_EXEMPTIONS = new Set([
    // This standalone redirect has never loaded the SDK or any auth code.
    'main/gift/index.html'
]);

const ruleBlock = (css, selector) => {
    const start = css.indexOf(selector);
    assert.notEqual(start, -1, `selector not found: ${selector}`);
    const open = css.indexOf('{', start);
    const close = css.indexOf('}', open);
    assert.notEqual(open, -1, `opening brace not found: ${selector}`);
    assert.notEqual(close, -1, `closing brace not found: ${selector}`);
    return css.slice(open + 1, close);
};

const escapeRegExp = (value) => value.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');

test('Q9: the notifications switch is physically left when off and moves right when on', () => {
    const css = read(PROFILE);
    const knob = ruleBlock(css, '.push-switch .push-switch-knob');
    assert.match(knob, /left:\s*2px;/);
    assert.doesNotMatch(knob, /inset-inline-start/);

    const checked = ruleBlock(css, '.push-switch[aria-checked="true"] .push-switch-knob');
    assert.match(checked, /translateX\(18px\)/);
    assert.doesNotMatch(checked, /translateX\(-18px\)/);
});

test('Q8: tap highlight is transparent and active feedback only changes opacity', () => {
    const css = read(FOUNDATION);
    assert.match(ruleBlock(css, 'html {'), /-webkit-tap-highlight-color:\s*transparent;/);
    assert.match(ruleBlock(css, 'body {'), /-webkit-tap-highlight-color:\s*transparent;/);
    assert.match(
        css,
        /:where\(a, button, summary, \[role="button"\]\):not\(:disabled\):not\(\[aria-disabled="true"\]\):active\s*\{[^}]*opacity:\s*0\.78;/
    );
});

test('Q7: the root stops overscroll and every nested scroller contains it', () => {
    const css = read(FOUNDATION);
    assert.match(ruleBlock(css, 'html {'), /overscroll-behavior-y:\s*none;/);
    assert.match(ruleBlock(css, 'body {'), /overscroll-behavior-y:\s*none;/);

    const containers = [
        ['css/src/03-header-nav.css', '.mobile-drawer', 'overscroll-behavior-y: contain;'],
        ['css/src/05-search.css', '.search-dropdown', 'overscroll-behavior-y: contain;'],
        ['css/src/10-markdown.css', '.excerpt-modal-body', 'overscroll-behavior-y: contain;'],
        ['css/src/16-reader-core.css', 'body.reading-mode-active .content-teaser-scrollable', 'overscroll-behavior-y: contain;'],
        ['css/src/21-reader-annotations.css', '.share-card-box', 'overscroll-behavior-y: contain;'],
        ['css/src/21-reader-annotations.css', '\n#reader-note-textarea {', 'overscroll-behavior: contain;'],
        ['css/src/21-reader-annotations.css', '.note-view-text-container', 'overscroll-behavior-y: contain;'],
        ['css/src/39-library-redesign.css', '\n.lib-sheet {', 'overscroll-behavior-y: contain;']
    ];

    for (const [file, selector, property] of containers) {
        assert.match(
            ruleBlock(read(file), selector),
            new RegExp(escapeRegExp(property)),
            `${file} ${selector}`
        );
    }
});

test('Q1: view transitions are on, the bars are shared, and reduced motion opts out', () => {
    const css = read(FOUNDATION);
    assert.match(css, /@view-transition\s*\{\s*navigation:\s*auto;\s*\}/);
    assert.match(
        css,
        /@media\s*\(prefers-reduced-motion:\s*reduce\)\s*\{[\s\S]*?@view-transition\s*\{[\s\S]*?navigation:\s*none;[\s\S]*?\}/
    );

    const nav = read(HEADER_NAV);
    assert.match(nav, /view-transition-name:\s*site-header;/);
    assert.match(nav, /view-transition-name:\s*mobile-bottom-nav;/);

    assert.match(read('payment-return.html'), /@view-transition\s*\{\s*navigation:\s*none;\s*\}/);
    assert.match(read('templates/gift_template.html'), /@view-transition\s*\{\s*navigation:\s*none;\s*\}/);

    const library = read('templates/library_template.html');
    assert.match(library, /id="gift-view-transition-optout"/);
    assert.match(library, /\.has\('gift'\)/);
});

test('Q5: the launch horse lifts within its 3000 ms safety net', () => {
    assert.match(read('templates/_header.html'), /setTimeout\(done, 3000\)/);
});

test('Q2: the vendored SDK is the exact 2.118.0 UMD build', () => {
    const bytes = readBytes(VENDOR);
    assert.equal(bytes.length, 218544);
    assert.equal(crypto.createHash('sha256').update(bytes).digest('hex'), VENDOR_SHA256);
});

test('Q2: every non-exempt source page loads the same-origin SDK and no source page loads the CDN', () => {
    const tag = `<script src="${VENDOR_URL}" defer></script>`;
    for (const file of SDK_PAGES) {
        if (SDK_REFERENCE_EXEMPTIONS.has(file)) continue;
        const html = read(file);
        assert.ok(html.includes(tag), `${file} does not load ${VENDOR_URL}`);
        assert.ok(!html.includes(CDN_SDK), `${file} still loads the CDN SDK`);
    }
});

test('Q2: the gift redirect is the sole exemption and never loads the CDN SDK', () => {
    assert.deepEqual([...SDK_REFERENCE_EXEMPTIONS], ['main/gift/index.html']);
    assert.doesNotMatch(
        read('main/gift/index.html'),
        /cdn\.jsdelivr\.net\/npm\/@supabase\/supabase-js/
    );
});

test('Q2: build, publish and service worker know the pinned path', () => {
    const build = read('build.py');
    assert.ok(build.includes('def build_vendor() -> None:'), 'build_vendor is missing');
    assert.ok(build.includes('build_vendor()'), 'build_vendor is not called');
    assert.ok(/UPDATE_SCAN_SKIP_DIRS = \{[^}]*'vendor'/.test(build), 'vendor is not skipped by the update scan');
    assert.ok(/To update:[\s\S]*?dist\/umd\/supabase\.min\.js/.test(build), 'the update note is missing');

    const publish = read('vercel_publish.py');
    assert.ok((publish.match(/js\/vendor\/supabase-js-2\.118\.0\.min\.js/g) || []).length >= 3, 'publish allowlist is missing the SDK');
    assert.ok(/BUILD_ONLY_DIRS = \([\s\S]*?"vendor"/.test(publish), 'vendor source is not build-only');
    assert.ok(/MUST_BLOCK_PREFIXES = \([\s\S]*?"vendor\/"/.test(publish), 'vendor source is not blocked');

    assert.ok(read('sw.src.js').includes(`'${VENDOR_URL}'`));
    assert.ok(read('.vercelignore').includes('!/vendor/'));
    assert.ok(read('.vercelignore').includes('!/vendor/**'));
    assert.ok(read('.gitignore').includes('/js/vendor/'));
    assert.ok(read('.gitattributes').includes('vendor/supabase-js-2.118.0.min.js -text'));
});

test('Q2: the offline library keeps deriving the SDK URL from the page', () => {
    assert.ok(read('js/src/15a-offline-library.js').includes('script[src*="supabase"]'));
});
