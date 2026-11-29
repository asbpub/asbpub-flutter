'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { makeReaderTimerHarness } = require('./reader-timer-harness');

test('leaving the reader leaves no inline display:none on any overlay', () => {
    const h = makeReaderTimerHarness();
    h.overlays[0].classList.add('active');

    h.window.toggleReadingMode(false);
    h.advance(301);

    assert.equal(h.overlays[0].classList.contains('active'), false);
    h.overlays.forEach((overlay) => {
        assert.notEqual(overlay.style.display, 'none');
    });
});

test('an overlay opened by class alone is not hidden after leaving the reader', () => {
    const h = makeReaderTimerHarness();

    h.window.toggleReadingMode(false);
    h.advance(301);

    h.overlays.forEach((overlay) => overlay.classList.add('active'));
    h.overlays.forEach((overlay) => {
        assert.equal(overlay.classList.contains('active'), true);
        assert.notEqual(overlay.style.display, 'none');
    });
});
