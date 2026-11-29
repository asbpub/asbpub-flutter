'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

const MERGE_SOURCE = fs.readFileSync(
    path.join(__dirname, '..', 'js', 'src', '19a-annotation-merge.js'),
    'utf8'
);
const BOOKMARK_SOURCE = fs.readFileSync(
    path.join(__dirname, '..', 'js', 'src', '19c-bookmark-sync.js'),
    'utf8'
);
const SYNC_SOURCE = fs.readFileSync(
    path.join(__dirname, '..', 'js', 'src', '19-cloud-sync-engine.js'),
    'utf8'
);

const LOCAL_KEY = 'asb_bookmarks_/test-book';
const PENDING_KEY = 'asb_bookmark_deletes_test-book';

const T1 = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
const T2 = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
const T3 = 'cccccccc-cccc-4ccc-8ccc-cccccccccccc';
const R1 = 'dddddddd-dddd-4ddd-8ddd-dddddddddddd';

const localBookmark = (paragraphId, overrides = {}) => ({
    id: paragraphId,
    text: `text-${paragraphId}`,
    at: 1000,
    ...overrides
});

const remoteBookmark = (paragraphId, overrides = {}) => ({
    id: R1,
    user_id: 'user-1',
    content_slug: 'test-book',
    chunk_key: 'full',
    paragraph_id: paragraphId,
    created_at: '2026-01-01T00:00:00.000Z',
    ...overrides
});

const tombstoneRow = (paragraphId, overrides = {}) => ({
    id: T1,
    user_id: 'user-1',
    content_slug: 'test-book',
    chunk_key: 'full',
    paragraph_id: paragraphId,
    deleted_at: '2026-01-02T00:00:00.000Z',
    ...overrides
});

const createStorage = () => {
    const data = new Map();
    const failKeys = new Set();

    return {
        get length() { return data.size; },
        key(index) { return Array.from(data.keys())[index] ?? null; },
        getItem(key) { return data.has(String(key)) ? data.get(String(key)) : null; },
        setItem(key, value) {
            if (failKeys.has(String(key))) {
                const error = new Error('QuotaExceededError');
                error.name = 'QuotaExceededError';
                throw error;
            }
            data.set(String(key), String(value));
        },
        removeItem(key) { data.delete(String(key)); },
        clear() { data.clear(); },
        failKey(key) { failKeys.add(String(key)); },
        allowKey(key) { failKeys.delete(String(key)); }
    };
};

const createCloud = ({
    userId = 'user-1',
    bookmarks = [],
    tombstones = []
} = {}) => {
    const state = {
        bookmarks: bookmarks.map(row => ({ ...row })),
        tombstones: tombstones.map(row => ({ ...row })),
        calls: []
    };
    const flags = {
        failTombstoneRead: false,
        failTombstoneWrite: false,
        failTombstoneDelete: false,
        failBookmarkRead: false,
        failBookmarkWrite: false,
        failBookmarkDelete: false
    };

    const matches = (row, filters, inFilter) => {
        for (const [column, value] of filters) {
            if (String(row[column]) !== String(value)) return false;
        }
        if (inFilter && !inFilter.values.map(String).includes(String(row[inFilter.column]))) {
            return false;
        }
        return true;
    };

    const tableRows = (table) => {
        if (table === 'bookmarks') return state.bookmarks;
        if (table === 'bookmark_tombstones') return state.tombstones;
        return [];
    };

    const from = (table) => {
        let op = null;
        let payload = null;
        let options = null;
        const filters = [];
        let inFilter = null;

        const chain = {
            select(columns) { op = 'select'; payload = columns; return chain; },
            upsert(rows, upsertOptions) {
                op = 'upsert';
                payload = rows;
                options = upsertOptions;
                return chain;
            },
            delete() { op = 'delete'; return chain; },
            eq(column, value) { filters.push([column, value]); return chain; },
            in(column, values) { inFilter = { column, values }; return chain; },
            then(resolve, reject) {
                state.calls.push({
                    table,
                    op,
                    rows: payload === null ? null : JSON.parse(JSON.stringify(payload)),
                    options,
                    filters: filters.slice(),
                    inFilter: inFilter
                        ? { column: inFilter.column, values: Array.from(inFilter.values) }
                        : null
                });

                let result = { data: null, error: null };

                if (op === 'select') {
                    if (table === 'bookmark_tombstones' && flags.failTombstoneRead) {
                        result = { data: null, error: { message: 'tombstone read failed' } };
                    } else if (table === 'bookmarks' && flags.failBookmarkRead) {
                        result = { data: null, error: { message: 'bookmark read failed' } };
                    } else {
                        result = {
                            data: tableRows(table)
                                .filter(row => matches(row, filters, inFilter))
                                .map(row => ({ ...row })),
                            error: null
                        };
                    }
                } else if (op === 'upsert') {
                    if (table === 'bookmark_tombstones') {
                        if (flags.failTombstoneWrite) {
                            result = { error: { message: 'tombstone write failed' } };
                        } else {
                            for (const row of payload || []) {
                                const exists = state.tombstones.some(item => String(item.id) === String(row.id));
                                if (!exists) state.tombstones.push({ ...row });
                            }
                        }
                    } else if (table === 'bookmarks') {
                        if (flags.failBookmarkWrite) {
                            result = { error: { message: 'bookmark write failed' } };
                        } else {
                            for (const row of payload || []) {
                                const index = state.bookmarks.findIndex(item =>
                                    String(item.user_id) === String(row.user_id)
                                    && String(item.content_slug) === String(row.content_slug)
                                    && String(item.chunk_key) === String(row.chunk_key)
                                    && String(item.paragraph_id) === String(row.paragraph_id)
                                );
                                if (index === -1) {
                                    state.bookmarks.push({
                                        id: row.id || `generated-${state.bookmarks.length + 1}`,
                                        created_at: '2026-01-01T00:00:00.000Z',
                                        ...row
                                    });
                                } else {
                                    state.bookmarks[index] = { ...state.bookmarks[index], ...row };
                                }
                            }
                        }
                    }
                } else if (op === 'delete') {
                    const targets = tableRows(table).filter(row => matches(row, filters, inFilter));
                    if (table === 'bookmark_tombstones') {
                        if (flags.failTombstoneDelete) {
                            result = { error: { message: 'tombstone delete failed' } };
                        } else {
                            state.tombstones = state.tombstones.filter(row => !targets.includes(row));
                        }
                    } else if (table === 'bookmarks') {
                        if (flags.failBookmarkDelete) {
                            result = { error: { message: 'bookmark delete failed' } };
                        } else {
                            state.bookmarks = state.bookmarks.filter(row => !targets.includes(row));
                        }
                    }
                }

                return Promise.resolve(result).then(resolve, reject);
            }
        };

        return chain;
    };

    return {
        state,
        flags,
        from,
        auth: {
            getSession: async () => ({
                data: { session: userId ? { user: { id: userId } } : null }
            })
        }
    };
};

const silentConsole = { log() {}, warn() {}, error() {} };

const createHarness = (options = {}) => {
    const storage = createStorage();
    const cloud = createCloud(options);
    const window = {
        location: { pathname: '/test-book' },
        asbSupabase: cloud
    };
    const context = vm.createContext({
        window,
        localStorage: storage,
        console: silentConsole,
        navigator: { onLine: true },
        document: {
            querySelectorAll: () => [],
            getElementById: () => null
        },
        setTimeout: (callback) => setTimeout(callback, 0),
        clearTimeout: () => {}
    });

    vm.runInContext(MERGE_SOURCE, context, { filename: '19a-annotation-merge.js' });
    vm.runInContext(BOOKMARK_SOURCE, context, { filename: '19c-bookmark-sync.js' });
    vm.runInContext(SYNC_SOURCE, context, { filename: '19-cloud-sync-engine.js' });

    return {
        window,
        storage,
        cloud,
        context,
        bookmarks: window.asbBookmarkSync,
        merge: window.asbAnnotationMerge,
        sync: window.asbCloudSync
    };
};

const seed = (harness, items) => {
    harness.storage.setItem(LOCAL_KEY, JSON.stringify(items));
};

const localItems = (harness) => JSON.parse(harness.storage.getItem(LOCAL_KEY) || '[]');
const pendingItems = (harness) => {
    const raw = harness.storage.getItem(PENDING_KEY);
    return raw === null ? null : JSON.parse(raw);
};
const idsOf = (items) => Array.from(items || [], item => String(item && item.id));
const tombstoneParagraphs = (harness) =>
    Array.from(harness.cloud.state.tombstones, row => String(row.paragraph_id));
const callKinds = (harness) =>
    Array.from(harness.cloud.state.calls, call => `${call.op}:${call.table}`);

test('the bookmark list key is spelled only by 19c', () => {
    const harness = createHarness();
    assert.equal(harness.bookmarks.bookmarkStorageKey(), LOCAL_KEY);
    assert.equal(harness.bookmarks.currentSlug(), 'test-book');
});

test('a quota-failed add leaves the local list unchanged', () => {
    const harness = createHarness();
    seed(harness, [localBookmark('p-1')]);
    harness.storage.failKey(LOCAL_KEY);

    const result = harness.bookmarks.addBookmark({ id: 'p-2', text: 'second' });

    assert.equal(result.ok, false);
    assert.equal(result.error, 'local-write');
    assert.deepEqual(idsOf(localItems(harness)), ['p-1']);
    assert.equal(pendingItems(harness), null);
});

test('remove queues first and hides the mark when the list write hits quota', () => {
    const harness = createHarness();
    seed(harness, [localBookmark('p-1'), localBookmark('p-2')]);
    harness.storage.failKey(LOCAL_KEY);

    const result = harness.bookmarks.removeBookmark('p-1');

    assert.equal(result.ok, true);
    assert.equal(result.localWritten, false);
    assert.deepEqual(Array.from(localItems(harness), item => item.id), ['p-1', 'p-2']);
    assert.deepEqual(Array.from(harness.bookmarks.readVisibleBookmarks(), item => item.id), ['p-2']);

    const pending = pendingItems(harness);
    assert.equal(pending.length, 1);
    assert.equal(pending[0].id, 'p-1');
    assert.match(pending[0].tombstoneId, /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i);
});

test('a queue that cannot be written leaves the bookmark in place', () => {
    const harness = createHarness();
    seed(harness, [localBookmark('p-1')]);
    harness.storage.failKey(PENDING_KEY);

    const result = harness.bookmarks.removeBookmark('p-1');

    assert.equal(result.ok, false);
    assert.equal(result.error, 'queue-write');
    assert.deepEqual(idsOf(localItems(harness)), ['p-1']);
    assert.deepEqual(Array.from(harness.bookmarks.readVisibleBookmarks(), item => item.id), ['p-1']);
});

test('re-adding after a removal cancels the pending deletion without a cloud call', async () => {
    const harness = createHarness();
    seed(harness, [localBookmark('p-1'), localBookmark('p-2')]);

    harness.bookmarks.removeBookmark('p-1');
    assert.equal(pendingItems(harness).length, 1);

    const result = harness.bookmarks.addBookmark({ id: 'p-1', text: 'again' });

    assert.equal(result.ok, true);
    assert.equal(result.duplicate, false);
    assert.equal(pendingItems(harness), null);
    assert.equal(typeof result.bookmark.readdedAt, 'number');
    assert.deepEqual(idsOf(localItems(harness)).sort(), ['p-1', 'p-2']);

    const remaining = await harness.bookmarks.flushPending('user-1', 'test-book');

    assert.deepEqual(idsOf(remaining), []);
    assert.equal(harness.cloud.state.calls.length, 0);
});

test('flushPending cancels a stale queue entry superseded by readdedAt', async () => {
    const harness = createHarness();
    seed(harness, [localBookmark('p-1', { readdedAt: 5000 })]);
    harness.storage.setItem(PENDING_KEY, JSON.stringify([{
        id: 'p-1',
        paragraphId: 'p-1',
        chunkKey: 'full',
        contentSlug: 'test-book',
        tombstoneId: T1,
        at: 1000
    }]));

    const remaining = await harness.bookmarks.flushPending('user-1', 'test-book');

    assert.deepEqual(idsOf(remaining), []);
    assert.equal(harness.storage.getItem(PENDING_KEY), null);
    assert.equal(harness.cloud.state.calls.length, 0);
});

test('flushPending writes the tombstone before deleting the row and reuses its id', async () => {
    const harness = createHarness({ bookmarks: [remoteBookmark('p-1')] });
    seed(harness, [localBookmark('p-1')]);
    harness.bookmarks.queueDeletion('p-1', 'test-book');
    const queuedId = pendingItems(harness)[0].tombstoneId;

    const remaining = await harness.bookmarks.flushPending('user-1', 'test-book');

    assert.deepEqual(idsOf(remaining), []);
    assert.equal(harness.storage.getItem(PENDING_KEY), null);
    assert.deepEqual(callKinds(harness), [
        'upsert:bookmark_tombstones',
        'delete:bookmarks'
    ]);
    assert.deepEqual(Array.from(harness.cloud.state.tombstones, row => row.id), [queuedId]);
    assert.equal(harness.cloud.state.tombstones[0].paragraph_id, 'p-1');
    assert.equal(harness.cloud.state.tombstones[0].chunk_key, 'full');
    assert.deepEqual(Array.from(harness.cloud.state.bookmarks), []);

    const callsAfterFirstFlush = harness.cloud.state.calls.length;
    await harness.bookmarks.flushPending('user-1', 'test-book');
    assert.equal(harness.cloud.state.calls.length, callsAfterFirstFlush);
});

test('a failed row delete keeps the queue and retries the same tombstone id', async () => {
    const harness = createHarness({ bookmarks: [remoteBookmark('p-1')] });
    seed(harness, [localBookmark('p-1')]);
    harness.bookmarks.queueDeletion('p-1', 'test-book');
    const queuedId = pendingItems(harness)[0].tombstoneId;
    harness.cloud.flags.failBookmarkDelete = true;

    const first = await harness.bookmarks.flushPending('user-1', 'test-book');

    assert.deepEqual(idsOf(first), ['p-1']);
    assert.equal(pendingItems(harness)[0].tombstoneId, queuedId);
    assert.deepEqual(Array.from(harness.cloud.state.tombstones, row => row.id), [queuedId]);
    assert.deepEqual(Array.from(harness.cloud.state.bookmarks, row => row.paragraph_id), ['p-1']);

    harness.cloud.flags.failBookmarkDelete = false;
    const second = await harness.bookmarks.flushPending('user-1', 'test-book');

    assert.deepEqual(idsOf(second), []);
    assert.deepEqual(Array.from(harness.cloud.state.tombstones, row => row.id), [queuedId]);
    assert.deepEqual(Array.from(harness.cloud.state.bookmarks), []);
});

test('flush keeps the pending entry when the local list cannot be cleared', async () => {
    const harness = createHarness({ bookmarks: [remoteBookmark('p-1')] });
    seed(harness, [localBookmark('p-1'), localBookmark('p-2')]);
    harness.bookmarks.queueDeletion('p-1', 'test-book');
    harness.storage.failKey(LOCAL_KEY);

    const first = await harness.bookmarks.flushPending('user-1', 'test-book');

    assert.deepEqual(idsOf(first), ['p-1']);
    assert.equal(pendingItems(harness).length, 1);
    assert.deepEqual(Array.from(harness.cloud.state.bookmarks), []);
    assert.deepEqual(Array.from(harness.bookmarks.readVisibleBookmarks(), item => item.id), ['p-2']);

    harness.storage.allowKey(LOCAL_KEY);
    const second = await harness.bookmarks.flushPending('user-1', 'test-book');

    assert.deepEqual(idsOf(second), []);
    assert.equal(harness.storage.getItem(PENDING_KEY), null);
    assert.deepEqual(idsOf(localItems(harness)), ['p-2']);
});

test('a failed tombstone write aborts flush before any bookmark delete', async () => {
    const harness = createHarness({ bookmarks: [remoteBookmark('p-1')] });
    seed(harness, [localBookmark('p-1')]);
    harness.bookmarks.queueDeletion('p-1', 'test-book');
    harness.cloud.flags.failTombstoneWrite = true;

    const remaining = await harness.bookmarks.flushPending('user-1', 'test-book');

    assert.equal(remaining, null);
    assert.deepEqual(callKinds(harness), ['upsert:bookmark_tombstones']);
    assert.equal(pendingItems(harness).length, 1);
    assert.deepEqual(Array.from(harness.cloud.state.bookmarks, row => row.paragraph_id), ['p-1']);
    assert.deepEqual(Array.from(harness.cloud.state.tombstones), []);
});

test('push never deletes a cloud bookmark just because it is absent locally', async () => {
    const harness = createHarness({ bookmarks: [remoteBookmark('p-cloud')] });
    seed(harness, [localBookmark('p-local')]);

    const result = await harness.sync.pushBookmarks();

    assert.equal(result, true);
    assert.equal(
        harness.cloud.state.calls.some(call => call.op === 'delete' && call.table === 'bookmarks'),
        false
    );
    const write = harness.cloud.state.calls.find(call => call.op === 'upsert' && call.table === 'bookmarks');
    assert.ok(write);
    assert.deepEqual(
        Array.from(write.rows, row => String(row.paragraph_id)),
        ['p-local']
    );
    assert.deepEqual(
        Array.from(harness.cloud.state.bookmarks, row => String(row.paragraph_id)).sort(),
        ['p-cloud', 'p-local']
    );
});

test('push drops a tombstoned local bookmark and keeps it out of the cloud', async () => {
    const harness = createHarness({ tombstones: [tombstoneRow('p-1')] });
    seed(harness, [localBookmark('p-1'), localBookmark('p-2')]);

    const result = await harness.sync.pushBookmarks();

    assert.equal(result, true);
    const write = harness.cloud.state.calls.find(call => call.op === 'upsert' && call.table === 'bookmarks');
    assert.deepEqual(
        Array.from(write.rows, row => String(row.paragraph_id)),
        ['p-2']
    );
    assert.deepEqual(idsOf(localItems(harness)), ['p-2']);
    assert.deepEqual(tombstoneParagraphs(harness), ['p-1']);
});

test('push lets a later re-add win and clears every observed tombstone row', async () => {
    const harness = createHarness({
        tombstones: [
            tombstoneRow('p-1', { id: T1, deleted_at: '2026-01-02T00:00:00.000Z' }),
            tombstoneRow('p-1', { id: T2, deleted_at: '2026-01-01T00:00:00.000Z' }),
            tombstoneRow('p-2', { id: T3, deleted_at: '2026-01-04T00:00:00.000Z' })
        ]
    });
    seed(harness, [
        localBookmark('p-1', { readdedAt: Date.parse('2026-01-03T00:00:00.000Z') }),
        localBookmark('p-2', { readdedAt: Date.parse('2026-01-01T00:00:00.000Z') })
    ]);

    const result = await harness.sync.pushBookmarks();

    assert.equal(result, true);
    const kinds = callKinds(harness);
    assert.ok(kinds.indexOf('upsert:bookmarks') < kinds.indexOf('delete:bookmark_tombstones'));

    const write = harness.cloud.state.calls.find(call => call.op === 'upsert' && call.table === 'bookmarks');
    assert.deepEqual(
        Array.from(write.rows, row => String(row.paragraph_id)),
        ['p-1']
    );

    const cleanup = harness.cloud.state.calls.find(call => call.op === 'delete' && call.table === 'bookmark_tombstones');
    assert.ok(cleanup);
    assert.deepEqual(Array.from(cleanup.inFilter.values).sort(), [T1, T2].sort());
    assert.deepEqual(tombstoneParagraphs(harness), ['p-2']);

    const kept = localItems(harness);
    assert.deepEqual(idsOf(kept), ['p-1']);
    assert.equal(kept[0].readdedAt, undefined);
});

test('push and pull fail closed when the tombstone read fails', async () => {
    const pushHarness = createHarness({ tombstones: [tombstoneRow('p-1')] });
    seed(pushHarness, [localBookmark('p-1')]);
    pushHarness.cloud.flags.failTombstoneRead = true;

    const pushResult = await pushHarness.sync.pushBookmarks();

    assert.equal(pushResult, false);
    assert.equal(pushHarness.cloud.state.calls.some(call => call.op === 'upsert'), false);
    assert.deepEqual(idsOf(localItems(pushHarness)), ['p-1']);

    const pullHarness = createHarness({ bookmarks: [remoteBookmark('p-1')] });
    seed(pullHarness, [localBookmark('p-1')]);
    pullHarness.cloud.flags.failTombstoneRead = true;

    const pullResult = await pullHarness.sync.pullBookmarks();

    assert.equal(pullResult, false);
    assert.deepEqual(idsOf(localItems(pullHarness)), ['p-1']);
    assert.equal(pullHarness.cloud.state.calls.some(call => call.op === 'upsert'), false);
});

test('pull unions cloud and local bookmarks, then pushes the union back', async () => {
    const harness = createHarness({ bookmarks: [remoteBookmark('p-cloud')] });
    seed(harness, [localBookmark('p-local')]);

    const result = await harness.sync.pullBookmarks();

    assert.equal(result, true);
    assert.deepEqual(idsOf(localItems(harness)).sort(), ['p-cloud', 'p-local']);

    const write = harness.cloud.state.calls.find(call => call.op === 'upsert' && call.table === 'bookmarks');
    assert.ok(write, 'pull should push the merged list');
    assert.deepEqual(
        Array.from(write.rows, row => String(row.paragraph_id)).sort(),
        ['p-cloud', 'p-local']
    );
    assert.equal(
        harness.cloud.state.calls.some(call => call.op === 'delete' && call.table === 'bookmarks'),
        false
    );
});

test('pull with an empty cloud keeps local bookmarks and uploads them', async () => {
    const harness = createHarness({ bookmarks: [] });
    seed(harness, [localBookmark('p-local')]);

    const result = await harness.sync.pullBookmarks();

    assert.equal(result, true);
    assert.deepEqual(idsOf(localItems(harness)), ['p-local']);
    const write = harness.cloud.state.calls.find(call => call.op === 'upsert' && call.table === 'bookmarks');
    assert.ok(write);
    assert.deepEqual(
        Array.from(write.rows, row => String(row.paragraph_id)),
        ['p-local']
    );
});

test('pull removes a tombstoned bookmark and cleans the resurrected remote row', async () => {
    const harness = createHarness({
        bookmarks: [remoteBookmark('p-1')],
        tombstones: [tombstoneRow('p-1', { deleted_at: '2026-01-05T00:00:00.000Z' })]
    });
    seed(harness, [localBookmark('p-1'), localBookmark('p-2')]);

    const result = await harness.sync.pullBookmarks();

    assert.equal(result, true);
    assert.deepEqual(idsOf(localItems(harness)), ['p-2']);

    const cleanup = harness.cloud.state.calls.find(call =>
        call.op === 'delete' && call.table === 'bookmarks');
    assert.ok(cleanup);
    assert.deepEqual(Array.from(cleanup.inFilter.values, String), ['p-1']);
    assert.deepEqual(
        Array.from(harness.cloud.state.bookmarks, row => String(row.paragraph_id)),
        ['p-2']
    );
    assert.deepEqual(tombstoneParagraphs(harness), ['p-1']);
});

test('pull keeps a re-added bookmark and leaves its remote row alone', async () => {
    const harness = createHarness({
        bookmarks: [remoteBookmark('p-1')],
        tombstones: [tombstoneRow('p-1', { deleted_at: '2026-01-02T00:00:00.000Z' })]
    });
    seed(harness, [localBookmark('p-1', { readdedAt: Date.parse('2026-01-03T00:00:00.000Z') })]);

    const result = await harness.sync.pullBookmarks();

    assert.equal(result, true);
    assert.equal(
        harness.cloud.state.calls.some(call => call.op === 'delete' && call.table === 'bookmarks'),
        false
    );
    assert.deepEqual(idsOf(localItems(harness)), ['p-1']);
    assert.equal(localItems(harness)[0].readdedAt, undefined);
    assert.deepEqual(harness.cloud.state.tombstones, []);
    assert.deepEqual(
        Array.from(harness.cloud.state.bookmarks, row => String(row.paragraph_id)),
        ['p-1']
    );
});

test('pull does not write or push when the merged list cannot be stored', async () => {
    const harness = createHarness({ bookmarks: [remoteBookmark('p-cloud')] });
    seed(harness, [localBookmark('p-local')]);
    harness.storage.failKey(LOCAL_KEY);

    const result = await harness.sync.pullBookmarks();

    assert.equal(result, false);
    assert.equal(harness.cloud.state.calls.some(call => call.op === 'upsert'), false);
    assert.deepEqual(idsOf(localItems(harness)), ['p-local']);
});

test('latestBookmarkTombstones picks the newest row and readdedAt must be strictly later', () => {
    const harness = createHarness();
    const entries = [
        tombstoneRow('p-1', { id: T1, deleted_at: '2026-01-02T00:00:00.000Z' }),
        tombstoneRow('p-1', { id: T2, deleted_at: '2026-01-04T00:00:00.000Z' }),
        tombstoneRow('p-1', { id: T3, deleted_at: '2026-01-03T00:00:00.000Z' })
    ];

    const latest = harness.merge.latestBookmarkTombstones(entries);

    assert.equal(latest.get('p-1').row.id, T2);
    assert.equal(harness.merge.bookmarkSurvivesTombstone(
        localBookmark('p-1', { readdedAt: Date.parse('2026-01-04T00:00:00.000Z') }),
        latest.get('p-1')
    ), false);
    assert.equal(harness.merge.bookmarkSurvivesTombstone(
        localBookmark('p-1', { readdedAt: Date.parse('2026-01-05T00:00:00.000Z') }),
        latest.get('p-1')
    ), true);
});

test('filterBookmarksForPush cleans every observed row for a re-added paragraph', () => {
    const harness = createHarness();
    const plan = harness.merge.filterBookmarksForPush(
        [
            localBookmark('p-1', { readdedAt: Date.parse('2026-01-04T00:00:00.000Z') }),
            localBookmark('p-2')
        ],
        [],
        [
            tombstoneRow('p-1', { id: T1, deleted_at: '2026-01-02T00:00:00.000Z' }),
            tombstoneRow('p-1', { id: T2, deleted_at: '2026-01-03T00:00:00.000Z' }),
            tombstoneRow('p-2', { id: T3, deleted_at: '2026-01-02T00:00:00.000Z' })
        ]
    );

    assert.deepEqual(idsOf(plan.bookmarks), ['p-1']);
    assert.deepEqual(Array.from(plan.tombstoneIds).sort(), [T1, T2].sort());
});

test('newTombstoneId returns a UUID and each call is distinct', () => {
    const harness = createHarness();
    const first = harness.bookmarks.newTombstoneId();
    const second = harness.bookmarks.newTombstoneId();

    assert.match(first, /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i);
    assert.match(second, /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i);
    assert.notEqual(first, second);
});
