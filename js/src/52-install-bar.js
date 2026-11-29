    // ==========================================================================
    // 52. A quiet install bar on a phone's browser (as Fidibo's site does)
    // --------------------------------------------------------------------------
    // A slim bar under the header: × to close, the horse, two short lines and
    // «نصب», which opens the install sheet (20). Never inside the app or the
    // web app, never on a phone that has the app, never on a computer or in
    // the reader; closed, it stays away for thirty days.
    // ==========================================================================
    (() => {
        const ua = navigator.userAgent || '';
        if (ua.indexOf(' AsbApp/') !== -1) return;
        try { if (window.matchMedia('(display-mode: standalone)').matches || navigator.standalone === true) return; } catch (e) { }
        const phone = /Android|iPhone|iPod/i.test(ua);
        if (!phone) return;
        try {
            if (localStorage.getItem('asb_app_installed')) return;
            const closedAt = Number(localStorage.getItem('asb_install_bar_closed') || 0);
            if (closedAt && Date.now() - closedAt < 30 * 24 * 60 * 60 * 1000) return;
        } catch (e) { return; }
        const header = document.getElementById('mainHeader');
        if (!header || typeof window.asbOpenInstall !== 'function') return;
        if (/^#reader/.test(location.hash)) return;

        const show = () => {
            const bar = document.createElement('div');
            bar.className = 'install-bar';
            bar.setAttribute('role', 'region');
            bar.setAttribute('aria-label', 'نصب برنامه');
            bar.innerHTML = `
                <button type="button" class="install-bar-close" aria-label="بستن">
                    <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" aria-hidden="true"><line x1="18" y1="6" x2="6" y2="18"></line><line x1="6" y1="6" x2="18" y2="18"></line></svg>
                </button>
                <img class="install-bar-icon" src="/images/icons/app-icon-192.png" alt="" width="40" height="40">
                <span class="install-bar-text">
                    <span class="install-bar-line">تجربه‌ی روان‌تر مطالعه در</span>
                    <strong class="install-bar-name">برنامه‌ی نشر اسب</strong>
                </span>
                <button type="button" class="install-bar-go">نصب</button>`;
            header.insertAdjacentElement('afterend', bar);
            bar.querySelector('.install-bar-close').addEventListener('click', () => {
                try { localStorage.setItem('asb_install_bar_closed', String(Date.now())); } catch (e) { }
                bar.remove();
            });
            // «نصب» leads to the app page, where every way to install is laid out.
            bar.querySelector('.install-bar-go').addEventListener('click', () => { window.location.href = '/app'; });
            window.addEventListener('appinstalled', () => bar.remove());
        };

        // A phone that already has the app (Chrome can tell) is not asked.
        if (navigator.getInstalledRelatedApps) {
            navigator.getInstalledRelatedApps().then((apps) => { if (!apps || !apps.length) show(); }).catch(show);
        } else {
            show();
        }
    })();
