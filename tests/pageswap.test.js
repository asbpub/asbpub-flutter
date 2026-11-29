'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

const SOURCE = path.join(__dirname, '..', 'js', 'src', '00a-view-transition-pageswap.js');
const EVENTS = ['pageswap', 'pagereveal'];

const load = (userAgent) => {
    assert.ok(fs.existsSync(SOURCE), 'missing ' + SOURCE);
    const handlers = new Map();
    const window = {
        addEventListener(type, handler) { handlers.set(type, handler); },
        removeEventListener() { }
    };
    window.window = window;
    const context = { window, console, URL };
    if (userAgent) context.navigator = { userAgent };
    vm.createContext(context);
    vm.runInContext(fs.readFileSync(SOURCE, 'utf8'), context, {
        filename: path.basename(SOURCE)
    });
    return { handlers };
};

const handlerFor = (handlers, type) => {
    const handler = handlers.get(type);
    assert.equal(typeof handler, 'function', 'no ' + type + ' handler');
    return handler;
};

const tick = () => new Promise((resolve) => setTimeout(resolve, 0));

const fakeTransition = () => {
    const calls = { ready: 0, finished: 0, updateCallbackDone: 0 };
    const rejected = { ready: null, finished: null, updateCallbackDone: null };
    const thenable = (name) => ({
        then(_onFulfilled, onRejected) {
            calls[name] += 1;
            rejected[name] = onRejected;
        }
    });
    return {
        calls,
        rejected,
        transition: {
            ready: thenable('ready'),
            finished: thenable('finished'),
            updateCallbackDone: thenable('updateCallbackDone')
        }
    };
};

test('both document events register a transition handler', () => {
    const { handlers } = load();
    for (const type of EVENTS) handlerFor(handlers, type);
});

test('a missing viewTransition is tolerated on both events', () => {
    const { handlers } = load();
    for (const type of EVENTS) {
        const handler = handlerFor(handlers, type);
        assert.doesNotThrow(() => handler(undefined), type);
        assert.doesNotThrow(() => handler({}), type);
        assert.doesNotThrow(() => handler({ viewTransition: null }), type);
        assert.doesNotThrow(() => handler({ viewTransition: {} }), type);
    }
});

test('non-thenable values are ignored on both events', async () => {
    const { handlers } = load();
    for (const type of EVENTS) {
        const handler = handlerFor(handlers, type);
        let catchCalls = 0;
        const catchOnly = { catch() { catchCalls += 1; } };
        const transition = {
            ready: catchOnly,
            finished: 'not a promise',
            updateCallbackDone: 0
        };
        assert.doesNotThrow(() => handler({ viewTransition: transition }), type);
        await tick();
        assert.equal(catchCalls, 0, type + ' treated a catch-only object as a promise');
    }
});

test('pageswap marks all three promises handled', async () => {
    const { handlers } = load();
    const handler = handlerFor(handlers, 'pageswap');
    const fake = fakeTransition();
    assert.doesNotThrow(() => handler({ viewTransition: fake.transition }));
    await tick();
    assert.deepEqual(fake.calls, { ready: 1, finished: 1, updateCallbackDone: 1 });
});

test('pagereveal marks all three promises handled', async () => {
    const { handlers } = load();
    const handler = handlerFor(handlers, 'pagereveal');
    const fake = fakeTransition();
    assert.doesNotThrow(() => handler({ viewTransition: fake.transition }));
    await tick();
    assert.deepEqual(fake.calls, { ready: 1, finished: 1, updateCallbackDone: 1 });
});

test('rejecting promises on pageswap are handled', async () => {
    const { handlers } = load();
    const handler = handlerFor(handlers, 'pageswap');
    const fake = fakeTransition();
    handler({ viewTransition: fake.transition });
    await tick();
    for (const name of ['ready', 'finished', 'updateCallbackDone']) {
        assert.equal(typeof fake.rejected[name], 'function', name + ' has no rejection handler');
        assert.doesNotThrow(() => fake.rejected[name](new Error(name + ' rejected')), name);
    }
});

test('a rejecting updateCallbackDone on pagereveal is handled', async () => {
    const { handlers } = load();
    const handler = handlerFor(handlers, 'pagereveal');
    let rejection = null;
    const transition = {
        updateCallbackDone: {
            then(_onFulfilled, onRejected) { rejection = onRejected; }
        }
    };
    assert.doesNotThrow(() => handler({ viewTransition: transition }));
    await tick();
    assert.equal(typeof rejection, 'function', 'updateCallbackDone has no rejection handler');
    assert.doesNotThrow(() => rejection(new Error('update callback rejected')));
});

test('real rejected promises on pageswap raise no unhandled rejection', async () => {
    const { handlers } = load();
    const handler = handlerFor(handlers, 'pageswap');
    const sentinel = new Error('asb-pageswap-sentinel');
    const seen = [];
    const onUnhandled = (reason) => { if (reason === sentinel) seen.push(reason); };
    process.on('unhandledRejection', onUnhandled);
    try {
        const transition = {
            ready: Promise.reject(sentinel),
            finished: Promise.reject(sentinel),
            updateCallbackDone: Promise.reject(sentinel)
        };
        handler({ viewTransition: transition });
        await tick();
        await tick();
    } finally {
        process.off('unhandledRejection', onUnhandled);
    }
    assert.equal(seen.length, 0, 'an unhandled rejection escaped');
});

test('the handler does not skip without a known destination', async () => {
    const { handlers } = load();
    const fake = fakeTransition();
    let skipped = 0;
    fake.transition.skipTransition = () => { skipped += 1; };
    for (const type of EVENTS) {
        const handler = handlerFor(handlers, type);
        assert.doesNotThrow(() => handler({ viewTransition: fake.transition }), type);
    }
    await tick();
    assert.equal(skipped, 0);
});

const OPT_OUT_URLS = [
    'https://www.asbpub.ir/main/gift',
    'https://www.asbpub.ir/main/gift/',
    'https://www.asbpub.ir/main/gift/index.html',
    'https://www.asbpub.ir/main/gift?gift=GIFT-ABCD-EFGH',
    'https://www.asbpub.ir/library?gift=GIFT-ABCD-EFGH',
    'https://www.asbpub.ir/library/?gift=GIFT-ABCD-EFGH',
    'https://www.asbpub.ir/library.html?gift=GIFT-ABCD-EFGH',
    'https://www.asbpub.ir/payment-return',
    'https://www.asbpub.ir/payment-return/',
    'https://www.asbpub.ir/payment-return.html'
];

const OPT_IN_URLS = [
    'https://www.asbpub.ir/',
    'https://www.asbpub.ir/library',
    'https://www.asbpub.ir/library?tab=gifts',
    'https://www.asbpub.ir/library?next=gift',
    'https://www.asbpub.ir/main/next',
    'https://www.asbpub.ir/main/gift-post',
    'https://www.asbpub.ir/main/gift/extra',
    'https://www.asbpub.ir/payment-returned'
];

test('pageswap skips the transition when the destination opts out', () => {
    const { handlers } = load();
    const handler = handlerFor(handlers, 'pageswap');
    for (const url of OPT_OUT_URLS) {
        let skipped = 0;
        const fake = fakeTransition();
        fake.transition.skipTransition = () => { skipped += 1; };
        const event = { viewTransition: fake.transition, activation: { entry: { url } } };
        assert.doesNotThrow(() => handler(event), url);
        assert.equal(skipped, 1, url);
    }
});

test('pageswap leaves the transition alone for an opted-in destination', () => {
    const { handlers } = load();
    const handler = handlerFor(handlers, 'pageswap');
    for (const url of OPT_IN_URLS) {
        let skipped = 0;
        const fake = fakeTransition();
        fake.transition.skipTransition = () => { skipped += 1; };
        const event = { viewTransition: fake.transition, activation: { entry: { url } } };
        assert.doesNotThrow(() => handler(event), url);
        assert.equal(skipped, 0, url);
    }
});

test('pageswap tolerates a missing activation', () => {
    const { handlers } = load();
    const handler = handlerFor(handlers, 'pageswap');
    const activations = [
        undefined,
        null,
        {},
        { entry: null },
        { entry: {} },
        { entry: { url: null } },
        { entry: { url: '' } }
    ];
    for (const activation of activations) {
        let skipped = 0;
        const fake = fakeTransition();
        fake.transition.skipTransition = () => { skipped += 1; };
        const event = { viewTransition: fake.transition };
        if (activation !== undefined) event.activation = activation;
        assert.doesNotThrow(() => handler(event), JSON.stringify(activation));
        assert.equal(skipped, 0, JSON.stringify(activation));
    }
});

test('a malformed destination URL does not skip', () => {
    const { handlers } = load();
    const handler = handlerFor(handlers, 'pageswap');
    let skipped = 0;
    const fake = fakeTransition();
    fake.transition.skipTransition = () => { skipped += 1; };
    const event = { viewTransition: fake.transition, activation: { entry: { url: 'not a url' } } };
    assert.doesNotThrow(() => handler(event));
    assert.equal(skipped, 0);
});

test('a throwing skipTransition does not escape the handler', async () => {
    const { handlers } = load();
    const handler = handlerFor(handlers, 'pageswap');
    const fake = fakeTransition();
    fake.transition.skipTransition = () => { throw new Error('skip failed'); };
    const event = {
        viewTransition: fake.transition,
        activation: { entry: { url: 'https://www.asbpub.ir/main/gift' } }
    };
    assert.doesNotThrow(() => handler(event));
    await tick();
    assert.deepEqual(fake.calls, { ready: 1, finished: 1, updateCallbackDone: 1 });
});

test('the Android app skips every transition, on both events', () => {
    const { handlers } = load('Mozilla/5.0 (Linux; Android 15) Chrome/140 Mobile Safari/537.36 AsbApp/1');
    for (const type of EVENTS) {
        for (const url of OPT_IN_URLS) {
            let skipped = 0;
            const fake = fakeTransition();
            fake.transition.skipTransition = () => { skipped += 1; };
            handlerFor(handlers, type)({ viewTransition: fake.transition, activation: { entry: { url } } });
            assert.equal(skipped, 1, type + ' ' + url);
        }
    }
});

test('a plain browser keeps its transitions', () => {
    const { handlers } = load('Mozilla/5.0 (Linux; Android 15) Chrome/140 Mobile Safari/537.36');
    for (const url of OPT_IN_URLS) {
        let skipped = 0;
        const fake = fakeTransition();
        fake.transition.skipTransition = () => { skipped += 1; };
        handlerFor(handlers, 'pageswap')({ viewTransition: fake.transition, activation: { entry: { url } } });
        assert.equal(skipped, 0, url);
    }
});
