// ==========================================================================
// 16b. The tier chooser behind the work page's «خرید نسخه‌ی کامل»
//
// The paywall inside the reader lets the reader pick between the base price
// and the special-support price. The button on the work page used to proxy
// straight into the paywall's hidden buy button, so the purchase always left
// with whatever card the paywall had lit at load: the base one. This module
// asks the same question outside the reader.
//
// It asks it with the paywall's own markup. The cards and the support note
// are copied out of #paywall-overlay when the chooser opens -- prices, lane
// labels and the explanation all come from that one source, and nothing is
// retyped here. The chosen card is then lit in the paywall's own group and
// the paywall's own button is pressed, so the gateway, the manual fallback,
// PayPal and the sign-in detour are the flows they already were.
//
// A work with a single price renders no chooser, and this file leaves the
// page's proxy untouched.
// ==========================================================================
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

    /* The one card the paywall lights when nothing has been touched. */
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
        /* A fresh copy on every open: the paywall may have been used in the
           reader since the last time, and its lit card must not decide what
           this separate question starts on. */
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

    /* 29-pre-launch-countdown.js turns every [data-pl-buy] press into a press
       of the real buy button, which is the jump this chooser exists to stop.
       This listener is registered before that module runs, so the press ends
       here. */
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
