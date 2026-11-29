// ==========================================================================
// 43a. The creator biography: a six-line fold on a phone
// ==========================================================================
// The hero card gives the biography the room it deserves on a desk, but a
// phone should not spend three screens on it before the works begin. Six
// lines, a real button, and the aria-expanded contract the rest of the site
// already follows. The fold is a phone-only affordance: on wider screens the
// whole text stays open and the button stays out of the page.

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
        /* scrollHeight stays the full text whether the fold is closed or
           open, so the same measure survives a resize in either direction. */
        const overflowing = phone.matches && lineHeight > 0 &&
            bio.scrollHeight > lineHeight * LINES + 1;

        if (!overflowing) expanded = false;
        /* The open height is written while the clamp still holds the start
           value. Removing the class first would take max-height through `none`
           in the same style pass, and a transition has no length to leave from. */
        if (overflowing && expanded) {
            bio.style.maxHeight = `${bio.scrollHeight}px`;
            bio.classList.remove('is-clamped');
        } else {
            bio.classList.toggle('is-clamped', overflowing);
            bio.style.maxHeight = '';
        }

        toggle.hidden = !overflowing;
        // The words are on the button now, the same for eyes and ears.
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

    /* A swapped-in webfont re-wraps the text, so the line count that decided
       the fold has to be measured again once the real face is on the page. */
    if (document.fonts && document.fonts.ready) {
        document.fonts.ready.then(schedule);
    }
    window.addEventListener('load', schedule);

    paint();
})();
