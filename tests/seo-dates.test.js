'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { probe } = require('./seo-probe');

const GREGORIAN = ['2026-03-21', '2026-03-20', '2026-07-14', '2026-10-30'];

test('Jalali conversion matches the four independent fixed pairs', () => {
    const facts = probe();
    assert.deepEqual(facts.pairs, [[2026, 3, 21], [2026, 3, 20], [2026, 7, 14], [2026, 10, 30]]);
});

test('front-matter dates convert to Gregorian ISO dates (YYYY-MM-DD)', () => {
    const facts = probe();
    assert.deepEqual(facts.iso_pairs, GREGORIAN);
});

test('datePublished and <time datetime> are Gregorian on work and magazine pages', () => {
    const facts = probe();
    for (const name of ['template.html', 'magazine_template.html']) {
        assert.equal(facts.date_published[name], '2026-10-30', name + ' datePublished');
        assert.equal(facts.time_datetime[name], '2026-10-30', name + ' <time datetime>');
    }
    assert.ok(!JSON.stringify(facts.date_published).includes('1405-08-08'));
});
