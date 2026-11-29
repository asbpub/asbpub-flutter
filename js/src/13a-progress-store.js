// ==========================================================================
// 13a. Per-user reading progress store
//
//      Every progress key is namespaced by the reader the page already knows,
//      `window.asbCachedSession()`, which is also the identity the offline
//      reader gate trusts. A browser with no cached identity has no progress
//      namespace at all: nothing is read and nothing is written.
// ==========================================================================
(() => {
    'use strict';

    const ID_PREFIX = 'asb_progress:';
    const TIME_PREFIX = 'asb_progress_time:';
    const CACHE_PREFIX = 'asb_progress_cache:';
    /* The old keys were slug-only. The colon keeps every new key out of this
       pattern; the anchored tail refuses a key that carries a namespace. */
    const LEGACY = /^(asb_progress_time_|asb_progress_|asb_last_pos_)[^:]+$/;

    const storage = () => {
        try { return window.localStorage || null; } catch (e) { return null; }
    };
    const read = (key) => {
        try { return storage().getItem(key); } catch (e) { return null; }
    };
    const writeRaw = (key, value) => {
        try { storage().setItem(key, String(value)); return true; } catch (e) { return false; }
    };
    const removeRaw = (key) => {
        try { storage().removeItem(key); return true; } catch (e) { return false; }
    };

    const userId = () => {
        try {
            const session = typeof window.asbCachedSession === 'function'
                ? window.asbCachedSession() : null;
            return session && session.user && session.user.id ? String(session.user.id) : null;
        } catch (e) { return null; }
    };

    const keys = (slug) => {
        const uid = userId();
        if (!uid || !slug) return null;
        return {
            id: ID_PREFIX + uid + ':' + slug,
            time: TIME_PREFIX + uid + ':' + slug
        };
    };

    const cacheKey = (uid) => (uid ? CACHE_PREFIX + uid : null);

    const legacyKeys = (slug) => [
        'asb_progress_' + slug,
        'asb_progress_time_' + slug,
        'asb_last_pos_' + slug
    ];

    const readPosition = (slug) => {
        const k = keys(slug);
        return k ? read(k.id) : null;
    };
    const readTime = (slug) => {
        const k = keys(slug);
        return k ? (parseInt(read(k.time), 10) || 0) : 0;
    };
    const write = (slug, paragraphId, at) => {
        const k = keys(slug);
        if (!k || !paragraphId) return false;
        const when = at === undefined || at === null ? Date.now() : Number(at);
        const stamp = Number.isFinite(when) ? when : 0;
        return writeRaw(k.id, paragraphId) && writeRaw(k.time, stamp);
    };
    const remove = (slug) => {
        const k = keys(slug);
        if (!k) return false;
        return removeRaw(k.id) && removeRaw(k.time);
    };

    const localTimeRows = (uid) => {
        if (!uid) return [];
        const rows = [];
        const prefix = TIME_PREFIX + uid + ':';
        try {
            const store = storage();
            for (let i = 0; i < store.length; i += 1) {
                const key = store.key(i);
                if (!key || key.indexOf(prefix) !== 0) continue;
                const slug = key.slice(prefix.length);
                const at = Number(store.getItem(key)) || 0;
                if (slug && at) rows.push({ slug, at });
            }
        } catch (e) { }
        return rows;
    };

    const cloudRow = (row) => {
        if (!row || row.local_only || !row.content_slug || !row.updated_at) return null;
        return {
            content_slug: String(row.content_slug),
            chunk_key: row.chunk_key || 'full',
            paragraph_id: row.paragraph_id || '',
            percentage: Number(row.percentage) || 0,
            is_completed: !!row.is_completed,
            updated_at: String(row.updated_at)
        };
    };

    const readCache = (uid) => {
        const key = cacheKey(uid);
        if (!key) return null;
        try {
            const parsed = JSON.parse(read(key) || 'null');
            if (!parsed || parsed.v !== 1 || !parsed.rows || typeof parsed.rows !== 'object') return null;
            return parsed;
        } catch (e) { return null; }
    };
    const writeCache = (uid, rows) => {
        const key = cacheKey(uid);
        if (!key) return false;
        return writeRaw(key, JSON.stringify({ v: 1, savedAt: Date.now(), rows }));
    };

    const cache = {
        get(uid, slug) {
            const parsed = readCache(uid);
            if (!parsed || !slug) return null;
            return parsed.rows[slug] || null;
        },
        put(uid, row) {
            const clean = cloudRow(row);
            if (!uid || !clean) return false;
            const parsed = readCache(uid) || { v: 1, rows: {} };
            parsed.rows[clean.content_slug] = clean;
            return writeCache(uid, parsed.rows);
        },
        delete(uid, slug) {
            const parsed = readCache(uid);
            if (!parsed || !slug || !parsed.rows[slug]) return false;
            delete parsed.rows[slug];
            return writeCache(uid, parsed.rows);
        },
        replace(uid, rows) {
            if (!uid || !Array.isArray(rows)) return false;
            const kept = {};
            rows.forEach((row) => {
                const clean = cloudRow(row);
                if (clean) kept[clean.content_slug] = clean;
            });
            return writeCache(uid, kept);
        }
    };

    /* The one restore decision. The caller supplies whichever cloud copy it
       trusts -- the live row, or the cached copy when the live one could not
       answer -- and this returns the paragraph to land on, where it came from,
       and whether the reader has to choose. */
    const planRestore = (input = {}) => {
        const localId = input.localId || null;
        const localTime = Number(input.localTime) || 0;
        const row = input.cloudRow || input.cacheRow || null;
        const source = input.cloudRow ? 'cloud' : (input.cacheRow ? 'cache' : 'none');
        const when = row ? (Date.parse(row.updated_at || '') || 0) : 0;

        if (!row || !row.paragraph_id) {
            return localId
                ? { targetId: localId, source: 'local', writeLocalAt: null, showModal: false, cloudRow: null }
                : { targetId: null, source: 'none', writeLocalAt: null, showModal: false, cloudRow: null };
        }
        if (!localId) {
            return { targetId: row.paragraph_id, source, writeLocalAt: when, showModal: false, cloudRow: row };
        }
        if (row.paragraph_id !== localId && when > localTime + 120000) {
            return { targetId: null, source, writeLocalAt: null, showModal: true, cloudRow: row };
        }
        return { targetId: localId, source: 'local', writeLocalAt: null, showModal: false, cloudRow: row };
    };

    const cleanupLegacy = () => {
        try {
            const store = storage();
            if (!store) return;
            const doomed = [];
            for (let i = 0; i < store.length; i += 1) {
                const key = store.key(i);
                if (key && LEGACY.test(key)) doomed.push(key);
            }
            doomed.forEach((key) => removeRaw(key));
        } catch (e) { }
    };

    let blocked = false;
    window.asbProgressStore = {
        userId,
        keys,
        cacheKey,
        legacyKeys,
        readPosition,
        readTime,
        write,
        remove,
        localTimeRows,
        cache,
        planRestore,
        cleanupLegacy,
        blockRecordUntilScroll() { blocked = true; },
        noteScroll() { blocked = false; },
        isRecordBlocked() { return blocked; }
    };

    cleanupLegacy();
})();
