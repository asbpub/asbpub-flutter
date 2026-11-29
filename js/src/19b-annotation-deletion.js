(function (root) {
    'use strict';

    if (!root) return;

    const READER_PREFIX = 'asb_highlights_';
    const OWNER_PREFIX = 'asb_annotation_owner_';
    const RECOVERY_PREFIX = 'asb_annotation_recovery_';
    const ARCHIVE_PREFIX = 'asb_annotation_account_';
    const PENDING_PREFIX = 'asb_annotation_deletes_';
    const ANONYMOUS_OWNER = 'anonymous';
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

    const removeText = (key) => {
        try { localStorage.removeItem(key); return true; } catch (e) { return false; }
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

    const workSuffix = (readerKey) => {
        const key = String(readerKey || '');
        return key.startsWith(READER_PREFIX) ? key.slice(READER_PREFIX.length) : key;
    };

    const ownerStorageKey = (readerKey) => `${OWNER_PREFIX}${workSuffix(readerKey)}`;
    const recoveryStorageKey = (readerKey, owner) => `${RECOVERY_PREFIX}${owner || ANONYMOUS_OWNER}_${workSuffix(readerKey)}`;
    const archiveStorageKey = (readerKey, owner) => `${ARCHIVE_PREFIX}${owner || ANONYMOUS_OWNER}_${workSuffix(readerKey)}`;

    const currentSlug = () => {
        let slug = window.location.pathname.replace(/^\/|\/$/g, '').split('/').pop();
        if (!slug || slug === 'home') slug = 'unknown';
        return slug;
    };

    const normalizeOwner = (owner) => owner ? String(owner) : ANONYMOUS_OWNER;
    const readOwner = (readerKey) => readText(ownerStorageKey(readerKey)) || null;

    const setOwner = (readerKey, owner) => writeText(ownerStorageKey(readerKey), normalizeOwner(owner));

    const ensureOwner = (readerKey, owner) => {
        const existing = readOwner(readerKey);
        if (existing) return existing;
        const next = normalizeOwner(owner);
        setOwner(readerKey, next);
        return next;
    };

    const readAnnotations = (readerKey) => {
        const value = readJson(readerKey, []);
        return Array.isArray(value) ? value : [];
    };

    const writeAnnotations = (readerKey, annotations) => {
        const list = Array.isArray(annotations) ? annotations : [];
        const written = writeJson(readerKey, list);
        if (written && list.length) ensureOwner(readerKey);
        return written;
    };

    async function writeTombstones(owner, contentSlug, ids) {
        if (!owner || !contentSlug || !root.asbSupabase) return false;
        const unique = Array.from(new Set(listOf(ids).map(String).filter(isUuid)));
        if (!unique.length) return true;

        const rows = unique.map(highlight_id => ({
            user_id: owner,
            content_slug: contentSlug,
            highlight_id
        }));
        const { error } = await root.asbSupabase
            .from('annotation_tombstones')
            .upsert(rows, {
                onConflict: 'user_id,highlight_id',
                ignoreDuplicates: true
            });
        return !error;
    }

    async function readTombstones(owner, contentSlug) {
        if (!owner || !contentSlug || !root.asbSupabase) return null;
        const { data, error } = await root.asbSupabase
            .from('annotation_tombstones')
            .select('highlight_id')
            .eq('user_id', owner)
            .eq('content_slug', contentSlug);
        if (error) return null;

        return new Set(listOf(data)
            .map(row => row && row.highlight_id)
            .filter(value => value !== undefined && value !== null)
            .map(String));
    }

    /* Three answers, because "nothing to save" and "could not save" are not
       the same thing: only a failed write may abort a deletion. */
    const snapshot = (readerKey, reason) => {
        const annotations = readAnnotations(readerKey);
        if (!annotations.length) return 'skipped';

        const owner = normalizeOwner(readOwner(readerKey));
        const key = recoveryStorageKey(readerKey, owner);
        if (readText(key) !== null) return 'skipped';

        const written = writeJson(key, {
            createdAt: new Date().toISOString(),
            reason: reason || 'before annotation merge',
            readerKey,
            owner,
            annotations
        });
        return written ? 'written' : 'failed';
    };

    const readPending = (owner, contentSlug) => {
        const value = readJson(`${PENDING_PREFIX}${normalizeOwner(owner)}_${contentSlug}`, []);
        return Array.isArray(value) ? value : [];
    };

    const writePending = (owner, contentSlug, entries) => {
        const key = `${PENDING_PREFIX}${normalizeOwner(owner)}_${contentSlug}`;
        if (!Array.isArray(entries) || entries.length === 0) return removeText(key);
        return writeJson(key, entries);
    };

    /* A stale local copy can survive a failed quota write after its deletion
       was already queued. The renderer asks this before painting so the mark
       does not come back until the next sync finishes the job. */
    const withoutPendingAnnotations = (readerKey, annotations) => {
        const blocked = new Set(
            readPending(readOwner(readerKey), currentSlug())
                .map(entry => entry && entry.id)
                .filter(id => id !== undefined && id !== null)
                .map(String)
        );
        return (Array.isArray(annotations) ? annotations : [])
            .filter(item => !blocked.has(String(item && item.id)));
    };

    const transferPending = (fromOwner, toOwner, contentSlug) => {
        if (!fromOwner || !toOwner || fromOwner === toOwner) return true;
        const from = readPending(fromOwner, contentSlug);
        if (!from.length) return true;
        const merged = root.asbAnnotationMerge.mergePendingDeletions(
            readPending(toOwner, contentSlug),
            from.map(item => ({ ...item, owner: toOwner }))
        );
        const written = writePending(toOwner, contentSlug, merged);
        /* The source list is the only remaining copy if the destination
           cannot be written. Clearing it would silently drop the tombstones. */
        if (written) writePending(fromOwner, contentSlug, []);
        return written;
    };

    const archiveCurrent = (readerKey, owner, reason) => {
        snapshot(readerKey, reason || 'before annotation ownership change');
        const current = readAnnotations(readerKey);
        if (!current.length) return [];
        const key = archiveStorageKey(readerKey, owner);
        const previous = readJson(key, []);
        const merged = root.asbAnnotationMerge.mergeAnnotationSets(
            current,
            Array.isArray(previous) ? previous : []
        );
        writeJson(key, merged);
        return merged;
    };

    function prepareWork(readerKey, contentSlug, userId) {
        const storedOwner = readOwner(readerKey);
        const local = readAnnotations(readerKey);
        const action = root.asbAnnotationMerge.resolveAnnotationOwnership(storedOwner, userId);

        if (action === 'signed_out') {
            if (!storedOwner) ensureOwner(readerKey, ANONYMOUS_OWNER);
            return { action, owner: readOwner(readerKey) || ANONYMOUS_OWNER, local };
        }

        if (action === 'adopt_legacy' || action === 'adopt_anonymous') {
            snapshot(readerKey, 'before annotation ownership adoption');
            if (storedOwner === ANONYMOUS_OWNER || !storedOwner) {
                const transferred = transferPending(ANONYMOUS_OWNER, userId, contentSlug);
                if (!transferred) {
                    return {
                        action: 'pending_transfer_failed',
                        owner: storedOwner || ANONYMOUS_OWNER,
                        local
                    };
                }
            }
            setOwner(readerKey, userId);
            return { action, owner: userId, local };
        }

        if (action === 'switch_account') {
            archiveCurrent(readerKey, storedOwner, 'before annotation account switch');
            const archived = readJson(archiveStorageKey(readerKey, userId), []);
            writeAnnotations(readerKey, Array.isArray(archived) ? archived : []);
            setOwner(readerKey, userId);
            return { action, owner: userId, local: readAnnotations(readerKey) };
        }

        return { action, owner: userId, local };
    }

    function queueDeletion({ readerKey, id, contentSlug, owner }) {
        if (!id) return { ok: false, error: 'missing-id' };
        const slug = contentSlug || currentSlug();
        const resolvedOwner = normalizeOwner(owner || readOwner(readerKey));
        const idText = String(id);
        /* A non-UUID id cannot exist in the uuid-keyed cloud tables. Queueing
           it would leave a deletion that no flush can ever finish. */
        if (!isUuid(idText)) {
            return { ok: true, localOnly: true, owner: resolvedOwner, contentSlug: slug };
        }
        const current = readPending(resolvedOwner, slug);
        const merged = root.asbAnnotationMerge.mergePendingDeletions(current, [{
            id: idText,
            contentSlug: slug,
            owner: resolvedOwner,
            at: Date.now()
        }]);
        const written = writePending(resolvedOwner, slug, merged);
        if (!written) return { ok: false, error: 'queue-write', owner: resolvedOwner, contentSlug: slug };
        return { ok: true, owner: resolvedOwner, contentSlug: slug };
    }

    function acknowledgeDeletions(owner, contentSlug, ids) {
        if (!owner || !contentSlug || !Array.isArray(ids) || !ids.length) return false;
        const remaining = root.asbAnnotationMerge.acknowledgePendingDeletions(
            readPending(owner, contentSlug),
            ids
        );
        return writePending(owner, contentSlug, remaining);
    }

    /* The tombstone may be dropped only once the local copy is gone too. A
       failed local write leaves the record behind, and acknowledging would
       let the next pull treat it as a live annotation and resurrect it. */
    const clearLocalAnnotations = (readerKey, ids) => {
        if (!readerKey) return true;
        const removeSet = new Set(ids.map(String));
        const local = readAnnotations(readerKey);
        const remaining = local.filter(item => !removeSet.has(String(item && item.id)));
        if (remaining.length === local.length) return true;
        return writeJson(readerKey, remaining);
    };

    async function flushPending(owner, contentSlug, readerKey) {
        const pending = readPending(owner, contentSlug);
        if (!pending.length) return pending;

        const localOnly = pending.filter(entry => entry && !isUuid(entry.id));
        const cloudEntries = pending.filter(entry => entry && isUuid(entry.id));

        /* Non-UUID ids never reach the cloud, even when Supabase is not ready,
           so they must be cleared here rather than left queued for ever. */
        if (localOnly.length) {
            const ids = localOnly.map(entry => String(entry.id));
            if (clearLocalAnnotations(readerKey, ids)) {
                acknowledgeDeletions(owner, contentSlug, ids);
            }
        }

        if (!cloudEntries.length || !root.asbSupabase) {
            return readPending(owner, contentSlug);
        }

        const tombstoneWritten = await writeTombstones(
            owner,
            contentSlug,
            cloudEntries.map(entry => entry.id)
        );
        if (!tombstoneWritten) return readPending(owner, contentSlug);

        const acknowledged = [];
        for (const entry of cloudEntries) {
            const { error } = await root.asbSupabase
                .from('highlights')
                .delete()
                .eq('id', entry.id)
                .eq('user_id', owner)
                .eq('content_slug', contentSlug);
            if (!error) acknowledged.push(entry.id);
        }

        if (acknowledged.length) {
            const localCleared = clearLocalAnnotations(readerKey, acknowledged);
            if (localCleared) acknowledgeDeletions(owner, contentSlug, acknowledged);
        }
        return readPending(owner, contentSlug);
    }

    async function deleteAnnotation({ id, contentSlug, readerKeys }) {
        if (!id || !contentSlug) return { ok: false, error: 'unavailable' };

        const keys = Array.isArray(readerKeys) ? readerKeys : [];
        const idText = String(id);

        if (!isUuid(idText)) {
            return {
                ok: true,
                localOnly: true,
                owner: keys.length ? readOwner(keys[0]) : null,
                contentSlug,
                readerKeys: keys
            };
        }

        if (!root.asbSupabase) return { ok: false, error: 'unavailable' };

        const { data: { session } } = await root.asbSupabase.auth.getSession();
        if (!session) return { ok: false, error: 'no session' };

        const owner = session.user.id;

        for (const key of keys) {
            if (snapshot(key, 'before notebook annotation deletion') === 'failed') {
                return { ok: false, error: 'snapshot', owner };
            }
        }

        const queued = queueDeletion({ readerKey: keys[0], id: idText, contentSlug, owner });
        if (!queued.ok) return { ok: false, error: queued.error, owner };

        const tombstoneWritten = await writeTombstones(owner, contentSlug, [idText]);
        if (!tombstoneWritten) return { ok: false, owner, error: 'tombstone' };

        const { error } = await root.asbSupabase
            .from('highlights')
            .delete()
            .eq('id', idText)
            .eq('user_id', owner)
            .eq('content_slug', contentSlug);

        if (error) return { ok: false, owner, error };
        return { ok: true, owner, contentSlug, readerKeys: keys };
    }

    root.asbAnnotationDeletion = {
        readAnnotations,
        writeAnnotations,
        writeTombstones,
        readTombstones,
        isUuid,
        readOwner,
        ensureOwner,
        snapshot,
        prepareWork,
        readPending,
        withoutPendingAnnotations,
        queueDeletion,
        acknowledgeDeletions,
        flushPending,
        deleteAnnotation
    };
})(typeof window !== 'undefined' ? window : null);
