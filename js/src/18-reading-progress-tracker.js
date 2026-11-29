// ==========================================================================
// 16. Reading Progress Tracker
// ==========================================================================
const storyContent = document.querySelector('.story-body');

if (storyContent) {
    /* Magazine pieces and single flash fiction are read straight on the page:
       no reader opens, so there is no reading mode to hold a pill and no
       whole for a percentage to be a share of. A flash-fiction *collection*
       opens the reader and keeps its pill, so the shelf alone is not enough
       to decide -- the page also has to be one that is read where it stands. */
    const shortFormShelf = /\/(?:main\/)?(?:magazine|flash-fiction)(?:\/|$)/.test(window.location.pathname);
    const opensInReader = storyContent.classList.contains('ereader-view-hidden');

    let currentSlug = window.location.pathname.replace(/^\/|\/$/g, '').split('/').pop();
    if (!currentSlug || currentSlug === 'home') currentSlug = 'unknown';
    let activeParagraphId = null;
    let activeUid = null;
    /* Which reader this open reading session belongs to. Set when the reader
       opens; a position observed afterwards is refused if the cached identity
       has changed underneath it (another tab signed in or out). Inline pages
       have no such session and use the identity of the moment instead. */
    let readerUid = null;
    let syncTimeout = null;
    let pendingSyncData = null;

    /* Only a page that shows its own text grows a bar out on the page. A work
       with the reader is not read on the page at all: its paragraphs have no
       boxes until the reader opens, so a pill standing down there would either
       promise ۰٪ about a text nobody can see or guess at a position it cannot
       measure. Inside the reader the bar shows whatever the page looks like --
       see the reading-mode-active rule in 16 -- and a listing or an author
       page, which holds no story body, never grows one. */
    if (shortFormShelf && !opensInReader) {
        document.body.classList.add('no-reading-progress');
    } else if (!opensInReader) {
        document.body.classList.add('has-progress-bar');
    }

    window.getStoryParagraphs = () => {
        const root = document.getElementById('ereader-fluid-engine') || storyContent;
        if (!root) return [];
        return Array.from(root.querySelectorAll('[id^="p-"]'))
            .filter(p => !p.closest('.footnote, .sources-container'));
    };

    /* True while the paid text is still behind the wall. The paywall box is
       taken out of the page the moment the first chunk arrives, so its
       presence is the plainest way to ask. */
    const isStillLocked = () => !!document.getElementById('paywall-overlay');

    /* True while a paid work is still arriving in pieces. It is the same
       problem as the sample wearing different clothes: the page holds a prefix
       of the book and nobody has said how long the book is, so a share of it is
       not a small share of the whole -- it is a share of a thing whose size is
       not yet known. Scrolling to the foot of the first chunk of eight reads
       ۱۰۰٪, and the same figure goes to the shelf, to the carousel and to
       is_completed. */
    /* The share of the whole work that is in the page. 1 once everything has
       arrived (or the work is not paid), loaded/total while chunks are still
       coming and the Worker has said how many there are, and null when it
       has not (an older Worker, or a saved copy on the device). */
    const streamShare = () => {
        if (window.isPremiumReader !== true || window.hasReachedEnd === true) return 1;
        const total = Number(window.premiumChunkTotal) || 0;
        const loaded = Number(window.premiumChunksLoaded) || 0;
        if (!(total > 0) || !(loaded > 0)) return null;
        return Math.min(1, loaded / total);
    };

    /* Only a stream of unknown length is still unmeasurable; with the count
       in hand the position is scaled to the whole work instead. */
    const isStreaming = () => window.isPremiumReader === true && window.hasReachedEnd !== true
        && streamShare() === null;

    /* Which box is actually being scrolled is not the same element in the two
       views, and reading it off a class name is how the bar came to sit at
       zero. Inside the reader the stylesheet pins #content-teaser to the screen
       and makes it the scroll box; out on the page the teaser is only as tall
       as its own text and the reader moves the whole document. So the question
       is put to the boxes: whichever of the two can move is the one measured. */
    const currentScroller = () => {
        const teaser = document.getElementById('content-teaser');
        if (teaser && teaser.scrollHeight - teaser.clientHeight > 1) return teaser;
        return document.scrollingElement || document.documentElement;
    };

    /* Progress is taken between the first paragraph and the last, not across
       the scroll box. In the reader the two answers are near enough the same;
       out on the page they are not, because the page goes on below the text
       into the support box, the comments and the footer -- and a bar that
       measured the document would tell a reader down in the comments that
       they were two thirds of the way through the essay. Measuring the text
       itself is also what makes the number agree between the page and the
       reader, so the same sentence carries the same percentage in both.

       "First" and "last" below are how far the two ends of the text would sit
       from the top of the scroll box if nothing were scrolled, so a paragraph
       keeps the same figure however far the reader has moved. A paragraph's
       edge on the screen is exactly that distance minus the scroll, in both
       views, because scrolling moves the text as far as it reports -- so
       adding the scroll back is enough. Subtracting the scroll box's own edge
       along with it, as this file used to, counted the same scroll twice out
       on the page, where the box is the document and its edge is already off
       the top of the screen. That double count is why a page-read essay never
       left ۰٪. Both halves of the arithmetic -- the measurement and the
       inverse that a click on the bar needs -- come from this one place, so
       the bar can never contradict where it put the reader. */
    const textBounds = () => {
        const allP = window.getStoryParagraphs();
        if (!allP.length) return null;
        const scroller = currentScroller();
        const scrolled = scroller.scrollTop;
        const first = allP[0].getBoundingClientRect().top + scrolled;
        const last = allP[allP.length - 1].getBoundingClientRect().bottom + scrolled;
        const view = scroller.clientHeight;
        /* How far the top of the screen can travel across the text. The last
           line reaching the foot of the screen is 100, not the scroll box
           running out -- on the page the box runs on for a while yet. */
        const span = last - first - view;
        if (span <= 0) return null;
        return { scroller, first, view, span };
    };

    const textProgress = () => {
        const bounds = textBounds();
        if (!bounds) return null;
        return Math.max(0, Math.min(100, ((bounds.scroller.scrollTop - bounds.first) / bounds.span) * 100));
    };

    window.scrollToProgress = (fraction) => {
        const bounds = textBounds();
        if (!bounds) return;
        const limit = bounds.scroller.scrollHeight - bounds.view;
        const top = Math.max(0, Math.min(limit, bounds.first + fraction * bounds.span));
        bounds.scroller.scrollTo({ top, behavior: 'auto' });
    };

    window.hasFinishedStory = () => {
        if (window.isPremiumReader && window.hasReachedEnd !== true) return false;

        const allP = window.getStoryParagraphs();
        if (!allP.length) return false;

        /* A work is not finished because its paragraphs happen to fit on the
           screen. In the first moments after the reader opens -- and on a
           paid work while chunks are still arriving -- the last *rendered*
           paragraph is usually the third one, and it is in view. The old
           test called that finished, locked is_completed to true for ever,
           and the work could never appear in "در حال خواندن" again, even at
           six per cent.

           Nothing counts as finished until the text has a span to travel and
           the reader has travelled it. A work too short to scroll is finished
           by pressing «خواندمش», which is honest: only the reader knows.

           The same question is asked of a text the page is not showing: a
           reader-only work out on the page has paragraphs with no boxes at
           all, and their bottom edge sits at zero, which a test written
           against the height of the screen reads as "the last line is on
           view". Asking textBounds() first answers both with one question --
           no measurable span, nothing finished. */
        const bounds = textBounds();
        if (!bounds) return false;

        /* The end of the text, not the end of the box: on the page the
           document runs on below the last sentence, and inside the reader the
           support box sits under «پایان». */
        return allP[allP.length - 1].getBoundingClientRect().bottom <= bounds.view + 40;
    };

    window.updateProgressUI = (paragraphElement, forcePercentage = null) => {
        let progress = 0;

        if (forcePercentage !== null) {
            progress = forcePercentage;
        } else {
            const measured = textProgress();
            if (measured !== null) {
                progress = measured;
            } else {
                const allP = window.getStoryParagraphs();
                if (allP.length === 0) return 0;
                const index = allP.indexOf(paragraphElement);
                if (index === -1) return 0;
                progress = (index / (allP.length - 1)) * 100;
            }
        }

        progress = Math.max(0, Math.min(100, progress));

        /* A paid work still arriving: the place in the loaded text is a place
           in its first loaded/total of the work. It stays under ۹۹ so nothing
           calls it finished before the last chunk is in. */
        const share = streamShare();
        if (share !== null && share < 1 && !isStillLocked()) progress = Math.min(98, progress * share);

        const progressFill = document.getElementById('ereader-progress-fill');
        const progressText = document.getElementById('ereader-progress-text');
        if (progressFill) progressFill.style.width = `${progress}%`;

        /* Scrolling to the foot of the sample used to read ۱۰۰٪, because the
           scroll container ends at the paywall and the sum knows nothing of
           the text still to come. It was not true, and the same number goes
           to the shelf and the carousel, so a work somebody had merely
           sampled looked finished.

           Nobody can say what fraction of a book a sample is -- the rest is
           not in the page to be measured -- so no figure is invented. The bar
           still fills as the reader moves through the sample, and the label
           says what it is. A paid work whose chunks have not all landed is
           given the same handling, in its own words. */
        if (progressText) {
            if (isStillLocked()) {
                progressText.innerText = 'نمونه';
            } else if (isStreaming()) {
                progressText.innerText = 'بارگذاری';
            } else if (typeof toPersianDigits === 'function') {
                progressText.innerText = toPersianDigits(Math.round(progress)) + '٪';
            }
        }

        return Math.round(progress);
    };

    // Once a work has been finished it stays finished. The old code wrote
    // is_completed straight from the percentage, so opening a finished work
    // again reset it to false and the work reappeared as unfinished -- as if
    // the reader had never got to the end. Finishing is now a state of its
    // own, cleared only when the reader asks to start over.
    let completedCache = null;

    /* Whether this reader's row for the work may be written as a sample: not
       when it already holds real reading (a buyer whose access check failed
       still sees the wall, and must not lose their place to it). */
    let sampleVerdict = null;
    const sampleMayWrite = async (uid) => {
        if (sampleVerdict !== null) return sampleVerdict;
        const isReal = (r) => !!r && r.chunk_key !== 'sample'
            && (Number(r.percentage) > 0 || !!r.is_completed);
        const store = window.asbProgressStore;
        if (store && isReal(store.cache.get(uid, currentSlug))) return (sampleVerdict = false);
        try {
            const { data, error } = await window.asbSupabase.from('reading_progress')
                .select('chunk_key, percentage, is_completed')
                .eq('user_id', uid).eq('content_slug', currentSlug).limit(1);
            if (error || !Array.isArray(data)) return false;
            sampleVerdict = !isReal(data[0]);
        } catch (e) {
            return false;
        }
        return sampleVerdict;
    };

    const readCompletedFlag = async (userId) => {
        if (completedCache !== null) return completedCache;
        const { data } = await window.asbSupabase
            .from('reading_progress')
            .select('is_completed')
            .eq('user_id', userId)
            .eq('content_slug', currentSlug)
            .maybeSingle();
        completedCache = !!(data && data.is_completed);
        return completedCache;
    };

    // Only ever called with true. Kept as a parameter so a future settings
    // page could clear the mark deliberately, but nothing on a work page
    // offers that.
    window.setWorkCompleted = async (completed) => {
        if (!window.asbSupabase) return false;
        const { data: { session } } = await window.asbSupabase.auth.getSession();
        if (!session) return false;
        /* The live session and the page's cached reader must be the same
           person; otherwise this page's position is written into somebody
           else's row by a second tab that signed in. */
        const store = window.asbProgressStore;
        if (!store || store.userId() !== String(session.user.id)) return false;
        const row = {
            user_id: session.user.id,
            content_slug: currentSlug,
            chunk_key: 'full',
            paragraph_id: activeParagraphId || 'start',
            percentage: completed ? 100 : 0,
            is_completed: completed,
            updated_at: new Date().toISOString()
        };
        const { error } = await window.asbSupabase
            .from('reading_progress')
            .upsert(row, { onConflict: 'user_id, content_slug' });
        if (error) return false;
        completedCache = completed;
        if (!completed) store.remove(currentSlug);
        store.cache.put(session.user.id, row);
        return true;
    };

    window.isWorkCompleted = async () => {
        if (!window.asbSupabase) return false;
        const { data: { session } } = await window.asbSupabase.auth.getSession();
        if (!session) return false;
        return readCompletedFlag(session.user.id);
    };

    window.syncProgressToDB = async (pct, pId) => {
        if (!window.asbSupabase) return;

        /* A sample is not reading. Writing its position would put the work in
           "در حال خواندن" with a percentage that means nothing, and send the
           reader back to a paywall they have already seen. Once the work is
           bought the wall goes and everything below records normally.

           Neither is a book that is still arriving. The restore that runs the
           moment the reader opens used to write ۱۰۰٪ and is_completed for a
           quarter-read novel, because the only text in the page was the first
           two chunks and the reader stood at the foot of them -- and a finished
           flag is never cleared by itself, so the work stayed finished for as
           long as the reader kept reading it. The position is worth keeping; a
           share of an unknown whole is not. */
        const sample = isStillLocked();
        if (!sample && isStreaming()) return;
        if (window.navigator && window.navigator.onLine === false) return;
        const store = window.asbProgressStore;
        if (!store || !store.userId()) return;
        const { data: { session } } = await window.asbSupabase.auth.getSession();
        if (session) {
            if (readerUid !== null && readerUid !== String(session.user.id)) return;
            if (store.userId() !== String(session.user.id)) return;
            /* A sample keeps the reader's place and puts the work in «در حال
               مطالعه» under the word «نمونه»: chunk_key 'sample', 1 as a
               token percentage (nobody knows what share of the work a sample
               is), never finished. It never writes over real reading. */
            if (sample && !(await sampleMayWrite(session.user.id))) return;
            const alreadyDone = sample ? false : await readCompletedFlag(session.user.id);
            /* The mark as it stands now, not as it stood when this save
               began: a press on «مطالعه کرده‌اید؟» meanwhile is kept. */
            const nowDone = !sample && (completedCache === true || alreadyDone && completedCache !== false || pct >= 99);
            if (!sample) completedCache = nowDone;
            const row = {
                user_id: session.user.id,
                content_slug: currentSlug,
                chunk_key: sample ? 'sample' : 'full',
                paragraph_id: pId,
                percentage: sample ? 1 : pct,
                is_completed: nowDone,
                updated_at: new Date().toISOString()
            };
            const { error } = await window.asbSupabase
                .from('reading_progress')
                .upsert(row, { onConflict: 'user_id, content_slug' });

            /* The cache is the reader's offline copy of the cloud row, so it
               keeps the row's own timestamp -- the one the database now holds
               -- and never a write time of its own. */
            if (!error) store.cache.put(session.user.id, row);
            /* The day a work is first finished is marked in the stats (18a). */
            if (!error && nowDone && !alreadyDone && window.asbReadingTime) window.asbReadingTime.finished();

            if (!sample && pct >= 100) {
                const { error: entError } = await window.asbSupabase.from('entitlements').insert({
                    user_id: session.user.id,
                    content_slug: currentSlug,
                    access_type: 'saved'
                });
                if (entError && !String(entError.message || '').includes('duplicate')) {
                    console.error('Auto-add to library error:', entError);
                }
            }
        }
    };

    /* One place decides what a new position is allowed to leave behind.
       The paragraph and the time say where the reader will be put back and
       are worth keeping wherever they happen to be standing -- even inside
       the sample, whose beginning is exactly the place to return to. The
       percentage is a claim about a whole, so it is kept only while the
       whole is in the page: not while the wall is up, and not while a paid
       work is still arriving in pieces. */
    const record = (pct, pId) => {
        if (!pId) return;
        const store = window.asbProgressStore;
        if (!store) return;
        const uid = store.userId();
        if (!uid) return;
        if (readerUid !== null && readerUid !== uid) return;
        /* A dismissed restore leaves the reader where they are; nothing is
           recorded until they move of their own accord. */
        if (store.isRecordBlocked()) return;
        activeParagraphId = pId;
        activeUid = uid;
        store.write(currentSlug, pId, Date.now());
        if (!isStillLocked() && isStreaming()) return;

        pendingSyncData = { pct, pId: activeParagraphId };
        clearTimeout(syncTimeout);
        syncTimeout = setTimeout(() => {
            window.syncProgressToDB(pct, activeParagraphId);
            pendingSyncData = null;
        }, 2000);
    };

    /* The paragraph the reader is standing on, for anything that needs the
       position but must not write it. The in-memory value is what the
       observer just saw; the stored copy covers the first second after a
       restore, when the observer is still ignoring its own entries. Both
       answer only for the reader the page currently knows. */
    window.getReaderPositionId = () => {
        const store = window.asbProgressStore;
        if (!store) return null;
        const uid = store.userId();
        if (!uid) return null;
        if (activeParagraphId && activeUid === uid) return activeParagraphId;
        return store.readPosition(currentSlug) || null;
    };

    window.paragraphObserver = new IntersectionObserver((entries) => {
        if (window.isRestoringScroll) return;

        const nearBottom = window.hasFinishedStory();

        let finalId = null;
        let finalPct = null;

        if (nearBottom) {
            const allP = window.getStoryParagraphs();
            const lastP = allP[allP.length - 1];
            if (lastP) {
                finalId = lastP.id;
                finalPct = window.updateProgressUI(lastP, 100);
            }
        } else {
            let topEntry = null;
            entries.forEach(entry => {
                if (entry.isIntersecting) {
                    if (!topEntry || entry.boundingClientRect.top < topEntry.boundingClientRect.top) {
                        topEntry = entry;
                    }
                }
            });
            if (topEntry) {
                finalId = topEntry.target.id;
                finalPct = window.updateProgressUI(topEntry.target);
            }
        }

        if (finalId) record(finalPct, finalId);
    }, {
        /* The screen, not #content-teaser. Inside the reader the two are the
           same box, pinned to inset:0; out on the page the teaser is exactly
           as tall as its own text, so every paragraph always "intersected"
           it and the observer could never tell where the reader was standing. */
        root: null,
        rootMargin: '-10% 0px -80% 0px',
        threshold: 0
    });

    window.initProgressTracker = () => {
        const store = window.asbProgressStore;
        readerUid = store ? store.userId() : null;
        const paragraphs = window.getStoryParagraphs();
        paragraphs.forEach(p => {
            window.paragraphObserver.unobserve(p);
            window.paragraphObserver.observe(p);
        });

        /* Re-observing is also the moment a paid work becomes whole: 16 calls
           this a hundred milliseconds after every chunk is appended, so the
           last call lands just after isLast. Until then the page has held a
           prefix of the book and no honest percentage exists, so nothing has
           been written. Once the text is complete the point the reader stands
           at is measured again against the whole and recorded -- but only if
           they have moved, so opening a work never by itself puts it on the
           shelf at zero. */
        const pct = window.updateProgressUI(paragraphs[0]);
        if (activeParagraphId) record(pct, activeParagraphId);
    };

    /* Both views are listened to, because only one of them ever moves.
       Inside the reader #content-teaser is the scroll box; out on the page
       it never scrolls a pixel and the document does. Rather than guess the
       view from a class -- which is how the bar came to sit at zero the whole
       time a reader was working through a page -- the same handler is hung on
       both boxes, and whichever one scrolls is the one that fires. */
    let bottomCheckTimeout = null;
    const onScroll = () => {
        window.updateProgressUI(null);
        if (window.isRestoringScroll) return;
        const store = window.asbProgressStore;
        if (store) store.noteScroll();
        clearTimeout(bottomCheckTimeout);
        bottomCheckTimeout = setTimeout(() => {
            if (!window.hasFinishedStory()) return;
            const allP = window.getStoryParagraphs();
            const lastP = allP[allP.length - 1];
            if (lastP) record(100, lastP.id);
        }, 150);
    };

    const eReaderScrollRoot = document.getElementById('content-teaser');
    if (eReaderScrollRoot) eReaderScrollRoot.addEventListener('scroll', onScroll, { passive: true });
    window.addEventListener('scroll', onScroll, { passive: true });

    document.addEventListener('visibilitychange', () => {
        if (document.visibilityState === 'hidden' && pendingSyncData) {
            window.syncProgressToDB(pendingSyncData.pct, pendingSyncData.pId);
            pendingSyncData = null;
        }
    });
}