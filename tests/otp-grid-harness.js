'use strict';

const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

const SOURCE = path.join(__dirname, '..', 'js/src/30-otp-cells.js');
const FOOTER = path.join(__dirname, '..', 'templates/_footer.html');

/* The component is built from the markup the site actually ships: one real
   input (#auth-otp-input) laid over a row of purely visual boxes (.otp-box).
   Reading the attributes from the footer keeps maxlength, inputmode and
   autocomplete part of every test instead of something the harness invents. */
const readMarkup = () => {
    const html = fs.readFileSync(FOOTER, 'utf8');
    const inputTag = (html.match(/<input\b[^>]*\bid="auth-otp-input"[^>]*>/) || [null])[0];
    const attributes = {};
    if (inputTag) {
        for (const [, name, value] of inputTag.matchAll(/([a-zA-Z-]+)\s*=\s*"([^"]*)"/g)) {
            attributes[name] = value;
        }
    }
    const boxCount = (html.match(/class="otp-box"/g) || []).length;
    return { attributes, boxCount };
};

const makeClassList = () => {
    const names = new Set();
    return {
        add: (name) => names.add(name),
        remove: (name) => names.delete(name),
        contains: (name) => names.has(name),
        toggle: (name, force) => {
            const next = force === undefined ? !names.has(name) : !!force;
            if (next) names.add(name); else names.delete(name);
            return next;
        }
    };
};

const makeHarness = () => {
    const document = { activeElement: null };
    const markup = readMarkup();

    const listeners = new Map();
    const input = {
        value: '',
        attributes: Object.assign({}, markup.attributes),
        classList: makeClassList(),
        focused: false,
        setAttribute(name, value) { this.attributes[name] = String(value); },
        getAttribute(name) { return name in this.attributes ? this.attributes[name] : null; },
        addEventListener(type, fn) {
            if (!listeners.has(type)) listeners.set(type, []);
            listeners.get(type).push(fn);
        },
        fire(type, event = {}) {
            const shaped = Object.assign({ type, target: this, preventDefault() { this.defaultPrevented = true; } }, event);
            [...(listeners.get(type) || [])].forEach((fn) => fn.call(this, shaped));
            return shaped;
        },
        focus() { document.activeElement = this; this.focused = true; this.fire('focus'); },
        blur() { if (document.activeElement === this) document.activeElement = null; this.focused = false; this.fire('blur'); },
        select() { this.selected = true; }
    };

    const boxes = Array.from({ length: markup.boxCount }, () => ({
        textContent: '',
        classList: makeClassList()
    }));

    const submits = [];
    const form = {
        dataset: {},
        classList: makeClassList(),
        submitted: 0,
        requestSubmit() { this.submitted += 1; submits.push(this.submitted); },
        addEventListener() {},
        dispatchEvent() {}
    };
    const grid = {
        dataset: { otpLength: '6' },
        classList: makeClassList(),
        offsetParent: {},
        querySelectorAll(selector) { return selector === '.otp-box' ? boxes : []; },
        addEventListener(type, fn) {
            if (!this._listeners) this._listeners = new Map();
            if (!this._listeners.has(type)) this._listeners.set(type, []);
            this._listeners.get(type).push(fn);
        },
        dispatchEvent(event) {
            const fns = (this._listeners && this._listeners.get(event.type)) || [];
            fns.forEach((fn) => fn(event));
        },
        fire(type) { this.dispatchEvent({ type }); }
    };
    document.getElementById = (id) => {
        if (id === 'otp-grid') return grid;
        if (id === 'auth-otp-input') return input;
        if (id === 'otp-verify-form') return form;
        return null;
    };

    /* The auto-submit guard clears itself on a timer; keeping the callbacks
       lets a test decide when that window has elapsed. */
    const timers = [];
    const context = {
        document,
        window: {},
        console,
        Array,
        String,
        Number,
        Math,
        Date,
        setTimeout: (fn) => { timers.push(fn); return timers.length; },
        clearTimeout: () => {},
        Event: class FakeEvent {
            constructor(type) { this.type = type; }
        },
        toPersianDigits: (value) => String(value).replace(/\d/g, (digit) => '۰۱۲۳۴۵۶۷۸۹'[Number(digit)])
    };
    vm.createContext(context);
    vm.runInContext(fs.readFileSync(SOURCE, 'utf8'), context, { filename: '30-otp-cells.js' });

    return {
        input,
        boxes,
        grid,
        form,
        document,
        submits,
        setLength(length) {
            if (length === undefined) delete grid.dataset.otpLength;
            else grid.dataset.otpLength = String(length);
        },
        focus() { input.focus(); },
        blur() { input.blur(); },
        /* A programmatic write followed by an input event -- what an IME or a
           script does. No browser clamp is applied. */
        setValue(text) {
            input.value = String(text);
            input.fire('input', { data: String(text), inputType: 'insertText' });
        },
        /* One keystroke appended to whatever is already there. */
        typeDigit(digit) {
            input.value += digit;
            input.fire('input', { data: digit, inputType: 'insertText' });
        },
        /* What iOS "From Messages", an IME and a paste all do: the editing
           pipeline clamps the insertion to maxlength BEFORE the input event,
           so the handler only ever sees what survived. */
        insertText(text) {
            const max = Number(input.getAttribute('maxlength'));
            const clamped = Number.isFinite(max) && max > 0
                ? String(text).slice(0, max)
                : String(text);
            input.value = clamped;
            input.fire('input', { data: clamped, inputType: 'insertText' });
        },
        paste(text) {
            const max = Number(input.getAttribute('maxlength'));
            const clamped = Number.isFinite(max) && max > 0
                ? String(text).slice(0, max)
                : String(text);
            input.value = clamped;
            input.fire('input', { data: clamped, inputType: 'insertFromPaste' });
        },
        backspace() {
            input.value = input.value.slice(0, -1);
            input.fire('input', { inputType: 'deleteContentBackward' });
        },
        sync() { grid.fire('otp:sync'); },
        clear() { grid.fire('otp:clear'); },
        runTimers() { const pending = timers.splice(0); pending.forEach((fn) => fn()); },
        boxDigits() { return boxes.map((box) => box.textContent); },
        activeIndex() { return boxes.findIndex((box) => box.classList.contains('is-active')); }
    };
};

module.exports = { makeHarness };