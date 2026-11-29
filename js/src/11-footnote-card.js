    // ==========================================================================
    // 11. Footnote Card
    // ==========================================================================
    (() => {
        const card = document.getElementById('fn-card');
        if (!card) return;
        const caret = card.querySelector('.fn-card-caret');
        const titleEl = document.getElementById('fn-card-title');
        const bodyEl = document.getElementById('fn-card-body');
        const closeBtn = document.getElementById('fn-card-close');
        const indexBtn = document.getElementById('fn-card-index');
        const footEl = card.querySelector('.fn-card-foot');

        const EDGE = 8;   /* what the card keeps clear of the viewport edge */
        const GAP = 12;   /* between the number and the card, or its caret */

        let anchor = null;

        const noteItems = () =>
            Array.from(document.querySelectorAll('.story-body .footnote li[id^="fn-"]'));

        const close = () => {
            card.classList.remove('active');
            card.setAttribute('aria-hidden', 'true');
            anchor = null;
        };

        /* The card hangs over the number that called it, and the caret has to
           point at the number rather than sit in the middle of the card -- so
           the card is clamped to the viewport first and the caret is placed
           inside it afterwards. Only when there is no room above does the card
           turn and hang below. */
        const place = () => {
            if (!anchor) return;
            const r = anchor.getBoundingClientRect();
            const w = card.offsetWidth;
            const h = card.offsetHeight;
            const vw = window.innerWidth;
            const vh = window.innerHeight;

            let top = r.top - h - GAP;
            const below = top < EDGE;
            if (below) top = r.bottom + GAP;
            /* And always inside the window. A number that has been scrolled out
               of sight has nothing for the caret to point at, but a card drawn
               off the screen is simply a card that never came. */
            top = Math.max(EDGE, Math.min(top, Math.max(EDGE, vh - h - EDGE)));

            let left = r.left + r.width / 2 - w / 2;
            left = Math.min(Math.max(left, EDGE), Math.max(EDGE, vw - w - EDGE));

            card.style.top = `${Math.round(top)}px`;
            card.style.left = `${Math.round(left)}px`;
            const point = Math.min(Math.max(r.left + r.width / 2 - left, 18), w - 18);
            caret.style.left = `${Math.round(point - caret.offsetWidth / 2)}px`;
            card.classList.toggle('below', below);
        };

        const open = (link) => {
            if (!link) return false;
            const id = (link.getAttribute('href') || '').slice(1);
            const li = id ? document.getElementById(id) : null;
            /* On a paid work the list at the foot of the story sits behind the
               paywall, so a reader who has not bought it has the numbers but
               not the list. The build also writes each note's words onto its
               number (data-tooltip), and those are enough for the card. */
            const fallback = li ? '' : (link.getAttribute('data-tooltip') || '').trim();
            if (!li && !fallback) return false;

            /* A second tap on the same number puts the card away, the way a
               marker toggles everywhere else in this reader. */
            if (anchor === link && card.classList.contains('active')) {
                close();
                return true;
            }

            if (!li) {
                titleEl.textContent = 'پانویس';
                footEl.hidden = true;
                bodyEl.textContent = '';
                const p = document.createElement('p');
                /* The same test the build uses for the list (direction_patch.py):
                   any Persian makes it right to left, otherwise left to right. */
                p.setAttribute('dir', /[\u0600-\u06FF\u0750-\u077F\u08A0-\u08FF\uFB50-\uFDFF\uFE70-\uFEFF]/.test(fallback) ? 'rtl' : 'ltr');
                p.textContent = fallback;
                bodyEl.appendChild(p);
                bodyEl.scrollTop = 0;
                anchor = link;
                card.setAttribute('aria-hidden', 'false');
                card.classList.add('active');
                place();
                return true;
            }

            const items = noteItems();
            /* The title's starred note is not one of the numbered ones, so it
               is neither counted nor given a number of its own. */
            const numbered = items.filter(i => !i.classList.contains('title-note'));
            const at = numbered.indexOf(li);
            /* One note needs neither a count nor an index: «پانویس ۱ از ۱» states
               what the card already shows, and a list of one is the card. */
            const single = items.length < 2;
            titleEl.textContent = single || at < 0 || numbered.length < 2
                ? 'پانویس'
                : `پانویس ${toPersianDigits(at + 1)} از ${toPersianDigits(numbered.length)}`;
            footEl.hidden = single;

            /* The note is cloned out of the list at the foot of the story, not
               read back out of a duplicated attribute: the list holds the
               markup -- the emphasis around a title, a link -- and the card
               keeps it, while the back-arrow is the list's own plumbing and
               means nothing up here. */
            bodyEl.textContent = '';
            const src = li.querySelector('p') || li;
            const p = document.createElement('p');
            p.setAttribute('dir', li.getAttribute('dir') || 'rtl');
            src.childNodes.forEach(node => {
                if (node.nodeType === 1 && node.classList.contains('footnote-backref')) return;
                p.appendChild(node.cloneNode(true));
            });
            bodyEl.appendChild(p);
            bodyEl.scrollTop = 0;

            anchor = link;
            card.setAttribute('aria-hidden', 'false');
            card.classList.add('active');
            place();
            return true;
        };

        document.addEventListener('click', (e) => {
            const target = e.target;
            if (!target || !target.closest) return;
            if (card.classList.contains('active') && card.contains(target)) return;

            if (open(target.closest('a.footnote-ref'))) {
                /* The engine answers every in-page anchor by scrolling the
                   reader to it, which is the jump this card exists to spare the
                   reader. Catching the tap here, before it reaches the engine,
                   is what keeps the story where it was. */
                e.preventDefault();
                e.stopPropagation();
                return;
            }

            if (card.classList.contains('active')) close();
        }, true);

        if (closeBtn) {
            closeBtn.addEventListener('click', (e) => {
                e.preventDefault();
                close();
            });
        }

        if (indexBtn) {
            indexBtn.addEventListener('click', (e) => {
                e.preventDefault();
                close();
                const list = document.querySelector('.story-body .footnote');
                if (list) list.scrollIntoView({ behavior: 'smooth', block: 'start' });
            });
        }

        document.addEventListener('keydown', (e) => {
            if (e.key === 'Escape' && anchor) close();
        });

        /* The card belongs to its number, so it goes where the number goes: a
           scroll or a resize moves it along, and one that carries the number off
           the screen takes the card with it. */
        let frame = 0;
        const onMove = () => {
            if (!anchor || frame) return;
            frame = requestAnimationFrame(() => {
                frame = 0;
                if (!anchor) return;
                const r = anchor.getBoundingClientRect();
                if (!r.width || r.bottom < 0 || r.top > window.innerHeight) close();
                else place();
            });
        };
        document.addEventListener('scroll', onMove, true);
        window.addEventListener('resize', onMove);
    })();
