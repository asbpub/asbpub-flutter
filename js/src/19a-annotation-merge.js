(function (root, factory) {
    'use strict';

    const api = factory();
    if (typeof module === 'object' && module.exports) module.exports = api;
    if (root) root.asbAnnotationMerge = api;
})(typeof window !== 'undefined' ? window : null, function () {
    'use strict';

    const annotationId = (item) => {
        if (!item || typeof item !== 'object' || item.id === undefined || item.id === null) return null;
        return String(item.id);
    };

    const pendingId = (item) => {
        if (typeof item === 'string') return item;
        return annotationId(item);
    };

    const listOf = (value) => Array.isArray(value) ? value : [];

    const tombstoneIdSet = (tombstones) => {
        const ids = new Set();
        const add = (value) => {
            if (value === undefined || value === null) return;
            const id = value && typeof value === 'object' && 'highlight_id' in value
                ? value.highlight_id
                : value;
            if (id !== undefined && id !== null) ids.add(String(id));
        };
        if (tombstones && typeof tombstones.forEach === 'function') tombstones.forEach(add);
        else listOf(tombstones).forEach(add);
        return ids;
    };

    function withoutTombstoned(annotations, tombstones) {
        const blocked = tombstoneIdSet(tombstones);
        if (!blocked.size) return listOf(annotations);
        return listOf(annotations).filter(item =>
            item && !blocked.has(String(item.id))
        );
    }

    function mergeWithTombstones(localAnnotations, remoteAnnotations, pendingDeletions, tombstones) {
        return mergeAnnotationSets(
            withoutTombstoned(localAnnotations, tombstones),
            withoutTombstoned(remoteAnnotations, tombstones),
            pendingDeletions
        );
    }

    function mergeAnnotationSets(localAnnotations, remoteAnnotations, pendingDeletions) {
        const blocked = new Set(listOf(pendingDeletions).map(pendingId).filter(Boolean));
        const merged = new Map();

        listOf(remoteAnnotations).forEach((item) => {
            const id = annotationId(item);
            if (!id || blocked.has(id)) return;
            merged.set(id, item);
        });

        listOf(localAnnotations).forEach((item) => {
            const id = annotationId(item);
            if (!id || blocked.has(id)) return;
            const remote = merged.get(id);
            const localHasNote = !!(item.isNote && item.noteData);
            const remoteHasNote = !!(remote && remote.isNote && remote.noteData);
            /* Local wins, except that a local highlight with no note adopts a
               note that exists remotely. A note-only deletion has no UI today;
               if one is added, it needs a tombstone design first so a removed
               note cannot return through this rule. */
            let next;
            if (!localHasNote && remoteHasNote) {
                next = {
                    ...item,
                    id,
                    isNote: true,
                    noteData: remote.noteData,
                    noteId: remote.noteId || null
                };
            } else if (remote && !item.noteId && remote.noteId) {
                next = { ...item, id, noteId: remote.noteId };
            } else {
                next = { ...item, id };
            }
            merged.set(id, next);
        });

        return Array.from(merged.values());
    }

    function mergeRenderedAnnotations(storedAnnotations, renderedAnnotations) {
        const merged = new Map();

        listOf(storedAnnotations).forEach((item) => {
            const id = annotationId(item);
            if (id) merged.set(id, item);
        });

        listOf(renderedAnnotations).forEach((item) => {
            const id = annotationId(item);
            if (!id) return;
            const stored = merged.get(id);
            const next = stored && stored.noteId && !item.noteId
                ? { ...item, id, noteId: stored.noteId }
                : { ...item, id };
            merged.set(id, next);
        });

        return Array.from(merged.values());
    }

    function removeAnnotationById(annotations, id) {
        const wanted = String(id);
        return listOf(annotations).filter(item => annotationId(item) !== wanted);
    }

    function noteOrder(left, right) {
        const leftAt = String(left && left.created_at || '');
        const rightAt = String(right && right.created_at || '');
        if (leftAt !== rightAt) return leftAt < rightAt ? -1 : 1;
        return String(left && left.id || '') < String(right && right.id || '') ? -1 : 1;
    }

    function buildNoteWrites(localAnnotations, existingNotes, userId, contentSlug) {
        const byHighlight = new Map();
        listOf(existingNotes).forEach((note) => {
            if (!note || !note.highlight_id) return;
            const key = String(note.highlight_id);
            if (!byHighlight.has(key)) byHighlight.set(key, []);
            byHighlight.get(key).push(note);
        });
        byHighlight.forEach(notes => notes.sort(noteOrder));

        const unique = mergeAnnotationSets(localAnnotations, []);
        const writes = new Map();

        unique.forEach((item) => {
            if (!item.isNote || !item.noteData) return;
            const highlightId = annotationId(item);
            if (!highlightId) return;

            const candidates = byHighlight.get(highlightId) || [];
            const preferred = item.noteId
                ? candidates.find(note => String(note.id) === String(item.noteId))
                : null;
            const existing = preferred || candidates[0] || null;
            const id = existing ? String(existing.id) : String(item.noteId || highlightId);

            writes.set(id, {
                id,
                user_id: userId,
                content_slug: contentSlug,
                chunk_key: 'full',
                paragraph_id: item.paragraphId,
                highlight_id: highlightId,
                note_text: item.noteData,
                is_private: true
            });
        });

        return Array.from(writes.values());
    }

    function resolveAnnotationOwnership(storedOwner, sessionUserId) {
        if (!sessionUserId) return 'signed_out';
        if (!storedOwner) return 'adopt_legacy';
        if (storedOwner === 'anonymous') return 'adopt_anonymous';
        if (storedOwner === sessionUserId) return 'same_owner';
        return 'switch_account';
    }

    function pendingKey(item) {
        if (!item || !item.id) return null;
        return `${item.owner || ''}\u0000${item.contentSlug || ''}\u0000${item.id}`;
    }

    function mergePendingDeletions(existingDeletions, addedDeletions) {
        const merged = new Map();
        listOf(existingDeletions).forEach((item) => {
            const key = pendingKey(item);
            if (key) merged.set(key, item);
        });
        listOf(addedDeletions).forEach((item) => {
            const key = pendingKey(item);
            if (key) merged.set(key, item);
        });
        return Array.from(merged.values());
    }

    function acknowledgePendingDeletions(pendingDeletions, acknowledgedIds) {
        const acknowledged = new Set(listOf(acknowledgedIds).map(String));
        return listOf(pendingDeletions).filter(item => !acknowledged.has(String(item && item.id)));
    }

    const bookmarkId = (item) => {
        if (!item || typeof item !== 'object') return null;
        if (item.id === undefined || item.id === null || String(item.id) === '') return null;
        return String(item.id);
    };

    const timestampOf = (value) => {
        if (typeof value === 'number') return Number.isFinite(value) ? value : 0;
        if (value === undefined || value === null || value === '') return 0;
        const parsed = Date.parse(value);
        return Number.isFinite(parsed) ? parsed : 0;
    };

    /* Tombstones are append-only, so a paragraph can have several rows. The
       newest one decides; the row id breaks a tie so the answer is stable. */
    function latestBookmarkTombstones(tombstones) {
        const latest = new Map();
        listOf(tombstones).forEach((row) => {
            if (!row || row.paragraph_id === undefined || row.paragraph_id === null) return;
            const paragraphId = String(row.paragraph_id);
            const at = timestampOf(row.deleted_at);
            const current = latest.get(paragraphId);
            if (current) {
                if (current.at > at) return;
                if (current.at === at && String(current.row.id) >= String(row.id)) return;
            }
            latest.set(paragraphId, { paragraphId, at, row });
        });
        return latest;
    }

    function bookmarkPendingMap(pendingDeletions) {
        const pending = new Map();
        listOf(pendingDeletions).forEach((entry) => {
            const id = entry && entry.id !== undefined && entry.id !== null
                ? String(entry.id)
                : null;
            if (id) pending.set(id, entry);
        });
        return pending;
    }

    const bookmarkReaddedAt = (item) => timestampOf(item && item.readdedAt);

    /* Strictly later, on purpose: a tombstone stamped at the same instant as
       the re-add still wins, so a tie can never be read as permission. */
    function bookmarkSurvivesTombstone(bookmark, tombstone) {
        if (!tombstone) return true;
        return bookmarkReaddedAt(bookmark) > tombstone.at;
    }

    function bookmarkSurvivesPending(bookmark, pending) {
        if (!pending) return true;
        return bookmarkReaddedAt(bookmark) > timestampOf(pending.at);
    }

    /* A re-add clears every observed row for its paragraph, not only the
       newest: an older row left behind would delete the bookmark again as
       soon as the local readdedAt timestamp is gone. */
    function tombstoneIdsForParagraph(tombstones, paragraphId) {
        const wanted = String(paragraphId);
        return listOf(tombstones)
            .filter(row => row
                && row.id !== undefined && row.id !== null
                && row.paragraph_id !== undefined && row.paragraph_id !== null
                && String(row.paragraph_id) === wanted)
            .map(row => String(row.id));
    }

    function filterBookmarksForPush(localBookmarks, pendingDeletions, tombstones) {
        const pending = bookmarkPendingMap(pendingDeletions);
        const latest = latestBookmarkTombstones(tombstones);
        const bookmarks = [];
        const tombstoneIds = [];

        listOf(localBookmarks).forEach((item) => {
            const id = bookmarkId(item);
            if (!id) return;
            const waiting = pending.get(id);
            if (waiting && !bookmarkSurvivesPending(item, waiting)) return;
            const tombstone = latest.get(id);
            if (tombstone && !bookmarkSurvivesTombstone(item, tombstone)) return;
            bookmarks.push(item);
            if (tombstone) tombstoneIds.push(...tombstoneIdsForParagraph(tombstones, id));
        });

        return {
            bookmarks,
            tombstoneIds: Array.from(new Set(tombstoneIds))
        };
    }

    function mergeBookmarkSets(localBookmarks, remoteBookmarks, pendingDeletions, tombstones) {
        const pending = bookmarkPendingMap(pendingDeletions);
        const latest = latestBookmarkTombstones(tombstones);
        const merged = new Map();

        listOf(localBookmarks).forEach((item) => {
            const id = bookmarkId(item);
            if (!id) return;
            const waiting = pending.get(id);
            if (waiting && !bookmarkSurvivesPending(item, waiting)) return;
            const tombstone = latest.get(id);
            if (tombstone && !bookmarkSurvivesTombstone(item, tombstone)) return;
            merged.set(id, item);
        });

        listOf(remoteBookmarks).forEach((item) => {
            const id = bookmarkId(item);
            if (!id || merged.has(id)) return;
            if (pending.has(id) || latest.has(id)) return;
            merged.set(id, item);
        });

        return Array.from(merged.values());
    }

    return {
        mergeAnnotationSets,
        mergeWithTombstones,
        withoutTombstoned,
        mergeRenderedAnnotations,
        removeAnnotationById,
        buildNoteWrites,
        resolveAnnotationOwnership,
        mergePendingDeletions,
        acknowledgePendingDeletions,
        latestBookmarkTombstones,
        bookmarkSurvivesPending,
        bookmarkSurvivesTombstone,
        filterBookmarksForPush,
        mergeBookmarkSets
    };
});
