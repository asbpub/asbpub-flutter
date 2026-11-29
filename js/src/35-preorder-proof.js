    // ==========================================================================
    // 35. Preorder band: countdown chips + social proof (home page)
    //
    //     The featured card of the preorder band carries a release pill and a
    //     buyers line. The pill starts as the raw date (it stays readable with
    //     scripts off); here it becomes a countdown. The buyers line arrives
    //     from the worker, and only once a work has at least ten real buyers:
    //     a smaller number is never shown, by design -- social proof that
    //     reads "three people" convinces nobody.
    // ==========================================================================
    const preorderCards = document.querySelectorAll('.preorder-card[data-book]');

    if (preorderCards.length) {
        const faNum = (n) => (typeof toPersianDigits === 'function')
            ? toPersianDigits(String(n))
            : String(n).replace(/\d/g, (d) => '۰۱۲۳۴۵۶۷۸۹'[d]);

        /* --- the countdown pill: "N روز تا انتشار", gold once it is one --- */
        preorderCards.forEach((card) => {
            const when = card.querySelector('[data-when]');
            const iso = card.getAttribute('data-release');
            if (!when || !iso) return;
            const release = new Date(iso).getTime();
            if (!isFinite(release)) return;
            const diff = release - Date.now();
            if (diff <= 0) {
                /* The build still calls it upcoming, but the moment has
                   passed: the pill goes quiet instead of lying. */
                when.hidden = true;
                return;
            }
            const days = Math.floor(diff / 86400000);
            const hours = Math.floor(diff / 3600000);
            when.classList.add('is-countdown');
            when.textContent = days >= 1
                ? faNum(days) + ' روز تا انتشار'
                : faNum(Math.max(hours, 1)) + ' ساعت تا انتشار';
        });

        /* --- social proof: real, paid buyers; ten or nothing --- */
        const slugs = [...new Set(Array.from(preorderCards)
            .map((c) => c.getAttribute('data-book'))
            .filter(Boolean))];
        if (slugs.length) {
            fetch('/api/preorder/counts?slugs=' + encodeURIComponent(slugs.join(',')))
                .then((r) => (r.ok ? r.json() : null))
                .then((counts) => {
                    if (!counts) return;
                    preorderCards.forEach((card) => {
                        const sold = counts[card.getAttribute('data-book')] || 0;
                        if (sold < 10) return; /* the threshold is the promise */
                        const proof = card.querySelector('[data-proof]');
                        const text = card.querySelector('[data-proof-text]');
                        if (!proof || !text) return;
                        text.textContent = faNum(sold) + ' نفر تا امروز پیش‌خرید کرده‌اند';
                        proof.hidden = false;
                    });
                })
                .catch(() => { /* no numbers, no line -- the card stays honest */ });
        }
    }
