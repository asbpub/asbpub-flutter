'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { makeReaderTimerHarness } = require('./reader-timer-harness');

test('reader activation never gives a timer a non-function', () => {
    const h = makeReaderTimerHarness();

    assert.doesNotThrow(() => h.window.toggleReadingMode(true));
    assert.equal(h.document.body.classList.contains('reading-mode-active'), true);
});

test('changing the font size never gives a timer a non-function', () => {
    const h = makeReaderTimerHarness();
    h.document.body.classList.add('reading-mode-active');

    assert.doesNotThrow(() => h.click('font-increase'));
});
