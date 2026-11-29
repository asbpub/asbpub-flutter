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
const DELETION_SOURCE = fs.readFileSync(
    path.join(__dirname, '..', 'js', 'src', '19b-annotation-deletion.js'),
    'utf8'
);
const SYNC_SOURCE = fs.readFileSync(
    path.join(__dirname, '..', 'js', 'src', '19-cloud-sync-engine.js'),
    'utf8'
);
const READER_SOURCE = fs.readFileSync(
    path.join(__dirname, '..', 'js', 'src', '14-e-reader-engine.js'),
    'utf8'
);
const FORGET_SOURCE = (() => {
    const match = READER_SOURCE.match(/const forgetHighlight = \(hlId\) => \{[\s\S]*?\n    \};/);
    if (!match) throw new Error('forgetHighlight should exist in the reader');
    return match[0];
})();

const READER_KEY = 'asb_highlights_/test-book';
const OWNER_KEY = 'asb_annotation_owner_/test-book';
const PENDING_KEY = 'asb_annotation_deletes_user-1_test-book';
const RECOVERY_KEY = 'asb_annotation_recovery_user-1_/test-book';

const A = '11111111-1111-4111-8111-111111111111';
const B = '22222222-2222-4222-8222-222222222222';
const C = '33333333-3333-4333-8333-333333333333';
const LEGACY = 'legacy-local-id';

const annotation = (id, overrides = {}) => ({
    id,
    paragraphId: `p-${id}`,
    startOffset: 1,
    endOffset: 5,
    text: `text-${id}`,
    color: 'ochre',
    isNote: false,
    noteData: null,
    ...overrides
});

const remoteHighlight = (id, overrides = {}) => ({
    id,
    user_id: 'user-1',
    content_slug: 'test-book',
    chunk_key: 'full',
    paragraph_id: `p-${id}`,
    paragraph_version: null,
    start_offset: 1,
    end_offset: 5,
    color: 'ochre',
    selected_text: `text-${id}`,
    created_at: '2026-01-01T00:00:00.000Z',
    updated_at: '2026-01-01T00:00:00.000Z',
    ...overrides
});

const remoteNote = (id, highlightId, text = 'note text') => ({
    id,
    user_id: 'user-1',
    content_slug: 'test-book',
    chunk_key: 'full',
    paragraph_id: `p-${highlightId}`,
    highlight_id: highlightId,
    note_text: text,
    is_private: true,
    created_at: '2026-01-01T00:00:00.000Z',
    updated_at: '2026-01-01T00:00:00.000Z'
});

const tombstone = (highlightId, overrides = {}) => ({
    user_id: 'user-1',
    content_slug: 'test-book',
    highlight_id: highlightId,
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
    highlights = [],
    notes = [],
    tombstones = [],
    failTombstoneWrite = false,
    failTombstoneRead = false,
    failHighlightWrite = false,
    failHighlightDeleteIds = []
} = {}) => {
    const state = {
        highlights: highlights.map(row => ({ ...row })),
        notes: notes.map(row => ({ ...row })),
        tombstones: tombstones.map(row => ({ ...row })),
        calls: []
    };
    const failedDeletes = new Set(failHighlightDeleteIds.map(String));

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
        if (table === 'highlights') return state.highlights;
        if (table === 'notes') return state.notes;
        if (table === 'annotation_tombstones') return state.tombstones;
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
                    rows: payload,
                    options,
                    filters: filters.slice(),
                    inFilter
                });

                let result = { data: null, error: null };

                if (op === 'select') {
                    if (table === 'annotation_tombstones' && failTombstoneRead) {
                        result = { data: null, error: { message: 'tombstone read failed' } };
                    } else {
                        result = {
                            data: tableRows(table)
                                .filter(row => matches(row, filters, inFilter))
                                .map(row => ({ ...row })),
                            error: null
                        };
                    }
                } else if (op === 'upsert') {
                    if (table === 'annotation_tombstones') {
                        if (failTombstoneWrite) {
                            result = { error: { message: 'tombstone write failed' } };
                        } else {
                            for (const row of payload || []) {
                                const exists = state.tombstones.some(item =>
                                    item.user_id === row.user_id
                                    && String(item.highlight_id) === String(row.highlight_id)
                                );
                                if (!exists) state.tombstones.push({ ...row });
                            }
                        }
                    } else if (table === 'highlights') {
                        if (failHighlightWrite) {
                            result = { error: { message: 'highlight write failed' } };
                        } else {
                            for (const row of payload || []) {
                                const index = state.highlights.findIndex(item => item.id === row.id);
                                if (index === -1) state.highlights.push({ ...row });
                                else state.highlights[index] = { ...state.highlights[index], ...row };
                            }
                        }
                    } else if (table === 'notes') {
                        for (const row of payload || []) {
                            const index = state.notes.findIndex(item => item.id === row.id);
                            if (index === -1) state.notes.push({ ...row });
                            else state.notes[index] = { ...state.notes[index], ...row };
                        }
                    }
                } else if (op === 'delete') {
                    const targets = tableRows(table).filter(row => matches(row, filters, inFilter));
                    if (table === 'highlights'
                        && targets.some(row => failedDeletes.has(String(row.id)))) {
                        result = { error: { message: 'highlight delete failed' } };
                    } else if (table === 'highlights') {
                        const targetIds = new Set(targets.map(row => String(row.id)));
                        state.highlights = state.highlights
                            .filter(row => !targetIds.has(String(row.id)));
                        state.notes = state.notes
                            .filter(note => !targetIds.has(String(note.highlight_id)));
                    } else if (table === 'annotation_tombstones') {
                        state.tombstones = state.tombstones.filter(row => !targets.includes(row));
                    }
                }

                return Promise.resolve(result).then(resolve, reject);
            }
        };

        return chain;
    };

    return {
        state,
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
    const timers = [];
    const window = {
        location: { pathname: '/test-book' },
        asbSupabase: cloud
    };
    const context = vm.createContext({
        window,
        localStorage: storage,
        console: silentConsole,
        navigator: { onLine: true },
        document: { querySelectorAll: () => [] },
        setTimeout: (callback) => {
            timers.push(callback);
            return timers.length;
        },
        clearTimeout: () => {}
    });

    vm.runInContext(MERGE_SOURCE, context, { filename: '19a-annotation-merge.js' });
    vm.runInContext(DELETION_SOURCE, context, { filename: '19b-annotation-deletion.js' });
    vm.runInContext(SYNC_SOURCE, context, { filename: '19-cloud-sync-engine.js' });

    return {
        window,
        storage,
        cloud,
        timers,
        context,
        deletion: window.asbAnnotationDeletion,
        merge: window.asbAnnotationMerge,
        sync: window.asbCloudSync,
        async runTimers() {
            const jobs = timers.splice(0);
            for (const job of jobs) await job();
        }
    };
};

const seed = (harness, annotations, owner = 'user-1') => {
    if (owner) harness.storage.setItem(OWNER_KEY, owner);
    harness.storage.setItem(READER_KEY, JSON.stringify(annotations));
};

const pendingEntries = (harness) => {
    const raw = harness.storage.getItem(PENDING_KEY);
    return raw === null ? null : JSON.parse(raw);
};

const localAnnotations = (harness) => JSON.parse(harness.storage.getItem(READER_KEY) || '[]');
const idsOf = (items) => Array.from(items || [], item => String(item && item.id));
const tombstoneIds = (harness) =>
    Array.from(harness.cloud.state.tombstones, row => String(row.highlight_id));
const callKinds = (harness) =>
    Array.from(harness.cloud.state.calls, call => `${call.op}:${call.table}`);

test('writeTombstones stores only UUID ids and treats duplicates as a no-op', async () => {
    const harness = createHarness();

    const first = await harness.deletion.writeTombstones(
        'user-1',
        'test-book',
        [A, LEGACY, A]
    );
    const second = await harness.deletion.writeTombstones(
        'user-1',
        'test-book',
        [A]
    );

    assert.equal(first, true);
    assert.equal(second, true);
    assert.equal(harness.cloud.state.calls.length, 2);
    assert.equal(harness.cloud.state.calls[0].op, 'upsert');
    assert.equal(harness.cloud.state.calls[0].table, 'annotation_tombstones');
    assert.equal(harness.cloud.state.calls[0].options.ignoreDuplicates, true);
    assert.equal(harness.cloud.state.calls[0].options.onConflict, 'user_id,highlight_id');
    assert.deepEqual(
        Array.from(harness.cloud.state.calls[0].rows, row => String(row.highlight_id)),
        [A]
    );
    assert.deepEqual(
        Array.from(Object.keys(harness.cloud.state.calls[0].rows[0])).sort(),
        ['content_slug', 'highlight_id', 'user_id']
    );
    assert.deepEqual(tombstoneIds(harness), [A]);
});

test('deleteAnnotation writes the tombstone before deleting the highlight', async () => {
    const harness = createHarness();
    seed(harness, [annotation(A)]);

    const result = await harness.deletion.deleteAnnotation({
        id: A,
        contentSlug: 'test-book',
        readerKeys: [READER_KEY]
    });

    assert.equal(result.ok, true);
    assert.deepEqual(callKinds(harness), [
        'upsert:annotation_tombstones',
        'delete:highlights'
    ]);
    assert.deepEqual(tombstoneIds(harness), [A]);
    assert.deepEqual(Array.from(harness.cloud.state.highlights), []);
    assert.deepEqual(pendingEntries(harness).map(entry => entry.id), [A]);
});

test('a failed tombstone write aborts before the highlights delete', async () => {
    const harness = createHarness({ failTombstoneWrite: true });
    seed(harness, [annotation(A)]);

    const result = await harness.deletion.deleteAnnotation({
        id: A,
        contentSlug: 'test-book',
        readerKeys: [READER_KEY]
    });

    assert.equal(result.ok, false);
    assert.equal(result.error, 'tombstone');
    assert.deepEqual(callKinds(harness), ['upsert:annotation_tombstones']);
    assert.deepEqual(tombstoneIds(harness), []);
    assert.deepEqual(pendingEntries(harness).map(entry => entry.id), [A]);
    assert.deepEqual(idsOf(localAnnotations(harness)), [A]);
});

test('deleting the same annotation twice is idempotent', async () => {
    const harness = createHarness();
    seed(harness, [annotation(A)]);

    for (let index = 0; index < 2; index += 1) {
        const result = await harness.deletion.deleteAnnotation({
            id: A,
            contentSlug: 'test-book',
            readerKeys: [READER_KEY]
        });
        assert.equal(result.ok, true);
    }

    assert.deepEqual(tombstoneIds(harness), [A]);
    assert.equal(
        harness.cloud.state.calls.filter(call =>
            call.op === 'delete' && call.table === 'highlights').length,
        2
    );
    assert.deepEqual(pendingEntries(harness).map(entry => entry.id), [A]);
});

test('pull removes a tombstoned id before the snapshot and cleans a resurrected row', async () => {
    const harness = createHarness({
        highlights: [remoteHighlight(A), remoteHighlight(C)],
        tombstones: [tombstone(A)]
    });
    seed(harness, [annotation(A), annotation(B)]);
    let pushCalls = 0;
    harness.window.asbCloudSync.pushHighlights = () => { pushCalls += 1; };

    const result = await harness.sync.pullHighlights();

    assert.equal(result, true);
    assert.deepEqual(idsOf(localAnnotations(harness)).sort(), [B, C].sort());
    assert.deepEqual(
        Array.from(harness.cloud.state.highlights, row => String(row.id)),
        [C]
    );
    assert.deepEqual(tombstoneIds(harness), [A]);
    assert.equal(pushCalls, 1);

    const snapshot = JSON.parse(harness.storage.getItem(RECOVERY_KEY));
    assert.ok(snapshot, 'the pre-merge snapshot should exist');
    assert.deepEqual(
        Array.from(snapshot.annotations, item => String(item.id)).sort(),
        [B]
    );

    const cleanup = harness.cloud.state.calls.find(call =>
        call.op === 'delete' && call.table === 'highlights');
    assert.ok(cleanup, 'the resurrected remote row should be deleted');
    assert.deepEqual(Array.from(cleanup.inFilter.values, String), [A]);
});

test('push never uploads a tombstoned highlight or its note', async () => {
    const harness = createHarness({ tombstones: [tombstone(A)] });
    seed(harness, [
        annotation(A, { isNote: true, noteData: 'must not return' }),
        annotation(B)
    ]);

    harness.sync.pushHighlights(localAnnotations(harness));
    await harness.runTimers();

    const highlightWrite = harness.cloud.state.calls.find(call =>
        call.op === 'upsert' && call.table === 'highlights');
    assert.ok(highlightWrite, 'the live highlight should be uploaded');
    assert.deepEqual(
        Array.from(highlightWrite.rows, row => String(row.id)),
        [B]
    );
    assert.equal(
        harness.cloud.state.calls.some(call =>
            call.op === 'upsert' && call.table === 'notes'),
        false
    );
    assert.deepEqual(tombstoneIds(harness), [A]);
});

test('push and pull fail closed when the tombstone read fails', async () => {
    const pushHarness = createHarness({ failTombstoneRead: true });
    seed(pushHarness, [annotation(A)]);
    pushHarness.sync.pushHighlights(localAnnotations(pushHarness));
    await pushHarness.runTimers();

    assert.equal(
        pushHarness.cloud.state.calls.some(call =>
            call.op === 'upsert' && call.table === 'highlights'),
        false
    );
    assert.deepEqual(idsOf(localAnnotations(pushHarness)), [A]);

    const pullHarness = createHarness({
        failTombstoneRead: true,
        highlights: [remoteHighlight(A)]
    });
    seed(pullHarness, [annotation(A)]);
    let pushCalls = 0;
    pullHarness.window.asbCloudSync.pushHighlights = () => { pushCalls += 1; };

    const result = await pullHarness.sync.pullHighlights();

    assert.equal(result, false);
    assert.equal(pushCalls, 0);
    assert.deepEqual(idsOf(localAnnotations(pullHarness)), [A]);
    assert.equal(pullHarness.storage.getItem(RECOVERY_KEY), null);
});

test('flushPending writes tombstones first and acknowledges only after local cleanup', async () => {
    const harness = createHarness();
    seed(harness, [annotation(A), annotation(B)]);
    harness.deletion.queueDeletion({ readerKey: READER_KEY, id: A });
    harness.deletion.queueDeletion({ readerKey: READER_KEY, id: B });

    const remaining = await harness.deletion.flushPending('user-1', 'test-book', READER_KEY);

    assert.deepEqual(idsOf(remaining), []);
    assert.equal(harness.storage.getItem(PENDING_KEY), null);
    assert.deepEqual(idsOf(localAnnotations(harness)), []);
    assert.deepEqual(tombstoneIds(harness).sort(), [A, B].sort());
    assert.deepEqual(callKinds(harness), [
        'upsert:annotation_tombstones',
        'delete:highlights',
        'delete:highlights'
    ]);

    const callsAfterFirstFlush = harness.cloud.state.calls.length;
    const afterRetry = await harness.deletion.flushPending('user-1', 'test-book', READER_KEY);

    assert.deepEqual(idsOf(afterRetry), []);
    assert.equal(harness.cloud.state.calls.length, callsAfterFirstFlush);
    assert.deepEqual(tombstoneIds(harness).sort(), [A, B].sort());
});

test('flushPending keeps both the queue and the rows when the tombstone write fails', async () => {
    const harness = createHarness({ failTombstoneWrite: true });
    seed(harness, [annotation(A)]);
    harness.deletion.queueDeletion({ readerKey: READER_KEY, id: A });

    const remaining = await harness.deletion.flushPending('user-1', 'test-book', READER_KEY);

    assert.deepEqual(idsOf(remaining), [A]);
    assert.deepEqual(pendingEntries(harness).map(entry => entry.id), [A]);
    assert.deepEqual(idsOf(localAnnotations(harness)), [A]);
    assert.deepEqual(callKinds(harness), ['upsert:annotation_tombstones']);
    assert.deepEqual(tombstoneIds(harness), []);
});

test('a legacy non-UUID pending deletion clears locally without any cloud call', async () => {
    const harness = createHarness();
    seed(harness, [annotation(LEGACY), annotation(B)]);
    harness.storage.setItem(PENDING_KEY, JSON.stringify([{
        id: LEGACY,
        contentSlug: 'test-book',
        owner: 'user-1',
        at: 1
    }]));

    const remaining = await harness.deletion.flushPending('user-1', 'test-book', READER_KEY);

    assert.deepEqual(idsOf(remaining), []);
    assert.equal(harness.storage.getItem(PENDING_KEY), null);
    assert.deepEqual(idsOf(localAnnotations(harness)), [B]);
    assert.equal(harness.cloud.state.calls.length, 0);
});

test('queueDeletion treats a non-UUID id as local-only and never queues it', () => {
    const harness = createHarness();
    seed(harness, [annotation(LEGACY)]);
    harness.storage.failKey(PENDING_KEY);

    const result = harness.deletion.queueDeletion({ readerKey: READER_KEY, id: LEGACY });

    assert.equal(result.ok, true);
    assert.equal(result.localOnly, true);
    assert.equal(harness.storage.getItem(PENDING_KEY), null);
    assert.equal(harness.cloud.state.calls.length, 0);
});

test('deleteAnnotation for a non-UUID id succeeds without a session or any cloud call', async () => {
    const harness = createHarness({ userId: null });
    seed(harness, [annotation(LEGACY)]);

    const result = await harness.deletion.deleteAnnotation({
        id: LEGACY,
        contentSlug: 'test-book',
        readerKeys: [READER_KEY]
    });

    assert.equal(result.ok, true);
    assert.equal(result.localOnly, true);
    assert.equal(result.contentSlug, 'test-book');
    assert.deepEqual(Array.from(result.readerKeys), [READER_KEY]);
    assert.equal(harness.storage.getItem(PENDING_KEY), null);
    assert.equal(harness.storage.getItem(RECOVERY_KEY), null);
    assert.equal(harness.cloud.state.calls.length, 0);
});

test('the reader deletes a non-UUID mark locally even when the snapshot cannot be written', () => {
    const harness = createHarness();
    seed(harness, [annotation(LEGACY), annotation(A)]);
    harness.storage.failKey(RECOVERY_KEY);
    let pushCalls = 0;
    harness.window.asbCloudSync.pushHighlights = () => { pushCalls += 1; };

    vm.runInContext(`
        (() => {
            const highlightsKey = ${JSON.stringify(READER_KEY)};
            const safeGetStorage = (key) => localStorage.getItem(key);
            const showReadingToast = () => {};
            const highlightRemovedLocalStaleText = 'local list not updated';
            ${FORGET_SOURCE}
            window.forgetResult = forgetHighlight(${JSON.stringify(LEGACY)});
        })();
    `, harness.context, { filename: 'reader-forget-highlight.js' });

    const result = harness.window.forgetResult;

    assert.equal(result.ok, true);
    assert.equal(result.localWritten, true);
    assert.deepEqual(idsOf(localAnnotations(harness)), [A]);
    assert.equal(harness.storage.getItem(PENDING_KEY), null);
    assert.equal(harness.storage.getItem(RECOVERY_KEY), null);
    assert.equal(harness.cloud.state.calls.length, 0);
    assert.equal(pushCalls, 1);
});

test('mergeWithTombstones filters both sides and keeps F7 for live ids', () => {
    const harness = createHarness();
    const merged = harness.merge.mergeWithTombstones(
        [annotation(A), annotation(B), annotation(C)],
        [
            annotation(A, { isNote: true, noteData: 'deleted note' }),
            annotation(C, { isNote: true, noteData: 'adopted note' })
        ],
        [],
        [A]
    );

    assert.deepEqual(idsOf(merged).sort(), [B, C].sort());
    const adopted = merged.find(item => String(item.id) === C);
    assert.equal(adopted.isNote, true);
    assert.equal(adopted.noteData, 'adopted note');
});

test('a tombstone for another owner does not block the signed-in owner', async () => {
    const harness = createHarness({
        tombstones: [tombstone(A, { user_id: 'other-user' })]
    });
    seed(harness, [annotation(A)]);

    harness.sync.pushHighlights(localAnnotations(harness));
    await harness.runTimers();

    const highlightWrite = harness.cloud.state.calls.find(call =>
        call.op === 'upsert' && call.table === 'highlights');
    assert.ok(highlightWrite);
    assert.deepEqual(
        Array.from(highlightWrite.rows, row => String(row.id)),
        [A]
    );
});
