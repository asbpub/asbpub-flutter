'use strict';

const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const test = require('node:test');
const assert = require('node:assert/strict');
const { makeStorage } = require('./progress-store-harness');

const TEMPLATE_PATH = path.join(__dirname, '..', 'templates', 'library_template.html');
const STORE_PATH = path.join(__dirname, '..', 'js', 'src', '13a-progress-store.js');
const TEMPLATE = fs.readFileSync(TEMPLATE_PATH, 'utf8');

/* The library is one large inline script. These two functions are the whole
   of its progress merge, and they are lifted from the template itself rather
   than copied, so the test cannot drift away from what ships. */
const sliceBetween = (startMarker, endMarker) => {
    const start = TEMPLATE.indexOf(startMarker);
    assert.notEqual(start, -1, 'missing ' + startMarker);
    const end = TEMPLATE.indexOf(endMarker, start);
    assert.ok(end > start, 'missing ' + endMarker + ' after ' + startMarker);
    return TEMPLATE.slice(start, end);
};

const LOCAL_PROGRESS_SOURCE = sliceBetween('const localProgress = ', 'const localBookmarks = ');
const MERGE_PROGRESS_SOURCE = sliceBetween('const mergeLocalProgress = ', 'const resolveCover = ');
const EXTRACTED = [
    LOCAL_PROGRESS_SOURCE,
    MERGE_PROGRESS_SOURCE,
    'window.__libraryProgress = { localProgress: localProgress, mergeLocalProgress: mergeLocalProgress };'
].join('\n');

const makeLibraryProgressHarness = (options = {}) => {
    const storage = makeStorage();
    let cachedUser = options.cachedUser || null;
    const window = {
        localStorage: storage,
        asbCachedSession: () => (cachedUser ? { user: { id: cachedUser } } : null)
    };
    const context = {
        window,
        localStorage: storage,
        console,
        JSON, Date, Math, Object, Array, String, Number,
        parseInt, isNaN, Set, Map, RegExp, Error, Promise
    };
    context.globalThis = context;
    vm.createContext(context);
    vm.runInContext(fs.readFileSync(STORE_PATH, 'utf8'), context, {
        filename: '13a-progress-store.js'
    });
    /* After the store's one-time legacy sweep, the device can still receive
       legacy-shaped keys from a stale client; the library must ignore them. */
    (options.seed || []).forEach(([key, value]) => storage.setItem(key, value));
    vm.runInContext(EXTRACTED, context, { filename: 'library_template.html#progress' });
    return {
        window,
        storage,
        store: window.asbProgressStore,
        localProgress: window.__libraryProgress.localProgress,
        mergeLocalProgress: window.__libraryProgress.mergeLocalProgress,
        setUser(id) { cachedUser = id; }
    };
};

const NOW = Date.now();
const deviceSeeds = () => [
    ['asb_progress:A:story', 'p-2'],
    ['asb_progress_time:A:story', String(NOW)],
    ['asb_progress_time:A:solo', String(NOW - 60000)],
    ['asb_progress_legacy-work', 'p-1'],
    ['asb_progress_time_legacy-work', String(NOW - 1000)],
    ['asb_last_pos_legacy-work', '50'],
    ['asb_progress_cache:A', JSON.stringify({ v: 1, savedAt: NOW, rows: {} })]
];

test('with no identity, the offline library shows no progress from anyone on the device', () => {
    const h = makeLibraryProgressHarness({ seed: deviceSeeds() });

    assert.equal(Array.from(h.localProgress('')).length, 0);
    assert.equal(Array.from(h.localProgress(null)).length, 0);
    assert.equal(Array.from(h.localProgress()).length, 0);
    assert.equal(Array.from(h.mergeLocalProgress([], '')).length, 0);
    assert.equal(Array.from(h.mergeLocalProgress([], null)).length, 0);
});

test('a reader sees only their own namespaced rows, never the legacy-shaped keys', () => {
    const h = makeLibraryProgressHarness({ seed: deviceSeeds() });

    const forA = Array.from(h.localProgress('A'));
    assert.equal(forA.length, 2);
    assert.deepEqual(forA.map((row) => row.slug).sort(), ['solo', 'story']);
    assert.ok(forA.every((row) => row.at > 0));

    assert.equal(Array.from(h.localProgress('B')).length, 0);
    assert.equal(forA.some((row) => row.slug === 'legacy-work'), false);
});

test('the merge folds in only the named reader\'s local rows', () => {
    const h = makeLibraryProgressHarness({ seed: deviceSeeds() });
    const cloud = [{
        content_slug: 'story',
        percentage: 40,
        is_completed: false,
        updated_at: new Date(NOW - 10 * 60000).toISOString()
    }];

    const mergedA = Array.from(h.mergeLocalProgress(cloud, 'A'));
    assert.equal(mergedA.length, 2);
    const story = mergedA.find((row) => row.content_slug === 'story');
    assert.ok(story.local_at);
    assert.ok(new Date(story.updated_at).getTime() >= NOW);
    const solo = mergedA.find((row) => row.content_slug === 'solo');
    assert.equal(solo.local_only, true);
    assert.equal(solo.percentage, 1);
    assert.equal(mergedA.some((row) => row.content_slug === 'legacy-work'), false);

    assert.equal(Array.from(h.mergeLocalProgress(cloud, 'B')).length, 1);
    assert.equal(Array.from(h.mergeLocalProgress(cloud, '')).length, 1);
});

test('the template reads progress through the store and passes the reader to every merge', () => {
    const views = sliceBetween('const renderOfflineLibrary = ', 'const saveLibrarySnapshot = ');
    assert.ok(views.includes('mergeLocalProgress(snap.progress, uid)'));
    assert.ok(views.includes('localProgress(uid).length'));
    assert.ok(TEMPLATE.includes("renderOfflineLibrary('')"));

    const save = sliceBetween('const saveLibrarySnapshot = ', 'const checkLibraryAuth = ');
    assert.ok(save.includes('mergeLocalProgress(data.progress, uid)'));

    assert.ok(LOCAL_PROGRESS_SOURCE.includes('window.asbProgressStore'));
    assert.ok(LOCAL_PROGRESS_SOURCE.includes('localTimeRows(uid)'));
    assert.equal(LOCAL_PROGRESS_SOURCE.includes('localStorage'), false);
    assert.equal(TEMPLATE.includes("key.indexOf('asb_progress_time_')"), false);
});

test('a complete fetch refreshes the reader\'s cloud cache, and both shelf actions mirror their row', () => {
    const complete = TEMPLATE.indexOf("if (!complete) throw new Error('incomplete library answer');");
    const replace = TEMPLATE.indexOf("window.asbProgressStore.cache.replace(user.id, progressRes.data)");
    assert.ok(complete >= 0);
    assert.ok(replace > complete);
    assert.equal((TEMPLATE.match(/window\.asbProgressStore\.cache\.put\(session\.user\.id, progressRow\)/g) || []).length, 2);
});
