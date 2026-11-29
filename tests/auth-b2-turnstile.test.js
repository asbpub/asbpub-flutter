'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { makeHarness } = require('./auth-harness');

const openModal = (h) => {
    h.el('global-auth-btn').fire('click');
    assert.equal(h.el('auth-modal-overlay').classList.contains('active'), true);
};

test('at 9,999 ms nothing resets or speaks; at 10,000 ms the slow message appears', async () => {
    const h = makeHarness();
    openModal(h);
    await h.advance(9999);
    assert.equal(h.el('auth-status-msg').innerText, '');
    assert.equal(h.turnstile.resets.length, 0);
    await h.advance(1);
    assert.notEqual(h.el('auth-status-msg').innerText, '');
    assert.equal(h.el('auth-status-msg').classList.contains('error'), false);
    assert.equal(h.turnstile.resets.length, 0);
});

test('an interactive phase longer than 15 seconds is never reset', async () => {
    const h = makeHarness();
    openModal(h);
    const options = h.turnstile.lastOptions;
    options['before-interactive-callback']();
    await h.advance(16000);
    assert.equal(h.turnstile.resets.length, 0);
    options['after-interactive-callback']();
    await h.advance(0);
    assert.equal(h.turnstile.resets.length, 0);
});

test('no deadline fires while the login modal is hidden', async () => {
    const h = makeHarness();
    await h.advance(30000);
    assert.equal(h.turnstile.resets.length, 0);
    assert.equal(h.el('auth-submit-btn').disabled, true);
});

test('a token cancels the deadline', async () => {
    const h = makeHarness();
    openModal(h);
    await h.advance(5000);
    h.turnstile.lastOptions.callback('token-1');
    await h.advance(30000);
    assert.equal(h.turnstile.resets.length, 0);
    assert.equal(h.el('auth-submit-btn').disabled, false);
});

test('closing the modal cancels the deadline', async () => {
    const h = makeHarness();
    openModal(h);
    await h.advance(5000);
    h.el('close-auth-modal').fire('click');
    await h.advance(30000);
    assert.equal(h.turnstile.resets.length, 0);
});

test('error-callback resets the widget', async () => {
    const h = makeHarness();
    openModal(h);
    h.turnstile.lastOptions['error-callback']();
    assert.equal(h.turnstile.resets.length, 1);
});

test('repeated errors reset the widget but do not postpone the ten-second checkpoint', async () => {
    const h = makeHarness();
    openModal(h);
    const options = h.turnstile.lastOptions;
    await h.advance(5000);
    options['error-callback']();
    await h.advance(4000);
    options['error-callback']();
    await h.advance(1000);
    assert.equal(h.turnstile.resets.length, 2);
    assert.notEqual(h.el('auth-status-msg').innerText, '');
});

test('at forty-five seconds submit opens, and the captcha failure is immediate', async () => {
    const h = makeHarness();
    openModal(h);
    await h.advance(10000);
    assert.equal(h.turnstile.resets.length, 0);
    assert.notEqual(h.el('auth-status-msg').innerText, '');
    await h.advance(35000);
    assert.equal(h.el('auth-submit-btn').disabled, false);
    h.el('auth-email-input').value = 'reader@example.test';
    h.el('magic-link-form').fire('submit');
    assert.equal(h.authCalls.signInWithOtp, 0);
    assert.equal(h.el('auth-status-msg').classList.contains('error'), true);
    assert.notEqual(h.el('auth-status-msg').innerText, '');
});
