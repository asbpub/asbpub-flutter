// ==========================================================================
// 13. Unified Auth & Navigation System (OTP & Profile Check)
// ==========================================================================

window.asbSupabase = null;
let turnstileWidgetId = null;
let currentAuthEmail = '';
let currentAuthPhone = '';
let currentAuthPhoneRaw = '';
let authLibTries = 0;

const PHONE_LOGIN_ENABLED = window.ASB_PHONE_LOGIN === true;
const EMAIL_OTP_LENGTH = 6;

/* The owner's notice for the phone tab. */
const PHONE_TAB_NOTICE_TEXT = 'اگر پیش\u200cتر با ایمیل عضو شده\u200cاید، از بخش ایمیل وارد شوید. ورود با شماره\u200cی همراه، حساب کاربری مجزایی می\u200cسازد.';

/* The phone path's copy. The owner wrote every sentence; none of it reaches a
   reader while the flag is off. */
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

/* The phone tab's notice slot. The call site passes the owner's constant; an
   empty string keeps the element out of the layout. */
const paintPhoneNotice = (text, visible) => {
    const notice = document.getElementById('auth-phone-notice');
    if (!notice) return;
    const value = typeof text === 'string' ? text : '';
    notice.textContent = value;
    if (visible && value !== '') notice.classList.remove('hidden-element');
    else notice.classList.add('hidden-element');
};

/* One sentence for "the login library never arrived", shared by the early
   anchor handlers and the no-click retry ceiling. */
const SDK_FAILURE_MSG = 'ارتباط با سرور ورود برقرار نشد. وضعیت اینترنت یا فیلترشکن خود را بررسی و صفحه را تازه کنید.';
const SDK_FAILURE_GRACE_MS = 3000;

/* The two sentences the security check itself can show. The owner wrote
   them; the ZWNJ characters in "به‌دلیل" and "بیش‌تر" are part of the text. */
const SLOW_MSG = 'بررسی امنیتی به‌دلیل کندی اینترنت کمی بیش‌تر طول می‌کشد؛ لطفاً صبر کنید.';
const FAILED_MSG = 'بررسی امنیتی بارگذاری نشد. لطفاً اتصال اینترنت خود را بررسی و صفحه را تازه کنید.';

/* One timeline for the silent security check: a calm note at ten seconds,
   a give-up at forty-five. Both count from the start of the check, never
   from a render. */
const TURNSTILE_SLOW_WAIT_MS = 10000;
const TURNSTILE_FAIL_WAIT_MS = 45000;

/* --- The reader's last known identity ------------------------------------

   Supabase keeps its own session in localStorage, but the SDK has to load
   before it can be read -- and offline it often does not: the library comes
   from a CDN that the service worker only holds once a work has been
   downloaded. Even with the SDK in hand, a token that cannot be refreshed
   comes back from getSession() as "no session". The navigation read either
   as a signed-out reader, and the site spent the rest of the journey as a
   guest. This small copy is written whenever a real session is seen, so the
   page can still answer "you are signed in" with no network at all. */

const AUTH_CACHE_KEY = 'asb-cached-identity';
const PURGE_FLAG = 'asb_pending_purge';

/* --- A code that was sent, remembered across a close or a reload ----------

   The reader leaves the tab to fetch the code from an inbox and comes back to
   a box that has forgotten it. Only the target and the moment it was sent are
   kept -- never the code, never the captcha token -- and only for a short
   while. Storage can be missing or full, so every access is guarded: a
   failure simply means "nothing pending", and the box behaves as it did
   before this file had any memory at all. */
const PENDING_LOGIN_KEY = 'asb_pending_login';
const PENDING_LOGIN_TTL_MS = { email: 15 * 60 * 1000 };
if (PHONE_LOGIN_ENABLED) PENDING_LOGIN_TTL_MS.phone = PHONE_PENDING_TTL_MS;

const clearPendingLogin = () => {
    try { localStorage.removeItem(PENDING_LOGIN_KEY); } catch (e) { }
};

/* A state is valid only for a known channel, a non-empty target and an age
   inside that channel's window. Expired or malformed states are removed on
   sight: a stale record must not bring back a code step for a code that is
   long gone. A sentAt in the future means the clock moved, so it is expired
   too. */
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
    } catch (e) { /* a private window keeps no notes; the code step still shows */ }
};

const readCachedIdentity = () => {
    try {
        const raw = localStorage.getItem(AUTH_CACHE_KEY);
        if (!raw) return null;
        const parsed = JSON.parse(raw);
        return (parsed && parsed.user) ? parsed : null;
    } catch (e) { return null; }
};

/* Supabase's own key, for a browser that has not written the copy above yet
   -- an upgrade, or a session older than this file. A chunked key
   (`...-auth-token.0`) does not match and falls back to the copy. */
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
    } catch (e) { /* a private window keeps no notes; the session still works */ }
};

const forgetIdentity = () => {
    try { localStorage.removeItem(AUTH_CACHE_KEY); } catch (e) { }
};

/* Everything that makes this browser look signed in: the copy drawn before
   the SDK answers, the cached shelf, and Supabase's own token. Removed
   together so an offline sign-out cannot be undone by the next online boot. */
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

/* H-02: a signed-out device keeps nothing of that reader's library. The
   downloaded text, the cached pages and the per-reader snapshot all go --
   otherwise the next person to open the browser inherits a shelf, and the
   paid works on it, from somebody else. The promise is left on window so a
   sign-out that leaves the page can wait for it first.

   The flag marks the purge as unfinished until every store has answered.
   Offline sign-out cannot reach Supabase, so the SDK may never emit
   SIGNED_OUT; the explicit handler calls this directly, and a tab closed
   mid-purge finds the flag and finishes the job on the next boot. */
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

/* A purge interrupted by a closed tab leaves its flag behind. The identity,
   token and shelf snapshots go at once; the downloaded rows and cached pages
   wait for 15a to register window.asbOffline (it is concatenated after this
   file), then run once the document is ready. */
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

/* --- The device's push subscription --------------------------------------

   An FCM token belongs to this browser, not to the session: the row keyed by
   it has to be handed back when the reader leaves, or the next person to sign
   in here inherits their notifications. The bearer is kept while the session
   is alive because the SDK drops it before SIGNED_OUT arrives, and the request
   is bounded because leaving must never wait on the network. */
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

/* Firebase hands out a new token when the browser renews the push
   subscription underneath it, and the server only hears of it when a page
   asks. Until now only the profile switch asked, so a renewed token went
   unregistered, the old one died, and the reader silently stopped getting
   notifications. Once a day, for a reader who turned notifications on in
   this browser, the token is asked again and a changed one replaces the
   old row on the server.
   The config is the profile page's own (profile_template.html). */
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
        /* Renewed, never created: the server swaps the token only on a row
           this reader still owns, so a switch turned off, or another account
           on this browser, is never turned back on from here. */
        const res = await fetch('/api/push/renew', {
            method: 'POST',
            headers: { 'Content-Type': 'application/json', 'Authorization': 'Bearer ' + bearer },
            body: JSON.stringify({ old_token: stored, new_token: token })
        });
        const answer = res.ok ? await res.json().catch(() => null) : null;
        if (answer && answer.renewed) rememberPushDeviceToken(token);
    } catch (e) { /* a missed renewal is tried again tomorrow */ }
};

/* Firebase lives on the profile page, which lends the token when this browser
   has never cached one. A getter that cannot answer rejects into the release's
   own handler below, which is the one place that absorbs a failed leave. */
const devicePushToken = async () => {
    const cached = readPushDeviceToken();
    if (cached) return cached;
    if (typeof window.asbPushDeviceToken !== 'function') return null;
    return window.asbPushDeviceToken();
};

const sendDevicePushRelease = async (bearer, signal) => {
    // The Android app has no browser Notification; its token is the app's own.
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

/* One release per sign-in. The profile button awaits this and the SDK then
   emits SIGNED_OUT through the same module; the second call is a no-op. */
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

/* Supabase auth errors carry a machine-readable shape -- a name, an HTTP
   status and usually a code. Reading those first keeps the message choice
   stable when an English sentence changes; the wording checks built into
   the helpers below it are only the last resort. */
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

/* --- Auth requests stop waiting ------------------------------------------
   A refresh begun on a dead network used to sit on the browser's own
   timeout, which can run to minutes; the sign-in box and the first session
   answer waited with it. Every /auth/v1/ request carries a deadline of its
   own now, and the number belongs to the purpose. The two the reader is
   actively waiting on get the generous windows: a one-time code on a slow
   mobile connection can take far longer than a background renewal, and
   asking again is not free. A refresh gets half those windows: the SDK
   retries that one itself with backoff and its own 30 s budget bounds the
   chain (vendor/supabase-js-2.118.0.min.js:17), so a shorter attempt does
   not shorten the wait -- it only fails a renewal that would have landed
   on a slow connection. AbortController + setTimeout rather
   than AbortSignal.timeout: the latter is missing from older Android
   browsers and from Safari before 16.1. A signal the SDK passed is
   forwarded, so its own cancellation still wins; every other request goes
   through untouched. */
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

/* Painted before the SDK is even asked for. A page whose script never
   arrives must not spend twenty seconds -- or the whole visit -- looking
   like it forgot who the reader is. */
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

/* The anchors have to answer before the SDK does. Without this, a reader
   whose login library is late taps the header button and watches the page
   do nothing at all until the twenty-second ceiling. The handler below
   opens the box at once and admits the failure after three seconds. */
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
    /* paintCachedMemberUI points a signed-in reader's anchor at /profile;
       only the guest's #login anchor may open the box. */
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

    /* Offline, the CDN copy of the SDK is only there if a work was downloaded
       in this browser. Greet the reader from the cached identity until a real
       answer arrives, rather than wearing a guest's face while waiting. */
    if (navigator.onLine === false && authLibTries === 0) paintCachedMemberUI();

    /* This used to retry every tenth of a second for ever. When the Supabase
       library does not arrive -- a filtered connection, a bad night for the
       CDN -- the sign-in box opened, did nothing, and said nothing, while the
       page quietly ran a timer until it was closed. Twenty seconds is long
       enough for a slow connection and short enough to admit defeat. */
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

    /* A cached identity is the honest face until getSession answers, so a
       signed-in reader is not made to wait for the network to look signed in. */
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

    /* Two lines per tab: the label, then a smaller hint under it. The footer
       markup stays empty; only the flag-on path writes this text. */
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

    /* The one sentence the code step shows. The send path and the restore
       path both build it here, so a reopened box says exactly what a fresh
       send says. The phone template's {phone} marks where the recognisable
       local number sits; a missing token still ends with the number. <bdi>
       keeps a latin address from flipping the Persian sentence around it. */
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

    /* The grid clears itself, and takes the focus when it is on screen;
       without a grid the hidden input is the one to focus. */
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

    /* The owner's countdown sentence places {seconds} wherever it reads best;
       a missing token still ends with the number. */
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

    /* Rebuilds the code step from a saved state, without touching storage.
       The address is put back in the email field too, so "change email"
       lands on a filled field rather than an empty one. */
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

    /* A caller's title still applies; its description is skipped while the
       code step is up, because that step's own sentence carries the fact. */
    const setAuthCopy = (title, desc) => {
        if (title) {
            const modalTitle = document.getElementById('auth-modal-title');
            if (modalTitle) modalTitle.innerText = title;
        }
        const codeStepShown = otpForm && !otpForm.classList.contains('hidden-element');
        if (desc && !codeStepShown && modalDesc) modalDesc.innerText = desc;
    };

    /* --- The security check -------------------------------------------------

       Three things were wrong here and each one produced the same complaint:
       press send, get told to tick a box that does not exist.

       One, this check has no box to tick. It is the kind that solves itself in
       a second or two and shows a green tick when it is done. The old message
       described a different kind of check altogether.

       Two, the check was only started when the sign-in box opened, so anyone
       who types faster than it solves arrived at send with nothing in hand. It
       starts as soon as the page loads now, and by the time the box opens the
       answer is usually already waiting.

       Three, and this is the one that made it feel broken: the old code threw
       the check away after every attempt, successful or not. A token one second
       from arriving was discarded and the clock restarted, so pressing again
       straight away failed again, and again. The check is reset now only when
       its answer has actually been spent. */
    let turnstileToken = '';
    let turnstileGaveUp = false;
    let turnstileSlowReached = false;
    let turnstileInteracting = false;
    let turnstileSlowTimer = null;
    let turnstileFailTimer = null;
    let sendingCode = false;
    /* One code, one request. The OTP grid submits by itself when the last
       digit lands, and the reader may press the button or Enter a moment
       later; the same code sent twice spends the one-time token on the
       first call and turns the second into "invalid or expired". */
    let verifyingCode = false;
    /* Whether the line on screen is the one this dialog wrote for an
       incomplete code. Only that line is the grid's to retract -- an answer
       that came back from the server stays until the reader sends again. */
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

    /* One timeline, one pair of timers: ten seconds is only a note, forty-five
       is the give-up. The pair is never restarted by a render, and an error or
       timeout callback cannot postpone a pair that is already running. */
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

    /* The whole message policy in one place. It is a function of the state,
       not of which timer happened to fire: ours are the only two sentences it
       may touch, and only while the email step is the visible one. */
    const paintTurnstileNotice = () => {
        if (!statusMsg || !modalOverlay || !modalOverlay.classList.contains('active')) return;
        /* The email step is the only place these sentences belong. */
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
                try { turnstile.reset(turnstileWidgetId); } catch (e) { /* widget gone */ }
                restartTurnstileCheck();
                paintTurnstileNotice();
            },
            'error-callback': () => {
                turnstileToken = '';
                turnstileInteracting = false;
                paintSubmitButton();
                try { turnstile.reset(turnstileWidgetId); } catch (e) { /* widget gone */ }
                armTurnstileCheck();
                paintTurnstileNotice();
            },
            'timeout-callback': () => {
                turnstileToken = '';
                turnstileInteracting = false;
                paintSubmitButton();
                try { turnstile.reset(turnstileWidgetId); } catch (e) { /* widget gone */ }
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
        /* The pair of timers owns the slow note and the give-up; this poll
           only stops at the same forty-five seconds. */
        if (turnstileWaits > 450) return;
        setTimeout(waitForTurnstile, 100);
    };

    /* Cloudflare's check is fetched by this file, not by a tag in every page:
       it weighed a third of the home page, a reader who is already signed in
       never needs it, and a search engine timing the page should not wait for
       it. A signed-out reader gets it once the page has finished loading, so
       it is still ready long before the box is opened; opening the box fetches
       it at once if it has not come yet. */
    let turnstileRequested = false;
    const loadTurnstile = () => {
        if (turnstileRequested || typeof turnstile !== 'undefined') return;
        if (!document.head && !document.documentElement) return;
        turnstileRequested = true;
        const s = document.createElement('script');
        s.src = 'https://challenges.cloudflare.com/turnstile/v0/api.js?render=explicit';
        s.async = true;
        s.onload = () => {
            /* Arriving after the timers gave up (a box opened late): start the
               check afresh rather than leave the button refusing. */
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
        /* A body-level inline overflow no longer holds the page: since html
           carries overflow rules of its own, the scrollbar the reader moves
           belongs to the root element. The shared lock class lifts onto html
           through :has() (21-reader-annotations.css), which is what actually
           stills the page -- the same mechanism the payment modal uses. */
        document.body.classList.add('asb-modal-lock');
        /* A saved code step outranks the email form: the reader came back
           from an inbox, and the box must be ready for the code. The state is
           read after the box is visible so the grid's clear can focus it. */
        const pending = readPendingLogin();
        if (pending) {
            showCodeStep(pending);
        } else {
            setTimeout(() => { if (emailInput) emailInput.focus(); }, 100);
        }
        /* A box that gave up and was closed deserves a fresh attempt; one that
           is still open must not reset itself on every call. */
        if (!wasActive && turnstileGaveUp && !turnstileToken
            && typeof turnstile !== 'undefined' && turnstileWidgetId !== null) {
            try { turnstile.reset(turnstileWidgetId); } catch (e) { /* widget gone */ }
            restartTurnstileCheck();
        }
        renderTurnstile();
        paintSubmitButton();
        /* Opening wipes the status area; the flags put our sentence back. A
           pair that is already running is never restarted by an open. */
        armTurnstileCheck();
        paintTurnstileNotice();
    };

    window.asbOpenLoginModal = openLoginModal;
    /* A shareable door. https://www.asbpub.ir/#login -- on any page, not
just the home page -- opens the sign-in box, so an invitation sent in
a message can land the reader straight on it.

Two manners are observed. A member who is already signed in is not
shown a sign-in box, and the fragment is dropped from the address
afterwards: left in place it would reopen the box on every reload,
and a bookmark of that address would be permanently stuck on it. */
    const openLoginFromHash = async () => {
        if (window.location.hash !== '#login') return;
        history.replaceState(null, '',
            window.location.pathname + window.location.search);
        /* Offline there is no door to open: no code can be sent, and the
           cached identity already says who the reader is. */
        if (navigator.onLine === false && cachedSession()) return;
        try {
            const { data } = await window.asbSupabase.auth.getSession();
            if (data && data.session) return;
        } catch (e) {
            /* A network failure says nothing about the session; the box would
               only ask for a code that cannot arrive. */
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
        /* Closing does not stop the check or its clock; only an interactive
           challenge pauses it. A later open repaints from the flags. */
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

    /* One public handle for every feature that meets a signed-out reader
       mid-action -- the comment form, for one. It opens the box the same
       complete way (forms reset, Turnstile rendered, focus placed, the
       page held still) and lets the caller put its own title and
       description on the moment. */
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

    /* The reader listens for real identity changes only. Token refreshes,
       tab focus and a repeated INITIAL_SESSION for the same reader used to
       trigger a cloud pull and a repaint through this event. */
    let lastAuthUserId;
    const updateUIRole = (session, event) => {
        /* Normal wiring owns the anchors from here on; the early guest
           handler must not survive alongside it. */
        eachEarlyAuthAnchor((anchor) => anchor.removeEventListener('click', earlyGuestClick));
        /* A failed check is not a sign-out. Offline, getSession() answers
           "none" because it cannot reach the server, and the old code painted
           the guest's face over a signed-in reader. The last identity this
           browser saw is the honest answer until a real sign-out says
           otherwise. */
        if (!session && navigator.onLine === false && event !== 'SIGNED_OUT') session = cachedSession();
        if (event === 'SIGNED_OUT') {
            releaseDevicePush();
            forgetIdentity();
            purgeDeviceLibrary();
        }

        if (session) {
            /* Only a real sign-in arms the release: a token refresh landing
               between the button's release and SIGNED_OUT must not send it
               twice, and an offline fallback carries no bearer to spend. */
            if (session.access_token && (event === 'SIGNED_IN' || event === 'INITIAL_SESSION')) {
                pushReleaseBearer = session.access_token;
                pushReleaseSent = false;
                const renewBearer = session.access_token;
                setTimeout(() => refreshPushToken(renewBearer), 5000);
            }
            rememberIdentity(session);
            clearPendingLogin();
            /* A box this module opened by itself for a pending code must not
               stay open over a reader the session just claimed. A manual open
               keeps its own lifecycle -- the success note closes that one. */
            if (autoOpenedPending) closeLoginModal();
            document.body.classList.add('user-is-logged-in');
            guardLibraryLinks(true);
            // Reading preferences saved on another device are adopted here,
            // but only for values this browser has never set for itself.
            if (window.asbReadingPrefs) window.asbReadingPrefs.pull();
            // So does the day or night theme the reader chose elsewhere.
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

    /* The guest controls must answer before the session does. A reader with
       a cached identity already points at /profile; everyone else can open
       the login box now. updateUIRole() re-wires all three from its answer. */
    if (!cachedSession()) {
        if (desktopAuthBtn) desktopAuthBtn.addEventListener('click', openLoginModal);
        if (mobileAuthBtn) mobileAuthBtn.addEventListener('click', openLoginModal);
        if (mobileLibBtn) mobileLibBtn.addEventListener('click', interceptLibAccess);
    }

    /* The early anchor opened this box before the SDK arrived. Finish the
       same steps openLoginModal() runs, but keep whatever the reader typed. */
    if (modalOverlay && modalOverlay.classList.contains('active')) {
        const pending = readPendingLogin();
        if (pending) showCodeStep(pending);
        loadTurnstile();
        renderTurnstile();
        paintSubmitButton();
        armTurnstileCheck();
        paintTurnstileNotice();
    }

    /* --- Returning from the inbox ------------------------------------------

       A reload, a back-forward return or a switch back to this tab must not
       drop the reader at the email form while a code they already asked for
       is still valid. The box reopens at the code step by itself -- never
       over another open modal (the site-wide lock says one is up), never
       for a signed-in reader, and never while it is already open. */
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

    // Step 1: Request OTP

    /* The browser's own validation bubble is a grey system box in whatever
       language the phone is set to, dropped into the middle of a Persian page.
       Both forms are checked below instead, in our words, in our message line. */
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
            /* Accounts open only from known mail providers (the database
               refuses the rest, migration 49); saying so here spares the
               reader a code that would never come. */
            if (typeof window.asbEmailAllowed === 'function' && !window.asbEmailAllowed(email)) {
                statusMsg.classList.add('error');
                statusMsg.innerText = 'لطفاً از ایمیل معتبر استفاده کنید.';
                emailInput.focus();
                return;
            }

            /* A code already on its way to this address outranks a new
               request: inside the pending window a second send would meet
               the server's rate limit, and the reader only wants the code
               step back. Email has no resend countdown; the pending window
               itself is the timer. */
            const pending = readPendingLogin();
            if (pending && pending.channel === 'email'
                && pending.target.toLowerCase() === email.toLowerCase()) {
                showCodeStep(pending);
                return;
            }

            sendingCode = true;
            emailSubmitBtn.disabled = true;
            emailSubmitBtn.innerText = 'در حال ارسال...';

            /* Only a token actually handed to Supabase counts as spent, and only
               a spent token is thrown away. */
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

                /* Written before the step is shown: closing, reloading or
                   restoring all read this one record. */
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
                /* A token may be used once. If this attempt spent one, ask for a
                   fresh one; if it did not, the one still in hand is good. */
                if (tokenSpent) {
                    turnstileToken = '';
                    if (typeof turnstile !== 'undefined' && turnstileWidgetId !== null) {
                        try { turnstile.reset(turnstileWidgetId); } catch (e) { /* widget gone */ }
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

            /* Same number, code still fresh: show the code step with the
               remaining resend cooldown instead of spending another send. */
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
                        try { turnstile.reset(turnstileWidgetId); } catch (e) { /* widget gone */ }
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
                        try { turnstile.reset(turnstileWidgetId); } catch (e) { /* widget gone */ }
                    }
                }
                paintResendButton();
            }
        });
    }

    // Step 2: Verify OTP
    if (otpForm) {
        otpForm.addEventListener('submit', async (e) => {
            e.preventDefault();
            if (verifyingCode) return;
            const isPhone = activeChannel === 'phone';
            const expectedLength = isPhone ? PHONE_OTP_LENGTH : EMAIL_OTP_LENGTH;
            if (otpGrid) otpGrid.dispatchEvent(new Event('otp:sync'));
            const token = otpInput.value.trim();
            /* This used to return in silence: no message, no highlight, not even
               a flicker on the button. Anyone who mistyped one digit read that
               as a broken site. */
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
                    /* A plain else. This used to be `else if (!errMsg)`, which
                       fires only on an EMPTY message -- so any other English
                       sentence from Supabase went straight onto the screen, in
                       English, in the middle of a Persian dialog. */
                    errMsg = 'بررسی کد با خطا مواجه شد. لطفاً دوباره تلاش کنید.';
                }

                statusMsg.innerText = errMsg;
            } finally {
                verifyingCode = false;
                otpSubmitBtn.disabled = false;
                otpSubmitBtn.innerText = 'تأیید و ورود';
            }
        });

        /* The reader who completes the boxes has answered the complaint, so
           the complaint has to leave. Without this, a correct code sits
           under «تمام خانه‌ها را پُر کنید» and reads as a broken site. */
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
                /* The entry step is back: its security check gets its own
                   full timeline, not the spent one from before the code. */
                restartTurnstileCheck();
                paintTurnstileNotice();
            });
        }
    }

    /* The listener comes first: an auth-state change that lands while the
       first getSession() is still on the wire must still reach the UI. */
    window.asbSupabase.auth.onAuthStateChange((event, session) => {
        updateUIRole(session, event);
    });

    const syncInitialSession = async () => {
        try {
            const { data: { session } } = await window.asbSupabase.auth.getSession();
            updateUIRole(session, 'INITIAL_SESSION');
        } catch (err) {
            console.error("Auth Init Error:", err);
            /* Only an answer from the server may turn a reader into a guest. A
               call that died on the network proves nothing about their session. */
            if (authFetchFailed(err)) updateUIRole(cachedSession(), 'OFFLINE_FALLBACK');
            else updateUIRole(null);
        }
    };

    /* Deliberately not awaited: the page must not wait for a session answer. */
    syncInitialSession();
};

resumePendingPurge();
initAuthSystem();
