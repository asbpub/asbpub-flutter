'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { makeHarness } = require('./otp-grid-harness');

/* One real input carries the code; six boxes only draw it. These tests drive
   the input the way a browser does -- a keystroke, a paste, an autofill drop,
   a backspace -- and read back what the reader sees and what gets submitted. */

test('the code field is a single text input built for a one-time code', () => {
    const h = makeHarness();
    assert.equal(h.input.getAttribute('type'), 'text');
    assert.equal(h.input.getAttribute('inputmode'), 'numeric');
    assert.equal(h.input.getAttribute('autocomplete'), 'one-time-code');
    assert.equal(h.input.getAttribute('dir'), 'ltr');
    assert.equal(h.input.getAttribute('maxlength'), '6');
    assert.ok(h.input.getAttribute('aria-label'), 'the field keeps a readable label');
});

test('the grid draws six visual boxes', () => {
    const h = makeHarness();
    assert.equal(h.boxes.length, 6);
});

test('typing digit by digit fills the boxes and submits once at six', () => {
    const h = makeHarness();
    h.focus();
    for (let i = 1; i <= 5; i += 1) {
        h.typeDigit(String(i));
        assert.equal(h.form.submitted, 0);
    }
    h.typeDigit('6');
    assert.equal(h.form.submitted, 1);
    assert.equal(h.input.value, '123456');
    assert.deepEqual(h.boxDigits(), ['1', '2', '3', '4', '5', '6']);
});

test('pasting the whole code fills all six boxes and submits once', () => {
    const h = makeHarness();
    h.focus();
    h.paste('123456');
    assert.deepEqual(h.boxDigits(), ['1', '2', '3', '4', '5', '6']);
    assert.equal(h.input.value, '123456');
    assert.equal(h.form.submitted, 1);
});

test('pasting Persian digits normalises them to ASCII and submits once', () => {
    const h = makeHarness();
    h.focus();
    h.paste('۱۲۳۴۵۶');
    assert.equal(h.input.value, '123456');
    assert.deepEqual(h.boxDigits(), ['1', '2', '3', '4', '5', '6']);
    assert.equal(h.form.submitted, 1);
});

test('an autofill drop of the whole code through the editing pipeline fills all six', () => {
    const h = makeHarness();
    h.focus();
    h.insertText('361444');
    assert.deepEqual(h.boxDigits(), ['3', '6', '1', '4', '4', '4']);
    assert.equal(h.input.value, '361444');
    assert.equal(h.form.submitted, 1);
});

test('extra characters and spaces are stripped down to the digits', () => {
    const h = makeHarness();
    h.focus();
    h.setValue('12 34-56');
    assert.equal(h.input.value, '123456');
    assert.deepEqual(h.boxDigits(), ['1', '2', '3', '4', '5', '6']);
});

test('a stray letter typed between digits is ignored', () => {
    const h = makeHarness();
    h.focus();
    ['1', '2', 'x', '3', '4', '5', '6'].forEach((d) => h.typeDigit(d));
    assert.equal(h.input.value, '123456');
    assert.equal(h.form.submitted, 1);
});

test('digits past the sixth are dropped', () => {
    const h = makeHarness();
    h.focus();
    h.insertText('123456789');
    assert.equal(h.input.value, '123456');
    assert.deepEqual(h.boxDigits(), ['1', '2', '3', '4', '5', '6']);
    assert.equal(h.form.submitted, 1);
});

test('the submit sync reads exactly six digits from the single input', () => {
    const h = makeHarness();
    h.setValue('۱۲۳۴۵۶');
    h.sync();
    assert.equal(h.input.value, '123456');
});

test('the auto-submit guard fires only once for a completed code', () => {
    const h = makeHarness();
    h.insertText('123456');
    assert.equal(h.form.submitted, 1);
    h.setValue('123456');
    assert.equal(h.form.submitted, 1);
});

test('the auto-submit guard releases after its window so a retry can submit', () => {
    const h = makeHarness();
    h.insertText('123456');
    assert.equal(h.form.submitted, 1);
    h.runTimers();
    h.setValue('123456');
    assert.equal(h.form.submitted, 2);
});

test('backspace removes the last digit and repaints the boxes', () => {
    const h = makeHarness();
    h.focus();
    h.typeDigit('1');
    h.typeDigit('2');
    h.typeDigit('3');
    h.backspace();
    assert.equal(h.input.value, '12');
    assert.deepEqual(h.boxDigits(), ['1', '2', '', '', '', '']);
    assert.equal(h.form.submitted, 0);
});

test('a sync normalises a value written without an input event and does not submit', () => {
    const h = makeHarness();
    h.input.value = '123456';
    h.sync();
    assert.equal(h.input.value, '123456');
    assert.deepEqual(h.boxDigits(), ['1', '2', '3', '4', '5', '6']);
    assert.equal(h.form.submitted, 0);
});

test('a sync converts Persian and Arabic-Indic digits to ASCII', () => {
    const h = makeHarness();
    h.input.value = '۱۲۳٤٥٦';
    h.sync();
    assert.equal(h.input.value, '123456');
});

test('a sync strips invisible characters and keeps the digits', () => {
    const h = makeHarness();
    h.input.value = '\u200e1\u200f2\u200c3\u00a0456';
    h.sync();
    assert.equal(h.input.value, '123456');
});

test('clearing empties the value and every box', () => {
    const h = makeHarness();
    h.insertText('123456');
    h.clear();
    assert.equal(h.input.value, '');
    assert.deepEqual(h.boxDigits(), ['', '', '', '', '', '']);
});

test('the active box follows the caret while the field is focused', () => {
    const h = makeHarness();
    h.focus();
    assert.equal(h.activeIndex(), 0);
    h.typeDigit('9');
    h.typeDigit('5');
    h.typeDigit('7');
    assert.equal(h.activeIndex(), 3);
    assert.deepEqual(h.boxDigits(), ['9', '5', '7', '', '', '']);
    h.blur();
    assert.equal(h.activeIndex(), -1);
});

test('a phone-length grid behaves like email at six digits', () => {
    const h = makeHarness();
    h.setLength(6);
    h.clear();
    h.focus();
    h.insertText('123456');
    assert.equal(h.input.value, '123456');
    assert.equal(h.form.submitted, 1);
});

test('maxlength and the submit threshold follow data-otp-length', () => {
    const h = makeHarness();
    h.setLength(4);
    h.clear();
    assert.equal(h.input.getAttribute('maxlength'), '4');
    h.insertText('123456');
    assert.equal(h.input.value, '1234');
    assert.equal(h.form.submitted, 1);
});