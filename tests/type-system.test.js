// The one type rule (css/src/01-tokens.css). Change it there, not here.
// Three faces with three jobs, four weights, Arad never past semibold, and the
// hairline stroke only on Gandom titles.
const test = require('node:test');
const assert = require('node:assert');
const fs = require('fs');
const path = require('path');

const dir = path.join(__dirname, '..', 'css', 'src');
const files = fs.readdirSync(dir).filter((f) => f.endsWith('.css'));
const rules = [];
for (const f of files) {
    const css = fs.readFileSync(path.join(dir, f), 'utf8').replace(/\/\*[\s\S]*?\*\//g, '');
    for (const m of css.matchAll(/([^{}]+)\{([^{}]*)\}/g)) {
        const sel = m[1].trim();
        if (sel.startsWith('@font-face')) continue;
        rules.push({ file: f, sel: sel.slice(-80), body: m[2] });
    }
}
const familyOf = (body) => { const m = body.match(/font-family:\s*([^;]+)/); return m ? m[1] : ''; };
// The first face named is the one that renders.
const first = (fam) => fam.split(',')[0].trim();
const isDisplay = (fam) => /--font-display|Gandom/.test(first(fam));
const isUi = (fam) => /--font-ui|Arad/.test(first(fam));
const isText = (fam) => /--font-primary|Vazirmatn|--ereader-font-family/.test(first(fam));

test('every weight is one of the four tokens', () => {
    const bad = [];
    for (const r of rules) {
        for (const m of r.body.matchAll(/font-weight:\s*([^;}\n]+)/g)) {
            const v = m[1].trim();
            if (!/^(var\(--fw-(regular|medium|semibold|bold)\)|inherit|normal)$/.test(v)) bad.push(`${r.file} ${r.sel}: ${v}`);
        }
    }
    assert.deepStrictEqual(bad, []);
});

test('Arad never goes past semibold', () => {
    const bad = rules.filter((r) => isUi(familyOf(r.body)) && /font-weight:\s*var\(--fw-bold\)/.test(r.body))
        .map((r) => `${r.file} ${r.sel}`);
    assert.deepStrictEqual(bad, []);
});

test('only Gandom rules carry the title hairline; Arad and Vazirmatn rules clear it', () => {
    const bad = [];
    for (const r of rules) {
        const fam = familyOf(r.body);
        if (!fam) continue;
        if (isDisplay(fam) && !/--title-stroke:\s*0\.02em/.test(r.body)) bad.push(`display without stroke: ${r.file} ${r.sel}`);
        if (!isDisplay(fam) && (isUi(fam) || isText(fam)) && !/--title-stroke:\s*0;/.test(r.body)) bad.push(`ui/text without zero stroke: ${r.file} ${r.sel}`);
    }
    assert.deepStrictEqual(bad, []);
});

test('the faces: one variable Vazirmatn, Arad capped at 100-600, Gandom single', () => {
    const tokens = fs.readFileSync(path.join(dir, '01-tokens.css'), 'utf8');
    const faces = [...tokens.matchAll(/@font-face\s*\{([^}]*)\}/g)].map((m) => m[1]);
    const vaz = faces.filter((b) => /'Vazirmatn'/.test(b));
    assert.strictEqual(vaz.length, 1);
    assert.match(vaz[0], /Vazirmatn-VF\.woff2/);
    assert.match(vaz[0], /font-weight:\s*100 900/);
    assert.match(faces.find((b) => /'Arad'/.test(b)), /font-weight:\s*100 600/);
    assert.match(faces.find((b) => /'Gandom'/.test(b)), /font-weight:\s*400/);
    assert.match(tokens, /--fw-regular: 400;\s*--fw-medium: 500;\s*--fw-semibold: 600;\s*--fw-bold: 700;/);
    assert.match(tokens, /-webkit-text-stroke: var\(--title-stroke, 0\)/);
});

test('the Persian end mark keeps natural letter joining', () => {
    const rule = rules.find((r) => r.sel === '.story-end-mark');
    assert.ok(rule, 'missing .story-end-mark rule');
    assert.match(rule.body, /letter-spacing:\s*normal;/);
});

test('footnote backlinks use a fixed mask instead of a system symbol font', () => {
    const rule = rules.find((r) => r.sel === 'a.footnote-backref');
    assert.ok(rule, 'missing a.footnote-backref rule');
    assert.match(rule.body, /font-size:\s*0;/);
    assert.match(rule.body, /-webkit-mask:/);
    assert.match(rule.body, /(?:^|[;\n])\s*mask:/);
    assert.match(rule.body, /data:image\/svg\+xml/);
    assert.doesNotMatch(rule.body, /font-family:\s*Arial/);

    const rtl = rules.find((r) => r.sel === '.story-body .footnote li:dir(rtl) a.footnote-backref');
    assert.ok(rtl, 'missing RTL footnote backlink rule');
    assert.match(rtl.body, /transform:\s*scaleX\(-1\)/);
});

test('footnote backlinks keep a compact, quiet return-arrow footprint', () => {
    const rule = rules.find((r) => r.sel === 'a.footnote-backref');
    assert.ok(rule, 'missing a.footnote-backref rule');
    assert.match(rule.body, /margin:\s*0 0\.2rem;/);
    assert.match(rule.body, /width:\s*1\.125rem;/);
    assert.match(rule.body, /height:\s*1\.125rem;/);
    assert.match(rule.body, /vertical-align:\s*0\.75rem;/);
    assert.match(rule.body, /margin-inline-end:\s*-1\.325rem;/);
    assert.match(rule.body, /stroke-width='1\.5'/);
});
