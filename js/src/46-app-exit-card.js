// ==========================================================================
// 46. The Android app's exit card
// ==========================================================================
// In the Android app (asb-android) the phone's back button walks back through
// the pages read. On the first page there is nothing left behind it, and a
// press used to close the app outright -- easy to do by accident, mid-thought.
// There a quiet card rises from the bottom and asks first. A second press of
// back, a tap outside the card or «خیر» lets it go; «بله» closes the app.
//
// Only the app has window.Capacitor; in a browser this file does nothing.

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
        // Two frames, so the rise is animated from the closed position.
        requestAnimationFrame(() => requestAnimationFrame(() => {
            if (!card) return;
            card.classList.add('is-open');
            card.querySelector('.app-exit-no').focus({ preventScroll: true });
        }));
    };

    // Registering this listener takes back over from the app's own default,
    // so every press is decided here.
    App.addListener('backButton', (event) => {
        if (card) { close(); return; }
        /* A site dialog that is open (they all hold asb-modal-lock) is closed
           first, the way Escape closes it. */
        if (document.body.classList.contains('asb-modal-lock')) {
            document.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', bubbles: true }));
            if (!document.body.classList.contains('asb-modal-lock')) return;
        }
        if (event && event.canGoBack) { window.history.back(); return; }
        open();
    });
})();
