'use strict';

const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

const READER_SOURCE = path.join(__dirname, '..', 'js', 'src', '14-e-reader-engine.js');
const PROGRESS_SOURCE = path.join(__dirname, '..', 'js', 'src', '13a-progress-store.js');
const TIMER_ERROR = 'timer received a non-function first argument';

const makeClassList = (initial = []) => {
    const names = new Set(initial);
    return {
        add(...list) { list.forEach((name) => names.add(name)); },
        remove(...list) { list.forEach((name) => names.delete(name)); },
        contains(name) { return names.has(name); },
        toggle(name, force) {
            const on = force === undefined ? !names.has(name) : Boolean(force);
            if (on) names.add(name);
            else names.delete(name);
            return on;
        },
        toString() { return Array.from(names).join(' '); }
    };
};

const makeStyle = () => ({
    display: '',
    width: '',
    height: '',
    setProperty(name, value) { this[name] = value; },
    removeProperty(name) { delete this[name]; },
    getPropertyValue(name) { return this[name] || ''; }
});

const makeElement = (tagName, id = '') => {
    const listeners = new Map();
    const element = {
        tagName: String(tagName || 'DIV').toUpperCase(),
        id,
        dataset: {},
        style: makeStyle(),
        classList: makeClassList(),
        attributes: {},
        children: [],
        childNodes: [],
        parentElement: null,
        parentNode: null,
        firstChild: null,
        lastChild: null,
        textContent: '',
        innerText: '',
        innerHTML: '',
        value: '',
        checked: false,
        disabled: false,
        hidden: false,
        offsetTop: 0,
        offsetLeft: 0,
        offsetWidth: 0,
        offsetHeight: 0,
        offsetParent: null,
        clientWidth: 0,
        clientHeight: 0,
        scrollWidth: 0,
        scrollHeight: 0,
        scrollTop: 0,
        scrollLeft: 0,
        getAttribute(name) {
            return Object.prototype.hasOwnProperty.call(this.attributes, name)
                ? this.attributes[name] : null;
        },
        setAttribute(name, value) { this.attributes[name] = String(value); },
        removeAttribute(name) { delete this.attributes[name]; },
        hasAttribute(name) {
            return Object.prototype.hasOwnProperty.call(this.attributes, name);
        },
        addEventListener(type, handler) {
            if (!listeners.has(type)) listeners.set(type, []);
            listeners.get(type).push(handler);
        },
        removeEventListener(type, handler) {
            const list = listeners.get(type);
            if (!list) return;
            const at = list.indexOf(handler);
            if (at >= 0) list.splice(at, 1);
        },
        fire(type, event = {}) {
            const payload = {
                type,
                target: this,
                currentTarget: this,
                preventDefault() { },
                stopPropagation() { },
                ...event
            };
            (listeners.get(type) || []).slice().forEach((handler) => handler(payload));
            return payload;
        },
        listenerCount(type) { return (listeners.get(type) || []).length; },
        dispatchEvent(event) { this.fire(event && event.type ? event.type : 'event', event); return true; },
        closest() { return null; },
        matches() { return false; },
        contains() { return false; },
        querySelector() { return null; },
        querySelectorAll() { return []; },
        appendChild(child) {
            this.children.push(child);
            this.childNodes.push(child);
            child.parentElement = this;
            child.parentNode = this;
            this.lastChild = child;
            if (!this.firstChild) this.firstChild = child;
            return child;
        },
        removeChild(child) {
            this.children = this.children.filter((item) => item !== child);
            this.childNodes = this.childNodes.filter((item) => item !== child);
            child.parentElement = null;
            child.parentNode = null;
            this.firstChild = this.childNodes[0] || null;
            this.lastChild = this.childNodes[this.childNodes.length - 1] || null;
            return child;
        },
        insertAdjacentHTML() { },
        remove() { if (this.parentNode) this.parentNode.removeChild(this); },
        focus() { },
        blur() { },
        click() { this.fire('click'); },
        scrollTo() { },
        scrollBy() { },
        scrollIntoView() { },
        getBoundingClientRect() {
            return {
                top: 0, bottom: this.offsetHeight, left: 0, right: 0,
                width: this.offsetWidth, height: this.offsetHeight
            };
        },
        getClientRects() { return []; },
        cloneNode() { return makeElement(this.tagName, this.id); }
    };
    return element;
};

const makeReaderTimerHarness = (options = {}) => {
    if (!fs.existsSync(READER_SOURCE)) throw new Error('missing ' + READER_SOURCE);
    if (!fs.existsSync(PROGRESS_SOURCE)) throw new Error('missing ' + PROGRESS_SOURCE);

    let now = 0;
    let nextTimerId = 1;
    const timers = [];
    const intervals = [];
    const scrollCalls = [];
    const focusLog = [];
    const syncCalls = [];
    const queries = [];
    let pendingLateAnswers = [];
    let cachedUser = options.cachedUser || null;
    let sessionUser = options.sessionUser !== undefined ? options.sessionUser : cachedUser;
    let progressAnswer = options.progress || { kind: 'none' };
    let activeElement = null;

    const schedule = (kind) => (fn, ms = 0, ...args) => {
        if (typeof fn !== 'function') {
            throw new TypeError(TIMER_ERROR + ' (' + kind + '): received ' + String(fn));
        }
        const id = nextTimerId++;
        const delay = Number(ms) || 0;
        const entry = { id, kind, fn, args, at: now + delay };
        (kind === 'interval' ? intervals : timers).push(entry);
        return id;
    };
    const clearTimer = (id) => {
        for (const list of [timers, intervals]) {
            const at = list.findIndex((entry) => entry.id === id);
            if (at >= 0) list.splice(at, 1);
        }
    };

    const byId = new Map();
    const overlays = options.overlays || [
        makeElement('DIV', 'payment-modal-overlay'),
        makeElement('DIV', 'auth-modal-overlay')
    ];

    const story = makeElement('DIV', 'story-content-container');
    story.classList.add('story-body');
    story.classList.add('ereader-view-hidden');
    const textStream = makeElement('DIV', 'ereader-text-stream');
    textStream.classList.add('ereader-text-stream');
    story.querySelector = (selector) => selector === '.ereader-text-stream' ? textStream : null;

    const engine = makeElement('DIV', 'ereader-fluid-engine');
    const teaser = makeElement('DIV', 'content-teaser');
    const landing = makeElement('SECTION', 'story-landing-view');
    const readerButton = makeElement('BUTTON', 'enter-reading-mode');
    readerButton.classList.add('enter-reading-mode-btn');
    readerButton.dataset.labelGuest = 'guest';
    readerButton.dataset.labelMember = 'member';
    readerButton.dataset.labelOwner = 'owner';
    const exitButton = makeElement('BUTTON', 'exit-reading-mode');
    const fontIncrease = makeElement('BUTTON', 'font-increase');
    const fontDecrease = makeElement('BUTTON', 'font-decrease');
    const syncModal = makeElement('DIV', 'cross-device-sync-modal');
    syncModal.classList.add('auth-modal-overlay');
    const syncDbBtn = makeElement('BUTTON', 'btn-sync-db');
    const syncLocalBtn = makeElement('BUTTON', 'btn-sync-local');
    const syncCloseBtn = makeElement('BUTTON', 'close-sync-modal');
    const paragraphs = new Map();
    for (let i = 1; i <= (options.paragraphs || 3); i += 1) {
        const paragraph = makeElement('P', 'p-' + i);
        paragraph.offsetHeight = 40;
        paragraph.getBoundingClientRect = () => ({
            top: i * 100,
            bottom: i * 100 + 40,
            height: 40,
            left: 0,
            right: 0,
            width: 0
        });
        paragraphs.set('p-' + i, paragraph);
        byId.set('p-' + i, paragraph);
    }
    teaser.scrollTop = 0;
    teaser.scrollTo = (target) => {
        const top = typeof target === 'number' ? target : Number(target && target.top) || 0;
        scrollCalls.push(top);
        teaser.scrollTop = top;
    };

    byId.set('ereader-fluid-engine', engine);
    byId.set('content-teaser', teaser);
    byId.set('story-landing-view', landing);
    byId.set('enter-reading-mode', readerButton);
    byId.set('exit-reading-mode', exitButton);
    byId.set('font-increase', fontIncrease);
    byId.set('font-decrease', fontDecrease);
    byId.set('cross-device-sync-modal', syncModal);
    byId.set('btn-sync-db', syncDbBtn);
    byId.set('btn-sync-local', syncLocalBtn);
    byId.set('close-sync-modal', syncCloseBtn);

    overlays.push(syncModal);

    const documentListeners = [];
    const document = {
        body: makeElement('BODY', 'body'),
        documentElement: makeElement('HTML', 'html'),
        head: makeElement('HEAD', 'head'),
        scrollingElement: { scrollTop: 0 },
        get activeElement() { return activeElement; },
        readyState: 'complete',
        visibilityState: 'visible',
        hidden: false,
        fonts: { ready: Promise.resolve(), add() { } },
        getElementById(id) { return byId.get(id) || null; },
        querySelector(selector) {
            if (selector === '.story-body') return story;
            if (selector === '.ereader-view-hidden') return story;
            if (selector === '.content-teaser-scrollable') return teaser;
            return null;
        },
        querySelectorAll(selector) {
            if (selector === '.enter-reading-mode-btn') return [readerButton];
            if (selector === '.auth-modal-overlay') return overlays.slice();
            return [];
        },
        createElement(tagName) { return makeElement(tagName, ''); },
        createTextNode(text) { return { textContent: String(text), parentNode: null }; },
        createDocumentFragment() { return makeElement('FRAGMENT', ''); },
        addEventListener(type, handler) {
            documentListeners.push({ type, handler });
        },
        removeEventListener(type, handler) {
            const at = documentListeners.findIndex((l) => l.type === type && l.handler === handler);
            if (at >= 0) documentListeners.splice(at, 1);
        },
        dispatchEvent() { return true; },
        execCommand() { return false; },
        getSelection() { return { rangeCount: 0, toString: () => '' }; },
        createRange() {
            return {
                setStart() { }, setEnd() { }, selectNodeContents() { },
                cloneRange() { return this; }, toString: () => ''
            };
        }
    };
    document.documentElement.setAttribute('data-theme', 'light');
    [readerButton, exitButton, syncDbBtn, syncLocalBtn, syncCloseBtn].forEach((element) => {
        element.focus = () => {
            activeElement = element;
            focusLog.push(element.id);
        };
    });

    const localStorage = {
        _data: new Map(),
        getItem(key) { return this._data.has(key) ? this._data.get(key) : null; },
        setItem(key, value) { this._data.set(String(key), String(value)); },
        removeItem(key) { this._data.delete(String(key)); },
        key(index) { return Array.from(this._data.keys())[index] || null; },
        get length() { return this._data.size; },
        clear() { this._data.clear(); }
    };

    const location = {
        pathname: options.pathname || '/main/novel/mohsin-hamid/exit-west',
        search: '',
        hash: '',
        href: 'https://www.asbpub.ir/main/novel/mohsin-hamid/exit-west',
        origin: 'https://www.asbpub.ir',
        hostname: 'www.asbpub.ir'
    };

    const history = {
        state: null,
        pushState(state) { this.state = state; },
        replaceState(state) { this.state = state; }
    };

    const matchMedia = () => ({
        matches: false,
        addEventListener() { },
        removeEventListener() { }
    });

    const getComputedStyle = () => ({
        direction: 'ltr',
        display: 'block',
        visibility: 'visible',
        getPropertyValue() { return ''; }
    });

    const localStorageHelper = {
        get(key) {
            try { return localStorage.getItem(key); } catch (e) { return null; }
        },
        set(key, value) {
            try { localStorage.setItem(key, value); } catch (e) { }
        },
        remove(key) {
            try { localStorage.removeItem(key); } catch (e) { }
        }
    };

    const resolveProgressAnswer = () => {
        const answer = typeof progressAnswer === 'function' ? progressAnswer() : progressAnswer;
        if (answer.kind === 'row') return Promise.resolve({ data: answer.row, error: null });
        if (answer.kind === 'error') return Promise.resolve({ data: null, error: { message: 'network' } });
        if (answer.kind === 'throw') return Promise.reject(new Error('network'));
        if (answer.kind === 'hang') {
            return new Promise((resolve) => { pendingLateAnswers.push(resolve); });
        }
        return Promise.resolve({ data: null, error: null });
    };

    const supabase = options.asbSupabase || {
        auth: {
            async getSession() {
                return { data: { session: sessionUser ? { user: { id: sessionUser } } : null } };
            },
            onAuthStateChange() { return { data: { subscription: { unsubscribe() { } } } }; }
        },
        from() {
            const chain = {
                select() { return chain; },
                eq() { return chain; },
                maybeSingle() { queries.push(true); return resolveProgressAnswer(); },
                single() { queries.push(true); return resolveProgressAnswer(); },
                upsert() { return Promise.resolve({ error: null }); },
                insert() { return Promise.resolve({ error: null }); }
            };
            return chain;
        }
    };

    const window = {
        document,
        location,
        history,
        localStorage,
        navigator: { onLine: options.onLine !== false, userAgent: 'node-test', language: 'fa-IR' },
        innerWidth: 390,
        innerHeight: 844,
        devicePixelRatio: 2,
        matchMedia,
        getComputedStyle,
        addEventListener() { },
        removeEventListener() { },
        dispatchEvent() { return true; },
        requestAnimationFrame(callback) { return schedule('raf')(callback, 0); },
        cancelAnimationFrame(id) { clearTimer(id); },
        setTimeout: schedule('timeout'),
        clearTimeout: clearTimer,
        setInterval: schedule('interval'),
        clearInterval: clearTimer,
        scrollTo() { },
        scrollBy() { },
        open() { return null; },
        getSelection() { return { rangeCount: 0, toString: () => '' }; },
        crypto: { randomUUID: () => '00000000-0000-4000-8000-000000000000' },
        asbSupabase: supabase,
        asbCachedSession: () => (cachedUser ? { user: { id: cachedUser } } : null),
        asbReadingPrefs: null,
        isRestoringScroll: false,
        syncProgressToDB(...args) { syncCalls.push(args); },
        IntersectionObserver: class { observe() { } unobserve() { } disconnect() { } },
        MutationObserver: class {
            constructor(callback) { this.callback = callback; }
            observe() { }
            disconnect() { }
            takeRecords() { return []; }
        },
        ResizeObserver: class { observe() { } unobserve() { } disconnect() { } },
        URL,
        URLSearchParams
    };
    window.window = window;

    const context = {
        window,
        document,
        location,
        history,
        localStorage,
        navigator: window.navigator,
        matchMedia,
        getComputedStyle,
        addEventListener: window.addEventListener,
        removeEventListener: window.removeEventListener,
        dispatchEvent: window.dispatchEvent,
        requestAnimationFrame: window.requestAnimationFrame,
        cancelAnimationFrame: window.cancelAnimationFrame,
        setTimeout: window.setTimeout,
        clearTimeout: window.clearTimeout,
        setInterval: window.setInterval,
        clearInterval: window.clearInterval,
        MutationObserver: window.MutationObserver,
        IntersectionObserver: window.IntersectionObserver,
        ResizeObserver: window.ResizeObserver,
        URL,
        URLSearchParams,
        Promise,
        Date,
        Math,
        JSON,
        Array,
        Object,
        String,
        Number,
        Boolean,
        Set,
        Map,
        WeakMap,
        RegExp,
        Error,
        TypeError,
        RangeError,
        parseInt,
        parseFloat,
        isNaN,
        isFinite,
        encodeURIComponent,
        decodeURIComponent,
        Intl,
        crypto: window.crypto,
        console,
        safeGetStorage: localStorageHelper.get,
        safeSetStorage: localStorageHelper.set,
        safeRemoveStorage: localStorageHelper.remove,
        toPersianDigits: (value) => String(value)
    };
    context.globalThis = context;

    vm.createContext(context);
    vm.runInContext(fs.readFileSync(PROGRESS_SOURCE, 'utf8'), context, {
        filename: path.basename(PROGRESS_SOURCE)
    });
    vm.runInContext(fs.readFileSync(READER_SOURCE, 'utf8'), context, {
        filename: path.basename(READER_SOURCE)
    });

    const advance = (ms) => {
        const target = now + ms;
        let guard = 0;
        while (guard < 1000) {
            guard += 1;
            const due = timers
                .filter((entry) => entry.at <= target)
                .sort((a, b) => a.at - b.at || a.id - b.id);
            if (!due.length) break;
            const entry = due[0];
            timers.splice(timers.indexOf(entry), 1);
            now = entry.at;
            entry.fn(...entry.args);
        }
        now = target;
    };

    const click = (id) => {
        const element = byId.get(id);
        if (!element) throw new Error('no element #' + id);
        element.fire('click');
    };

    const fireDocument = (type, event = {}) => {
        const payload = {
            type,
            target: document,
            preventDefault() { },
            stopPropagation() { },
            ...event
        };
        documentListeners
            .filter((listener) => listener.type === type)
            .slice()
            .forEach((listener) => listener.handler(payload));
        return payload;
    };

    const flush = async () => {
        for (let i = 0; i < 20; i += 1) await Promise.resolve();
    };

    return {
        window,
        document,
        overlays,
        timers,
        intervals,
        advance,
        flush,
        click,
        store: window.asbProgressStore,
        storage: localStorage,
        paragraphs,
        scrollCalls,
        focusLog,
        syncCalls,
        queries,
        syncModal,
        fireKey(key) { return fireDocument('keydown', { key }); },
        setUser(id) {
            cachedUser = id;
            sessionUser = id;
        },
        setSession(id) { sessionUser = id; },
        setOnline(onLine) { window.navigator.onLine = onLine; },
        setProgress(answer) { progressAnswer = answer; },
        releaseProgress(row) {
            const answers = pendingLateAnswers;
            pendingLateAnswers = [];
            answers.forEach((resolve) => resolve({ data: row || null, error: null }));
        },
        findTimer(predicate) { return timers.find(predicate) || null; }
    };
};

module.exports = { makeReaderTimerHarness, makeElement, TIMER_ERROR };
