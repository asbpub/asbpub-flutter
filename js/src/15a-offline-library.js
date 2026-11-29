// ==========================================================================
// 15a. Offline library
//
// The one thing an installed app can do that a browser tab cannot: hold a
// work on the device and open it in the metro.
//
// What is kept, and where:
//
//   the page itself   -> the Cache API, under a cache of its own. The service
//                        worker already falls back to caches.match() on a
//                        failed navigation, and that search covers every cache,
//                        so a page put here is served without touching sw.js.
//
//   the paid text     -> IndexedDB. It never goes through the service worker,
//                        because /api/ must stay uncached: online, the paywall
//                        has to be asked afresh every time.
//
// The download itself happens online, through the ordinary chunk endpoint, so
// the paywall is the one deciding whether this reader may have the text. Once
// it is granted, the text sits on that device -- which is what every offline
// reader in the world does, and the only way the metro works at all.
//
// This file is numbered 15a so that it is defined before 16 uses it.
// ==========================================================================

(() => {
    const DB_NAME = 'asb-offline';
    const DB_VERSION = 2;
    const STORE = 'works';
    const KEY_PATH = 'key';
    const PAGE_CACHE = 'asb-offline-pages';
    const MAX_CHUNKS = 500;

    const hasIDB = typeof indexedDB !== 'undefined';

    /* The same path, however it was spelled: with or without a trailing
       slash, with or without the extension, and never with a query or a
       fragment. The download is filed under the page, and the reader may
       come back through any of those spellings -- clean URLs on the live
       site, .html on a local build, a trailing slash from an old link. */
    const normalisePath = (value) => {
        if (!value) return '';
        let path = String(value);
        try { path = new URL(path, window.location.origin).pathname; }
        catch (e) { path = path.split('#')[0].split('?')[0]; }
        path = path
            .replace(/\/index\.html?$/i, '/')
            .replace(/\.html?$/i, '')
            .replace(/\/+$/, '');
        return path || '/';
    };

    /* The identity every record is filed under. Supabase may be unreachable,
       but the copy 15-unified-auth keeps is enough to say whose works these
       are -- and whose they are not. */
    const cachedUserId = () => {
        try {
            const session = typeof window.asbCachedSession === 'function' ? window.asbCachedSession() : null;
            return session && session.user ? session.user.id : '';
        } catch (e) { return ''; }
    };

    let dbPromise = null;

    const openDB = () => {
        if (!hasIDB) return Promise.resolve(null);
        if (dbPromise) return dbPromise;
        dbPromise = new Promise((resolve) => {
            let req;
            try { req = indexedDB.open(DB_NAME, DB_VERSION); }
            catch (e) { return resolve(null); }

            req.onupgradeneeded = (event) => {
                const db = req.result;
                const upgradeTx = req.transaction;
                /* An upgrade that aborts -- a row that will not fit, a store
                   that will not go -- leaves no database to use, and without
                   this the promise would hang for the rest of the session. */
                upgradeTx.onabort = () => resolve(null);

                if (!db.objectStoreNames.contains(STORE)) {
                    db.createObjectStore(STORE, { keyPath: KEY_PATH });
                    return;
                }
                if (event.oldVersion >= DB_VERSION) return;

                /* Version 1 filed every work under its slug, so two works in
                   different folders that happened to end in the same last
                   segment overwrote one another and the shelf could not say
                   which of them it was holding. Version 2 files them under the
                   path -- the very key the page cache already uses -- and
                   carries the old rows across inside the same transaction, so
                   an upgrade never costs a reader something they downloaded. */
                const legacy = upgradeTx.objectStore(STORE);
                const readAll = legacy.getAll();
                readAll.onsuccess = () => {
                    const rows = Array.isArray(readAll.result) ? readAll.result : [];
                    try { db.deleteObjectStore(STORE); }
                    catch (e) { return; }
                    const fresh = db.createObjectStore(STORE, { keyPath: KEY_PATH });
                    rows.forEach((row) => {
                        if (!row) return;
                        try {
                            fresh.put(Object.assign({}, row, {
                                key: row.key || row.url || row.slug
                            }));
                        } catch (e) { }
                    });
                };
            };
            req.onsuccess = () => resolve(req.result);
            /* A private window, a browser with storage switched off, a disk
               that is full: every one of them lands here. The library then
               reports itself unavailable and the site behaves exactly as it
               did before this file existed. */
            req.onerror = () => resolve(null);
            req.onblocked = () => resolve(null);
        });
        return dbPromise;
    };

    const tx = async (mode, run) => {
        const db = await openDB();
        if (!db) return null;
        return new Promise((resolve) => {
            let t;
            try { t = db.transaction(STORE, mode); }
            catch (e) { return resolve(null); }
            const store = t.objectStore(STORE);
            let result = null;
            try { result = run(store); } catch (e) { return resolve(null); }
            /* An IDBRequest always carries a `result` property, even when that
               result is undefined -- a get() that found nothing used to fall
               through to the request object itself, which is truthy, so every
               work on the site read as "downloaded" while the shelf stayed
               empty. Ask for `result.result` whenever the runner handed back
               a request, and let undefined stay undefined. */
            t.oncomplete = () => resolve(result && 'result' in result ? result.result : result);
            t.onerror = () => resolve(null);
            t.onabort = () => resolve(null);
        });
    };

    const get = (key) => tx('readonly', (store) => store.get(key));
    const put = (record) => tx('readwrite', (store) => store.put(record));
    const del = (key) => tx('readwrite', (store) => store.delete(key));
    const all = () => tx('readonly', (store) => store.getAll());

    const accessToken = async () => {
        try {
            const { data } = await window.asbSupabase.auth.getSession();
            return (data && data.session) ? data.session.access_token : '';
        } catch (e) { return ''; }
    };

    const currentUserId = async () => {
        const cached = cachedUserId();
        if (cached) return cached;
        try {
            const { data } = await window.asbSupabase.auth.getSession();
            return (data && data.session && data.session.user) ? data.session.user.id : '';
        } catch (e) { return ''; }
    };

    /* Every record belongs to one reader. Rows written before this rule have
       no owner; the one cached identity on the device is the only reader they
       could have come from, so they are adopted -- once -- and re-keyed to the
       normalised path while they are in hand. */
    const adopt = async (rec, uid) => {
        if (!rec || !uid || rec.user_id) return rec;
        const key = normalisePath(rec.key || rec.url);
        const adopted = Object.assign({}, rec, {
            key: key || rec.key,
            url: normalisePath(rec.url || rec.key),
            user_id: uid
        });
        try {
            await put(adopted);
            if (adopted.key !== rec.key) await del(rec.key);
        } catch (e) { }
        return adopted;
    };

    /* The stored path may predate normalisation, so identity is read through
       the same normalising door: direct hit first, a scan of the small shelf
       only when that misses. */
    const findRecord = async (value) => {
        const key = normalisePath(value);
        if (!key) return null;
        const direct = await get(key);
        if (direct) return direct;
        const rows = await all();
        if (!Array.isArray(rows)) return null;
        return rows.find((row) => row && normalisePath(row.key || row.url) === key) || null;
    };

    const pageVariants = (value) => {
        const key = normalisePath(value);
        if (!key) return [];
        const origin = window.location.origin;
        return [key, key + '/', key + '.html', key + '/index.html'].map((p) => origin + p);
    };

    const cacheHasPage = async (cache, row) => {
        for (const url of pageVariants(row.url || row.key)) {
            if (await cache.match(url)) return true;
        }
        return false;
    };

    /* Roughly how much room the paid text took, for the reader's own sense of
       it. Two bytes a character is close enough for Persian text and costs
       nothing to work out. A free work has no chunks at all, so its size comes
       from the page instead -- see cachePage. */
    const weigh = (chunks) => chunks.reduce((sum, c) => {
        const html = typeof c === 'string' ? c : (c && c.html) || '';
        return sum + html.length;
    }, 0) * 2;

    /* Puts the page in the cache the service worker falls back to, and says how
       many bytes actually landed. Returning the count rather than a flag is the
       point: the caller cannot then write a record for a work that is not
       really on the device, and a free work has a size to show on the shelf. */
    const cachePage = async (url) => {
        if (!('caches' in window) || !url) return 0;
        try {
            const cache = await caches.open(PAGE_CACHE);
            const res = await fetch(new Request(url, { cache: 'reload' }));
            if (!res.ok) return 0;
            const bytes = new TextEncoder().encode(await res.clone().text()).length;
            await cache.put(url, res);
            return bytes;
        } catch (e) { return 0; }
    };

    /* The page alone does not make a work readable in a tunnel. It also asks
       for the Supabase SDK and for its cover. The SDK is same-origin since
       Q2; the cover still lives on another origin, and the service worker
       only keeps responses of type 'basic', so the cover was never picked up.
       cache.add() is no use here -- it refuses an opaque response, and an
       opaque response is all a cross-origin fetch without CORS headers can
       give back -- so the copy is fetched and put by hand. A CORS copy is
       asked for first because it is the one that can be read back; an origin
       that will not talk CORS still gets kept as opaque, which is exactly what
       a script tag or an img is prepared to accept. */
    const cacheAsset = async (url) => {
        if (!('caches' in window) || !url) return false;
        try {
            const href = new URL(url, window.location.origin).href;
            const cache = await caches.open(PAGE_CACHE);
            if (await cache.match(href)) return true;
            try {
                const res = await fetch(new Request(href));
                if (res.ok) { await cache.put(href, res); return true; }
            } catch (e) { /* fall through to the opaque copy */ }
            const noCors = new Request(href, { mode: 'no-cors' });
            await cache.put(noCors, await fetch(noCors));
            return true;
        } catch (e) { return false; }
    };

    /* Read off the page rather than written down here, so a version bump in the
       template cannot leave the cache holding an SDK nothing asks for. */
    const sdkUrl = () => {
        const el = document.querySelector('script[src*="supabase"]');
        return el ? el.src : '';
    };

    const uncachePage = async (url) => {
        if (!('caches' in window)) return;
        try {
            const cache = await caches.open(PAGE_CACHE);
            for (const variant of pageVariants(url)) await cache.delete(variant);
        } catch (e) { }
    };

    /* An offline page is only half a page when its pictures are missing, and
       the body images were the part nobody kept: save() cached the cover
       because the shelf shows it and the SDK because the page throws without
       it. The sample's pictures are already in the DOM; the paid text has no
       DOM at all until its chunks are injected, so its <img> tags are read out
       of the stored HTML with a parser that never loads them. */
    const bodyImageUrls = (chunks) => {
        const urls = new Set();
        const collect = (root) => {
            if (!root || typeof root.querySelectorAll !== 'function') return;
            root.querySelectorAll('img[src]').forEach(img => {
                const src = img.getAttribute('src') || '';
                if (src.indexOf('data:') === 0) return;
                try { urls.add(new URL(src, window.location.origin).href); } catch (e) { }
            });
        };
        collect(document.querySelector('.story-body'));
        const parser = new DOMParser();
        (chunks || []).forEach(c => {
            const html = typeof c === 'string' ? c : (c && c.html) || '';
            collect(parser.parseFromString(html, 'text/html').body);
        });
        return Array.from(urls);
    };

    /* Downloads every chunk of a work, in order, and stops on the first thing
       that is not a chunk. onProgress is called with the count so far; there is
       no total to divide by, because the endpoint only says "last" when it gets
       there. A ceiling of 500 is there so a malformed answer cannot spin.

       Each stored chunk remembers whether the server called it the last one.
       A copy whose tail is missing must not pass itself off as the whole work:
       the page can only tell the reader «نسخه‌ی آفلاین کامل نیست» if the last
       chunk it holds says so. */
    const downloadChunks = async (slug, onProgress) => {
        const token = await accessToken();
        if (!token) throw new Error('signed-out');

        const chunks = [];
        for (let i = 0; i < MAX_CHUNKS; i++) {
            const res = await fetch(
                `/api/content/chunk?slug=${encodeURIComponent(slug)}&index=${i}`,
                { headers: { 'Authorization': `Bearer ${token}` } }
            );
            if (res.status === 403) {
                const errBody = await res.json().catch(() => null);
                throw new Error(errBody && errBody.error === 'not_released' ? 'not-released' : 'no-access');
            }
            if (!res.ok) throw new Error('network');

            const data = await res.json();
            if (data.end || !data.chunk) {
                /* Nothing follows the last chunk the server handed over, so
                   that chunk is the end of the work even if it did not carry
                   the flag itself. */
                if (chunks.length) chunks[chunks.length - 1].isLast = true;
                break;
            }

            chunks.push({ html: data.chunk, isLast: !!data.isLast });
            if (typeof onProgress === 'function') onProgress(chunks.length);
            if (data.isLast) break;
        }
        return chunks;
    };

    const api = {
        available: hasIDB,

        async has(key) {
            const uid = cachedUserId();
            if (!uid) return false;
            const rec = await adopt(await findRecord(key), uid);
            return !!rec && rec.user_id === uid;
        },

        async getChunk(key, index) {
            /* A device copy is the reader's own. Without a cached identity
               there is nobody to match it against, and a shared or handed-on
               device must not open a work for whoever picked it up. */
            const uid = cachedUserId();
            if (!uid) return null;

            const rec = await adopt(await findRecord(key), uid);
            if (!rec || rec.user_id !== uid || !Array.isArray(rec.chunks)) return null;
            if (index >= rec.chunks.length) return { end: true, offline: true };

            /* Rows written before chunks carried their own flag hold bare
               HTML; there the count was the only sign of an ending. */
            const stored = rec.chunks[index];
            const html = typeof stored === 'string' ? stored : (stored && stored.html);
            if (!html) return { end: true, offline: true };
            return {
                chunk: html,
                isLast: typeof stored === 'string'
                    ? index === rec.chunks.length - 1
                    : stored.isLast === true,
                offline: true
            };
        },

        async list() {
            const uid = cachedUserId();
            if (!uid) return [];

            const rows = await all();
            if (!Array.isArray(rows)) return [];
            const adopted = await Promise.all(rows.map((row) => adopt(row, uid)));
            return adopted
                .filter((row) => row && row.user_id === uid)
                .sort((a, b) => (b.savedAt || 0) - (a.savedAt || 0));
        },

        /* A row on the shelf promises three things: a page in the cache, a
           record in IndexedDB, and -- for a paid work -- text in its chunks.
           A row that cannot keep that promise is removed rather than left
           leading a reader to a blank screen in the metro. */
        async reconcile() {
            const rows = await api.list();
            if (!('caches' in window) || !rows.length) return rows;

            let cache = null;
            try { cache = await caches.open(PAGE_CACHE); }
            catch (e) { return rows; }

            const alive = [];
            for (const row of rows) {
                const pageOk = await cacheHasPage(cache, row);
                const chunksOk = !row.premium
                    || (Array.isArray(row.chunks) && row.chunks.length > 0);
                if (pageOk && chunksOk) {
                    alive.push(row);
                    continue;
                }
                try { await del(row.key); } catch (e) { }
            }
            return alive.sort((a, b) => (b.savedAt || 0) - (a.savedAt || 0));
        },

        async save(meta, onProgress) {
            if (!hasIDB) throw new Error('unavailable');
            if (!meta.key) throw new Error('page');

            /* L-07: a service worker taking over while this runs reloads the
               page, and a reload cuts the download in half. The updater reads
               this flag and waits for the download to finish. */
            window.__asbOfflineDownloading = true;

            try {
                const uid = await currentUserId();
                if (!uid) throw new Error('signed-out');

                const chunks = meta.premium
                    ? await downloadChunks(meta.slug, onProgress)
                    : [];

                if (meta.premium && !chunks.length) throw new Error('empty');

                const key = normalisePath(meta.key);

                /* The page first, and its size as the receipt. If it did not
                   land there is nothing on the device to open, so the record
                   is not written at all: a row on the shelf that leads
                   nowhere is worse than an honest failure. */
                /* Saved under the address it is read at, and under its key
                   too, so either one opens it offline. */
                const pageBytes = await cachePage(normalisePath(meta.url || key));
                if (!pageBytes) throw new Error('page');
                if (normalisePath(meta.url || key) !== key) await cachePage(key);

                /* Neither of these is the reader's to notice, and both are
                   fatal to an offline open if they are missing: without the
                   SDK the page throws before the chunk loader runs, and
                   without the cover the work opens bare. */
                await cacheAsset(sdkUrl());
                if (meta.cover) await cacheAsset(meta.cover);

                /* The pictures the text itself carries come next. None of them
                   can veto the download: a page that opens with one broken
                   image is a smaller loss than a work that will not save at
                   all, which is why every miss is swallowed rather than
                   counted. */
                await Promise.allSettled(bodyImageUrls(chunks).map(url => cacheAsset(url)));

                /* The two pages the offline library itself needs: its own
                   address, and the catalogue that names the works. A download
                   is the natural moment to make sure both are on the device. */
                const basePath = window.ASB_BASE_PATH || '/';
                await Promise.allSettled([
                    cachePage((basePath.replace(/\/$/, '') || '') + '/library'),
                    cachePage((basePath.replace(/\/$/, '') || '') + '/data/books.json')
                ]);

                const ok = await put({
                    key,
                    slug: meta.slug,
                    title: meta.title || meta.slug,
                    url: normalisePath(meta.url || key),
                    cover: meta.cover || '',
                    premium: !!meta.premium,
                    chunks,
                    bytes: weigh(chunks) + pageBytes,
                    savedAt: Date.now(),
                    user_id: uid
                });

                if (ok === null) throw new Error('storage');

                /* Without this, a browser under storage pressure may evict the
                   offline library first -- exactly the cache that cannot be
                   refilled without the internet it was saved for. */
                try {
                    if (navigator.storage && navigator.storage.persist) navigator.storage.persist();
                } catch (e) { }

                return true;
            } finally {
                window.__asbOfflineDownloading = false;
            }
        },

        async remove(key) {
            const rec = await findRecord(key);
            if (rec && rec.url) await uncachePage(rec.url);
            if (rec && rec.key && rec.key !== rec.url) await uncachePage(rec.key);
            /* The SDK and the cover stay: they belong to every other saved work
               too, and dropping them would break the ones still on the shelf. */
            await del(rec ? rec.key : normalisePath(key));
            return true;
        },

        /* Sign-out, or a deleted account: nothing of this reader's device
           library may wait for the next person who opens the browser. This is
           deliberately not api.list() -- that is scoped to the cached identity,
           and by the time a purge runs there may be no identity left to read. */
        async clear() {
            const rows = await all();
            if (Array.isArray(rows)) {
                for (const row of rows) {
                    if (!row) continue;
                    if (row.url || row.key) await uncachePage(row.url || row.key);
                    if (row.url && row.key && row.key !== row.url) await uncachePage(row.key);
                    if (row.key) await del(row.key);
                }
            }
            try {
                if ('caches' in window) await caches.delete(PAGE_CACHE);
            } catch (e) { }
        }
    };

    window.asbOffline = api;

    // ----------------------------------------------------------------------
    // The button in the reader bar
    // ----------------------------------------------------------------------

    /* Both shapes close. The first drawing used a tray open at the top, which
       at twenty pixels beside five finished icons read as a picture that had
       failed to load rather than as a deliberate outline. */
    const SVG_OPEN =
        '<svg viewBox="0 0 24 24" width="20" height="20" fill="none" stroke="currentColor" ' +
        'stroke-width="2" stroke-linecap="round" stroke-linejoin="round">';

    const ICON_DOWN = SVG_OPEN +
        '<line x1="12" y1="3" x2="12" y2="15"></line>' +
        '<polyline points="8 11 12 15 16 11"></polyline>' +
        '<path d="M4 17v2a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2v-2"></path></svg>';

    const ICON_SAVED = SVG_OPEN +
        '<circle cx="12" cy="12" r="9"></circle>' +
        '<polyline points="8 12 11 15 16 9"></polyline></svg>';

    const say = (msg) => {
        if (typeof window.asbToast === 'function') window.asbToast(msg);
    };

    /* The site's own digit helper is a local of another file and never reached
       window, so asking for it got undefined and the counter counted in Latin
       numerals in the middle of a Persian interface. */
    const faNum = (n) => String(n).replace(/[0-9]/g, (d) => '۰۱۲۳۴۵۶۷۸۹'[d]);

    const currentSlug = () => {
        const parts = window.location.pathname.replace(/^\/|\/$/g, '').split('/');
        return (parts.pop() || '').replace('.html', '');
    };

    /* The path is the key. The slug is only ever what the chunk endpoint asks
       for, and on its own it is not unique across folders. The key is stored
       normalised so the reader's trailing slash or a .html suffix cannot make
       the same work look like two. */
    /* The key is the work's lasting one (00c-work-key.top.js), so a work
       saved before its address got shorter is still recognised as saved. */
    const pageKey = () => normalisePath(window.asbWorkKey || window.location.pathname);
    /* Where the reader opens it now: the short address. */
    const pageUrl = () => normalisePath(window.location.pathname);

    const pageMeta = () => {
        const ogTitle = document.querySelector('meta[property="og:title"]');
        const ogImage = document.querySelector('meta[property="og:image"]');
        const h1 = document.querySelector('h1.story-title, h1.page-title, h1');
        return {
            key: pageKey(),
            slug: currentSlug(),
            url: pageUrl(),
            title: (h1 && h1.innerText.trim())
                || (ogTitle && ogTitle.content)
                || document.title,
            cover: ogImage ? ogImage.content : '',
            premium: !!window.isPremiumReader
        };
    };

    /* One download button's behaviour, wherever it sits: the reader's top
       bar, or (for a work that has no reader) the work page's icon row. */
    const wireButton = async (btn, key) => {
        let saved = await api.has(key);
        let busy = false;

        const LABEL_IDLE = 'بارگیری برای مطالعه‌ی آفلاین';
        const LABEL_SAVING = 'در حال بارگیری…';
        const LABEL_SAVED = 'بارگیری‌شده در دستگاه';

        const paint = () => {
            btn.innerHTML = saved ? ICON_SAVED : ICON_DOWN;
            btn.classList.toggle('is-saved', saved);
            const label = saved ? LABEL_SAVED : LABEL_IDLE;
            btn.setAttribute('aria-label', label);
            btn.title = label;
        };

        paint();

        btn.addEventListener('click', async () => {
            if (busy) return;

            if (saved) {
                await api.remove(key);
                saved = false;
                paint();
                say('نسخه‌ی آفلاین این اثر از دستگاه حذف شد.');
                renderShelf();
                return;
            }

            /* The paid text is fetched over the network, so this cannot be
               done from a train with no signal. Saying so is kinder than a
               failed request. */
            if (!navigator.onLine) {
                say('برای بارگیری باید به اینترنت وصل باشید.');
                return;
            }

            busy = true;
            btn.classList.add('is-busy');
            btn.innerHTML = '<span class="asb-offline-count">۰</span>';
            btn.setAttribute('aria-label', LABEL_SAVING);
            btn.title = LABEL_SAVING;

            try {
                await api.save(pageMeta(), (n) => {
                    const el = btn.querySelector('.asb-offline-count');
                    if (el) el.innerText = faNum(n);
                });
                saved = true;
                say('این اثر برای مطالعه‌ی آفلاین ذخیره شد.');
                renderShelf();
            } catch (e) {
                const reason = e && e.message;
                if (reason === 'signed-out') say('ابتدا وارد حساب کاربری خود شوید.');
                else if (reason === 'no-access') say('قفل این اثر هنوز برای شما باز نشده‌است.');
                else if (reason === 'not-released') say('این اثر از تاریخ انتشار در دسترس خواهد بود.');
                else if (reason === 'storage') say('فضای ذخیره‌سازی دستگاه کافی نیست.');
                else say('بارگیری اثر انجام نشد؛ لطفاً دوباره تلاش کنید.');
            }

            busy = false;
            btn.classList.remove('is-busy');
            paint();
        });
    };

    const buildButton = async () => {
        const bar = document.getElementById('ereader-top-bar');
        if (!bar || !hasIDB) return;
        if (document.getElementById('asb-offline-btn')) return;

        const key = pageKey();
        const slug = currentSlug();
        if (!slug) return;

        const wrap = document.createElement('div');
        wrap.className = 'ereader-settings-wrapper asb-offline-wrapper';

        const btn = document.createElement('button');
        btn.id = 'asb-offline-btn';
        btn.className = 'ereader-gear-btn asb-offline-btn';
        btn.type = 'button';

        await wireButton(btn, key);

        wrap.appendChild(btn);
        bar.appendChild(wrap);
    };

    /* Flash fiction and the magazine have no reader, so no reader bar to hold
       the button: theirs sits in the work page's own icon row, beside the
       share button, for a signed-in reader. A download made here lands in
       the same «بارگیری‌شده» list as any other. */
    const buildPageButton = async () => {
        if (!hasIDB || !cachedUserId()) return;
        if (document.getElementById('enter-reading-mode')) return;
        if (!document.querySelector('meta[name="asb-work-key"]')) return;
        if (document.getElementById('asb-offline-page-btn')) return;
        const share = document.querySelector('.icon-btn.js-open-share');
        if (!share || !currentSlug()) return;

        const btn = document.createElement('button');
        btn.id = 'asb-offline-page-btn';
        btn.className = 'icon-btn asb-offline-page-btn';
        btn.type = 'button';
        await wireButton(btn, pageKey());
        share.insertAdjacentElement('afterend', btn);
    };

    // ----------------------------------------------------------------------
    // The shelf on the library page
    // ----------------------------------------------------------------------

    const esc = (s) => String(s == null ? '' : s)
        .replace(/&/g, '&amp;').replace(/</g, '&lt;')
        .replace(/>/g, '&gt;').replace(/"/g, '&quot;');

    /* The catalogue is where a download learns its author and, on an older
       record that predates covers, its cover. It is cached on the device by
       save() above, so this lookup still answers in a tunnel; a miss simply
       leaves the line out rather than inventing a name. */
    let cataloguePromise = null;
    const catalogue = () => {
        if (!cataloguePromise) {
            cataloguePromise = (async () => {
                try {
                    const res = await fetch(`${window.ASB_BASE_PATH || '/'}data/books.json`);
                    if (!res.ok) return {};
                    const books = await res.json();
                    const map = {};
                    (Array.isArray(books) ? books : []).forEach((book) => {
                        if (!book) return;
                        const meta = { author: book.author || '', cover: book.cover || '', title: book.title || '' };
                        if (book.slug) map[book.slug] = meta;
                        if (book.url) map[normalisePath(book.url)] = meta;
                    });
                    return map;
                } catch (e) { return {}; }
            })();
        }
        return cataloguePromise;
    };

    /* The reading glasses of the work page's own «مطالعه» button; the open
       book is the short-story category's mark and said the wrong thing here. */
    const READ_ICON = SVG_OPEN +
        '<circle cx="5.6" cy="14.6" r="3.2"></circle>' +
        '<circle cx="18.4" cy="14.6" r="3.2"></circle>' +
        '<path d="M8.8 14.6h6.4M2.4 14.6 1.4 10M21.6 14.6 22.6 10"></path></svg>';

    const TRASH_ICON = SVG_OPEN +
        '<path d="M3 6h18"></path>' +
        '<path d="M8 6V4a1 1 0 0 1 1-1h6a1 1 0 0 1 1 1v2"></path>' +
        '<path d="M19 6l-1 14a2 2 0 0 1-2 2H8a2 2 0 0 1-2-2L5 6"></path></svg>';

    const BOOK_ICON = SVG_OPEN +
        '<path d="M4 19.5A2.5 2.5 0 0 1 6.5 17H20"></path>' +
        '<path d="M6.5 2H20v20H6.5A2.5 2.5 0 0 1 4 19.5v-15A2.5 2.5 0 0 1 6.5 2z"></path></svg>';

    const CHECK_ICON = SVG_OPEN +
        '<circle cx="12" cy="12" r="9"></circle>' +
        '<polyline points="8 12 11 15 16 9"></polyline></svg>';

    const shelfHTML = (rows, books) => {
        /* An empty device library still says what this tab is for: a reader who
           has never noticed the button in the reader bar would otherwise find
           nothing but a blank pane. */
        if (!rows.length) {
            return `
            <div class="asb-dl-empty">
                <span class="lib-empty-icon" aria-hidden="true">${ICON_DOWN}</span>
                <h2 class="asb-dl-empty-title">هنوز اثری بارگیری نشده‌است</h2>
                <p class="asb-dl-empty-text">با زدن دکمه‌ی بارگیری در نوار بالای کتاب‌خوان، می‌توانید اثر محبوبتان را بدون اینترنت هم بخوانید.</p>
            </div>`;
        }

        const items = rows.map((row) => {
            const book = books[row.slug] || books[normalisePath(row.url || row.key)] || {};
            const href = esc(row.url || row.key);
            const title = esc(row.title || '');
            const cover = row.cover || book.cover || '';
            return `
            <article class="asb-dl-card">
                <a class="asb-dl-cover" href="${href}" tabindex="-1" aria-hidden="true">
                    ${cover ? `<img src="${esc(cover)}" alt="" loading="lazy">` : BOOK_ICON}
                </a>
                <div class="asb-dl-body">
                    <a class="asb-dl-title" href="${href}">${title}</a>
                    ${book.author ? `<span class="asb-dl-author">${esc(book.author)}</span>` : ''}
                    <span class="asb-dl-badge">${CHECK_ICON}<span>آماده‌ی مطالعه‌ی آفلاین</span></span>
                </div>
                <div class="asb-dl-actions">
                    <a class="asb-dl-read" href="${href}">${READ_ICON}<span>مطالعه</span></a>
                    <button class="asb-dl-remove" type="button" data-key="${esc(row.key)}"
                            aria-label="حذف «${title}» از این دستگاه">${TRASH_ICON}<span>حذف</span></button>
                </div>
            </article>`;
        }).join('');

        return `
            <p class="asb-dl-status" role="status">
                ${ICON_DOWN}
                <span><strong>${faNum(rows.length)}</strong> اثر در این دستگاه ذخیره شده و بدون اینترنت در دسترس است</span>
            </p>
            <div class="asb-dl-list">${items}</div>`;
    };

    const renderShelf = async () => {
        /* The downloads have a tab of their own now; anywhere else there is no
           slot and nothing to do. */
        const slot = document.getElementById('lib-downloads-slot');
        if (!slot || !hasIDB) return;

        const [rows, books] = await Promise.all([api.reconcile(), catalogue()]);
        let box = document.getElementById('asb-offline-shelf');

        if (!box) {
            box = document.createElement('section');
            box.id = 'asb-offline-shelf';
            box.className = 'asb-offline-shelf';
            slot.appendChild(box);
        }

        box.innerHTML = shelfHTML(rows, books);

        box.querySelectorAll('.asb-dl-remove').forEach((el) => {
            el.addEventListener('click', async () => {
                await api.remove(el.dataset.key);
                say('نسخه‌ی آفلاین این اثر از دستگاه حذف شد.');
                renderShelf();
            });
        });
    };

    buildButton();
    buildPageButton();
    renderShelf();
})();