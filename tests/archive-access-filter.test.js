// Category pages offer «همه / رایگان / فروشی» only where both kinds exist.
const test = require('node:test');
const assert = require('node:assert');
const fs = require('fs');
const path = require('path');
const read = (p) => fs.readFileSync(path.join(__dirname, '..', p), 'utf8');
const tpl = read('templates/index_template.html');

test('the filter shows only when the page has both free and paid works', () => {
    assert.match(tpl, /access_ns\.free and access_ns\.paid %\}\s*<div class="archive-sort archive-filter"/);
    assert.match(tpl, /data-filter="all"[\s\S]*?همه[\s\S]*?data-filter="free"[\s\S]*?رایگان[\s\S]*?data-filter="paid"[\s\S]*?فروشی/);
});

test('each flat card says which kind it is', () => {
    assert.match(tpl, /data-access="\{% if post\.is_upcoming %\}soon\{% elif post\.is_premium %\}paid\{% else %\}free\{% endif %\}"/);
});

test('filtering hides cards without moving them', () => {
    assert.match(read('js/src/24-archive-sort-controls.js'), /card\.classList\.toggle\('is-filtered-out', want !== 'all' && card\.dataset\.access !== want\)/);
    assert.match(read('css/src/29-footer-refinements.css'), /\.book-card\.is-filtered-out \{\s*display: none !important;/);
});
