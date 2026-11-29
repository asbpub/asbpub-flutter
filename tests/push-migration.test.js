'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const DIR = path.join(__dirname, '..', 'supabase', 'migrations');
const NAME = '42_push_updated_at.sql';
const FILE = path.join(DIR, NAME);

const sql = () => fs.readFileSync(FILE, 'utf8');

test('W3: the push timestamp migration keeps its number and the newest migration is unique', () => {
    const files = fs.readdirSync(DIR).filter(f => /^\d+_.*\.sql$/.test(f));
    const numbers = files.map(f => Number(f.split('_')[0]));
    const highest = Math.max(...numbers);
    assert.equal(highest, 51, `expected 51 to be the highest migration number, saw ${highest}`);
    assert.equal(files.filter(f => Number(f.split('_')[0]) === 45).length, 1, 'migration number 45 must be unique');
    assert.equal(files.filter(f => Number(f.split('_')[0]) === 44).length, 1, 'migration number 44 must be unique');
    assert.equal(files.filter(f => Number(f.split('_')[0]) === 43).length, 1, 'migration number 43 must be unique');
    assert.equal(files.filter(f => Number(f.split('_')[0]) === 42).length, 1, 'migration number 42 must be unique');
    assert.ok(fs.existsSync(FILE), NAME + ' must exist');
});

test('W3: the migration moves updated_at on UPDATE for both push tables', () => {
    const text = sql();
    assert.match(text, /create or replace function/i);
    assert.match(text, /new\.updated_at\s*:?=\s*now\(\)/i);
    for (const table of ['push_subscriptions', 'push_prefs']) {
        assert.match(text, new RegExp(`before update on public\\.${table}`, 'i'), table + ' needs a BEFORE UPDATE trigger');
        assert.match(text, new RegExp(`drop trigger if exists \\w+ on public\\.${table}`, 'i'), table + ' must be rerunnable');
        assert.match(text, new RegExp(`create trigger \\w+[\\s\\S]*on public\\.${table}`, 'i'), table + ' needs a CREATE TRIGGER');
    }
});

test('W3: the migration is destructive-free', () => {
    const text = sql();
    assert.doesNotMatch(text, /\bdrop table\b/i);
    assert.doesNotMatch(text, /\btruncate\b/i);
    assert.doesNotMatch(text, /\bdelete from\b/i);
});
