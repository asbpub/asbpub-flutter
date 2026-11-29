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
const NOTEBOOK_SOURCE = fs.readFileSync(
    path.join(__dirname, '..', 'templates', 'library_template.html'),
    'utf8'
);
const READER_SOURCE = fs.readFileSync(
    path.join(__dirname, '..', 'js', 'src', '14-e-reader-engine.js'),
    'utf8'
);
const BUILD_SOURCE = fs.readFileSync(
    path.join(__dirname, '..', 'build.py'),
    'utf8'
);
const HIGHLIGHT_LOCAL_STALE_TEXT = 'برجسته‌سازی حذف شد، اما فضای ذخیره‌ی اسب در این دستگاه پُر است و ممکن است هنوز این‌جا دیده شود.';
const NOTE_LOCAL_STALE_TEXT = 'یادداشت حذف شد، اما فضای ذخیره‌ی اسب در این دستگاه پُر است و ممکن است هنوز این‌جا دیده شود.';

const READER_KEY = 'asb_highlights_test-book';
const OWNER_KEY = 'asb_annotation_owner_test-book';
const PENDING_KEY = 'asb_annotation_deletes_user-1_test-book';
const RECOVERY_KEY = 'asb_annotation_recovery_user-1_test-book';
const ANONYMOUS_RECOVERY_KEY = 'asb_annotation_recovery_anonymous_test-book';

/* Cloud-facing tests need UUID ids now: non-UUID ids are local-only and must
   never reach the tombstone or highlights tables. */
const A = '11111111-1111-4111-8111-111111111111';
const B = '22222222-2222-4222-8222-222222222222';
const C = '33333333-3333-4333-8333-333333333333';

const highlight = (id, overrides = {}) => ({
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

const createStorage = () => {
    const data = new Map();
    const failKeys = new Set();
    let failAll = false;

    return {
        get length() { return data.size; },
        key(index) { return Array.from(data.keys())[index] ?? null; },
        getItem(key) { return data.has(String(key)) ? data.get(String(key)) : null; },
        setItem(key, value) {
            if (failAll || failKeys.has(String(key))) {
                const error = new Error('QuotaExceededError');
                error.name = 'QuotaExceededError';
                throw error;
            }
            data.set(String(key), String(value));
        },
        removeItem(key) { data.delete(String(key)); },
        clear() { data.clear(); },
        failAll(value = true) { failAll = value; },
        failKey(key) { failKeys.add(String(key)); },
        allowKey(key) { failKeys.delete(String(key)); }
    };
};

const createSupabase = ({ userId, calls, failIds, failTombstoneWrites }) => ({
    auth: {
        getSession: async () => ({
            data: { session: userId ? { user: { id: userId } } : null }
        })
    },
    from(table) {
        return {
            upsert(rows, options) {
                return {
                    then(resolve, reject) {
                        calls.push({ table, op: 'upsert', rows, options });
                        const error = table === 'annotation_tombstones' && failTombstoneWrites
                            ? { message: 'tombstone failed' }
                            : null;
                        return Promise.resolve({ error }).then(resolve, reject);
                    }
                };
            },
            delete() {
                const filters = {};
                const chain = {
                    eq(column, value) {
                        filters[column] = value;
                        return chain;
                    },
                    then(resolve, reject) {
                        calls.push({ table, op: 'delete', filters: { ...filters } });
                        const error = failIds.has(String(filters.id))
                            ? { message: 'delete failed' }
                            : null;
                        return Promise.resolve({ error }).then(resolve, reject);
                    }
                };
                return chain;
            }
        };
    }
});

const createHarness = ({ userId = 'user-1', failIds = [], failTombstoneWrites = false } = {}) => {
    const storage = createStorage();
    const calls = [];
    const failed = new Set(failIds.map(String));
    const window = {
        location: { pathname: '/test-book' },
        asbSupabase: createSupabase({ userId, calls, failIds: failed, failTombstoneWrites })
    };
    const context = vm.createContext({ window, localStorage: storage, console });

    vm.runInContext(MERGE_SOURCE, context, { filename: '19a-annotation-merge.js' });
    vm.runInContext(DELETION_SOURCE, context, { filename: '19b-annotation-deletion.js' });

    return {
        window,
        storage,
        calls,
        failed,
        deletion: window.asbAnnotationDeletion,
        merge: window.asbAnnotationMerge
    };
};

const seed = (harness, annotations, owner = 'user-1') => {
    if (owner) harness.storage.setItem(OWNER_KEY, owner);
    harness.storage.setItem(READER_KEY, JSON.stringify(annotations));
};

const pendingEntries = (harness, key = PENDING_KEY) => {
    const raw = harness.storage.getItem(key);
    return raw === null ? null : JSON.parse(raw);
};

/* Values created inside the vm have that realm's prototypes, so copy their
   ids into a plain host array before strict comparison. */
const idsOf = (items) => Array.from(items, item => item.id);

test('prepareWork signs out with the anonymous owner and keeps local marks', () => {
    const harness = createHarness({ userId: null });
    harness.storage.setItem(READER_KEY, JSON.stringify([highlight('a')]));

    const result = harness.deletion.prepareWork(READER_KEY, 'test-book', null);

    assert.equal(result.action, 'signed_out');
    assert.equal(result.owner, 'anonymous');
    assert.deepEqual(idsOf(result.local), ['a']);
    assert.equal(harness.storage.getItem(OWNER_KEY), 'anonymous');
});

test('prepareWork adopts a legacy shelf and snapshots it first', () => {
    const harness = createHarness();
    harness.storage.setItem(READER_KEY, JSON.stringify([highlight('a')]));

    const result = harness.deletion.prepareWork(READER_KEY, 'test-book', 'user-1');

    assert.equal(result.action, 'adopt_legacy');
    assert.equal(result.owner, 'user-1');
    assert.deepEqual(idsOf(result.local), ['a']);
    assert.equal(harness.storage.getItem(OWNER_KEY), 'user-1');
    assert.notEqual(harness.storage.getItem(ANONYMOUS_RECOVERY_KEY), null);
});

test('prepareWork adopts anonymous work and moves its pending deletions', () => {
    const harness = createHarness();
    seed(harness, [highlight('a')], 'anonymous');
    harness.storage.setItem(PENDING_KEY.replace('user-1', 'anonymous'), JSON.stringify([{
        id: 'gone',
        contentSlug: 'test-book',
        owner: 'anonymous',
        at: 1
    }]));

    const result = harness.deletion.prepareWork(READER_KEY, 'test-book', 'user-1');

    assert.equal(result.action, 'adopt_anonymous');
    assert.equal(result.owner, 'user-1');
    assert.equal(harness.storage.getItem(PENDING_KEY.replace('user-1', 'anonymous')), null);
    assert.deepEqual(pendingEntries(harness).map(entry => entry.id), ['gone']);
    assert.equal(pendingEntries(harness)[0].owner, 'user-1');
});

test('prepareWork refuses adoption when the tombstones cannot be moved', () => {
    const harness = createHarness();
    seed(harness, [highlight('a')], 'anonymous');
    const anonymousPendingKey = PENDING_KEY.replace('user-1', 'anonymous');
    harness.storage.setItem(anonymousPendingKey, JSON.stringify([{
        id: 'gone',
        contentSlug: 'test-book',
        owner: 'anonymous',
        at: 1
    }]));
    harness.storage.failKey(PENDING_KEY);

    const result = harness.deletion.prepareWork(READER_KEY, 'test-book', 'user-1');

    assert.equal(result.action, 'pending_transfer_failed');
    assert.equal(result.owner, 'anonymous');
    assert.equal(harness.storage.getItem(OWNER_KEY), 'anonymous');
    assert.notEqual(harness.storage.getItem(anonymousPendingKey), null);
    assert.equal(harness.storage.getItem(PENDING_KEY), null);

    harness.storage.allowKey(PENDING_KEY);
    const retry = harness.deletion.prepareWork(READER_KEY, 'test-book', 'user-1');

    assert.equal(retry.action, 'adopt_anonymous');
    assert.equal(harness.storage.getItem(anonymousPendingKey), null);
    assert.deepEqual(pendingEntries(harness).map(entry => entry.id), ['gone']);
});

test('prepareWork leaves the same owner shelf untouched', () => {
    const harness = createHarness();
    seed(harness, [highlight('a')]);

    const result = harness.deletion.prepareWork(READER_KEY, 'test-book', 'user-1');

    assert.equal(result.action, 'same_owner');
    assert.equal(result.owner, 'user-1');
    assert.deepEqual(idsOf(result.local), ['a']);
    assert.equal(harness.storage.getItem('asb_annotation_account_user-1_test-book'), null);
});

test('prepareWork archives the old account and restores the new shelf', () => {
    const harness = createHarness();
    seed(harness, [highlight('old')], 'user-2');
    harness.storage.setItem(
        'asb_annotation_account_user-1_test-book',
        JSON.stringify([highlight('new')])
    );

    const result = harness.deletion.prepareWork(READER_KEY, 'test-book', 'user-1');

    assert.equal(result.action, 'switch_account');
    assert.equal(result.owner, 'user-1');
    assert.deepEqual(idsOf(result.local), ['new']);
    assert.equal(harness.storage.getItem(OWNER_KEY), 'user-1');
    assert.deepEqual(
        JSON.parse(harness.storage.getItem('asb_annotation_account_user-2_test-book'))
            .map(item => item.id),
        ['old']
    );
});

test('queueDeletion writes one idempotent pending entry', () => {
    const harness = createHarness();
    seed(harness, [highlight(A)]);

    const first = harness.deletion.queueDeletion({ readerKey: READER_KEY, id: A });
    const second = harness.deletion.queueDeletion({ readerKey: READER_KEY, id: A });

    assert.equal(first.ok, true);
    assert.equal(first.owner, 'user-1');
    assert.equal(first.contentSlug, 'test-book');
    assert.equal(second.ok, true);
    assert.equal(second.owner, 'user-1');
    assert.equal(second.contentSlug, 'test-book');
    assert.deepEqual(pendingEntries(harness).map(entry => entry.id), [A]);
    assert.equal(pendingEntries(harness)[0].owner, 'user-1');
});

test('queueDeletion reports a quota failure instead of swallowing it', () => {
    const harness = createHarness();
    seed(harness, [highlight(A)]);
    harness.storage.failKey(PENDING_KEY);

    const result = harness.deletion.queueDeletion({ readerKey: READER_KEY, id: A });

    assert.equal(result.ok, false);
    assert.equal(result.error, 'queue-write');
    assert.equal(harness.storage.getItem(PENDING_KEY), null);
});

test('snapshot distinguishes written, skipped and failed', () => {
    const harness = createHarness();
    seed(harness, [highlight('a')]);

    assert.equal(harness.deletion.snapshot(READER_KEY, 'test'), 'written');
    assert.equal(harness.deletion.snapshot(READER_KEY, 'test'), 'skipped');

    harness.storage.removeItem(RECOVERY_KEY);
    harness.storage.failKey(RECOVERY_KEY);
    assert.equal(harness.deletion.snapshot(READER_KEY, 'test'), 'failed');

    const empty = createHarness();
    assert.equal(empty.deletion.snapshot(READER_KEY, 'test'), 'skipped');
});

test('a second deletion is allowed when the snapshot already exists', async () => {
    const harness = createHarness();
    seed(harness, [highlight(A), highlight(B)]);

    const first = await harness.deletion.deleteAnnotation({
        id: A,
        contentSlug: 'test-book',
        readerKeys: [READER_KEY]
    });
    const second = await harness.deletion.deleteAnnotation({
        id: B,
        contentSlug: 'test-book',
        readerKeys: [READER_KEY]
    });

    assert.equal(first.ok, true);
    assert.equal(second.ok, true);
    assert.equal(harness.calls.length, 4);
    assert.notEqual(harness.storage.getItem(RECOVERY_KEY), null);
});

test('deleteAnnotation aborts before the cloud when the snapshot fails', async () => {
    const harness = createHarness();
    seed(harness, [highlight(A)]);
    harness.storage.failKey(RECOVERY_KEY);

    const result = await harness.deletion.deleteAnnotation({
        id: A,
        contentSlug: 'test-book',
        readerKeys: [READER_KEY]
    });

    assert.equal(result.ok, false);
    assert.equal(result.error, 'snapshot');
    assert.equal(harness.calls.length, 0);
    assert.equal(harness.storage.getItem(PENDING_KEY), null);
    assert.deepEqual(
        JSON.parse(harness.storage.getItem(READER_KEY)).map(item => item.id),
        [A]
    );
});

test('deleteAnnotation aborts before the cloud when the queue write fails', async () => {
    const harness = createHarness();
    seed(harness, [highlight(A)]);
    harness.storage.failKey(PENDING_KEY);

    const result = await harness.deletion.deleteAnnotation({
        id: A,
        contentSlug: 'test-book',
        readerKeys: [READER_KEY]
    });

    assert.equal(result.ok, false);
    assert.equal(result.error, 'queue-write');
    assert.equal(harness.calls.length, 0);
    assert.equal(harness.storage.getItem(PENDING_KEY), null);
    assert.notEqual(harness.storage.getItem(RECOVERY_KEY), null);
    assert.deepEqual(
        JSON.parse(harness.storage.getItem(READER_KEY)).map(item => item.id),
        [A]
    );
});

test('deleteAnnotation leaves the local copy when the cloud delete fails', async () => {
    const harness = createHarness({ failIds: [A] });
    seed(harness, [highlight(A)]);

    const result = await harness.deletion.deleteAnnotation({
        id: A,
        contentSlug: 'test-book',
        readerKeys: [READER_KEY]
    });

    assert.equal(result.ok, false);
    assert.equal(harness.calls.length, 2);
    assert.deepEqual(pendingEntries(harness).map(entry => entry.id), [A]);
    assert.deepEqual(
        JSON.parse(harness.storage.getItem(READER_KEY)).map(item => item.id),
        [A]
    );
});

test('deleteAnnotation does nothing without a session', async () => {
    const harness = createHarness({ userId: null });
    seed(harness, [highlight(A)]);

    const result = await harness.deletion.deleteAnnotation({
        id: A,
        contentSlug: 'test-book',
        readerKeys: [READER_KEY]
    });

    assert.equal(result.ok, false);
    assert.equal(result.error, 'no session');
    assert.equal(harness.calls.length, 0);
    assert.equal(harness.storage.getItem(PENDING_KEY), null);
    assert.equal(harness.storage.getItem(RECOVERY_KEY), null);
});

test('flushPending acknowledges successes and keeps a failed row', async () => {
    const harness = createHarness({ failIds: [B] });
    seed(harness, [highlight(A), highlight(B), highlight(C)]);
    [A, B, C].forEach(id => harness.deletion.queueDeletion({ readerKey: READER_KEY, id }));

    const remaining = await harness.deletion.flushPending('user-1', 'test-book', READER_KEY);

    assert.deepEqual(idsOf(remaining), [B]);
    assert.deepEqual(pendingEntries(harness).map(entry => entry.id), [B]);
    assert.deepEqual(
        JSON.parse(harness.storage.getItem(READER_KEY)).map(item => item.id),
        [B]
    );
    assert.equal(harness.calls.length, 4);

    harness.failed.delete(B);
    const afterRetry = await harness.deletion.flushPending('user-1', 'test-book', READER_KEY);

    assert.deepEqual(idsOf(afterRetry), []);
    assert.equal(harness.storage.getItem(PENDING_KEY), null);
    assert.deepEqual(JSON.parse(harness.storage.getItem(READER_KEY)), []);
});

test('flushPending keeps the tombstone when the local cleanup write fails', async () => {
    const harness = createHarness();
    seed(harness, [highlight(A)]);
    harness.deletion.queueDeletion({ readerKey: READER_KEY, id: A });
    harness.storage.failKey(READER_KEY);

    const remaining = await harness.deletion.flushPending('user-1', 'test-book', READER_KEY);

    assert.deepEqual(idsOf(remaining), [A]);
    assert.notEqual(harness.storage.getItem(PENDING_KEY), null);
    assert.deepEqual(
        JSON.parse(harness.storage.getItem(READER_KEY)).map(item => item.id),
        [A]
    );

    harness.storage.allowKey(READER_KEY);
    const afterRetry = await harness.deletion.flushPending('user-1', 'test-book', READER_KEY);

    assert.deepEqual(idsOf(afterRetry), []);
    assert.equal(harness.storage.getItem(PENDING_KEY), null);
    assert.deepEqual(JSON.parse(harness.storage.getItem(READER_KEY)), []);
});

test('acknowledgeDeletions removes the pending key when the list empties', () => {
    const harness = createHarness();
    seed(harness, [highlight(A)]);
    harness.deletion.queueDeletion({ readerKey: READER_KEY, id: A });

    const result = harness.deletion.acknowledgeDeletions('user-1', 'test-book', [A]);

    assert.equal(result, true);
    assert.equal(harness.storage.getItem(PENDING_KEY), null);
});

test('acknowledgeDeletions keeps the key while another tombstone remains', () => {
    const harness = createHarness();
    seed(harness, [highlight(A), highlight(B)]);
    harness.deletion.queueDeletion({ readerKey: READER_KEY, id: A });
    harness.deletion.queueDeletion({ readerKey: READER_KEY, id: B });

    harness.deletion.acknowledgeDeletions('user-1', 'test-book', [A]);

    assert.deepEqual(pendingEntries(harness).map(entry => entry.id), [B]);
});

test('the notebook acknowledges immediately after cloud success and local cleanup', async () => {
    const harness = createHarness();
    seed(harness, [highlight(A)]);

    const result = await harness.deletion.deleteAnnotation({
        id: A,
        contentSlug: 'test-book',
        readerKeys: [READER_KEY]
    });

    assert.equal(result.ok, true);
    assert.deepEqual(pendingEntries(harness).map(entry => entry.id), [A]);

    const localRemaining = harness.deletion.readAnnotations(READER_KEY)
        .filter(item => item.id !== A);
    assert.equal(harness.deletion.writeAnnotations(READER_KEY, localRemaining), true);
    assert.equal(
        harness.deletion.acknowledgeDeletions(
            result.owner,
            result.contentSlug,
            [A]
        ),
        true
    );

    assert.equal(harness.storage.getItem(PENDING_KEY), null);
    assert.deepEqual(idsOf(harness.deletion.readAnnotations(READER_KEY)), []);
});

test('the renderer filters ids whose deletion is pending for this owner and slug', () => {
    const harness = createHarness();
    seed(harness, [highlight(A), highlight(B)]);
    harness.deletion.queueDeletion({ readerKey: READER_KEY, id: A });

    const filtered = harness.deletion.withoutPendingAnnotations(
        READER_KEY,
        harness.deletion.readAnnotations(READER_KEY)
    );

    assert.deepEqual(idsOf(filtered), [B]);
});

test('pending deletions for another owner or work do not hide local marks', () => {
    const harness = createHarness();
    seed(harness, [highlight('a'), highlight('b')]);
    harness.storage.setItem(
        'asb_annotation_deletes_other_test-book',
        JSON.stringify([{ id: 'a', contentSlug: 'test-book', owner: 'other', at: 1 }])
    );
    harness.storage.setItem(
        'asb_annotation_deletes_user-1_other-book',
        JSON.stringify([{ id: 'b', contentSlug: 'other-book', owner: 'user-1', at: 1 }])
    );

    const filtered = harness.deletion.withoutPendingAnnotations(
        READER_KEY,
        harness.deletion.readAnnotations(READER_KEY)
    );

    assert.deepEqual(idsOf(filtered), ['a', 'b']);
});

test('a failed local write leaves the deletion queued', () => {
    const harness = createHarness();
    seed(harness, [highlight(A)]);
    harness.deletion.queueDeletion({ readerKey: READER_KEY, id: A });
    harness.storage.failKey(READER_KEY);

    const remaining = harness.deletion.readAnnotations(READER_KEY)
        .filter(item => item.id !== A);
    assert.equal(harness.deletion.writeAnnotations(READER_KEY, remaining), false);
    assert.deepEqual(pendingEntries(harness).map(entry => entry.id), [A]);
});

test('the reader filters pending ids during restore', () => {
    assert.match(
        READER_SOURCE,
        /withoutPendingAnnotations\(highlightsKey, savedData\)/
    );
});

test('the reader and notebook show the approved local-list toast', () => {
    assert.ok(
        READER_SOURCE.includes(`const highlightRemovedLocalStaleText = '${HIGHLIGHT_LOCAL_STALE_TEXT}';`)
    );
    assert.ok(
        NOTEBOOK_SOURCE.includes(`note: '${NOTE_LOCAL_STALE_TEXT}'`) && NOTEBOOK_SOURCE.includes(`highlight: '${HIGHLIGHT_LOCAL_STALE_TEXT}'`)
    );

    const forget = READER_SOURCE.match(/const forgetHighlight = \(hlId\) => \{[\s\S]*?\n    \};/);
    assert.ok(forget, 'forgetHighlight should exist');
    assert.match(forget[0], /const localWritten = deletion\.writeAnnotations\(highlightsKey, remaining\);/);
    assert.match(forget[0], /if \(!localWritten\) showReadingToast\(highlightRemovedLocalStaleText, 3000\);/);
    assert.match(forget[0], /return \{ ok: true, localWritten \};/);
    assert.ok(forget[0].indexOf('queueDeletion') < forget[0].indexOf('writeAnnotations'));

    assert.match(
        READER_SOURCE,
        /if \(result\.localWritten\) showReadingToast\('برجسته‌سازی برداشته شد\.'/
    );
    assert.match(
        READER_SOURCE,
        /if \(result\.localWritten\) showReadingToast\('یادداشت حذف شد\.'/
    );
    assert.match(
        NOTEBOOK_SOURCE,
        /if \(!localWritten && typeof window\.asbToast === 'function'\) \{\s*window\.asbToast\(localListNotUpdatedCopy\[entry\.kind\] \|\| localListNotUpdatedCopy\.highlight\);/
    );
});

test('the inline auth wait is defined before use and guarded', () => {
    const authAt = READER_SOURCE.indexOf('const asbAuthClient =');
    const inlineAt = READER_SOURCE.indexOf('const pullInlineAnnotations =');

    assert.ok(authAt !== -1, 'asbAuthClient should be defined in module 14');
    assert.ok(inlineAt !== -1, 'pullInlineAnnotations should be defined in module 14');
    assert.ok(authAt < inlineAt, 'asbAuthClient should be initialized before the inline wait');

    const inline = READER_SOURCE.match(
        /const pullInlineAnnotations = \(attempt = 0\) => \{[\s\S]*?\n        \};/
    );
    assert.ok(inline, 'the inline wait should exist');
    assert.match(inline[0], /try \{/);
    assert.match(inline[0], /catch \(err\)/);
    assert.match(inline[0], /setTimeout\(\(\) => pullInlineAnnotations\(attempt \+ 1\), 250\)/);
});

test('build puts the reader and auth modules inside one DOMContentLoaded body', () => {
    assert.ok(BUILD_SOURCE.includes("DOM_READY_OPEN = \"document.addEventListener('DOMContentLoaded', () => {\""));
    assert.match(BUILD_SOURCE, /pieces\.append\(DOM_READY_OPEN\)/);
    assert.match(BUILD_SOURCE, /pieces\.append\(read\(sections\)\)/);
    assert.ok('14-e-reader-engine.js'.localeCompare('15-unified-auth-navigation-system.js') < 0);
});

const INLINE_AUTH_WAIT = () => {
    const match = READER_SOURCE.match(
        /const pullInlineAnnotations = \(attempt = 0\) => \{[\s\S]*?\n        \};/
    );
    assert.ok(match, 'the real inline auth wait should be extractable');
    return match[0];
};

test('the inline auth wait resolves after a later auth module supplies the client', async () => {
    const context = vm.createContext({
        window: {},
        navigator: { onLine: true },
        console,
        setInterval,
        clearInterval,
        setTimeout
    });

    vm.runInContext(`
        (() => {
            const asbAuthClient = () => new Promise(resolve => {
                if (window.asbSupabase) return resolve(window.asbSupabase);
                const timer = setInterval(() => {
                    if (window.asbSupabase) {
                        clearInterval(timer);
                        resolve(window.asbSupabase);
                    }
                }, 1);
            });
            const refreshAnnotations = (pull) => { window.pulled = pull; };
            ${INLINE_AUTH_WAIT()}
            pullInlineAnnotations();
            window.asbSupabase = { auth: {} };
            window.asbCloudSync = { pullHighlights: () => Promise.resolve(true) };
            window.afterModule14 = true;
        })();
    `, context, { filename: 'inline-auth-order.js' });

    await new Promise(resolve => setTimeout(resolve, 30));

    assert.equal(context.window.setupError, undefined);
    assert.equal(context.window.pullError, undefined);
    assert.equal(context.window.pulled, true);
    assert.equal(context.window.afterModule14, true);
});

test('a missing auth helper cannot abort the rest of module 14', () => {
    const retries = [];
    const context = vm.createContext({
        window: {},
        console,
        setInterval,
        clearInterval,
        setTimeout: (callback) => { retries.push(callback); }
    });

    vm.runInContext(`
        (() => {
            const refreshAnnotations = () => { window.pulled = true; };
            ${INLINE_AUTH_WAIT()}
            pullInlineAnnotations();
            window.afterModule14 = true;
        })();
    `, context, { filename: 'inline-auth-missing.js' });

    assert.equal(context.window.afterModule14, true);
    assert.equal(context.window.setupError, undefined);
    assert.ok(retries.length >= 1, 'the guard should schedule a retry instead of aborting');
});

test('the reader confirms the deletion before removing the mark from the page', () => {
    const match = READER_SOURCE.match(/const stripHighlight = \(hlId\) => \{[\s\S]*?\n    \};/);
    assert.ok(match, 'stripHighlight should exist');
    const forgetAt = match[0].indexOf('forgetHighlight(hlId)');
    const stripAt = match[0].indexOf('stripHighlightMarks(hlId)');
    assert.ok(forgetAt !== -1, 'forgetHighlight should be called');
    assert.ok(stripAt !== -1, 'stripHighlightMarks should be called');
    assert.ok(forgetAt < stripAt, 'the queue must be confirmed before the mark is stripped');
});

test('the notebook wires the acknowledgement to the local cleanup result', () => {
    assert.match(
        NOTEBOOK_SOURCE,
        /forgetStoredAnnotation\(entry, deletion\.readerKeys\);[\s\S]{0,800}acknowledgeDeletions\(/
    );
    assert.match(
        NOTEBOOK_SOURCE,
        /window\.asbToast\('تغییرات ثبت نشد\. لطفاً دوباره تلاش کنید\.'\)/
    );
});
