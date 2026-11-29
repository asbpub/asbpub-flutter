    // ==========================================================================
    // 25. Creators Carousel
    // ==========================================================================
    const creatorsRow = document.querySelector('.creators-row');
    if (creatorsRow) {
        const chips = Array.from(creatorsRow.querySelectorAll('.creator-chip'));
        const n = chips.length;
        if (n > 1) {
            let idx = 0;
            let timer = null;
            const place = () => {
                chips.forEach((chip, i) => {
                    let d = i - idx;
                    if (d > n / 2) d -= n;
                    if (d < -n / 2) d += n;
                    chip.style.setProperty('--lane', d);
                    chip.classList.toggle('is-center', d === 0);
                    chip.classList.toggle('is-out', Math.abs(d) > 1);
                });
            };
            /* Someone who asked their system for less movement still sees
               the faces take turns, but without the slide: the CSS fades the
               strip out (.is-swapping), the faces swap, and it fades back. */
            const reduced = window.matchMedia('(prefers-reduced-motion: reduce)');
            const next = () => {
                if (!reduced.matches) { idx = (idx + 1) % n; place(); return; }
                creatorsRow.classList.add('is-swapping');
                setTimeout(() => {
                    idx = (idx + 1) % n;
                    place();
                    creatorsRow.classList.remove('is-swapping');
                }, 450);
            };
            const start = () => {
                clearInterval(timer);
                timer = setInterval(next, 3500);
            };
            const stop = () => clearInterval(timer);

            place();
            start();
            creatorsRow.addEventListener('mouseenter', stop);
            creatorsRow.addEventListener('mouseleave', start);
            creatorsRow.addEventListener('focusin', stop);
            creatorsRow.addEventListener('focusout', start);
        }
    }
