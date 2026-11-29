'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { makeHarness } = require('./auth-harness');

const FOOTER = path.join(__dirname, '..', 'templates', '_footer.html');

const EMAIL = 'reader@example.test';
const PHONE = '+989121234567';
const LOCAL_PHONE = '09121234567';
const KEY = 'asb_pending_login';
const EMAIL_OTP_LENGTH = 6;

const open = (h) => h.el('global-auth-btn').fire('click');
const phoneTab = (h) => h.el('auth-tab-phone').fire('click');
const emailTab = (h) => h.el('auth-tab-email').fire('click');
const deliverToken = (h, token = 'token-1') => h.turnstile.lastOptions.callback(token);
const submitEntry = (h) => h.el('magic-link-form').fire('submit');
const submitCode = (h) => h.el('otp-verify-form').fire('submit');

const pendingPhone = (sentAt, over = {}) => ({
    [KEY]: JSON.stringify(Object.assign({
        channel: 'phone',
        target: PHONE,
        sentAt
    }, over))
});

const constant = (h, name) => h.evaluate(`typeof ${name} === 'number' ? ${name} : undefined`);

const phoneLength = (h) => {
    const length = constant(h, 'PHONE_OTP_LENGTH');
    assert.equal(typeof length, 'number');
    return length;
};

test('the phone constants match the dashboard: six digits and a five-minute expiry', () => {
    const h = makeHarness({ phoneLogin: true });
    assert.equal(constant(h, 'PHONE_OTP_LENGTH'), 6);
    assert.equal(constant(h, 'EMAIL_OTP_LENGTH'), 6);
    assert.equal(constant(h, 'PHONE_PENDING_TTL_MS'), 300 * 1000);
    assert.equal(constant(h, 'PHONE_RESEND_COOLDOWN_MS'), 120 * 1000);
});

test('flag off leaves the phone chrome hidden, unfocusable, and without a phone submit handler', () => {
    const h = makeHarness({ phoneLogin: false });
    open(h);
    assert.equal(h.el('auth-tabs').classList.contains('hidden-element'), true);
    assert.equal(h.el('auth-phone-input').classList.contains('hidden-element'), true);
    assert.equal(h.el('auth-tab-phone').getAttribute('tabindex'), '-1');
    assert.equal(h.el('magic-link-form').listenerNames('submit').length, 1);

    phoneTab(h);
    assert.equal(h.el('auth-phone-input').classList.contains('hidden-element'), true);
});

test('flag on reveals the tab row and makes the phone tab focusable', () => {
    const h = makeHarness({ phoneLogin: true });
    open(h);
    assert.equal(h.el('auth-tabs').classList.contains('hidden-element'), false);
    assert.equal(h.el('auth-tab-phone').getAttribute('tabindex'), '0');
});

test('flag on wires a separate phone submit handler on the one entry form', () => {
    const h = makeHarness({ phoneLogin: true });
    open(h);
    assert.equal(h.el('magic-link-form').listenerNames('submit').length, 2);
});

test('the phone tab switches the visible input inside the one form', () => {
    const h = makeHarness({ phoneLogin: true });
    open(h);
    phoneTab(h);
    assert.equal(h.el('auth-email-input').classList.contains('hidden-element'), true);
    assert.equal(h.el('auth-phone-input').classList.contains('hidden-element'), false);

    emailTab(h);
    assert.equal(h.el('auth-email-input').classList.contains('hidden-element'), false);
    assert.equal(h.el('auth-phone-input').classList.contains('hidden-element'), true);
});

test('Option C keeps the Turnstile widget inside the original entry form', () => {
    const h = makeHarness({ phoneLogin: true });
    open(h);
    assert.equal(h.turnstile.renders.length, 1);
    assert.equal(h.turnstile.renders[0].element, h.el('magic-link-form'));
});

test('the Turnstile notice gate still suppresses messages on the phone code step', async () => {
    const h = makeHarness({
        phoneLogin: true,
        seedStorage: pendingPhone(Date.now() - 1000)
    });
    open(h);
    assert.equal(h.el('otp-verify-form').classList.contains('hidden-element'), false);
    assert.equal(h.el('magic-link-form').classList.contains('hidden-element'), true);

    await h.advance(10000);
    assert.equal(h.el('auth-status-msg').innerText, '');
});

test('flag off deletes a saved phone code step and shows the email step', () => {
    const h = makeHarness({
        phoneLogin: false,
        seedStorage: pendingPhone(Date.now() - 1000)
    });
    open(h);
    assert.equal(h.context.localStorage.data[KEY], undefined);
    assert.equal(h.el('otp-verify-form').classList.contains('hidden-element'), true);
    assert.equal(h.el('magic-link-form').classList.contains('hidden-element'), false);
});

test('flag on restores a saved phone code step', () => {
    const h = makeHarness({
        phoneLogin: true,
        seedStorage: pendingPhone(Date.now() - 1000)
    });
    const length = phoneLength(h);
    open(h);
    assert.equal(h.el('otp-verify-form').classList.contains('hidden-element'), false);
    assert.equal(h.el('magic-link-form').classList.contains('hidden-element'), true);
    assert.equal(h.el('otp-resend-btn').classList.contains('hidden-element'), false);
    assert.equal(length, 6);
    assert.equal(h.el('otp-grid').dataset.otpLength, '6');
});

test('the phone pending window uses the named TTL constant at both boundaries', () => {
    const ttl = constant(makeHarness({ phoneLogin: true }), 'PHONE_PENDING_TTL_MS');
    assert.equal(typeof ttl, 'number');

    const fresh = makeHarness({
        phoneLogin: true,
        seedStorage: pendingPhone(Date.now() - (ttl - 1000))
    });
    open(fresh);
    assert.equal(fresh.el('otp-verify-form').classList.contains('hidden-element'), false);

    const expired = makeHarness({
        phoneLogin: true,
        seedStorage: pendingPhone(Date.now() - (ttl + 1000))
    });
    open(expired);
    assert.equal(expired.context.localStorage.data[KEY], undefined);
    assert.equal(expired.el('otp-verify-form').classList.contains('hidden-element'), true);
});

test('a phone code sent four minutes ago is still restorable', () => {
    const h = makeHarness({
        phoneLogin: true,
        seedStorage: pendingPhone(Date.now() - 4 * 60 * 1000)
    });
    open(h);
    assert.equal(h.el('otp-verify-form').classList.contains('hidden-element'), false);
    assert.equal(h.el('magic-link-form').classList.contains('hidden-element'), true);
    assert.notEqual(h.context.localStorage.data[KEY], undefined);
});

test('a phone code sent six minutes ago is dropped', () => {
    const h = makeHarness({
        phoneLogin: true,
        seedStorage: pendingPhone(Date.now() - 6 * 60 * 1000)
    });
    open(h);
    assert.equal(h.context.localStorage.data[KEY], undefined);
    assert.equal(h.el('otp-verify-form').classList.contains('hidden-element'), true);
});

test('the email pending window stays at fifteen minutes', () => {
    const h = makeHarness({ phoneLogin: true });
    assert.equal(h.evaluate('PENDING_LOGIN_TTL_MS.email'), 15 * 60 * 1000);
});

test('a malformed saved phone target is deleted instead of opening a code step', () => {
    const h = makeHarness({
        phoneLogin: true,
        seedStorage: pendingPhone(Date.now() - 1000, { target: 'not-a-phone' })
    });
    open(h);
    assert.equal(h.context.localStorage.data[KEY], undefined);
    assert.equal(h.el('otp-verify-form').classList.contains('hidden-element'), true);
});

test('the email submit handler does not send email while the phone tab is active', async () => {
    const h = makeHarness({ phoneLogin: true });
    open(h);
    phoneTab(h);
    deliverToken(h, 'phone-token');
    h.el('auth-email-input').value = EMAIL;
    h.el('auth-phone-input').value = LOCAL_PHONE;

    submitEntry(h);
    await h.flush();

    assert.equal(h.authCalls.signInWithOtp, 1);
    assert.equal(h.signInArgs[0][0].email, undefined);
    assert.equal(h.signInArgs[0][0].phone, PHONE);
    assert.equal(h.signInArgs[0][0].options.captchaToken, 'phone-token');
});

test('the phone submit handler does not send phone while the email tab is active', async () => {
    const h = makeHarness({ phoneLogin: true });
    open(h);
    deliverToken(h, 'email-token');
    h.el('auth-email-input').value = EMAIL;
    h.el('auth-phone-input').value = LOCAL_PHONE;

    submitEntry(h);
    await h.flush();

    assert.equal(h.authCalls.signInWithOtp, 1);
    assert.equal(h.signInArgs[0][0].email, EMAIL);
    assert.equal(h.signInArgs[0][0].phone, undefined);
    assert.equal(h.signInArgs[0][0].options.captchaToken, 'email-token');
});

test('an invalid phone sends nothing, even with a valid email left in the other field', async () => {
    const h = makeHarness({ phoneLogin: true });
    open(h);
    phoneTab(h);
    deliverToken(h);
    h.el('auth-email-input').value = EMAIL;
    h.el('auth-phone-input').value = '02123456789';

    submitEntry(h);
    await h.flush();

    assert.equal(h.authCalls.signInWithOtp, 0);
    assert.notEqual(h.el('auth-status-msg').innerText, '');
});

test('an empty phone sends nothing, even with a valid email left in the other field', async () => {
    const h = makeHarness({ phoneLogin: true });
    open(h);
    phoneTab(h);
    deliverToken(h);
    h.el('auth-email-input').value = EMAIL;
    h.el('auth-phone-input').value = '';

    submitEntry(h);
    await h.flush();

    assert.equal(h.authCalls.signInWithOtp, 0);
    assert.notEqual(h.el('auth-status-msg').innerText, '');
});

test('a phone send resets the spent Turnstile token', async () => {
    const h = makeHarness({ phoneLogin: true });
    open(h);
    phoneTab(h);
    deliverToken(h, 'phone-token');
    h.el('auth-phone-input').value = LOCAL_PHONE;

    submitEntry(h);
    await h.flush();

    assert.equal(h.authCalls.signInWithOtp, 1);
    assert.equal(h.turnstile.resets.length, 1);
});

test('phone verification posts the phone, the sms type, and the expected code length', async () => {
    const h = makeHarness({
        phoneLogin: true,
        seedStorage: pendingPhone(Date.now() - 1000)
    });
    const length = phoneLength(h);
    open(h);
    h.el('auth-otp-input').value = '1'.repeat(length);

    submitCode(h);
    await h.flush();

    assert.equal(h.authCalls.verifyOtp, 1);
    assert.equal(h.verifyArgs[0][0].phone, PHONE);
    assert.equal(h.verifyArgs[0][0].type, 'sms');
    assert.equal(h.verifyArgs[0][0].email, undefined);
    assert.equal(h.verifyArgs[0][0].token.length, length);
});

test('phone verification rejects a code one digit short of the expected length', async () => {
    const h = makeHarness({
        phoneLogin: true,
        seedStorage: pendingPhone(Date.now() - 1000)
    });
    const length = phoneLength(h);
    open(h);
    h.el('auth-otp-input').value = '1'.repeat(length - 1);

    submitCode(h);
    await h.flush();

    assert.equal(h.authCalls.verifyOtp, 0);
    assert.notEqual(h.el('auth-status-msg').innerText, '');
});

test('the phone back button returns to the phone entry mode and clears the saved state', async () => {
    const h = makeHarness({
        phoneLogin: true,
        seedStorage: pendingPhone(Date.now() - 1000)
    });
    open(h);
    h.el('otp-back-btn').fire('click');
    await h.flush();

    assert.equal(h.context.localStorage.data[KEY], undefined);
    assert.equal(h.el('otp-verify-form').classList.contains('hidden-element'), true);
    assert.equal(h.el('magic-link-form').classList.contains('hidden-element'), false);
    assert.equal(h.el('auth-phone-input').classList.contains('hidden-element'), false);
    assert.equal(h.el('auth-email-input').classList.contains('hidden-element'), true);
    assert.equal(h.el('otp-resend-btn').classList.contains('hidden-element'), true);
});

test('the resend countdown uses its named constant and enables at zero', async () => {
    const h = makeHarness({
        phoneLogin: true,
        fakeDate: true,
        seedStorage: pendingPhone(0)
    });
    const cooldown = constant(h, 'PHONE_RESEND_COOLDOWN_MS');
    assert.equal(typeof cooldown, 'number');
    open(h);

    assert.equal(h.el('otp-resend-btn').classList.contains('hidden-element'), false);
    assert.equal(h.el('otp-resend-btn').disabled, true);

    await h.advance(cooldown - 1);
    assert.equal(h.el('otp-resend-btn').disabled, true);
    await h.advance(1);
    assert.equal(h.el('otp-resend-btn').disabled, false);
});

test('resend after a spent send uses a fresh token and never the spent one', async () => {
    const h = makeHarness({ phoneLogin: true, fakeDate: true });
    const cooldown = constant(h, 'PHONE_RESEND_COOLDOWN_MS');
    assert.equal(typeof cooldown, 'number');
    open(h);
    phoneTab(h);
    deliverToken(h, 'spent-token');
    h.el('auth-phone-input').value = LOCAL_PHONE;
    submitEntry(h);
    await h.flush();
    assert.equal(h.authCalls.signInWithOtp, 1);

    await h.advance(cooldown);
    deliverToken(h, 'fresh-token');
    h.el('otp-resend-btn').fire('click');
    await h.flush();

    assert.equal(h.authCalls.signInWithOtp, 2);
    assert.equal(h.signInArgs[1][0].phone, PHONE);
    assert.equal(h.signInArgs[1][0].options.captchaToken, 'fresh-token');
    assert.notEqual(h.signInArgs[1][0].options.captchaToken, 'spent-token');
});

test('resend without a token shows the existing not-ready message and sends nothing', async () => {
    const h = makeHarness({
        phoneLogin: true,
        fakeDate: true,
        seedStorage: pendingPhone(0)
    });
    const cooldown = constant(h, 'PHONE_RESEND_COOLDOWN_MS');
    assert.equal(typeof cooldown, 'number');
    open(h);
    await h.advance(cooldown);

    h.el('otp-resend-btn').fire('click');
    await h.advance(8000);

    assert.equal(h.authCalls.signInWithOtp, 0);
    assert.notEqual(h.el('auth-status-msg').innerText, '');
});

test('sign-out removes a saved phone pending record', async () => {
    const h = makeHarness({
        phoneLogin: true,
        seedStorage: pendingPhone(Date.now() - 1000)
    });
    await h.emitAuthState('SIGNED_OUT', null);
    assert.equal(h.context.localStorage.data[KEY], undefined);
});

test('PHONE_COPY has no placeholders left and every value is a non-empty string', () => {
    const h = makeHarness({ phoneLogin: true });
    const copy = phoneCopy(h);

    for (const [key, value] of Object.entries(copy)) {
        assert.equal(typeof value, 'string', key);
        assert.notEqual(value.trim(), '', key);
        assert.equal(value.includes('\u27E6'), false, key);
        assert.equal(value.includes('\u27E7'), false, key);
    }
});

test('email send and verify remain on the email six-digit path when the flag is on', async () => {
    const h = makeHarness({ phoneLogin: true });
    open(h);
    deliverToken(h, 'email-token');
    h.el('auth-email-input').value = EMAIL;

    submitEntry(h);
    await h.flush();

    assert.equal(h.authCalls.signInWithOtp, 1);
    assert.equal(h.signInArgs[0][0].email, EMAIL);
    assert.equal(h.signInArgs[0][0].phone, undefined);
    assert.equal(h.el('otp-grid').dataset.otpLength, '6');

    h.el('auth-otp-input').value = '1'.repeat(EMAIL_OTP_LENGTH - 1);
    submitCode(h);
    await h.flush();
    assert.equal(h.authCalls.verifyOtp, 0);
    assert.notEqual(h.el('auth-status-msg').innerText, '');

    h.el('auth-otp-input').value = '1'.repeat(EMAIL_OTP_LENGTH);
    submitCode(h);
    await h.flush();
    assert.equal(h.authCalls.verifyOtp, 1);
    assert.equal(h.verifyArgs[0][0].email, EMAIL);
    assert.equal(h.verifyArgs[0][0].type, 'email');
});

test('the email code step still hides the entry form and suppresses Turnstile messages', async () => {
    const h = makeHarness({ phoneLogin: true });
    open(h);
    deliverToken(h, 'email-token');
    h.el('auth-email-input').value = EMAIL;

    submitEntry(h);
    await h.flush();

    assert.equal(h.el('magic-link-form').classList.contains('hidden-element'), true);
    await h.advance(10000);
    assert.equal(h.el('auth-status-msg').innerText, '');
});

const AUTH_CACHE_KEY = 'asb-cached-identity';

const phoneCopy = (h) => {
    const raw = h.evaluate('typeof PHONE_COPY === "object" && PHONE_COPY !== null ? JSON.stringify(PHONE_COPY) : null');
    assert.notEqual(raw, null);
    return JSON.parse(raw);
};

const sendPhone = async (h, token = 'token-1') => {
    open(h);
    phoneTab(h);
    deliverToken(h, token);
    h.el('auth-phone-input').value = LOCAL_PHONE;
    submitEntry(h);
    await h.flush();
};

/* Records the nodes the code-sent sentence appends, in order. The harness's
   appendChild only concatenates text, which cannot show whether the number
   sits between two text nodes or at the end. */
const recordDescChildren = (h) => {
    const desc = h.el('auth-modal-desc');
    const nodes = [];
    desc.appendChild = (child) => {
        nodes.push(child);
        desc.textContent += child && child.textContent ? child.textContent : '';
    };
    return nodes;
};

const recordChildren = (element) => {
    const nodes = [];
    element.appendChild = (child) => {
        nodes.push(child);
        element.textContent += child && child.textContent ? child.textContent : '';
    };
    return nodes;
};

const phoneErrorText = async (h, error) => {
    open(h);
    phoneTab(h);
    deliverToken(h, 'token-1');
    h.el('auth-phone-input').value = LOCAL_PHONE;
    h.queueSignInError(error);
    submitEntry(h);
    await h.flush();
    return h.el('auth-status-msg').innerText;
};

const emailErrorText = async (error) => {
    const h = makeHarness();
    open(h);
    deliverToken(h, 'token-1');
    h.el('auth-email-input').value = EMAIL;
    h.queueSignInError(error);
    submitEntry(h);
    await h.flush();
    return h.el('auth-status-msg').innerText;
};

const emailNotReadyText = async () => {
    const h = makeHarness({ fakeDate: true });
    open(h);
    h.el('auth-email-input').value = EMAIL;
    submitEntry(h);
    await h.flush();
    await h.advance(8000);
    return h.el('auth-status-msg').innerText;
};

test('a successful phone send stores exactly the phone pending shape', async () => {
    const h = makeHarness({ phoneLogin: true });
    await sendPhone(h);

    const raw = h.context.localStorage.data[KEY];
    assert.notEqual(raw, undefined);
    const state = JSON.parse(raw);
    assert.deepEqual(Object.keys(state).sort(), ['channel', 'sentAt', 'target']);
    assert.equal(state.channel, 'phone');
    assert.equal(state.target, PHONE);
    assert.equal(typeof state.sentAt, 'number');
});

test('a successful phone verify clears the pending record', async () => {
    const h = makeHarness({ phoneLogin: true });
    await sendPhone(h);
    assert.notEqual(h.context.localStorage.data[KEY], undefined);

    const length = phoneLength(h);
    h.el('auth-otp-input').value = '1'.repeat(length);
    submitCode(h);
    await h.flush();

    assert.equal(h.context.localStorage.data[KEY], undefined);
});

test('a SIGNED_IN session clears a saved phone pending record', async () => {
    const h = makeHarness({
        phoneLogin: true,
        seedStorage: pendingPhone(Date.now() - 1000)
    });
    await h.emitAuthState('SIGNED_IN', {
        user: {
            id: 'phone-user',
            phone: PHONE,
            email: '',
            user_metadata: { full_name: 'Reader' }
        }
    });
    assert.equal(h.context.localStorage.data[KEY], undefined);
});

test('a phone-provider-disabled error shows the dedicated phone copy', async () => {
    const h = makeHarness({ phoneLogin: true });
    const copy = phoneCopy(h);
    const status = await phoneErrorText(h, {
        name: 'AuthApiError',
        status: 422,
        code: 'phone_provider_disabled',
        message: 'RAW-PROVIDER-TEXT'
    });
    assert.equal(status, copy.phoneProviderUnavailable);
    assert.equal(status.includes('RAW-PROVIDER-TEXT'), false);
});

test('the 422 unsupported-phone-provider message shows the dedicated phone copy', async () => {
    const h = makeHarness({ phoneLogin: true });
    const copy = phoneCopy(h);
    const status = await phoneErrorText(h, {
        name: 'AuthApiError',
        status: 422,
        message: 'Unsupported phone provider'
    });
    assert.equal(status, copy.phoneProviderUnavailable);
    assert.equal(status.includes('Unsupported phone provider'), false);
});

test('a phone rate-limit error shows the existing rate-limit sentence', async () => {
    const error = {
        name: 'AuthApiError',
        status: 429,
        code: 'over_rate_limit',
        message: 'RAW-RATE-TEXT'
    };
    const expected = await emailErrorText(error);
    const status = await phoneErrorText(makeHarness({ phoneLogin: true }), error);
    assert.notEqual(expected, '');
    assert.equal(status, expected);
    assert.equal(status.includes('RAW-RATE-TEXT'), false);
});

test('a phone network failure shows the existing network sentence', async () => {
    const error = {
        name: 'AuthRetryableFetchError',
        message: 'RAW-NETWORK-TEXT'
    };
    const expected = await emailErrorText(error);
    const status = await phoneErrorText(makeHarness({ phoneLogin: true }), error);
    assert.notEqual(expected, '');
    assert.equal(status, expected);
    assert.equal(status.includes('RAW-NETWORK-TEXT'), false);
});

test('a phone captcha failure shows the existing captcha sentence', async () => {
    const error = {
        name: 'AuthApiError',
        status: 400,
        code: 'captcha_failed',
        message: 'RAW-CAPTCHA-TEXT'
    };
    const expected = await emailErrorText(error);
    const status = await phoneErrorText(makeHarness({ phoneLogin: true }), error);
    assert.notEqual(expected, '');
    assert.equal(status, expected);
    assert.equal(status.includes('RAW-CAPTCHA-TEXT'), false);
});

test('any other phone send error shows the existing generic send sentence', async () => {
    const error = {
        name: 'AuthApiError',
        status: 400,
        code: 'unexpected_failure',
        message: 'RAW-GENERIC-TEXT'
    };
    const expected = await emailErrorText(error);
    const status = await phoneErrorText(makeHarness({ phoneLogin: true }), error);
    assert.notEqual(expected, '');
    assert.equal(status, expected);
    assert.equal(status.includes('RAW-GENERIC-TEXT'), false);
});

test('phone sign-in does not expose registration: "User already registered" stays generic', async () => {
    const err = {
        name: 'AuthApiError',
        status: 422,
        code: 'user_already_exists',
        message: 'RAW-ALREADY-REGISTERED'
    };
    const generic = await emailErrorText({
        name: 'AuthApiError',
        status: 400,
        code: 'unexpected_failure',
        message: 'RAW-GENERIC-TEXT'
    });
    const status = await phoneErrorText(makeHarness({ phoneLogin: true }), err);
    assert.notEqual(generic, '');
    assert.equal(status, generic);
    assert.equal(status.includes('RAW-ALREADY-REGISTERED'), false);
});

test('phone sign-in does not expose registration: "Phone number already exists" stays generic', async () => {
    const err = {
        name: 'AuthApiError',
        status: 422,
        code: 'phone_already_exists',
        message: 'RAW-PHONE-EXISTS'
    };
    const generic = await emailErrorText({
        name: 'AuthApiError',
        status: 400,
        code: 'unexpected_failure',
        message: 'RAW-GENERIC-TEXT'
    });
    const status = await phoneErrorText(makeHarness({ phoneLogin: true }), err);
    assert.notEqual(generic, '');
    assert.equal(status, generic);
    assert.equal(status.includes('RAW-PHONE-EXISTS'), false);
});

test('phone sign-in does not expose registration: a no-error response goes to the code step', async () => {
    const h = makeHarness({ phoneLogin: true });
    await sendPhone(h);
    assert.equal(h.el('otp-verify-form').classList.contains('hidden-element'), false);
    assert.equal(h.el('auth-status-msg').innerText, '');
});

test('phone give-up at forty-five seconds shows FAILED_MSG and sends nothing', async () => {
    const h = makeHarness({ phoneLogin: true });
    open(h);
    await h.advance(45000);
    phoneTab(h);
    h.el('auth-phone-input').value = LOCAL_PHONE;

    submitEntry(h);
    await h.flush();

    assert.equal(h.authCalls.signInWithOtp, 0);
    assert.equal(h.el('auth-status-msg').innerText, h.evaluate('FAILED_MSG'));
});

test('a phone send without a token waits and then shows the existing not-ready message', async () => {
    const expected = await emailNotReadyText();
    assert.notEqual(expected, '');

    const h = makeHarness({ phoneLogin: true, fakeDate: true });
    open(h);
    phoneTab(h);
    h.el('auth-phone-input').value = LOCAL_PHONE;
    submitEntry(h);
    await h.flush();
    await h.advance(8000);

    assert.equal(h.authCalls.signInWithOtp, 0);
    assert.equal(h.el('auth-status-msg').innerText, expected);
});

test('the active tab exposes aria-selected and switching swaps it', () => {
    const h = makeHarness({ phoneLogin: true });
    open(h);
    assert.equal(h.el('auth-tab-email').getAttribute('aria-selected'), 'true');
    assert.equal(h.el('auth-tab-phone').getAttribute('aria-selected'), 'false');

    phoneTab(h);
    assert.equal(h.el('auth-tab-phone').getAttribute('aria-selected'), 'true');
    assert.equal(h.el('auth-tab-email').getAttribute('aria-selected'), 'false');

    emailTab(h);
    assert.equal(h.el('auth-tab-email').getAttribute('aria-selected'), 'true');
    assert.equal(h.el('auth-tab-phone').getAttribute('aria-selected'), 'false');
});

test('switching tabs clears the status message', () => {
    const h = makeHarness({ phoneLogin: true });
    open(h);
    submitEntry(h);
    assert.notEqual(h.el('auth-status-msg').innerText, '');

    phoneTab(h);
    assert.equal(h.el('auth-status-msg').innerText, '');
});

test('closing and reopening resets to the email tab', () => {
    const h = makeHarness({ phoneLogin: true });
    open(h);
    phoneTab(h);
    assert.equal(h.el('auth-tab-phone').getAttribute('aria-selected'), 'true');

    h.el('close-auth-modal').fire('click');
    open(h);

    assert.equal(h.el('auth-tab-email').getAttribute('aria-selected'), 'true');
    assert.equal(h.el('auth-tab-phone').getAttribute('aria-selected'), 'false');
    assert.equal(h.el('auth-email-input').classList.contains('hidden-element'), false);
    assert.equal(h.el('auth-phone-input').classList.contains('hidden-element'), true);
});

test('a restored phone code step survives closing and reopening', () => {
    const h = makeHarness({
        phoneLogin: true,
        seedStorage: pendingPhone(Date.now() - 1000)
    });
    open(h);
    assert.equal(h.el('otp-verify-form').classList.contains('hidden-element'), false);
    assert.equal(h.el('auth-tab-phone').getAttribute('aria-selected'), 'true');

    h.el('close-auth-modal').fire('click');
    open(h);

    assert.equal(h.el('otp-verify-form').classList.contains('hidden-element'), false);
    assert.equal(h.el('auth-tab-phone').getAttribute('aria-selected'), 'true');
});

test('the phone code-sent template renders text, number, text in its token order', () => {
    const h = makeHarness({
        phoneLogin: true,
        seedStorage: pendingPhone(Date.now() - 1000)
    });
    h.evaluate('PHONE_COPY.phoneCodeSent = "BEFORE {phone} AFTER"');
    const nodes = recordDescChildren(h);

    open(h);

    assert.equal(nodes.length, 3);
    assert.equal(nodes[0].textContent, 'BEFORE ');
    assert.equal(nodes[1].className, 'ltr-inline');
    assert.equal(nodes[1].textContent, LOCAL_PHONE);
    assert.equal(nodes[2].textContent, ' AFTER');
});

test('a missing {phone} token appends the number at the end', () => {
    const h = makeHarness({
        phoneLogin: true,
        seedStorage: pendingPhone(Date.now() - 1000)
    });
    h.evaluate('PHONE_COPY.phoneCodeSent = "BEFORE ONLY"');
    const nodes = recordDescChildren(h);

    open(h);

    const bdi = nodes.find((node) => node.className === 'ltr-inline');
    assert.ok(bdi);
    assert.equal(bdi.textContent, LOCAL_PHONE);
    assert.equal(h.el('auth-modal-desc').textContent.endsWith(LOCAL_PHONE), true);
});

test('the resend countdown puts its changing seconds in the template middle', async () => {
    const h = makeHarness({
        phoneLogin: true,
        fakeDate: true,
        seedStorage: pendingPhone(0)
    });
    h.evaluate('PHONE_COPY.resendCountdown = "WAIT {seconds} LEFT"');
    open(h);

    const first = h.el('otp-resend-btn').innerText;
    const firstMatch = first.match(/^WAIT (\d+) LEFT$/);
    assert.ok(firstMatch, first);

    await h.advance(1000);

    const second = h.el('otp-resend-btn').innerText;
    const secondMatch = second.match(/^WAIT (\d+) LEFT$/);
    assert.ok(secondMatch, second);
    assert.equal(Number(firstMatch[1]) - Number(secondMatch[1]), 1);
});

test('a missing {seconds} token appends the countdown at the end', () => {
    const h = makeHarness({
        phoneLogin: true,
        fakeDate: true,
        seedStorage: pendingPhone(0)
    });
    h.evaluate('PHONE_COPY.resendCountdown = "WAIT ONLY"');
    open(h);

    assert.match(h.el('otp-resend-btn').innerText, /^WAIT ONLY \d+$/);
});

test('the phone incomplete-code sentence is code-point-identical to the email sentence', () => {
    const email = makeHarness({
        seedStorage: {
            [KEY]: JSON.stringify({ channel: 'email', target: EMAIL, sentAt: Date.now() - 1000 })
        }
    });
    open(email);
    email.el('auth-otp-input').value = '1'.repeat(EMAIL_OTP_LENGTH - 1);
    submitCode(email);
    const emailText = email.el('auth-status-msg').innerText;

    const phone = makeHarness({
        phoneLogin: true,
        seedStorage: pendingPhone(Date.now() - 1000)
    });
    open(phone);
    phone.el('auth-otp-input').value = '1'.repeat(phoneLength(phone) - 1);
    submitCode(phone);
    const phoneText = phone.el('auth-status-msg').innerText;

    const expected = 'کد شش\u200cرقمی است. لطفاً تمام خانه\u200cها را پُر کنید.';
    assert.equal(emailText, expected);
    assert.equal(phoneText, expected);
    assert.deepEqual(Array.from(phoneText), Array.from(emailText));

    const chars = Array.from(emailText);
    const pe = chars.indexOf('\u067E');
    assert.equal(chars[pe + 1], '\u064F');
    assert.equal(chars[pe + 2], '\u0631');
});

test('the owner code-sent sentence keeps the number between its text and appends nothing after it', () => {
    const h = makeHarness({
        phoneLogin: true,
        seedStorage: pendingPhone(Date.now() - 1000)
    });
    const nodes = recordDescChildren(h);
    open(h);

    const before = 'کد شش\u200cرقمی به ';
    const after = ' پیامک شد. لطفاً آن را وارد کنید.';
    assert.equal(nodes.length, 3);
    assert.equal(nodes[0].textContent, before);
    assert.equal(nodes[1].className, 'ltr-inline');
    assert.equal(nodes[1].textContent, LOCAL_PHONE);
    assert.equal(nodes[2].textContent, after);
    const text = h.el('auth-modal-desc').textContent;
    assert.equal(text, before + LOCAL_PHONE + after);
    assert.equal(text.endsWith(after), true);
    assert.equal(text.slice(text.lastIndexOf(after)).includes(LOCAL_PHONE), false);
});

test('the owner countdown sentence keeps the changing seconds between its words', async () => {
    const h = makeHarness({
        phoneLogin: true,
        fakeDate: true,
        seedStorage: pendingPhone(0)
    });
    const seconds = constant(h, 'PHONE_RESEND_COOLDOWN_MS') / 1000;
    open(h);

    assert.equal(
        h.el('otp-resend-btn').innerText,
        `ارسال دوباره تا ${seconds} ثانیه\u200cی دیگر`
    );
    await h.advance(1000);
    assert.equal(
        h.el('otp-resend-btn').innerText,
        `ارسال دوباره تا ${seconds - 1} ثانیه\u200cی دیگر`
    );
});

test('the resend button shows the sending label in flight and returns to the countdown', async () => {
    const h = makeHarness({
        phoneLogin: true,
        fakeDate: true,
        seedStorage: pendingPhone(0)
    });
    const cooldown = constant(h, 'PHONE_RESEND_COOLDOWN_MS');
    open(h);
    await h.advance(cooldown);
    assert.equal(h.el('otp-resend-btn').disabled, false);

    deliverToken(h, 'fresh-token');
    h.el('otp-resend-btn').fire('click');

    assert.equal(h.el('otp-resend-btn').innerText, 'در حال ارسال');
    assert.equal(h.el('otp-resend-btn').disabled, true);

    await h.flush();

    assert.equal(h.authCalls.signInWithOtp, 1);
    assert.equal(
        h.el('otp-resend-btn').innerText,
        `ارسال دوباره تا ${cooldown / 1000} ثانیه\u200cی دیگر`
    );
});

test('after a provider-unavailable error the email tab is still clickable and works', async () => {
    const h = makeHarness({ phoneLogin: true });
    open(h);
    phoneTab(h);
    deliverToken(h, 'phone-token');
    h.el('auth-phone-input').value = LOCAL_PHONE;
    h.queueSignInError({
        name: 'AuthApiError',
        status: 422,
        code: 'phone_provider_disabled',
        message: 'RAW-PROVIDER-TEXT'
    });
    submitEntry(h);
    await h.flush();

    assert.equal(
        h.el('auth-status-msg').innerText,
        'سامانه\u200cی پیامک در دسترس نیست. لطفاً از طریق ایمیل وارد شوید.'
    );

    emailTab(h);
    assert.equal(h.el('auth-email-input').classList.contains('hidden-element'), false);
    assert.equal(h.el('auth-phone-input').classList.contains('hidden-element'), true);
    assert.equal(h.el('auth-status-msg').innerText, '');

    deliverToken(h, 'email-token');
    h.el('auth-email-input').value = EMAIL;
    submitEntry(h);
    await h.flush();

    assert.equal(h.authCalls.signInWithOtp, 2);
    assert.equal(h.signInArgs[1][0].email, EMAIL);
    assert.equal(h.signInArgs[1][0].options.captchaToken, 'email-token');
});

test('a fresh send and a restored code step show the same local phone form', async () => {
    const fresh = makeHarness({ phoneLogin: true });
    const freshNodes = recordDescChildren(fresh);
    await sendPhone(fresh);

    const restored = makeHarness({
        phoneLogin: true,
        seedStorage: pendingPhone(Date.now() - 1000)
    });
    const restoredNodes = recordDescChildren(restored);
    open(restored);

    const freshText = fresh.el('auth-modal-desc').textContent;
    const restoredText = restored.el('auth-modal-desc').textContent;
    assert.equal(freshText, restoredText);
    assert.equal(freshText.includes(LOCAL_PHONE), true);
    assert.equal(freshText.includes('+98'), false);
    assert.equal(/[\u06F0-\u06F9]/.test(freshText), false);

    for (const nodes of [freshNodes, restoredNodes]) {
        const bdi = nodes.find((node) => node.className === 'ltr-inline');
        assert.ok(bdi);
        assert.equal(bdi.textContent, LOCAL_PHONE);
    }

    const stored = JSON.parse(fresh.context.localStorage.data[KEY]);
    assert.equal(stored.target, PHONE);
});

test('switching tabs dispatches otp:clear and clears the hidden code value', () => {
    const h = makeHarness({ phoneLogin: true });
    open(h);
    const events = [];
    h.el('auth-otp-input').value = '123456';
    h.el('otp-grid').dispatchEvent = (event) => {
        events.push(event.type);
        if (event.type === 'otp:clear') h.el('auth-otp-input').value = '';
    };

    phoneTab(h);

    assert.equal(events.includes('otp:clear'), true);
    assert.equal(h.el('auth-otp-input').value, '');
});

test('a successful phone send shows the code step immediately without a new token', async () => {
    const h = makeHarness({ phoneLogin: true });
    await sendPhone(h);

    assert.equal(h.el('otp-verify-form').classList.contains('hidden-element'), false);
    assert.equal(h.el('magic-link-form').classList.contains('hidden-element'), true);
    assert.equal(h.el('auth-tab-phone').getAttribute('aria-selected'), 'true');
});

test('the phone back path refills the number that was entered', async () => {
    const h = makeHarness({ phoneLogin: true });
    await sendPhone(h);
    assert.equal(h.el('otp-verify-form').classList.contains('hidden-element'), false);

    h.el('otp-back-btn').fire('click');

    assert.equal(h.el('auth-phone-input').value, LOCAL_PHONE);
    assert.equal(h.el('auth-tab-phone').getAttribute('aria-selected'), 'true');
});

test('a phone-only SIGNED_IN with an empty email paints the signed-in state and caches safely', async () => {
    const h = makeHarness({
        seedStorage: pendingPhone(Date.now() - 1000)
    });
    await h.emitAuthState('SIGNED_IN', {
        user: {
            id: 'phone-user',
            phone: PHONE,
            email: '',
            user_metadata: { full_name: 'Reader' }
        }
    });

    assert.equal(h.document.body.classList.contains('user-is-logged-in'), true);
    assert.notEqual(h.el('global-auth-text').innerText, '');
    const cached = JSON.parse(h.context.localStorage.data[AUTH_CACHE_KEY]);
    assert.equal(cached.user.email, '');
    assert.equal(h.context.localStorage.data[KEY], undefined);

    await h.emitAuthState('SIGNED_OUT', null);
    assert.equal(h.context.localStorage.data[AUTH_CACHE_KEY], undefined);
    assert.equal(h.document.body.classList.contains('user-is-logged-in'), false);
});

test('a phone-only SIGNED_IN with an undefined email paints the signed-in state and caches safely', async () => {
    const h = makeHarness({
        seedStorage: pendingPhone(Date.now() - 1000)
    });
    await h.emitAuthState('SIGNED_IN', {
        user: {
            id: 'phone-user',
            phone: PHONE,
            user_metadata: { full_name: 'Reader' }
        }
    });

    assert.equal(h.document.body.classList.contains('user-is-logged-in'), true);
    assert.notEqual(h.el('global-auth-text').innerText, '');
    const cached = JSON.parse(h.context.localStorage.data[AUTH_CACHE_KEY]);
    assert.equal(cached.user.email, '');
    assert.equal(h.context.localStorage.data[KEY], undefined);

    await h.emitAuthState('SIGNED_OUT', null);
    assert.equal(h.context.localStorage.data[AUTH_CACHE_KEY], undefined);
    assert.equal(h.document.body.classList.contains('user-is-logged-in'), false);
});

/* The owner wrote these; the test spells the non-joiners as \u200c so the
   expectation does not depend on an invisible character copied from code. */
const OWNER_PHONE_COPY = {
    emailTab: 'ایمیل',
    emailTabHint: 'تمام کاربران',
    phoneTab: 'شماره\u200cی همراه',
    phoneTabHint: 'فقط ایران',
    phoneTabAria: 'شماره\u200cی همراه، فقط ایران',
    phoneDescription: 'برای ورود یا ثبت\u200cنام شماره\u200cی همراه خود را وارد کنید تا کد تأیید برایتان ارسال شود.',
    phonePlaceholder: 'شماره\u200cی همراه',
    phoneAriaLabel: 'شماره\u200cی همراه',
    phoneEmpty: 'شماره\u200cی همراه خود را وارد کنید.',
    phoneInvalid: 'شماره\u200cی همراه معتبر نیست. لطفاً دوباره بررسی و وارد کنید.'
};

const OWNER_CODE_STEP_COPY = {
    phoneCodeSent: 'کد شش\u200cرقمی به {phone} پیامک شد. لطفاً آن را وارد کنید.',
    phoneCodeIncomplete: 'کد شش\u200cرقمی است. لطفاً تمام خانه\u200cها را پُر کنید.',
    phoneBack: 'اصلاح شماره',
    phoneBackAria: 'بازگشت و اصلاح شماره\u200cی همراه',
    resendIdle: 'ارسال دوباره',
    resendCountdown: 'ارسال دوباره تا {seconds} ثانیه\u200cی دیگر',
    resendSending: 'در حال ارسال',
    phoneProviderUnavailable: 'سامانه\u200cی پیامک در دسترس نیست. لطفاً از طریق ایمیل وارد شوید.'
};

const REMAINING_PLACEHOLDER_KEYS = [];

const emailBackAriaFromFooter = () => {
    const footer = fs.readFileSync(FOOTER, 'utf8');
    const button = footer.match(/<button[^>]*id="otp-back-btn"[^>]*>/);
    assert.ok(button, 'the footer holds the back button');
    const match = button[0].match(/aria-label="([^"]*)"/);
    assert.ok(match, 'the back button has an aria-label');
    return match[1];
};

test('the owner phone entry copy matches exactly', () => {
    const h = makeHarness({ phoneLogin: true });
    const copy = phoneCopy(h);

    assert.deepEqual(
        Object.keys(copy).sort(),
        [
            ...Object.keys(OWNER_PHONE_COPY),
            ...Object.keys(OWNER_CODE_STEP_COPY),
            ...REMAINING_PLACEHOLDER_KEYS
        ].sort()
    );
    for (const [key, value] of Object.entries(OWNER_PHONE_COPY)) {
        assert.equal(copy[key], value, key);
    }

    const email = makeHarness();
    open(email);
    email.el('auth-email-input').value = 'not-an-email';
    submitEntry(email);
    assert.equal(
        email.el('auth-status-msg').innerText,
        'نشانی ایمیل معتبر نیست. لطفاً دوباره بررسی و وارد کنید.'
    );
});

test('the owner phone code-step copy matches exactly', () => {
    const h = makeHarness({ phoneLogin: true });
    const copy = phoneCopy(h);
    for (const [key, value] of Object.entries(OWNER_CODE_STEP_COPY)) {
        assert.equal(copy[key], value, key);
    }
});

test('phoneBackAria is exact and differs from the email aria only in its last part', () => {
    const h = makeHarness({ phoneLogin: true });
    const copy = phoneCopy(h);
    const emailAria = emailBackAriaFromFooter();
    const phoneAria = 'بازگشت و اصلاح شماره\u200cی همراه';

    assert.equal(copy.phoneBackAria, phoneAria);
    assert.equal(emailAria, 'بازگشت و اصلاح نشانی ایمیل');

    const emailChars = Array.from(emailAria);
    const phoneChars = Array.from(phoneAria);
    let shared = 0;
    while (shared < emailChars.length && shared < phoneChars.length
        && emailChars[shared] === phoneChars[shared]) shared += 1;

    assert.deepEqual(emailChars.slice(0, shared), phoneChars.slice(0, shared));
    assert.equal(emailChars.slice(0, shared).join(''), 'بازگشت و اصلاح ');
    assert.equal(emailChars.slice(shared).join(''), 'نشانی ایمیل');
    assert.equal(phoneChars.slice(shared).join(''), 'شماره\u200cی همراه');
    assert.notDeepEqual(emailChars.slice(shared), phoneChars.slice(shared));
});

test('phone mode keeps the visible text and uses phoneBackAria', () => {
    const h = makeHarness({ phoneLogin: true });
    const copy = phoneCopy(h);
    open(h);
    phoneTab(h);

    assert.equal(h.el('otp-back-btn').innerText, copy.phoneBack);
    assert.equal(h.el('otp-back-btn').getAttribute('aria-label'), copy.phoneBackAria);
});

test('email mode keeps the existing email back-button aria-label', () => {
    const h = makeHarness({ phoneLogin: true });
    open(h);

    assert.equal(h.el('otp-back-btn').getAttribute('aria-label'), emailBackAriaFromFooter());
});

test('switching phone to email to phone restores the right back-button aria-label', () => {
    const h = makeHarness({ phoneLogin: true });
    const copy = phoneCopy(h);
    const emailAria = emailBackAriaFromFooter();
    open(h);

    assert.equal(h.el('otp-back-btn').getAttribute('aria-label'), emailAria);

    phoneTab(h);
    assert.equal(h.el('otp-back-btn').getAttribute('aria-label'), copy.phoneBackAria);
    assert.equal(h.el('otp-back-btn').innerText, copy.phoneBack);

    emailTab(h);
    assert.equal(h.el('otp-back-btn').getAttribute('aria-label'), emailAria);

    phoneTab(h);
    assert.equal(h.el('otp-back-btn').getAttribute('aria-label'), copy.phoneBackAria);
    assert.equal(h.el('otp-back-btn').innerText, copy.phoneBack);
});

test('the email back label keeps one line after a phone excursion', () => {
    const h = makeHarness({
        phoneLogin: true,
        backText: 'اصلاح\n                    ایمیل'
    });
    open(h);
    phoneTab(h);
    emailTab(h);

    assert.equal(h.el('otp-back-btn').innerText, 'اصلاح ایمیل');
});

test('the phone description is the email description with only the address word replaced', () => {
    const h = makeHarness({ phoneLogin: true });
    const copy = phoneCopy(h);
    const footer = fs.readFileSync(FOOTER, 'utf8');
    const match = footer.match(/<p id="auth-modal-desc" class="auth-modal-desc">([\s\S]*?)<\/p>/);
    assert.ok(match, 'the footer holds the email description');

    const emailDescription = match[1].replace(/\s+/g, ' ').trim();
    const phoneDescription = copy.phoneDescription;

    let start = 0;
    while (start < emailDescription.length && start < phoneDescription.length
        && emailDescription[start] === phoneDescription[start]) start += 1;
    let emailEnd = emailDescription.length - 1;
    let phoneEnd = phoneDescription.length - 1;
    while (emailEnd >= start && phoneEnd >= start
        && emailDescription[emailEnd] === phoneDescription[phoneEnd]) {
        emailEnd -= 1;
        phoneEnd -= 1;
    }

    const points = (text) => Array.from(text)
        .map((char) => `U+${char.codePointAt(0).toString(16).toUpperCase().padStart(4, '0')}`)
        .join(' ');
    const from = Math.max(0, start - 5);
    console.log('[owner copy] email around difference:', points(emailDescription.slice(from, emailEnd + 6)));
    console.log('[owner copy] phone around difference:', points(phoneDescription.slice(from, phoneEnd + 6)));

    assert.equal(emailDescription.slice(start, emailEnd + 1), 'ایمیل');
    assert.equal(phoneDescription.slice(start, phoneEnd + 1), 'شماره\u200cی همراه');
    assert.equal(
        emailDescription.slice(0, start) + 'شماره\u200cی همراه' + emailDescription.slice(emailEnd + 1),
        phoneDescription
    );
});

test('flag on builds a label and a hint inside each tab from PHONE_COPY', () => {
    const h = makeHarness({ phoneLogin: true });
    h.evaluate('PHONE_COPY.emailTab = "EMAIL-LABEL"; PHONE_COPY.emailTabHint = "EMAIL-HINT"; PHONE_COPY.phoneTab = "PHONE-LABEL"; PHONE_COPY.phoneTabHint = "PHONE-HINT"; PHONE_COPY.phoneTabAria = "PHONE-ARIA";');
    const emailNodes = recordChildren(h.el('auth-tab-email'));
    const phoneNodes = recordChildren(h.el('auth-tab-phone'));

    open(h);

    const byClass = (nodes, name) => nodes.find((node) => node.className === name);
    const emailLabel = byClass(emailNodes, 'auth-tab-label');
    const emailHint = byClass(emailNodes, 'auth-tab-hint');
    const phoneLabel = byClass(phoneNodes, 'auth-tab-label');
    const phoneHint = byClass(phoneNodes, 'auth-tab-hint');

    assert.equal(emailLabel.tagName, 'SPAN');
    assert.equal(emailLabel.textContent, 'EMAIL-LABEL');
    assert.equal(emailHint.tagName, 'SMALL');
    assert.equal(emailHint.textContent, 'EMAIL-HINT');
    assert.equal(phoneLabel.tagName, 'SPAN');
    assert.equal(phoneLabel.textContent, 'PHONE-LABEL');
    assert.equal(phoneHint.tagName, 'SMALL');
    assert.equal(phoneHint.textContent, 'PHONE-HINT');
    assert.equal(h.el('auth-tab-phone').getAttribute('aria-label'), 'PHONE-ARIA');
    assert.equal(h.el('auth-tab-email').getAttribute('aria-label'), null);
});

test('flag off writes nothing into the tab buttons', () => {
    const h = makeHarness({ phoneLogin: false });
    const emailNodes = recordChildren(h.el('auth-tab-email'));
    const phoneNodes = recordChildren(h.el('auth-tab-phone'));

    open(h);

    assert.equal(emailNodes.length, 0);
    assert.equal(phoneNodes.length, 0);
    assert.equal(h.el('auth-tab-email').textContent, '');
    assert.equal(h.el('auth-tab-phone').textContent, '');
});

test('the footer tab markup contains no Persian text and no built spans', () => {
    const footer = fs.readFileSync(FOOTER, 'utf8');
    const block = footer.match(/<div id="auth-tabs"[\s\S]*?<\/div>/);
    assert.ok(block, 'the footer holds the tab row');
    assert.equal(/[\u0600-\u06FF\u200C]/.test(block[0]), false);
    assert.equal(block[0].includes('auth-tab-label'), false);
    assert.equal(block[0].includes('auth-tab-hint'), false);
});

test('the phone invalid and email invalid sentences are different', () => {
    const email = makeHarness();
    open(email);
    email.el('auth-email-input').value = 'not-an-email';
    submitEntry(email);
    const emailText = email.el('auth-status-msg').innerText;

    const phone = makeHarness({ phoneLogin: true });
    open(phone);
    phoneTab(phone);
    phone.el('auth-phone-input').value = '02123456789';
    submitEntry(phone);
    const phoneText = phone.el('auth-status-msg').innerText;

    assert.equal(emailText, 'نشانی ایمیل معتبر نیست. لطفاً دوباره بررسی و وارد کنید.');
    assert.equal(phoneText, 'شماره\u200cی همراه معتبر نیست. لطفاً دوباره بررسی و وارد کنید.');
    assert.notEqual(phoneText, emailText);
});

test('the phone submit re-syncs the grid before reading the code and verifying', async () => {
    const h = makeHarness({
        phoneLogin: true,
        seedStorage: pendingPhone(Date.now() - 1000)
    });
    open(h);
    h.el('auth-otp-input').value = '';

    const seen = [];
    let verifyCallsAtSync = null;
    h.el('otp-grid').dispatchEvent = (event) => {
        seen.push(event.type);
        if (event.type === 'otp:sync') {
            verifyCallsAtSync = h.authCalls.verifyOtp;
            h.el('auth-otp-input').value = '654321';
        }
    };

    submitCode(h);
    await h.flush();

    assert.deepEqual(seen, ['otp:sync']);
    assert.equal(verifyCallsAtSync, 0);
    assert.equal(h.authCalls.verifyOtp, 1);
    assert.equal(h.verifyArgs[0][0].phone, PHONE);
    assert.equal(h.verifyArgs[0][0].type, 'sms');
    assert.equal(h.verifyArgs[0][0].token, '654321');
});

test('the email submit re-syncs the grid before reading the code and verifying', async () => {
    const h = makeHarness({
        seedStorage: {
            [KEY]: JSON.stringify({ channel: 'email', target: EMAIL, sentAt: Date.now() - 1000 })
        }
    });
    open(h);
    h.el('auth-otp-input').value = '';

    const seen = [];
    let verifyCallsAtSync = null;
    h.el('otp-grid').dispatchEvent = (event) => {
        seen.push(event.type);
        if (event.type === 'otp:sync') {
            verifyCallsAtSync = h.authCalls.verifyOtp;
            h.el('auth-otp-input').value = '123456';
        }
    };

    submitCode(h);
    await h.flush();

    assert.deepEqual(seen, ['otp:sync']);
    assert.equal(verifyCallsAtSync, 0);
    assert.equal(h.authCalls.verifyOtp, 1);
    assert.equal(h.verifyArgs[0][0].email, EMAIL);
    assert.equal(h.verifyArgs[0][0].type, 'email');
    assert.equal(h.verifyArgs[0][0].token, '123456');
});

