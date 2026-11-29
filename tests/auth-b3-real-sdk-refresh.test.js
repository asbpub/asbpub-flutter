'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const { makeHarness } = require('./auth-harness');

const VENDOR = path.join(__dirname, '..', 'vendor/supabase-js-2.118.0.min.js');
const STORAGE_KEY = 'sb-www-auth-token';

const hangingFetch = (input, init = {}) => new Promise((resolve, reject) => {
    const signal = init.signal;
    if (!signal) return; // an unwrapped request stays pending and the test fails on its assertions
    signal.addEventListener('abort', () => {
        reject(new DOMException('The operation was aborted.', 'AbortError'));
    }, { once: true });
});

const expiredSession = () => ({
    access_token: 'expired-token',
    refresh_token: 'refresh-token-1',
    token_type: 'bearer',
    expires_in: 3600,
    expires_at: Math.floor(Date.now() / 1000) - 3600,
    user: { id: 'reader-1', email: 'reader@example.test' }
});

test('an aborted refresh, in the real SDK, is retryable and keeps the stored session', async () => {
    const h = makeHarness({ fetch: hangingFetch });

    const args = h.clientCalls[0];
    assert.ok(args, 'the auth client must be created');
    const clientOptions = args[2];
    assert.ok(clientOptions && clientOptions.global && typeof clientOptions.global.fetch === 'function',
        'the client must be handed the deadline wrapper');

    vm.runInContext(fs.readFileSync(VENDOR, 'utf8'), h.context, { filename: 'supabase-js' });
    h.context.localStorage.setItem(STORAGE_KEY, JSON.stringify(expiredSession()));

    const client = h.context.supabase.createClient('https://www.asbpub.ir/sb', 'anon', {
        global: { fetch: clientOptions.global.fetch },
        auth: {
            storage: h.context.localStorage,
            storageKey: STORAGE_KEY,
            autoRefreshToken: false,
            persistSession: true,
            detectSessionInUrl: false
        }
    });

    const events = [];
    client.auth.onAuthStateChange((event) => { events.push(event); });

    const answer = client.auth.getSession();
    await h.flush();

    assert.equal(h.fetchCalls.length, 1, 'the refresh request must go out');
    assert.match(String(h.fetchCalls[0].input), /\/auth\/v1\/token/);
    assert.ok(h.fetchCalls[0].init.signal, 'the request must carry the deadline wrapper signal');

    /* The SDK retries a retryable refresh failure with its own backoff, each
       attempt carrying this deadline; run fake time until it gives up. */
    for (let i = 0; i < 10; i += 1) await h.advance(60000);
    const result = await answer;

    assert.equal(result.error && result.error.name, 'AuthRetryableFetchError',
        'the SDK must see an aborted request as a retryable fetch failure');
    assert.equal(h.context.localStorage.getItem(STORAGE_KEY) !== null, true,
        'the stored session must not be cleared by a retryable failure');
    assert.equal(JSON.parse(h.context.localStorage.getItem(STORAGE_KEY)).refresh_token, 'refresh-token-1');
    assert.equal(events.includes('SIGNED_OUT'), false, 'an aborted refresh is not a sign-out');
});
