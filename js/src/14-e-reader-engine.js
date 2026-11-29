// ==========================================================================
// 12. E-Reader Engine
// ==========================================================================

// DOM Elements
const readingModeBtns = document.querySelectorAll('.enter-reading-mode-btn');
const exitReadingBtn = document.getElementById('exit-reading-mode');
const storyBody = document.querySelector('.story-body');
const themeBtns = document.querySelectorAll('.theme-btn');
const fontIncBtn = document.getElementById('font-increase');
const fontDecBtn = document.getElementById('font-decrease');

const gearBtn = document.getElementById('ereader-gear-btn');
const settingsMenu = document.getElementById('ereader-settings-dropdown');
const tooltip = document.getElementById('text-selection-tooltip');
const tooltipColorDots = document.querySelectorAll('.tooltip-color-dot');
const tooltipNoteBtn = document.getElementById('tooltip-note-btn');
const tooltipShareBtn = document.getElementById('tooltip-share-btn');
const tooltipBookmarkBtn = document.getElementById('tooltip-bookmark-btn');
const scrollContainer = document.querySelector('.content-teaser-scrollable');
const landingView = document.getElementById('story-landing-view');

const orientBtns = document.querySelectorAll('.orient-btn');

const shareCardModal = document.getElementById('text-share-card-modal');
const shareTargetText = document.getElementById('share-card-selected-text-target');
const closeShareBtn = document.getElementById('close-share-card');
const copyImageBtn = document.getElementById('copy-card-image-btn');

const noteModal = document.getElementById('reader-note-input-modal');
const closeNoteBtn = document.getElementById('close-reader-note-modal');
const saveNoteBtn = document.getElementById('save-reader-note-btn');
const noteTextarea = document.getElementById('reader-note-textarea');
const noteModalTitle = document.getElementById('reader-note-modal-title');

let pendingNoteRange = null;

/* One decision, made once and shared by the reader above and the
   touch-selection engine at the foot of this file. The media query is what
   a real browser answers; the UA fallback exists for Android WebView builds
   (an installed PWA) that report a fine pointer while having no mouse at
   all -- the report differs between Chrome and the WebView, the finger does
   not. */
const ASB_TOUCH_LIKE = window.matchMedia('(hover: none) and (pointer: coarse)').matches
    || (('ontouchstart' in window) && /Android|iPhone|iPad|Mobile/i.test(navigator.userAgent)
        && !window.matchMedia('(hover: hover) and (pointer: fine)').matches);

// Initialization and Fallbacks
/* An inline text page -- a magazine piece or a single flash fiction -- has
   the story body and the text stream but no reader of its own. The engine
   still runs there, in a reduced role: selection, highlights, bookmarks and
   the share card work on the page itself, and a click on an existing mark
   opens a small modal, because the notebook these pages do not have is
   where the reader pages answer the same click. */
const inlineTextPage = readingModeBtns.length === 0 && !!storyBody && !!storyBody.querySelector('.ereader-text-stream');
if ((!readingModeBtns.length && !inlineTextPage) || !storyBody) {
    document.body.classList.remove('reading-mode-active');
    safeSetStorage('asb_reading_mode', 'false');
} else {
    const inlineMode = readingModeBtns.length === 0;
    if (inlineMode) document.body.classList.add('asb-inline-text');
    /* Guarded reads. These ran at the very top of the reader and threw in any
       browser that blocks site data, which killed every file after this one --
       sign-in and payments included. */
    let currentFontSize = parseFloat(safeGetStorage('asb_font_size')) || 1.15;
    let currentTheme = safeGetStorage('asb_reading_theme') || 'light';
    let currentFontFamily = safeGetStorage('asb_reading_font') || 'vazirmatn';
    const highlightsKey = `asb_highlights_${typeof currentPath !== 'undefined' ? currentPath : window.location.pathname}`;
    const annotationDeleteFailedText = 'تغییرات ثبت نشد. لطفاً دوباره تلاش کنید.';
    const bookmarkAddFailedText = 'فضای ذخیره‌ی اسب در این دستگاه پُر است؛ نشانک ذخیره نشد.';
    const bookmarkRemoveQueueFailedText = 'فضای ذخیره‌ی اسب در این دستگاه پُر است؛ نشانک حذف نشد.';
    const bookmarkRemovedLocalStaleText = 'نشان برداشته شد، اما فضای ذخیره‌ی اسب در این دستگاه پُر است و ممکن است هنوز این‌جا دیده شود.';
    const highlightRemovedLocalStaleText = 'برجسته‌سازی حذف شد، اما فضای ذخیره‌ی اسب در این دستگاه پُر است و ممکن است هنوز این‌جا دیده شود.';
    const highlightSaveFailedText = 'فضای ذخیره‌ی اسب در این دستگاه پُر است؛ برجسته‌سازی ذخیره نشد.';
    const noteSaveFailedText = 'فضای ذخیره‌ی اسب در این دستگاه پُر است؛ یادداشت ذخیره نشد.';

    const ereaderHiddenNode = document.querySelector('.ereader-view-hidden');
    if (ereaderHiddenNode && !document.body.classList.contains('reading-mode-active')) {
        ereaderHiddenNode.style.display = 'none';
    }

    const applyThemeClasses = (themeName) => {
        document.body.classList.remove('theme-light', 'theme-sepia', 'theme-night', 'theme-dark');
        const cssClass = themeName === 'dark' ? 'theme-night' : `theme-${themeName}`;
        if (themeName !== 'light') document.body.classList.add(cssClass);

        if (document.body.classList.contains('reading-mode-active')) {
            document.documentElement.setAttribute('data-theme', themeName === 'dark' ? 'dark' : 'light');
        }

        themeBtns.forEach(btn => btn.classList.remove('active-theme'));
        const activeBtn = document.querySelector(`.${themeName}-theme`);
        if (activeBtn) activeBtn.classList.add('active-theme');
    };

    const applyFontSize = (size) => {
        const engine = document.getElementById('ereader-fluid-engine') || storyBody;
        engine.style.setProperty('--ereader-font-size', `${size}rem`);
    };

    const showReadingToast = (msg, duration = 3000) => {
        const toast = document.getElementById('reading-status-toast');
        if (toast) {
            toast.innerText = msg;
            toast.classList.add('show');
            setTimeout(() => toast.classList.remove('show'), duration);
        }
    };

    // Bottom sheets
    /* Settings, contents, search and the notebook are one kind of panel: a
       sheet that slides up from the bottom edge behind a dimmed backdrop.
       Only one is ever open, and while one is, both bars leave the screen --
       that is exactly what lockEreaderBackground() already does for the share
       card and the note editor, so a sheet is no special case. The backdrop
       and Escape are the two ways out, and both put the bars back the way
       they were, because nothing here touches controls-hidden.

       The four bar buttons below still call toggleBarMenu() and
       closeAllBarMenus() by these names, which is why converting the panels
       moved no listener. */
    const sheetBackdrop = document.getElementById('ereader-sheet-backdrop');

    const syncSheetStage = () => {
        const openSheet = document.querySelector('.ereader-sheet.active');
        if (sheetBackdrop) {
            sheetBackdrop.classList.toggle('active', Boolean(openSheet));
            sheetBackdrop.setAttribute('aria-hidden', String(!openSheet));
        }
        if (openSheet) lockEreaderBackground();
        else unlockEreaderBackground();
    };

    const closeAllBarMenus = () => {
        document.querySelectorAll('.ereader-sheet.active').forEach(sheet => {
            sheet.classList.remove('active');
        });
        syncSheetStage();
    };

    const toggleBarMenu = (sheet) => {
        const wasOpen = sheet.classList.contains('active');
        document.querySelectorAll('.ereader-sheet.active').forEach(open => {
            if (open !== sheet) open.classList.remove('active');
        });
        sheet.classList.toggle('active', !wasOpen);
        if (!wasOpen) closeNoteCard();
        syncSheetStage();
    };

    if (gearBtn && settingsMenu) {
        gearBtn.addEventListener('click', (e) => {
            e.stopPropagation();
            toggleBarMenu(settingsMenu);
        });
    }

    if (sheetBackdrop) {
        sheetBackdrop.addEventListener('click', closeAllBarMenus);
    }

    document.addEventListener('keydown', (e) => {
        if (e.key === 'Escape' && document.querySelector('.ereader-sheet.active')) {
            closeAllBarMenus();
        }
    });

    /* The note card. Tapping a note in the text answers with this and nothing
       else: the note's own words and a pencil that opens the editor on them.
       It dims and locks nothing, because the reader is still reading -- which
       is also why a sheet, which does take the screen, sends it away. */
    const noteCard = document.getElementById('ereader-note-card');
    const noteCardText = document.getElementById('ereader-note-card-text');
    const noteCardEditBtn = document.getElementById('ereader-note-card-edit');
    let noteCardHighlightId = null;
    /* Assigned once the refresh helper exists. The card and selection close
       paths are defined before it, and either one may release a deferred
       repaint. */
    let resumeDeferredAnnotationRefresh = () => {};

    /* A note is stored on the mark escaped, because that is how it survives
       being written back into markup. Handing it to a reader -- on the card,
       or into the editor -- has to undo that first, or every trip through the
       editor escapes it once more and the entities pile up. &amp; goes last,
       so a stored "&amp;lt;" comes back as the text "&lt;" and not as "<". */
    const unescapeNote = (raw) => String(raw || '')
        .replace(/&lt;/g, '<')
        .replace(/&gt;/g, '>')
        .replace(/&quot;/g, '"')
        .replace(/&#39;/g, "'")
        .replace(/&nbsp;/g, ' ')
        .replace(/&amp;/g, '&');

    const closeNoteCard = () => {
        if (!noteCard) return;
        noteCard.classList.remove('active');
        noteCard.setAttribute('aria-hidden', 'true');
        noteCardHighlightId = null;
        resumeDeferredAnnotationRefresh();
    };

    const openNoteCard = (hlId) => {
        if (!noteCard || !hlId) return;
        const mark = document.querySelector(`mark.user-note[data-hl-id="${hlId}"]`);
        if (!mark) return;
        noteCardHighlightId = hlId;
        noteCardText.textContent = unescapeNote(mark.getAttribute('data-note'));
        noteCard.setAttribute('aria-hidden', 'false');
        noteCard.classList.add('active');
    };

    if (noteCardEditBtn) {
        noteCardEditBtn.addEventListener('click', (e) => {
            e.stopPropagation();
            const hlId = noteCardHighlightId;
            closeNoteCard();
            if (hlId) openNoteEditorForEdit(hlId);
        });
    }

    document.addEventListener('click', (e) => {
        if (noteCard && noteCard.classList.contains('active') && !noteCard.contains(e.target)) {
            closeNoteCard();
        }
    });

    /* Assigned while a cross-device restore waits on the reader's choice.
       Leaving the reader answers that wait the way the close button does. */
    let dismissSyncModal = () => {};

    // Reading Mode Toggle
    const toggleReadingMode = window.toggleReadingMode = (activate, fromPopState = false) => {
        if (activate) {
            if (landingView) landingView.style.display = 'none';
            if (ereaderHiddenNode) ereaderHiddenNode.style.display = 'block';
            if (!document.documentElement.hasAttribute('data-global-theme')) {
                document.documentElement.setAttribute('data-global-theme', document.documentElement.getAttribute('data-theme') || 'light');
            }
            document.body.classList.add('reading-mode-active');
            document.body.classList.add('controls-hidden');
            safeSetStorage('asb_reading_mode', 'true');

            if (!fromPopState && (!history.state || !history.state.readerMode)) {
                history.pushState({ readerMode: true }, '', window.location.hash || '#reader');
            }

            if (!currentTheme) currentTheme = 'light';
            applyThemeClasses(currentTheme);
            applyFontSize(currentFontSize);
            applyFontFamily(currentFontFamily);

            if (window.asbCloudSync && window.asbCloudSync.pullHighlights) {
                window.asbCloudSync.pullHighlights().then(() => {
                    restoreHighlightsFromStorage();
                });
            } else {
                restoreHighlightsFromStorage();
            }

            if (typeof window.restoreReadingScroll === 'function') {
                setTimeout(() => window.restoreReadingScroll(), 100);
            }

            setTimeout(() => {
                if (window.asbCloudSync && window.asbCloudSync.pullBookmarks) {
                    window.asbCloudSync.pullBookmarks().then(() => {
                        if (typeof window.paintBookmarks === 'function') window.paintBookmarks();
                    });
                } else if (typeof window.paintBookmarks === 'function') {
                    window.paintBookmarks();
                }
            }, 600);

            if (typeof window.initProgressTracker === 'function') {
                setTimeout(window.initProgressTracker, 500);
            }
        } else {
            if (landingView) landingView.style.display = 'block';
            if (ereaderHiddenNode) ereaderHiddenNode.style.display = 'none';
            document.body.classList.remove('reading-mode-active');
            document.body.classList.remove('controls-hidden');
            safeSetStorage('asb_reading_mode', 'false');
            document.body.classList.remove('theme-light', 'theme-sepia', 'theme-night', 'theme-dark');

            if (!fromPopState) {
                history.replaceState(null, '', window.location.pathname + window.location.search);
            }

            const savedGlobalTheme = document.documentElement.getAttribute('data-global-theme');
            if (savedGlobalTheme) {
                document.documentElement.setAttribute('data-theme', savedGlobalTheme);
                document.documentElement.removeAttribute('data-global-theme');
            }

            const engine = document.getElementById('ereader-fluid-engine') || storyBody;
            if (engine) engine.style.removeProperty('--ereader-font-size');

            closeAllBarMenus();
            dismissSyncModal();
            if (tooltip) tooltip.classList.remove('show');

            document.querySelectorAll('.auth-modal-overlay').forEach(modal => {
                modal.classList.remove('active');
            });
            if (typeof window.refreshContinueRow === 'function') {
                setTimeout(window.refreshContinueRow, 500);
            }
        }
    };

    // Progress Bar Seek Functionality
    const progressFooter = document.getElementById('ereader-progress-footer');
    const progressTrack = document.querySelector('.ereader-progress-track');

    if (progressFooter && progressTrack) {
        progressFooter.addEventListener('click', (e) => {
            e.stopPropagation();

            const rect = progressTrack.getBoundingClientRect();
            const clickX = e.clientX - rect.left;

            // Calculate target progress based on RTL layout
            let targetProgress = 1 - (clickX / rect.width);

            // Bound progress strictly between 0 and 1
            targetProgress = Math.max(0, Math.min(1, targetProgress));

            /* Which box moves, and where the text begins inside it, belongs to
               18 -- it is the same arithmetic that paints the fill. Asking that
               file for the position keeps the bar honest: a click at 70% puts
               the reader at 70% of the text and the fill stays where it was,
               instead of jumping back to contradict them a frame later. */
            if (typeof window.scrollToProgress === 'function') {
                window.scrollToProgress(targetProgress);
                if (typeof window.updateProgressUI === 'function') {
                    window.updateProgressUI(null, Math.round(targetProgress * 100));
                }
            }
        });
    }

    /* The reader is where a visitor becomes a member. A guest who presses it gets
   the sign-in dialog instead, and the button says so before they press.

   File 15 creates window.asbSupabase and it loads after this one, so asking
   for the session the moment this file runs always answered "guest". Wait for
   the client to exist, then answer honestly. */
    const asbAuthClient = () => new Promise(resolve => {
        if (window.asbSupabase) return resolve(window.asbSupabase);
        /* Offline the wait below buys nothing -- the SDK cannot arrive -- and
           the caller already has the cached identity to fall back on. */
        if (navigator.onLine === false) return resolve(null);
        let tries = 0;
        const timer = setInterval(() => {
            if (window.asbSupabase || ++tries > 100) {
                clearInterval(timer);
                resolve(window.asbSupabase || null);
            }
        }, 100);
    });

    /* Offline, "no session" is often the SDK's failure to reach the server
       rather than a signed-out reader. The cached identity is enough to let
       them back into a work they already downloaded; 16 still decides
       whether any paid text is actually there. */
    const hasCachedIdentity = () =>
        typeof window.asbCachedSession === 'function' && !!window.asbCachedSession();

    const asbSignedIn = async () => {
        const offline = navigator.onLine === false;
        try {
            const client = await asbAuthClient();
            if (!client) return offline && hasCachedIdentity();
            const { data } = await client.auth.getSession();
            if (data && data.session) return true;
            return offline && hasCachedIdentity();
        } catch (e) { return offline && hasCachedIdentity(); }
    };

    if (readingModeBtns) {
        /* Only a button that carries the two labels is gated. The magazine's
           reader button has none, so it stays open to everyone. */
        const gated = Array.from(readingModeBtns).filter(b => b.dataset.labelGuest);
        const memberIcons = new Map();
        gated.forEach(b => {
            const svg = b.querySelector('svg');
            if (svg) memberIcons.set(b, svg.innerHTML);
        });

        const DOOR_ICON = '<path d="M15 3h4a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2h-4"></path>'
            + '<polyline points="10 17 15 12 10 7"></polyline>'
            + '<line x1="15" y1="12" x2="3" y2="12"></line>';
        const GLASSES_ICON = '<circle cx="5.6" cy="14.6" r="3.2"></circle>'
            + '<circle cx="18.4" cy="14.6" r="3.2"></circle>'
            + '<path d="M8.8 14.6h6.4M2.4 14.6 1.4 10M21.6 14.6 22.6 10"></path>';

        /* Three states, one function: 'guest', 'member', 'owner'. The last
           one painted is remembered, because owner is the only state that
           cannot be worked out again from the session alone. */
        let readBtnState = 'guest';
        const paintReadBtns = window.asbSetReadButtonState = (state) => {
            /* A bought work has its buy button disabled by the premium
               machinery; from that moment "member" is no longer the truth,
               whatever a later session refresh asks for. */
            if (state === 'member' && document.querySelector('.engagement-actions [data-pl-buy]:disabled')) {
                state = 'owner';
            }
            readBtnState = state;
            gated.forEach(btn => {
                /* The block around the reading buttons decides which of them
                   to show; it learns the state the same way the buttons do,
                   so the markup never has to guess between member and owner. */
                const actions = btn.closest('.engagement-actions');
                if (actions) actions.dataset.readState = state;
                const text = state === 'guest' ? btn.dataset.labelGuest
                    : state === 'owner' ? (btn.dataset.labelOwner || 'مطالعه')
                        : btn.dataset.labelMember;
                if (!text || !btn.lastChild) return;
                btn.lastChild.textContent = ' ' + text + ' ';
                btn.setAttribute('aria-label', text);
                btn.classList.toggle('is-guest', state === 'guest');
                const svg = btn.querySelector('svg');
                if (!svg) return;
                svg.innerHTML = state === 'guest' ? DOOR_ICON
                    : state === 'owner' ? GLASSES_ICON
                        : (memberIcons.get(btn) || svg.innerHTML);
            });
        };

        readingModeBtns.forEach(btn => btn.addEventListener('click', async () => {
            if (!btn.dataset.labelGuest) return toggleReadingMode(true);
            if (await asbSignedIn()) return toggleReadingMode(true);
            if (typeof window.asbOpenLoginModal === 'function') return window.asbOpenLoginModal();
            const m = document.getElementById('auth-modal-overlay');
            if (m) { m.setAttribute('aria-hidden', 'false'); m.classList.add('active'); document.body.classList.add('asb-modal-lock'); }
        }));

        /* The premium machinery marks a bought work by disabling the buy
           button, and that happens after this engine has already painted
           "member". A disabled buy is the one readable sign of ownership
           here, so the reading button must switch to the owner's words the
           moment it appears rather than wait for the paid text to load. */
        const buy = document.querySelector('.engagement-actions [data-pl-buy]');
        if (buy) {
            const paintOwned = () => {
                if (buy.disabled && readBtnState !== 'owner') paintReadBtns('owner');
            };
            new MutationObserver(paintOwned).observe(buy, { attributes: true, attributeFilter: ['disabled'] });
            paintOwned();
        }

        /* Paint once when the answer arrives, and again whenever the visitor
           signs in or out without reloading. */
        (async () => {
            /* asbAuthClient waits for the Supabase library by polling every
               tenth of a second, so this answer can arrive a second late --
               well after 16 has fetched the first chunk of paid text and
               already said 'owner'. Repainting blindly at that point told a
               reader who owns the work to go and buy it. Owner is decided by
               the text arriving and nothing here may take it back; the same
               guard already stands below, on the token-refresh path. */
            const signedIn = await asbSignedIn();
            if (readBtnState !== 'owner') paintReadBtns(signedIn ? 'member' : 'guest');
            const client = await asbAuthClient();
            if (client) client.auth.onAuthStateChange((_e, session) => {
                if (!session) {
                    if (navigator.onLine === false && hasCachedIdentity()) return;
                    return paintReadBtns('guest');
                }
                /* Supabase renews a token roughly once an hour, and every
                   renewal arrives here. Repainting 'member' at that moment
                   turned a buyer's button back into a buy button while they
                   were reading the thing they had already paid for. Once the
                   text has arrived, owner is the truth and outlives refreshes. */
                if (readBtnState === 'owner') return;
                paintReadBtns('member');
            });
        })();
    }
    if (exitReadingBtn) exitReadingBtn.addEventListener('click', () => toggleReadingMode(false));

    setTimeout(async () => {
        const urlHash = window.location.hash;
        const hasParagraphHash = urlHash && urlHash.startsWith('#p-');
        const forceReaderMode = urlHash === '#reader';

        /* Reading mode exists only on pages the build gave it to. The enter
           button is rendered exactly when the frontmatter allowed a reader
           for this work, so it is the honest witness: a "#reader" pasted
           onto a magazine piece or a single flash fiction -- pages that
           were never shaped for the reader -- must not pry it open there.
           The stale hash is wiped so a refresh does not fight about it. */
        if (!document.getElementById('enter-reading-mode')) {
            if (forceReaderMode) history.replaceState(null, '', window.location.pathname + window.location.search);
            return;
        }

        /* The hash is a second door into the reader. It has to answer to the
           same gate the button does, or #reader would hand the reader to a guest. */
        const wantsReader = safeGetStorage('asb_reading_mode') === 'true'
            || hasParagraphHash || forceReaderMode;
        if (wantsReader && !(await asbSignedIn())) {
            history.replaceState(null, '', window.location.pathname + window.location.search);
            return;
        }

        if (safeGetStorage('asb_reading_mode') === 'true' || hasParagraphHash || forceReaderMode) {
            toggleReadingMode(true, false);

            if (hasParagraphHash) {
                const scrollToParagraph = (retries = 5) => {
                    const targetElement = document.querySelector(urlHash);
                    const scroller = document.getElementById('content-teaser');

                    if (targetElement && scroller) {
                        scroller.scrollTo({ top: targetElement.offsetTop - 40, behavior: 'smooth' });
                        targetElement.style.transition = 'background-color 0.8s ease';
                        targetElement.style.backgroundColor = 'rgba(212, 154, 0, 0.25)';
                        setTimeout(() => { targetElement.style.backgroundColor = 'transparent'; }, 2000);
                    } else if (retries > 0) {
                        setTimeout(() => scrollToParagraph(retries - 1), 400);
                    }
                };
                setTimeout(() => scrollToParagraph(), 300);
            }
        }
    }, 250);

    window.addEventListener('popstate', (e) => {
        if (document.body.classList.contains('reading-mode-active')) {
            const hash = window.location.hash;
            if (hash && (hash.startsWith('#fn') || hash.startsWith('#ref') || hash.startsWith('#p-'))) {
                return;
            }
            toggleReadingMode(false, true);
        }
    });

    // Theme & Font Listeners
    if (themeBtns) {
        themeBtns.forEach(btn => {
            btn.addEventListener('click', () => {
                if (!document.body.classList.contains('reading-mode-active')) return;
                currentTheme = btn.getAttribute('data-theme');
                safeSetStorage('asb_reading_theme', currentTheme);
                applyThemeClasses(currentTheme);
            });
        });
    }

    const handleFontResize = (newSize) => {
        const scroller = document.getElementById('content-teaser');
        let scrollRatio = 0;

        if (scroller && scroller.scrollHeight > 0) {
            scrollRatio = scroller.scrollTop / scroller.scrollHeight;
        }

        currentFontSize = parseFloat(newSize.toFixed(2));
        safeSetStorage('asb_font_size', currentFontSize);
        applyFontSize(currentFontSize);
        if (window.asbReadingPrefs) window.asbReadingPrefs.push();

        if (scroller) {
            setTimeout(() => {
                const targetScroll = scrollRatio * scroller.scrollHeight;
                scroller.scrollTo({ top: targetScroll, behavior: 'instant' });
                if (typeof window.updateEreaderPagination === 'function') window.updateEreaderPagination();
            }, 50);
        }
    };

    if (fontIncBtn && fontDecBtn) {
        fontIncBtn.addEventListener('click', () => {
            if (!document.body.classList.contains('reading-mode-active')) return;
            if (currentFontSize < 1.8) handleFontResize(currentFontSize + 0.1);
        });
        fontDecBtn.addEventListener('click', () => {
            if (!document.body.classList.contains('reading-mode-active')) return;
            if (currentFontSize > 0.9) handleFontResize(currentFontSize - 0.1);
        });
    }

    const FONT_FAMILY_MAP = {
        vazirmatn: "'Vazirmatn', var(--font-primary)",
        arad: "'Arad', var(--font-primary)",
        lotus: "'Lotus', var(--font-primary)",
        nazanin: "'Nazanin', var(--font-primary)"
    };

    function applyFontFamily(fontKey) {
        const key = FONT_FAMILY_MAP[fontKey] ? fontKey : 'vazirmatn';
        const fontStack = FONT_FAMILY_MAP[key];
        document.documentElement.style.setProperty('--ereader-font-family', fontStack);
        // Lotus and Nazanin have lighter strokes and read optically smaller,
        // so the stylesheet gives each family its own size and leading.
        document.body.setAttribute('data-reading-font', key);
        document.querySelectorAll('.font-family-btn').forEach(btn => {
            btn.classList.toggle('active-font', btn.getAttribute('data-font') === fontKey);
        });
    }

    document.querySelectorAll('.font-family-btn').forEach(btn => {
        btn.addEventListener('click', () => {
            if (!document.body.classList.contains('reading-mode-active')) return;
            currentFontFamily = btn.getAttribute('data-font');
            safeSetStorage('asb_reading_font', currentFontFamily);
            applyFontFamily(currentFontFamily);
            // Carry the choice to the account, so the next device opens
            // on the same face.
            if (window.asbReadingPrefs) window.asbReadingPrefs.push();
        });
    });

    // Vertical Scroll Engine & Progress Tracker
    const eReaderContainer = document.getElementById('content-teaser');
    const progressFill = document.getElementById('ereader-progress-fill');
    const progressText = document.getElementById('ereader-progress-text');

    if (eReaderContainer) {

        // Toggle immersive mode on tap
        eReaderContainer.addEventListener('click', (e) => {
            if (!document.body.classList.contains('reading-mode-active')) return;

            // Ignore clicks on interactive elements
            if (e.target.closest('button') || e.target.closest('mark') || e.target.closest('a') ||
                e.target.closest('.ereader-settings-wrapper') ||
                e.target.closest('.text-selection-tooltip') ||
                e.target.closest('.auth-modal-box') ||
                e.target.closest('.paywall-overlay')) return;

            // Ignore if a passage is currently chosen. On a phone the browser
            // holds no selection of ours, so this has to ask the reader's own
            // layer rather than the browser.
            if (window.asbReaderHasSelection && window.asbReaderHasSelection()) return;

            document.body.classList.toggle('controls-hidden');
        });

        // Intercept footnote clicks for smooth scrolling inside E-Reader
        eReaderContainer.addEventListener('click', (e) => {
            const link = e.target.closest('a');
            if (!link) return;

            const href = link.getAttribute('href');
            if (href && href.startsWith('#')) {
                const targetEl = document.querySelector(href);
                if (targetEl && document.body.classList.contains('reading-mode-active')) {
                    e.preventDefault();
                    eReaderContainer.scrollTo({ top: targetEl.offsetTop - 60, behavior: 'smooth' });
                    targetEl.style.transition = 'background-color 0.8s ease';
                    targetEl.style.backgroundColor = 'rgba(212, 154, 0, 0.25)';
                    setTimeout(() => { targetEl.style.backgroundColor = 'transparent'; }, 2000);
                }
            }
        });

        // Restore scroll position intelligently (Cross-Device Sync)
        const syncModal = document.getElementById('cross-device-sync-modal');
        const syncDbBtn = document.getElementById('btn-sync-db');
        const syncLocalBtn = document.getElementById('btn-sync-local');
        const syncCloseBtn = document.getElementById('close-sync-modal');
        let pendingSyncChoice = null;
        let syncModalFocus = null;

        const closeSyncModalChrome = () => {
            if (!syncModal) return;
            syncModal.classList.remove('active');
            syncModal.setAttribute('aria-hidden', 'true');
            document.body.classList.remove('asb-modal-lock');
            if (syncModalFocus && typeof syncModalFocus.focus === 'function') {
                syncModalFocus.focus();
            }
            syncModalFocus = null;
        };

        /* The one way out of the choice. A dismissal keeps the reader exactly
           where they are: no scroll, no write, and no record from the observer
           until they move the page themselves. */
        const settleSyncChoice = (choice) => {
            const pending = pendingSyncChoice;
            if (!pending) return;
            pendingSyncChoice = null;
            closeSyncModalChrome();

            const store = window.asbProgressStore;
            if (choice === 'dismiss' || !store) {
                window.isRestoringScroll = false;
                if (store) store.blockRecordUntilScroll();
                pending.resolve('dismiss');
                return;
            }
            /* The choice was made for the reader who opened the page. If the
               identity changed while the modal stood, neither answer belongs
               to whoever is here now. */
            if (store.userId() !== pending.uid) {
                window.isRestoringScroll = false;
                pending.resolve('dismiss');
                return;
            }
            if (choice === 'cloud') {
                const when = Date.parse(pending.cloudRow.updated_at || '') || 0;
                store.write(pending.slug, pending.cloudRow.paragraph_id, when);
                applyScrollToTarget(pending.cloudRow.paragraph_id, 'cloud', pending.uid);
            } else {
                store.write(pending.slug, pending.localId, Date.now());
                applyScrollToTarget(pending.localId, 'local', pending.uid);
            }
            pending.resolve(choice);
        };

        if (syncCloseBtn) syncCloseBtn.addEventListener('click', () => settleSyncChoice('dismiss'));
        if (syncDbBtn) syncDbBtn.addEventListener('click', () => settleSyncChoice('cloud'));
        if (syncLocalBtn) syncLocalBtn.addEventListener('click', () => settleSyncChoice('local'));

        document.addEventListener('keydown', (e) => {
            if (e.key === 'Escape' && pendingSyncChoice) settleSyncChoice('dismiss');
        });

        dismissSyncModal = () => {
            if (pendingSyncChoice) settleSyncChoice('dismiss');
        };

        const openSyncModal = (pending) => {
            pendingSyncChoice = pending;
            if (!syncModal) {
                settleSyncChoice('dismiss');
                return;
            }
            syncModalFocus = document.activeElement;
            syncModal.classList.add('active');
            syncModal.setAttribute('aria-hidden', 'false');
            document.body.classList.add('asb-modal-lock');
            setTimeout(() => {
                if (pendingSyncChoice === pending && syncDbBtn) syncDbBtn.focus();
            }, 50);
        };

        window.restoreReadingScroll = async () => {
            const urlHash = window.location.hash;
            const isParagraphHash = urlHash && urlHash.startsWith('#p-');

            if (isParagraphHash) {
                window.isRestoringScroll = false;
                return;
            }

            window.isRestoringScroll = true;

            /* The reader the page already knows is the only one whose position
               may be restored; a browser with no cached identity has no
               namespace and no restore at all. */
            const store = window.asbProgressStore;
            const uid = store ? store.userId() : null;
            if (!store || !uid) {
                window.isRestoringScroll = false;
                return;
            }

            const pathStr = typeof currentPath !== 'undefined' ? currentPath : window.location.pathname;
            const cleanSlug = pathStr.replace(/^\/|\/$/g, '').split('/').pop();
            if (!cleanSlug) {
                window.isRestoringScroll = false;
                return;
            }

            const localId = store.readPosition(cleanSlug);
            const localTime = store.readTime(cleanSlug);
            let cloudRow = null;
            let cacheRow = null;

            if (window.navigator && window.navigator.onLine === false) {
                /* No socket, no query: the cached copy of the cloud row is the
                   newest answer this device has, and asking a dead line would
                   only hold the reader at the top until it timed out. */
                cacheRow = store.cache.get(uid, cleanSlug);
            } else if (window.asbSupabase) {
                /* A query that never answers must not strand the reader at the
                   cover. Three seconds is the ceiling the library already puts
                   on its own fetch; past it the cache answers, and the late
                   reply is not allowed to reopen a decision already made. */
                const answer = await Promise.race([
                    (async () => {
                        try {
                            let session = null;
                            try {
                                ({ data: { session } } = await window.asbSupabase.auth.getSession());
                            } catch (e) { }
                            if (!session) return { kind: 'no-session' };
                            /* A second tab may have signed in as somebody else.
                               Its row is not this page's news; the cache of the
                               reader this page is open as answers instead. */
                            if (String(session.user.id) !== uid) return { kind: 'no-session' };
                            const { data, error } = await window.asbSupabase
                                .from('reading_progress')
                                .select('content_slug, chunk_key, paragraph_id, percentage, is_completed, updated_at')
                                .eq('user_id', session.user.id)
                                .eq('content_slug', cleanSlug)
                                .maybeSingle();
                            if (error) return { kind: 'error' };
                            return { kind: 'row', row: data || null };
                        } catch (e) {
                            return { kind: 'error' };
                        }
                    })(),
                    new Promise((resolve) => setTimeout(() => resolve({ kind: 'timeout' }), 3000))
                ]);

                if (answer.kind === 'row') {
                    if (answer.row && answer.row.paragraph_id) {
                        cloudRow = answer.row;
                        store.cache.put(uid, answer.row);
                    } else {
                        /* A clean "no row" is an answer: the cached copy is
                           stale and must not be adopted later. */
                        store.cache.delete(uid, cleanSlug);
                    }
                } else {
                    cacheRow = store.cache.get(uid, cleanSlug);
                }
            } else {
                cacheRow = store.cache.get(uid, cleanSlug);
            }

            const plan = store.planRestore({ localId, localTime, cloudRow, cacheRow });

            if (plan.writeLocalAt !== null && plan.targetId) {
                store.write(cleanSlug, plan.targetId, plan.writeLocalAt);
            }

            if (plan.showModal && plan.cloudRow) {
                await new Promise((resolve) => {
                    openSyncModal({
                        slug: cleanSlug,
                        localId,
                        cloudRow: plan.cloudRow,
                        uid,
                        resolve
                    });
                });
                return;
            }

            applyScrollToTarget(plan.targetId, plan.source, uid);
        };

        function applyScrollToTarget(pId, source, uid) {
            if (!pId) {
                window.isRestoringScroll = false;
                return;
            }
            let attempts = 0;

            const tryScroll = () => {
                const targetEl = document.getElementById(pId);

                if (targetEl && eReaderContainer) {
                    requestAnimationFrame(() => {
                        /* offsetTop is measured from whatever ancestor is
                           positioned, which is not the scroll box, so the
                           reader landed a paragraph or two short of the
                           saved sentence. Distance travelled is asked of
                           the two rectangles instead. */
                        const inside = eReaderContainer.getBoundingClientRect().top;
                        const top = eReaderContainer.scrollTop
                            + (targetEl.getBoundingClientRect().top - inside) - 40;
                        eReaderContainer.scrollTo({
                            top: Math.max(0, top),
                            behavior: 'auto'
                        });

                        let currentPct = 0;
                        if (typeof window.updateProgressUI === 'function') {
                            currentPct = window.updateProgressUI(targetEl);
                        }

                        // Unlock the Progress Tracker after successful scroll
                        setTimeout(() => {
                            window.isRestoringScroll = false;

                            /* Only this device's own position is news to the
                               cloud. A row that came from the cloud or from its
                               cache is already there; writing it back would
                               stamp a fresh timestamp for no reason. */
                            const store = window.asbProgressStore;
                            const sameReader = !!store && !!uid && store.userId() === uid;
                            /* Measured again now, once the scroll has truly
                               landed: measured the instant after scrollTo, in
                               the Android app the box had not moved yet, the
                               share read 0 and a work at ۷۹٪ was saved as ۰٪.
                               A place past the first paragraph is never 0. */
                            if (typeof window.updateProgressUI === 'function') {
                                currentPct = window.updateProgressUI(targetEl);
                            }
                            const paras = typeof window.getStoryParagraphs === 'function' ? window.getStoryParagraphs() : [];
                            const atStart = !paras.length || paras[0] === targetEl;
                            if (source === 'local' && sameReader && (currentPct > 0 || atStart)
                                && typeof window.syncProgressToDB === 'function') {
                                window.syncProgressToDB(currentPct, pId);
                            }
                        }, 1000);
                    });
                } else if (attempts < 10) {
                    attempts++;
                    const isPremiumStory = document.getElementById('premium-content-container');
                    if (isPremiumStory && typeof window.loadNextChunk === 'function' && !window.hasReachedEnd) {
                        window.loadNextChunk();
                    }
                    setTimeout(tryScroll, 500);
                } else {
                    window.isRestoringScroll = false;
                }
            };

            setTimeout(tryScroll, 400);
        }
    }

    // E-Reader Note & Highlight Core
    const getOffsetsRelativeTo = (parentNode, range) => {
        const preSelectionRange = range.cloneRange();
        preSelectionRange.selectNodeContents(parentNode);
        preSelectionRange.setEnd(range.startContainer, range.startOffset);
        const start = preSelectionRange.toString().length;
        return {
            start: start,
            end: start + range.toString().length
        };
    };

    const generateUUID = () => {
        if (crypto && crypto.randomUUID) return crypto.randomUUID();
        return 'xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx'.replace(/[xy]/g, function (c) {
            var r = Math.random() * 16 | 0, v = c == 'x' ? r : (r & 0x3 | 0x8);
            return v.toString(16);
        });
    };

    // One highlight, one element.
    //
    // The old version wrapped every text node in its own <mark>, so a run
    // that crossed a footnote marker or an italic word came out as several
    // separate marks. The background of an inline box is painted over its
    // own text box, not over the line, so those separate marks -- especially
    // the small raised one around a footnote number -- painted bands of
    // different heights with gaps between them. That was the broken stripe.
    //
    // Wrapping the whole run in a single <mark> paints one continuous band
    // at the line's own height. Whatever sits inside it, footnote marker
    // included, simply rides on top of that band.
    const applyHighlightByOffsets = (parentNode, start, end, className, noteData = null, existingId = null) => {
        const hlId = existingId || generateUUID();
        if (!(end > start)) return hlId;

        const walker = document.createTreeWalker(parentNode, NodeFilter.SHOW_TEXT, null, false);
        let charCount = 0;
        let startNode = null, startOffset = 0, endNode = null, endOffset = 0;

        let node;
        while ((node = walker.nextNode())) {
            const length = node.nodeValue.length;
            const nodeStart = charCount;
            const nodeEnd = charCount + length;

            if (startNode === null && nodeEnd > start) {
                startNode = node;
                startOffset = Math.max(0, start - nodeStart);
            }
            if (startNode !== null && nodeEnd >= end) {
                endNode = node;
                endOffset = Math.max(0, Math.min(length, end - nodeStart));
                break;
            }
            charCount = nodeEnd;
        }

        if (!startNode) return hlId;
        if (!endNode) {
            endNode = startNode;
            endOffset = startNode.nodeValue.length;
        }

        const range = document.createRange();
        try {
            range.setStart(startNode, Math.min(startOffset, startNode.nodeValue.length));
            range.setEnd(endNode, Math.min(endOffset, endNode.nodeValue.length));
        } catch (e) {
            return hlId;
        }
        if (range.collapsed) return hlId;

        const mark = document.createElement('mark');
        mark.className = className;
        mark.setAttribute('data-hl-id', hlId);
        if (className.includes('user-note')) {
            if (noteData) mark.setAttribute('data-note', noteData);
        }

        try {
            // Works when both ends sit in the same parent.
            range.surroundContents(mark);
        } catch (e) {
            // The run starts or ends inside another element, so lift the
            // contents out and put them back inside the mark instead.
            try {
                mark.appendChild(range.extractContents());
                range.insertNode(mark);
            } catch (err) {
                return hlId;
            }
        }

        // A footnote link caught inside a highlight must still answer a tap,
        // and must not open the colour menu that belongs to the mark.
        mark.querySelectorAll('sup a, a.footnote-ref').forEach(link => {
            link.addEventListener('click', ev => ev.stopPropagation());
        });

        parentNode.normalize();
        return hlId;
    };

    const applyHighlightToSelection = (range, className, noteData = null) => {
        const hlId = generateUUID();
        const paragraphs = document.querySelectorAll('[id^="p-"]');
        let applied = false;

        paragraphs.forEach(p => {
            if (range.intersectsNode(p)) {
                try {
                    const pRange = document.createRange();
                    pRange.selectNodeContents(p);

                    const intersection = document.createRange();
                    intersection.setStart(
                        range.compareBoundaryPoints(Range.START_TO_START, pRange) > 0 ? range.startContainer : pRange.startContainer,
                        range.compareBoundaryPoints(Range.START_TO_START, pRange) > 0 ? range.startOffset : pRange.startOffset
                    );
                    intersection.setEnd(
                        range.compareBoundaryPoints(Range.END_TO_END, pRange) < 0 ? range.endContainer : pRange.endContainer,
                        range.compareBoundaryPoints(Range.END_TO_END, pRange) < 0 ? range.endOffset : pRange.endOffset
                    );

                    if (!intersection.collapsed) {
                        const offsets = getOffsetsRelativeTo(p, intersection);
                        applyHighlightByOffsets(p, offsets.start, offsets.end, className, noteData, hlId);
                        applied = true;
                    }
                } catch (e) {
                    console.error('Highlight intersection error:', e);
                }
            }
        });

        const localWritten = applied ? saveHighlightsToStorage() : false;
        return { hlId, applied, localWritten };
    };

    const saveHighlightsToStorage = () => {
        const marks = storyBody.querySelectorAll('mark.asb-highlight, mark.user-note');
        const groups = {};

        marks.forEach(m => {
            const hlId = m.getAttribute('data-hl-id');
            if (!hlId) return;

            if (!groups[hlId]) {
                const parentBlock = m.closest('[id^="p-"]');
                if (!parentBlock) return;

                let colorClass = 'ochre';
                if (m.classList.contains('hl-red') || m.classList.contains('note-red')) colorClass = 'red';
                if (m.classList.contains('hl-blue') || m.classList.contains('note-blue')) colorClass = 'blue';
                if (m.classList.contains('note-pink')) colorClass = 'pink';

                groups[hlId] = {
                    id: hlId,
                    paragraphId: parentBlock.id,
                    color: colorClass,
                    isNote: m.classList.contains('user-note'),
                    noteData: m.getAttribute('data-note') || null,
                    nodes: []
                };
            }
            groups[hlId].nodes.push(m);
        });

        const data = Object.values(groups).map(group => {
            const parentBlock = document.getElementById(group.paragraphId);
            if (!parentBlock) return null;

            const firstNode = group.nodes[0];
            const rangeStart = document.createRange();
            rangeStart.selectNodeContents(parentBlock);
            rangeStart.setEndBefore(firstNode);
            const startOffset = rangeStart.toString().length;

            const lastNode = group.nodes[group.nodes.length - 1];
            const rangeEnd = document.createRange();
            rangeEnd.selectNodeContents(parentBlock);
            rangeEnd.setEndAfter(lastNode);
            const endOffset = rangeEnd.toString().length;

            // The stored text is what the notebook shows, so the footnote
            // numbers caught inside the highlight are stripped from it. The
            // offsets above are measured on the live DOM and still count
            // them, so nothing shifts.
            /* A highlight that runs over two paragraphs is two marks, and
               joined with nothing the notebook read «…کاملاً.»بابایش گفت»: the
               closing quote welded to the next paragraph. Marks in different
               paragraphs are joined with a space. */
            const selectedText = group.nodes.map((n, i) => {
                const clone = n.cloneNode(true);
                clone.querySelectorAll('sup').forEach(sup => sup.remove());
                const prev = i ? group.nodes[i - 1].closest('[id^="p-"]') : null;
                const gap = prev && prev !== n.closest('[id^="p-"]') ? ' ' : '';
                return gap + clone.textContent;
            }).join('');

            return {
                id: group.id,
                paragraphId: group.paragraphId,
                startOffset: startOffset,
                endOffset: endOffset,
                text: selectedText,
                color: group.color,
                isNote: group.isNote,
                noteData: group.noteData
            };
        }).filter(item => item !== null);

        /* The painted page is not the whole work: chunks that never entered
           the DOM must survive a save made in this tab. */
        let stored = [];
        try { stored = JSON.parse(safeGetStorage(highlightsKey) || '[]'); } catch (e) { stored = []; }
        const merged = window.asbAnnotationMerge
            ? window.asbAnnotationMerge.mergeRenderedAnnotations(stored, data)
            : data;
        const localWritten = safeSetStorage(highlightsKey, JSON.stringify(merged));
        if (window.asbAnnotationDeletion) window.asbAnnotationDeletion.ensureOwner(highlightsKey);

        if (window.asbCloudSync && window.asbCloudSync.pushHighlights) {
            window.asbCloudSync.pushHighlights(merged);
        }
        return localWritten;
    };

    /* Deletion is a fact about the stored record, not about what is on screen.
       A note can be removed while its paragraph sits in a chunk that was never
       painted, and rebuilding the list from the marks in the DOM -- the way
       saveHighlightsToStorage does -- would take every other off-screen
       annotation down with it. */
    const forgetHighlight = (hlId) => {
        const deletion = window.asbAnnotationDeletion;
        if (!deletion) return false;

        let saved = [];
        try { saved = JSON.parse(safeGetStorage(highlightsKey) || '[]'); } catch (e) { saved = []; }

        deletion.ensureOwner(highlightsKey);
        /* A non-UUID mark only exists in local storage, so a failed recovery
           snapshot must not block removing it. */
        const localOnly = typeof deletion.isUuid === 'function' && !deletion.isUuid(hlId);
        if (!localOnly) {
            const snapshotResult = deletion.snapshot(highlightsKey, 'before reader annotation deletion');
            if (snapshotResult === 'failed') return false;
        }
        const queued = deletion.queueDeletion({ readerKey: highlightsKey, id: hlId });
        if (!queued || !queued.ok) return false;

        const remaining = window.asbAnnotationMerge
            ? window.asbAnnotationMerge.removeAnnotationById(saved, hlId)
            : saved.filter(item => item.id !== hlId);
        const localWritten = deletion.writeAnnotations(highlightsKey, remaining);
        if (!localWritten) showReadingToast(highlightRemovedLocalStaleText, 3000);

        if (window.asbCloudSync && window.asbCloudSync.pushHighlights) {
            window.asbCloudSync.pushHighlights(remaining);
        }
        return { ok: true, localWritten };
    };

    const clearAllHighlightsFromDOM = () => {
        const marks = storyBody.querySelectorAll('mark.asb-highlight, mark.user-note');
        marks.forEach(m => {
            const parent = m.parentNode;
            if (parent) {
                while (m.firstChild) {
                    parent.insertBefore(m.firstChild, m);
                }
                parent.removeChild(m);
                parent.normalize();
            }
        });
    };

    const restoreHighlightsFromStorage = () => {
        clearAllHighlightsFromDOM();

        let savedData = [];
        try {
            savedData = JSON.parse(safeGetStorage(highlightsKey) || '[]');
        } catch (e) { return; }
        /* A queued deletion whose local write failed must not be painted back
           from the stale stored list. */
        if (window.asbAnnotationDeletion
            && typeof window.asbAnnotationDeletion.withoutPendingAnnotations === 'function') {
            savedData = window.asbAnnotationDeletion.withoutPendingAnnotations(highlightsKey, savedData);
        }
        if (!savedData.length) return;

        savedData.sort((a, b) => b.startOffset - a.startOffset);

        savedData.forEach(item => {
            if (!item.paragraphId || item.startOffset === undefined) return;
            const scope = document.getElementById(item.paragraphId);
            if (!scope) return;

            let color = item.color || 'ochre';
            if (color === 'hl-ochre') color = 'ochre';

            let className = item.isNote ? `user-note note-${color}` : `asb-highlight hl-${color}`;

            let finalStart = item.startOffset;
            let finalEnd = item.endOffset;

            applyHighlightByOffsets(scope, finalStart, finalEnd, className, item.noteData, item.id);
        });
    };

    // Modal Background Lock Helpers
    const lockEreaderBackground = () => {
        document.body.classList.add('ereader-overlay-open');
        document.body.classList.add('asb-modal-lock');
        const scrollRoot = document.getElementById('content-teaser');
        if (scrollRoot) scrollRoot.style.overflow = 'hidden';
    };
    const unlockEreaderBackground = () => {
        document.body.classList.remove('ereader-overlay-open');
        document.body.classList.remove('asb-modal-lock');
        const scrollRoot = document.getElementById('content-teaser');
        if (scrollRoot) scrollRoot.style.overflow = '';
    };

    /* Where the reader's selection comes from.

       On a desktop the browser's own selection is fine: dragging with a mouse
       raises no menu of its own. On a phone it is not. A long press hands the
       text to Android or iOS, which puts its own bar on the screen, and there
       is no way to keep their selection and refuse their bar -- the two are one
       feature. So on a touch screen the reader makes its own selection, and
       this is the only place in the file that knows the difference.

       Everything downstream reads activeSelectionRange, a plain Range, and
       cannot tell which one made it. */
    const usesTouchSelection = ASB_TOUCH_LIKE;

    let activeSelectionRange = null;

    const showSelectionTooltip = () => {
        if (!tooltip) return;
        tooltip.style.position = '';
        tooltip.style.top = '';
        tooltip.style.left = '';
        tooltip.classList.add('mobile-bottom-bar');
        tooltip.classList.add('show');
    };

    const hideSelectionTooltip = () => {
        if (!tooltip) return;
        tooltip.classList.remove('show');
        tooltip.classList.remove('mobile-bottom-bar');
        tooltip.classList.remove('is-floating');
        tooltip.style.top = '';
        tooltip.style.left = '';
    };

    /* Pinned to the foot of the screen, the bar sat on top of the next
       paragraph and the reader lost the lines they were about to choose. It
       rides above the passage now, the way the platform's own bar does, and
       drops below it when the passage starts too near the top to leave room.
       Called again on every scroll, because the rectangles it is measured
       against are viewport coordinates. */
    const TOOLBAR_GAP = 14;
    window.asbPlaceReaderTooltip = (rects) => {
        if (!tooltip || !rects || !rects.length) return;
        tooltip.classList.remove('mobile-bottom-bar');
        tooltip.classList.add('is-floating', 'show');

        const box = tooltip.getBoundingClientRect();
        const vw = document.documentElement.clientWidth;
        const vh = document.documentElement.clientHeight;
        const first = rects[0];
        const last = rects[rects.length - 1];

        let left = 0;
        for (const r of rects) left += r.left + r.width / 2;
        left = left / rects.length;
        const half = box.width / 2;
        left = Math.max(half + 8, Math.min(vw - half - 8, left));

        /* Above the passage by preference. Below it when there is no room,
           and far enough below to clear the grip hanging off the last line. */
        let top = first.top - box.height - TOOLBAR_GAP;
        if (top < 8) top = Math.min(vh - box.height - 8, last.bottom + TOOLBAR_GAP + 24);
        top = Math.max(8, top);

        tooltip.style.left = left + 'px';
        tooltip.style.top = top + 'px';
    };

    window.asbHideReaderTooltipWhileDragging = () => {
        if (tooltip) tooltip.classList.remove('show');
    };

    /* One way out, used by every action that finishes with the selection.
       On a desktop it drops the browser's selection; on a phone there is no
       browser selection to drop, so it tells the touch engine to pack up
       instead. Calling removeAllRanges directly, as the buttons used to, did
       nothing at all on a phone and left the painted selection on screen. */
    const clearReaderSelection = () => {
        activeSelectionRange = null;
        hideSelectionTooltip();
        if (usesTouchSelection) {
            if (window.asbTouchSelection) window.asbTouchSelection.clear();
        } else {
            const sel = window.getSelection();
            if (sel) sel.removeAllRanges();
        }
        resumeDeferredAnnotationRefresh();
    };

    /* The floating toolbar -- highlight, note, bookmark and above all the
       share card -- belongs to the work's own text. The title block, the
       about box, the footnotes and the bibliography share the page and are
       just as selectable, but turning them into a quotable image is nonsense.
       Both selection doors (the desktop selectionchange below and the touch
       engine's asbSetReaderRange) reject anything outside the story body or
       inside one of these appendages. The block list mirrors the TOC's
       NOT_CONTENT, so the two can never drift apart by accident. */
    const SELECTION_BLOCKED = '.footnote, .sources-container, .story-support-box,'
        + ' .prelaunch, .comments-section, .story-nav, .story-tags-section';
    const selectionAllowed = (node) => {
        const target = node && node.nodeType === Node.TEXT_NODE ? node.parentElement : node;
        if (!target) return false;
        const root = document.getElementById('story-content-container') || storyBody;
        if (!root || !root.contains(target)) return false;
        return !target.closest(SELECTION_BLOCKED);
    };

    /* The touch engine hands its range in here. It is the same door
       selectionchange uses on a desktop, so both arrive in the same state. */
    window.asbSetReaderRange = (range) => {
        if (!range || range.collapsed || !selectionAllowed(range.startContainer)) {
            activeSelectionRange = null;
            hideSelectionTooltip();
            return;
        }
        activeSelectionRange = range.cloneRange();
        if (usesTouchSelection) {
            /* The layer places it against the passage a moment later, once it
               has the rectangles. Only the class is set here, so the bar never
               flashes at the foot of the screen on its way up. */
            tooltip && tooltip.classList.add('is-floating');
        } else {
            showSelectionTooltip();
        }
    };

    /* Asked by the tap-to-hide-the-chrome handler, which must not fire while
       the reader is in the middle of choosing a passage. */
    window.asbReaderHasSelection = () => {
        if (activeSelectionRange && !activeSelectionRange.collapsed) return true;
        const sel = window.getSelection();
        return !!(sel && sel.toString().trim().length > 0);
    };

    if (tooltip && !usesTouchSelection) {
        /* The floating placement, shared with the touch engine: the bar rides
           above the passage instead of pinning itself to the foot of the
           screen. Re-run on every scroll, because rectangles speak in
           viewport coordinates and the passage moves under the glass. */
        const placeFloatingTooltip = (force) => {
            if (!activeSelectionRange || activeSelectionRange.collapsed) return;
            /* force is for the moment the selection is born: the bar does not
               carry "show" yet -- asbPlaceReaderTooltip is what adds it -- so
               gating on it here would swallow the very placement that should
               show the bar. Without force (scroll, resize) the gate stands:
               only a visible bar is worth re-placing. */
            if (!force && !tooltip.classList.contains('show')) return;
            const rects = Array.from(activeSelectionRange.getClientRects())
                .filter(r => r.width > 0.5 && r.height > 0.5);
            if (rects.length && window.asbPlaceReaderTooltip) window.asbPlaceReaderTooltip(rects);
        };
        window.addEventListener('scroll', () => placeFloatingTooltip(), { passive: true });
        window.addEventListener('resize', () => placeFloatingTooltip(), { passive: true });

        let selectionTimeout = null;
        const handleSelection = () => {
            if (!document.body.classList.contains('reading-mode-active') && !inlineMode) return;
            const selection = window.getSelection();
            const text = selection.toString().trim();
            const anchorNode = selection.anchorNode;

            const insideSheet = anchorNode && anchorNode.parentElement &&
                anchorNode.parentElement.closest('.ereader-sheet');
            const activeModal = document.querySelector('.auth-modal-overlay.active, .share-card-box, .share-card-scaler');
            const insideActiveModal = activeModal && anchorNode && activeModal.contains(anchorNode);

            if (text.length > 0 && selectionAllowed(anchorNode) && !insideSheet && !insideActiveModal) {
                activeSelectionRange = selection.getRangeAt(0).cloneRange();
                placeFloatingTooltip(true);
            } else {
                hideSelectionTooltip();
                activeSelectionRange = null;
            }
        };
        document.addEventListener('selectionchange', () => {
            clearTimeout(selectionTimeout);
            selectionTimeout = setTimeout(() => {
                handleSelection();
            }, 250);
        });
    }

    const bindTooltipButton = (btn, callback) => {
        if (!btn) return;
        const preventAndExecute = (e) => {
            e.preventDefault();
            e.stopPropagation();
            callback(e);
        };
        btn.addEventListener('mousedown', preventAndExecute);
        btn.addEventListener('touchstart', preventAndExecute, { passive: false });
    };

    if (typeof tooltipColorDots !== 'undefined' && tooltipColorDots) {
        tooltipColorDots.forEach(dot => {
            const preventAndHighlight = (e) => {
                e.preventDefault();
                e.stopPropagation();
                if (!activeSelectionRange) return;
                const overlapsExisting = Array.from(document.querySelectorAll('mark.asb-highlight, mark.user-note'))
                    .some(m => activeSelectionRange.intersectsNode(m));
                if (overlapsExisting) {
                    if (typeof showReadingToast === 'function') showReadingToast('این بخش قبلاً برجسته شده‌است.', 2000);
                    clearReaderSelection();
                    return;
                }
                const chosenColor = dot.getAttribute('data-color');
                try {
                    const result = applyHighlightToSelection(activeSelectionRange, `asb-highlight hl-${chosenColor}`);

                    if (typeof showReadingToast === 'function') {
                        if (!result.applied || result.localWritten) {
                            showReadingToast('متن برجسته شد.', 1500);
                        } else {
                            showReadingToast(highlightSaveFailedText, 3000);
                        }
                    }
                } catch (err) {
                    if (typeof showReadingToast === 'function') showReadingToast('خطا در برجسته‌سازی متن.', 3000);
                }
                clearReaderSelection();
            };
            dot.addEventListener('mousedown', preventAndHighlight);
            dot.addEventListener('touchstart', preventAndHighlight, { passive: false });
        });
    }

    /* One editor, two jobs. The only thing that differs is what Save writes
       back: a new note wraps the range the reader just chose, an edited one
       rewrites data-note on the marks that already exist -- no re-measuring,
       because the words on the page have not moved. */
    let editingNoteId = null;

    const openNoteEditor = (existingText, hlId) => {
        editingNoteId = hlId || null;
        pendingNoteRange = hlId ? null : activeSelectionRange;

        if (noteModalTitle) {
            noteModalTitle.textContent = hlId ? 'ویرایش یادداشت' : 'افزودن حاشیه‌نویسی و یادداشت';
        }
        if (noteModal) {
            noteModal.style.display = 'flex';
            if (typeof lockEreaderBackground === 'function') lockEreaderBackground();
            setTimeout(() => {
                noteModal.classList.add('active');
                noteModal.setAttribute('aria-hidden', 'false');
            }, 50);
        }

        if (noteTextarea) noteTextarea.textContent = existingText || '';
        setTimeout(() => { if (noteTextarea) noteTextarea.focus(); }, 100);
    };

    const openNoteEditorForEdit = (hlId) => {
        const mark = document.querySelector(`mark.user-note[data-hl-id="${hlId}"]`);
        if (!mark) return;
        clearReaderSelection();
        openNoteEditor(unescapeNote(mark.getAttribute('data-note')), hlId);
    };

    bindTooltipButton(tooltipNoteBtn, () => {
        if (!activeSelectionRange) return;
        const overlapsExisting = Array.from(document.querySelectorAll('mark.asb-highlight, mark.user-note'))
            .some(m => activeSelectionRange.intersectsNode(m));
        if (overlapsExisting) {
            if (typeof showReadingToast === 'function') showReadingToast('این بخش قبلاً برجسته شده‌است.', 2000);
            clearReaderSelection();
            return;
        }
        openNoteEditor('', null);
        tooltip.classList.remove('show');
    });

    bindTooltipButton(tooltipShareBtn, () => {
        if (!activeSelectionRange) return;

        if (typeof window.openShareCardFromSelection === 'function') {
            window.openShareCardFromSelection();
        }

        tooltip.classList.remove('show');
    });

    bindTooltipButton(tooltipBookmarkBtn, () => {
        if (!activeSelectionRange) return;
        window.toggleBookmarkForSelection(activeSelectionRange);
        clearReaderSelection();
    });

    if (noteTextarea) {
        /* The note editor is a contenteditable surface, not a <textarea> --
           the browser's autofill toolbar cannot attach to it. The textarea's
           old maxlength is honoured by hand. */
        noteTextarea.addEventListener('input', () => {
            const text = noteTextarea.textContent || '';
            if (text.length > 1000) noteTextarea.textContent = text.slice(0, 1000);
        });
    }

    if (saveNoteBtn) {
        saveNoteBtn.addEventListener('click', (e) => {
            e.stopPropagation();
            if (!noteTextarea) return;
            const noteContent = noteTextarea.textContent.trim();
            if (!noteContent) return;
            if (!editingNoteId && !pendingNoteRange) return;

            const safeNote = typeof escapeHTML !== 'undefined' ? escapeHTML(noteContent) : noteContent.replace(/</g, "&lt;").replace(/>/g, "&gt;");

            if (editingNoteId) {
                /* The marks stay where they are; only the note they carry
                   changes, so storage is rebuilt from the DOM exactly as it is
                   after any other edit. */
                document.querySelectorAll(`mark.user-note[data-hl-id="${editingNoteId}"]`)
                    .forEach(m => m.setAttribute('data-note', safeNote));
                const localWritten = saveHighlightsToStorage();
                if (typeof showReadingToast === 'function') {
                    if (localWritten) {
                        showReadingToast('یادداشت به‌روز شد.', 2000);
                    } else {
                        showReadingToast(noteSaveFailedText, 3000);
                    }
                }
            } else {
                try {
                    const result = applyHighlightToSelection(pendingNoteRange, 'user-note note-pink', safeNote);
                    if (typeof showReadingToast === 'function') {
                        if (!result.applied || result.localWritten) {
                            showReadingToast('یادداشتتان روی متن نشست.', 2000);
                        } else {
                            showReadingToast(noteSaveFailedText, 3000);
                        }
                    }
                } catch (err) {
                    if (typeof showReadingToast === 'function') showReadingToast('خطا در ثبت یادداشت.', 3000);
                }
            }
            editingNoteId = null;

            if (noteModal) {
                noteModal.classList.remove('active');
                setTimeout(() => { noteModal.style.display = 'none'; }, 300);
            }
            if (typeof unlockEreaderBackground === 'function') unlockEreaderBackground();
            clearReaderSelection();
        });
    }

    if (closeNoteBtn) {
        closeNoteBtn.addEventListener('click', (e) => {
            e.stopPropagation();
            if (noteModal) {
                noteModal.classList.remove('active');
                setTimeout(() => { noteModal.style.display = 'none'; }, 300);
            }
            if (typeof unlockEreaderBackground === 'function') unlockEreaderBackground();
            pendingNoteRange = null;
            editingNoteId = null;
            clearReaderSelection();
        });
    }

    /* ==========================================================================
       Share Card Engine
       ==========================================================================
       Single source of truth for the theme, fixed container for text, and 
       dynamic font scaling based on quote length. Elements remain stationary; 
       only font size adjusts.
       ========================================================================== */

    /* --- Card dimensions. Must sync with share-card.css. ---
       Aspect ratio: 5:7. */
    const SHARE_CARD_W = 400;
    const SHARE_CARD_H = 560;
    const SHARE_CARD_EXPORT_SCALE = 3;          // Output size: 1200x1680

    /* --- Boundary variables for layout integrity ---
       Max/min font sizes and max character limit are interdependent.
       Current max limit is set to 600 chars to maintain readability. */
    const SHARE_CARD_MAX_PX = 30;
    const SHARE_CARD_MIN_PX = 15;
    const SHARE_CARD_FLOOR_PX = 13;
    /* Below the comfortable floor the card keeps shrinking rather than
       cutting: this is the last size the fitter may use. Nothing on the
       site exhausts it -- 900 characters sit inside the frame long before
       9px -- but the floor exists so the loop can never run away. */
    const SHARE_CARD_HARD_MIN_PX = 9;
    /* 900 characters still fit the frame (the fitter walks down past every
       floor); beyond that the selection is a page, not a passage, and the
       reader is asked to choose again. */
    const SHARE_CARD_MAX_CHARS = 900;

    /* Dynamic line-height based on font size. 
       Larger fonts require tighter leading to prevent dispersed short quotes. */
    const shareCardLeading = (px) =>
        px >= 25 ? 1.60 : px >= 21 ? 1.70 : px >= 18 ? 1.78 : 1.86;

    /* --- Theme detection: Shared by preview and export functions ---
       Update these arrays if new theme classes are introduced. */
    const SHARE_CARD_DARK_CLASSES = ['theme-night', 'theme-dark', 'theme-black'];
    const SHARE_CARD_SEPIA_CLASSES = ['theme-sepia'];
    const readerCardTheme = () => {
        const c = document.body.classList;
        if (SHARE_CARD_DARK_CLASSES.some(k => c.contains(k))) return 'dark';
        if (SHARE_CARD_SEPIA_CLASSES.some(k => c.contains(k))) return 'sepia';
        /* The theme-* classes above only exist in reading mode. Outside the
           reader the site's day/night switch lives on <html data-theme>, and
           the card used to sit in daylight over a dark page. Follow it. */
        if (document.documentElement.getAttribute('data-theme') === 'dark') return 'dark';
        return 'light';   // Default to light theme as fallback
    };

    /* The six colours the card can wear: the reader's three, and three from
       the highlight colours. Frame and face of each bubble are the card's own
       two colours, read from the stylesheet so there is one list of hex. */
    const SHARE_CARD_THEMES = [
        ['light', 'روشن'], ['sepia', 'کاغذی'], ['dark', 'تیره'],
        ['gold', 'طلایی'], ['rose', 'گلبهی'], ['sky', 'آبی']
    ];
    const paintShareSwatches = (wrapper) => {
        let row = document.getElementById('share-card-swatches');
        if (!row) {
            const anchor = document.getElementById('copy-card-image-btn');
            if (!anchor || !anchor.parentNode) return;
            row = document.createElement('div');
            row.id = 'share-card-swatches';
            row.className = 'share-card-swatches';
            row.setAttribute('role', 'group');
            row.setAttribute('aria-label', 'رنگ کارت');
            const probe = document.createElement('div');
            probe.className = 'share-card-export-wrapper';
            probe.style.cssText = 'position:absolute;visibility:hidden;pointer-events:none';
            document.body.appendChild(probe);
            row.innerHTML = SHARE_CARD_THEMES.map(([key, name]) => {
                probe.dataset.cardTheme = key;
                const cs = getComputedStyle(probe);
                const frame = cs.getPropertyValue('--card-frame').trim();
                const bg = cs.getPropertyValue('--card-bg').trim();
                return `<button type="button" class="share-card-swatch" data-card-theme="${key}"
                    style="--sw-frame:${frame};--sw-bg:${bg}" aria-label="${name}" title="${name}" aria-pressed="false"></button>`;
            }).join('');
            probe.remove();
            anchor.parentNode.insertBefore(row, anchor);
            row.addEventListener('click', (e) => {
                const b = e.target.closest('[data-card-theme]');
                if (!b) return;
                e.stopPropagation();
                const w = document.getElementById('share-card-export-wrapper');
                if (!w) return;
                w.dataset.cardTheme = b.getAttribute('data-card-theme');
                paintShareSwatches(w);
            });
        }
        const current = wrapper.dataset.cardTheme;
        /* The window around the card follows the chosen colour too
           (21-reader-annotations.css, scoped to the share window). */
        const box = wrapper.closest('.share-card-box');
        if (box) box.dataset.cardTheme = current;
        row.querySelectorAll('[data-card-theme]').forEach((b) => {
            const on = b.getAttribute('data-card-theme') === current;
            b.classList.toggle('is-on', on);
            b.setAttribute('aria-pressed', on ? 'true' : 'false');
        });
    };

    /* --- Text fitting algorithm for fixed-height container ---
       The card is a fixed frame and the rule is absolute: the text never
       leaves it. The size walks down -- comfortably first, then past the
       comfortable floor, then the leading tightens -- and a final pass
       keeps shrinking past every floor short of illegibility. Fitting
       beats pretty: a smaller face is a choice, a clipped line is a bug. */
    const scaleShareCardText = async () => {
        if (!shareTargetText) return;
        const textContainer = document.querySelector('.share-card-text-container');
        if (!textContainer) return;

        // Wait for fonts to load to ensure accurate dimension calculations.
        try { await document.fonts.ready; } catch (e) { /* Ignore and proceed */ }

        const put = (px) => {
            shareTargetText.style.fontSize = `${px}px`;
            shareTargetText.style.lineHeight = String(shareCardLeading(px));
        };
        /* The container's padding is the frame's breathing room, not the
           text's. The old check measured against the padded clientHeight,
           so the loop stopped while a line or two still lived inside the
           padding -- and the overflow clip took them. Measure the box the
           text actually owns. */
        const containerStyle = getComputedStyle(textContainer);
        const avail = textContainer.clientHeight
            - parseFloat(containerStyle.paddingTop)
            - parseFloat(containerStyle.paddingBottom);
        const overflows = () => shareTargetText.scrollHeight > avail + 0.5;

        let px = SHARE_CARD_MAX_PX;
        put(px);

        // Step 1: Scale down to the comfortable floor limit.
        while (overflows() && px > SHARE_CARD_MIN_PX) { px -= 0.5; put(px); }

        // Step 2: Scale below comfortable floor if multi-line titles push bounds.
        while (overflows() && px > SHARE_CARD_FLOOR_PX) { px -= 0.5; put(px); }

        // Step 3: Compress line-height before shrinking past the floor.
        let lead = shareCardLeading(px);
        while (overflows() && lead > 1.4) {
            lead -= 0.03;
            shareTargetText.style.lineHeight = String(lead);
        }

        // Step 4: The guarantee. No floor between here and illegibility --
        // however long the selection, the face keeps shrinking until the
        // whole of it sits inside the frame. Nothing is ever cut.
        while (overflows() && px > SHARE_CARD_HARD_MIN_PX) { px -= 0.5; put(px); }

        // Step 5: Only if even the smallest face still overflows, tighten
        // the leading of that last size too.
        let lastLead = shareCardLeading(px);
        while (overflows() && lastLead > 1.2) {
            lastLead -= 0.03;
            shareTargetText.style.lineHeight = String(lastLead);
        }

        /* The band guarantee. The quote owns a fitter; the band's faces
           are fixed by design and lean on the canvas never overflowing.
           But a phone with its system font turned up, or a renderer that
           inflates text inside the export's SVG frame, can grow the band
           past the frame -- and the canvas's clip would shear the work's
           title off the bottom. The frame never answers with scissors:
           if the card as a whole stands taller than its canvas, the
           band's own faces step down together until it sits inside. */
        const canvasBox = textContainer.closest('.share-card-canvas');
        const band = canvasBox ? canvasBox.querySelector('.share-card-bar') : null;
        const bandAuthor = band ? band.querySelector('.share-bar-author') : null;
        const bandTitle = band ? band.querySelector('.share-bar-title') : null;
        if (canvasBox && bandAuthor && bandTitle) {
            bandAuthor.style.fontSize = '';
            bandAuthor.style.lineHeight = '';
            bandTitle.style.fontSize = '';
            bandTitle.style.lineHeight = '';
            const bandOverflows = () =>
                canvasBox.scrollHeight > canvasBox.clientHeight + 0.5;
            if (bandOverflows()) {
                let bandPx = 13;
                const putBand = (p) => {
                    bandAuthor.style.fontSize = `${p}px`;
                    bandAuthor.style.lineHeight = '1.3';
                    bandTitle.style.fontSize = `${p - 0.5}px`;
                    bandTitle.style.lineHeight = '1.3';
                };
                let guard = 0;
                while (bandOverflows() && bandPx > 8 && guard < 30) {
                    bandPx -= 0.5;
                    putBand(bandPx);
                    guard++;
                }
            }
        }
    };

    window.openShareCardFromSelection = () => {
        if (!shareCardModal) return;
        /* This used to read the browser's selection while every other action
           read activeSelectionRange. They agreed on a desktop by accident and
           would not agree on a phone at all, where the browser holds nothing.
           One source now, the same one the highlight and the note use. */
        const range = activeSelectionRange;
        if (!range || range.collapsed) return;
        const clonedSelection = range.cloneContents();
        const tempDiv = document.createElement('div');
        tempDiv.appendChild(clonedSelection);
        const footnotes = tempDiv.querySelectorAll('.fn-ref, .fn-back, sup');
        footnotes.forEach(fn => fn.remove());

        // Walk the nodes to preserve specific semantic inline tags 
        // while flattening the rest of the text.
        const KEEP_TAGS = { STRONG: 'strong', B: 'strong', EM: 'em', I: 'em' };
        const BLOCK_TAGS = { P: 1, DIV: 1, BLOCKQUOTE: 1, LI: 1, H1: 1, H2: 1, H3: 1, H4: 1, BR: 1 };
        const lines = [];
        let line = '';
        const flush = () => { if (line.trim()) lines.push(line.trim()); line = ''; };
        const escapeText = (t) => t.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
        const walk = (node, wrapper) => {
            if (node.nodeType === Node.TEXT_NODE) {
                const t = escapeText(node.nodeValue).replace(/\s+/g, ' ');
                line += wrapper ? `<${wrapper}>${t}</${wrapper}>` : t;
                return;
            }
            if (node.nodeType !== Node.ELEMENT_NODE) return;
            if (BLOCK_TAGS[node.tagName]) flush();
            const tag = KEEP_TAGS[node.tagName] || wrapper;
            node.childNodes.forEach(child => walk(child, tag));
            if (BLOCK_TAGS[node.tagName]) flush();
        };
        tempDiv.childNodes.forEach(child => walk(child, null));
        flush();

        const paragraphs = lines;
        const totalLength = paragraphs.join(' ').replace(/<[^>]+>/g, '').length;
        if (totalLength > SHARE_CARD_MAX_CHARS) {
            if (typeof showReadingToast === 'function') {
                showReadingToast('لطفاً متن کوتاه‌تری انتخاب کنید.', 3000);
            }
            return;
        }
        if (shareTargetText) {
            shareTargetText.innerHTML = paragraphs.map(p => `<span class="q-line">${p}</span>`).join('');
        }

        const exportWrapper = document.getElementById('share-card-export-wrapper');
        // Apply theme attribute directly to align CSS and export functionality.
        // The card opens in the reader's own colour; the bubbles under it
        // offer the other five.
        if (exportWrapper) {
            exportWrapper.dataset.cardTheme = readerCardTheme();
            paintShareSwatches(exportWrapper);
        }

        shareCardModal.style.display = 'flex';
        lockEreaderBackground();

        const scaler = document.querySelector('.share-card-scaler');
        if (scaler && exportWrapper) {
            exportWrapper.style.transform = `scale(${scaler.clientWidth / SHARE_CARD_W})`;
        }
        requestAnimationFrame(() => {
            shareCardModal.classList.add('active');
            shareCardModal.setAttribute('aria-hidden', 'false');
            scaleShareCardText();
        });
    };

    if (closeShareBtn) {
        closeShareBtn.addEventListener('click', (e) => {
            e.stopPropagation();
            shareCardModal.classList.remove('active');
            unlockEreaderBackground();
            setTimeout(() => { shareCardModal.style.display = 'none'; }, 300);
            clearReaderSelection();
        });
    }

    let cachedFontEmbedCSS = {};
    const getReaderFontEmbedCSS = async (fontKey) => {
        if (cachedFontEmbedCSS[fontKey]) return cachedFontEmbedCSS[fontKey];
        const basePath = window.ASB_BASE_PATH || '/';
        const toBase64 = async (url) => {
            const res = await fetch(url);
            const buf = await res.arrayBuffer();
            let binary = '';
            const bytes = new Uint8Array(buf);
            for (let i = 0; i < bytes.byteLength; i++) binary += String.fromCharCode(bytes[i]);
            return btoa(binary);
        };
        const FONT_FILES = {
            // The share card: body face with a real bold, plus the display
            // face used for the work's title and its author.
            card: [
                { family: 'Arad', weight: '100 900', file: 'Arad-VF.woff2' }
            ],
            vazirmatn: [
                { family: 'Vazirmatn', weight: 500, file: 'Vazirmatn-Medium.woff2' },
                { family: 'Vazirmatn', weight: 700, file: 'Vazirmatn-Bold.woff2' }
            ],
            arad: [
                { family: 'Arad', weight: '100 900', file: 'Arad-VF.woff2' }
            ],
            lotus: [
                { family: 'Lotus', weight: 400, file: 'IRLotus.woff2' },
                { family: 'Lotus', weight: 700, file: 'IRLotusBold.woff2' }
            ],
            nazanin: [
                { family: 'Nazanin', weight: 400, file: 'IRNazanin.woff2' },
                { family: 'Nazanin', weight: 700, file: 'IRNazaninBold.woff2' }
            ]
        };
        const chosenEntries = FONT_FILES[fontKey] || FONT_FILES.vazirmatn;
        const entries = (fontKey === 'vazirmatn' || fontKey === 'card') ? chosenEntries : [...FONT_FILES.vazirmatn, ...chosenEntries];
        const b64Results = await Promise.all(entries.map(e => toBase64(`${basePath}fonts/webfonts/${e.file}`)));
        const css = entries.map((e, i) => `
        @font-face { font-family: '${e.family}'; font-weight: ${e.weight}; src: url(data:font/woff2;base64,${b64Results[i]}) format('woff2'); }
    `).join('\n');
        cachedFontEmbedCSS[fontKey] = css;
        return css;
    };

    /* --- The export is painted, not photographed. --------------------------
       dom-to-image rasterised the card by re-laying a DOM clone inside an
       SVG foreignObject -- a stage the browser owns, where Android's text
       autosizing inflates the type by whatever factor it pleases, and
       every phone pleases differently: one device sheared the author's
       name mid-word, another pushed the work's title off the bottom. The
       picture is now drawn straight onto a canvas with the same rules the
       live card follows -- same faces, same ladder of shrinking sizes,
       same band, same theme -- so nothing sits between the brush and the
       pixels, and the export is identical on every device. */
    const SHARE_LOGO_PATH = 'M378 172.1c-46.5 5.2-97.7 22.5-133.7 45.2-4.6 2.8-8.3 5.4-8.3 5.7s2.2 1.6 4.8 3.1c5.2 2.8 38.5 21.9 39.1 22.5.2.1-1.5 4.5-3.7 9.6-8.7 20.4-13.7 42.7-14.8 66.9-1.1 23.8 1.4 41.8 11.1 80.9 10.2 41.1 14.8 70.3 16.4 105.3 1.2 24.4 1.8 26 12.9 34.8 17.5 14 27.9 19.5 34.5 18.5 7.4-1.2 35.7-20.4 40.4-27.4 3-4.6 4.3-11.6 4.3-23.7 0-27.1 6-45.4 19.5-59.1 5.9-6.1 8.9-8.1 19.4-13.4 20.1-10 27.7-19.9 32.3-41.6 4.3-21.1 0-55.1-9.4-73.7-3.5-7-1.1-5 4.9 4 11.5 17.1 17.2 29.7 21.4 46.4 2 8 2.3 11.9 2.3 25.9 0 17.5-1.3 24.8-8 46.9-7.9 25.9-25.5 56.6-56.5 98.1-37.2 50-56.3 85.3-69.2 128-9.1 29.9-12 51.7-12.1 91l-.1 29.5 2.8 5.7c3.4 6.9 9.2 12 16.2 14.2 4.6 1.5 24.2 1.6 219 1.4l214-.3 5.1-2.7c5.3-2.8 10.1-7.6 13.1-13.1 1.6-2.9 1.8-6.4 1.7-34.7-.1-41.1-2.5-72.6-8.5-113.9-3.7-25.1-11.5-65.5-13.6-69.8-2.7-5.7-6.6-6.7-23.3-5.9-56.7 2.6-120.5 17.1-175.2 40-45.9 19.1-89.6 46.2-126.7 78.2-17.6 15.3-19.3 16.5-9.6 6.5 11.3-11.6 28.3-26.9 43.1-38.7C551 608.5 644.1 570.5 744.5 556c17.2-2.5 20.2-3.2 21.8-5.1.9-1.2 1.7-3 1.7-4 0-2.6-9.5-31.1-18.1-54-50.2-135-106.9-218-185.3-271.4-43.2-29.4-85.2-44.8-135.1-49.5-12.7-1.2-40.6-1.1-51.5.1';
    const SHARE_QUOTE_PATH = 'm248-240 94-162q-5 1-11 1.5t-11 .5q-66 0-113-47t-47-113q0-66 47-113t113-47q66 0 113 47t47 113q0 21-5.5 41T458-480L320-240h-72Zm360 0 94-162q-5 1-11 1.5t-11 .5q-66 0-113-47t-47-113q0-66 47-113t113-47q66 0 113 47t47 113q0 21-5.5 41T818-480L680-240h-72Z';

    let aradCanvasFontPromise = null;
    const loadAradForCanvas = () => {
        if (!aradCanvasFontPromise) {
            aradCanvasFontPromise = (async () => {
                const basePath = window.ASB_BASE_PATH || '/';
                const res = await fetch(`${basePath}fonts/webfonts/Arad-VF.woff2`);
                if (!res.ok) throw new Error('Arad font could not be fetched');
                const buf = await res.arrayBuffer();
                const face = new FontFace('Arad', buf);
                await face.load();
                document.fonts.add(face);
            })();
        }
        return aradCanvasFontPromise;
    };

    const renderShareCardBlob = () => new Promise((resolve, reject) => {
        try {
            const scale = SHARE_CARD_EXPORT_SCALE;
            const cnv = document.createElement('canvas');
            cnv.width = SHARE_CARD_W * scale;
            cnv.height = SHARE_CARD_H * scale;
            const ctx = cnv.getContext('2d');
            ctx.scale(scale, scale);
            ctx.direction = 'rtl';

            const wrapperEl = document.getElementById('share-card-export-wrapper');
            const cs = wrapperEl ? getComputedStyle(wrapperEl) : null;
            const themeVar = (name, fallback) => {
                const val = cs ? (cs.getPropertyValue(name) || '').trim() : '';
                return val || fallback;
            };
            const colFrame = themeVar('--card-frame', '#E8E2D4');
            const colBg = themeVar('--card-bg', '#FCFAF5');
            const colInk = themeVar('--card-ink', '#1B1915');
            const colMuted = themeVar('--card-muted', '#787168');
            const colBand = themeVar('--card-band', '#F1ECE1');
            const colRule = themeVar('--card-rule', 'rgba(27, 25, 21, .13)');
            /* Only the three highlight colours set a mark of their own. */
            const colMark = themeVar('--card-mark', '');

            /* The quote's lines, exactly as the live card holds them: one
               entry per paragraph, markup reduced to plain text. */
            let paras = Array.from(shareTargetText.querySelectorAll('.q-line'))
                .map(el => (el.textContent || '').replace(/\s+/g, ' ').trim())
                .filter(Boolean);
            if (!paras.length) {
                paras = (shareTargetText.textContent || '').split('\n').map(s => s.trim()).filter(Boolean);
            }

            const bandAuthorText = ((document.querySelector('.share-card-bar .share-bar-author') || {}).textContent || '').trim();
            const bandTitleText = ((document.querySelector('.share-card-bar .share-bar-title') || {}).textContent || '').trim();

            const roundRect = (x, y, w, h, r) => {
                const p = new Path2D();
                p.moveTo(x + r, y);
                p.arcTo(x + w, y, x + w, y + h, r);
                p.arcTo(x + w, y + h, x, y + h, r);
                p.arcTo(x, y + h, x, y, r);
                p.arcTo(x, y, x + w, y, r);
                p.closePath();
                return p;
            };
            const wrapWords = (textList, fontSpec, maxW) => {
                /* A string would be walked character by character here --
                   the band's faces must stay whole words on whole lines. */
                const list = Array.isArray(textList) ? textList : [textList];
                ctx.font = fontSpec;
                const out = [];
                for (const para of list) {
                    const t = (para || '').trim();
                    if (!t) continue;
                    let cur = '';
                    for (const w of t.split(' ')) {
                        if (!w) continue;
                        const cand = cur ? cur + ' ' + w : w;
                        if (!cur || ctx.measureText(cand).width <= maxW) cur = cand;
                        else { out.push(cur); cur = w; }
                    }
                    out.push(cur || ' ');
                }
                return out;
            };

            /* --- The band: author, rule, work --- */
            const bandW = SHARE_CARD_W - 26;                  /* full inner width  */
            const bandTextW = bandW - 44;                     /* band's own padding */
            let authorPx = 13, titlePx = 12.5;
            const bandHeights = () => {
                const aLines = wrapWords(bandAuthorText, `600 ${authorPx}px Arad`, bandTextW);
                const tLines = wrapWords(bandTitleText, `400 ${titlePx}px Arad`, bandTextW);
                return {
                    aLines, tLines,
                    h: 1 + 11 + aLines.length * authorPx * 1.35 + 5 + 1 + 5
                        + tLines.length * titlePx * 1.35 + 13
                };
            };
            let band = bandHeights();
            while (band.h > 492 && authorPx > 8) {
                authorPx -= 0.5;
                titlePx -= 0.5;
                band = bandHeights();
            }
            const bandTop = 548 - band.h;

            /* --- The quote: the same ladder of shrinking sizes the live
                   fitter walks, measured here in canvas space --- */
            const quoteTop = 97;                              /* below the top row, inside its padding */
            const availH = (bandTop - 24) - quoteTop;
            const quoteCount = (s, ld) => wrapWords(paras, `400 ${s}px Arad`, 328).length * s * ld;
            let px = SHARE_CARD_MAX_PX;
            while (quoteCount(px, shareCardLeading(px)) > availH && px > SHARE_CARD_MIN_PX) px -= 0.5;
            while (quoteCount(px, shareCardLeading(px)) > availH && px > SHARE_CARD_FLOOR_PX) px -= 0.5;
            let lead = shareCardLeading(px);
            while (quoteCount(px, lead) > availH && lead > 1.4) lead -= 0.03;
            while (quoteCount(px, lead) > availH && px > SHARE_CARD_HARD_MIN_PX) px -= 0.5;
            while (quoteCount(px, lead) > availH && lead > 1.2) lead -= 0.03;
            const qLines = wrapWords(paras, `400 ${px}px Arad`, 328);
            const qBoxH = px * lead;
            let qy = quoteTop + Math.max(0, (availH - qLines.length * qBoxH) / 2);

            /* --- Paint --- */
            ctx.fillStyle = colFrame;
            ctx.fillRect(0, 0, SHARE_CARD_W, SHARE_CARD_H);
            const cardPath = roundRect(12, 12, SHARE_CARD_W - 24, SHARE_CARD_H - 24, 12);
            ctx.save();
            ctx.clip(cardPath);
            ctx.fillStyle = colBg;
            ctx.fillRect(12, 12, SHARE_CARD_W - 24, SHARE_CARD_H - 24);
            ctx.fillStyle = colBand;
            ctx.fillRect(13, bandTop, bandW, SHARE_CARD_H - 12 - bandTop);
            ctx.fillStyle = colRule;
            ctx.fillRect(13, bandTop, bandW, 1);
            ctx.restore();
            ctx.strokeStyle = colRule;
            ctx.lineWidth = 1;
            ctx.stroke(cardPath);

            /* Top row: the horse at the left, the quote glyph at the right.
               In the highlight colours both wear the mark's colour. */
            ctx.fillStyle = colMark || colInk;
            ctx.save();
            ctx.translate(35, 33);
            ctx.scale(40 / 1024, 40 / 1024);
            ctx.fill(new Path2D(SHARE_LOGO_PATH));
            ctx.restore();
            ctx.fillStyle = colMark || colInk;
            ctx.save();
            ctx.translate(325, 27);
            ctx.scale(40 / 960, 40 / 960);
            ctx.translate(0, 960);
            ctx.fill(new Path2D(SHARE_QUOTE_PATH));
            ctx.restore();

            /* The quote: right-aligned (start for RTL), vertically centred. */
            ctx.fillStyle = colInk;
            ctx.font = `400 ${px}px Arad`;
            ctx.textAlign = 'right';
            ctx.textBaseline = 'middle';
            for (const lineText of qLines) {
                ctx.fillText(lineText, 365, qy + qBoxH / 2);
                qy += qBoxH;
            }

            /* The band: a centred column -- author, short rule, work. */
            const bandCX = 13 + bandW / 2;
            let by = bandTop + 1 + 11;
            ctx.textAlign = 'center';
            ctx.fillStyle = colInk;
            ctx.font = `600 ${authorPx}px Arad`;
            const aBoxH = authorPx * 1.35;
            for (const lineText of band.aLines) {
                ctx.fillText(lineText, bandCX, by + aBoxH / 2);
                by += aBoxH;
            }
            by += 5;
            ctx.save();
            ctx.globalAlpha = colMark ? 1 : 0.55;
            ctx.fillStyle = colMark || colMuted;
            ctx.fillRect(bandCX - 23, by, 46, colMark ? 2 : 1);
            ctx.restore();
            by += 1 + 5;
            ctx.fillStyle = colMuted;
            ctx.font = `400 ${titlePx}px Arad`;
            const tBoxH = titlePx * 1.35;
            for (const lineText of band.tLines) {
                ctx.fillText(lineText, bandCX, by + tBoxH / 2);
                by += tBoxH;
            }

            cnv.toBlob(b => (b ? resolve(b) : reject(new Error('Blob generation failed'))), 'image/png');
        } catch (err) {
            reject(err);
        }
    });

    if (copyImageBtn) {
        copyImageBtn.addEventListener('click', async (e) => {
            e.stopPropagation();
            const modalBox = document.querySelector('.share-card-box');
            const originalText = copyImageBtn.innerText;

            const cover = document.createElement('div');
            cover.style.position = 'absolute';
            cover.style.inset = '0';
            cover.style.backgroundColor = 'var(--bg-surface)';
            cover.style.zIndex = '1000';
            cover.style.borderRadius = '20px';
            cover.style.display = 'flex';
            cover.style.alignItems = 'center';
            cover.style.justifyContent = 'center';
            cover.style.color = 'var(--text-primary)';
            cover.style.fontWeight = 'bold';
            cover.innerText = 'در حال آماده‌سازی...';
            modalBox.appendChild(cover);
            cover.innerText = 'در حال پردازش تصویر...';

            try {
                await loadAradForCanvas();
                try { await document.fonts.ready; } catch (fontErr) { /* keep going */ }
                await scaleShareCardText();

                const blob = await renderShareCardBlob();
                if (!blob) throw new Error('Blob generation failed');

                const file = new File([blob], 'asb-quote.png', { type: 'image/png' });

                const shareMeta = document.getElementById('work-meta');
                const shareTitle = shareMeta ? (shareMeta.dataset.title || '').trim() : '';
                const shareAuthor = shareMeta ? (shareMeta.dataset.author || '').trim() : '';
                const shareTranslator = shareMeta ? (shareMeta.dataset.translator || '').trim() : '';
                const shareEditor = shareMeta ? (shareMeta.dataset.editor || '').trim() : '';
                const sharePremium = shareMeta ? shareMeta.dataset.premium === '1' : false;
                /* A work that is not out yet has nothing to read: its card
                   invites without promising a text. */
                const shareUpcoming = shareMeta ? shareMeta.dataset.upcoming === '1' : false;

                /* Four lines, and each one is skipped whole if its pieces are
                   missing, so a work with no translator never leaves a stray
                   separator behind. The share sheet carries plain text only --
                   no app reads styling out of it -- so the emphasis such as it
                   is has to come from the line breaks.

                   A bare newline was not enough. Telegram, Instagram and the
                   rest collapse runs of whitespace when they render a caption,
                   so the lines arrived stacked against each other with no air
                   between them. A visible character on a line of its own is
                   the one separator none of them can collapse. The small
                   black square (U+25AA, without the emoji selector) is that
                   character: it lives in every font the big three use, and
                   reads as a quiet typographic mark rather than a sticker. */
                /* One set of words for every kind of work. A paid work still
                   opens with a free part, so its card says a part is free,
                   never the whole; a work not out yet only invites. Each line
                   ends with a colon because the address follows on the next
                   line. */
                let readLine;
                if (shareUpcoming) {
                    readLine = 'در نشر اسب بخوانید:';
                } else if (sharePremium) {
                    readLine = 'بخشی از این اثر را در نشر اسب رایگان بخوانید:';
                } else {
                    readLine = 'در نشر اسب رایگان بخوانید:';
                }
                const captionParts = [];
                const headline = shareAuthor
                    ? `گزیده‌ای از «${shareTitle}» نوشته‌ی ${shareAuthor}`
                    : `گزیده‌ای از «${shareTitle}»`;
                if (shareTitle) captionParts.push(headline);
                const creditParts = [];
                if (shareTranslator) creditParts.push(`ترجمه‌ی ${shareTranslator}`);
                if (shareEditor) creditParts.push(`ویراسته‌ی ${shareEditor}`);
                if (creditParts.length) captionParts.push(creditParts.join(' | '));
                captionParts.push(readLine);
                /* The address alone: no query, no hash. A page reached through a
                   notification, a gift or a campaign carries its own
                   parameters, and they are nobody else's business. */
                const shareCaption = captionParts.join('\n▪\n')
                    + '\n' + window.location.origin + window.location.pathname;
                const isMobileDevice = /Android|webOS|iPhone|iPad|iPod|BlackBerry|IEMobile|Opera Mini/i.test(navigator.userAgent);
                /* The Android app's window has no share sheet for pictures;
                   the app opens the phone's own (AsbApp.shareImage, from the
                   version that has it). */
                const plugins = window.Capacitor && window.Capacitor.Plugins;
                const appShare = plugins && plugins.AsbApp && typeof plugins.AsbApp.shareImage === 'function' ? plugins.AsbApp : null;
                if (appShare) {
                    try {
                        const data = await new Promise((res, rej) => {
                            const reader = new FileReader();
                            reader.onload = () => res(String(reader.result).split(',')[1] || '');
                            reader.onerror = () => rej(reader.error);
                            reader.readAsDataURL(blob);
                        });
                        await appShare.shareImage({ data, name: 'asb-quote.png', text: shareCaption, title: 'نشر اسب' });
                        showSuccess('منوی اشتراک‌گذاری باز شد!');
                    } catch (shareError) {
                        await fallbackToClipboard(blob);
                    }
                } else if (isMobileDevice && navigator.canShare && navigator.canShare({ files: [file] })) {
                    try {
                        await navigator.share({
                            files: [file], title: 'نشر اسب', text: shareCaption
                        });
                        showSuccess('منوی اشتراک‌گذاری باز شد!');
                    } catch (shareError) {
                        await fallbackToClipboard(blob);
                    }
                } else {
                    await fallbackToClipboard(blob);
                }
            } catch (err) {
                console.error('Share Error:', err);
                showError('خطا در پردازش تصویر.');
            } finally {
                cover.remove();
            }

            async function fallbackToClipboard(imageBlob) {
                try {
                    const item = new ClipboardItem({ 'image/png': imageBlob });
                    await navigator.clipboard.write([item]);
                    showSuccess('تصویر در حافظه ذخیره شد!');
                } catch (clipboardErr) {
                    showError('تصویر کپی نشد؛ لطفاً دوباره تلاش کنید.');
                }
            }
            function showSuccess(msg) {
                copyImageBtn.innerText = msg;
                copyImageBtn.style.backgroundColor = '#2E7D32';
                copyImageBtn.style.color = '#FFF';
                resetButton();
            }
            function showError(msg) {
                copyImageBtn.innerText = msg;
                copyImageBtn.style.backgroundColor = '#D32F2F';
                copyImageBtn.style.color = '#FFF';
                resetButton();
            }
            function resetButton() {
                setTimeout(() => {
                    copyImageBtn.innerText = originalText;
                    copyImageBtn.style.backgroundColor = '';
                    copyImageBtn.style.color = '';
                    copyImageBtn.style.opacity = '1';
                    copyImageBtn.style.pointerEvents = 'auto';
                }, 3000);
            }
        });
    }

    // Recalculate scale on window resize to prevent layout breaking on mobile rotation.
    window.addEventListener('resize', () => {
        if (!shareCardModal || shareCardModal.style.display !== 'flex') return;
        const scaler = document.querySelector('.share-card-scaler');
        const exportWrapper = document.getElementById('share-card-export-wrapper');
        if (scaler && exportWrapper) {
            exportWrapper.style.transform = `scale(${scaler.clientWidth / SHARE_CARD_W})`;
        }
        scaleShareCardText();
    });

    // Annotations & Search Panels
    const notesPanelBtn = document.getElementById('ereader-notes-btn');
    const notesPanelMenu = document.getElementById('ereader-notes-dropdown');
    const notesPanelBody = document.getElementById('ereader-annotations-body');
    const readerSearchBtn = document.getElementById('ereader-search-btn');
    const readerSearchMenu = document.getElementById('ereader-search-dropdown');
    const readerSearchInput = document.getElementById('ereader-search-input');
    const readerSearchResults = document.getElementById('ereader-search-results');

    const escapePanel = (str) => String(str || '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));

    /* One jump, shared by the table of contents, the notebook and the in-text
       search. A paid work is not a single page: its second half arrives in
       chunks as the reader walks into it, so a line the search has already
       listed can still be on its way. The old code measured the target once,
       200ms after the click, and gave up quietly -- on a paid work that meant
       either no movement at all or a jump back to the top, which is what a
       reader reported. So this waits for the line to arrive (asking the
       loader for the next piece, the way restoring a saved place does) and
       measures it against the scroller's own box rather than through
       offsetTop -- offsetTop is a scroll distance only while the target's
       offsetParent happens to be the scroller, and inside injected chunks
       that is not something to assume. */
    /* The words a search found, as a Range in the live paragraph. The search
       read a copy with the footnote markers taken out, and its normalising is
       one character for one character, so an offset in that copy is an offset
       in the paragraph's own text once the same markers are skipped here. */
    const SEARCH_SKIP = 'sup, .footnote-ref, .fn-ref';
    const rangeInParagraph = (p, start, length) => {
        const walker = document.createTreeWalker(p, NodeFilter.SHOW_TEXT, {
            acceptNode: (n) => (n.parentElement && n.parentElement.closest(SEARCH_SKIP)
                ? NodeFilter.FILTER_REJECT : NodeFilter.FILTER_ACCEPT)
        });
        const end = start + length;
        let pos = 0, sNode = null, sOff = 0, eNode = null, eOff = 0;
        while (walker.nextNode()) {
            const n = walker.currentNode;
            const len = n.nodeValue.length;
            if (!sNode && start < pos + len) { sNode = n; sOff = start - pos; }
            if (sNode && end <= pos + len) { eNode = n; eOff = end - pos; break; }
            pos += len;
        }
        if (!sNode || !eNode) return null;
        const r = document.createRange();
        r.setStart(sNode, sOff);
        r.setEnd(eNode, eOff);
        return r;
    };

    /* A highlight or a note can run over several marks; the jump goes to all
       of them as one stretch. */
    const rangeOfMarks = (hlId) => {
        const marks = document.querySelectorAll(`mark[data-hl-id="${CSS.escape(hlId)}"]`);
        if (!marks.length) return null;
        const r = document.createRange();
        r.setStartBefore(marks[0]);
        r.setEndAfter(marks[marks.length - 1]);
        return r;
    };

    /* The words light up for a moment, and only the words. The CSS Custom
       Highlight API paints them without touching the paragraph's markup, so
       saved highlights and their offsets are never disturbed. A browser
       without it gets the old soft tint on the whole paragraph. */
    let flashTimer = null;
    const flashRange = (range, targetEl) => {
        if (range && window.Highlight && window.CSS && CSS.highlights) {
            clearTimeout(flashTimer);
            CSS.highlights.set('asb-jump', new window.Highlight(range));
            flashTimer = setTimeout(() => CSS.highlights.delete('asb-jump'), 2200);
            return;
        }
        targetEl.style.transition = 'background-color 0.8s ease';
        targetEl.style.backgroundColor = 'rgba(212, 154, 0, 0.25)';
        setTimeout(() => { targetEl.style.backgroundColor = 'transparent'; }, 2000);
    };

    /* where: { start, length } for a search hit, { hlId } for a highlight or
       a note, nothing for a heading or a bookmark (the paragraph itself). */
    const jumpToParagraph = (id, where) => {
        if (!id || !eReaderContainer) return;
        closeAllBarMenus();

        let attempts = 0;
        const moveThere = () => {
            const targetEl = document.getElementById(id);

            if (!targetEl) {
                if (attempts < 12) {
                    attempts++;
                    if (typeof window.loadNextChunk === 'function' && !window.hasReachedEnd) window.loadNextChunk();
                    setTimeout(moveThere, 350);
                }
                return;
            }

            requestAnimationFrame(() => {
                let range = null;
                try {
                    if (where && where.hlId) range = rangeOfMarks(where.hlId);
                    else if (where && where.length) range = rangeInParagraph(targetEl, where.start, where.length);
                } catch (e) { range = null; }

                const scrollerBox = eReaderContainer.getBoundingClientRect();
                let top;
                if (range) {
                    /* The words sit a third of the way down the screen, so a
                       line deep inside a long paragraph is in view and there
                       is some text above it to read into. */
                    const box = range.getBoundingClientRect();
                    top = eReaderContainer.scrollTop + (box.top - scrollerBox.top) - eReaderContainer.clientHeight / 3;
                } else {
                    const targetBox = targetEl.getBoundingClientRect();
                    top = eReaderContainer.scrollTop + (targetBox.top - scrollerBox.top) - 40;
                }
                eReaderContainer.scrollTo({ top: Math.max(0, top), behavior: 'smooth' });
                flashRange(range, targetEl);
            });
        };

        setTimeout(moveThere, 200);
    };

    /* Highlights saved before the join above still hold the welded quote;
       a closing guillemet followed straight by a letter gets its space back
       when shown. */
    const spaceAfterQuote = (t) => String(t || '').replace(/»(?=[^\s»،؛:.!؟?)\]])/g, '» ');

    let activeAnnotationTab = 'highlights';

    const renderAnnotationsPanel = () => {
        if (!notesPanelBody) return;
        let saved = [];
        try { saved = JSON.parse(safeGetStorage(highlightsKey) || '[]'); } catch (e) { saved = []; }

        const allP = Array.from(document.querySelectorAll('[id^="p-"]')).map(p => p.id);
        saved.sort((a, b) => allP.indexOf(a.paragraphId) - allP.indexOf(b.paragraphId));

        let html = '';

        if (activeAnnotationTab === 'bookmarks') {
            const list = getBookmarks();
            html = list.length
                ? list.map(b => `
                        <div class="annotation-item bookmark-item" data-target="${b.id}">
                            <button class="annotation-remove" data-kind="bookmark" data-id="${b.id}" aria-label="حذف نشان">
                                <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.5" stroke-linecap="round"><line x1="18" y1="6" x2="6" y2="18"></line><line x1="6" y1="6" x2="18" y2="18"></line></svg>
                            </button>
                            <div class="annotation-quote">${escapePanel(b.text)}…</div>
                        </div>`).join('')
                : '<p class="annotations-empty">هنوز نشانی نگذاشته‌اید.</p>';
        } else {
            const wantNote = activeAnnotationTab === 'notes';
            const items = saved.filter(i => !!i.isNote === wantNote);
            html = items.length
                ? items.map(item => `
                        <div class="annotation-item" data-target="${item.paragraphId}" data-hl="${escapePanel(item.id)}">
                            <button class="annotation-remove" data-kind="${wantNote ? 'note' : 'highlight'}" data-id="${item.id}" aria-label="حذف">
                                <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.5" stroke-linecap="round"><line x1="18" y1="6" x2="6" y2="18"></line><line x1="6" y1="6" x2="18" y2="18"></line></svg>
                            </button>
                            <div class="annotation-quote hl-${item.color}">${escapePanel(spaceAfterQuote(item.text))}</div>
                            ${wantNote && item.noteData ? `<div class="annotation-note">${escapePanel(unescapeNote(item.noteData))}</div>` : ''}
                        </div>`).join('')
                : `<p class="annotations-empty">${wantNote ? 'هنوز یادداشتی نگذاشته‌اید.' : 'هنوز چیزی برجسته نکرده‌اید.'}</p>`;
        }

        notesPanelBody.innerHTML = html;
    };

    document.querySelectorAll('.annotation-tab-btn').forEach(btn => {
        btn.addEventListener('click', (e) => {
            e.stopPropagation();
            document.querySelectorAll('.annotation-tab-btn').forEach(b => b.classList.remove('active'));
            btn.classList.add('active');
            activeAnnotationTab = btn.getAttribute('data-tab');
            renderAnnotationsPanel();
        });
    });

    if (notesPanelBody) {
        notesPanelBody.addEventListener('click', async (e) => {
            const removeBtn = e.target.closest('.annotation-remove');
            if (removeBtn) {
                e.stopPropagation();
                const kind = removeBtn.getAttribute('data-kind');
                const id = removeBtn.getAttribute('data-id');

                /* A bookmark and a highlight are each one tap to make and one
                   tap to unmake, and the reader watches the mark leave the page
                   and the entry leave the list in the same breath -- a dialog
                   between those two would only be in the way. A note is the one
                   thing here that somebody wrote rather than pointed at, it
                   cannot be put back by tapping the paragraph again, and that is
                   the only deletion left that still asks. */
                if (kind === 'note') {
                    const isConfirmed = await showConfirmModal('آیا از حذف این یادداشت اطمینان دارید؟');
                    /* The dialog's own teardown drops asb-modal-lock, and the
                       sheet underneath was leaning on the very same class.
                       Re-assert the stage, whichever way the reader answered. */
                    syncSheetStage();
                    if (!isConfirmed) return;
                }

                if (kind === 'bookmark') removeBookmark(id);
                else if (kind === 'note') removeNote(id);
                else removeHighlight(id);
                return;
            }
            const item = e.target.closest('.annotation-item');
            if (item) {
                const hlId = item.getAttribute('data-hl');
                jumpToParagraph(item.getAttribute('data-target'), hlId ? { hlId } : null);
            }
        });
    }

    if (notesPanelBtn && notesPanelMenu) {
        notesPanelBtn.addEventListener('click', (e) => {
            e.stopPropagation();
            renderAnnotationsPanel();
            toggleBarMenu(notesPanelMenu);
        });
    }

    /* ==========================================================================
       In-text annotation interaction
       --------------------------------------------------------------------------
       A mark on the page is a control, not a decoration, and one tap on it does
       the single thing the reader meant:

         - a highlight goes away;
         - a note shows its own words in a small card, with a pencil that opens
           the editor on them;
         - the ribbon in the gutter takes the bookmark off its paragraph.

       None of it asks for confirmation and none of it puts a dialog over the
       page. The only thing worth a second thought is text the reader typed
       rather than pointed at, and that confirmation lives in the notebook,
       where deleting a note is already a deliberate act.

       One handler now serves the reader and the inline magazine pages alike.
       The old split existed only because the two answered a tap differently --
       the reader ignored it, which is a click that does nothing at all.
       ========================================================================== */

    /* The children are lifted back out rather than flattened to text: a mark
       can carry a footnote marker or an italic word, and replacing it with
       plain text would delete that markup for good. */
    const stripHighlightMarks = (hlId) => {
        document.querySelectorAll(`mark[data-hl-id="${hlId}"]`).forEach(m => {
            const parent = m.parentNode;
            if (!parent) return;
            while (m.firstChild) parent.insertBefore(m.firstChild, m);
            m.remove();
            parent.normalize();
        });
    };

    const stripHighlight = (hlId) => {
        const result = forgetHighlight(hlId);
        if (!result || !result.ok) return false;
        stripHighlightMarks(hlId);
        return result;
    };

    /* Each removal repaints the notebook itself, so the list answers the tap
       no matter which of the two ways the reader got here -- a mark on the page
       or the x beside the entry. The drawer's own handler used to do this and
       an in-text tap did not, which left the list stale until it was next
       opened. */
    const removeHighlight = (hlId) => {
        if (!hlId) return;
        const result = stripHighlight(hlId);
        if (!result) {
            showReadingToast(annotationDeleteFailedText, 3000);
            return;
        }
        renderAnnotationsPanel();
        if (result.localWritten) showReadingToast('برجسته‌سازی برداشته شد.', 1500);
    };

    const removeNote = (hlId) => {
        if (!hlId) return;
        const result = stripHighlight(hlId);
        if (!result) {
            showReadingToast(annotationDeleteFailedText, 3000);
            return;
        }
        closeNoteCard();
        renderAnnotationsPanel();
        if (result.localWritten) showReadingToast('یادداشت حذف شد.', 1500);
    };

    const removeBookmark = (paragraphId) => {
        if (!paragraphId) return;
        if (!window.asbBookmarkSync) {
            showReadingToast(annotationDeleteFailedText, 3000);
            return;
        }

        const result = window.asbBookmarkSync.removeBookmark(paragraphId);
        if (!result || !result.ok) {
            showReadingToast(bookmarkRemoveQueueFailedText, 3000);
            return;
        }

        if (window.asbCloudSync && window.asbCloudSync.pushBookmarks) {
            window.asbCloudSync.pushBookmarks();
        }
        renderAnnotationsPanel();

        /* The ribbon fades out on its own way off the page. paintBookmarks()
           would take the class -- and with it the drawing -- away in the same
           frame, leaving the fade nothing to play on, so the paragraph keeps
           its mark until the transition has run. */
        const para = document.getElementById(paragraphId);
        if (para) {
            para.classList.add('ribbon-leaving');
            setTimeout(() => {
                para.classList.remove('ribbon-leaving');
                window.paintBookmarks();
            }, 260);
        } else {
            window.paintBookmarks();
        }
        showReadingToast(
            result.localWritten ? 'نشان برداشته شد.' : bookmarkRemovedLocalStaleText,
            result.localWritten ? 1500 : 3000
        );
    };

    /* A tap whose real job is "put the selection away" must not also take a
       mark apart -- on a phone that tap arrives a moment after the reader's own
       layer has cleared the passage. Both layers are asked: the browser's
       selection on a desktop, the touch layer's clock on a phone. */
    const isPuttingSelectionAway = () => {
        const sel = window.getSelection();
        if (sel && sel.toString().trim().length > 0) return true;
        if (window.asbReaderHasSelection && window.asbReaderHasSelection()) return true;
        return !!(window.asbTouchSelection && typeof window.asbTouchSelection.clearedAt === 'function'
            && Date.now() - window.asbTouchSelection.clearedAt() < 300);
    };

    /* Asking that at click time is not enough on a desktop: the browser clears
       the passage on mousedown, so by the time click lands the selection the
       reader was holding is already gone and the tap looks deliberate. The
       question has to be asked at the moment the finger went down. */
    let hadSelectionOnPressDown = false;
    const noteSelectionOnPressDown = () => { hadSelectionOnPressDown = isPuttingSelectionAway(); };

    if (storyBody) {
        storyBody.addEventListener('mousedown', noteSelectionOnPressDown);
        storyBody.addEventListener('touchstart', noteSelectionOnPressDown, { passive: true });

        storyBody.addEventListener('click', (e) => {
            if (e.target.closest('a, sup, button:not(.para-bookmark-btn)')) return;

            const ribbon = e.target.closest('.para-bookmark-btn');
            if (ribbon) {
                e.preventDefault();
                e.stopPropagation();
                const para = ribbon.closest('[id^="p-"]');
                removeBookmark(para ? para.id : null);
                return;
            }

            const mark = e.target.closest('mark.asb-highlight, mark.user-note');
            if (mark) {
                /* Stopped here so the tap never reaches the container's own
                   click handler, which is what shows and hides the two bars. */
                e.stopPropagation();
                const wasHoldingAPassage = hadSelectionOnPressDown || isPuttingSelectionAway();
                hadSelectionOnPressDown = false;
                if (wasHoldingAPassage) return;
                const hlId = mark.getAttribute('data-hl-id');
                if (mark.classList.contains('user-note')) {
                    openNoteCard(hlId);
                } else {
                    closeNoteCard();
                    removeHighlight(hlId);
                }
                return;
            }

            hadSelectionOnPressDown = false;
            closeNoteCard();
        });
    }

    const normalizeForSearch = (str) => String(str || '')
        .replace(/ي/g, 'ی').replace(/ك/g, 'ک').replace(/[آأإ]/g, 'ا')
        .replace(/ة/g, 'ه').replace(/\u200C/g, ' ').toLowerCase();

    const runReaderSearch = () => {
        if (!readerSearchResults) return;
        const rawQuery = readerSearchInput.textContent.trim();
        if (rawQuery.length < 2) {
            readerSearchResults.innerHTML = '<p class="annotations-empty">دست‌کم دو حرف بنویسید.</p>';
            return;
        }
        const query = normalizeForSearch(rawQuery);
        const hits = [];
        Array.from(document.querySelectorAll('[id^="p-"]')).forEach(p => {
            /* textContent takes the footnote's superscript number with it, so a
   search result read "پال دیویس۱". Read a copy with the markers
   taken out instead; the paragraph on the page is untouched. */
            const clone = p.cloneNode(true);
            clone.querySelectorAll('sup, .footnote-ref, .fn-ref').forEach(n => n.remove());
            const original = clone.textContent || '';
            const haystack = normalizeForSearch(original);
            let from = 0;
            while (hits.length < 60) {
                const idx = haystack.indexOf(query, from);
                if (idx === -1) break;
                const start = Math.max(0, idx - 45);
                const end = Math.min(original.length, idx + query.length + 45);
                hits.push({
                    id: p.id,
                    start: idx,
                    length: query.length,
                    before: (start > 0 ? '…' : '') + original.substring(start, idx),
                    match: original.substring(idx, idx + query.length),
                    after: original.substring(idx + query.length, end) + (end < original.length ? '…' : '')
                });
                from = idx + query.length;
            }
        });
        if (!hits.length) {
            readerSearchResults.innerHTML = '<p class="annotations-empty">موردی یافت نشد.</p>';
            return;
        }
        readerSearchResults.innerHTML =
            `<p class="search-result-meta">${typeof toPersianDigits === 'function' ? toPersianDigits(hits.length) : hits.length} مورد پیدا شد</p>` +
            hits.map(h => `
                    <div class="annotation-item" data-target="${h.id}" data-start="${h.start}" data-length="${h.length}">
                        <div class="annotation-quote">${escapePanel(h.before)}<mark class="search-hit">${escapePanel(h.match)}</mark>${escapePanel(h.after)}</div>
                    </div>`).join('');
    };

    if (readerSearchInput) {
        let searchDebounce = null;
        readerSearchInput.addEventListener('input', () => {
            clearTimeout(searchDebounce);
            searchDebounce = setTimeout(runReaderSearch, 250);
        });
        /* The field is a plain contenteditable surface, not an <input>, so the
           browser's autofill toolbar has nothing to attach to. Enter must not
           plant a line break in a search query -- it runs the search and
           retires the keyboard. */
        readerSearchInput.addEventListener('keydown', (e) => {
            if (e.key === 'Enter') {
                e.preventDefault();
                clearTimeout(searchDebounce);
                runReaderSearch();
                readerSearchInput.blur();
            }
        });
    }

    if (readerSearchResults) {
        readerSearchResults.addEventListener('click', (e) => {
            const item = e.target.closest('.annotation-item');
            if (item) {
                jumpToParagraph(item.getAttribute('data-target'), {
                    start: Number(item.getAttribute('data-start')) || 0,
                    length: Number(item.getAttribute('data-length')) || 0
                });
            }
        });
    }

    if (readerSearchBtn && readerSearchMenu) {
        readerSearchBtn.addEventListener('click', (e) => {
            e.stopPropagation();
            readerSearchResults.innerHTML = '<p class="annotations-empty">هنوز جست‌وجویی نکرده‌اید.</p>';
            readerSearchInput.textContent = '';
            toggleBarMenu(readerSearchMenu);
            if (readerSearchMenu.classList.contains('active')) {
                setTimeout(() => readerSearchInput.focus(), 60);
            }
        });
    }

    // Line spacing.
    // The buttons hand the value to window.asbReadingPrefs, which owns
    // localStorage and the copy on the account. Nothing is applied here:
    // the CSS reads --reading-leading-user, and a value of zero clears the
    // override and lets each font family use its own leading again.
    const leadingBtns = document.querySelectorAll('.rt-leading-btn');

    const markLeadingButtons = () => {
        if (!window.asbReadingPrefs) return;
        const current = window.asbReadingPrefs.read().leading;
        leadingBtns.forEach(btn => {
            const value = parseFloat(btn.getAttribute('data-leading'));
            btn.classList.toggle('active-leading', value === current);
        });
    };

    leadingBtns.forEach(btn => {
        btn.addEventListener('click', () => {
            if (!window.asbReadingPrefs) return;
            window.asbReadingPrefs.set({
                leading: parseFloat(btn.getAttribute('data-leading'))
            });
            window.asbReadingPrefs.push();
            markLeadingButtons();
            if (typeof window.updateEreaderPagination === 'function') {
                setTimeout(window.updateEreaderPagination, 60);
            }
        });
    });

    markLeadingButtons();
    // The account page can change the same values, so the bar redraws
    // whenever they move rather than only on its own clicks.
    document.addEventListener('asb:reading-prefs', markLeadingButtons);

    // Table of Contents
    const tocBtn = document.getElementById('ereader-toc-btn');
    const tocMenu = document.getElementById('ereader-toc-dropdown');
    const tocBody = document.getElementById('ereader-toc-body');

    const buildToc = () => {
        if (!tocBody) return;
        const root = document.getElementById('ereader-fluid-engine') || storyBody;
        // Only headings that belong to the work itself. The support box at
        // the foot of the page carries an <h4>, and on a work with no other
        // headings that one line became the whole table of contents.
        const NOT_CONTENT = '.footnote, .sources-container, .story-support-box,'
            + ' .prelaunch, .comments-section, .story-nav, .story-tags-section,'
            + ' .paywall-overlay';
        const headings = Array.from(root.querySelectorAll('h2, h3, h4'))
            .filter(h => !h.closest(NOT_CONTENT));

        if (!headings.length) {
            tocBody.innerHTML = '<p class="annotations-empty">این اثر فهرست ندارد.</p>';
            return;
        }

        let html = headings.map((h, i) => {
            if (!h.id) h.id = `toc-h-${i}`;
            return `<button class="toc-item toc-level-${h.tagName.toLowerCase()}" data-target="${h.id}">${escapePanel(h.textContent.trim())}</button>`;
        }).join('');

        /* The paid headings live in Supabase, not in the page, so the list would
           stop at the paywall. Show them greyed out instead: the reader sees how
           long the work really is, and a press lands on the paywall rather than
           on nothing. Once the text is bought the overlay is gone and these
           headings are in the page already, so this block is skipped. */
        const stillLocked = document.getElementById('paywall-overlay');
        const lockedData = document.getElementById('locked-toc');
        if (stillLocked && lockedData) {
            try {
                const locked = JSON.parse(lockedData.textContent || '[]');
                html += locked.map(h =>
                    `<button class="toc-item toc-level-${h.level} is-locked" data-locked="1">`
                    + `${escapePanel(h.text)}</button>`
                ).join('');
            } catch (e) { /* a malformed list is not worth breaking the menu for */ }
        }

        tocBody.innerHTML = html;
    };

    if (tocBody) {
        tocBody.addEventListener('click', (e) => {
            const item = e.target.closest('.toc-item');
            if (!item) return;
            closeAllBarMenus();
            if (!item.dataset.locked) return jumpToParagraph(item.getAttribute('data-target'));
            const wall = document.getElementById('paywall-overlay');
            if (wall) wall.scrollIntoView({ behavior: 'smooth', block: 'center' });
        });
    }

    if (tocBtn && tocMenu) {
        tocBtn.addEventListener('click', (e) => {
            e.stopPropagation();
            buildToc();
            toggleBarMenu(tocMenu);
        });
    }

    // Bookmarks (Ribbon)
    /* Module 19c owns the list and its storage key. The reader never builds
       the key itself, so phase 2 can scope it in one place. */
    const getBookmarks = () => {
        if (!window.asbBookmarkSync) return [];
        return window.asbBookmarkSync.readVisibleBookmarks();
    };

    /* The ribbon itself is drawn by .has-bookmark::before, and a pseudo-element
       cannot be told apart from the paragraph it belongs to once a click lands.
       So the flag gets a real button over it: empty, absolutely positioned in
       the same gutter, and the thing that actually receives the tap. Empty
       matters -- the highlight offsets are measured as a count of characters in
       the paragraph, and a button with no text in it adds none.

       The button must not be the last thing in the paragraph. A block whose last
       box stands out of the flow no longer ends with a line of text, and the
       engine then justifies the line before it as if it were a middle one: on a
       700px column a 97px closing line became 700px, throwing the paragraph's
       last word to the far edge. So the block is handed back one in-flow box.

       What that box is made of matters just as much. An empty inline element
       clears the stretch but is also a break opportunity, and the last word of a
       bookmarked paragraph climbed into the line above -- 2 of this page's 27
       paragraphs re-wrapped at the desktop measure, 3 at the phone's. A text node
       holding one word joiner has no width and allows no break, so nothing moves:
       measured over all 27 paragraphs at both measures, the line geometry with a
       bookmark came out identical to the geometry without one. Its one cost is an
       invisible character at the very end of a bookmarked paragraph, which sits
       after every offset a highlight is measured against. */
    const BOOKMARK_ANCHOR = '\u2060';

    window.paintBookmarks = () => {
        document.querySelectorAll('.has-bookmark').forEach(el => el.classList.remove('has-bookmark'));
        document.querySelectorAll('.para-bookmark-btn').forEach(btn => {
            const next = btn.nextSibling;
            if (next && next.nodeType === 3 && next.data === BOOKMARK_ANCHOR) next.remove();
            btn.remove();
        });
        getBookmarks().forEach(b => {
            const el = document.getElementById(b.id);
            if (!el) return;
            el.classList.add('has-bookmark');
            const btn = document.createElement('button');
            btn.type = 'button';
            btn.className = 'para-bookmark-btn';
            btn.setAttribute('aria-label', 'برداشتن نشان');
            btn.title = 'برداشتن نشان';
            el.appendChild(btn);
            el.appendChild(document.createTextNode(BOOKMARK_ANCHOR));
        });
    };

    window.toggleBookmarkForSelection = (range) => {
        if (!range) return;
        const node = range.startContainer;
        const el = node.nodeType === 1 ? node : node.parentElement;
        const para = el ? el.closest('[id^="p-"]') : null;
        if (!para) {
            showReadingToast('نشان فقط روی بندهای متن می‌نشیند.', 2000);
            return;
        }
        if (!window.asbBookmarkSync) {
            showReadingToast(annotationDeleteFailedText, 3000);
            return;
        }

        const result = window.asbBookmarkSync.addBookmark({
            id: para.id,
            text: (range.toString() || para.textContent || '').trim().substring(0, 90),
            at: Date.now()
        });
        if (!result || !result.ok) {
            showReadingToast(bookmarkAddFailedText, 3000);
            return;
        }
        if (result.duplicate) {
            showReadingToast('این بخش از قبل نشان دارد.', 2000);
            return;
        }

        if (window.asbCloudSync && window.asbCloudSync.pushBookmarks) {
            window.asbCloudSync.pushBookmarks();
        }
        window.paintBookmarks();
        showReadingToast('نشان‌دار شد.', 1500);
    };

    /* Module 19c loads after this section, so the first paint waits for the
       rest of the DOMContentLoaded body to finish. */
    if (typeof queueMicrotask === 'function') {
        queueMicrotask(() => window.paintBookmarks());
    } else {
        setTimeout(() => window.paintBookmarks(), 0);
    }

    /* A repaint while the reader is choosing text, reading a note card or
       typing in the editor is an interruption that can also steal the words
       out from under them. Mark the refresh pending and run it when the
       visible surface closes. */
    let annotationRefreshPending = false;
    let annotationRefreshPendingPull = false;

    const annotationRefreshBlocked = () => {
        if (noteCard && noteCard.classList.contains('active')) return true;
        if (noteModal && noteModal.classList.contains('active')) return true;
        if (activeSelectionRange && !activeSelectionRange.collapsed) return true;
        if (typeof window.asbReaderHasSelection === 'function' && window.asbReaderHasSelection()) return true;
        return false;
    };

    const repaintAnnotations = () => {
        restoreHighlightsFromStorage();
        if (notesPanelBody) renderAnnotationsPanel();
    };

    const refreshAnnotations = (pull) => {
        if (annotationRefreshBlocked()) {
            annotationRefreshPending = true;
            annotationRefreshPendingPull = annotationRefreshPendingPull || !!pull;
            return;
        }
        annotationRefreshPending = false;
        annotationRefreshPendingPull = false;

        const finish = () => {
            if (annotationRefreshBlocked()) {
                annotationRefreshPending = true;
                annotationRefreshPendingPull = annotationRefreshPendingPull || !!pull;
                return;
            }
            repaintAnnotations();
        };

        if (pull && window.asbCloudSync && window.asbCloudSync.pullHighlights) {
            window.asbCloudSync.pullHighlights().then(finish, finish);
        } else {
            finish();
        }
    };

    resumeDeferredAnnotationRefresh = () => {
        if (!annotationRefreshPending || annotationRefreshBlocked()) return;
        refreshAnnotations(annotationRefreshPendingPull);
    };

    document.addEventListener('selectionchange', () => {
        if (annotationRefreshPending) resumeDeferredAnnotationRefresh();
    });

    /* On an inline text page nobody presses a button to bring the marks out,
       so the saved highlights are painted at once and the cloud copies are
       asked for here -- the same welcome entering reading mode gives a
       reader page. */
    if (inlineMode) {
        /* Module 19b owns the pending-deletion queue and loads after this
           section. Let the current callback finish so the first paint can
           filter a queued deletion instead of showing the stale mark. */
        Promise.resolve().then(() => restoreHighlightsFromStorage());

        /* File 15 and the sync engine load after this one. This page used to
           get its first cloud pull from the INITIAL_SESSION event; that event
           is no longer broadcast for the same reader, so wait for auth here
           instead. The build runs every section inside one DOMContentLoaded
           callback, and asbAuthClient is a const defined earlier in this same
           block; the guard covers a build or load anomaly, not the normal
           order. A retry runs after the current stack, by which time a late
           binding would be initialized. */
        const pullInlineAnnotations = (attempt = 0) => {
            try {
                asbAuthClient().then(() => {
                    try {
                        if (window.asbCloudSync && window.asbCloudSync.pullHighlights) {
                            refreshAnnotations(true);
                        }
                    } catch (err) {
                        console.error('Inline annotation pull failed:', err);
                    }
                }).catch(err => {
                    console.error('Inline annotation pull failed:', err);
                });
            } catch (err) {
                if (attempt < 3) {
                    setTimeout(() => pullInlineAnnotations(attempt + 1), 250);
                    return;
                }
                console.error('Inline annotation pull setup failed:', err);
            }
        };
        if (document.readyState === 'loading') {
            document.addEventListener('DOMContentLoaded', pullInlineAnnotations, { once: true });
        } else {
            pullInlineAnnotations();
        }

        /* The sync engine loads after this section; let this callback finish
           before asking it for the page's saved bookmarks. */
        Promise.resolve().then(() => {
            if (window.asbCloudSync && window.asbCloudSync.pullBookmarks) {
                window.asbCloudSync.pullBookmarks().then(() => window.paintBookmarks());
            }
        });
    }

    window.addEventListener('storage', (event) => {
        const bookmarkKey = window.asbBookmarkSync
            ? window.asbBookmarkSync.bookmarkStorageKey()
            : null;
        if (bookmarkKey && event.key === bookmarkKey) {
            window.paintBookmarks();
            renderAnnotationsPanel();
            return;
        }
        if (event.key !== highlightsKey) return;
        refreshAnnotations(false);
    });

    window.addEventListener('asb-auth-changed', () => {
        if (!document.body.classList.contains('reading-mode-active') && !inlineMode) return;
        refreshAnnotations(true);
    });

}

/* ==========================================================================
   Touch selection
   --------------------------------------------------------------------------
   Long-pressing text on a phone hands it to Android or iOS, which draws its
   own selection and its own bar of Copy / Share / Web Search over the page.
   That bar cannot be styled, moved or refused while their selection is kept:
   the selection and the bar are one feature, and turning off user-select
   turns off both.

   So the reader turns theirs off and does the work itself. A long press finds
   the word under the finger, the chosen run is painted from the range's own
   rectangles, and two handles let the reader widen it. What comes out is a
   plain Range handed to window.asbSetReaderRange, which is the same door the
   desktop's selectionchange uses, so highlighting, notes, bookmarks and the
   share card never learn that anything changed.

   Nothing here runs on a device with a mouse.
   ========================================================================== */
(() => {
    if (!ASB_TOUCH_LIKE) return;

    const LONG_PRESS_MS = 380;      // below this a scroll flick starts selecting
    const MOVE_TOLERANCE = 12;      // px of drift still counted as a press
    const HANDLE_REACH = 22;        // px above a handle where the caret is read

    /* A word in Persian holds the zero width non-joiner: "می‌رود" is one word
       and breaking on the joiner would select half of it. Digits and the
       Arabic diacritics count too, and an apostrophe inside a Latin word. */
    const WORD_CHAR = /[\p{L}\p{N}‌‍ً-ْ'’]/u;

    let stream = null;
    let layer = null, startHandle = null, endHandle = null;
    let range = null;
    let dragging = null;             // 'start' | 'end' | null
    let pressTimer = null, pressX = 0, pressY = 0;
    let keepThroughRelease = false;
    let rafPending = false;
    let beginAt = 0;                 // when the current selection was born
    let clearedAt = 0;               // when it was last put away

    const strm = () => document.querySelector('.ereader-text-stream');

    const buildLayer = () => {
        if (layer) return;
        layer = document.createElement('div');
        layer.className = 'asb-sel-layer';
        layer.setAttribute('aria-hidden', 'true');
        startHandle = document.createElement('div');
        startHandle.className = 'asb-sel-handle asb-sel-handle-start';
        endHandle = document.createElement('div');
        endHandle.className = 'asb-sel-handle asb-sel-handle-end';
        layer.appendChild(startHandle);
        layer.appendChild(endHandle);
        document.body.appendChild(layer);
        bindHandle(startHandle, 'start');
        bindHandle(endHandle, 'end');
    };

    /* Chrome and Firefox spell this differently and neither is going away. */
    const caretAt = (x, y) => {
        let node = null, offset = 0;
        if (document.caretPositionFromPoint) {
            const pos = document.caretPositionFromPoint(x, y);
            if (!pos) return null;
            node = pos.offsetNode; offset = pos.offset;
        } else if (document.caretRangeFromPoint) {
            const r = document.caretRangeFromPoint(x, y);
            if (!r) return null;
            node = r.startContainer; offset = r.startOffset;
        } else {
            return null;
        }
        if (!node || node.nodeType !== Node.TEXT_NODE) return null;
        if (!stream || !stream.contains(node)) return null;
        /* The paywall box sits inside the text stream, so without this a long
           press on its own wording selected it and raised the highlight
           toolbar over the buy button. Nothing in that box is story text. */
        const host = node.parentElement;
        if (host && host.closest('.paywall-overlay, .story-support-box, .story-end-mark')) return null;
        return { node, offset };
    };

    /* A press lands between two letters, and selecting nothing would be a
       shrug. It grows to the whole word, and if the finger came down on a
       space it takes the word before it rather than giving up. */
    const wordRangeAt = (x, y) => {
        const hit = caretAt(x, y);
        if (!hit) return null;
        const text = hit.node.nodeValue;
        let s = hit.offset, e = hit.offset;
        while (s > 0 && WORD_CHAR.test(text[s - 1])) s--;
        while (e < text.length && WORD_CHAR.test(text[e])) e++;
        if (s === e) {
            while (s > 0 && !WORD_CHAR.test(text[s - 1])) s--;
            e = s;
            while (s > 0 && WORD_CHAR.test(text[s - 1])) s--;
        }
        if (s === e) return null;
        const r = document.createRange();
        try {
            r.setStart(hit.node, s);
            r.setEnd(hit.node, e);
        } catch (err) { return null; }
        return r;
    };

    /* The painted run is the range's own rectangles, one per line, so it
       follows the text through any font size, line height or column width
       without being told any of them. The layer is fixed to the viewport and
       the rectangles are viewport coordinates, so there is no scroll
       arithmetic to get wrong -- only a redraw when the page moves. */
    const draw = () => {
        if (!layer) return;
        layer.querySelectorAll('.asb-sel-rect').forEach(n => n.remove());
        if (!range || range.collapsed) {
            layer.classList.remove('is-active');
            return;
        }
        const rects = Array.from(range.getClientRects())
            .filter(r => r.width > 0.5 && r.height > 0.5);
        if (!rects.length) {
            layer.classList.remove('is-active');
            return;
        }
        const frag = document.createDocumentFragment();
        for (const r of rects) {
            const d = document.createElement('div');
            d.className = 'asb-sel-rect';
            d.style.left = r.left + 'px';
            d.style.top = r.top + 'px';
            d.style.width = r.width + 'px';
            d.style.height = r.height + 'px';
            frag.appendChild(d);
        }
        layer.insertBefore(frag, startHandle);

        /* The run reads right to left, so the rectangle that starts it is the
           first one in document order and its leading edge is its right side.
           Asking the element for its direction rather than assuming it keeps
           an English quotation inside a Persian work behaving. */
        const first = rects[0], last = rects[rects.length - 1];
        const container = range.startContainer.parentElement || stream;
        const rtl = getComputedStyle(container).direction === 'rtl';

        /* A grip stands the height of the line it holds, so it is given that
           line rather than a single point to sit on. */
        const startX = rtl ? first.right : first.left;
        const endX = rtl ? last.left : last.right;
        place(startHandle, startX, first.top, first.height);
        place(endHandle, endX, last.top, last.height);

        /* Two beads on the same line, on a passage of one short word, would
           sit on top of each other. When that is about to happen the opening
           bead goes above its line and the closing one stays below, so the two
           are never in the same place at once. Only then: on anything longer
           than a word both stay where a reader expects them. */
        const sameLine = Math.abs(first.top - last.top) < 2;
        const tooClose = sameLine && Math.abs(startX - endX) < BEAD_CLEARANCE;
        startHandle.classList.toggle('is-lifted', tooClose);

        layer.classList.add('is-active');

        if (!dragging && window.asbPlaceReaderTooltip) window.asbPlaceReaderTooltip(rects);
    };

    /* The column's margin is what normally keeps a grip on the screen. This is
       the last resort, for a reader who has made the text very large on a very
       narrow phone and pushed a line past where the margin can help. */
    const BEAD_HALF = 10;
    /* Below this the two beads would overlap, so one of them moves. Two bead
       widths and a little air. */
    const BEAD_CLEARANCE = 34;

    const place = (el, x, y, lineHeight) => {
        const limit = document.documentElement.clientWidth;
        const clamped = Math.max(BEAD_HALF, Math.min(limit - BEAD_HALF, x));
        el.style.left = clamped + 'px';
        el.style.top = (y - 6) + 'px';
        el.style.setProperty('--asb-line', lineHeight + 'px');
    };

    const redraw = () => {
        if (rafPending) return;
        rafPending = true;
        requestAnimationFrame(() => { rafPending = false; draw(); });
    };

    const publish = () => {
        if (window.asbSetReaderRange) window.asbSetReaderRange(range);
    };

    const clear = () => {
        if (range) clearedAt = Date.now();
        range = null;
        dragging = null;
        keepThroughRelease = false;
        draw();
        if (window.asbSetReaderRange) window.asbSetReaderRange(null);
    };

    const begin = (x, y) => {
        const r = wordRangeAt(x, y);
        if (!r) return;
        /* The finger that made this selection is still down. Its release must
           not be read as a tap somewhere else. */
        keepThroughRelease = true;
        beginAt = Date.now();
        buildLayer();
        range = r;
        draw();
        publish();
        if (navigator.vibrate) { try { navigator.vibrate(12); } catch (e) { } }
    };

    /* Dragging a handle moves one edge and leaves the other alone. If the
       reader drags one past the other the two swap roles, which is what every
       other selection on every platform does and what a hand expects. */
    const bindHandle = (el, which) => {
        el.addEventListener('touchstart', (e) => {
            e.preventDefault();
            e.stopPropagation();
            dragging = which;
            /* Out of the way while the passage is being sized, so it never
               ends up sitting under the thumb doing the sizing. */
            if (window.asbHideReaderTooltipWhileDragging) window.asbHideReaderTooltipWhileDragging();
        }, { passive: false });

        el.addEventListener('touchmove', (e) => {
            if (!dragging || !range) return;
            e.preventDefault();
            e.stopPropagation();
            const t = e.touches[0];
            const hit = caretAt(t.clientX, t.clientY - HANDLE_REACH);
            if (!hit) return;
            const next = range.cloneRange();
            try {
                if (dragging === 'start') next.setStart(hit.node, hit.offset);
                else next.setEnd(hit.node, hit.offset);
            } catch (err) { return; }
            if (next.collapsed) {
                const swapped = range.cloneRange();
                try {
                    if (dragging === 'start') {
                        swapped.setStart(range.endContainer, range.endOffset);
                        swapped.setEnd(hit.node, hit.offset);
                    } else {
                        swapped.setStart(hit.node, hit.offset);
                        swapped.setEnd(range.startContainer, range.startOffset);
                    }
                } catch (err2) { return; }
                if (swapped.collapsed) return;
                range = swapped;
                dragging = dragging === 'start' ? 'end' : 'start';
            } else {
                range = next;
            }
            redraw();
        }, { passive: false });

        const release = () => { if (dragging) { dragging = null; publish(); draw(); } };
        el.addEventListener('touchend', release);
        el.addEventListener('touchcancel', release);
    };

    const arm = () => {
        stream = strm();
        if (!stream) return;
        document.body.classList.add('asb-touch-select');

        /* The WebView behind an installed PWA answers a long press with its
           own context menu, and raising it cuts the touch stream short. The
           reader draws its own selection, so the menu has nothing to offer
           here. */
        stream.addEventListener('contextmenu', (e) => e.preventDefault());

        stream.addEventListener('touchstart', (e) => {
            if (e.touches.length !== 1) return;
            const t = e.touches[0];
            pressX = t.clientX; pressY = t.clientY;
            clearTimeout(pressTimer);
            pressTimer = setTimeout(() => begin(pressX, pressY), LONG_PRESS_MS);
        }, { passive: true });

        /* A press that turns into a scroll is a scroll. Without this the
           reader could not move down the page without selecting a word. */
        stream.addEventListener('touchmove', (e) => {
            if (!pressTimer) return;
            const t = e.touches[0];
            if (Math.abs(t.clientX - pressX) > MOVE_TOLERANCE ||
                Math.abs(t.clientY - pressY) > MOVE_TOLERANCE) {
                clearTimeout(pressTimer); pressTimer = null;
            }
        }, { passive: true });

        const stopTimer = () => { clearTimeout(pressTimer); pressTimer = null; };
        stream.addEventListener('touchend', stopTimer, { passive: true });
        stream.addEventListener('touchcancel', stopTimer, { passive: true });

        /* A tap anywhere that is not the toolbar or a grip puts the selection
           away, the way it does on any phone.

           This used to decide by asking what word lay under the finger, and
           keeping the selection when the answer was a word already inside it.
           That reading stopped working the moment the grips grew to a size a
           thumb can hold: the grip's own box now covers the word it holds, so
           the question came back "no word here" and the release that had just
           made the selection went on to throw it away. The gesture is asked
           about directly instead, which is not something a change of layout
           can quietly break. */
        document.addEventListener('touchend', (e) => {
            if (!range) return;
            if (keepThroughRelease) { keepThroughRelease = false; return; }
            /* A WebView behind an installed PWA can deliver a second, late
               touchend after the long press -- the first release already
               consumed keepThroughRelease, and this one must not be read as
               the tap that puts the selection away. */
            if (Date.now() - beginAt < 350) return;
            if (dragging) return;
            const el = e.target;
            if (el && el.closest && (el.closest('.asb-sel-handle') ||
                el.closest('.text-selection-tooltip') ||
                el.closest('.auth-modal-overlay') ||
                el.closest('.ereader-settings-wrapper') ||
                el.closest('.share-card-box'))) return;
            clear();
        }, { passive: true });

        // The painted run is in viewport coordinates, so it has to follow.
        const scroller = document.querySelector('.content-teaser-scrollable') || window;
        scroller.addEventListener('scroll', redraw, { passive: true });
        window.addEventListener('scroll', redraw, { passive: true });
        window.addEventListener('resize', redraw, { passive: true });
        window.addEventListener('orientationchange', redraw, { passive: true });
    };

    const disarm = () => {
        document.body.classList.remove('asb-touch-select');
        clear();
    };

    window.asbTouchSelection = {
        clear,
        redraw,
        isActive: () => !!(range && !range.collapsed),
        clearedAt: () => clearedAt
    };

    /* Reading mode is entered and left long after this file runs, and the text
       stream is rebuilt when a paid chapter arrives, so the engine watches for
       the class rather than being told. */
    const sync = () => {
        /* Reading mode, or an inline text page: both carry a text stream a
           finger can select -- a finger, mind, not a mouse. Arming the touch
           engine on a desktop painted user-select:none over the whole stream
           and the reader's own selection died with it. */
        if (ASB_TOUCH_LIKE
            && (document.body.classList.contains('reading-mode-active')
                || document.body.classList.contains('asb-inline-text'))) {
            if (!document.body.classList.contains('asb-touch-select') || strm() !== stream) arm();
        } else if (document.body.classList.contains('asb-touch-select')) {
            disarm();
        }
    };
    new MutationObserver(sync).observe(document.body, { attributes: true, attributeFilter: ['class'] });
    document.addEventListener('DOMContentLoaded', sync);
    sync();
})();