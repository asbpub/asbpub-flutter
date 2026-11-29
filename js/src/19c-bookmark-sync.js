(function (root, factory) {
    'use strict';

    const api = factory(root);
    if (typeof module === 'object' && module.exports) module.exports = api;
    if (root) root.asbBookmarkSync = api;
})(typeof window !== 'undefined' ? window : null, function (root) {
    'use strict';

    const LIST_PREFIX = 'asb_bookmarks_';
    const PENDING_PREFIX = 'asb_bookmark_deletes_';
    const CHUNK_KEY = 'full';
    const UUID_PATTERN = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

    const listOf = (value) => Array.isArray(value) ? value : [];
    const isUuid = (value) => UUID_PATTERN.test(
        value === undefined || value === null ? '' : String(value)
    );

    const readText = (key) => {
        try { return localStorage.getItem(key); } catch (e) { return null; }
    };

    const writeText = (key, value) => {
        try { localStorage.setItem(key, value); return true; } catch (e) { return false; }
    };

    const readJson = (key, fallback) => {
        try {
            const parsed = JSON.parse(readText(key) || 'null');
            return parsed === null ? fallback : parsed;
        } catch (e) {
            return fallback;
        }
    };

    const writeJson = (key, value) => writeText(key, JSON.stringify(value));

    /* The one place the local bookmark list key is spelled. Phase 2 scopes
       this to the signed-in owner; every reader and sync path calls here so
       that change happens once. */
    function bookmarkStorageKey() {
        const path = typeof currentPath !== 'undefined'
            ? currentPath
            : ((root && root.location && root.location.pathname) || '');
        return `${LIST_PREFIX}${path}`;
    }

    function currentSlug() {
        let slug = String((root && root.location && root.location.pathname) || '')
            .replace(/^\/|\/$/g, '')
            .split('/')
            .pop();
        if (!slug || slug === 'home') slug = 'unknown';
        return slug;
    }

    function readLocalBookmarks() {
        const value = readJson(bookmarkStorageKey(), []);
        if (!Array.isArray(value)) return [];
        return value.filter(item => item
            && typeof item === 'object'
            && item.id !== undefined
            && item.id !== null
            && String(item.id) !== '');
    }

    function writeLocalBookmarks(bookmarks) {
        return writeJson(bookmarkStorageKey(), listOf(bookmarks));
    }

    const pendingStorageKey = (contentSlug) =>
        `${PENDING_PREFIX}${contentSlug || currentSlug()}`;

    function readPending(contentSlug) {
        const value = readJson(pendingStorageKey(contentSlug), []);
        return Array.isArray(value) ? value : [];
    }

    function writePending(contentSlug, entries) {
        const key = pendingStorageKey(contentSlug);
        if (!Array.isArray(entries) || entries.length === 0) {
            try { localStorage.removeItem(key); return true; } catch (e) { return false; }
        }
        return writeJson(key, entries);
    }

    function pendingEntryFor(pending, id) {
        const wanted = String(id);
        return listOf(pending).find(entry =>
            entry && entry.id !== undefined && entry.id !== null && String(entry.id) === wanted
        ) || null;
    }

    /* A deletion whose local copy failed to disappear must not be painted
       from the stale list. The queue is the newer intent until a re-add
       stamps the bookmark with readdedAt. */
    function readVisibleBookmarks() {
        const bookmarks = readLocalBookmarks();
        const pending = readPending(currentSlug());
        if (!pending.length || !root || !root.asbAnnotationMerge) return bookmarks;
        return bookmarks.filter(item =>
            root.asbAnnotationMerge.bookmarkSurvivesPending(
                item,
                pendingEntryFor(pending, item.id)
            )
        );
    }

    function randomByte() {
        return Math.floor(Math.random() * 256);
    }

    function newTombstoneId() {
        const source = root && root.crypto;
        if (source && typeof source.randomUUID === 'function') return source.randomUUID();
        const bytes = new Uint8Array(16);
        if (source && typeof source.getRandomValues === 'function') {
            source.getRandomValues(bytes);
        } else {
            for (let index = 0; index < bytes.length; index += 1) bytes[index] = randomByte();
        }
        bytes[6] = (bytes[6] & 0x0f) | 0x40;
        bytes[8] = (bytes[8] & 0x3f) | 0x80;
        const hex = Array.from(bytes, byte => byte.toString(16).padStart(2, '0')).join('');
        return `${hex.slice(0, 8)}-${hex.slice(8, 12)}-${hex.slice(12, 16)}-${hex.slice(16, 20)}-${hex.slice(20)}`;
    }

    function queueDeletion(paragraphId, contentSlug) {
        if (!root || !root.asbAnnotationMerge) return { ok: false, error: 'unavailable' };
        const id = paragraphId === undefined || paragraphId === null ? '' : String(paragraphId);
        if (!id) return { ok: false, error: 'missing-id' };
        const slug = contentSlug || currentSlug();
        const merged = root.asbAnnotationMerge.mergePendingDeletions(readPending(slug), [{
            id,
            paragraphId: id,
            chunkKey: CHUNK_KEY,
            contentSlug: slug,
            tombstoneId: newTombstoneId(),
            at: Date.now()
        }]);
        if (!writePending(slug, merged)) {
            return { ok: false, error: 'queue-write', contentSlug: slug };
        }
        return { ok: true, contentSlug: slug };
    }

    function addBookmark(bookmark) {
        const id = bookmark && bookmark.id !== undefined && bookmark.id !== null
            ? String(bookmark.id)
            : '';
        if (!id) return { ok: false, error: 'missing-id' };

        const slug = currentSlug();
        const pending = readPending(slug);
        const waiting = pendingEntryFor(pending, id);
        const bookmarks = readLocalBookmarks();
        const existing = bookmarks.find(item => String(item.id) === id) || null;

        if (existing && !waiting) {
            return { ok: true, duplicate: true, bookmark: existing };
        }

        const now = Date.now();
        const item = {
            ...(existing || {}),
            ...bookmark,
            id,
            at: (existing && existing.at) || bookmark.at || now,
            readdedAt: now
        };
        const next = existing
            ? bookmarks.map(entry => String(entry.id) === id ? item : entry)
            : bookmarks.concat(item);

        /* The list write comes first: a queue with no bookmark on disk would
           delete the cloud row of a mark the reader can still see. */
        if (!writeLocalBookmarks(next)) return { ok: false, error: 'local-write' };
        if (waiting) {
            writePending(slug, pending.filter(entry => String(entry.id) !== id));
        }
        return { ok: true, duplicate: false, bookmark: item };
    }

    function removeBookmark(paragraphId) {
        const id = paragraphId === undefined || paragraphId === null ? '' : String(paragraphId);
        if (!id) return { ok: false, error: 'missing-id' };

        const slug = currentSlug();
        const bookmarks = readLocalBookmarks();
        const exists = bookmarks.some(item => String(item.id) === id);
        if (!exists) {
            return { ok: true, removed: false, localWritten: true, contentSlug: slug };
        }

        /* Queue before the list shrinks. A bookmark removed only from the
           local list would silently return on the next union pull. */
        const queued = queueDeletion(id, slug);
        if (!queued.ok) {
            return { ok: false, error: 'queue-write', contentSlug: slug };
        }

        const remaining = bookmarks.filter(item => String(item.id) !== id);
        const localWritten = writeLocalBookmarks(remaining);
        return { ok: true, removed: true, localWritten, contentSlug: slug };
    }

    /* Insert every tombstone before deleting any bookmark row. The pending
       entry carries its own UUID so a retry after a partial failure reuses
       the row instead of appending a second tombstone for one deletion. */
    async function flushPending(userId, contentSlug) {
        let pending = readPending(contentSlug);
        if (!pending.length) return pending;
        if (!userId || !contentSlug || !root || !root.asbSupabase || !root.asbAnnotationMerge) {
            return pending;
        }

        const local = readLocalBookmarks();
        const localById = new Map(local.map(item => [String(item.id), item]));
        const canceled = new Set();
        const entries = [];

        pending.forEach((entry) => {
            const item = entry && entry.id !== undefined && entry.id !== null
                ? localById.get(String(entry.id))
                : null;
            if (item && root.asbAnnotationMerge.bookmarkSurvivesPending(item, entry)) {
                canceled.add(String(entry.id));
                return;
            }
            if (entry && entry.id !== undefined && entry.id !== null) entries.push(entry);
        });

        if (canceled.size) {
            pending = pending.filter(entry => !canceled.has(String(entry && entry.id)));
            writePending(contentSlug, pending);
        }
        if (!entries.length) return pending;

        const rows = [];
        const tracked = entries.map((entry) => {
            const tombstoneId = isUuid(entry.tombstoneId) ? String(entry.tombstoneId) : newTombstoneId();
            const paragraphId = String(entry.id);
            rows.push({
                id: tombstoneId,
                user_id: userId,
                content_slug: contentSlug,
                chunk_key: entry.chunkKey || CHUNK_KEY,
                paragraph_id: paragraphId
            });
            return {
                ...entry,
                id: paragraphId,
                paragraphId,
                contentSlug,
                chunkKey: entry.chunkKey || CHUNK_KEY,
                tombstoneId
            };
        });

        /* Persist the ids before the network call: a crash between the insert
           and the acknowledgement must retry the same tombstone, not add
           another one. A failed write here is not fatal -- the rows are still
           in memory for this attempt and the retry is idempotent either way. */
        writePending(contentSlug, tracked);

        const { error: tombstoneError } = await root.asbSupabase
            .from('bookmark_tombstones')
            .upsert(rows, { onConflict: 'id', ignoreDuplicates: true });
        if (tombstoneError) return null;

        const acknowledged = new Set();
        for (const entry of tracked) {
            const { error } = await root.asbSupabase
                .from('bookmarks')
                .delete()
                .eq('user_id', userId)
                .eq('content_slug', contentSlug)
                .eq('chunk_key', entry.chunkKey)
                .eq('paragraph_id', entry.id);
            if (!error) acknowledged.add(entry.id);
        }

        if (!acknowledged.size) return tracked;

        /* The queue may be dropped only once the local list agrees. A failed
           quota write leaves the row on disk, and the pending entry is what
           keeps readVisibleBookmarks from painting it back. */
        const remainingLocal = readLocalBookmarks()
            .filter(item => !acknowledged.has(String(item.id)));
        if (!writeLocalBookmarks(remainingLocal)) return tracked;

        const remaining = tracked.filter(entry => !acknowledged.has(entry.id));
        writePending(contentSlug, remaining);
        return remaining;
    }

    /* null means the read failed and the caller must not push or merge; an
       empty array means there are simply no tombstones. */
    async function readTombstones(userId, contentSlug) {
        if (!userId || !contentSlug || !root || !root.asbSupabase) return null;
        const { data, error } = await root.asbSupabase
            .from('bookmark_tombstones')
            .select('id, paragraph_id, deleted_at')
            .eq('user_id', userId)
            .eq('content_slug', contentSlug);
        if (error) return null;
        return Array.isArray(data) ? data : [];
    }

    async function deleteTombstones(userId, contentSlug, ids) {
        const unique = Array.from(new Set(listOf(ids).map(String).filter(isUuid)));
        if (!unique.length) return true;
        if (!userId || !contentSlug || !root || !root.asbSupabase) return false;
        const { error } = await root.asbSupabase
            .from('bookmark_tombstones')
            .delete()
            .eq('user_id', userId)
            .eq('content_slug', contentSlug)
            .in('id', unique);
        return !error;
    }

    return {
        bookmarkStorageKey,
        currentSlug,
        readLocalBookmarks,
        readVisibleBookmarks,
        writeLocalBookmarks,
        readPending,
        queueDeletion,
        addBookmark,
        removeBookmark,
        flushPending,
        readTombstones,
        deleteTombstones,
        newTombstoneId
    };
});
