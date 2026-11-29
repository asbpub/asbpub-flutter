'use strict';

const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

const SOURCE = path.join(__dirname, '..', 'js', 'src', '13a-progress-store.js');

const makeStorage = (initial = {}, blocked = false) => {
    const data = new Map(Object.entries(initial).map(([k, v]) => [k, String(v)]));
    const guard = () => {
        if (blocked) throw new Error('storage blocked');
    };
    const storage = {
        getItem(key) { guard(); return data.has(key) ? data.get(key) : null; },
        setItem(key, value) { guard(); data.set(String(key), String(value)); },
        removeItem(key) { guard(); data.delete(String(key)); },
        key(index) { guard(); return Array.from(data.keys())[index] || null; },
        clear() { guard(); data.clear(); },
        get length() { guard(); return data.size; },
        _data: data
    };
    return storage;
};

const makeStoreHarness = (options = {}) => {
    if (!fs.existsSync(SOURCE)) throw new Error('missing ' + SOURCE);
    const storage = makeStorage(options.storage || {}, options.blocked);
    const window = {
        localStorage: storage,
        asbCachedSession: options.user
            ? () => ({ user: { id: options.user } })
            : () => null
    };
    const context = {
        window,
        console,
        JSON, Date, Math, Object, Array, String, Number,
        parseInt, isNaN, Set, Map, RegExp, Error
    };
    context.globalThis = context;
    vm.createContext(context);
    vm.runInContext(fs.readFileSync(SOURCE, 'utf8'), context, {
        filename: '13a-progress-store.js'
    });
    return {
        window,
        store: window.asbProgressStore,
        storage,
        setUser(id) {
            window.asbCachedSession = id ? () => ({ user: { id } }) : () => null;
        }
    };
};

module.exports = { makeStoreHarness, makeStorage, SOURCE };
