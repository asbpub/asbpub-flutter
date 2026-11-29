// ==========================================================================
// 43b. The creators directory: one craft at a time
// ==========================================================================
// «همه» shows the two groups, the press's own people and then the writers.
// «نویسنده» or «مترجم» shows only the people with that craft, as one list:
// the group headings step aside, since a writer who also translates sits in
// the first group. The chips are hidden in the markup and appear only here,
// so a page without the script never shows buttons that do nothing.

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
