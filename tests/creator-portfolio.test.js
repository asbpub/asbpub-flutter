'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

const SOURCE = fs.readFileSync(
    path.join(__dirname, '..', 'js', 'src', '43-creator-portfolio.js'),
    'utf8'
);

class FakeClassList {
    constructor() {
        this.names = new Set();
    }

    add(...names) {
        names.forEach((name) => this.names.add(name));
    }

    remove(...names) {
        names.forEach((name) => this.names.delete(name));
    }

    contains(name) {
        return this.names.has(name);
    }

    toggle(name, force) {
        if (force) this.names.add(name);
        else this.names.delete(name);
    }
}

function element(dataset = {}) {
    return {
        dataset,
        classList: new FakeClassList(),
        listeners: {},
        style: { setProperty() {} },
        setAttribute() {},
        addEventListener(type, listener) {
            this.listeners[type] = listener;
        },
        click() {
            this.listeners.click();
        }
    };
}

function portfolio(cardRoles) {
    const cards = cardRoles.map((roles) => element({ cpRoles: roles }));
    const tabs = ['all', 'طراح جلد', 'مترجم'].map((cpRole) => element({ cpRole }));
    const grid = { children: cards, dataset: { cpCap: '8' } };
    const section = {
        dataset: {},
        querySelector(selector) {
            if (selector === '.cp-grid') return grid;
            if (selector === '.cp-more') return null;
            return null;
        },
        querySelectorAll(selector) {
            return selector === '.cp-tab' ? tabs : [];
        }
    };
    const document = {
        querySelector(selector) {
            return selector === '.profile-portfolio' ? section : null;
        }
    };
    const window = {
        matchMedia() {
            return { matches: true };
        }
    };

    vm.runInNewContext(SOURCE, { document, window });
    return { cards, tabs };
}

function visible(cards) {
    return cards.map((card) => !card.classList.contains('is-cp-out'));
}

test('a role containing a space shows every card carrying that complete role', () => {
    const { cards, tabs } = portfolio(['طراح جلد', 'مترجم طراح جلد', 'مترجم']);

    tabs[1].click();

    assert.deepEqual(visible(cards), [true, true, false]);
});

test('a single-word role still selects its own cards, including multi-role cards', () => {
    const { cards, tabs } = portfolio(['طراح جلد', 'مترجم طراح جلد', 'مترجم']);

    tabs[2].click();

    assert.deepEqual(visible(cards), [false, true, true]);
});
