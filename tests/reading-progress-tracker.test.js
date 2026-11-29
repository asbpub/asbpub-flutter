'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { makePositionHarness } = require('./toc-current-harness');

const hasKey = (h, key) => Object.prototype.hasOwnProperty.call(h.storage, key);
const storedKeys = (h) => Object.keys(h.storage);
const lastPosKeys = (h) => storedKeys(h).filter((key) => key.indexOf('asb_last_pos') === 0);

test('records the position under the reading user\'s own key and writes no legacy share', () => {
    const h = makePositionHarness({ cachedUser: 'A' });

    h.fire(1);

    const keys = h.store.keys('story');
    assert.equal(h.storage[keys.id], 'p-2');
    assert.ok(Number(h.storage[keys.time]) > 0);
    assert.equal(h.store.keys('story').id, 'asb_progress:A:story');
    assert.deepEqual(lastPosKeys(h), []);
    assert.equal(hasKey(h, 'asb_progress_story'), false);
    assert.equal(hasKey(h, 'asb_progress_time_story'), false);
});

test('two readers on one device never read or overwrite each other', () => {
    const h = makePositionHarness({ cachedUser: 'A' });
    h.fire(1);
    const aKeys = h.store.keys('story');

    h.setUser('B');
    h.fire(2);
    const bKeys = h.store.keys('story');

    assert.equal(h.storage[aKeys.id], 'p-2');
    assert.equal(h.storage[bKeys.id], 'p-3');
    assert.notEqual(aKeys.id, bKeys.id);

    assert.equal(h.window.getReaderPositionId(), 'p-3');
    h.setUser('A');
    assert.equal(h.window.getReaderPositionId(), 'p-2');
});

test('a guest reading an inline page writes nothing at all', () => {
    const h = makePositionHarness();

    h.fire(1);
    h.fire(2);
    h.fireScroll();

    assert.deepEqual(storedKeys(h), []);
});

test('a reader whose cached identity changes mid-read writes nothing under the new identity', () => {
    const h = makePositionHarness({ cachedUser: 'A' });
    h.window.initProgressTracker();
    h.fire(1);
    const aKeys = h.store.keys('story');

    h.setUser('B');
    h.fire(2);

    assert.equal(h.storage[aKeys.id], 'p-2');
    assert.equal(hasKey(h, h.store.keys('story').id), false);
});

test('a reader whose identity disappears mid-read writes nothing more', () => {
    const h = makePositionHarness({ cachedUser: 'A' });
    h.window.initProgressTracker();
    h.fire(1);
    const aKeys = h.store.keys('story');

    h.setUser(null);
    h.fire(2);

    assert.equal(h.storage[aKeys.id], 'p-2');
    assert.equal(storedKeys(h).filter((key) => key.indexOf('asb_progress:') === 0).length, 1);
});

test('a dismissed restore blocks the observer until the reader actually scrolls', () => {
    const h = makePositionHarness({ cachedUser: 'A' });
    h.store.blockRecordUntilScroll();

    h.fire(1);
    assert.deepEqual(storedKeys(h), []);

    h.fireScroll();
    h.fire(1);
    assert.equal(h.store.readPosition('story'), 'p-2');
});

test('restarting removes only the current reader\'s local position', async () => {
    const h = makePositionHarness({ cachedUser: 'A' });
    h.store.write('story', 'p-1', 1700000000000);

    h.setUser('B');
    h.store.write('story', 'p-4', 1700000000001);

    h.setUser('A');
    const ok = await h.window.setWorkCompleted(false);

    assert.equal(ok, true);
    assert.equal(h.store.readPosition('story'), null);
    assert.equal(h.upserts.length, 1);
    assert.equal(h.upserts[0].user_id, 'A');
    assert.equal(h.upserts[0].is_completed, false);

    h.setUser('B');
    assert.equal(h.store.readPosition('story'), 'p-4');
});

test('a restart never removes the keys of a different cached identity', async () => {
    const h = makePositionHarness({ cachedUser: 'A' });
    h.store.write('story', 'p-1', 1700000000000);
    h.setSession('B');

    const ok = await h.window.setWorkCompleted(false);

    assert.equal(ok, false);
    assert.equal(h.upserts.length, 0);
    assert.equal(h.store.readPosition('story'), 'p-1');
});

test('a live session for another reader never writes that reader\'s cloud row', async () => {
    const h = makePositionHarness({ cachedUser: 'A' });
    h.setSession('B');

    await h.window.syncProgressToDB(42, 'p-2');

    assert.equal(h.upserts.length, 0);
    assert.equal(h.store.cache.get('B', 'story'), null);
});

test('a locked page keeps the paragraph but records no percentage', () => {
    const h = makePositionHarness({ cachedUser: 'A', paywall: true });

    h.fire(1);

    assert.equal(h.store.readPosition('story'), 'p-2');
    assert.ok(h.store.readTime('story') > 0);
    assert.deepEqual(lastPosKeys(h), []);
    assert.equal(h.upserts.length, 0);
});

test('a still-arriving paid work keeps the paragraph but records no percentage', () => {
    const h = makePositionHarness({ cachedUser: 'A' });
    h.window.isPremiumReader = true;
    h.window.hasReachedEnd = false;

    h.fire(1);

    assert.equal(h.store.readPosition('story'), 'p-2');
    assert.ok(h.store.readTime('story') > 0);
    assert.deepEqual(lastPosKeys(h), []);
    assert.equal(h.upserts.length, 0);
    assert.equal(h.store.cache.get('A', 'story'), null);
});

test('a successful sync mirrors the exact sent row into the reader cache', async () => {
    const h = makePositionHarness({ cachedUser: 'A' });

    await h.window.syncProgressToDB(42, 'p-2');

    assert.equal(h.upserts.length, 1);
    const sent = h.upserts[0];
    const cached = h.store.cache.get('A', 'story');

    assert.equal(sent.user_id, 'A');
    assert.equal(sent.paragraph_id, 'p-2');
    assert.equal(sent.percentage, 42);
    assert.equal(cached.paragraph_id, 'p-2');
    assert.equal(cached.percentage, 42);
    assert.equal(cached.updated_at, sent.updated_at);
});

test('offline, a record never reaches the cloud and the cache stays as it was', async () => {
    const h = makePositionHarness({ cachedUser: 'A', onLine: false });
    h.store.cache.replace('A', [{
        content_slug: 'story',
        chunk_key: 'full',
        paragraph_id: 'p-1',
        percentage: 12,
        is_completed: false,
        updated_at: '2026-10-01T00:00:00.000Z'
    }]);

    await h.window.syncProgressToDB(42, 'p-2');

    assert.equal(h.upserts.length, 0);
    assert.equal(h.store.cache.get('A', 'story').paragraph_id, 'p-1');
});
