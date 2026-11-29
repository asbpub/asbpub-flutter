// ==========================================================================
// 43. The creator portfolio: role tabs and one fold
// ==========================================================================
// A profile with thirty-one works used to lay all of them out at once, in four
// stacked sections, so the page had to be scrolled twice before it said
// anything. The build has already merged the crafts into one grid and written
// the counts onto the tab bar; what is left is the two things only a browser
// can do -- answer a tap without reloading the page, and keep the first screen
// short by folding the long tail behind one button.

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

    /* Every paint starts by hiding the whole grid and shows the cards that
       survive the current filter and the fold. The reveal animation is a class
       that has been taken off every card a moment earlier, so putting it back
       is enough to run it again -- no forced reflow, and `backwards` in the
       keyframe leaves the finished card wearing its own styles, which keeps the
       hover lift working. */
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
        // The cards hide the craft they are already filtered by; the section
        // says which tab is standing, and the stylesheet does the rest.
        section.dataset.cpActive = role;
    };

    /* Closing the fold is the one direction that takes content away, so the
       cards fade out first and the grid is repainted once they are gone. The
       scroll keeps the button at the fold in sight while the page shortens. */
    const collapse = () => {
        const extra = matching().slice(cap);
        if (!extra.length) return paint();

        const finish = () => {
            extra.forEach((card) => card.classList.remove('is-cp-collapsing'));
            if (unfolded) return;
            paint();
            // Below the sticky header, never under it (01c).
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
