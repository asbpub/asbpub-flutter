'use strict';

/* A deliberately small DOM for 16b-outside-tier-chooser.js: elements,
   class lists, datasets, bubbling clicks, focus, cloning and a document
   that keeps every top-level node in insertion order -- document order is
   exactly what the payment code reads when it asks which tier is lit. */

const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

const SOURCE = path.join(__dirname, '..', 'js/src/16b-outside-tier-chooser.js');

const matches = (el, selector) => {
    if (!selector) return false;
    const parts = selector.split('.').filter(Boolean);
    if (!selector.startsWith('.')) {
        const tag = parts.shift().toUpperCase();
        if (el.tagName !== tag) return false;
    }
    return parts.every((name) => el.classList.contains(name));
};

const walk = (node, visit) => {
    node.children.forEach((child) => {
        visit(child);
        if (child.children.length) walk(child, visit);
    });
};

const makeElement = (doc, tag) => {
    const el = {
        ownerDocument: doc,
        tagName: tag.toUpperCase(),
        parentNode: null,
        children: [],
        _classes: [],
        _listeners: {},
        dataset: {},
        attributes: {},
        style: {},
        textContent: '',
        innerText: '',
        disabled: false,
        onclick: null
    };
    el.classList = {
        add(...names) {
            names.forEach((name) => { if (!el._classes.includes(name)) el._classes.push(name); });
        },
        remove(...names) {
            el._classes = el._classes.filter((name) => !names.includes(name));
        },
        contains(name) {
            return el._classes.includes(name);
        },
        toggle(name, force) {
            const on = force === undefined ? !el._classes.includes(name) : !!force;
            if (on) el.classList.add(name);
            else el.classList.remove(name);
            return on;
        }
    };
    el.appendChild = (child) => {
        child.parentNode = el;
        el.children.push(child);
        return child;
    };
    el.replaceChildren = (...nodes) => {
        el.children.forEach((child) => { child.parentNode = null; });
        el.children = [];
        nodes.forEach((node) => el.appendChild(node));
    };
    el.remove = () => {
        if (!el.parentNode) return;
        el.parentNode.children = el.parentNode.children.filter((child) => child !== el);
        el.parentNode = null;
    };
    el.setAttribute = (name, value) => { el.attributes[name] = String(value); };
    el.getAttribute = (name) => (name in el.attributes ? el.attributes[name] : null);
    el.contains = (node) => {
        let cursor = node;
        while (cursor) {
            if (cursor === el) return true;
            cursor = cursor.parentNode;
        }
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
    el.addEventListener = (type, fn) => {
        (el._listeners[type] = el._listeners[type] || []).push(fn);
    };
    el.click = () => {
        if (!el.disabled) fire(el, 'click');
    };
    el.cloneNode = () => {
        const copy = makeElement(doc, el.tagName);
        copy._classes = el._classes.slice();
        copy.dataset = { ...el.dataset };
        copy.attributes = { ...el.attributes };
        copy.textContent = el.textContent;
        copy.innerText = el.innerText;
        el.children.forEach((child) => copy.appendChild(child.cloneNode()));
        return copy;
    };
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
    if (type === 'click' && typeof target.onclick === 'function') {
        target.onclick.call(target, event);
    }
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
    const doc = {
        activeElement: null,
        _listeners: {},
        body: null
    };
    doc.body = makeElement(doc, 'body');
    doc.addEventListener = (type, fn) => {
        (doc._listeners[type] = doc._listeners[type] || []).push(fn);
    };
    doc.querySelectorAll = (selector) => {
        const found = [];
        walk(doc.body, (node) => { if (matches(node, selector)) found.push(node); });
        return found;
    };
    doc.querySelector = (selector) => doc.querySelectorAll(selector)[0] || null;
    return doc;
};

const idOf = (doc, id) => {
    let found = null;
    walk(doc.body, (node) => { if (!found && node.attributes.id === id) found = node; });
    return found;
};

const attach = (doc, parent, tag, options = {}) => {
    const el = makeElement(doc, tag);
    if (options.id) el.setAttribute('id', options.id);
    (options.classes || []).forEach((name) => el.classList.add(name));
    if (options.tier) el.dataset.tier = options.tier;
    if (options.lane) el.dataset.lane = options.lane;
    if (options.text !== undefined) {
        el.textContent = options.text;
        el.innerText = options.text;
    }
    if (options.onclick) el.onclick = options.onclick;
    parent.appendChild(el);
    return el;
};

const docKey = (doc) => {
    doc.getElementById = (id) => idOf(doc, id);
    return doc;
};

const makeWorld = (options = {}) => {
    const doc = docKey(makeDocument());
    const world = { doc, proxyClicks: 0, buys: 0 };

    world.outside = attach(doc, doc.body, 'button', { id: 'buy-full-btn', classes: ['btn-read'] });

    const paywall = attach(doc, doc.body, 'div', { id: 'paywall-overlay', classes: ['paywall-overlay'] });
    const box = attach(doc, paywall, 'div', { classes: ['paywall-box'] });
    if (options.twoTiers !== false) {
        const tiers = attach(doc, box, 'div', { classes: ['paywall-tiers'] });
        attach(doc, tiers, 'p', { classes: ['paywall-tier-head'], text: 'خارج از ایران' });
        attach(doc, tiers, 'button', { classes: ['paywall-tier-btn'], tier: 'base', lane: 'eur', text: 'قیمت پایه' });
        attach(doc, tiers, 'button', { classes: ['paywall-tier-btn'], tier: 'special', lane: 'eur', text: 'حمایت ویژه' });
        attach(doc, tiers, 'p', { classes: ['paywall-tier-head'], text: 'داخل ایران' });
        world.paywallBase = attach(doc, tiers, 'button', {
            classes: ['paywall-tier-btn', 'active'], tier: 'base', lane: 'rial', text: 'قیمت پایه'
        });
        world.paywallSpecial = attach(doc, tiers, 'button', {
            classes: ['paywall-tier-btn'], tier: 'special', lane: 'rial', text: 'حمایت ویژه'
        });
        attach(doc, box, 'p', { classes: ['tier-note'], text: 'توضیح حمایت ویژه' });
    }
    world.realBuy = attach(doc, box, 'button', {
        id: 'purchase-premium-btn',
        classes: ['btn-primary', 'paywall-buy-btn'],
        text: 'پرداخت',
        onclick: () => { world.buys += 1; }
    });

    if (options.chooser !== false) {
        const chooser = attach(doc, doc.body, 'div', { id: 'tier-chooser-overlay', classes: ['auth-modal-overlay'] });
        chooser.setAttribute('aria-hidden', 'true');
        const shell = attach(doc, chooser, 'div', { classes: ['auth-modal-box'] });
        world.closeBtn = attach(doc, shell, 'button', { id: 'close-tier-chooser', classes: ['close-modal-btn'] });
        attach(doc, shell, 'h2', { id: 'tier-chooser-title', text: 'خرید نسخه‌ی کامل' });
        world.body = attach(doc, shell, 'div', { id: 'tier-chooser-body' });
        world.confirm = attach(doc, shell, 'button', {
            id: 'tier-chooser-confirm',
            classes: ['btn-primary', 'paywall-buy-btn'],
            text: 'پرداخت'
        });
        world.chooser = chooser;
        world.shell = shell;
    }

    return world;
};

const load = (world) => {
    const source = fs.readFileSync(SOURCE, 'utf8');
    const sandbox = { window: { document: world.doc }, document: world.doc };
    vm.runInNewContext(source, sandbox, { filename: '16b-outside-tier-chooser.js' });
};

/* 29-pre-launch-countdown.js registers its proxy after 16b has run. */
const attachProxy = (world) => {
    world.outside.addEventListener('click', () => { world.proxyClicks += 1; });
};

const pressKey = (world, key, shiftKey = false) => {
    fire(world.doc, 'keydown', { key, shiftKey });
};

module.exports = { makeWorld, load, attachProxy, pressKey, SOURCE };
