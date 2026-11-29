'use strict';

/* Bold words inside a colour mark must take the mark's colour.
   `.story-body strong` paints every bold with --text-primary, and a mark that
   only sets `color` on the paragraph is inherited -- so a **bold** heading
   inside {: .color-ochre } came out black. The fix is a more specific rule, so
   these tests pin the three things that make it work: every mark is covered,
   the covering rule really outranks `.story-body strong`, and the rules that
   must NOT be touched (blanket bold, the first-paragraph rescue) still rank
   above/below as before. No !important anywhere. */

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const ROOT = path.join(__dirname, '..');
const MARKDOWN = 'css/src/10-markdown.css';
const MARKS = ['.color-ochre', '.color-blue', '.color-red', '.color-white', '.color-gray'];

/* Selector specificity as (ids, classes+pseudo-classes+attributes, types).
   Handles the shapes used in this lane: `>`, descendant space, `:is()`,
   `:where()` and ordinary pseudo-classes. */
const specificity = (selector) => {
    let a = 0, b = 0, c = 0;
    const parts = selector.split('>').map((s) => s.trim());
    for (const part of parts) {
        for (const token of part.match(/"[^"]*"|'[^']*'|\[[^\]]*\]|::?[a-zA-Z-]+(\([^)]*\))?|#[\w-]+|\.[\w-]+|[a-zA-Z][\w-]*|\*/g) || []) {
            if (token.startsWith('#')) a += 1;
            else if (token.startsWith('.')) b += 1;
            else if (token.startsWith('[')) b += 1;
            else if (token.startsWith(':')) {
                const name = token.match(/^::?[\w-]+/)[0];
                if (name === ':where' || name === ':is' || name === ':not' || name === ':has') {
                    const inner = token.slice(token.indexOf('(') + 1, -1);
                    /* :is()/:not()/:has() contribute their most specific
                       argument; :where() contributes nothing. */
                    const args = inner.split(',').map((s) => specificity(s.trim()));
                    const max = name === ':where'
                        ? [0, 0, 0]
                        : args.reduce((m, x) => (x[0] - m[0] || x[1] - m[1] || x[2] - m[2]) > 0 ? x : m, [0, 0, 0]);
                    b += max[1]; c += max[2]; a += max[0];
                } else if (name.startsWith('::')) c += 1;
                else b += 1;
            } else if (token !== '*') c += 1;
        }
    }
    return [a, b, c];
};

const rank = (sel) => { const [a, b, c] = specificity(sel); return a * 10000 + b * 100 + c; };
const beats = (winner, loser) => rank(winner) > rank(loser);

const blocks = (rawCss) => {
    const css = rawCss.replace(/\/\*[\s\S]*?\*\//g, '');
    const out = [];
    const re = /([^{}]+)\{([^{}]*)\}/g;
    let m;
    while ((m = re.exec(css))) out.push({ selectorText: m[1].trim(), body: m[2].trim() });
    return out;
};

/* A selector list splits on commas, but `:is(strong, b)` carries its own. */
const splitSelectorList = (text) => {
    const out = [];
    let depth = 0, current = '';
    for (const ch of text) {
        if (ch === '(') depth++;
        else if (ch === ')') depth--;
        if (ch === ',' && depth === 0) { out.push(current.trim()); current = ''; continue; }
        current += ch;
    }
    out.push(current.trim());
    return out;
};

const rulesFor = (css, sel) => blocks(css).filter((r) =>
    splitSelectorList(r.selectorText).includes(sel));

test('every colour mark in the Markdown lane owns the bold inside it', () => {
    const css = fs.readFileSync(path.join(ROOT, MARKDOWN), 'utf8');
    const defined = MARKS.filter((mark) =>
        blocks(css).some((r) => r.selectorText.includes(mark) && /color:/.test(r.body)));
    assert.deepEqual(defined, MARKS, 'the mark set changed; update this test and the fix together');

    for (const mark of MARKS) {
        for (const context of ['.story-body', '.story-excerpt']) {
            const sel = `${context} ${mark} :is(strong, b)`;
            const hits = rulesFor(css, sel);
            assert.equal(hits.length, 1, `missing exactly one rule for ${sel}`);
            assert.match(hits[0].body, /color:\s*inherit\s*;?/, `${sel} must inherit, got: ${hits[0].body}`);
        }
    }
});

test('the mark rule outranks the blanket bold rule and the blanket rule stands', () => {
    const css = fs.readFileSync(path.join(ROOT, MARKDOWN), 'utf8');
    const blanket = rulesFor(css, '.story-body strong');
    assert.equal(blanket.length, 1, '.story-body strong should still be a single rule');
    assert.match(blanket[0].body, /color:\s*var\(--text-primary\)\s*;?/,
        'ordinary bold outside marks must stay --text-primary');

    for (const mark of MARKS) {
        const sel = `.story-body ${mark} :is(strong, b)`;
        assert.ok(beats(sel, '.story-body strong'),
            `${sel} (${rank(sel)}) must outrank .story-body strong (${rank('.story-body strong')})`);
    }
});

test('the first-paragraph and excerpt rescues still outrank the mark rule', () => {
    const lead = '.story-body .ereader-text-stream>p:first-of-type>strong:first-child';
    const excerpt = '.story-excerpt>p:first-child>strong:first-child';
    assert.ok(beats(lead, '.story-body .color-ochre :is(strong, b)'),
        'the accent lead paragraph must not be taken over by the mark rule');
    assert.ok(beats(excerpt, '.story-excerpt .color-ochre :is(strong, b)'));
});

test('the fix uses no !important anywhere in the Markdown lane', () => {
    const css = fs.readFileSync(path.join(ROOT, MARKDOWN), 'utf8');
    for (const rule of blocks(css)) {
        assert.ok(!/!important/.test(rule.body),
            `!important in ${rule.selectorText.split('\n').join(' ')}: ${rule.body}`);
    }
});
