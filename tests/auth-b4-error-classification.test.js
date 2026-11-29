'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { makeHarness } = require('./auth-harness');

const NETWORK = 'ارتباط با سرور برقرار نشد. لطفاً اتصال اینترنت خود را بررسی کنید.';
const RATE_LIMIT = 'تعداد درخواست‌ها بیش از حد مجاز است. لطفاً کمی بعد دوباره تلاش کنید.';
const CAPTCHA = 'تأیید امنیتی ناموفق بود. لطفاً دوباره تلاش کنید.';
const BLOCKED = 'درخواست موقتاً مسدود شد. لطفاً چند دقیقه‌ی دیگر دوباره تلاش کنید.';
const OTP_REJECTED = 'کد واردشده نامعتبر یا منقضی شده‌است.';
const VERIFY_FAILED = 'بررسی کد با خطا مواجه شد. لطفاً دوباره تلاش کنید.';
const VERIFY_UNKNOWN = 'خطای نامشخص از سمت سرور.';

const sendCode = async (h, error) => {
    h.turnstile.lastOptions.callback('turnstile-token');
    h.el('auth-email-input').value = 'reader@example.test';
    h.queueSignInError(error);
    h.el('magic-link-form').fire('submit');
    await h.flush();
    return h.el('auth-status-msg').innerText;
};

const verifyCode = async (h, error) => {
    h.el('auth-otp-input').value = '123456';
    h.queueVerifyError(error);
    h.el('otp-verify-form').fire('submit');
    await h.flush();
    return h.el('auth-status-msg').innerText;
};

test('a send failure is read by its status, not by its English sentence', async () => {
    const h = makeHarness();
    const shown = await sendCode(h, {
        name: 'AuthApiError', status: 429, code: 'over_email_send_rate_limit', message: 'Request rejected'
    });
    assert.equal(shown, RATE_LIMIT);
});

test('a retryable fetch error is a network failure even when the message says nothing', async () => {
    const h = makeHarness();
    const shown = await sendCode(h, {
        name: 'AuthRetryableFetchError', status: 0, message: 'Request failed'
    });
    assert.equal(shown, NETWORK);
});

test('a captcha rejection is recognised by its code when the message does not say captcha', async () => {
    const h = makeHarness();
    const shown = await sendCode(h, {
        name: 'AuthApiError', status: 400, code: 'captcha_failed', message: 'Unprocessable entity'
    });
    assert.equal(shown, CAPTCHA);
});

test('the old sentence checks still answer when no structure is present', async () => {
    const h = makeHarness();
    const shown = await sendCode(h, { message: '{}' });
    assert.equal(shown, BLOCKED);
});

test('an expired OTP is recognised by status and code alone', async () => {
    const h = makeHarness();
    const shown = await verifyCode(h, {
        name: 'AuthApiError', status: 403, code: 'otp_expired', message: 'Request rejected'
    });
    assert.equal(shown, OTP_REJECTED);
});

test('a rate-limited verification reuses the existing rate-limit sentence', async () => {
    const h = makeHarness();
    const shown = await verifyCode(h, {
        name: 'AuthApiError', status: 429, message: 'Request rejected'
    });
    assert.equal(shown, RATE_LIMIT);
});

test('an aborted verification is shown as a network failure', async () => {
    const h = makeHarness();
    const shown = await verifyCode(h, {
        name: 'AuthRetryableFetchError', status: 0, message: 'The operation was aborted.'
    });
    assert.equal(shown, NETWORK);
});

test('the verify sentence fallback still recognises invalid and expired wording', async () => {
    const h = makeHarness();
    const shown = await verifyCode(h, { message: 'Token has expired or is invalid' });
    assert.equal(shown, OTP_REJECTED);
});

test('an unrecognised verification error keeps the generic sentence', async () => {
    const h = makeHarness();
    const shown = await verifyCode(h, { name: 'AuthApiError', status: 400, message: 'Unprocessable entity' });
    assert.equal(shown, VERIFY_FAILED);
});

test('an error with no message at all keeps the unknown-server sentence', async () => {
    const h = makeHarness();
    const shown = await verifyCode(h, { message: '{}' });
    assert.equal(shown, VERIFY_UNKNOWN);
});
