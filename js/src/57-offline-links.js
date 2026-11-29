// ==========================================================================
// 57. Offline: a work that is not on the phone is not opened
// --------------------------------------------------------------------------
// Without internet, a tap on a work the reader never downloaded led to the
// WebView's bare error page ("Webpage not available"), where even the back
// button did nothing in the Android app. Now, while offline, a tap on a work
// first asks the phone whether a copy is kept (any cache: downloads live in
// asb-offline-pages, the last works read in asb-recent-pages). If there is
// one, the link opens as usual; if not, the reader is taken to the library's
// offline section, where the owner's note says why. Online nothing
// changes. Only works are checked: the app's frame pages are kept by the
// service worker and open offline on their own.
// ==========================================================================
(() => {
    if (!('caches' in window)) return;
    const WORK_PATH = /^\/(?:main\/)?(?:short-story|flash-fiction|non-fiction|novel|novelette|magazine)\/.+/;
    const NOTE_KEY = 'asb_offline_note';
    const NOTE = 'این اثر هنوز بارگیری نشده و بدون اینترنت باز نمی‌شود. لطفاً یک بار دیگر کامل بارگیری کنید و سپس به مطالعه بپردازید. 💛';

    const clean = (path) => path
        .replace(/\/index\.html?$/i, '/')
        .replace(/\.html?$/i, '')
        .replace(/\/+$/, '') || '/';

    const isKept = async (url) => {
        const path = clean(url.pathname);
        /* A work is saved under its short address and, for older downloads,
           its first address too; ask for both spellings of each. */
        const tries = [path, path + '/'];
        for (const p of tries) {
            try {
                if (await caches.match(new URL(p, url.origin).href, { ignoreSearch: true })) return true;
            } catch (e) { return true; /* cannot tell: let the link try */ }
        }
        return false;
    };

    document.addEventListener('click', (e) => {
        if (navigator.onLine !== false) return;
        if (e.defaultPrevented || e.button !== 0 || e.metaKey || e.ctrlKey || e.shiftKey || e.altKey) return;
        const a = e.target.closest && e.target.closest('a[href]');
        if (!a || (a.target && a.target !== '_self') || a.hasAttribute('download')) return;
        let url;
        try { url = new URL(a.getAttribute('href'), location.href); } catch (err) { return; }
        if (url.origin !== location.origin || !WORK_PATH.test(url.pathname)) return;
        if (url.pathname === location.pathname) return;
        e.preventDefault();
        isKept(url).then((kept) => {
            if (kept) {
                location.href = url.href;
                return;
            }
            /* Not on the phone: straight to what the reader can read now --
               the library's offline section -- and the note is said there,
               so the move is never a mystery. */
            try { sessionStorage.setItem(NOTE_KEY, '1'); } catch (err) { /* the note just won't show */ }
            const here = location.pathname.replace(/\/+$/, '') === '/library';
            location.href = '/library#books/downloads';
            if (here) showNote();
        });
    }, true);

    /* Arriving in the library after such a tap (or from the worker's small
       offline page): the note, once. */
    function showNote() {
        let pending = false;
        try { pending = sessionStorage.getItem(NOTE_KEY) === '1'; sessionStorage.removeItem(NOTE_KEY); } catch (err) { /* none */ }
        if (!pending) return;
        const say = () => { if (typeof window.asbToast === 'function') window.asbToast(NOTE, 6500); };
        setTimeout(say, 400);
    }
    if (location.pathname.replace(/\/+$/, '') === '/library') showNote();
})();
