'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { probe } = require('./seo-probe.js');

/* An empty collection page is a shelf with nothing on it. Until its first
   published work arrives it must stay out of the index and out of the
   sitemap; the same list the page renders decides both, so adding one work
   flips the page back without touching a manual list. */

test('an empty collection is noindex and left out of the sitemap', () => {
    const { collection_state: state, robots } = probe();
    assert.deepEqual(state.empty, { noindex: true, in_sitemap: false });
    assert.equal(robots.true, 'noindex, follow');
});

test('a collection with one work stays indexed and in the sitemap', () => {
    const { collection_state: state, robots } = probe();
    assert.deepEqual(state.one, { noindex: false, in_sitemap: true });
    assert.match(robots.false, /^index, follow/);
});

test('adding the first work flips both decisions', () => {
    const { collection_state: state } = probe();
    assert.deepEqual(state.flip_before, { noindex: true, in_sitemap: false });
    assert.deepEqual(state.flip_after, { noindex: false, in_sitemap: true });
});

test('the archive loops use the rule for robots and the sitemap', () => {
    const { wiring } = probe();
    assert.equal(wiring.noindex, true,
        "category and parent renders pass noindex=page_state['noindex']");
    assert.equal(wiring.sitemap, true,
        "add_sitemap is gated on page_state['in_sitemap']");
});
