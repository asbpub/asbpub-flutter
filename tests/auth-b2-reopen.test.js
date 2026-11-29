'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { makeHarness } = require('./auth-harness');

const giveUp = async (h) => {
    h.el('global-auth-btn').fire('click');
    await h.advance(45000);
    assert.equal(h.el('auth-submit-btn').disabled, false);
};

const reopen = (h) => {
    h.el('close-auth-modal').fire('click');
    h.el('global-auth-btn').fire('click');
};

test('reopening after a give-up resets the widget and runs both checkpoints again', async () => {
    const h = makeHarness();
    await giveUp(h);
    reopen(h);

    assert.equal(h.turnstile.resets.length, 1);
    assert.equal(h.el('auth-submit-btn').disabled, true);
    await h.advance(10000);
    assert.equal(h.turnstile.resets.length, 1);
    assert.notEqual(h.el('auth-status-msg').innerText, '');
    assert.equal(h.el('auth-submit-btn').disabled, true);
    await h.advance(35000);
    assert.equal(h.el('auth-submit-btn').disabled, false);
});

test('a token after reopening enables submit', async () => {
    const h = makeHarness();
    await giveUp(h);
    reopen(h);
    h.turnstile.lastOptions.callback('token-after-reopen');

    assert.equal(h.el('auth-submit-btn').disabled, false);
});

test('reopening while the box stays open does not reset a give-up', async () => {
    const h = makeHarness();
    await giveUp(h);
    h.window.asbOpenLoginModal();

    assert.equal(h.turnstile.resets.length, 0);
    assert.equal(h.el('auth-submit-btn').disabled, false);
});
