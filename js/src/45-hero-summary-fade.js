// ==========================================================================
// 45. The home hero's summary fade, only where text is actually cut
// ==========================================================================
// The hero summary is cut to three lines with a fade at the bottom. On a
// wide screen most summaries fit whole, and the fade still dimmed their last
// line. Each summary that fits gets .is-whole and loses the fade. A summary
// that cannot be measured (a slide not laid out yet) keeps the fade -- the
// safe side.

(() => {
    const summaries = Array.from(document.querySelectorAll('.hero-summary'));
    if (!summaries.length) return;

    const mark = () => {
        summaries.forEach((el) => {
            if (!el.clientHeight) return;
            el.classList.toggle('is-whole', el.scrollHeight <= el.clientHeight + 1);
        });
    };

    let queued = false;
    const schedule = () => {
        if (queued) return;
        queued = true;
        requestAnimationFrame(() => {
            queued = false;
            mark();
        });
    };

    mark();
    window.addEventListener('resize', schedule, { passive: true });
    // A slide that comes into view is measured then, once it has a size.
    if ('IntersectionObserver' in window) {
        const io = new IntersectionObserver((entries) => {
            if (entries.some((e) => e.isIntersecting)) schedule();
        });
        summaries.forEach((el) => io.observe(el));
    }
    // Webfonts change line breaks once they arrive.
    if (document.fonts && document.fonts.ready) document.fonts.ready.then(schedule);
})();
