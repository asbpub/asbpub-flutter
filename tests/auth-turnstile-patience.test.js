'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { makeHarness } = require('./auth-harness');

const open = (h) => h.el('global-auth-btn').fire('click');
const status = (h) => h.el('auth-status-msg');
const isError = (h) => status(h).classList.contains('error');
const submitEmail = (h) => {
    h.el('auth-email-input').value = 'reader@example.test';
    h.el('magic-link-form').fire('submit');
};

test('S1: before ten seconds the status stays empty and the button keeps its label', async () => {
    const h = makeHarness();
    open(h);
    const label = h.el('auth-submit-btn').innerText;
    assert.equal(h.el('auth-submit-btn').disabled, true);

    await h.advance(9999);

    assert.equal(status(h).innerText, '');
    assert.equal(h.el('auth-submit-btn').disabled, true);
    assert.equal(h.el('auth-submit-btn').innerText, label);
});

test('S2: at ten seconds a calm slow message appears without an error and without a reset', async () => {
    const h = makeHarness();
    open(h);

    await h.advance(10000);

    assert.notEqual(status(h).innerText, '');
    assert.equal(isError(h), false);
    assert.equal(h.el('auth-submit-btn').disabled, true);
    assert.equal(h.turnstile.resets.length, 0);
});

test('S3: a token before the give-up clears the slow message and uses the ready label', async () => {
    const ready = makeHarness();
    open(ready);
    ready.turnstile.lastOptions.callback('token-immediate');
    const readyLabel = ready.el('auth-submit-btn').innerText;
    assert.equal(ready.el('auth-submit-btn').disabled, false);

    const h = makeHarness();
    open(h);
    await h.advance(30000);
    assert.notEqual(status(h).innerText, '');

    h.turnstile.lastOptions.callback('token-at-thirty');

    assert.equal(status(h).innerText, '');
    assert.equal(h.el('auth-submit-btn').disabled, false);
    assert.equal(h.el('auth-submit-btn').innerText, readyLabel);
    assert.equal(h.turnstile.resets.length, 0);
});

test('S4: at forty-five seconds the error appears, the button opens, and send repeats the same error', async () => {
    const h = makeHarness();
    open(h);
    await h.advance(10000);
    const slow = status(h).innerText;
    assert.notEqual(slow, '');
    assert.equal(isError(h), false);

    await h.advance(35000);
    const failed = status(h).innerText;

    assert.notEqual(failed, '');
    assert.notEqual(failed, slow);
    assert.equal(isError(h), true);
    assert.equal(h.el('auth-submit-btn').disabled, false);
    assert.equal(h.turnstile.resets.length, 0);

    submitEmail(h);

    assert.equal(h.authCalls.signInWithOtp, 0);
    assert.equal(status(h).innerText, failed);
    assert.equal(isError(h), true);
});

test('S5: a token after the give-up clears the failure and the send carries it to the server', async () => {
    const h = makeHarness();
    open(h);
    await h.advance(45000);
    assert.equal(isError(h), true);

    h.turnstile.lastOptions.callback('token-after-give-up');

    assert.equal(status(h).innerText, '');
    assert.equal(h.el('auth-submit-btn').disabled, false);

    submitEmail(h);
    await h.flush();

    assert.equal(h.authCalls.signInWithOtp, 1);
    assert.equal(h.signInArgs[0][0].options.captchaToken, 'token-after-give-up');
});

test('S5: a token after the give-up does not clear a message it does not own', async () => {
    const h = makeHarness();
    open(h);
    await h.advance(45000);
    status(h).innerText = 'marker';

    h.turnstile.lastOptions.callback('token-after-give-up');

    assert.equal(status(h).innerText, 'marker');
});

test('S6: no timer ever resets the widget, at ten or at forty-five seconds', async () => {
    const h = makeHarness();
    open(h);

    await h.advance(10000);
    assert.equal(h.turnstile.resets.length, 0);
    await h.advance(35000);
    assert.equal(h.turnstile.resets.length, 0);
});

test('S7: an interactive challenge pauses both checkpoints and gets a fresh window afterwards', async () => {
    const h = makeHarness();
    open(h);
    const options = h.turnstile.lastOptions;

    options['before-interactive-callback']();
    await h.advance(60000);

    assert.equal(status(h).innerText, '');
    assert.equal(h.el('auth-submit-btn').disabled, true);
    assert.equal(h.turnstile.resets.length, 0);

    options['after-interactive-callback']();
    await h.advance(10000);

    assert.notEqual(status(h).innerText, '');
    assert.equal(isError(h), false);
    assert.equal(h.el('auth-submit-btn').disabled, true);

    await h.advance(35000);

    assert.notEqual(status(h).innerText, '');
    assert.equal(isError(h), true);
    assert.equal(h.el('auth-submit-btn').disabled, false);
});

test('S8: without the script, ten seconds is calm and forty-five seconds gives up', async () => {
    const h = makeHarness({ turnstile: false });
    open(h);

    await h.advance(10000);
    assert.notEqual(status(h).innerText, '');
    assert.equal(isError(h), false);
    assert.equal(h.el('auth-submit-btn').disabled, true);

    await h.advance(35000);
    assert.notEqual(status(h).innerText, '');
    assert.equal(isError(h), true);
    assert.equal(h.el('auth-submit-btn').disabled, false);

    submitEmail(h);
    assert.equal(h.authCalls.signInWithOtp, 0);
    assert.equal(isError(h), true);
});

test('S8: the checkpoints run from the start of the check, not from the render', async () => {
    const h = makeHarness({ turnstile: false });
    open(h);

    await h.advance(5000);
    h.context.turnstile = h.turnstile;
    await h.advance(100);
    assert.equal(h.turnstile.renders.length, 1);

    await h.advance(4900);
    assert.notEqual(status(h).innerText, '');
    assert.equal(isError(h), false);
});

test('S9: a restored code step never shows either security message', async () => {
    const seedStorage = {
        asb_pending_login: JSON.stringify({
            channel: 'email',
            target: 'reader@example.test',
            sentAt: Date.now()
        })
    };
    const h = makeHarness({ seedStorage });
    open(h);

    assert.equal(h.el('magic-link-form').classList.contains('hidden-element'), true);
    assert.equal(h.el('otp-verify-form').classList.contains('hidden-element'), false);

    await h.advance(10000);
    assert.equal(status(h).innerText, '');

    await h.advance(35000);
    assert.equal(status(h).innerText, '');
    assert.equal(isError(h), false);
});

test('S10: the slow message never overwrites or clears another message', async () => {
    const h = makeHarness();
    open(h);
    h.el('magic-link-form').fire('submit');
    const before = status(h).innerText;
    assert.notEqual(before, '');
    assert.equal(isError(h), true);

    await h.advance(10000);
    assert.equal(status(h).innerText, before);

    h.turnstile.lastOptions.callback('token-with-other-message');
    assert.equal(status(h).innerText, before);
});

test('S10: the failure message replaces the slow message', async () => {
    const h = makeHarness();
    open(h);
    await h.advance(10000);
    const slow = status(h).innerText;
    assert.notEqual(slow, '');

    await h.advance(35000);
    assert.notEqual(status(h).innerText, slow);
    assert.equal(isError(h), true);
});

test('S4 boundary: 44,999 ms is still waiting; 45,000 ms fails', async () => {
    const h = makeHarness();
    open(h);

    await h.advance(44999);
    assert.equal(isError(h), false);
    assert.equal(h.el('auth-submit-btn').disabled, true);

    await h.advance(1);
    assert.notEqual(status(h).innerText, '');
    assert.equal(isError(h), true);
    assert.equal(h.el('auth-submit-btn').disabled, false);
});

test('S8: a late SDK starts the clock at the check, not at the render', async () => {
    const h = makeHarness({ sdk: false, turnstile: false });
    open(h);

    await h.advance(5000);
    h.installSdk();
    await h.advance(100);

    await h.advance(4900);
    h.context.turnstile = h.turnstile;
    await h.advance(100);
    assert.equal(h.turnstile.renders.length, 1);

    await h.advance(40000);

    assert.notEqual(status(h).innerText, '');
    assert.equal(isError(h), true);
    assert.equal(h.el('auth-submit-btn').disabled, false);
});

test('expired-callback starts a fresh pair after the old token is gone', async () => {
    const h = makeHarness();
    open(h);
    h.turnstile.lastOptions.callback('token-1');
    assert.equal(h.el('auth-submit-btn').disabled, false);

    await h.advance(10000);
    assert.equal(status(h).innerText, '');

    h.turnstile.lastOptions['expired-callback']();
    await h.advance(10000);
    assert.notEqual(status(h).innerText, '');
    assert.equal(isError(h), false);

    await h.advance(35000);
    assert.notEqual(status(h).innerText, '');
    assert.equal(isError(h), true);
    assert.equal(h.el('auth-submit-btn').disabled, false);
});

test('the change-email button starts a fresh pair for the new wait', async () => {
    const h = makeHarness();
    open(h);
    h.turnstile.lastOptions.callback('token-1');
    submitEmail(h);
    await h.flush();
    assert.equal(h.el('otp-verify-form').classList.contains('hidden-element'), false);

    h.el('otp-back-btn').fire('click');
    assert.equal(h.el('magic-link-form').classList.contains('hidden-element'), false);
    assert.equal(status(h).innerText, '');

    await h.advance(10000);

    assert.notEqual(status(h).innerText, '');
    assert.equal(isError(h), false);
});

test('a slow check stays slow across a close and reopen without a new wait', async () => {
    const h = makeHarness();
    open(h);
    await h.advance(12000);
    h.el('close-auth-modal').fire('click');

    open(h);

    assert.notEqual(status(h).innerText, '');
    assert.equal(isError(h), false);
    assert.equal(h.el('auth-submit-btn').disabled, true);
});

test('the two messages are exactly the owner strings', async () => {
    /* The ZWNJ is spelled as an escape so it cannot be lost in editing. */
    const slow = 'بررسی امنیتی به\u200cدلیل کندی اینترنت کمی بیش\u200cتر طول می\u200cکشد؛ لطفاً صبر کنید.';
    const failed = 'بررسی امنیتی بارگذاری نشد. لطفاً اتصال اینترنت خود را بررسی و صفحه را تازه کنید.';

    const h = makeHarness();
    open(h);
    await h.advance(10000);
    assert.equal(status(h).innerText, slow);

    await h.advance(35000);
    assert.equal(status(h).innerText, failed);
});
