'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const ROOT = path.join(__dirname, '..');
const TEMPLATES = [
    'about_template.html',
    'collab_template.html',
    'contact_template.html',
    'creator_profile_template.html',
    'creators_index_template.html',
    'home_template.html',
    'index_template.html',
    'library_template.html',
    'magazine_template.html',
    'preorder_template.html',
    'privacy_template.html',
    'profile_template.html',
    'support_template.html',
    'template.html'
];

const SPEED_INSIGHTS_BLOCK = `    <script>
        window.addEventListener('load', () => {
            import('https://cdn.jsdelivr.net/npm/@vercel/speed-insights@2.0.0/dist/index.mjs')
                .then(({ injectSpeedInsights }) => injectSpeedInsights())
                .catch(() => {});
        }, { once: true });
    </script>`;

const read = (file) => fs.readFileSync(path.join(ROOT, 'templates', file), 'utf8').replace(/\r\n/g, '\n');

test('exactly 14 templates use the approved post-load Speed Insights import', () => {
    assert.equal(TEMPLATES.length, 14);
    for (const file of TEMPLATES) {
        const html = read(file);
        assert.ok(html.includes(SPEED_INSIGHTS_BLOCK), `${file} is missing the post-load import`);
        assert.equal(
            html.split('@vercel/speed-insights@2.0.0/dist/index.mjs').length - 1,
            1,
            `${file} must contain exactly one pinned import`
        );
    }
});

test('no template keeps a static or unpinned Speed Insights import', () => {
    for (const file of TEMPLATES) {
        const html = read(file);
        assert.doesNotMatch(html, /import\s*\{\s*injectSpeedInsights\s*\}\s*from/, file);
        assert.ok(!html.includes('@vercel/speed-insights@latest'), `${file} still uses @latest`);
    }
});

/* 2026-11-27: Vercel's counter is deferred so it no longer holds up the page,
   and Cloudflare's check is fetched by the sign-in script (15-unified-auth)
   instead of a tag in every page. */
test('Vercel Insights (deferred) and Supabase tags stay, and no page carries a Turnstile tag', () => {
    const expectedTags = [
        '<script src="/_vercel/insights/script.js" defer></script>',
        '<script src="/js/vendor/supabase-js-2.118.0.min.js" defer></script>'
    ];
    for (const file of TEMPLATES) {
        const html = read(file);
        for (const tag of expectedTags) {
            assert.equal(html.split(tag).length - 1, 1, `${file} changed or duplicated ${tag}`);
        }
        assert.ok(!html.includes('challenges.cloudflare.com/turnstile'), `${file} still carries a Turnstile tag`);
    }
});
