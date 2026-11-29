'use strict';

const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

const TOC_SOURCE = path.join(__dirname, '..', 'js', 'src', '14b-reader-toc-current.js');
const POSITION_SOURCE = path.join(__dirname, '..', 'js', 'src', '18-reading-progress-tracker.js');
const PROGRESS_SOURCE = path.join(__dirname, '..', 'js', 'src', '13a-progress-store.js');

const DOCUMENT_POSITION_FOLLOWING = 4;
const DOCUMENT_POSITION_PRECEDING = 2;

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
        }
    };
};

const makeElement = (tagName, id = '') => {
    const listeners = new Map();
    return {
        tagName,
        id,
        textContent: '',
        classList: makeClassList(),
        attributes: {},
        offsetTop: 0,
        offsetHeight: 0,
        offsetParent: null,
        focusCalls: 0,
        scrollIntoViewCalls: 0,
        _order: 0,
        getAttribute(name) {
            return Object.prototype.hasOwnProperty.call(this.attributes, name) ? this.attributes[name] : null;
        },
        setAttribute(name, value) { this.attributes[name] = String(value); },
        removeAttribute(name) { delete this.attributes[name]; },
        focus() { this.focusCalls += 1; },
        scrollIntoView() { this.scrollIntoViewCalls += 1; },
        closest() { return null; },
        querySelectorAll() { return []; },
        getBoundingClientRect() {
            return { top: 0, bottom: this.offsetHeight, height: this.offsetHeight };
        },
        compareDocumentPosition(other) {
            if (other._order > this._order) return DOCUMENT_POSITION_FOLLOWING;
            if (other._order < this._order) return DOCUMENT_POSITION_PRECEDING;
            return 0;
        },
        addEventListener(type, handler) {
            if (!listeners.has(type)) listeners.set(type, []);
            listeners.get(type).push(handler);
        },
        fire(type, event = {}) {
            const payload = { type, target: this, ...event };
            (listeners.get(type) || []).slice().forEach((handler) => handler(payload));
            return payload;
        }
    };
};

const makeTocHarness = (options = {}) => {
    if (!fs.existsSync(TOC_SOURCE)) {
        throw new Error('missing ' + TOC_SOURCE);
    }

    let nextOrder = 1;
    const byId = new Map();
    const headings = [];
    const paragraphs = [];
    const locked = [];
    const items = [];
    const rafQueue = [];

    const engine = makeElement('DIV', 'ereader-fluid-engine');
    engine.querySelectorAll = (selector) => selector === 'h2, h3, h4' ? headings.slice() : [];

    const story = makeElement('DIV', 'story-content-container');
    const sheet = makeElement('SECTION', 'ereader-toc-dropdown');
    const tocBody = makeElement('DIV', 'ereader-toc-body');
    const tocBtn = makeElement('BUTTON', 'ereader-toc-btn');

    tocBody.offsetTop = 34;
    tocBody.offsetParent = sheet;
    tocBody.clientHeight = options.clientHeight || 300;
    tocBody.scrollHeight = 600;
    tocBody.scrollTop = 0;
    tocBody.querySelectorAll = (selector) => {
        if (selector === '.toc-item') return items.slice();
        if (selector === '.toc-item[data-target]') {
            return items.filter((item) => item.getAttribute('data-target'));
        }
        return [];
    };

    byId.set('ereader-fluid-engine', engine);
    byId.set('ereader-toc-dropdown', sheet);
    byId.set('ereader-toc-body', tocBody);
    byId.set('ereader-toc-btn', tocBtn);

    const document = {
        body: makeElement('BODY', 'body'),
        scrollingElement: { scrollTop: options.documentScrollTop || 0 },
        getElementById(id) { return byId.get(id) || null; },
        querySelector(selector) { return selector === '.story-body' ? story : null; },
        addEventListener() { }
    };

    const window = {
        document,
        scrollY: options.documentScrollTop || 0,
        requestAnimationFrame(callback) {
            rafQueue.push(callback);
            return rafQueue.length;
        },
        getReaderPositionId: () => options.position || null
    };

    const buildItems = () => {
        items.length = 0;
        tocBody.scrollTop = 0;
        headings.forEach((heading, index) => {
            if (!heading.id) heading.id = 'toc-h-' + index;
            const item = makeElement('BUTTON');
            item.classList.add('toc-item');
            item.classList.add('toc-level-' + heading.tagName.toLowerCase());
            item.setAttribute('data-target', heading.id);
            item.offsetParent = sheet;
            item.offsetHeight = 40;
            item.offsetTop = tocBody.offsetTop + items.length * 40;
            items.push(item);
        });
        locked.forEach((entry) => {
            const item = makeElement('BUTTON');
            item.classList.add('toc-item', 'is-locked');
            item.classList.add('toc-level-' + entry.level);
            item.setAttribute('data-locked', '1');
            item.offsetParent = sheet;
            item.offsetHeight = 40;
            item.offsetTop = tocBody.offsetTop + items.length * 40;
            items.push(item);
        });
        tocBody.scrollHeight = Math.max(600, tocBody.offsetTop + items.length * 40);
    };

    /* Module 14, faked: the bar button rebuilds the list and toggles the sheet.
       Registered before 14b so the real listener runs after this one. */
    tocBtn.addEventListener('click', () => {
        if (sheet.classList.contains('active')) {
            sheet.classList.remove('active');
            return;
        }
        buildItems();
        sheet.classList.add('active');
    });

    let lastJump = null;
    let lockedClicks = 0;
    /* Module 14, faked: a delegated row click closes the sheet and jumps to the
       heading; a locked row lands on the paywall. */
    tocBody.addEventListener('click', (event) => {
        const item = event.target;
        if (!item || !item.classList.contains('toc-item')) return;
        sheet.classList.remove('active');
        const target = item.getAttribute('data-target');
        if (target) lastJump = target;
        else lockedClicks += 1;
    });

    const context = {
        window,
        document,
        console,
        Array,
        Math,
        Object,
        Set,
        String,
        setTimeout: () => 0
    };
    context.window = window;
    vm.createContext(context);
    vm.runInContext(fs.readFileSync(TOC_SOURCE, 'utf8'), context, { filename: '14b-reader-toc-current.js' });

    const flushRaf = () => {
        while (rafQueue.length) {
            const callback = rafQueue.shift();
            callback();
        }
    };

    return {
        window,
        document,
        sheet,
        tocBody,
        headings,
        paragraphs,
        items,
        setPosition(id) { window.getReaderPositionId = () => id; },
        addHeading(level, id = '', text = '') {
            const heading = makeElement('H' + level, id);
            heading.textContent = text;
            heading._order = nextOrder++;
            if (id) byId.set(id, heading);
            headings.push(heading);
            return heading;
        },
        addParagraph(id) {
            const paragraph = makeElement('P', id);
            paragraph._order = nextOrder++;
            byId.set(id, paragraph);
            paragraphs.push(paragraph);
            return paragraph;
        },
        addLocked(level, text = '') {
            locked.push({ level, text });
        },
        buildItems,
        openToc() {
            tocBtn.fire('click');
            flushRaf();
        },
        closeToc() {
            tocBtn.fire('click');
            flushRaf();
        },
        mark() {
            window.asbMarkCurrentTocItem();
        },
        itemFor(id) {
            return items.find((item) => item.getAttribute('data-target') === id) || null;
        },
        clickItem(item) {
            tocBody.fire('click', { target: item });
        },
        flushRaf,
        lastJump: () => lastJump,
        lockedClicks: () => lockedClicks
    };
};

const makePositionHarness = (options = {}) => {
    const storage = options.storage || {};
    const count = options.count || 3;
    let cachedUser = options.cachedUser || null;
    let sessionUser = options.sessionUser !== undefined ? options.sessionUser : cachedUser;
    const upserts = [];
    const nodes = [];
    for (let i = 1; i <= count; i += 1) {
        const node = makeElement('P', 'p-' + i);
        node.getBoundingClientRect = () => ({
            top: (i - 1) * 100,
            bottom: i * 100,
            height: 100
        });
        nodes.push(node);
    }

    const story = makeElement('DIV', 'story-content-container');
    story.classList.add('ereader-view-hidden');
    story.querySelectorAll = (selector) => selector === '[id^="p-"]' ? nodes.slice() : [];

    const scrolling = { scrollTop: 0, clientHeight: 600, scrollHeight: 1000 };
    const byId = new Map();
    if (options.paywall) byId.set('paywall-overlay', makeElement('DIV', 'paywall-overlay'));
    const document = {
        body: makeElement('BODY', 'body'),
        scrollingElement: scrolling,
        documentElement: scrolling,
        querySelector(selector) { return selector === '.story-body' ? story : null; },
        getElementById(id) { return byId.get(id) || null; },
        addEventListener() { }
    };

    const localStorage = {
        getItem(key) {
            return Object.prototype.hasOwnProperty.call(storage, key) ? storage[key] : null;
        },
        setItem(key, value) { storage[String(key)] = String(value); },
        removeItem(key) { delete storage[String(key)]; },
        key(index) { return Object.keys(storage)[index] || null; },
        get length() { return Object.keys(storage).length; }
    };
    const safeGetStorage = (key) => localStorage.getItem(key);
    const safeSetStorage = (key, value) => localStorage.setItem(key, value);
    const safeRemoveStorage = (key) => localStorage.removeItem(key);

    const windowListeners = [];
    let observer = null;
    class FakeIntersectionObserver {
        constructor(callback) {
            this.callback = callback;
            observer = this;
        }
        observe() { }
        unobserve() { }
    }

    const client = options.asbSupabase || {
        auth: {
            async getSession() {
                return { data: { session: sessionUser ? { user: { id: sessionUser } } : null } };
            }
        },
        from() {
            const chain = {
                select() { return chain; },
                eq() { return chain; },
                async maybeSingle() { return { data: null }; },
                async upsert(row) { upserts.push(row); return { error: null }; },
                async insert() { return { error: null }; }
            };
            return chain;
        }
    };

    const window = {
        document,
        location: { pathname: options.pathname || '/main/novel/example/story' },
        navigator: { onLine: options.onLine !== false },
        localStorage,
        addEventListener(type, handler) { windowListeners.push({ type, handler }); },
        removeEventListener(type, handler) {
            const at = windowListeners.findIndex((l) => l.type === type && l.handler === handler);
            if (at >= 0) windowListeners.splice(at, 1);
        },
        isPremiumReader: false,
        hasReachedEnd: false,
        asbSupabase: client,
        asbCachedSession: () => (cachedUser ? { user: { id: cachedUser } } : null)
    };

    const context = {
        window,
        document,
        localStorage,
        navigator: window.navigator,
        console,
        Array,
        Math,
        Date,
        Promise,
        Set,
        Map,
        Object,
        String,
        Number,
        Boolean,
        JSON,
        RegExp,
        parseInt,
        isNaN,
        IntersectionObserver: FakeIntersectionObserver,
        safeGetStorage,
        safeSetStorage,
        safeRemoveStorage,
        setTimeout: () => 0,
        clearTimeout: () => { }
    };
    context.window = window;
    vm.createContext(context);
    vm.runInContext(fs.readFileSync(PROGRESS_SOURCE, 'utf8'), context, {
        filename: '13a-progress-store.js'
    });
    vm.runInContext(fs.readFileSync(POSITION_SOURCE, 'utf8'), context, {
        filename: '18-reading-progress-tracker.js'
    });

    return {
        window,
        storage,
        nodes,
        upserts,
        store: window.asbProgressStore,
        setUser(id) {
            cachedUser = id;
            sessionUser = id;
        },
        setSession(id) {
            sessionUser = id;
        },
        fire(index) {
            const node = nodes[index];
            observer.callback([{
                isIntersecting: true,
                target: node,
                boundingClientRect: node.getBoundingClientRect()
            }]);
        },
        fireScroll() {
            windowListeners.filter((l) => l.type === 'scroll').forEach((l) => l.handler({ type: 'scroll' }));
        }
    };
};

/* A page with none of the reader elements: home, library, profile. Every
   getElementById/querySelector answers null, so any top-level touch of an
   element throws, and any listener the reader modules try to bind would show
   up in the two counters. */
const makeElementlessPageHarness = (options = {}) => {
    const documentListeners = [];
    const windowListeners = [];
    let observers = 0;

    const document = {
        body: makeElement('BODY', 'body'),
        scrollingElement: { scrollTop: 0 },
        getElementById() { return null; },
        querySelector() { return null; },
        addEventListener(type) { documentListeners.push(type); }
    };
    const window = {
        document,
        location: { pathname: options.pathname || '/library' },
        addEventListener(type) { windowListeners.push(type); }
    };

    class FakeIntersectionObserver {
        constructor() { observers += 1; }
        observe() { }
        unobserve() { }
    }

    const context = {
        window,
        document,
        console,
        Array,
        Math,
        Object,
        Set,
        String,
        Date,
        Promise,
        Map,
        IntersectionObserver: FakeIntersectionObserver,
        setTimeout: () => 0,
        clearTimeout: () => { },
        safeGetStorage: () => null,
        safeSetStorage: () => { }
    };
    context.window = window;
    vm.createContext(context);

    const load = (source) => vm.runInContext(fs.readFileSync(source, 'utf8'), context, {
        filename: path.basename(source)
    });
    load(TOC_SOURCE);
    load(POSITION_SOURCE);

    return {
        window,
        document,
        documentListeners,
        windowListeners,
        observers: () => observers
    };
};

module.exports = { makeTocHarness, makePositionHarness, makeElementlessPageHarness };
