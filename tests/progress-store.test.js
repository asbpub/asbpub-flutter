'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { makeStoreHarness, makeStorage } = require('./progress-store-harness');

const ROW = (slug, id, iso) => ({
    content_slug: slug,
    chunk_key: 'full',
    paragraph_id: id,
    percentage: 40,
    is_completed: false,
    updated_at: iso
});

test('keys are per user and a browser with no cached identity has none', () => {
    const h = makeStoreHarness({ user: 'A' });
    const keys = h.store.keys('story');
    assert.equal(keys.id, 'asb_progress:A:story');
    assert.equal(keys.time, 'asb_progress_time:A:story');
    assert.equal('lastPos' in keys, false);
    assert.equal(h.store.cacheKey('A'), 'asb_progress_cache:A');

    h.setUser(null);
    assert.equal(h.store.userId(), null);
    assert.equal(h.store.keys('story'), null);
    assert.equal(h.store.cacheKey(''), null);
    assert.equal(h.store.cacheKey(null), null);
});

test('legacy cleanup removes only the strict legacy shapes', () => {
    const h = makeStoreHarness({ user: 'A' });
    const a = h.store.keys('story');
    h.storage.setItem(a.id, 'p-1');
    h.storage.setItem(a.time, '1000');
    h.storage.setItem(h.store.cacheKey('A'), '{"v":1,"rows":{}}');
    h.setUser('B');
    const b = h.store.keys('story');
    h.storage.setItem(b.id, 'p-2');
    h.storage.setItem(b.time, '2000');
    h.store.legacyKeys('story').forEach((key, index) => {
        h.storage.setItem(key, String(index));
    });
    h.storage.setItem('asb_lib_cache_A', '{}');
    h.storage.setItem('asb_highlights_/main/x', '[]');
    h.storage.setItem('asb_bookmarks_/main/x', '[]');
    h.storage.setItem('asb_reading_theme', 'night');

    h.store.cleanupLegacy();

    h.setUser('A');
    const afterA = h.store.keys('story');
    h.setUser('B');
    const afterB = h.store.keys('story');
    [afterA.id, afterA.time, afterB.id, afterB.time].forEach((key) => {
        assert.ok(h.storage.getItem(key) !== null, key);
    });
    assert.ok(h.storage.getItem(h.store.cacheKey('A')) !== null);
    ['asb_lib_cache_A', 'asb_highlights_/main/x', 'asb_bookmarks_/main/x', 'asb_reading_theme']
        .forEach((key) => assert.ok(h.storage.getItem(key) !== null, key));
    h.store.legacyKeys('story').forEach((key) => {
        assert.equal(h.storage.getItem(key), null, key);
    });
});

test('legacy cleanup is idempotent and survives blocked storage', () => {
    const h = makeStoreHarness({ user: 'A', blocked: true });
    assert.doesNotThrow(() => {
        h.store.cleanupLegacy();
        h.store.cleanupLegacy();
    });
});

test('two users on one device never read or remove each other', () => {
    const h = makeStoreHarness({ user: 'A' });
    assert.equal(h.store.write('story', 'p-a', 1000), true);
    h.setUser('B');
    assert.equal(h.store.readPosition('story'), null);
    assert.equal(h.store.write('story', 'p-b', 2000), true);
    assert.equal(h.store.readPosition('story'), 'p-b');
    assert.equal(h.store.remove('story'), true);
    h.setUser('A');
    assert.equal(h.store.readPosition('story'), 'p-a');
    assert.equal(h.store.readTime('story'), 1000);
});

test('localTimeRows returns only the requested user and nothing for an empty uid', () => {
    const h = makeStoreHarness({ user: 'A' });
    h.store.write('one', 'p-1', 1000);
    h.store.write('two', 'p-2', 2000);
    h.setUser('B');
    h.store.write('three', 'p-3', 3000);
    const a = h.store.localTimeRows('A');
    assert.equal(a.length, 2);
    assert.equal(a[0].slug, 'one');
    assert.equal(a[0].at, 1000);
    assert.equal(a[1].slug, 'two');
    assert.equal(a[1].at, 2000);
    const b = h.store.localTimeRows('B');
    assert.equal(b.length, 1);
    assert.equal(b[0].slug, 'three');
    assert.equal(h.store.localTimeRows('').length, 0);
    assert.equal(h.store.localTimeRows(null).length, 0);
});

test('the cloud cache stores only cloud rows and tolerates bad JSON', () => {
    const h = makeStoreHarness({ user: 'A' });
    assert.equal(h.store.cache.put('A', ROW('story', 'p-1', '2026-10-30T10:00:00.000Z')), true);
    assert.equal(h.store.cache.get('A', 'story').paragraph_id, 'p-1');
    assert.equal(h.store.cache.put('A', { ...ROW('local', 'p-2', '2026-10-30T10:00:00.000Z'), local_only: true }), false);
    assert.equal(h.store.cache.get('A', 'local'), null);
    h.storage.setItem(h.store.cacheKey('A'), '{bad');
    assert.equal(h.store.cache.get('A', 'story'), null);
    assert.equal(h.store.cache.replace('A', [
        ROW('story', 'p-3', '2026-10-30T11:00:00.000Z'),
        { ...ROW('local', 'p-4', '2026-10-30T11:00:00.000Z'), local_only: true }
    ]), true);
    assert.equal(h.store.cache.get('A', 'story').paragraph_id, 'p-3');
    assert.equal(h.store.cache.get('A', 'local'), null);
    assert.equal(h.store.cache.delete('A', 'story'), true);
    assert.equal(h.store.cache.get('A', 'story'), null);
});

test('cache writes fail quietly when storage is blocked', () => {
    const h = makeStoreHarness({ user: 'A', blocked: true });
    assert.doesNotThrow(() => {
        assert.equal(h.store.cache.put('A', ROW('story', 'p-1', '2026-10-30T10:00:00.000Z')), false);
        assert.equal(h.store.cache.get('A', 'story'), null);
        assert.equal(h.store.cache.replace('A', []), false);
    });
});

test('planRestore chooses local, cloud, cache, none and the modal', () => {
    const h = makeStoreHarness({ user: 'A' });
    const cloud = ROW('story', 'p-5', '2026-10-30T10:00:00.000Z');
    const cache = ROW('story', 'p-6', '2026-10-30T10:05:00.000Z');

    const local = h.store.planRestore({ localId: 'p-1', localTime: 1000 });
    assert.equal(local.targetId, 'p-1');
    assert.equal(local.source, 'local');
    assert.equal(local.writeLocalAt, null);
    assert.equal(local.showModal, false);
    assert.equal(local.cloudRow, null);
    const adopted = h.store.planRestore({ cloudRow: cloud });
    assert.equal(adopted.targetId, 'p-5');
    assert.equal(adopted.source, 'cloud');
    assert.equal(adopted.writeLocalAt, Date.parse(cloud.updated_at));
    assert.equal(h.store.planRestore({ cacheRow: cache }).source, 'cache');
    assert.equal(h.store.planRestore({}).source, 'none');

    const modal = h.store.planRestore({
        localId: 'p-1',
        localTime: Date.parse('2026-10-30T09:00:00.000Z'),
        cloudRow: cloud
    });
    assert.equal(modal.showModal, true);
    assert.equal(modal.targetId, null);
    assert.equal(modal.cloudRow.paragraph_id, 'p-5');

    const same = h.store.planRestore({
        localId: 'p-5',
        localTime: 1000,
        cloudRow: cloud
    });
    assert.equal(same.showModal, false);
    assert.equal(same.targetId, 'p-5');
    assert.equal(same.source, 'local');

    const localNewer = h.store.planRestore({
        localId: 'p-1',
        localTime: Date.parse('2026-10-30T12:00:00.000Z'),
        cloudRow: cloud
    });
    assert.equal(localNewer.showModal, false);
    assert.equal(localNewer.source, 'local');
});

test('adopting a cloud row writes its updated_at as the local time', () => {
    const h = makeStoreHarness({ user: 'A' });
    const cloud = ROW('story', 'p-9', '2026-10-30T10:00:00.000Z');
    const plan = h.store.planRestore({ cloudRow: cloud });
    assert.equal(h.store.write('story', plan.targetId, plan.writeLocalAt), true);
    assert.equal(h.store.readPosition('story'), 'p-9');
    assert.equal(h.store.readTime('story'), Date.parse(cloud.updated_at));
});

test('a browser with no cached identity writes nothing', () => {
    const h = makeStoreHarness();
    assert.equal(h.store.userId(), null);
    assert.equal(h.store.write('story', 'p-1', 1000), false);
    assert.equal(h.store.remove('story'), false);
    assert.equal(h.storage.length, 0);
    assert.equal(h.store.readPosition('story'), null);
});
