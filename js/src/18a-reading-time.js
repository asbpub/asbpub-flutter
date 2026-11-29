// ==========================================================================
// 18a. Reading time per day
// ==========================================================================
// Counts the minutes a signed-in reader actually spends on a work's text and
// adds them to public.reading_days (migration 51) through add_reading_seconds.
// "Actually" means: the tab is visible, the text is on screen, and the reader
// has scrolled, tapped or pressed a key within the last two minutes. A page
// left open on the desk stops counting.
//
// The day is the reader's day in Tehran, the calendar the site speaks.

(() => {
    const body = document.querySelector('.story-body');
    if (!body) return;

    let slug = window.location.pathname.replace(/^\/|\/$/g, '').split('/').pop();
    if (!slug || slug === 'home') return;

    const TICK = 15;          // seconds between looks
    const IDLE = 120 * 1000;  // no input for this long = not reading
    const FLUSH = 60 * 1000;  // send what was counted at most once a minute

    const tehranDay = new Intl.DateTimeFormat('en-CA', { timeZone: 'Asia/Tehran', year: 'numeric', month: '2-digit', day: '2-digit' });
    const today = () => tehranDay.format(new Date());

    let lastInput = Date.now();
    const touched = () => { lastInput = Date.now(); };
    ['scroll', 'wheel', 'keydown', 'pointerdown', 'touchstart'].forEach((type) => {
        window.addEventListener(type, touched, { passive: true, capture: true });
    });

    /* The text, wherever it is shown: the fluid reader when it is open,
       the page otherwise. */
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
            if (!ok && day === pendingDay) pending += seconds; /* try again next time */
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

    /* The tracker (18) calls this the moment a work is first finished. */
    window.asbReadingTime = {
        finished: () => send(0, true, today())
    };
})();
