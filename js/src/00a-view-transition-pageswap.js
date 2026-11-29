// ==========================================================================
// 00a. Cross-document view transitions: handle an expected abort
//
// The stylesheet opts every page into cross-document transitions. Chrome can
// abort one and reject its promises, and an unheld rejection reaches the
// console as an uncaught InvalidStateError. Whenever a ViewTransition is
// exposed, mark all three promises handled: pageswap on the outgoing page,
// pagereveal on the incoming one. A transition that actually runs is
// untouched.
//
// Destinations that opt out with "navigation: none" abort the outgoing
// transition on arrival:
//   /main/gift        templates/gift_template.html
//   /library?gift=…   templates/library_template.html
//   /payment-return   payment-return.html
// The reduced-motion rule in css/src/02-foundation.css is not URL-based; in
// that mode no transition starts, so there is nothing to skip. When the
// destination is one of the three, skip the transition during pageswap so
// the abort never happens.
// ==========================================================================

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
        /* The Android app's WebView ends every page-to-page transition with
           one bad frame: the header vanishes and the page jumps up under it.
           A plain page change, the new page simply replacing the old, reads
           smoother there, so the app skips the transition altogether. */
        const inApp = typeof navigator !== 'undefined' && String(navigator.userAgent || '').indexOf(' AsbApp/') !== -1;
        if (!inApp && !optsOut(destination)) return;
        if (typeof transition.skipTransition !== 'function') return;
        try {
            transition.skipTransition();
        } catch (error) {
            /* Older engines may refuse to skip; the promise handlers above
               still keep the abort out of the console. */
        }
    };

    window.addEventListener('pageswap', handleTransition);
    window.addEventListener('pagereveal', handleTransition);
})();
