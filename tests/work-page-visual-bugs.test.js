'use strict';

/* Two live layout defects on the work page, pinned as source-level guards.
 *
 * 1. A full-width 1px gold rule cut across content cards on every work page
 *    that has comments. `css/src/17-magazine-auth.css` draws that rule as
 *    `.comment-header::after`, absolutely positioned with `inset-inline: 0`
 *    and `bottom: 0`. Four of the five owners in that rule group are given
 *    `position: relative` a few lines above; `.comment-header` was not, so its
 *    pseudo-element resolved against the initial containing block: full
 *    viewport width, at page y = viewport height - 1.
 *
 * 2. The engagement card is the last child of `.story-landing-gate`, and the
 *    gate had no bottom margin while `.story-body` has no top margin, so on a
 *    free work the text box met the card at exactly 0px.
 */

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const ROOT = path.join(__dirname, '..');
const css = (rel) => fs.readFileSync(path.join(ROOT, 'css', 'src', rel), 'utf8');

const mag = css('17-magazine-auth.css');
const comments = css('12-comments.css');
const content = css('34-content-pages.css');

/* Every selector in the stylesheet's rules that establish a containing block.
   One owner may carry `position: relative` in a rule of its own (.article-hero
   also sets margins there), so the whole file is scanned rather than one
   group. */
const relativeOwners = () => {
    const out = [];
    const rule = /([^{}]+)\{([^}]*)\}/g;
    let m;
    while ((m = rule.exec(mag))) {
        if (/position:\s*relative/.test(m[2])) out.push(m[1]);
    }
    assert.ok(out.length > 0, 'no position: relative rule in 17-magazine-auth.css');
    return out.join(',');
};

/* The selector list of the rule that paints the gold horizon line. */
const dividerOwners = () => {
    const m = mag.match(/([^{}]+)\{\s*content:\s*"";\s*position:\s*absolute;\s*inset-inline:\s*0/);
    assert.ok(m, 'no horizon-divider rule in 17-magazine-auth.css');
    return m[1];
};

test('every horizon-divider owner also establishes a containing block', () => {
    const positioned = relativeOwners();
    const dividers = dividerOwners();
    const owners = [...dividers.matchAll(/\.([a-z0-9-]+)(?:::before|::after)?/gi)]
        .map((m) => m[1])
        .filter((name, i, all) => all.indexOf(name) === i);
    assert.ok(owners.length >= 4, 'expected the divider group to list its owners');
    for (const owner of owners) {
        assert.match(positioned, new RegExp('\\.' + owner + '\\b'),
            `.${owner} draws a horizon line but has no position: relative, so the `
            + 'pseudo-element escapes to the initial containing block');
    }
});

test('the comment header is positioned, so its rule stays inside the header', () => {
    const positioned = relativeOwners();
    const inComments = /\.comment-header\s*\{[^}]*position:\s*relative/.test(comments);
    assert.ok(positioned.includes('.comment-header') || inComments,
        '.comment-header must be a positioned ancestor for its ::after divider');
});

test('the horizon divider is not painted by a static owner', () => {
    const staticInComments = /\.comment-header\s*\{[^}]*position:\s*static/.test(comments);
    assert.equal(staticInComments, false, '.comment-header must not be static');
});

test('the landing gate leaves a gap before the story body', () => {
    const m = content.match(/\.story-landing-gate\s*\{([^}]*)\}/);
    assert.ok(m, '.story-landing-gate rule missing from 34-content-pages.css');
    const gap = m[1].match(/margin-bottom:\s*([0-9.]+)px/);
    assert.ok(gap, 'the gate ends with the engagement card; it needs a bottom margin '
        + 'or the following .story-body meets it at 0px');
    assert.ok(Number(gap[1]) >= 16, `expected a real gap, got ${gap[1]}px`);
});

test('the magazine card keeps its own bottom margin', () => {
    const m = content.match(/\.engagement-card--magazine\s*\{([^}]*)\}/);
    assert.ok(m, 'the magazine card rule must survive the fix');
    assert.match(m[1], /margin-bottom:\s*22px/,
        'the magazine page has no landing gate; its spacing lives on the card');
});

test('the divider still paints a 1px gold gradient', () => {
    const dividers = dividerOwners();
    assert.match(mag, /height:\s*1px;/);
    assert.match(mag, /rgba\(212,\s*154,\s*0/);
    assert.ok(dividers.length > 0);
});
