'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { makeHarness } = require('./auth-harness');

const identity = () => ({
    user: { id: 'reader-1', email: 'reader@example.test', user_metadata: { full_name: 'Reader' } }
});

test('with getSession pending, the header opens the box and the email form answers', () => {
    const h = makeHarness();
    const event = h.el('global-auth-btn').fire('click');
    assert.equal(event.defaultPrevented, true);
    assert.equal(h.el('auth-modal-overlay').classList.contains('active'), true);
    h.el('auth-email-input').value = '';
    h.el('magic-link-form').fire('submit');
    assert.equal(h.el('auth-status-msg').classList.contains('error'), true);
    assert.notEqual(h.el('auth-status-msg').innerText, '');
});

test('a fast session leaves exactly one guest click handler', async () => {
    const h = makeHarness();
    await h.resolveSession(null);
    const names = h.el('global-auth-btn').listenerNames('click');
    assert.equal(names.filter((name) => name === 'openLoginModal').length, 1);
    assert.equal(names.includes('earlyGuestClick'), false);
    assert.equal(h.el('global-auth-btn').getAttribute('href'), '#login');
});

test('a cached identity paints the member UI before getSession answers', () => {
    const h = makeHarness({ seedStorage: { 'asb-cached-identity': JSON.stringify(identity()) } });
    assert.equal(h.document.body.classList.contains('user-is-logged-in'), true);
    assert.equal(h.el('global-auth-btn').getAttribute('href'), '/profile');
    assert.equal(h.authCalls.getSession, 1);
});

test('an auth-state event before the first session answer still updates the UI', async () => {
    const h = makeHarness();
    assert.equal(h.authStateCallbacks.length, 1);
    await h.emitAuthState('SIGNED_IN', identity());
    assert.equal(h.document.body.classList.contains('user-is-logged-in'), true);
    assert.equal(h.el('global-auth-btn').getAttribute('href'), '/profile');
});

test('signed-in controls do not keep the guest handler', async () => {
    const h = makeHarness();
    await h.emitAuthState('SIGNED_IN', identity());
    assert.equal(h.el('global-auth-btn').getAttribute('href'), '/profile');
    assert.equal(h.el('global-auth-btn').listenerNames('click').length, 0);
    const event = h.el('global-auth-btn').fire('click');
    assert.equal(event.defaultPrevented, false);
    assert.equal(h.el('auth-modal-overlay').classList.contains('active'), false);
});
