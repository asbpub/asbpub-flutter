'use strict';

const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

const SW_SOURCE = path.join(__dirname, '..', 'sw.src.js');
const SITE_ORIGIN = 'https://asbpub.ir';

/* A request-shaped object is enough for this worker: it reads url, method,
   mode and the Accept header, never the body. */
const requestLike = (url, options = {}) => ({
    url,
    method: options.method || 'GET',
    mode: options.mode || 'no-cors',
    headers: {
        get(name) {
            return String(name).toLowerCase() === 'accept' ? (options.accept || '') : null;
        }
    }
});

/* CacheStorage keeps the response as a value. This stands in for any response
   the network produced, and its label is how a test tells them apart. */
const networkResponse = (label, status = 200) => {
    const response = {
        label,
        status,
        ok: status >= 200 && status < 300,
        type: 'basic',
        clone() { return networkResponse(label, status); }
    };
    return response;
};

const makeHarness = (options = {}) => {
    const origin = options.origin || SITE_ORIGIN;
    const stores = new Map();
    const listeners = new Map();
    const fetchCalls = [];

    let fetchImpl = options.fetchImpl || (() => Promise.reject(new Error('offline')));

    const cacheStore = (name) => {
        if (!stores.has(name)) stores.set(name, new Map());
        return stores.get(name);
    };

    const matchIn = (name, input, matchOptions = {}) => {
        const store = stores.get(name);
        if (!store) return undefined;
        const target = new URL(typeof input === 'string' ? input : input.url);
        for (const [key, value] of store) {
            const candidate = new URL(key);
            const same = matchOptions.ignoreSearch
                ? candidate.origin === target.origin && candidate.pathname === target.pathname
                : candidate.href === target.href;
            if (same) return value;
        }
        return undefined;
    };

    const cacheFor = (name) => ({
        async add(input) {
            const url = typeof input === 'string' ? input : input.url;
            const response = await fetchImpl(requestLike(url));
            if (!response || !response.ok) throw new Error('cache.add failed');
            cacheStore(name).set(new URL(url).href, response);
        },
        async put(input, response) {
            const url = typeof input === 'string' ? input : input.url;
            cacheStore(name).set(new URL(url).href, response);
        },
        async match(input, matchOptions) {
            return matchIn(name, input, matchOptions);
        },
        async delete(input) {
            return cacheStore(name).delete(new URL(typeof input === 'string' ? input : input.url).href);
        }
    });

    const caches = {
        async open(name) { return cacheFor(name); },
        async match(input, matchOptions) {
            for (const name of stores.keys()) {
                const hit = matchIn(name, input, matchOptions);
                if (hit) return hit;
            }
            return undefined;
        },
        async keys() { return Array.from(stores.keys()); },
        async delete(name) { return stores.delete(name); }
    };

    const context = {
        URL,
        Response,
        Request,
        console,
        Promise,
        Set,
        Map,
        caches,
        clients: {
            matchAll: async () => [],
            claim: async () => { },
            openWindow: async () => null
        },
        registration: { showNotification: async () => { } },
        location: new URL(origin + '/sw.js'),
        fetch(input) {
            const url = typeof input === 'string' ? input : input.url;
            fetchCalls.push(url);
            return fetchImpl(input);
        },
        addEventListener(type, fn) {
            if (!listeners.has(type)) listeners.set(type, []);
            listeners.get(type).push(fn);
        }
    };
    context.self = context;
    context.globalThis = context;
    vm.createContext(context);
    vm.runInContext(fs.readFileSync(SW_SOURCE, 'utf8'), context, { filename: 'sw.src.js' });

    const dispatch = (type, extra = {}) => {
        const event = {
            type,
            waited: [],
            responded: false,
            respondWith(value) {
                this.responded = true;
                this.responsePromise = Promise.resolve(value);
            },
            waitUntil(promise) { this.waited.push(promise); },
            ...extra
        };
        for (const fn of listeners.get(type) || []) fn(event);
        return event;
    };

    const fireFetch = async (request) => {
        const event = dispatch('fetch', { request });
        if (!event.responded) return { event, response: undefined };
        const response = await event.responsePromise;
        return { event, response };
    };

    const flush = async () => {
        await Promise.resolve();
        await new Promise((resolve) => setImmediate(resolve));
        await Promise.resolve();
    };

    return {
        origin,
        fetchCalls,
        setFetch(fn) { fetchImpl = fn; },
        seed(cacheName, url, response) {
            cacheStore(cacheName).set(new URL(url).href, response);
        },
        entries(cacheName) {
            return Array.from((stores.get(cacheName) || new Map()).keys());
        },
        fireFetch,
        dispatch,
        flush
    };
};

module.exports = { makeHarness, requestLike, networkResponse, SITE_ORIGIN };
