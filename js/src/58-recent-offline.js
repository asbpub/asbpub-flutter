// ==========================================================================
// 58. The last five works read stay on the phone
// --------------------------------------------------------------------------
// Downloading is for works the reader means to keep; this is for the ones
// they were simply reading. Each work page opened with internet is kept in
// its own cache (asb-recent-pages) together with its cover, and only the
// five most recent are kept: the sixth pushes the oldest out. Works the
// reader downloaded do not count and are never touched here. Flash fiction
// and the magazine, which have no download button, are kept the same way.
// Offline, the service worker answers from any cache, so these open like a
// download; 57-offline-links.js lets the tap through for them.
// ==========================================================================
(() => {
    /* Work pages only (they carry the work's key); a pre-order page has
       nothing to read yet. */
    if (!('caches' in window) || !document.querySelector('meta[name="asb-work-key"]')) return;
    if (document.getElementById('preorder-btn') || document.body.classList.contains('preorder-landing')) return;
    if (navigator.onLine === false) return;

    const RECENT = 'asb-recent-pages';
    const DOWNLOADS = 'asb-offline-pages';
    const LIST_KEY = 'asb_recent_works';
    const MAX = 5;

    const page = location.pathname
        .replace(/\/index\.html?$/i, '/')
        .replace(/\.html?$/i, '')
        .replace(/\/+$/, '') || '/';
    const pageUrl = location.origin + page;

    /* The cover the page shows comes in three widths (srcset): keep all
       three, so whichever the phone picks is there offline. */
    const coverUrls = () => {
        const meta = document.querySelector('meta[property="og:image"]');
        const cover = meta && meta.getAttribute('content');
        if (!cover || !/\.webp(\?|$)/i.test(cover)) return cover ? [cover] : [];
        const base = cover.split('?')[0];
        return [base, base.replace(/\.webp$/i, '-480w.webp'), base.replace(/\.webp$/i, '-960w.webp')];
    };

    const readList = () => {
        try { return JSON.parse(localStorage.getItem(LIST_KEY) || '[]') || []; } catch (e) { return []; }
    };

    const keep = async () => {
        try {
            const downloads = await caches.open(DOWNLOADS);
            if (await downloads.match(pageUrl, { ignoreSearch: true })) return;

            const cache = await caches.open(RECENT);
            const res = await fetch(page, { credentials: 'same-origin' });
            if (!res.ok || res.redirected) return;
            await cache.put(pageUrl, res);

            const covers = coverUrls();
            await Promise.all(covers.map(async (u) => {
                try {
                    const c = await fetch(u);
                    if (c.ok) await cache.put(u, c);
                } catch (e) { /* a missing width is not a reason to stop */ }
            }));

            let list = readList().filter((x) => x && x.url !== page);
            list.unshift({ url: page, covers, at: Date.now() });
            const gone = list.slice(MAX);
            list = list.slice(0, MAX);
            for (const old of gone) {
                try {
                    await cache.delete(location.origin + old.url, { ignoreSearch: true });
                    for (const u of old.covers || []) await cache.delete(u);
                } catch (e) { /* next visit tidies up */ }
            }
            try { localStorage.setItem(LIST_KEY, JSON.stringify(list)); } catch (e) { /* the cache still holds it */ }
        } catch (e) { /* keeping is a courtesy; reading never waits for it */ }
    };

    const later = () => {
        if ('requestIdleCallback' in window) window.requestIdleCallback(keep, { timeout: 5000 });
        else setTimeout(keep, 3000);
    };
    if (document.readyState === 'complete') later();
    else window.addEventListener('load', later, { once: true });
})();
