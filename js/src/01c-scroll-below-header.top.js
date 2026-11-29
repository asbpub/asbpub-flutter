// ==========================================================================
// 01c. Scroll an element to just below the sticky header
// ==========================================================================
// Every fold that closes («نمایش کم‌تر») shortens the page under the reader.
// scrollIntoView() puts the element at the very top of the window -- under
// the sticky header, which then hides the button that was just pressed, so
// the next tap lands on the logo or the search. The header's height differs
// on phone and desk and changes as it hides and shows, so it is measured at
// the moment of the call. Global, because the library page's inline script
// uses it too.

window.asbScrollBelowHeader = (el) => {
    if (!el) return;
    const header = document.getElementById('mainHeader');
    // The full height, even when the header has slid away: it slides back
    // as soon as the page scrolls up, which is exactly what this scroll does.
    const cover = header ? header.offsetHeight : 0;
    const top = el.getBoundingClientRect().top;
    // Already in view below the header: leave the page where it is.
    if (top >= cover + 8 && top < window.innerHeight - 48) return;
    const reduced = window.matchMedia('(prefers-reduced-motion: reduce)').matches;
    window.scrollTo({
        top: Math.max(0, window.scrollY + top - cover - 12),
        behavior: reduced ? 'auto' : 'smooth',
    });
};
