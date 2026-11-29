// ==========================================================================
    // 30. Share modal and toast
    // ==========================================================================
    const shareOverlay = document.getElementById('share-modal-overlay');
    const toastEl = document.getElementById('asb-toast');
    let toastTimer = null;

    /* The strip lives in the shared footer, so it is on every page. If it ever
       is not, the message still has to reach the reader -- a silent return
       would swallow it. */
    /* An optional duration for a longer sentence; the usual strip stays 2.2s. */
    const showToast = (msg, ms) => {
        if (!toastEl) { alert(msg); return; }
        toastEl.textContent = msg;
        // Without this the celebration panel would survive into the next
        // ordinary message, which would then look like good news.
        toastEl.classList.remove('is-celebration');
        toastEl.classList.add('show');
        clearTimeout(toastTimer);
        toastTimer = setTimeout(() => toastEl.classList.remove('show'), ms || 2200);
    };
    window.asbToast = showToast;

    /* The one moment worth more than a line of grey text: a paid work opening
       up. It gets its own call rather than a flag on showToast, because it is
       the only message on the site allowed to carry markup, and letting any
       caller pass HTML into innerHTML would be a door left open for no reason.
       The heart beats through CSS; nothing here animates. */
    window.asbCelebrate = () => {
        if (!toastEl) return;
        toastEl.innerHTML = 'قفل اثر باز شد. حمایتتان برای ما بسیار ارزشمند است. با تشکر. <span class="asb-heart" aria-hidden="true">\u{1F49B}</span>';
        toastEl.classList.add('show', 'is-celebration');
        clearTimeout(toastTimer);
        toastTimer = setTimeout(() => {
            toastEl.classList.remove('show', 'is-celebration');
        }, 5200);
    };

    if (shareOverlay) {
        const openShare = () => {
            shareOverlay.hidden = false;
            requestAnimationFrame(() => requestAnimationFrame(() => shareOverlay.classList.add('open')));
            document.body.classList.add('asb-modal-lock');
        };
        const closeShare = () => {
            shareOverlay.classList.remove('open');
            document.body.classList.remove('asb-modal-lock');
            setTimeout(() => { shareOverlay.hidden = true; }, 220);
        };

        document.querySelectorAll('.js-open-share').forEach(b => b.addEventListener('click', openShare));
        document.querySelectorAll('.js-close-share').forEach(b => b.addEventListener('click', closeShare));
        shareOverlay.addEventListener('click', (e) => { if (e.target === shareOverlay) closeShare(); });
        document.addEventListener('keydown', (e) => {
            if (e.key === 'Escape' && !shareOverlay.hidden) closeShare();
        });

        const copyBtn = shareOverlay.querySelector('.js-copy-work-link');
        if (copyBtn) {
            copyBtn.addEventListener('click', async () => {
                try {
                    await navigator.clipboard.writeText(window.location.href);
                    closeShare();
                    showToast('پیوند کپی شد');
                } catch (err) {
                    showToast('کپی نشد');
                }
            });
        }
    }