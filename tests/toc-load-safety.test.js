'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { makeElementlessPageHarness } = require('./toc-current-harness');

test('loads the reader modules on a page with no reader elements without throwing or binding', () => {
    let h;
    assert.doesNotThrow(() => {
        h = makeElementlessPageHarness();
    });

    assert.equal(h.documentListeners.length, 0);
    assert.equal(h.windowListeners.length, 0);
    assert.equal(h.observers(), 0);
    assert.equal(h.window.asbMarkCurrentTocItem, undefined);
    assert.equal(h.window.getReaderPositionId, undefined);
    assert.equal(h.window.paragraphObserver, undefined);
});
