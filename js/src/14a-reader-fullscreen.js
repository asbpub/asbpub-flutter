// ==========================================================================
// 14a. Full screen, when the reader asks for it
//
// A page of a book should be a page of a book. The clock, the battery and the
// signal bars belong to the phone, not to the story -- but taking them away is
// a thing a reader may want and a thing a page may not assume.
//
// This used to be automatic: entering the reader filled the screen, leaving it
// gave the screen back. Two costs came with that. On a desktop browser Chrome
// posts its own "to exit full screen, press Esc" notice on every entry, and it
// cannot be turned off by a page -- it is the browser's guarantee that a site
// cannot impersonate the system -- so the reader was told how to leave a screen
// they had never asked to enter. And on a phone the browser chrome that
// disappears is the only thing telling the reader where they are: a site that
// takes it quietly looks like a crash.
//
// So the screen is now a choice, made with the «تمام‌صفحه» button beside the
// gear, and reading mode is simply the overlay in the normal viewport. What is
// left for this file is the two things that still have to follow: giving the
// screen back when the reader leaves the reader -- a site must not sit full
// screen with no reader in it -- and repainting the button whenever the screen
// changes for a reason that is not ours, which is most often Esc.
//
// Where it does nothing at all: iPhone Safari has no Fullscreen API on the
// phone, and a browser may refuse the request outright. There the button is
// never shown, because a button that cannot answer is worse than no button.
// ==========================================================================

(() => {
    const root = document.documentElement;
    const wrapper = document.getElementById('ereader-fullscreen-wrapper');
    const btn = document.getElementById('ereader-fullscreen-btn');
    if (!wrapper || !btn) return;

    /* In the Android app (asb-android) the browser's Fullscreen API has
       nowhere to go: the app's WebView is not handed a full-screen view, so
       the button pressed and nothing happened. There the reader does what
       reading apps do -- the page has the whole screen from the moment the
       reader opens, the phone's bars return when it closes -- and the app
       itself hides the bars. The button stays hidden: there is nothing to
       ask for. */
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
        /* The phone's bars wear the reader's own paper -- white, sepia or
           night -- while it is open, and the site's colours again when it
           closes. Only apps from 0.5 on can do this (setBarColor). */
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
        // Leaving the page from inside the reader must not leave the next
        // page without the phone's bars.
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

    /* One button, two faces. The icon and the word both say what the next press
       does, so the class only ever carries the state the screen is in. */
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
            /* navigationUI:'hide' asks Android for the bottom bar as well. It is
               a request, not a command; a phone that keeps its bar simply keeps
               it and nothing else changes. */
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
        /* The bar is outside the text, so a press here is not a tap on the page
           and must not toggle the chrome with it. */
        e.stopPropagation();
        /* Asked for here and now: a full-screen request made after an await is
           made outside the reader's own gesture and the browser refuses it. */
        if (isFull()) leaveFull();
        else goFull();
        paint();
    });

    /* The reader closing is the one thing that still has to take the screen
       back, because a site left full screen with no reader in it has no way
       out but Esc. */
    new MutationObserver(() => {
        if (!document.body.classList.contains('reading-mode-active') && isFull()) leaveFull();
    }).observe(document.body, { attributes: true, attributeFilter: ['class'] });

    /* The screen also changes without us: Esc, the system back gesture, a call
       arriving. The button is told, and the toolbar is brought out to match, so
       the reader is never left in a room whose door has quietly changed shape --
       and never left with the gear hidden behind a chrome they can no longer
       reach. */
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
