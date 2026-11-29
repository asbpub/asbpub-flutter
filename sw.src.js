// ==========================================================================
// PWA Service Worker (Smart Caching & Offline Support)
//
// This file is the readable source; build.py emits the minified sw.js that
// browsers actually download. Edit here, never in the generated file. The
// cache name below is a placeholder -- the build stamps the real hash.
// ==========================================================================
const CACHE_NAME = 'asb-cache-dev';

/* The content hash of this build's style.css and main.js, written by build.py
   (stamp_asset_versions puts the same ?v= on every page's links). */
const ASSET_VERSION = 'dev';

/* build.py measures every build against the last one and writes this flag:
   true only when the change is a heavy redesign (new layouts, new pages'
   skin, structural work). The page reads it and decides whether the reader
   deserves an update toast or a silent refresh. */
const UPDATE_HEAVY = false;

/* The works a reader pressed "بارگیری" on. This cache belongs to them, not to
   the build, so it is named once here and deliberately survives activate. */
const OFFLINE_PAGE_CACHE = 'asb-offline-pages';
/* The last five works the reader opened (js/src/58-recent-offline.js), kept
   apart from the downloads and, like them, across deploys. */
const RECENT_PAGE_CACHE = 'asb-recent-pages';
/* The pages that make up the app's frame, answered from the phone first (see
   the fetch handler). Works and creators' own pages are not among them. */
/* A work's address, at its short spelling or its first one. */
const WORK_PAGE = /^\/(?:main\/)?(?:short-story|flash-fiction|non-fiction|novel|novelette|magazine)\/.+/;
/* The page a work that is not on the phone answers with offline (the owner's
   sentence). Inline only: offline there is nothing else to fetch. */
const OFFLINE_WORK_PAGE = `<!doctype html><html lang="fa-IR" dir="rtl"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<meta name="robots" content="noindex"><title>نشر اسب</title><style>
@font-face{font-family:Vazirmatn;src:url(/fonts/webfonts/Vazirmatn-VF.woff2) format("woff2");font-weight:100 900}
:root{--bg:#F3EFE3;--ink:#1A1A1A;--muted:#5c5a52;--ochre:#D49A00}
@media (prefers-color-scheme:dark){:root{--bg:#121212;--ink:#F2EEE4;--muted:#b9b4a8}}
html,body{margin:0;height:100%;background:var(--bg);color:var(--ink);font-family:Vazirmatn,Tahoma,sans-serif}
body{display:flex;align-items:center;justify-content:center;padding:24px;box-sizing:border-box}
main{max-width:30rem;text-align:center}
p{font-size:1.05rem;line-height:2.1;margin:0 0 1.75rem;color:var(--ink)}
a{display:inline-block;padding:.75rem 1.6rem;border-radius:10px;background:var(--ochre);color:#fff;text-decoration:none;font-weight:600}
</style></head><body><main>
<p>این اثر هنوز بارگیری نشده و بدون اینترنت باز نمی‌شود. لطفاً یک بار دیگر کامل بارگیری کنید و سپس به مطالعه بپردازید. 💛</p>
<a href="/library#books/downloads">کتابخانه‌ی شخصی</a>
</main></body></html>`;
const SHELL_PAGES = new Set([
    '/', '/library', '/latest', '/creators', '/app', '/support', '/about',
    '/short-story', '/flash-fiction', '/non-fiction', '/novel', '/novelette', '/magazine'
]);

const urlsToCache = [
    '/',
    '/css/style.css',
    '/js/main.js',
    '/css/style.css?v=' + ASSET_VERSION,
    '/js/main.js?v=' + ASSET_VERSION,
    '/js/vendor/supabase-js-2.118.0.min.js',
    '/images/icons/asblogo.svg',
    '/images/icons/asbfavicon.png',
    '/images/icons/favicon.svg',
    '/images/icons/favicon-dark.svg',
    '/images/icons/favicon.png',
    '/images/icons/favicon-dark.png',
    '/favicon.ico',
    '/images/icons/app-icon-192.png',
    '/images/icons/app-icon-512.png',
    /* v2 icon / v3 badge are absolute-URL files: Chrome could not resolve
       the relative paths on every push path, and an icon it cannot load
       becomes a grey letter tile ("W" for www.asbpub.ir). New names also
       defeat any cached copy of the old art. The old paths stay precached
       for service workers still out in the field. */
    '/images/icons/asb-push-icon.png',
    '/images/icons/asb-push-icon-v2.png',
    '/images/icons/asb-push-badge-v2.png',
    '/images/icons/asb-push-badge-v3.png',
    /* The round-1 badge path: service workers still out in the field ask for
       it, and a 404 here makes Android fall back to the full-frame manifest
       icon -- which a status bar renders as a solid square. */
    '/images/icons/asb-push-badge.png',
    /* The two support QR codes: the support page's whole point, and on a
       slow first visit they stayed white squares for seconds. Kept on the
       phone from the first visit to the site, like the icons. */
    '/donate/donate.svg',
    '/donate/donate1.svg',
    '/search.json',
    '/data/books.json',
    '/library',
    '/fonts/webfonts/Vazirmatn-VF.woff2',
    /* The three families the reader's own type picker offers, plus the display
       face the site is built on. Without these an offline reader falls back to
       the system font mid-book, and every deploy wipes the cached copies:
       CACHE_NAME is renamed per build, so anything that is not precached here
       cannot come back until the page is visited online again. */
    '/fonts/webfonts/Arad-VF.woff2',
    '/fonts/webfonts/IRLotus.woff2',
    '/fonts/webfonts/IRNazanin.woff2',
    '/fonts/webfonts/Gandom.woff2'
];

// --------------------------------------------------------------------------
// 1. Install Event: Pre-cache core assets
// --------------------------------------------------------------------------
self.addEventListener('install', event => {
    // Take over immediately: a waiting service worker keeps the OLD push
    // handler alive until every tab is closed, which once shipped stale
    // notification icons and links for days.
    self.skipWaiting();
    event.waitUntil(
        caches.open(CACHE_NAME)
            .then(cache => {
                /* addAll() is all-or-nothing: one asset that is not there rejects
                   the whole install and leaves the reader with no offline cache
                   at all, silently. A missing file is a hole in the shelf, not a
                   reason to throw the other eighteen away -- and the warning is
                   what a build that drops an asset says instead of going quiet. */
                return Promise.allSettled(urlsToCache.map(url =>
                    cache.add(url).catch(err => {
                        console.warn('[asb-sw] precache skipped:', url, err && err.message);
                    })
                ));
            })
    );
});

// --------------------------------------------------------------------------
// 2. Activate Event: Clean up old, obsolete caches
// --------------------------------------------------------------------------
self.addEventListener('activate', event => {
    event.waitUntil(
        caches.keys().then(cacheNames => {
            return Promise.all(
                cacheNames.map(cacheName => {
                    /* Every deploy renames CACHE_NAME, and this handler used to
                       read that as "delete anything I do not recognise" -- which
                       quietly emptied the reader's downloaded works each time,
                       leaving the shelf listing pages that no longer opened.
                       The offline cache outlives the build on purpose. */
                    if (cacheName !== CACHE_NAME && cacheName !== OFFLINE_PAGE_CACHE && cacheName !== RECENT_PAGE_CACHE) {
                        return caches.delete(cacheName);
                    }
                })
            );
        }).then(() => self.clients.claim())
    );
});

// --------------------------------------------------------------------------
// 3. Fetch Event: Smart routing
// --------------------------------------------------------------------------

/* A saved page is filed under the path the download saw and asked for later
   under whatever the link spells -- `/library`, `/library/`, `/library.html`.
   CacheStorage compares URLs character for character, so the fallback asks
   for every spelling of the normalised path before giving up. */
const OFFLINE_ASSET_HOSTS = ['www.asbpub.ir'];

/* Short address -> the folder address a work or creator had before
   2026-11-26. Filled in by build.py. A work saved for offline reading under
   its old address is still found when it is asked for by the new one. */
const MOVED_PAGES = {};

const pageVariants = (requestUrl) => {
    let url;
    try { url = new URL(requestUrl); } catch (e) { return []; }
    let path = url.pathname
        .replace(/\/index\.html?$/i, '/')
        .replace(/\.html?$/i, '')
        .replace(/\/+$/, '');
    const origin = url.origin;
    if (!path) return [origin + '/'];
    let decoded = path;
    try { decoded = decodeURIComponent(path); } catch (e) { }
    const spellings = (p) => [origin + p, origin + p + '/', origin + p + '.html', origin + p + '/index.html'];
    const old = MOVED_PAGES[decoded] || MOVED_PAGES[path];
    return old ? spellings(path).concat(spellings(old)) : spellings(path);
};

self.addEventListener('fetch', event => {
    if (event.request.method !== 'GET') return;
    if (!event.request.url.startsWith('http')) return;
    // Never cache the API or the Supabase proxy: both are per-user and must stay fresh.
    if (event.request.url.includes('/api/')) return;
    if (event.request.url.includes('/sb/')) return;
    /* The app's update check asks for this file with no-store; answered from
       the cache below it saw the old version first, and the card for a new
       release waited a whole extra round. */
    if (event.request.url.includes('/download/version.json')) return;

    const request = event.request;

    /* A fetch made inside the worker follows this script's connect-src, not the
       page's img-src or script-src. Enamad's seal and Firebase's module
       scripts are allowed on the page but missing from connect-src, so the
       internal fetch threw and respondWith received undefined. Cross-origin
       requests now go straight to the browser. The exception is the host the
       build writes into absolute asset URLs: a work downloaded on the apex or
       a preview domain keeps its cover and body pictures under
       https://www.asbpub.ir/..., and asb-offline-pages must still answer. */
    const target = new URL(request.url);
    if (target.origin !== self.location.origin && OFFLINE_ASSET_HOSTS.indexOf(target.host) === -1) return;

    /* A versioned link (?v=<hash>, written by build.py) names bytes that never
       change, so it is answered from the phone without asking the server: on
       a slow connection that check alone cost 0.4 to 2.4 seconds per file on
       every page, with the page blank until the stylesheet came. A new deploy
       links a new hash, which simply is not here yet and is fetched once.
       Offline, a miss falls back to any copy of the file there is. */
    if (/\/(css\/style\.css|js\/main\.js)\?v=[0-9a-f]+/.test(request.url) && target.origin === self.location.origin) {
        event.respondWith((async () => {
            const cache = await caches.open(CACHE_NAME);
            const hit = await cache.match(request);
            if (hit) return hit;
            try {
                const fresh = await fetch(request);
                if (fresh && fresh.status === 200 && fresh.type === 'basic') {
                    cache.put(request, fresh.clone());
                }
                return fresh;
            } catch (e) {
                return (await caches.match(request, { ignoreSearch: true })) || Response.error();
            }
        })());
        return;
    }
    /* The two live assets go network-first. Stale-while-revalidate here is
       what kept readers exactly one refresh behind every deploy: the cached
       copy answered, the fresh one only arrived for the NEXT reload. Now one
       refresh is the whole story; the cache only answers when the network
       itself is unreachable. */
    /* The catalogue goes network-first too. Answered from the caches, it could
       come from a download's saved copy -- months old, from before the short
       addresses -- and every list that names works by it lost its titles. */
    if (target.origin === self.location.origin && target.pathname === '/data/books.json') {
        event.respondWith(
            fetch(request).then(fresh => {
                if (fresh && fresh.status === 200 && fresh.type === 'basic') {
                    const copy = fresh.clone();
                    caches.open(CACHE_NAME).then(cache => cache.put(request, copy));
                }
                return fresh;
            }).catch(async () => {
                const own = await caches.open(CACHE_NAME).then(c => c.match(request, { ignoreSearch: true })).catch(() => null);
                return own || (await caches.match(request, { ignoreSearch: true })) || Response.error();
            })
        );
        return;
    }
    if (request.url.includes('/css/style.css') || request.url.includes('/js/main.js')) {
        event.respondWith(
            fetch(request).then(networkResponse => {
                if (networkResponse && networkResponse.status === 200 && networkResponse.type === 'basic') {
                    const fresh = networkResponse.clone();
                    caches.open(CACHE_NAME).then(cache => cache.put(request, fresh));
                }
                return networkResponse;
            }).catch(() => caches.match(request).then(cached => cached || Response.error()))
        );
        return;
    }

    if (request.mode === 'navigate' || (request.headers.get('accept') || '').includes('text/html')) {
        /* The app's own frame -- home, library, the section and list pages --
           opens from the phone at once and is refreshed behind it. Every page
           used to wait for the network first, so each tap in the app showed
           the old page for half a second or more, then a bare skeleton. Works
           themselves are still never kept this way: a work opens offline only
           when the reader downloaded it (below). The copies live in
           CACHE_NAME, which each deploy renames, so a new build never serves
           an old frame for more than the one visit that fetches the new one. */
        /* Only the exact address: /library/ or /library.html would load the
           page's relative stylesheet and script from the wrong folder, so
           those spellings keep the redirect further down. */
        const shellPath = target.pathname;
        if (target.origin === self.location.origin && !target.search && SHELL_PAGES.has(shellPath)) {
            const shellKey = new URL(shellPath, target.origin).href;
            const shellResponse = (async () => {
                const cache = await caches.open(CACHE_NAME);
                const cached = await cache.match(shellKey);
                const refresh = fetch(request).then(fresh => {
                    if (fresh && fresh.status === 200 && fresh.type === 'basic' && !fresh.redirected) {
                        cache.put(shellKey, fresh.clone());
                    }
                    return fresh;
                });
                if (cached) {
                    event.waitUntil(refresh.catch(() => { }));
                    return cached;
                }
                return refresh;
            })();
            event.respondWith(shellResponse.catch(async () => {
                const hit = await caches.match(shellKey);
                if (hit) return hit;
                /* Offline with no copy of this page: a reader with downloads
                   is sent to the saved library, as for any other page. */
                if (shellPath !== '/library') {
                    const libraryUrl = new URL('/library', target.origin).href;
                    const library = await caches.match(libraryUrl);
                    if (library) return Response.redirect(libraryUrl, 302);
                }
                return Response.error();
            }));
            return;
        }
        /* Pages are NOT cached here any more. They used to be: one visit made
           a work readable offline, which read as "downloaded" to a reader who
           never pressed anything. Only the works saved through the offline
           button live in 'asb-offline-pages', and only those open offline. */
        event.respondWith(
            fetch(request).then(networkResponse => {
                return networkResponse;
            }).catch(async () => {
                const offlineCache = await caches.open(OFFLINE_PAGE_CACHE).catch(() => null);
                const candidates = [request].concat(pageVariants(request.url));
                const asked = new URL(request.url);
                for (const candidate of candidates) {
                    const saved = offlineCache
                        ? await offlineCache.match(candidate, { ignoreSearch: true })
                        : null;
                    const hit = saved || await caches.match(candidate, { ignoreSearch: true });
                    if (!hit) continue;
                    /* A page saved as /library and asked for as /library/ would
                       load its relative script and stylesheet from /library/,
                       where nothing is cached. Send the reader to the spelling
                       the page was saved under instead of serving it under the
                       wrong base URL. */
                    const savedUrl = new URL(
                        typeof candidate === 'string' ? candidate : candidate.url
                    );
                    if (savedUrl.pathname !== asked.pathname) {
                        savedUrl.search = asked.search;
                        return Response.redirect(savedUrl.href, 302);
                    }
                    return hit;
                }
                /* A work that is not on the phone: a small page of its own
                   says so, instead of the WebView's bare error page (where in
                   the Android app even the back button did nothing). It
                   carries everything inline -- no stylesheet or script to
                   fetch -- and links to the library, which is always kept. */
                if (asked.origin === self.location.origin && WORK_PAGE.test(asked.pathname)) {
                    return new Response(OFFLINE_WORK_PAGE, {
                        status: 200,
                        headers: { 'Content-Type': 'text/html; charset=utf-8', 'Cache-Control': 'no-store' }
                    });
                }
                /* No copy of this page, but the reader downloaded works: the
                   library was saved with them (15a-offline-library.js), so
                   send them there instead of a dead end. The Android app
                   opens on the home page, which is never saved; without this
                   a reader with downloads saw only the faded horse offline. */
                if (asked.origin === self.location.origin
                    && asked.pathname.replace(/\/+$/, '') !== '/library') {
                    /* Any copy: the library is saved with every download and is
                       also kept by the app's frame (CACHE_NAME); looking only in
                       the downloads' cache missed the second, and a work that
                       was not downloaded ended on Android's bare error page. */
                    const libraryUrl = new URL('/library', asked.origin).href;
                    const library = await caches.match(libraryUrl, { ignoreSearch: true });
                    if (library) return Response.redirect(libraryUrl, 302);
                }
                /* respondWith must resolve to a Response: null rejects it and
                   leaves the reader with a console error instead of the
                   browser's own offline page. */
                return Response.error();
            })
        );
        return;
    }

    /* The stylesheet and the script are the two files that carry every fix.
        Serving them cache-first meant each deploy arrived a full reload late,
        and a phone mid-session could run yesterday's page against today's
        data. They now go network-first: fresh whenever online, cached when
        the network is not. */
    const isCoreAsset = request.url.endsWith('/css/style.css')
        || request.url.endsWith('/js/main.js');

    if (isCoreAsset) {
        event.respondWith(
            fetch(request).then(networkResponse => {
                if (networkResponse && networkResponse.status === 200) {
                    const responseClone = networkResponse.clone();
                    caches.open(CACHE_NAME).then(cache => {
                        cache.put(request, responseClone);
                    });
                }
                return networkResponse;
            }).catch(() => caches.match(request))
        );
        return;
    }

    event.respondWith(
        (async () => {
            const cachedResponse = await caches.match(request);
            const fetchPromise = fetch(request).then(networkResponse => {
                if (networkResponse && networkResponse.status === 200 && networkResponse.type === 'basic') {
                    // Clone IMMEDIATELY before opening the async cache
                    const responseToCache = networkResponse.clone();
                    caches.open(CACHE_NAME).then(cache => {
                        cache.put(request, responseToCache);
                    });
                }
                return networkResponse;
            }).catch(() => {
                return Response.error();
            });

            event.waitUntil(fetchPromise);
            return cachedResponse || fetchPromise;
        })()
    );
});

// --------------------------------------------------------------------------
// 4. Message Event: Trigger update when user clicks the update button
// --------------------------------------------------------------------------
self.addEventListener('message', (event) => {
    if (event.data && event.data.action === 'skipWaiting') {
        self.skipWaiting();
    }
});

// --------------------------------------------------------------------------
// 4. Web Push notifications (Stage 1: comment approved / reply received)
//    Plain handlers on the raw push payload -- no Firebase SDK here, by
//    design: this file owns the site's offline caching and stays lean.
// --------------------------------------------------------------------------
/* asb-push-icon-v3.png (192px) and asb-push-badge-v3.png cropped to fill
   its 96px frame (Android draws the badge small; no margin to waste), inline. */
const PUSH_ICON = 'data:image/png;base64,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';
const PUSH_BADGE = 'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAGAAAABgCAYAAADimHc4AAAWjElEQVR42u1deXRV1bnfZ7znDrmZE5MGEAIIBgyRQECjuAwI5YXJVp9dPny6VFh1WDgVsSouwVYQ1gKppaKgLl1YaqugoHZQ6PBMwIdGAYmIlISQmOHee+6Zp332fn94tr2lDEnIHcLr91fg3pO9s7/v+33f/qbDgAEiiqIAwzAAY3yur9I0TTPfPkIxFEVRvfndNE2DC5Go8z10iqIAQuhfPgqFQvyYMWPyS0tLS8LhcH4gEAjn5+cXjho1alxubm6+4zguwzAUQggfP378q46OjuOapimapinxeLynra2t8+jRozHTNCEAACdwDwAATrfm/x8GnO4QQqGQ75JLLimsqqqqrqiomHrFFVfUjR8/fqLf7+/XxhRFAZ988slfPv30048OHjzY2NTU9Mnhw4cjjuM4ifvAGPdG6y4MBtA0/U+HHggE+IkTJ15cXV195Y033vjj8ePHTwoGg999ruu6bNs2BADQEELowRR7Kuogj2iPsxRFAb/fH/D5fEIiQ/7617/ufPPNN1/ct2/f/sOHD3cSzWAYBriuCy5YOhV/KyoqShYvXrzg/fff32WaJiYky7IYi8V6uru7uxRFURzHcSGELu4jQQhdx3FcVVW17u7urkgk0qVpmkI+7+7uNtatW7di+vTp4zx7ctp9Dn588jCe/HPKlCkjVq1a9UhnZ6eCMcYIISxJkiSKohiPxyXHcRycJHIcx1UURRFFMWoYhuExCr/++usv1dXVVRBtPmXPFwZNnDhx+IYNG34ejUYd13WxaZqGKIqioiia4zguTjFZlmV5TI8ihLCu63jjxo1rKyoqyi4obSgvL89bvnz5ve3t7SLGGKuqKkUikR7LshycAQQhdGOxWFSSJBFjjNvb28WlS5fe7vP5uAtBG+hnn312A8YYa5qmtLW1tZimaeEMJIQQjsfjoqIoEsYY79y5c/uUKVPKE6F0UOJ/dnY2O3PmzMs//fTTg54GKIqiKAihTOQDNgzD6unp6TJN0+ro6JAWLVr0Q2IbBjUkZWdn+x544IH/bm1t7SGqjzOYRFEUCSxt3LhxbTgcFgYlE04NAZSWlua88MIL6yCErm3bViYzwjAMKxaL9WCMcWNj40eXXnrpRYNWExKNWVZWVujIkSMtuq5rxB3MVCJG2nEct6WlpeOaa665dFDbBIqiwA033HC1qqqOLMuSbdsWznCCELqiKIqmaWqiKDpz5syZPOg0gUgMRVH0nj17dluW5WiapuFBRLIsK7quK7qu47lz504ZVEwgGx07duyQjo6OHlEUxUy5C/SFVFXVVFWVRFE05s6dmxGa0KvVSbRx/vz5s0tKSgpYjwYbjAaDwQAAgOY4Dr788st7amtrxyCE0soEujfwgzEGNE1T11577VxPatjB6lcHg8EQxhgEAgHwxhtv/G3s2LEl6WQC3YeN+woKCsosy7IHe5wlFAqFHMeBxcXFOa+++uq7+fn5wXQxodcrhsPhYDAYzLVt26YvgEhXVlZWOB6Py9XV1VW/+MUvfslxHIMQyjwXlZx1fX39FYZhuCTOn6yYjm3bKTPuCCEci8WiGGP88MMPL8pIz4hIxDPPPPMwxhgriiIlIxaU+Dsdx3EQQim5Zdu27Xg5Bjxz5syJJMOWMRBEPKC8vLxikgceaDV1XRcBAEBbW1trQ0PD/6TSw+I4jhUEIeC6rrxhw4btJSUlYdd1UwZFdB826k/WJlzXhRRFgWg0Kq5cuXL1a6+9tpmiKNowDD0VCXdBEATbtuHIkSOHPPXUU09TFEVnXMhi69atz3sQpCQj3WhZluU4Dr7zzjt/mJ+fX3T06NEW0zQNy7KsVNuDhQsXzkyVPej1CkQSkyGRLMvSpmmaLMuCK6+88upoNBpdtWrVEp/PJ1iWZRKISrat8/v9AUVR5Keffvr1srKy3FR4RXRfYMJjQFIOg2VZ1rZtu7a29odDhgwJ//rXv3738OHDRz14sFOh5T6fj6coii4qKspZvnz5SioFGET3oVAqRuoKk7ERv98fgBDa5eXlJddcc02lrutw06ZNTzAMw6uqKqfI46ODwWBAVdX47bfffvfs2bMnY4yTqgV0b+8Be/fubSQqCSGEyYAAx3EgxhhUVFSMBwCA999//w89PT26IAhCKmCIMEEQhIDjOOaKFSueFwSBSyYTeu2G7t279/OOjo4IqWJL1h9PURQoKCgYBgAAx48fF//4xz/+JisrK6yqqpoqh4Pned40TXPChAkTFi9efGNGQFA0GpWi0Wg3y7J8shhAtE0QhDAAgIIQ4nfeeWcrhBBACO1UMYBhGNq7G9hLlixZk5+fH/ICkuljgKZplmEYcjLhwHVd5Kk7RaoZTpw40aIoCmQYhnUcB6aKCcQpGDp0aMmyZcuWJMsD7DUE2bYNjx079nkyi50IBHk2BnvGX7Nt20z1vYdhGJplWd4wDHXhwoUPfO9738tPhi2g+xIPeu+9995GCAGEEIQQJs0oyrL8DWGAaZo2hNBmGCblUTIvJIIKCwvzHnrooXvTZgMIA5qamr7o6uqKQQgRQmhA4QBjjMg6X3755YEEWHK9UAWdDi3w+XwBy7LMm2666celpaV5A60FfUpJtrS0fNPa2voVz/PCQBtix3Ggz+cT2traIrt3796f2M9E0zQLAEhLSwzLsiyE0C4uLi66//777xpoW9AnBhiG4Rw5cuR/A4GAgDFGA7kRRVFkhmHYxsbG95ubmzsSXEKWYRg2XS1JFEUBlmV5AACqr6+/NT8/PzSQgTq6r3mBP//5zx9ijAHyDMH5bgBCCGVZjrMsS9u2Tb/44otrAQCIRKQFQfBxHMcnKwQCehct5Q3D0EeNGlV+1113/Vda3FDCgL17937S3d0dRwghEh/qL5nfkk5RFMtxXN6DDz544wcffHAgsfGvuLi4OBQKCQghxDAMmyYtoAEANMYYzp49+1a/3+8bKC3oczS0ra2tp62t7TjLssL5+Pu6ruscx/EURYUOHTp04Prrr6/+1a9+9VuyFmFAdXX1FYIgAIwxSme6kERmq6qqJt1www3Xpq0xkKIo+t13390OIcSqqva5Os51XazruoYxxh999NHf6uvrpwIAmNNpWygU4vfv39+EEHKTkYfoT2EXhND9/e9/vyOtSZvnn39+DcYYS5Ik9SV3CyF0NU3TEEJ448aNqwRB4E7XREEkvbKysjQWizmxWCyaCZXYlmU5qqoqsVjMqKmpGZPyJD45pDlz5lxlWRaWJEm0bdvtbdZLlmXJq9lfdbbGCbLOPffcc7PjODgSifRkSnmjJEkSxhhv2rRpNUhXicqYMWPKIpGI5tWIWr2s1zcghNbevXs/zsrK8p3r8AVB4BobG/d7adCMKQTWNE2zbds6cODAFyUlJdkphSGyUFlZWW5HR0ePYRi9ytlCCN1oNNqj6zqeMWPGpLOpLvn/6dOnV9q2jSVJktLRiXk2isfjIkIIL1my5EfnC0P9elLXddM0TYvjOL63t9xAIBA6fvz4Vx9//PHnZ7pNEveTpmn6nnvuWc6yLGIYhk5HHOgcSMBSFAVqa2vnUBSVuoo6skggEOAOHDjwBYTQ1XXdOEe1wXfY/8QTT9zXG4ibNm3aeMMw3Hg8Lmaa9JM+ZV3XNVVVrenTp1eejxb06ynLspAsy5HeSCZCCDiOY+u6jhoaGhrPhJlE+lmWZZYvX76OZVnE8zzPsmzG1aHyPM9blmUGAgF+1qxZ9ecTH6L7GLEkFykcj8cj5Ix7o7KGYdjxeFw8GwMAAGDevHlXXX311XWqqqqCIARAhhLHcYJt23ZdXd1NhYWF4f5GSfsrXejvf//7YYLvZ+O+F0KgdV1XI5FI9EzQhhACubm5/p/97GcvIYRsv98vZHIznc/nEyCE9oQJE8bNnDlzcn+9oX6rd2dnZ1eCBqCzMcCLnCKE0Fn19P77779n1KhRww3D0Hme50EGE8uyNEmR1tbWzuzvECn6PFSQ6wP20fjbL+LTGV6MMZg6deqoBx54YJVhGLLf7w+lIwHTH1tg27Y9bdq0BUOGDMnrjxbQ/fWEOjs7vyHTqs7GeQ9ekG3bpmVZMJFpBHoEQeDXr1+/leM4m2EYnuf5QdF/FggEApZl6WPGjCmvq6urSSkDvv76668NwwC6ritnq5YzDEPnOI4VRTEmiqJxuu+sXLly6aRJkyZZlmX7fD4eDCIiKZHLL7/8KgAAlfTEUULHvK+hoeFjjDGORCJdp/rrpNrYixfhBQsWXJn4POHZ3Llzr3BdF0uSlJE+/+nuNY7jOLZtO5ZlWZFIpCcej4uHDh06Ul5eXpCS0ERCSCJ7586d270glajrugYhdE3T/G5OQ1tbW8/s2bMnn9LwDQAAoLy8vODkyZNdhmFo57rQpWsMDkLIJYdNpoOpqqrouq6RSQGku+f222//PkhVhw05RJ/Px/30pz/9sSzLrif1PYZhGK7r4m3btr06fPjwvNM9x7IsS5iXCbH+U/vUdF03RFEUY7FYVJZlyXX/oZy6ruPOzk7lxIkTXfv27fv4ySeffPiWW26ZX1ZWlpXS4Fwi9NfU1Iz+05/+9If29vZoc3Pz1zfffPN1jCcKiRsiP69cufJBAj3pnD+EEHJN03QMwzAkSZKi0WgPadTwori4vb09+tlnn32+ZcuWXy5cuHDu5MmTR5aXl+eXlpZmeTmNfp84NRCaQLwajuPY0tLSsCRJRjweN04ddUl+vu666y7fsWPHPsdxVEEQAqn2+THGwHVdSFKjXi2o4BXlAkVR9GPHjn22a9euN/bv37+vubn5q56eHsUwDPdMdx6apr/z6tKSrjzVETq1hJF8XlxcnPXFF18cMU3TSDX0eOMwnQQs17wYPz527FjHli1bnpsxY8bk0aNHFyZm65J6oRuoX0RCskQjziAF1COPPPLI2LFjR8disUheXl5BilxF5DiO7TiOiTEG2dnZOZZlgS+//PJwQ0PDrldeeeWllpaWk93d3frpLotk7zzPczk5OcG8vLxgSUlJfn5+ftjv9wvBYDAUCoWCrutSr7/++ltdXV1aIjKkhAFEtU+3KIGeefPmTb3zzjsf1jRNDofDOck2VpZl2R7UQL/fH/L7/UJra2vX7t27f7N58+b1jY2Nn5/hbkLn5OQEqqurR1VWVo676KKLSouKioaWlJSMKCoqGlpUVHRRYWFhXmI3LQnGlZSUjFi6dOkK3EscYlPhLSGEQH5+fuCxxx57jqZpG2PMchyXtLVtjyiKAj6fLwQAAIcOHTr0u9/97vmtW7dua2lpiSVKOsdxbFFRUW59fX1tZWXllLy8vOJhw4ZdWlVVNcnn832n4bZt296IZQAh1C3LQhBCyDAMqyiKlJOTk11bW/t9v9+/2jAMszdakBIGYIzBvffeu6i6urpKlmU5KysrnIy1HMeBlmXprusiQRDClmWBDz/88L1XX3113dtvv/0XTdO+G/ydm5sbrKmpGVdXVze9srKydtiwYWNHjx49DEIIMMbIdV2IMda/LeJAKKEMhaYoiqUoimYYhuZ5HrAsy/p8PgEhBEeOHFkxfPjw7MOHD5u9haFUDHq6qLOzU7QsyzBN00iGcZVlWSGTEjVNw9u3b99WV1c3PtHTCwaDvgULFlz1yiuvbGhqajpo2/Y/jSxQVVWSJEmUZVmSZVkxTdPqS9lNPB6Puq6L6+vrq1M98uBslzVq/fr1K8k4yYE+fF3XDUVRRIwxNk0T79ix4426urpxiduoqqq6+MUXX1zT2Ni4lwwb1zRNk2VZUhRFkmVZ0TRNO9/aI/L3LVq06Pq0d9oT6a+pqRkpiqKl67o2kGPOSJ0RqcrYs2fPB/Pnz69JkHb+lltumblz587t33zzDWGQFY/HRUmSJF3XjYEeu0bqlx5//PH7QIZMWaE2bty4GmOME2+XA1CbY0iSJLqui48dO3Zi6dKlPyKR3XA4LCxbtuyOQ4cONZPwgWmahqqqimEYRjLH4ciyrHijk3fwPM+lTQuI9E+ZMqVcURRH0zRloGY+eOWQ2HVd/Nprr20oKysLAwCA3+/nnnrqqXtbW1tPkEIwURSjmqZplmVZqQh3OI7jaJqmxGIx57LLLkvfoFjC9TVr1jwyUNhvGIZFjOyBAwea58+fTyKs1N133z2/ubn5CJHCWCwW1XXdSOb7DM4UV4pGoz0QQjxjxoyxaTHEhOMXX3xx/smTJ3ts27YMw7DOU7UlXdcV27bxli1b1pWUlIQAAGDWrFnj9u/fv58UziqKIpmmaaSzkFcUxajrunjevHk1adEAIv233XbbfwwE9sfjcRFCiOPxuHv33XfPAwBQOTk5wubNmzc4joMhhK4kSaJhGBkxyzoSiXRhjPFtt902J53Javatt976LRlx1l/fntRgNjU1NdXU1IwEAFA/+MEPph49erQDIYS7uro6dV03MmmIeDQajWKM8WOPPXZf2ozvxIkTh8qy7BqG0S/f2rZtR5ZlEWOMd+3a9WZRUVFuMBj0bdq0aS3JISiKomTi9HYS4X3nnXe2p3y4LYGfW2+9tR5jjLu7u7v6+geYpmmRudSbN29eFwqFciZOnFje1NTUTCDNsiwnU18iQd4y0tra2llUVBRMSwvTpk2bniX43VfJ967/eMWKFQ/zPJ93xx13XC+KouNNQY+mcqxlfwt3Xdd1urq6tBEjRuSmHH5GjBiR19nZqUAIrb4clm3bpNIAL1u2bElhYeHQ1atXP+q6Lo7FYtFMatI4FwMsyzJEUXQrKioKQQrb+gEAAMyePbvCdd0+zReFELoIIdcwDOfRRx99aNy4cVXbtm17iVRbZLrUnyYwKFmWhadOnTo0ZfmAxPmiXgIG9XZGhFfAZb/88ssvHDx48Nhzzz23Ztq0aXWqqsqBQCCciSXqZ0MCjDHieR7k5ubmAABOpCwlCQAAw4cPv4zE5nsTB3FdF7AsS7e3t7eJoig/88wzP7/kkkvGaJqmhkKhMACD7k0jNBG+YDCYnRINIIkHnufZq6666vte3U+vKh2IdBcUFBQuWrRoUVFRUZFt23YwGAyBQUpkhEN2dnZeSlOSubm5wvjx46sxxkgQBKGPz+aQdGKml6aD3r/+Ky+lGuD3+zmO4wLk1bV9nReEEAIXwuGT9GU4HM7zMnJ4wPsDwOmninAsy/Ku66K+1veTHCu4MN5CS3shGSFpDRrg9MNXfTzPk5c3X5gvge+dJ0QYwKXUBoTD4SDHcQBjnP6EdAa8c8GzASmFIIFhGJDE2a5gkL0mJedc9bf0QFfGgSTN1xyMxLIscy5nJCkM+DcBUnHHn2sCO/3vY0ravFHg8/n8DMOkjgEURVH/1oJ/uKEcx3EphSCEEPTqKMGF4tP38xwQxhhJkiRBCHHK3NCTJ092O45DQwhtURRjgiAE0jluMl3U09PTFQqFypubmz9FCLlJbVEC/5wToNauXfvkfffd97hhGKYgCHx/W/j7Ev5Nhct7rnUSy08oiqK7u7v1WbNmjWpqaupICQNIPEgQBO4nP/nJ4lmzZv1nbm5uEfUtDRi2ejYGJf6ciLuJOQbyf6dqofcs6sUk9+++5/UFnPU5iqJALBaLtra2Nm/YsGFVQ0PDV+cqUaeSeAkJFhQUhAfyRkbTNOUlngDDMFTC8A+KzJzwDguT7yd07mDiKNA0DVzXxecSKIZhGHLgrutib31wpu4XhmEoVVWt7u7u+Nluv4n0f5Y6t1mO9TW+AAAAAElFTkSuQmCC';

self.addEventListener('push', (event) => {
    let data = {};
    try { data = event.data.json(); } catch (e) { return; }
    const n = data.notification || {};
    /* FCM does not deliver webpush.fcm_options back to the client: it
       translates that link into notification.click_action (proven by the
       logged payload). Read the real field, keep the older guesses for
       other FCM shapes, and only then fall back to the homepage. */
    const link = (data.webpush && data.webpush.fcm_options && data.webpush.fcm_options.link)
        || (data.fcm_options && data.fcm_options.link)
        || n.click_action
        || 'https://www.asbpub.ir/';
    event.waitUntil(self.registration.showNotification(n.title || 'نشر اسب', {
        body: n.body || '',
        /* The art travels inside the worker (PUSH_ICON, PUSH_BADGE): when
           Android could not fetch the icon over the network -- a slow or
           filtered connection -- it drew a grey circle with the site's
           first letter, "W", in its place. */
        icon: PUSH_ICON,
        badge: PUSH_BADGE,
        lang: 'fa',
        dir: 'rtl',
        data: { url: link }
    }));
});

self.addEventListener('notificationclick', (event) => {
    event.notification.close();
    const url = (event.notification.data && event.notification.data.url) || 'https://www.asbpub.ir/';
    event.waitUntil(clients.matchAll({ type: 'window', includeUncontrolled: true }).then((list) => {
        for (const c of list) {
            if ('focus' in c) {
                c.navigate(url).catch(() => { });
                return c.focus();
            }
        }
        return clients.openWindow(url);
    }));
});
