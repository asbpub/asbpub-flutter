'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { makeHarness } = require('./auth-harness');

const SOURCE = path.join(__dirname, '..', 'js/src/15-unified-auth-navigation-system.js');

const AUTH_URLS = {
    otp: 'https://www.asbpub.ir/sb/auth/v1/otp',
    verify: 'https://www.asbpub.ir/sb/auth/v1/verify',
    refresh: 'https://www.asbpub.ir/sb/auth/v1/token?grant_type=refresh_token',
    other: 'https://www.asbpub.ir/sb/auth/v1/user'
};

const EXPECTED_MS = { otp: 45000, verify: 30000, refresh: 15000, other: 30000 };

const wrapperOf = (h) => {
    const args = h.clientCalls[0];
    assert.ok(args, 'the auth client must be created');
    const options = args[2];
    assert.ok(options && options.global && typeof options.global.fetch === 'function',
        'the auth client must receive a deadline wrapper as its global fetch');
    return options.global.fetch;
};

const hangingFetch = (input, init = {}) => new Promise((resolve, reject) => {
    const signal = init.signal;
    if (!signal) return; // a request without the wrapper's signal stays pending: the test then times out
    signal.addEventListener('abort', () => {
        reject(new DOMException('The operation was aborted.', 'AbortError'));
    }, { once: true });
});

const identity = () => ({
    user: { id: 'reader-1', email: 'reader@example.test', user_metadata: { full_name: 'Reader' } }
});

for (const [purpose, url] of Object.entries(AUTH_URLS)) {
    test(`the ${purpose} request keeps its own deadline`, async () => {
        const h = makeHarness({ fetch: hangingFetch });
        const authFetch = wrapperOf(h);

        let outcome = null;
        const pending = authFetch(url, {}).then(
            () => { outcome = 'resolved'; },
            (error) => { outcome = error.name; }
        );
        await h.flush();

        assert.equal(h.fetchCalls.length, 1);
        assert.ok(h.fetchCalls[0].init.signal, 'the request must carry a signal even though the SDK passed none');
        assert.equal(h.fetchCalls[0].init.signal.aborted, false);

        await h.advance(EXPECTED_MS[purpose] - 100);
        assert.equal(h.fetchCalls[0].init.signal.aborted, false, 'nothing may abort before the deadline');

        await h.advance(100);
        assert.equal(h.fetchCalls[0].init.signal.aborted, true);
        await pending;
        assert.equal(outcome, 'AbortError');
    });
}

test('a non-auth request is handed through untouched', async () => {
    const h = makeHarness();
    const authFetch = wrapperOf(h);

    await authFetch('https://www.asbpub.ir/sb/rest/v1/works', { headers: { Accept: 'application/json' } });

    assert.equal(h.fetchCalls.length, 1);
    assert.equal(h.fetchCalls[0].init.signal, undefined, 'only /auth/v1/ requests are wrapped');
    assert.deepEqual(h.fetchCalls[0].init.headers, { Accept: 'application/json' });
});

test('a signal the SDK passes is forwarded, so its abort still wins', async () => {
    const h = makeHarness({ fetch: hangingFetch });
    const authFetch = wrapperOf(h);
    const outer = new AbortController();

    const pending = authFetch(AUTH_URLS.refresh, { signal: outer.signal }).catch((error) => error.name);
    await h.flush();

    const inner = h.fetchCalls[0].init.signal;
    assert.ok(inner);
    assert.notEqual(inner, outer.signal);

    outer.abort();
    assert.equal(inner.aborted, true);
    assert.equal(await pending, 'AbortError');
});

test('an aborted session answer does not sign the reader out', async () => {
    const h = makeHarness({ seedStorage: { 'asb-cached-identity': JSON.stringify(identity()) } });

    await h.rejectSession(new DOMException('The operation was aborted.', 'AbortError'));

    assert.equal(h.document.body.classList.contains('user-is-logged-in'), true,
        'an aborted refresh proves nothing about the session');
    assert.equal(h.el('global-auth-btn').getAttribute('href'), '/profile');
    assert.ok(h.context.localStorage.getItem('asb-cached-identity'), 'the cached identity must survive');
    assert.equal(h.context.localStorage.getItem('asb_pending_purge'), null);
});

test('the deadline is built from AbortController, not AbortSignal.timeout', () => {
    const source = fs.readFileSync(SOURCE, 'utf8');
    assert.equal(/AbortSignal\.timeout\s*\(/.test(source), false,
        'older Android browsers and Safari before 16.1 do not have it');
    assert.match(source, /new AbortController\(\)/);
    assert.match(source, /setTimeout\(\(\) => controller\.abort\(\), deadline\)/);
});

test('each purpose keeps the agreed number of milliseconds', () => {
    const source = fs.readFileSync(SOURCE, 'utf8');
    const block = source.slice(source.indexOf('AUTH_REQUEST_DEADLINES_MS = {'));
    const value = (name) => Number((block.match(new RegExp(name + ':\\s*(\\d+)')) || [])[1]);
    assert.equal(value('otp'), 45000);
    assert.equal(value('verify'), 30000);
    assert.equal(value('refresh'), 15000);
    assert.equal(value('other'), 30000);
});
