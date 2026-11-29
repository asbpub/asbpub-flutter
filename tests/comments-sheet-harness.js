'use strict';

/* A small DOM for 09-interactive-comments-system.js, in the shape of the
   tier-chooser harness: elements, class lists, datasets, bubbling events,
   focus and insertion order. The comments module builds every node with
   createElement (comment text is reader data, never markup), so no HTML
   parser is needed here. The real 02-core-utility-functions.js is loaded
   ahead of it, exactly as build.py concatenates them, so escapeHTML,
   toPersianDigits and the storage guards are the site's own. */

const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

const ROOT = path.join(__dirname, '..');
const SOURCE = path.join(ROOT, 'js/src/09-interactive-comments-system.js');
const UTILS = path.join(ROOT, 'js/src/02-core-utility-functions.js');

const matches = (el, selector) => {
    if (!selector || el.isText) return false;
    return selector.split(',').some((raw) => {
        const part = raw.trim();
        if (!part) return false;
        let rest = part;
        const tagMatch = rest.match(/^[a-zA-Z][a-zA-Z0-9-]*/);
        if (tagMatch) {
            if (el.tagName !== tagMatch[0].toUpperCase()) return false;
            rest = rest.slice(tagMatch[0].length);
        }
        const classes = rest.split('.').filter(Boolean);
        return classes.every((name) => el.classList.contains(name));
    });
};

const walk = (node, visit) => {
    node.children.forEach((child) => {
        if (child.isText) return;
        visit(child);
        if (child.children.length) walk(child, visit);
    });
};

/* A MutationObserver stub limited to what the sheet lock needs: class
   attribute changes on observed elements, delivered as a microtask batch
   the way the real observer does. */
const notifyClassChange = (doc, el, oldValue) => {
    if (!doc._classObservers || el.className === oldValue) return;
    doc._classObservers.forEach((obs) => {
        obs.targets.forEach(({ target, options }) => {
            if (target !== el) return;
            const opts = options || {};
            const watchesClass = opts.attributes === true
                || (Array.isArray(opts.attributeFilter) && opts.attributeFilter.includes('class'));
            if (!watchesClass) return;
            (obs.pending = obs.pending || []).push({
                type: 'attributes', attributeName: 'class', target: el, oldValue
            });
            if (!obs.scheduled) {
                obs.scheduled = true;
                Promise.resolve().then(() => {
                    obs.scheduled = false;
                    const records = obs.pending || [];
                    obs.pending = [];
                    if (records.length && obs.targets.length) obs.cb(records, obs);
                });
            }
        });
    });
};

const makeMutationObserver = (doc) => class MutationObserver {
    constructor(callback) {
        this.cb = callback;
        this.targets = [];
        this.pending = [];
        this.scheduled = false;
        doc._classObservers.push(this);
    }
    observe(target, options) { this.targets.push({ target, options }); }
    disconnect() {
        this.targets = [];
        this.pending = [];
        const i = doc._classObservers.indexOf(this);
        if (i !== -1) doc._classObservers.splice(i, 1);
    }
    takeRecords() { const p = this.pending; this.pending = []; return p; }
};

const makeElement = (doc, tag) => {
    const el = {
        ownerDocument: doc,
        tagName: tag.toUpperCase(),
        parentNode: null,
        children: [],
        _classes: [],
        _listeners: {},
        _text: '',
        dataset: {},
        attributes: {},
        /* Like a real CSSStyleDeclaration, an unset property reads '' --
           not undefined -- so restore-to-empty contracts test honestly. */
        style: new Proxy({}, {
            get: (target, prop) => (typeof prop === 'string' && !(prop in target) ? '' : target[prop])
        }),
        hidden: false,
        value: '',
        type: '',
        disabled: false,
        scrollTop: 0,
        scrollHeight: 0
    };
    Object.defineProperty(el, 'className', {
        get() { return el._classes.join(' '); },
        set(v) {
            const old = el._classes.join(' ');
            el._classes = String(v).split(/\s+/).filter(Boolean);
            notifyClassChange(doc, el, old);
        }
    });
    Object.defineProperty(el, 'id', {
        get() { return el.attributes.id || ''; },
        set(v) { el.attributes.id = String(v); }
    });
    Object.defineProperty(el, 'textContent', {
        get() {
            if (el.children.length) return el.children.map((c) => c.textContent).join('');
            return el._text;
        },
        set(v) {
            el.children.forEach((c) => { c.parentNode = null; });
            el.children = [];
            el._text = v === null || v === undefined ? '' : String(v);
        }
    });
    Object.defineProperty(el, 'innerText', {
        get() { return el.textContent; },
        set(v) { el.textContent = v; }
    });
    Object.defineProperty(el, 'firstElementChild', {
        get() { return el.children.find((c) => !c.isText) || null; }
    });
    el.classList = {
        add(...names) {
            const old = el.className;
            names.forEach((n) => { if (!el._classes.includes(n)) el._classes.push(n); });
            notifyClassChange(doc, el, old);
        },
        remove(...names) {
            const old = el.className;
            el._classes = el._classes.filter((n) => !names.includes(n));
            notifyClassChange(doc, el, old);
        },
        contains(n) { return el._classes.includes(n); },
        toggle(n, force) {
            const on = force === undefined ? !el._classes.includes(n) : !!force;
            if (on) el.classList.add(n); else el.classList.remove(n);
            return on;
        }
    };
    el.appendChild = (child) => {
        if (child.parentNode) child.parentNode.removeChild(child);
        child.parentNode = el;
        el.children.push(child);
        return child;
    };
    el.removeChild = (child) => {
        el.children = el.children.filter((c) => c !== child);
        child.parentNode = null;
        return child;
    };
    el.insertBefore = (child, ref) => {
        if (child.parentNode) child.parentNode.removeChild(child);
        const i = ref ? el.children.indexOf(ref) : -1;
        child.parentNode = el;
        if (i === -1) el.children.push(child);
        else el.children.splice(i, 0, child);
        return child;
    };
    el.replaceChildren = (...nodes) => {
        el.children.forEach((c) => { c.parentNode = null; });
        el.children = [];
        el._text = '';
        nodes.forEach((n) => el.appendChild(n));
    };
    el.remove = () => { if (el.parentNode) el.parentNode.removeChild(el); };
    el.setAttribute = (name, value) => {
        el.attributes[name] = String(value);
        if (name === 'class') el.className = value;
    };
    el.getAttribute = (name) => (name in el.attributes ? el.attributes[name] : null);
    el.hasAttribute = (name) => name in el.attributes;
    el.contains = (node) => {
        let cursor = node;
        while (cursor) { if (cursor === el) return true; cursor = cursor.parentNode; }
        return false;
    };
    el.closest = (selector) => {
        let cursor = el;
        while (cursor && cursor.tagName) {
            if (matches(cursor, selector)) return cursor;
            cursor = cursor.parentNode;
        }
        return null;
    };
    el.querySelectorAll = (selector) => {
        const found = [];
        walk(el, (node) => { if (matches(node, selector)) found.push(node); });
        return found;
    };
    el.querySelector = (selector) => el.querySelectorAll(selector)[0] || null;
    el.focus = () => { doc.activeElement = el; };
    el.blur = () => { if (doc.activeElement === el) doc.activeElement = null; fire(el, 'blur'); };
    el.offsetWidth = 0;
    el.clientWidth = 0;
    el.scrollIntoView = () => {};
    el.setPointerCapture = () => {};
    el.releasePointerCapture = () => {};
    el.getBoundingClientRect = () => ({ x: 0, y: 0, width: 0, height: 0, top: 0, left: 0, right: 0, bottom: 0 });
    el.addEventListener = (type, fn) => { (el._listeners[type] = el._listeners[type] || []).push(fn); };
    el.removeEventListener = (type, fn) => {
        el._listeners[type] = (el._listeners[type] || []).filter((f) => f !== fn);
    };
    el.dispatchEvent = (event) => fire(el, event.type, event);
    el.click = () => { if (!el.disabled) fire(el, 'click'); };
    if (el.tagName === 'FORM') {
        el.reset = () => {
            walk(el, (node) => {
                if (node.tagName === 'INPUT' || node.tagName === 'TEXTAREA') node.value = '';
            });
        };
    }
    return el;
};

const fire = (target, type, detail = {}) => {
    const event = {
        type,
        target,
        currentTarget: target,
        defaultPrevented: false,
        _stop: false,
        _stopNow: false,
        ...detail,
        preventDefault() { this.defaultPrevented = true; },
        stopPropagation() { this._stop = true; },
        stopImmediatePropagation() { this._stopNow = true; this._stop = true; }
    };
    let node = target;
    while (node) {
        event.currentTarget = node;
        const listeners = (node._listeners[type] || []).slice();
        for (const fn of listeners) {
            fn.call(node, event);
            if (event._stopNow) break;
        }
        if (event._stop || event._stopNow) break;
        node = node.parentNode;
    }
    return event;
};

const makeDocument = () => {
    const doc = { activeElement: null, _listeners: {}, body: null, _classObservers: [] };
    doc.body = makeElement(doc, 'body');
    doc.documentElement = makeElement(doc, 'html');
    doc.createElement = (tag) => makeElement(doc, tag);
    doc.createElementNS = (ns, tag) => makeElement(doc, tag);
    doc.createTextNode = (text) => ({ isText: true, parentNode: null, textContent: String(text) });
    doc.addEventListener = (type, fn) => { (doc._listeners[type] = doc._listeners[type] || []).push(fn); };
    doc.removeEventListener = (type, fn) => {
        doc._listeners[type] = (doc._listeners[type] || []).filter((f) => f !== fn);
    };
    doc.querySelectorAll = (selector) => {
        const found = [];
        walk(doc.body, (node) => { if (matches(node, selector)) found.push(node); });
        return found;
    };
    doc.querySelector = (selector) => doc.querySelectorAll(selector)[0] || null;
    doc.getElementById = (id) => {
        let found = null;
        walk(doc.body, (node) => { if (!found && node.attributes.id === id) found = node; });
        return found;
    };
    return doc;
};

const attach = (doc, parent, tag, options = {}) => {
    const el = makeElement(doc, tag);
    if (options.id) el.id = options.id;
    (options.classes || []).forEach((name) => el.classList.add(name));
    if (options.text !== undefined) el.textContent = options.text;
    if (options.attrs) Object.entries(options.attrs).forEach(([k, v]) => el.setAttribute(k, v));
    parent.appendChild(el);
    return el;
};

/* The section exactly as the templates carry it after the redesign. */
const makeWorld = (options = {}) => {
    const doc = makeDocument();
    const world = {
        doc,
        fetchCalls: [],
        toasts: [],
        loginPrompts: [],
        confirmAnswer: options.confirmAnswer !== false,
        comments: options.comments || [],
        session: options.session || null,
        addResponse: options.addResponse || { success: true, id: 'pending-1', deleteToken: 'token-1' },
        addStatus: options.addStatus || 200,
        vvListeners: {},
        authCallbacks: []
    };

    const section = attach(doc, doc.body, 'section', { id: 'comments', classes: ['comments-section'] });
    const head = attach(doc, section, 'div', { classes: ['comments-head'] });
    const title = attach(doc, head, 'h3', { classes: ['comments-title'], text: 'دیدگاه خوانندگان' });
    world.count = attach(doc, title, 'span', { id: 'comments-count', classes: ['comments-count'] });
    world.count.hidden = true;
    world.writeBtn = attach(doc, head, 'button', { id: 'comments-write-btn', classes: ['comments-write-btn'], text: 'نوشتن دیدگاه' });
    world.writeBtn.type = 'button';

    world.formWrapper = attach(doc, section, 'div', { id: 'comment-form-wrapper', classes: ['comment-form-wrapper'] });
    world.formWrapper.hidden = true;
    const form = attach(doc, world.formWrapper, 'form', { id: 'comment-form', classes: ['comment-form'] });
    world.form = form;
    const nameGroup = attach(doc, form, 'div', { classes: ['form-group'] });
    world.nameGroup = nameGroup;
    attach(doc, nameGroup, 'label', { text: 'نام شما', attrs: { for: 'comment-name' } });
    world.nameInput = attach(doc, nameGroup, 'input', { id: 'comment-name', classes: ['form-control'], attrs: { type: 'text', maxlength: '50' } });
    const textGroup = attach(doc, form, 'div', { classes: ['form-group'] });
    attach(doc, textGroup, 'label', { text: 'دیدگاه شما', attrs: { for: 'comment-text' } });
    world.textInput = attach(doc, textGroup, 'textarea', { id: 'comment-text', classes: ['form-control'], attrs: { maxlength: '3000', placeholder: 'لطفاً دیدگاه خود را بنویسید…' } });
    world.submitBtn = attach(doc, form, 'button', { id: 'comment-submit', classes: ['submit-btn', 'full-width-btn'], text: 'ثبت دیدگاه', attrs: { type: 'submit' } });
    world.statusMsg = attach(doc, form, 'p', { id: 'comment-status', classes: ['comment-status-msg'] });

    world.list = attach(doc, section, 'div', { id: 'comments-list', classes: ['comments-list'] });
    attach(doc, world.list, 'div', { classes: ['empty-state', 'padded-empty-state'], text: 'در حال بارگذاری دیدگاه‌ها...' });

    /* The auth overlay the guest door opens; the sheet must leave Escape to
       it while it is up. */
    world.authOverlay = attach(doc, doc.body, 'div', { id: 'auth-modal-overlay', classes: ['auth-modal-overlay'] });

    /* The reader's own scroll root, present on work pages that carry the
       e-reader; the sheet lock must still it inline while it is open. */
    world.teaser = attach(doc, doc.body, 'div', { id: 'content-teaser', classes: ['content-teaser-scrollable'] });

    const storage = new Map();
    const localStorage = {
        getItem: (k) => (storage.has(k) ? storage.get(k) : null),
        setItem: (k, v) => { storage.set(k, String(v)); },
        removeItem: (k) => { storage.delete(k); }
    };
    world.storage = storage;

    const resp = (status, data) => ({ ok: status < 400, status, json: async () => data });
    const fetchStub = async (url, opts = {}) => {
        const method = (opts.method || 'GET').toUpperCase();
        const body = opts.body ? JSON.parse(opts.body) : null;
        world.fetchCalls.push({ method, url, body, headers: opts.headers || {} });
        if (method === 'GET' && url.startsWith('/api/comments')) {
            return options.commentsFail ? resp(500, {}) : resp(200, world.comments);
        }
        if (url === '/api/comment/add') return resp(world.addStatus, world.addResponse);
        if (url === '/api/comment/like') return resp(200, { success: true });
        if (url === '/api/comment/delete') return resp(200, { success: true });
        return resp(404, {});
    };

    const win = {
        document: doc,
        location: { pathname: '/main/novel/test/work/' },
        innerHeight: 800,
        innerWidth: 375,
        scrollY: 0,
        matchMedia: (query) => ({
            matches: Boolean(options.reducedMotion) && /prefers-reduced-motion/.test(query),
            addEventListener: () => {},
            removeEventListener: () => {}
        }),
        visualViewport: {
            height: 800,
            offsetTop: 0,
            addEventListener: (type, fn) => { world.vvListeners[type] = fn; },
            removeEventListener: () => {}
        },
        asbToast: (msg) => { world.toasts.push(msg); },
        asbOpenLoginModal: (title, message) => { world.loginPrompts.push({ title, message }); },
        asbSupabase: {
            auth: {
                getSession: async () => ({ data: { session: world.session } }),
                onAuthStateChange: (cb) => {
                    world.authCallbacks.push(cb);
                    return { data: { subscription: { unsubscribe() {} } } };
                }
            }
        }
    };
    world.window = win;

    world.sandbox = {
        window: win,
        document: doc,
        localStorage,
        fetch: fetchStub,
        console: { error() {}, warn() {}, log() {} },
        alert: (msg) => { world.toasts.push(msg); },
        confirm: () => world.confirmAnswer,
        prompt: () => null,
        setTimeout, clearTimeout, setInterval, clearInterval,
        requestAnimationFrame: (fn) => setTimeout(fn, 0),
        MutationObserver: makeMutationObserver(doc),
        currentPath: '/main/novel/test/work',
        Event: class Event {
            constructor(type, opts = {}) {
                this.type = type;
                this.cancelable = !!opts.cancelable;
                this.defaultPrevented = false;
            }
            preventDefault() { this.defaultPrevented = true; }
        }
    };

    world.flush = (ms = 30) => new Promise((r) => setTimeout(r, ms));
    world.signIn = (session) => {
        world.session = session;
        world.authCallbacks.forEach((cb) => cb('SIGNED_IN', session));
    };
    world.signOut = () => {
        world.session = null;
        world.authCallbacks.forEach((cb) => cb('SIGNED_OUT', null));
    };
    world.pressKey = (key, extra = {}) => fire(doc, 'keydown', { key, ...extra });
    world.sheet = () => doc.getElementById('comments-sheet-overlay');
    world.sheetBox = () => (world.sheet() ? world.sheet().querySelector('.comments-sheet') : null);
    world.sheetMessages = () => (world.sheet() ? world.sheet().querySelector('.comments-sheet-messages') : null);
    world.sheetInput = () => doc.getElementById('comments-sheet-input');
    world.sheetSend = () => (world.sheet() ? world.sheet().querySelector('.comments-sheet-send') : null);
    world.sheetStatus = () => (world.sheet() ? world.sheet().querySelector('.comments-sheet-status') : null);
    world.card = (id) => doc.getElementById(`comment-${id}`);
    world.previews = () => world.list.querySelectorAll('.comment-preview');
    world.messages = () => (world.sheetMessages() ? world.sheetMessages().querySelectorAll('.sheet-message') : []);

    return world;
};

const load = (world) => {
    const utils = fs.readFileSync(UTILS, 'utf8');
    const source = fs.readFileSync(SOURCE, 'utf8');
    vm.runInNewContext(`${utils}\n${source}`, world.sandbox, { filename: 'comments-bundle.js' });
};

const SESSION = {
    access_token: 'test-token',
    user: { user_metadata: { full_name: 'خواننده‌ی آزمایش' } }
};

/* Neutral fixtures: no real reader names. r1 carries a three-message
   conversation (one translator reply, one deep reader reply); r2 a single
   reader reply; r3 none. Timestamps are deliberately out of API order. */
const FIXTURE = [
    { id: 'r1', name: 'خواننده‌ی یک', text: 'متن دیدگاه یکم', date: '۱۹ شهریور', timestamp: 1000, parentId: null, likes: 5, role: null },
    { id: 'r2', name: 'خواننده‌ی دو', text: 'متن دیدگاه دوم', date: '۴ مهر', timestamp: 2000, parentId: null, likes: 0, role: null },
    { id: 'r3', name: 'خواننده‌ی سه', text: 'متن دیدگاه سوم', date: '۳۰ شهریور', timestamp: 1500, parentId: null, likes: 2, role: null },
    { id: 'a1', name: 'مترجم اثر', text: 'پاسخ مترجم', date: '۲۲ شهریور', timestamp: 3000, parentId: 'r1', likes: 1, role: 'translator' },
    { id: 'a2', name: 'خواننده‌ی یک', text: 'پاسخ خواننده', date: '۲۳ شهریور', timestamp: 4000, parentId: 'a1', likes: 0, role: null },
    { id: 'a3', name: 'خواننده‌ی چهار', text: 'پاسخ دیگر', date: '۲۴ شهریور', timestamp: 3500, parentId: 'r1', likes: 0, role: null },
    { id: 'b1', name: 'خواننده‌ی پنج', text: 'پاسخ به دیدگاه دوم', date: '۵ مهر', timestamp: 5000, parentId: 'r2', likes: 0, role: null }
];

module.exports = { makeWorld, load, fire, SESSION, FIXTURE, SOURCE, UTILS };