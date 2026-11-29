'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { makeHarness } = require('./auth-harness');

const CODE = '123456';

const submitCode = (h, code = CODE) => {
    h.el('auth-otp-input').value = code;
    h.el('otp-verify-form').fire('submit');
};

test('a second verify submit while the first is in flight sends nothing', async () => {
    const h = makeHarness();
    const first = h.deferVerify();

    submitCode(h);
    submitCode(h);
    submitCode(h);

    assert.equal(h.authCalls.verifyOtp, 1,
        'one code, one request: a spent code cannot be verified twice');

    first.resolve({ data: {}, error: null });
    await h.flush();
});

test('after a failed verification a new attempt is sent', async () => {
    const h = makeHarness();
    const first = h.deferVerify();

    submitCode(h);
    submitCode(h);
    assert.equal(h.authCalls.verifyOtp, 1);

    first.resolve({ data: {}, error: { message: 'turnstile said no' } });
    await h.flush();

    submitCode(h, '654321');
    assert.equal(h.authCalls.verifyOtp, 2,
        'the guard must clear once the in-flight request has settled');
});

test('a short code still answers before any request is made', async () => {
    const h = makeHarness();
    submitCode(h, '1234');
    assert.equal(h.authCalls.verifyOtp, 0);
    assert.notEqual(h.el('auth-status-msg').innerText, '');
});
