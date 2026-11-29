'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { makeHarness } = require('./otp-grid-harness');

/* The iPhone bug lived in the editing pipeline: six boxes each clamped to one
   character, so an autofill drop of the whole code lost five digits before any
   script ran. One input whose maxlength is the whole code length lets all six
   through. Putting maxlength back below the code length is the change that
   makes the first test fail. */

test('a code inserted through the editing pipeline fills all six boxes', () => {
    const h = makeHarness();
    h.clear();
    h.focus();

    h.insertText('361444');

    assert.deepEqual(h.boxDigits(), ['3', '6', '1', '4', '4', '4']);
    assert.equal(h.input.value, '361444');
    assert.equal(h.form.submitted, 1);
});

test('a single digit inserted through the editing pipeline advances the active box', () => {
    const h = makeHarness();
    h.clear();
    h.focus();

    h.insertText('3');

    assert.equal(h.input.value, '3');
    assert.deepEqual(h.boxDigits(), ['3', '', '', '', '', '']);
    assert.equal(h.activeIndex(), 1);
    assert.equal(h.document.activeElement, h.input);
    assert.equal(h.form.submitted, 0);
});

test('the field never moves focus away from itself while typing', () => {
    const h = makeHarness();
    h.focus();
    for (const d of '12345') h.typeDigit(d);
    assert.equal(h.document.activeElement, h.input);
});