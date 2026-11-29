    // ==========================================================================
    // 44. The account shelf's clock
    //
    // The shelf in newshelf.html draws the readout; this makes it live: the
    // current hour and minute in Persian digits, a colon that blinks on the
    // second, and the bar under the glass that fills with the minute. Only
    // the account page carries the markup, so every other page leaves after
    // the first query.
    // ==========================================================================
    (() => {
        const cells = ['h1', 'h2', 'm1', 'm2'].map((id) => document.getElementById(id));
        const colon = document.getElementById('cc');
        const bar = document.getElementById('sb');
        if (cells.some((cell) => !cell) || !colon || !bar) return;

        const fa = '۰۱۲۳۴۵۶۷۸۹';
        const tick = () => {
            const now = new Date();
            const time = String(now.getHours()).padStart(2, '0')
                + String(now.getMinutes()).padStart(2, '0');
            cells.forEach((cell, index) => {
                cell.textContent = fa[Number(time[index])];
            });
            colon.classList.toggle('is-off', now.getSeconds() % 2 === 1);
            bar.setAttribute('width', (now.getSeconds() + 1).toFixed(1));
        };

        tick();
        setInterval(tick, 1000);
    })();
