'use strict';

/* Returning from the inbox: the code step must survive a reload, a
   back-forward return and a tab switch, and a second submit for the same
   target must not ask the server for another code while one is on its way. */

const test = require('node:test');
const assert = require('node:assert/strict');
const { makeHarness } = require('./auth-harness');

const KEY = 'asb_pending_login';
const SAVED = 'saved@example.test';
const PHONE = '+989121234567';
const LOCAL_PHONE = '09121234567';

const pendingRaw = (h) => h.context.localStorage.data[KEY] || null;
const pendingState = (h) => {
    const raw = pendingRaw(h);
    return raw ? JSON.parse(raw) : null;
};

const seedEmail = (over) => ({
    [KEY]: JSON.stringify(Object.assign({
        channel: 'email',
        target: SAVED,
        sentAt: Date.now() - 60 * 1000
    }, over))
});

const seedPhone = (sentAt, over) => ({
    [KEY]: JSON.stringify(Object.assign({
        channel: 'phone',
        target: PHONE,
        sentAt
    }, over))
});

/* A code sent by another tab while this one sits on the entry step. */
const writePending = (h, state) => {
    h.context.localStorage.setItem(KEY, JSON.stringify(state));
};

const isActive = (h) => h.el('auth-modal-overlay').classList.contains('active');
const isCodeStep = (h) => !h.el('otp-verify-form').classList.contains('hidden-element')
    && h.el('magic-link-form').classList.contains('hidden-element');
const isEmailStep = (h) => !h.el('magic-link-form').classList.contains('hidden-element')
    && h.el('otp-verify-form').classList.contains('hidden-element');

const openHeader = (h) => h.el('global-auth-btn').fire('click');
const closeBox = (h) => h.el('close-auth-modal').fire('click');
const deliverToken = (h) => h.turnstile.lastOptions.callback('turnstile-token');

const identity = () => ({
    user: { id: 'reader-1', email: SAVED, user_metadata: { full_name: 'Reader' } }
});

const submitEmail = async (h, email) => {
    deliverToken(h);
    h.el('auth-email-input').value = email;
    h.el('magic-link-form').fire('submit');
    await h.flush();
};

const submitPhone = async (h, raw) => {
    deliverToken(h);
    h.el('auth-phone-input').value = raw;
    h.el('magic-link-form').fire('submit');
    await h.flush();
};

/* --- A. The box reopens by itself ---------------------------------------- */

test('a reload with a valid pending email opens the code step without a click', async () => {
    const h = makeHarness({ seedStorage: seedEmail() });
    await h.flush();

    assert.equal(isActive(h), true);
    assert.equal(isCodeStep(h), true);
    assert.ok(h.el('auth-modal-desc').textContent.includes(SAVED));
    assert.equal(h.el('auth-email-input').value, SAVED);
});

test('pageshow from the back-forward cache reopens the code step', async () => {
    const h = makeHarness({ seedStorage: seedEmail() });
    await h.flush();
    closeBox(h);
    assert.equal(isActive(h), false);

    h.fireWindow('pageshow', { persisted: true });

    assert.equal(isActive(h), true);
    assert.equal(isCodeStep(h), true);
    assert.equal(pendingState(h).target, SAVED);
});

test('becoming visible again reopens the code step; staying hidden does not', async () => {
    const h = makeHarness({ seedStorage: seedEmail() });
    await h.flush();
    closeBox(h);

    h.document.visibilityState = 'hidden';
    h.document.fire('visibilitychange');
    assert.equal(isActive(h), false);

    h.document.visibilityState = 'visible';
    h.document.fire('visibilitychange');
    assert.equal(isActive(h), true);
    assert.equal(isCodeStep(h), true);
});

test('a cached signed-in identity is never auto-opened over', async () => {
    const h = makeHarness({
        seedStorage: Object.assign(seedEmail(), {
            'asb-cached-identity': JSON.stringify(identity())
        })
    });
    await h.flush();

    assert.equal(isActive(h), false);
});

test('a stored Supabase token is never auto-opened over', async () => {
    const h = makeHarness({
        seedStorage: Object.assign(seedEmail(), {
            'sb-asb-auth-token': JSON.stringify(identity())
        })
    });
    await h.flush();

    assert.equal(isActive(h), false);
});

test('a session arriving after the auto-open closes the box again', async () => {
    const h = makeHarness({ seedStorage: seedEmail() });
    await h.flush();
    assert.equal(isActive(h), true);

    await h.resolveSession(identity());

    assert.equal(isActive(h), false);
    assert.equal(pendingRaw(h), null);
    assert.equal(h.document.body.classList.contains('asb-modal-lock'), false);
});

test('another open modal blocks the auto-open until it is gone', async () => {
    const h = makeHarness({ seedStorage: seedEmail() });
    await h.flush();
    closeBox(h);
    /* The site-wide lock every modal and sheet holds while it is open. */
    h.document.body.classList.add('asb-modal-lock');

    h.fireWindow('pageshow', { persisted: true });
    h.document.visibilityState = 'visible';
    h.document.fire('visibilitychange');
    assert.equal(isActive(h), false);

    h.document.body.classList.remove('asb-modal-lock');
    h.fireWindow('pageshow', { persisted: true });
    assert.equal(isActive(h), true);
    assert.equal(isCodeStep(h), true);
});

test('an already open box keeps what the reader typed on every trigger', async () => {
    const h = makeHarness({ seedStorage: seedEmail() });
    await h.flush();
    assert.equal(isCodeStep(h), true);
    h.el('auth-otp-input').value = '123';

    h.fireWindow('pageshow', { persisted: true });
    h.document.fire('visibilitychange');

    assert.equal(isActive(h), true);
    assert.equal(isCodeStep(h), true);
    assert.equal(h.el('auth-otp-input').value, '123');
});

test('with no pending state nothing opens by itself', async () => {
    const h = makeHarness();
    await h.flush();

    h.fireWindow('pageshow', { persisted: true });
    h.document.fire('visibilitychange');

    assert.equal(isActive(h), false);
});

test('an expired pending state does not auto-open and is removed', async () => {
    const h = makeHarness({ seedStorage: seedEmail({ sentAt: Date.now() - 16 * 60 * 1000 }) });
    await h.flush();

    assert.equal(isActive(h), false);
    assert.equal(pendingRaw(h), null);
});

test('storage that throws never auto-opens and never crashes', async () => {
    const h = makeHarness({ storageThrows: true, seedStorage: seedEmail() });
    await h.flush();

    h.fireWindow('pageshow', { persisted: true });

    assert.equal(isActive(h), false);
});

test('a sign-out leaves nothing to resume', async () => {
    const h = makeHarness({ seedStorage: seedEmail() });
    await h.flush();
    closeBox(h);

    await h.emitAuthState('SIGNED_OUT', null);
    h.fireWindow('pageshow', { persisted: true });

    assert.equal(isActive(h), false);
    assert.equal(pendingRaw(h), null);
});

test('a pending phone code restores the phone step with its remaining countdown', async () => {
    const h = makeHarness({ phoneLogin: true, fakeDate: true, seedStorage: seedPhone(0) });
    await h.flush();

    assert.equal(isActive(h), true);
    assert.equal(isCodeStep(h), true);
    assert.ok(h.el('auth-modal-desc').textContent.includes(LOCAL_PHONE));
    assert.equal(h.el('otp-resend-btn').classList.contains('hidden-element'), false);
    assert.equal(h.el('otp-resend-btn').disabled, true);

    const cooldown = h.evaluate('PHONE_RESEND_COOLDOWN_MS');
    await h.advance(cooldown);
    assert.equal(h.el('otp-resend-btn').disabled, false);
});

test('an expired phone pending state does not auto-open', async () => {
    const ttl = 300 * 1000;
    const h = makeHarness({ phoneLogin: true, fakeDate: true, seedStorage: seedPhone(-(ttl + 1000)) });
    await h.flush();

    assert.equal(isActive(h), false);
    assert.equal(pendingRaw(h), null);
});

/* --- B. The same target does not ask for a second code -------------------- */

test('resubmitting the same email shows the code step without a server call', async () => {
    const h = makeHarness();
    openHeader(h);
    assert.equal(isEmailStep(h), true);
    writePending(h, { channel: 'email', target: SAVED, sentAt: Date.now() - 60 * 1000 });
    const before = pendingRaw(h);

    await submitEmail(h, SAVED);

    assert.equal(h.authCalls.signInWithOtp, 0);
    assert.equal(isCodeStep(h), true);
    assert.equal(pendingRaw(h), before);
});

test('the email match ignores case and verifies the saved address', async () => {
    const h = makeHarness();
    openHeader(h);
    writePending(h, { channel: 'email', target: SAVED, sentAt: Date.now() - 60 * 1000 });

    await submitEmail(h, 'SAVED@EXAMPLE.TEST');

    assert.equal(h.authCalls.signInWithOtp, 0);
    assert.equal(isCodeStep(h), true);

    h.el('auth-otp-input').value = '123456';
    h.el('otp-verify-form').fire('submit');
    await h.flush();
    assert.equal(h.verifyArgs.length, 1);
    assert.equal(h.verifyArgs[0][0].email, SAVED);
});

test('a different email still sends a new code', async () => {
    const h = makeHarness();
    openHeader(h);
    writePending(h, { channel: 'email', target: 'other@example.test', sentAt: Date.now() - 1000 });

    await submitEmail(h, SAVED);

    assert.equal(h.authCalls.signInWithOtp, 1);
    assert.equal(isCodeStep(h), true);
    assert.equal(pendingState(h).target, SAVED);
});

test('an expired email pending state still sends a new code', async () => {
    const h = makeHarness();
    openHeader(h);
    writePending(h, { channel: 'email', target: SAVED, sentAt: Date.now() - 16 * 60 * 1000 });

    await submitEmail(h, SAVED);

    assert.equal(h.authCalls.signInWithOtp, 1);
    assert.equal(isCodeStep(h), true);
});

test('a phone pending state does not suppress an email send', async () => {
    const h = makeHarness({ phoneLogin: true });
    openHeader(h);
    writePending(h, { channel: 'phone', target: PHONE, sentAt: Date.now() - 1000 });

    await submitEmail(h, SAVED);

    assert.equal(h.authCalls.signInWithOtp, 1);
    assert.equal(pendingState(h).target, SAVED);
});

test('resubmitting the same phone inside the cooldown shows the remaining timer', async () => {
    const h = makeHarness({ phoneLogin: true, fakeDate: true });
    openHeader(h);
    h.el('auth-tab-phone').fire('click');
    writePending(h, { channel: 'phone', target: PHONE, sentAt: -60 * 1000 });

    await submitPhone(h, LOCAL_PHONE);

    assert.equal(h.authCalls.signInWithOtp, 0);
    assert.equal(isCodeStep(h), true);
    assert.equal(h.el('otp-resend-btn').classList.contains('hidden-element'), false);
    assert.equal(h.el('otp-resend-btn').disabled, true);
    const label = h.el('otp-resend-btn').innerText;
    assert.ok(label.includes('60'));
    assert.ok(!label.includes('120'));
    assert.equal(h.el('auth-phone-input').value, LOCAL_PHONE);

    await h.advance(60 * 1000);
    assert.equal(h.el('otp-resend-btn').disabled, false);
});

test('the phone match uses the canonical number, not the typed form', async () => {
    const h = makeHarness({ phoneLogin: true, fakeDate: true });
    openHeader(h);
    h.el('auth-tab-phone').fire('click');
    writePending(h, { channel: 'phone', target: PHONE, sentAt: -1000 });

    await submitPhone(h, '\u06F0\u06F9\u06F1\u06F2\u06F1\u06F2\u06F3\u06F4\u06F5\u06F6\u06F7');

    assert.equal(h.authCalls.signInWithOtp, 0);
    assert.equal(isCodeStep(h), true);
});

test('the same phone after the cooldown still sends a new code', async () => {
    const h = makeHarness({ phoneLogin: true, fakeDate: true });
    openHeader(h);
    h.el('auth-tab-phone').fire('click');
    const cooldown = h.evaluate('PHONE_RESEND_COOLDOWN_MS');
    writePending(h, { channel: 'phone', target: PHONE, sentAt: -(cooldown + 1000) });

    await submitPhone(h, LOCAL_PHONE);

    assert.equal(h.authCalls.signInWithOtp, 1);
    assert.equal(isCodeStep(h), true);
    assert.equal(pendingState(h).sentAt, h.now());
});

test('a different phone still sends a new code', async () => {
    const h = makeHarness({ phoneLogin: true, fakeDate: true });
    openHeader(h);
    h.el('auth-tab-phone').fire('click');
    writePending(h, { channel: 'phone', target: PHONE, sentAt: -1000 });

    await submitPhone(h, '09351234567');

    assert.equal(h.authCalls.signInWithOtp, 1);
    assert.equal(isCodeStep(h), true);
    assert.equal(pendingState(h).target, '+989351234567');
});