'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { makePositionHarness } = require('./toc-current-harness');

test('returns the current reader\'s persisted paragraph when the tracker has none in memory (offline case)', () => {
    const h = makePositionHarness({ cachedUser: 'A' });
    h.store.write('story', 'p-1', 1700000000000);

    assert.equal(typeof h.window.getReaderPositionId, 'function');
    assert.equal(h.window.getReaderPositionId(), 'p-1');
});

test('returns null when neither the tracker nor storage has a position', () => {
    const h = makePositionHarness({ cachedUser: 'A' });

    assert.equal(h.window.getReaderPositionId(), null);
});

test('prefers the paragraph the tracker observed over an older saved one', () => {
    const h = makePositionHarness({ cachedUser: 'A' });
    h.store.write('story', 'p-1', 1700000000000);

    h.fire(1);
    assert.equal(h.window.getReaderPositionId(), 'p-2');

    h.store.write('story', 'p-1', 1700000000000);
    assert.equal(h.window.getReaderPositionId(), 'p-2');
});

test('ignores progress saved under another work slug', () => {
    const h = makePositionHarness({ cachedUser: 'A' });
    h.store.write('other-work', 'p-3', 1700000000000);

    assert.equal(h.window.getReaderPositionId(), null);
});

test('never reads another reader\'s stored position on a browser with no identity', () => {
    const h = makePositionHarness({ cachedUser: 'A' });
    h.store.write('story', 'p-9', 1700000000000);

    h.setUser(null);

    assert.equal(h.window.getReaderPositionId(), null);
});
