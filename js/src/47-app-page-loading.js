// ==========================================================================
// 47. Between pages and pull to refresh, in the installed app
// ==========================================================================
// In a browser the address bar shows that a page is on its way. The installed
// app -- the Android app (asb-android) and the PWA on a phone's home screen --
// has no address bar, so a tap on a link used to look like nothing at all,
// and then the screen changed under the reader's finger. Here, the moment a
// link is followed, the page the reader is leaving dims and three ochre dots
// say the next one is coming. Pulling the top of a page down past a short
// distance reloads it, the way reading apps refresh.
//
// Only in the installed app; a browser keeps its own indicators. Only for
// what the page itself does not handle: a link another script takes over
// (preventDefault) is left alone.

(() => {
    const ua = String(navigator.userAgent || '');
    const installed = ua.indexOf(' AsbApp/') !== -1
        || window.matchMedia('(display-mode: standalone)').matches
        || window.navigator.standalone === true;
    /* The dots and the pull on a phone's browser too, so the site and the
       app move alike. The browser's own pull is off here (overscroll-
       behavior: none in 02-foundation), so ours is the only one. */
    const phone = window.matchMedia('(pointer: coarse)').matches;
    if (!installed && !phone) return;

    const root = document.documentElement;
    const reduced = window.matchMedia('(prefers-reduced-motion: reduce)');

    // --- Between pages -----------------------------------------------------
    const dots = document.createElement('div');
    dots.className = 'app-nav-dots';
    dots.setAttribute('aria-hidden', 'true');
    dots.innerHTML = '<i></i><i></i><i></i>';
    document.body.appendChild(dots);

    let safety = null;
    const stopLoading = () => {
        root.classList.remove('app-navigating');
        clearTimeout(safety);
    };
    const startLoading = () => {
        root.classList.add('app-navigating');
        clearTimeout(safety);
        // A navigation that never lands (offline, a download, a cancelled
        // load) must not leave the page dimmed.
        safety = setTimeout(stopLoading, 10000);
    };
    // Coming back to a page from the back-forward cache shows it as it was
    // left -- dimmed -- unless it is cleared here.
    window.addEventListener('pageshow', stopLoading);
    window.addEventListener('pagehide', () => setTimeout(stopLoading, 0));

    const followsAway = (a, event) => {
        if (!a || event.defaultPrevented || event.button !== 0) return false;
        if (event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return false;
        if (a.hasAttribute('download')) return false;
        const target = (a.getAttribute('target') || '').toLowerCase();
        if (target && target !== '_self') return false;
        const href = a.getAttribute('href');
        if (!href || href.charAt(0) === '#' || /^(javascript|mailto|tel|sms):/i.test(href)) return false;
        let url;
        try { url = new URL(a.href, location.href); } catch (e) { return false; }
        if (url.origin !== location.origin) return false;
        // The same page with only a different #part is not a page change.
        if (url.pathname === location.pathname && url.search === location.search && url.hash) return false;
        return true;
    };
    // Bubble phase, after every other handler: only a click nobody claimed.
    document.addEventListener('click', (event) => {
        const a = event.target && event.target.closest ? event.target.closest('a[href]') : null;
        if (followsAway(a, event)) startLoading();
    });
    // The app's back arrow and the phone's back button both go through
    // history; the page that is leaving dims the same way.
    window.addEventListener('beforeunload', () => {
        if (!root.classList.contains('app-navigating')) startLoading();
    });

    // --- Pull to refresh ---------------------------------------------------
    const ring = document.createElement('div');
    ring.className = 'app-pull';
    ring.setAttribute('aria-hidden', 'true');
    ring.innerHTML = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" '
        + 'stroke-linecap="round" stroke-linejoin="round"><polyline points="23 4 23 10 17 10"></polyline>'
        + '<path d="M20.49 15a9 9 0 1 1-2.12-9.36L23 10"></path></svg>';
    document.body.appendChild(ring);

    const PULL = 72;      // distance that arms the refresh
    const MAX = 110;      // the ring stops following the finger here
    let startY = null;
    let pulled = 0;

    const blocked = (el) => {
        // The reader, any open dialog, and anything that scrolls on its own
        // keep their own vertical gestures.
        if (document.body.classList.contains('reading-mode-active')) return true;
        if (document.body.classList.contains('asb-modal-lock')) return true;
        for (let n = el; n && n !== document.body; n = n.parentElement) {
            if (n.scrollHeight > n.clientHeight + 2) {
                const oy = getComputedStyle(n).overflowY;
                if ((oy === 'auto' || oy === 'scroll') && n.scrollTop > 0) return true;
            }
        }
        return false;
    };
    const paint = (d) => {
        const p = Math.min(d, MAX);
        ring.style.transform = `translate(-50%, ${p - 48}px) rotate(${p * 3}deg)`;
        ring.style.opacity = String(Math.min(1, p / PULL));
        ring.classList.toggle('is-armed', d >= PULL);
    };
    const reset = () => {
        startY = null;
        pulled = 0;
        ring.classList.remove('is-armed', 'is-pulling');
        ring.style.transform = '';
        ring.style.opacity = '';
    };

    document.addEventListener('touchstart', (e) => {
        if (e.touches.length !== 1 || window.scrollY > 0 || blocked(e.target)) { startY = null; return; }
        startY = e.touches[0].clientY;
        pulled = 0;
    }, { passive: true });
    document.addEventListener('touchmove', (e) => {
        if (startY === null) return;
        const d = (e.touches[0].clientY - startY) * 0.55;
        if (d <= 0 || window.scrollY > 0) { if (pulled) reset(); return; }
        pulled = d;
        ring.classList.add('is-pulling');
        paint(d);
    }, { passive: true });
    document.addEventListener('touchend', () => {
        if (startY === null) return;
        if (pulled >= PULL) {
            ring.classList.remove('is-pulling');
            ring.classList.add('is-refreshing');
            ring.style.transform = `translate(-50%, ${PULL - 48}px)`;
            startLoading();
            setTimeout(() => location.reload(), reduced.matches ? 0 : 160);
        } else {
            reset();
        }
    }, { passive: true });
    document.addEventListener('touchcancel', reset, { passive: true });
})();
