// ==========================================================================
// 21. PWA Update & Service Worker Management
//
// Two speeds of update, deliberately different:
//
//   light  -> build.py measured a small diff and wrote UPDATE_HEAVY = false.
//             The worker installs and takes over by itself, the page reloads
//             once under the new controller, and the network-first core
//             assets make that one reload the whole story. The reader simply
//             sees the site -- no dialogue, ever.
//
//   heavy  -> UPDATE_HEAVY = true. The toast appears, exactly once per
//             version (remembered in localStorage), and its button applies
//             the update on the spot. Closing it keeps the reader where they
//             are; the next version is never nagged into view.
//
// The old toast fired on every 'installed' event -- which meant every deploy
// of any size -- and its button could strand a reader when the worker it
// messaged had already been superseded. The button now reloads regardless:
// with network-first assets a plain reload always lands on today's site.
// ==========================================================================
let newWorker = null;
let refreshing = false;
let heavyPending = false;
/* Was this page controlled from birth? The first claim after a cold visit is
   the worker arriving, not an update landing -- it must not trigger a reload. */
const hadController = !!navigator.serviceWorker.controller;
const pwaToast = document.getElementById('pwa-update-toast');
const pwaUpdateBtn = document.getElementById('pwa-update-btn');
const pwaCloseBtn = document.getElementById('pwa-close-toast');

const showUpdateToast = () => {
    if (pwaToast) {
        pwaToast.classList.remove('hidden-element');
        setTimeout(() => {
            pwaToast.classList.add('active');
            pwaToast.setAttribute('aria-hidden', 'false');
        }, 50);
    }
};

const hideUpdateToast = () => {
    if (pwaToast) {
        pwaToast.classList.remove('active');
        pwaToast.setAttribute('aria-hidden', 'true');
        setTimeout(() => {
            pwaToast.classList.add('hidden-element');
        }, 300);
    }
};

if (pwaCloseBtn) {
    pwaCloseBtn.addEventListener('click', () => {
        heavyPending = false;
        hideUpdateToast();
    });
}

const applyUpdate = () => {
    heavyPending = false;
    hideUpdateToast();
    /* The belt: hand the waiting worker the takeover word when one exists.
       The braces: the worker already skipWaiting()s on install, and the
       core assets go network-first, so a plain reload lands on the new
       version even if the message dies or the reference went stale. */
    try {
        if (newWorker) newWorker.postMessage({ action: 'skipWaiting' });
    } catch (e) { /* a superseded worker ignores mail; the reload covers it */ }
    setTimeout(() => {
        if (refreshing) return;
        refreshing = true;
        window.location.reload();
    }, 400);
};

if (pwaUpdateBtn) {
    pwaUpdateBtn.addEventListener('click', applyUpdate);
}

/* Read the worker script itself (never from any cache) for two facts: which
   version is live, and whether this deploy was a heavy one. */
const swVersion = () => fetch('/sw.js', { cache: 'no-store' })
    .then(r => (r.ok ? r.text() : ''))
    .then(text => ({
        name: (text.match(/asb-cache-[0-9a-f]+/) || [null, ''])[1] || '',
        heavy: /UPDATE_HEAVY\s*=\s*true/.test(text)
    }))
    .catch(() => ({ name: '', heavy: false }));

const greetVersion = (info) => {
    if (!info.name) return;
    const known = localStorage.getItem('asb-sw-version');
    if (known === info.name) return;
    localStorage.setItem('asb-sw-version', info.name);
    /* Heavy, and this reader has not been told yet: one toast, once -- but
       only in the installed web app. A browser tab simply takes the new code
       on its next page; the Android app says so with its own notice (50). */
    let webApp = false;
    try { webApp = (window.matchMedia('(display-mode: standalone)').matches || navigator.standalone === true)
        && (navigator.userAgent || '').indexOf(' AsbApp/') === -1; } catch (e) { }
    if (info.heavy && webApp && localStorage.getItem('asb-update-seen') !== info.name) {
        localStorage.setItem('asb-update-seen', info.name);
        heavyPending = true;
        showUpdateToast();
    }
    /* Light: nothing is said. The worker takes over on its own below. */
};

if ('serviceWorker' in navigator) {
    window.addEventListener('load', () => {
        /* updateViaCache: 'none' stops the browser serving sw.js out of its own
           HTTP cache, where it may sit for up to a day. Without it a reader can
           keep loading yesterday's site long after a deploy and never be told. */
        navigator.serviceWorker.register('/sw.js', { updateViaCache: 'none' }).then(reg => {
            const watch = (worker) => {
                if (!worker) return;
                newWorker = worker;
            };
            watch(reg.waiting || reg.installing);
            reg.addEventListener('updatefound', () => watch(reg.installing));

            /* 'updatefound' only fires if somebody asks. The browser asks on its
               own schedule, which is why a deploy could take hours to surface.
               Ask on arrival, on every return to the tab, and once an hour for a
               tab left open all day -- and each answer is also greeted: that is
               where a heavy deploy earns its one toast, and a light one passes
               without a word. */
            const askForUpdate = () => {
                try { reg.update(); } catch (e) { }
                swVersion().then(greetVersion);
            };
            askForUpdate();
            document.addEventListener('visibilitychange', () => {
                if (!document.hidden) askForUpdate();
            });
            setInterval(askForUpdate, 60 * 60 * 1000);
        }).catch(err => console.error('SW Registration Error:', err));

        /* A takeover by a newer worker is the update landing. For a light
           deploy that means reload once, quietly -- the network-first core
           assets make that single reload the whole story. For a heavy one the
           toast owns the moment: the reader decides with the button, and the
           automatic reload steps aside until then. */
        navigator.serviceWorker.addEventListener('controllerchange', () => {
            if (refreshing || heavyPending) return;
            if (!hadController) return; /* first claim on a cold visit */
            /* A page opened moments ago already came from the network (the
               core assets go network-first), so it is the new version: a
               reload here only redrew it, the jump the app showed in its
               first seconds after every deploy. The next page change uses
               the new worker anyway. */
            if (performance.now() < 15000) return;
            /* L-07: reloading mid-download throws away the chunks already
               fetched and leaves a half-saved work on the shelf. api.save()
               holds this flag until its finally block, so the takeover waits
               for the last chunk before the page changes hands. */
            if (window.__asbOfflineDownloading) {
                const waitForDownload = setInterval(() => {
                    if (window.__asbOfflineDownloading) return;
                    clearInterval(waitForDownload);
                    if (refreshing) return;
                    refreshing = true;
                    window.location.reload();
                }, 500);
                return;
            }
            refreshing = true;
            window.location.reload();
        });
    });
}