'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const HEADER_SOURCE = fs.readFileSync(
    path.join(__dirname, '..', 'templates', '_header.html'),
    'utf8'
);

test('the first-visit flag is read and written in localStorage only', () => {
    assert.match(HEADER_SOURCE, /localStorage\.getItem\('asbPreloaderSeen'\)/);
    assert.match(HEADER_SOURCE, /localStorage\.setItem\('asbPreloaderSeen',\s*'true'\)/);
    assert.doesNotMatch(HEADER_SOURCE, /sessionStorage/);
});

test('both storage calls sit inside a try/catch that keeps the overlay hidden on failure', () => {
    assert.match(
        HEADER_SOURCE,
        /try\s*\{[\s\S]*?localStorage\.getItem\('asbPreloaderSeen'\)[\s\S]*?localStorage\.setItem\('asbPreloaderSeen',\s*'true'\)[\s\S]*?\}\s*catch\s*\([^)]*\)\s*\{[\s\S]*?showPreloader\s*=\s*false[\s\S]*?\}/
    );
});

test('a storage failure cannot leave the page scroll-locked', () => {
    const showBranch = HEADER_SOURCE.indexOf('if (!showPreloader)');
    const scrollLock = HEADER_SOURCE.indexOf("document.body.style.overflow = 'hidden'");
    assert.ok(showBranch !== -1);
    assert.ok(scrollLock > showBranch, 'the lock only runs in the show branch');
});

test('the installed app shows the horse on a launch, not on a link, reload or back', () => {
    assert.match(HEADER_SOURCE, /\(display-mode: standalone\)/);
    assert.match(HEADER_SOURCE, /\(display-mode: minimal-ui\)/);
    assert.match(HEADER_SOURCE, /window\.navigator\.standalone === true/);
    assert.match(HEADER_SOURCE, /!document\.referrer && nav !== 'reload' && nav !== 'back_forward'/);
});

test('the horse is never drawn: it stands whole, then settles onto the page horse', () => {
    assert.doesNotMatch(HEADER_SOURCE, /getTotalLength|logo-animated-path|stroke-dash/);
    assert.match(HEADER_SOURCE, /class="site-preloader-horse"[^>]*viewBox="236 171 563 647"/);
    assert.match(HEADER_SOURCE, /\.mobile-nav-search-icon/);
    assert.match(HEADER_SOURCE, /\.site-header \.brand-icon/);
    assert.match(HEADER_SOURCE, /prefers-reduced-motion: reduce/);
});

test('the cover always lifts: a finished animation or a 3 s safety net unlocks the page', () => {
    assert.match(HEADER_SOURCE, /const safety = setTimeout\(done, 3000\)/);
    assert.match(HEADER_SOURCE, /last\.finished\.then\(\(\) => \{ clearTimeout\(safety\); done\(\); \}, done\)/);
    assert.match(HEADER_SOURCE, /preloaderEl\.style\.display = 'none'/);
    assert.match(HEADER_SOURCE, /preloaderEl\.classList\.remove\('preloader-active'\)/);
    assert.match(HEADER_SOURCE, /document\.body\.style\.overflow = ''/);
});
