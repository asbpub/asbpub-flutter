    // ==========================================================================
    // 17. Cloud Sync Engine (Supabase)
    // ==========================================================================
    const annotationSyncKey = () => `asb_highlights_${typeof currentPath !== 'undefined' ? currentPath : window.location.pathname}`;

    const annotationSyncSlug = () => {
        let slug = window.location.pathname.replace(/^\/|\/$/g, '').split('/').pop();
        if (!slug || slug === 'home') slug = 'unknown';
        return slug;
    };

    const annotationRemoteFormat = (highlights, notes) => {
        const notesByHighlight = new Map();
        (Array.isArray(notes) ? notes : []).slice().sort((left, right) => {
            const leftAt = String(left.created_at || '');
            const rightAt = String(right.created_at || '');
            if (leftAt !== rightAt) return leftAt < rightAt ? -1 : 1;
            return String(left.id || '') < String(right.id || '') ? -1 : 1;
        }).forEach((note) => {
            if (!note || !note.highlight_id || notesByHighlight.has(note.highlight_id)) return;
            notesByHighlight.set(note.highlight_id, note);
        });

        return (Array.isArray(highlights) ? highlights : []).map((highlight) => {
            const note = notesByHighlight.get(highlight.id) || null;
            return {
                id: highlight.id,
                paragraphId: highlight.paragraph_id,
                startOffset: highlight.start_offset,
                endOffset: highlight.end_offset,
                text: highlight.selected_text || '',
                color: highlight.color,
                isNote: !!note,
                noteData: note ? note.note_text : null,
                noteId: note ? note.id : null
            };
        });
    };

    window.asbCloudSync = {
        pushHighlights(localData) {
            clearTimeout(window._asbHlSyncTimeout);
            window._asbHlSyncTimeout = setTimeout(async () => {
                if (!window.asbSupabase || !window.asbAnnotationDeletion) return;
                const { data: { session } } = await window.asbSupabase.auth.getSession();
                if (!session) return;

                const user_id = session.user.id;
                const currentSlug = annotationSyncSlug();
                const readerKey = annotationSyncKey();
                const deletion = window.asbAnnotationDeletion;
                const merge = window.asbAnnotationMerge;

                try {
                    const prepared = deletion.prepareWork(readerKey, currentSlug, user_id);
                    if (prepared.action === 'pending_transfer_failed') return;
                    /* Keep the tombstones seen before the flush too. An acked
                       deletion is gone from storage, but the caller's
                       in-memory copy may still contain it after a failed
                       quota write, and re-upserting it would undo a delete
                       the cloud has already accepted. */
                    const pendingBeforeFlush = deletion.readPending(user_id, currentSlug);
                    const pendingAfterFlush = await deletion.flushPending(user_id, currentSlug, readerKey);
                    const blocked = merge.mergePendingDeletions(pendingBeforeFlush, pendingAfterFlush);
                    const tombstones = await deletion.readTombstones(user_id, currentSlug);
                    if (tombstones === null) return;
                    /* localData is the caller's in-memory copy and survives a
                       failed quota write. It is not safe across an account
                       switch, where prepareWork has already loaded the new
                       owner's shelf. */
                    const source = prepared.action === 'switch_account' || !Array.isArray(localData)
                        ? prepared.local
                        : localData;
                    const active = merge.mergeWithTombstones(source, [], blocked, tombstones);
                    const highlightsToUpsert = active.map(item => ({
                        id: item.id,
                        user_id: user_id,
                        content_slug: currentSlug,
                        chunk_key: 'full',
                        paragraph_id: item.paragraphId,
                        start_offset: item.startOffset,
                        end_offset: item.endOffset,
                        color: item.color,
                        selected_text: item.text
                    }));

                    if (highlightsToUpsert.length > 0) {
                        const { error: highlightError } = await window.asbSupabase
                            .from('highlights')
                            .upsert(highlightsToUpsert, { onConflict: 'id' });
                        if (highlightError) throw highlightError;
                    }

                    const { data: existingNotes, error: noteReadError } = await window.asbSupabase
                        .from('notes')
                        .select('id, highlight_id, note_text, created_at')
                        .eq('content_slug', currentSlug)
                        .eq('user_id', user_id);
                    if (noteReadError) throw noteReadError;

                    const noteRows = merge.buildNoteWrites(active, existingNotes, user_id, currentSlug);
                    if (noteRows.length > 0) {
                        const { error: noteError } = await window.asbSupabase
                            .from('notes')
                            .upsert(noteRows, { onConflict: 'id' });
                        if (noteError) throw noteError;
                    }
                } catch (err) {
                    console.error('Cloud Sync Push Error:', err);
                }
            }, 1500);
        },

        async pushBookmarks() {
            const sync = window.asbBookmarkSync;
            const merge = window.asbAnnotationMerge;
            if (!window.asbSupabase || !sync || !merge) return false;
            const { data: { session } } = await window.asbSupabase.auth.getSession();
            if (!session) return false;

            const user_id = session.user.id;
            const currentSlug = sync.currentSlug();
            if (!currentSlug || currentSlug === 'unknown') return false;

            try {
                /* Queued deletions go first: their tombstones and exact row
                   deletes are the only thing allowed to remove a bookmark. */
                const pendingBeforeFlush = sync.readPending(currentSlug);
                const pendingAfterFlush = await sync.flushPending(user_id, currentSlug);
                if (pendingAfterFlush === null) return false;
                const pending = merge.mergePendingDeletions(pendingBeforeFlush, pendingAfterFlush);

                const tombstones = await sync.readTombstones(user_id, currentSlug);
                if (tombstones === null) return false;

                /* The list on disk wins over any caller copy: a quota-failed
                   write can leave the two out of step. */
                const local = sync.readLocalBookmarks();
                const plan = merge.filterBookmarksForPush(local, pending, tombstones);

                const rows = plan.bookmarks.map(item => ({
                    user_id: user_id,
                    content_slug: currentSlug,
                    chunk_key: 'full',
                    paragraph_id: String(item.id)
                }));
                if (rows.length > 0) {
                    const { error } = await window.asbSupabase
                        .from('bookmarks')
                        .upsert(rows, { onConflict: 'user_id, content_slug, chunk_key, paragraph_id' });
                    if (error) throw error;
                }

                /* Only a re-add that beat the tombstone comparison earns this
                   cleanup, and only the rows actually observed are touched. */
                if (plan.tombstoneIds.length > 0) {
                    const cleared = await sync.deleteTombstones(
                        user_id,
                        currentSlug,
                        plan.tombstoneIds
                    );
                    if (!cleared) throw new Error('bookmark tombstone cleanup failed');
                }

                /* readdedAt has done its job once the tombstone is gone. The
                   dropped entries were blocked by a pending deletion or a
                   tombstone and must not be painted again. */
                const kept = plan.bookmarks.map(({ readdedAt, ...item }) => item);
                sync.writeLocalBookmarks(kept);
                return true;
            } catch (err) {
                console.error('Bookmark push error:', err);
                return false;
            }
        },

        async pullBookmarks() {
            const sync = window.asbBookmarkSync;
            const merge = window.asbAnnotationMerge;
            if (!window.asbSupabase || !sync || !merge) return false;
            const { data: { session } } = await window.asbSupabase.auth.getSession();
            if (!session) return false;

            const user_id = session.user.id;
            const currentSlug = sync.currentSlug();
            if (!currentSlug || currentSlug === 'unknown') return false;

            try {
                const pendingBeforeFlush = sync.readPending(currentSlug);
                const pendingAfterFlush = await sync.flushPending(user_id, currentSlug);
                if (pendingAfterFlush === null) return false;
                const pending = merge.mergePendingDeletions(pendingBeforeFlush, pendingAfterFlush);

                const tombstones = await sync.readTombstones(user_id, currentSlug);
                if (tombstones === null) return false;

                const { data, error } = await window.asbSupabase
                    .from('bookmarks')
                    .select('id, paragraph_id, chunk_key, created_at')
                    .eq('content_slug', currentSlug)
                    .eq('user_id', user_id);
                if (error) throw error;

                const remoteRows = Array.isArray(data) ? data : [];
                const remote = remoteRows.map((row) => {
                    if (!row || row.paragraph_id === undefined || row.paragraph_id === null) return null;
                    const paragraphId = String(row.paragraph_id);
                    const element = document.getElementById(paragraphId);
                    const createdAt = Date.parse(row.created_at || '');
                    return {
                        id: paragraphId,
                        text: element
                            ? (element.textContent || '').trim().substring(0, 90)
                            : paragraphId,
                        at: Number.isFinite(createdAt) ? createdAt : Date.now()
                    };
                }).filter(Boolean);

                /* Union, never absence: a bookmark missing from the cloud may
                   belong to another work, another chunk, or an upload that has
                   not happened yet. Only a tombstone or a pending delete may
                   take one off the shelf. */
                const local = sync.readLocalBookmarks();
                const merged = merge.mergeBookmarkSets(local, remote, pending, tombstones);
                if (!sync.writeLocalBookmarks(merged)) return false;

                /* A remote row that lost to a tombstone must not be left for a
                   stale device or a pruning job to find again. */
                const keptIds = new Set(merged.map(item => String(item.id)));
                const resurrected = Array.from(new Set(
                    remoteRows
                        .map(row => row && row.paragraph_id)
                        .filter(id => id !== undefined && id !== null && !keptIds.has(String(id)))
                        .map(String)
                ));
                if (resurrected.length > 0) {
                    const { error: cleanupError } = await window.asbSupabase
                        .from('bookmarks')
                        .delete()
                        .eq('user_id', user_id)
                        .eq('content_slug', currentSlug)
                        .in('paragraph_id', resurrected);
                    if (cleanupError) {
                        console.error('Bookmark tombstone cleanup error:', cleanupError);
                    }
                }

                /* Pull always ends in a push: remote-only rows just joined the
                   local list, and a local row the cloud has never seen must not
                   wait for the reader's next bookmark action. */
                await window.asbCloudSync.pushBookmarks();
                return merged.length > 0;
            } catch (err) {
                console.error('Bookmark pull error:', err);
                return false;
            }
        },

        async pullHighlights() {
            if (!window.asbSupabase || !window.asbAnnotationDeletion || !window.asbAnnotationMerge) return false;
            const { data: { session } } = await window.asbSupabase.auth.getSession();
            if (!session) return false;

            const currentSlug = annotationSyncSlug();
            if (currentSlug === 'unknown') return false;

            try {
                const readerKey = annotationSyncKey();
                const deletion = window.asbAnnotationDeletion;
                const merge = window.asbAnnotationMerge;

                const prepared = deletion.prepareWork(readerKey, currentSlug, session.user.id);
                if (prepared.action === 'pending_transfer_failed') return false;
                const pending = await deletion.flushPending(session.user.id, currentSlug, readerKey);
                const tombstones = await deletion.readTombstones(session.user.id, currentSlug);
                if (tombstones === null) return false;

                const { data: highlights, error: hlError } = await window.asbSupabase
                    .from('highlights')
                    .select('*')
                    .eq('content_slug', currentSlug)
                    .eq('user_id', session.user.id);
                if (hlError) throw hlError;

                const { data: notes, error: noteError } = await window.asbSupabase
                    .from('notes')
                    .select('*')
                    .eq('content_slug', currentSlug)
                    .eq('user_id', session.user.id);
                if (noteError) throw noteError;

                /* A second tab may have upserted a row before this device's
                   tombstone landed. The tombstone still wins, so remove the
                   orphan rather than leave a row that pruning could expose. */
                const resurrected = (Array.isArray(highlights) ? highlights : [])
                    .map(row => row && row.id)
                    .filter(id => id !== undefined && id !== null && tombstones.has(String(id)));
                if (resurrected.length) {
                    const { error: cleanupError } = await window.asbSupabase
                        .from('highlights')
                        .delete()
                        .eq('user_id', session.user.id)
                        .eq('content_slug', currentSlug)
                        .in('id', resurrected);
                    if (cleanupError) {
                        console.error('Cloud Sync Tombstone Cleanup Error:', cleanupError);
                    }
                }

                const local = deletion.readAnnotations(readerKey);
                const remote = annotationRemoteFormat(highlights, notes);
                const localForMerge = merge.withoutTombstoned(local, tombstones);
                const remoteForMerge = merge.withoutTombstoned(remote, tombstones);
                /* snapshot() reads localStorage itself, so clear the local
                   list first; otherwise the recovery copy still contains the
                   deleted id. */
                if (localForMerge.length !== local.length) {
                    const cleared = deletion.writeAnnotations(readerKey, localForMerge);
                    if (!cleared) return false;
                }
                if (localForMerge.length && remoteForMerge.length) {
                    deletion.snapshot(readerKey, 'before first cloud merge');
                }

                const merged = merge.mergeWithTombstones(
                    localForMerge,
                    remoteForMerge,
                    pending,
                    tombstones
                );
                const written = deletion.writeAnnotations(readerKey, merged);
                if (!written) return false;

                if (merged.length && window.asbCloudSync) window.asbCloudSync.pushHighlights(merged);
                return merged.length > 0;
            } catch (err) {
                console.error('Cloud Sync Pull Error:', err);
                return false;
            }
        },

        async checkLibraryStatus(slug, btnElement) {
            if (!window.asbSupabase) return;
            const { data: { session } } = await window.asbSupabase.auth.getSession();
            if (!session) return;

            try {
                /* Any entitlement at all, not only a bookmark. The key on this
                   table is (user_id, content_slug), so somebody who BOUGHT the
                   work already has a row -- and asking only about bookmarks
                   meant the button showed "افزودن به کتابخانه", the insert then
                   hit the unique key, and they got "انجام نشد" every time,
                   for ever, on a work they had paid for.

                   maybeSingle also errors when more than one row comes back,
                   so limit(1) is safer than asking for exactly one. */
                const { data, error } = await window.asbSupabase
                    .from('entitlements')
                    .select('id, access_type')
                    .eq('user_id', session.user.id)
                    .eq('content_slug', slug)
                    .limit(1);

                if (error) throw error;

                const row = Array.isArray(data) && data.length ? data[0] : null;
                if (row && btnElement) {
                    btnElement.classList.add('is-saved');
                    const textSpan = btnElement.querySelector('.library-btn-text');
                    if (textSpan) textSpan.innerText = 'در کتابخانه';
                    /* A purchase is not a bookmark and must not be removable
                       from here: the delete would fail anyway, and offering it
                       would be a lie. */
                    if (row.access_type !== 'saved') {
                        btnElement.classList.add('is-owned');
                        btnElement.disabled = true;
                        btnElement.setAttribute('title', 'این اثر برای همیشه در کتابخانه‌ی شماست.');
                    }
                }
            } catch (err) {
                console.error('Check Library Error:', err);
            }
        },

        /* The same two questions the shelf card above asks, asked without a
           button to paint: is this work in the library, and put it there or
           take it back out. The work page's shelf sheet needs the data, not the
           optimistic card. */
        async getLibraryState(slug) {
            if (!window.asbSupabase) return null;
            const { data: { session } } = await window.asbSupabase.auth.getSession();
            if (!session) return null;
            const { data, error } = await window.asbSupabase
                .from('entitlements')
                .select('id, access_type')
                .eq('user_id', session.user.id)
                .eq('content_slug', slug)
                .limit(1);
            if (error) throw error;
            const row = Array.isArray(data) && data.length ? data[0] : null;
            return {
                // One row per work: a purchase is not a bookmark, and a work
                // that was paid for is in the library for good.
                saved: !!row && row.access_type === 'saved',
                owned: !!row && row.access_type !== 'saved'
            };
        },

        async setLibrarySaved(slug, shouldSave) {
            if (!window.asbSupabase) return false;
            const { data: { session } } = await window.asbSupabase.auth.getSession();
            if (!session) return false;
            try {
                if (shouldSave) {
                    const { error } = await window.asbSupabase.from('entitlements').insert({
                        user_id: session.user.id,
                        content_slug: slug,
                        access_type: 'saved'
                    });
                    // Already filed, or bought: the unique key answers, and the
                    // state asked for is the state that exists.
                    if (error && !String(error.message || '').includes('duplicate')) throw error;
                } else {
                    const { error } = await window.asbSupabase.from('entitlements')
                        .delete()
                        .eq('user_id', session.user.id)
                        .eq('content_slug', slug)
                        .eq('access_type', 'saved');
                    if (error) throw error;
                }
                return true;
            } catch (err) {
                console.error('Set Library Error:', err);
                return false;
            }
        },

        async toggleLibrary(slug, btnElement) {
            if (!window.asbSupabase) return;
            const { data: { session } } = await window.asbSupabase.auth.getSession();
            if (!session) return;

            const isCurrentlySaved = btnElement.classList.contains('is-saved');
            const textSpan = btnElement.querySelector('.library-btn-text');

            if (isCurrentlySaved) {
                btnElement.classList.remove('is-saved');
                if (textSpan) textSpan.innerText = 'افزودن به کتابخانه';
            } else {
                btnElement.classList.add('is-saved');
                if (textSpan) textSpan.innerText = 'در کتابخانه';
            }

            const say = (msg) => {
                if (typeof window.asbToast === 'function') window.asbToast(msg);
            };

            try {
                if (isCurrentlySaved) {
                    const { error } = await window.asbSupabase.from('entitlements')
                        .delete()
                        .eq('user_id', session.user.id)
                        .eq('content_slug', slug)
                        .eq('access_type', 'saved');
                    if (error) throw error;
                } else {
                    const { error } = await window.asbSupabase.from('entitlements').insert({
                        user_id: session.user.id,
                        content_slug: slug,
                        access_type: 'saved'
                    });
                    if (error) throw error;
                }
                say(isCurrentlySaved ? 'از کتابخانه حذف شد.' : 'به کتابخانه افزوده شد.');
            } catch (err) {
                console.error('Toggle Library Error:', err);
                say('تغییرات ثبت نشد. لطفاً دوباره تلاش کنید.');
                if (isCurrentlySaved) {
                    btnElement.classList.add('is-saved');
                    if (textSpan) textSpan.innerText = 'در کتابخانه';
                } else {
                    btnElement.classList.remove('is-saved');
                    if (textSpan) textSpan.innerText = 'افزودن به کتابخانه';
                }
            }
        }
    };

    const initLibraryButtons = () => {
        const libraryBtns = document.querySelectorAll('.btn-library-toggle');
        if (libraryBtns.length > 0) {
            let currentSlug = window.location.pathname.replace(/^\/|\/$/g, '').split('/').pop();
            if (!currentSlug || currentSlug === 'home') currentSlug = 'unknown';

            libraryBtns.forEach(btn => {
                setTimeout(() => {
                    if (window.asbCloudSync && window.asbCloudSync.checkLibraryStatus) {
                        window.asbCloudSync.checkLibraryStatus(currentSlug, btn);
                    }
                }, 1000);

                btn.addEventListener('click', (e) => {
                    e.preventDefault();
                    if (window.asbCloudSync && window.asbCloudSync.toggleLibrary) {
                        window.asbCloudSync.toggleLibrary(currentSlug, btn);
                    }
                });
            });
        }
    };

    initLibraryButtons();
