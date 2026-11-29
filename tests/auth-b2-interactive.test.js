'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { makeHarness } = require('./auth-harness');

test('after an interactive phase, a silent widget gets the slow and failure checkpoints', async () => {
    const h = makeHarness();
    h.el('global-auth-btn').fire('click');
    const options = h.turnstile.lastOptions;
    options['before-interactive-callback']();
    await h.advance(16000);
    assert.equal(h.turnstile.resets.length, 0);

    options['after-interactive-callback']();
    await h.advance(10000);
    assert.equal(h.turnstile.resets.length, 0);
    assert.notEqual(h.el('auth-status-msg').innerText, '');
    assert.equal(h.el('auth-submit-btn').disabled, true);
    await h.advance(35000);
    assert.equal(h.el('auth-submit-btn').disabled, false);
});

test('closing during an interactive phase loses the exemption after reopening', async () => {
    const h = makeHarness();
    h.el('global-auth-btn').fire('click');
    h.turnstile.lastOptions['before-interactive-callback']();
    await h.advance(1000);

    h.el('close-auth-modal').fire('click');
    h.el('global-auth-btn').fire('click');
    await h.advance(10000);
    assert.equal(h.turnstile.resets.length, 0);
    assert.notEqual(h.el('auth-status-msg').innerText, '');
    await h.advance(35000);
    assert.equal(h.el('auth-submit-btn').disabled, false);
});
