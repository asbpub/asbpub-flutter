'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { makeHarness, requestLike, networkResponse } = require('./sw-harness');

test('cross-origin GETs outside the offline asset allowlist never reach respondWith', async () => {
    const h = makeHarness();
    const urls = [
        'https://trustseal.enamad.ir/logo.aspx?id=7468132&Code=example',
        'https://www.gstatic.com/firebasejs/10.12.0/firebase-app.js',
        'https://cdn.jsdelivr.net/npm/@vercel/speed-insights@2.0.0/dist/index.mjs',
        'https://challenges.cloudflare.com/turnstile/v0/api.js'
    ];

    for (const url of urls) {
        const { event } = await h.fireFetch(requestLike(url, { mode: 'cors' }));
        assert.equal(event.responded, false, url);
    }
    assert.equal(h.fetchCalls.length, 0);
});

test('a same-origin offline cache miss resolves to Response.error(), not undefined', async () => {
    const h = makeHarness();
    const { event, response } = await h.fireFetch(
        requestLike(h.origin + '/images/icons/asblogo.svg')
    );

    assert.equal(event.responded, true);
    assert.ok(response instanceof Response, 'respondWith must resolve to a Response');
    assert.equal(response.type, 'error');
    assert.equal(response.status, 0);
});

test('an offline navigation with no saved copy resolves to a Response, not null', async () => {
    const h = makeHarness();
    const { event, response } = await h.fireFetch(
        requestLike(h.origin + '/some-work-without-a-saved-copy', { mode: 'navigate', accept: 'text/html' })
    );

    assert.equal(event.responded, true);
    assert.ok(response instanceof Response, 'a navigation fallback cannot be null');
    assert.equal(response.type, 'error');
});

test('a core asset that fails to fetch with no cached copy resolves to Response.error()', async () => {
    const h = makeHarness();
    const { event, response } = await h.fireFetch(
        requestLike(h.origin + '/css/style.css', { accept: 'text/css' })
    );

    assert.equal(event.responded, true);
    assert.ok(response instanceof Response, 'respondWith must resolve to a Response');
    assert.equal(response.type, 'error');
});

test('offline assets on the allowlisted host are still served from asb-offline-pages', async () => {
    const h = makeHarness();
    const coverUrl = 'https://www.asbpub.ir/main/novel/some-novel/some-novel-cover.webp';
    h.seed('asb-offline-pages', coverUrl, networkResponse('cover'));

    const { event, response } = await h.fireFetch(requestLike(coverUrl));

    assert.equal(event.responded, true);
    assert.equal(response.label, 'cover');
});

test('/api/ and /sb/ requests keep bypassing the worker', async () => {
    const h = makeHarness();

    for (const path of ['/api/content/chunk?slug=x&index=0', '/sb/auth/v1/token?grant_type=otp']) {
        const { event } = await h.fireFetch(requestLike(h.origin + path, { mode: 'cors', accept: 'application/json' }));
        assert.equal(event.responded, false, path);
    }
    assert.equal(h.fetchCalls.length, 0);
});

test('style.css and main.js stay network-first and cache the fresh copy', async () => {
    const h = makeHarness();
    h.setFetch((request) => Promise.resolve(networkResponse(new URL(request.url).pathname)));

    for (const file of ['/css/style.css', '/js/main.js']) {
        const { response } = await h.fireFetch(requestLike(h.origin + file, { accept: 'text/css' }));
        assert.equal(response.label, file);
    }
    await h.flush();

    const entries = h.entries('asb-cache-dev');
    assert.ok(entries.includes(h.origin + '/css/style.css'), entries.join('\n'));
    assert.ok(entries.includes(h.origin + '/js/main.js'), entries.join('\n'));
});

test('a saved work page is served offline under the spelling it was saved with', async () => {
    const h = makeHarness();
    h.seed('asb-offline-pages', h.origin + '/library', networkResponse('library-page'));

    const { response } = await h.fireFetch(
        requestLike(h.origin + '/library', { mode: 'navigate', accept: 'text/html' })
    );

    assert.equal(response.label, 'library-page');
});

test('a core asset is served from the main cache when the network is down', async () => {
    const h = makeHarness();
    h.seed('asb-cache-dev', h.origin + '/css/style.css', networkResponse('cached-style'));

    const { event, response } = await h.fireFetch(
        requestLike(h.origin + '/css/style.css', { accept: 'text/css' })
    );

    assert.equal(event.responded, true);
    assert.equal(response.label, 'cached-style');
});

test('an allowlisted host with no cached copy resolves to Response.error()', async () => {
    const h = makeHarness();
    const { event, response } = await h.fireFetch(
        requestLike('https://www.asbpub.ir/main/novel/some-novel/missing-cover.webp')
    );

    assert.equal(event.responded, true);
    assert.ok(response instanceof Response, 'respondWith must resolve to a Response');
    assert.equal(response.type, 'error');
    assert.equal(h.fetchCalls.length, 1);
});

test('non-GET and non-http requests return before respondWith', async () => {
    const h = makeHarness();
    const requests = [
        requestLike('https://trustseal.enamad.ir/logo.aspx?id=1', { method: 'POST' }),
        requestLike('https://www.asbpub.ir/main/novel/some-novel/cover.webp', { method: 'POST' }),
        requestLike('ftp://files.example.test/book.zip'),
        requestLike(h.origin + '/api/content/chunk?slug=x&index=0', { method: 'POST' })
    ];

    for (const request of requests) {
        const { event } = await h.fireFetch(request);
        assert.equal(event.responded, false, request.method + ' ' + request.url);
    }
    assert.equal(h.fetchCalls.length, 0);
});

test('a saved page requested under another spelling answers with a 302 redirect', async () => {
    const h = makeHarness();
    h.seed('asb-offline-pages', h.origin + '/library', networkResponse('library-page'));

    const { response } = await h.fireFetch(
        requestLike(h.origin + '/library/', { mode: 'navigate', accept: 'text/html' })
    );

    assert.equal(response.status, 302);
    assert.equal(response.headers.get('location'), h.origin + '/library');
});

test('offline, a page with no saved copy sends a reader with downloads to the saved library', async () => {
    const h = makeHarness();
    h.seed('asb-offline-pages', h.origin + '/library', networkResponse('library-page'));

    const { response } = await h.fireFetch(
        requestLike(h.origin + '/', { mode: 'navigate', accept: 'text/html' })
    );

    assert.equal(response.status, 302);
    assert.equal(response.headers.get('location'), h.origin + '/library');
});

test('a frame page (home) is answered from the phone first and refreshed behind it', async () => {
    let fetched = 0;
    const h = makeHarness({ fetchImpl: () => { fetched += 1; return Promise.resolve(networkResponse('fresh-home')); } });
    h.seed('asb-cache-dev', h.origin + '/', networkResponse('cached-home'));

    const { response } = await h.fireFetch(
        requestLike(h.origin + '/', { mode: 'navigate', accept: 'text/html' })
    );

    assert.equal(response.label, 'cached-home');
    assert.equal(fetched, 1);
});

test('a work page still goes to the network first, never to a kept copy', async () => {
    const h = makeHarness({ fetchImpl: () => Promise.resolve(networkResponse('fresh-work')) });
    const { response } = await h.fireFetch(
        requestLike(h.origin + '/short-story/philip-k-dick/roog', { mode: 'navigate', accept: 'text/html' })
    );
    assert.equal(response.label, 'fresh-work');
});

test('offline, a page that is not a work and has no copy sends the reader to the library kept by the frame', async () => {
    const h = makeHarness();
    h.seed('asb-cache-dev', h.origin + '/library', networkResponse('library-frame'));

    const { response } = await h.fireFetch(
        requestLike(h.origin + '/tags/some-tag', { mode: 'navigate', accept: 'text/html' })
    );

    assert.equal(response.status, 302);
    assert.equal(response.headers.get('location'), h.origin + '/library');
});

test('offline, a work that is not on the phone answers with the small offline page, not an error', async () => {
    const h = makeHarness();
    const { response } = await h.fireFetch(
        requestLike(h.origin + '/short-story/v-e-thiessen/there-will-be-school-tomorrow', { mode: 'navigate', accept: 'text/html' })
    );
    assert.equal(response.status, 200);
    assert.match(response.headers.get('content-type') || '', /text\/html/);
});
