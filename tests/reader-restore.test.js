'use strict';

const fs = require('node:fs');
const path = require('node:path');
const test = require('node:test');
const assert = require('node:assert/strict');
const { makeReaderTimerHarness } = require('./reader-timer-harness');

const TEMPLATE_PATH = path.join(__dirname, '..', 'templates', 'template.html');
const PATH = '/main/novel/example/story';
const SLUG = 'story';

const cloudRow = (paragraphId, updatedAt, percentage = 55) => ({
    content_slug: SLUG,
    chunk_key: 'full',
    paragraph_id: paragraphId,
    percentage,
    is_completed: false,
    updated_at: updatedAt
});

const minutesAgo = (minutes) => new Date(Date.now() - minutes * 60000).toISOString();

const makeHarness = (options = {}) => makeReaderTimerHarness({
    pathname: PATH,
    cachedUser: 'A',
    ...options
});

const seedLocal = (h, paragraphId, at) => {
    h.store.write(SLUG, paragraphId, at);
};

const seedCache = (h, row) => {
    h.store.cache.put('A', row);
};

const storedEntries = (h) => Array.from(h.storage._data.entries());
const progressEntries = (h) => storedEntries(h)
    .filter(([key]) => key.indexOf('asb_progress') === 0 || key.indexOf('asb_last_pos') === 0);

const openReader = async (h) => {
    /* The page-load timer asks whether this tab was reading when it closed;
       let it answer before the reader is opened by hand. */
    h.advance(250);
    await h.flush();
    h.document.getElementById('enter-reading-mode').focus();
    h.window.toggleReadingMode(true);
    h.advance(100);
    await h.flush();
};

const finishRestoreScroll = async (h) => {
    h.advance(400);
    await h.flush();
    h.advance(1);
    await h.flush();
    h.advance(1000);
    await h.flush();
};

const lastScroll = (h) => h.scrollCalls[h.scrollCalls.length - 1];

test('online, the cloud paragraph is adopted, cached with its own timestamp, and never written back', async () => {
    const row = cloudRow('p-2', minutesAgo(30));
    const h = makeHarness({ progress: { kind: 'row', row } });

    await openReader(h);
    await finishRestoreScroll(h);

    assert.equal(lastScroll(h), 160);
    assert.equal(h.store.readPosition(SLUG), 'p-2');
    assert.equal(h.store.readTime(SLUG), Date.parse(row.updated_at));
    assert.equal(h.store.cache.get('A', SLUG).paragraph_id, 'p-2');
    assert.equal(h.store.cache.get('A', SLUG).updated_at, row.updated_at);
    assert.deepEqual(h.syncCalls, []);
    assert.equal(h.window.isRestoringScroll, false);
    assert.deepEqual(
        Object.keys(h.storage._data).filter((key) => key.indexOf('asb_last_pos') === 0),
        []
    );
});

test('offline, the cached cloud row is adopted without a single query', async () => {
    const row = cloudRow('p-2', minutesAgo(24 * 60));
    const h = makeHarness({ onLine: false });
    seedCache(h, row);

    await openReader(h);
    await finishRestoreScroll(h);

    assert.equal(h.queries.length, 0);
    assert.equal(lastScroll(h), 160);
    assert.equal(h.store.readPosition(SLUG), 'p-2');
    assert.equal(h.store.readTime(SLUG), Date.parse(row.updated_at));
    assert.deepEqual(h.syncCalls, []);
});

test('a clean cloud "no row" answer clears the cached entry and leaves the reader at the top', async () => {
    const h = makeHarness({ progress: { kind: 'none' } });
    seedCache(h, cloudRow('p-2', minutesAgo(24 * 60)));

    await openReader(h);

    assert.equal(h.store.cache.get('A', SLUG), null);
    assert.equal(h.scrollCalls.length, 0);
    assert.equal(h.window.isRestoringScroll, false);
    assert.deepEqual(h.syncCalls, []);
});

test('a query that hangs falls back to the cache at three seconds and ignores the late row', async () => {
    const cached = cloudRow('p-2', minutesAgo(24 * 60));
    const h = makeHarness({ progress: { kind: 'hang' } });
    seedCache(h, cached);

    await openReader(h);
    assert.equal(h.syncModal.classList.contains('active'), false);

    h.advance(3000);
    await h.flush();
    await finishRestoreScroll(h);

    assert.equal(lastScroll(h), 160);
    assert.equal(h.store.readPosition(SLUG), 'p-2');
    assert.equal(h.syncModal.classList.contains('active'), false);

    h.releaseProgress(cloudRow('p-3', new Date().toISOString()));
    await h.flush();
    h.advance(400);
    await h.flush();
    h.advance(1);
    await h.flush();

    assert.equal(h.syncModal.classList.contains('active'), false);
    assert.equal(h.scrollCalls.length, 1);
    assert.equal(h.store.readPosition(SLUG), 'p-2');
    assert.deepEqual(h.syncCalls, []);
});

test('a query error falls back to the cache and never opens the modal', async () => {
    const h = makeHarness({ progress: { kind: 'error' } });
    seedCache(h, cloudRow('p-2', minutesAgo(24 * 60)));

    await openReader(h);
    await finishRestoreScroll(h);

    assert.equal(lastScroll(h), 160);
    assert.equal(h.syncModal.classList.contains('active'), false);
    assert.deepEqual(h.syncCalls, []);
});

test('a newer cloud position for another paragraph asks the reader, writing nothing', async () => {
    const h = makeHarness({ progress: { kind: 'row', row: cloudRow('p-2', minutesAgo(1)) } });
    seedLocal(h, 'p-1', Date.now() - 5 * 60000);

    await openReader(h);

    assert.equal(h.syncModal.classList.contains('active'), true);
    assert.equal(h.syncModal.getAttribute('aria-hidden'), 'false');
    assert.equal(h.document.body.classList.contains('asb-modal-lock'), true);
    assert.equal(h.window.isRestoringScroll, true);
    assert.equal(h.scrollCalls.length, 0);
    assert.equal(h.store.readPosition(SLUG), 'p-1');
    assert.notEqual(h.syncModal.style.display, 'flex');

    h.advance(50);
    await h.flush();
    assert.equal(h.document.activeElement.id, 'btn-sync-db');
});

test('choosing the cloud position adopts it without a sync', async () => {
    const row = cloudRow('p-2', minutesAgo(1));
    const h = makeHarness({ progress: { kind: 'row', row } });
    seedLocal(h, 'p-1', Date.now() - 5 * 60000);

    await openReader(h);
    h.click('btn-sync-db');
    await h.flush();
    await finishRestoreScroll(h);

    assert.equal(h.syncModal.classList.contains('active'), false);
    assert.equal(h.document.body.classList.contains('asb-modal-lock'), false);
    assert.equal(h.store.readPosition(SLUG), 'p-2');
    assert.equal(h.store.readTime(SLUG), Date.parse(row.updated_at));
    assert.equal(lastScroll(h), 160);
    assert.deepEqual(h.syncCalls, []);
    assert.equal(h.window.isRestoringScroll, false);
    assert.notEqual(h.syncModal.style.display, 'none');
});

test('choosing this device scrolls to the local paragraph and syncs it once', async () => {
    const h = makeHarness({ progress: { kind: 'row', row: cloudRow('p-2', minutesAgo(1)) } });
    seedLocal(h, 'p-1', Date.now() - 5 * 60000);
    const before = h.store.readTime(SLUG);

    await openReader(h);
    h.click('btn-sync-local');
    await h.flush();

    assert.equal(h.store.readPosition(SLUG), 'p-1');
    assert.ok(h.store.readTime(SLUG) > before);
    assert.equal(h.syncModal.classList.contains('active'), false);

    await finishRestoreScroll(h);

    assert.equal(lastScroll(h), 60);
    assert.equal(h.syncCalls.length, 1);
    assert.equal(h.syncCalls[0][1], 'p-1');
    assert.equal(h.window.isRestoringScroll, false);
});

test('the close button dismisses: no write, no scroll, the reader released and focus restored', async () => {
    const h = makeHarness({ progress: { kind: 'row', row: cloudRow('p-2', minutesAgo(1)) } });
    seedLocal(h, 'p-1', Date.now() - 5 * 60000);
    await openReader(h);
    const before = storedEntries(h);

    h.click('close-sync-modal');
    await h.flush();

    assert.equal(h.syncModal.classList.contains('active'), false);
    assert.equal(h.syncModal.getAttribute('aria-hidden'), 'true');
    assert.equal(h.document.body.classList.contains('asb-modal-lock'), false);
    assert.equal(h.window.isRestoringScroll, false);
    assert.equal(h.scrollCalls.length, 0);
    assert.deepEqual(storedEntries(h), before);
    assert.equal(h.store.isRecordBlocked(), true);
    assert.equal(h.document.activeElement.id, 'enter-reading-mode');
    assert.deepEqual(h.syncCalls, []);
});

test('Escape dismisses exactly like the close button', async () => {
    const h = makeHarness({ progress: { kind: 'row', row: cloudRow('p-2', minutesAgo(1)) } });
    seedLocal(h, 'p-1', Date.now() - 5 * 60000);
    await openReader(h);
    const before = storedEntries(h);

    h.fireKey('Escape');
    await h.flush();

    assert.equal(h.syncModal.classList.contains('active'), false);
    assert.equal(h.document.body.classList.contains('asb-modal-lock'), false);
    assert.equal(h.window.isRestoringScroll, false);
    assert.equal(h.scrollCalls.length, 0);
    assert.deepEqual(storedEntries(h), before);
    assert.equal(h.store.isRecordBlocked(), true);
    assert.equal(h.document.activeElement.id, 'enter-reading-mode');
});

test('leaving the reader while the choice is open dismisses it', async () => {
    const h = makeHarness({ progress: { kind: 'row', row: cloudRow('p-2', minutesAgo(1)) } });
    seedLocal(h, 'p-1', Date.now() - 5 * 60000);
    await openReader(h);
    const before = progressEntries(h);

    h.window.toggleReadingMode(false);
    await h.flush();

    assert.equal(h.syncModal.classList.contains('active'), false);
    assert.equal(h.document.body.classList.contains('asb-modal-lock'), false);
    assert.equal(h.window.isRestoringScroll, false);
    assert.equal(h.scrollCalls.length, 0);
    assert.deepEqual(progressEntries(h), before);
    assert.equal(h.store.isRecordBlocked(), true);
    assert.deepEqual(h.syncCalls, []);
});

test('a choice made after the identity changed writes nothing under the new reader', async () => {
    const h = makeHarness({ progress: { kind: 'row', row: cloudRow('p-2', minutesAgo(1)) } });
    seedLocal(h, 'p-1', Date.now() - 5 * 60000);
    await openReader(h);
    const before = storedEntries(h);

    h.setUser('B');
    h.click('btn-sync-local');
    await h.flush();

    assert.deepEqual(storedEntries(h), before);
    assert.equal(h.scrollCalls.length, 0);
    assert.equal(h.window.isRestoringScroll, false);
    assert.deepEqual(h.syncCalls, []);
});

test('a live session for another reader never supplies the cloud row', async () => {
    const h = makeHarness({
        cachedUser: 'A',
        sessionUser: 'B',
        progress: { kind: 'row', row: cloudRow('p-3', minutesAgo(30)) }
    });
    seedCache(h, cloudRow('p-2', minutesAgo(24 * 60)));

    await openReader(h);
    await finishRestoreScroll(h);

    assert.equal(lastScroll(h), 160);
    assert.equal(h.store.readPosition(SLUG), 'p-2');
    assert.equal(h.store.cache.get('A', SLUG).paragraph_id, 'p-2');
    assert.equal(h.store.cache.get('B', SLUG), null);
    assert.deepEqual(h.syncCalls, []);
});

test('a legacy slug-only key is never read, adopted or removed', async () => {
    const h = makeHarness({ progress: { kind: 'none' } });
    h.storage.setItem('asb_progress_' + SLUG, 'p-3');
    h.storage.setItem('asb_progress_time_' + SLUG, String(Date.now()));

    await openReader(h);
    await finishRestoreScroll(h);

    assert.equal(h.scrollCalls.length, 0);
    assert.equal(h.store.readPosition(SLUG), null);
    assert.equal(h.storage.getItem('asb_progress_' + SLUG), 'p-3');
    assert.deepEqual(h.syncCalls, []);
});

test('a browser with no identity restores nothing, even with progress keys on the device', async () => {
    const h = makeHarness({ cachedUser: null, sessionUser: null, progress: { kind: 'row', row: cloudRow('p-2', minutesAgo(1)) } });
    h.storage.setItem('asb_progress_' + SLUG, 'p-3');
    h.storage.setItem('asb_progress:A:' + SLUG, 'p-2');
    h.storage.setItem('asb_progress_time:A:' + SLUG, String(Date.now() - 5 * 60000));
    const before = progressEntries(h);

    await openReader(h);

    assert.equal(h.queries.length, 0);
    assert.equal(h.scrollCalls.length, 0);
    assert.equal(h.window.isRestoringScroll, false);
    assert.deepEqual(progressEntries(h), before);
    assert.deepEqual(h.syncCalls, []);
});

test('the sync modal ships a close control under the existing label', () => {
    const html = fs.readFileSync(TEMPLATE_PATH, 'utf8');
    const start = html.indexOf('id="cross-device-sync-modal"');
    assert.notEqual(start, -1);
    const modal = html.slice(start, html.indexOf('<!-- --- END: Cross-Device Sync Modal ---', start));
    assert.match(modal, /id="close-sync-modal" class="btn-icon close-modal-btn" aria-label="بستن"/);
    assert.match(modal, /id="btn-sync-db"/);
    assert.match(modal, /id="btn-sync-local"/);
});
