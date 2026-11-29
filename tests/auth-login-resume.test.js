'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { makeHarness } = require('./auth-harness');

const KEY = 'asb_pending_login';
const SAVED = 'saved@example.test';

const pendingRaw = (h) => h.context.localStorage.data[KEY] || null;
const pendingState = (h) => {
    const raw = pendingRaw(h);
    return raw ? JSON.parse(raw) : null;
};

const seed = (over) => ({
    [KEY]: JSON.stringify(Object.assign({
        channel: 'email',
        target: SAVED,
        sentAt: Date.now() - 60 * 1000
    }, over))
});

const openHeader = (h) => h.el('global-auth-btn').fire('click');
const isActive = (h) => h.el('auth-modal-overlay').classList.contains('active');
const isCodeStep = (h) => !h.el('otp-verify-form').classList.contains('hidden-element')
    && h.el('magic-link-form').classList.contains('hidden-element');
const isEmailStep = (h) => !h.el('magic-link-form').classList.contains('hidden-element')
    && h.el('otp-verify-form').classList.contains('hidden-element');

const sendCode = async (h, email = SAVED) => {
    h.turnstile.lastOptions.callback('turnstile-token');
    h.el('auth-email-input').value = email;
    h.el('magic-link-form').fire('submit');
    await h.flush();
};

const submitCode = async (h, code = '123456') => {
    h.el('auth-otp-input').value = code;
    h.el('otp-verify-form').fire('submit');
    await h.flush();
};

const identity = () => ({
    user: { id: 'reader-1', email: SAVED, user_metadata: { full_name: 'Reader' } }
});

test('the backdrop no longer closes the box after the SDK is ready', () => {
    const h = makeHarness();
    openHeader(h);
    assert.equal(isActive(h), true);

    h.el('auth-modal-overlay').fire('click');

    assert.equal(isActive(h), true);
    assert.equal(h.document.body.classList.contains('asb-modal-lock'), true);
});

test('the X keeps a sent code and reopening shows the code step', async () => {
    const h = makeHarness();
    openHeader(h);
    await sendCode(h);
    assert.notEqual(pendingRaw(h), null);

    h.el('close-auth-modal').fire('click');
    assert.equal(isActive(h), false);

    openHeader(h);
    assert.equal(isCodeStep(h), true);
    assert.equal(pendingState(h).target, SAVED);
});

test('Escape keeps a sent code and reopening shows the code step', async () => {
    const h = makeHarness();
    openHeader(h);
    await sendCode(h);

    h.document.fire('keydown', { key: 'Escape' });
    assert.equal(isActive(h), false);

    openHeader(h);
    assert.equal(isCodeStep(h), true);
    assert.equal(pendingState(h).target, SAVED);
});

test('a reload inside the TTL restores the code step and the saved address', () => {
    const h = makeHarness({ seedStorage: seed() });
    openHeader(h);

    assert.equal(isCodeStep(h), true);
    assert.ok(h.el('auth-modal-desc').textContent.includes(SAVED));
});

test('a pending state older than the email TTL is ignored, removed and the email step shown', () => {
    const h = makeHarness({ seedStorage: seed({ sentAt: Date.now() - 16 * 60 * 1000 }) });
    openHeader(h);

    assert.equal(isEmailStep(h), true);
    assert.equal(pendingRaw(h), null);
});

test('corrupt JSON is treated as no state and removed', () => {
    const h = makeHarness({ seedStorage: { [KEY]: '{not json' } });
    openHeader(h);

    assert.equal(isEmailStep(h), true);
    assert.equal(pendingRaw(h), null);
});

test('a state with an unknown channel is ignored and removed', () => {
    const h = makeHarness({ seedStorage: seed({ channel: 'sms' }) });
    openHeader(h);

    assert.equal(isEmailStep(h), true);
    assert.equal(pendingRaw(h), null);
});

test('a state with a non-string target is ignored and removed', () => {
    const h = makeHarness({ seedStorage: seed({ target: 42 }) });
    openHeader(h);

    assert.equal(isEmailStep(h), true);
    assert.equal(pendingRaw(h), null);
});

test('a sentAt far in the future is ignored and removed', () => {
    const h = makeHarness({ seedStorage: seed({ sentAt: Date.now() + 60 * 60 * 1000 }) });
    openHeader(h);

    assert.equal(isEmailStep(h), true);
    assert.equal(pendingRaw(h), null);
});

test('storage that throws on read and write still opens the email step', async () => {
    const h = makeHarness({ storageThrows: true, seedStorage: seed() });
    openHeader(h);

    assert.equal(isEmailStep(h), true);
    await sendCode(h);
    assert.equal(isCodeStep(h), true);
});

test('a signed-in session clears the pending state', async () => {
    const h = makeHarness({ seedStorage: seed() });
    await h.emitAuthState('SIGNED_IN', identity());

    assert.equal(pendingRaw(h), null);
});

test('a sign-out clears the pending state', async () => {
    const h = makeHarness({ seedStorage: seed() });
    await h.emitAuthState('SIGNED_OUT', null);

    assert.equal(pendingRaw(h), null);
});

test('a successful verification clears the pending state before the box closes', async () => {
    const h = makeHarness();
    openHeader(h);
    await sendCode(h);
    assert.notEqual(pendingRaw(h), null);

    await submitCode(h);

    assert.equal(pendingRaw(h), null);
    assert.equal(isActive(h), true);
    await h.advance(1500);
    assert.equal(isActive(h), false);
});

test('a rejected code keeps the pending state', async () => {
    const h = makeHarness();
    openHeader(h);
    await sendCode(h);
    h.queueVerifyError({
        name: 'AuthApiError', status: 403, code: 'otp_expired', message: 'Token has expired or is invalid'
    });

    await submitCode(h);

    assert.notEqual(pendingRaw(h), null);
    assert.equal(pendingState(h).target, SAVED);
    assert.equal(isActive(h), true);
    assert.equal(isCodeStep(h), true);
});

test('change email clears the pending state and returns to the email step', async () => {
    const h = makeHarness();
    openHeader(h);
    await sendCode(h);
    assert.notEqual(pendingRaw(h), null);

    h.el('otp-back-btn').fire('click');

    assert.equal(pendingRaw(h), null);
    assert.equal(isEmailStep(h), true);
});

test('the #login hash restores the code step', async () => {
    const h = makeHarness({ hash: '#login', seedStorage: seed() });
    await h.resolveSession(null);

    assert.equal(isActive(h), true);
    assert.equal(isCodeStep(h), true);
    assert.equal(pendingState(h).target, SAVED);
});

test('an early open with a pending state shows the code step when the SDK arrives', async () => {
    const h = makeHarness({ sdk: false, seedStorage: seed() });
    openHeader(h);
    assert.equal(isActive(h), true);

    h.installSdk();
    await h.advance(100);

    assert.equal(isCodeStep(h), true);
});

test('verify after a restore sends the saved address', async () => {
    const h = makeHarness({ seedStorage: seed() });
    openHeader(h);
    await submitCode(h);

    assert.equal(h.verifyArgs.length, 1);
    assert.equal(h.verifyArgs[0][0].email, SAVED);
});

test('opening while the box stays open does not rewrite sentAt', () => {
    const h = makeHarness({ seedStorage: seed() });
    openHeader(h);
    const before = pendingRaw(h);

    h.window.asbOpenLoginModal();

    assert.equal(pendingRaw(h), before);
});

test('a failed send writes nothing and keeps the email step', async () => {
    const h = makeHarness();
    openHeader(h);
    h.turnstile.lastOptions.callback('turnstile-token');
    h.el('auth-email-input').value = SAVED;
    h.queueSignInError({
        name: 'AuthApiError', status: 429, code: 'over_email_send_rate_limit', message: 'Request rejected'
    });

    h.el('magic-link-form').fire('submit');
    await h.flush();

    assert.equal(pendingRaw(h), null);
    assert.equal(isEmailStep(h), true);
});

test('a second send replaces the pending state', async () => {
    const h = makeHarness();
    openHeader(h);
    await sendCode(h, 'first@example.test');
    assert.notEqual(pendingRaw(h), null);
    const first = pendingState(h);

    h.el('otp-back-btn').fire('click');
    await new Promise((resolve) => setTimeout(resolve, 5));
    await sendCode(h, 'second@example.test');
    assert.notEqual(pendingRaw(h), null);
    const second = pendingState(h);

    assert.equal(first.target, 'first@example.test');
    assert.equal(second.target, 'second@example.test');
    assert.ok(second.sentAt > first.sentAt);
});

test('a restored code step says exactly what a fresh send says', async () => {
    const fresh = makeHarness();
    openHeader(fresh);
    await sendCode(fresh);
    const sentText = fresh.el('auth-modal-desc').textContent;

    const restored = makeHarness({ seedStorage: seed() });
    openHeader(restored);
    const restoredText = restored.el('auth-modal-desc').textContent;

    assert.notEqual(sentText, '');
    assert.equal(restoredText, sentText);
});

test('the restored code step remembers the address when the reader goes back', () => {
    const h = makeHarness({ seedStorage: seed() });
    openHeader(h);
    assert.equal(isCodeStep(h), true);

    h.el('otp-back-btn').fire('click');

    assert.equal(isEmailStep(h), true);
    assert.equal(h.el('auth-email-input').value, SAVED);
});

test('closing and reopening with no pending state leaves the email field empty', () => {
    const h = makeHarness();
    openHeader(h);
    h.el('auth-email-input').value = 'typed@example.test';

    h.el('close-auth-modal').fire('click');
    openHeader(h);

    assert.equal(h.el('auth-email-input').value, '');
});

test('with no pending state the box opens exactly as today', () => {
    const h = makeHarness();
    openHeader(h);

    assert.equal(isEmailStep(h), true);
    assert.equal(pendingRaw(h), null);
    assert.equal(h.el('auth-status-msg').innerText, '');
});
