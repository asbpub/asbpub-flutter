/* GENERATED FILE - do not edit. Edit js/src/*.js instead. */
window.asbWorkKey = (() => {
    const meta = document.querySelector('meta[name="asb-work-key"]');
    const raw = (meta && meta.content) || window.location.pathname;

    const key = raw.replace(/\/index\.html$/, '').replace(/\.html$/, '').replace(/\/$/, '');
    return key || '/';
})();

document.addEventListener('keydown', e => {
    if (document.body.classList.contains('reading-mode-active')) {
        if ((e.ctrlKey || e.metaKey) && (e.key === 'c' || e.key === 'C')) {
            const selection = window.getSelection().toString().trim();
            if (selection.length > 0) {
                e.preventDefault();
                if (typeof window.openShareCardFromSelection === 'function') {
                    window.openShareCardFromSelection();
                }
            }
        }
    }
});

(() => {
    'use strict';

    const KEY_FONT = 'asb_reading_font';
    const KEY_SIZE = 'asb_font_size';
    const KEY_LEADING = 'asb_line_height';

    const FONT_FAMILY_MAP = {
        vazirmatn: "'Vazirmatn', var(--font-primary)",
        arad: "'Arad', var(--font-primary)",
        lotus: "'Lotus', var(--font-primary)",
        nazanin: "'Nazanin', var(--font-primary)"
    };

    const LEADING_STEPS = [0.9, 1, 1.12, 1.26];
    const DEFAULT_LEADING = 1;

    const clampSize = (n) => Math.min(1.8, Math.max(0.9, Math.round(n * 100) / 100));

    const snapLeading = (n) => {
        if (!Number.isFinite(n)) return DEFAULT_LEADING;
        return LEADING_STEPS.reduce((best, step) =>
            Math.abs(step - n) < Math.abs(best - n) ? step : best, LEADING_STEPS[0]);
    };

    const read = (key) => {
        try { return localStorage.getItem(key); } catch (e) { return null; }
    };
    const write = (key, value) => {
        try { localStorage.setItem(key, value); } catch (e) {  }
    };

    const prefs = {
        get font() {
            const v = read(KEY_FONT);
            return FONT_FAMILY_MAP[v] ? v : 'vazirmatn';
        },
        get size() {
            const v = parseFloat(read(KEY_SIZE));
            return Number.isFinite(v) ? clampSize(v) : 1.15;
        },
        get leading() {
            const raw = read(KEY_LEADING);
            return raw === null ? DEFAULT_LEADING : snapLeading(parseFloat(raw));
        }
    };

    const applyLeading = () => {
        document.documentElement.style.setProperty(
            '--reading-leading-scale', String(prefs.leading));
    };

    applyLeading();

    window.asbReadingPrefs = {
        steps: LEADING_STEPS.slice(),

        read: () => ({
            font: prefs.font,
            size: prefs.size,
            leading: prefs.leading
        }),

        set(patch) {
            if (patch.font && FONT_FAMILY_MAP[patch.font]) {
                write(KEY_FONT, patch.font);
                document.documentElement.style.setProperty(
                    '--ereader-font-family', FONT_FAMILY_MAP[patch.font]);
                document.body.setAttribute('data-reading-font', patch.font);
            }
            if (Number.isFinite(patch.size)) {
                const size = clampSize(patch.size);
                write(KEY_SIZE, size);
                const engine = document.getElementById('ereader-fluid-engine');
                if (engine) engine.style.setProperty('--ereader-font-size', `${size}rem`);
            }
            if (Number.isFinite(patch.leading)) {
                write(KEY_LEADING, snapLeading(patch.leading));
                applyLeading();
            }

            const settled = window.asbReadingPrefs.read();
            document.dispatchEvent(new CustomEvent('asb:reading-prefs', { detail: settled }));
            return settled;
        },

        adoptRemote(row) {
            if (!row) return;
            const patch = {};
            if (!read(KEY_FONT) && row.font_family) patch.font = row.font_family;
            if (!read(KEY_SIZE) && Number.isFinite(parseFloat(row.font_size))) {
                patch.size = parseFloat(row.font_size);
            }
            if (read(KEY_LEADING) === null && Number.isFinite(parseFloat(row.line_height))) {
                patch.leading = parseFloat(row.line_height);
            }
            if (Object.keys(patch).length) window.asbReadingPrefs.set(patch);
        },

        async push() {
            try {
                if (!window.asbSupabase) return false;
                const { data: { session } } = await window.asbSupabase.auth.getSession();
                if (!session) return false;
                const current = window.asbReadingPrefs.read();
                const { error } = await window.asbSupabase.from('user_settings').upsert({
                    user_id: session.user.id,
                    font_family: current.font,
                    font_size: current.size,
                    line_height: current.leading,
                    updated_at: new Date().toISOString()
                }, { onConflict: 'user_id' });
                return !error;
            } catch (e) {
                return false;
            }
        },

        async pull() {
            try {
                if (!window.asbSupabase) return null;
                const { data: { session } } = await window.asbSupabase.auth.getSession();
                if (!session) return null;
                const { data, error } = await window.asbSupabase
                    .from('user_settings')
                    .select('font_family, font_size, line_height')
                    .eq('user_id', session.user.id)
                    .maybeSingle();
                if (error) return null;
                window.asbReadingPrefs.adoptRemote(data);
                return data;
            } catch (e) {
                return null;
            }
        }
    };
})();

window.asbShelfStore = (() => {
    const KEY = 'asb_library_shelves_v1';
    const WANT_ID = '__want';

    const clean = (list) => (Array.isArray(list) ? list : [])
        .filter(s => s && typeof s.id === 'string' && typeof s.title === 'string')
        .map(s => {
            const out = {
                id: s.id,
                title: s.title.slice(0, 60),
                slugs: Array.isArray(s.slugs) ? s.slugs.filter(x => typeof x === 'string') : [],
                createdAt: s.createdAt || ''
            };

            if (s.id === WANT_ID && s.seeded) out.seeded = true;
            return out;
        });

    const readAll = () => {
        try { return clean(JSON.parse(localStorage.getItem(KEY) || '[]')); } catch (e) { return []; }
    };
    const shelvesOf = (all) => all.filter(s => s.id !== WANT_ID);
    const wantOf = (all) => all.find(s => s.id === WANT_ID) || null;

    const readLocal = () => shelvesOf(readAll());

    const writeAll = (list) => {
        try { localStorage.setItem(KEY, JSON.stringify(clean(list))); } catch (e) {  }
    };

    const session = async () => {
        if (!window.asbSupabase) return null;
        try {
            const { data } = await window.asbSupabase.auth.getSession();
            return data && data.session ? data.session : null;
        } catch (e) { return null; }
    };

    const push = async (list) => {
        const s = await session();
        if (!s) return false;
        const { error } = await window.asbSupabase.from('library_shelves').upsert({
            user_id: s.user.id,
            shelves: clean(list),
            updated_at: new Date().toISOString()
        }, { onConflict: 'user_id' });
        return !error;
    };

    const pull = async () => {
        const s = await session();
        if (!s) return null;
        const { data, error } = await window.asbSupabase
            .from('library_shelves').select('shelves').eq('user_id', s.user.id).limit(1);
        if (error || !Array.isArray(data)) return null;
        if (data.length) {
            const all = clean(data[0].shelves);
            writeAll(all);
            return shelvesOf(all);
        }
        const local = readAll();
        if (local.length) await push(local);
        return shelvesOf(local);
    };

    const commit = (all) => {
        writeAll(all);
        push(all).catch(() => {  });
    };

    const save = (list) => {
        const want = wantOf(readAll());
        commit(want ? [...shelvesOf(clean(list)), want] : shelvesOf(clean(list)));
    };

    const want = () => {
        const w = wantOf(readAll());
        return w ? { slugs: w.slugs.slice(), seeded: !!w.seeded } : null;
    };

    const setWant = (slug, on, opts) => {
        const all = readAll();
        let w = wantOf(all);
        if (!w) {
            w = { id: WANT_ID, title: 'آن‌چه می‌خواهم مطالعه کنم', slugs: [], createdAt: new Date().toISOString() };
            all.push(w);
        }
        const list = Array.isArray(slug) ? slug : [slug];
        list.forEach((x) => {
            const at = w.slugs.indexOf(x);
            if (on && at === -1) w.slugs.push(x);
            if (!on && at !== -1) w.slugs.splice(at, 1);
        });
        if (opts && opts.seeded) w.seeded = true;
        commit(all);
    };

    return { readLocal, pull, save, want, setWant };
})();

window.asbScrollBelowHeader = (el) => {
    if (!el) return;
    const header = document.getElementById('mainHeader');

    const cover = header ? header.offsetHeight : 0;
    const top = el.getBoundingClientRect().top;

    if (top >= cover + 8 && top < window.innerHeight - 48) return;
    const reduced = window.matchMedia('(prefers-reduced-motion: reduce)').matches;
    window.scrollTo({
        top: Math.max(0, window.scrollY + top - cover - 12),
        behavior: reduced ? 'auto' : 'smooth',
    });
};

document.addEventListener('DOMContentLoaded', () => {

(() => {
    if (typeof window === 'undefined' || typeof window.addEventListener !== 'function') return;

    const markHandled = (value) => {
        if (!value || typeof value.then !== 'function') return;
        Promise.resolve(value).catch(() => { });
    };

    const optsOut = (value) => {
        if (typeof value !== 'string' || !value) return false;
        let url;
        try {
            url = new URL(value, 'https://www.asbpub.ir');
        } catch (error) {
            return false;
        }
        const path = url.pathname.replace(/\/+$/, '').replace(/(?:\/index)?\.html$/, '');
        if (path === '/main/gift' || path === '/payment-return') return true;
        return path === '/library' && url.searchParams.has('gift');
    };

    const handleTransition = (event) => {
        const transition = event && event.viewTransition;
        if (!transition) return;
        markHandled(transition.ready);
        markHandled(transition.finished);
        markHandled(transition.updateCallbackDone);
        const activation = event.activation;
        const destination = activation && activation.entry && activation.entry.url;

        const inApp = typeof navigator !== 'undefined' && String(navigator.userAgent || '').indexOf(' AsbApp/') !== -1;
        if (!inApp && !optsOut(destination)) return;
        if (typeof transition.skipTransition !== 'function') return;
        try {
            transition.skipTransition();
        } catch (error) {

        }
    };

    window.addEventListener('pageswap', handleTransition);
    window.addEventListener('pagereveal', handleTransition);
})();

const escapeHTML = (str) => {

    if (str === null || str === undefined || str === '') return '';
    return String(str).replace(/[&<>'"]/g, tag => ({
        '&': '&amp;', '<': '&lt;', '>': '&gt;', "'": '&#39;', '"': '&quot;'
    }[tag]));
};

const toPersianDigits = (num) => {
    const farsiDigits = ['۰', '۱', '۲', '۳', '۴', '۵', '۶', '۷', '۸', '۹'];
    return num.toString().replace(/\d/g, x => farsiDigits[x]);
};

const safeSetStorage = (key, value) => {
    try { localStorage.setItem(key, value); return true; } catch (e) { console.warn('Storage full or disabled'); return false; }
};

const safeGetStorage = (key) => {
    try { return localStorage.getItem(key); } catch (e) { return null; }
};

const safeRemoveStorage = (key) => {
    try { localStorage.removeItem(key); } catch (e) {  }
};

const showConfirmModal = window.asbConfirm = (message) => {
    return new Promise((resolve) => {
        const modal = document.getElementById('global-confirm-modal');
        if (!modal) return resolve(confirm(message));
        document.getElementById('confirm-modal-desc').innerText = message;
        modal.style.display = 'flex';
        document.body.classList.add('asb-modal-lock');
        setTimeout(() => modal.classList.add('active'), 10);

        const btnYes = document.getElementById('confirm-modal-yes');
        const btnNo = document.getElementById('confirm-modal-no');
        const btnClose = document.getElementById('close-confirm-modal');

        const cleanup = (result) => {
            modal.classList.remove('active');
            document.body.classList.remove('asb-modal-lock');
            setTimeout(() => modal.style.display = 'none', 300);
            btnYes.removeEventListener('click', onYes);
            btnNo.removeEventListener('click', onNo);
            btnClose.removeEventListener('click', onNo);
            resolve(result);
        };

        const onYes = () => cleanup(true);
        const onNo = () => cleanup(false);

        btnYes.addEventListener('click', onYes);
        btnNo.addEventListener('click', onNo);
        btnClose.addEventListener('click', onNo);
    });
};

const showPromptModal = (message) => {
    return new Promise((resolve) => {
        const modal = document.getElementById('global-prompt-modal');
        if (!modal) return resolve(prompt(message));
        document.getElementById('prompt-modal-desc').innerText = message;
        const input = document.getElementById('prompt-modal-input');
        input.value = '';
        modal.style.display = 'flex';
        document.body.classList.add('asb-modal-lock');
        setTimeout(() => { modal.classList.add('active'); input.focus(); }, 10);

        const btnSubmit = document.getElementById('prompt-modal-submit');
        const btnClose = document.getElementById('close-prompt-modal');

        const cleanup = (result) => {
            modal.classList.remove('active');
            document.body.classList.remove('asb-modal-lock');
            setTimeout(() => modal.style.display = 'none', 300);
            btnSubmit.removeEventListener('click', onSubmit);
            btnClose.removeEventListener('click', onClose);
            resolve(result);
        };

        const onSubmit = () => cleanup(input.value.trim());
        const onClose = () => cleanup(null);

        btnSubmit.addEventListener('click', onSubmit);
        btnClose.addEventListener('click', onClose);
    });
};

    const themeToggleBtn = document.getElementById('themeToggle');
    const themeIcon = document.getElementById('themeIcon');
    const htmlElement = document.documentElement;

    const sunIconPath = '<circle cx="12" cy="12" r="5"></circle><line x1="12" y1="1" x2="12" y2="3"></line><line x1="12" y1="21" x2="12" y2="23"></line><line x1="4.22" y1="4.22" x2="5.64" y2="5.64"></line><line x1="18.36" y1="18.36" x2="19.78" y2="19.78"></line><line x1="1" y1="12" x2="3" y2="12"></line><line x1="21" y1="12" x2="23" y2="12"></line><line x1="4.22" y1="19.78" x2="5.64" y2="18.36"></line><line x1="18.36" y1="5.64" x2="19.78" y2="4.22"></line>';
    const moonIconPath = '<path d="M21 12.79A9 9 0 1 1 11.21 3 7 7 0 0 0 21 12.79z"></path>';

    const savedGlobalTheme = safeGetStorage('asb-theme') || 'light';

    function setGlobalTheme(themeName) {
        htmlElement.setAttribute('data-theme', themeName);
        safeSetStorage('asb-theme', themeName);

        const asbApp = window.Capacitor && window.Capacitor.Plugins && window.Capacitor.Plugins.AsbApp;
        if (asbApp && navigator.userAgent.indexOf(' AsbApp/') !== -1) {
            asbApp.setTheme({ theme: themeName }).catch(() => {});
        }
        if (themeIcon) {
            themeIcon.innerHTML = themeName === 'dark' ? sunIconPath : moonIconPath;
        }
    }

    setGlobalTheme(savedGlobalTheme);

    const KEY_THEME_CHOSEN = 'asb-theme-chosen';
    window.asbSiteTheme = {
        async push(themeName) {
            try {
                if (!window.asbSupabase) return;
                const { data: { session } } = await window.asbSupabase.auth.getSession();
                if (!session) return;
                await window.asbSupabase.from('user_settings').upsert({
                    user_id: session.user.id,
                    theme: themeName,
                    updated_at: new Date().toISOString()
                }, { onConflict: 'user_id' });
            } catch (e) {  }
        },
        async pull() {
            try {
                if (safeGetStorage(KEY_THEME_CHOSEN) || !window.asbSupabase) return;
                const { data: { session } } = await window.asbSupabase.auth.getSession();
                if (!session) return;
                const { data, error } = await window.asbSupabase
                    .from('user_settings')
                    .select('theme')
                    .eq('user_id', session.user.id)
                    .maybeSingle();
                if (error || !data) return;
                if ((data.theme === 'light' || data.theme === 'dark')
                    && data.theme !== htmlElement.getAttribute('data-theme')) {
                    setGlobalTheme(data.theme);
                }
            } catch (e) { }
        }
    };

    if (themeToggleBtn) {
        themeToggleBtn.addEventListener('click', () => {
            const currentTheme = htmlElement.getAttribute('data-theme');
            const next = currentTheme === 'light' ? 'dark' : 'light';
            setGlobalTheme(next);
            safeSetStorage(KEY_THEME_CHOSEN, '1');
            window.asbSiteTheme.push(next);
        });
    }

    const dropdownBtns = document.querySelectorAll('.nav-item > button.nav-link');
    dropdownBtns.forEach(btn => {
        btn.addEventListener('click', (e) => {
            const isExpanded = btn.getAttribute('aria-expanded') === 'true';
            dropdownBtns.forEach(b => { if (b !== btn) b.setAttribute('aria-expanded', 'false'); });
            btn.setAttribute('aria-expanded', !isExpanded);
        });
    });

    document.addEventListener('click', (e) => {
        if (!e.target.closest('.nav-item')) {
            dropdownBtns.forEach(b => b.setAttribute('aria-expanded', 'false'));
        }
    });

    const btnOpenCat = document.getElementById('btnOpenCategories');
    const catDrawer = document.getElementById('mobileCategoriesDrawer');
    const overlay = document.getElementById('drawerOverlay');

    function openDrawer() {
        if (catDrawer) catDrawer.classList.add('active');
        if (overlay) overlay.classList.add('active');

        if (catDrawer) {
            catDrawer.setAttribute('tabindex', '-1');
            catDrawer.focus();
        }
        document.body.classList.add('asb-modal-lock');
        document.body.classList.add('mobile-drawer-open');
    }

    function closeDrawer() {
        if (catDrawer) catDrawer.classList.remove('active');
        if (overlay) overlay.classList.remove('active');
        if (btnOpenCat) btnOpenCat.focus();
        document.body.classList.remove('asb-modal-lock');
        document.body.classList.remove('mobile-drawer-open');
    }

    if (btnOpenCat) btnOpenCat.addEventListener('click', (e) => { e.preventDefault(); openDrawer(); });
    if (overlay) overlay.addEventListener('click', closeDrawer);

    const accordions = document.querySelectorAll('.accordion-header');
    accordions.forEach(acc => {
        acc.addEventListener('click', () => {
            const item = acc.parentElement;
            const content = acc.nextElementSibling;
            const isExpanded = acc.getAttribute('aria-expanded') === 'true';

            if (!isExpanded) {
                accordions.forEach(otherAcc => {
                    if (otherAcc !== acc) {
                        const otherItem = otherAcc.parentElement;
                        const otherContent = otherAcc.nextElementSibling;
                        otherItem.classList.remove('active');
                        otherAcc.setAttribute('aria-expanded', 'false');
                        if (otherContent) otherContent.style.maxHeight = null;
                    }
                });
            }

            item.classList.toggle('active');
            acc.setAttribute('aria-expanded', !isExpanded);
            if (content.style.maxHeight) {
                content.style.maxHeight = null;
            } else {
                content.style.maxHeight = content.scrollHeight + "px";
            }
        });
    });

    const bottomNavBtns = document.querySelectorAll('.bottom-nav-btn:not(#btnOpenCategories)');

    bottomNavBtns.forEach(btn => {
        btn.addEventListener('click', (e) => {
            if (btn.getAttribute('href') === '#') {
                e.preventDefault();
            }

            if (btn.id === 'mobile-nav-search') return;

            document.querySelectorAll('.bottom-nav-btn').forEach(b => b.classList.remove('active'));
            btn.classList.add('active');

            closeMobileSearch();
        });
    });

const PHONE_OTP_LENGTH = 6;
const PHONE_PENDING_TTL_MS = 300 * 1000;
const PHONE_RESEND_COOLDOWN_MS = 120 * 1000;

const normalizeIranMobile = (raw) => {
    if (typeof raw !== 'string') return '';

    const digits = raw
        .replace(/[\u06F0-\u06F9]/g, (d) => String(d.charCodeAt(0) - 0x06F0))
        .replace(/[\u0660-\u0669]/g, (d) => String(d.charCodeAt(0) - 0x0660))
        .replace(/[\u200B-\u200F\u202A-\u202E\uFEFF]/g, '')
        .replace(/[\s\-().]/g, '');

    if (/^09\d{9}$/.test(digits)) return `+98${digits.slice(1)}`;
    if (/^9\d{9}$/.test(digits)) return `+98${digits}`;
    if (/^\+989\d{9}$/.test(digits)) return digits;
    if (/^00989\d{9}$/.test(digits)) return `+${digits.slice(2)}`;
    if (/^989\d{9}$/.test(digits)) return `+${digits}`;
    return '';
};

const toLocalIranMobile = (canonical) => (typeof canonical === 'string' && canonical.startsWith('+98')
    ? `0${canonical.slice(3)}`
    : '');

    const header = document.getElementById('mainHeader');
    const backToTopBtn = document.getElementById('back-to-top');
    let lastScrollY = window.scrollY;

    window.addEventListener('scroll', () => {
        if (backToTopBtn) {
            if (window.scrollY > 400) {
                backToTopBtn.classList.add('visible');
            } else {
                backToTopBtn.classList.remove('visible');
            }
        }
    }, { passive: true });

    const desktopHeader = window.matchMedia('(min-width: 900px)');
    const onHeaderScroll = () => {
        const currentScrollY = window.scrollY;
        if (currentScrollY > lastScrollY && currentScrollY > 120) {
            header.classList.add('header-hidden');
        } else {
            header.classList.remove('header-hidden');
        }
        lastScrollY = currentScrollY;
    };
    const syncHeaderListener = () => {
        if (!header) return;
        if (desktopHeader.matches) {
            lastScrollY = window.scrollY;
            window.addEventListener('scroll', onHeaderScroll, { passive: true });
        } else {
            window.removeEventListener('scroll', onHeaderScroll);

            header.classList.remove('header-hidden');
        }
    };
    if (header) {
        syncHeaderListener();
        if (desktopHeader.addEventListener) {
            desktopHeader.addEventListener('change', syncHeaderListener);
        }
    }

    if (backToTopBtn) {
        backToTopBtn.addEventListener('click', () => {
            window.scrollTo({ top: 0, behavior: 'smooth' });
            document.body.setAttribute('tabindex', '-1');
            document.body.focus({ preventScroll: true });
        });
    }

const searchInput = document.getElementById('inline-search-input');
const searchDropdown = document.getElementById('search-dropdown');
const searchResultsList = document.getElementById('search-results-list');
let searchIndex = null;

if (searchInput && searchResultsList) {
    searchInput.setAttribute('role', 'combobox');
    searchInput.setAttribute('aria-autocomplete', 'list');
    searchInput.setAttribute('aria-expanded', 'false');
    searchInput.setAttribute('aria-controls', 'search-results-list');
    searchResultsList.setAttribute('role', 'listbox');
    searchResultsList.setAttribute('aria-live', 'polite');
}

const loadSearchData = async () => {
    if (searchIndex !== null) return;
    try {
        const basePath = window.ASB_BASE_PATH || '/';
        const response = await fetch(`${basePath}search.json`);
        searchIndex = await response.json();
    } catch (error) {
        console.error("Error loading search index:", error);
        if (searchResultsList) {
            searchResultsList.innerHTML = '<li class="sr-empty" role="option">خطا در بارگذاری اطلاعات.</li>';
        }
    }
};

const normalizePersian = (text) => {
    if (!text) return '';
    return String(text)
        .replace(/ي/g, 'ی')
        .replace(/ك/g, 'ک')
        .replace(/[آأإ]/g, 'ا')
        .replace(/[\s\u200C\u200B\-_،,./\\]/g, '')
        .toLowerCase();
};

if (searchInput && searchDropdown) {
    searchInput.addEventListener('focus', () => {
        loadSearchData();
        if (searchInput.value.trim() !== '') {
            searchDropdown.classList.add('active');
            searchInput.setAttribute('aria-expanded', 'true');
        }
    });

    searchInput.addEventListener('input', (e) => {
        const rawQuery = e.target.value.trim();
        const query = normalizePersian(rawQuery);

        searchResultsList.innerHTML = '';

        if (rawQuery === '') {
            searchDropdown.classList.remove('active');
            searchInput.setAttribute('aria-expanded', 'false');
            return;
        }

        searchDropdown.classList.add('active');
        searchInput.setAttribute('aria-expanded', 'true');

        if (!searchIndex) {
            searchResultsList.innerHTML = '<li class="sr-empty" role="option" aria-busy="true">در حال جست‌وجو...</li>';
            return;
        }

        const results = searchIndex.filter(post => {
            const matchTitle = normalizePersian(post.title).includes(query);
            const matchAuthor = normalizePersian(post.author).includes(query);
            const matchCategory = normalizePersian(post.category).includes(query);
            const matchTags = Array.isArray(post.tags) ? post.tags.some(tag => normalizePersian(tag).includes(query)) : false;
            return matchTitle || matchAuthor || matchCategory || matchTags;
        });

        if (results.length > 0) {
            results.forEach((post) => {
                const li = document.createElement('li');
                li.setAttribute('role', 'option');

                const meta = [post.author, post.category]
                    .map(part => (part == null ? '' : String(part).trim()))
                    .filter(Boolean)
                    .map(escapeHTML)
                    .join(' &bull; ');

                li.innerHTML = `
                        <a href="${escapeHTML(post.url)}">
                            <span class="sr-title">${escapeHTML(post.title)}</span>
                            ${meta ? `<span class="sr-meta">${meta}</span>` : ''}
                        </a>
                    `;
                searchResultsList.appendChild(li);
            });
        } else {
            searchResultsList.innerHTML = '<li class="sr-empty" role="option">متأسفانه نتیجه‌ای یافت نشد.</li>';
        }
    });

    document.addEventListener('click', (e) => {
        if (!searchInput.contains(e.target) && !searchDropdown.contains(e.target)) {
            searchDropdown.classList.remove('active');
            searchInput.setAttribute('aria-expanded', 'false');
        }
    });

    searchInput.addEventListener('keydown', (e) => {
        if (e.key === 'Escape') {
            searchDropdown.classList.remove('active');
            searchInput.setAttribute('aria-expanded', 'false');
            searchInput.blur();
        }
    });
}

const mobileNavSearchBtn = document.getElementById('mobile-nav-search');
const searchContainerDiv = document.querySelector('.search-container');

const closeMobileSearch = () => {
    if (!searchContainerDiv || !searchContainerDiv.classList.contains('active-mobile-search')) return;

    searchContainerDiv.classList.remove('active-mobile-search');

    if (searchDropdown) {
        searchDropdown.classList.remove('active');
    }

    if (searchInput) {
        searchInput.setAttribute('aria-expanded', 'false');
        searchInput.blur();
    }

    if (mobileNavSearchBtn) {
        mobileNavSearchBtn.classList.remove('active');
    }
};
let mobileSearchOpenedAt = 0;
let mobileSearchLastY = window.scrollY;

if (mobileNavSearchBtn && searchContainerDiv && searchInput) {
    mobileNavSearchBtn.addEventListener('click', (e) => {
        e.preventDefault();

        const isCurrentlyActive = searchContainerDiv.classList.contains('active-mobile-search');

        if (isCurrentlyActive) {
            closeMobileSearch();
        } else {
            mobileNavSearchBtn.classList.add('is-activating');
            mobileNavSearchBtn.addEventListener('animationend', () => {
                mobileNavSearchBtn.classList.remove('is-activating');
            }, { once: true });

            if (header) header.classList.remove('header-hidden');
            searchContainerDiv.classList.add('active-mobile-search');
            mobileNavSearchBtn.classList.add('active');
            mobileSearchOpenedAt = Date.now();
            mobileSearchLastY = window.scrollY;

            setTimeout(() => {
                searchInput.focus();
            }, 300);
        }
    });
    window.addEventListener('scroll', () => {
        if (!searchContainerDiv.classList.contains('active-mobile-search')) return;

        const y = window.scrollY;
        const dy = y - mobileSearchLastY;
        mobileSearchLastY = y;
        if (dy > 2 && y > 50 && Date.now() - mobileSearchOpenedAt > 700) {
            closeMobileSearch();
        }
    }, { passive: true });
}

    const viewCountEl = document.getElementById('view-count');
    const likeCountEl = document.getElementById('like-count');
    const likeBtn = document.getElementById('like-btn');

    let currentPath = window.asbWorkKey || window.location.pathname
        .replace(/\/index\.html$/, '')
        .replace(/\.html$/, '')
        .replace(/\/$/, '');

    if (currentPath === '') currentPath = '/';

    if (viewCountEl && likeCountEl && likeBtn) {

        const workMeta = document.getElementById('work-meta');
        const metaOf = (key, selector) => {
            const fromData = workMeta ? (workMeta.dataset[key] || '').trim() : '';
            if (fromData) return fromData;
            const el = selector ? document.querySelector(selector) : null;
            return el ? (el.innerText || '').trim() : '';
        };

        const storyTitle = metaOf('title', 'h1') || "بدون عنوان";
        const storyAuthor = metaOf('author', '.byline-author');
        const storyDate = metaOf('date', '.meta-date time');
        const coverImg = document.querySelector('.content-cover img, .hero img, .story-cover');
        const storyCover = (workMeta && workMeta.dataset.cover) || (coverImg ? coverImg.src : "");

        const likeStorageKey = `liked_${currentPath}`;
        const viewStorageKey = `viewed_${currentPath}`;
        const visitorIdKey = 'asb_visitor_id';

        let visitorId = safeGetStorage(visitorIdKey);
        if (!visitorId) {
            visitorId = (crypto && crypto.randomUUID) ? crypto.randomUUID() : String(Math.random()).slice(2);
            safeSetStorage(visitorIdKey, visitorId);
        }

        let hasLiked = safeGetStorage(likeStorageKey) === 'true';
        let hasViewed = safeGetStorage(viewStorageKey) === 'true';

        if (hasLiked) {
            likeBtn.classList.add('liked');
            likeBtn.setAttribute('aria-label', 'لغو پسندیدن');
        }

        const registerView = async () => {
            const actionType = hasViewed ? 'get_stats' : 'add_view';
            try {
                const response = await fetch(`/api/view`, {
                    method: 'POST',
                    headers: { 'Content-Type': 'application/json' },
                    body: JSON.stringify({
                        url: currentPath, title: storyTitle, author: storyAuthor, cover: storyCover, date: storyDate,
                        action: actionType, visitorId
                    })
                });

                if (response.ok) {
                    const stats = await response.json();
                    let fetchedViews = parseInt(stats.views) || 0;
                    let fetchedLikes = parseInt(stats.likes) || 0;

                    if (hasLiked && fetchedLikes === 0) {
                        fetchedLikes = 1;
                    }

                    viewCountEl.innerText = toPersianDigits(fetchedViews);
                    likeCountEl.innerText = toPersianDigits(fetchedLikes);

                    if (actionType === 'add_view') {
                        safeSetStorage(viewStorageKey, 'true');
                    }
                }
            } catch (error) {
                console.error("Failed to register view/fetch stats:", error);
                viewCountEl.innerText = "-";
                likeCountEl.innerText = "-";
            }
        };

        registerView();

        let storyLikeTimeout;
        likeBtn.addEventListener('click', () => {
            const isCurrentlyLiked = likeBtn.classList.contains('liked');
            const action = isCurrentlyLiked ? 'unlike' : 'like';

            if (action === 'like') {
                safeSetStorage(likeStorageKey, 'true');
                hasLiked = true;
                likeBtn.classList.add('liked');
                likeBtn.setAttribute('aria-label', 'لغو پسندیدن');
            } else {
                safeRemoveStorage(likeStorageKey);
                hasLiked = false;
                likeBtn.classList.remove('liked');
                likeBtn.setAttribute('aria-label', 'پسندیدن این مطلب');
            }

            let currentLikesStr = likeCountEl.innerText;
            let currentLikesEng = currentLikesStr.replace(/[۰-۹]/g, d => '۰۱۲۳۴۵۶۷۸۹'.indexOf(d));
            let currentLikes = parseInt(currentLikesEng) || 0;

            let newLikes = action === 'like' ? currentLikes + 1 : Math.max(0, currentLikes - 1);
            likeCountEl.innerText = toPersianDigits(newLikes);

            clearTimeout(storyLikeTimeout);
            storyLikeTimeout = setTimeout(async () => {
                try {
                    const response = await fetch(`/api/like`, {
                        method: 'POST',
                        headers: { 'Content-Type': 'application/json' },
                        body: JSON.stringify({
                            url: currentPath, title: storyTitle, author: storyAuthor, cover: storyCover, date: storyDate,
                            action: action, visitorId
                        })
                    });

                    if (response.ok) {
                        const serverStats = await response.json();
                        const finalLikes = serverStats.likes > 0 ? serverStats.likes : newLikes;
                        likeCountEl.innerText = toPersianDigits(finalLikes);
                    }
                } catch (error) {
                    console.error("Failed to sync like with server:", error);
                }
            }, 500);
        });
    }

    const mostViewedContainer = document.getElementById('most-viewed-container');
    const mostLikedContainer = document.getElementById('most-liked-container');

    const rankSidebar = mostViewedContainer ? mostViewedContainer.closest('.editorial-sidebar') : null;
    if (rankSidebar && mostLikedContainer) {
        const rankBlocks = [mostViewedContainer, mostLikedContainer].map(c => c.closest('.side-block'));
        if (rankBlocks[0] && rankBlocks[1]) {
            const rankSwitch = document.createElement('div');
            rankSwitch.className = 'side-switch';
            const rankButtons = rankBlocks.map((block, i) => {
                block.classList.add('is-ranked');
                const heading = block.querySelector('.side-title');
                const btn = document.createElement('button');
                btn.type = 'button';
                btn.className = 'archive-sort-btn';
                btn.textContent = heading ? heading.textContent : '';
                btn.addEventListener('click', () => showRank(i));
                rankSwitch.appendChild(btn);
                return btn;
            });
            const showRank = (active) => {
                rankBlocks.forEach((block, i) => {
                    block.classList.toggle('is-off', i !== active);
                    rankButtons[i].classList.toggle('is-active', i === active);
                    rankButtons[i].setAttribute('aria-pressed', i === active ? 'true' : 'false');
                });
            };
            rankSidebar.insertBefore(rankSwitch, rankBlocks[0]);
            rankSidebar.classList.add('has-switch');
            showRank(0);
        }
    }

    const renderPostCard = (post, index) => {
        const safeTitle = escapeHTML(post.title);
        const safeAuthor = escapeHTML(post.author);
        const safeUrl = escapeHTML(post.url);
        const safeCover = escapeHTML(post.cover);
        const padded = String(index + 1).padStart(2, '0');
        const rank = typeof toPersianDigits === 'function' ? toPersianDigits(padded) : padded;
        const thumb = post.cover
            ? `<span class="rank-thumb"><img src="${safeCover}" alt="" loading="lazy" decoding="async" aria-hidden="true"></span>`
            : '';
        return `
            <a class="rank-item" href="${safeUrl}">
                <span class="rank-number">${rank}</span>
                ${thumb}
                <span class="rank-text">
                    <span class="rank-title">${safeTitle}</span>
                    <span class="rank-author">${safeAuthor}</span>
                </span>
            </a>
        `;
    };

    if (mostViewedContainer && mostLikedContainer) {
        const loadHomepageStats = async () => {
            mostViewedContainer.setAttribute('aria-busy', 'true');
            mostLikedContainer.setAttribute('aria-busy', 'true');
            try {
                const response = await fetch(`/api/top`);
                if (!response.ok) throw new Error("Failed to fetch top stats");

                const stats = await response.json();

                try {
                    const res = await fetch(`${window.ASB_BASE_PATH || '/'}data/books.json`);
                    const books = res.ok ? await res.json() : [];
                    const byKey = new Map();
                    (Array.isArray(books) ? books : []).forEach(b => {
                        if (b && b.key) byKey.set(b.key, b);
                        if (b && b.url) byKey.set(b.url, b);
                    });
                    const fill = (item) => {
                        const b = item && byKey.get(item.url);
                        if (!b) return item;
                        return Object.assign({}, item, {
                            title: b.title || item.title,
                            author: b.author || item.author,
                            cover: b.cover || item.cover,
                            url: b.url || item.url
                        });
                    };
                    stats.topViews = (stats.topViews || []).map(fill);
                    stats.topLikes = (stats.topLikes || []).map(fill);
                } catch (e) {  }

                if (stats.topViews && stats.topViews.length > 0) {
                    mostViewedContainer.innerHTML = stats.topViews.slice(0, 5).map(renderPostCard).join('');
                } else {
                    mostViewedContainer.innerHTML = '<div style="padding: 1rem; color: var(--text-muted-on-dark);">هنوز آماری ثبت نشده‌است.</div>';
                }

                if (stats.topLikes && stats.topLikes.length > 0) {
                    mostLikedContainer.innerHTML = stats.topLikes.slice(0, 5).map(renderPostCard).join('');
                } else {
                    mostLikedContainer.innerHTML = '<div style="padding: 1rem; color: var(--text-muted-on-dark);">هنوز محبوبیتی ثبت نشده‌است.</div>';
                }

            } catch (error) {
                console.error("Error loading homepage stats:", error);
                const errorHtml = '<div style="padding: 1rem; color: var(--text-muted-on-dark);">خطا در دریافت آمار.</div>';
                mostViewedContainer.innerHTML = errorHtml;
                mostLikedContainer.innerHTML = errorHtml;
            } finally {
                mostViewedContainer.setAttribute('aria-busy', 'false');
                mostLikedContainer.setAttribute('aria-busy', 'false');
            }
        };

        loadHomepageStats();
    }

const notifyReader = (msg) => {
    if (typeof window.asbToast === 'function') window.asbToast(msg);
    else alert(msg);
};

const commentForm = document.getElementById('comment-form');
const commentsList = document.getElementById('comments-list');
const commentStatusMsg = document.getElementById('comment-status');
let currentReplyParentId = null;

if (commentsList) {

    const getMyComments = () => {
        try { return JSON.parse(safeGetStorage('asb_comments')) || []; }
        catch (e) { return []; }
    };

    const COMMENTS_BATCH_SIZE = 5;

    const ROLE_META = {
        admin: { label: 'پاسخ نشر اسب', to: 'نشر اسب', cls: 'admin-reply' },
        author: { label: 'پاسخ نویسنده‌ی اثر', to: 'نویسنده‌ی اثر', cls: 'author-reply' },
        translator: { label: 'پاسخ مترجم اثر', to: 'مترجم اثر', cls: 'translator-reply' },
        editor: { label: 'پاسخ ویراستار اثر', to: 'ویراستار اثر', cls: 'editor-reply' }
    };
    const CHIP_ROLE_WORD = {
        translator: 'مترجم پاسخ داده',
        author: 'نویسنده پاسخ داده',
        editor: 'ویراستار پاسخ داده',
        admin: 'نشر اسب پاسخ داده'
    };

    const makeNode = (tag, className, text) => {
        const el = document.createElement(tag);
        if (className) el.className = className;
        if (text !== undefined) el.textContent = text;
        return el;
    };

    const svgIcon = (size, parts) => {
        const svg = document.createElementNS('http://www.w3.org/2000/svg', 'svg');
        svg.setAttribute('viewBox', '0 0 24 24');
        svg.setAttribute('width', size);
        svg.setAttribute('height', size);
        svg.setAttribute('fill', 'none');
        svg.setAttribute('stroke', 'currentColor');
        svg.setAttribute('stroke-width', '2');
        svg.setAttribute('stroke-linecap', 'round');
        svg.setAttribute('stroke-linejoin', 'round');
        svg.setAttribute('aria-hidden', 'true');
        parts.forEach(([tag, attrs]) => {
            const node = document.createElementNS('http://www.w3.org/2000/svg', tag);
            Object.entries(attrs).forEach(([k, v]) => node.setAttribute(k, v));
            svg.appendChild(node);
        });
        return svg;
    };

    const ICON_HEART = [['path', { d: 'M19 14c1.49-1.46 3-3.21 3-5.5A5.5 5.5 0 0 0 16.5 3c-1.76 0-3 .5-4.5 2-1.5-1.5-2.74-2-4.5-2A5.5 5.5 0 0 0 2 8.5c0 2.3 1.5 4.05 3 5.5l7 7Z' }]];
    const ICON_REPLY = [['polyline', { points: '9 10 4 15 9 20' }], ['path', { d: 'M20 4v7a4 4 0 0 1-4 4H4' }]];
    const ICON_TRASH = [['polyline', { points: '3 6 5 6 21 6' }], ['path', { d: 'M19 6v14a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2V6m3 0V4a2 2 0 0 1 2-2h4a2 2 0 0 1 2 2v2' }]];
    const ICON_CLOSE = [['line', { x1: '18', y1: '6', x2: '6', y2: '18' }], ['line', { x1: '6', y1: '6', x2: '18', y2: '18' }]];
    const ICON_SEND = [['line', { x1: '22', y1: '2', x2: '11', y2: '13' }], ['polygon', { points: '22 2 15 22 11 13 2 9 22 2' }]];
    const ICON_CHEVRON = [['polyline', { points: '6 9 12 15 18 9' }]];
    const ICON_PENCIL = [['path', { d: 'M12 20h9' }], ['path', { d: 'M16.5 3.5a2.1 2.1 0 0 1 3 3L7 19l-4 1 1-4Z' }]];

    let allComments = [];
    const byId = new Map();
    let roots = [];
    const descendants = new Map();
    const pendingComments = new Map();
    let batchExpanded = false;

    const rootIdOf = (id) => {
        let cursor = byId.get(id) || pendingComments.get(id);
        let guard = 0;
        while (cursor && cursor.parentId && guard < 100) {
            const parent = byId.get(cursor.parentId) || pendingComments.get(cursor.parentId);
            if (!parent) break;
            cursor = parent;
            guard++;
        }
        return cursor ? cursor.id : id;
    };

    const byTime = (a, b) => (a.timestamp || 0) - (b.timestamp || 0);

    const indexComments = () => {
        byId.clear();
        descendants.clear();
        allComments.forEach(c => byId.set(c.id, c));
        roots = allComments.filter(c => !c.parentId).sort(byTime);
        roots.forEach(r => descendants.set(r.id, []));
        allComments.forEach(c => {
            if (!c.parentId) return;
            const rootId = rootIdOf(c.id);
            if (!descendants.has(rootId)) descendants.set(rootId, []);
            descendants.get(rootId).push(c);
        });
        descendants.forEach(list => list.sort(byTime));
    };

    const conversationFor = (rootId) => {
        const root = byId.get(rootId) || pendingComments.get(rootId);
        const approved = descendants.get(rootId) || [];
        const pending = Array.from(pendingComments.values())
            .filter(c => c.parentId && rootIdOf(c.id) === rootId);
        const replies = approved.concat(pending).sort(byTime);
        return root ? [root].concat(replies) : replies;
    };

    const descendantIdsOf = (id) => {
        const out = [];
        const queue = [id];
        while (queue.length) {
            const current = queue.shift();
            allComments.forEach(c => {
                if (c.parentId === current) { out.push(c.id); queue.push(c.id); }
            });
            pendingComments.forEach(c => {
                if (c.parentId === current) { out.push(c.id); queue.push(c.id); }
            });
        }
        return out;
    };

    const buildLikeBtn = (comment) => {
        const btn = makeNode('button', 'comment-like-btn');
        btn.type = 'button';
        btn.dataset.id = comment.id;
        btn.setAttribute('aria-label', 'پسندیدن این دیدگاه');
        if (safeGetStorage(`liked_c_${comment.id}`) === 'true') btn.classList.add('liked');
        btn.appendChild(svgIcon(16, ICON_HEART));
        btn.appendChild(makeNode('span', 'c-like-count', toPersianDigits(comment.likes || 0)));
        return btn;
    };

    const buildDeleteBtn = (comment) => {
        const mine = getMyComments().find(c => c.id === comment.id);
        if (!mine) return null;
        const btn = makeNode('button', 'delete-own-comment-btn');
        btn.type = 'button';
        btn.dataset.id = comment.id;
        btn.dataset.token = mine.token;
        btn.setAttribute('aria-label', 'حذف دیدگاه من');
        btn.setAttribute('title', 'حذف این دیدگاه');
        btn.appendChild(svgIcon(16, ICON_TRASH));
        return btn;
    };

    const buildHead = (comment, inSheet) => {
        const role = comment.role && ROLE_META[comment.role];
        const head = makeNode('div', inSheet ? 'comment-header sheet-message-head' : 'comment-header');
        const meta = makeNode('div', 'comment-meta');
        const authorRow = makeNode('div', 'meta-author-row');
        if (role) authorRow.appendChild(makeNode('span', 'sheet-role-label', role.label));
        else authorRow.appendChild(makeNode('span', 'comment-author', comment.name || ''));
        const del = buildDeleteBtn(comment);
        if (del) authorRow.appendChild(del);
        meta.appendChild(authorRow);
        meta.appendChild(makeNode('span', 'comment-date', comment.date || ''));
        head.appendChild(meta);
        return head;
    };

    const nameOrRole = (comment) => {
        const role = comment.role && ROLE_META[comment.role];
        return role ? role.to : (comment.name || '');
    };

    const buildReplyBtn = (comment) => {
        const btn = makeNode('button', 'reply-btn sheet-reply-btn');
        btn.type = 'button';
        btn.dataset.id = comment.id;
        btn.setAttribute('aria-label', `پاسخ به ${nameOrRole(comment)}`);
        btn.appendChild(svgIcon(14, ICON_REPLY));
        btn.appendChild(document.createTextNode('پاسخ'));
        return btn;
    };

    const buildPreview = (root) => {
        const card = makeNode('article', 'comment-preview');
        card.id = `comment-${root.id}`;
        card.dataset.commentId = root.id;
        card.setAttribute('tabindex', '0');
        card.appendChild(buildHead(root, false));
        card.appendChild(makeNode('div', 'comment-body preview-clamp', root.text || ''));

        const foot = makeNode('div', 'comment-actions comment-preview-foot');
        foot.appendChild(buildLikeBtn(root));
        const replies = descendants.get(root.id) || [];
        if (replies.length > 0) {
            const official = replies.find(c => c.role && CHIP_ROLE_WORD[c.role]);
            const chipText = `${toPersianDigits(replies.length)} پاسخ${official ? ' · ' + CHIP_ROLE_WORD[official.role] : ''}`;
            foot.appendChild(makeNode('span', 'comment-replies-chip', chipText));
        } else {
            const replyBtn = makeNode('button', 'reply-btn');
            replyBtn.type = 'button';
            replyBtn.dataset.id = root.id;
            replyBtn.setAttribute('aria-label', `پاسخ به ${root.name || ''}`);
            replyBtn.appendChild(svgIcon(14, ICON_REPLY));
            replyBtn.appendChild(document.createTextNode('پاسخ'));
            foot.appendChild(replyBtn);
        }
        card.appendChild(foot);
        if (root.pending) card.appendChild(makeNode('div', 'comment-pending-note', 'دیدگاه شما در حال ثبت است…'));
        return card;
    };

    const quoteParentOf = (comment) => {
        if (!comment.parentId) return null;
        const parent = byId.get(comment.parentId) || pendingComments.get(comment.parentId);
        if (!parent || !parent.parentId) return null;
        return parent;
    };

    const buildMessage = (comment, isRoot) => {
        const role = comment.role && ROLE_META[comment.role];
        const cls = isRoot ? 'sheet-message sheet-root' : 'sheet-message sheet-reply';
        const msg = makeNode('div', cls + (role ? ` official-message ${role.cls}` : ''));
        msg.dataset.commentId = comment.id;
        if (!isRoot) {
            const parent = quoteParentOf(comment);
            if (parent) {
                const quote = makeNode('button', 'sheet-quote');
                quote.type = 'button';
                quote.dataset.id = parent.id;
                quote.appendChild(makeNode('b', 'sheet-quote-name', nameOrRole(parent)));
                quote.appendChild(makeNode('span', 'sheet-quote-text', parent.text || ''));
                msg.appendChild(quote);
            }
        }
        msg.appendChild(buildHead(comment, true));
        msg.appendChild(makeNode('div', 'comment-body', comment.text || ''));
        const actions = makeNode('div', 'comment-actions sheet-message-actions');
        actions.appendChild(buildLikeBtn(comment));
        if (!comment.pending) actions.appendChild(buildReplyBtn(comment));
        msg.appendChild(actions);
        if (comment.pending) msg.appendChild(makeNode('div', 'comment-pending-note', 'دیدگاه شما در حال ثبت است…'));
        return msg;
    };

    const updateCount = () => {
        const countEl = document.getElementById('comments-count');
        if (!countEl) return;
        countEl.textContent = `(${toPersianDigits(roots.length)})`;
        countEl.hidden = roots.length === 0;
    };

    const emptyState = (text) => makeNode('div', 'empty-state padded-empty-state', text);

    const allLabel = () => `همه‌ی ${toPersianDigits(roots.length)} دیدگاه`;

    const paintLoadMore = (btn) => {
        const label = btn.querySelector('.comments-load-more-text');
        if (label) label.textContent = batchExpanded ? 'نمایش کم‌تر' : allLabel();
        btn.setAttribute('aria-expanded', batchExpanded ? 'true' : 'false');
    };

    const foldBatch = () => {
        roots.slice(COMMENTS_BATCH_SIZE).forEach((r) => {
            const card = document.getElementById(`comment-${r.id}`);
            if (card) card.classList.add('is-batch-hidden');
        });
    };

    const appendLoadMore = () => {
        if (roots.length <= COMMENTS_BATCH_SIZE) return;
        const btn = makeNode('button', 'comments-load-more');
        btn.type = 'button';
        btn.setAttribute('aria-controls', 'comments-list');
        btn.appendChild(makeNode('span', 'comments-load-more-text', ''));
        btn.appendChild(svgIcon(14, ICON_CHEVRON));
        paintLoadMore(btn);
        btn.addEventListener('click', () => {
            batchExpanded = !batchExpanded;
            if (batchExpanded) {
                commentsList.querySelectorAll('.comment-preview.is-batch-hidden')
                    .forEach(c => c.classList.remove('is-batch-hidden'));
            } else {
                foldBatch();
            }
            paintLoadMore(btn);
            if (!batchExpanded && window.asbScrollBelowHeader) window.asbScrollBelowHeader(btn);
        });
        commentsList.appendChild(btn);
    };

    const reconcileLoadMore = () => {
        const btn = commentsList.querySelector('.comments-load-more');
        if (roots.length <= COMMENTS_BATCH_SIZE) {
            commentsList.querySelectorAll('.comment-preview.is-batch-hidden')
                .forEach(c => c.classList.remove('is-batch-hidden'));
            if (btn) btn.remove();
            return;
        }
        if (btn) paintLoadMore(btn);
        else appendLoadMore();
    };

    const renderList = () => {
        commentsList.replaceChildren();
        roots.forEach((root, i) => {
            const card = buildPreview(root);
            if (i >= COMMENTS_BATCH_SIZE && !batchExpanded) card.classList.add('is-batch-hidden');
            commentsList.appendChild(card);
        });
        pendingComments.forEach(c => {
            if (!c.parentId) commentsList.appendChild(buildPreview(c));
        });
        appendLoadMore();
    };

    const refreshPreviewCard = (rootId) => {
        const root = byId.get(rootId) || pendingComments.get(rootId);
        const old = document.getElementById(`comment-${rootId}`);
        if (!root || !old || !old.classList.contains('comment-preview') || !old.parentNode) return;
        const fresh = buildPreview(root);
        if (old.classList.contains('is-batch-hidden')) fresh.classList.add('is-batch-hidden');
        old.parentNode.insertBefore(fresh, old);
        old.remove();
    };

    const loadComments = async () => {
        commentsList.setAttribute('aria-busy', 'true');
        try {
            const response = await fetch(`/api/comments?url=${encodeURIComponent(currentPath)}`);
            if (!response.ok) throw new Error('Failed to load comments');
            allComments = await response.json();
            indexComments();
            if (roots.length > 0) renderList();
            else commentsList.replaceChildren(emptyState('هنوز دیدگاهی برای این مطلب ثبت نشده‌است. اولین نفر باشید!'));
            updateCount();
        } catch (error) {
            console.error('Error loading comments:', error);
            commentsList.replaceChildren(emptyState('خطا در دریافت دیدگاه‌ها.'));
        } finally {
            commentsList.setAttribute('aria-busy', 'false');
        }
    };

    let sheetOverlay = null;
    let sheetBox = null;
    let sheetMessages = null;
    let sheetInput = null;
    let sheetSend = null;
    let sheetStatus = null;
    let sheetTargetName = null;
    let sheetTargetExcerpt = null;
    let sheetTargetCancel = null;
    let sheetAsName = null;
    let sheetAsPencil = null;
    let sheetAsInput = null;
    let sheetAsRow = null;
    let sheetTargetId = null;
    let openRootId = null;
    let sheetIsOpen = false;
    let savedFocus = null;
    let savedTeaserOverflow = '';
    let savedRootPaddingRight = '';

    const renderSheetTarget = () => {
        if (!sheetTargetName || !openRootId) return;
        const root = byId.get(openRootId) || pendingComments.get(openRootId);
        const picked = sheetTargetId ? (byId.get(sheetTargetId) || pendingComments.get(sheetTargetId)) : null;
        const target = picked || root;
        if (!target) return;
        sheetTargetName.textContent = `به ${nameOrRole(target)}`;
        const isDefault = target.id === openRootId;
        sheetTargetExcerpt.textContent = isDefault ? '' : (target.text || '');
        sheetTargetExcerpt.hidden = isDefault;
        sheetTargetCancel.hidden = isDefault;
    };

    const selectSheetTarget = (id) => {
        sheetTargetId = id === openRootId ? null : id;
        renderSheetTarget();
        sheetInput.focus();
    };

    const cancelSheetTarget = () => {
        sheetTargetId = null;
        renderSheetTarget();
        sheetInput.focus();
    };

    const jumpToMessage = (id) => {
        const row = Array.from(sheetMessages.querySelectorAll('.sheet-message'))
            .find(m => m.dataset.commentId === id);
        if (!row) return;
        const reduced = window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches;
        row.scrollIntoView({ behavior: reduced ? 'auto' : 'smooth', block: 'center' });
        row.classList.remove('is-flash');
        void row.offsetWidth;
        row.classList.add('is-flash');
        setTimeout(() => row.classList.remove('is-flash'), 1200);
    };

    const renderSheetAs = () => {
        if (!sheetAsRow) return;
        sheetAsRow.hidden = !currentCommentSession;
        if (!currentCommentSession) return;
        const nameInput = document.getElementById('comment-name');
        sheetAsName.textContent = nameInput ? nameInput.value : '';
        if (!sheetAsInput.hidden && document.activeElement === sheetAsInput) return;
        sheetAsName.hidden = false;
        sheetAsPencil.hidden = false;
        sheetAsInput.hidden = true;
    };

    const startSheetNameEdit = () => {
        const nameInput = document.getElementById('comment-name');
        sheetAsInput.value = nameInput ? nameInput.value : '';
        sheetAsName.hidden = true;
        sheetAsPencil.hidden = true;
        sheetAsInput.hidden = false;
        sheetAsInput.focus();
    };

    const endSheetNameEdit = () => {
        sheetAsInput.hidden = true;
        sheetAsName.hidden = false;
        sheetAsPencil.hidden = false;
        renderSheetAs();
    };

    const renderSheetMessages = (rootId) => {
        sheetMessages.replaceChildren();
        const conversation = conversationFor(rootId);
        const isRoot = (c) => c.id === rootId;
        const root = conversation.find(isRoot);
        const replies = conversation.filter((c) => c !== root);
        if (root) sheetMessages.appendChild(buildMessage(root, true));
        if (replies.length) {
            const divider = makeNode('div', 'sheet-replies-label');
            divider.appendChild(svgIcon(13, ICON_REPLY));
            divider.appendChild(makeNode('span', 'sheet-replies-count',
                `پاسخ‌ها (${toPersianDigits(replies.length)})`));
            sheetMessages.appendChild(divider);
        }
        replies.forEach(c => sheetMessages.appendChild(buildMessage(c, false)));
    };

    const syncViewport = () => {
        if (!sheetIsOpen || !sheetOverlay) return;
        const vv = window.visualViewport;
        if (!vv) return;
        if (vv.height < window.innerHeight * 0.75) {
            sheetOverlay.style.height = Math.round(vv.height) + 'px';
            sheetOverlay.style.transform = `translateY(${Math.round(vv.offsetTop || 0)}px)`;
            sheetBox.style.height = Math.round(vv.height - 8) + 'px';
        } else {
            sheetOverlay.style.height = '';
            sheetOverlay.style.transform = '';
            sheetBox.style.height = '';
        }
    };

    const lockSheetBackground = () => {

        const rootEl = document.documentElement;
        const scrollbarWidth = window.innerWidth - rootEl.clientWidth;
        savedRootPaddingRight = rootEl.style.paddingRight || '';
        if (scrollbarWidth > 0) rootEl.style.paddingRight = scrollbarWidth + 'px';
        document.body.classList.add('asb-modal-lock');
        const teaser = document.getElementById('content-teaser');
        if (teaser) {
            savedTeaserOverflow = teaser.style.overflow || '';
            teaser.style.overflow = 'hidden';
        }
    };

    const unlockSheetBackground = () => {
        document.body.classList.remove('asb-modal-lock');
        document.documentElement.style.paddingRight = savedRootPaddingRight;
        savedRootPaddingRight = '';
        const teaser = document.getElementById('content-teaser');
        if (teaser) teaser.style.overflow = savedTeaserOverflow;
        savedTeaserOverflow = '';
    };

    const sheetLockObserver = new MutationObserver(() => {
        if (sheetIsOpen && !document.body.classList.contains('asb-modal-lock')) {
            document.body.classList.add('asb-modal-lock');
        }
    });
    sheetLockObserver.observe(document.body, { attributes: true, attributeFilter: ['class'] });

    const openSheet = (rootId, focusComposer) => {
        const root = byId.get(rootId) || pendingComments.get(rootId);
        if (!root) return;
        buildSheet();
        openRootId = rootId;
        sheetTargetId = null;
        savedFocus = document.activeElement;
        renderSheetMessages(rootId);
        renderSheetTarget();
        renderSheetAs();
        sheetInput.value = '';
        sheetStatus.textContent = '';
        sheetStatus.className = 'comments-sheet-status';
        sheetIsOpen = true;
        sheetOverlay.setAttribute('aria-hidden', 'false');
        sheetOverlay.style.display = 'flex';
        lockSheetBackground();
        requestAnimationFrame(() => {
            if (sheetIsOpen) sheetOverlay.classList.add('active');
        });
        syncViewport();
        sheetMessages.scrollTop = 0;
        if (focusComposer) sheetInput.focus();
        else sheetBox.focus();
    };

    const closeSheet = () => {
        if (!sheetIsOpen) return;
        sheetIsOpen = false;
        openRootId = null;
        sheetOverlay.classList.remove('active');
        sheetOverlay.setAttribute('aria-hidden', 'true');
        sheetOverlay.style.height = '';
        sheetOverlay.style.transform = '';
        sheetBox.style.height = '';
        sheetBox.style.transform = '';
        unlockSheetBackground();
        setTimeout(() => {
            if (!sheetIsOpen) sheetOverlay.style.display = 'none';
        }, 300);
        if (savedFocus && typeof savedFocus.focus === 'function') savedFocus.focus();
        savedFocus = null;
    };

    const submitSheetReply = () => {
        if (!openRootId) return;
        const text = sheetInput.value.trim();
        if (!text) { sheetInput.focus(); return; }
        const textInput = document.getElementById('comment-text');
        if (!textInput || !commentForm) return;
        textInput.value = text;
        currentReplyParentId = sheetTargetId || openRootId;
        commentForm.dispatchEvent(new Event('submit', { cancelable: true }));
    };

    const trapFocus = (e) => {
        if (e.key !== 'Tab') return;
        const items = Array.from(sheetBox.querySelectorAll('button, input')).filter(el => !el.disabled && !el.hidden);
        if (!items.length) return;
        const first = items[0];
        const last = items[items.length - 1];
        if (e.shiftKey && document.activeElement === first) { e.preventDefault(); last.focus(); }
        else if (!e.shiftKey && document.activeElement === last) { e.preventDefault(); first.focus(); }
    };

    const buildSheet = () => {
        if (sheetOverlay) return;
        sheetOverlay = makeNode('div', 'comments-sheet-overlay');
        sheetOverlay.id = 'comments-sheet-overlay';
        sheetOverlay.setAttribute('aria-hidden', 'true');
        sheetOverlay.style.display = 'none';

        sheetBox = makeNode('div', 'comments-sheet');
        sheetBox.setAttribute('role', 'dialog');
        sheetBox.setAttribute('aria-modal', 'true');
        sheetBox.setAttribute('aria-labelledby', 'comments-sheet-title');
        sheetBox.setAttribute('tabindex', '-1');

        const handle = makeNode('div', 'comments-sheet-handle');
        sheetBox.appendChild(handle);

        const head = makeNode('div', 'comments-sheet-head');
        const title = makeNode('h4', 'comments-sheet-title', 'گفت‌وگو');
        title.id = 'comments-sheet-title';
        head.appendChild(title);
        const closeBtn = makeNode('button', 'comments-sheet-close');
        closeBtn.type = 'button';
        closeBtn.setAttribute('aria-label', 'بستن');
        closeBtn.appendChild(svgIcon(18, ICON_CLOSE));
        head.appendChild(closeBtn);
        sheetBox.appendChild(head);

        sheetMessages = makeNode('div', 'comments-sheet-messages');
        sheetBox.appendChild(sheetMessages);

        sheetStatus = makeNode('p', 'comments-sheet-status');
        sheetStatus.setAttribute('aria-live', 'polite');
        sheetBox.appendChild(sheetStatus);

        const composer = makeNode('div', 'comments-sheet-composer');

        const targetRow = makeNode('div', 'comments-sheet-target');
        const targetQuote = makeNode('div', 'sheet-quote');
        sheetTargetName = makeNode('b', 'sheet-quote-name');
        sheetTargetExcerpt = makeNode('span', 'sheet-quote-text');
        sheetTargetExcerpt.hidden = true;
        targetQuote.appendChild(sheetTargetName);
        targetQuote.appendChild(sheetTargetExcerpt);
        targetRow.appendChild(targetQuote);
        sheetTargetCancel = makeNode('button', 'comments-sheet-target-cancel');
        sheetTargetCancel.type = 'button';
        sheetTargetCancel.setAttribute('aria-label', 'لغو پاسخ');
        sheetTargetCancel.appendChild(svgIcon(16, ICON_CLOSE));
        sheetTargetCancel.hidden = true;
        targetRow.appendChild(sheetTargetCancel);
        composer.appendChild(targetRow);

        const asRow = makeNode('div', 'comments-sheet-as');
        sheetAsRow = asRow;
        sheetAsName = makeNode('b', 'comments-sheet-as-name');
        sheetAsPencil = makeNode('button', 'comments-sheet-as-pencil');
        sheetAsPencil.type = 'button';
        sheetAsPencil.setAttribute('aria-label', 'تغییر نام');
        sheetAsPencil.appendChild(svgIcon(14, ICON_PENCIL));
        sheetAsInput = makeNode('input', 'comments-sheet-as-input');
        sheetAsInput.type = 'text';
        sheetAsInput.setAttribute('maxlength', '50');
        sheetAsInput.setAttribute('aria-label', 'نام شما');
        sheetAsInput.hidden = true;
        asRow.appendChild(sheetAsName);
        asRow.appendChild(sheetAsPencil);
        asRow.appendChild(sheetAsInput);
        composer.appendChild(asRow);

        const row = makeNode('div', 'comments-sheet-row');
        sheetInput = makeNode('input', 'comments-sheet-input');
        sheetInput.id = 'comments-sheet-input';
        sheetInput.type = 'text';
        sheetInput.setAttribute('maxlength', '3000');
        sheetInput.setAttribute('placeholder', 'پاسخ خود را بنویسید…');
        sheetInput.setAttribute('aria-label', 'پاسخ');
        row.appendChild(sheetInput);
        sheetSend = makeNode('button', 'comments-sheet-send');
        sheetSend.type = 'button';
        sheetSend.setAttribute('aria-label', 'پاسخ');
        sheetSend.appendChild(svgIcon(18, ICON_SEND));
        row.appendChild(sheetSend);
        composer.appendChild(row);
        sheetBox.appendChild(composer);

        sheetOverlay.appendChild(sheetBox);
        document.body.appendChild(sheetOverlay);

        closeBtn.addEventListener('click', closeSheet);
        sheetOverlay.addEventListener('click', (e) => {
            if (e.target === sheetOverlay) closeSheet();
        });
        sheetSend.addEventListener('click', submitSheetReply);
        sheetInput.addEventListener('keydown', (e) => {
            if (e.key === 'Enter') { e.preventDefault(); submitSheetReply(); }
        });
        sheetTargetCancel.addEventListener('click', cancelSheetTarget);
        sheetAsPencil.addEventListener('click', startSheetNameEdit);
        sheetAsInput.addEventListener('input', () => {
            const nameInput = document.getElementById('comment-name');
            if (nameInput) nameInput.value = sheetAsInput.value;
        });
        sheetAsInput.addEventListener('blur', endSheetNameEdit);
        sheetAsInput.addEventListener('keydown', (e) => {
            if (e.key === 'Enter') { e.preventDefault(); sheetAsInput.blur(); }
        });
        sheetBox.addEventListener('keydown', trapFocus);
        sheetMessages.addEventListener('click', onActionClick);

        let dragStartY = null;
        let dragDelta = 0;
        const onDragMove = (e) => {
            if (dragStartY === null) return;
            dragDelta = Math.max(0, e.clientY - dragStartY);
            sheetBox.style.transform = `translateY(${dragDelta}px)`;
        };
        const onDragEnd = () => {
            document.removeEventListener('pointermove', onDragMove);
            document.removeEventListener('pointerup', onDragEnd);
            sheetBox.style.transition = '';
            sheetBox.style.transform = '';
            if (dragDelta > 120) closeSheet();
            dragStartY = null;
        };
        const onDragStart = (e) => {
            if (e.target.closest && e.target.closest('button')) return;
            dragStartY = e.clientY;
            dragDelta = 0;
            sheetBox.style.transition = 'none';
            document.addEventListener('pointermove', onDragMove);
            document.addEventListener('pointerup', onDragEnd);
        };
        handle.addEventListener('pointerdown', onDragStart);
        head.addEventListener('pointerdown', onDragStart);

        if (window.visualViewport) window.visualViewport.addEventListener('resize', syncViewport);
    };

    document.addEventListener('keydown', (e) => {
        if (e.key !== 'Escape' || !sheetIsOpen) return;
        const auth = document.getElementById('auth-modal-overlay');
        if (auth && auth.classList.contains('active')) return;
        const confirmModal = document.getElementById('global-confirm-modal');
        if (confirmModal && confirmModal.style.display === 'flex') return;
        closeSheet();
    });

    const likeTimers = new Map();

    const toggleLike = (btn) => {
        const id = btn.dataset.id;
        const action = btn.classList.contains('liked') ? 'unlike' : 'like';
        const countSpan = btn.querySelector('.c-like-count');
        let currentLikes = parseInt(countSpan.innerText.replace(/[۰-۹]/g, d => '۰۱۲۳۴۵۶۷۸۹'.indexOf(d)), 10) || 0;
        currentLikes = action === 'like' ? currentLikes + 1 : Math.max(0, currentLikes - 1);

        if (action === 'like') safeSetStorage(`liked_c_${id}`, 'true');
        else safeRemoveStorage(`liked_c_${id}`);

        const comment = byId.get(id) || pendingComments.get(id);
        if (comment) comment.likes = currentLikes;

        document.querySelectorAll('.comment-like-btn').forEach(other => {
            if (other.dataset.id !== id) return;
            other.classList.toggle('liked', action === 'like');
            const span = other.querySelector('.c-like-count');
            if (span) span.innerText = toPersianDigits(currentLikes);
        });

        clearTimeout(likeTimers.get(id));
        likeTimers.set(id, setTimeout(async () => {
            try {
                const res = await fetch('/api/comment/like', {
                    method: 'POST',
                    headers: { 'Content-Type': 'application/json' },
                    body: JSON.stringify({ url: currentPath, id: id, action: action })
                });
                if (!res.ok) throw new Error('Server rejected the like');
            } catch (e) {
                console.error('Failed to sync comment like:', e);
            }
        }, 500));
    };

    const deleteMyComment = async (commentId, token, btnEl) => {
        const isConfirmed = await showConfirmModal('آیا از حذف دیدگاه خود مطمئن هستید؟');
        if (!isConfirmed) return;
        btnEl.disabled = true;
        try {
            const res = await fetch('/api/comment/delete', {
                method: 'POST',
                headers: { 'Content-Type': 'application/json' },
                body: JSON.stringify({ url: currentPath, id: commentId, token: token })
            });
            if (!res.ok) {
                notifyReader('خطا در حذف دیدگاه. ممکن است منقضی شده باشد.');
                btnEl.disabled = false;
                return;
            }

            const target = byId.get(commentId) || pendingComments.get(commentId);
            const wasRoot = !(target && target.parentId);
            const rootId = rootIdOf(commentId);
            const removed = new Set([commentId].concat(descendantIdsOf(commentId)));

            document.querySelectorAll('.comment-preview, .sheet-message').forEach(node => {
                if (!removed.has(node.dataset.commentId)) return;
                node.style.opacity = '0.3';
                setTimeout(() => node.remove(), 500);
            });

            allComments = allComments.filter(c => !removed.has(c.id));
            removed.forEach(id => pendingComments.delete(id));
            safeSetStorage('asb_comments', JSON.stringify(getMyComments().filter(c => !removed.has(c.id))));
            indexComments();
            updateCount();
            reconcileLoadMore();
            if (sheetIsOpen && sheetTargetId && removed.has(sheetTargetId)) {
                sheetTargetId = null;
                renderSheetTarget();
            }
            if (wasRoot && sheetIsOpen && openRootId === rootId) closeSheet();
            else if (!wasRoot) refreshPreviewCard(rootId);
        } catch (err) {
            notifyReader('ارتباط با سرور برقرار نشد.');
            btnEl.disabled = false;
        }
    };

    const onActionClick = (e) => {
        const likeBtn = e.target.closest('.comment-like-btn');
        if (likeBtn) { toggleLike(likeBtn); return; }
        const delBtn = e.target.closest('.delete-own-comment-btn');
        if (delBtn) { deleteMyComment(delBtn.dataset.id, delBtn.dataset.token, delBtn); return; }
        const quoteBtn = e.target.closest('.sheet-quote');
        if (quoteBtn && quoteBtn.tagName === 'BUTTON') { jumpToMessage(quoteBtn.dataset.id); return; }
        const sheetReplyBtn = e.target.closest('.sheet-reply-btn');
        if (sheetReplyBtn) { selectSheetTarget(sheetReplyBtn.dataset.id); return; }
        const replyBtn = e.target.closest('.reply-btn');
        if (replyBtn) { openSheet(replyBtn.dataset.id, true); return; }
        const card = e.target.closest('.comment-preview');
        if (card) openSheet(card.dataset.commentId, false);
    };

    commentsList.addEventListener('click', onActionClick);
    commentsList.addEventListener('keydown', (e) => {
        if ((e.key === 'Enter' || e.key === ' ') && e.target.classList && e.target.classList.contains('comment-preview')) {
            e.preventDefault();
            openSheet(e.target.dataset.commentId, false);
        }
    });

    let currentCommentSession = null;
    let pendingCommentDraft = null;

    const ensureFormPencil = (nameInput, nameGroup, signedIn) => {
        if (!nameGroup) return;
        let field = nameGroup.querySelector('.comment-name-field');
        if (!field) {
            field = makeNode('div', 'comment-name-field');
            nameGroup.appendChild(field);
            field.appendChild(nameInput);
        }
        let pencil = field.querySelector('.comment-name-pencil');
        if (!pencil) {
            pencil = makeNode('button', 'comment-name-pencil');
            pencil.type = 'button';
            pencil.setAttribute('aria-label', 'تغییر نام');
            pencil.appendChild(svgIcon(16, ICON_PENCIL));
            field.appendChild(pencil);
        }
        pencil.hidden = !signedIn;
        if (pencil.dataset.wired) return;
        pencil.dataset.wired = 'true';
        pencil.addEventListener('click', () => {
            nameInput.readOnly = false;
            nameGroup.classList.add('comment-name-editing');
            pencil.hidden = true;
            nameInput.focus();
        });
    };

    const applyCommentSession = () => {
        if (!commentForm) return;
        const nameInput = document.getElementById('comment-name');
        if (!nameInput) return;
        const nameGroup = nameInput.closest('.form-group');
        const signedIn = Boolean(currentCommentSession);
        if (nameGroup) {
            nameGroup.hidden = false;
            nameGroup.classList.toggle('comment-name-locked', signedIn);
            nameGroup.classList.remove('comment-name-editing');
        }
        nameInput.readOnly = signedIn;
        if (signedIn && !nameInput.value.trim()) {
            const meta = currentCommentSession.user && currentCommentSession.user.user_metadata
                ? currentCommentSession.user.user_metadata : {};
            nameInput.value = (String(meta.full_name || '').trim()) || 'خواننده‌ی نشر اسب';
        }
        ensureFormPencil(nameInput, nameGroup, signedIn);
        renderSheetAs();
    };

    const formNameInput = document.getElementById('comment-name');
    if (formNameInput) formNameInput.addEventListener('input', renderSheetAs);

    const waitForSupabase = (attempt) => {
        attempt = attempt || 0;
        if (window.asbSupabase) {
            try {
                window.asbSupabase.auth.getSession().then(({ data }) => {
                    currentCommentSession = data && data.session ? data.session : null;
                    applyCommentSession();
                }).catch(() => { });
                window.asbSupabase.auth.onAuthStateChange((event, session) => {
                    currentCommentSession = session || null;
                    applyCommentSession();

                    if (event === 'SIGNED_IN' && pendingCommentDraft && commentForm) {
                        const draft = pendingCommentDraft;
                        pendingCommentDraft = null;
                        const nameInput = document.getElementById('comment-name');
                        const textInput = document.getElementById('comment-text');
                        if (nameInput && !nameInput.value.trim() && session && session.user) {
                            const meta = session.user.user_metadata || {};
                            nameInput.value = (String(meta.full_name || '').trim()) || 'خواننده‌ی نشر اسب';
                        }
                        if (textInput && draft.text) textInput.value = draft.text;
                        if (draft.parentId) currentReplyParentId = draft.parentId;
                        commentForm.dispatchEvent(new Event('submit', { cancelable: true }));
                    }
                });
            } catch (e) { }
            return;
        }
        if (attempt < 60) setTimeout(() => waitForSupabase(attempt + 1), 100);
    };

    const writeBtn = document.getElementById('comments-write-btn');
    const formWrapper = document.getElementById('comment-form-wrapper');
    if (writeBtn && formWrapper) {
        writeBtn.addEventListener('click', () => {
            formWrapper.hidden = !formWrapper.hidden;
            if (!formWrapper.hidden) {
                const textInput = document.getElementById('comment-text');
                if (textInput) textInput.focus();
            }
        });
    }

    const setCommentStatus = (text, kind) => {
        if (commentStatusMsg) {
            commentStatusMsg.className = 'comment-status-msg' + (kind ? ` ${kind}` : '');
            commentStatusMsg.innerText = text;
        }
        if (sheetStatus) {
            sheetStatus.className = 'comments-sheet-status' + (kind ? ` ${kind}` : '');
            sheetStatus.textContent = text;
        }
    };

    if (commentForm) {
        commentForm.addEventListener('submit', async (e) => {
            e.preventDefault();

            const submitBtn = document.getElementById('comment-submit');
            const nameInput = document.getElementById('comment-name');
            const textInput = document.getElementById('comment-text');

            const nameVal = nameInput ? nameInput.value.trim() : '';
            const textVal = textInput.value.trim();

            if (!textVal) {
                setCommentStatus('لطفاً دیدگاه خود را بنویسید.', '');
                textInput.focus();
                return;
            }

            if (textVal.length > 3000) {
                setCommentStatus('متن دیدگاه شما طولانی‌تر از حد مجاز (۳۰۰۰ نویسه) است.', 'error');
                return;
            }

            let accessToken = null;
            if (window.asbSupabase) {
                try {
                    const { data } = await window.asbSupabase.auth.getSession();
                    if (data && data.session) accessToken = data.session.access_token;
                } catch (err) { }
            }
            if (!accessToken) {
                pendingCommentDraft = { text: textVal, parentId: currentReplyParentId };
                setCommentStatus('برای ثبت دیدگاه وارد شوید.', '');
                if (typeof window.asbOpenLoginModal === 'function') {
                    window.asbOpenLoginModal(
                        'دیدگاه شما',
                        'برای ثبت دیدگاه لطفاً وارد شوید یا ثبت‌نام کنید.'
                    );
                } else {
                    const overlay = document.getElementById('auth-modal-overlay');
                    if (overlay) overlay.classList.add('active');
                }
                return;
            }

            submitBtn.disabled = true;
            submitBtn.innerText = 'در حال ارسال...';
            submitBtn.style.opacity = '0.7';
            if (sheetSend) sheetSend.disabled = true;
            setCommentStatus('', '');

            try {
                const response = await fetch('/api/comment/add', {
                    method: 'POST',
                    headers: { 'Content-Type': 'application/json', 'Authorization': `Bearer ${accessToken}` },
                    body: JSON.stringify({
                        url: currentPath,
                        name: nameVal || undefined,
                        text: textVal,
                        parentId: currentReplyParentId
                    })
                });

                if (response.status === 401) {
                    currentCommentSession = null;
                    applyCommentSession();
                    throw new Error('Unauthorized');
                }
                if (!response.ok) throw new Error('Failed to send comment');
                const resData = await response.json();

                if (resData.success && resData.deleteToken && resData.id) {
                    const myComs = getMyComments();
                    myComs.push({ id: resData.id, token: resData.deleteToken });
                    safeSetStorage('asb_comments', JSON.stringify(myComs));
                }

                const sentParentId = currentReplyParentId;
                if (resData.id) {
                    const pending = {
                        id: resData.id,
                        name: nameVal || 'خواننده‌ی نشر اسب',
                        text: textVal,
                        date: 'همین حالا',
                        timestamp: Date.now(),
                        parentId: sentParentId,
                        likes: 0,
                        role: null,
                        pending: true
                    };
                    pendingComments.set(resData.id, pending);
                    const empty = commentsList.querySelector('.empty-state');
                    if (empty) empty.remove();
                    if (sentParentId) {
                        const rootId = rootIdOf(sentParentId);
                        if (sheetIsOpen && openRootId === rootId) {
                            renderSheetMessages(rootId);
                            sheetMessages.scrollTop = sheetMessages.scrollHeight;
                        } else {
                            refreshPreviewCard(rootId);
                        }
                    } else {
                        const card = buildPreview(pending);
                        const more = commentsList.querySelector('.comments-load-more');
                        if (more) commentsList.insertBefore(card, more);
                        else commentsList.appendChild(card);
                    }
                }

                setCommentStatus('دیدگاه شما با موفقیت ارسال شد و در صف ثبت قرار گرفت.', 'success');
                commentForm.reset();

                if (nameInput) nameInput.value = nameVal;
                applyCommentSession();
                if (sheetInput) sheetInput.value = '';
                sheetTargetId = null;
                renderSheetTarget();
                currentReplyParentId = null;

            } catch (error) {
                console.error('Error sending comment:', error);
                setCommentStatus('خطا در ارسال دیدگاه. لطفاً اتصال اینترنت را بررسی کنید و مطمئن شوید وارد حساب شده‌اید.', 'error');
            } finally {
                submitBtn.disabled = false;
                submitBtn.innerText = 'ثبت دیدگاه';
                submitBtn.style.opacity = '1';
                if (sheetSend) sheetSend.disabled = false;

                setTimeout(() => {
                    setCommentStatus('', '');
                }, 6000);
            }
        });
    }

    loadComments();
    if (commentForm) waitForSupabase();
}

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

                if (trigger._lbDownX !== undefined) {
                    const dx = e.clientX - trigger._lbDownX;
                    const dy = e.clientY - trigger._lbDownY;
                    if ((dx * dx) + (dy * dy) > 25) return;
                }

                const sel = window.getSelection && window.getSelection();
                if (sel && !sel.isCollapsed && sel.rangeCount > 0) return;

                img.src = trigger.src;
                img.alt = trigger.alt
                overlay.classList.add('active');
                document.body.classList.add('asb-modal-lock');
                lastTrigger = trigger;
                overlay.focus();
            });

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

        overlay.addEventListener('transitionend', (e) => {
            if (e.propertyName !== 'visibility' || overlay.classList.contains('active')) return;
            img.src = '';
        });
    }

    (() => {
        const card = document.getElementById('fn-card');
        if (!card) return;
        const caret = card.querySelector('.fn-card-caret');
        const titleEl = document.getElementById('fn-card-title');
        const bodyEl = document.getElementById('fn-card-body');
        const closeBtn = document.getElementById('fn-card-close');
        const indexBtn = document.getElementById('fn-card-index');
        const footEl = card.querySelector('.fn-card-foot');

        const EDGE = 8;
        const GAP = 12;

        let anchor = null;

        const noteItems = () =>
            Array.from(document.querySelectorAll('.story-body .footnote li[id^="fn-"]'));

        const close = () => {
            card.classList.remove('active');
            card.setAttribute('aria-hidden', 'true');
            anchor = null;
        };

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

            const fallback = li ? '' : (link.getAttribute('data-tooltip') || '').trim();
            if (!li && !fallback) return false;

            if (anchor === link && card.classList.contains('active')) {
                close();
                return true;
            }

            if (!li) {
                titleEl.textContent = 'پانویس';
                footEl.hidden = true;
                bodyEl.textContent = '';
                const p = document.createElement('p');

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

            const numbered = items.filter(i => !i.classList.contains('title-note'));
            const at = numbered.indexOf(li);

            const single = items.length < 2;
            titleEl.textContent = single || at < 0 || numbered.length < 2
                ? 'پانویس'
                : `پانویس ${toPersianDigits(at + 1)} از ${toPersianDigits(numbered.length)}`;
            footEl.hidden = single;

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

const shareSection = document.getElementById('share-modal-overlay')
    || document.querySelector('.story-share-section');
if (shareSection) {
    const currentUrl = encodeURIComponent(window.location.href);
    const shareMeta = document.getElementById('work-meta');
    const titleFromMeta = shareMeta ? (shareMeta.dataset.title || '').trim() : '';
    const titleElForShare = document.querySelector('h1');
    const storyTitleText = titleFromMeta
        || (titleElForShare ? titleElForShare.innerText.trim() : "نشر اسب");
    const shareText = encodeURIComponent(storyTitleText);

    const tgBtn = document.getElementById('share-tg');
    if (tgBtn) tgBtn.href = `https://t.me/share/url?url=${currentUrl}&text=${shareText}`;

    const xBtn = document.getElementById('share-x');
    if (xBtn) xBtn.href = `https://twitter.com/intent/tweet?url=${currentUrl}&text=${shareText}`;

    const inBtn = document.getElementById('share-in');
    if (inBtn) inBtn.href = `https://www.linkedin.com/sharing/share-offsite/?url=${currentUrl}`;

    const igCopyBtn = document.getElementById('share-ig-copy');
    if (igCopyBtn) {

        const igOriginalHTML = igCopyBtn.innerHTML;
        let igBusy = false;
        igCopyBtn.addEventListener('click', async () => {
            if (igBusy) return;
            igBusy = true;
            try {
                await navigator.clipboard.writeText(window.location.href);
                igCopyBtn.innerHTML = `<svg viewBox="0 0 24 24" fill="none" stroke="#2E7D32" stroke-width="2"><polyline points="20 6 9 17 4 12"></polyline></svg>`;
                igCopyBtn.style.background = 'rgba(46, 125, 50, 0.1)';
            } catch (err) {
                if (typeof window.asbToast === 'function') window.asbToast(navigator.userAgent.indexOf(' AsbApp/') !== -1
                    ? 'پیوند کپی نشد؛ لطفاً دوباره تلاش کنید.'
                    : 'پیوند کپی نشد؛ می‌توانید آن را از نوار نشانی مرورگر کپی کنید.');
            }
            setTimeout(() => {
                igCopyBtn.innerHTML = igOriginalHTML;
                igCopyBtn.style.background = '';
                igBusy = false;
            }, 2000);
        });
    }
}

const donateForm = document.getElementById('story-donate-form');
const donateInput = document.getElementById('donate-amount-input');
const quickAmountBtns = document.querySelectorAll('.quick-amount-btn');

const toEnDigits = (s) => String(s)
    .replace(/[۰-۹]/g, d => '۰۱۲۳۴۵۶۷۸۹'.indexOf(d))
    .replace(/[^\d]/g, '');
const faNumber = (n) => Number(n).toLocaleString('fa-IR');

const faAmount = (n) => (n % 1000 === 0)
    ? `${faNumber(n / 1000)} هزار تومان`
    : `${faNumber(n)} تومان`;

if (donateForm && donateInput) {
    donateForm.noValidate = true;
    donateInput.type = 'text';
    donateInput.setAttribute('inputmode', 'numeric');

    donateInput.addEventListener('input', () => {
        const digits = toEnDigits(donateInput.value);
        donateInput.value = digits ? faNumber(digits) : '';
    });

    const MIN_AMOUNT = 20000;
    const MAX_AMOUNT = 50000000;

    const workTitle = (donateForm.getAttribute('data-title') || '').trim();
    const creator = (donateForm.getAttribute('data-creator') || '').trim();
    const slug = window.location.pathname.replace(/^\/|\/$/g, '').split('/').pop().replace('.html', '');

    const T = {
        title: 'حمایت از پدیدآورنده',
        name: 'نام و نام خانوادگی شما (اختیاری)',
        note: 'پیام شما برای پدیدآورنده',
        notePh: 'می‌توانید نظرتان را درباره‌ی این اثر بنویسید…',
        pay: 'پرداخت حمایتی',
        reach: (who) => `پیام و بخشی از مبلغ حمایتی شما مستقیم به دست «${who}» می‌رسد. با تشکر از همراهی‌تان.`,
        failed: 'پرداخت حمایتی انجام نشد. لطفاً دوباره تلاش کنید.',
        login: 'برای حمایت از آثار رایگان ما، لطفاً وارد حسابتان شوید یا ثبت‌نام کنید.',
        tooSmall: `حداقل مبلغ برای حمایت ${faNumber(MIN_AMOUNT)} تومان است.`
    };
    const esc = (s) => String(s).replace(/[&<>"']/g, (c) => ({
        '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;'
    }[c]));
    const say = (msg) => { if (typeof window.asbToast === 'function') window.asbToast(msg); };

    let overlay = null;
    let returnFocus = null;
    let amount = 0;
    let busy = false;

    const build = () => {
        overlay = document.createElement('div');
        overlay.className = 'lib-sheet-overlay tip-sheet';
        overlay.id = 'tip-sheet-overlay';
        overlay.setAttribute('aria-hidden', 'true');
        const subtitle = [creator, workTitle ? `«${workTitle}»` : ''].filter(Boolean).join(' · ');
        overlay.innerHTML = `
            <div class="lib-sheet" role="dialog" aria-modal="true" aria-labelledby="tip-sheet-title">
                <span class="lib-sheet-grip" aria-hidden="true"></span>
                <header class="lib-sheet-head">
                    <div class="tip-sheet-heading">
                        <h3 class="lib-sheet-title" id="tip-sheet-title">${T.title}</h3>
                        ${subtitle ? `<p class="tip-sheet-sub">${esc(subtitle)}</p>` : ''}
                    </div>
                    <button type="button" class="lib-sheet-close" data-tip-close aria-label="بستن">
                        <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"
                            stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">
                            <polyline points="6 9 12 15 18 9"></polyline>
                        </svg>
                    </button>
                </header>
                <form class="tip-sheet-form" novalidate>
                    <p class="tip-amount-line">مبلغ: <b id="tip-amount"></b></p>
                    <label class="tip-label" for="tip-name">${T.name}</label>
                    <input type="text" class="lib-sheet-input" id="tip-name" maxlength="60" autocomplete="name">
                    <label class="tip-label" for="tip-note">${T.note}</label>
                    <textarea class="lib-sheet-input tip-note" id="tip-note" maxlength="500" rows="3"
                        placeholder="${T.notePh}"></textarea>
                    <button type="submit" class="lib-sheet-cta" id="tip-pay">${T.pay}</button>
                    ${creator ? `<p class="tip-reach">${esc(T.reach(creator))}</p>` : ''}
                </form>
            </div>`;
        document.body.appendChild(overlay);

        overlay.addEventListener('click', (e) => {
            if (e.target === overlay || e.target.closest('[data-tip-close]')) close();
        });
        overlay.querySelector('form').addEventListener('submit', (e) => {
            e.preventDefault();
            pay();
        });
        document.addEventListener('keydown', (e) => {
            if (e.key === 'Escape' && overlay.classList.contains('is-open')) close();
        });
    };

    const setAmount = (n) => {
        amount = n;
        overlay.querySelector('#tip-amount').textContent = faAmount(n);
    };

    const open = (n, trigger) => {
        if (!overlay) build();
        setAmount(n);
        returnFocus = trigger && trigger.focus ? trigger : null;
        overlay.classList.add('is-open');
        overlay.setAttribute('aria-hidden', 'false');
        document.body.classList.add('asb-modal-lock');
    };

    const close = () => {
        if (!overlay || !overlay.classList.contains('is-open')) return;
        overlay.classList.remove('is-open');
        overlay.setAttribute('aria-hidden', 'true');
        document.body.classList.remove('asb-modal-lock');
        if (returnFocus) returnFocus.focus();
        returnFocus = null;
    };

    const token = async () => {
        try {
            if (!window.asbSupabase) return '';
            const { data } = await window.asbSupabase.auth.getSession();
            return (data && data.session && data.session.access_token) || '';
        } catch (e) { return ''; }
    };

    const toDaramet = (n) => {
        const message = encodeURIComponent(workTitle ? `حمایت از «${workTitle}»💛` : 'حمایت از نشر اسب💛');
        window.location.href = `https://daramet.com/asbpub?webintent&donate=${n}&message=${message}`;
    };

    const pay = async () => {
        if (busy) return;
        if (!(amount >= MIN_AMOUNT)) { close(); say(T.tooSmall); return; }
        const n = Math.min(amount, MAX_AMOUNT);
        const auth = await token();
        if (!auth) { close(); askLogin(); return; }

        busy = true;
        const btn = overlay.querySelector('#tip-pay');
        btn.disabled = true;
        let res = null;
        let data = {};
        try {
            res = await fetch('/api/tip/init', {
                method: 'POST',
                headers: { 'Content-Type': 'application/json', 'Authorization': `Bearer ${auth}` },
                body: JSON.stringify({
                    slug,
                    amount: n,
                    name: overlay.querySelector('#tip-name').value.trim(),
                    note: overlay.querySelector('#tip-note').value.trim(),
                    returnTo: window.location.pathname
                })
            });
            data = await res.json().catch(() => ({}));
        } catch (e) { res = null; }

        if (res && res.ok && data && typeof data.url === 'string' && data.url) {
            window.location.assign(data.url);
            return;
        }
        busy = false;
        btn.disabled = false;
        if (!res || res.status === 404 || (data && data.fallback === 'off')) { toDaramet(n); return; }
        if (res.status === 401) { close(); askLogin(); return; }
        say(T.failed);
    };

    const askLogin = () => {
        if (typeof window.asbOpenLoginModal === 'function') window.asbOpenLoginModal(null, T.login);
        else say(T.login);
    };

    const start = async (n, trigger) => {
        if (!(await token())) { askLogin(); return; }
        open(n, trigger);
    };

    quickAmountBtns.forEach(btn => {
        btn.addEventListener('click', () => {
            const n = Number(toEnDigits(btn.getAttribute('data-val')));
            if (!n) return;
            quickAmountBtns.forEach(b => b.classList.remove('active'));
            btn.classList.add('active');
            start(n, btn);
        });
    });

    donateForm.addEventListener('submit', (e) => {
        e.preventDefault();
        const n = Number(toEnDigits(donateInput.value));
        if (!n || n < MIN_AMOUNT) {
            say(T.tooSmall);
            donateInput.focus();
            return;
        }
        start(n, donateForm.querySelector('button[type="submit"]'));
    });

    const wrapper = donateInput.closest('.support-input-wrapper');
    const settle = () => { if (wrapper) wrapper.classList.add('is-settled'); };
    donateInput.addEventListener('focus', settle);
    donateInput.addEventListener('input', settle);
}

(() => {
    let params;
    try { params = new URLSearchParams(window.location.search); } catch (e) { return; }
    if (params.get('tip') !== 'thanks') return;
    params.delete('tip');
    const rest = params.toString();
    try {
        history.replaceState(history.state, '', window.location.pathname + (rest ? `?${rest}` : '') + window.location.hash);
    } catch (e) {  }

    const calm = window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches;
    const HEART = '<svg viewBox="0 0 24 24" aria-hidden="true"><path fill="currentColor" d="M12 21s-7.5-4.6-9.6-9.3C.9 8.3 3 4.5 6.7 4.5c2.1 0 3.6 1.2 5.3 3.1 1.7-1.9 3.2-3.1 5.3-3.1 3.7 0 5.8 3.8 4.3 7.2C19.5 16.4 12 21 12 21z"/></svg>';

    const play = () => {
        const layer = document.createElement('div');
        layer.className = 'tip-thanks' + (calm ? ' is-calm' : '');
        layer.setAttribute('role', 'status');
        layer.innerHTML = `<p class="tip-thanks-word"><span class="tip-thanks-heart">${HEART}</span><span>سپاسگزاریم</span></p>`;
        document.body.appendChild(layer);
        setTimeout(() => layer.classList.add('is-on'), 30);

        let gone = false;
        const end = () => {
            if (gone) return;
            gone = true;
            layer.classList.remove('is-on');
            layer.classList.add('is-leaving');
            setTimeout(() => layer.remove(), 700);
        };
        layer.addEventListener('click', end);
        setTimeout(end, 4200);
    };

    const whenSeen = () => {
        if (!document.hidden) { play(); return; }
        const onShow = () => {
            if (document.hidden) return;
            document.removeEventListener('visibilitychange', onShow);
            play();
        };
        document.addEventListener('visibilitychange', onShow);
    };
    if (document.readyState === 'complete') whenSeen();
    else window.addEventListener('load', whenSeen, { once: true });
})();

(() => {
    'use strict';

    const ID_PREFIX = 'asb_progress:';
    const TIME_PREFIX = 'asb_progress_time:';
    const CACHE_PREFIX = 'asb_progress_cache:';

    const LEGACY = /^(asb_progress_time_|asb_progress_|asb_last_pos_)[^:]+$/;

    const storage = () => {
        try { return window.localStorage || null; } catch (e) { return null; }
    };
    const read = (key) => {
        try { return storage().getItem(key); } catch (e) { return null; }
    };
    const writeRaw = (key, value) => {
        try { storage().setItem(key, String(value)); return true; } catch (e) { return false; }
    };
    const removeRaw = (key) => {
        try { storage().removeItem(key); return true; } catch (e) { return false; }
    };

    const userId = () => {
        try {
            const session = typeof window.asbCachedSession === 'function'
                ? window.asbCachedSession() : null;
            return session && session.user && session.user.id ? String(session.user.id) : null;
        } catch (e) { return null; }
    };

    const keys = (slug) => {
        const uid = userId();
        if (!uid || !slug) return null;
        return {
            id: ID_PREFIX + uid + ':' + slug,
            time: TIME_PREFIX + uid + ':' + slug
        };
    };

    const cacheKey = (uid) => (uid ? CACHE_PREFIX + uid : null);

    const legacyKeys = (slug) => [
        'asb_progress_' + slug,
        'asb_progress_time_' + slug,
        'asb_last_pos_' + slug
    ];

    const readPosition = (slug) => {
        const k = keys(slug);
        return k ? read(k.id) : null;
    };
    const readTime = (slug) => {
        const k = keys(slug);
        return k ? (parseInt(read(k.time), 10) || 0) : 0;
    };
    const write = (slug, paragraphId, at) => {
        const k = keys(slug);
        if (!k || !paragraphId) return false;
        const when = at === undefined || at === null ? Date.now() : Number(at);
        const stamp = Number.isFinite(when) ? when : 0;
        return writeRaw(k.id, paragraphId) && writeRaw(k.time, stamp);
    };
    const remove = (slug) => {
        const k = keys(slug);
        if (!k) return false;
        return removeRaw(k.id) && removeRaw(k.time);
    };

    const localTimeRows = (uid) => {
        if (!uid) return [];
        const rows = [];
        const prefix = TIME_PREFIX + uid + ':';
        try {
            const store = storage();
            for (let i = 0; i < store.length; i += 1) {
                const key = store.key(i);
                if (!key || key.indexOf(prefix) !== 0) continue;
                const slug = key.slice(prefix.length);
                const at = Number(store.getItem(key)) || 0;
                if (slug && at) rows.push({ slug, at });
            }
        } catch (e) { }
        return rows;
    };

    const cloudRow = (row) => {
        if (!row || row.local_only || !row.content_slug || !row.updated_at) return null;
        return {
            content_slug: String(row.content_slug),
            chunk_key: row.chunk_key || 'full',
            paragraph_id: row.paragraph_id || '',
            percentage: Number(row.percentage) || 0,
            is_completed: !!row.is_completed,
            updated_at: String(row.updated_at)
        };
    };

    const readCache = (uid) => {
        const key = cacheKey(uid);
        if (!key) return null;
        try {
            const parsed = JSON.parse(read(key) || 'null');
            if (!parsed || parsed.v !== 1 || !parsed.rows || typeof parsed.rows !== 'object') return null;
            return parsed;
        } catch (e) { return null; }
    };
    const writeCache = (uid, rows) => {
        const key = cacheKey(uid);
        if (!key) return false;
        return writeRaw(key, JSON.stringify({ v: 1, savedAt: Date.now(), rows }));
    };

    const cache = {
        get(uid, slug) {
            const parsed = readCache(uid);
            if (!parsed || !slug) return null;
            return parsed.rows[slug] || null;
        },
        put(uid, row) {
            const clean = cloudRow(row);
            if (!uid || !clean) return false;
            const parsed = readCache(uid) || { v: 1, rows: {} };
            parsed.rows[clean.content_slug] = clean;
            return writeCache(uid, parsed.rows);
        },
        delete(uid, slug) {
            const parsed = readCache(uid);
            if (!parsed || !slug || !parsed.rows[slug]) return false;
            delete parsed.rows[slug];
            return writeCache(uid, parsed.rows);
        },
        replace(uid, rows) {
            if (!uid || !Array.isArray(rows)) return false;
            const kept = {};
            rows.forEach((row) => {
                const clean = cloudRow(row);
                if (clean) kept[clean.content_slug] = clean;
            });
            return writeCache(uid, kept);
        }
    };

    const planRestore = (input = {}) => {
        const localId = input.localId || null;
        const localTime = Number(input.localTime) || 0;
        const row = input.cloudRow || input.cacheRow || null;
        const source = input.cloudRow ? 'cloud' : (input.cacheRow ? 'cache' : 'none');
        const when = row ? (Date.parse(row.updated_at || '') || 0) : 0;

        if (!row || !row.paragraph_id) {
            return localId
                ? { targetId: localId, source: 'local', writeLocalAt: null, showModal: false, cloudRow: null }
                : { targetId: null, source: 'none', writeLocalAt: null, showModal: false, cloudRow: null };
        }
        if (!localId) {
            return { targetId: row.paragraph_id, source, writeLocalAt: when, showModal: false, cloudRow: row };
        }
        if (row.paragraph_id !== localId && when > localTime + 120000) {
            return { targetId: null, source, writeLocalAt: null, showModal: true, cloudRow: row };
        }
        return { targetId: localId, source: 'local', writeLocalAt: null, showModal: false, cloudRow: row };
    };

    const cleanupLegacy = () => {
        try {
            const store = storage();
            if (!store) return;
            const doomed = [];
            for (let i = 0; i < store.length; i += 1) {
                const key = store.key(i);
                if (key && LEGACY.test(key)) doomed.push(key);
            }
            doomed.forEach((key) => removeRaw(key));
        } catch (e) { }
    };

    let blocked = false;
    window.asbProgressStore = {
        userId,
        keys,
        cacheKey,
        legacyKeys,
        readPosition,
        readTime,
        write,
        remove,
        localTimeRows,
        cache,
        planRestore,
        cleanupLegacy,
        blockRecordUntilScroll() { blocked = true; },
        noteScroll() { blocked = false; },
        isRecordBlocked() { return blocked; }
    };

    cleanupLegacy();
})();

const readingModeBtns = document.querySelectorAll('.enter-reading-mode-btn');
const exitReadingBtn = document.getElementById('exit-reading-mode');
const storyBody = document.querySelector('.story-body');
const themeBtns = document.querySelectorAll('.theme-btn');
const fontIncBtn = document.getElementById('font-increase');
const fontDecBtn = document.getElementById('font-decrease');

const gearBtn = document.getElementById('ereader-gear-btn');
const settingsMenu = document.getElementById('ereader-settings-dropdown');
const tooltip = document.getElementById('text-selection-tooltip');
const tooltipColorDots = document.querySelectorAll('.tooltip-color-dot');
const tooltipNoteBtn = document.getElementById('tooltip-note-btn');
const tooltipShareBtn = document.getElementById('tooltip-share-btn');
const tooltipBookmarkBtn = document.getElementById('tooltip-bookmark-btn');
const scrollContainer = document.querySelector('.content-teaser-scrollable');
const landingView = document.getElementById('story-landing-view');

const orientBtns = document.querySelectorAll('.orient-btn');

const shareCardModal = document.getElementById('text-share-card-modal');
const shareTargetText = document.getElementById('share-card-selected-text-target');
const closeShareBtn = document.getElementById('close-share-card');
const copyImageBtn = document.getElementById('copy-card-image-btn');

const noteModal = document.getElementById('reader-note-input-modal');
const closeNoteBtn = document.getElementById('close-reader-note-modal');
const saveNoteBtn = document.getElementById('save-reader-note-btn');
const noteTextarea = document.getElementById('reader-note-textarea');
const noteModalTitle = document.getElementById('reader-note-modal-title');

let pendingNoteRange = null;

const ASB_TOUCH_LIKE = window.matchMedia('(hover: none) and (pointer: coarse)').matches
    || (('ontouchstart' in window) && /Android|iPhone|iPad|Mobile/i.test(navigator.userAgent)
        && !window.matchMedia('(hover: hover) and (pointer: fine)').matches);

const inlineTextPage = readingModeBtns.length === 0 && !!storyBody && !!storyBody.querySelector('.ereader-text-stream');
if ((!readingModeBtns.length && !inlineTextPage) || !storyBody) {
    document.body.classList.remove('reading-mode-active');
    safeSetStorage('asb_reading_mode', 'false');
} else {
    const inlineMode = readingModeBtns.length === 0;
    if (inlineMode) document.body.classList.add('asb-inline-text');

    let currentFontSize = parseFloat(safeGetStorage('asb_font_size')) || 1.15;
    let currentTheme = safeGetStorage('asb_reading_theme') || 'light';
    let currentFontFamily = safeGetStorage('asb_reading_font') || 'vazirmatn';
    const highlightsKey = `asb_highlights_${typeof currentPath !== 'undefined' ? currentPath : window.location.pathname}`;
    const annotationDeleteFailedText = 'تغییرات ثبت نشد. لطفاً دوباره تلاش کنید.';
    const bookmarkAddFailedText = 'فضای ذخیره‌ی اسب در این دستگاه پُر است؛ نشانک ذخیره نشد.';
    const bookmarkRemoveQueueFailedText = 'فضای ذخیره‌ی اسب در این دستگاه پُر است؛ نشانک حذف نشد.';
    const bookmarkRemovedLocalStaleText = 'نشان برداشته شد، اما فضای ذخیره‌ی اسب در این دستگاه پُر است و ممکن است هنوز این‌جا دیده شود.';
    const highlightRemovedLocalStaleText = 'برجسته‌سازی حذف شد، اما فضای ذخیره‌ی اسب در این دستگاه پُر است و ممکن است هنوز این‌جا دیده شود.';
    const highlightSaveFailedText = 'فضای ذخیره‌ی اسب در این دستگاه پُر است؛ برجسته‌سازی ذخیره نشد.';
    const noteSaveFailedText = 'فضای ذخیره‌ی اسب در این دستگاه پُر است؛ یادداشت ذخیره نشد.';

    const ereaderHiddenNode = document.querySelector('.ereader-view-hidden');
    if (ereaderHiddenNode && !document.body.classList.contains('reading-mode-active')) {
        ereaderHiddenNode.style.display = 'none';
    }

    const applyThemeClasses = (themeName) => {
        document.body.classList.remove('theme-light', 'theme-sepia', 'theme-night', 'theme-dark');
        const cssClass = themeName === 'dark' ? 'theme-night' : `theme-${themeName}`;
        if (themeName !== 'light') document.body.classList.add(cssClass);

        if (document.body.classList.contains('reading-mode-active')) {
            document.documentElement.setAttribute('data-theme', themeName === 'dark' ? 'dark' : 'light');
        }

        themeBtns.forEach(btn => btn.classList.remove('active-theme'));
        const activeBtn = document.querySelector(`.${themeName}-theme`);
        if (activeBtn) activeBtn.classList.add('active-theme');
    };

    const applyFontSize = (size) => {
        const engine = document.getElementById('ereader-fluid-engine') || storyBody;
        engine.style.setProperty('--ereader-font-size', `${size}rem`);
    };

    const showReadingToast = (msg, duration = 3000) => {
        const toast = document.getElementById('reading-status-toast');
        if (toast) {
            toast.innerText = msg;
            toast.classList.add('show');
            setTimeout(() => toast.classList.remove('show'), duration);
        }
    };

    const sheetBackdrop = document.getElementById('ereader-sheet-backdrop');

    const syncSheetStage = () => {
        const openSheet = document.querySelector('.ereader-sheet.active');
        if (sheetBackdrop) {
            sheetBackdrop.classList.toggle('active', Boolean(openSheet));
            sheetBackdrop.setAttribute('aria-hidden', String(!openSheet));
        }
        if (openSheet) lockEreaderBackground();
        else unlockEreaderBackground();
    };

    const closeAllBarMenus = () => {
        document.querySelectorAll('.ereader-sheet.active').forEach(sheet => {
            sheet.classList.remove('active');
        });
        syncSheetStage();
    };

    const toggleBarMenu = (sheet) => {
        const wasOpen = sheet.classList.contains('active');
        document.querySelectorAll('.ereader-sheet.active').forEach(open => {
            if (open !== sheet) open.classList.remove('active');
        });
        sheet.classList.toggle('active', !wasOpen);
        if (!wasOpen) closeNoteCard();
        syncSheetStage();
    };

    if (gearBtn && settingsMenu) {
        gearBtn.addEventListener('click', (e) => {
            e.stopPropagation();
            toggleBarMenu(settingsMenu);
        });
    }

    if (sheetBackdrop) {
        sheetBackdrop.addEventListener('click', closeAllBarMenus);
    }

    document.addEventListener('keydown', (e) => {
        if (e.key === 'Escape' && document.querySelector('.ereader-sheet.active')) {
            closeAllBarMenus();
        }
    });

    const noteCard = document.getElementById('ereader-note-card');
    const noteCardText = document.getElementById('ereader-note-card-text');
    const noteCardEditBtn = document.getElementById('ereader-note-card-edit');
    let noteCardHighlightId = null;

    let resumeDeferredAnnotationRefresh = () => {};

    const unescapeNote = (raw) => String(raw || '')
        .replace(/&lt;/g, '<')
        .replace(/&gt;/g, '>')
        .replace(/&quot;/g, '"')
        .replace(/&#39;/g, "'")
        .replace(/&nbsp;/g, ' ')
        .replace(/&amp;/g, '&');

    const closeNoteCard = () => {
        if (!noteCard) return;
        noteCard.classList.remove('active');
        noteCard.setAttribute('aria-hidden', 'true');
        noteCardHighlightId = null;
        resumeDeferredAnnotationRefresh();
    };

    const openNoteCard = (hlId) => {
        if (!noteCard || !hlId) return;
        const mark = document.querySelector(`mark.user-note[data-hl-id="${hlId}"]`);
        if (!mark) return;
        noteCardHighlightId = hlId;
        noteCardText.textContent = unescapeNote(mark.getAttribute('data-note'));
        noteCard.setAttribute('aria-hidden', 'false');
        noteCard.classList.add('active');
    };

    if (noteCardEditBtn) {
        noteCardEditBtn.addEventListener('click', (e) => {
            e.stopPropagation();
            const hlId = noteCardHighlightId;
            closeNoteCard();
            if (hlId) openNoteEditorForEdit(hlId);
        });
    }

    document.addEventListener('click', (e) => {
        if (noteCard && noteCard.classList.contains('active') && !noteCard.contains(e.target)) {
            closeNoteCard();
        }
    });

    let dismissSyncModal = () => {};

    const toggleReadingMode = window.toggleReadingMode = (activate, fromPopState = false) => {
        if (activate) {
            if (landingView) landingView.style.display = 'none';
            if (ereaderHiddenNode) ereaderHiddenNode.style.display = 'block';
            if (!document.documentElement.hasAttribute('data-global-theme')) {
                document.documentElement.setAttribute('data-global-theme', document.documentElement.getAttribute('data-theme') || 'light');
            }
            document.body.classList.add('reading-mode-active');
            document.body.classList.add('controls-hidden');
            safeSetStorage('asb_reading_mode', 'true');

            if (!fromPopState && (!history.state || !history.state.readerMode)) {
                history.pushState({ readerMode: true }, '', window.location.hash || '#reader');
            }

            if (!currentTheme) currentTheme = 'light';
            applyThemeClasses(currentTheme);
            applyFontSize(currentFontSize);
            applyFontFamily(currentFontFamily);

            if (window.asbCloudSync && window.asbCloudSync.pullHighlights) {
                window.asbCloudSync.pullHighlights().then(() => {
                    restoreHighlightsFromStorage();
                });
            } else {
                restoreHighlightsFromStorage();
            }

            if (typeof window.restoreReadingScroll === 'function') {
                setTimeout(() => window.restoreReadingScroll(), 100);
            }

            setTimeout(() => {
                if (window.asbCloudSync && window.asbCloudSync.pullBookmarks) {
                    window.asbCloudSync.pullBookmarks().then(() => {
                        if (typeof window.paintBookmarks === 'function') window.paintBookmarks();
                    });
                } else if (typeof window.paintBookmarks === 'function') {
                    window.paintBookmarks();
                }
            }, 600);

            if (typeof window.initProgressTracker === 'function') {
                setTimeout(window.initProgressTracker, 500);
            }
        } else {
            if (landingView) landingView.style.display = 'block';
            if (ereaderHiddenNode) ereaderHiddenNode.style.display = 'none';
            document.body.classList.remove('reading-mode-active');
            document.body.classList.remove('controls-hidden');
            safeSetStorage('asb_reading_mode', 'false');
            document.body.classList.remove('theme-light', 'theme-sepia', 'theme-night', 'theme-dark');

            if (!fromPopState) {
                history.replaceState(null, '', window.location.pathname + window.location.search);
            }

            const savedGlobalTheme = document.documentElement.getAttribute('data-global-theme');
            if (savedGlobalTheme) {
                document.documentElement.setAttribute('data-theme', savedGlobalTheme);
                document.documentElement.removeAttribute('data-global-theme');
            }

            const engine = document.getElementById('ereader-fluid-engine') || storyBody;
            if (engine) engine.style.removeProperty('--ereader-font-size');

            closeAllBarMenus();
            dismissSyncModal();
            if (tooltip) tooltip.classList.remove('show');

            document.querySelectorAll('.auth-modal-overlay').forEach(modal => {
                modal.classList.remove('active');
            });
            if (typeof window.refreshContinueRow === 'function') {
                setTimeout(window.refreshContinueRow, 500);
            }
        }
    };

    const progressFooter = document.getElementById('ereader-progress-footer');
    const progressTrack = document.querySelector('.ereader-progress-track');

    if (progressFooter && progressTrack) {
        progressFooter.addEventListener('click', (e) => {
            e.stopPropagation();

            const rect = progressTrack.getBoundingClientRect();
            const clickX = e.clientX - rect.left;

            let targetProgress = 1 - (clickX / rect.width);

            targetProgress = Math.max(0, Math.min(1, targetProgress));

            if (typeof window.scrollToProgress === 'function') {
                window.scrollToProgress(targetProgress);
                if (typeof window.updateProgressUI === 'function') {
                    window.updateProgressUI(null, Math.round(targetProgress * 100));
                }
            }
        });
    }

    const asbAuthClient = () => new Promise(resolve => {
        if (window.asbSupabase) return resolve(window.asbSupabase);

        if (navigator.onLine === false) return resolve(null);
        let tries = 0;
        const timer = setInterval(() => {
            if (window.asbSupabase || ++tries > 100) {
                clearInterval(timer);
                resolve(window.asbSupabase || null);
            }
        }, 100);
    });

    const hasCachedIdentity = () =>
        typeof window.asbCachedSession === 'function' && !!window.asbCachedSession();

    const asbSignedIn = async () => {
        const offline = navigator.onLine === false;
        try {
            const client = await asbAuthClient();
            if (!client) return offline && hasCachedIdentity();
            const { data } = await client.auth.getSession();
            if (data && data.session) return true;
            return offline && hasCachedIdentity();
        } catch (e) { return offline && hasCachedIdentity(); }
    };

    if (readingModeBtns) {

        const gated = Array.from(readingModeBtns).filter(b => b.dataset.labelGuest);
        const memberIcons = new Map();
        gated.forEach(b => {
            const svg = b.querySelector('svg');
            if (svg) memberIcons.set(b, svg.innerHTML);
        });

        const DOOR_ICON = '<path d="M15 3h4a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2h-4"></path>'
            + '<polyline points="10 17 15 12 10 7"></polyline>'
            + '<line x1="15" y1="12" x2="3" y2="12"></line>';
        const GLASSES_ICON = '<circle cx="5.6" cy="14.6" r="3.2"></circle>'
            + '<circle cx="18.4" cy="14.6" r="3.2"></circle>'
            + '<path d="M8.8 14.6h6.4M2.4 14.6 1.4 10M21.6 14.6 22.6 10"></path>';

        let readBtnState = 'guest';
        const paintReadBtns = window.asbSetReadButtonState = (state) => {

            if (state === 'member' && document.querySelector('.engagement-actions [data-pl-buy]:disabled')) {
                state = 'owner';
            }
            readBtnState = state;
            gated.forEach(btn => {

                const actions = btn.closest('.engagement-actions');
                if (actions) actions.dataset.readState = state;
                const text = state === 'guest' ? btn.dataset.labelGuest
                    : state === 'owner' ? (btn.dataset.labelOwner || 'مطالعه')
                        : btn.dataset.labelMember;
                if (!text || !btn.lastChild) return;
                btn.lastChild.textContent = ' ' + text + ' ';
                btn.setAttribute('aria-label', text);
                btn.classList.toggle('is-guest', state === 'guest');
                const svg = btn.querySelector('svg');
                if (!svg) return;
                svg.innerHTML = state === 'guest' ? DOOR_ICON
                    : state === 'owner' ? GLASSES_ICON
                        : (memberIcons.get(btn) || svg.innerHTML);
            });
        };

        readingModeBtns.forEach(btn => btn.addEventListener('click', async () => {
            if (!btn.dataset.labelGuest) return toggleReadingMode(true);
            if (await asbSignedIn()) return toggleReadingMode(true);
            if (typeof window.asbOpenLoginModal === 'function') return window.asbOpenLoginModal();
            const m = document.getElementById('auth-modal-overlay');
            if (m) { m.setAttribute('aria-hidden', 'false'); m.classList.add('active'); document.body.classList.add('asb-modal-lock'); }
        }));

        const buy = document.querySelector('.engagement-actions [data-pl-buy]');
        if (buy) {
            const paintOwned = () => {
                if (buy.disabled && readBtnState !== 'owner') paintReadBtns('owner');
            };
            new MutationObserver(paintOwned).observe(buy, { attributes: true, attributeFilter: ['disabled'] });
            paintOwned();
        }

        (async () => {

            const signedIn = await asbSignedIn();
            if (readBtnState !== 'owner') paintReadBtns(signedIn ? 'member' : 'guest');
            const client = await asbAuthClient();
            if (client) client.auth.onAuthStateChange((_e, session) => {
                if (!session) {
                    if (navigator.onLine === false && hasCachedIdentity()) return;
                    return paintReadBtns('guest');
                }

                if (readBtnState === 'owner') return;
                paintReadBtns('member');
            });
        })();
    }
    if (exitReadingBtn) exitReadingBtn.addEventListener('click', () => toggleReadingMode(false));

    setTimeout(async () => {
        const urlHash = window.location.hash;
        const hasParagraphHash = urlHash && urlHash.startsWith('#p-');
        const forceReaderMode = urlHash === '#reader';

        if (!document.getElementById('enter-reading-mode')) {
            if (forceReaderMode) history.replaceState(null, '', window.location.pathname + window.location.search);
            return;
        }

        const wantsReader = safeGetStorage('asb_reading_mode') === 'true'
            || hasParagraphHash || forceReaderMode;
        if (wantsReader && !(await asbSignedIn())) {
            history.replaceState(null, '', window.location.pathname + window.location.search);
            return;
        }

        if (safeGetStorage('asb_reading_mode') === 'true' || hasParagraphHash || forceReaderMode) {
            toggleReadingMode(true, false);

            if (hasParagraphHash) {
                const scrollToParagraph = (retries = 5) => {
                    const targetElement = document.querySelector(urlHash);
                    const scroller = document.getElementById('content-teaser');

                    if (targetElement && scroller) {
                        scroller.scrollTo({ top: targetElement.offsetTop - 40, behavior: 'smooth' });
                        targetElement.style.transition = 'background-color 0.8s ease';
                        targetElement.style.backgroundColor = 'rgba(212, 154, 0, 0.25)';
                        setTimeout(() => { targetElement.style.backgroundColor = 'transparent'; }, 2000);
                    } else if (retries > 0) {
                        setTimeout(() => scrollToParagraph(retries - 1), 400);
                    }
                };
                setTimeout(() => scrollToParagraph(), 300);
            }
        }
    }, 250);

    window.addEventListener('popstate', (e) => {
        if (document.body.classList.contains('reading-mode-active')) {
            const hash = window.location.hash;
            if (hash && (hash.startsWith('#fn') || hash.startsWith('#ref') || hash.startsWith('#p-'))) {
                return;
            }
            toggleReadingMode(false, true);
        }
    });

    if (themeBtns) {
        themeBtns.forEach(btn => {
            btn.addEventListener('click', () => {
                if (!document.body.classList.contains('reading-mode-active')) return;
                currentTheme = btn.getAttribute('data-theme');
                safeSetStorage('asb_reading_theme', currentTheme);
                applyThemeClasses(currentTheme);
            });
        });
    }

    const handleFontResize = (newSize) => {
        const scroller = document.getElementById('content-teaser');
        let scrollRatio = 0;

        if (scroller && scroller.scrollHeight > 0) {
            scrollRatio = scroller.scrollTop / scroller.scrollHeight;
        }

        currentFontSize = parseFloat(newSize.toFixed(2));
        safeSetStorage('asb_font_size', currentFontSize);
        applyFontSize(currentFontSize);
        if (window.asbReadingPrefs) window.asbReadingPrefs.push();

        if (scroller) {
            setTimeout(() => {
                const targetScroll = scrollRatio * scroller.scrollHeight;
                scroller.scrollTo({ top: targetScroll, behavior: 'instant' });
                if (typeof window.updateEreaderPagination === 'function') window.updateEreaderPagination();
            }, 50);
        }
    };

    if (fontIncBtn && fontDecBtn) {
        fontIncBtn.addEventListener('click', () => {
            if (!document.body.classList.contains('reading-mode-active')) return;
            if (currentFontSize < 1.8) handleFontResize(currentFontSize + 0.1);
        });
        fontDecBtn.addEventListener('click', () => {
            if (!document.body.classList.contains('reading-mode-active')) return;
            if (currentFontSize > 0.9) handleFontResize(currentFontSize - 0.1);
        });
    }

    const FONT_FAMILY_MAP = {
        vazirmatn: "'Vazirmatn', var(--font-primary)",
        arad: "'Arad', var(--font-primary)",
        lotus: "'Lotus', var(--font-primary)",
        nazanin: "'Nazanin', var(--font-primary)"
    };

    function applyFontFamily(fontKey) {
        const key = FONT_FAMILY_MAP[fontKey] ? fontKey : 'vazirmatn';
        const fontStack = FONT_FAMILY_MAP[key];
        document.documentElement.style.setProperty('--ereader-font-family', fontStack);

        document.body.setAttribute('data-reading-font', key);
        document.querySelectorAll('.font-family-btn').forEach(btn => {
            btn.classList.toggle('active-font', btn.getAttribute('data-font') === fontKey);
        });
    }

    document.querySelectorAll('.font-family-btn').forEach(btn => {
        btn.addEventListener('click', () => {
            if (!document.body.classList.contains('reading-mode-active')) return;
            currentFontFamily = btn.getAttribute('data-font');
            safeSetStorage('asb_reading_font', currentFontFamily);
            applyFontFamily(currentFontFamily);

            if (window.asbReadingPrefs) window.asbReadingPrefs.push();
        });
    });

    const eReaderContainer = document.getElementById('content-teaser');
    const progressFill = document.getElementById('ereader-progress-fill');
    const progressText = document.getElementById('ereader-progress-text');

    if (eReaderContainer) {

        eReaderContainer.addEventListener('click', (e) => {
            if (!document.body.classList.contains('reading-mode-active')) return;

            if (e.target.closest('button') || e.target.closest('mark') || e.target.closest('a') ||
                e.target.closest('.ereader-settings-wrapper') ||
                e.target.closest('.text-selection-tooltip') ||
                e.target.closest('.auth-modal-box') ||
                e.target.closest('.paywall-overlay')) return;

            if (window.asbReaderHasSelection && window.asbReaderHasSelection()) return;

            document.body.classList.toggle('controls-hidden');
        });

        eReaderContainer.addEventListener('click', (e) => {
            const link = e.target.closest('a');
            if (!link) return;

            const href = link.getAttribute('href');
            if (href && href.startsWith('#')) {
                const targetEl = document.querySelector(href);
                if (targetEl && document.body.classList.contains('reading-mode-active')) {
                    e.preventDefault();
                    eReaderContainer.scrollTo({ top: targetEl.offsetTop - 60, behavior: 'smooth' });
                    targetEl.style.transition = 'background-color 0.8s ease';
                    targetEl.style.backgroundColor = 'rgba(212, 154, 0, 0.25)';
                    setTimeout(() => { targetEl.style.backgroundColor = 'transparent'; }, 2000);
                }
            }
        });

        const syncModal = document.getElementById('cross-device-sync-modal');
        const syncDbBtn = document.getElementById('btn-sync-db');
        const syncLocalBtn = document.getElementById('btn-sync-local');
        const syncCloseBtn = document.getElementById('close-sync-modal');
        let pendingSyncChoice = null;
        let syncModalFocus = null;

        const closeSyncModalChrome = () => {
            if (!syncModal) return;
            syncModal.classList.remove('active');
            syncModal.setAttribute('aria-hidden', 'true');
            document.body.classList.remove('asb-modal-lock');
            if (syncModalFocus && typeof syncModalFocus.focus === 'function') {
                syncModalFocus.focus();
            }
            syncModalFocus = null;
        };

        const settleSyncChoice = (choice) => {
            const pending = pendingSyncChoice;
            if (!pending) return;
            pendingSyncChoice = null;
            closeSyncModalChrome();

            const store = window.asbProgressStore;
            if (choice === 'dismiss' || !store) {
                window.isRestoringScroll = false;
                if (store) store.blockRecordUntilScroll();
                pending.resolve('dismiss');
                return;
            }

            if (store.userId() !== pending.uid) {
                window.isRestoringScroll = false;
                pending.resolve('dismiss');
                return;
            }
            if (choice === 'cloud') {
                const when = Date.parse(pending.cloudRow.updated_at || '') || 0;
                store.write(pending.slug, pending.cloudRow.paragraph_id, when);
                applyScrollToTarget(pending.cloudRow.paragraph_id, 'cloud', pending.uid);
            } else {
                store.write(pending.slug, pending.localId, Date.now());
                applyScrollToTarget(pending.localId, 'local', pending.uid);
            }
            pending.resolve(choice);
        };

        if (syncCloseBtn) syncCloseBtn.addEventListener('click', () => settleSyncChoice('dismiss'));
        if (syncDbBtn) syncDbBtn.addEventListener('click', () => settleSyncChoice('cloud'));
        if (syncLocalBtn) syncLocalBtn.addEventListener('click', () => settleSyncChoice('local'));

        document.addEventListener('keydown', (e) => {
            if (e.key === 'Escape' && pendingSyncChoice) settleSyncChoice('dismiss');
        });

        dismissSyncModal = () => {
            if (pendingSyncChoice) settleSyncChoice('dismiss');
        };

        const openSyncModal = (pending) => {
            pendingSyncChoice = pending;
            if (!syncModal) {
                settleSyncChoice('dismiss');
                return;
            }
            syncModalFocus = document.activeElement;
            syncModal.classList.add('active');
            syncModal.setAttribute('aria-hidden', 'false');
            document.body.classList.add('asb-modal-lock');
            setTimeout(() => {
                if (pendingSyncChoice === pending && syncDbBtn) syncDbBtn.focus();
            }, 50);
        };

        window.restoreReadingScroll = async () => {
            const urlHash = window.location.hash;
            const isParagraphHash = urlHash && urlHash.startsWith('#p-');

            if (isParagraphHash) {
                window.isRestoringScroll = false;
                return;
            }

            window.isRestoringScroll = true;

            const store = window.asbProgressStore;
            const uid = store ? store.userId() : null;
            if (!store || !uid) {
                window.isRestoringScroll = false;
                return;
            }

            const pathStr = typeof currentPath !== 'undefined' ? currentPath : window.location.pathname;
            const cleanSlug = pathStr.replace(/^\/|\/$/g, '').split('/').pop();
            if (!cleanSlug) {
                window.isRestoringScroll = false;
                return;
            }

            const localId = store.readPosition(cleanSlug);
            const localTime = store.readTime(cleanSlug);
            let cloudRow = null;
            let cacheRow = null;

            if (window.navigator && window.navigator.onLine === false) {

                cacheRow = store.cache.get(uid, cleanSlug);
            } else if (window.asbSupabase) {

                const answer = await Promise.race([
                    (async () => {
                        try {
                            let session = null;
                            try {
                                ({ data: { session } } = await window.asbSupabase.auth.getSession());
                            } catch (e) { }
                            if (!session) return { kind: 'no-session' };

                            if (String(session.user.id) !== uid) return { kind: 'no-session' };
                            const { data, error } = await window.asbSupabase
                                .from('reading_progress')
                                .select('content_slug, chunk_key, paragraph_id, percentage, is_completed, updated_at')
                                .eq('user_id', session.user.id)
                                .eq('content_slug', cleanSlug)
                                .maybeSingle();
                            if (error) return { kind: 'error' };
                            return { kind: 'row', row: data || null };
                        } catch (e) {
                            return { kind: 'error' };
                        }
                    })(),
                    new Promise((resolve) => setTimeout(() => resolve({ kind: 'timeout' }), 3000))
                ]);

                if (answer.kind === 'row') {
                    if (answer.row && answer.row.paragraph_id) {
                        cloudRow = answer.row;
                        store.cache.put(uid, answer.row);
                    } else {

                        store.cache.delete(uid, cleanSlug);
                    }
                } else {
                    cacheRow = store.cache.get(uid, cleanSlug);
                }
            } else {
                cacheRow = store.cache.get(uid, cleanSlug);
            }

            const plan = store.planRestore({ localId, localTime, cloudRow, cacheRow });

            if (plan.writeLocalAt !== null && plan.targetId) {
                store.write(cleanSlug, plan.targetId, plan.writeLocalAt);
            }

            if (plan.showModal && plan.cloudRow) {
                await new Promise((resolve) => {
                    openSyncModal({
                        slug: cleanSlug,
                        localId,
                        cloudRow: plan.cloudRow,
                        uid,
                        resolve
                    });
                });
                return;
            }

            applyScrollToTarget(plan.targetId, plan.source, uid);
        };

        function applyScrollToTarget(pId, source, uid) {
            if (!pId) {
                window.isRestoringScroll = false;
                return;
            }
            let attempts = 0;

            const tryScroll = () => {
                const targetEl = document.getElementById(pId);

                if (targetEl && eReaderContainer) {
                    requestAnimationFrame(() => {

                        const inside = eReaderContainer.getBoundingClientRect().top;
                        const top = eReaderContainer.scrollTop
                            + (targetEl.getBoundingClientRect().top - inside) - 40;
                        eReaderContainer.scrollTo({
                            top: Math.max(0, top),
                            behavior: 'auto'
                        });

                        let currentPct = 0;
                        if (typeof window.updateProgressUI === 'function') {
                            currentPct = window.updateProgressUI(targetEl);
                        }

                        setTimeout(() => {
                            window.isRestoringScroll = false;

                            const store = window.asbProgressStore;
                            const sameReader = !!store && !!uid && store.userId() === uid;

                            if (typeof window.updateProgressUI === 'function') {
                                currentPct = window.updateProgressUI(targetEl);
                            }
                            const paras = typeof window.getStoryParagraphs === 'function' ? window.getStoryParagraphs() : [];
                            const atStart = !paras.length || paras[0] === targetEl;
                            if (source === 'local' && sameReader && (currentPct > 0 || atStart)
                                && typeof window.syncProgressToDB === 'function') {
                                window.syncProgressToDB(currentPct, pId);
                            }
                        }, 1000);
                    });
                } else if (attempts < 10) {
                    attempts++;
                    const isPremiumStory = document.getElementById('premium-content-container');
                    if (isPremiumStory && typeof window.loadNextChunk === 'function' && !window.hasReachedEnd) {
                        window.loadNextChunk();
                    }
                    setTimeout(tryScroll, 500);
                } else {
                    window.isRestoringScroll = false;
                }
            };

            setTimeout(tryScroll, 400);
        }
    }

    const getOffsetsRelativeTo = (parentNode, range) => {
        const preSelectionRange = range.cloneRange();
        preSelectionRange.selectNodeContents(parentNode);
        preSelectionRange.setEnd(range.startContainer, range.startOffset);
        const start = preSelectionRange.toString().length;
        return {
            start: start,
            end: start + range.toString().length
        };
    };

    const generateUUID = () => {
        if (crypto && crypto.randomUUID) return crypto.randomUUID();
        return 'xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx'.replace(/[xy]/g, function (c) {
            var r = Math.random() * 16 | 0, v = c == 'x' ? r : (r & 0x3 | 0x8);
            return v.toString(16);
        });
    };

    const applyHighlightByOffsets = (parentNode, start, end, className, noteData = null, existingId = null) => {
        const hlId = existingId || generateUUID();
        if (!(end > start)) return hlId;

        const walker = document.createTreeWalker(parentNode, NodeFilter.SHOW_TEXT, null, false);
        let charCount = 0;
        let startNode = null, startOffset = 0, endNode = null, endOffset = 0;

        let node;
        while ((node = walker.nextNode())) {
            const length = node.nodeValue.length;
            const nodeStart = charCount;
            const nodeEnd = charCount + length;

            if (startNode === null && nodeEnd > start) {
                startNode = node;
                startOffset = Math.max(0, start - nodeStart);
            }
            if (startNode !== null && nodeEnd >= end) {
                endNode = node;
                endOffset = Math.max(0, Math.min(length, end - nodeStart));
                break;
            }
            charCount = nodeEnd;
        }

        if (!startNode) return hlId;
        if (!endNode) {
            endNode = startNode;
            endOffset = startNode.nodeValue.length;
        }

        const range = document.createRange();
        try {
            range.setStart(startNode, Math.min(startOffset, startNode.nodeValue.length));
            range.setEnd(endNode, Math.min(endOffset, endNode.nodeValue.length));
        } catch (e) {
            return hlId;
        }
        if (range.collapsed) return hlId;

        const mark = document.createElement('mark');
        mark.className = className;
        mark.setAttribute('data-hl-id', hlId);
        if (className.includes('user-note')) {
            if (noteData) mark.setAttribute('data-note', noteData);
        }

        try {

            range.surroundContents(mark);
        } catch (e) {

            try {
                mark.appendChild(range.extractContents());
                range.insertNode(mark);
            } catch (err) {
                return hlId;
            }
        }

        mark.querySelectorAll('sup a, a.footnote-ref').forEach(link => {
            link.addEventListener('click', ev => ev.stopPropagation());
        });

        parentNode.normalize();
        return hlId;
    };

    const applyHighlightToSelection = (range, className, noteData = null) => {
        const hlId = generateUUID();
        const paragraphs = document.querySelectorAll('[id^="p-"]');
        let applied = false;

        paragraphs.forEach(p => {
            if (range.intersectsNode(p)) {
                try {
                    const pRange = document.createRange();
                    pRange.selectNodeContents(p);

                    const intersection = document.createRange();
                    intersection.setStart(
                        range.compareBoundaryPoints(Range.START_TO_START, pRange) > 0 ? range.startContainer : pRange.startContainer,
                        range.compareBoundaryPoints(Range.START_TO_START, pRange) > 0 ? range.startOffset : pRange.startOffset
                    );
                    intersection.setEnd(
                        range.compareBoundaryPoints(Range.END_TO_END, pRange) < 0 ? range.endContainer : pRange.endContainer,
                        range.compareBoundaryPoints(Range.END_TO_END, pRange) < 0 ? range.endOffset : pRange.endOffset
                    );

                    if (!intersection.collapsed) {
                        const offsets = getOffsetsRelativeTo(p, intersection);
                        applyHighlightByOffsets(p, offsets.start, offsets.end, className, noteData, hlId);
                        applied = true;
                    }
                } catch (e) {
                    console.error('Highlight intersection error:', e);
                }
            }
        });

        const localWritten = applied ? saveHighlightsToStorage() : false;
        return { hlId, applied, localWritten };
    };

    const saveHighlightsToStorage = () => {
        const marks = storyBody.querySelectorAll('mark.asb-highlight, mark.user-note');
        const groups = {};

        marks.forEach(m => {
            const hlId = m.getAttribute('data-hl-id');
            if (!hlId) return;

            if (!groups[hlId]) {
                const parentBlock = m.closest('[id^="p-"]');
                if (!parentBlock) return;

                let colorClass = 'ochre';
                if (m.classList.contains('hl-red') || m.classList.contains('note-red')) colorClass = 'red';
                if (m.classList.contains('hl-blue') || m.classList.contains('note-blue')) colorClass = 'blue';
                if (m.classList.contains('note-pink')) colorClass = 'pink';

                groups[hlId] = {
                    id: hlId,
                    paragraphId: parentBlock.id,
                    color: colorClass,
                    isNote: m.classList.contains('user-note'),
                    noteData: m.getAttribute('data-note') || null,
                    nodes: []
                };
            }
            groups[hlId].nodes.push(m);
        });

        const data = Object.values(groups).map(group => {
            const parentBlock = document.getElementById(group.paragraphId);
            if (!parentBlock) return null;

            const firstNode = group.nodes[0];
            const rangeStart = document.createRange();
            rangeStart.selectNodeContents(parentBlock);
            rangeStart.setEndBefore(firstNode);
            const startOffset = rangeStart.toString().length;

            const lastNode = group.nodes[group.nodes.length - 1];
            const rangeEnd = document.createRange();
            rangeEnd.selectNodeContents(parentBlock);
            rangeEnd.setEndAfter(lastNode);
            const endOffset = rangeEnd.toString().length;

            const selectedText = group.nodes.map((n, i) => {
                const clone = n.cloneNode(true);
                clone.querySelectorAll('sup').forEach(sup => sup.remove());
                const prev = i ? group.nodes[i - 1].closest('[id^="p-"]') : null;
                const gap = prev && prev !== n.closest('[id^="p-"]') ? ' ' : '';
                return gap + clone.textContent;
            }).join('');

            return {
                id: group.id,
                paragraphId: group.paragraphId,
                startOffset: startOffset,
                endOffset: endOffset,
                text: selectedText,
                color: group.color,
                isNote: group.isNote,
                noteData: group.noteData
            };
        }).filter(item => item !== null);

        let stored = [];
        try { stored = JSON.parse(safeGetStorage(highlightsKey) || '[]'); } catch (e) { stored = []; }
        const merged = window.asbAnnotationMerge
            ? window.asbAnnotationMerge.mergeRenderedAnnotations(stored, data)
            : data;
        const localWritten = safeSetStorage(highlightsKey, JSON.stringify(merged));
        if (window.asbAnnotationDeletion) window.asbAnnotationDeletion.ensureOwner(highlightsKey);

        if (window.asbCloudSync && window.asbCloudSync.pushHighlights) {
            window.asbCloudSync.pushHighlights(merged);
        }
        return localWritten;
    };

    const forgetHighlight = (hlId) => {
        const deletion = window.asbAnnotationDeletion;
        if (!deletion) return false;

        let saved = [];
        try { saved = JSON.parse(safeGetStorage(highlightsKey) || '[]'); } catch (e) { saved = []; }

        deletion.ensureOwner(highlightsKey);

        const localOnly = typeof deletion.isUuid === 'function' && !deletion.isUuid(hlId);
        if (!localOnly) {
            const snapshotResult = deletion.snapshot(highlightsKey, 'before reader annotation deletion');
            if (snapshotResult === 'failed') return false;
        }
        const queued = deletion.queueDeletion({ readerKey: highlightsKey, id: hlId });
        if (!queued || !queued.ok) return false;

        const remaining = window.asbAnnotationMerge
            ? window.asbAnnotationMerge.removeAnnotationById(saved, hlId)
            : saved.filter(item => item.id !== hlId);
        const localWritten = deletion.writeAnnotations(highlightsKey, remaining);
        if (!localWritten) showReadingToast(highlightRemovedLocalStaleText, 3000);

        if (window.asbCloudSync && window.asbCloudSync.pushHighlights) {
            window.asbCloudSync.pushHighlights(remaining);
        }
        return { ok: true, localWritten };
    };

    const clearAllHighlightsFromDOM = () => {
        const marks = storyBody.querySelectorAll('mark.asb-highlight, mark.user-note');
        marks.forEach(m => {
            const parent = m.parentNode;
            if (parent) {
                while (m.firstChild) {
                    parent.insertBefore(m.firstChild, m);
                }
                parent.removeChild(m);
                parent.normalize();
            }
        });
    };

    const restoreHighlightsFromStorage = () => {
        clearAllHighlightsFromDOM();

        let savedData = [];
        try {
            savedData = JSON.parse(safeGetStorage(highlightsKey) || '[]');
        } catch (e) { return; }

        if (window.asbAnnotationDeletion
            && typeof window.asbAnnotationDeletion.withoutPendingAnnotations === 'function') {
            savedData = window.asbAnnotationDeletion.withoutPendingAnnotations(highlightsKey, savedData);
        }
        if (!savedData.length) return;

        savedData.sort((a, b) => b.startOffset - a.startOffset);

        savedData.forEach(item => {
            if (!item.paragraphId || item.startOffset === undefined) return;
            const scope = document.getElementById(item.paragraphId);
            if (!scope) return;

            let color = item.color || 'ochre';
            if (color === 'hl-ochre') color = 'ochre';

            let className = item.isNote ? `user-note note-${color}` : `asb-highlight hl-${color}`;

            let finalStart = item.startOffset;
            let finalEnd = item.endOffset;

            applyHighlightByOffsets(scope, finalStart, finalEnd, className, item.noteData, item.id);
        });
    };

    const lockEreaderBackground = () => {
        document.body.classList.add('ereader-overlay-open');
        document.body.classList.add('asb-modal-lock');
        const scrollRoot = document.getElementById('content-teaser');
        if (scrollRoot) scrollRoot.style.overflow = 'hidden';
    };
    const unlockEreaderBackground = () => {
        document.body.classList.remove('ereader-overlay-open');
        document.body.classList.remove('asb-modal-lock');
        const scrollRoot = document.getElementById('content-teaser');
        if (scrollRoot) scrollRoot.style.overflow = '';
    };

    const usesTouchSelection = ASB_TOUCH_LIKE;

    let activeSelectionRange = null;

    const showSelectionTooltip = () => {
        if (!tooltip) return;
        tooltip.style.position = '';
        tooltip.style.top = '';
        tooltip.style.left = '';
        tooltip.classList.add('mobile-bottom-bar');
        tooltip.classList.add('show');
    };

    const hideSelectionTooltip = () => {
        if (!tooltip) return;
        tooltip.classList.remove('show');
        tooltip.classList.remove('mobile-bottom-bar');
        tooltip.classList.remove('is-floating');
        tooltip.style.top = '';
        tooltip.style.left = '';
    };

    const TOOLBAR_GAP = 14;
    window.asbPlaceReaderTooltip = (rects) => {
        if (!tooltip || !rects || !rects.length) return;
        tooltip.classList.remove('mobile-bottom-bar');
        tooltip.classList.add('is-floating', 'show');

        const box = tooltip.getBoundingClientRect();
        const vw = document.documentElement.clientWidth;
        const vh = document.documentElement.clientHeight;
        const first = rects[0];
        const last = rects[rects.length - 1];

        let left = 0;
        for (const r of rects) left += r.left + r.width / 2;
        left = left / rects.length;
        const half = box.width / 2;
        left = Math.max(half + 8, Math.min(vw - half - 8, left));

        let top = first.top - box.height - TOOLBAR_GAP;
        if (top < 8) top = Math.min(vh - box.height - 8, last.bottom + TOOLBAR_GAP + 24);
        top = Math.max(8, top);

        tooltip.style.left = left + 'px';
        tooltip.style.top = top + 'px';
    };

    window.asbHideReaderTooltipWhileDragging = () => {
        if (tooltip) tooltip.classList.remove('show');
    };

    const clearReaderSelection = () => {
        activeSelectionRange = null;
        hideSelectionTooltip();
        if (usesTouchSelection) {
            if (window.asbTouchSelection) window.asbTouchSelection.clear();
        } else {
            const sel = window.getSelection();
            if (sel) sel.removeAllRanges();
        }
        resumeDeferredAnnotationRefresh();
    };

    const SELECTION_BLOCKED = '.footnote, .sources-container, .story-support-box,'
        + ' .prelaunch, .comments-section, .story-nav, .story-tags-section';
    const selectionAllowed = (node) => {
        const target = node && node.nodeType === Node.TEXT_NODE ? node.parentElement : node;
        if (!target) return false;
        const root = document.getElementById('story-content-container') || storyBody;
        if (!root || !root.contains(target)) return false;
        return !target.closest(SELECTION_BLOCKED);
    };

    window.asbSetReaderRange = (range) => {
        if (!range || range.collapsed || !selectionAllowed(range.startContainer)) {
            activeSelectionRange = null;
            hideSelectionTooltip();
            return;
        }
        activeSelectionRange = range.cloneRange();
        if (usesTouchSelection) {

            tooltip && tooltip.classList.add('is-floating');
        } else {
            showSelectionTooltip();
        }
    };

    window.asbReaderHasSelection = () => {
        if (activeSelectionRange && !activeSelectionRange.collapsed) return true;
        const sel = window.getSelection();
        return !!(sel && sel.toString().trim().length > 0);
    };

    if (tooltip && !usesTouchSelection) {

        const placeFloatingTooltip = (force) => {
            if (!activeSelectionRange || activeSelectionRange.collapsed) return;

            if (!force && !tooltip.classList.contains('show')) return;
            const rects = Array.from(activeSelectionRange.getClientRects())
                .filter(r => r.width > 0.5 && r.height > 0.5);
            if (rects.length && window.asbPlaceReaderTooltip) window.asbPlaceReaderTooltip(rects);
        };
        window.addEventListener('scroll', () => placeFloatingTooltip(), { passive: true });
        window.addEventListener('resize', () => placeFloatingTooltip(), { passive: true });

        let selectionTimeout = null;
        const handleSelection = () => {
            if (!document.body.classList.contains('reading-mode-active') && !inlineMode) return;
            const selection = window.getSelection();
            const text = selection.toString().trim();
            const anchorNode = selection.anchorNode;

            const insideSheet = anchorNode && anchorNode.parentElement &&
                anchorNode.parentElement.closest('.ereader-sheet');
            const activeModal = document.querySelector('.auth-modal-overlay.active, .share-card-box, .share-card-scaler');
            const insideActiveModal = activeModal && anchorNode && activeModal.contains(anchorNode);

            if (text.length > 0 && selectionAllowed(anchorNode) && !insideSheet && !insideActiveModal) {
                activeSelectionRange = selection.getRangeAt(0).cloneRange();
                placeFloatingTooltip(true);
            } else {
                hideSelectionTooltip();
                activeSelectionRange = null;
            }
        };
        document.addEventListener('selectionchange', () => {
            clearTimeout(selectionTimeout);
            selectionTimeout = setTimeout(() => {
                handleSelection();
            }, 250);
        });
    }

    const bindTooltipButton = (btn, callback) => {
        if (!btn) return;
        const preventAndExecute = (e) => {
            e.preventDefault();
            e.stopPropagation();
            callback(e);
        };
        btn.addEventListener('mousedown', preventAndExecute);
        btn.addEventListener('touchstart', preventAndExecute, { passive: false });
    };

    if (typeof tooltipColorDots !== 'undefined' && tooltipColorDots) {
        tooltipColorDots.forEach(dot => {
            const preventAndHighlight = (e) => {
                e.preventDefault();
                e.stopPropagation();
                if (!activeSelectionRange) return;
                const overlapsExisting = Array.from(document.querySelectorAll('mark.asb-highlight, mark.user-note'))
                    .some(m => activeSelectionRange.intersectsNode(m));
                if (overlapsExisting) {
                    if (typeof showReadingToast === 'function') showReadingToast('این بخش قبلاً برجسته شده‌است.', 2000);
                    clearReaderSelection();
                    return;
                }
                const chosenColor = dot.getAttribute('data-color');
                try {
                    const result = applyHighlightToSelection(activeSelectionRange, `asb-highlight hl-${chosenColor}`);

                    if (typeof showReadingToast === 'function') {
                        if (!result.applied || result.localWritten) {
                            showReadingToast('متن برجسته شد.', 1500);
                        } else {
                            showReadingToast(highlightSaveFailedText, 3000);
                        }
                    }
                } catch (err) {
                    if (typeof showReadingToast === 'function') showReadingToast('خطا در برجسته‌سازی متن.', 3000);
                }
                clearReaderSelection();
            };
            dot.addEventListener('mousedown', preventAndHighlight);
            dot.addEventListener('touchstart', preventAndHighlight, { passive: false });
        });
    }

    let editingNoteId = null;

    const openNoteEditor = (existingText, hlId) => {
        editingNoteId = hlId || null;
        pendingNoteRange = hlId ? null : activeSelectionRange;

        if (noteModalTitle) {
            noteModalTitle.textContent = hlId ? 'ویرایش یادداشت' : 'افزودن حاشیه‌نویسی و یادداشت';
        }
        if (noteModal) {
            noteModal.style.display = 'flex';
            if (typeof lockEreaderBackground === 'function') lockEreaderBackground();
            setTimeout(() => {
                noteModal.classList.add('active');
                noteModal.setAttribute('aria-hidden', 'false');
            }, 50);
        }

        if (noteTextarea) noteTextarea.textContent = existingText || '';
        setTimeout(() => { if (noteTextarea) noteTextarea.focus(); }, 100);
    };

    const openNoteEditorForEdit = (hlId) => {
        const mark = document.querySelector(`mark.user-note[data-hl-id="${hlId}"]`);
        if (!mark) return;
        clearReaderSelection();
        openNoteEditor(unescapeNote(mark.getAttribute('data-note')), hlId);
    };

    bindTooltipButton(tooltipNoteBtn, () => {
        if (!activeSelectionRange) return;
        const overlapsExisting = Array.from(document.querySelectorAll('mark.asb-highlight, mark.user-note'))
            .some(m => activeSelectionRange.intersectsNode(m));
        if (overlapsExisting) {
            if (typeof showReadingToast === 'function') showReadingToast('این بخش قبلاً برجسته شده‌است.', 2000);
            clearReaderSelection();
            return;
        }
        openNoteEditor('', null);
        tooltip.classList.remove('show');
    });

    bindTooltipButton(tooltipShareBtn, () => {
        if (!activeSelectionRange) return;

        if (typeof window.openShareCardFromSelection === 'function') {
            window.openShareCardFromSelection();
        }

        tooltip.classList.remove('show');
    });

    bindTooltipButton(tooltipBookmarkBtn, () => {
        if (!activeSelectionRange) return;
        window.toggleBookmarkForSelection(activeSelectionRange);
        clearReaderSelection();
    });

    if (noteTextarea) {

        noteTextarea.addEventListener('input', () => {
            const text = noteTextarea.textContent || '';
            if (text.length > 1000) noteTextarea.textContent = text.slice(0, 1000);
        });
    }

    if (saveNoteBtn) {
        saveNoteBtn.addEventListener('click', (e) => {
            e.stopPropagation();
            if (!noteTextarea) return;
            const noteContent = noteTextarea.textContent.trim();
            if (!noteContent) return;
            if (!editingNoteId && !pendingNoteRange) return;

            const safeNote = typeof escapeHTML !== 'undefined' ? escapeHTML(noteContent) : noteContent.replace(/</g, "&lt;").replace(/>/g, "&gt;");

            if (editingNoteId) {

                document.querySelectorAll(`mark.user-note[data-hl-id="${editingNoteId}"]`)
                    .forEach(m => m.setAttribute('data-note', safeNote));
                const localWritten = saveHighlightsToStorage();
                if (typeof showReadingToast === 'function') {
                    if (localWritten) {
                        showReadingToast('یادداشت به‌روز شد.', 2000);
                    } else {
                        showReadingToast(noteSaveFailedText, 3000);
                    }
                }
            } else {
                try {
                    const result = applyHighlightToSelection(pendingNoteRange, 'user-note note-pink', safeNote);
                    if (typeof showReadingToast === 'function') {
                        if (!result.applied || result.localWritten) {
                            showReadingToast('یادداشتتان روی متن نشست.', 2000);
                        } else {
                            showReadingToast(noteSaveFailedText, 3000);
                        }
                    }
                } catch (err) {
                    if (typeof showReadingToast === 'function') showReadingToast('خطا در ثبت یادداشت.', 3000);
                }
            }
            editingNoteId = null;

            if (noteModal) {
                noteModal.classList.remove('active');
                setTimeout(() => { noteModal.style.display = 'none'; }, 300);
            }
            if (typeof unlockEreaderBackground === 'function') unlockEreaderBackground();
            clearReaderSelection();
        });
    }

    if (closeNoteBtn) {
        closeNoteBtn.addEventListener('click', (e) => {
            e.stopPropagation();
            if (noteModal) {
                noteModal.classList.remove('active');
                setTimeout(() => { noteModal.style.display = 'none'; }, 300);
            }
            if (typeof unlockEreaderBackground === 'function') unlockEreaderBackground();
            pendingNoteRange = null;
            editingNoteId = null;
            clearReaderSelection();
        });
    }

    const SHARE_CARD_W = 400;
    const SHARE_CARD_H = 560;
    const SHARE_CARD_EXPORT_SCALE = 3;

    const SHARE_CARD_MAX_PX = 30;
    const SHARE_CARD_MIN_PX = 15;
    const SHARE_CARD_FLOOR_PX = 13;

    const SHARE_CARD_HARD_MIN_PX = 9;

    const SHARE_CARD_MAX_CHARS = 900;

    const shareCardLeading = (px) =>
        px >= 25 ? 1.60 : px >= 21 ? 1.70 : px >= 18 ? 1.78 : 1.86;

    const SHARE_CARD_DARK_CLASSES = ['theme-night', 'theme-dark', 'theme-black'];
    const SHARE_CARD_SEPIA_CLASSES = ['theme-sepia'];
    const readerCardTheme = () => {
        const c = document.body.classList;
        if (SHARE_CARD_DARK_CLASSES.some(k => c.contains(k))) return 'dark';
        if (SHARE_CARD_SEPIA_CLASSES.some(k => c.contains(k))) return 'sepia';

        if (document.documentElement.getAttribute('data-theme') === 'dark') return 'dark';
        return 'light';
    };

    const SHARE_CARD_THEMES = [
        ['light', 'روشن'], ['sepia', 'کاغذی'], ['dark', 'تیره'],
        ['gold', 'طلایی'], ['rose', 'گلبهی'], ['sky', 'آبی']
    ];
    const paintShareSwatches = (wrapper) => {
        let row = document.getElementById('share-card-swatches');
        if (!row) {
            const anchor = document.getElementById('copy-card-image-btn');
            if (!anchor || !anchor.parentNode) return;
            row = document.createElement('div');
            row.id = 'share-card-swatches';
            row.className = 'share-card-swatches';
            row.setAttribute('role', 'group');
            row.setAttribute('aria-label', 'رنگ کارت');
            const probe = document.createElement('div');
            probe.className = 'share-card-export-wrapper';
            probe.style.cssText = 'position:absolute;visibility:hidden;pointer-events:none';
            document.body.appendChild(probe);
            row.innerHTML = SHARE_CARD_THEMES.map(([key, name]) => {
                probe.dataset.cardTheme = key;
                const cs = getComputedStyle(probe);
                const frame = cs.getPropertyValue('--card-frame').trim();
                const bg = cs.getPropertyValue('--card-bg').trim();
                return `<button type="button" class="share-card-swatch" data-card-theme="${key}"
                    style="--sw-frame:${frame};--sw-bg:${bg}" aria-label="${name}" title="${name}" aria-pressed="false"></button>`;
            }).join('');
            probe.remove();
            anchor.parentNode.insertBefore(row, anchor);
            row.addEventListener('click', (e) => {
                const b = e.target.closest('[data-card-theme]');
                if (!b) return;
                e.stopPropagation();
                const w = document.getElementById('share-card-export-wrapper');
                if (!w) return;
                w.dataset.cardTheme = b.getAttribute('data-card-theme');
                paintShareSwatches(w);
            });
        }
        const current = wrapper.dataset.cardTheme;

        const box = wrapper.closest('.share-card-box');
        if (box) box.dataset.cardTheme = current;
        row.querySelectorAll('[data-card-theme]').forEach((b) => {
            const on = b.getAttribute('data-card-theme') === current;
            b.classList.toggle('is-on', on);
            b.setAttribute('aria-pressed', on ? 'true' : 'false');
        });
    };

    const scaleShareCardText = async () => {
        if (!shareTargetText) return;
        const textContainer = document.querySelector('.share-card-text-container');
        if (!textContainer) return;

        try { await document.fonts.ready; } catch (e) {  }

        const put = (px) => {
            shareTargetText.style.fontSize = `${px}px`;
            shareTargetText.style.lineHeight = String(shareCardLeading(px));
        };

        const containerStyle = getComputedStyle(textContainer);
        const avail = textContainer.clientHeight
            - parseFloat(containerStyle.paddingTop)
            - parseFloat(containerStyle.paddingBottom);
        const overflows = () => shareTargetText.scrollHeight > avail + 0.5;

        let px = SHARE_CARD_MAX_PX;
        put(px);

        while (overflows() && px > SHARE_CARD_MIN_PX) { px -= 0.5; put(px); }

        while (overflows() && px > SHARE_CARD_FLOOR_PX) { px -= 0.5; put(px); }

        let lead = shareCardLeading(px);
        while (overflows() && lead > 1.4) {
            lead -= 0.03;
            shareTargetText.style.lineHeight = String(lead);
        }

        while (overflows() && px > SHARE_CARD_HARD_MIN_PX) { px -= 0.5; put(px); }

        let lastLead = shareCardLeading(px);
        while (overflows() && lastLead > 1.2) {
            lastLead -= 0.03;
            shareTargetText.style.lineHeight = String(lastLead);
        }

        const canvasBox = textContainer.closest('.share-card-canvas');
        const band = canvasBox ? canvasBox.querySelector('.share-card-bar') : null;
        const bandAuthor = band ? band.querySelector('.share-bar-author') : null;
        const bandTitle = band ? band.querySelector('.share-bar-title') : null;
        if (canvasBox && bandAuthor && bandTitle) {
            bandAuthor.style.fontSize = '';
            bandAuthor.style.lineHeight = '';
            bandTitle.style.fontSize = '';
            bandTitle.style.lineHeight = '';
            const bandOverflows = () =>
                canvasBox.scrollHeight > canvasBox.clientHeight + 0.5;
            if (bandOverflows()) {
                let bandPx = 13;
                const putBand = (p) => {
                    bandAuthor.style.fontSize = `${p}px`;
                    bandAuthor.style.lineHeight = '1.3';
                    bandTitle.style.fontSize = `${p - 0.5}px`;
                    bandTitle.style.lineHeight = '1.3';
                };
                let guard = 0;
                while (bandOverflows() && bandPx > 8 && guard < 30) {
                    bandPx -= 0.5;
                    putBand(bandPx);
                    guard++;
                }
            }
        }
    };

    window.openShareCardFromSelection = () => {
        if (!shareCardModal) return;

        const range = activeSelectionRange;
        if (!range || range.collapsed) return;
        const clonedSelection = range.cloneContents();
        const tempDiv = document.createElement('div');
        tempDiv.appendChild(clonedSelection);
        const footnotes = tempDiv.querySelectorAll('.fn-ref, .fn-back, sup');
        footnotes.forEach(fn => fn.remove());

        const KEEP_TAGS = { STRONG: 'strong', B: 'strong', EM: 'em', I: 'em' };
        const BLOCK_TAGS = { P: 1, DIV: 1, BLOCKQUOTE: 1, LI: 1, H1: 1, H2: 1, H3: 1, H4: 1, BR: 1 };
        const lines = [];
        let line = '';
        const flush = () => { if (line.trim()) lines.push(line.trim()); line = ''; };
        const escapeText = (t) => t.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
        const walk = (node, wrapper) => {
            if (node.nodeType === Node.TEXT_NODE) {
                const t = escapeText(node.nodeValue).replace(/\s+/g, ' ');
                line += wrapper ? `<${wrapper}>${t}</${wrapper}>` : t;
                return;
            }
            if (node.nodeType !== Node.ELEMENT_NODE) return;
            if (BLOCK_TAGS[node.tagName]) flush();
            const tag = KEEP_TAGS[node.tagName] || wrapper;
            node.childNodes.forEach(child => walk(child, tag));
            if (BLOCK_TAGS[node.tagName]) flush();
        };
        tempDiv.childNodes.forEach(child => walk(child, null));
        flush();

        const paragraphs = lines;
        const totalLength = paragraphs.join(' ').replace(/<[^>]+>/g, '').length;
        if (totalLength > SHARE_CARD_MAX_CHARS) {
            if (typeof showReadingToast === 'function') {
                showReadingToast('لطفاً متن کوتاه‌تری انتخاب کنید.', 3000);
            }
            return;
        }
        if (shareTargetText) {
            shareTargetText.innerHTML = paragraphs.map(p => `<span class="q-line">${p}</span>`).join('');
        }

        const exportWrapper = document.getElementById('share-card-export-wrapper');

        if (exportWrapper) {
            exportWrapper.dataset.cardTheme = readerCardTheme();
            paintShareSwatches(exportWrapper);
        }

        shareCardModal.style.display = 'flex';
        lockEreaderBackground();

        const scaler = document.querySelector('.share-card-scaler');
        if (scaler && exportWrapper) {
            exportWrapper.style.transform = `scale(${scaler.clientWidth / SHARE_CARD_W})`;
        }
        requestAnimationFrame(() => {
            shareCardModal.classList.add('active');
            shareCardModal.setAttribute('aria-hidden', 'false');
            scaleShareCardText();
        });
    };

    if (closeShareBtn) {
        closeShareBtn.addEventListener('click', (e) => {
            e.stopPropagation();
            shareCardModal.classList.remove('active');
            unlockEreaderBackground();
            setTimeout(() => { shareCardModal.style.display = 'none'; }, 300);
            clearReaderSelection();
        });
    }

    let cachedFontEmbedCSS = {};
    const getReaderFontEmbedCSS = async (fontKey) => {
        if (cachedFontEmbedCSS[fontKey]) return cachedFontEmbedCSS[fontKey];
        const basePath = window.ASB_BASE_PATH || '/';
        const toBase64 = async (url) => {
            const res = await fetch(url);
            const buf = await res.arrayBuffer();
            let binary = '';
            const bytes = new Uint8Array(buf);
            for (let i = 0; i < bytes.byteLength; i++) binary += String.fromCharCode(bytes[i]);
            return btoa(binary);
        };
        const FONT_FILES = {

            card: [
                { family: 'Arad', weight: '100 900', file: 'Arad-VF.woff2' }
            ],
            vazirmatn: [
                { family: 'Vazirmatn', weight: 500, file: 'Vazirmatn-Medium.woff2' },
                { family: 'Vazirmatn', weight: 700, file: 'Vazirmatn-Bold.woff2' }
            ],
            arad: [
                { family: 'Arad', weight: '100 900', file: 'Arad-VF.woff2' }
            ],
            lotus: [
                { family: 'Lotus', weight: 400, file: 'IRLotus.woff2' },
                { family: 'Lotus', weight: 700, file: 'IRLotusBold.woff2' }
            ],
            nazanin: [
                { family: 'Nazanin', weight: 400, file: 'IRNazanin.woff2' },
                { family: 'Nazanin', weight: 700, file: 'IRNazaninBold.woff2' }
            ]
        };
        const chosenEntries = FONT_FILES[fontKey] || FONT_FILES.vazirmatn;
        const entries = (fontKey === 'vazirmatn' || fontKey === 'card') ? chosenEntries : [...FONT_FILES.vazirmatn, ...chosenEntries];
        const b64Results = await Promise.all(entries.map(e => toBase64(`${basePath}fonts/webfonts/${e.file}`)));
        const css = entries.map((e, i) => `
        @font-face { font-family: '${e.family}'; font-weight: ${e.weight}; src: url(data:font/woff2;base64,${b64Results[i]}) format('woff2'); }
    `).join('\n');
        cachedFontEmbedCSS[fontKey] = css;
        return css;
    };

    const SHARE_LOGO_PATH = 'M378 172.1c-46.5 5.2-97.7 22.5-133.7 45.2-4.6 2.8-8.3 5.4-8.3 5.7s2.2 1.6 4.8 3.1c5.2 2.8 38.5 21.9 39.1 22.5.2.1-1.5 4.5-3.7 9.6-8.7 20.4-13.7 42.7-14.8 66.9-1.1 23.8 1.4 41.8 11.1 80.9 10.2 41.1 14.8 70.3 16.4 105.3 1.2 24.4 1.8 26 12.9 34.8 17.5 14 27.9 19.5 34.5 18.5 7.4-1.2 35.7-20.4 40.4-27.4 3-4.6 4.3-11.6 4.3-23.7 0-27.1 6-45.4 19.5-59.1 5.9-6.1 8.9-8.1 19.4-13.4 20.1-10 27.7-19.9 32.3-41.6 4.3-21.1 0-55.1-9.4-73.7-3.5-7-1.1-5 4.9 4 11.5 17.1 17.2 29.7 21.4 46.4 2 8 2.3 11.9 2.3 25.9 0 17.5-1.3 24.8-8 46.9-7.9 25.9-25.5 56.6-56.5 98.1-37.2 50-56.3 85.3-69.2 128-9.1 29.9-12 51.7-12.1 91l-.1 29.5 2.8 5.7c3.4 6.9 9.2 12 16.2 14.2 4.6 1.5 24.2 1.6 219 1.4l214-.3 5.1-2.7c5.3-2.8 10.1-7.6 13.1-13.1 1.6-2.9 1.8-6.4 1.7-34.7-.1-41.1-2.5-72.6-8.5-113.9-3.7-25.1-11.5-65.5-13.6-69.8-2.7-5.7-6.6-6.7-23.3-5.9-56.7 2.6-120.5 17.1-175.2 40-45.9 19.1-89.6 46.2-126.7 78.2-17.6 15.3-19.3 16.5-9.6 6.5 11.3-11.6 28.3-26.9 43.1-38.7C551 608.5 644.1 570.5 744.5 556c17.2-2.5 20.2-3.2 21.8-5.1.9-1.2 1.7-3 1.7-4 0-2.6-9.5-31.1-18.1-54-50.2-135-106.9-218-185.3-271.4-43.2-29.4-85.2-44.8-135.1-49.5-12.7-1.2-40.6-1.1-51.5.1';
    const SHARE_QUOTE_PATH = 'm248-240 94-162q-5 1-11 1.5t-11 .5q-66 0-113-47t-47-113q0-66 47-113t113-47q66 0 113 47t47 113q0 21-5.5 41T458-480L320-240h-72Zm360 0 94-162q-5 1-11 1.5t-11 .5q-66 0-113-47t-47-113q0-66 47-113t113-47q66 0 113 47t47 113q0 21-5.5 41T818-480L680-240h-72Z';

    let aradCanvasFontPromise = null;
    const loadAradForCanvas = () => {
        if (!aradCanvasFontPromise) {
            aradCanvasFontPromise = (async () => {
                const basePath = window.ASB_BASE_PATH || '/';
                const res = await fetch(`${basePath}fonts/webfonts/Arad-VF.woff2`);
                if (!res.ok) throw new Error('Arad font could not be fetched');
                const buf = await res.arrayBuffer();
                const face = new FontFace('Arad', buf);
                await face.load();
                document.fonts.add(face);
            })();
        }
        return aradCanvasFontPromise;
    };

    const renderShareCardBlob = () => new Promise((resolve, reject) => {
        try {
            const scale = SHARE_CARD_EXPORT_SCALE;
            const cnv = document.createElement('canvas');
            cnv.width = SHARE_CARD_W * scale;
            cnv.height = SHARE_CARD_H * scale;
            const ctx = cnv.getContext('2d');
            ctx.scale(scale, scale);
            ctx.direction = 'rtl';

            const wrapperEl = document.getElementById('share-card-export-wrapper');
            const cs = wrapperEl ? getComputedStyle(wrapperEl) : null;
            const themeVar = (name, fallback) => {
                const val = cs ? (cs.getPropertyValue(name) || '').trim() : '';
                return val || fallback;
            };
            const colFrame = themeVar('--card-frame', '#E8E2D4');
            const colBg = themeVar('--card-bg', '#FCFAF5');
            const colInk = themeVar('--card-ink', '#1B1915');
            const colMuted = themeVar('--card-muted', '#787168');
            const colBand = themeVar('--card-band', '#F1ECE1');
            const colRule = themeVar('--card-rule', 'rgba(27, 25, 21, .13)');

            const colMark = themeVar('--card-mark', '');

            let paras = Array.from(shareTargetText.querySelectorAll('.q-line'))
                .map(el => (el.textContent || '').replace(/\s+/g, ' ').trim())
                .filter(Boolean);
            if (!paras.length) {
                paras = (shareTargetText.textContent || '').split('\n').map(s => s.trim()).filter(Boolean);
            }

            const bandAuthorText = ((document.querySelector('.share-card-bar .share-bar-author') || {}).textContent || '').trim();
            const bandTitleText = ((document.querySelector('.share-card-bar .share-bar-title') || {}).textContent || '').trim();

            const roundRect = (x, y, w, h, r) => {
                const p = new Path2D();
                p.moveTo(x + r, y);
                p.arcTo(x + w, y, x + w, y + h, r);
                p.arcTo(x + w, y + h, x, y + h, r);
                p.arcTo(x, y + h, x, y, r);
                p.arcTo(x, y, x + w, y, r);
                p.closePath();
                return p;
            };
            const wrapWords = (textList, fontSpec, maxW) => {

                const list = Array.isArray(textList) ? textList : [textList];
                ctx.font = fontSpec;
                const out = [];
                for (const para of list) {
                    const t = (para || '').trim();
                    if (!t) continue;
                    let cur = '';
                    for (const w of t.split(' ')) {
                        if (!w) continue;
                        const cand = cur ? cur + ' ' + w : w;
                        if (!cur || ctx.measureText(cand).width <= maxW) cur = cand;
                        else { out.push(cur); cur = w; }
                    }
                    out.push(cur || ' ');
                }
                return out;
            };

            const bandW = SHARE_CARD_W - 26;
            const bandTextW = bandW - 44;
            let authorPx = 13, titlePx = 12.5;
            const bandHeights = () => {
                const aLines = wrapWords(bandAuthorText, `600 ${authorPx}px Arad`, bandTextW);
                const tLines = wrapWords(bandTitleText, `400 ${titlePx}px Arad`, bandTextW);
                return {
                    aLines, tLines,
                    h: 1 + 11 + aLines.length * authorPx * 1.35 + 5 + 1 + 5
                        + tLines.length * titlePx * 1.35 + 13
                };
            };
            let band = bandHeights();
            while (band.h > 492 && authorPx > 8) {
                authorPx -= 0.5;
                titlePx -= 0.5;
                band = bandHeights();
            }
            const bandTop = 548 - band.h;

            const quoteTop = 97;
            const availH = (bandTop - 24) - quoteTop;
            const quoteCount = (s, ld) => wrapWords(paras, `400 ${s}px Arad`, 328).length * s * ld;
            let px = SHARE_CARD_MAX_PX;
            while (quoteCount(px, shareCardLeading(px)) > availH && px > SHARE_CARD_MIN_PX) px -= 0.5;
            while (quoteCount(px, shareCardLeading(px)) > availH && px > SHARE_CARD_FLOOR_PX) px -= 0.5;
            let lead = shareCardLeading(px);
            while (quoteCount(px, lead) > availH && lead > 1.4) lead -= 0.03;
            while (quoteCount(px, lead) > availH && px > SHARE_CARD_HARD_MIN_PX) px -= 0.5;
            while (quoteCount(px, lead) > availH && lead > 1.2) lead -= 0.03;
            const qLines = wrapWords(paras, `400 ${px}px Arad`, 328);
            const qBoxH = px * lead;
            let qy = quoteTop + Math.max(0, (availH - qLines.length * qBoxH) / 2);

            ctx.fillStyle = colFrame;
            ctx.fillRect(0, 0, SHARE_CARD_W, SHARE_CARD_H);
            const cardPath = roundRect(12, 12, SHARE_CARD_W - 24, SHARE_CARD_H - 24, 12);
            ctx.save();
            ctx.clip(cardPath);
            ctx.fillStyle = colBg;
            ctx.fillRect(12, 12, SHARE_CARD_W - 24, SHARE_CARD_H - 24);
            ctx.fillStyle = colBand;
            ctx.fillRect(13, bandTop, bandW, SHARE_CARD_H - 12 - bandTop);
            ctx.fillStyle = colRule;
            ctx.fillRect(13, bandTop, bandW, 1);
            ctx.restore();
            ctx.strokeStyle = colRule;
            ctx.lineWidth = 1;
            ctx.stroke(cardPath);

            ctx.fillStyle = colMark || colInk;
            ctx.save();
            ctx.translate(35, 33);
            ctx.scale(40 / 1024, 40 / 1024);
            ctx.fill(new Path2D(SHARE_LOGO_PATH));
            ctx.restore();
            ctx.fillStyle = colMark || colInk;
            ctx.save();
            ctx.translate(325, 27);
            ctx.scale(40 / 960, 40 / 960);
            ctx.translate(0, 960);
            ctx.fill(new Path2D(SHARE_QUOTE_PATH));
            ctx.restore();

            ctx.fillStyle = colInk;
            ctx.font = `400 ${px}px Arad`;
            ctx.textAlign = 'right';
            ctx.textBaseline = 'middle';
            for (const lineText of qLines) {
                ctx.fillText(lineText, 365, qy + qBoxH / 2);
                qy += qBoxH;
            }

            const bandCX = 13 + bandW / 2;
            let by = bandTop + 1 + 11;
            ctx.textAlign = 'center';
            ctx.fillStyle = colInk;
            ctx.font = `600 ${authorPx}px Arad`;
            const aBoxH = authorPx * 1.35;
            for (const lineText of band.aLines) {
                ctx.fillText(lineText, bandCX, by + aBoxH / 2);
                by += aBoxH;
            }
            by += 5;
            ctx.save();
            ctx.globalAlpha = colMark ? 1 : 0.55;
            ctx.fillStyle = colMark || colMuted;
            ctx.fillRect(bandCX - 23, by, 46, colMark ? 2 : 1);
            ctx.restore();
            by += 1 + 5;
            ctx.fillStyle = colMuted;
            ctx.font = `400 ${titlePx}px Arad`;
            const tBoxH = titlePx * 1.35;
            for (const lineText of band.tLines) {
                ctx.fillText(lineText, bandCX, by + tBoxH / 2);
                by += tBoxH;
            }

            cnv.toBlob(b => (b ? resolve(b) : reject(new Error('Blob generation failed'))), 'image/png');
        } catch (err) {
            reject(err);
        }
    });

    if (copyImageBtn) {
        copyImageBtn.addEventListener('click', async (e) => {
            e.stopPropagation();
            const modalBox = document.querySelector('.share-card-box');
            const originalText = copyImageBtn.innerText;

            const cover = document.createElement('div');
            cover.style.position = 'absolute';
            cover.style.inset = '0';
            cover.style.backgroundColor = 'var(--bg-surface)';
            cover.style.zIndex = '1000';
            cover.style.borderRadius = '20px';
            cover.style.display = 'flex';
            cover.style.alignItems = 'center';
            cover.style.justifyContent = 'center';
            cover.style.color = 'var(--text-primary)';
            cover.style.fontWeight = 'bold';
            cover.innerText = 'در حال آماده‌سازی...';
            modalBox.appendChild(cover);
            cover.innerText = 'در حال پردازش تصویر...';

            try {
                await loadAradForCanvas();
                try { await document.fonts.ready; } catch (fontErr) {  }
                await scaleShareCardText();

                const blob = await renderShareCardBlob();
                if (!blob) throw new Error('Blob generation failed');

                const file = new File([blob], 'asb-quote.png', { type: 'image/png' });

                const shareMeta = document.getElementById('work-meta');
                const shareTitle = shareMeta ? (shareMeta.dataset.title || '').trim() : '';
                const shareAuthor = shareMeta ? (shareMeta.dataset.author || '').trim() : '';
                const shareTranslator = shareMeta ? (shareMeta.dataset.translator || '').trim() : '';
                const shareEditor = shareMeta ? (shareMeta.dataset.editor || '').trim() : '';
                const sharePremium = shareMeta ? shareMeta.dataset.premium === '1' : false;

                const shareUpcoming = shareMeta ? shareMeta.dataset.upcoming === '1' : false;

                let readLine;
                if (shareUpcoming) {
                    readLine = 'در نشر اسب بخوانید:';
                } else if (sharePremium) {
                    readLine = 'بخشی از این اثر را در نشر اسب رایگان بخوانید:';
                } else {
                    readLine = 'در نشر اسب رایگان بخوانید:';
                }
                const captionParts = [];
                const headline = shareAuthor
                    ? `گزیده‌ای از «${shareTitle}» نوشته‌ی ${shareAuthor}`
                    : `گزیده‌ای از «${shareTitle}»`;
                if (shareTitle) captionParts.push(headline);
                const creditParts = [];
                if (shareTranslator) creditParts.push(`ترجمه‌ی ${shareTranslator}`);
                if (shareEditor) creditParts.push(`ویراسته‌ی ${shareEditor}`);
                if (creditParts.length) captionParts.push(creditParts.join(' | '));
                captionParts.push(readLine);

                const shareCaption = captionParts.join('\n▪\n')
                    + '\n' + window.location.origin + window.location.pathname;
                const isMobileDevice = /Android|webOS|iPhone|iPad|iPod|BlackBerry|IEMobile|Opera Mini/i.test(navigator.userAgent);

                const plugins = window.Capacitor && window.Capacitor.Plugins;
                const appShare = plugins && plugins.AsbApp && typeof plugins.AsbApp.shareImage === 'function' ? plugins.AsbApp : null;
                if (appShare) {
                    try {
                        const data = await new Promise((res, rej) => {
                            const reader = new FileReader();
                            reader.onload = () => res(String(reader.result).split(',')[1] || '');
                            reader.onerror = () => rej(reader.error);
                            reader.readAsDataURL(blob);
                        });
                        await appShare.shareImage({ data, name: 'asb-quote.png', text: shareCaption, title: 'نشر اسب' });
                        showSuccess('منوی اشتراک‌گذاری باز شد!');
                    } catch (shareError) {
                        await fallbackToClipboard(blob);
                    }
                } else if (isMobileDevice && navigator.canShare && navigator.canShare({ files: [file] })) {
                    try {
                        await navigator.share({
                            files: [file], title: 'نشر اسب', text: shareCaption
                        });
                        showSuccess('منوی اشتراک‌گذاری باز شد!');
                    } catch (shareError) {
                        await fallbackToClipboard(blob);
                    }
                } else {
                    await fallbackToClipboard(blob);
                }
            } catch (err) {
                console.error('Share Error:', err);
                showError('خطا در پردازش تصویر.');
            } finally {
                cover.remove();
            }

            async function fallbackToClipboard(imageBlob) {
                try {
                    const item = new ClipboardItem({ 'image/png': imageBlob });
                    await navigator.clipboard.write([item]);
                    showSuccess('تصویر در حافظه ذخیره شد!');
                } catch (clipboardErr) {
                    showError('تصویر کپی نشد؛ لطفاً دوباره تلاش کنید.');
                }
            }
            function showSuccess(msg) {
                copyImageBtn.innerText = msg;
                copyImageBtn.style.backgroundColor = '#2E7D32';
                copyImageBtn.style.color = '#FFF';
                resetButton();
            }
            function showError(msg) {
                copyImageBtn.innerText = msg;
                copyImageBtn.style.backgroundColor = '#D32F2F';
                copyImageBtn.style.color = '#FFF';
                resetButton();
            }
            function resetButton() {
                setTimeout(() => {
                    copyImageBtn.innerText = originalText;
                    copyImageBtn.style.backgroundColor = '';
                    copyImageBtn.style.color = '';
                    copyImageBtn.style.opacity = '1';
                    copyImageBtn.style.pointerEvents = 'auto';
                }, 3000);
            }
        });
    }

    window.addEventListener('resize', () => {
        if (!shareCardModal || shareCardModal.style.display !== 'flex') return;
        const scaler = document.querySelector('.share-card-scaler');
        const exportWrapper = document.getElementById('share-card-export-wrapper');
        if (scaler && exportWrapper) {
            exportWrapper.style.transform = `scale(${scaler.clientWidth / SHARE_CARD_W})`;
        }
        scaleShareCardText();
    });

    const notesPanelBtn = document.getElementById('ereader-notes-btn');
    const notesPanelMenu = document.getElementById('ereader-notes-dropdown');
    const notesPanelBody = document.getElementById('ereader-annotations-body');
    const readerSearchBtn = document.getElementById('ereader-search-btn');
    const readerSearchMenu = document.getElementById('ereader-search-dropdown');
    const readerSearchInput = document.getElementById('ereader-search-input');
    const readerSearchResults = document.getElementById('ereader-search-results');

    const escapePanel = (str) => String(str || '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));

    const SEARCH_SKIP = 'sup, .footnote-ref, .fn-ref';
    const rangeInParagraph = (p, start, length) => {
        const walker = document.createTreeWalker(p, NodeFilter.SHOW_TEXT, {
            acceptNode: (n) => (n.parentElement && n.parentElement.closest(SEARCH_SKIP)
                ? NodeFilter.FILTER_REJECT : NodeFilter.FILTER_ACCEPT)
        });
        const end = start + length;
        let pos = 0, sNode = null, sOff = 0, eNode = null, eOff = 0;
        while (walker.nextNode()) {
            const n = walker.currentNode;
            const len = n.nodeValue.length;
            if (!sNode && start < pos + len) { sNode = n; sOff = start - pos; }
            if (sNode && end <= pos + len) { eNode = n; eOff = end - pos; break; }
            pos += len;
        }
        if (!sNode || !eNode) return null;
        const r = document.createRange();
        r.setStart(sNode, sOff);
        r.setEnd(eNode, eOff);
        return r;
    };

    const rangeOfMarks = (hlId) => {
        const marks = document.querySelectorAll(`mark[data-hl-id="${CSS.escape(hlId)}"]`);
        if (!marks.length) return null;
        const r = document.createRange();
        r.setStartBefore(marks[0]);
        r.setEndAfter(marks[marks.length - 1]);
        return r;
    };

    let flashTimer = null;
    const flashRange = (range, targetEl) => {
        if (range && window.Highlight && window.CSS && CSS.highlights) {
            clearTimeout(flashTimer);
            CSS.highlights.set('asb-jump', new window.Highlight(range));
            flashTimer = setTimeout(() => CSS.highlights.delete('asb-jump'), 2200);
            return;
        }
        targetEl.style.transition = 'background-color 0.8s ease';
        targetEl.style.backgroundColor = 'rgba(212, 154, 0, 0.25)';
        setTimeout(() => { targetEl.style.backgroundColor = 'transparent'; }, 2000);
    };

    const jumpToParagraph = (id, where) => {
        if (!id || !eReaderContainer) return;
        closeAllBarMenus();

        let attempts = 0;
        const moveThere = () => {
            const targetEl = document.getElementById(id);

            if (!targetEl) {
                if (attempts < 12) {
                    attempts++;
                    if (typeof window.loadNextChunk === 'function' && !window.hasReachedEnd) window.loadNextChunk();
                    setTimeout(moveThere, 350);
                }
                return;
            }

            requestAnimationFrame(() => {
                let range = null;
                try {
                    if (where && where.hlId) range = rangeOfMarks(where.hlId);
                    else if (where && where.length) range = rangeInParagraph(targetEl, where.start, where.length);
                } catch (e) { range = null; }

                const scrollerBox = eReaderContainer.getBoundingClientRect();
                let top;
                if (range) {

                    const box = range.getBoundingClientRect();
                    top = eReaderContainer.scrollTop + (box.top - scrollerBox.top) - eReaderContainer.clientHeight / 3;
                } else {
                    const targetBox = targetEl.getBoundingClientRect();
                    top = eReaderContainer.scrollTop + (targetBox.top - scrollerBox.top) - 40;
                }
                eReaderContainer.scrollTo({ top: Math.max(0, top), behavior: 'smooth' });
                flashRange(range, targetEl);
            });
        };

        setTimeout(moveThere, 200);
    };

    const spaceAfterQuote = (t) => String(t || '').replace(/»(?=[^\s»،؛:.!؟?)\]])/g, '» ');

    let activeAnnotationTab = 'highlights';

    const renderAnnotationsPanel = () => {
        if (!notesPanelBody) return;
        let saved = [];
        try { saved = JSON.parse(safeGetStorage(highlightsKey) || '[]'); } catch (e) { saved = []; }

        const allP = Array.from(document.querySelectorAll('[id^="p-"]')).map(p => p.id);
        saved.sort((a, b) => allP.indexOf(a.paragraphId) - allP.indexOf(b.paragraphId));

        let html = '';

        if (activeAnnotationTab === 'bookmarks') {
            const list = getBookmarks();
            html = list.length
                ? list.map(b => `
                        <div class="annotation-item bookmark-item" data-target="${b.id}">
                            <button class="annotation-remove" data-kind="bookmark" data-id="${b.id}" aria-label="حذف نشان">
                                <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.5" stroke-linecap="round"><line x1="18" y1="6" x2="6" y2="18"></line><line x1="6" y1="6" x2="18" y2="18"></line></svg>
                            </button>
                            <div class="annotation-quote">${escapePanel(b.text)}…</div>
                        </div>`).join('')
                : '<p class="annotations-empty">هنوز نشانی نگذاشته‌اید.</p>';
        } else {
            const wantNote = activeAnnotationTab === 'notes';
            const items = saved.filter(i => !!i.isNote === wantNote);
            html = items.length
                ? items.map(item => `
                        <div class="annotation-item" data-target="${item.paragraphId}" data-hl="${escapePanel(item.id)}">
                            <button class="annotation-remove" data-kind="${wantNote ? 'note' : 'highlight'}" data-id="${item.id}" aria-label="حذف">
                                <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.5" stroke-linecap="round"><line x1="18" y1="6" x2="6" y2="18"></line><line x1="6" y1="6" x2="18" y2="18"></line></svg>
                            </button>
                            <div class="annotation-quote hl-${item.color}">${escapePanel(spaceAfterQuote(item.text))}</div>
                            ${wantNote && item.noteData ? `<div class="annotation-note">${escapePanel(unescapeNote(item.noteData))}</div>` : ''}
                        </div>`).join('')
                : `<p class="annotations-empty">${wantNote ? 'هنوز یادداشتی نگذاشته‌اید.' : 'هنوز چیزی برجسته نکرده‌اید.'}</p>`;
        }

        notesPanelBody.innerHTML = html;
    };

    document.querySelectorAll('.annotation-tab-btn').forEach(btn => {
        btn.addEventListener('click', (e) => {
            e.stopPropagation();
            document.querySelectorAll('.annotation-tab-btn').forEach(b => b.classList.remove('active'));
            btn.classList.add('active');
            activeAnnotationTab = btn.getAttribute('data-tab');
            renderAnnotationsPanel();
        });
    });

    if (notesPanelBody) {
        notesPanelBody.addEventListener('click', async (e) => {
            const removeBtn = e.target.closest('.annotation-remove');
            if (removeBtn) {
                e.stopPropagation();
                const kind = removeBtn.getAttribute('data-kind');
                const id = removeBtn.getAttribute('data-id');

                if (kind === 'note') {
                    const isConfirmed = await showConfirmModal('آیا از حذف این یادداشت اطمینان دارید؟');

                    syncSheetStage();
                    if (!isConfirmed) return;
                }

                if (kind === 'bookmark') removeBookmark(id);
                else if (kind === 'note') removeNote(id);
                else removeHighlight(id);
                return;
            }
            const item = e.target.closest('.annotation-item');
            if (item) {
                const hlId = item.getAttribute('data-hl');
                jumpToParagraph(item.getAttribute('data-target'), hlId ? { hlId } : null);
            }
        });
    }

    if (notesPanelBtn && notesPanelMenu) {
        notesPanelBtn.addEventListener('click', (e) => {
            e.stopPropagation();
            renderAnnotationsPanel();
            toggleBarMenu(notesPanelMenu);
        });
    }

    const stripHighlightMarks = (hlId) => {
        document.querySelectorAll(`mark[data-hl-id="${hlId}"]`).forEach(m => {
            const parent = m.parentNode;
            if (!parent) return;
            while (m.firstChild) parent.insertBefore(m.firstChild, m);
            m.remove();
            parent.normalize();
        });
    };

    const stripHighlight = (hlId) => {
        const result = forgetHighlight(hlId);
        if (!result || !result.ok) return false;
        stripHighlightMarks(hlId);
        return result;
    };

    const removeHighlight = (hlId) => {
        if (!hlId) return;
        const result = stripHighlight(hlId);
        if (!result) {
            showReadingToast(annotationDeleteFailedText, 3000);
            return;
        }
        renderAnnotationsPanel();
        if (result.localWritten) showReadingToast('برجسته‌سازی برداشته شد.', 1500);
    };

    const removeNote = (hlId) => {
        if (!hlId) return;
        const result = stripHighlight(hlId);
        if (!result) {
            showReadingToast(annotationDeleteFailedText, 3000);
            return;
        }
        closeNoteCard();
        renderAnnotationsPanel();
        if (result.localWritten) showReadingToast('یادداشت حذف شد.', 1500);
    };

    const removeBookmark = (paragraphId) => {
        if (!paragraphId) return;
        if (!window.asbBookmarkSync) {
            showReadingToast(annotationDeleteFailedText, 3000);
            return;
        }

        const result = window.asbBookmarkSync.removeBookmark(paragraphId);
        if (!result || !result.ok) {
            showReadingToast(bookmarkRemoveQueueFailedText, 3000);
            return;
        }

        if (window.asbCloudSync && window.asbCloudSync.pushBookmarks) {
            window.asbCloudSync.pushBookmarks();
        }
        renderAnnotationsPanel();

        const para = document.getElementById(paragraphId);
        if (para) {
            para.classList.add('ribbon-leaving');
            setTimeout(() => {
                para.classList.remove('ribbon-leaving');
                window.paintBookmarks();
            }, 260);
        } else {
            window.paintBookmarks();
        }
        showReadingToast(
            result.localWritten ? 'نشان برداشته شد.' : bookmarkRemovedLocalStaleText,
            result.localWritten ? 1500 : 3000
        );
    };

    const isPuttingSelectionAway = () => {
        const sel = window.getSelection();
        if (sel && sel.toString().trim().length > 0) return true;
        if (window.asbReaderHasSelection && window.asbReaderHasSelection()) return true;
        return !!(window.asbTouchSelection && typeof window.asbTouchSelection.clearedAt === 'function'
            && Date.now() - window.asbTouchSelection.clearedAt() < 300);
    };

    let hadSelectionOnPressDown = false;
    const noteSelectionOnPressDown = () => { hadSelectionOnPressDown = isPuttingSelectionAway(); };

    if (storyBody) {
        storyBody.addEventListener('mousedown', noteSelectionOnPressDown);
        storyBody.addEventListener('touchstart', noteSelectionOnPressDown, { passive: true });

        storyBody.addEventListener('click', (e) => {
            if (e.target.closest('a, sup, button:not(.para-bookmark-btn)')) return;

            const ribbon = e.target.closest('.para-bookmark-btn');
            if (ribbon) {
                e.preventDefault();
                e.stopPropagation();
                const para = ribbon.closest('[id^="p-"]');
                removeBookmark(para ? para.id : null);
                return;
            }

            const mark = e.target.closest('mark.asb-highlight, mark.user-note');
            if (mark) {

                e.stopPropagation();
                const wasHoldingAPassage = hadSelectionOnPressDown || isPuttingSelectionAway();
                hadSelectionOnPressDown = false;
                if (wasHoldingAPassage) return;
                const hlId = mark.getAttribute('data-hl-id');
                if (mark.classList.contains('user-note')) {
                    openNoteCard(hlId);
                } else {
                    closeNoteCard();
                    removeHighlight(hlId);
                }
                return;
            }

            hadSelectionOnPressDown = false;
            closeNoteCard();
        });
    }

    const normalizeForSearch = (str) => String(str || '')
        .replace(/ي/g, 'ی').replace(/ك/g, 'ک').replace(/[آأإ]/g, 'ا')
        .replace(/ة/g, 'ه').replace(/\u200C/g, ' ').toLowerCase();

    const runReaderSearch = () => {
        if (!readerSearchResults) return;
        const rawQuery = readerSearchInput.textContent.trim();
        if (rawQuery.length < 2) {
            readerSearchResults.innerHTML = '<p class="annotations-empty">دست‌کم دو حرف بنویسید.</p>';
            return;
        }
        const query = normalizeForSearch(rawQuery);
        const hits = [];
        Array.from(document.querySelectorAll('[id^="p-"]')).forEach(p => {

            const clone = p.cloneNode(true);
            clone.querySelectorAll('sup, .footnote-ref, .fn-ref').forEach(n => n.remove());
            const original = clone.textContent || '';
            const haystack = normalizeForSearch(original);
            let from = 0;
            while (hits.length < 60) {
                const idx = haystack.indexOf(query, from);
                if (idx === -1) break;
                const start = Math.max(0, idx - 45);
                const end = Math.min(original.length, idx + query.length + 45);
                hits.push({
                    id: p.id,
                    start: idx,
                    length: query.length,
                    before: (start > 0 ? '…' : '') + original.substring(start, idx),
                    match: original.substring(idx, idx + query.length),
                    after: original.substring(idx + query.length, end) + (end < original.length ? '…' : '')
                });
                from = idx + query.length;
            }
        });
        if (!hits.length) {
            readerSearchResults.innerHTML = '<p class="annotations-empty">موردی یافت نشد.</p>';
            return;
        }
        readerSearchResults.innerHTML =
            `<p class="search-result-meta">${typeof toPersianDigits === 'function' ? toPersianDigits(hits.length) : hits.length} مورد پیدا شد</p>` +
            hits.map(h => `
                    <div class="annotation-item" data-target="${h.id}" data-start="${h.start}" data-length="${h.length}">
                        <div class="annotation-quote">${escapePanel(h.before)}<mark class="search-hit">${escapePanel(h.match)}</mark>${escapePanel(h.after)}</div>
                    </div>`).join('');
    };

    if (readerSearchInput) {
        let searchDebounce = null;
        readerSearchInput.addEventListener('input', () => {
            clearTimeout(searchDebounce);
            searchDebounce = setTimeout(runReaderSearch, 250);
        });

        readerSearchInput.addEventListener('keydown', (e) => {
            if (e.key === 'Enter') {
                e.preventDefault();
                clearTimeout(searchDebounce);
                runReaderSearch();
                readerSearchInput.blur();
            }
        });
    }

    if (readerSearchResults) {
        readerSearchResults.addEventListener('click', (e) => {
            const item = e.target.closest('.annotation-item');
            if (item) {
                jumpToParagraph(item.getAttribute('data-target'), {
                    start: Number(item.getAttribute('data-start')) || 0,
                    length: Number(item.getAttribute('data-length')) || 0
                });
            }
        });
    }

    if (readerSearchBtn && readerSearchMenu) {
        readerSearchBtn.addEventListener('click', (e) => {
            e.stopPropagation();
            readerSearchResults.innerHTML = '<p class="annotations-empty">هنوز جست‌وجویی نکرده‌اید.</p>';
            readerSearchInput.textContent = '';
            toggleBarMenu(readerSearchMenu);
            if (readerSearchMenu.classList.contains('active')) {
                setTimeout(() => readerSearchInput.focus(), 60);
            }
        });
    }

    const leadingBtns = document.querySelectorAll('.rt-leading-btn');

    const markLeadingButtons = () => {
        if (!window.asbReadingPrefs) return;
        const current = window.asbReadingPrefs.read().leading;
        leadingBtns.forEach(btn => {
            const value = parseFloat(btn.getAttribute('data-leading'));
            btn.classList.toggle('active-leading', value === current);
        });
    };

    leadingBtns.forEach(btn => {
        btn.addEventListener('click', () => {
            if (!window.asbReadingPrefs) return;
            window.asbReadingPrefs.set({
                leading: parseFloat(btn.getAttribute('data-leading'))
            });
            window.asbReadingPrefs.push();
            markLeadingButtons();
            if (typeof window.updateEreaderPagination === 'function') {
                setTimeout(window.updateEreaderPagination, 60);
            }
        });
    });

    markLeadingButtons();

    document.addEventListener('asb:reading-prefs', markLeadingButtons);

    const tocBtn = document.getElementById('ereader-toc-btn');
    const tocMenu = document.getElementById('ereader-toc-dropdown');
    const tocBody = document.getElementById('ereader-toc-body');

    const buildToc = () => {
        if (!tocBody) return;
        const root = document.getElementById('ereader-fluid-engine') || storyBody;

        const NOT_CONTENT = '.footnote, .sources-container, .story-support-box,'
            + ' .prelaunch, .comments-section, .story-nav, .story-tags-section,'
            + ' .paywall-overlay';
        const headings = Array.from(root.querySelectorAll('h2, h3, h4'))
            .filter(h => !h.closest(NOT_CONTENT));

        if (!headings.length) {
            tocBody.innerHTML = '<p class="annotations-empty">این اثر فهرست ندارد.</p>';
            return;
        }

        let html = headings.map((h, i) => {
            if (!h.id) h.id = `toc-h-${i}`;
            return `<button class="toc-item toc-level-${h.tagName.toLowerCase()}" data-target="${h.id}">${escapePanel(h.textContent.trim())}</button>`;
        }).join('');

        const stillLocked = document.getElementById('paywall-overlay');
        const lockedData = document.getElementById('locked-toc');
        if (stillLocked && lockedData) {
            try {
                const locked = JSON.parse(lockedData.textContent || '[]');
                html += locked.map(h =>
                    `<button class="toc-item toc-level-${h.level} is-locked" data-locked="1">`
                    + `${escapePanel(h.text)}</button>`
                ).join('');
            } catch (e) {  }
        }

        tocBody.innerHTML = html;
    };

    if (tocBody) {
        tocBody.addEventListener('click', (e) => {
            const item = e.target.closest('.toc-item');
            if (!item) return;
            closeAllBarMenus();
            if (!item.dataset.locked) return jumpToParagraph(item.getAttribute('data-target'));
            const wall = document.getElementById('paywall-overlay');
            if (wall) wall.scrollIntoView({ behavior: 'smooth', block: 'center' });
        });
    }

    if (tocBtn && tocMenu) {
        tocBtn.addEventListener('click', (e) => {
            e.stopPropagation();
            buildToc();
            toggleBarMenu(tocMenu);
        });
    }

    const getBookmarks = () => {
        if (!window.asbBookmarkSync) return [];
        return window.asbBookmarkSync.readVisibleBookmarks();
    };

    const BOOKMARK_ANCHOR = '\u2060';

    window.paintBookmarks = () => {
        document.querySelectorAll('.has-bookmark').forEach(el => el.classList.remove('has-bookmark'));
        document.querySelectorAll('.para-bookmark-btn').forEach(btn => {
            const next = btn.nextSibling;
            if (next && next.nodeType === 3 && next.data === BOOKMARK_ANCHOR) next.remove();
            btn.remove();
        });
        getBookmarks().forEach(b => {
            const el = document.getElementById(b.id);
            if (!el) return;
            el.classList.add('has-bookmark');
            const btn = document.createElement('button');
            btn.type = 'button';
            btn.className = 'para-bookmark-btn';
            btn.setAttribute('aria-label', 'برداشتن نشان');
            btn.title = 'برداشتن نشان';
            el.appendChild(btn);
            el.appendChild(document.createTextNode(BOOKMARK_ANCHOR));
        });
    };

    window.toggleBookmarkForSelection = (range) => {
        if (!range) return;
        const node = range.startContainer;
        const el = node.nodeType === 1 ? node : node.parentElement;
        const para = el ? el.closest('[id^="p-"]') : null;
        if (!para) {
            showReadingToast('نشان فقط روی بندهای متن می‌نشیند.', 2000);
            return;
        }
        if (!window.asbBookmarkSync) {
            showReadingToast(annotationDeleteFailedText, 3000);
            return;
        }

        const result = window.asbBookmarkSync.addBookmark({
            id: para.id,
            text: (range.toString() || para.textContent || '').trim().substring(0, 90),
            at: Date.now()
        });
        if (!result || !result.ok) {
            showReadingToast(bookmarkAddFailedText, 3000);
            return;
        }
        if (result.duplicate) {
            showReadingToast('این بخش از قبل نشان دارد.', 2000);
            return;
        }

        if (window.asbCloudSync && window.asbCloudSync.pushBookmarks) {
            window.asbCloudSync.pushBookmarks();
        }
        window.paintBookmarks();
        showReadingToast('نشان‌دار شد.', 1500);
    };

    if (typeof queueMicrotask === 'function') {
        queueMicrotask(() => window.paintBookmarks());
    } else {
        setTimeout(() => window.paintBookmarks(), 0);
    }

    let annotationRefreshPending = false;
    let annotationRefreshPendingPull = false;

    const annotationRefreshBlocked = () => {
        if (noteCard && noteCard.classList.contains('active')) return true;
        if (noteModal && noteModal.classList.contains('active')) return true;
        if (activeSelectionRange && !activeSelectionRange.collapsed) return true;
        if (typeof window.asbReaderHasSelection === 'function' && window.asbReaderHasSelection()) return true;
        return false;
    };

    const repaintAnnotations = () => {
        restoreHighlightsFromStorage();
        if (notesPanelBody) renderAnnotationsPanel();
    };

    const refreshAnnotations = (pull) => {
        if (annotationRefreshBlocked()) {
            annotationRefreshPending = true;
            annotationRefreshPendingPull = annotationRefreshPendingPull || !!pull;
            return;
        }
        annotationRefreshPending = false;
        annotationRefreshPendingPull = false;

        const finish = () => {
            if (annotationRefreshBlocked()) {
                annotationRefreshPending = true;
                annotationRefreshPendingPull = annotationRefreshPendingPull || !!pull;
                return;
            }
            repaintAnnotations();
        };

        if (pull && window.asbCloudSync && window.asbCloudSync.pullHighlights) {
            window.asbCloudSync.pullHighlights().then(finish, finish);
        } else {
            finish();
        }
    };

    resumeDeferredAnnotationRefresh = () => {
        if (!annotationRefreshPending || annotationRefreshBlocked()) return;
        refreshAnnotations(annotationRefreshPendingPull);
    };

    document.addEventListener('selectionchange', () => {
        if (annotationRefreshPending) resumeDeferredAnnotationRefresh();
    });

    if (inlineMode) {

        Promise.resolve().then(() => restoreHighlightsFromStorage());

        const pullInlineAnnotations = (attempt = 0) => {
            try {
                asbAuthClient().then(() => {
                    try {
                        if (window.asbCloudSync && window.asbCloudSync.pullHighlights) {
                            refreshAnnotations(true);
                        }
                    } catch (err) {
                        console.error('Inline annotation pull failed:', err);
                    }
                }).catch(err => {
                    console.error('Inline annotation pull failed:', err);
                });
            } catch (err) {
                if (attempt < 3) {
                    setTimeout(() => pullInlineAnnotations(attempt + 1), 250);
                    return;
                }
                console.error('Inline annotation pull setup failed:', err);
            }
        };
        if (document.readyState === 'loading') {
            document.addEventListener('DOMContentLoaded', pullInlineAnnotations, { once: true });
        } else {
            pullInlineAnnotations();
        }

        Promise.resolve().then(() => {
            if (window.asbCloudSync && window.asbCloudSync.pullBookmarks) {
                window.asbCloudSync.pullBookmarks().then(() => window.paintBookmarks());
            }
        });
    }

    window.addEventListener('storage', (event) => {
        const bookmarkKey = window.asbBookmarkSync
            ? window.asbBookmarkSync.bookmarkStorageKey()
            : null;
        if (bookmarkKey && event.key === bookmarkKey) {
            window.paintBookmarks();
            renderAnnotationsPanel();
            return;
        }
        if (event.key !== highlightsKey) return;
        refreshAnnotations(false);
    });

    window.addEventListener('asb-auth-changed', () => {
        if (!document.body.classList.contains('reading-mode-active') && !inlineMode) return;
        refreshAnnotations(true);
    });

}

(() => {
    if (!ASB_TOUCH_LIKE) return;

    const LONG_PRESS_MS = 380;
    const MOVE_TOLERANCE = 12;
    const HANDLE_REACH = 22;

    const WORD_CHAR = /[\p{L}\p{N}‌‍ً-ْ'’]/u;

    let stream = null;
    let layer = null, startHandle = null, endHandle = null;
    let range = null;
    let dragging = null;
    let pressTimer = null, pressX = 0, pressY = 0;
    let keepThroughRelease = false;
    let rafPending = false;
    let beginAt = 0;
    let clearedAt = 0;

    const strm = () => document.querySelector('.ereader-text-stream');

    const buildLayer = () => {
        if (layer) return;
        layer = document.createElement('div');
        layer.className = 'asb-sel-layer';
        layer.setAttribute('aria-hidden', 'true');
        startHandle = document.createElement('div');
        startHandle.className = 'asb-sel-handle asb-sel-handle-start';
        endHandle = document.createElement('div');
        endHandle.className = 'asb-sel-handle asb-sel-handle-end';
        layer.appendChild(startHandle);
        layer.appendChild(endHandle);
        document.body.appendChild(layer);
        bindHandle(startHandle, 'start');
        bindHandle(endHandle, 'end');
    };

    const caretAt = (x, y) => {
        let node = null, offset = 0;
        if (document.caretPositionFromPoint) {
            const pos = document.caretPositionFromPoint(x, y);
            if (!pos) return null;
            node = pos.offsetNode; offset = pos.offset;
        } else if (document.caretRangeFromPoint) {
            const r = document.caretRangeFromPoint(x, y);
            if (!r) return null;
            node = r.startContainer; offset = r.startOffset;
        } else {
            return null;
        }
        if (!node || node.nodeType !== Node.TEXT_NODE) return null;
        if (!stream || !stream.contains(node)) return null;

        const host = node.parentElement;
        if (host && host.closest('.paywall-overlay, .story-support-box, .story-end-mark')) return null;
        return { node, offset };
    };

    const wordRangeAt = (x, y) => {
        const hit = caretAt(x, y);
        if (!hit) return null;
        const text = hit.node.nodeValue;
        let s = hit.offset, e = hit.offset;
        while (s > 0 && WORD_CHAR.test(text[s - 1])) s--;
        while (e < text.length && WORD_CHAR.test(text[e])) e++;
        if (s === e) {
            while (s > 0 && !WORD_CHAR.test(text[s - 1])) s--;
            e = s;
            while (s > 0 && WORD_CHAR.test(text[s - 1])) s--;
        }
        if (s === e) return null;
        const r = document.createRange();
        try {
            r.setStart(hit.node, s);
            r.setEnd(hit.node, e);
        } catch (err) { return null; }
        return r;
    };

    const draw = () => {
        if (!layer) return;
        layer.querySelectorAll('.asb-sel-rect').forEach(n => n.remove());
        if (!range || range.collapsed) {
            layer.classList.remove('is-active');
            return;
        }
        const rects = Array.from(range.getClientRects())
            .filter(r => r.width > 0.5 && r.height > 0.5);
        if (!rects.length) {
            layer.classList.remove('is-active');
            return;
        }
        const frag = document.createDocumentFragment();
        for (const r of rects) {
            const d = document.createElement('div');
            d.className = 'asb-sel-rect';
            d.style.left = r.left + 'px';
            d.style.top = r.top + 'px';
            d.style.width = r.width + 'px';
            d.style.height = r.height + 'px';
            frag.appendChild(d);
        }
        layer.insertBefore(frag, startHandle);

        const first = rects[0], last = rects[rects.length - 1];
        const container = range.startContainer.parentElement || stream;
        const rtl = getComputedStyle(container).direction === 'rtl';

        const startX = rtl ? first.right : first.left;
        const endX = rtl ? last.left : last.right;
        place(startHandle, startX, first.top, first.height);
        place(endHandle, endX, last.top, last.height);

        const sameLine = Math.abs(first.top - last.top) < 2;
        const tooClose = sameLine && Math.abs(startX - endX) < BEAD_CLEARANCE;
        startHandle.classList.toggle('is-lifted', tooClose);

        layer.classList.add('is-active');

        if (!dragging && window.asbPlaceReaderTooltip) window.asbPlaceReaderTooltip(rects);
    };

    const BEAD_HALF = 10;

    const BEAD_CLEARANCE = 34;

    const place = (el, x, y, lineHeight) => {
        const limit = document.documentElement.clientWidth;
        const clamped = Math.max(BEAD_HALF, Math.min(limit - BEAD_HALF, x));
        el.style.left = clamped + 'px';
        el.style.top = (y - 6) + 'px';
        el.style.setProperty('--asb-line', lineHeight + 'px');
    };

    const redraw = () => {
        if (rafPending) return;
        rafPending = true;
        requestAnimationFrame(() => { rafPending = false; draw(); });
    };

    const publish = () => {
        if (window.asbSetReaderRange) window.asbSetReaderRange(range);
    };

    const clear = () => {
        if (range) clearedAt = Date.now();
        range = null;
        dragging = null;
        keepThroughRelease = false;
        draw();
        if (window.asbSetReaderRange) window.asbSetReaderRange(null);
    };

    const begin = (x, y) => {
        const r = wordRangeAt(x, y);
        if (!r) return;

        keepThroughRelease = true;
        beginAt = Date.now();
        buildLayer();
        range = r;
        draw();
        publish();
        if (navigator.vibrate) { try { navigator.vibrate(12); } catch (e) { } }
    };

    const bindHandle = (el, which) => {
        el.addEventListener('touchstart', (e) => {
            e.preventDefault();
            e.stopPropagation();
            dragging = which;

            if (window.asbHideReaderTooltipWhileDragging) window.asbHideReaderTooltipWhileDragging();
        }, { passive: false });

        el.addEventListener('touchmove', (e) => {
            if (!dragging || !range) return;
            e.preventDefault();
            e.stopPropagation();
            const t = e.touches[0];
            const hit = caretAt(t.clientX, t.clientY - HANDLE_REACH);
            if (!hit) return;
            const next = range.cloneRange();
            try {
                if (dragging === 'start') next.setStart(hit.node, hit.offset);
                else next.setEnd(hit.node, hit.offset);
            } catch (err) { return; }
            if (next.collapsed) {
                const swapped = range.cloneRange();
                try {
                    if (dragging === 'start') {
                        swapped.setStart(range.endContainer, range.endOffset);
                        swapped.setEnd(hit.node, hit.offset);
                    } else {
                        swapped.setStart(hit.node, hit.offset);
                        swapped.setEnd(range.startContainer, range.startOffset);
                    }
                } catch (err2) { return; }
                if (swapped.collapsed) return;
                range = swapped;
                dragging = dragging === 'start' ? 'end' : 'start';
            } else {
                range = next;
            }
            redraw();
        }, { passive: false });

        const release = () => { if (dragging) { dragging = null; publish(); draw(); } };
        el.addEventListener('touchend', release);
        el.addEventListener('touchcancel', release);
    };

    const arm = () => {
        stream = strm();
        if (!stream) return;
        document.body.classList.add('asb-touch-select');

        stream.addEventListener('contextmenu', (e) => e.preventDefault());

        stream.addEventListener('touchstart', (e) => {
            if (e.touches.length !== 1) return;
            const t = e.touches[0];
            pressX = t.clientX; pressY = t.clientY;
            clearTimeout(pressTimer);
            pressTimer = setTimeout(() => begin(pressX, pressY), LONG_PRESS_MS);
        }, { passive: true });

        stream.addEventListener('touchmove', (e) => {
            if (!pressTimer) return;
            const t = e.touches[0];
            if (Math.abs(t.clientX - pressX) > MOVE_TOLERANCE ||
                Math.abs(t.clientY - pressY) > MOVE_TOLERANCE) {
                clearTimeout(pressTimer); pressTimer = null;
            }
        }, { passive: true });

        const stopTimer = () => { clearTimeout(pressTimer); pressTimer = null; };
        stream.addEventListener('touchend', stopTimer, { passive: true });
        stream.addEventListener('touchcancel', stopTimer, { passive: true });

        document.addEventListener('touchend', (e) => {
            if (!range) return;
            if (keepThroughRelease) { keepThroughRelease = false; return; }

            if (Date.now() - beginAt < 350) return;
            if (dragging) return;
            const el = e.target;
            if (el && el.closest && (el.closest('.asb-sel-handle') ||
                el.closest('.text-selection-tooltip') ||
                el.closest('.auth-modal-overlay') ||
                el.closest('.ereader-settings-wrapper') ||
                el.closest('.share-card-box'))) return;
            clear();
        }, { passive: true });

        const scroller = document.querySelector('.content-teaser-scrollable') || window;
        scroller.addEventListener('scroll', redraw, { passive: true });
        window.addEventListener('scroll', redraw, { passive: true });
        window.addEventListener('resize', redraw, { passive: true });
        window.addEventListener('orientationchange', redraw, { passive: true });
    };

    const disarm = () => {
        document.body.classList.remove('asb-touch-select');
        clear();
    };

    window.asbTouchSelection = {
        clear,
        redraw,
        isActive: () => !!(range && !range.collapsed),
        clearedAt: () => clearedAt
    };

    const sync = () => {

        if (ASB_TOUCH_LIKE
            && (document.body.classList.contains('reading-mode-active')
                || document.body.classList.contains('asb-inline-text'))) {
            if (!document.body.classList.contains('asb-touch-select') || strm() !== stream) arm();
        } else if (document.body.classList.contains('asb-touch-select')) {
            disarm();
        }
    };
    new MutationObserver(sync).observe(document.body, { attributes: true, attributeFilter: ['class'] });
    document.addEventListener('DOMContentLoaded', sync);
    sync();
})();

(() => {
    const root = document.documentElement;
    const wrapper = document.getElementById('ereader-fullscreen-wrapper');
    const btn = document.getElementById('ereader-fullscreen-btn');
    if (!wrapper || !btn) return;

    const plugins = window.Capacitor && window.Capacitor.Plugins;
    const app = String(navigator.userAgent || '').indexOf(' AsbApp/') !== -1 && plugins && plugins.AsbApp;
    if (app && typeof app.setImmersive === 'function') {
        let immersive = false;
        const sync = () => {
            const want = document.body.classList.contains('reading-mode-active');
            if (want === immersive) return;
            immersive = want;
            app.setImmersive({ on: want }).catch(() => { });
        };

        let barSent = '';
        const toHex = (rgb) => {
            const m = String(rgb).match(/\d+(\.\d+)?/g);
            if (!m || m.length < 3) return '';
            return '#' + m.slice(0, 3).map((v) => Math.round(Number(v)).toString(16).padStart(2, '0')).join('').toUpperCase();
        };
        const syncBars = (force) => {
            if (typeof app.setBarColor !== 'function') return;
            const reading = document.body.classList.contains('reading-mode-active');
            let colour = '';
            if (reading) {
                const paper = getComputedStyle(document.body).getPropertyValue('--bg-body').trim();
                colour = /^#[0-9a-f]{6}$/i.test(paper) ? paper.toUpperCase() : toHex(getComputedStyle(document.body).backgroundColor);
            }
            if (!force && colour === barSent) return;
            barSent = colour;
            if (!colour) { app.setBarColor({}).catch(() => { }); return; }
            const n = parseInt(colour.slice(1), 16);
            const lum = (0.299 * (n >> 16) + 0.587 * ((n >> 8) & 255) + 0.114 * (n & 255)) / 255;
            app.setBarColor({ color: colour, dark: lum < 0.5 }).catch(() => { });
        };
        new MutationObserver(() => { sync(); syncBars(false); }).observe(document.body, { attributes: true, attributeFilter: ['class'] });
        document.addEventListener('visibilitychange', () => { if (!document.hidden) syncBars(true); });

        window.addEventListener('pagehide', () => {
            if (immersive) { immersive = false; app.setImmersive({ on: false }).catch(() => { }); }
            if (barSent && typeof app.setBarColor === 'function') { barSent = ''; app.setBarColor({}).catch(() => { }); }
        });
        sync();
        syncBars(true);
        return;
    }

    const req = root.requestFullscreen || root.webkitRequestFullscreen;
    const exit = document.exitFullscreen || document.webkitExitFullscreen;
    if (!req || !exit) return;

    wrapper.hidden = false;

    const isFull = () => !!(document.fullscreenElement || document.webkitFullscreenElement);

    const paint = () => {
        const full = isFull();
        const word = full ? 'خروج از تمام‌صفحه' : 'تمام‌صفحه';
        btn.classList.toggle('is-full', full);
        btn.setAttribute('aria-pressed', String(full));
        btn.setAttribute('aria-label', word);
        btn.title = word;
    };

    const goFull = () => {
        try {

            const p = req.call(root, { navigationUI: 'hide' });
            if (p && p.catch) p.catch(() => { });
        } catch (e) { }
    };

    const leaveFull = () => {
        try {
            const p = exit.call(document);
            if (p && p.catch) p.catch(() => { });
        } catch (e) { }
    };

    btn.addEventListener('click', (e) => {

        e.stopPropagation();

        if (isFull()) leaveFull();
        else goFull();
        paint();
    });

    new MutationObserver(() => {
        if (!document.body.classList.contains('reading-mode-active') && isFull()) leaveFull();
    }).observe(document.body, { attributes: true, attributeFilter: ['class'] });

    const onChange = () => {
        paint();
        if (!isFull() && document.body.classList.contains('reading-mode-active')) {
            document.body.classList.remove('controls-hidden');
        }
    };

    document.addEventListener('fullscreenchange', onChange);
    document.addEventListener('webkitfullscreenchange', onChange);

    paint();
})();

(function () {
    var NOT_CONTENT = '.footnote, .sources-container, .story-support-box,'
        + ' .prelaunch, .comments-section, .story-nav, .story-tags-section,'
        + ' .paywall-overlay';
    var LEVELS = { H2: 2, H3: 3, H4: 4 };

    var tocBtn = document.getElementById('ereader-toc-btn');
    var tocMenu = document.getElementById('ereader-toc-dropdown');
    var tocBody = document.getElementById('ereader-toc-body');
    if (!tocBtn || !tocMenu || !tocBody) return;

    var headingsIn = function () {
        var root = document.getElementById('ereader-fluid-engine') || document.querySelector('.story-body');
        if (!root) return [];
        return Array.prototype.slice.call(root.querySelectorAll('h2, h3, h4'))
            .filter(function (heading) { return !heading.closest(NOT_CONTENT); });
    };

    var levelOf = function (heading) {
        return LEVELS[heading.tagName] || 0;
    };

    var itemFor = function (heading) {
        if (!heading || !heading.id) return null;
        var items = tocBody.querySelectorAll('.toc-item[data-target]');
        for (var i = 0; i < items.length; i++) {
            if (items[i].getAttribute('data-target') === heading.id) return items[i];
        }
        return null;
    };

    var clearMarks = function () {
        var items = tocBody.querySelectorAll('.toc-item');
        for (var i = 0; i < items.length; i++) {
            items[i].classList.remove('is-current', 'is-current-parent');
            items[i].removeAttribute('aria-current');
        }
    };

    var centerInBody = function (item) {
        var top = item.offsetTop;
        if (item.offsetParent !== tocBody) top -= tocBody.offsetTop;
        var target = top - (tocBody.clientHeight - item.offsetHeight) / 2;
        var max = Math.max(0, tocBody.scrollHeight - tocBody.clientHeight);
        tocBody.scrollTop = Math.max(0, Math.min(max, target));
    };

    var mark = function () {
        if (!tocMenu.classList.contains('active')) return;
        clearMarks();

        var positionId = typeof window.getReaderPositionId === 'function'
            ? window.getReaderPositionId()
            : null;
        var position = positionId ? document.getElementById(positionId) : null;
        if (!position) return;

        var headings = headingsIn();
        var before = headings.filter(function (heading) {
            return (heading.compareDocumentPosition(position) & 4) !== 0;
        });
        if (!before.length) return;

        var current = before[before.length - 1];
        var currentItem = itemFor(current);
        if (!currentItem) return;

        currentItem.classList.add('is-current');
        currentItem.setAttribute('aria-current', 'true');

        var level = levelOf(current);
        var at = headings.indexOf(current);
        while (level > 2) {
            var parent = null;
            for (var i = at - 1; i >= 0; i--) {
                if (levelOf(headings[i]) && levelOf(headings[i]) < level) {
                    parent = headings[i];
                    break;
                }
            }
            if (!parent) break;
            var parentItem = itemFor(parent);
            if (parentItem) parentItem.classList.add('is-current-parent');
            level = levelOf(parent);
            at = headings.indexOf(parent);
        }

        centerInBody(currentItem);
    };

    window.asbMarkCurrentTocItem = mark;

    tocBtn.addEventListener('click', function () {
        var frame = window.requestAnimationFrame || function (fn) { return setTimeout(fn, 0); };
        frame(mark);
    });
})();

window.asbSupabase = null;
let turnstileWidgetId = null;
let currentAuthEmail = '';
let currentAuthPhone = '';
let currentAuthPhoneRaw = '';
let authLibTries = 0;

const PHONE_LOGIN_ENABLED = window.ASB_PHONE_LOGIN === true;
const EMAIL_OTP_LENGTH = 6;

const PHONE_TAB_NOTICE_TEXT = 'اگر پیش\u200cتر با ایمیل عضو شده\u200cاید، از بخش ایمیل وارد شوید. ورود با شماره\u200cی همراه، حساب کاربری مجزایی می\u200cسازد.';

const PHONE_COPY = {
    emailTab: 'ایمیل',
    emailTabHint: 'تمام کاربران',
    phoneTab: 'شماره\u200cی همراه',
    phoneTabHint: 'فقط ایران',
    phoneTabAria: 'شماره\u200cی همراه، فقط ایران',
    phoneDescription: 'برای ورود یا ثبت\u200cنام شماره\u200cی همراه خود را وارد کنید تا کد تأیید برایتان ارسال شود.',
    phonePlaceholder: 'شماره\u200cی همراه',
    phoneAriaLabel: 'شماره\u200cی همراه',
    phoneEmpty: 'شماره\u200cی همراه خود را وارد کنید.',
    phoneInvalid: 'شماره\u200cی همراه معتبر نیست. لطفاً دوباره بررسی و وارد کنید.',
    phoneCodeSent: 'کد شش\u200cرقمی به {phone} پیامک شد. لطفاً آن را وارد کنید.',
    phoneCodeIncomplete: 'کد شش\u200cرقمی است. لطفاً تمام خانه\u200cها را پُر کنید.',
    phoneBack: 'اصلاح شماره',
    phoneBackAria: 'بازگشت و اصلاح شماره\u200cی همراه',
    resendIdle: 'ارسال دوباره',
    resendCountdown: 'ارسال دوباره تا {seconds} ثانیه\u200cی دیگر',
    resendSending: 'در حال ارسال',
    phoneProviderUnavailable: 'سامانه\u200cی پیامک در دسترس نیست. لطفاً از طریق ایمیل وارد شوید.'
};

const paintPhoneNotice = (text, visible) => {
    const notice = document.getElementById('auth-phone-notice');
    if (!notice) return;
    const value = typeof text === 'string' ? text : '';
    notice.textContent = value;
    if (visible && value !== '') notice.classList.remove('hidden-element');
    else notice.classList.add('hidden-element');
};

const SDK_FAILURE_MSG = 'ارتباط با سرور ورود برقرار نشد. وضعیت اینترنت یا فیلترشکن خود را بررسی و صفحه را تازه کنید.';
const SDK_FAILURE_GRACE_MS = 3000;

const SLOW_MSG = 'بررسی امنیتی به‌دلیل کندی اینترنت کمی بیش‌تر طول می‌کشد؛ لطفاً صبر کنید.';
const FAILED_MSG = 'بررسی امنیتی بارگذاری نشد. لطفاً اتصال اینترنت خود را بررسی و صفحه را تازه کنید.';

const TURNSTILE_SLOW_WAIT_MS = 10000;
const TURNSTILE_FAIL_WAIT_MS = 45000;

const AUTH_CACHE_KEY = 'asb-cached-identity';
const PURGE_FLAG = 'asb_pending_purge';

const PENDING_LOGIN_KEY = 'asb_pending_login';
const PENDING_LOGIN_TTL_MS = { email: 15 * 60 * 1000 };
if (PHONE_LOGIN_ENABLED) PENDING_LOGIN_TTL_MS.phone = PHONE_PENDING_TTL_MS;

const clearPendingLogin = () => {
    try { localStorage.removeItem(PENDING_LOGIN_KEY); } catch (e) { }
};

const readPendingLogin = () => {
    let raw = null;
    try { raw = localStorage.getItem(PENDING_LOGIN_KEY); } catch (e) { return null; }
    if (!raw) return null;
    let parsed = null;
    try { parsed = JSON.parse(raw); } catch (e) { parsed = null; }
    const state = (parsed && typeof parsed === 'object') ? parsed : null;
    const channel = state ? state.channel : null;
    const target = state && typeof state.target === 'string' ? state.target : '';
    const hasTtl = typeof channel === 'string'
        && Object.prototype.hasOwnProperty.call(PENDING_LOGIN_TTL_MS, channel);
    const age = state ? Date.now() - state.sentAt : -1;
    const valid = hasTtl
        && target !== ''
        && typeof state.sentAt === 'number' && isFinite(state.sentAt)
        && age >= 0 && age < PENDING_LOGIN_TTL_MS[channel];
    if (!valid) {
        clearPendingLogin();
        return null;
    }
    if (channel === 'phone') {
        const canonical = normalizeIranMobile(target);
        if (!canonical) {
            clearPendingLogin();
            return null;
        }
        return { channel, target: canonical, sentAt: state.sentAt };
    }
    return { channel, target, sentAt: state.sentAt };
};

const rememberPendingLogin = (channel, target) => {
    try {
        localStorage.setItem(PENDING_LOGIN_KEY, JSON.stringify({
            channel, target, sentAt: Date.now()
        }));
    } catch (e) {  }
};

const readCachedIdentity = () => {
    try {
        const raw = localStorage.getItem(AUTH_CACHE_KEY);
        if (!raw) return null;
        const parsed = JSON.parse(raw);
        return (parsed && parsed.user) ? parsed : null;
    } catch (e) { return null; }
};

const readStoredSession = () => {
    try {
        const key = Object.keys(localStorage).find(k => /^sb-.*-auth-token$/.test(k));
        if (!key) return null;
        const parsed = JSON.parse(localStorage.getItem(key));
        return (parsed && parsed.user) ? parsed : null;
    } catch (e) { return null; }
};

const cachedSession = () => readCachedIdentity() || readStoredSession();

const rememberIdentity = (session) => {
    if (!session || !session.user) return;
    try {
        localStorage.setItem(AUTH_CACHE_KEY, JSON.stringify({
            user: {
                id: session.user.id,
                email: session.user.email || '',
                user_metadata: session.user.user_metadata || {}
            }
        }));
    } catch (e) {  }
};

const forgetIdentity = () => {
    try { localStorage.removeItem(AUTH_CACHE_KEY); } catch (e) { }
};

const scrubLocalIdentity = () => {
    forgetIdentity();
    clearPendingLogin();
    try {
        Object.keys(localStorage).forEach((key) => {
            if (key.indexOf('asb_lib_cache_') === 0 || key.indexOf('asb_hero_counts:') === 0
                || /^sb-.*-auth-token(\.\d+)?$/.test(key)) {
                localStorage.removeItem(key);
            }
        });
    } catch (e) { }
};

const purgeDeviceLibrary = () => {
    try { localStorage.setItem(PURGE_FLAG, '1'); } catch (e) { }
    scrubLocalIdentity();

    const jobs = [];
    try {
        if (window.asbOffline && typeof window.asbOffline.clear === 'function') {
            jobs.push(window.asbOffline.clear());
        }
    } catch (e) { }
    try {
        if ('caches' in window) jobs.push(caches.delete('asb-offline-pages'));
    } catch (e) { }

    window.__asbLibraryPurge = Promise.allSettled(jobs).then((results) => {
        try { localStorage.removeItem(PURGE_FLAG); } catch (e) { }
        return results;
    });
    return window.__asbLibraryPurge;
};

window.asbPurgeDeviceLibrary = purgeDeviceLibrary;

const resumePendingPurge = () => {
    let pending = false;
    try { pending = localStorage.getItem(PURGE_FLAG) === '1'; } catch (e) { }
    if (!pending) return;
    scrubLocalIdentity();
    const run = () => purgeDeviceLibrary();
    if (document.readyState === 'loading') {
        document.addEventListener('DOMContentLoaded', run, { once: true });
    } else {
        setTimeout(run, 0);
    }
};

const PUSH_DEVICE_TOKEN_KEY = 'asb_push_device_token';
const PUSH_RELEASE_DEADLINE_MS = 2000;

let pushReleaseBearer = null;
let pushReleaseSent = false;

const rememberPushDeviceToken = (token) => {
    if (typeof token !== 'string' || !token.trim()) return;
    try { localStorage.setItem(PUSH_DEVICE_TOKEN_KEY, token); } catch (e) { }
};

window.asbRememberPushDeviceToken = rememberPushDeviceToken;

const readPushDeviceToken = () => {
    try {
        const token = localStorage.getItem(PUSH_DEVICE_TOKEN_KEY);
        return (typeof token === 'string' && token.trim()) ? token : null;
    } catch (e) { return null; }
};

const PUSH_FIREBASE_CONFIG = { apiKey: "AIzaSyBAZQgAgCLKvCMZ52d3H6x3HRrqsg4bFcw", authDomain: "asb-pub.firebaseapp.com", projectId: "asb-pub", storageBucket: "asb-pub.firebasestorage.app", messagingSenderId: "621572527391", appId: "1:621572527391:web:a71b6333f6ae510084cc2a" };
const PUSH_VAPID_KEY = "BC5iTlY8LDaALA-PHBe9ft0wY4HUSIBtjJ5RPDx4lrn7AHnPc540VkQhgH0HuKuLH7l9Sagv_i7J5Hek6vbFxsc";
const PUSH_CHECKED_KEY = 'asb_push_checked_at';
const PUSH_CHECK_EVERY_MS = 24 * 60 * 60 * 1000;

const refreshPushToken = async (bearer) => {
    try {
        if (!bearer || typeof Notification === 'undefined' || Notification.permission !== 'granted') return;
        if (!('serviceWorker' in navigator)) return;
        const stored = readPushDeviceToken();
        if (!stored) return;
        const last = Number(localStorage.getItem(PUSH_CHECKED_KEY) || 0);
        if (Date.now() - last < PUSH_CHECK_EVERY_MS) return;
        localStorage.setItem(PUSH_CHECKED_KEY, String(Date.now()));
        const { initializeApp, getApps, getApp } = await import('https://www.gstatic.com/firebasejs/10.12.0/firebase-app.js');
        const { getMessaging, getToken, isSupported } = await import('https://www.gstatic.com/firebasejs/10.12.0/firebase-messaging.js');
        if (!(await isSupported())) return;
        const app = getApps().length ? getApp() : initializeApp(PUSH_FIREBASE_CONFIG);
        const swReg = await navigator.serviceWorker.register('/sw.js');
        const token = await getToken(getMessaging(app), { vapidKey: PUSH_VAPID_KEY, serviceWorkerRegistration: swReg });
        if (!token || token === stored) return;

        const res = await fetch('/api/push/renew', {
            method: 'POST',
            headers: { 'Content-Type': 'application/json', 'Authorization': 'Bearer ' + bearer },
            body: JSON.stringify({ old_token: stored, new_token: token })
        });
        const answer = res.ok ? await res.json().catch(() => null) : null;
        if (answer && answer.renewed) rememberPushDeviceToken(token);
    } catch (e) {  }
};

const devicePushToken = async () => {
    const cached = readPushDeviceToken();
    if (cached) return cached;
    if (typeof window.asbPushDeviceToken !== 'function') return null;
    return window.asbPushDeviceToken();
};

const sendDevicePushRelease = async (bearer, signal) => {

    if (!window.asbNativePush && (typeof Notification === 'undefined' || Notification.permission !== 'granted')) return;
    const token = await devicePushToken();
    if (typeof token !== 'string' || !token.trim()) return;
    await fetch('/api/push/unsubscribe', {
        method: 'POST',
        keepalive: true,
        signal,
        headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer ' + bearer
        },
        body: JSON.stringify({ fcm_token: token, silent: true })
    });
};

const releaseDevicePush = () => {
    if (!pushReleaseBearer || pushReleaseSent) return Promise.resolve();
    pushReleaseSent = true;
    const bearer = pushReleaseBearer;
    return new Promise((resolve) => {
        const controller = new AbortController();
        const done = () => { clearTimeout(timer); resolve(); };
        const timer = setTimeout(() => { controller.abort(); resolve(); }, PUSH_RELEASE_DEADLINE_MS);
        sendDevicePushRelease(bearer, controller.signal).then(done, done);
    });
};

window.asbReleaseDevicePush = releaseDevicePush;

const authFetchFailed = (error) => {
    if (navigator.onLine === false) return true;
    if (!error) return false;
    const message = String(error.message || error);
    return error.name === 'AuthRetryableFetchError'
        || error.name === 'AbortError'
        || error.status === 0
        || /failed to fetch|networkerror|load failed|network request failed|aborted/i.test(message);
};

const authErrorFacts = (error) => {
    const err = (error && typeof error === 'object') ? error : {};
    const message = (error && typeof error === 'object')
        ? (err.message != null ? err.message : '')
        : (error == null ? '' : error);
    return {
        name: String(err.name || ''),
        status: Number(err.status) || 0,
        code: String(err.code || err.error_code || ''),
        message: String(message)
    };
};

const authErrorIsCaptcha = (facts) => /captcha/i.test(facts.code)
    || /captcha/i.test(facts.message);

const authErrorIsRateLimit = (facts) => facts.status === 429
    || /rate_limit|too_many/i.test(facts.code)
    || /rate_limit|Too many/.test(facts.message);

const authErrorIsOtpRejected = (facts) => facts.status === 403
    || /expired|invalid/i.test(facts.code)
    || /expire|invalid/i.test(facts.message);

const authErrorIsPhoneProviderDisabled = (facts) => /phone_provider_disabled/i.test(facts.code)
    || /unsupported phone provider|phone provider (is )?(disabled|not enabled)/i.test(facts.message);

const AUTH_REQUEST_DEADLINES_MS = {
    otp: 45000,
    verify: 30000,
    refresh: 15000,
    other: 30000
};

const authRequestDeadline = (url) => {
    if (url.indexOf('/auth/v1/otp') !== -1) return AUTH_REQUEST_DEADLINES_MS.otp;
    if (url.indexOf('/auth/v1/verify') !== -1) return AUTH_REQUEST_DEADLINES_MS.verify;
    if (url.indexOf('/auth/v1/token') !== -1) return AUTH_REQUEST_DEADLINES_MS.refresh;
    return AUTH_REQUEST_DEADLINES_MS.other;
};

const authFetchWithDeadline = (input, init) => {
    const options = init || {};
    const url = typeof input === 'string' ? input : (input && input.url) || '';
    if (url.indexOf('/auth/v1/') === -1 || typeof AbortController === 'undefined') {
        return fetch(input, options);
    }
    const deadline = authRequestDeadline(url);
    const controller = new AbortController();
    const outer = options.signal;
    let detach = () => {};
    if (outer) {
        if (outer.aborted) controller.abort();
        else {
            const forwardAbort = () => controller.abort();
            outer.addEventListener('abort', forwardAbort);
            detach = () => outer.removeEventListener('abort', forwardAbort);
        }
    }
    const timer = setTimeout(() => controller.abort(), deadline);
    const release = () => {
        clearTimeout(timer);
        detach();
    };
    return fetch(input, Object.assign({}, options, { signal: controller.signal }))
        .then((response) => {
            release();
            return response;
        }, (error) => {
            release();
            throw error;
        });
};

window.asbCachedSession = cachedSession;

const paintCachedMemberUI = () => {
    if (!cachedSession()) return false;
    document.body.classList.add('user-is-logged-in');
    ['global-auth-text', 'mobile-nav-profile-text'].forEach((id) => {
        const el = document.getElementById(id);
        if (el) el.innerText = 'حساب من';
    });
    ['global-auth-btn', 'mobile-nav-profile'].forEach((id) => {
        const el = document.getElementById(id);
        if (el) el.setAttribute('href', '/profile');
    });
    return true;
};

const EARLY_AUTH_ANCHOR_IDS = ['global-auth-btn', 'mobile-nav-profile'];
let earlySdkTimer = null;
let earlyFailureShown = false;

const eachEarlyAuthAnchor = (fn) => {
    EARLY_AUTH_ANCHOR_IDS.forEach((id) => {
        const anchor = document.getElementById(id);
        if (anchor) fn(anchor);
    });
};

const earlyCloseLoginModal = () => {
    const overlay = document.getElementById('auth-modal-overlay');
    if (!overlay) return;
    overlay.classList.remove('active');
    overlay.setAttribute('aria-hidden', 'true');
    document.body.classList.remove('asb-modal-lock');
    if (earlySdkTimer) {
        clearTimeout(earlySdkTimer);
        earlySdkTimer = null;
    }
};

const earlyEscapeClose = (e) => {
    const overlay = document.getElementById('auth-modal-overlay');
    if (e.key === 'Escape' && overlay && overlay.classList.contains('active')) {
        earlyCloseLoginModal();
    }
};

const wireEarlyClose = () => {
    const closeBtn = document.getElementById('close-auth-modal');
    if (closeBtn) closeBtn.addEventListener('click', earlyCloseLoginModal);
    document.addEventListener('keydown', earlyEscapeClose);
};

const unwireEarlyClose = () => {
    const closeBtn = document.getElementById('close-auth-modal');
    if (closeBtn) closeBtn.removeEventListener('click', earlyCloseLoginModal);
    document.removeEventListener('keydown', earlyEscapeClose);
};

const clearEarlySdkFailure = () => {
    if (earlySdkTimer) {
        clearTimeout(earlySdkTimer);
        earlySdkTimer = null;
    }
    eachEarlyAuthAnchor((anchor) => anchor.removeEventListener('click', earlyGuestClick));
    unwireEarlyClose();
    const box = document.getElementById('auth-status-msg');
    if (earlyFailureShown && box && box.innerText === SDK_FAILURE_MSG) {
        box.innerText = '';
        box.className = 'auth-status-msg';
    }
    earlyFailureShown = false;
};

function earlyGuestClick(e) {
    if (window.supabase) return;

    if ((this.getAttribute('href') || '').indexOf('#login') === -1) return;
    e.preventDefault();
    const overlay = document.getElementById('auth-modal-overlay');
    if (!overlay) return;
    overlay.classList.add('active');
    overlay.setAttribute('aria-hidden', 'false');
    document.body.classList.add('asb-modal-lock');
    const submitBtn = document.getElementById('auth-submit-btn');
    if (submitBtn) submitBtn.disabled = true;
    if (earlySdkTimer) clearTimeout(earlySdkTimer);
    earlySdkTimer = setTimeout(() => {
        earlySdkTimer = null;
        if (window.supabase) return;
        earlyFailureShown = true;
        const box = document.getElementById('auth-status-msg');
        if (box) {
            box.className = 'auth-status-msg error';
            box.innerText = SDK_FAILURE_MSG;
        }
    }, SDK_FAILURE_GRACE_MS);
}

const initAuthSystem = async () => {
    if (authLibTries === 0) {
        eachEarlyAuthAnchor((anchor) => anchor.addEventListener('click', earlyGuestClick));
        wireEarlyClose();
    }

    if (navigator.onLine === false && authLibTries === 0) paintCachedMemberUI();

    if (!window.supabase) {
        authLibTries += 1;
        if (authLibTries > 200) {
            paintCachedMemberUI();
            const box = document.getElementById('auth-status-msg');
            if (box) {
                box.className = 'auth-status-msg error';
                box.innerText = SDK_FAILURE_MSG;
            }
            return;
        }
        setTimeout(initAuthSystem, 100);
        return;
    }

    clearEarlySdkFailure();

    paintCachedMemberUI();

    const SUPABASE_URL = 'https://www.asbpub.ir/sb';
    const SUPABASE_ANON_KEY = 'sb_publishable_CC6xA38bnTZC8QZNiegmKA_UVWK41W-';
    window.asbSupabase = window.supabase.createClient(SUPABASE_URL, SUPABASE_ANON_KEY, {
        global: { fetch: authFetchWithDeadline }
    });

    const modalOverlay = document.getElementById('auth-modal-overlay');
    const closeBtn = document.getElementById('close-auth-modal');

    const emailForm = document.getElementById('magic-link-form');
    const emailInput = document.getElementById('auth-email-input');
    const emailSubmitBtn = document.getElementById('auth-submit-btn');

    const otpForm = document.getElementById('otp-verify-form');
    const otpInput = document.getElementById('auth-otp-input');
    const otpSubmitBtn = document.getElementById('otp-submit-btn');
    const otpBackBtn = document.getElementById('otp-back-btn');

    const tabs = document.getElementById('auth-tabs');
    const emailTab = document.getElementById('auth-tab-email');
    const phoneTab = document.getElementById('auth-tab-phone');
    const phoneInput = document.getElementById('auth-phone-input');
    const resendBtn = document.getElementById('otp-resend-btn');
    const otpGrid = document.getElementById('otp-grid');

    const emailBackText = otpBackBtn ? otpBackBtn.innerText.replace(/\s+/g, ' ').trim() : '';
    const emailBackAria = otpBackBtn ? otpBackBtn.getAttribute('aria-label') : null;

    let activeChannel = 'email';
    let resendTimer = null;
    let resendRemaining = 0;
    let resendSending = false;
    let autoOpenedPending = false;

    const statusMsg = document.getElementById('auth-status-msg');
    const modalDesc = document.getElementById('auth-modal-desc');

    const desktopAuthBtn = document.getElementById('global-auth-btn');
    const desktopAuthText = document.getElementById('global-auth-text');

    const mobileAuthBtn = document.getElementById('mobile-nav-profile');
    const mobileAuthText = document.getElementById('mobile-nav-profile-text');
    const mobileLibBtn = document.getElementById('mobile-nav-library');

    const setGridLength = (length) => {
        if (otpGrid) otpGrid.dataset.otpLength = String(length);
    };

    const paintTabContent = (tab, label, hint) => {
        tab.textContent = '';
        const labelEl = document.createElement('span');
        labelEl.className = 'auth-tab-label';
        labelEl.textContent = label;
        tab.appendChild(labelEl);
        const hintEl = document.createElement('small');
        hintEl.className = 'auth-tab-hint';
        hintEl.textContent = hint;
        tab.appendChild(hintEl);
    };

    const paintTabs = () => {
        if (!emailTab || !phoneTab) return;
        const emailActive = activeChannel === 'email';
        emailTab.setAttribute('aria-selected', emailActive ? 'true' : 'false');
        phoneTab.setAttribute('aria-selected', emailActive ? 'false' : 'true');
        if (PHONE_LOGIN_ENABLED) {
            paintTabContent(emailTab, PHONE_COPY.emailTab, PHONE_COPY.emailTabHint);
            paintTabContent(phoneTab, PHONE_COPY.phoneTab, PHONE_COPY.phoneTabHint);
            phoneTab.setAttribute('aria-label', PHONE_COPY.phoneTabAria);
            emailTab.setAttribute('tabindex', '0');
            phoneTab.setAttribute('tabindex', '0');
        } else {
            emailTab.setAttribute('tabindex', '-1');
            phoneTab.setAttribute('tabindex', '-1');
        }
    };

    const applyChannelUI = () => {
        if (emailInput && phoneInput) {
            if (activeChannel === 'phone') {
                emailInput.classList.add('hidden-element');
                phoneInput.classList.remove('hidden-element');
            } else {
                emailInput.classList.remove('hidden-element');
                phoneInput.classList.add('hidden-element');
            }
        }
        paintPhoneNotice(PHONE_TAB_NOTICE_TEXT, PHONE_LOGIN_ENABLED && activeChannel === 'phone');
        if (otpBackBtn) {
            if (activeChannel === 'phone') {
                otpBackBtn.innerText = PHONE_COPY.phoneBack;
                otpBackBtn.setAttribute('aria-label', PHONE_COPY.phoneBackAria);
            } else {
                otpBackBtn.innerText = emailBackText;
                if (emailBackAria !== null) otpBackBtn.setAttribute('aria-label', emailBackAria);
            }
        }
        paintTabs();
    };

    const resetAuthForms = () => {
        activeChannel = 'email';
        currentAuthPhone = '';
        currentAuthPhoneRaw = '';
        if (resendTimer) {
            clearTimeout(resendTimer);
            resendTimer = null;
        }
        resendRemaining = 0;
        resendSending = false;
        if (emailForm) {
            emailForm.classList.remove('hidden-element');
            emailForm.reset();
        }
        if (otpForm) {
            otpForm.classList.add('hidden-element');
            otpForm.reset();
            setGridLength(EMAIL_OTP_LENGTH);
            if (otpGrid) otpGrid.dispatchEvent(new Event('otp:clear'));
        }
        if (resendBtn) resendBtn.classList.add('hidden-element');
        if (tabs) {
            if (PHONE_LOGIN_ENABLED) tabs.classList.remove('hidden-element');
            else tabs.classList.add('hidden-element');
        }
        applyChannelUI();
        if (statusMsg) {
            statusMsg.innerText = '';
            statusMsg.className = 'auth-status-msg';
        }
        if (modalDesc) modalDesc.innerText = 'برای ورود یا ثبت‌نام ایمیل خود را وارد کنید تا کد تأیید برایتان ارسال شود.';
        const modalTitle = document.getElementById('auth-modal-title');
        if (modalTitle) modalTitle.innerText = 'ورود | ثبت‌نام';
        currentAuthEmail = '';
    };

    const paintCodeSent = (target) => {
        if (!modalDesc) return;
        modalDesc.textContent = '';
        if (activeChannel === 'phone') {
            const template = String(PHONE_COPY.phoneCodeSent || '');
            const token = '{phone}';
            const at = template.indexOf(token);
            const before = at === -1 ? `${template} ` : template.slice(0, at);
            const after = at === -1 ? '' : template.slice(at + token.length);
            modalDesc.appendChild(document.createTextNode(before));
            const phoneBdi = document.createElement('bdi');
            phoneBdi.className = 'ltr-inline';
            phoneBdi.textContent = toLocalIranMobile(target);
            modalDesc.appendChild(phoneBdi);
            modalDesc.appendChild(document.createTextNode(after));
            return;
        }
        modalDesc.appendChild(document.createTextNode('کد شش‌رقمی به '));
        const targetBdi = document.createElement('bdi');
        targetBdi.className = 'ltr-inline';
        targetBdi.textContent = target;
        modalDesc.appendChild(targetBdi);
        modalDesc.appendChild(document.createTextNode(' فرستاده شد. لطفاً آن را وارد کنید.'));
    };

    const clearOtpCells = () => {
        const grid = document.getElementById('otp-grid');
        if (grid) {
            grid.dispatchEvent(new Event('otp:clear'));
            return;
        }
        setTimeout(() => { if (otpInput) otpInput.focus(); }, 100);
    };

    const formatResendSeconds = (seconds) => (typeof toPersianDigits === 'function'
        ? toPersianDigits(seconds)
        : String(seconds));

    const fillResendCountdown = (seconds) => {
        const template = String(PHONE_COPY.resendCountdown || '');
        const value = formatResendSeconds(seconds);
        const token = '{seconds}';
        return template.includes(token)
            ? template.replace(token, value)
            : `${template} ${value}`;
    };

    const paintResendButton = () => {
        if (!resendBtn) return;
        if (resendSending) {
            resendBtn.disabled = true;
            resendBtn.innerText = PHONE_COPY.resendSending;
        } else if (resendRemaining > 0) {
            resendBtn.disabled = true;
            resendBtn.innerText = fillResendCountdown(resendRemaining);
        } else {
            resendBtn.disabled = false;
            resendBtn.innerText = PHONE_COPY.resendIdle;
        }
        resendBtn.setAttribute('aria-label', resendBtn.innerText);
    };

    const stopResendCountdown = () => {
        if (resendTimer) {
            clearTimeout(resendTimer);
            resendTimer = null;
        }
        resendRemaining = 0;
    };

    const startResendCountdown = (sentAt) => {
        stopResendCountdown();
        const deadline = Number.isFinite(sentAt) ? sentAt + PHONE_RESEND_COOLDOWN_MS : 0;
        const remaining = () => Math.max(0, Math.ceil((deadline - Date.now()) / 1000));
        const tick = () => {
            resendRemaining = remaining();
            if (resendRemaining <= 0) {
                resendTimer = null;
                paintResendButton();
                return;
            }
            paintResendButton();
            resendTimer = setTimeout(tick, 1000);
        };
        resendRemaining = remaining();
        paintResendButton();
        if (resendRemaining > 0) resendTimer = setTimeout(tick, 1000);
    };

    const showCodeStep = (state) => {
        const isPhone = state.channel === 'phone';
        activeChannel = isPhone ? 'phone' : 'email';
        currentAuthEmail = isPhone ? '' : state.target;
        currentAuthPhone = isPhone ? state.target : '';
        currentAuthPhoneRaw = isPhone ? (state.raw || state.target) : '';
        if (emailInput) emailInput.value = isPhone ? '' : state.target;
        if (phoneInput) phoneInput.value = isPhone ? currentAuthPhoneRaw : '';
        applyChannelUI();
        if (tabs) tabs.classList.add('hidden-element');
        if (emailForm) emailForm.classList.add('hidden-element');
        if (otpForm) otpForm.classList.remove('hidden-element');
        paintCodeSent(state.target);
        setGridLength(isPhone ? PHONE_OTP_LENGTH : EMAIL_OTP_LENGTH);
        clearOtpCells();
        if (resendBtn) {
            if (isPhone) {
                resendBtn.classList.remove('hidden-element');
                startResendCountdown(state.sentAt);
            } else {
                stopResendCountdown();
                resendBtn.classList.add('hidden-element');
            }
        }
    };

    const setAuthCopy = (title, desc) => {
        if (title) {
            const modalTitle = document.getElementById('auth-modal-title');
            if (modalTitle) modalTitle.innerText = title;
        }
        const codeStepShown = otpForm && !otpForm.classList.contains('hidden-element');
        if (desc && !codeStepShown && modalDesc) modalDesc.innerText = desc;
    };

    let turnstileToken = '';
    let turnstileGaveUp = false;
    let turnstileSlowReached = false;
    let turnstileInteracting = false;
    let turnstileSlowTimer = null;
    let turnstileFailTimer = null;
    let sendingCode = false;

    let verifyingCode = false;

    let showingIncomplete = false;

    const paintSubmitButton = () => {
        if (!emailSubmitBtn || sendingCode) return;
        if (turnstileToken || turnstileGaveUp) {
            emailSubmitBtn.disabled = false;
            emailSubmitBtn.innerText = 'ارسال کد تأیید';
        } else {
            emailSubmitBtn.disabled = true;
            emailSubmitBtn.innerText = 'در حال بررسی امنیتی...';
        }
    };

    const cancelTurnstileCheck = () => {
        if (turnstileSlowTimer) {
            clearTimeout(turnstileSlowTimer);
            turnstileSlowTimer = null;
        }
        if (turnstileFailTimer) {
            clearTimeout(turnstileFailTimer);
            turnstileFailTimer = null;
        }
    };

    const armTurnstileCheck = () => {
        if (turnstileSlowTimer || turnstileFailTimer) return;
        if (turnstileToken || turnstileGaveUp || turnstileInteracting) return;
        turnstileSlowTimer = setTimeout(() => {
            turnstileSlowTimer = null;
            if (turnstileToken || turnstileGaveUp || turnstileInteracting) return;
            turnstileSlowReached = true;
            paintTurnstileNotice();
        }, TURNSTILE_SLOW_WAIT_MS);
        turnstileFailTimer = setTimeout(() => {
            turnstileFailTimer = null;
            if (turnstileToken || turnstileGaveUp || turnstileInteracting) return;
            turnstileGaveUp = true;
            paintSubmitButton();
            paintTurnstileNotice();
        }, TURNSTILE_FAIL_WAIT_MS);
    };

    const restartTurnstileCheck = () => {
        cancelTurnstileCheck();
        turnstileSlowReached = false;
        turnstileGaveUp = false;
        armTurnstileCheck();
    };

    const paintTurnstileNotice = () => {
        if (!statusMsg || !modalOverlay || !modalOverlay.classList.contains('active')) return;

        if (emailForm && emailForm.classList.contains('hidden-element')) return;
        if (turnstileInteracting) return;
        const current = statusMsg.innerText;
        if (turnstileToken) {
            if (current === SLOW_MSG || current === FAILED_MSG) {
                statusMsg.innerText = '';
                statusMsg.classList.remove('error');
            }
            return;
        }
        if (turnstileGaveUp) {
            if (current === '' || current === SLOW_MSG) {
                statusMsg.innerText = FAILED_MSG;
                statusMsg.classList.add('error');
            }
            return;
        }
        if (turnstileSlowReached) {
            if (current === '') {
                statusMsg.innerText = SLOW_MSG;
                statusMsg.classList.remove('error');
            }
            return;
        }
        if (current === SLOW_MSG || current === FAILED_MSG) {
            statusMsg.innerText = '';
            statusMsg.classList.remove('error');
        }
    };

    const switchToChannel = (channel) => {
        if (channel === 'phone' && !PHONE_LOGIN_ENABLED) return;
        if (otpForm && !otpForm.classList.contains('hidden-element')) return;
        activeChannel = channel;
        applyChannelUI();
        if (statusMsg) {
            statusMsg.innerText = '';
            statusMsg.className = 'auth-status-msg';
        }
        if (modalDesc) {
            modalDesc.innerText = channel === 'phone'
                ? PHONE_COPY.phoneDescription
                : 'برای ورود یا ثبت‌نام ایمیل خود را وارد کنید تا کد تأیید برایتان ارسال شود.';
        }
        setGridLength(EMAIL_OTP_LENGTH);
        clearOtpCells();
        if (channel === 'phone') {
            setTimeout(() => { if (phoneInput) phoneInput.focus(); }, 100);
        } else {
            setTimeout(() => { if (emailInput) emailInput.focus(); }, 100);
        }
        paintSubmitButton();
        paintTurnstileNotice();
    };

    if (PHONE_LOGIN_ENABLED) {
        if (tabs) tabs.classList.remove('hidden-element');
        if (phoneInput) {
            phoneInput.placeholder = PHONE_COPY.phonePlaceholder;
            phoneInput.setAttribute('aria-label', PHONE_COPY.phoneAriaLabel);
        }
        if (resendBtn) resendBtn.innerText = PHONE_COPY.resendIdle;
        if (emailTab) emailTab.addEventListener('click', () => switchToChannel('email'));
        if (phoneTab) phoneTab.addEventListener('click', () => switchToChannel('phone'));
    } else {
        if (tabs) tabs.classList.add('hidden-element');
        if (phoneInput) phoneInput.classList.add('hidden-element');
        if (resendBtn) resendBtn.classList.add('hidden-element');
    }
    paintTabs();

    const renderTurnstile = () => {
        if (turnstileWidgetId !== null || typeof turnstile === 'undefined' || !emailForm) return;
        turnstileGaveUp = false;
        turnstileWidgetId = turnstile.render(emailForm, {
            sitekey: '0x4AAAAAAD458RlLbsbXZwcg',
            callback: (token) => {
                turnstileToken = token || '';
                turnstileGaveUp = false;
                turnstileSlowReached = false;
                cancelTurnstileCheck();
                paintSubmitButton();
                paintTurnstileNotice();
            },
            'expired-callback': () => {
                turnstileToken = '';
                paintSubmitButton();
                try { turnstile.reset(turnstileWidgetId); } catch (e) {  }
                restartTurnstileCheck();
                paintTurnstileNotice();
            },
            'error-callback': () => {
                turnstileToken = '';
                turnstileInteracting = false;
                paintSubmitButton();
                try { turnstile.reset(turnstileWidgetId); } catch (e) {  }
                armTurnstileCheck();
                paintTurnstileNotice();
            },
            'timeout-callback': () => {
                turnstileToken = '';
                turnstileInteracting = false;
                paintSubmitButton();
                try { turnstile.reset(turnstileWidgetId); } catch (e) {  }
                armTurnstileCheck();
                paintTurnstileNotice();
            },
            'before-interactive-callback': () => {
                turnstileInteracting = true;
                cancelTurnstileCheck();
            },
            'after-interactive-callback': () => {
                turnstileInteracting = false;
                restartTurnstileCheck();
            }
        });
    };

    let turnstileWaits = 0;
    const waitForTurnstile = () => {
        if (typeof turnstile !== 'undefined') { renderTurnstile(); return; }
        turnstileWaits += 1;

        if (turnstileWaits > 450) return;
        setTimeout(waitForTurnstile, 100);
    };

    let turnstileRequested = false;
    const loadTurnstile = () => {
        if (turnstileRequested || typeof turnstile !== 'undefined') return;
        if (!document.head && !document.documentElement) return;
        turnstileRequested = true;
        const s = document.createElement('script');
        s.src = 'https://challenges.cloudflare.com/turnstile/v0/api.js?render=explicit';
        s.async = true;
        s.onload = () => {

            if (turnstileGaveUp && !turnstileToken) restartTurnstileCheck();
            renderTurnstile();
            paintSubmitButton();
            paintTurnstileNotice();
        };
        (document.head || document.documentElement).appendChild(s);
    };
    if (!cachedSession()) {
        const later = () => {
            if ('requestIdleCallback' in window) window.requestIdleCallback(loadTurnstile, { timeout: 3000 });
            else setTimeout(loadTurnstile, 1500);
        };
        if (document.readyState === 'complete') later();
        else window.addEventListener('load', later, { once: true });
    }

    paintSubmitButton();
    armTurnstileCheck();
    waitForTurnstile();

    const waitForToken = async (ms) => {
        const deadline = Date.now() + ms;
        while (Date.now() < deadline) {
            if (turnstileToken) return turnstileToken;
            await new Promise(resolve => setTimeout(resolve, 200));
        }
        return '';
    };

    const openLoginModal = (e) => {
        if (e) e.preventDefault();
        if (!modalOverlay) return;
        autoOpenedPending = false;
        loadTurnstile();
        const wasActive = modalOverlay.classList.contains('active');
        resetAuthForms();
        modalOverlay.classList.add('active');
        modalOverlay.setAttribute('aria-hidden', 'false');

        document.body.classList.add('asb-modal-lock');

        const pending = readPendingLogin();
        if (pending) {
            showCodeStep(pending);
        } else {
            setTimeout(() => { if (emailInput) emailInput.focus(); }, 100);
        }

        if (!wasActive && turnstileGaveUp && !turnstileToken
            && typeof turnstile !== 'undefined' && turnstileWidgetId !== null) {
            try { turnstile.reset(turnstileWidgetId); } catch (e) {  }
            restartTurnstileCheck();
        }
        renderTurnstile();
        paintSubmitButton();

        armTurnstileCheck();
        paintTurnstileNotice();
    };

    window.asbOpenLoginModal = openLoginModal;

    const openLoginFromHash = async () => {
        if (window.location.hash !== '#login') return;
        history.replaceState(null, '',
            window.location.pathname + window.location.search);

        if (navigator.onLine === false && cachedSession()) return;
        try {
            const { data } = await window.asbSupabase.auth.getSession();
            if (data && data.session) return;
        } catch (e) {

            if (authFetchFailed(e)) return;
        }
        openLoginModal();
    };

    openLoginFromHash();
    window.addEventListener('hashchange', openLoginFromHash);

    const closeLoginModal = () => {
        if (!modalOverlay) return;
        autoOpenedPending = false;
        modalOverlay.classList.remove('active');
        modalOverlay.setAttribute('aria-hidden', 'true');
        document.body.classList.remove('asb-modal-lock');

        turnstileInteracting = false;
        resetAuthForms();
    };

    if (closeBtn) closeBtn.addEventListener('click', closeLoginModal);
    document.addEventListener('keydown', (e) => {
        if (e.key === 'Escape' && modalOverlay && modalOverlay.classList.contains('active')) closeLoginModal();
    });

    const interceptLibAccess = (e) => {
        e.preventDefault();
        openLoginModal();
        setAuthCopy('کتابخانه‌ی شخصی شما', 'برای استفاده از کتابخانه لطفاً وارد شوید یا ثبت‌نام کنید.');
    };

    window.asbOpenLoginModal = (title, desc) => {
        openLoginModal();
        setAuthCopy(title, desc);
    };

    const libraryLinks = document.querySelectorAll('.js-library-link');

    const guardLibraryLinks = (isLoggedIn) => {
        libraryLinks.forEach(link => {
            link.removeEventListener('click', interceptLibAccess);
            if (!isLoggedIn) link.addEventListener('click', interceptLibAccess);
        });
    };

    let lastAuthUserId;
    const updateUIRole = (session, event) => {

        eachEarlyAuthAnchor((anchor) => anchor.removeEventListener('click', earlyGuestClick));

        if (!session && navigator.onLine === false && event !== 'SIGNED_OUT') session = cachedSession();
        if (event === 'SIGNED_OUT') {
            releaseDevicePush();
            forgetIdentity();
            purgeDeviceLibrary();
        }

        if (session) {

            if (session.access_token && (event === 'SIGNED_IN' || event === 'INITIAL_SESSION')) {
                pushReleaseBearer = session.access_token;
                pushReleaseSent = false;
                const renewBearer = session.access_token;
                setTimeout(() => refreshPushToken(renewBearer), 5000);
            }
            rememberIdentity(session);
            clearPendingLogin();

            if (autoOpenedPending) closeLoginModal();
            document.body.classList.add('user-is-logged-in');
            guardLibraryLinks(true);

            if (window.asbReadingPrefs) window.asbReadingPrefs.pull();

            if (window.asbSiteTheme) window.asbSiteTheme.pull();
            if (desktopAuthText) desktopAuthText.innerText = 'حساب من';
            if (mobileAuthText) mobileAuthText.innerText = 'حساب من';
            if (desktopAuthBtn) {
                desktopAuthBtn.setAttribute('href', '/profile');
                desktopAuthBtn.removeEventListener('click', openLoginModal);
            }
            if (mobileAuthBtn) {
                mobileAuthBtn.setAttribute('href', '/profile');
                mobileAuthBtn.removeEventListener('click', openLoginModal);
            }
            if (mobileLibBtn) mobileLibBtn.removeEventListener('click', interceptLibAccess);

            const metadata = session.user.user_metadata;
            if ((!metadata || !metadata.full_name) && event !== 'TOKEN_REFRESHED'
                && event !== 'OFFLINE_FALLBACK' && navigator.onLine !== false) {
                const currentPath = window.location.pathname.replace(/\/$/, '').replace(/\.html$/, '');
                if (currentPath !== '/profile') {
                    window.location.href = '/profile?action=complete_profile';
                } else {
                    const profileModal = document.getElementById('edit-profile-modal');
                    const closeProfileBtn = document.getElementById('close-profile-modal');

                    if (profileModal) {
                        profileModal.style.display = 'flex';
                        setTimeout(() => profileModal.classList.add('active'), 50);
                        document.body.classList.add('asb-modal-lock');

                        if (closeProfileBtn) {
                            closeProfileBtn.style.display = 'none';
                        }
                    }
                }
            }
        } else {
            document.body.classList.remove('user-is-logged-in');
            guardLibraryLinks(false);
            if (desktopAuthText) desktopAuthText.innerText = 'ورود | ثبت‌نام';
            if (mobileAuthText) mobileAuthText.innerText = 'ورود | ثبت‌نام';
            if (desktopAuthBtn) {
                desktopAuthBtn.setAttribute('href', '#login');
                desktopAuthBtn.removeEventListener('click', openLoginModal);
                desktopAuthBtn.addEventListener('click', openLoginModal);
            }
            if (mobileAuthBtn) {
                mobileAuthBtn.setAttribute('href', '#login');
                mobileAuthBtn.removeEventListener('click', openLoginModal);
                mobileAuthBtn.addEventListener('click', openLoginModal);
            }
            if (mobileLibBtn) {
                mobileLibBtn.removeEventListener('click', interceptLibAccess);
                mobileLibBtn.addEventListener('click', interceptLibAccess);
            }
        }

        const nextUserId = session && session.user ? session.user.id : null;
        if (lastAuthUserId !== undefined && lastAuthUserId !== nextUserId) {
            window.dispatchEvent(new CustomEvent('asb-auth-changed', {
                detail: { event, userId: nextUserId }
            }));
        }
        lastAuthUserId = nextUserId;
    };

    if (!cachedSession()) {
        if (desktopAuthBtn) desktopAuthBtn.addEventListener('click', openLoginModal);
        if (mobileAuthBtn) mobileAuthBtn.addEventListener('click', openLoginModal);
        if (mobileLibBtn) mobileLibBtn.addEventListener('click', interceptLibAccess);
    }

    if (modalOverlay && modalOverlay.classList.contains('active')) {
        const pending = readPendingLogin();
        if (pending) showCodeStep(pending);
        loadTurnstile();
        renderTurnstile();
        paintSubmitButton();
        armTurnstileCheck();
        paintTurnstileNotice();
    }

    const maybeResumePendingLogin = () => {
        if (!modalOverlay || modalOverlay.classList.contains('active')) return;
        if (document.body.classList.contains('asb-modal-lock')) return;
        if (cachedSession() || document.body.classList.contains('user-is-logged-in')) return;
        if (!readPendingLogin()) return;
        openLoginModal();
        autoOpenedPending = true;
    };
    window.addEventListener('pageshow', maybeResumePendingLogin);
    document.addEventListener('visibilitychange', () => {
        if (document.visibilityState === 'visible') maybeResumePendingLogin();
    });
    maybeResumePendingLogin();

    if (emailForm) emailForm.noValidate = true;
    if (otpForm) otpForm.noValidate = true;

    const looksLikeEmail = (value) => /^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/.test(value);

    if (emailForm) {
        emailForm.addEventListener('submit', async (e) => {
            e.preventDefault();
            if (activeChannel !== 'email') return;
            if (sendingCode) return;

            const email = emailInput.value.trim();
            statusMsg.className = 'auth-status-msg';
            statusMsg.innerText = '';

            if (!email) {
                statusMsg.classList.add('error');
                statusMsg.innerText = 'نشانی ایمیلتان را وارد کنید.';
                emailInput.focus();
                return;
            }
            if (!looksLikeEmail(email)) {
                statusMsg.classList.add('error');
                statusMsg.innerText = 'نشانی ایمیل معتبر نیست. لطفاً دوباره بررسی و وارد کنید.';
                emailInput.focus();
                return;
            }

            if (typeof window.asbEmailAllowed === 'function' && !window.asbEmailAllowed(email)) {
                statusMsg.classList.add('error');
                statusMsg.innerText = 'لطفاً از ایمیل معتبر استفاده کنید.';
                emailInput.focus();
                return;
            }

            const pending = readPendingLogin();
            if (pending && pending.channel === 'email'
                && pending.target.toLowerCase() === email.toLowerCase()) {
                showCodeStep(pending);
                return;
            }

            sendingCode = true;
            emailSubmitBtn.disabled = true;
            emailSubmitBtn.innerText = 'در حال ارسال...';

            let tokenSpent = false;

            try {
                if (typeof turnstile === 'undefined' || turnstileWidgetId === null
                    || (turnstileGaveUp && !turnstileToken)) {
                    throw new Error('ASB_NO_CAPTCHA');
                }

                const token = turnstileToken || await waitForToken(8000);
                if (!token) throw new Error('ASB_NOT_READY');

                tokenSpent = true;
                const { error } = await window.asbSupabase.auth.signInWithOtp({
                    email: email,
                    options: { captchaToken: token }
                });

                if (error) throw error;

                rememberPendingLogin('email', email);

                currentAuthEmail = email;
                emailForm.classList.add('hidden-element');
                otpForm.classList.remove('hidden-element');
                paintCodeSent(email);
                clearOtpCells();
            } catch (error) {
                statusMsg.classList.add('error');
                const facts = authErrorFacts(error);
                let errMsg;

                if (facts.message === 'ASB_NOT_READY') {
                    errMsg = 'بررسی امنیتی هنوز کامل نشده‌است. لطفاً کمی صبر کنید و دوباره تلاش کنید.';
                } else if (facts.message === 'ASB_NO_CAPTCHA') {
                    errMsg = FAILED_MSG;
                } else if (authFetchFailed(error)) {
                    errMsg = 'ارتباط با سرور برقرار نشد. لطفاً اتصال اینترنت خود را بررسی کنید.';
                } else if (/email_domain_not_allowed/.test(facts.message)) {
                    errMsg = 'لطفاً از ایمیل معتبر استفاده کنید.';
                } else if (authErrorIsCaptcha(facts)) {
                    errMsg = 'تأیید امنیتی ناموفق بود. لطفاً دوباره تلاش کنید.';
                } else if (authErrorIsRateLimit(facts)) {
                    errMsg = 'تعداد درخواست‌ها بیش از حد مجاز است. لطفاً کمی بعد دوباره تلاش کنید.';
                } else if (facts.message === '{}' || facts.message === '[object Object]') {
                    errMsg = 'درخواست موقتاً مسدود شد. لطفاً چند دقیقه‌ی دیگر دوباره تلاش کنید.';
                } else {
                    errMsg = 'ارسال کد انجام نشد. لطفاً کمی بعد دوباره تلاش کنید.';
                }

                statusMsg.innerText = errMsg;
            } finally {
                sendingCode = false;

                if (tokenSpent) {
                    turnstileToken = '';
                    if (typeof turnstile !== 'undefined' && turnstileWidgetId !== null) {
                        try { turnstile.reset(turnstileWidgetId); } catch (e) {  }
                    }
                }
                paintSubmitButton();
            }
        });
    }

    const phoneSendErrorMessage = (error) => {
        const facts = authErrorFacts(error);
        if (facts.message === 'ASB_NOT_READY') {
            return 'بررسی امنیتی هنوز کامل نشده‌است. لطفاً کمی صبر کنید و دوباره تلاش کنید.';
        }
        if (facts.message === 'ASB_NO_CAPTCHA') return FAILED_MSG;
        if (authErrorIsPhoneProviderDisabled(facts)) return PHONE_COPY.phoneProviderUnavailable;
        if (authFetchFailed(error)) return 'ارتباط با سرور برقرار نشد. لطفاً اتصال اینترنت خود را بررسی کنید.';
        if (authErrorIsCaptcha(facts)) return 'تأیید امنیتی ناموفق بود. لطفاً دوباره تلاش کنید.';
        if (authErrorIsRateLimit(facts)) return 'تعداد درخواست‌ها بیش از حد مجاز است. لطفاً کمی بعد دوباره تلاش کنید.';
        return 'ارسال کد انجام نشد. لطفاً کمی بعد دوباره تلاش کنید.';
    };

    if (emailForm && PHONE_LOGIN_ENABLED) {
        emailForm.addEventListener('submit', async (e) => {
            e.preventDefault();
            if (activeChannel !== 'phone') return;
            if (sendingCode) return;

            const rawPhone = phoneInput ? phoneInput.value.trim() : '';
            const phone = normalizeIranMobile(rawPhone);
            statusMsg.className = 'auth-status-msg';
            statusMsg.innerText = '';

            if (!rawPhone) {
                statusMsg.classList.add('error');
                statusMsg.innerText = PHONE_COPY.phoneEmpty;
                if (phoneInput) phoneInput.focus();
                return;
            }
            if (!phone) {
                statusMsg.classList.add('error');
                statusMsg.innerText = PHONE_COPY.phoneInvalid;
                if (phoneInput) phoneInput.focus();
                return;
            }

            const pending = readPendingLogin();
            if (pending && pending.channel === 'phone' && pending.target === phone
                && Date.now() - pending.sentAt < PHONE_RESEND_COOLDOWN_MS) {
                showCodeStep({ channel: 'phone', target: phone, sentAt: pending.sentAt, raw: rawPhone });
                return;
            }

            sendingCode = true;
            emailSubmitBtn.disabled = true;
            emailSubmitBtn.innerText = 'در حال ارسال...';

            let tokenSpent = false;
            try {
                if (typeof turnstile === 'undefined' || turnstileWidgetId === null
                    || (turnstileGaveUp && !turnstileToken)) {
                    throw new Error('ASB_NO_CAPTCHA');
                }

                const token = turnstileToken || await waitForToken(8000);
                if (!token) throw new Error('ASB_NOT_READY');

                tokenSpent = true;
                const { error } = await window.asbSupabase.auth.signInWithOtp({
                    phone: phone,
                    options: { captchaToken: token }
                });

                if (error) throw error;

                rememberPendingLogin('phone', phone);
                currentAuthPhone = phone;
                currentAuthPhoneRaw = rawPhone;
                showCodeStep({
                    channel: 'phone',
                    target: phone,
                    sentAt: Date.now(),
                    raw: rawPhone
                });
            } catch (error) {
                statusMsg.classList.add('error');
                statusMsg.innerText = phoneSendErrorMessage(error);
            } finally {
                sendingCode = false;
                if (tokenSpent) {
                    turnstileToken = '';
                    if (typeof turnstile !== 'undefined' && turnstileWidgetId !== null) {
                        try { turnstile.reset(turnstileWidgetId); } catch (e) {  }
                    }
                }
                paintSubmitButton();
            }
        });
    }

    if (PHONE_LOGIN_ENABLED && resendBtn) {
        resendBtn.addEventListener('click', async () => {
            if (activeChannel !== 'phone') return;
            if (otpForm && otpForm.classList.contains('hidden-element')) return;
            if (resendSending || sendingCode || resendRemaining > 0 || !currentAuthPhone) return;

            resendSending = true;
            resendBtn.disabled = true;
            resendBtn.innerText = PHONE_COPY.resendSending;
            statusMsg.className = 'auth-status-msg';
            statusMsg.innerText = '';

            let tokenSpent = false;
            try {
                if (typeof turnstile === 'undefined' || turnstileWidgetId === null
                    || (turnstileGaveUp && !turnstileToken)) {
                    throw new Error('ASB_NO_CAPTCHA');
                }

                const token = turnstileToken || await waitForToken(8000);
                if (!token) throw new Error('ASB_NOT_READY');

                tokenSpent = true;
                const { error } = await window.asbSupabase.auth.signInWithOtp({
                    phone: currentAuthPhone,
                    options: { captchaToken: token }
                });

                if (error) throw error;

                rememberPendingLogin('phone', currentAuthPhone);
                startResendCountdown(Date.now());
                clearOtpCells();
            } catch (error) {
                statusMsg.classList.add('error');
                statusMsg.innerText = phoneSendErrorMessage(error);
            } finally {
                resendSending = false;
                if (tokenSpent) {
                    turnstileToken = '';
                    if (typeof turnstile !== 'undefined' && turnstileWidgetId !== null) {
                        try { turnstile.reset(turnstileWidgetId); } catch (e) {  }
                    }
                }
                paintResendButton();
            }
        });
    }

    if (otpForm) {
        otpForm.addEventListener('submit', async (e) => {
            e.preventDefault();
            if (verifyingCode) return;
            const isPhone = activeChannel === 'phone';
            const expectedLength = isPhone ? PHONE_OTP_LENGTH : EMAIL_OTP_LENGTH;
            if (otpGrid) otpGrid.dispatchEvent(new Event('otp:sync'));
            const token = otpInput.value.trim();

            if (!token || token.length !== expectedLength) {
                statusMsg.className = 'auth-status-msg error';
                statusMsg.innerText = isPhone
                    ? PHONE_COPY.phoneCodeIncomplete
                    : 'کد شش‌رقمی است. لطفاً تمام خانه‌ها را پُر کنید.';
                showingIncomplete = true;
                return;
            }
            showingIncomplete = false;

            verifyingCode = true;
            otpSubmitBtn.disabled = true;
            otpSubmitBtn.innerText = 'در حال بررسی...';
            statusMsg.className = 'auth-status-msg';
            statusMsg.innerText = '';

            try {
                const { data, error } = await window.asbSupabase.auth.verifyOtp(isPhone
                    ? { phone: currentAuthPhone, token: token, type: 'sms' }
                    : { email: currentAuthEmail, token: token, type: 'email' });

                if (error) throw error;

                clearPendingLogin();
                statusMsg.classList.add('success');
                statusMsg.innerText = 'با موفقیت وارد شدید.';
                setTimeout(closeLoginModal, 1500);

            } catch (error) {
                statusMsg.classList.add('error');
                const facts = authErrorFacts(error);
                let errMsg;

                if (facts.message === '{}' || facts.message === '[object Object]') {
                    errMsg = 'خطای نامشخص از سمت سرور.';
                } else if (authFetchFailed(error)) {
                    errMsg = 'ارتباط با سرور برقرار نشد. لطفاً اتصال اینترنت خود را بررسی کنید.';
                } else if (authErrorIsRateLimit(facts)) {
                    errMsg = 'تعداد درخواست‌ها بیش از حد مجاز است. لطفاً کمی بعد دوباره تلاش کنید.';
                } else if (authErrorIsOtpRejected(facts)) {
                    errMsg = 'کد واردشده نامعتبر یا منقضی شده‌است.';
                } else {

                    errMsg = 'بررسی کد با خطا مواجه شد. لطفاً دوباره تلاش کنید.';
                }

                statusMsg.innerText = errMsg;
            } finally {
                verifyingCode = false;
                otpSubmitBtn.disabled = false;
                otpSubmitBtn.innerText = 'تأیید و ورود';
            }
        });

        if (otpGrid) {
            otpGrid.addEventListener('otp:changed', () => {
                if (!showingIncomplete) return;
                showingIncomplete = false;
                statusMsg.className = 'auth-status-msg';
                statusMsg.innerText = '';
            });
        }

        if (otpBackBtn) {
            otpBackBtn.addEventListener('click', () => {
                const wasPhone = activeChannel === 'phone';
                const rawPhone = currentAuthPhoneRaw || currentAuthPhone;
                otpForm.classList.add('hidden-element');
                setGridLength(EMAIL_OTP_LENGTH);
                clearOtpCells();
                emailForm.classList.remove('hidden-element');
                stopResendCountdown();
                if (resendBtn) resendBtn.classList.add('hidden-element');
                clearPendingLogin();
                statusMsg.innerText = '';
                if (tabs) {
                    if (PHONE_LOGIN_ENABLED) tabs.classList.remove('hidden-element');
                    else tabs.classList.add('hidden-element');
                }

                if (wasPhone) {
                    activeChannel = 'phone';
                    currentAuthEmail = '';
                    currentAuthPhone = '';
                    currentAuthPhoneRaw = '';
                    if (phoneInput) phoneInput.value = rawPhone;
                    modalDesc.innerText = PHONE_COPY.phoneDescription;
                    statusMsg.className = 'auth-status-msg';
                } else {
                    activeChannel = 'email';
                    currentAuthEmail = '';
                    currentAuthPhone = '';
                    currentAuthPhoneRaw = '';
                    modalDesc.innerText = 'برای ورود یا ثبت‌نام ایمیل خود را وارد کنید تا کد تأیید برایتان ارسال شود.';
                }
                applyChannelUI();

                restartTurnstileCheck();
                paintTurnstileNotice();
            });
        }
    }

    window.asbSupabase.auth.onAuthStateChange((event, session) => {
        updateUIRole(session, event);
    });

    const syncInitialSession = async () => {
        try {
            const { data: { session } } = await window.asbSupabase.auth.getSession();
            updateUIRole(session, 'INITIAL_SESSION');
        } catch (err) {
            console.error("Auth Init Error:", err);

            if (authFetchFailed(err)) updateUIRole(cachedSession(), 'OFFLINE_FALLBACK');
            else updateUIRole(null);
        }
    };

    syncInitialSession();
};

resumePendingPurge();
initAuthSystem();

window.asbEmailAllowed = (email) => {
    const domain = String(email || '').trim().toLowerCase().split('@')[1] || '';
    return [
        'gmail.com', 'googlemail.com',
        'yahoo.com', 'ymail.com', 'rocketmail.com',
        'outlook.com', 'hotmail.com', 'live.com', 'msn.com',
        'icloud.com', 'me.com', 'mac.com',
        'proton.me', 'protonmail.com', 'pm.me',
        'aol.com', 'zoho.com', 'yandex.com', 'gmx.com'
    ].includes(domain);
};

(() => {
    const DB_NAME = 'asb-offline';
    const DB_VERSION = 2;
    const STORE = 'works';
    const KEY_PATH = 'key';
    const PAGE_CACHE = 'asb-offline-pages';
    const MAX_CHUNKS = 500;

    const hasIDB = typeof indexedDB !== 'undefined';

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

                upgradeTx.onabort = () => resolve(null);

                if (!db.objectStoreNames.contains(STORE)) {
                    db.createObjectStore(STORE, { keyPath: KEY_PATH });
                    return;
                }
                if (event.oldVersion >= DB_VERSION) return;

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

    const weigh = (chunks) => chunks.reduce((sum, c) => {
        const html = typeof c === 'string' ? c : (c && c.html) || '';
        return sum + html.length;
    }, 0) * 2;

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

    const cacheAsset = async (url) => {
        if (!('caches' in window) || !url) return false;
        try {
            const href = new URL(url, window.location.origin).href;
            const cache = await caches.open(PAGE_CACHE);
            if (await cache.match(href)) return true;
            try {
                const res = await fetch(new Request(href));
                if (res.ok) { await cache.put(href, res); return true; }
            } catch (e) {  }
            const noCors = new Request(href, { mode: 'no-cors' });
            await cache.put(noCors, await fetch(noCors));
            return true;
        } catch (e) { return false; }
    };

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

            const uid = cachedUserId();
            if (!uid) return null;

            const rec = await adopt(await findRecord(key), uid);
            if (!rec || rec.user_id !== uid || !Array.isArray(rec.chunks)) return null;
            if (index >= rec.chunks.length) return { end: true, offline: true };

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

            window.__asbOfflineDownloading = true;

            try {
                const uid = await currentUserId();
                if (!uid) throw new Error('signed-out');

                const chunks = meta.premium
                    ? await downloadChunks(meta.slug, onProgress)
                    : [];

                if (meta.premium && !chunks.length) throw new Error('empty');

                const key = normalisePath(meta.key);

                const pageBytes = await cachePage(normalisePath(meta.url || key));
                if (!pageBytes) throw new Error('page');
                if (normalisePath(meta.url || key) !== key) await cachePage(key);

                await cacheAsset(sdkUrl());
                if (meta.cover) await cacheAsset(meta.cover);

                await Promise.allSettled(bodyImageUrls(chunks).map(url => cacheAsset(url)));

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

            await del(rec ? rec.key : normalisePath(key));
            return true;
        },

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

    const faNum = (n) => String(n).replace(/[0-9]/g, (d) => '۰۱۲۳۴۵۶۷۸۹'[d]);

    const currentSlug = () => {
        const parts = window.location.pathname.replace(/^\/|\/$/g, '').split('/');
        return (parts.pop() || '').replace('.html', '');
    };

    const pageKey = () => normalisePath(window.asbWorkKey || window.location.pathname);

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

    const esc = (s) => String(s == null ? '' : s)
        .replace(/&/g, '&amp;').replace(/</g, '&lt;')
        .replace(/>/g, '&gt;').replace(/"/g, '&quot;');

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

(async () => {
    const paywallOverlay = document.getElementById('paywall-overlay');
    const premiumContainer = document.getElementById('premium-content-container');
    const lockedWrapper = document.querySelector('.is-premium-locked');

    const buyBtn = document.getElementById('purchase-premium-btn');
    const verifyPaymentBtn = document.getElementById('verify-payment-btn');

    const paymentModalOverlay = document.getElementById('payment-modal-overlay');
    const closePaymentBtn = document.getElementById('close-payment-modal');

    if (closePaymentBtn && paymentModalOverlay) {
        const closePayment = () => {
            paymentModalOverlay.setAttribute('aria-hidden', 'true');
            paymentModalOverlay.classList.remove('active');
            document.body.classList.remove('asb-modal-lock');
        };
        closePaymentBtn.addEventListener('click', closePayment);
        paymentModalOverlay.addEventListener('click', (e) => {
            if (e.target === paymentModalOverlay) closePayment();
        });
    }

    if (!premiumContainer || !lockedWrapper) {
        return;
    }
    window.isPremiumReader = true;

    const notify = (msg) => {
        if (typeof window.asbToast === 'function') window.asbToast(msg);
        else alert(msg);
    };

    const authHeaders = async () => {
        const h = { 'Content-Type': 'application/json' };
        try {
            const { data } = await window.asbSupabase.auth.getSession();
            if (data && data.session) h['Authorization'] = `Bearer ${data.session.access_token}`;
        } catch (e) { }
        return h;
    };

    let currentSlug = window.location.pathname.replace(/^\/|\/$/g, '').split('/').pop().replace('.html', '');
    if (!currentSlug) currentSlug = 'home';

    let pollTimer = null;
    let pollOnVisible = null;
    const stopPolling = () => {
        if (pollTimer) { clearInterval(pollTimer); pollTimer = null; }
        if (pollOnVisible) { document.removeEventListener('visibilitychange', pollOnVisible); pollOnVisible = null; }
    };

    let currentChunkIndex = 0;
    let isFetchingChunk = false;
    window.hasReachedEnd = false;
    let chunkObserver = null;

    let offlineIncomplete = false;

    const cachedUserId = () => {
        try {
            const session = typeof window.asbCachedSession === 'function' ? window.asbCachedSession() : null;
            return session && session.user ? session.user.id : '';
        } catch (e) { return ''; }
    };

    const showOfflineIncomplete = () => {
        offlineIncomplete = true;
        window.hasReachedEnd = true;
        if (lockedWrapper) lockedWrapper.classList.remove('is-premium-locked');
        if (paywallOverlay) paywallOverlay.remove();
        if (document.getElementById('premium-offline-notice')) return;
        const notice = document.createElement('p');
        notice.id = 'premium-offline-notice';
        notice.className = 'premium-offline-notice';
        notice.textContent = 'نسخه‌ی آفلاین این اثر کامل نیست؛ برای بارگیری دوباره به اینترنت وصل شوید.';
        premiumContainer.appendChild(notice);
    };

    const paymentModalBox = paymentModalOverlay
        ? paymentModalOverlay.querySelector('.auth-modal-box')
        : null;
    const paymentModalPristine = paymentModalBox ? paymentModalBox.innerHTML : '';
    const paymentModalLabelledBy = paymentModalBox
        ? paymentModalBox.getAttribute('aria-labelledby')
        : '';

    let paymentOpener = null;
    let wirePaymentDialog = () => { };

    let giftBody = false;

    const resetPaymentDialog = (bodyHtml) => {
        if (!paymentModalBox) return;
        const wanted = bodyHtml || paymentModalPristine;
        if (!wanted) return;
        giftBody = !!bodyHtml;

        paymentModalOverlay.classList.remove('is-thanks');
        if (paymentModalLabelledBy) {
            paymentModalBox.setAttribute('aria-labelledby', paymentModalLabelledBy);
        }
        paymentModalBox.innerHTML = wanted;
        wirePaymentDialog();
        markPreferredLane();
    };

    const selectedTierBtn = () => document.querySelector('.paywall-tier-btn.active');
    const selectedTier = () => (selectedTierBtn() || {}).dataset?.tier || 'base';
    const selectedLane = () => (selectedTierBtn() || {}).dataset?.lane || 'rial';

    const markPreferredLane = () => {
        const wanted = selectedLane() === 'eur' ? 'pay-paypal-btn' : 'pay-telegram-btn';
        document.querySelectorAll('.pay-option').forEach((row) => {
            row.classList.toggle('is-preferred', row.id === wanted);
        });
    };

    document.querySelectorAll('.paywall-tier-btn').forEach((btn) => {
        btn.addEventListener('click', () => {
            document.querySelectorAll('.paywall-tier-btn').forEach((b) => b.classList.remove('active'));
            btn.classList.add('active');
            markPreferredLane();
        });
    });

    const paywallRefreshBtn = document.getElementById('paywall-refresh-btn');
    if (paywallRefreshBtn) {
        paywallRefreshBtn.addEventListener('click', () => window.location.reload());
    }

    const chooserLine = (() => {
        const d = document.getElementById('payment-modal-desc');
        return d ? d.textContent : '';
    })();
    const laneLine = (rail) => (rail === 'paypal'
        ? 'پرداخت از طریق پی‌پال انجام می‌شود.'
        : 'پرداخت کارت‌به‌کارت انجام می‌شود.');
    const setChooserLine = (provider) => {
        const d = document.getElementById('payment-modal-desc');
        if (!d || !chooserLine || giftBody) return;

        const rail = provider || (document.querySelectorAll('.pay-option').length === 1
            ? (document.getElementById('pay-paypal-btn') ? 'paypal' : 'telegram')
            : '');
        const text = rail ? laneLine(rail) : chooserLine;
        if (!text) return;
        d.hidden = false;
        d.textContent = text;
    };

    const openPayment = (asGift) => {
        if (!paymentModalOverlay) return;

        const giftMode = asGift === true && !!window.asbGift;
        if (!paymentModalOverlay.classList.contains('active')) {
            paymentOpener = document.activeElement && document.activeElement !== document.body
                ? document.activeElement
                : null;
        }
        stopPolling();
        resetPaymentDialog(giftMode ? window.asbGift.bodyHTML() : '');
        narrowToChosenLane();
        paymentModalOverlay.setAttribute('aria-hidden', 'false');
        paymentModalOverlay.classList.add('active');

        document.body.classList.add('asb-modal-lock');
    };

    window.asbOpenPayment = (asGift) => openPayment(asGift === true);
    const openAuth = () => {
        if (typeof window.asbOpenLoginModal === 'function') {
            window.asbOpenLoginModal();
            return;
        }
        const m = document.getElementById('auth-modal-overlay');
        if (!m) return;
        m.setAttribute('aria-hidden', 'false');
        m.classList.add('active');
        document.body.classList.add('asb-modal-lock');
    };

    const buyBtnOriginalLabel = buyBtn ? buyBtn.innerText.trim() : '';
    const isPreorderBtn = buyBtnOriginalLabel.indexOf('پیش\u200cخرید') !== -1;

    const narrowToChosenLane = () => {

        if (isPreorderBtn || giftBody) return;
        const rows = document.querySelectorAll('.pay-option');
        if (rows.length < 2) return;
        const rail = selectedLane() === 'eur' ? 'paypal' : 'telegram';
        const wanted = rail === 'paypal' ? 'pay-paypal-btn' : 'pay-telegram-btn';
        rows.forEach((row) => { if (row.id !== wanted) row.remove(); });
        setChooserLine(rail);
    };

    const restoreChooser = () => {
        resetPaymentDialog(giftBody && window.asbGift ? window.asbGift.bodyHTML() : '');
        narrowToChosenLane();
    };

    let gatewayDown = false;
    const gatewayStart = async (extra) => {
        if (gatewayDown) return false;
        let token = '';
        try {
            const { data } = await window.asbSupabase.auth.getSession();
            token = (data && data.session && data.session.access_token) || '';
        } catch (e) { }
        if (!token) return false;
        let answer = null;
        try {
            answer = await fetch('/api/payment/init', {
                method: 'POST',
                headers: {
                    'Content-Type': 'application/json',
                    'Authorization': `Bearer ${token}`
                },
                body: JSON.stringify({
                    slug: currentSlug,
                    type: 'bitpay',
                    contentType: 'story',
                    tier: selectedTier(),
                    returnTo: window.location.pathname + window.location.search,
                    ...(extra || {})
                })
            });
        } catch (e) { }
        const data = answer ? await answer.json().catch(() => ({})) : {};
        if (answer && answer.ok && data && typeof data.url === 'string' && data.url) {
            try { localStorage.setItem(`asb_pending_payment_${currentSlug}`, data.trackingCode); } catch (e) { }
            window.location.assign(data.url);
            return true;
        }
        gatewayDown = true;
        return false;
    };
    const wireBuy = async () => {
        let signedIn = false;
        try {
            if (window.asbSupabase) {
                const { data } = await window.asbSupabase.auth.getSession();
                signedIn = !!(data && data.session);
            }
        } catch (e) { }

        const handler = signedIn
            ? async () => {
                if (selectedLane() === 'eur') return openPayment();

                if (buyBtn) buyBtn.style.pointerEvents = 'none';
                const sent = await gatewayStart();
                if (buyBtn) buyBtn.style.pointerEvents = 'auto';
                if (sent) return;
                openPayment();
            }
            : openAuth;
        if (buyBtn) {

            buyBtn.onclick = () => handler();
            if (!signedIn) {
                buyBtn.innerText = isPreorderBtn
                    ? 'برای پیش\u200cخرید این اثر ابتدا وارد شوید یا ثبت\u200cنام کنید'
                    : 'برای خرید و مطالعه\u200cی متن کامل لطفاً ابتدا وارد شوید یا ثبت\u200cنام کنید';
            } else if (!isPreorderBtn) {
                buyBtn.innerText = 'پرداخت';
            }
        }
    };
    wireBuy();

    const ownedLabel = (kind, senderName) => {
        const byKind = window.asbAccess && window.asbAccess.ownedLabel
            ? window.asbAccess.ownedLabel(kind, senderName) : null;
        if (byKind) return byKind;
        return isPreorderBtn
            ? 'این اثر را پیش‌خرید کرده‌اید'
            : 'این اثر را خریده‌اید';
    };
    const markOwned = (kind, senderName) => {
        const label = ownedLabel(kind, senderName);
        document.querySelectorAll('[data-pl-buy]').forEach((b) => {
            b.disabled = true;
            b.textContent = label;
        });
        if (buyBtn) {
            buyBtn.disabled = true;
            buyBtn.onclick = null;
            buyBtn.textContent = label;
        }
    };
    const askOwnership = async () => {
        try {
            const { data } = await window.asbSupabase.auth.getSession();
            if (!data || !data.session) return;
            const res = await fetch(`/api/payment/owned?slug=${encodeURIComponent(currentSlug)}`, {
                headers: { 'Authorization': `Bearer ${data.session.access_token}` }
            });
            if (!res.ok) return;
            const info = await res.json().catch(() => ({}));
            if (info.owned) markOwned(info.accessType, info.senderName);
        } catch (e) { }
    };
    askOwnership();

    if (window.asbSupabase) {
        let wasSignedIn = null;
        const pageOpenedAt = Date.now();
        window.asbSupabase.auth.getSession().then(({ data }) => {
            wasSignedIn = !!(data && data.session);
        });
        window.asbSupabase.auth.onAuthStateChange((event, session) => {
            if (event !== 'SIGNED_IN' || !session || wasSignedIn !== false) return;
            if (Date.now() - pageOpenedAt < 5000) {
                wasSignedIn = true;
                askOwnership();
                return;
            }
            window.location.reload();
        });
    }

    const createTriggerElement = () => {
        let trigger = document.getElementById('chunk-trigger');
        if (!trigger) {
            trigger = document.createElement('div');
            trigger.id = 'chunk-trigger';
            trigger.style.height = '10px';
            trigger.style.width = '100%';
        }
        return trigger;
    };

    let notReleased = false;

    const loadNextChunk = window.loadNextChunk = async () => {
        if (isFetchingChunk || hasReachedEnd || offlineIncomplete || notReleased) return;

        const offline = navigator.onLine === false && !!window.asbOffline;

        if (!window.asbSupabase && !window.asbOffline) return;

        let token = '';
        if (window.asbSupabase && !offline) {
            try {
                const { data: { session: freshSession } } = await window.asbSupabase.auth.getSession();

                token = freshSession ? freshSession.access_token : '';
            } catch (e) {

                token = '';
            }
        }

        isFetchingChunk = true;

        const loader = document.createElement('div');
        loader.className = 'chunk-loader fade-in-up';
        loader.innerHTML = '<span style="color: var(--text-secondary); font-size: 0.9rem;">در حال بارگذاری ادامه‌ی متن...</span>';
        premiumContainer.appendChild(loader);

        try {

            const fromDevice = async () => {
                if (!window.asbOffline) return null;

                if (!cachedUserId()) return null;
                try { return await window.asbOffline.getChunk(window.asbWorkKey || window.location.pathname, currentChunkIndex); }
                catch (e) { return null; }
            };

            let data = null;
            let status = 0;

            if (navigator.onLine === false || !token) {
                data = await fromDevice();
            } else {
                try {
                    const res = await fetch(`/api/content/chunk?slug=${currentSlug}&index=${currentChunkIndex}`, {
                        headers: { 'Authorization': `Bearer ${token}` }
                    });
                    status = res.status;
                    if (res.ok) data = await res.json();
                    else if (res.status === 403) {
                        const errBody = await res.json().catch(() => null);
                        notReleased = !!(errBody && errBody.error === 'not_released');
                    }
                } catch (e) {

                    data = await fromDevice();
                }

                if (!data) data = await fromDevice();
            }

            loader.remove();

            if (data) {

                if (data.end) {
                    hasReachedEnd = true;

                    if (data.offline) showOfflineIncomplete();
                } else if (data.chunk) {

                    if (currentChunkIndex === 0) {
                        if (lockedWrapper) lockedWrapper.classList.remove('is-premium-locked');
                        if (paywallOverlay) paywallOverlay.remove();
                    }

                    const chunkDiv = document.createElement('div');
                    chunkDiv.className = 'dynamic-chunk fade-in-up';
                    chunkDiv.innerHTML = data.chunk;

                    if (currentChunkIndex === 0) {
                        const before = premiumContainer.previousElementSibling;
                        const firstPara = chunkDiv.firstElementChild;
                        if (before && before.tagName === 'P' && firstPara && firstPara.tagName === 'P') {
                            firstPara.classList.add('cont-para');
                        }
                    }

                    premiumContainer.appendChild(chunkDiv);

                    currentChunkIndex++;

                    if (Number(data.total) > 0) window.premiumChunkTotal = Number(data.total);
                    window.premiumChunksLoaded = currentChunkIndex;
                    if (window.initProgressTracker) setTimeout(window.initProgressTracker, 100);
                    if (data.isLast) hasReachedEnd = true;

                    if (hasReachedEnd) {

                        const stale = document.getElementById('chunk-trigger');
                        if (stale) stale.remove();
                    } else {
                        const trigger = createTriggerElement();
                        premiumContainer.appendChild(trigger);
                        if (chunkObserver) chunkObserver.observe(trigger);
                        if (!lockedWrapper.classList.contains('is-premium-locked')) {
                            setTimeout(loadNextChunk, 80);
                        }
                    }
                }
            } else if (status === 403 && notReleased) {

                const hook = document.querySelector('[data-release-jalali]');
                const when = hook ? hook.getAttribute('data-release-jalali') : '';
                loader.className = 'chunk-loader fade-in-up';
                loader.innerHTML = '<span style="color: var(--text-secondary); font-size: 0.9rem;">این اثر از تاریخ ' +
                    (when || 'انتشار') + ' در دسترس خواهد بود.</span>';
                premiumContainer.appendChild(loader);
            } else if (status === 403) {

                if (currentChunkIndex === 0 && paywallOverlay) {
                    paywallOverlay.style.display = 'flex';
                }
            } else if (offline) {

                showOfflineIncomplete();
            }
        } catch (e) {
            if (loader.parentNode) loader.remove();
            console.error("Chunk load error:", e);
        }
        isFetchingChunk = false;
    };

    chunkObserver = new IntersectionObserver((entries) => {
        if (entries[0].isIntersecting) {
            chunkObserver.unobserve(entries[0].target);
            loadNextChunk();
        }
    }, { rootMargin: '300px' });

    try {

        if (window.asbOffline && (navigator.onLine === false || !window.asbSupabase)) {

            if (navigator.onLine === false && !cachedUserId()) {
                showOfflineIncomplete();
                return;
            }
            await loadNextChunk();
            if (currentChunkIndex > 0 && typeof window.asbSetReadButtonState === 'function') {
                window.asbSetReadButtonState('owner');
            }
            return;
        }

        if (!window.asbSupabase) return;

        let initialSession = null;
        try {
            const { data: sessionData } = await window.asbSupabase.auth.getSession();
            initialSession = sessionData?.session;
        } catch (e) { }

        if (!initialSession) {

            await loadNextChunk();
            if (currentChunkIndex > 0 && typeof window.asbSetReadButtonState === 'function') {
                window.asbSetReadButtonState('owner');
            }
            return;
        }

        await loadNextChunk();

        if (currentChunkIndex > 0 && typeof window.asbSetReadButtonState === 'function') {
            window.asbSetReadButtonState('owner');
        }

        if (buyBtn && currentChunkIndex === 0 && !isPreorderBtn) {
            buyBtn.innerText = 'پرداخت';
        }

        const isPreorder = document.body.classList.contains('preorder-landing');

        const workParts = () => {
            const form = document.getElementById('story-donate-form');
            return {
                workTitle: (form && form.getAttribute('data-title'))
                    || (buyBtn && buyBtn.getAttribute('data-title')) || '',
                workCreator: (form && form.getAttribute('data-creator'))
                    || (buyBtn && buyBtn.getAttribute('data-creator')) || ''
            };
        };

        const releaseDateFa = (() => {
            const fact = Array.from(document.querySelectorAll('.pl-fact'))
                .find((el) => el.textContent.indexOf('تاریخ انتشار') !== -1);
            if (!fact) return '';
            const label = fact.querySelector('b');
            return (label && label.nextSibling && label.nextSibling.textContent)
                ? label.nextSibling.textContent.trim() : '';
        })();

        const BILLING_TELEGRAM_URL = 'https://t.me/asb_pub_billing';
        const billingLink = `<a class="c2c-billing-link" href="${BILLING_TELEGRAM_URL}" target="_blank" rel="noopener noreferrer">پشتیبانی نشر اسب</a>`;
        const whenReleased = releaseDateFa ? ` (${releaseDateFa})` : '';

        const CC_STEP_PAY = '<span class="c2c-step-n">۱.</span> <b>واریز مبلغ دقیق:</b> مبلغ بالا را عیناً و بدون رُند کردن کارت‌به‌کارت کنید (سه رقم آخر برای فعال‌سازی خودکار سفارش شما ضروری است).';

        const CC_STEP_PAY_GIFT = '<span class="c2c-step-n">۱.</span> <b>واریز مبلغ دقیق:</b> مبلغ بالا را عیناً و بدون رُند کردن کارت‌به‌کارت کنید (سه رقم آخر برای تأیید خودکار پرداخت شما ضروری است).';
        const PP_STEP_PAY = '<span class="c2c-step-n">۱.</span> <b>انتقال در پی‌پال:</b> مبلغ بالا را به ایمیل مقصد بفرستید و حتماً کد پیگیری سفارش را در بخش یادداشت (Note) پی‌پال درج کنید.';
        const PP_STEP_PAY_GIFT = '<span class="c2c-step-n">۱.</span> <b>واریز مبلغ:</b> مبلغ نمایش‌داده‌شده را به حساب پی‌پال بالا واریز کنید.';

        const GIFT_CARD_WHERE = 'بخش «کتابخانه» (قسمت هدیه‌ها)';
        const GIFT_CODE_NOTE = 'این کد صرفاً برای پیگیری بانکی سفارش است؛ کد اصلی هدیه پس از تأیید پرداخت صادر می‌شود.';
        const PAYMENT_COPY = {
            'cc-pre': {
                lead: 'مراحل تکمیل پیش‌خرید:',
                steps: [
                    CC_STEP_PAY,
                    `<span class="c2c-step-n">۲.</span> <b>بستن صفحه:</b> پس از واریز، می‌توانید این صفحه را ببندید. اثر هم‌زمان با انتشار${whenReleased} در بخش «کتابخانه‌ی من» در دسترس شما خواهد بود.`
                ],
                note: `(این کد در بخش «حساب من ← تراکنش‌ها» نیز ثبت شده‌است. اگر پس از انتشار، اثر در کتابخانه‌ی شما نبود، آن را برای ${billingLink} در تلگرام بفرستید.)`
            },
            'cc-now': {
                lead: 'مراحل تکمیل خرید:',
                steps: [
                    CC_STEP_PAY,
                    '<span class="c2c-step-n">۲.</span> <b>بستن صفحه و دریافت اثر:</b> پس از واریز، می‌توانید این صفحه را ببندید؛ قفل اثر طی چند دقیقه به‌طور خودکار باز می‌شود.'
                ],
                note: `(این کد در بخش «حساب من ← تراکنش‌ها» نیز ثبت شده‌است. اگر قفل باز نشد، آن را برای ${billingLink} در تلگرام بفرستید.)`
            },

            'cc-gift': {
                lead: 'مراحل تکمیل هدیه:',
                steps: [
                    CC_STEP_PAY_GIFT,
                    `<span class="c2c-step-n">۲.</span> <b>دریافت کارت و کد هدیه:</b> پس از تأیید واریز، کارت و کد هدیه بلافاصله در همین پنجره نمایش داده می‌شود. اگر مایل بودید می‌توانید این صفحه را ببندید؛ پس از تأیید پرداخت، کارت و کد هدیه در ${GIFT_CARD_WHERE} و همچنین در همین صفحه همیشه در دسترس شما خواهد بود.`
                ],
                note: isPreorderBtn
                    ? `هدیه هم‌زمان با انتشار${whenReleased} برای گیرنده باز می‌شود. این اثر با این کد برای شما باز نخواهد شد.`
                    : GIFT_CODE_NOTE
            },
            'pp-pre': {
                lead: 'مراحل تکمیل پیش‌خرید:',
                steps: [
                    PP_STEP_PAY,
                    `<span class="c2c-step-n">۲.</span> <b>ارسال رسید:</b> پس از پرداخت، رسید یا Transaction ID را برای ${billingLink} در تلگرام بفرستید.`
                ],
                note: `پس از تأیید پرداخت، اثر هم‌زمان با انتشار${whenReleased} در بخش «کتابخانه‌ی من» در دسترس شما خواهد بود.`
            },

            'pp-now': {
                lead: 'مراحل تکمیل خرید:',
                steps: [
                    PP_STEP_PAY,
                    `<span class="c2c-step-n">۲.</span> <b>ارسال رسید:</b> پس از پرداخت، رسید یا Transaction ID را برای ${billingLink} در تلگرام بفرستید.`
                ],
                note: 'پس از تأیید پرداخت، اثر در بخش «کتابخانه‌ی من» در دسترس شما خواهد بود.'
            },
            'pp-gift': {
                lead: 'مراحل تکمیل هدیه:',
                steps: [
                    PP_STEP_PAY_GIFT,
                    `<span class="c2c-step-n">۲.</span> <b>ارسال رسید و دریافت کارت هدیه:</b> تصویر رسید و کد پیگیری سفارش را به ${billingLink} در تلگرام بفرستید. پس از تأیید، کارت و کد هدیه در همین پنجره و همچنین در ${GIFT_CARD_WHERE} در دسترس شما خواهد بود.`
                ],
                note: GIFT_CODE_NOTE
            }
        };

        const paymentCopyKey = (provider) => (provider === 'paypal' ? 'pp' : 'cc')
            + (giftBody ? '-gift' : (isPreorderBtn ? '-pre' : '-now'));

        const billingHelpUrl = async (trackingCode) => {
            let email = '';
            let phone = '';
            try {
                const { data } = await window.asbSupabase.auth.getSession();
                if (data && data.session && data.session.user) {
                    email = data.session.user.email || '';
                    phone = data.session.user.phone || '';
                }
            } catch (e) { }
            const message = [
                'سلام. وقت به‌خیر.',
                `پرداخت من با کد پیگیری ${trackingCode} انجام شده، اما قفل اثر هنوز باز نشده‌است.`,
                (!email && phone) ? `شماره‌ی من: ${phone}` : `ایمیل من: ${email || '—'}`,
                `کد پیگیری من: ${trackingCode}`,
                'لطفاً بررسی بفرمایید.',
                'با تشکر.'
            ].join('\n');
            return `https://t.me/asb_pub_billing?text=${encodeURIComponent(message)}`;
        };

        const finishPayment = async (celebrate) => {
            stopPolling();
            markOwned();
            localStorage.removeItem(`asb_pending_payment_${currentSlug}`);
            await loadNextChunk();
            if (celebrate && paymentModalOverlay) {
                const box = paymentModalOverlay.querySelector('.auth-modal-box');
                if (box) {
                    box.innerHTML = `
                        <button id="close-payment-modal-inner" class="btn-icon close-modal-btn" aria-label="بستن">
                            <svg viewBox="0 0 24 24"><line x1="18" y1="6" x2="6" y2="18"></line><line x1="6" y1="6" x2="18" y2="18"></line></svg>
                        </button>
                        <p id="pay-thanks-message" class="pay-thanks">امیدواریم از خواندن این اثر لذت ببرید. حمایت شما بسیار ارزشمند است. سپاسگزاریم. 💛</p>`;

                    box.setAttribute('aria-labelledby', 'pay-thanks-message');

                    let thanksClosed = false;
                    const onThanksKey = (e) => {
                        if (e.key === 'Escape') {
                            e.preventDefault();
                            closeThanks();
                            return;
                        }

                        if (e.key === 'Tab') {
                            e.preventDefault();
                            const only = document.getElementById('close-payment-modal-inner');
                            if (only) only.focus({ preventScroll: true });
                        }
                    };
                    const onThanksBackdrop = (e) => {
                        if (e.target === paymentModalOverlay) closeThanks();
                    };
                    const closeThanks = () => {
                        if (thanksClosed) return;
                        thanksClosed = true;
                        document.removeEventListener('keydown', onThanksKey, true);
                        paymentModalOverlay.removeEventListener('click', onThanksBackdrop);

                        if (!paymentModalOverlay.classList.contains('is-thanks')) return;
                        paymentModalOverlay.classList.remove('is-thanks');
                        paymentModalOverlay.setAttribute('aria-hidden', 'true');
                        paymentModalOverlay.classList.remove('active');
                        document.body.classList.remove('asb-modal-lock');
                        if (paymentModalLabelledBy) {
                            box.setAttribute('aria-labelledby', paymentModalLabelledBy);
                        }

                        const thanksFocus = paymentOpener && paymentOpener.isConnected
                            && !paymentOpener.disabled ? paymentOpener : null;
                        if (thanksFocus) {
                            thanksFocus.focus({ preventScroll: true });
                        } else {
                            const main = document.querySelector('main');
                            if (main) {
                                if (!main.hasAttribute('tabindex')) main.setAttribute('tabindex', '-1');
                                main.focus({ preventScroll: true });
                            }
                        }
                    };
                    paymentModalOverlay.classList.add('is-thanks');
                    paymentModalOverlay.setAttribute('aria-hidden', 'false');
                    paymentModalOverlay.classList.add('active');
                    document.body.classList.add('asb-modal-lock');
                    document.addEventListener('keydown', onThanksKey, true);
                    paymentModalOverlay.addEventListener('click', onThanksBackdrop);
                    const thanksClose = document.getElementById('close-payment-modal-inner');
                    if (thanksClose) {
                        thanksClose.addEventListener('click', closeThanks);

                        setTimeout(() => {
                            if (!thanksClosed) thanksClose.focus({ preventScroll: true });
                        }, 60);
                    }
                    setTimeout(closeThanks, 6000);
                }
            } else {
                if (paymentModalOverlay) {
                    paymentModalOverlay.setAttribute('aria-hidden', 'true');
                    paymentModalOverlay.classList.remove('active');
                    document.body.classList.remove('asb-modal-lock');
                }
                notify('پرداخت تأیید شد. متن کامل بارگذاری شد.');
            }
        };

        const onPaymentLanded = async (info) => {
            if (info && info.isGift) {
                stopPolling();
                localStorage.removeItem(`asb_pending_payment_${currentSlug}`);

                if (paymentModalOverlay) {
                    paymentModalOverlay.setAttribute('aria-hidden', 'true');
                    paymentModalOverlay.classList.remove('active');
                }
                document.body.classList.remove('asb-modal-lock');
                if (window.asbGiftCard) {

                    window.asbGiftCard.open(info, { onNew: () => openPayment(true) });
                    return;
                }
                notify(info.message || 'هدیه‌ی شما آماده است. تصویر کارت یا لینک دریافت را برای گیرنده بفرستید.');
                return;
            }
            await finishPayment(true);
        };

        const VERIFY_POLL_MS = 4000;
        const VERIFY_WATCH_MS = 30 * 60 * 1000;

        let askVerify = null;

        const startVerifyPolling = (trackingCode, onPaid) => {
            stopPolling();
            let lastAsk = 0;
            const poll = async () => {
                lastAsk = Date.now();
                try {
                    const res = await fetch('/api/payment/verify', {
                        method: 'POST',
                        cache: 'no-store',
                        headers: await authHeaders(),
                        body: JSON.stringify({ trackingCode })
                    });
                    let data = null;
                    try { data = await res.json(); } catch (err) { }
                    if (res.ok && data && data.success) {
                        stopPolling();
                        await onPaid(data);
                        return 'paid';
                    }

                    if (res.status === 404 || res.status === 403
                        || data && (data.orderStatus === 'cancelled'
                            || data.orderStatus === 'failed'
                            || data.orderStatus === 'expired')) {
                        stopPolling();
                        localStorage.removeItem(`asb_pending_payment_${currentSlug}`);
                        return 'gone';
                    }
                } catch (e) { }
                return 'queued';
            };

            let inFlight = null;
            const ask = () => {
                if (inFlight) return inFlight;
                inFlight = poll().finally(() => { inFlight = null; });
                return inFlight;
            };

            const deadline = Date.now() + VERIFY_WATCH_MS;
            const tick = () => {
                if (Date.now() > deadline) return stopPolling();
                ask();
            };
            pollTimer = setInterval(tick, VERIFY_POLL_MS);

            pollOnVisible = () => { if (!document.hidden && pollTimer && Date.now() - lastAsk > 2000) ask(); };
            document.addEventListener('visibilitychange', pollOnVisible);
            askVerify = ask;
        };

        const wireCheckButtons = (root) => {
            if (!root) return;
            root.querySelectorAll('[data-check-payment]').forEach((btn) => {
                const note = (btn.parentElement || root).querySelector('.c2c-check-note');

                if (note) { note.hidden = true; note.textContent = ''; }
                btn.onclick = async () => {
                    if (btn.disabled || !askVerify) return;
                    const original = btn.innerHTML;
                    btn.disabled = true;
                    btn.setAttribute('aria-busy', 'true');
                    btn.insertAdjacentHTML('afterbegin', '<span class="c2c-check-spin" aria-hidden="true"></span>');
                    const answer = await askVerify().catch(() => 'queued');
                    if (note) {

                        if (answer === 'gone') {
                            note.hidden = false;
                            note.textContent = 'این سفارش منقضی شده یا یافت نشد. لطفاً دوباره اقدام کنید.';
                        } else {

                            const waiting = answer === 'queued' && !!giftBody;
                            note.hidden = !waiting;
                            if (waiting) {
                                note.textContent = 'پرداخت شما در صف بررسی است؛ به‌محض تأیید، کارت هدیه به‌طور خودکار نمایش داده می‌شود.';
                            }
                        }
                    }
                    btn.disabled = false;
                    btn.removeAttribute('aria-busy');
                    btn.innerHTML = original;
                };
            });
        };

        const askAboutPendingOrder = (pending, provider, btnRef) => new Promise((resolve) => {

            if (!paymentModalBox || !paymentModalPristine) {
                if (btnRef) { btnRef.innerHTML = ''; btnRef.style.pointerEvents = 'auto'; }
                resolve();
                return;
            }

            const wasPaypal = pending.pendingProvider === 'paypal';
            const how = wasPaypal ? 'پی‌پال' : 'کارت‌به‌کارت';
            const chosen = provider === 'paypal' ? 'پی‌پال' : 'کارت‌به‌کارت';

            paymentModalBox.innerHTML = `
                <button class="btn-icon close-modal-btn" id="pending-close-x" type="button" aria-label="بستن">
                    <svg viewBox="0 0 24 24"><line x1="18" y1="6" x2="6" y2="18"></line><line x1="6" y1="6" x2="18" y2="18"></line></svg>
                </button>
                <h2 class="auth-modal-title">سفارش پیشین شما هنوز پرداخت نشده‌است</h2>
                <p class="auth-modal-desc">
                    شما چند لحظه پیش برای این اثر یک سفارش با شیوه‌ی
                    <strong>${how}</strong> ثبت کرده‌اید و هنوز پرداخت نشده‌است.
                    آیا همان سفارش را ادامه می‌دهید؟
                    <br><br>
                    <span style="font-size:.85rem;opacity:.85;">
                        اگر ادامه ندهید، آن سفارش بسته می‌شود و می‌توانید شیوه‌ی
                        <strong>${chosen}</strong> را از نو انتخاب کنید.
                    </span>
                </p>
                <div class="modal-action-row" style="margin-top:1.4rem;">
                    <button class="btn-danger" id="pending-no" type="button">خیر</button>
                    <button class="btn-primary" id="pending-yes" type="button">بله، ادامه می‌دهم</button>
                </div>`;

            paymentModalOverlay.setAttribute('aria-hidden', 'false');
            paymentModalOverlay.classList.add('active');
            document.body.classList.add('asb-modal-lock');

            const closeQuietly = () => {
                paymentModalOverlay.setAttribute('aria-hidden', 'true');
                paymentModalOverlay.classList.remove('active');
                document.body.classList.remove('asb-modal-lock');
                resolve();
            };

            const x = document.getElementById('pending-close-x');
            if (x) x.onclick = closeQuietly;
            paymentModalOverlay.onclick = (e) => { if (e.target === paymentModalOverlay) closeQuietly(); };

            const yes = document.getElementById('pending-yes');
            const no = document.getElementById('pending-no');
            const lock = (on) => { if (yes) yes.disabled = on; if (no) no.disabled = on; };
            if (btnRef) { btnRef.innerHTML = ''; btnRef.style.pointerEvents = 'none'; }

            if (yes) yes.onclick = async () => {
                lock(true);

                const gift = giftPayload(provider);
                if (gift === undefined) {
                    restoreChooser();
                    if (btnRef) { btnRef.innerHTML = ''; btnRef.style.pointerEvents = 'auto'; }
                    resolve();
                    return;
                }
                try {
                    const res = await fetch('/api/payment/init', {
                        method: 'POST',
                        headers: {
                            'Content-Type': 'application/json',
                            'Authorization': `Bearer ${await liveToken()}`
                        },
                        body: JSON.stringify({
                            slug: currentSlug,
                            type: provider,
                            contentType: 'story',
                            buyerName: (document.getElementById('buyer-name-input') || {}).value || '',
                            tier: selectedTier(),
                            adoptOrderId: pending.pendingOrderId,
                            ...workParts(),
                            ...(gift ? {
                                isGift: true,
                                senderName: (document.getElementById('buyer-name-input') || {}).value || '',
                                recipientName: gift.recipientName,
                                recipientEmail: gift.recipientEmail,
                                giftMessage: gift.giftMessage,
                                cardTheme: gift.cardTheme
                            } : {})
                        })
                    });
                    const data = await res.json().catch(() => ({}));

                    if (res.ok && data.isGift && data.giftCode) {
                        if (btnRef) { btnRef.innerHTML = ''; btnRef.style.pointerEvents = 'auto'; }
                        await onPaymentLanded(data);
                        resolve();
                        return;
                    }
                    if (res.ok && data.trackingCode) {
                        localStorage.setItem(`asb_pending_payment_${currentSlug}`, data.trackingCode);
                        paymentModalBox.innerHTML = (paymentModalPristine || '');
                        if (btnRef) { btnRef.innerHTML = ''; btnRef.style.pointerEvents = 'auto'; }
                        renderPaymentStep(provider, data);
                        resolve();
                        return;
                    }
                    notify('ادامه‌ی سفارش قبلی انجام نشد. لطفاً دوباره تلاش کنید.');
                } catch (e) {
                    notify('خطا در برقراری ارتباط با سرور.');
                }

                restoreChooser();
                if (btnRef) { btnRef.innerHTML = ''; btnRef.style.pointerEvents = 'auto'; }
                resolve();
            };

            if (no) no.onclick = async () => {
                lock(true);
                try {
                    await fetch('/api/payment/cancel', {
                        method: 'POST',
                        headers: {
                            'Content-Type': 'application/json',
                            'Authorization': `Bearer ${await liveToken()}`
                        },
                        body: JSON.stringify({ order_code: pending.pendingCode })
                    });
                } catch (e) {  }
                restoreChooser();
                if (btnRef) { btnRef.innerHTML = ''; btnRef.style.pointerEvents = 'auto'; }
                resolve();
            };
        });

        const giftHint = (id, text) => {
            const el = document.getElementById(id);
            if (!el) return;
            el.textContent = text;
            el.classList.add('pay-name-error');
        };
        const giftPayload = () => {
            if (!giftBody || !window.asbGift) return null;
            const f = window.asbGift.fields();
            if (!f) return null;
            if (!f.recipientName) {
                giftHint('gift-recipient-hint', 'لطفاً نام گیرنده را وارد کنید.');
                const input = document.getElementById('gift-recipient-name');
                if (input) input.focus();
                return undefined;
            }
            const giftPhone = /^(?:\+98|0098|98|0)?9\d{9}$/.test(String(f.recipientEmail || '').replace(/[۰-۹]/g, (d) => String(d.charCodeAt(0) - 0x06f0)).replace(/[٠-٩]/g, (d) => String(d.charCodeAt(0) - 0x0660)).replace(/[\s\-()]/g, ''));
            if (f.recipientEmail && !giftPhone && !/^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/.test(f.recipientEmail)) {
                giftHint('gift-email-hint', 'لطفاً ایمیل یا شماره را درست کنید یا جایش را خالی بگذارید.');
                const input = document.getElementById('gift-recipient-email');
                if (input) input.focus();
                return undefined;
            }
            return f;
        };

        const liveToken = async () => {
            try {
                const { data } = await window.asbSupabase.auth.getSession();
                return (data && data.session && data.session.access_token) || '';
            } catch (e) { return ''; }
        };

        const renewedToken = async () => {
            try {
                const { data } = await window.asbSupabase.auth.refreshSession();
                return (data && data.session && data.session.access_token) || '';
            } catch (e) { return ''; }
        };
        const askToSignInAgain = () => {
            notify(isPreorderBtn
                ? 'برای پیش‌خرید این اثر ابتدا وارد شوید یا ثبت‌نام کنید'
                : 'برای خرید و مطالعه‌ی متن کامل لطفاً ابتدا وارد شوید یا ثبت‌نام کنید');
            openAuth();
        };

        const handlePaymentInit = async (provider) => {
            const btnRef = document.getElementById(provider === 'paypal' ? 'pay-paypal-btn' : 'pay-telegram-btn');
            if (!btnRef) return;
            const ogText = btnRef.innerHTML;

            const nameField = document.getElementById('buyer-name-input');
            const buyerName = nameField ? nameField.value.trim() : '';
            const nameHint = nameField && nameField.parentElement
                ? nameField.parentElement.querySelector('.pay-name-hint') : null;
            const nameCore = buyerName.replace(/[\s\u200c\u200e\u200f]+/g, '');

            const nameOk = provider === 'paypal'
                ? nameCore.length >= 2
                : nameCore.length >= 3
                    && /^[\u0621-\u06FF]+$/.test(nameCore)
                    && !/[0-9\u0660-\u0669\u06F0-\u06F9]/.test(nameCore);
            if (!nameOk) {
                if (nameHint) {

                    if (!('asbPristine' in nameHint.dataset)) {
                        nameHint.dataset.asbPristine = nameHint.textContent;
                    }
                    nameHint.textContent = 'لطفاً نام و نام خانوادگی خود را وارد کنید.';
                    nameHint.classList.add('pay-name-error');
                }
                if (nameField) {
                    nameField.focus();
                    nameField.addEventListener('input', () => {
                        if (!nameHint) return;
                        nameHint.classList.remove('pay-name-error');
                        nameHint.textContent = nameHint.dataset.asbPristine || '';
                    }, { once: true });
                }
                return;
            }

            const gift = giftPayload();
            if (gift === undefined) return;

            if (provider === 'telegram') {
                btnRef.style.pointerEvents = 'none';
                const sent = await gatewayStart({
                    buyerName,
                    ...(gift ? {
                        isGift: true,
                        senderName: buyerName,
                        recipientName: gift.recipientName,
                        recipientEmail: gift.recipientEmail,
                        giftMessage: gift.giftMessage,
                        cardTheme: gift.cardTheme
                    } : {})
                });
                btnRef.style.pointerEvents = 'auto';
                if (sent) return;
            }

            btnRef.innerHTML = isPreorderBtn
                ? '<span style="font-size:0.9rem;">در حال ثبت پیش‌خرید...</span>'
                : '<span style="font-size:0.9rem;">در حال ثبت خرید…</span>';
            btnRef.style.pointerEvents = 'none';
            setChooserLine(provider);

            try {
                const postInit = async (token) => {
                    const answer = await fetch('/api/payment/init', {
                        method: 'POST',
                        headers: {
                            'Content-Type': 'application/json',
                            'Authorization': `Bearer ${token}`
                        },
                        body: JSON.stringify({
                            slug: currentSlug,
                            type: provider,
                            contentType: 'story',
                            buyerName: buyerName,
                            tier: selectedTier(),
                            ...workParts(),
                            ...(gift ? {
                                isGift: true,
                                senderName: buyerName,
                                recipientName: gift.recipientName,
                                recipientEmail: gift.recipientEmail,
                                giftMessage: gift.giftMessage,
                                cardTheme: gift.cardTheme
                            } : {})
                        })
                    });
                    return { res: answer, data: await answer.json().catch(() => ({})) };
                };

                let attempt = await postInit(await liveToken());
                if (attempt.res.status === 401) {
                    const fresh = await renewedToken();
                    if (!fresh) {
                        askToSignInAgain();
                        return;
                    }
                    attempt = await postInit(fresh);
                    if (attempt.res.status === 401) {
                        askToSignInAgain();
                        return;
                    }
                }
                const res = attempt.res;
                const data = attempt.data;
                if (res.status === 409) {

                    if (data.error === 'recipient_already_owns') {
                        const line = 'کاربر مورد نظرتان پیش‌تر این اثر را تهیه کرده‌است.';
                        if (window.asbGift && typeof window.asbGift.showError === 'function') {
                            window.asbGift.showError(line);
                        } else {
                            notify(line);
                        }
                        return;
                    }
                    notify(data.error || '\u0634\u0645\u0627 \u0642\u0628\u0644\u0627\u064b \u062f\u0633\u062a\u0631\u0633\u06cc \u0628\u0647 \u0627\u06cc\u0646 \u0627\u062b\u0631 \u0631\u0627 \u062f\u0631\u06cc\u0627\u0641\u062a \u06a9\u0631\u062f\u0647\u200c\u0627\u06cc\u062f.');
                    markOwned();
                    return;
                }
                if (!res.ok) {
                    console.log('asb init', res.status, data);
                    notify(isPreorderBtn
                        ? 'ثبت درخواست پیش‌خرید انجام نشد. لطفاً کمی بعد دوباره تلاش کنید.'
                        : 'ثبت درخواست خرید انجام نشد. لطفاً کمی بعد دوباره تلاش کنید.');
                    return;
                }

                if (data.isGift && data.giftCode) {
                    await onPaymentLanded(data);
                    return;
                }

                if (data.needsDecision) {
                    await askAboutPendingOrder(data, provider, btnRef);
                    return;
                }

                localStorage.setItem(`asb_pending_payment_${currentSlug}`, data.trackingCode);

                renderPaymentStep(provider, data);
            } catch (err) {
                notify('خطا در برقراری ارتباط با سرور.');
            } finally {
                btnRef.innerHTML = ogText;
                btnRef.style.pointerEvents = 'auto';

                setChooserLine();
            }
        };

        const renderPaypalStep = (data) => {
            const overlay = document.getElementById('paypal-modal-overlay');
            if (!overlay) return;
            const copy = PAYMENT_COPY[paymentCopyKey('paypal')];

            const priceEl = document.getElementById('pp-price-value');
            const amountEur = data.amountEur
                || (priceEl ? priceEl.textContent.replace('€', '').trim() : '');
            if (priceEl) priceEl.textContent = `€${amountEur}`;
            const trackEl = document.getElementById('pp-tracking');
            if (trackEl) trackEl.textContent = data.trackingCode || '—';

            const emailEl = document.getElementById('pp-email');
            const copyMap = {
                'pp-copy-email': emailEl ? emailEl.textContent.trim() : '',
                'pp-copy-amount': String(amountEur),
                'pp-copy-code': data.trackingCode || ''
            };
            overlay.querySelectorAll('.c2c-copy').forEach((btn) => {
                btn.dataset.copy = copyMap[btn.id] !== undefined
                    ? copyMap[btn.id] : (btn.dataset.copy || '');
                btn.onclick = async () => {
                    const original = btn.textContent;
                    try {
                        await navigator.clipboard.writeText(btn.dataset.copy);
                        btn.textContent = 'کپی شد';
                    } catch (e) {
                        btn.textContent = 'کپی نشد';
                    }
                    setTimeout(() => { btn.textContent = original; }, 1600);
                };
            });

            const lead = overlay.querySelector('[data-pp-lead]');
            if (lead) lead.textContent = copy.lead;
            const stepsEl = overlay.querySelector('[data-pp-steps]');
            if (stepsEl) stepsEl.innerHTML = copy.steps.map((s) => `<li>${s}</li>`).join('');
            const note = overlay.querySelector('[data-pp-note]');
            if (note) note.textContent = copy.note;

            const closePaypal = () => {
                overlay.setAttribute('aria-hidden', 'true');
                overlay.classList.remove('active');
                document.body.classList.remove('asb-modal-lock');
            };
            const innerClose = document.getElementById('close-paypal-modal');
            if (innerClose) innerClose.onclick = closePaypal;
            wireCheckButtons(overlay);
            overlay.onclick = (e) => {
                if (e.target === overlay) closePaypal();
            };

            paymentModalOverlay.setAttribute('aria-hidden', 'true');
            paymentModalOverlay.classList.remove('active');
            overlay.setAttribute('aria-hidden', 'false');
            overlay.classList.add('active');
            document.body.classList.add('asb-modal-lock');

            startVerifyPolling(data.trackingCode, onPaymentLanded);
        };

        const renderPaymentStep = (provider, data) => {
            const modalBox = document.querySelector('#payment-modal-overlay .auth-modal-box');
            if (!modalBox) return;
            if (provider === 'paypal') {
                renderPaypalStep(data);
                return;
            }

            const faDigits = (s) => String(s).replace(/[0-9]/g, (d) => '۰۱۲۳۴۵۶۷۸۹'[d]);

            const cardRaw = data.cardNumber
                ? String(data.cardNumber).replace(/\D/g, '')
                : '';
            const cardShown = faDigits(cardRaw.replace(/(\d{4})(?=\d)/g, '$1 '));
            const cardBlock = cardRaw ? `
                        <div class="c2c-card">
                            <span class="c2c-card-label">شماره‌کارت:</span>
                            <span class="c2c-card-number">${cardShown}</span>
                            <span class="c2c-card-owner">به نام امیرمحمد شیرازیان</span>
                            <button type="button" class="c2c-copy" data-copy="${cardRaw}">کپی شماره‌کارت</button>
                        </div>` : '';
            const rawAmount = data.finalAmount
                ? String(data.finalAmount)
                : (data.amount ? String(data.amount) : '');

            const copyAmount = rawAmount
                ? String(Math.round(Number(rawAmount) * 10))
                : '';
            const shownAmount = rawAmount
                ? Number(rawAmount).toLocaleString('fa-IR') + ' تومان'
                : '';
            const amountBlock = rawAmount ? `
                        <div class="c2c-amount">
                            <span class="c2c-amount-label">مبلغ قابل پرداخت:</span>
                            <span class="c2c-amount-value">${shownAmount}</span>
                            <button type="button" class="c2c-copy" data-copy="${copyAmount}">کپی مبلغ</button>
                        </div>` : '';
            const closeBtnHtml = `
                        <button id="close-payment-modal-inner" class="btn-icon close-modal-btn" aria-label="بستن">
                            <svg viewBox="0 0 24 24"><line x1="18" y1="6" x2="6" y2="18"></line><line x1="6" y1="6" x2="18" y2="18"></line></svg>
                        </button>`;

            const copy = PAYMENT_COPY[paymentCopyKey(provider)];

            modalBox.innerHTML = `
                        ${closeBtnHtml}
                        <h2 class="auth-modal-title">پرداخت کارت‌به‌کارت</h2>

                        ${cardBlock}

                        ${amountBlock}

                        <p class="c2c-lead">${copy.lead}</p>

                        <ol class="c2c-steps">
                            <li>${copy.steps[0]}</li>
                            <li>${copy.steps[1]}</li>
                        </ol>

                        <div class="c2c-code">
                            <span class="c2c-code-label">کد پیگیری سفارش:</span>
                            <code class="c2c-code-value">${data.trackingCode}</code>
                            <button type="button" class="c2c-copy" data-copy="${data.trackingCode}">کپی</button>
                        </div>

                        <div class="c2c-check">
                            <button type="button" class="c2c-check-btn" data-check-payment>بررسی وضعیت پرداخت</button>
                            <p class="c2c-check-note" hidden></p>
                        </div>

                        <p class="c2c-note">${copy.note}</p>
                    `;

            modalBox.querySelectorAll('.c2c-copy').forEach(btn => {
                btn.addEventListener('click', async () => {
                    const original = btn.textContent;
                    try {
                        await navigator.clipboard.writeText(btn.dataset.copy);
                        btn.textContent = 'کپی شد';
                    } catch (e) {
                        btn.textContent = 'کپی نشد';
                    }
                    setTimeout(() => { btn.textContent = original; }, 1600);
                });
            });

            const innerClose = document.getElementById('close-payment-modal-inner');
            if (innerClose) innerClose.addEventListener('click', () => {

                paymentModalOverlay.setAttribute('aria-hidden', 'true');
                paymentModalOverlay.classList.remove('active');
                document.body.classList.remove('asb-modal-lock');
            });

            wireCheckButtons(modalBox);
            startVerifyPolling(data.trackingCode, onPaymentLanded);
        };

        wirePaymentDialog = () => {
            const tg = document.getElementById('pay-telegram-btn');
            if (tg) tg.addEventListener('click', () => handlePaymentInit('telegram'));
            const pp = document.getElementById('pay-paypal-btn');
            if (pp) pp.addEventListener('click', () => handlePaymentInit('paypal'));
            const cl = document.getElementById('close-payment-modal');
            if (cl) cl.addEventListener('click', () => {

                paymentModalOverlay.setAttribute('aria-hidden', 'true');
                paymentModalOverlay.classList.remove('active');
                document.body.classList.remove('asb-modal-lock');
            });
        };
        wirePaymentDialog();

        const pendingPaymentCode = initialSession
            ? localStorage.getItem(`asb_pending_payment_${currentSlug}`)
            : null;
        if (pendingPaymentCode) {

            (async () => {
                try {
                    const res = await fetch('/api/payment/verify', {
                        method: 'POST',
                        headers: await authHeaders(),
                        body: JSON.stringify({ trackingCode: pendingPaymentCode })
                    });
                    const data = await res.json().catch(() => ({}));
                    if (res.ok && data.success) {

                        await onPaymentLanded(data);
                    } else if (res.status === 404 || res.status === 403
                        || data.orderStatus === 'cancelled'
                        || data.orderStatus === 'failed'
                        || data.orderStatus === 'expired') {

                        localStorage.removeItem(`asb_pending_payment_${currentSlug}`);
                    } else {

                        startVerifyPolling(pendingPaymentCode, onPaymentLanded);
                    }
                } catch (e) {

                    startVerifyPolling(pendingPaymentCode, onPaymentLanded);
                }
            })();
        }

        if (verifyPaymentBtn) {
            verifyPaymentBtn.addEventListener('click', async () => {
                let trackingCode = localStorage.getItem(`asb_pending_payment_${currentSlug}`);

                if (!trackingCode) {
                    trackingCode = await showPromptModal("لطفاً کد پیگیری سفارش خود را (مانند -BUY) وارد کنید:");
                    if (!trackingCode || !trackingCode.trim().startsWith('BUY-')) {
                        return notify('کد پیگیری واردشده معتبر نیست.');
                    }
                    trackingCode = trackingCode.trim();
                }

                const ogHtml = verifyPaymentBtn.innerHTML;
                verifyPaymentBtn.innerHTML = 'در حال بررسی وضعیت پرداخت...';
                verifyPaymentBtn.style.pointerEvents = 'none';

                try {
                    const res = await fetch('/api/payment/verify', {
                        method: 'POST',
                        headers: await authHeaders(),
                        body: JSON.stringify({ trackingCode: trackingCode })
                    });

                    const data = await res.json().catch(() => ({}));
                    console.log('asb verify', res.status, data);

                    if (res.ok && data.success) {
                        notify('پرداخت تأیید شد. در حال باز کردن متن کامل...');
                        localStorage.removeItem(`asb_pending_payment_${currentSlug}`);
                        await loadNextChunk();
                    } else if (res.status === 401 || res.status === 403) {
                        notify('برای بررسی وضعیت پرداخت، ابتدا باید وارد حساب کاربری خود شوید.');
                    } else {

                        window.open(await billingHelpUrl(trackingCode), '_blank');
                    }
                } catch (err) {
                    notify('خطا در برقراری ارتباط با سرور تأیید پرداخت.');
                } finally {
                    verifyPaymentBtn.innerHTML = ogHtml;
                    verifyPaymentBtn.style.pointerEvents = 'auto';
                }
            });
        }

    } catch (err) {
        console.error('API Connection Error:', err);
    }
})();

(() => {
    const outsideBtn = document.getElementById('buy-full-btn');
    const chooser = document.getElementById('tier-chooser-overlay');
    const paywall = document.getElementById('paywall-overlay');
    const realBuy = document.getElementById('purchase-premium-btn');
    if (!outsideBtn || !chooser || !paywall || !realBuy) return;

    const body = document.getElementById('tier-chooser-body');
    const confirmBtn = document.getElementById('tier-chooser-confirm');
    const closeBtn = document.getElementById('close-tier-chooser');
    const sourceTiers = paywall.querySelector('.paywall-tiers');
    const sourceNote = paywall.querySelector('.tier-note');
    if (!body || !confirmBtn || !closeBtn || !sourceTiers || !sourceNote) return;

    let opener = null;

    const choices = () => Array.from(body.querySelectorAll('.paywall-tier-btn'));

    const laneOf = (btn) => (btn.dataset.lane || 'rial');

    const domesticBase = () => choices().find((btn) => (btn.dataset.tier || 'base') === 'base'
        && laneOf(btn) !== 'eur');

    const mirrorChoice = () => {
        const chosen = body.querySelector('.paywall-tier-btn.active') || domesticBase();
        const tier = (chosen && chosen.dataset.tier) || 'base';
        const lane = chosen ? laneOf(chosen) : 'rial';
        paywall.querySelectorAll('.paywall-tier-btn').forEach((btn) => {
            btn.classList.toggle('active',
                (btn.dataset.tier || 'base') === tier && laneOf(btn) === lane);
        });
    };

    const close = () => {
        chooser.setAttribute('aria-hidden', 'true');
        chooser.classList.remove('active');
        document.body.classList.remove('asb-modal-lock');
        if (opener && typeof opener.focus === 'function') opener.focus();
        opener = null;
    };

    const open = () => {
        opener = document.activeElement;

        body.replaceChildren(sourceTiers.cloneNode(true), sourceNote.cloneNode(true));
        choices().forEach((btn) => btn.classList.remove('active'));
        const base = domesticBase();
        if (base) base.classList.add('active');
        const label = (realBuy.innerText || realBuy.textContent || '').trim();
        if (label) confirmBtn.textContent = label;
        chooser.setAttribute('aria-hidden', 'false');
        chooser.classList.add('active');
        document.body.classList.add('asb-modal-lock');
        if (base) base.focus();
    };

    outsideBtn.addEventListener('click', (event) => {
        event.preventDefault();
        event.stopImmediatePropagation();
        open();
    });

    body.addEventListener('click', (event) => {
        const btn = typeof event.target.closest === 'function'
            ? event.target.closest('.paywall-tier-btn')
            : null;
        if (!btn || !body.contains(btn)) return;
        choices().forEach((other) => other.classList.remove('active'));
        btn.classList.add('active');
    });

    confirmBtn.addEventListener('click', () => {
        mirrorChoice();
        close();
        realBuy.click();
    });

    closeBtn.addEventListener('click', close);

    chooser.addEventListener('click', (event) => {
        if (event.target === chooser) close();
    });

    document.addEventListener('keydown', (event) => {
        if (!chooser.classList.contains('active')) return;
        if (event.key === 'Escape') {
            event.preventDefault();
            close();
            return;
        }
        if (event.key !== 'Tab') return;
        const stops = Array.from(chooser.querySelectorAll('button'));
        if (!stops.length) return;
        const first = stops[0];
        const last = stops[stops.length - 1];
        if (event.shiftKey && document.activeElement === first) {
            event.preventDefault();
            last.focus();
        } else if (!event.shiftKey && document.activeElement === last) {
            event.preventDefault();
            first.focus();
        }
    });
})();

    const carousels = document.querySelectorAll('.carousel-container');

    carousels.forEach(carousel => {
        let isDown = false;
        let isDragging = false;
        let startX;
        let scrollLeft;

        carousel.addEventListener('mousedown', (e) => {
            isDown = true;
            isDragging = false;
            carousel.classList.add('dragging');
            startX = e.pageX - carousel.offsetLeft;
            scrollLeft = carousel.scrollLeft;
            carousel.style.scrollSnapType = 'none';
        });

        carousel.addEventListener('mouseleave', () => {
            isDown = false;
            carousel.classList.remove('dragging');
            carousel.style.scrollSnapType = '';
        });

        carousel.addEventListener('mouseup', () => {
            isDown = false;
            carousel.classList.remove('dragging');
            carousel.style.scrollSnapType = '';
            setTimeout(() => { isDragging = false; }, 50);
        });

        carousel.addEventListener('mousemove', (e) => {
            if (!isDown) return;

            const x = e.pageX - carousel.offsetLeft;
            const walk = (x - startX) * 1.5;

            if (Math.abs(walk) > 5) {
                isDragging = true;
                e.preventDefault();
                carousel.scrollLeft = scrollLeft - walk;
            }
        });

        const links = carousel.querySelectorAll('a');
        links.forEach(link => {
            link.addEventListener('click', (e) => {
                if (isDragging) {
                    e.preventDefault();
                }
            });
        });

        const wrap = carousel.closest('.shelf-body, .carousel-wrap, .section') || carousel.parentElement;
        const nextBtn = wrap && wrap.querySelector('.next-arrow');
        const prevBtn = wrap && wrap.querySelector('.prev-arrow');

        if (nextBtn || prevBtn) {

            const step = () => Math.max(240, Math.round(carousel.clientWidth * 0.8));

            const isRtl = getComputedStyle(carousel).direction === 'rtl';
            const dir = isRtl ? -1 : 1;

            if (nextBtn) {
                nextBtn.addEventListener('click', () => {
                    carousel.scrollBy({ left: dir * step(), behavior: 'smooth' });
                });
            }
            if (prevBtn) {
                prevBtn.addEventListener('click', () => {
                    carousel.scrollBy({ left: -dir * step(), behavior: 'smooth' });
                });
            }

            const syncArrows = () => {
                const overflows = carousel.scrollWidth - carousel.clientWidth > 4;
                if (nextBtn) nextBtn.hidden = !overflows;
                if (prevBtn) prevBtn.hidden = !overflows;
                if (!overflows) return;

                const pos = Math.abs(carousel.scrollLeft);
                const max = carousel.scrollWidth - carousel.clientWidth;
                const atStart = pos <= 4;
                const atEnd = pos >= max - 4;
                if (nextBtn) nextBtn.classList.toggle('is-spent', atEnd);
                if (prevBtn) prevBtn.classList.toggle('is-spent', atStart);
            };
            syncArrows();
            carousel.addEventListener('scroll', syncArrows, { passive: true });
            window.addEventListener('resize', syncArrows, { passive: true });
            if ('ResizeObserver' in window) {
                new ResizeObserver(syncArrows).observe(carousel);
            }
        }
    });

const storyContent = document.querySelector('.story-body');

if (storyContent) {

    const shortFormShelf = /\/(?:main\/)?(?:magazine|flash-fiction)(?:\/|$)/.test(window.location.pathname);
    const opensInReader = storyContent.classList.contains('ereader-view-hidden');

    let currentSlug = window.location.pathname.replace(/^\/|\/$/g, '').split('/').pop();
    if (!currentSlug || currentSlug === 'home') currentSlug = 'unknown';
    let activeParagraphId = null;
    let activeUid = null;

    let readerUid = null;
    let syncTimeout = null;
    let pendingSyncData = null;

    if (shortFormShelf && !opensInReader) {
        document.body.classList.add('no-reading-progress');
    } else if (!opensInReader) {
        document.body.classList.add('has-progress-bar');
    }

    window.getStoryParagraphs = () => {
        const root = document.getElementById('ereader-fluid-engine') || storyContent;
        if (!root) return [];
        return Array.from(root.querySelectorAll('[id^="p-"]'))
            .filter(p => !p.closest('.footnote, .sources-container'));
    };

    const isStillLocked = () => !!document.getElementById('paywall-overlay');

    const streamShare = () => {
        if (window.isPremiumReader !== true || window.hasReachedEnd === true) return 1;
        const total = Number(window.premiumChunkTotal) || 0;
        const loaded = Number(window.premiumChunksLoaded) || 0;
        if (!(total > 0) || !(loaded > 0)) return null;
        return Math.min(1, loaded / total);
    };

    const isStreaming = () => window.isPremiumReader === true && window.hasReachedEnd !== true
        && streamShare() === null;

    const currentScroller = () => {
        const teaser = document.getElementById('content-teaser');
        if (teaser && teaser.scrollHeight - teaser.clientHeight > 1) return teaser;
        return document.scrollingElement || document.documentElement;
    };

    const textBounds = () => {
        const allP = window.getStoryParagraphs();
        if (!allP.length) return null;
        const scroller = currentScroller();
        const scrolled = scroller.scrollTop;
        const first = allP[0].getBoundingClientRect().top + scrolled;
        const last = allP[allP.length - 1].getBoundingClientRect().bottom + scrolled;
        const view = scroller.clientHeight;

        const span = last - first - view;
        if (span <= 0) return null;
        return { scroller, first, view, span };
    };

    const textProgress = () => {
        const bounds = textBounds();
        if (!bounds) return null;
        return Math.max(0, Math.min(100, ((bounds.scroller.scrollTop - bounds.first) / bounds.span) * 100));
    };

    window.scrollToProgress = (fraction) => {
        const bounds = textBounds();
        if (!bounds) return;
        const limit = bounds.scroller.scrollHeight - bounds.view;
        const top = Math.max(0, Math.min(limit, bounds.first + fraction * bounds.span));
        bounds.scroller.scrollTo({ top, behavior: 'auto' });
    };

    window.hasFinishedStory = () => {
        if (window.isPremiumReader && window.hasReachedEnd !== true) return false;

        const allP = window.getStoryParagraphs();
        if (!allP.length) return false;

        const bounds = textBounds();
        if (!bounds) return false;

        return allP[allP.length - 1].getBoundingClientRect().bottom <= bounds.view + 40;
    };

    window.updateProgressUI = (paragraphElement, forcePercentage = null) => {
        let progress = 0;

        if (forcePercentage !== null) {
            progress = forcePercentage;
        } else {
            const measured = textProgress();
            if (measured !== null) {
                progress = measured;
            } else {
                const allP = window.getStoryParagraphs();
                if (allP.length === 0) return 0;
                const index = allP.indexOf(paragraphElement);
                if (index === -1) return 0;
                progress = (index / (allP.length - 1)) * 100;
            }
        }

        progress = Math.max(0, Math.min(100, progress));

        const share = streamShare();
        if (share !== null && share < 1 && !isStillLocked()) progress = Math.min(98, progress * share);

        const progressFill = document.getElementById('ereader-progress-fill');
        const progressText = document.getElementById('ereader-progress-text');
        if (progressFill) progressFill.style.width = `${progress}%`;

        if (progressText) {
            if (isStillLocked()) {
                progressText.innerText = 'نمونه';
            } else if (isStreaming()) {
                progressText.innerText = 'بارگذاری';
            } else if (typeof toPersianDigits === 'function') {
                progressText.innerText = toPersianDigits(Math.round(progress)) + '٪';
            }
        }

        return Math.round(progress);
    };

    let completedCache = null;

    let sampleVerdict = null;
    const sampleMayWrite = async (uid) => {
        if (sampleVerdict !== null) return sampleVerdict;
        const isReal = (r) => !!r && r.chunk_key !== 'sample'
            && (Number(r.percentage) > 0 || !!r.is_completed);
        const store = window.asbProgressStore;
        if (store && isReal(store.cache.get(uid, currentSlug))) return (sampleVerdict = false);
        try {
            const { data, error } = await window.asbSupabase.from('reading_progress')
                .select('chunk_key, percentage, is_completed')
                .eq('user_id', uid).eq('content_slug', currentSlug).limit(1);
            if (error || !Array.isArray(data)) return false;
            sampleVerdict = !isReal(data[0]);
        } catch (e) {
            return false;
        }
        return sampleVerdict;
    };

    const readCompletedFlag = async (userId) => {
        if (completedCache !== null) return completedCache;
        const { data } = await window.asbSupabase
            .from('reading_progress')
            .select('is_completed')
            .eq('user_id', userId)
            .eq('content_slug', currentSlug)
            .maybeSingle();
        completedCache = !!(data && data.is_completed);
        return completedCache;
    };

    window.setWorkCompleted = async (completed) => {
        if (!window.asbSupabase) return false;
        const { data: { session } } = await window.asbSupabase.auth.getSession();
        if (!session) return false;

        const store = window.asbProgressStore;
        if (!store || store.userId() !== String(session.user.id)) return false;
        const row = {
            user_id: session.user.id,
            content_slug: currentSlug,
            chunk_key: 'full',
            paragraph_id: activeParagraphId || 'start',
            percentage: completed ? 100 : 0,
            is_completed: completed,
            updated_at: new Date().toISOString()
        };
        const { error } = await window.asbSupabase
            .from('reading_progress')
            .upsert(row, { onConflict: 'user_id, content_slug' });
        if (error) return false;
        completedCache = completed;
        if (!completed) store.remove(currentSlug);
        store.cache.put(session.user.id, row);
        return true;
    };

    window.isWorkCompleted = async () => {
        if (!window.asbSupabase) return false;
        const { data: { session } } = await window.asbSupabase.auth.getSession();
        if (!session) return false;
        return readCompletedFlag(session.user.id);
    };

    window.syncProgressToDB = async (pct, pId) => {
        if (!window.asbSupabase) return;

        const sample = isStillLocked();
        if (!sample && isStreaming()) return;
        if (window.navigator && window.navigator.onLine === false) return;
        const store = window.asbProgressStore;
        if (!store || !store.userId()) return;
        const { data: { session } } = await window.asbSupabase.auth.getSession();
        if (session) {
            if (readerUid !== null && readerUid !== String(session.user.id)) return;
            if (store.userId() !== String(session.user.id)) return;

            if (sample && !(await sampleMayWrite(session.user.id))) return;
            const alreadyDone = sample ? false : await readCompletedFlag(session.user.id);

            const nowDone = !sample && (completedCache === true || alreadyDone && completedCache !== false || pct >= 99);
            if (!sample) completedCache = nowDone;
            const row = {
                user_id: session.user.id,
                content_slug: currentSlug,
                chunk_key: sample ? 'sample' : 'full',
                paragraph_id: pId,
                percentage: sample ? 1 : pct,
                is_completed: nowDone,
                updated_at: new Date().toISOString()
            };
            const { error } = await window.asbSupabase
                .from('reading_progress')
                .upsert(row, { onConflict: 'user_id, content_slug' });

            if (!error) store.cache.put(session.user.id, row);

            if (!error && nowDone && !alreadyDone && window.asbReadingTime) window.asbReadingTime.finished();

            if (!sample && pct >= 100) {
                const { error: entError } = await window.asbSupabase.from('entitlements').insert({
                    user_id: session.user.id,
                    content_slug: currentSlug,
                    access_type: 'saved'
                });
                if (entError && !String(entError.message || '').includes('duplicate')) {
                    console.error('Auto-add to library error:', entError);
                }
            }
        }
    };

    const record = (pct, pId) => {
        if (!pId) return;
        const store = window.asbProgressStore;
        if (!store) return;
        const uid = store.userId();
        if (!uid) return;
        if (readerUid !== null && readerUid !== uid) return;

        if (store.isRecordBlocked()) return;
        activeParagraphId = pId;
        activeUid = uid;
        store.write(currentSlug, pId, Date.now());
        if (!isStillLocked() && isStreaming()) return;

        pendingSyncData = { pct, pId: activeParagraphId };
        clearTimeout(syncTimeout);
        syncTimeout = setTimeout(() => {
            window.syncProgressToDB(pct, activeParagraphId);
            pendingSyncData = null;
        }, 2000);
    };

    window.getReaderPositionId = () => {
        const store = window.asbProgressStore;
        if (!store) return null;
        const uid = store.userId();
        if (!uid) return null;
        if (activeParagraphId && activeUid === uid) return activeParagraphId;
        return store.readPosition(currentSlug) || null;
    };

    window.paragraphObserver = new IntersectionObserver((entries) => {
        if (window.isRestoringScroll) return;

        const nearBottom = window.hasFinishedStory();

        let finalId = null;
        let finalPct = null;

        if (nearBottom) {
            const allP = window.getStoryParagraphs();
            const lastP = allP[allP.length - 1];
            if (lastP) {
                finalId = lastP.id;
                finalPct = window.updateProgressUI(lastP, 100);
            }
        } else {
            let topEntry = null;
            entries.forEach(entry => {
                if (entry.isIntersecting) {
                    if (!topEntry || entry.boundingClientRect.top < topEntry.boundingClientRect.top) {
                        topEntry = entry;
                    }
                }
            });
            if (topEntry) {
                finalId = topEntry.target.id;
                finalPct = window.updateProgressUI(topEntry.target);
            }
        }

        if (finalId) record(finalPct, finalId);
    }, {

        root: null,
        rootMargin: '-10% 0px -80% 0px',
        threshold: 0
    });

    window.initProgressTracker = () => {
        const store = window.asbProgressStore;
        readerUid = store ? store.userId() : null;
        const paragraphs = window.getStoryParagraphs();
        paragraphs.forEach(p => {
            window.paragraphObserver.unobserve(p);
            window.paragraphObserver.observe(p);
        });

        const pct = window.updateProgressUI(paragraphs[0]);
        if (activeParagraphId) record(pct, activeParagraphId);
    };

    let bottomCheckTimeout = null;
    const onScroll = () => {
        window.updateProgressUI(null);
        if (window.isRestoringScroll) return;
        const store = window.asbProgressStore;
        if (store) store.noteScroll();
        clearTimeout(bottomCheckTimeout);
        bottomCheckTimeout = setTimeout(() => {
            if (!window.hasFinishedStory()) return;
            const allP = window.getStoryParagraphs();
            const lastP = allP[allP.length - 1];
            if (lastP) record(100, lastP.id);
        }, 150);
    };

    const eReaderScrollRoot = document.getElementById('content-teaser');
    if (eReaderScrollRoot) eReaderScrollRoot.addEventListener('scroll', onScroll, { passive: true });
    window.addEventListener('scroll', onScroll, { passive: true });

    document.addEventListener('visibilitychange', () => {
        if (document.visibilityState === 'hidden' && pendingSyncData) {
            window.syncProgressToDB(pendingSyncData.pct, pendingSyncData.pId);
            pendingSyncData = null;
        }
    });
}

(() => {
    const body = document.querySelector('.story-body');
    if (!body) return;

    let slug = window.location.pathname.replace(/^\/|\/$/g, '').split('/').pop();
    if (!slug || slug === 'home') return;

    const TICK = 15;
    const IDLE = 120 * 1000;
    const FLUSH = 60 * 1000;

    const tehranDay = new Intl.DateTimeFormat('en-CA', { timeZone: 'Asia/Tehran', year: 'numeric', month: '2-digit', day: '2-digit' });
    const today = () => tehranDay.format(new Date());

    let lastInput = Date.now();
    const touched = () => { lastInput = Date.now(); };
    ['scroll', 'wheel', 'keydown', 'pointerdown', 'touchstart'].forEach((type) => {
        window.addEventListener(type, touched, { passive: true, capture: true });
    });

    const textOnScreen = () => {
        const root = document.getElementById('ereader-fluid-engine') || body;
        if (!root || root.offsetParent === null && getComputedStyle(root).position !== 'fixed') return false;
        const r = root.getBoundingClientRect();
        return r.height > 0 && r.bottom > 0 && r.top < window.innerHeight;
    };

    let pending = 0;
    let pendingDay = today();
    let lastFlush = Date.now();

    const send = async (seconds, finished, day) => {
        if (!window.asbSupabase) return false;
        try {
            const { data } = await window.asbSupabase.auth.getSession();
            if (!data || !data.session) return false;
            const { error } = await window.asbSupabase.rpc('add_reading_seconds', {
                p_slug: slug, p_day: day, p_seconds: seconds, p_finished: !!finished
            });
            return !error;
        } catch (e) {
            return false;
        }
    };

    const flush = () => {
        if (pending <= 0) return;
        const seconds = Math.min(pending, 900);
        const day = pendingDay;
        pending -= seconds;
        lastFlush = Date.now();
        send(seconds, false, day).then((ok) => {
            if (!ok && day === pendingDay) pending += seconds;
        });
    };

    setInterval(() => {
        const day = today();
        if (day !== pendingDay) { flush(); pending = 0; pendingDay = day; }
        if (document.visibilityState === 'visible'
            && Date.now() - lastInput < IDLE
            && textOnScreen()) {
            pending += TICK;
        }
        if (Date.now() - lastFlush >= FLUSH) flush();
    }, TICK * 1000);

    document.addEventListener('visibilitychange', () => {
        if (document.visibilityState === 'hidden') flush();
    });
    window.addEventListener('pagehide', flush);

    window.asbReadingTime = {
        finished: () => send(0, true, today())
    };
})();

    const annotationSyncKey = () => `asb_highlights_${typeof currentPath !== 'undefined' ? currentPath : window.location.pathname}`;

    const annotationSyncSlug = () => {
        let slug = window.location.pathname.replace(/^\/|\/$/g, '').split('/').pop();
        if (!slug || slug === 'home') slug = 'unknown';
        return slug;
    };

    const annotationRemoteFormat = (highlights, notes) => {
        const notesByHighlight = new Map();
        (Array.isArray(notes) ? notes : []).slice().sort((left, right) => {
            const leftAt = String(left.created_at || '');
            const rightAt = String(right.created_at || '');
            if (leftAt !== rightAt) return leftAt < rightAt ? -1 : 1;
            return String(left.id || '') < String(right.id || '') ? -1 : 1;
        }).forEach((note) => {
            if (!note || !note.highlight_id || notesByHighlight.has(note.highlight_id)) return;
            notesByHighlight.set(note.highlight_id, note);
        });

        return (Array.isArray(highlights) ? highlights : []).map((highlight) => {
            const note = notesByHighlight.get(highlight.id) || null;
            return {
                id: highlight.id,
                paragraphId: highlight.paragraph_id,
                startOffset: highlight.start_offset,
                endOffset: highlight.end_offset,
                text: highlight.selected_text || '',
                color: highlight.color,
                isNote: !!note,
                noteData: note ? note.note_text : null,
                noteId: note ? note.id : null
            };
        });
    };

    window.asbCloudSync = {
        pushHighlights(localData) {
            clearTimeout(window._asbHlSyncTimeout);
            window._asbHlSyncTimeout = setTimeout(async () => {
                if (!window.asbSupabase || !window.asbAnnotationDeletion) return;
                const { data: { session } } = await window.asbSupabase.auth.getSession();
                if (!session) return;

                const user_id = session.user.id;
                const currentSlug = annotationSyncSlug();
                const readerKey = annotationSyncKey();
                const deletion = window.asbAnnotationDeletion;
                const merge = window.asbAnnotationMerge;

                try {
                    const prepared = deletion.prepareWork(readerKey, currentSlug, user_id);
                    if (prepared.action === 'pending_transfer_failed') return;

                    const pendingBeforeFlush = deletion.readPending(user_id, currentSlug);
                    const pendingAfterFlush = await deletion.flushPending(user_id, currentSlug, readerKey);
                    const blocked = merge.mergePendingDeletions(pendingBeforeFlush, pendingAfterFlush);
                    const tombstones = await deletion.readTombstones(user_id, currentSlug);
                    if (tombstones === null) return;

                    const source = prepared.action === 'switch_account' || !Array.isArray(localData)
                        ? prepared.local
                        : localData;
                    const active = merge.mergeWithTombstones(source, [], blocked, tombstones);
                    const highlightsToUpsert = active.map(item => ({
                        id: item.id,
                        user_id: user_id,
                        content_slug: currentSlug,
                        chunk_key: 'full',
                        paragraph_id: item.paragraphId,
                        start_offset: item.startOffset,
                        end_offset: item.endOffset,
                        color: item.color,
                        selected_text: item.text
                    }));

                    if (highlightsToUpsert.length > 0) {
                        const { error: highlightError } = await window.asbSupabase
                            .from('highlights')
                            .upsert(highlightsToUpsert, { onConflict: 'id' });
                        if (highlightError) throw highlightError;
                    }

                    const { data: existingNotes, error: noteReadError } = await window.asbSupabase
                        .from('notes')
                        .select('id, highlight_id, note_text, created_at')
                        .eq('content_slug', currentSlug)
                        .eq('user_id', user_id);
                    if (noteReadError) throw noteReadError;

                    const noteRows = merge.buildNoteWrites(active, existingNotes, user_id, currentSlug);
                    if (noteRows.length > 0) {
                        const { error: noteError } = await window.asbSupabase
                            .from('notes')
                            .upsert(noteRows, { onConflict: 'id' });
                        if (noteError) throw noteError;
                    }
                } catch (err) {
                    console.error('Cloud Sync Push Error:', err);
                }
            }, 1500);
        },

        async pushBookmarks() {
            const sync = window.asbBookmarkSync;
            const merge = window.asbAnnotationMerge;
            if (!window.asbSupabase || !sync || !merge) return false;
            const { data: { session } } = await window.asbSupabase.auth.getSession();
            if (!session) return false;

            const user_id = session.user.id;
            const currentSlug = sync.currentSlug();
            if (!currentSlug || currentSlug === 'unknown') return false;

            try {

                const pendingBeforeFlush = sync.readPending(currentSlug);
                const pendingAfterFlush = await sync.flushPending(user_id, currentSlug);
                if (pendingAfterFlush === null) return false;
                const pending = merge.mergePendingDeletions(pendingBeforeFlush, pendingAfterFlush);

                const tombstones = await sync.readTombstones(user_id, currentSlug);
                if (tombstones === null) return false;

                const local = sync.readLocalBookmarks();
                const plan = merge.filterBookmarksForPush(local, pending, tombstones);

                const rows = plan.bookmarks.map(item => ({
                    user_id: user_id,
                    content_slug: currentSlug,
                    chunk_key: 'full',
                    paragraph_id: String(item.id)
                }));
                if (rows.length > 0) {
                    const { error } = await window.asbSupabase
                        .from('bookmarks')
                        .upsert(rows, { onConflict: 'user_id, content_slug, chunk_key, paragraph_id' });
                    if (error) throw error;
                }

                if (plan.tombstoneIds.length > 0) {
                    const cleared = await sync.deleteTombstones(
                        user_id,
                        currentSlug,
                        plan.tombstoneIds
                    );
                    if (!cleared) throw new Error('bookmark tombstone cleanup failed');
                }

                const kept = plan.bookmarks.map(({ readdedAt, ...item }) => item);
                sync.writeLocalBookmarks(kept);
                return true;
            } catch (err) {
                console.error('Bookmark push error:', err);
                return false;
            }
        },

        async pullBookmarks() {
            const sync = window.asbBookmarkSync;
            const merge = window.asbAnnotationMerge;
            if (!window.asbSupabase || !sync || !merge) return false;
            const { data: { session } } = await window.asbSupabase.auth.getSession();
            if (!session) return false;

            const user_id = session.user.id;
            const currentSlug = sync.currentSlug();
            if (!currentSlug || currentSlug === 'unknown') return false;

            try {
                const pendingBeforeFlush = sync.readPending(currentSlug);
                const pendingAfterFlush = await sync.flushPending(user_id, currentSlug);
                if (pendingAfterFlush === null) return false;
                const pending = merge.mergePendingDeletions(pendingBeforeFlush, pendingAfterFlush);

                const tombstones = await sync.readTombstones(user_id, currentSlug);
                if (tombstones === null) return false;

                const { data, error } = await window.asbSupabase
                    .from('bookmarks')
                    .select('id, paragraph_id, chunk_key, created_at')
                    .eq('content_slug', currentSlug)
                    .eq('user_id', user_id);
                if (error) throw error;

                const remoteRows = Array.isArray(data) ? data : [];
                const remote = remoteRows.map((row) => {
                    if (!row || row.paragraph_id === undefined || row.paragraph_id === null) return null;
                    const paragraphId = String(row.paragraph_id);
                    const element = document.getElementById(paragraphId);
                    const createdAt = Date.parse(row.created_at || '');
                    return {
                        id: paragraphId,
                        text: element
                            ? (element.textContent || '').trim().substring(0, 90)
                            : paragraphId,
                        at: Number.isFinite(createdAt) ? createdAt : Date.now()
                    };
                }).filter(Boolean);

                const local = sync.readLocalBookmarks();
                const merged = merge.mergeBookmarkSets(local, remote, pending, tombstones);
                if (!sync.writeLocalBookmarks(merged)) return false;

                const keptIds = new Set(merged.map(item => String(item.id)));
                const resurrected = Array.from(new Set(
                    remoteRows
                        .map(row => row && row.paragraph_id)
                        .filter(id => id !== undefined && id !== null && !keptIds.has(String(id)))
                        .map(String)
                ));
                if (resurrected.length > 0) {
                    const { error: cleanupError } = await window.asbSupabase
                        .from('bookmarks')
                        .delete()
                        .eq('user_id', user_id)
                        .eq('content_slug', currentSlug)
                        .in('paragraph_id', resurrected);
                    if (cleanupError) {
                        console.error('Bookmark tombstone cleanup error:', cleanupError);
                    }
                }

                await window.asbCloudSync.pushBookmarks();
                return merged.length > 0;
            } catch (err) {
                console.error('Bookmark pull error:', err);
                return false;
            }
        },

        async pullHighlights() {
            if (!window.asbSupabase || !window.asbAnnotationDeletion || !window.asbAnnotationMerge) return false;
            const { data: { session } } = await window.asbSupabase.auth.getSession();
            if (!session) return false;

            const currentSlug = annotationSyncSlug();
            if (currentSlug === 'unknown') return false;

            try {
                const readerKey = annotationSyncKey();
                const deletion = window.asbAnnotationDeletion;
                const merge = window.asbAnnotationMerge;

                const prepared = deletion.prepareWork(readerKey, currentSlug, session.user.id);
                if (prepared.action === 'pending_transfer_failed') return false;
                const pending = await deletion.flushPending(session.user.id, currentSlug, readerKey);
                const tombstones = await deletion.readTombstones(session.user.id, currentSlug);
                if (tombstones === null) return false;

                const { data: highlights, error: hlError } = await window.asbSupabase
                    .from('highlights')
                    .select('*')
                    .eq('content_slug', currentSlug)
                    .eq('user_id', session.user.id);
                if (hlError) throw hlError;

                const { data: notes, error: noteError } = await window.asbSupabase
                    .from('notes')
                    .select('*')
                    .eq('content_slug', currentSlug)
                    .eq('user_id', session.user.id);
                if (noteError) throw noteError;

                const resurrected = (Array.isArray(highlights) ? highlights : [])
                    .map(row => row && row.id)
                    .filter(id => id !== undefined && id !== null && tombstones.has(String(id)));
                if (resurrected.length) {
                    const { error: cleanupError } = await window.asbSupabase
                        .from('highlights')
                        .delete()
                        .eq('user_id', session.user.id)
                        .eq('content_slug', currentSlug)
                        .in('id', resurrected);
                    if (cleanupError) {
                        console.error('Cloud Sync Tombstone Cleanup Error:', cleanupError);
                    }
                }

                const local = deletion.readAnnotations(readerKey);
                const remote = annotationRemoteFormat(highlights, notes);
                const localForMerge = merge.withoutTombstoned(local, tombstones);
                const remoteForMerge = merge.withoutTombstoned(remote, tombstones);

                if (localForMerge.length !== local.length) {
                    const cleared = deletion.writeAnnotations(readerKey, localForMerge);
                    if (!cleared) return false;
                }
                if (localForMerge.length && remoteForMerge.length) {
                    deletion.snapshot(readerKey, 'before first cloud merge');
                }

                const merged = merge.mergeWithTombstones(
                    localForMerge,
                    remoteForMerge,
                    pending,
                    tombstones
                );
                const written = deletion.writeAnnotations(readerKey, merged);
                if (!written) return false;

                if (merged.length && window.asbCloudSync) window.asbCloudSync.pushHighlights(merged);
                return merged.length > 0;
            } catch (err) {
                console.error('Cloud Sync Pull Error:', err);
                return false;
            }
        },

        async checkLibraryStatus(slug, btnElement) {
            if (!window.asbSupabase) return;
            const { data: { session } } = await window.asbSupabase.auth.getSession();
            if (!session) return;

            try {

                const { data, error } = await window.asbSupabase
                    .from('entitlements')
                    .select('id, access_type')
                    .eq('user_id', session.user.id)
                    .eq('content_slug', slug)
                    .limit(1);

                if (error) throw error;

                const row = Array.isArray(data) && data.length ? data[0] : null;
                if (row && btnElement) {
                    btnElement.classList.add('is-saved');
                    const textSpan = btnElement.querySelector('.library-btn-text');
                    if (textSpan) textSpan.innerText = 'در کتابخانه';

                    if (row.access_type !== 'saved') {
                        btnElement.classList.add('is-owned');
                        btnElement.disabled = true;
                        btnElement.setAttribute('title', 'این اثر برای همیشه در کتابخانه‌ی شماست.');
                    }
                }
            } catch (err) {
                console.error('Check Library Error:', err);
            }
        },

        async getLibraryState(slug) {
            if (!window.asbSupabase) return null;
            const { data: { session } } = await window.asbSupabase.auth.getSession();
            if (!session) return null;
            const { data, error } = await window.asbSupabase
                .from('entitlements')
                .select('id, access_type')
                .eq('user_id', session.user.id)
                .eq('content_slug', slug)
                .limit(1);
            if (error) throw error;
            const row = Array.isArray(data) && data.length ? data[0] : null;
            return {

                saved: !!row && row.access_type === 'saved',
                owned: !!row && row.access_type !== 'saved'
            };
        },

        async setLibrarySaved(slug, shouldSave) {
            if (!window.asbSupabase) return false;
            const { data: { session } } = await window.asbSupabase.auth.getSession();
            if (!session) return false;
            try {
                if (shouldSave) {
                    const { error } = await window.asbSupabase.from('entitlements').insert({
                        user_id: session.user.id,
                        content_slug: slug,
                        access_type: 'saved'
                    });

                    if (error && !String(error.message || '').includes('duplicate')) throw error;
                } else {
                    const { error } = await window.asbSupabase.from('entitlements')
                        .delete()
                        .eq('user_id', session.user.id)
                        .eq('content_slug', slug)
                        .eq('access_type', 'saved');
                    if (error) throw error;
                }
                return true;
            } catch (err) {
                console.error('Set Library Error:', err);
                return false;
            }
        },

        async toggleLibrary(slug, btnElement) {
            if (!window.asbSupabase) return;
            const { data: { session } } = await window.asbSupabase.auth.getSession();
            if (!session) return;

            const isCurrentlySaved = btnElement.classList.contains('is-saved');
            const textSpan = btnElement.querySelector('.library-btn-text');

            if (isCurrentlySaved) {
                btnElement.classList.remove('is-saved');
                if (textSpan) textSpan.innerText = 'افزودن به کتابخانه';
            } else {
                btnElement.classList.add('is-saved');
                if (textSpan) textSpan.innerText = 'در کتابخانه';
            }

            const say = (msg) => {
                if (typeof window.asbToast === 'function') window.asbToast(msg);
            };

            try {
                if (isCurrentlySaved) {
                    const { error } = await window.asbSupabase.from('entitlements')
                        .delete()
                        .eq('user_id', session.user.id)
                        .eq('content_slug', slug)
                        .eq('access_type', 'saved');
                    if (error) throw error;
                } else {
                    const { error } = await window.asbSupabase.from('entitlements').insert({
                        user_id: session.user.id,
                        content_slug: slug,
                        access_type: 'saved'
                    });
                    if (error) throw error;
                }
                say(isCurrentlySaved ? 'از کتابخانه حذف شد.' : 'به کتابخانه افزوده شد.');
            } catch (err) {
                console.error('Toggle Library Error:', err);
                say('تغییرات ثبت نشد. لطفاً دوباره تلاش کنید.');
                if (isCurrentlySaved) {
                    btnElement.classList.add('is-saved');
                    if (textSpan) textSpan.innerText = 'در کتابخانه';
                } else {
                    btnElement.classList.remove('is-saved');
                    if (textSpan) textSpan.innerText = 'افزودن به کتابخانه';
                }
            }
        }
    };

    const initLibraryButtons = () => {
        const libraryBtns = document.querySelectorAll('.btn-library-toggle');
        if (libraryBtns.length > 0) {
            let currentSlug = window.location.pathname.replace(/^\/|\/$/g, '').split('/').pop();
            if (!currentSlug || currentSlug === 'home') currentSlug = 'unknown';

            libraryBtns.forEach(btn => {
                setTimeout(() => {
                    if (window.asbCloudSync && window.asbCloudSync.checkLibraryStatus) {
                        window.asbCloudSync.checkLibraryStatus(currentSlug, btn);
                    }
                }, 1000);

                btn.addEventListener('click', (e) => {
                    e.preventDefault();
                    if (window.asbCloudSync && window.asbCloudSync.toggleLibrary) {
                        window.asbCloudSync.toggleLibrary(currentSlug, btn);
                    }
                });
            });
        }
    };

    initLibraryButtons();

(function (root, factory) {
    'use strict';

    const api = factory();
    if (typeof module === 'object' && module.exports) module.exports = api;
    if (root) root.asbAnnotationMerge = api;
})(typeof window !== 'undefined' ? window : null, function () {
    'use strict';

    const annotationId = (item) => {
        if (!item || typeof item !== 'object' || item.id === undefined || item.id === null) return null;
        return String(item.id);
    };

    const pendingId = (item) => {
        if (typeof item === 'string') return item;
        return annotationId(item);
    };

    const listOf = (value) => Array.isArray(value) ? value : [];

    const tombstoneIdSet = (tombstones) => {
        const ids = new Set();
        const add = (value) => {
            if (value === undefined || value === null) return;
            const id = value && typeof value === 'object' && 'highlight_id' in value
                ? value.highlight_id
                : value;
            if (id !== undefined && id !== null) ids.add(String(id));
        };
        if (tombstones && typeof tombstones.forEach === 'function') tombstones.forEach(add);
        else listOf(tombstones).forEach(add);
        return ids;
    };

    function withoutTombstoned(annotations, tombstones) {
        const blocked = tombstoneIdSet(tombstones);
        if (!blocked.size) return listOf(annotations);
        return listOf(annotations).filter(item =>
            item && !blocked.has(String(item.id))
        );
    }

    function mergeWithTombstones(localAnnotations, remoteAnnotations, pendingDeletions, tombstones) {
        return mergeAnnotationSets(
            withoutTombstoned(localAnnotations, tombstones),
            withoutTombstoned(remoteAnnotations, tombstones),
            pendingDeletions
        );
    }

    function mergeAnnotationSets(localAnnotations, remoteAnnotations, pendingDeletions) {
        const blocked = new Set(listOf(pendingDeletions).map(pendingId).filter(Boolean));
        const merged = new Map();

        listOf(remoteAnnotations).forEach((item) => {
            const id = annotationId(item);
            if (!id || blocked.has(id)) return;
            merged.set(id, item);
        });

        listOf(localAnnotations).forEach((item) => {
            const id = annotationId(item);
            if (!id || blocked.has(id)) return;
            const remote = merged.get(id);
            const localHasNote = !!(item.isNote && item.noteData);
            const remoteHasNote = !!(remote && remote.isNote && remote.noteData);

            let next;
            if (!localHasNote && remoteHasNote) {
                next = {
                    ...item,
                    id,
                    isNote: true,
                    noteData: remote.noteData,
                    noteId: remote.noteId || null
                };
            } else if (remote && !item.noteId && remote.noteId) {
                next = { ...item, id, noteId: remote.noteId };
            } else {
                next = { ...item, id };
            }
            merged.set(id, next);
        });

        return Array.from(merged.values());
    }

    function mergeRenderedAnnotations(storedAnnotations, renderedAnnotations) {
        const merged = new Map();

        listOf(storedAnnotations).forEach((item) => {
            const id = annotationId(item);
            if (id) merged.set(id, item);
        });

        listOf(renderedAnnotations).forEach((item) => {
            const id = annotationId(item);
            if (!id) return;
            const stored = merged.get(id);
            const next = stored && stored.noteId && !item.noteId
                ? { ...item, id, noteId: stored.noteId }
                : { ...item, id };
            merged.set(id, next);
        });

        return Array.from(merged.values());
    }

    function removeAnnotationById(annotations, id) {
        const wanted = String(id);
        return listOf(annotations).filter(item => annotationId(item) !== wanted);
    }

    function noteOrder(left, right) {
        const leftAt = String(left && left.created_at || '');
        const rightAt = String(right && right.created_at || '');
        if (leftAt !== rightAt) return leftAt < rightAt ? -1 : 1;
        return String(left && left.id || '') < String(right && right.id || '') ? -1 : 1;
    }

    function buildNoteWrites(localAnnotations, existingNotes, userId, contentSlug) {
        const byHighlight = new Map();
        listOf(existingNotes).forEach((note) => {
            if (!note || !note.highlight_id) return;
            const key = String(note.highlight_id);
            if (!byHighlight.has(key)) byHighlight.set(key, []);
            byHighlight.get(key).push(note);
        });
        byHighlight.forEach(notes => notes.sort(noteOrder));

        const unique = mergeAnnotationSets(localAnnotations, []);
        const writes = new Map();

        unique.forEach((item) => {
            if (!item.isNote || !item.noteData) return;
            const highlightId = annotationId(item);
            if (!highlightId) return;

            const candidates = byHighlight.get(highlightId) || [];
            const preferred = item.noteId
                ? candidates.find(note => String(note.id) === String(item.noteId))
                : null;
            const existing = preferred || candidates[0] || null;
            const id = existing ? String(existing.id) : String(item.noteId || highlightId);

            writes.set(id, {
                id,
                user_id: userId,
                content_slug: contentSlug,
                chunk_key: 'full',
                paragraph_id: item.paragraphId,
                highlight_id: highlightId,
                note_text: item.noteData,
                is_private: true
            });
        });

        return Array.from(writes.values());
    }

    function resolveAnnotationOwnership(storedOwner, sessionUserId) {
        if (!sessionUserId) return 'signed_out';
        if (!storedOwner) return 'adopt_legacy';
        if (storedOwner === 'anonymous') return 'adopt_anonymous';
        if (storedOwner === sessionUserId) return 'same_owner';
        return 'switch_account';
    }

    function pendingKey(item) {
        if (!item || !item.id) return null;
        return `${item.owner || ''}\u0000${item.contentSlug || ''}\u0000${item.id}`;
    }

    function mergePendingDeletions(existingDeletions, addedDeletions) {
        const merged = new Map();
        listOf(existingDeletions).forEach((item) => {
            const key = pendingKey(item);
            if (key) merged.set(key, item);
        });
        listOf(addedDeletions).forEach((item) => {
            const key = pendingKey(item);
            if (key) merged.set(key, item);
        });
        return Array.from(merged.values());
    }

    function acknowledgePendingDeletions(pendingDeletions, acknowledgedIds) {
        const acknowledged = new Set(listOf(acknowledgedIds).map(String));
        return listOf(pendingDeletions).filter(item => !acknowledged.has(String(item && item.id)));
    }

    const bookmarkId = (item) => {
        if (!item || typeof item !== 'object') return null;
        if (item.id === undefined || item.id === null || String(item.id) === '') return null;
        return String(item.id);
    };

    const timestampOf = (value) => {
        if (typeof value === 'number') return Number.isFinite(value) ? value : 0;
        if (value === undefined || value === null || value === '') return 0;
        const parsed = Date.parse(value);
        return Number.isFinite(parsed) ? parsed : 0;
    };

    function latestBookmarkTombstones(tombstones) {
        const latest = new Map();
        listOf(tombstones).forEach((row) => {
            if (!row || row.paragraph_id === undefined || row.paragraph_id === null) return;
            const paragraphId = String(row.paragraph_id);
            const at = timestampOf(row.deleted_at);
            const current = latest.get(paragraphId);
            if (current) {
                if (current.at > at) return;
                if (current.at === at && String(current.row.id) >= String(row.id)) return;
            }
            latest.set(paragraphId, { paragraphId, at, row });
        });
        return latest;
    }

    function bookmarkPendingMap(pendingDeletions) {
        const pending = new Map();
        listOf(pendingDeletions).forEach((entry) => {
            const id = entry && entry.id !== undefined && entry.id !== null
                ? String(entry.id)
                : null;
            if (id) pending.set(id, entry);
        });
        return pending;
    }

    const bookmarkReaddedAt = (item) => timestampOf(item && item.readdedAt);

    function bookmarkSurvivesTombstone(bookmark, tombstone) {
        if (!tombstone) return true;
        return bookmarkReaddedAt(bookmark) > tombstone.at;
    }

    function bookmarkSurvivesPending(bookmark, pending) {
        if (!pending) return true;
        return bookmarkReaddedAt(bookmark) > timestampOf(pending.at);
    }

    function tombstoneIdsForParagraph(tombstones, paragraphId) {
        const wanted = String(paragraphId);
        return listOf(tombstones)
            .filter(row => row
                && row.id !== undefined && row.id !== null
                && row.paragraph_id !== undefined && row.paragraph_id !== null
                && String(row.paragraph_id) === wanted)
            .map(row => String(row.id));
    }

    function filterBookmarksForPush(localBookmarks, pendingDeletions, tombstones) {
        const pending = bookmarkPendingMap(pendingDeletions);
        const latest = latestBookmarkTombstones(tombstones);
        const bookmarks = [];
        const tombstoneIds = [];

        listOf(localBookmarks).forEach((item) => {
            const id = bookmarkId(item);
            if (!id) return;
            const waiting = pending.get(id);
            if (waiting && !bookmarkSurvivesPending(item, waiting)) return;
            const tombstone = latest.get(id);
            if (tombstone && !bookmarkSurvivesTombstone(item, tombstone)) return;
            bookmarks.push(item);
            if (tombstone) tombstoneIds.push(...tombstoneIdsForParagraph(tombstones, id));
        });

        return {
            bookmarks,
            tombstoneIds: Array.from(new Set(tombstoneIds))
        };
    }

    function mergeBookmarkSets(localBookmarks, remoteBookmarks, pendingDeletions, tombstones) {
        const pending = bookmarkPendingMap(pendingDeletions);
        const latest = latestBookmarkTombstones(tombstones);
        const merged = new Map();

        listOf(localBookmarks).forEach((item) => {
            const id = bookmarkId(item);
            if (!id) return;
            const waiting = pending.get(id);
            if (waiting && !bookmarkSurvivesPending(item, waiting)) return;
            const tombstone = latest.get(id);
            if (tombstone && !bookmarkSurvivesTombstone(item, tombstone)) return;
            merged.set(id, item);
        });

        listOf(remoteBookmarks).forEach((item) => {
            const id = bookmarkId(item);
            if (!id || merged.has(id)) return;
            if (pending.has(id) || latest.has(id)) return;
            merged.set(id, item);
        });

        return Array.from(merged.values());
    }

    return {
        mergeAnnotationSets,
        mergeWithTombstones,
        withoutTombstoned,
        mergeRenderedAnnotations,
        removeAnnotationById,
        buildNoteWrites,
        resolveAnnotationOwnership,
        mergePendingDeletions,
        acknowledgePendingDeletions,
        latestBookmarkTombstones,
        bookmarkSurvivesPending,
        bookmarkSurvivesTombstone,
        filterBookmarksForPush,
        mergeBookmarkSets
    };
});

(function (root) {
    'use strict';

    if (!root) return;

    const READER_PREFIX = 'asb_highlights_';
    const OWNER_PREFIX = 'asb_annotation_owner_';
    const RECOVERY_PREFIX = 'asb_annotation_recovery_';
    const ARCHIVE_PREFIX = 'asb_annotation_account_';
    const PENDING_PREFIX = 'asb_annotation_deletes_';
    const ANONYMOUS_OWNER = 'anonymous';
    const UUID_PATTERN = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

    const listOf = (value) => Array.isArray(value) ? value : [];
    const isUuid = (value) => UUID_PATTERN.test(
        value === undefined || value === null ? '' : String(value)
    );

    const readText = (key) => {
        try { return localStorage.getItem(key); } catch (e) { return null; }
    };

    const writeText = (key, value) => {
        try { localStorage.setItem(key, value); return true; } catch (e) { return false; }
    };

    const removeText = (key) => {
        try { localStorage.removeItem(key); return true; } catch (e) { return false; }
    };

    const readJson = (key, fallback) => {
        try {
            const parsed = JSON.parse(readText(key) || 'null');
            return parsed === null ? fallback : parsed;
        } catch (e) {
            return fallback;
        }
    };

    const writeJson = (key, value) => writeText(key, JSON.stringify(value));

    const workSuffix = (readerKey) => {
        const key = String(readerKey || '');
        return key.startsWith(READER_PREFIX) ? key.slice(READER_PREFIX.length) : key;
    };

    const ownerStorageKey = (readerKey) => `${OWNER_PREFIX}${workSuffix(readerKey)}`;
    const recoveryStorageKey = (readerKey, owner) => `${RECOVERY_PREFIX}${owner || ANONYMOUS_OWNER}_${workSuffix(readerKey)}`;
    const archiveStorageKey = (readerKey, owner) => `${ARCHIVE_PREFIX}${owner || ANONYMOUS_OWNER}_${workSuffix(readerKey)}`;

    const currentSlug = () => {
        let slug = window.location.pathname.replace(/^\/|\/$/g, '').split('/').pop();
        if (!slug || slug === 'home') slug = 'unknown';
        return slug;
    };

    const normalizeOwner = (owner) => owner ? String(owner) : ANONYMOUS_OWNER;
    const readOwner = (readerKey) => readText(ownerStorageKey(readerKey)) || null;

    const setOwner = (readerKey, owner) => writeText(ownerStorageKey(readerKey), normalizeOwner(owner));

    const ensureOwner = (readerKey, owner) => {
        const existing = readOwner(readerKey);
        if (existing) return existing;
        const next = normalizeOwner(owner);
        setOwner(readerKey, next);
        return next;
    };

    const readAnnotations = (readerKey) => {
        const value = readJson(readerKey, []);
        return Array.isArray(value) ? value : [];
    };

    const writeAnnotations = (readerKey, annotations) => {
        const list = Array.isArray(annotations) ? annotations : [];
        const written = writeJson(readerKey, list);
        if (written && list.length) ensureOwner(readerKey);
        return written;
    };

    async function writeTombstones(owner, contentSlug, ids) {
        if (!owner || !contentSlug || !root.asbSupabase) return false;
        const unique = Array.from(new Set(listOf(ids).map(String).filter(isUuid)));
        if (!unique.length) return true;

        const rows = unique.map(highlight_id => ({
            user_id: owner,
            content_slug: contentSlug,
            highlight_id
        }));
        const { error } = await root.asbSupabase
            .from('annotation_tombstones')
            .upsert(rows, {
                onConflict: 'user_id,highlight_id',
                ignoreDuplicates: true
            });
        return !error;
    }

    async function readTombstones(owner, contentSlug) {
        if (!owner || !contentSlug || !root.asbSupabase) return null;
        const { data, error } = await root.asbSupabase
            .from('annotation_tombstones')
            .select('highlight_id')
            .eq('user_id', owner)
            .eq('content_slug', contentSlug);
        if (error) return null;

        return new Set(listOf(data)
            .map(row => row && row.highlight_id)
            .filter(value => value !== undefined && value !== null)
            .map(String));
    }

    const snapshot = (readerKey, reason) => {
        const annotations = readAnnotations(readerKey);
        if (!annotations.length) return 'skipped';

        const owner = normalizeOwner(readOwner(readerKey));
        const key = recoveryStorageKey(readerKey, owner);
        if (readText(key) !== null) return 'skipped';

        const written = writeJson(key, {
            createdAt: new Date().toISOString(),
            reason: reason || 'before annotation merge',
            readerKey,
            owner,
            annotations
        });
        return written ? 'written' : 'failed';
    };

    const readPending = (owner, contentSlug) => {
        const value = readJson(`${PENDING_PREFIX}${normalizeOwner(owner)}_${contentSlug}`, []);
        return Array.isArray(value) ? value : [];
    };

    const writePending = (owner, contentSlug, entries) => {
        const key = `${PENDING_PREFIX}${normalizeOwner(owner)}_${contentSlug}`;
        if (!Array.isArray(entries) || entries.length === 0) return removeText(key);
        return writeJson(key, entries);
    };

    const withoutPendingAnnotations = (readerKey, annotations) => {
        const blocked = new Set(
            readPending(readOwner(readerKey), currentSlug())
                .map(entry => entry && entry.id)
                .filter(id => id !== undefined && id !== null)
                .map(String)
        );
        return (Array.isArray(annotations) ? annotations : [])
            .filter(item => !blocked.has(String(item && item.id)));
    };

    const transferPending = (fromOwner, toOwner, contentSlug) => {
        if (!fromOwner || !toOwner || fromOwner === toOwner) return true;
        const from = readPending(fromOwner, contentSlug);
        if (!from.length) return true;
        const merged = root.asbAnnotationMerge.mergePendingDeletions(
            readPending(toOwner, contentSlug),
            from.map(item => ({ ...item, owner: toOwner }))
        );
        const written = writePending(toOwner, contentSlug, merged);

        if (written) writePending(fromOwner, contentSlug, []);
        return written;
    };

    const archiveCurrent = (readerKey, owner, reason) => {
        snapshot(readerKey, reason || 'before annotation ownership change');
        const current = readAnnotations(readerKey);
        if (!current.length) return [];
        const key = archiveStorageKey(readerKey, owner);
        const previous = readJson(key, []);
        const merged = root.asbAnnotationMerge.mergeAnnotationSets(
            current,
            Array.isArray(previous) ? previous : []
        );
        writeJson(key, merged);
        return merged;
    };

    function prepareWork(readerKey, contentSlug, userId) {
        const storedOwner = readOwner(readerKey);
        const local = readAnnotations(readerKey);
        const action = root.asbAnnotationMerge.resolveAnnotationOwnership(storedOwner, userId);

        if (action === 'signed_out') {
            if (!storedOwner) ensureOwner(readerKey, ANONYMOUS_OWNER);
            return { action, owner: readOwner(readerKey) || ANONYMOUS_OWNER, local };
        }

        if (action === 'adopt_legacy' || action === 'adopt_anonymous') {
            snapshot(readerKey, 'before annotation ownership adoption');
            if (storedOwner === ANONYMOUS_OWNER || !storedOwner) {
                const transferred = transferPending(ANONYMOUS_OWNER, userId, contentSlug);
                if (!transferred) {
                    return {
                        action: 'pending_transfer_failed',
                        owner: storedOwner || ANONYMOUS_OWNER,
                        local
                    };
                }
            }
            setOwner(readerKey, userId);
            return { action, owner: userId, local };
        }

        if (action === 'switch_account') {
            archiveCurrent(readerKey, storedOwner, 'before annotation account switch');
            const archived = readJson(archiveStorageKey(readerKey, userId), []);
            writeAnnotations(readerKey, Array.isArray(archived) ? archived : []);
            setOwner(readerKey, userId);
            return { action, owner: userId, local: readAnnotations(readerKey) };
        }

        return { action, owner: userId, local };
    }

    function queueDeletion({ readerKey, id, contentSlug, owner }) {
        if (!id) return { ok: false, error: 'missing-id' };
        const slug = contentSlug || currentSlug();
        const resolvedOwner = normalizeOwner(owner || readOwner(readerKey));
        const idText = String(id);

        if (!isUuid(idText)) {
            return { ok: true, localOnly: true, owner: resolvedOwner, contentSlug: slug };
        }
        const current = readPending(resolvedOwner, slug);
        const merged = root.asbAnnotationMerge.mergePendingDeletions(current, [{
            id: idText,
            contentSlug: slug,
            owner: resolvedOwner,
            at: Date.now()
        }]);
        const written = writePending(resolvedOwner, slug, merged);
        if (!written) return { ok: false, error: 'queue-write', owner: resolvedOwner, contentSlug: slug };
        return { ok: true, owner: resolvedOwner, contentSlug: slug };
    }

    function acknowledgeDeletions(owner, contentSlug, ids) {
        if (!owner || !contentSlug || !Array.isArray(ids) || !ids.length) return false;
        const remaining = root.asbAnnotationMerge.acknowledgePendingDeletions(
            readPending(owner, contentSlug),
            ids
        );
        return writePending(owner, contentSlug, remaining);
    }

    const clearLocalAnnotations = (readerKey, ids) => {
        if (!readerKey) return true;
        const removeSet = new Set(ids.map(String));
        const local = readAnnotations(readerKey);
        const remaining = local.filter(item => !removeSet.has(String(item && item.id)));
        if (remaining.length === local.length) return true;
        return writeJson(readerKey, remaining);
    };

    async function flushPending(owner, contentSlug, readerKey) {
        const pending = readPending(owner, contentSlug);
        if (!pending.length) return pending;

        const localOnly = pending.filter(entry => entry && !isUuid(entry.id));
        const cloudEntries = pending.filter(entry => entry && isUuid(entry.id));

        if (localOnly.length) {
            const ids = localOnly.map(entry => String(entry.id));
            if (clearLocalAnnotations(readerKey, ids)) {
                acknowledgeDeletions(owner, contentSlug, ids);
            }
        }

        if (!cloudEntries.length || !root.asbSupabase) {
            return readPending(owner, contentSlug);
        }

        const tombstoneWritten = await writeTombstones(
            owner,
            contentSlug,
            cloudEntries.map(entry => entry.id)
        );
        if (!tombstoneWritten) return readPending(owner, contentSlug);

        const acknowledged = [];
        for (const entry of cloudEntries) {
            const { error } = await root.asbSupabase
                .from('highlights')
                .delete()
                .eq('id', entry.id)
                .eq('user_id', owner)
                .eq('content_slug', contentSlug);
            if (!error) acknowledged.push(entry.id);
        }

        if (acknowledged.length) {
            const localCleared = clearLocalAnnotations(readerKey, acknowledged);
            if (localCleared) acknowledgeDeletions(owner, contentSlug, acknowledged);
        }
        return readPending(owner, contentSlug);
    }

    async function deleteAnnotation({ id, contentSlug, readerKeys }) {
        if (!id || !contentSlug) return { ok: false, error: 'unavailable' };

        const keys = Array.isArray(readerKeys) ? readerKeys : [];
        const idText = String(id);

        if (!isUuid(idText)) {
            return {
                ok: true,
                localOnly: true,
                owner: keys.length ? readOwner(keys[0]) : null,
                contentSlug,
                readerKeys: keys
            };
        }

        if (!root.asbSupabase) return { ok: false, error: 'unavailable' };

        const { data: { session } } = await root.asbSupabase.auth.getSession();
        if (!session) return { ok: false, error: 'no session' };

        const owner = session.user.id;

        for (const key of keys) {
            if (snapshot(key, 'before notebook annotation deletion') === 'failed') {
                return { ok: false, error: 'snapshot', owner };
            }
        }

        const queued = queueDeletion({ readerKey: keys[0], id: idText, contentSlug, owner });
        if (!queued.ok) return { ok: false, error: queued.error, owner };

        const tombstoneWritten = await writeTombstones(owner, contentSlug, [idText]);
        if (!tombstoneWritten) return { ok: false, owner, error: 'tombstone' };

        const { error } = await root.asbSupabase
            .from('highlights')
            .delete()
            .eq('id', idText)
            .eq('user_id', owner)
            .eq('content_slug', contentSlug);

        if (error) return { ok: false, owner, error };
        return { ok: true, owner, contentSlug, readerKeys: keys };
    }

    root.asbAnnotationDeletion = {
        readAnnotations,
        writeAnnotations,
        writeTombstones,
        readTombstones,
        isUuid,
        readOwner,
        ensureOwner,
        snapshot,
        prepareWork,
        readPending,
        withoutPendingAnnotations,
        queueDeletion,
        acknowledgeDeletions,
        flushPending,
        deleteAnnotation
    };
})(typeof window !== 'undefined' ? window : null);

(function (root, factory) {
    'use strict';

    const api = factory(root);
    if (typeof module === 'object' && module.exports) module.exports = api;
    if (root) root.asbBookmarkSync = api;
})(typeof window !== 'undefined' ? window : null, function (root) {
    'use strict';

    const LIST_PREFIX = 'asb_bookmarks_';
    const PENDING_PREFIX = 'asb_bookmark_deletes_';
    const CHUNK_KEY = 'full';
    const UUID_PATTERN = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

    const listOf = (value) => Array.isArray(value) ? value : [];
    const isUuid = (value) => UUID_PATTERN.test(
        value === undefined || value === null ? '' : String(value)
    );

    const readText = (key) => {
        try { return localStorage.getItem(key); } catch (e) { return null; }
    };

    const writeText = (key, value) => {
        try { localStorage.setItem(key, value); return true; } catch (e) { return false; }
    };

    const readJson = (key, fallback) => {
        try {
            const parsed = JSON.parse(readText(key) || 'null');
            return parsed === null ? fallback : parsed;
        } catch (e) {
            return fallback;
        }
    };

    const writeJson = (key, value) => writeText(key, JSON.stringify(value));

    function bookmarkStorageKey() {
        const path = typeof currentPath !== 'undefined'
            ? currentPath
            : ((root && root.location && root.location.pathname) || '');
        return `${LIST_PREFIX}${path}`;
    }

    function currentSlug() {
        let slug = String((root && root.location && root.location.pathname) || '')
            .replace(/^\/|\/$/g, '')
            .split('/')
            .pop();
        if (!slug || slug === 'home') slug = 'unknown';
        return slug;
    }

    function readLocalBookmarks() {
        const value = readJson(bookmarkStorageKey(), []);
        if (!Array.isArray(value)) return [];
        return value.filter(item => item
            && typeof item === 'object'
            && item.id !== undefined
            && item.id !== null
            && String(item.id) !== '');
    }

    function writeLocalBookmarks(bookmarks) {
        return writeJson(bookmarkStorageKey(), listOf(bookmarks));
    }

    const pendingStorageKey = (contentSlug) =>
        `${PENDING_PREFIX}${contentSlug || currentSlug()}`;

    function readPending(contentSlug) {
        const value = readJson(pendingStorageKey(contentSlug), []);
        return Array.isArray(value) ? value : [];
    }

    function writePending(contentSlug, entries) {
        const key = pendingStorageKey(contentSlug);
        if (!Array.isArray(entries) || entries.length === 0) {
            try { localStorage.removeItem(key); return true; } catch (e) { return false; }
        }
        return writeJson(key, entries);
    }

    function pendingEntryFor(pending, id) {
        const wanted = String(id);
        return listOf(pending).find(entry =>
            entry && entry.id !== undefined && entry.id !== null && String(entry.id) === wanted
        ) || null;
    }

    function readVisibleBookmarks() {
        const bookmarks = readLocalBookmarks();
        const pending = readPending(currentSlug());
        if (!pending.length || !root || !root.asbAnnotationMerge) return bookmarks;
        return bookmarks.filter(item =>
            root.asbAnnotationMerge.bookmarkSurvivesPending(
                item,
                pendingEntryFor(pending, item.id)
            )
        );
    }

    function randomByte() {
        return Math.floor(Math.random() * 256);
    }

    function newTombstoneId() {
        const source = root && root.crypto;
        if (source && typeof source.randomUUID === 'function') return source.randomUUID();
        const bytes = new Uint8Array(16);
        if (source && typeof source.getRandomValues === 'function') {
            source.getRandomValues(bytes);
        } else {
            for (let index = 0; index < bytes.length; index += 1) bytes[index] = randomByte();
        }
        bytes[6] = (bytes[6] & 0x0f) | 0x40;
        bytes[8] = (bytes[8] & 0x3f) | 0x80;
        const hex = Array.from(bytes, byte => byte.toString(16).padStart(2, '0')).join('');
        return `${hex.slice(0, 8)}-${hex.slice(8, 12)}-${hex.slice(12, 16)}-${hex.slice(16, 20)}-${hex.slice(20)}`;
    }

    function queueDeletion(paragraphId, contentSlug) {
        if (!root || !root.asbAnnotationMerge) return { ok: false, error: 'unavailable' };
        const id = paragraphId === undefined || paragraphId === null ? '' : String(paragraphId);
        if (!id) return { ok: false, error: 'missing-id' };
        const slug = contentSlug || currentSlug();
        const merged = root.asbAnnotationMerge.mergePendingDeletions(readPending(slug), [{
            id,
            paragraphId: id,
            chunkKey: CHUNK_KEY,
            contentSlug: slug,
            tombstoneId: newTombstoneId(),
            at: Date.now()
        }]);
        if (!writePending(slug, merged)) {
            return { ok: false, error: 'queue-write', contentSlug: slug };
        }
        return { ok: true, contentSlug: slug };
    }

    function addBookmark(bookmark) {
        const id = bookmark && bookmark.id !== undefined && bookmark.id !== null
            ? String(bookmark.id)
            : '';
        if (!id) return { ok: false, error: 'missing-id' };

        const slug = currentSlug();
        const pending = readPending(slug);
        const waiting = pendingEntryFor(pending, id);
        const bookmarks = readLocalBookmarks();
        const existing = bookmarks.find(item => String(item.id) === id) || null;

        if (existing && !waiting) {
            return { ok: true, duplicate: true, bookmark: existing };
        }

        const now = Date.now();
        const item = {
            ...(existing || {}),
            ...bookmark,
            id,
            at: (existing && existing.at) || bookmark.at || now,
            readdedAt: now
        };
        const next = existing
            ? bookmarks.map(entry => String(entry.id) === id ? item : entry)
            : bookmarks.concat(item);

        if (!writeLocalBookmarks(next)) return { ok: false, error: 'local-write' };
        if (waiting) {
            writePending(slug, pending.filter(entry => String(entry.id) !== id));
        }
        return { ok: true, duplicate: false, bookmark: item };
    }

    function removeBookmark(paragraphId) {
        const id = paragraphId === undefined || paragraphId === null ? '' : String(paragraphId);
        if (!id) return { ok: false, error: 'missing-id' };

        const slug = currentSlug();
        const bookmarks = readLocalBookmarks();
        const exists = bookmarks.some(item => String(item.id) === id);
        if (!exists) {
            return { ok: true, removed: false, localWritten: true, contentSlug: slug };
        }

        const queued = queueDeletion(id, slug);
        if (!queued.ok) {
            return { ok: false, error: 'queue-write', contentSlug: slug };
        }

        const remaining = bookmarks.filter(item => String(item.id) !== id);
        const localWritten = writeLocalBookmarks(remaining);
        return { ok: true, removed: true, localWritten, contentSlug: slug };
    }

    async function flushPending(userId, contentSlug) {
        let pending = readPending(contentSlug);
        if (!pending.length) return pending;
        if (!userId || !contentSlug || !root || !root.asbSupabase || !root.asbAnnotationMerge) {
            return pending;
        }

        const local = readLocalBookmarks();
        const localById = new Map(local.map(item => [String(item.id), item]));
        const canceled = new Set();
        const entries = [];

        pending.forEach((entry) => {
            const item = entry && entry.id !== undefined && entry.id !== null
                ? localById.get(String(entry.id))
                : null;
            if (item && root.asbAnnotationMerge.bookmarkSurvivesPending(item, entry)) {
                canceled.add(String(entry.id));
                return;
            }
            if (entry && entry.id !== undefined && entry.id !== null) entries.push(entry);
        });

        if (canceled.size) {
            pending = pending.filter(entry => !canceled.has(String(entry && entry.id)));
            writePending(contentSlug, pending);
        }
        if (!entries.length) return pending;

        const rows = [];
        const tracked = entries.map((entry) => {
            const tombstoneId = isUuid(entry.tombstoneId) ? String(entry.tombstoneId) : newTombstoneId();
            const paragraphId = String(entry.id);
            rows.push({
                id: tombstoneId,
                user_id: userId,
                content_slug: contentSlug,
                chunk_key: entry.chunkKey || CHUNK_KEY,
                paragraph_id: paragraphId
            });
            return {
                ...entry,
                id: paragraphId,
                paragraphId,
                contentSlug,
                chunkKey: entry.chunkKey || CHUNK_KEY,
                tombstoneId
            };
        });

        writePending(contentSlug, tracked);

        const { error: tombstoneError } = await root.asbSupabase
            .from('bookmark_tombstones')
            .upsert(rows, { onConflict: 'id', ignoreDuplicates: true });
        if (tombstoneError) return null;

        const acknowledged = new Set();
        for (const entry of tracked) {
            const { error } = await root.asbSupabase
                .from('bookmarks')
                .delete()
                .eq('user_id', userId)
                .eq('content_slug', contentSlug)
                .eq('chunk_key', entry.chunkKey)
                .eq('paragraph_id', entry.id);
            if (!error) acknowledged.add(entry.id);
        }

        if (!acknowledged.size) return tracked;

        const remainingLocal = readLocalBookmarks()
            .filter(item => !acknowledged.has(String(item.id)));
        if (!writeLocalBookmarks(remainingLocal)) return tracked;

        const remaining = tracked.filter(entry => !acknowledged.has(entry.id));
        writePending(contentSlug, remaining);
        return remaining;
    }

    async function readTombstones(userId, contentSlug) {
        if (!userId || !contentSlug || !root || !root.asbSupabase) return null;
        const { data, error } = await root.asbSupabase
            .from('bookmark_tombstones')
            .select('id, paragraph_id, deleted_at')
            .eq('user_id', userId)
            .eq('content_slug', contentSlug);
        if (error) return null;
        return Array.isArray(data) ? data : [];
    }

    async function deleteTombstones(userId, contentSlug, ids) {
        const unique = Array.from(new Set(listOf(ids).map(String).filter(isUuid)));
        if (!unique.length) return true;
        if (!userId || !contentSlug || !root || !root.asbSupabase) return false;
        const { error } = await root.asbSupabase
            .from('bookmark_tombstones')
            .delete()
            .eq('user_id', userId)
            .eq('content_slug', contentSlug)
            .in('id', unique);
        return !error;
    }

    return {
        bookmarkStorageKey,
        currentSlug,
        readLocalBookmarks,
        readVisibleBookmarks,
        writeLocalBookmarks,
        readPending,
        queueDeletion,
        addBookmark,
        removeBookmark,
        flushPending,
        readTombstones,
        deleteTombstones,
        newTombstoneId
    };
});

    let deferredPrompt = null;

    const installAppBtn = document.getElementById('installAppBtn');
    const installModal = document.getElementById('install-modal-overlay');
    const closeInstallBtn = document.getElementById('close-install-modal');
    const installActionBtn = document.getElementById('trigger-native-install');
    const installHelpBox = installModal ? installModal.querySelector('.install-instructions-box') : null;

    const isStandalone = () => {

        if (navigator.userAgent.indexOf(' AsbApp/') !== -1) return true;
        try {
            if (window.matchMedia('(display-mode: standalone)').matches) return true;
        } catch (e) {  }
        return navigator.standalone === true;
    };

    const hideInstallButton = () => {
        if (installAppBtn) installAppBtn.style.display = 'none';
    };

    if (isStandalone()) hideInstallButton();

    try { if (localStorage.getItem('asb_app_installed')) hideInstallButton(); } catch (e) { }
    if (navigator.getInstalledRelatedApps) {
        navigator.getInstalledRelatedApps().then((apps) => {
            if (apps && apps.length) hideInstallButton();
        }).catch(() => {});
    }

    const closeInstallModal = () => {
        if (!installModal) return;
        installModal.classList.remove('active');
        installModal.setAttribute('aria-hidden', 'true');
        document.body.classList.remove('asb-modal-lock');
    };

    const apkChoice = document.getElementById('install-choice-apk');
    const pwaChoice = document.getElementById('install-choice-pwa');

    const isAndroid = !/iPhone|iPad|iPod/i.test(navigator.userAgent) && !(navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1);
    const apkReady = true;
    let showSteps = false;
    const paintInstallModal = () => {
        if (apkChoice) apkChoice.hidden = !(isAndroid && apkReady);
        if (installHelpBox) installHelpBox.style.display = showSteps ? '' : 'none';
        if (installActionBtn) {
            installActionBtn.textContent = 'متوجه شدم';
            installActionBtn.style.display = showSteps ? '' : 'none';
        }
    };

    const runNativeInstall = async () => {
        const pending = deferredPrompt;

        deferredPrompt = null;
        closeInstallModal();
        try {
            pending.prompt();
            const choice = await pending.userChoice;
            if (choice && choice.outcome !== 'accepted') {
                if (window.asbToast) window.asbToast('نصب انجام نشد. هر زمان خواستید می‌توانید دوباره امتحان کنید.');
            }
        } catch (err) {
            if (window.asbToast) window.asbToast('نصب انجام نشد. هر زمان خواستید می‌توانید دوباره امتحان کنید.');
        }
    };

    if (pwaChoice) {
        pwaChoice.addEventListener('click', () => {
            if (deferredPrompt) { runNativeInstall(); return; }
            showSteps = true;
            paintInstallModal();
        });
    }

    const isIOS = /iPhone|iPad|iPod/i.test(navigator.userAgent) || (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1);
    const openInstallModal = () => {
        if (!installModal) return;

        showSteps = isIOS;
        if (pwaChoice) pwaChoice.hidden = isIOS;

        if (installHelpBox) {
            const ios = installHelpBox.querySelector('.install-steps-ios');
            const android = installHelpBox.querySelector('.install-steps-android');
            if (ios) ios.hidden = !isIOS;
            if (android) android.hidden = isIOS;
        }
        paintInstallModal();

        if (apkChoice) {
            fetch('/download/version.json', { cache: 'no-store' })
                .then((r) => (r.ok ? r.json() : null))
                .then((v) => { if (v && v.url) apkChoice.setAttribute('href', v.url); })
                .catch(() => {});
        }
        installModal.classList.add('active');
        installModal.setAttribute('aria-hidden', 'false');

        document.body.classList.add('asb-modal-lock');
    };

    window.addEventListener('beforeinstallprompt', (e) => {
        e.preventDefault();
        deferredPrompt = e;

        if (installModal && installModal.classList.contains('active')) paintInstallModal();
    });

    window.addEventListener('appinstalled', () => {
        deferredPrompt = null;
        closeInstallModal();
        hideInstallButton();
        try { localStorage.setItem('asb_app_installed', '1'); } catch (e) { }

        try {
            const kind = /Android/i.test(navigator.userAgent) ? 'pwa-android' : 'pwa-desktop';
            let device = '';
            try { device = localStorage.getItem('asb_visitor_id') || ''; } catch (e) { }
            const send = (headers) => fetch('/api/app-installed', { method: 'POST', headers, body: JSON.stringify({ kind, device }) });
            const headers = { 'Content-Type': 'application/json' };
            const sb = window.asbSupabase;
            if (sb && sb.auth) {
                sb.auth.getSession().then(({ data }) => {
                    if (data && data.session) headers.Authorization = 'Bearer ' + data.session.access_token;
                    send(headers);
                }).catch(() => send(headers));
            } else {
                send(headers);
            }
        } catch (e) { }
        if (window.asbToast) window.asbToast('وب‌برنامه‌ی اسب روی دستگاه شما نصب شد.');
    });

    window.asbOpenInstall = openInstallModal;

    window.asbInstallWebApp = () => {
        if (!deferredPrompt) return false;
        runNativeInstall();
        return true;
    };

    if (installAppBtn) {

        installAppBtn.addEventListener('click', (e) => {
            e.preventDefault();
            if (document.body.classList.contains('app-landing-page')) openInstallModal();
            else window.location.href = '/app';
        });
    }

    if (installActionBtn) {
        installActionBtn.addEventListener('click', closeInstallModal);
    }

    if (closeInstallBtn) closeInstallBtn.addEventListener('click', closeInstallModal);

    if (installModal) {
        installModal.addEventListener('click', (e) => {
            if (e.target === installModal) closeInstallModal();
        });
    }

    document.addEventListener('keydown', (e) => {
        if (e.key !== 'Escape') return;
        if (installModal && installModal.classList.contains('active')) closeInstallModal();
    });

let newWorker = null;
let refreshing = false;
let heavyPending = false;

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

    try {
        if (newWorker) newWorker.postMessage({ action: 'skipWaiting' });
    } catch (e) {  }
    setTimeout(() => {
        if (refreshing) return;
        refreshing = true;
        window.location.reload();
    }, 400);
};

if (pwaUpdateBtn) {
    pwaUpdateBtn.addEventListener('click', applyUpdate);
}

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

    let webApp = false;
    try { webApp = (window.matchMedia('(display-mode: standalone)').matches || navigator.standalone === true)
        && (navigator.userAgent || '').indexOf(' AsbApp/') === -1; } catch (e) { }
    if (info.heavy && webApp && localStorage.getItem('asb-update-seen') !== info.name) {
        localStorage.setItem('asb-update-seen', info.name);
        heavyPending = true;
        showUpdateToast();
    }

};

if ('serviceWorker' in navigator) {
    window.addEventListener('load', () => {

        navigator.serviceWorker.register('/sw.js', { updateViaCache: 'none' }).then(reg => {
            const watch = (worker) => {
                if (!worker) return;
                newWorker = worker;
            };
            watch(reg.waiting || reg.installing);
            reg.addEventListener('updatefound', () => watch(reg.installing));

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

        navigator.serviceWorker.addEventListener('controllerchange', () => {
            if (refreshing || heavyPending) return;
            if (!hadController) return;

            if (performance.now() < 15000) return;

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

const initContinueRow = () => {
    const row = document.getElementById('continue-row');
    const grid = document.getElementById('continue-grid');
    if (!row || !grid) return;

    const CARDS = 3;

    const buildCard = (book, percentage, sample) => {
        const pct = Math.max(1, Math.min(99, Math.round(percentage)));
        const cover = book.cover || '';
        const title = escapeHTML(book.title || 'بدون عنوان');
        const author = escapeHTML(book.author || '');
        const faPct = toPersianDigits(pct);

        return `
                <a class="continue-card" href="${book.url}#reader" aria-label="ادامه‌ی مطالعه ${title}">
                    <div class="continue-cover">
                        ${cover ? `<img src="${cover}" alt="" loading="lazy">` : ''}
                    </div>
                    <div class="continue-info">
                        <h3 class="continue-book-title">${title}</h3>
                        ${author ? `<p class="continue-book-author">${author}</p>` : ''}
                        ${sample ? '<span class="continue-pct">نمونه</span>' : `<div class="continue-bar" role="progressbar" aria-valuenow="${pct}"
                             aria-valuemin="0" aria-valuemax="100" aria-label="پیشرفت مطالعه">
                            <span class="continue-bar-fill" style="inline-size:${pct}%"></span>
                        </div>
                        <span class="continue-pct">${faPct}٪ مطالعه کرده‌اید</span>`}
                    </div>
                </a>`;
    };

    window.refreshContinueRow = async () => {
        if (!window.asbSupabase) return;

        let session = null;
        try {
            const result = await window.asbSupabase.auth.getSession();
            session = result.data.session;
        } catch (e) {
            return;
        }
        if (!session) {
            row.hidden = true;
            grid.innerHTML = '';
            return;
        }

        try {
            const { data } = await window.asbSupabase
                .from('reading_progress')
                .select('content_slug, chunk_key, percentage, updated_at, is_completed')
                .eq('user_id', session.user.id)
                .order('updated_at', { ascending: false })
                .limit(30);

            if (!data || data.length === 0) {
                row.hidden = true;
                return;
            }

            const basePath = window.ASB_BASE_PATH || '/';
            const res = await fetch(`${basePath}data/books.json`);
            const books = await res.json();

            const picks = [];
            for (const entry of data) {
                if (picks.length >= CARDS) break;
                const book = books.find(b => b.slug === entry.content_slug);
                if (!book || !book.is_reader_enabled) continue;

                if (!(entry.percentage > 0 && entry.percentage < 95)) continue;
                picks.push({ book, percentage: entry.percentage, sample: entry.chunk_key === 'sample' });
            }

            if (picks.length === 0) {
                row.hidden = true;
                return;
            }

            grid.innerHTML = picks.map(p => buildCard(p.book, p.percentage, p.sample)).join('');
            row.hidden = false;
        } catch (e) {
            row.hidden = true;
        }
    };

    let waited = 0;
    const startWhenReady = () => {
        if (!window.asbSupabase) {
            waited += 150;
            if (waited < 20000) setTimeout(startWhenReady, 150);
            return;
        }
        window.refreshContinueRow();
        try {
            window.asbSupabase.auth.onAuthStateChange(() => {
                window.refreshContinueRow();
            });
        } catch (e) { }
    };
    startWhenReady();
};

initContinueRow();

    const heroCarousel = document.querySelector('.hero-carousel');
    if (heroCarousel) {
        const slides = heroCarousel.querySelectorAll('.hero-slide');
        const dots = heroCarousel.querySelectorAll('.hero-dot');
        const heroPrev = heroCarousel.querySelector('.hero-nav--prev');
        const heroNext = heroCarousel.querySelector('.hero-nav--next');

        if (slides.length > 1) {
            let heroIndex = 0;
            let heroTimer = null;
            const noMotion = window.matchMedia('(prefers-reduced-motion: reduce)').matches;

            const showSlide = (i) => {
                const prevIndex = heroIndex;
                heroIndex = (i + slides.length) % slides.length;
                if (prevIndex === heroIndex) return;

                slides.forEach(s => s.classList.remove('leaving'));
                slides[prevIndex].classList.add('leaving');

                slides.forEach((s, n) => s.classList.toggle('active', n === heroIndex));
                dots.forEach((d, n) => {
                    d.classList.toggle('active', n === heroIndex);
                    d.setAttribute('aria-current', n === heroIndex ? 'true' : 'false');
                });
            };

            slides.forEach(slide => {
                slide.addEventListener('transitionend', (e) => {
                    if (e.propertyName === 'transform' && slide.classList.contains('leaving')) {
                        slide.classList.remove('leaving');
                    }
                });
            });

            const startHero = () => {
                clearInterval(heroTimer);
                if (noMotion) return;
                heroTimer = setInterval(() => showSlide(heroIndex + 1), 7000);
            };

            dots.forEach(dot => {
                dot.addEventListener('click', () => {
                    showSlide(parseInt(dot.getAttribute('data-index'), 10));
                    startHero();
                });
            });

            if (heroPrev) {
                heroPrev.addEventListener('click', () => {
                    showSlide(heroIndex - 1);
                    startHero();
                });
            }
            if (heroNext) {
                heroNext.addEventListener('click', () => {
                    showSlide(heroIndex + 1);
                    startHero();
                });
            }

            let touchStartX = 0;
            let touchEndX = 0;
            heroCarousel.addEventListener('touchstart', (e) => {
                touchStartX = e.changedTouches[0].screenX;
            }, { passive: true });
            heroCarousel.addEventListener('touchend', (e) => {
                touchEndX = e.changedTouches[0].screenX;
                const diffX = touchStartX - touchEndX;
                if (Math.abs(diffX) > 40) {
                    if (diffX > 0) {
                        showSlide(heroIndex - 1);
                    } else {
                        showSlide(heroIndex + 1);
                    }
                    startHero();
                }
            }, { passive: true });

            heroCarousel.addEventListener('mouseenter', () => clearInterval(heroTimer));
            heroCarousel.addEventListener('mouseleave', startHero);
            heroCarousel.addEventListener('focusin', () => clearInterval(heroTimer));
            heroCarousel.addEventListener('focusout', startHero);

            startHero();
        } else {
            if (heroPrev) heroPrev.hidden = true;
            if (heroNext) heroNext.hidden = true;
        }
    }

    const archiveFilter = document.querySelector('.archive-filter');
    if (archiveFilter) {
        const filterButtons = archiveFilter.querySelectorAll('.archive-sort-btn');
        filterButtons.forEach(btn => {
            btn.addEventListener('click', () => {
                filterButtons.forEach(b => {
                    b.classList.remove('is-active');
                    b.setAttribute('aria-pressed', 'false');
                });
                btn.classList.add('is-active');
                btn.setAttribute('aria-pressed', 'true');
                const want = btn.dataset.filter;
                document.querySelectorAll('.content-grid .book-card').forEach(card => {
                    card.classList.toggle('is-filtered-out', want !== 'all' && card.dataset.access !== want);
                });
            });
        });
    }
    const archiveSort = document.querySelector('.archive-sort');
    if (archiveSort) {
        const grid = document.querySelector('.content-grid');
        const buttons = archiveSort.querySelectorAll('.archive-sort-btn');
        if (grid) {
            const originalOrder = Array.from(grid.querySelectorAll('.book-card'));
            let statsLoaded = false;
            const applySort = (mode) => {
                let ordered;
                if (mode === 'views') {
                    ordered = originalOrder.slice().sort(
                        (a, b) => Number(b.dataset.views || 0) - Number(a.dataset.views || 0)
                    );
                } else {
                    ordered = originalOrder;
                }
                ordered.forEach(card => grid.appendChild(card));
            };
            const loadStats = async () => {
                if (statsLoaded) return;
                try {
                    const response = await fetch('/api/stats');
                    if (!response.ok) return;
                    const map = await response.json();
                    originalOrder.forEach(card => {
                        const entry = map[card.dataset.url];
                        if (entry) {
                            card.dataset.views = entry.views || 0;
                            card.dataset.likes = entry.likes || 0;
                        }
                    });
                    statsLoaded = true;
                } catch (error) {
                    console.error('Failed to load archive stats:', error);
                }
            };
            buttons.forEach(btn => {
                btn.addEventListener('click', async () => {
                    buttons.forEach(b => {
                        b.classList.remove('is-active');
                        b.setAttribute('aria-pressed', 'false');
                    });
                    btn.classList.add('is-active');
                    btn.setAttribute('aria-pressed', 'true');
                    const mode = btn.dataset.sort;
                    if (mode === 'views') await loadStats();
                    applySort(mode);
                });
            });
        }
    }

    const newsletterForm = document.getElementById('newsletter-form');
    if (newsletterForm) {
        const emailInput = document.getElementById('newsletter-email');
        const submitBtn = document.getElementById('newsletter-submit');
        const statusBox = document.getElementById('newsletter-status');

        const setStatus = (msg, ok) => {
            if (!statusBox) return;
            statusBox.innerText = msg;
            statusBox.classList.toggle('is-ok', ok);
            statusBox.classList.toggle('is-error', !ok);
        };

        newsletterForm.noValidate = true;
        const looksLikeNewsletterEmail = (value) => /^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/.test(value);

        newsletterForm.addEventListener('submit', async (e) => {
            e.preventDefault();
            const email = (emailInput.value || '').trim();
            if (!email) {
                setStatus('نشانی ایمیلتان را وارد کنید.', false);
                emailInput.focus();
                return;
            }
            if (!looksLikeNewsletterEmail(email)) {
                setStatus('این نشانی ایمیل درست به نظر نمی‌رسد.', false);
                emailInput.focus();
                return;
            }

            submitBtn.disabled = true;
            const originalText = submitBtn.innerText;
            submitBtn.innerText = 'در حال ثبت…';
            setStatus('', true);

            try {
                const response = await fetch('/api/newsletter', {
                    method: 'POST',
                    headers: { 'Content-Type': 'application/json' },
                    body: JSON.stringify({ email })
                });
                const data = await response.json();

                if (response.ok && data.success) {
                    setStatus(data.message || 'شما عضو خبرنامه‌ی اسب شدید. سپاسگزاریم.', true);
                    emailInput.value = '';
                } else {
                    setStatus(data.error || 'خطا در ثبت عضویت.', false);
                }
            } catch (err) {
                setStatus('ارتباط با سرور برقرار نشد.', false);
            } finally {
                submitBtn.disabled = false;
                submitBtn.innerText = originalText;
            }
        });
    }

    document.querySelectorAll('.mag-feature').forEach(magFeature => {
        const imgs = magFeature.querySelectorAll('.mag-feature-img');
        const items = magFeature.querySelectorAll('.mag-feature-item');
        const activate = (i) => {
            imgs.forEach(el => el.classList.toggle('is-active', el.dataset.index === String(i)));
            items.forEach(el => el.classList.toggle('is-active', el.dataset.index === String(i)));
        };
        items.forEach(item => {
            item.addEventListener('mouseenter', () => activate(item.dataset.index));
            item.addEventListener('focus', () => activate(item.dataset.index));
        });

        if (window.matchMedia('(max-width: 860px)').matches && items.length > 1) {
            let magIndex = 0;
            setInterval(() => {
                magIndex = (magIndex + 1) % items.length;
                activate(magIndex);
            }, 4500);
        }
    });

    const creatorsRow = document.querySelector('.creators-row');
    if (creatorsRow) {
        const chips = Array.from(creatorsRow.querySelectorAll('.creator-chip'));
        const n = chips.length;
        if (n > 1) {
            let idx = 0;
            let timer = null;
            const place = () => {
                chips.forEach((chip, i) => {
                    let d = i - idx;
                    if (d > n / 2) d -= n;
                    if (d < -n / 2) d += n;
                    chip.style.setProperty('--lane', d);
                    chip.classList.toggle('is-center', d === 0);
                    chip.classList.toggle('is-out', Math.abs(d) > 1);
                });
            };

            const reduced = window.matchMedia('(prefers-reduced-motion: reduce)');
            const next = () => {
                if (!reduced.matches) { idx = (idx + 1) % n; place(); return; }
                creatorsRow.classList.add('is-swapping');
                setTimeout(() => {
                    idx = (idx + 1) % n;
                    place();
                    creatorsRow.classList.remove('is-swapping');
                }, 450);
            };
            const start = () => {
                clearInterval(timer);
                timer = setInterval(next, 3500);
            };
            const stop = () => clearInterval(timer);

            place();
            start();
            creatorsRow.addEventListener('mouseenter', stop);
            creatorsRow.addEventListener('mouseleave', start);
            creatorsRow.addEventListener('focusin', stop);
            creatorsRow.addEventListener('focusout', start);
        }
    }

    if (window.matchMedia('(min-width: 769px)').matches) {
        document.querySelectorAll('.shelf-stage').forEach(stage => {
            const groups = stage.querySelectorAll('.shelf-group');
            if (groups.length < 2) return;
            let gi = 0;
            let timer = setInterval(() => {
                gi = (gi + 1) % groups.length;
                groups.forEach(g => g.classList.toggle('is-active', Number(g.dataset.index) === gi));
            }, 10000);
            stage.addEventListener('mouseenter', () => clearInterval(timer));
        });
    }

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

                        if (!c.box.classList.contains('is-live')) {
                            c.box.classList.add('is-live');
                            c.box.innerHTML = '<span class="cd-live">منتشر شد</span>';
                        }
                        return;
                    }

                    anyLeft = true;
                    const s = Math.floor(left / 1000);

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

            paint();
            if (clocks.some((c) => c.target - Date.now() > 0)) {
                timer = setInterval(paint, 1000);
            }
        }

        const buyProxies = document.querySelectorAll('[data-pl-buy]');

        if (buyProxies.length) {
            const realBuy = () => document.getElementById('purchase-premium-btn');

            buyProxies.forEach((btn) => {
                btn.addEventListener('click', () => {
                    const real = realBuy();

                    if (real) real.click();
                });
            });
        }

        const exTrack = document.querySelector('.pl-ex-track');
        if (exTrack) {
            const exWrap = exTrack.closest('.pl-ex-carousel');
            const nextBtn = exWrap && exWrap.querySelector('.carousel-nav--next');
            const prevBtn = exWrap && exWrap.querySelector('.carousel-nav--prev');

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

                const reduced = window.matchMedia('(prefers-reduced-motion: reduce)').matches;
                const step = () => exTrack.clientWidth || 1;
                const dir = getComputedStyle(exTrack).direction === 'rtl' ? -1 : 1;

                if (nextBtn) nextBtn.addEventListener('click', () => {
                    exTrack.scrollBy({ left: dir * step(), behavior: reduced ? 'auto' : 'smooth' });
                });
                if (prevBtn) prevBtn.addEventListener('click', () => {
                    exTrack.scrollBy({ left: -dir * step(), behavior: reduced ? 'auto' : 'smooth' });
                });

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

                if (document.fonts && document.fonts.ready) document.fonts.ready.then(fitLeaf);
                window.addEventListener('load', fitLeaf);
            }
        }

        const drawerTrack = document.querySelector('.teaser-cards .pl-ex-track');
        const exOverlay = document.getElementById('excerpt-modal-overlay');
        if (drawerTrack && exOverlay) {
            const leaves = Array.from(drawerTrack.querySelectorAll('.pl-excerpt'));
            const exBody = document.getElementById('excerpt-modal-body');
            const exClose = exOverlay.querySelector('.excerpt-modal-close');
            let exCurrent = -1;
            let exCloseTimer = null;

            let exScrollTimer = null;
            exBody.addEventListener('scroll', () => {
                exBody.classList.add('is-scrolling');
                if (exScrollTimer) clearTimeout(exScrollTimer);
                exScrollTimer = setTimeout(() => exBody.classList.remove('is-scrolling'), 650);
            }, { passive: true });

            const faDigit = (n) => String(n).replace(/\d/g, (d) => '۰۱۲۳۴۵۶۷۸۹'[d]);

            const syncChevrons = () => {
                leaves.forEach((card) => {
                    const text = card.querySelector('.pl-excerpt-text');
                    if (!text) return;
                    const over = text.scrollHeight > text.clientHeight + 8;
                    card.classList.toggle('has-more', over);
                });

                drawerTrack.dispatchEvent(new Event('scroll'));
            };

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

                if (exOverlay.parentElement !== document.body) {
                    document.body.appendChild(exOverlay);
                }
                clearTimeout(exCloseTimer);
                exOverlay.hidden = false;
                requestAnimationFrame(() => exOverlay.classList.add('open'));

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

            exOverlay.addEventListener('click', (e) => {
                if (e.target === exOverlay) closeViewer();
            });
            if (exClose) exClose.addEventListener('click', closeViewer);
            document.addEventListener('keydown', (e) => {
                if (e.key === 'Escape' && !exOverlay.hidden) closeViewer();
            });

            window.addEventListener('resize', syncChevrons);

            if (document.fonts && document.fonts.ready) document.fonts.ready.then(syncChevrons);
            syncChevrons();
        }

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

    const otpGrid = document.getElementById('otp-grid');
    if (otpGrid) {
        const input = document.getElementById('auth-otp-input');
        const boxes = Array.from(otpGrid.querySelectorAll('.otp-box'));
        const otpFormEl = document.getElementById('otp-verify-form');

        const toEn = (s) => String(s || '')
            .replace(/[\u06F0-\u06F9]/g, d => String(d.charCodeAt(0) - 0x06F0))
            .replace(/[\u0660-\u0669]/g, d => String(d.charCodeAt(0) - 0x0660))
            .replace(/\D/g, '');

        const expectedLength = () => {
            const value = Number(otpGrid.dataset ? otpGrid.dataset.otpLength : 0);
            if (!Number.isFinite(value) || value < 1) return boxes.length || 6;
            return Math.floor(value);
        };

        const clean = (s) => toEn(s).slice(0, expectedLength());

        let focused = false;

        const paint = () => {
            const value = input ? input.value : '';
            const expected = expectedLength();
            const activeIndex = focused && value.length < expected ? value.length : -1;
            boxes.forEach((box, i) => {
                const digit = value[i] || '';
                box.textContent = digit;
                box.classList.toggle('is-filled', digit !== '');
                box.classList.toggle('is-active', i === activeIndex);
            });
        };

        const applyLength = () => {
            if (input) input.setAttribute('maxlength', String(expectedLength()));
        };

        const maybeAutoSubmit = (code) => {
            if (code.length !== expectedLength() || !otpFormEl) return;
            if (otpFormEl.dataset.autoSubmitting === '1') return;
            otpFormEl.dataset.autoSubmitting = '1';
            if (typeof otpFormEl.requestSubmit === 'function') {
                otpFormEl.requestSubmit();
            } else {
                otpFormEl.dispatchEvent(new Event('submit', { cancelable: true, bubbles: true }));
            }
            setTimeout(() => { delete otpFormEl.dataset.autoSubmitting; }, 1200);
        };

        if (input) {
            input.addEventListener('focus', () => { focused = true; paint(); });
            input.addEventListener('blur', () => { focused = false; paint(); });

            input.addEventListener('input', () => {
                applyLength();
                const code = clean(input.value);
                if (input.value !== code) input.value = code;
                paint();
                otpGrid.dispatchEvent(new Event('otp:changed'));
                maybeAutoSubmit(code);
            });
        }

        otpGrid.addEventListener('otp:sync', () => {
            applyLength();
            if (input) {
                const code = clean(input.value);
                if (input.value !== code) input.value = code;
            }
            paint();
        });

        otpGrid.addEventListener('otp:clear', () => {
            applyLength();
            if (input) input.value = '';
            paint();
            otpGrid.dispatchEvent(new Event('otp:changed'));

            if (input && otpGrid.offsetParent !== null) {
                setTimeout(() => input.focus(), 60);
            }
        });

        applyLength();
        paint();
    }

    const shareOverlay = document.getElementById('share-modal-overlay');
    const toastEl = document.getElementById('asb-toast');
    let toastTimer = null;

    const showToast = (msg, ms) => {
        if (!toastEl) { alert(msg); return; }
        toastEl.textContent = msg;

        toastEl.classList.remove('is-celebration');
        toastEl.classList.add('show');
        clearTimeout(toastTimer);
        toastTimer = setTimeout(() => toastEl.classList.remove('show'), ms || 2200);
    };
    window.asbToast = showToast;

    window.asbCelebrate = () => {
        if (!toastEl) return;
        toastEl.innerHTML = 'قفل اثر باز شد. حمایتتان برای ما بسیار ارزشمند است. با تشکر. <span class="asb-heart" aria-hidden="true">\u{1F49B}</span>';
        toastEl.classList.add('show', 'is-celebration');
        clearTimeout(toastTimer);
        toastTimer = setTimeout(() => {
            toastEl.classList.remove('show', 'is-celebration');
        }, 5200);
    };

    if (shareOverlay) {
        const openShare = () => {
            shareOverlay.hidden = false;
            requestAnimationFrame(() => requestAnimationFrame(() => shareOverlay.classList.add('open')));
            document.body.classList.add('asb-modal-lock');
        };
        const closeShare = () => {
            shareOverlay.classList.remove('open');
            document.body.classList.remove('asb-modal-lock');
            setTimeout(() => { shareOverlay.hidden = true; }, 220);
        };

        document.querySelectorAll('.js-open-share').forEach(b => b.addEventListener('click', openShare));
        document.querySelectorAll('.js-close-share').forEach(b => b.addEventListener('click', closeShare));
        shareOverlay.addEventListener('click', (e) => { if (e.target === shareOverlay) closeShare(); });
        document.addEventListener('keydown', (e) => {
            if (e.key === 'Escape' && !shareOverlay.hidden) closeShare();
        });

        const copyBtn = shareOverlay.querySelector('.js-copy-work-link');
        if (copyBtn) {
            copyBtn.addEventListener('click', async () => {
                try {
                    await navigator.clipboard.writeText(window.location.href);
                    closeShare();
                    showToast('پیوند کپی شد');
                } catch (err) {
                    showToast('کپی نشد');
                }
            });
        }
    }

const whenSupabaseReady = (run) => {
    let waited = 0;
    const step = () => {
        if (window.asbSupabase) {
            run();
            return;
        }
        waited += 150;
        if (waited < 20000) setTimeout(step, 150);
    };
    step();
};

const initReadState = () => {
    const wrap = document.getElementById('read-state');
    const btn = document.getElementById('mark-read-btn');
    const label = document.getElementById('mark-read-text');
    if (!wrap || !btn || !label) return;

    let completed = false;
    let busy = false;

    let version = 0;

    const paint = () => {
        btn.classList.toggle('is-done', completed);
        label.textContent = completed ? 'مطالعه کرده‌ام' : 'مطالعه کرده‌اید؟';
        btn.title = completed
            ? 'با لمس «مطالعه کرده‌ام» می‌توانید این اثر را از مطالعه‌شده‌های خود حذف کنید.'
            : 'با لمس «مطالعه کرده‌اید؟» این اثر را به مطالعه‌شده‌های خود اضافه کنید.';
    };

    const say = (msg) => {
        if (typeof window.asbToast === 'function') window.asbToast(msg);
    };

    btn.addEventListener('click', async () => {
        if (busy || typeof window.setWorkCompleted !== 'function') return;
        busy = true;
        const next = !completed;
        const ok = await window.setWorkCompleted(next);
        if (ok) {
            version += 1;
            completed = next;
            paint();
            say(next ? 'در مطالعه‌شده‌ها ثبت شد.' : 'از مطالعه‌شده‌ها حذف شد.');

            window.dispatchEvent(new CustomEvent('asb-read-state-changed', { detail: { completed: next, from: 'pill' } }));
            if (typeof window.refreshContinueRow === 'function') window.refreshContinueRow();
        } else {
            say('انجام نشد. دوباره تلاش کنید.');
        }
        busy = false;
    });

    const load = async () => {
        if (typeof window.isWorkCompleted !== 'function') return;
        const asked = version;
        let answer;
        try {
            answer = await window.isWorkCompleted();
        } catch (e) {
            answer = false;
        }
        if (asked !== version) return;
        completed = !!answer;
        paint();
    };

    paint();
    whenSupabaseReady(() => {
        load();
        try {
            window.asbSupabase.auth.onAuthStateChange(() => load());
        } catch (e) { }
    });

    window.addEventListener('asb-read-state-changed', (e) => {
        const d = e && e.detail;
        if (d && d.from === 'pill') return;
        if (d && typeof d.completed === 'boolean') {
            version += 1;
            completed = d.completed;
            paint();
            return;
        }
        load();
    });
};

initReadState();

const initShelfPicker = () => {
    const btn = document.getElementById('shelf-pick-btn');
    const btnText = document.getElementById('shelf-pick-text');
    const wantBtn = document.getElementById('want-btn');
    const overlay = document.getElementById('shelf-sheet-overlay');
    if (!btn || !btnText || !overlay) return;

    const panels = overlay.querySelectorAll('.lib-sheet-panel');
    const standingList = document.getElementById('shelf-standing');
    const customList = document.getElementById('shelf-custom');
    const newTrigger = document.getElementById('shelf-new-trigger');
    const newInput = document.getElementById('shelf-new-input');
    const createBtn = document.getElementById('shelf-create-btn');

    const SHELF_STORE_KEY = 'asb_library_shelves_v1';
    const slug = window.location.pathname.replace(/^\/|\/$/g, '').split('/').pop() || 'unknown';

    const tick = '<span class="lib-sheet-tick"><svg viewBox="0 0 24 24" width="14" height="14" fill="none" stroke="currentColor"'
        + ' stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">'
        + '<polyline points="20 6 9 17 4 12"></polyline></svg></span>';
    const esc = (s) => String(s).replace(/[&<>"']/g, (c) => ({
        '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;'
    }[c]));

    let busy = false;
    let version = 0;
    let returnFocus = null;
    let customShelves = [];
    let state = { saved: false, owned: false, percentage: 0, completed: false };

    const say = (msg) => {
        if (typeof window.asbToast === 'function') window.asbToast(msg);
    };

    const readShelves = () => {
        if (window.asbShelfStore) return window.asbShelfStore.readLocal();
        try {
            const raw = localStorage.getItem(SHELF_STORE_KEY);
            const list = raw ? JSON.parse(raw) : [];
            return Array.isArray(list) ? list : [];
        } catch (e) {
            return [];
        }
    };

    const writeShelves = () => {
        if (window.asbShelfStore) { window.asbShelfStore.save(customShelves); return; }
        try { localStorage.setItem(SHELF_STORE_KEY, JSON.stringify(customShelves)); } catch (e) {  }
    };

    const inNamedShelf = () => customShelves.some(s => Array.isArray(s.slugs) && s.slugs.includes(slug));

    const wantList = () => (window.asbShelfStore && window.asbShelfStore.want) ? window.asbShelfStore.want() : null;
    const legacyWant = () => state.saved && !state.owned;
    const inWantList = () => { const w = wantList(); return !!(w && w.slugs.includes(slug)); };
    const wantedNow = () => {
        if (state.completed || state.percentage) return false;
        const w = wantList();
        return inWantList() || (!(w && w.seeded) && legacyWant());
    };

    const paintButton = () => {

        const filed = inNamedShelf();
        btn.classList.toggle('is-saved', filed);
        btnText.textContent = filed ? 'در قفسه‌های من' : 'افزودن به قفسه';
        if (wantBtn) {
            const on = wantedNow();
            wantBtn.classList.toggle('is-on', on);
            wantBtn.setAttribute('aria-pressed', on ? 'true' : 'false');
        }
    };

    const standingRow = (id, title, on) => `
        <li><button type="button" class="lib-sheet-item${on ? ' is-on' : ''}" data-standing="${id}">
            ${tick}<span>${title}</span>
        </button></li>`;

    const render = () => {

        if (standingList) {
            standingList.innerHTML = '';
            standingList.hidden = true;
            const head = standingList.previousElementSibling;
            if (head && head.classList.contains('lib-sheet-label')) head.hidden = true;
        }

        if (customList) {
            customList.innerHTML = customShelves.length
                ? customShelves.map(s => `
                    <li><button type="button" class="lib-sheet-item${(s.slugs || []).includes(slug) ? ' is-on' : ''}"
                            data-shelf-toggle="${esc(s.id)}">${tick}<span>${esc(s.title)}</span></button></li>`
                ).join('')

                : '<li class="shelf-empty"><strong class="shelf-empty-title">چه نامی روی اولین قفسه‌تان می‌گذارید؟</strong>'
                    + '<span class="shelf-empty-line">با قفسه می‌توانید کتاب‌هایتان را تمیز بچینید.</span></li>';
        }

        paintButton();
    };

    const ensureSaved = async () => {
        if (state.saved || state.owned) return true;
        if (!window.asbCloudSync || !window.asbCloudSync.setLibrarySaved) return false;
        const ok = await window.asbCloudSync.setLibrarySaved(slug, true);
        if (ok) state.saved = true;
        return ok;
    };

    const setSaved = async (shouldSave) => {
        if (!window.asbCloudSync || !window.asbCloudSync.setLibrarySaved) return false;
        const ok = await window.asbCloudSync.setLibrarySaved(slug, shouldSave);
        if (ok) state.saved = shouldSave;
        return ok;
    };

    const setCompleted = async (completed) => {
        if (typeof window.setWorkCompleted !== 'function') return false;
        const ok = await window.setWorkCompleted(completed);
        if (ok) {
            version += 1;
            state.completed = completed;

            state.percentage = completed ? 100 : 0;
            window.dispatchEvent(new CustomEvent('asb-read-state-changed', { detail: { completed, from: 'sheet' } }));
            if (typeof window.refreshContinueRow === 'function') window.refreshContinueRow();
        }
        return ok;
    };

    const onStanding = async (id) => {
        if (id === 'read') {
            const ok = await setCompleted(!state.completed);
            if (!ok) { say('انجام نشد. دوباره تلاش کنید.'); return; }
            say(state.completed ? 'در مطالعه‌شده‌ها ثبت شد.' : 'از مطالعه‌شده‌ها حذف شد.');
            return;
        }

        if (id === 'want') {

            if (state.owned) { say('این اثر برای همیشه در کتابخانه‌ی شماست.'); return; }
            const ok = await setSaved(!state.saved);
            if (!ok) { say('انجام نشد. دوباره تلاش کنید.'); return; }
            say(state.saved ? 'به کتابخانه افزوده شد.' : 'از کتابخانه حذف شد.');
            return;
        }

        if (state.completed) await setCompleted(false);
        const ok = await ensureSaved();
        if (!ok) say('انجام نشد. دوباره تلاش کنید.');
    };

    let wantBusy = false;
    const onWant = async () => {
        if (wantBusy || !window.asbShelfStore || !window.asbShelfStore.setWant) return;
        wantBusy = true;
        try {

            const fresh = await window.asbShelfStore.pull().catch(() => null);
            if (fresh) customShelves = fresh;
            if (wantedNow()) {
                if (inWantList()) window.asbShelfStore.setWant(slug, false);
                else if (legacyWant() && !(await setSaved(false))) { say('انجام نشد. دوباره تلاش کنید.'); return; }
            } else {
                if (state.completed && !(await setCompleted(false))) { say('انجام نشد. دوباره تلاش کنید.'); return; }
                if (!(await ensureSaved())) { say('انجام نشد. دوباره تلاش کنید.'); return; }
                window.asbShelfStore.setWant(slug, true);
            }
        } finally {
            wantBusy = false;
            render();
        }
    };
    if (wantBtn) wantBtn.addEventListener('click', onWant);

    const onCustom = async (id) => {
        const shelf = customShelves.find(s => s.id === id);
        if (!shelf) return;
        shelf.slugs = shelf.slugs || [];
        const at = shelf.slugs.indexOf(slug);
        if (at === -1) {
            shelf.slugs.push(slug);

            await ensureSaved();
        } else {
            shelf.slugs.splice(at, 1);
        }
        writeShelves();
        render();
    };

    const openSheet = (panelId, trigger) => {
        panels.forEach(p => { p.hidden = p.id !== panelId; });
        returnFocus = trigger && trigger.focus ? trigger : null;
        overlay.classList.add('is-open');
        overlay.setAttribute('aria-hidden', 'false');
        btn.setAttribute('aria-expanded', 'true');
        document.body.classList.add('asb-modal-lock');
    };

    const closeSheet = () => {
        if (!overlay.classList.contains('is-open')) return;
        overlay.classList.remove('is-open');
        overlay.setAttribute('aria-hidden', 'true');
        btn.setAttribute('aria-expanded', 'false');
        document.body.classList.remove('asb-modal-lock');
        if (returnFocus) returnFocus.focus();
        returnFocus = null;
    };

    btn.addEventListener('click', () => {
        customShelves = readShelves();
        render();
        openSheet('shelf-panel-pick', btn);
        load();
    });

    overlay.addEventListener('click', async (e) => {
        if (e.target === overlay) { closeSheet(); return; }

        const closer = e.target.closest('[data-shelf-close]');
        if (closer) { closeSheet(); return; }

        if (busy) return;
        const standing = e.target.closest('[data-standing]');
        const toggle = e.target.closest('[data-shelf-toggle]');
        if (!standing && !toggle) return;

        busy = true;
        if (standing) await onStanding(standing.getAttribute('data-standing'));
        else await onCustom(toggle.getAttribute('data-shelf-toggle'));
        render();
        busy = false;
    });

    document.addEventListener('keydown', (e) => {
        if (e.key === 'Escape') closeSheet();
    });

    if (newTrigger) {
        newTrigger.addEventListener('click', () => {
            panels.forEach(p => { p.hidden = p.id !== 'shelf-panel-new'; });
            if (!newInput) return;
            newInput.value = '';
            if (createBtn) createBtn.disabled = true;

            setTimeout(() => newInput.focus(), 260);
        });
    }

    if (newInput) {
        newInput.addEventListener('input', () => {
            if (createBtn) createBtn.disabled = newInput.value.trim().length === 0;
        });
        newInput.addEventListener('keydown', (e) => {
            if (e.key === 'Enter' && createBtn && !createBtn.disabled) createBtn.click();
        });
    }

    if (createBtn) {
        createBtn.addEventListener('click', async () => {
            const title = (newInput ? newInput.value : '').trim();
            if (!title) return;
            customShelves.push({
                id: `shelf-${Date.now()}`,
                title: title,
                slugs: [slug],
                createdAt: new Date().toISOString()
            });
            writeShelves();
            await ensureSaved();
            render();
            panels.forEach(p => { p.hidden = p.id !== 'shelf-panel-pick'; });
            say('قفسه ساخته شد و اثر در آن گذاشته شد.');
        });
    }

    const load = async () => {
        const asked = version;
        customShelves = readShelves();
        if (!window.asbSupabase) { render(); return; }
        const { data: { session } } = await window.asbSupabase.auth.getSession();
        if (!session) { render(); return; }
        try {
            if (window.asbShelfStore) {
                const list = await window.asbShelfStore.pull().catch(() => null);
                if (list) customShelves = list;
            }
            if (window.asbCloudSync && window.asbCloudSync.getLibraryState) {
                const lib = await window.asbCloudSync.getLibraryState(slug);
                if (lib) { state.saved = lib.saved; state.owned = lib.owned; }
            }
            const { data } = await window.asbSupabase.from('reading_progress')
                .select('percentage, is_completed')
                .eq('user_id', session.user.id)
                .eq('content_slug', slug)
                .limit(1);
            const row = Array.isArray(data) && data.length ? data[0] : null;

            if (asked !== version) { render(); return; }
            state.percentage = row ? Math.round(row.percentage || 0) : 0;
            state.completed = !!(row && row.is_completed);
        } catch (e) {
            console.error('Shelf State Error:', e);
        }
        render();
    };

    render();
    whenSupabaseReady(load);
    window.addEventListener('asb-read-state-changed', (e) => {
        const d = e && e.detail;
        if (d && d.from === 'sheet') return;
        if (d && typeof d.completed === 'boolean') {
            version += 1;
            state.completed = d.completed;
            state.percentage = d.completed ? 100 : 0;

            if (d.completed && inWantList()) window.asbShelfStore.setWant(slug, false);
            render();
            return;
        }
        load();
    });
};

initShelfPicker();

(() => {
    const ENDPOINT = '/api/site/admin';
    const POLL_MS = 120;
    const WAIT_MS = 10000;
    const RETRY_MS = 1500;
    const REASK_MS = 60000;

    let allowed = false;
    let decided = false;
    let heldEmail = '';
    let heldToken = '';
    let askedAt = 0;
    let running = null;
    let resolveReady = null;
    const ready = new Promise((resolve) => { resolveReady = resolve; });

    const announce = (value) => {
        const next = value === true;
        const changed = allowed !== next;
        allowed = next;
        if (!decided) {
            decided = true;
            resolveReady(next);
        }
        if (changed) {
            document.dispatchEvent(new CustomEvent('asb:site-admin', {
                detail: { isAdmin: next }
            }));
        }
    };

    const askWorker = async (session) => {
        const token = String((session && session.access_token) || '');
        if (!token) return false;
        try {
            const res = await fetch(ENDPOINT, {
                headers: { 'Authorization': `Bearer ${token}` },
                cache: 'no-store'
            });
            if (res.status === 401) return false;
            if (!res.ok) return null;
            const answer = await res.json().catch(() => null);
            return !!(answer && answer.isAdmin === true);
        } catch (e) {
            return null;
        }
    };

    const decide = async (session, force) => {
        const user = session && session.user;
        const email = String((user && user.email) || '').trim().toLowerCase();
        const token = String((session && session.access_token) || '');
        if (!email || !token) {
            heldEmail = '';
            heldToken = '';
            announce(false);
            return false;
        }
        if (!force && email === heldEmail && token === heldToken
            && Date.now() - askedAt < REASK_MS) {
            return allowed;
        }
        let answer = await askWorker(session);
        if (answer === null) {
            await new Promise((resolve) => setTimeout(resolve, RETRY_MS));
            answer = await askWorker(session);
        }

        if (answer === null) return allowed;
        heldEmail = email;
        heldToken = token;
        askedAt = Date.now();
        announce(answer);
        return answer;
    };

    const clientReady = async () => {
        const started = Date.now();
        while (!window.asbSupabase) {
            if (Date.now() - started > WAIT_MS) return null;
            await new Promise((resolve) => setTimeout(resolve, POLL_MS));
        }
        return window.asbSupabase;
    };

    const start = async () => {
        const client = await clientReady();
        if (!client) {
            announce(false);
            return;
        }
        let session = null;
        try {
            const { data } = await client.auth.getSession();
            session = (data && data.session) || null;
        } catch (e) {
            announce(false);
            return;
        }
        await decide(session, true);
        try {
            client.auth.onAuthStateChange((event, nextSession) => {

                if (event === 'TOKEN_REFRESHED') return;
                decide(nextSession, false).catch(() => { });
            });
        } catch (e) {  }
    };

    const refresh = () => {
        if (running) return running;
        running = (async () => {
            const client = await clientReady();
            if (!client) {
                announce(false);
                return false;
            }
            let session = null;
            try {
                const { data } = await client.auth.getSession();
                session = (data && data.session) || null;
            } catch (e) {
                return allowed;
            }
            return decide(session, true);
        })().finally(() => { running = null; });
        return running;
    };

    window.asbAdmin = {
        ready,
        get isAdmin() { return allowed === true; },
        refresh
    };

    start();
})();

const ACCESS_CACHE_KEY = 'asb_owned_slugs';

const accessCacheKey = (uid) => `${ACCESS_CACHE_KEY}:${uid}`;

const ACCESS_PILLS = {
    purchase: {
        cls: 'access-owned',
        text: 'خریده‌اید',
        icon: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M20 6 9 17l-5-5"></path></svg>'
    },
    gift: {
        cls: 'access-gift',
        text: 'هدیه',
        icon: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">'
            + '<rect x="3" y="8" width="18" height="4" rx="1"></rect><path d="M12 8v13"></path>'
            + '<path d="M19 12v7a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2v-7"></path>'
            + '<path d="M7.5 8a2.5 2.5 0 0 1 0-5C11 3 12 8 12 8s1-5 4.5-5a2.5 2.5 0 0 1 0 5"></path></svg>'
    },
    creator: {
        cls: 'access-creator',
        text: 'اثر شما',
        icon: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">'
            + '<path d="M12 20h9"></path><path d="M16.5 3.5a2.12 2.12 0 0 1 3 3L7 19l-4 1 1-4Z"></path></svg>'
    },
    other: {
        cls: 'access-owned',
        text: 'دسترسی فعال',
        icon: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M20 6 9 17l-5-5"></path></svg>'
    }
};

ACCESS_PILLS.admin = ACCESS_PILLS.other;

const readAccessCache = (key) => {
    try {
        const raw = JSON.parse(localStorage.getItem(key) || '{}');
        return raw && typeof raw === 'object' && !Array.isArray(raw) ? raw : {};
    } catch (e) {
        return {};
    }
};

const applyAccessPills = (bySlug) => {
    if (!bySlug) return;
    const slugs = Object.keys(bySlug);
    if (!slugs.length) return;
    document.querySelectorAll('.access-pill.access-paid[data-slug]').forEach(pill => {
        const held = bySlug[pill.dataset.slug];
        if (!held) return;
        const kind = ACCESS_PILLS[held.access_type] || ACCESS_PILLS.other;
        pill.classList.remove('access-paid');
        pill.classList.add(kind.cls);
        pill.innerHTML = `${kind.icon} ${kind.text}`;
    });
};

const paintAdminPills = () => {
    if (!window.asbAdmin || !window.asbAdmin.isAdmin) return;
    const kind = ACCESS_PILLS.other;
    document.querySelectorAll('.access-pill[data-slug]').forEach(pill => {
        pill.classList.remove('access-paid', 'access-gift', 'access-creator', 'access-owned');
        pill.classList.add(kind.cls);
        pill.innerHTML = `${kind.icon} ${kind.text}`;
    });
};

const loadAccess = async () => {
    if (!window.asbSupabase) return null;
    try {
        const { data } = await window.asbSupabase.auth.getSession();
        if (!data || !data.session) {
            try { localStorage.removeItem(ACCESS_CACHE_KEY); } catch (e) { }
            return null;
        }

        const cacheKey = accessCacheKey(data.session.user.id);

        try { localStorage.removeItem(ACCESS_CACHE_KEY); } catch (e) { }
        applyAccessPills(readAccessCache(cacheKey));
        paintAdminPills();

        const askedFor = [
            'content_slug, access_type, sender_name',
            'content_slug, access_type',
            'content_slug'
        ];
        let rows = null;
        for (const select of askedFor) {
            const { data: ents, error } = await window.asbSupabase
                .from('entitlements')
                .select(select)
                .eq('user_id', data.session.user.id)
                .neq('access_type', 'saved');
            if (error) continue;
            rows = ents || [];
            break;
        }
        if (!rows) return null;

        const bySlug = {};
        rows.forEach(row => {
            bySlug[row.content_slug] = {
                access_type: row.access_type || 'purchase',
                sender_name: row.sender_name || null
            };
        });
        try { localStorage.setItem(cacheKey, JSON.stringify(bySlug)); } catch (e) { }
        applyAccessPills(bySlug);
        paintAdminPills();
        return bySlug;
    } catch (e) {
        return null;
    }
};

document.addEventListener('asb:site-admin', (e) => {
    if (e.detail && e.detail.isAdmin) paintAdminPills();
});

const ownedLabel = (kind, senderName) => {
    if (kind === 'creator') return 'شما پدیدآورنده‌ی این اثر هستید';
    if (kind === 'gift') return senderName ? `هدیه از طرف ${senderName}` : 'هدیه';
    if (kind && kind !== 'purchase') return 'دسترسی این اثر برای شما فعال است';
    return null;
};

window.asbAccess = { reload: loadAccess, ownedLabel };

loadAccess();

    const preorderCards = document.querySelectorAll('.preorder-card[data-book]');

    if (preorderCards.length) {
        const faNum = (n) => (typeof toPersianDigits === 'function')
            ? toPersianDigits(String(n))
            : String(n).replace(/\d/g, (d) => '۰۱۲۳۴۵۶۷۸۹'[d]);

        preorderCards.forEach((card) => {
            const when = card.querySelector('[data-when]');
            const iso = card.getAttribute('data-release');
            if (!when || !iso) return;
            const release = new Date(iso).getTime();
            if (!isFinite(release)) return;
            const diff = release - Date.now();
            if (diff <= 0) {

                when.hidden = true;
                return;
            }
            const days = Math.floor(diff / 86400000);
            const hours = Math.floor(diff / 3600000);
            when.classList.add('is-countdown');
            when.textContent = days >= 1
                ? faNum(days) + ' روز تا انتشار'
                : faNum(Math.max(hours, 1)) + ' ساعت تا انتشار';
        });

        const slugs = [...new Set(Array.from(preorderCards)
            .map((c) => c.getAttribute('data-book'))
            .filter(Boolean))];
        if (slugs.length) {
            fetch('/api/preorder/counts?slugs=' + encodeURIComponent(slugs.join(',')))
                .then((r) => (r.ok ? r.json() : null))
                .then((counts) => {
                    if (!counts) return;
                    preorderCards.forEach((card) => {
                        const sold = counts[card.getAttribute('data-book')] || 0;
                        if (sold < 10) return;
                        const proof = card.querySelector('[data-proof]');
                        const text = card.querySelector('[data-proof-text]');
                        if (!proof || !text) return;
                        text.textContent = faNum(sold) + ' نفر تا امروز پیش‌خرید کرده‌اند';
                        proof.hidden = false;
                    });
                })
                .catch(() => {  });
        }
    }

    (function () {

        var fine = window.matchMedia('(hover: hover) and (pointer: fine)');
        var calm = window.matchMedia('(prefers-reduced-motion: reduce)');
        if (!fine.matches || calm.matches) return;

        var MAX_DEG = 8;
        var SHADOW_SHIFT = 22;

        document
            .querySelectorAll('.preorder-card.is-featured .preorder-cover, .content-card .cover .story-cover, .pl-cover--main')
            .forEach(function (cover) {
                var frame = null;
                var px = 0;
                var py = 0;
                var maxDeg = parseFloat(cover.dataset.tiltMax) || MAX_DEG;

                var apply = function () {
                    frame = null;

                    var depth = Math.min(Math.abs(px), Math.abs(py)) * 2;
                    cover.style.setProperty('--pl-tilt-y', (px * maxDeg).toFixed(2) + 'deg');
                    cover.style.setProperty('--pl-tilt-x', (-py * maxDeg).toFixed(2) + 'deg');

                    cover.style.setProperty('--pl-shadow-x', (-px * SHADOW_SHIFT * 2).toFixed(1) + 'px');
                    cover.style.setProperty('--pl-shadow-y', (-py * SHADOW_SHIFT * 2).toFixed(1) + 'px');
                    cover.style.setProperty('--pl-tilt-depth', depth.toFixed(3));
                };

                cover.addEventListener('pointermove', function (e) {
                    var r = cover.getBoundingClientRect();
                    px = (e.clientX - r.left) / r.width - 0.5;
                    py = (e.clientY - r.top) / r.height - 0.5;
                    if (frame === null) frame = requestAnimationFrame(apply);
                });

                cover.addEventListener('pointerleave', function () {
                    if (frame !== null) {
                        cancelAnimationFrame(frame);
                        frame = null;
                    }
                    cover.style.setProperty('--pl-tilt-x', '0deg');
                    cover.style.setProperty('--pl-tilt-y', '0deg');
                    cover.style.setProperty('--pl-shadow-x', '0px');
                    cover.style.setProperty('--pl-shadow-y', '0px');
                    cover.style.setProperty('--pl-tilt-depth', '0');
                });
            });
    })();

(function () {
    var badge = document.querySelector('.footer-trust-badge');
    if (!badge) return;
    var img = badge.querySelector('img');
    if (!img) return;

    var show = function () { badge.classList.remove('is-hidden'); };

    if (img.complete) {
        if (img.naturalWidth > 0) show();
    } else {
        img.addEventListener('load', function () {
            if (img.naturalWidth > 0) show();
        });
    }
})();

(function () {
    var SETTLE_MS = 700;

    document.querySelectorAll('.ereader-sheet, .annotations-body')
        .forEach(function (panel) {
            var timer = null;
            panel.addEventListener('scroll', function () {
                panel.classList.add('is-scrolling');
                if (timer) clearTimeout(timer);
                timer = setTimeout(function () {
                    panel.classList.remove('is-scrolling');
                    timer = null;
                }, SETTLE_MS);
            }, { passive: true });
        });
})();

    (() => {
        const form = document.getElementById('contact-form');
        if (!form) return;
        const accountEl = document.getElementById('contact-account');
        const submitBtn = form.querySelector('button[type="submit"]');
        const defaultBtnText = submitBtn ? submitBtn.innerText : '';

        const notify = (msg) => {
            if (typeof window.asbToast === 'function') window.asbToast(msg);
            else alert(msg);
        };

        form.noValidate = true;

        const fields = ['name', 'subject', 'message'].map(id => document.getElementById(id)).filter(Boolean);

        let waitingAfterSignIn = false;

        const readSession = () => {
            if (!window.asbSupabase) return Promise.resolve(null);
            return window.asbSupabase.auth.getSession()
                .then(({ data }) => (data && data.session) || null)
                .catch(() => null);
        };

        const paintAccount = (session) => {
            if (!accountEl) return;
            accountEl.value = (session && session.user && session.user.email) || '';
        };

        const send = async (session) => {
            if (submitBtn) {
                submitBtn.disabled = true;
                submitBtn.innerText = 'در حال ارسال...';
            }
            const payload = {
                name: (document.getElementById('name') || {}).value || '',
                subject: (document.getElementById('subject') || {}).value || '',
                message: (document.getElementById('message') || {}).value || ''
            };
            try {
                const res = await fetch('/api/contact', {
                    method: 'POST',
                    headers: {
                        'Content-Type': 'application/json',
                        'Authorization': `Bearer ${session.access_token}`
                    },
                    body: JSON.stringify(payload)
                });
                const data = await res.json().catch(() => ({}));
                if (res.ok) {
                    form.reset();
                    paintAccount(session);
                    notify('ایمیل شما ارسال شد.');
                } else {

                    notify(data.error || 'پیام ارسال نشد.');
                }
            } catch (e) {
                notify('ارتباط با سرور برقرار نشد.');
            } finally {
                if (submitBtn) {
                    submitBtn.disabled = false;
                    submitBtn.innerText = defaultBtnText;
                }
            }
        };

        form.addEventListener('submit', (e) => {
            e.preventDefault();
            const empty = fields.find(f => !(f.value || '').trim());
            if (empty) {
                notify('لطفاً این بخش را پُر کنید.');
                empty.focus();
                return;
            }
            readSession().then((session) => {
                if (session) { send(session); return; }

                waitingAfterSignIn = true;
                if (typeof window.asbOpenLoginModal === 'function') {
                    window.asbOpenLoginModal();
                }
            });
        });

        const watchAuth = () => {
            if (!window.asbSupabase) {

                if ((watchAuth.attempts = (watchAuth.attempts || 0) + 1) < 60) {
                    setTimeout(watchAuth, 100);
                }
                return;
            }
            readSession().then(paintAccount);
            try {
                window.asbSupabase.auth.onAuthStateChange((event, session) => {
                    paintAccount(session);
                    if (event === 'SIGNED_IN' && waitingAfterSignIn && session) {
                        waitingAfterSignIn = false;
                        send(session);
                    }
                });
            } catch (e) { }
        };

        watchAuth();
    })();

(async () => {
    const overlay = document.getElementById('payment-modal-overlay');
    const giftTpl = document.getElementById('gift-checkout-tpl');
    if (!overlay || !giftTpl) return;

    const box = () => overlay.querySelector('.auth-modal-box');
    const find = (id) => document.getElementById(id);

    const draft = { recipientName: '', recipientEmail: '', giftMessage: '', senderName: '' };

    const currentSlug = (() => {
        const last = window.location.pathname.replace(/^\/|\/$/g, '').split('/').pop().replace('.html', '');
        return last || 'home';
    })();

    const liveToken = async () => {
        try {
            const { data } = await window.asbSupabase.auth.getSession();
            return (data && data.session && data.session.access_token) || '';
        } catch (e) { return ''; }
    };

    const clientReady = async () => {
        const started = Date.now();
        while (!window.asbSupabase) {
            if (Date.now() - started > 10000) return null;
            await new Promise((resolve) => setTimeout(resolve, 120));
        }
        return window.asbSupabase;
    };

    const bodyHTML = () => giftTpl.innerHTML;

    const typedValue = (id, key) => {
        const el = find(id);
        return String((el && el.value) || draft[key] || '').trim();
    };

    const restoreDraft = () => {
        const pairs = [
            ['gift-recipient-name', 'recipientName'],
            ['gift-recipient-email', 'recipientEmail'],
            ['gift-message', 'giftMessage'],
            ['buyer-name-input', 'senderName'],
        ];
        pairs.forEach(([id, key]) => {
            const el = find(id);
            if (el && !el.value) el.value = draft[key];
        });
    };

    const paywallCards = () => Array.from(document.querySelectorAll('#paywall-overlay .paywall-tier-btn'));
    const laneOf = (btn) => btn.dataset.lane || 'rial';

    const chosenTier = () => {
        const lit = paywallCards().find((btn) => btn.classList.contains('active'));
        return (lit && lit.dataset.tier) || 'base';
    };

    const paintTiers = () => {
        const tier = chosenTier();
        overlay.querySelectorAll('.gift-tier-btn').forEach((btn) => {
            const on = btn.dataset.giftTier === tier;
            btn.classList.toggle('active', on);
            btn.setAttribute('aria-checked', on ? 'true' : 'false');
        });
        overlay.querySelectorAll('.gift-pay-amount').forEach((hint) => {
            const text = tier === 'special' ? hint.dataset.special : hint.dataset.base;
            if (text) hint.textContent = text;
        });
    };

    const chooseTier = (tier) => {
        const cards = paywallCards();
        const lit = cards.find((btn) => btn.classList.contains('active'));
        const lane = lit ? laneOf(lit) : 'rial';
        const target = cards.find((btn) => (btn.dataset.tier || 'base') === tier && laneOf(btn) === lane);
        if (!target) return;
        cards.forEach((btn) => btn.classList.toggle('active', btn === target));
        paintTiers();
    };

    const MESSAGE_LIMIT = 140;
    const faDigits = (value) => String(value).replace(/[0-9]/g, (d) => '۰۱۲۳۴۵۶۷۸۹'[d]);

    const renderMessageCount = () => {
        const field = find('gift-message');
        const count = find('gift-message-count');
        if (!field || !count) return;
        const left = Math.max(0, MESSAGE_LIMIT - String(field.value || '').length);
        const full = left === 0;
        count.textContent = `${faDigits(left)} نویسه باقی‌مانده`;
        count.classList.toggle('is-full', full);
        field.classList.toggle('is-full', full);
        field.setAttribute('aria-describedby', count.id);
    };

    let guessWritten = false;

    const lookupRecipient = async (email) => {
        const bare = String(email || '').trim().toLowerCase();
        if (!/^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/.test(bare)) return;
        let token = '';
        try {
            const { data } = await window.asbSupabase.auth.getSession();
            token = (data && data.session && data.session.access_token) || '';
        } catch (e) { return; }
        if (!token) return;
        let name = '';
        try {
            const res = await fetch(`/api/profile/lookup?email=${encodeURIComponent(bare)}`, {
                headers: { 'Authorization': `Bearer ${token}` }
            });
            const answer = await res.json().catch(() => ({}));
            name = res.ok && answer && answer.name ? String(answer.name).trim() : '';
        } catch (e) { return; }
        const target = find('gift-recipient-name');
        if (!name || !target) return;

        if (target.value.trim() && !guessWritten) return;
        target.value = name;
        guessWritten = true;
        draft.recipientName = name;
    };

    let lookupTimer = 0;
    const scheduleLookup = (email, immediate) => {
        clearTimeout(lookupTimer);
        if (!email) return;
        lookupTimer = setTimeout(() => lookupRecipient(email), immediate ? 0 : 550);
    };

    overlay.addEventListener('input', (e) => {
        const id = e.target && e.target.id;
        if (id === 'gift-recipient-name') {
            draft.recipientName = e.target.value;
            guessWritten = false;
            const hint = find('gift-recipient-hint');
            if (hint) { hint.textContent = ''; hint.classList.remove('pay-name-error'); }
        } else if (id === 'gift-recipient-email') {
            draft.recipientEmail = e.target.value;
            const hint = find('gift-email-hint');
            if (hint) { hint.textContent = ''; hint.classList.remove('pay-name-error'); }
            scheduleLookup(e.target.value, false);
        } else if (id === 'gift-message') {
            draft.giftMessage = e.target.value;
            renderMessageCount();
        } else if (id === 'buyer-name-input') {
            draft.senderName = e.target.value;
        }
    });

    overlay.addEventListener('blur', (e) => {
        if (e.target && e.target.id === 'gift-recipient-email') {
            scheduleLookup(e.target.value, true);
        }
    }, true);

    let installedFor = null;

    let issuerRole = '';
    let eligibilityAt = 0;
    let eligibilityFor = '';

    const syncIssuerChrome = () => {
        const issue = find('gift-admin-issue-btn');
        const rails = document.querySelector('.gift-dialog-body .pay-options');
        if (!issue || !rails) return;
        const free = issuerRole === 'admin' || issuerRole === 'creator';
        rails.hidden = free;
        const desc = find('payment-modal-desc');
        if (desc) desc.hidden = free;
        issue.hidden = !free;
        if (free) {
            issue.textContent = issuerRole === 'creator'
                ? 'صدور رایگان کارت هدیه'
                : 'صدور آنی کارت هدیه (مدیر)';
        }
    };

    const refreshEligibility = async (force) => {
        if (!force && eligibilityFor === currentSlug && Date.now() - eligibilityAt < 60000) {
            syncIssuerChrome();
            return issuerRole;
        }
        const client = await clientReady();
        if (!client) return issuerRole;
        const token = await liveToken();
        if (!token) {

            issuerRole = '';
            syncIssuerChrome();
            return '';
        }
        try {
            const res = await fetch(`/api/gift/eligibility?slug=${encodeURIComponent(currentSlug)}`, {
                headers: { 'Authorization': `Bearer ${token}` },
                cache: 'no-store'
            });
            const answer = await res.json().catch(() => ({}));
            if (res.ok && answer && answer.ok) {
                issuerRole = String(answer.role || '');
            }
        } catch (e) {  }
        eligibilityFor = currentSlug;
        eligibilityAt = Date.now();
        syncIssuerChrome();
        return issuerRole;
    };

    const noteAdmin = () => {
        const admin = window.asbAdmin;
        if (admin && admin.ready) admin.ready.then(() => refreshEligibility(false)).catch(() => { });
        else refreshEligibility(false);
    };

    document.addEventListener('asb:site-admin', () => refreshEligibility(true));

    const install = () => {
        syncIssuerChrome();
        noteAdmin();
        const current = find('gift-recipient-name');
        if (!current) return;
        if (installedFor !== current) {
            installedFor = current;
            restoreDraft();
            if (draft.recipientEmail) scheduleLookup(draft.recipientEmail, false);
        }

        renderMessageCount();
        paintTiers();
    };

    if (box()) {
        const watcher = new MutationObserver(install);
        watcher.observe(box(), { childList: true });
    }

    const giftPick = find('gift-pick-btn');
    if (giftPick) {
        giftPick.addEventListener('click', () => {
            if (typeof window.asbOpenPayment === 'function') window.asbOpenPayment(true);
        });
    }

    window.asbGift = {
        bodyHTML,

        showError: (message, hintId = 'gift-email-hint') => {
            const hint = find(hintId) || find('gift-email-hint');
            if (!hint) return;
            hint.textContent = String(message || '');
            hint.classList.add('pay-name-error');
        },
        fields: () => ({
            recipientName: typedValue('gift-recipient-name', 'recipientName'),
            recipientEmail: typedValue('gift-recipient-email', 'recipientEmail'),
            giftMessage: typedValue('gift-message', 'giftMessage'),
            senderName: typedValue('buyer-name-input', 'senderName'),

            cardTheme: 'night',
        }),
    };

    const EMAIL_RE = /^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/;

    const isGiftPhone = (value) => /^(?:\+98|0098|98|0)?9\d{9}$/.test(String(value || '').replace(/[۰-۹]/g, (d) => String(d.charCodeAt(0) - 0x06f0)).replace(/[٠-٩]/g, (d) => String(d.charCodeAt(0) - 0x0660)).replace(/[\s\-()]/g, ''));

    const renewedToken = async () => {
        try {
            const { data } = await window.asbSupabase.auth.refreshSession();
            return (data && data.session && data.session.access_token) || '';
        } catch (e) { return ''; }
    };

    const postInstant = (token, payload) => fetch('/api/gift/instant', {
        method: 'POST',
        headers: {
            'Content-Type': 'application/json',
            'Authorization': `Bearer ${token}`
        },
        body: JSON.stringify(payload)
    });

    const closeDialog = () => {
        overlay.setAttribute('aria-hidden', 'true');
        overlay.classList.remove('active');
        document.body.classList.remove('asb-modal-lock');
    };

    let issuing = false;

    const issueFreeGift = async () => {
        const btn = find('gift-admin-issue-btn');
        if (!btn || issuing) return;
        if (issuerRole !== 'admin' && issuerRole !== 'creator') {
            await refreshEligibility(true);
            if (issuerRole !== 'admin' && issuerRole !== 'creator') return;
        }

        const fields = window.asbGift.fields();
        if (!fields.recipientName) {
            window.asbGift.showError('لطفاً نام گیرنده را وارد کنید.', 'gift-recipient-hint');
            const input = find('gift-recipient-name');
            if (input) input.focus();
            return;
        }
        if (fields.recipientEmail && !EMAIL_RE.test(fields.recipientEmail) && !isGiftPhone(fields.recipientEmail)) {
            window.asbGift.showError('لطفاً ایمیل یا شماره را درست کنید یا جایش را خالی بگذارید.');
            const input = find('gift-recipient-email');
            if (input) input.focus();
            return;
        }
        if (!window.asbSupabase) return;

        issuing = true;
        btn.disabled = true;
        try {
            let token = await liveToken();
            if (!token) {
                if (typeof window.asbOpenLoginModal === 'function') window.asbOpenLoginModal();
                return;
            }
            let res = await postInstant(token, { slug: currentSlug, ...fields });
            if (res.status === 401) {
                token = await renewedToken();
                if (token) res = await postInstant(token, { slug: currentSlug, ...fields });
            }
            const answer = await res.json().catch(() => ({}));

            if (res.status === 401) {
                if (window.asbAdmin && window.asbAdmin.refresh) window.asbAdmin.refresh();
                if (typeof window.asbOpenLoginModal === 'function') window.asbOpenLoginModal();
                return;
            }
            if (res.status === 403) {
                await refreshEligibility(true);
                window.asbGift.showError('اجازه‌ی صدور رایگان این کارت هدیه را ندارید.');
                return;
            }
            if (res.status === 409 && answer.error === 'recipient_already_owns') {
                window.asbGift.showError('کاربر مورد نظرتان پیش‌تر این اثر را تهیه کرده‌است.');
                return;
            }
            if (!res.ok || !answer.ok || !answer.giftCode) {
                window.asbGift.showError(answer.message || 'خطا در برقراری ارتباط با سرور.');
                return;
            }

            closeDialog();
            if (window.asbGiftCard) {
                window.asbGiftCard.open(answer, { onNew: () => window.asbOpenPayment(true) });
            }
        } catch (e) {
            window.asbGift.showError('خطا در برقراری ارتباط با سرور.');
        } finally {
            issuing = false;
            btn.disabled = false;
        }
    };

    overlay.addEventListener('click', (e) => {
        const tierBtn = e.target.closest && e.target.closest('.gift-tier-btn');
        if (tierBtn) {
            e.preventDefault();
            chooseTier(tierBtn.dataset.giftTier);
            return;
        }
        const btn = e.target.closest && e.target.closest('#gift-admin-issue-btn');
        if (!btn) return;
        e.preventDefault();
        issueFreeGift();
    });
})();

(() => {
    const find = (id) => document.getElementById(id);

    const say = (msg) => {
        if (typeof window.asbToast === 'function') window.asbToast(msg);
    };

    const SITE_HOST = 'asbpub.ir';
    const SITE_ORIGIN = `https://www.${SITE_HOST}`;
    const LIBRARY_DISPLAY = `${SITE_HOST}/library`;
    const LIBRARY_URL = `${SITE_ORIGIN}/library`;
    const GIFT_LINK_BASE = `${LIBRARY_DISPLAY}?gift=`;
    const SUPPORT_HANDLE = 't.me/asb_pub_billing';

    const firstOf = (...values) => {
        for (const value of values) {
            const text = String(value == null ? '' : value).trim();
            if (text) return text;
        }
        return '';
    };

    const workOf = (info) => {
        const meta = find('work-meta');
        const title = firstOf(meta && meta.dataset.title, info.workTitle, info.title);
        const author = firstOf(meta && meta.dataset.author, info.workCreator, info.author);
        const translator = firstOf(meta && meta.dataset.translator, info.workTranslator, info.translator);
        const cover = firstOf(meta && meta.dataset.cover, info.workCover, info.cover);
        return {
            title: title || 'نشر اسب',
            author,
            translator,
            cover: absoluteUrl(cover),
        };
    };

    const absoluteUrl = (src) => {
        const raw = String(src || '').trim();
        if (!raw) return '';
        if (/^(?:https?:|data:|blob:)/i.test(raw)) return raw;
        try {
            return new URL(raw, `${window.location.origin}/`).href;
        } catch (e) {
            return '';
        }
    };

    const WITHOUT_PREFIX = /^\s*(?:از\s+)?(?:طرف|جانب|سوی|نماینده)(?:\s*[\u200C])?\s+/;
    const stripGiftPrefix = (name) => String(name || '')
        .replace(WITHOUT_PREFIX, '')
        .replace(/\s+/g, ' ')
        .trim();

    const senderOf = (info) => stripGiftPrefix(info && info.senderName);

    const recipientOf = (info) => String((info && info.recipientName) || '')
        .replace(/\s+/g, ' ')
        .trim();

    const greetingOf = (info) => {
        const sender = senderOf(info) || 'یک دوست';
        const recipient = recipientOf(info);
        return recipient
            ? `هدیه‌ای کتابی برای ${recipient}، از طرف ${sender}.`
            : `هدیه‌ای کتابی از طرف ${sender}.`;
    };

    const TRANSLATOR_PREFIX = /^ترجم(?:ه|ۀ)(?:\s*[‌ٔی])?\s*/;
    const translatorOf = (name) => {
        const raw = String(name || '').trim();
        if (!raw) return '';
        const bare = raw.replace(TRANSLATOR_PREFIX, '').trim();
        return bare ? `ترجمه‌ی ${bare}` : '';
    };

    const CARD_THEMES = [
        { key: 'night', name: 'شب' },
        { key: 'paper', name: 'کاغذ' },
        { key: 'ochre', name: 'اخرایی' },
        { key: 'blue', name: 'آبی' },
        { key: 'red', name: 'سرخ' },
    ];
    const themeOf = (key) => CARD_THEMES.find((theme) => theme.key === key) || CARD_THEMES[0];

    const downloadNameOf = (info) => {
        const code = String(info.giftCode || '').trim();
        const work = String(info.slug || info.workTitle || info.title || '').trim();
        const key = work
            .toLowerCase()
            .replace(/[^\p{L}\p{N}]+/gu, '-')
            .replace(/^-+|-+$/g, '');
        return key ? `asb-gift-${key}-${code}.png` : `asb-gift-${code}.png`;
    };

    const cardOf = (info) => {
        const work = workOf(info);
        const sender = senderOf(info);
        return {
            slug: info.slug || '',
            code: String(info.giftCode || ''),
            title: work.title,
            author: work.author,
            translator: translatorOf(work.translator),
            cover: work.cover,
            message: String(info.giftMessage || '').trim(),
            sender,
            who: greetingOf(info),
        };
    };

    const giftText = (info) => {
        const code = String(info.giftCode || '');
        return [
            `🎁 ${greetingOf(info)}`,
            '',
            `🔑 کد هدیه: ${code}`,
            '',
            '🔗 دریافت:',
            `${GIFT_LINK_BASE}${code}`,
            '',
            '💬 اگر مشکلی پیش آمد پشتیبانی اسب همیشه همراه شماست:',
            SUPPORT_HANDLE,
        ].join('\n');
    };

    const copyToClipboard = async (text) => {
        try {
            await navigator.clipboard.writeText(text);
            return true;
        } catch (e) {

            try {
                const ta = document.createElement('textarea');
                ta.value = text;
                ta.setAttribute('readonly', '');
                ta.className = 'gift-copy-shuttle';
                document.body.appendChild(ta);
                ta.select();
                const ok = document.execCommand('copy');
                ta.remove();
                return ok;
            } catch (err) {
                return false;
            }
        }
    };

    const paletteOf = (key) => {
        const probe = document.createElement('div');
        probe.className = `gift-card gift-card--${themeOf(key).key} gift-card--probe`;
        probe.setAttribute('aria-hidden', 'true');
        document.body.appendChild(probe);
        const style = getComputedStyle(probe);
        const read = (name) => style.getPropertyValue(name).trim();
        const palette = {
            bg: read('--gc-bg'),
            fg: read('--gc-fg'),
            muted: read('--gc-muted'),
            accent: read('--gc-accent'),
            on: read('--gc-on'),
            acct: read('--gc-acct'),
            line: read('--gc-line'),
            panel: read('--gc-panel'),
        };
        probe.remove();
        return palette;
    };

    const GIFT_MARK = '<svg viewBox="0 0 120 120" fill="none" stroke="currentColor" stroke-width="6" '
        + 'stroke-linejoin="round" aria-hidden="true"><rect x="14" y="48" width="92" height="20"/>'
        + '<path d="M20 68v38h80V68M60 48v58"/>'
        + '<path d="M60 48C40 48 30 40 36 30s24 0 24 18c0-18 18-28 24-18s-4 18-24 18z"/></svg>';

    const escapeHTML = (value) => String(value == null ? '' : value)
        .replace(/[&<>"']/g, (ch) => ({
            '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;',
        }[ch]));

    const metaHTML = (card) => {
        const lines = [];
        if (card.author) lines.push(`<span>${escapeHTML(card.author)}</span>`);
        if (card.translator) lines.push(`<span>${escapeHTML(card.translator)}</span>`);
        return lines.length ? `<div class="meta">${lines.join('')}</div>` : '';
    };

    const messageHTML = (card) => (card.message
        ? `<div class="msg"><span class="lbl">پیام:</span><p>${escapeHTML(card.message)}</p></div>`
        : '');

    const coverHTML = (card, plan) => (plan.hasCover
        ? `<div class="gift-card-cover"><img src="${escapeHTML(card.cover)}" alt="" decoding="async"></div>`
        : '');

    const cardClasses = (card, key, plan) => [
        'gift-card',
        `gift-card--${themeOf(key).key}`,
        plan.titleClass,
        plan.whoClass,
        plan.msgClass,
        plan.wide ? 'gift-card--wide-cover' : '',
        plan.hasCover ? '' : 'gift-card--no-cover',
    ].filter(Boolean).join(' ');

    const cardHTML = (card, key, plan) => {
        const classes = cardClasses(card, key, plan);
        return `
            <div class="${classes}" dir="rtl">
                <div class="rib">${GIFT_MARK}</div>
                <div class="body">
                    <div class="gift-card-text">
                        <div class="top">نشر اسب | هدیه‌ی کتابی</div>
                        <div class="who">${escapeHTML(card.who)}</div>
                        <div class="title">«${escapeHTML(card.title)}»</div>
                        ${metaHTML(card)}
                        ${messageHTML(card)}
                        <div class="code"><span class="lbl">کد هدیه:</span><code dir="ltr">${escapeHTML(card.code)}</code></div>
                    </div>
                    ${coverHTML(card, plan)}
                    <div class="foot"><span>لطفاً این کد را در کتابخانه ← هدیه‌ها وارد کنید:</span><bdi>${LIBRARY_DISPLAY}</bdi></div>
                </div>
            </div>`;
    };

    const W = 880;
    const H = 560;
    const SCALE = 2;
    const RIB_W = 150;
    const PAD_X = 48;
    const PAD_Y = 40;
    const BODY_W = W - RIB_W;
    const CONTENT_RIGHT = BODY_W - PAD_X;
    const TEXT_W = BODY_W - PAD_X * 2;
    const COVER_GAP = 26;
    const PORTRAIT_W = 170;
    const WIDE_W = 188;
    const FOOT_SIZE = 16;
    const FOOT_LH = FOOT_SIZE * 1.7;
    const FOOT_BASELINE = H - PAD_Y - FOOT_LH + (FOOT_LH - FOOT_SIZE) / 2 + FOOT_SIZE * 0.8;
    const GAP = 8;
    const WHO_MARGIN = 6;
    const MSG_MARGIN = 10;
    const MSG_GAP = 2;
    const CODE_MARGIN = 10;
    const TOP_SIZE = 17;
    const TOP_LH = TOP_SIZE * 1.7;
    const WHO_LH = 1.5;
    const TITLE_LH = 1.35;
    const META_SIZE = 17;
    const META_LH = META_SIZE * 1.6;
    const LBL_SIZE = 15;
    const MSG_LABEL_LH = LBL_SIZE * 1.7;
    const MSG_SIZE = 18;
    const MSG_LINE_H = MSG_SIZE * 1.6;
    const MSG_INSET = 17;
    const CODE_SIZE = 24;
    const PILL_H = CODE_SIZE * 1.7 + 8 * 2 + 2 * 2;

    const FOOT_GAP = 6;
    const CODE_LIMIT = H - PAD_Y * 2 - FOOT_LH - FOOT_GAP;

    const CODE_TOP = PAD_Y + CODE_LIMIT - PILL_H;

    const UI = (weight, size) => `${weight} ${size}px Arad, Vazirmatn, sans-serif`;
    const CODE_FONT = `700 ${CODE_SIZE}px ui-monospace, Menlo, Consolas, monospace`;

    const breakLines = (ctx, text, maxWidth) => {
        const words = String(text).split(/\s+/).filter(Boolean);
        const lines = [];
        let line = '';
        words.forEach((word) => {
            const tryLine = line ? `${line} ${word}` : word;
            if (ctx.measureText(tryLine).width <= maxWidth || !line) line = tryLine;
            else { lines.push(line); line = word; }
        });
        if (line) lines.push(line);
        return lines;
    };

    const wrapLines = (ctx, text, maxWidth, maxLines) => {
        const lines = breakLines(ctx, text, maxWidth);
        if (lines.length <= maxLines) return lines;
        const kept = lines.slice(0, maxLines);
        let last = kept[maxLines - 1];
        while (last.length > 1 && ctx.measureText(`${last}…`).width > maxWidth) {
            last = last.slice(0, -1).trimEnd();
        }
        kept[maxLines - 1] = `${last.replace(/[،؛,.\s]+$/, '')}…`;
        return kept;
    };

    const oneLine = (ctx, text, maxWidth) => {
        const source = String(text || '');
        if (ctx.measureText(source).width <= maxWidth) return source;
        let last = source;
        while (last.length > 1 && ctx.measureText(`${last}…`).width > maxWidth) {
            last = last.slice(0, -1);
        }
        return `${last.trimEnd()}…`;
    };

    const shape = (ctx, x, y, w, h, r) => {
        ctx.beginPath();
        if (ctx.roundRect) ctx.roundRect(x, y, w, h, r);
        else ctx.rect(x, y, w, h);
    };

    const lineBase = (lineHeight, fontSize) => (lineHeight - fontSize) / 2 + fontSize * 0.8;

    const ensureFonts = async (jobs) => {
        if (!document.fonts) return;
        await Promise.all(jobs.map((job) => document.fonts.load(job[0], job[1]).catch(() => null)));
        if (document.fonts.ready) await document.fonts.ready;
    };

    let probeCtx = null;

    const planFor = (card, asset) => {
        if (!probeCtx) probeCtx = document.createElement('canvas').getContext('2d');
        const ctx = probeCtx;
        ctx.direction = 'rtl';
        const wide = !!(asset && asset.wide);
        const coverW = asset ? (wide ? WIDE_W : PORTRAIT_W) : 0;
        const textWidth = TEXT_W - (coverW ? coverW + COVER_GAP : 0);
        const quotedTitle = `«${card.title}»`;
        const metaCount = [card.author, card.translator].filter(Boolean).length;

        const titleAt = (size) => {
            ctx.font = UI(900, size);
            return breakLines(ctx, quotedTitle, textWidth);
        };
        const whoAt = (size) => {
            ctx.font = UI(700, size);
            return breakLines(ctx, card.who, textWidth);
        };

        let messageNatural = 0;
        if (card.message) {
            ctx.font = UI(400, MSG_SIZE);
            messageNatural = breakLines(ctx, card.message, textWidth - MSG_INSET).length;
        }

        const messageTarget = Math.min(Math.max(messageNatural, 1), 4);

        const heightAt = (titleSize, whoSize, messageCount) => {
            const titleLines = titleAt(titleSize).length;
            const whoLines = whoAt(whoSize).length;
            return PAD_Y + TOP_LH + GAP + WHO_MARGIN
                + whoLines * whoSize * WHO_LH + GAP
                + titleLines * titleSize * TITLE_LH + GAP
                + metaCount * META_LH + GAP
                + (messageCount
                    ? MSG_MARGIN + MSG_LABEL_LH + MSG_GAP + messageCount * MSG_LINE_H + GAP
                    : 0)
                + CODE_MARGIN + PILL_H;
        };
        const combos = [[44, 28], [36, 28], [36, 22], [30, 22]];
        const fits = (titleSize, whoSize) => (titleAt(titleSize).length <= 2 || titleSize === 30)
            && (whoAt(whoSize).length <= 2 || whoSize === 22);

        let chosen = null;
        if (card.message) {
            for (let count = messageTarget; count >= 1 && !chosen; count -= 1) {
                for (const [titleSize, whoSize] of combos) {
                    if (!fits(titleSize, whoSize)) continue;
                    if (heightAt(titleSize, whoSize, count) <= CODE_LIMIT) {
                        chosen = { titleSize, whoSize, messageCount: count };
                        break;
                    }
                }
            }
        } else {
            for (const [titleSize, whoSize] of combos) {
                if (!fits(titleSize, whoSize)) continue;
                if (heightAt(titleSize, whoSize, 0) <= CODE_LIMIT) {
                    chosen = { titleSize, whoSize, messageCount: 0 };
                    break;
                }
            }
        }
        if (!chosen) chosen = { titleSize: 30, whoSize: 22, messageCount: card.message ? 1 : 0 };

        return {
            textWidth,
            wide,
            hasCover: !!asset,
            coverW,
            coverH: coverW ? Math.round(coverW * (wide ? 3 / 4 : 4 / 3)) : 0,
            titleSize: chosen.titleSize,
            titleClass: chosen.titleSize === 36 ? ' is-long-title'
                : chosen.titleSize === 30 ? ' is-very-long-title' : '',
            whoSize: chosen.whoSize,
            whoClass: chosen.whoSize === 22 ? ' is-long-who' : '',
            msgClass: chosen.messageCount === 1 ? ' is-msg-1'
                : chosen.messageCount === 2 ? ' is-msg-2'
                    : chosen.messageCount === 3 ? ' is-msg-3' : '',
            msgLines: chosen.messageCount,
        };
    };

    const loadCover = (url) => new Promise((resolve) => {
        if (!url) { resolve(null); return; }
        const img = new Image();
        let settled = false;
        const finish = (value) => {
            if (settled) return;
            settled = true;
            resolve(value);
        };
        const timer = setTimeout(() => finish(null), 5000);
        try {
            if (new URL(url, window.location.href).origin !== window.location.origin) {
                img.crossOrigin = 'anonymous';
            }
        } catch (e) {  }
        img.onload = () => {
            clearTimeout(timer);
            finish(img.naturalWidth && img.naturalHeight
                ? { img, wide: img.naturalWidth > img.naturalHeight }
                : null);
        };
        img.onerror = () => {
            clearTimeout(timer);
            finish(null);
        };
        img.src = url;
    });

    const drawGiftMark = (ctx, centerX, top, size, color) => {
        const s = size / 120;
        ctx.save();
        ctx.translate(centerX - 60 * s, top);
        ctx.scale(s, s);
        ctx.strokeStyle = color;
        ctx.lineWidth = 6;
        ctx.lineJoin = 'round';
        try {
            ctx.stroke(new Path2D('M14 48h92v20H14z'));
            ctx.stroke(new Path2D('M20 68v38h80V68M60 48v58'));
            ctx.stroke(new Path2D('M60 48C40 48 30 40 36 30s24 0 24 18c0-18 18-28 24-18s-4 18-24 18z'));
        } catch (e) {  }
        ctx.restore();
    };

    const drawCover = (ctx, asset, x, y, w, h, palette) => {
        ctx.save();
        ctx.shadowColor = 'rgba(0, 0, 0, 0.28)';
        ctx.shadowBlur = 18;
        ctx.shadowOffsetY = 8;
        ctx.fillStyle = palette.panel;
        shape(ctx, x, y, w, h, 10);
        ctx.fill();
        ctx.shadowColor = 'transparent';
        ctx.shadowBlur = 0;
        ctx.shadowOffsetY = 0;
        shape(ctx, x, y, w, h, 10);
        ctx.clip();
        const iw = asset.img.naturalWidth;
        const ih = asset.img.naturalHeight;
        const ratio = Math.min(w / iw, h / ih);
        const dw = iw * ratio;
        const dh = ih * ratio;
        ctx.drawImage(asset.img, x + (w - dw) / 2, y + (h - dh) / 2, dw, dh);
        ctx.restore();
        ctx.strokeStyle = palette.line;
        ctx.lineWidth = 1;
        shape(ctx, x + 0.5, y + 0.5, w - 1, h - 1, 10);
        ctx.stroke();
    };

    const drawCard = (card, key, plan, asset) => {
        const palette = paletteOf(key);
        const canvas = document.createElement('canvas');
        canvas.width = W * SCALE;
        canvas.height = H * SCALE;
        const ctx = canvas.getContext('2d');
        ctx.scale(SCALE, SCALE);
        ctx.textBaseline = 'alphabetic';

        ctx.fillStyle = palette.bg;
        ctx.fillRect(0, 0, W, H);

        ctx.fillStyle = palette.accent;
        ctx.fillRect(BODY_W, 0, RIB_W, H);
        const markSize = 84;
        drawGiftMark(ctx, BODY_W + RIB_W / 2, (H - markSize) / 2, markSize, palette.on);

        ctx.direction = 'rtl';
        ctx.textAlign = 'right';
        let y = PAD_Y;

        ctx.font = UI(700, TOP_SIZE);
        ctx.fillStyle = palette.acct;
        ctx.fillText('نشر اسب | هدیه‌ی کتابی', CONTENT_RIGHT, y + lineBase(TOP_LH, TOP_SIZE));
        y += TOP_LH + GAP + WHO_MARGIN;

        const whoLineH = plan.whoSize * WHO_LH;
        ctx.font = UI(700, plan.whoSize);
        ctx.fillStyle = palette.fg;
        const whoLines = breakLines(ctx, card.who, plan.textWidth);
        whoLines.forEach((line, index) => {
            ctx.fillText(line, CONTENT_RIGHT,
                y + lineBase(whoLineH, plan.whoSize) + index * whoLineH);
        });
        y += whoLines.length * whoLineH + GAP;

        const titleLineH = plan.titleSize * TITLE_LH;
        ctx.font = UI(900, plan.titleSize);
        ctx.fillStyle = palette.acct;
        const titleLines = breakLines(ctx, `«${card.title}»`, plan.textWidth);
        titleLines.forEach((line, index) => {
            ctx.fillText(line, CONTENT_RIGHT,
                y + lineBase(titleLineH, plan.titleSize) + index * titleLineH);
        });
        y += titleLines.length * titleLineH + GAP;

        ctx.font = UI(400, META_SIZE);
        ctx.fillStyle = palette.muted;
        const metaLines = [card.author, card.translator].filter(Boolean).slice(0, 2)
            .map((line) => oneLine(ctx, line, plan.textWidth));
        if (metaLines.length) {
            metaLines.forEach((line, index) => {
                ctx.fillText(line, CONTENT_RIGHT,
                    y + lineBase(META_LH, META_SIZE) + index * META_LH);
            });
            y += metaLines.length * META_LH;
        }
        y += GAP;

        if (card.message && plan.msgLines) {
            y += MSG_MARGIN;
            ctx.font = UI(400, LBL_SIZE);
            ctx.fillStyle = palette.muted;
            ctx.fillText('پیام:', CONTENT_RIGHT, y + lineBase(MSG_LABEL_LH, LBL_SIZE));
            y += MSG_LABEL_LH + MSG_GAP;
            ctx.font = UI(400, MSG_SIZE);
            const lines = wrapLines(ctx, card.message, plan.textWidth - MSG_INSET, plan.msgLines);
            const blockHeight = lines.length * MSG_LINE_H;
            ctx.fillStyle = palette.accent;
            ctx.fillRect(CONTENT_RIGHT - 3, y + 2, 3, Math.max(blockHeight - 6, 8));
            ctx.fillStyle = palette.fg;
            lines.forEach((line, index) => {
                ctx.fillText(line, CONTENT_RIGHT - MSG_INSET,
                    y + lineBase(MSG_LINE_H, MSG_SIZE) + index * MSG_LINE_H);
            });
            y += blockHeight + GAP;
        }

        y = CODE_TOP;
        const mid = y + PILL_H / 2;
        ctx.direction = 'ltr';
        ctx.textAlign = 'left';
        ctx.font = CODE_FONT;
        if ('letterSpacing' in ctx) ctx.letterSpacing = '0.06em';
        const codeWidth = ctx.measureText(card.code).width;
        if ('letterSpacing' in ctx) ctx.letterSpacing = '0px';
        const pillW = codeWidth + 44;
        const pillTop = mid - PILL_H / 2;
        ctx.direction = 'rtl';
        ctx.textAlign = 'right';
        ctx.font = UI(400, LBL_SIZE);
        ctx.fillStyle = palette.muted;
        const codeLabel = 'کد هدیه:';
        const labelWidth = ctx.measureText(codeLabel).width;
        ctx.fillText(codeLabel, CONTENT_RIGHT, mid + LBL_SIZE * 0.36);
        const pillRight = CONTENT_RIGHT - labelWidth - 14;
        const pillLeft = pillRight - pillW;
        ctx.fillStyle = palette.panel;
        shape(ctx, pillLeft, pillTop, pillW, PILL_H, PILL_H / 2);
        ctx.fill();
        ctx.setLineDash([5, 4]);
        ctx.strokeStyle = palette.accent;
        ctx.lineWidth = 2;
        shape(ctx, pillLeft + 1, pillTop + 1, pillW - 2, PILL_H - 2, (PILL_H - 2) / 2);
        ctx.stroke();
        ctx.setLineDash([]);
        ctx.direction = 'ltr';
        ctx.textAlign = 'left';
        ctx.font = CODE_FONT;
        ctx.fillStyle = palette.fg;
        if ('letterSpacing' in ctx) ctx.letterSpacing = '0.06em';
        ctx.fillText(card.code, pillLeft + 22, mid + CODE_SIZE * 0.36);
        if ('letterSpacing' in ctx) ctx.letterSpacing = '0px';
        y += PILL_H;

        if (asset) {
            const coverH = plan.coverH;
            const columnHeight = Math.max(y - PAD_Y, coverH);
            const coverY = PAD_Y + (columnHeight - coverH) / 2;
            drawCover(ctx, asset, PAD_X, coverY, plan.coverW, coverH, palette);
        }

        ctx.direction = 'rtl';
        ctx.textAlign = 'right';
        ctx.font = UI(400, FOOT_SIZE);
        ctx.fillStyle = palette.muted;
        const footLabel = 'لطفاً این کد را در کتابخانه ← هدیه‌ها وارد کنید:';
        ctx.fillText(footLabel, CONTENT_RIGHT, FOOT_BASELINE);
        const footLabelWidth = ctx.measureText(footLabel).width;
        ctx.direction = 'ltr';
        ctx.textAlign = 'right';
        ctx.font = UI(700, FOOT_SIZE);
        ctx.fillStyle = palette.fg;
        ctx.fillText(LIBRARY_DISPLAY, CONTENT_RIGHT - footLabelWidth - 10, FOOT_BASELINE);

        return canvas;
    };

    const composeCard = async (info) => {
        const card = cardOf(info);
        const asset = await loadCover(card.cover);
        await ensureFonts([
            [UI(900, 44), card.title],
            [UI(700, 28), card.who],
            [UI(400, META_SIZE), `${card.author} ${card.translator}`],
            [UI(400, MSG_SIZE), card.message],
            [UI(400, LBL_SIZE), 'پیام: کد هدیه:'],
            [UI(700, TOP_SIZE), 'نشر اسب | هدیه‌ی کتابی'],
            [CODE_FONT, card.code],
            [UI(400, FOOT_SIZE), `${LIBRARY_DISPLAY} لطفاً این کد را در کتابخانه ← هدیه‌ها وارد کنید:`],
        ]);
        const plan = planFor(card, asset);
        return { card, asset, plan };
    };

    const drawCardFor = async (info, key) => {
        const base = await composeCard(info);
        return { canvas: drawCard(base.card, key, base.plan, base.asset), ...base };
    };

    const CARD_WAIT = 'کارت هدیه ساخته می‌شود…';
    const SHARE_TITLE = 'هدیه‌ای از نشر اسب';
    const SHARE_TOAST = 'تصویر کارت ذخیره شد و متن و لینک دریافت هم کپی شد '
        + 'تا زیر تصویر جای‌گذاری کنید.';

    const ICON_DOWN = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" '
        + 'stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">'
        + '<path d="M12 3v12"></path><path d="M7 11l5 5 5-5"></path>'
        + '<path d="M4 20h16"></path></svg>';
    const ICON_COPY = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" '
        + 'stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">'
        + '<rect x="9" y="9" width="11" height="11" rx="2"></rect>'
        + '<path d="M15 5H6a2 2 0 0 0-2 2v9"></path></svg>';
    const ICON_SEND = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" '
        + 'stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">'
        + '<path d="M21 3L10.5 13.5"></path><path d="M21 3l-6.5 18-4-8.5L2 8.5 21 3z"></path></svg>';
    const ICON_BACK = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" '
        + 'stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">'
        + '<line x1="18" y1="6" x2="6" y2="18"></line><line x1="6" y1="6" x2="18" y2="18"></line></svg>';

    const canShareFile = () => {
        try {
            if (typeof navigator.share !== 'function' || typeof navigator.canShare !== 'function') return false;
            const probe = new File(['0'], 'probe.png', { type: 'image/png' });
            return navigator.canShare({ files: [probe] });
        } catch (e) {
            return false;
        }
    };

    const nativeApp = () => {
        const plugins = window.Capacitor && window.Capacitor.Plugins;
        return plugins && plugins.AsbApp && typeof plugins.AsbApp.shareImage === 'function' ? plugins.AsbApp : null;
    };
    const base64Of = (dataUrl) => String(dataUrl || '').replace(/^data:image\/png;base64,/, '');

    const themeRowHTML = (activeKey) => `
            <div class="gift-theme-row" role="group" aria-label="رنگ کارت">
                <span class="gift-theme-label">رنگ کارت</span>
                <span class="gift-theme-swatches">${CARD_THEMES.map((theme) => `
                    <button type="button" class="gift-theme gift-card--${theme.key}${theme.key === activeKey ? ' is-on' : ''}"
                        data-card-theme="${theme.key}" aria-label="حالت ${theme.name}" aria-pressed="${theme.key === activeKey}"
                        title="حالت ${theme.name}">
                        <span class="gift-theme-face"></span>
                    </button>`).join('')}
                </span>
            </div>`;

    const sessionToken = async () => {
        if (!window.asbSupabase) return '';
        try {
            const { data } = await window.asbSupabase.auth.getSession();
            return (data && data.session && data.session.access_token) || '';
        } catch (e) { return ''; }
    };

    let cardOverlay = null;

    const close = () => {
        if (!cardOverlay) return;
        cardOverlay.setAttribute('aria-hidden', 'true');
        cardOverlay.classList.remove('active');
        if (!document.querySelector('.auth-modal-overlay.active')) {
            document.body.classList.remove('asb-modal-lock');
        }
    };

    const overlayEl = () => {
        if (cardOverlay && document.body.contains(cardOverlay)) return cardOverlay;
        cardOverlay = document.createElement('div');
        cardOverlay.id = 'gift-card-overlay';
        cardOverlay.className = 'auth-modal-overlay';
        cardOverlay.setAttribute('aria-hidden', 'true');
        cardOverlay.innerHTML = '<div class="auth-modal-box" role="dialog" aria-modal="true" '
            + 'aria-labelledby="gift-card-title"></div>';
        document.body.appendChild(cardOverlay);
        cardOverlay.addEventListener('click', (e) => { if (e.target === cardOverlay) close(); });
        return cardOverlay;
    };

    document.addEventListener('keydown', (e) => {
        if (e.key === 'Escape' && cardOverlay && cardOverlay.classList.contains('active')) close();
    });

    const open = async (info, opts) => {
        const options = opts || {};
        if (!info || !info.giftCode) {
            say(info && info.message ? info.message
                : 'هدیه‌ی شما آماده است. تصویر کارت یا لینک دریافت را برای گیرنده بفرستید.');
            return false;
        }

        const el = overlayEl();
        const modalBox = el.querySelector('.auth-modal-box');
        const shareable = canShareFile();

        const cardState = String(info.giftStatus || info.status || 'pending');
        const manageable = info.canEdit !== false && cardState === 'pending';
        let themeKey = themeOf(info.cardTheme).key;

        modalBox.innerHTML = `
            <button type="button" class="btn-icon close-modal-btn" aria-label="بستن">${ICON_BACK}</button>
            <h2 id="gift-card-title" class="auth-modal-title">کارت هدیه‌ی شما آماده است</h2>
            <p class="gift-card-lead">تصویر کارت یا لینک دریافت را برای گیرنده بفرستید.</p>
            ${manageable ? themeRowHTML(themeKey) : ''}
            <div class="gift-card-stage"><span class="gift-card-wait">${CARD_WAIT}</span></div>
            <div class="gift-card-actions">
                <button type="button" class="btn-primary gift-card-share" disabled>
                    ${ICON_SEND}<span>فرستادن کارت و متن هدیه</span>
                </button>
                <div class="gift-card-actions-pair">
                    <button type="button" class="btn-secondary gift-card-download" disabled>
                        ${ICON_DOWN}<span>بارگیری تصویر کارت</span>
                    </button>
                    <button type="button" class="btn-secondary gift-card-copy-text">
                        ${ICON_COPY}<span>کپی متن و لینک</span>
                    </button>
                </div>
            </div>
            ${options.onNew ? `<button type="button" class="gift-card-new">ارسال هدیه‌ای دیگر</button>` : ''}`;

        el.setAttribute('aria-hidden', 'false');
        el.classList.add('active');
        document.body.classList.add('asb-modal-lock');
        const first = modalBox.querySelector('.close-modal-btn');
        if (first) setTimeout(() => first.focus(), 60);

        const stage = modalBox.querySelector('.gift-card-stage');
        const download = modalBox.querySelector('.gift-card-download');
        const share = modalBox.querySelector('.gift-card-share');
        const copyText = modalBox.querySelector('.gift-card-copy-text');
        const fileName = downloadNameOf(info);
        let canvas = null;
        let cardUrl = '';

        let cardFile = null;
        let cardBlobUrl = '';
        let cardEl = null;
        let composition = null;

        const paint = async (key) => {
            themeKey = themeOf(key).key;
            if (!composition) composition = await composeCard(info);
            const { card, plan, asset } = composition;
            canvas = drawCard(card, themeKey, plan, asset);
            try {
                cardUrl = canvas.toDataURL('image/png');
            } catch (e) {
                cardUrl = '';
            }
            cardFile = null;
            if (cardBlobUrl) { try { URL.revokeObjectURL(cardBlobUrl); } catch (e) {  } cardBlobUrl = ''; }
            await new Promise((done) => {
                try {
                    canvas.toBlob((blob) => {
                        if (blob) {
                            cardFile = new File([blob], fileName, { type: 'image/png' });
                            try { cardBlobUrl = URL.createObjectURL(blob); } catch (e) { cardBlobUrl = ''; }
                        }
                        done();
                    }, 'image/png');
                } catch (e) { done(); }
            });
            if (!cardEl) {
                stage.innerHTML = `<div class="gift-card-shell">${cardHTML(card, themeKey, plan)}</div>`;
                cardEl = stage.querySelector('.gift-card');
                const cover = cardEl && cardEl.querySelector('.gift-card-cover img');
                if (cover) {
                    cover.addEventListener('error', () => {
                        cardEl.classList.add('gift-card--no-cover');
                        const wrap = cardEl.querySelector('.gift-card-cover');
                        if (wrap) wrap.remove();
                    });
                }
            } else {
                cardEl.className = cardClasses(card, themeKey, plan);
            }
            modalBox.querySelectorAll('.gift-theme').forEach((btn) => {
                const on = btn.dataset.cardTheme === themeKey;
                btn.classList.toggle('is-on', on);
                btn.setAttribute('aria-pressed', String(on));
            });
            download.disabled = !(cardUrl || cardFile);
            if (share) share.disabled = false;
        };

        let savingTheme = false;

        modalBox.querySelectorAll('.gift-theme').forEach((btn) => {
            btn.addEventListener('click', async () => {
                const key = btn.dataset.cardTheme;
                if (!key || key === themeKey || savingTheme || !manageable) return;
                const previous = themeKey;
                savingTheme = true;
                modalBox.querySelectorAll('.gift-theme').forEach((chip) => { chip.disabled = true; });
                try {
                    await paint(key);
                } catch (e) {
                    await paint(previous).catch(() => { });
                    say('تصویر کارت هدیه ساخته نشد؛ متن و کد را می‌توانید بفرستید.');
                    savingTheme = false;
                    modalBox.querySelectorAll('.gift-theme').forEach((chip) => { chip.disabled = false; });
                    return;
                }

                const token = await sessionToken();
                if (!token) {
                    await paint(previous).catch(() => { });
                    say('برای ذخیره‌ی رنگ کارت، دوباره وارد حساب خود شوید.');
                    savingTheme = false;
                    modalBox.querySelectorAll('.gift-theme').forEach((chip) => { chip.disabled = false; });
                    return;
                }

                try {
                    const res = await fetch('/api/gift/update', {
                        method: 'POST',
                        headers: {
                            'Content-Type': 'application/json',
                            'Authorization': `Bearer ${token}`
                        },
                        body: JSON.stringify({ code: info.giftCode, cardTheme: key })
                    });
                    const answer = await res.json().catch(() => ({}));
                    if (!res.ok || !answer.ok) {
                        await paint(previous).catch(() => { });
                        say(answer.message || 'ذخیره‌ی رنگ کارت انجام نشد.');
                    } else {
                        info.cardTheme = key;
                        say('رنگ کارت هدیه ذخیره شد.');
                    }
                } catch (e) {
                    await paint(previous).catch(() => { });
                    say('ذخیره‌ی رنگ کارت انجام نشد.');
                } finally {
                    savingTheme = false;
                    modalBox.querySelectorAll('.gift-theme').forEach((chip) => { chip.disabled = false; });
                }
            });
        });

        try {
            await paint(themeKey);
        } catch (e) {
            stage.innerHTML = '';
            say('تصویر کارت هدیه ساخته نشد؛ متن و کد را می‌توانید بفرستید.');
        }

        if (copyText) copyText.addEventListener('click', async () => {
            const label = copyText.querySelector('span') || copyText;
            const original = label.textContent;
            label.textContent = (await copyToClipboard(giftText(info))) ? 'کپی شد' : 'کپی نشد';
            setTimeout(() => { label.textContent = original; }, 1600);
        });

        const savePng = async () => {
            if (!cardUrl && !cardFile) return false;
            const app = nativeApp();
            if (app && typeof app.saveImage === 'function' && cardUrl) {
                try {
                    await app.saveImage({ data: base64Of(cardUrl), name: fileName });
                    return true;
                } catch (e) {  }
            }
            if (window.Capacitor && window.Capacitor.isNativePlatform && window.Capacitor.isNativePlatform() && !app) return false;
            const href = cardBlobUrl || cardUrl;
            if (!href) return false;
            const a = document.createElement('a');
            a.href = href;
            a.download = fileName;
            a.rel = 'noopener';
            document.body.appendChild(a);
            a.click();
            a.remove();
            return true;
        };

        const sharePicture = async (text) => {
            const app = nativeApp();
            if (app && cardUrl) {
                try {
                    await app.shareImage({ data: base64Of(cardUrl), name: fileName, text, title: SHARE_TITLE });
                    return 'sent';
                } catch (err) { return 'failed'; }
            }
            if (cardFile && navigator.canShare && navigator.canShare({ files: [cardFile] })) {
                try {
                    await navigator.share({ files: [cardFile], title: SHARE_TITLE, text });
                    return 'sent';
                } catch (err) {
                    return err && err.name === 'AbortError' ? 'closed' : 'failed';
                }
            }
            return 'failed';
        };

        if (share) share.addEventListener('click', async () => {
            const text = giftText(info);
            const outcome = await sharePicture(text);
            if (outcome !== 'failed') return;
            if (!shareable && !nativeApp() && typeof navigator.share === 'function') {
                try {
                    await navigator.share({ title: SHARE_TITLE, text });
                    return;
                } catch (err) {
                    if (err && err.name === 'AbortError') return;
                }
            }
            const copied = await copyToClipboard(text);
            const saved = await savePng();
            if (saved) say(copied ? SHARE_TOAST : 'تصویر کارت ذخیره شد؛ متن و لینک را خودتان کپی کنید.');
            else say('تصویر کارت هدیه ساخته نشد؛ متن و کد را می‌توانید بفرستید.');
        });

        if (download) download.addEventListener('click', async () => {

            say((await savePng())
                ? 'تصویر کارت ذخیره شد؛ متن و لینک را خودتان کپی کنید.'
                : 'تصویر کارت هدیه ساخته نشد؛ متن و کد را می‌توانید بفرستید.');
        });

        if (options.onNew) {
            const again = modalBox.querySelector('.gift-card-new');
            if (again) again.addEventListener('click', () => {
                close();
                options.onNew();
            });
        }

        const closeBtn = modalBox.querySelector('.close-modal-btn');
        if (closeBtn) closeBtn.addEventListener('click', close);

        return true;
    };

    window.asbGiftCard = {
        open,
        giftText,
        drawCard: async (info, key) => (await drawCardFor(info, key)).canvas,
        cardOf,
        CARD_THEMES,
        LIBRARY_URL,
        GIFT_LINK_BASE,
    };
})();

(async () => {
    const slot = document.getElementById('lib-gifts-slot');
    if (!slot) return;

    const wait = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

    const waitForSupabase = async () => {
        for (let i = 0; i < 130; i++) {
            if (window.asbSupabase) return window.asbSupabase;
            await wait(150);
        }
        return null;
    };

    const say = (msg) => {
        if (typeof window.asbToast === 'function') window.asbToast(msg);
    };

    const GIFT_ICON = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" '
        + 'stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">'
        + '<rect x="3" y="8" width="18" height="4" rx="1"></rect>'
        + '<path d="M12 8v13"></path>'
        + '<path d="M19 12v7a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2v-7"></path>'
        + '<path d="M7.5 8a2.5 2.5 0 0 1 0-5C11 3 12 8 12 8s1-5 4.5-5a2.5 2.5 0 0 1 0 5"></path></svg>';

    const COPY_ICON = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" '
        + 'stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">'
        + '<rect x="9" y="9" width="12" height="12" rx="2"></rect>'
        + '<path d="M5 15H4a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h9a2 2 0 0 1 2 2v1"></path></svg>';

    const EDIT_ICON = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" '
        + 'stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">'
        + '<path d="M12 20h9"></path>'
        + '<path d="M16.5 3.5a2.12 2.12 0 0 1 3 3L7 19l-4 1 1-4Z"></path></svg>';

    const TRASH_ICON = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" '
        + 'stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">'
        + '<path d="M3 6h18"></path>'
        + '<path d="M8 6V4a1 1 0 0 1 1-1h6a1 1 0 0 1 1 1v2"></path>'
        + '<path d="M19 6l-1 14a2 2 0 0 1-2 2H8a2 2 0 0 1-2-2L5 6"></path></svg>';

    const head = (title) => `
        <div class="lib-section-head">
            <h2 class="lib-section-title">${title}</h2>
        </div>`;

    const STATUS_LABELS = {
        pending: 'در انتظار دریافت',
        redeemed: 'دریافت‌شده',
        revoked: 'لغو‌شده',
        expired: 'منقضی'
    };
    const statusLabel = (status) => STATUS_LABELS[status] || STATUS_LABELS.pending;

    const dateLabel = (iso) => {
        if (!iso) return '';
        const date = new Date(iso);
        if (isNaN(date.getTime())) return '';
        try {
            return new Intl.DateTimeFormat('fa-IR', { year: 'numeric', month: 'short', day: 'numeric' }).format(date);
        } catch (e) { return ''; }
    };

    const themeSwatches = (activeKey, attribute) => {
        const themes = (window.asbGiftCard && window.asbGiftCard.CARD_THEMES) || [
            { key: 'night', name: 'شب' },
            { key: 'paper', name: 'کاغذ' },
            { key: 'ochre', name: 'اخرایی' },
            { key: 'blue', name: 'آبی' },
            { key: 'red', name: 'سرخ' }
        ];
        return themes.map((theme) => `
            <button type="button" class="gift-theme gift-card--${theme.key}${theme.key === activeKey ? ' is-on' : ''}"
                ${attribute}="${theme.key}" aria-label="حالت ${theme.name}"
                aria-pressed="${theme.key === activeKey}" title="حالت ${theme.name}">
                <span class="gift-theme-face"></span>
            </button>`).join('');
    };

    const entryHTML = `
        <div class="lib-gift-entry" id="lib-gift-entry">
            <button type="button" class="lib-gift-entry-btn" data-gift-redeem>
                ${GIFT_ICON}<span>ثبت کد هدیه</span>
            </button>
        </div>`;

    const coverOf = (gift) => (gift.cover
        ? `<img class="lib-gift-cover" src="${escapeHTML(gift.cover)}" alt="" loading="lazy">`
        : `<span class="lib-gift-cover lib-gift-cover--empty" aria-hidden="true"></span>`);

    const giftsByCode = {};

    const cardOf = (gift) => ({
        giftCode: gift.code,
        slug: gift.content_slug,
        workTitle: gift.workTitle,
        workCreator: gift.workCreator,
        workTranslator: gift.workTranslator,
        workCover: gift.cover,
        recipientName: gift.recipientName,
        senderName: gift.senderName,
        giftMessage: gift.message,
        giftStatus: gift.status,
        cardTheme: gift.cardTheme || 'night',
        canEdit: !!gift.canEdit,
        canDelete: !!gift.canDelete,
    });

    const stateOf = (gift, sent) => (sent && !gift.code) ? 'unpaid'
        : (gift.status === 'revoked' || gift.status === 'expired') ? 'closed'
        : gift.status === 'redeemed' ? 'redeemed' : 'pending';

    const rowHTML = (gift, sent, urlBySlug) => {
        const state = stateOf(gift, sent);
        const status = state === 'unpaid' ? 'در انتظار تأیید پرداخت' : statusLabel(gift.status);
        const date = dateLabel(gift.created_at);
        const who = sent ? `به ${gift.recipientName || 'گیرنده'}` : `از طرف ${gift.senderName || 'یک دوست'}`;
        const showCode = sent && (state === 'pending' || state === 'unpaid');
        const code = state === 'unpaid' ? gift.orderCode : gift.code;
        const codeLine = showCode && code ? `
                    <span class="lib-gift-code-line">${state === 'unpaid' ? 'کد پیگیری' : 'کد هدیه'}:
                        <button type="button" class="lib-gift-code" data-copy-code="${escapeHTML(code)}" dir="ltr"
                            title="${state === 'unpaid' ? 'کپی کد پیگیری سفارش' : 'کپی کد هدیه'}">${escapeHTML(code)}${COPY_ICON}</button>
                    </span>` : '';
        const actions = sent && gift.code && (gift.canEdit || gift.canDelete) ? `
                <span class="lib-gift-row-actions">
                    ${gift.canEdit ? `<button type="button" class="lib-gift-icon-btn" data-gift-edit="${escapeHTML(gift.code)}" aria-label="ویرایش">${EDIT_ICON}</button>` : ''}
                    ${gift.canDelete ? `<button type="button" class="lib-gift-icon-btn is-danger" data-gift-delete="${escapeHTML(gift.code)}" aria-label="حذف">${TRASH_ICON}</button>` : ''}
                </span>` : '';

        const url = urlBySlug[gift.content_slug] || '';
        const opener = sent && gift.code && state === 'pending'
            ? `<button type="button" class="lib-gift-open" data-gift-card="${escapeHTML(gift.code)}" aria-label="مشاهده‌ی کارت هدیه‌ی ${escapeHTML(gift.workTitle || '')}"></button>`
            : (url ? `<a class="lib-gift-open" href="${escapeHTML(url)}" aria-label="${escapeHTML(gift.workTitle || '')}"></a>` : '');
        return `
            <div class="lib-gift-row" data-gift-state="${state}">
                ${opener}
                ${coverOf(gift)}
                <span class="lib-gift-row-body">
                    <span class="lib-gift-row-title">${escapeHTML(gift.workTitle || '')}</span>
                    <span class="lib-gift-row-byline">${escapeHTML(who)}${date ? ` · ${escapeHTML(date)}` : ''}</span>
                    ${codeLine}
                    <span class="lib-gift-row-status is-${state}">${status}</span>
                </span>
                ${actions}
            </div>`;
    };

    const render = (data, urlBySlug) => {
        const waiting = data.waiting || [];
        const received = data.received || [];
        const sent = data.sent || [];
        Object.keys(giftsByCode).forEach((key) => { delete giftsByCode[key]; });
        const outgoing = [...(data.pending || []), ...sent];
        outgoing.forEach((gift) => { if (gift.code) giftsByCode[gift.code] = gift; });

        const count = (state) => outgoing.filter((g) => stateOf(g, true) === state).length;

        const chips = [
            ['all', 'همه', outgoing.length],
            ['redeemed', 'دریافت‌شده', count('redeemed')],
            ['pending', 'در انتظار دریافت', count('pending')],
            ['closed', 'لغوشده', count('closed')]
        ]
            .map(([key, label, n]) => `<button type="button" class="lib-gift-chip${key === 'all' ? ' is-on' : ''}" data-gift-filter="${key}">${label} <b>${faDigits(n)}</b></button>`)
            .join('');

        const firstDir = outgoing.length || !received.length ? 'sent' : 'received';
        const lists = `
                <div class="lib-gift-seg" role="group" aria-label="هدیه‌ها">
                    <button type="button" class="${firstDir === 'sent' ? 'is-on' : ''}" data-gift-dir="sent">فرستاده‌ها <b>${faDigits(outgoing.length)}</b></button>
                    <button type="button" class="${firstDir === 'received' ? 'is-on' : ''}" data-gift-dir="received">رسیده‌ها <b>${faDigits(received.length)}</b></button>
                </div>
                <div class="lib-gift-chips" data-gift-chips${firstDir === 'sent' ? '' : ' hidden'}>${chips}</div>
                <div class="lib-gift-list" data-gift-list="sent"${firstDir === 'sent' ? '' : ' hidden'}>
                    ${outgoing.map((g) => rowHTML(g, true, urlBySlug)).join('') || '<p class="lib-gift-empty">هنوز هدیه‌ای نفرستاده‌اید.</p>'}
                    <button type="button" class="lib-gift-more-btn" data-gift-more aria-expanded="false" hidden><span data-gift-more-label></span><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><polyline points="6 9 12 15 18 9"></polyline></svg></button>
                </div>
                <div class="lib-gift-list" data-gift-list="received"${firstDir === 'received' ? '' : ' hidden'}>
                    ${received.map((g) => rowHTML(g, false, urlBySlug)).join('') || '<p class="lib-gift-empty">هنوز هدیه‌ای دریافت نکرده‌اید.</p>'}
                </div>`;

        slot.innerHTML = `
            <section class="lib-gifts">
                <button type="button" class="lib-gift-redeem-bar" data-gift-redeem>
                    <span class="lib-gift-redeem-ph">کد هدیه را وارد کنید</span>
                    <span class="lib-gift-redeem-btn">ثبت</span>
                </button>
                ${waiting.map((gift) => `
                    <div class="lib-gift-waiting">
                        <span class="lib-gift-waiting-icon" aria-hidden="true">🎁</span>
                        <span class="lib-gift-waiting-text">شما هدیه‌ای از طرف ${escapeHTML(gift.senderName || 'یک دوست')} دارید</span>
                        <a class="lib-gift-waiting-cta" data-gift-redeem data-gift-code="${escapeHTML(gift.code)}"
                            href="/library?gift=${encodeURIComponent(gift.code)}">مشاهده و دریافت</a>
                    </div>`).join('')}
                ${lists}
            </section>`;

        slot.querySelectorAll('[data-gift-dir]').forEach((btn) => {
            btn.addEventListener('click', () => {
                const dir = btn.getAttribute('data-gift-dir');
                slot.querySelectorAll('[data-gift-dir]').forEach((b) => b.classList.toggle('is-on', b === btn));
                slot.querySelectorAll('[data-gift-list]').forEach((l) => { l.hidden = l.getAttribute('data-gift-list') !== dir; });
                const chipRow = slot.querySelector('[data-gift-chips]');
                if (chipRow) chipRow.hidden = dir !== 'sent';
            });
        });

        const FOLD_AT = 5;
        let giftFilter = 'all';
        let giftOpen = false;
        const applyGiftList = () => {
            const rows = [...slot.querySelectorAll('[data-gift-list="sent"] .lib-gift-row')];
            const matching = rows.filter((row) => giftFilter === 'all' || row.getAttribute('data-gift-state') === giftFilter);
            rows.forEach((row) => { row.hidden = true; });
            matching.forEach((row, i) => { row.hidden = !giftOpen && i >= FOLD_AT; });
            const more = slot.querySelector('[data-gift-more]');
            if (more) {
                const extra = matching.length - FOLD_AT;
                more.hidden = extra <= 0;

                more.querySelector('[data-gift-more-label]').textContent = giftOpen ? 'نمایش کم‌تر' : `نمایش بیش‌تر (${faDigits(Math.max(0, extra))})`;
                more.setAttribute('aria-expanded', giftOpen ? 'true' : 'false');
            }
        };
        applyGiftList();
        const moreBtn = slot.querySelector('[data-gift-more]');
        if (moreBtn) {
            moreBtn.addEventListener('click', () => {
                const closing = giftOpen;
                giftOpen = !giftOpen;
                applyGiftList();

                const top = slot.querySelector('.lib-gift-seg') || slot;
                if (closing) window.asbScrollBelowHeader(top);
            });
        }

        slot.querySelectorAll('[data-gift-filter]').forEach((btn) => {
            btn.addEventListener('click', () => {
                giftFilter = btn.getAttribute('data-gift-filter');
                giftOpen = false;
                slot.querySelectorAll('[data-gift-filter]').forEach((b) => b.classList.toggle('is-on', b === btn));
                applyGiftList();
            });
        });

        slot.querySelectorAll('[data-copy-code]').forEach((btn) => {
            btn.addEventListener('click', async (e) => {
                e.stopPropagation();
                const code = btn.getAttribute('data-copy-code');
                const label = btn.title === 'کپی کد پیگیری سفارش'
                    ? 'کد پیگیری سفارش کپی شد.' : 'کد هدیه کپی شد.';
                try {
                    await navigator.clipboard.writeText(code);
                    say(label);
                } catch (err) {
                    say(code);
                }
            });
        });

        slot.querySelectorAll('[data-gift-card]').forEach((btn) => {
            btn.addEventListener('click', () => {
                const gift = giftsByCode[btn.getAttribute('data-gift-card')];
                if (!gift || !window.asbGiftCard) return;
                window.asbGiftCard.open(cardOf(gift));
            });
        });

        slot.querySelectorAll('[data-gift-edit]').forEach((btn) => {
            btn.addEventListener('click', () => {
                const gift = giftsByCode[btn.getAttribute('data-gift-edit')];
                if (gift) openEdit(gift);
            });
        });

        slot.querySelectorAll('[data-gift-delete]').forEach((btn) => {
            btn.addEventListener('click', () => {
                const gift = giftsByCode[btn.getAttribute('data-gift-delete')];
                if (gift) removeGift(gift);
            });
        });
    };

    const CODE_ALPHABET = /^[23456789ABCDEFGHJKMNPQRSTUVWXYZ]{8}$/;

    const tidy = (raw) => {
        const bare = String(raw || '').toUpperCase().replace(/[\s\u00A0\u200B_-]/g, '');
        const body = bare.startsWith('GIFT') ? bare.slice(4) : bare;
        return CODE_ALPHABET.test(body) ? `GIFT-${body.slice(0, 4)}-${body.slice(4)}` : '';
    };

    const overlay = document.getElementById('gift-redeem-modal');
    const input = document.getElementById('gift-redeem-input');
    const form = document.getElementById('gift-redeem-form');
    const note = document.getElementById('gift-redeem-note');
    const cta = document.getElementById('gift-redeem-cta');

    const writeNote = (msg) => {
        if (!note) return;
        if (!msg) { note.hidden = true; note.textContent = ''; return; }
        note.textContent = msg;
        note.hidden = false;
    };

    const SUPPORT_NOTE = 'در صورت بروز مشکل، لطفاً به پشتیبانی نشر اسب پیام دهید: https://t.me/asb_pub_billing';
    const BAD_CODE_NOTE = `کد هدیه معتبر نیست. ${SUPPORT_NOTE}`;
    const SYSTEM_NOTE = `دریافت هدیه انجام نشد. ${SUPPORT_NOTE}`;

    const closeRedeem = () => {
        if (!overlay) return;
        overlay.setAttribute('aria-hidden', 'true');
        overlay.classList.remove('active');
        document.body.classList.remove('asb-modal-lock');
    };

    const clearCodeFromUrl = () => {
        if (!new URLSearchParams(window.location.search).get('gift')) return;
        window.history.replaceState({}, '', window.location.pathname);
    };

    const openRedeem = (code) => {
        if (!overlay || !input) return;
        input.value = code || '';
        writeNote('');
        overlay.setAttribute('aria-hidden', 'false');
        overlay.classList.add('active');
        document.body.classList.add('asb-modal-lock');
        setTimeout(() => {
            input.focus();
            if (code) input.setSelectionRange(code.length, code.length);
        }, 60);
    };

    const sessionOf = async () => {
        const client = await waitForSupabase();
        if (!client) return null;
        try {
            const { data } = await client.auth.getSession();
            return data && data.session ? data.session : null;
        } catch (e) {
            return null;
        }
    };

    let editOverlay = null;
    let editGift = null;
    let editTheme = 'night';
    let editSaving = false;

    const closeEdit = () => {
        if (!editOverlay) return;
        editOverlay.setAttribute('aria-hidden', 'true');
        editOverlay.classList.remove('active');
        if (!document.querySelector('.auth-modal-overlay.active')) {
            document.body.classList.remove('asb-modal-lock');
        }
        editGift = null;
    };

    const syncEditThemes = () => {
        if (!editOverlay) return;
        editOverlay.querySelectorAll('[data-edit-theme]').forEach((btn) => {
            const on = btn.getAttribute('data-edit-theme') === editTheme;
            btn.classList.toggle('is-on', on);
            btn.setAttribute('aria-pressed', String(on));
        });
    };

    const MESSAGE_LIMIT = 140;
    const faDigits = (value) => String(value).replace(/[0-9]/g, (d) => '۰۱۲۳۴۵۶۷۸۹'[d]);

    const renderEditCount = () => {
        if (!editOverlay) return;
        const field = editOverlay.querySelector('#gift-edit-message');
        const count = editOverlay.querySelector('#gift-edit-message-count');
        if (!field || !count) return;
        const left = Math.max(0, MESSAGE_LIMIT - String(field.value || '').length);
        const full = left === 0;
        count.textContent = `${faDigits(left)} نویسه باقی‌مانده`;
        count.classList.toggle('is-full', full);
        field.classList.toggle('is-full', full);
        field.setAttribute('aria-describedby', count.id);
    };

    const saveEdit = async () => {
        if (!editGift || editSaving || !editOverlay) return;
        const nameInput = editOverlay.querySelector('#gift-edit-name');
        const messageInput = editOverlay.querySelector('#gift-edit-message');
        const hint = editOverlay.querySelector('#gift-edit-name-hint');
        const saveBtn = editOverlay.querySelector('[data-gift-edit-save]');
        const name = String(nameInput.value || '').trim();
        if (!name) {
            if (hint) {
                hint.textContent = 'لطفاً نام گیرنده را وارد کنید.';
                hint.classList.add('pay-name-error');
            }
            nameInput.focus();
            return;
        }
        const session = await sessionOf();
        if (!session) {
            say('برای ویرایش کارت هدیه، ابتدا وارد حساب خود شوید.');
            return;
        }
        editSaving = true;
        const label = saveBtn.textContent;
        saveBtn.disabled = true;
        saveBtn.textContent = 'در حال ذخیره…';
        try {
            const res = await fetch('/api/gift/update', {
                method: 'POST',
                headers: {
                    'Content-Type': 'application/json',
                    'Authorization': `Bearer ${session.access_token}`
                },
                body: JSON.stringify({
                    code: editGift.code,
                    recipientName: name,
                    message: String(messageInput.value || '').trim(),
                    cardTheme: editTheme
                })
            });
            const answer = await res.json().catch(() => ({}));
            if (!res.ok || !answer.ok) {
                say(answer.message || 'ذخیره‌ی تغییرات کارت هدیه انجام نشد.');
                if (res.status === 409) {
                    closeEdit();
                    await load();
                }
                return;
            }
            closeEdit();
            say('کارت هدیه ویرایش شد.');
            await load();
        } catch (e) {
            say('ذخیره‌ی تغییرات کارت هدیه انجام نشد.');
        } finally {
            editSaving = false;
            if (saveBtn) { saveBtn.disabled = false; saveBtn.textContent = label; }
        }
    };

    const deletingGifts = new Set();

    const removeGift = async (gift) => {
        if (!gift || !gift.code || !gift.canDelete || deletingGifts.has(gift.code)) return;
        const question = 'آیا از حذف این کارت هدیه مطمئن هستید؟';
        const confirmed = typeof window.asbConfirm === 'function'
            ? await window.asbConfirm(question)
            : window.confirm(question);
        if (!confirmed) return;

        const session = await sessionOf();
        if (!session) {
            say('برای حذف کارت هدیه، ابتدا وارد حساب خود شوید.');
            return;
        }
        deletingGifts.add(gift.code);
        try {
            const res = await fetch('/api/gift/revoke', {
                method: 'POST',
                headers: {
                    'Content-Type': 'application/json',
                    'Authorization': `Bearer ${session.access_token}`
                },
                body: JSON.stringify({ code: gift.code })
            });
            const answer = await res.json().catch(() => ({}));
            if (!res.ok || !answer.ok) {
                say(answer.message || 'حذف کارت هدیه انجام نشد.');
                return;
            }
            say('کارت هدیه حذف شد.');

            if (gift.status === 'redeemed') {
                if (window.asbAccess && window.asbAccess.reload) await window.asbAccess.reload().catch(() => { });
                window.dispatchEvent(new CustomEvent('asb-access-changed'));
            }
            await load();
        } catch (e) {
            say('حذف کارت هدیه انجام نشد.');
        } finally {
            deletingGifts.delete(gift.code);
        }
    };

    const ensureEdit = () => {
        if (editOverlay && document.body.contains(editOverlay)) return editOverlay;
        editOverlay = document.createElement('div');
        editOverlay.id = 'gift-edit-overlay';
        editOverlay.className = 'auth-modal-overlay';
        editOverlay.setAttribute('aria-hidden', 'true');
        editOverlay.innerHTML = `
            <div class="auth-modal-box gift-edit-box" role="dialog" aria-modal="true" aria-labelledby="gift-edit-title">
                <div class="gift-dialog-head">
                    <button type="button" class="btn-icon close-modal-btn" aria-label="بستن" data-gift-edit-close>
                        <svg viewBox="0 0 24 24"><line x1="18" y1="6" x2="6" y2="18"></line><line x1="6" y1="6" x2="18" y2="18"></line></svg>
                    </button>
                    <h2 id="gift-edit-title" class="auth-modal-title">ویرایش کارت هدیه</h2>
                    <p class="auth-modal-desc">فقط تا پیش از دریافت هدیه می‌توانید نام، یادداشت و رنگ کارت را تغییر دهید.</p>
                </div>
                <div class="gift-dialog-body">
                    <div class="pay-name-field">
                        <label class="pay-name-label" for="gift-edit-name">نام گیرنده</label>
                        <input type="text" id="gift-edit-name" class="pay-name-input" maxlength="60"
                            autocomplete="off" spellcheck="false" aria-required="true">
                        <p class="pay-name-hint" id="gift-edit-name-hint"></p>
                    </div>
                    <div class="pay-name-field">
                        <label class="pay-name-label" for="gift-edit-message">یادداشت برای گیرنده (اختیاری)</label>
                        <textarea id="gift-edit-message" class="gift-message-input" rows="2" maxlength="140"
                            placeholder="یادداشتی کوتاه برای گیرنده…"></textarea>
                        <p class="pay-name-hint gift-msg-count" id="gift-edit-message-count"></p>
                    </div>
                    <div class="gift-theme-row" role="group" aria-label="رنگ کارت">
                        <span class="gift-theme-label">رنگ کارت</span>
                        <span class="gift-theme-swatches" id="gift-edit-themes">${themeSwatches(editTheme, 'data-edit-theme')}</span>
                    </div>
                    <div class="gift-edit-actions">
                        <button type="button" class="btn-primary" data-gift-edit-save>ذخیره</button>
                        <button type="button" class="btn-secondary" data-gift-edit-cancel>انصراف</button>
                    </div>
                </div>
            </div>`;
        document.body.appendChild(editOverlay);
        editOverlay.addEventListener('click', (e) => { if (e.target === editOverlay) closeEdit(); });
        editOverlay.querySelector('[data-gift-edit-close]').addEventListener('click', closeEdit);
        editOverlay.querySelector('[data-gift-edit-cancel]').addEventListener('click', closeEdit);
        editOverlay.querySelector('[data-gift-edit-save]').addEventListener('click', saveEdit);

        const themes = editOverlay.querySelector('#gift-edit-themes');
        themes.addEventListener('click', (e) => {
            const btn = e.target.closest && e.target.closest('[data-edit-theme]');
            if (!btn) return;
            editTheme = btn.getAttribute('data-edit-theme') || editTheme;
            syncEditThemes();
        });
        const nameInput = editOverlay.querySelector('#gift-edit-name');
        nameInput.addEventListener('input', () => {
            const hint = editOverlay.querySelector('#gift-edit-name-hint');
            if (hint) { hint.textContent = ''; hint.classList.remove('pay-name-error'); }
        });
        editOverlay.querySelector('#gift-edit-message').addEventListener('input', renderEditCount);
        return editOverlay;
    };

    const openEdit = (gift) => {
        if (!gift || !gift.code || gift.status !== 'pending' || !gift.canEdit) return;
        editGift = gift;
        editTheme = gift.cardTheme || 'night';
        const el = ensureEdit();
        const nameInput = el.querySelector('#gift-edit-name');
        const messageInput = el.querySelector('#gift-edit-message');
        const hint = el.querySelector('#gift-edit-name-hint');
        nameInput.value = gift.recipientName || '';
        messageInput.value = gift.message || '';
        if (hint) { hint.textContent = ''; hint.classList.remove('pay-name-error'); }

        renderEditCount();
        const themes = el.querySelector('#gift-edit-themes');
        if (themes) themes.innerHTML = themeSwatches(editTheme, 'data-edit-theme');
        el.setAttribute('aria-hidden', 'false');
        el.classList.add('active');
        document.body.classList.add('asb-modal-lock');
        syncEditThemes();
        setTimeout(() => nameInput.focus(), 60);
    };

    document.addEventListener('keydown', (e) => {
        if (e.key === 'Escape' && editOverlay && editOverlay.classList.contains('active')) closeEdit();
    });

    let busy = false;

    const submitRedeem = async () => {
        if (!form || busy) return;
        const code = tidy(input ? input.value : '');
        if (!code) {
            writeNote(BAD_CODE_NOTE);
            if (input) input.focus();
            return;
        }
        const session = await sessionOf();
        if (!session) {
            writeNote('برای دریافت هدیه، ابتدا وارد حساب کاربری خود شوید.');
            if (typeof window.asbOpenLoginModal === 'function') {
                window.asbOpenLoginModal('دریافت هدیه', 'برای دریافت هدیه، ابتدا وارد حساب کاربری خود شوید.');
            }
            return;
        }
        busy = true;
        const label = cta ? cta.textContent : '';
        if (cta) { cta.disabled = true; cta.textContent = 'در حال دریافت…'; }
        try {
            const res = await fetch('/api/gift/redeem', {
                method: 'POST',
                headers: {
                    'Content-Type': 'application/json',
                    'Authorization': `Bearer ${session.access_token}`
                },
                body: JSON.stringify({ code })
            });
            const answer = await res.json().catch(() => ({}));
            if (res.ok && answer && answer.ok) {
                clearCodeFromUrl();
                closeRedeem();
                say('هدیه در کتابخانه‌ی شما باز شد.');
                if (window.asbAccess && window.asbAccess.reload) await window.asbAccess.reload();

                window.dispatchEvent(new CustomEvent('asb-access-changed'));
                await load();
                return;
            }

            writeNote(answer.error || SYSTEM_NOTE);
        } catch (e) {
            writeNote(SYSTEM_NOTE);
        } finally {
            busy = false;
            if (cta) { cta.disabled = false; cta.textContent = label; }
        }
    };

    if (overlay && form) {
        form.addEventListener('submit', (e) => { e.preventDefault(); submitRedeem(); });
        const closeBtn = document.getElementById('close-gift-redeem-modal');
        if (closeBtn) closeBtn.addEventListener('click', closeRedeem);
        overlay.addEventListener('click', (e) => { if (e.target === overlay) closeRedeem(); });
        document.addEventListener('keydown', (e) => {
            if (e.key === 'Escape' && overlay.classList.contains('active')) closeRedeem();
        });

        document.addEventListener('click', (e) => {
            const trigger = e.target.closest && e.target.closest('[data-gift-redeem]');
            if (!trigger) return;
            e.preventDefault();
            openRedeem(trigger.getAttribute('data-gift-code') || '');
        });
    }

    const urlsForSlugs = async () => {
        try {
            const res = await fetch(`${window.ASB_BASE_PATH || '/'}data/books.json`);
            const books = await res.json();
            const map = {};
            (books || []).forEach((b) => { map[b.slug] = b.url; });
            return map;
        } catch (e) {
            return {};
        }
    };

    const load = async () => {
        const client = await waitForSupabase();
        if (!client) return;
        let session = null;
        try {
            const { data } = await client.auth.getSession();
            session = data && data.session;
        } catch (e) { }
        if (!session) { slot.innerHTML = ''; return; }
        try {
            const res = await fetch('/api/my/gifts', {
                headers: { 'Authorization': `Bearer ${session.access_token}` }
            });
            const data = await res.json().catch(() => null);
            if (!res.ok || !data || !data.ok) { slot.innerHTML = ''; return; }
            render(data, await urlsForSlugs());
        } catch (e) {
            slot.innerHTML = '';
        }
    };

    load();
    window.addEventListener('asb-read-state-changed', load);
    try {
        const client = await waitForSupabase();
        if (client) client.auth.onAuthStateChange(() => load());
    } catch (e) { }

    const fromUrl = tidy(new URLSearchParams(window.location.search).get('gift') || '');
    if (fromUrl) openRedeem(fromUrl);
})();

(() => {
    const section = document.querySelector('.profile-portfolio');
    const grid = section && section.querySelector('.cp-grid');
    if (!grid) return;

    const cards = Array.from(grid.children);
    const tabs = Array.from(section.querySelectorAll('.cp-tab'));
    const more = section.querySelector('.cp-more');
    const moreLabel = more && more.querySelector('.cp-more-label');
    const cap = parseInt(grid.dataset.cpCap, 10) || 8;

    let role = 'all';
    let unfolded = false;

    const reduced = window.matchMedia('(prefers-reduced-motion: reduce)');

    const matching = () => cards.filter((card) => role === 'all' ||
        ` ${card.dataset.cpRoles || ''} `.includes(` ${role} `));

    const paint = () => {
        const shown = matching();
        const limit = unfolded ? shown.length : Math.min(shown.length, cap);

        cards.forEach((card) => {
            card.classList.add('is-cp-out');
            card.classList.remove('cp-reveal', 'is-cp-collapsing');
        });
        shown.slice(0, limit).forEach((card, i) => {
            card.style.setProperty('--cp-i', String(i));
            card.classList.remove('is-cp-out');
            card.classList.add('cp-reveal');
        });

        if (more) {
            moreLabel.innerText = unfolded
                ? 'نمایش کم‌تر'
                : `نمایش همه‌ی آثار (${toPersianDigits(shown.length - cap)} اثر دیگر)`;
            more.hidden = shown.length <= cap;
            more.setAttribute('aria-expanded', unfolded ? 'true' : 'false');
        }

        tabs.forEach((tab) => {
            const on = tab.dataset.cpRole === role;
            tab.classList.toggle('is-active', on);
            tab.setAttribute('aria-pressed', on ? 'true' : 'false');
        });

        section.dataset.cpActive = role;
    };

    const collapse = () => {
        const extra = matching().slice(cap);
        if (!extra.length) return paint();

        const finish = () => {
            extra.forEach((card) => card.classList.remove('is-cp-collapsing'));
            if (unfolded) return;
            paint();

            window.asbScrollBelowHeader(more);
        };

        if (reduced.matches) return finish();
        extra.forEach((card) => card.classList.add('is-cp-collapsing'));
        window.setTimeout(finish, 240);
    };

    tabs.forEach((tab) => {
        tab.addEventListener('click', () => {
            role = tab.dataset.cpRole;
            unfolded = false;
            paint();
        });
    });

    if (more) {
        more.addEventListener('click', () => {
            unfolded = !unfolded;
            if (unfolded) paint();
            else collapse();
        });
    }

    paint();
})();

(() => {
    const bio = document.querySelector('.profile-bio');
    const toggle = document.querySelector('.profile-bio-toggle');
    if (!bio || !toggle) return;
    const label = toggle.querySelector('.profile-bio-toggle-label');

    const phone = window.matchMedia('(max-width: 640px)');
    const LINES = 6;
    let expanded = false;

    const paint = () => {
        const lineHeight = parseFloat(getComputedStyle(bio).lineHeight) || 0;

        const overflowing = phone.matches && lineHeight > 0 &&
            bio.scrollHeight > lineHeight * LINES + 1;

        if (!overflowing) expanded = false;

        if (overflowing && expanded) {
            bio.style.maxHeight = `${bio.scrollHeight}px`;
            bio.classList.remove('is-clamped');
        } else {
            bio.classList.toggle('is-clamped', overflowing);
            bio.style.maxHeight = '';
        }

        toggle.hidden = !overflowing;

        if (label) label.textContent = expanded ? 'بستن' : 'ادامه';
        toggle.setAttribute('aria-expanded', String(overflowing && expanded));
    };

    let queued = false;
    const schedule = () => {
        if (queued) return;
        queued = true;
        requestAnimationFrame(() => {
            queued = false;
            paint();
        });
    };

    toggle.addEventListener('click', () => {
        expanded = !expanded;
        paint();
    });

    phone.addEventListener('change', (event) => {
        if (!event.matches) expanded = false;
        paint();
    });
    window.addEventListener('resize', schedule);

    if (document.fonts && document.fonts.ready) {
        document.fonts.ready.then(schedule);
    }
    window.addEventListener('load', schedule);

    paint();
})();

(() => {
    const bar = document.querySelector('.creators-filter');
    if (!bar) return;
    const chips = Array.from(bar.querySelectorAll('[data-creators-filter]'));
    const cards = Array.from(document.querySelectorAll('.creators-grid .creator-card'));
    const titles = Array.from(document.querySelectorAll('.creators-grid .creators-group-title'));

    const show = (craft) => {
        const all = craft === 'all';
        cards.forEach((card) => {
            const roles = (card.dataset.roles || '').split('|');
            card.hidden = !all && !roles.includes(craft);
        });
        titles.forEach((t) => { t.hidden = !all; });
        chips.forEach((chip) => {
            const on = chip.dataset.creatorsFilter === craft;
            chip.classList.toggle('is-active', on);
            chip.setAttribute('aria-pressed', on ? 'true' : 'false');
        });
    };

    bar.addEventListener('click', (e) => {
        const chip = e.target.closest('[data-creators-filter]');
        if (chip) show(chip.dataset.creatorsFilter);
    });
    bar.hidden = false;
})();

    (() => {
        const cells = ['h1', 'h2', 'm1', 'm2'].map((id) => document.getElementById(id));
        const colon = document.getElementById('cc');
        const bar = document.getElementById('sb');
        if (cells.some((cell) => !cell) || !colon || !bar) return;

        const fa = '۰۱۲۳۴۵۶۷۸۹';
        const tick = () => {
            const now = new Date();
            const time = String(now.getHours()).padStart(2, '0')
                + String(now.getMinutes()).padStart(2, '0');
            cells.forEach((cell, index) => {
                cell.textContent = fa[Number(time[index])];
            });
            colon.classList.toggle('is-off', now.getSeconds() % 2 === 1);
            bar.setAttribute('width', (now.getSeconds() + 1).toFixed(1));
        };

        tick();
        setInterval(tick, 1000);
    })();

(() => {
    const summaries = Array.from(document.querySelectorAll('.hero-summary'));
    if (!summaries.length) return;

    const mark = () => {
        summaries.forEach((el) => {
            if (!el.clientHeight) return;
            el.classList.toggle('is-whole', el.scrollHeight <= el.clientHeight + 1);
        });
    };

    let queued = false;
    const schedule = () => {
        if (queued) return;
        queued = true;
        requestAnimationFrame(() => {
            queued = false;
            mark();
        });
    };

    mark();
    window.addEventListener('resize', schedule, { passive: true });

    if ('IntersectionObserver' in window) {
        const io = new IntersectionObserver((entries) => {
            if (entries.some((e) => e.isIntersecting)) schedule();
        });
        summaries.forEach((el) => io.observe(el));
    }

    if (document.fonts && document.fonts.ready) document.fonts.ready.then(schedule);
})();

(() => {
    if (String(navigator.userAgent || '').indexOf(' AsbApp/') === -1) return;
    const plugins = window.Capacitor && window.Capacitor.Plugins;
    const App = plugins && plugins.App;
    if (!App || typeof App.addListener !== 'function') return;

    const reduced = window.matchMedia('(prefers-reduced-motion: reduce)');
    let card = null;
    let returnFocus = null;

    const close = () => {
        if (!card) return;
        const leaving = card;
        card = null;
        leaving.classList.remove('is-open');
        const gone = () => leaving.remove();
        if (reduced.matches) gone(); else setTimeout(gone, 220);
        if (returnFocus && returnFocus.isConnected) returnFocus.focus({ preventScroll: true });
        returnFocus = null;
    };

    const open = () => {
        returnFocus = document.activeElement;
        card = document.createElement('div');
        card.className = 'app-exit';
        card.innerHTML = `
            <div class="app-exit-card" role="alertdialog" aria-modal="true" aria-labelledby="app-exit-title">
                <p id="app-exit-title" class="app-exit-title">آیا می‌خواهید برنامه را ببندید؟</p>
                <div class="app-exit-actions">
                    <button type="button" class="app-exit-yes">بله</button>
                    <button type="button" class="app-exit-no">خیر</button>
                </div>
            </div>`;
        document.body.appendChild(card);
        card.addEventListener('click', (e) => { if (e.target === card) close(); });
        card.querySelector('.app-exit-no').addEventListener('click', close);
        card.querySelector('.app-exit-yes').addEventListener('click', () => {
            App.exitApp();
        });
        card.addEventListener('keydown', (e) => { if (e.key === 'Escape') close(); });

        requestAnimationFrame(() => requestAnimationFrame(() => {
            if (!card) return;
            card.classList.add('is-open');
            card.querySelector('.app-exit-no').focus({ preventScroll: true });
        }));
    };

    App.addListener('backButton', (event) => {
        if (card) { close(); return; }

        if (document.body.classList.contains('asb-modal-lock')) {
            document.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', bubbles: true }));
            if (!document.body.classList.contains('asb-modal-lock')) return;
        }
        if (event && event.canGoBack) { window.history.back(); return; }
        open();
    });
})();

(() => {
    const ua = String(navigator.userAgent || '');
    const installed = ua.indexOf(' AsbApp/') !== -1
        || window.matchMedia('(display-mode: standalone)').matches
        || window.navigator.standalone === true;

    const phone = window.matchMedia('(pointer: coarse)').matches;
    if (!installed && !phone) return;

    const root = document.documentElement;
    const reduced = window.matchMedia('(prefers-reduced-motion: reduce)');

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

        safety = setTimeout(stopLoading, 10000);
    };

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

        if (url.pathname === location.pathname && url.search === location.search && url.hash) return false;
        return true;
    };

    document.addEventListener('click', (event) => {
        const a = event.target && event.target.closest ? event.target.closest('a[href]') : null;
        if (followsAway(a, event)) startLoading();
    });

    window.addEventListener('beforeunload', () => {
        if (!root.classList.contains('app-navigating')) startLoading();
    });

    const ring = document.createElement('div');
    ring.className = 'app-pull';
    ring.setAttribute('aria-hidden', 'true');
    ring.innerHTML = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" '
        + 'stroke-linecap="round" stroke-linejoin="round"><polyline points="23 4 23 10 17 10"></polyline>'
        + '<path d="M20.49 15a9 9 0 1 1-2.12-9.36L23 10"></path></svg>';
    document.body.appendChild(ring);

    const PULL = 72;
    const MAX = 110;
    let startY = null;
    let pulled = 0;

    const blocked = (el) => {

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

    (() => {
        const ua = navigator.userAgent || '';
        if (ua.indexOf(' AsbApp/') === -1) return;
        const plugin = window.Capacitor && window.Capacitor.Plugins && window.Capacitor.Plugins.PushNotifications;
        if (!plugin) return;

        let pendingToken = null;
        const token = () => {
            if (pendingToken) return pendingToken;
            pendingToken = new Promise((resolve, reject) => {
                let done = false;
                const handles = [];
                const finish = (fn, value) => {
                    if (done) return;
                    done = true;
                    clearTimeout(timer);
                    handles.forEach((h) => { Promise.resolve(h).then((x) => x && x.remove && x.remove()).catch(() => {}); });
                    fn(value);
                };
                const timer = setTimeout(() => finish(reject, new Error('no-token')), 15000);
                handles.push(plugin.addListener('registration', (t) => finish(resolve, t && t.value)));
                handles.push(plugin.addListener('registrationError', (err) => finish(reject, new Error((err && err.error) || 'registration'))));
                plugin.register().catch((err) => finish(reject, err));
            });
            pendingToken.catch(() => { pendingToken = null; });
            return pendingToken;
        };
        const ask = async () => {
            let state = await plugin.checkPermissions();
            if (state.receive === 'prompt' || state.receive === 'prompt-with-rationale') {
                state = await plugin.requestPermissions();
            }
            return state.receive === 'granted';
        };
        window.asbNativePush = { ask, token };

        const AUTO_KEY = 'asb_app_push_auto';

        const askCard = () => new Promise((resolve) => {
            const card = document.createElement('div');
            card.className = 'app-exit';
            card.innerHTML = `
                <div class="app-exit-card" role="alertdialog" aria-modal="true" aria-labelledby="app-push-title">
                    <p id="app-push-title" class="app-exit-title">با روشن کردن اعلان‌های اسب، خبرهای نشر را زودتر به شما می‌رسانیم. 💛</p>
                    <div class="app-exit-actions">
                        <button type="button" class="app-exit-no" data-push-yes>بله، روشن کن</button>
                        <button type="button" class="app-exit-yes" data-push-no>خیر</button>
                    </div>
                </div>`;
            const close = (answer) => {
                card.classList.remove('is-open');
                setTimeout(() => card.remove(), 250);
                resolve(answer);
            };
            card.querySelector('[data-push-yes]').addEventListener('click', () => close(true));
            card.querySelector('[data-push-no]').addEventListener('click', () => close(false));
            card.addEventListener('click', (e) => { if (e.target === card) close(false); });
            document.body.appendChild(card);
            requestAnimationFrame(() => requestAnimationFrame(() => card.classList.add('is-open')));
        });
        const autoSubscribe = async () => {
            try {
                if (localStorage.getItem(AUTO_KEY)) return;
                const sb = window.asbSupabase;
                if (!sb || !sb.auth) return;
                const { data } = await sb.auth.getSession();
                const session = data && data.session;
                if (!session) return;
                localStorage.setItem(AUTO_KEY, '1');
                if (!(await askCard())) return;
                if (!(await ask())) return;
                const t = await token();
                if (typeof window.asbRememberPushDeviceToken === 'function') window.asbRememberPushDeviceToken(t);
                await fetch('/api/push/subscribe', {
                    method: 'POST',
                    headers: { 'Content-Type': 'application/json', 'Authorization': 'Bearer ' + session.access_token },
                    body: JSON.stringify({ fcm_token: t })
                });
            } catch (e) {  }
        };
        setTimeout(autoSubscribe, 4000);

        plugin.addListener('pushNotificationActionPerformed', (action) => {
            const data = (action && action.notification && action.notification.data) || {};
            const link = typeof data.link === 'string' ? data.link : '';
            if (/^https:\/\/(www\.)?asbpub\.ir(\/|$)/.test(link)) window.location.href = link;
        });
    })();

    (() => {
        if ((navigator.userAgent || '').indexOf(' AsbApp/') !== -1) return;
        if (!('Notification' in window) || !('serviceWorker' in navigator)) return;
        if (Notification.permission !== 'default') return;
        try {
            if (localStorage.getItem('asb_web_push_asked')) return;
            if (!localStorage.getItem('asb_seen_before')) {
                localStorage.setItem('asb_seen_before', '1');
                sessionStorage.setItem('asb_first_session', '1');
                return;
            }
            if (sessionStorage.getItem('asb_first_session')) return;
        } catch (e) { return; }

        const askCard = () => new Promise((resolve) => {
            const card = document.createElement('div');
            card.className = 'app-exit';
            card.innerHTML = `
                <div class="app-exit-card" role="alertdialog" aria-modal="true" aria-labelledby="web-push-title">
                    <p id="web-push-title" class="app-exit-title">با روشن کردن اعلان‌های اسب، خبرهای نشر را زودتر به شما می‌رسانیم. 💛</p>
                    <div class="app-exit-actions">
                        <button type="button" class="app-exit-no" data-push-yes>بله، روشن کن</button>
                        <button type="button" class="app-exit-yes" data-push-no>خیر</button>
                    </div>
                </div>`;
            const close = (answer) => {
                card.classList.remove('is-open');
                setTimeout(() => card.remove(), 250);
                resolve(answer);
            };
            card.querySelector('[data-push-yes]').addEventListener('click', () => close(true));
            card.querySelector('[data-push-no]').addEventListener('click', () => close(false));
            card.addEventListener('click', (e) => { if (e.target === card) close(false); });
            document.body.appendChild(card);
            requestAnimationFrame(() => requestAnimationFrame(() => card.classList.add('is-open')));
        });

        const run = async () => {
            try {
                const sb = window.asbSupabase;
                if (!sb || !sb.auth) return;
                const { data } = await sb.auth.getSession();
                const session = data && data.session;
                if (!session) return;

                if (document.querySelector('.auth-modal-overlay.active, .app-exit.is-open')) return;
                localStorage.setItem('asb_web_push_asked', '1');
                if (!(await askCard())) return;
                if ((await Notification.requestPermission()) !== 'granted') return;
                const { initializeApp, getApps, getApp } = await import('https://www.gstatic.com/firebasejs/10.12.0/firebase-app.js');
                const { getMessaging, getToken, isSupported } = await import('https://www.gstatic.com/firebasejs/10.12.0/firebase-messaging.js');
                if (!(await isSupported())) return;
                const app = getApps().length ? getApp() : initializeApp(PUSH_FIREBASE_CONFIG);
                const swReg = await navigator.serviceWorker.register('/sw.js');
                const token = await getToken(getMessaging(app), { vapidKey: PUSH_VAPID_KEY, serviceWorkerRegistration: swReg });
                if (!token) return;
                const res = await fetch('/api/push/subscribe', {
                    method: 'POST',
                    headers: { 'Content-Type': 'application/json', 'Authorization': 'Bearer ' + session.access_token },
                    body: JSON.stringify({ fcm_token: token })
                });
                if (res.ok) rememberPushDeviceToken(token);
            } catch (e) {  }
        };
        setTimeout(run, 5000);
    })();

    (() => {
        if ((navigator.userAgent || '').indexOf(' AsbApp/') === -1) return;
        const plugins = window.Capacitor && window.Capacitor.Plugins;
        const appInfo = plugins && plugins.App;
        if (!appInfo || typeof appInfo.getInfo !== 'function') return;
        const native = plugins.AsbApp;
        const startUpdate = async (latest) => {
            const url = new URL(latest.url, location.origin).href;
            if (native && typeof native.installUpdate === 'function') {
                if (window.asbToast) window.asbToast('در حال دریافت نسخه‌ی جدید…');
                await native.installUpdate({ url });
            } else {

                const u = new URL(url);
                window.location.href = 'https://dl.asbpub.ir' + u.pathname;
            }
        };

        const LATEST_TTL = 10 * 60 * 1000;
        const readLatest = async () => {
            try {
                const kept = JSON.parse(sessionStorage.getItem('asb_update_latest') || 'null');
                if (kept && kept.at && Date.now() - kept.at < LATEST_TTL && kept.v) return kept.v;
            } catch (e) {  }
            const res = await fetch('/download/version.json', { cache: 'no-store' });
            if (!res.ok) return null;
            const latest = await res.json();
            try { sessionStorage.setItem('asb_update_latest', JSON.stringify({ at: Date.now(), v: latest })); } catch (e) {  }
            return latest;
        };

        const askCard = () => new Promise((resolve) => {
            const card = document.createElement('div');
            card.className = 'app-exit';
            card.innerHTML = `
                <div class="app-exit-card" role="alertdialog" aria-modal="true" aria-labelledby="app-update-title">
                    <p id="app-update-title" class="app-exit-title">نسخه‌ی جدید برنامه‌ی نشر اسب در دسترس است. مایلید به‌روز کنید؟ 💛</p>
                    <div class="app-exit-actions">
                        <button type="button" class="app-exit-no" data-update-yes>بله</button>
                        <button type="button" class="app-exit-yes" data-update-no>خیر</button>
                    </div>
                </div>`;
            const close = (answer) => {
                card.classList.remove('is-open');
                setTimeout(() => card.remove(), 250);
                resolve(answer);
            };
            card.querySelector('[data-update-yes]').addEventListener('click', () => close(true));
            card.querySelector('[data-update-no]').addEventListener('click', () => close(false));
            card.addEventListener('click', (e) => { if (e.target === card) close(false); });
            document.body.appendChild(card);
            requestAnimationFrame(() => requestAnimationFrame(() => card.classList.add('is-open')));
        });

        let askPending = false;
        const check = async () => {
            let info;
            try { info = await appInfo.getInfo(); } catch (e) { return; }
            if (!info) return;

            const list = document.querySelector('.account-list');
            if (list && info.version && !document.getElementById('app-version-line')) {
                const line = document.createElement('p');
                line.id = 'app-version-line';
                line.className = 'app-version-line';
                line.textContent = 'نسخه‌ی ' + String(info.version).replace(/\d/g, (d) => '۰۱۲۳۴۵۶۷۸۹'[d]);
                list.appendChild(line);
            }

            let latest;
            try { latest = await readLatest(); } catch (e) { return; }
            const mine = Number(info.build) || 0;
            if (!latest || !latest.url || !(Number(latest.versionCode) > mine)) return;

            document.documentElement.classList.add('has-app-update');
            const headerBtn = document.getElementById('appUpdateBtn');
            if (headerBtn && !headerBtn.dataset.bound) {
                headerBtn.dataset.bound = '1';
                headerBtn.addEventListener('click', () => { startUpdate(latest).catch(() => {}); });
            }
            const versionLine = document.getElementById('app-version-line');
            if (versionLine && !document.getElementById('app-update-line')) {
                const btn = document.createElement('button');
                btn.type = 'button';
                btn.id = 'app-update-line';
                btn.className = 'app-update-line';
                btn.innerHTML = '<svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M21 15v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-4"></path><polyline points="7 10 12 15 17 10"></polyline><line x1="12" y1="15" x2="12" y2="3"></line></svg><span>نسخه‌ی جدیدی در دسترس است.</span>';
                btn.addEventListener('click', () => { startUpdate(latest).catch(() => {}); });
                versionLine.after(btn);
            }

            const askedKey = 'asb_update_asked_' + latest.versionCode;
            try { if (sessionStorage.getItem(askedKey)) return; } catch (e) { return; }
            if (askPending) return;
            askPending = true;
            setTimeout(async () => {
                askPending = false;
                try {
                    if (document.hidden || document.querySelector('.app-exit.is-open')) return;
                    try { if (sessionStorage.getItem(askedKey)) return; sessionStorage.setItem(askedKey, '1'); } catch (e) { return; }
                    if (!(await askCard())) return;
                    await startUpdate(latest);
                } catch (e) {  }
            }, 2500);
        };
        check();

        document.addEventListener('visibilitychange', () => { if (!document.hidden) check(); });
    })();

    (() => {
        try { if (localStorage.getItem('asb_install_noticed')) return; } catch (e) { return; }
        const ua = navigator.userAgent || '';
        const native = ua.indexOf(' AsbApp/') !== -1;
        let standalone = false;
        try { standalone = window.matchMedia('(display-mode: standalone)').matches || navigator.standalone === true; } catch (e) { }
        if (!native && !standalone) return;
        const ios = /iPhone|iPad|iPod/i.test(ua) || (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1);
        const kind = native ? 'android' : ios ? 'pwa-ios' : /Android/i.test(ua) ? 'pwa-android' : 'pwa-desktop';

        setTimeout(async () => {
            try {
                let version = '';
                const app = window.Capacitor && window.Capacitor.Plugins && window.Capacitor.Plugins.App;
                if (native && app && app.getInfo) {
                    const info = await app.getInfo();
                    version = (info && info.version) || '';
                }
                const headers = { 'Content-Type': 'application/json' };
                const sb = window.asbSupabase;

                if (sb && sb.auth) {
                    for (let i = 0; i < 12; i += 1) {
                        const { data } = await sb.auth.getSession();
                        if (data && data.session) { headers.Authorization = 'Bearer ' + data.session.access_token; break; }
                        await new Promise((r) => setTimeout(r, 10000));
                    }
                }
                let device = '';
                try {
                    device = localStorage.getItem('asb_visitor_id') || '';
                    if (!device) { device = (crypto.randomUUID ? crypto.randomUUID() : String(Date.now()) + Math.random().toString(36).slice(2)); localStorage.setItem('asb_visitor_id', device); }
                } catch (e) { }
                const res = await fetch('/api/app-installed', { method: 'POST', headers, body: JSON.stringify({ kind, version, device }) });
                if (res.ok) localStorage.setItem('asb_install_noticed', '1');
            } catch (e) {  }
        }, 8000);
    })();

    (() => {
        const ua = navigator.userAgent || '';
        if (ua.indexOf(' AsbApp/') !== -1) return;
        try { if (window.matchMedia('(display-mode: standalone)').matches || navigator.standalone === true) return; } catch (e) { }
        const phone = /Android|iPhone|iPod/i.test(ua);
        if (!phone) return;
        try {
            if (localStorage.getItem('asb_app_installed')) return;
            const closedAt = Number(localStorage.getItem('asb_install_bar_closed') || 0);
            if (closedAt && Date.now() - closedAt < 30 * 24 * 60 * 60 * 1000) return;
        } catch (e) { return; }
        const header = document.getElementById('mainHeader');
        if (!header || typeof window.asbOpenInstall !== 'function') return;
        if (/^#reader/.test(location.hash)) return;

        const show = () => {
            const bar = document.createElement('div');
            bar.className = 'install-bar';
            bar.setAttribute('role', 'region');
            bar.setAttribute('aria-label', 'نصب برنامه');
            bar.innerHTML = `
                <button type="button" class="install-bar-close" aria-label="بستن">
                    <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" aria-hidden="true"><line x1="18" y1="6" x2="6" y2="18"></line><line x1="6" y1="6" x2="18" y2="18"></line></svg>
                </button>
                <img class="install-bar-icon" src="/images/icons/app-icon-192.png" alt="" width="40" height="40">
                <span class="install-bar-text">
                    <span class="install-bar-line">تجربه‌ی روان‌تر مطالعه در</span>
                    <strong class="install-bar-name">برنامه‌ی نشر اسب</strong>
                </span>
                <button type="button" class="install-bar-go">نصب</button>`;
            header.insertAdjacentElement('afterend', bar);
            bar.querySelector('.install-bar-close').addEventListener('click', () => {
                try { localStorage.setItem('asb_install_bar_closed', String(Date.now())); } catch (e) { }
                bar.remove();
            });

            bar.querySelector('.install-bar-go').addEventListener('click', () => { window.location.href = '/app'; });
            window.addEventListener('appinstalled', () => bar.remove());
        };

        if (navigator.getInstalledRelatedApps) {
            navigator.getInstalledRelatedApps().then((apps) => { if (!apps || !apps.length) show(); }).catch(show);
        } else {
            show();
        }
    })();

    (() => {
        if ((navigator.userAgent || '').indexOf(' AsbApp/') === -1) return;
        const plugins = window.Capacitor && window.Capacitor.Plugins;
        const appPlugin = plugins && plugins.App;
        if (!appPlugin || typeof appPlugin.addListener !== 'function') return;

        const go = (raw) => {
            try {
                const u = new URL(raw);
                if (u.protocol !== 'https:' || (u.hostname !== 'www.asbpub.ir' && u.hostname !== 'asbpub.ir')) return;
                const target = u.pathname + u.search + u.hash;
                if (target === location.pathname + location.search + location.hash) return;
                location.href = 'https://www.asbpub.ir' + target;
            } catch (e) {  }
        };

        appPlugin.addListener('appUrlOpen', (e) => go(e && e.url));

        if (typeof appPlugin.getLaunchUrl === 'function') {
            try {
                if (sessionStorage.getItem('asb_launch_link_done')) return;
                sessionStorage.setItem('asb_launch_link_done', '1');
            } catch (e) { return; }
            appPlugin.getLaunchUrl().then((r) => { if (r && r.url) go(r.url); }).catch(() => { });
        }
    })();

(() => {
    const meta = document.getElementById('work-meta');
    const shareButtons = document.querySelectorAll('.js-open-share');
    if (!meta || !shareButtons.length) return;

    const title = (meta.dataset.title || '').trim();
    if (!title) return;
    const author = (meta.dataset.author || '').trim();
    const translator = (meta.dataset.translator || '').trim();
    const cover = (meta.dataset.cover || '').trim();
    const link = window.location.origin + window.location.pathname;

    const isFree = meta.dataset.premium === '0';
    const sentenceText = isFree
        ? `«${title}» را در نشر اسب رایگان بخوانید:`
        : `«${title}» را در نشر اسب بخوانید:`;
    const caption = `${sentenceText}\n${link}`;
    const slug = window.location.pathname.replace(/^\/|\/$/g, '').split('/').pop() || 'work';

    const HORSE = 'M378 172.1c-46.5 5.2-97.7 22.5-133.7 45.2-4.6 2.8-8.3 5.4-8.3 5.7s2.2 1.6 4.8 3.1c5.2 2.8 38.5 21.9 39.1 22.5.2.1-1.5 4.5-3.7 9.6-8.7 20.4-13.7 42.7-14.8 66.9-1.1 23.8 1.4 41.8 11.1 80.9 10.2 41.1 14.8 70.3 16.4 105.3 1.2 24.4 1.8 26 12.9 34.8 17.5 14 27.9 19.5 34.5 18.5 7.4-1.2 35.7-20.4 40.4-27.4 3-4.6 4.3-11.6 4.3-23.7 0-27.1 6-45.4 19.5-59.1 5.9-6.1 8.9-8.1 19.4-13.4 20.1-10 27.7-19.9 32.3-41.6 4.3-21.1 0-55.1-9.4-73.7-3.5-7-1.1-5 4.9 4 11.5 17.1 17.2 29.7 21.4 46.4 2 8 2.3 11.9 2.3 25.9 0 17.5-1.3 24.8-8 46.9-7.9 25.9-25.5 56.6-56.5 98.1-37.2 50-56.3 85.3-69.2 128-9.1 29.9-12 51.7-12.1 91l-.1 29.5 2.8 5.7c3.4 6.9 9.2 12 16.2 14.2 4.6 1.5 24.2 1.6 219 1.4l214-.3 5.1-2.7c5.3-2.8 10.1-7.6 13.1-13.1 1.6-2.9 1.8-6.4 1.7-34.7-.1-41.1-2.5-72.6-8.5-113.9-3.7-25.1-11.5-65.5-13.6-69.8-2.7-5.7-6.6-6.7-23.3-5.9-56.7 2.6-120.5 17.1-175.2 40-45.9 19.1-89.6 46.2-126.7 78.2-17.6 15.3-19.3 16.5-9.6 6.5 11.3-11.6 28.3-26.9 43.1-38.7C551 608.5 644.1 570.5 744.5 556c17.2-2.5 20.2-3.2 21.8-5.1.9-1.2 1.7-3 1.7-4 0-2.6-9.5-31.1-18.1-54-50.2-135-106.9-218-185.3-271.4-43.2-29.4-85.2-44.8-135.1-49.5-12.7-1.2-40.6-1.1-51.5.1z';

    const PAL = { bg: '#151515', gold: '#D49A00', ink: '#151515', author: '#EDEDED', translator: '#8F8F8F', edge: 'rgba(255, 255, 255, 0.08)', panel: '#1E1E1E' };

    const W = 1080, H = 1080, SCALE = 1, PAD_X = 96, TOP = 64, BAND_H = 100, BAND_PAD = 56;
    const PORTRAIT = { w: 390, h: 520, r: 12 }, WIDE = { w: 800, h: 533, r: 16 };
    const HORSE_SIZE = 58, ICON = 26;
    const TEXT_W = 860;
    const UI = (weight, size) => `${weight} ${size}px Arad, Vazirmatn, sans-serif`;

    const loadImage = (src, cross) => new Promise((resolve) => {
        if (!src) { resolve(null); return; }
        const img = new Image();
        if (cross) {
            try { if (new URL(src, location.href).origin !== location.origin) img.crossOrigin = 'anonymous'; } catch (e) { }
        }
        const timer = setTimeout(() => resolve(null), 6000);
        img.onload = () => { clearTimeout(timer); resolve(img.naturalWidth ? img : null); };
        img.onerror = () => { clearTimeout(timer); resolve(null); };
        img.src = src;
    });
    const loadCover = () => loadImage(cover, true);

    const keyParts = String(window.asbWorkKey || window.location.pathname).split('/');
    const section = (keyParts[1] === 'main' ? keyParts[2] : keyParts[1]) || '';
    const navLink = section ? document.querySelector(`.nav-link[href="/${section}"]`) : null;
    const loadIcon = () => {
        const svg = navLink && navLink.querySelector('svg');
        if (!svg) return Promise.resolve(null);
        const copy = svg.cloneNode(true);
        copy.setAttribute('xmlns', 'http://www.w3.org/2000/svg');
        copy.setAttribute('width', String(ICON * 2));
        copy.setAttribute('height', String(ICON * 2));
        copy.removeAttribute('class');
        copy.setAttribute('color', PAL.gold);
        copy.setAttribute('style', `color:${PAL.gold}`);
        const src = `data:image/svg+xml;charset=utf-8,${encodeURIComponent(copy.outerHTML)}`;
        return loadImage(src, false);
    };

    const kindText = navLink ? navLink.textContent.trim() : '';

    const fitLine = (ctx, text, maxW) => {
        if (ctx.measureText(text).width <= maxW) return text;
        let t = text;
        while (t.length > 1 && ctx.measureText(`${t}…`).width > maxW) t = t.slice(0, -1);
        return `${t.trimEnd()}…`;
    };

    const breakLines = (ctx, text, maxW) => {
        const words = text.split(/\s+/).filter(Boolean);
        const wrap = (limit) => {
            const lines = [];
            let line = '';
            words.forEach((w) => {
                const t = line ? `${line} ${w}` : w;
                if (!line || ctx.measureText(t).width <= limit) line = t;
                else { lines.push(line); line = w; }
            });
            if (line) lines.push(line);
            return lines;
        };
        const first = wrap(maxW);
        if (first.length < 2) return first;
        let lo = maxW / first.length, hi = maxW;
        for (let i = 0; i < 14; i++) {
            const mid = (lo + hi) / 2;
            if (wrap(mid).length > first.length) lo = mid; else hi = mid;
        }
        return wrap(hi);
    };

    const roundRect = (ctx, x, y, w, h, r) => {
        ctx.beginPath();
        if (ctx.roundRect) ctx.roundRect(x, y, w, h, r); else ctx.rect(x, y, w, h);
    };

    const draw = async () => {
        if (document.fonts) {
            await Promise.all([
                document.fonts.load(UI(800, 44), title),
                document.fonts.load(UI(400, 28), `${author} ${translator}`),
                document.fonts.load(UI(700, 24), kindText || 'نشر اسب'),
                document.fonts.load(UI(800, 25), 'asbpub.ir')
            ].map(p => p.catch(() => null)));
        }
        const [img, icon] = await Promise.all([loadCover(), loadIcon()]);
        const canvas = document.createElement('canvas');
        canvas.width = W * SCALE;
        canvas.height = H * SCALE;
        const ctx = canvas.getContext('2d');
        ctx.scale(SCALE, SCALE);

        ctx.fillStyle = PAL.bg;
        ctx.fillRect(0, 0, W, H);

        const bandY = H - BAND_H;
        ctx.fillStyle = PAL.gold;
        ctx.fillRect(0, bandY, W, BAND_H);
        ctx.save();
        ctx.translate(BAND_PAD, bandY + (BAND_H - HORSE_SIZE) / 2);
        ctx.scale(HORSE_SIZE / 1024, HORSE_SIZE / 1024);
        ctx.fillStyle = PAL.ink;
        ctx.fill(new Path2D(HORSE));
        ctx.restore();
        const bandBase = bandY + BAND_H / 2 + 25 * 0.36;
        const footLabel = 'در نشر اسب مطالعه کنید:';
        ctx.direction = 'rtl';
        ctx.textAlign = 'right';
        ctx.font = UI(400, 25);
        ctx.fillStyle = PAL.ink;
        ctx.fillText(footLabel, W - BAND_PAD, bandBase);
        const labelW = ctx.measureText(footLabel).width;
        ctx.direction = 'ltr';
        ctx.textAlign = 'right';
        ctx.font = UI(800, 25);
        ctx.fillText('asbpub.ir', W - BAND_PAD - labelW - 10, bandBase);

        let mediaBottom = TOP;
        if (img) {
            const box = img.naturalWidth > img.naturalHeight ? WIDE : PORTRAIT;
            const x = (W - box.w) / 2;
            ctx.save();
            ctx.shadowColor = 'rgba(0, 0, 0, 0.55)';
            ctx.shadowBlur = 50;
            ctx.shadowOffsetY = 22;
            ctx.fillStyle = PAL.panel;
            roundRect(ctx, x, TOP, box.w, box.h, box.r);
            ctx.fill();
            ctx.restore();
            ctx.save();
            roundRect(ctx, x, TOP, box.w, box.h, box.r);
            ctx.clip();
            const ratio = Math.max(box.w / img.naturalWidth, box.h / img.naturalHeight);
            const dw = img.naturalWidth * ratio, dh = img.naturalHeight * ratio;
            ctx.drawImage(img, x + (box.w - dw) / 2, TOP + (box.h - dh) / 2, dw, dh);
            ctx.restore();
            ctx.strokeStyle = PAL.edge;
            ctx.lineWidth = 1;
            roundRect(ctx, x + 0.5, TOP + 0.5, box.w - 1, box.h - 1, box.r);
            ctx.stroke();
            mediaBottom = TOP + box.h;
        }

        ctx.direction = 'rtl';
        let titleSize = 44, titleLines = [];
        const quoted = `«${title}»`;
        do {
            ctx.font = UI(800, titleSize);
            titleLines = breakLines(ctx, quoted, TEXT_W);
            if (titleLines.length <= 3) break;
            titleSize -= 4;
        } while (titleSize >= 34);
        if (titleLines.length > 3) {
            titleLines = titleLines.slice(0, 3);
            titleLines[2] = fitLine(ctx, `${titleLines[2]} …`, TEXT_W);
        }
        const rows = [];
        if (kindText) rows.push({ kind: true, h: 24 * 1.6 });
        rows.push({ gap: kindText ? 12 : 0 });
        titleLines.forEach(t => rows.push({ font: UI(800, titleSize), color: PAL.gold, text: t, h: titleSize * 1.45, size: titleSize }));
        if (author) { rows.push({ gap: 16 }); rows.push({ font: UI(400, 28), color: PAL.author, text: `نوشته‌ی ${author}`, h: 28 * 1.6, size: 28 }); }
        if (translator) { rows.push({ gap: author ? 2 : 16 }); rows.push({ font: UI(400, 22), color: PAL.translator, text: `ترجمه‌ی ${translator}`, h: 22 * 1.6, size: 22 }); }
        const total = rows.reduce((a, r) => a + (r.gap !== undefined ? r.gap : r.h), 0);
        const areaTop = mediaBottom + 20, areaBottom = bandY - 28;
        let y = areaTop + Math.max(0, (areaBottom - areaTop - total) / 2);
        const cx = W / 2;
        rows.forEach((r) => {
            if (r.gap !== undefined) { y += r.gap; return; }
            if (r.kind) {
                ctx.font = UI(700, 24);
                ctx.fillStyle = PAL.gold;
                const tw = ctx.measureText(kindText).width;
                const iw = icon ? ICON + 12 : 0;
                const right = cx + (tw + iw) / 2;
                if (icon) ctx.drawImage(icon, right - ICON, y + (r.h - ICON) / 2, ICON, ICON);
                ctx.textAlign = 'right';
                ctx.fillText(kindText, right - iw, y + r.h / 2 + 24 * 0.36);
                y += r.h;
                return;
            }
            ctx.font = r.font;
            ctx.fillStyle = r.color;
            ctx.textAlign = 'center';
            ctx.fillText(fitLine(ctx, r.text, TEXT_W), cx, y + r.h / 2 + r.size * 0.36);
            y += r.h;
        });

        return new Promise((resolve) => {
            try { canvas.toBlob(b => resolve(b), 'image/png'); } catch (e) { resolve(null); }
        });
    };

    let blob = null;
    let file = null;
    const prepare = async () => {
        try {
            blob = await draw();
            if (blob && typeof File === 'function') file = new File([blob], `asbpub-${slug}.png`, { type: 'image/png' });
        } catch (e) { blob = null; file = null; }
    };

    const appPlugin = () => {
        const plugins = window.Capacitor && window.Capacitor.Plugins;
        return plugins && plugins.AsbApp && typeof plugins.AsbApp.shareImage === 'function' ? plugins.AsbApp : null;
    };
    const phoneCanShare = () => {
        try {
            return !!(file && navigator.canShare && navigator.share && navigator.canShare({ files: [file] })
                && /Android|iPhone|iPad|iPod/i.test(navigator.userAgent));
        } catch (e) { return false; }
    };

    const addPreview = () => {
        const box = document.querySelector('#share-modal-overlay .share-modal');
        const head = box && box.querySelector('.share-modal-head');
        if (!head || !blob || box.querySelector('.share-card-preview')) return;
        const url = URL.createObjectURL(blob);
        const wrap = document.createElement('div');
        wrap.className = 'share-card-preview';
        const img = document.createElement('img');
        img.src = url;
        img.alt = title;
        img.width = W;
        img.height = H;
        const save = document.createElement('a');
        save.className = 'share-modal-copy share-card-download';
        save.href = url;
        save.download = `asbpub-${slug}.png`;
        save.innerHTML = '<svg viewBox="0 0 24 24" width="16" height="16" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M12 3v12M7 10l5 5 5-5M5 21h14"/></svg><span>بارگیری تصویر کارت</span>';
        wrap.append(img, save);
        head.after(wrap);
        box.classList.add('has-card-preview');
    };
    const start = () => prepare().then(addPreview);
    if ('requestIdleCallback' in window) window.requestIdleCallback(start, { timeout: 4000 });
    else setTimeout(start, 1500);

    shareButtons.forEach((btn) => {
        btn.addEventListener('click', async (e) => {
            const app = appPlugin();
            if (app && blob) {
                e.stopImmediatePropagation();
                try {
                    const data = await new Promise((res, rej) => {
                        const reader = new FileReader();
                        reader.onload = () => res(String(reader.result).split(',')[1] || '');
                        reader.onerror = () => rej(reader.error);
                        reader.readAsDataURL(blob);
                    });
                    await app.shareImage({ data, name: `asbpub-${slug}.png`, text: caption, title: 'نشر اسب' });
                } catch (err) {  }
                return;
            }
            if (phoneCanShare()) {
                e.stopImmediatePropagation();
                try {
                    await navigator.share({ files: [file], text: caption });
                } catch (err) {  }
            }
        }, true);
    });

    const sentence = encodeURIComponent(sentenceText);
    const url = encodeURIComponent(link);
    const tg = document.getElementById('share-tg');
    if (tg) tg.href = `https://t.me/share/url?url=${url}&text=${sentence}`;
    const x = document.getElementById('share-x');
    if (x) x.href = `https://twitter.com/intent/tweet?url=${url}&text=${sentence}`;
})();

(() => {
    const ua = navigator.userAgent || '';
    const inApp = ua.indexOf(' AsbApp/') !== -1;
    const isIOS = /iPhone|iPad|iPod/i.test(ua) || (/Macintosh/i.test(ua) && navigator.maxTouchPoints > 1);
    const isAndroid = /Android/i.test(ua);
    let standalone = false;
    try { standalone = window.matchMedia('(display-mode: standalone)').matches || navigator.standalone === true; } catch (e) { }
    const nothingToOffer = inApp || (standalone && !isAndroid);

    if (nothingToOffer) {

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

    const lead = (container, selector) => {
        if (!container) return;
        const mine = container.querySelector(`${selector}[data-platform="${platform}"]`);
        if (mine) container.prepend(mine);
    };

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

        if (fig.closest('[aria-hidden="true"]')) return;
        fig.setAttribute('role', 'button');
        fig.setAttribute('tabindex', '0');
        if (img.alt) fig.setAttribute('aria-label', img.alt);
        fig.addEventListener('keydown', (e) => {
            if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); open(); }
        });
    });
})();

(() => {
    const el = document.querySelector('[data-supporters-base]');
    if (!el) return;
    const base = Number(el.getAttribute('data-supporters-base')) || 0;
    const fa = (n) => String(n).replace(/\d/g, (d) => '۰۱۲۳۴۵۶۷۸۹'[d]);

    const show = (total) => {
        const shown = Number(el.getAttribute('data-supporters')) || 0;
        if (!(total > shown)) return;
        el.textContent = fa(total);
        el.setAttribute('data-supporters', String(total));
    };

    let tries = 0;
    const fromDatabase = async () => {
        const sb = window.asbSupabase;
        if (!sb || typeof sb.rpc !== 'function') {
            if (++tries < 4) setTimeout(fromDatabase, 3000);
            return;
        }
        try {
            const { data, error } = await sb.rpc('tip_supporter_count');
            if (error || typeof data !== 'number') return;
            show(base + Math.max(0, data));
        } catch (e) {  }
    };

    const ask = async () => {
        try {
            const res = await fetch('/api/supporters', { cache: 'no-store' });
            if (res.ok) {
                const { daramet, gateway } = await res.json();
                if (typeof daramet === 'number') {
                    show(daramet + (typeof gateway === 'number' ? gateway : 0));
                    return;
                }
            }
        } catch (e) {  }
        fromDatabase();
    };

    if ('requestIdleCallback' in window) window.requestIdleCallback(ask, { timeout: 4000 });
    else setTimeout(ask, 2500);
})();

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

        const tries = [path, path + '/'];
        for (const p of tries) {
            try {
                if (await caches.match(new URL(p, url.origin).href, { ignoreSearch: true })) return true;
            } catch (e) { return true;  }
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

            try { sessionStorage.setItem(NOTE_KEY, '1'); } catch (err) {  }
            const here = location.pathname.replace(/\/+$/, '') === '/library';
            location.href = '/library#books/downloads';
            if (here) showNote();
        });
    }, true);

    function showNote() {
        let pending = false;
        try { pending = sessionStorage.getItem(NOTE_KEY) === '1'; sessionStorage.removeItem(NOTE_KEY); } catch (err) {  }
        if (!pending) return;
        const say = () => { if (typeof window.asbToast === 'function') window.asbToast(NOTE, 6500); };
        setTimeout(say, 400);
    }
    if (location.pathname.replace(/\/+$/, '') === '/library') showNote();
})();

(() => {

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
                } catch (e) {  }
            }));

            let list = readList().filter((x) => x && x.url !== page);
            list.unshift({ url: page, covers, at: Date.now() });
            const gone = list.slice(MAX);
            list = list.slice(0, MAX);
            for (const old of gone) {
                try {
                    await cache.delete(location.origin + old.url, { ignoreSearch: true });
                    for (const u of old.covers || []) await cache.delete(u);
                } catch (e) {  }
            }
            try { localStorage.setItem(LIST_KEY, JSON.stringify(list)); } catch (e) {  }
        } catch (e) {  }
    };

    const later = () => {
        if ('requestIdleCallback' in window) window.requestIdleCallback(keep, { timeout: 5000 });
        else setTimeout(keep, 3000);
    };
    if (document.readyState === 'complete') later();
    else window.addEventListener('load', later, { once: true });
})();

});
