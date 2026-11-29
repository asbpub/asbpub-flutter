    // ==========================================================================
    // 29. Preorder: the countdowns, the buy proxies, the announcement bar,
    // the paywall-exit proxy, and the excerpt carousel
    //
    // Five small jobs, none of which any other file wanted:
    //
    //   1. Every .asb-cd on the page counts down. The landing page has two
    //      (the hero and the sticky bar) and the home page has one. An older
    //      driver that shared this file counted down the lone countdown of
    //      the old pre-launch block; when that block left the story templates,
    //      the old driver left with it and this plural clock took over as
    //      the only one.
    //
    //   2. The visible buy buttons on the landing page carry data-pl-buy and
    //      pass their click to the real #purchase-premium-btn, which is kept
    //      off screen. 16-premium-content-payments.js therefore needs no
    //      branch and no knowledge that a landing page exists.
    //
    //   3. The announcement bar closes, and stays closed for the rest of the
    //      visit.
    //
    //   4. The paywall's exit button is a proxy like the buy buttons:
    //      #paywall-exit-btn forwards its click to #exit-reading-mode, which
    //      lives in the reader chrome.
    //
    // Every part checks for its own markup first, so on the other several
    // hundred pages of the site this file does nothing at all.
    // ==========================================================================

    const paywallExit = document.getElementById('paywall-exit-btn');
    if (paywallExit) {
        paywallExit.addEventListener('click', () => {
            const exitBtn = document.getElementById('exit-reading-mode');
            if (exitBtn) exitBtn.click();
        });
    }

    (() => {

        const faDigits = (n) => String(n).replace(/[0-9]/g, (d) => '۰۱۲۳۴۵۶۷۸۹'[d]);
        const pad2 = (n) => faDigits(String(n).padStart(2, '0'));

        // ----------------------------------------------------------------------
        // 1. Countdowns
        // ----------------------------------------------------------------------
        const clocks = Array.from(document.querySelectorAll('.asb-cd[data-release]'))
            .map((box) => {
                const target = new Date(box.dataset.release).getTime();
                if (!Number.isFinite(target)) return null;
                return {
                    box,
                    target,
                    fields: {
                        days: box.querySelector('[data-cd="days"]'),
                        hours: box.querySelector('[data-cd="hours"]'),
                        minutes: box.querySelector('[data-cd="minutes"]'),
                        seconds: box.querySelector('[data-cd="seconds"]')
                    }
                };
            })
            .filter(Boolean);

        if (clocks.length) {
            let timer = null;

            const paint = () => {
                let anyLeft = false;

                clocks.forEach((c) => {
                    const left = c.target - Date.now();

                    if (left <= 0) {
                        /* The clock reaching zero is not the release: the page is
                           still the landing page until the next build runs and
                           renders the work through the ordinary template. So the
                           box says the date has come and stops, rather than
                           pretending a "read" button exists. */
                        if (!c.box.classList.contains('is-live')) {
                            c.box.classList.add('is-live');
                            c.box.innerHTML = '<span class="cd-live">منتشر شد</span>';
                        }
                        return;
                    }

                    anyLeft = true;
                    const s = Math.floor(left / 1000);
                    // A box is free to leave out any of the four. The day is padded
                    // like the rest: «۰۹ روز» reads as a clock, «۹ روز» reads as a
                    // sentence -- and a clock is what this box is.
                    if (c.fields.days) c.fields.days.textContent = pad2(Math.floor(s / 86400));
                    if (c.fields.hours) c.fields.hours.textContent = pad2(Math.floor(s / 3600) % 24);
                    if (c.fields.minutes) c.fields.minutes.textContent = pad2(Math.floor(s / 60) % 60);
                    if (c.fields.seconds) c.fields.seconds.textContent = pad2(s % 60);
                });

                if (!anyLeft && timer !== null) {
                    clearInterval(timer);
                    timer = null;
                }
            };

            /* timer is declared above the first paint, and with let. The other
               countdown in this bundle once cleared a const that had not been
               reached yet when the release moment was already past, and took
               every file below it in the bundle down with the exception.

               The first paint happens before the interval starts, so the boxes
               are never blank for a second; and the interval is only started at
               all if something is still ahead. */
            paint();
            if (clocks.some((c) => c.target - Date.now() > 0)) {
                timer = setInterval(paint, 1000);
            }
        }

        // ----------------------------------------------------------------------
        // 2. The buy proxies
        // ----------------------------------------------------------------------
        const buyProxies = document.querySelectorAll('[data-pl-buy]');

        if (buyProxies.length) {
            const realBuy = () => document.getElementById('purchase-premium-btn');

            buyProxies.forEach((btn) => {
                btn.addEventListener('click', () => {
                    const real = realBuy();
                    /* click() on a hidden button still runs its handler; the
                       button is only invisible, not disabled. 16-... has already
                       decided by now whether that handler opens the payment
                       dialog or the sign-in box. */
                    if (real) real.click();
                });
            });
        }

        // ----------------------------------------------------------------------
        // 5. The excerpt carousel on the landing page
        // ----------------------------------------------------------------------
        const exTrack = document.querySelector('.pl-ex-track');
        if (exTrack) {
            const exWrap = exTrack.closest('.pl-ex-carousel');
            const nextBtn = exWrap && exWrap.querySelector('.carousel-nav--next');
            const prevBtn = exWrap && exWrap.querySelector('.carousel-nav--prev');

            /* The story page's excerpts are a small deck (10-markdown.css,
               2026-11-20): every leaf in one grid cell, the front one
               straight, two tilted behind. A turn slides the front leaf off
               towards the side it was turned to and the deck closes up, the
               same in both directions. It loops, so neither arrow is ever
               spent. Arrows, a swipe or the arrow keys turn it. */
            const isDeck = !!exTrack.closest('.teaser-cards');
            if (isDeck) {
                const leaves = Array.from(exTrack.querySelectorAll('.pl-excerpt'));
                const count = leaves.length;
                const pageNow = exWrap.querySelector('.pl-ex-page-now');
                const pageAll = exWrap.querySelector('.pl-ex-page-all');
                const pager = exWrap.querySelector('.pl-ex-pager');
                const reducedMq = window.matchMedia('(prefers-reduced-motion: reduce)');
                const LEAVE_MS = 230;
                let front = 0;
                let busy = false;

                const lay = () => {
                    leaves.forEach((leaf, k) => {
                        const pos = (k - front + count) % count;
                        leaf.dataset.pos = pos <= 2 ? String(pos) : 'far';
                        // Only the front leaf is in the reading order.
                        leaf.setAttribute('aria-hidden', pos === 0 ? 'false' : 'true');
                        leaf.querySelectorAll('button').forEach((b) => { b.tabIndex = pos === 0 ? 0 : -1; });
                    });
                    if (pageNow) pageNow.textContent = faDigits(front + 1);
                };

                const turn = (step) => {
                    if (busy || count < 2) return;
                    const leaving = leaves[front];
                    const settle = () => {
                        leaving.classList.remove('is-leaving-next', 'is-leaving-prev');
                        front = (front + step + count) % count;
                        lay();
                    };
                    if (reducedMq.matches) return settle();
                    busy = true;
                    leaving.classList.add(step > 0 ? 'is-leaving-next' : 'is-leaving-prev');
                    window.setTimeout(() => {
                        settle();
                        window.setTimeout(() => { busy = false; }, 120);
                    }, LEAVE_MS);
                };

                if (pageAll) pageAll.textContent = faDigits(count);
                if (nextBtn) nextBtn.hidden = count < 2;
                if (prevBtn) prevBtn.hidden = count < 2;
                if (pager) pager.hidden = count < 2;
                if (nextBtn) nextBtn.addEventListener('click', () => turn(1));
                if (prevBtn) prevBtn.addEventListener('click', () => turn(-1));

                /* In Persian the next leaf lies to the left: a swipe or the
                   left arrow key moves forward, the right one back. */
                exTrack.addEventListener('keydown', (e) => {
                    if (e.key === 'ArrowLeft') { e.preventDefault(); turn(1); }
                    else if (e.key === 'ArrowRight') { e.preventDefault(); turn(-1); }
                });
                let startX = null;
                let startY = 0;
                exTrack.addEventListener('pointerdown', (e) => {
                    if (e.pointerType === 'mouse') return;
                    startX = e.clientX;
                    startY = e.clientY;
                });
                exTrack.addEventListener('pointerup', (e) => {
                    if (startX === null) return;
                    const dx = e.clientX - startX;
                    const dy = e.clientY - startY;
                    startX = null;
                    if (Math.abs(dx) > 40 && Math.abs(dx) > Math.abs(dy)) turn(dx < 0 ? 1 : -1);
                });
                exTrack.addEventListener('pointercancel', () => { startX = null; });

                lay();
            } else if (nextBtn || prevBtn) {
                /* The same walk as the home shelves (17-carousel-…): now one
                   leaf of the page per step, since the cards are full width.
                   Smooth unless the reader asked for less motion; RTL runs
                   the scroll offset negative. */
                const reduced = window.matchMedia('(prefers-reduced-motion: reduce)').matches;
                const step = () => exTrack.clientWidth || 1;
                const dir = getComputedStyle(exTrack).direction === 'rtl' ? -1 : 1;

                if (nextBtn) nextBtn.addEventListener('click', () => {
                    exTrack.scrollBy({ left: dir * step(), behavior: reduced ? 'auto' : 'smooth' });
                });
                if (prevBtn) prevBtn.addEventListener('click', () => {
                    exTrack.scrollBy({ left: -dir * step(), behavior: reduced ? 'auto' : 'smooth' });
                });

                /* The page number under the sheet: «۲ از ۴». */
                const pageNow = exWrap.querySelector('.pl-ex-page-now');
                const pageAll = exWrap.querySelector('.pl-ex-page-all');
                const pageCount = exTrack.querySelectorAll('.pl-excerpt').length;
                if (pageAll) pageAll.textContent = faDigits(pageCount);
                const syncPage = () => {
                    if (!pageNow) return;
                    const idx = Math.min(pageCount - 1,
                        Math.round(Math.abs(exTrack.scrollLeft) / step()));
                    pageNow.textContent = faDigits(idx + 1);
                };

                /* An arrow at the end of its road fades back instead of lying. */
                const syncExArrows = () => {
                    syncPage();
                    const overflows = exTrack.scrollWidth - exTrack.clientWidth > 4;
                    if (nextBtn) nextBtn.hidden = !overflows;
                    if (prevBtn) prevBtn.hidden = !overflows;
                    if (!overflows) return;
                    const pos = Math.abs(exTrack.scrollLeft);
                    const max = exTrack.scrollWidth - exTrack.clientWidth;
                    if (nextBtn) nextBtn.classList.toggle('is-spent', pos >= max - 4);
                    if (prevBtn) prevBtn.classList.toggle('is-spent', pos <= 4);
                };
                /* On the story page every leaf is as deep as the deepest
                   (10-markdown.css), so the box never changes size; the
                   arrows sit at the leaves' middle. The landing page keeps
                   its own sheet. */
                const fitsLeaf = !!exTrack.closest('.teaser-cards');
                const fitLeaf = () => {
                    if (!fitsLeaf) return;
                    const card = exTrack.querySelector('.pl-excerpt');
                    if (!card) return;
                    const padTop = parseFloat(getComputedStyle(exTrack).paddingTop) || 0;
                    exWrap.style.setProperty('--ex-arrow-top',
                        `${exTrack.offsetTop + padTop + card.offsetHeight / 2}px`);
                };
                syncExArrows();
                fitLeaf();
                exTrack.addEventListener('scroll', () => { syncExArrows(); fitLeaf(); }, { passive: true });
                window.addEventListener('resize', () => { syncExArrows(); fitLeaf(); }, { passive: true });
                /* The clamp and the has-more mark depend on the web font. */
                if (document.fonts && document.fonts.ready) document.fonts.ready.then(fitLeaf);
                window.addEventListener('load', fitLeaf);
            }
        }

        // ----------------------------------------------------------------------
        // 5b. The story-page excerpt viewer
        //     The preview is clamped to five lines; the chevron opens the
        //     full text in a dialog (a bottom sheet on phones) that walks
        //     the leaves with its own prev/next and keeps the carousel
        //     underneath in step. The lock is the site-wide one.
        // ----------------------------------------------------------------------
        const drawerTrack = document.querySelector('.teaser-cards .pl-ex-track');
        const exOverlay = document.getElementById('excerpt-modal-overlay');
        if (drawerTrack && exOverlay) {
            const leaves = Array.from(drawerTrack.querySelectorAll('.pl-excerpt'));
            const exBody = document.getElementById('excerpt-modal-body');
            const exClose = exOverlay.querySelector('.excerpt-modal-close');
            let exCurrent = -1;
            let exCloseTimer = null;

            /* The scrollbar wakes up only while the reader is actually
               scrolling: .is-scrolling darkens the ochre thumb, and fades
               back half a second after the finger stops. */
            let exScrollTimer = null;
            exBody.addEventListener('scroll', () => {
                exBody.classList.add('is-scrolling');
                if (exScrollTimer) clearTimeout(exScrollTimer);
                exScrollTimer = setTimeout(() => exBody.classList.remove('is-scrolling'), 650);
            }, { passive: true });

            const faDigit = (n) => String(n).replace(/\d/g, (d) => '۰۱۲۳۴۵۶۷۸۹'[d]);

            /* The preview is clamped; a leaf whose clamped text really
                overflows earns its tongue. */
            const syncChevrons = () => {
                leaves.forEach((card) => {
                    const text = card.querySelector('.pl-excerpt-text');
                    if (!text) return;
                    const over = text.scrollHeight > text.clientHeight + 8;
                    card.classList.toggle('has-more', over);
                });
                /* Keep the arrows on the leaves' middle (5). */
                drawerTrack.dispatchEvent(new Event('scroll'));
            };

            /* Fills the viewer with leaf #idx. No navigation of its own: moving to
    another excerpt is the carousel's job, under its own arrows. */
            const showLeaf = (idx) => {
                const leaf = leaves[idx];
                const text = leaf.querySelector('.pl-excerpt-text');
                const source = leaf.querySelector('.pl-excerpt-source');
                if (exBody) {
                    const mark = document.createElement('span');
                    mark.className = 'pl-excerpt-mark';
                    mark.setAttribute('aria-hidden', 'true');
                    mark.textContent = '،،';
                    exBody.innerHTML = '';
                    exBody.appendChild(mark);
                    if (text) {
                        /* The prose keeps one wrapper element of its own: a
                           bare text node would slip past the
                           `.excerpt-modal-body > *` rtl rule (text nodes are
                           not elements) and inherit the scroller's ltr. */
                        const wrap = document.createElement('div');
                        wrap.className = 'excerpt-modal-text';
                        wrap.innerHTML = text.innerHTML;
                        exBody.appendChild(wrap);
                    }
                    if (source) {
                        const f = document.createElement('footer');
                        f.className = 'excerpt-modal-source';
                        f.textContent = source.textContent;
                        exBody.appendChild(f);
                    }
                    exBody.scrollTop = 0;
                }
            };

            const openViewer = (idx) => {
                showLeaf(idx, false);
                /* Escape any ancestor stacking context: the landing page
                    isolates .pl-main, and a z-index under isolation loses to
                    the bottom nav (1000) -- the sheet slides beneath it. On
                    body the overlay's 9999 wins over everything. */
                if (exOverlay.parentElement !== document.body) {
                    document.body.appendChild(exOverlay);
                }
                clearTimeout(exCloseTimer);
                exOverlay.hidden = false;
                requestAnimationFrame(() => exOverlay.classList.add('open'));
                /* The site-wide scroll lock: body.asb-modal-lock, with the
                    :has() lift onto html (21-reader-annotations.css). */
                document.body.classList.add('asb-modal-lock');
                if (exClose) exClose.focus();
            };

            const closeViewer = () => {
                exOverlay.classList.remove('open');
                document.body.classList.remove('asb-modal-lock');
                exCloseTimer = window.setTimeout(() => { exOverlay.hidden = true; }, 250);
                exCurrent = -1;
            };

            drawerTrack.addEventListener('click', (e) => {
                const btn = e.target.closest('.pl-ex-more');
                if (!btn) return;
                const idx = leaves.indexOf(btn.closest('.pl-excerpt'));
                if (idx >= 0) openViewer(idx);
            });

            /* Backdrop click closes; a click inside the dialog does not. */
            exOverlay.addEventListener('click', (e) => {
                if (e.target === exOverlay) closeViewer();
            });
            if (exClose) exClose.addEventListener('click', closeViewer);
            document.addEventListener('keydown', (e) => {
                if (e.key === 'Escape' && !exOverlay.hidden) closeViewer();
            });

            window.addEventListener('resize', syncChevrons);
            /* Fonts land after first paint; the clamp is a line count, so
                re-measure once they do. */
            if (document.fonts && document.fonts.ready) document.fonts.ready.then(syncChevrons);
            syncChevrons();
        }

        // ----------------------------------------------------------------------
        // 6. The first-visit reveal: each section opens as it arrives
        // ----------------------------------------------------------------------
        const plSections = document.querySelectorAll('.pl-main > section');
        if (plSections.length && 'IntersectionObserver' in window
            && !window.matchMedia('(prefers-reduced-motion: reduce)').matches) {
            plSections.forEach((sec) => sec.classList.add('pl-reveal'));
            const revealObs = new IntersectionObserver((entries) => {
                entries.forEach((en) => {
                    if (en.isIntersecting) {
                        en.target.classList.add('is-in');
                        revealObs.unobserve(en.target);
                    }
                });
            }, { threshold: 0.1, rootMargin: '0px 0px -6% 0px' });
            plSections.forEach((sec) => revealObs.observe(sec));
        }

        // ----------------------------------------------------------------------
        // 3. The announcement bar
        //
        //    The bar has no close button any more: nobody is being interrupted
        //    by it, so it simply stays for the whole visit and leaves by itself
        //    on release day (the countdown paints zeros and the band is not
        //    rebuilt once the release is past).
        // ----------------------------------------------------------------------

        // ----------------------------------------------------------------------
        // 7. The night sky drifts
        //
        // The landing page wears one page-wide sky (two fixed star layers in
        // 33-prelaunch-otp.css, .pl-main::before and ::after). This slides
        // both layers up as the reader scrolls, at two different speeds, so
        // every stretch of the page passes a different patch of sky. The
        // layers overhang the window by 45vh at each end, so the shift is
        // capped well inside that and no gap can ever open.
        // ----------------------------------------------------------------------
        if (document.body.classList.contains('preorder-landing')
            && !window.matchMedia('(prefers-reduced-motion: reduce)').matches) {

            const skyTick = () => {
                const far = Math.min(window.scrollY * 0.1, window.innerHeight * 0.38);
                const near = Math.min(window.scrollY * 0.22, window.innerHeight * 0.42);
                const root = document.documentElement.style;
                root.setProperty('--pl-sky-y', `${(-far).toFixed(1)}px`);
                root.setProperty('--pl-sky-y-2', `${(-near).toFixed(1)}px`);
            };

            let skyQueued = false;
            window.addEventListener('scroll', () => {
                if (skyQueued) return;
                skyQueued = true;
                requestAnimationFrame(() => {
                    skyTick();
                    skyQueued = false;
                });
            }, { passive: true });
            skyTick();
        }

    })();
