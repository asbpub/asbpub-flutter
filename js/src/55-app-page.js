// ==========================================================================
// 55. The app landing page (/app) and the ways in to it
// ==========================================================================
// Inside the Android app nothing points to this page: the reader already has
// what it offers. In a web app on an iPhone or a computer there is nothing
// left to install either. The web app on Android still leads here, because
// the Android app is the better of the two there.
//
// On the page itself: the reader's own device is painted gold, the QR card
// shows only on a computer, and the web-app buttons open the install sheet
// (20). The Android button names no version or size, as app stores do not.
(() => {
    const ua = navigator.userAgent || '';
    const inApp = ua.indexOf(' AsbApp/') !== -1;
    const isIOS = /iPhone|iPad|iPod/i.test(ua) || (/Macintosh/i.test(ua) && navigator.maxTouchPoints > 1);
    const isAndroid = /Android/i.test(ua);
    let standalone = false;
    try { standalone = window.matchMedia('(display-mode: standalone)').matches || navigator.standalone === true; } catch (e) { }
    const nothingToOffer = inApp || (standalone && !isAndroid);

    if (nothingToOffer) {
        /* Removed, not hidden: .footer-link sets display:block, which beats
           the hidden attribute. */
        document.querySelectorAll('.js-app-page-link').forEach((a) => a.remove());
    }

    if (!document.body.classList.contains('app-landing-page')) return;

    const platform = isIOS ? 'ios' : (isAndroid ? 'android' : 'desktop');
    if (platform === 'desktop') document.documentElement.classList.add('al-is-desktop');

    if (inApp) {
        const get = document.getElementById('al-get');
        const install = document.getElementById('install');
        if (get) get.hidden = true;
        if (install) install.hidden = true;
    }

    /* The reader's device first. */
    const lead = (container, selector) => {
        if (!container) return;
        const mine = container.querySelector(`${selector}[data-platform="${platform}"]`);
        if (mine) container.prepend(mine);
    };
    /* The three downloads keep one order everywhere (Android, iPhone,
       computer); only the reader's own is painted gold. */
    const get = document.getElementById('al-get');
    lead(document.getElementById('al-install-grid'), '.al-install-card');
    if (get && platform !== 'android') {
        get.querySelectorAll('.al-btn').forEach((b) => {
            b.classList.toggle('al-btn--primary', b.getAttribute('data-platform') === platform);
        });
    }
    document.querySelectorAll('.al-install-card').forEach((c) => {
        c.classList.toggle('al-install-card--main', c.getAttribute('data-platform') === platform);
    });

    /* «نصب وب‌برنامه»: the browser's own install sheet when it has one;
       otherwise the written guide for that device, brought into view and
       lit for a moment (an iPhone has no sheet at all, so it always lands
       on its two steps). */
    const showGuide = (which) => {
        const card = document.querySelector(`.al-install-card[data-platform="${which}"]`);
        if (!card) return;
        card.scrollIntoView({ behavior: 'smooth', block: 'center' });
        card.classList.remove('is-flash');
        void card.offsetWidth;
        card.classList.add('is-flash');
    };
    document.querySelectorAll('[data-install-webapp]').forEach((b) => {
        b.addEventListener('click', () => {
            const which = b.getAttribute('data-platform') || platform;
            if (which !== 'ios' && typeof window.asbInstallWebApp === 'function' && window.asbInstallWebApp()) return;
            showGuide(which === 'android' ? 'android' : which);
        });
    });

    /* Sections rise into place once as they come into view. Added here, not
       in the markup, so a page without this script shows everything. */
    if ('IntersectionObserver' in window) {
        const io = new IntersectionObserver((entries) => {
            entries.forEach((en) => {
                if (!en.isIntersecting) return;
                en.target.classList.add('is-in');
                io.unobserve(en.target);
            });
        }, { rootMargin: '0px 0px -8% 0px' });
        document.querySelectorAll('.al-why-card, .al-feature, .al-install-card').forEach((el) => {
            if (el.getBoundingClientRect().top < window.innerHeight) return;
            el.classList.add('al-reveal');
            io.observe(el);
        });
    }

    /* The picture viewer: any screen on the page opens large, and the arrows,
       a swipe or the keyboard walk through all of them in page order. */
    const shots = [];
    document.querySelectorAll('.al-phone img').forEach((img) => {
        const src = img.getAttribute('src');
        if (!src || shots.some((s) => s.src === src)) return;
        shots.push({ src, alt: img.getAttribute('alt') || '' });
    });
    const faNum = (n) => String(n).replace(/\d/g, (d) => '۰۱۲۳۴۵۶۷۸۹'[d]);
    const ICON = {
        close: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" aria-hidden="true"><path d="M18 6 6 18M6 6l12 12"/></svg>',
        right: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="m9 18 6-6-6-6"/></svg>',
        left: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="m15 18-6-6 6-6"/></svg>',
    };
    let viewer = null;
    let at = 0;
    let lastFocus = null;
    const paint = (dir) => {
        const img = viewer.querySelector('.al-viewer-img');
        const shot = shots[at];
        const swap = () => {
            img.src = shot.src;
            img.alt = shot.alt;
            viewer.querySelector('.al-viewer-count').textContent = `${faNum(at + 1)} / ${faNum(shots.length)}`;
        };
        if (!dir || window.matchMedia('(prefers-reduced-motion: reduce)').matches) { swap(); return; }
        /* RTL: the next picture comes in from the left. */
        const out = dir > 0 ? 40 : -40;
        img.classList.add('is-moving');
        img.style.opacity = '0';
        img.style.transform = `translateX(${out}px)`;
        setTimeout(() => {
            img.classList.remove('is-moving');
            img.style.transform = `translateX(${-out}px)`;
            swap();
            setTimeout(() => {
                img.classList.add('is-moving');
                img.style.opacity = '1';
                img.style.transform = '';
            }, 30);
        }, 170);
    };
    const go = (step) => {
        if (shots.length < 2) return;
        at = (at + step + shots.length) % shots.length;
        paint(step);
    };
    const close = () => {
        if (!viewer || viewer.hidden) return;
        viewer.classList.remove('is-open');
        document.body.classList.remove('al-viewer-on');
        setTimeout(() => { viewer.hidden = true; }, 200);
        if (lastFocus && lastFocus.focus) lastFocus.focus();
    };
    const build = () => {
        viewer = document.createElement('div');
        viewer.className = 'al-viewer';
        viewer.hidden = true;
        viewer.setAttribute('role', 'dialog');
        viewer.setAttribute('aria-modal', 'true');
        viewer.innerHTML = `
            <div class="al-viewer-stage"><img class="al-viewer-img" alt=""></div>
            <button type="button" class="al-viewer-btn al-viewer-close" aria-label="بستن">${ICON.close}</button>
            <button type="button" class="al-viewer-btn al-viewer-prev" aria-label="قبلی">${ICON.right}</button>
            <button type="button" class="al-viewer-btn al-viewer-next" aria-label="بعدی">${ICON.left}</button>
            <div class="al-viewer-count" aria-live="polite"></div>`;
        viewer.querySelector('.al-viewer-close').addEventListener('click', close);
        viewer.querySelector('.al-viewer-prev').addEventListener('click', () => go(-1));
        viewer.querySelector('.al-viewer-next').addEventListener('click', () => go(1));
        viewer.addEventListener('click', (e) => {
            if (e.target === viewer || e.target.classList.contains('al-viewer-stage')) close();
        });
        let x0 = null;
        let y0 = null;
        viewer.addEventListener('touchstart', (e) => {
            x0 = e.touches[0].clientX;
            y0 = e.touches[0].clientY;
        }, { passive: true });
        viewer.addEventListener('touchend', (e) => {
            if (x0 === null) return;
            const dx = e.changedTouches[0].clientX - x0;
            const dy = e.changedTouches[0].clientY - y0;
            x0 = null;
            if (Math.abs(dx) < 40 || Math.abs(dx) < Math.abs(dy)) return;
            /* RTL: a finger moving right brings the next picture, as a page
               turns in a Persian book. */
            go(dx > 0 ? 1 : -1);
        });
        document.addEventListener('keydown', (e) => {
            if (!viewer || viewer.hidden) return;
            if (e.key === 'Escape') close();
            else if (e.key === 'ArrowLeft') go(1);
            else if (e.key === 'ArrowRight') go(-1);
            else if (e.key === 'Tab') {
                const btns = [...viewer.querySelectorAll('button')];
                const i = btns.indexOf(document.activeElement);
                const next = e.shiftKey ? (i <= 0 ? btns.length - 1 : i - 1) : (i + 1) % btns.length;
                btns[next].focus();
                e.preventDefault();
            }
        });
        document.body.appendChild(viewer);
    };
    const openAt = (src) => {
        if (!shots.length) return;
        if (!viewer) build();
        lastFocus = document.activeElement;
        at = Math.max(0, shots.findIndex((s) => s.src === src));
        paint(0);
        viewer.hidden = false;
        document.body.classList.add('al-viewer-on');
        setTimeout(() => viewer.classList.add('is-open'), 20);
        viewer.querySelector('.al-viewer-close').focus();
    };
    document.querySelectorAll('.al-phone').forEach((fig) => {
        const img = fig.querySelector('img');
        if (!img) return;
        const open = () => openAt(img.getAttribute('src'));
        fig.addEventListener('click', open);
        /* The top three are decoration (hidden from screen readers), so they
           open on a tap but are not offered as buttons. */
        if (fig.closest('[aria-hidden="true"]')) return;
        fig.setAttribute('role', 'button');
        fig.setAttribute('tabindex', '0');
        if (img.alt) fig.setAttribute('aria-label', img.alt);
        fig.addEventListener('keydown', (e) => {
            if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); open(); }
        });
    });
})();
