    // ==========================================================================
    // 08. Lightbox System
    //
    //     One overlay for the whole site. Every image that carries the
    //     .lightbox-trigger class -- story covers, magazine heroes, a
    //     landing page's original cover -- opens here. Clicking anywhere on
    //     the overlay (the dimmed backdrop or the enlarged image), pressing
    //     Escape, or tapping the round close button closes it. The scroll
    //     lock is the site-wide body.asb-modal-lock.
    //
    //     A pointer drag or a text selection that happens to end on the
    //     image must not open it: the opener checks that the pointer
    //     travelled less than a drag's worth and that the page has no live
    //     selection. The backdrop itself ignores selection, so nothing can
    //     be selected underneath while the overlay is up.
    // ==========================================================================
    const lightboxTriggers = document.querySelectorAll('.lightbox-trigger');
    if (lightboxTriggers.length > 0) {
        const overlay = document.createElement('div');
        overlay.className = 'lightbox-overlay';
        overlay.setAttribute('role', 'dialog');
        overlay.setAttribute('aria-modal', 'true');
        overlay.setAttribute('aria-label', 'نمایش تمام‌صفحه‌ی تصویر');
        overlay.setAttribute('tabindex', '-1');

        const img = document.createElement('img');
        img.className = 'lightbox-img';

        // A visible close button: touch readers have no Escape key, and the
        // whole-overlay click-away target is invisible to them.
        const closeBtn = document.createElement('button');
        closeBtn.type = 'button';
        closeBtn.className = 'lightbox-close';
        closeBtn.setAttribute('aria-label', 'بستن');
        closeBtn.innerHTML =
            '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" ' +
            'stroke-linecap="round" aria-hidden="true" focusable="false">' +
            '<line x1="18" y1="6" x2="6" y2="18"></line>' +
            '<line x1="6" y1="6" x2="18" y2="18"></line></svg>';

        overlay.append(closeBtn, img);
        document.body.appendChild(overlay);

        let lastTrigger = null;

        const closeLightbox = () => {
            if (!overlay.classList.contains('active')) return;
            overlay.classList.remove('active');
            document.body.classList.remove('asb-modal-lock');
            if (lastTrigger) {
                lastTrigger.focus({ preventScroll: true });
                lastTrigger = null;
            }
        };

        lightboxTriggers.forEach(trigger => {
            trigger.addEventListener('click', (e) => {
                // A pointer drag that ends on the image is reading intent,
                // not "open this". Touch fires no click after a real drag,
                // so the travel guard only ever has to speak for the mouse.
                if (trigger._lbDownX !== undefined) {
                    const dx = e.clientX - trigger._lbDownX;
                    const dy = e.clientY - trigger._lbDownY;
                    if ((dx * dx) + (dy * dy) > 25) return; // it was a drag
                }
                // A live text selection anywhere on the page wins: the
                // reader is copying, not enlarging.
                const sel = window.getSelection && window.getSelection();
                if (sel && !sel.isCollapsed && sel.rangeCount > 0) return;

                img.src = trigger.src;
                img.alt = trigger.alt
                overlay.classList.add('active');
                document.body.classList.add('asb-modal-lock');
                lastTrigger = trigger;
                overlay.focus();
            });
            // Remember where the press began, so the click handler can tell
            // a deliberate click from a pointer drag.
            trigger.addEventListener('pointerdown', (e) => {
                trigger._lbDownX = e.clientX;
                trigger._lbDownY = e.clientY;
            });
        });

        overlay.addEventListener('click', closeLightbox);
        closeBtn.addEventListener('click', closeLightbox);

        document.addEventListener('keydown', (e) => {
            if (e.key === 'Escape' && overlay.classList.contains('active')) {
                closeLightbox();
            }
        });

        // The closing transition keeps the overlay in the tree a moment
        // (visibility only flips at the end) -- let the enlarged image go
        // once it is truly gone.
        overlay.addEventListener('transitionend', (e) => {
            if (e.propertyName !== 'visibility' || overlay.classList.contains('active')) return;
            img.src = '';
        });
    }
