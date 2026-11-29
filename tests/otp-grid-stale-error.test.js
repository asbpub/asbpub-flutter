'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { makeHarness } = require('./auth-harness');

/* The grid module says otp:changed whenever the digits it holds are no longer
   what they were. These tests drive that event by hand: the two modules are
   separate source files and the auth harness loads only the auth one. */
const changeTheGrid = (h) => {
    h.el('otp-grid').dispatchEvent(h.evaluate('new Event("otp:changed")'));
};

test('a short code answers with the line about unfinished boxes', () => {
    const h = makeHarness();
    h.el('auth-otp-input').value = '1234';
    h.el('otp-verify-form').fire('submit');

    assert.match(h.el('auth-status-msg').innerText, /پُر کنید/);
    assert.equal(h.authCalls.verifyOtp, 0);
});

test('the line about unfinished boxes goes when the digits change', () => {
    const h = makeHarness();
    h.el('auth-otp-input').value = '1234';
    h.el('otp-verify-form').fire('submit');
    assert.notEqual(h.el('auth-status-msg').innerText, '');

    h.el('auth-otp-input').value = '123456';
    changeTheGrid(h);

    assert.equal(h.el('auth-status-msg').innerText, '',
        'a reader who has just completed the code must not be told to fill the boxes');
});

test('a code that was sent and refused keeps its own answer', () => {
    const h = makeHarness();
    h.queueVerifyError({ message: 'Token expired or invalid' });

    h.el('auth-otp-input').value = '123456';
    h.el('otp-verify-form').fire('submit');
    return h.flush().then(() => {
        assert.match(h.el('auth-status-msg').innerText, /منقضی/);

        changeTheGrid(h);

        assert.match(h.el('auth-status-msg').innerText, /منقضی/,
            'only the line about unfinished boxes is the grid\'s to retract');
    });
});
