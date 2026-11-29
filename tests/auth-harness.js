'use strict';

const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

const AUTH_SOURCE = path.join(__dirname, '..', 'js/src/15-unified-auth-navigation-system.js');
const PHONE_SOURCE = path.join(__dirname, '..', 'js/src/05-phone-number.js');

const ELEMENT_IDS = [
    'global-auth-btn', 'global-auth-text', 'mobile-nav-profile', 'mobile-nav-profile-text',
    'mobile-nav-library', 'auth-modal-overlay', 'close-auth-modal', 'magic-link-form',
    'auth-email-input', 'auth-submit-btn', 'otp-verify-form', 'auth-otp-input',
    'otp-submit-btn', 'otp-back-btn', 'auth-status-msg', 'auth-modal-desc',
    'auth-modal-title', 'otp-grid',
    /* Phone-login additions. They are present in every harness even before the
       feature exists, so a test can tell "not wired yet" from "not in the DOM". */
    'auth-tabs', 'auth-tab-email', 'auth-tab-phone', 'auth-phone-input',
    'otp-resend-btn', 'auth-phone-notice'
];

const makeElement = (id) => {
    const classes = new Set();
    const listeners = new Map();
    return {
        id,
        attributes: {},
        dataset: {},
        style: {},
        innerText: '',
        textContent: '',
        value: '',
        disabled: false,
        noValidate: false,
        classList: {
            add: (name) => classes.add(name),
            remove: (name) => classes.delete(name),
            contains: (name) => classes.has(name)
        },
        getAttribute(name) { return name in this.attributes ? this.attributes[name] : null; },
        setAttribute(name, value) { this.attributes[name] = String(value); },
        addEventListener(type, fn) {
            if (!listeners.has(type)) listeners.set(type, []);
            listeners.get(type).push(fn);
        },
        removeEventListener(type, fn) {
            if (!listeners.has(type)) return;
            listeners.set(type, listeners.get(type).filter((item) => item !== fn));
        },
        dispatchEvent(event) {
            [...(listeners.get(event.type) || [])].forEach((fn) => fn.call(this, event));
            return true;
        },
        fire(type) {
            const event = { type, target: this, defaultPrevented: false, preventDefault() { this.defaultPrevented = true; } };
            [...(listeners.get(type) || [])].forEach((fn) => fn.call(this, event));
            return event;
        },
        listenerNames(type) { return (listeners.get(type) || []).map((fn) => fn.name); },
        appendChild(child) { this.textContent += child && child.textContent ? child.textContent : ''; },
        focus() {},
        reset() { this.value = ''; }
    };
};

const makeStorage = (seed, throws) => {
    const data = { ...seed };
    const disabled = () => { throw new Error('storage disabled'); };
    /* A real Storage object exposes every stored key as an enumerable own
       property, so `Object.keys(localStorage)` lists them. The auth module
       finds Supabase's own `sb-*-auth-token` entry that way; without this the
       stub answered getItem() but enumerated as nothing and the lookup fell
       through to "no session". */
    const RESERVED = new Set(['data', 'getItem', 'setItem', 'removeItem', 'key', 'length']);
    const store = {
        data,
        getItem: throws ? disabled : (key) => (key in data ? data[key] : null),
        setItem: throws ? disabled : (key, value) => {
            data[key] = String(value);
            expose(key);
        },
        removeItem: throws ? disabled : (key) => {
            delete data[key];
            if (!RESERVED.has(key)) delete store[key];
        },
        key: throws ? disabled : (index) => Object.keys(data)[index] || null,
        get length() {
            if (throws) throw new Error('storage disabled');
            return Object.keys(data).length;
        }
    };
    function expose(key) {
        if (RESERVED.has(key) || Object.prototype.hasOwnProperty.call(store, key)) return;
        Object.defineProperty(store, key, {
            enumerable: true,
            configurable: true,
            get: () => data[key],
            set: (value) => { data[key] = String(value); }
        });
    }
    Object.keys(data).forEach(expose);
    return store;
};

const makeHarness = (options = {}) => {
    const elements = new Map(ELEMENT_IDS.map((id) => [id, makeElement(id)]));
    /* A real form.reset() clears its fields. The stub has to as well, or a
       test cannot tell whether the modal cleared what the DOM would have. */
    elements.get('magic-link-form').reset = () => {
        elements.get('auth-email-input').value = '';
        elements.get('auth-phone-input').value = '';
    };
    elements.get('otp-verify-form').reset = () => { elements.get('auth-otp-input').value = ''; };
    elements.get('global-auth-btn').setAttribute('href', '#login');
    elements.get('mobile-nav-profile').setAttribute('href', '#login');
    /* The flag-off markup is the source of truth: the phone chrome starts
       hidden, and only the flag-on path may reveal it. */
    elements.get('auth-tabs').classList.add('hidden-element');
    elements.get('auth-phone-input').classList.add('hidden-element');
    elements.get('auth-phone-notice').classList.add('hidden-element');
    elements.get('otp-resend-btn').classList.add('hidden-element');
    elements.get('auth-tab-phone').setAttribute('tabindex', '-1');
    elements.get('auth-tab-email').setAttribute('tabindex', '0');
    /* The footer's own aria-label for the email back button; the module reads
       it during init and must put it back after a phone excursion. */
    elements.get('otp-back-btn').setAttribute('aria-label', 'بازگشت و اصلاح نشانی ایمیل');
    /* While the code step is hidden, the browser's innerText getter falls back
       to the markup's raw text, line break and indentation included. */
    elements.get('otp-back-btn').innerText = options.backText || '';

    const body = makeElement('body');
    const timers = new Map();
    let timerSeq = 0;
    let clockNow = 0;

    const flush = async () => {
        await Promise.resolve();
        await new Promise((resolve) => setImmediate(resolve));
        await Promise.resolve();
    };

    const setTimeoutFake = (fn, ms = 0) => {
        const id = (timerSeq += 1);
        timers.set(id, { due: clockNow + ms, fn });
        return id;
    };
    const clearTimeoutFake = (id) => timers.delete(id);

    const advance = async (ms) => {
        const target = clockNow + ms;
        for (;;) {
            const next = [...timers.entries()].sort((a, b) => a[1].due - b[1].due || a[0] - b[0])[0];
            if (!next || next[1].due > target) break;
            timers.delete(next[0]);
            clockNow = next[1].due;
            next[1].fn();
            await flush();
        }
        clockNow = target;
        await flush();
    };

    let resolveSession;
    let rejectSession;
    const sessionPromise = new Promise((resolve, reject) => {
        resolveSession = resolve;
        rejectSession = reject;
    });
    const authStateCallbacks = [];
    const authCalls = { getSession: 0, onAuthStateChange: 0, signInWithOtp: 0, verifyOtp: 0 };
    /* A queue per call lets a test hand the handler one scripted answer -- an
       error shape, or a promise that stays pending until the test settles it. */
    const signInQueue = [];
    const verifyQueue = [];
    /* Both calls keep the arguments they were handed: a resumed code step is
       only correct if it verifies the address it was restored for. */
    const signInArgs = [];
    const verifyArgs = [];
    const auth = {
        getSession() { authCalls.getSession += 1; return sessionPromise; },
        onAuthStateChange(callback) {
            authCalls.onAuthStateChange += 1;
            authStateCallbacks.push(callback);
            return { data: { subscription: { unsubscribe() {} } } };
        },
        signInWithOtp(...args) {
            authCalls.signInWithOtp += 1;
            signInArgs.push(args);
            const next = signInQueue.shift();
            return next ? next() : Promise.resolve({ error: null });
        },
        verifyOtp(...args) {
            authCalls.verifyOtp += 1;
            verifyArgs.push(args);
            const next = verifyQueue.shift();
            return next ? next() : Promise.resolve({ data: {}, error: null });
        },
        fetch() { return Promise.resolve({}); }
    };
    const turnstile = {
        renders: [],
        resets: [],
        render(element, renderOptions) {
            this.renders.push({ element, options: renderOptions });
            this.lastOptions = renderOptions;
            return 1;
        },
        reset(widgetId) { this.resets.push(widgetId); }
    };
    const localStorage = makeStorage(options.seedStorage || {}, options.storageThrows === true);

    /* A stand-in for the browser's fetch. Auth code that adds a deadline must
       be able to see exactly what the SDK was handed, so every call is kept. */
    const fetchCalls = [];
    const fetchImpl = (input, init = {}) => {
        fetchCalls.push({ input, init });
        if (options.fetch) return options.fetch(input, init);
        return Promise.resolve({
            ok: true,
            status: 200,
            headers: new Headers(),
            json: async () => ({}),
            text: async () => ''
        });
    };

    const clientCalls = [];
    const sdk = {
        createClient: (...args) => {
            clientCalls.push(args);
            return { auth };
        }
    };
    const windowListeners = new Map();
    const window = {
        location: { hash: options.hash || '', pathname: '/', search: '', href: '' },
        supabase: options.sdk === false ? undefined : sdk,
        asbReadingPrefs: { pull() {} },
        ASB_PHONE_LOGIN: options.phoneLogin === true,
        addEventListener(type, fn) {
            if (!windowListeners.has(type)) windowListeners.set(type, []);
            windowListeners.get(type).push(fn);
        },
        dispatchEvent() {}
    };
    const documentListeners = new Map();
    const document = {
        body,
        readyState: 'complete',
        visibilityState: 'visible',
        hidden: false,
        getElementById: (id) => elements.get(id) || null,
        querySelectorAll: () => [],
        addEventListener(type, fn) {
            if (!documentListeners.has(type)) documentListeners.set(type, []);
            documentListeners.get(type).push(fn);
        },
        removeEventListener(type, fn) {
            if (!documentListeners.has(type)) return;
            documentListeners.set(type, documentListeners.get(type).filter((item) => item !== fn));
        },
        fire(type, event = {}) {
            [...(documentListeners.get(type) || [])].forEach((fn) => fn(event));
        },
        listenerNames(type) {
            return (documentListeners.get(type) || []).map((fn) => fn.name);
        },
        createElement: (tag) => {
            const element = makeElement('created');
            element.tagName = String(tag).toUpperCase();
            return element;
        },
        createTextNode: (text) => ({ textContent: text })
    };

    class FakeEvent {
        constructor(type) { this.type = type; }
    }
    class FakeCustomEvent extends FakeEvent {
        constructor(type, init = {}) { super(type); this.detail = init.detail; }
    }

    const context = {
        window,
        document,
        navigator: { onLine: options.onLine !== false, userAgent: 'node-test' },
        localStorage,
        history: { replaceState() {} },
        location: window.location,
        Event: FakeEvent,
        CustomEvent: FakeCustomEvent,
        console,
        setImmediate,
        setTimeout: setTimeoutFake,
        clearTimeout: clearTimeoutFake,
        setInterval: () => 0,
        clearInterval: () => {},
        Date,
        fetch: fetchImpl,
        AbortController,
        AbortSignal,
        DOMException,
        URL,
        URLSearchParams,
        TextEncoder,
        TextDecoder,
        Response,
        Headers,
        Request,
        atob,
        btoa,
        structuredClone,
        queueMicrotask,
        crypto: require('node:crypto').webcrypto,
        /* The real SDK builds its Realtime client during createClient; the
           browser has WebSocket, the sandbox only needs the name to exist. */
        WebSocket: class WebSocketStub {}
    };
    /* A test may start with the Turnstile script still missing; the module
       must cope with `typeof turnstile === 'undefined'` on its own. */
    if (options.turnstile !== false) context.turnstile = turnstile;
    /* Opt-in only: the pending-login tests seed with the real clock, so making
       the fake clock the default would change their meaning. */
    if (options.fakeDate === true) {
        context.Date = class FakeDate extends Date {
            static now() { return clockNow; }
        };
    }
    window.document = document;
    vm.createContext(context);
    /* A phone helper may live in its own source file; load it before the auth
       module, exactly as the build will concatenate it. */
    if (fs.existsSync(PHONE_SOURCE)) {
        vm.runInContext(fs.readFileSync(PHONE_SOURCE, 'utf8'), context, { filename: '05-phone-number.js' });
    }
    vm.runInContext(fs.readFileSync(AUTH_SOURCE, 'utf8'), context, { filename: 'auth.js' });

    return {
        window,
        document,
        context,
        elements,
        turnstile,
        authCalls,
        authStateCallbacks,
        signInArgs,
        verifyArgs,
        fetchCalls,
        clientCalls,
        el: (id) => elements.get(id),
        fireWindow: (type, event = {}) => {
            [...(windowListeners.get(type) || [])].forEach((fn) => fn(event));
        },
        installSdk: () => { window.supabase = sdk; },
        queueSignInError: (error) => signInQueue.push(() => Promise.resolve({ error })),
        queueVerifyError: (error) => verifyQueue.push(() => Promise.resolve({ data: {}, error })),
        deferVerify: () => {
            let settle;
            const promise = new Promise((resolve, reject) => {
                settle = { resolve, reject };
            });
            verifyQueue.push(() => promise);
            return settle;
        },
        resolveSession: async (session) => {
            resolveSession({ data: { session } });
            await flush();
        },
        rejectSession: async (error) => {
            rejectSession(error);
            await flush();
        },
        emitAuthState: async (event, session) => {
            authStateCallbacks.forEach((callback) => callback(event, session));
            await flush();
        },
        /* Top-level const/let in the sandbox are lexical bindings, not window
           properties. This is how the phone tests reach PHONE_COPY and the
           named length/TTL constants without exposing them to users. */
        evaluate: (expression) => vm.runInContext(expression, context),
        now: () => (options.fakeDate === true ? clockNow : Date.now()),
        advance,
        flush
    };
};

module.exports = { makeHarness };
