    // ==========================================================================
    // 18. PWA Installation
    // ==========================================================================

    /* The order used to be inside out. A tap on the install button went straight
       to the browser's own install sheet whenever the browser offered one, and
       the modal we wrote appeared only when it did not -- which is to say, only
       on the devices where it could do nothing. Once the app was installed the
       browser stopped offering, so from then on every tap opened the modal on a
       phone that already had the app.

       And the modal's own button, named trigger-native-install, only closed the
       modal. It never triggered an install.

       Now: the button always opens our modal, the modal explains in Persian and
       then does the install, and once the app is installed the button goes away.
    */

    let deferredPrompt = null;

    const installAppBtn = document.getElementById('installAppBtn');
    const installModal = document.getElementById('install-modal-overlay');
    const closeInstallBtn = document.getElementById('close-install-modal');
    const installActionBtn = document.getElementById('trigger-native-install');
    const installHelpBox = installModal ? installModal.querySelector('.install-instructions-box') : null;

    const isStandalone = () => {
        // The Android app (asb-android) is installed by definition.
        if (navigator.userAgent.indexOf(' AsbApp/') !== -1) return true;
        try {
            if (window.matchMedia('(display-mode: standalone)').matches) return true;
        } catch (e) { /* older browsers have no display-mode query */ }
        return navigator.standalone === true;
    };

    const hideInstallButton = () => {
        if (installAppBtn) installAppBtn.style.display = 'none';
    };

    if (isStandalone()) hideInstallButton();

    /* In the browser, once the app is known to be on this phone, the download
       icon has nothing left to offer: Chrome says so when the web app is
       installed (appinstalled, remembered here) and, on later visits, through
       getInstalledRelatedApps (manifest.json names the web app). An iPhone
       tells a page neither, so there the icon stays. */
    try { if (localStorage.getItem('asb_app_installed')) hideInstallButton(); } catch (e) { }
    if (navigator.getInstalledRelatedApps) {
        navigator.getInstalledRelatedApps().then((apps) => {
            if (apps && apps.length) hideInstallButton();
        }).catch(() => {});
    }

    const closeInstallModal = () => {
        if (!installModal) return;
        installModal.classList.remove('active');
        installModal.setAttribute('aria-hidden', 'true');
        document.body.classList.remove('asb-modal-lock');
    };

    /* Two faces for one button. When the browser has handed us an install sheet
       to open, it says so and opens it. When it has not -- iOS Safari always,
       and any browser that has already installed the app -- it is a plain
       acknowledge button, and the written steps stay on screen instead. */
    /* The sheet offers two ways in: the installed app (Android, once its
       signed file is on the site) and the web app. Choosing the web app opens
       Chrome's own install sheet at once when the browser has offered one --
       one tap -- and otherwise shows the written steps (iPhone always). */
    const apkChoice = document.getElementById('install-choice-apk');
    const pwaChoice = document.getElementById('install-choice-pwa');
    // Offered everywhere but an iPhone or iPad, which cannot install it.
    const isAndroid = !/iPhone|iPad|iPod/i.test(navigator.userAgent) && !(navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1);
    const apkReady = true;
    let showSteps = false;
    const paintInstallModal = () => {
        if (apkChoice) apkChoice.hidden = !(isAndroid && apkReady);
        if (installHelpBox) installHelpBox.style.display = showSteps ? '' : 'none';
        if (installActionBtn) {
            installActionBtn.textContent = 'متوجه شدم';
            installActionBtn.style.display = showSteps ? '' : 'none';
        }
    };

    const runNativeInstall = async () => {
        const pending = deferredPrompt;
        /* An install sheet may be opened once. Our copy is dropped before
           opening it so a second tap cannot try to open a spent one. */
        deferredPrompt = null;
        closeInstallModal();
        try {
            pending.prompt();
            const choice = await pending.userChoice;
            if (choice && choice.outcome !== 'accepted') {
                if (window.asbToast) window.asbToast('نصب انجام نشد. هر زمان خواستید می‌توانید دوباره امتحان کنید.');
            }
        } catch (err) {
            if (window.asbToast) window.asbToast('نصب انجام نشد. هر زمان خواستید می‌توانید دوباره امتحان کنید.');
        }
    };

    if (pwaChoice) {
        pwaChoice.addEventListener('click', () => {
            if (deferredPrompt) { runNativeInstall(); return; }
            showSteps = true;
            paintInstallModal();
        });
    }

    const isIOS = /iPhone|iPad|iPod/i.test(navigator.userAgent) || (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1);
    const openInstallModal = () => {
        if (!installModal) return;
        // An iPhone gets the steps at once (Safari has no install sheet and
        // no Android app); everywhere else the two ways in come first.
        showSteps = isIOS;
        if (pwaChoice) pwaChoice.hidden = isIOS;
        // Each phone sees only its own steps.
        if (installHelpBox) {
            const ios = installHelpBox.querySelector('.install-steps-ios');
            const android = installHelpBox.querySelector('.install-steps-android');
            if (ios) ios.hidden = !isIOS;
            if (android) android.hidden = isIOS;
        }
        paintInstallModal();
        // No waiting on a check: the signed file is on the site, so the
        // Android choice shows the moment the sheet opens. Its address names
        // the version (asbpub-1.2.apk), read from download/version.json, so
        // a phone keeping an older download never saves the new one as «(1)».
        if (apkChoice) {
            fetch('/download/version.json', { cache: 'no-store' })
                .then((r) => (r.ok ? r.json() : null))
                .then((v) => { if (v && v.url) apkChoice.setAttribute('href', v.url); })
                .catch(() => {});
        }
        installModal.classList.add('active');
        installModal.setAttribute('aria-hidden', 'false');
        /* Same shared lock as the other modals -- an inline body overflow
           cannot still the viewport while html owns its own overflow rules. */
        document.body.classList.add('asb-modal-lock');
    };

    window.addEventListener('beforeinstallprompt', (e) => {
        e.preventDefault();
        deferredPrompt = e;
        // The event can land while the modal is already open.
        if (installModal && installModal.classList.contains('active')) paintInstallModal();
    });

    window.addEventListener('appinstalled', () => {
        deferredPrompt = null;
        closeInstallModal();
        hideInstallButton();
        try { localStorage.setItem('asb_app_installed', '1'); } catch (e) { }
        /* Tell the office now, while the page is still here: a web app
           opened from a home screen does not always say it is standalone. */
        try {
            const kind = /Android/i.test(navigator.userAgent) ? 'pwa-android' : 'pwa-desktop';
            let device = '';
            try { device = localStorage.getItem('asb_visitor_id') || ''; } catch (e) { }
            const send = (headers) => fetch('/api/app-installed', { method: 'POST', headers, body: JSON.stringify({ kind, device }) });
            const headers = { 'Content-Type': 'application/json' };
            const sb = window.asbSupabase;
            if (sb && sb.auth) {
                sb.auth.getSession().then(({ data }) => {
                    if (data && data.session) headers.Authorization = 'Bearer ' + data.session.access_token;
                    send(headers);
                }).catch(() => send(headers));
            } else {
                send(headers);
            }
        } catch (e) { }
        if (window.asbToast) window.asbToast('وب‌برنامه‌ی اسب روی دستگاه شما نصب شد.');
    });

    // The install bar (52) opens the same sheet.
    window.asbOpenInstall = openInstallModal;
    /* The app page (55) asks the browser's own install sheet first; false
       means this browser has none to offer (Safari, Firefox, or already
       spent), and the page then shows its written guide instead. */
    window.asbInstallWebApp = () => {
        if (!deferredPrompt) return false;
        runNativeInstall();
        return true;
    };

    if (installAppBtn) {
        /* The download icon leads to the app page, which explains what the
           app offers and holds every way to install it; on that page itself
           it opens the sheet as before. */
        installAppBtn.addEventListener('click', (e) => {
            e.preventDefault();
            if (document.body.classList.contains('app-landing-page')) openInstallModal();
            else window.location.href = '/app';
        });
    }

    if (installActionBtn) {
        installActionBtn.addEventListener('click', closeInstallModal);
    }

    if (closeInstallBtn) closeInstallBtn.addEventListener('click', closeInstallModal);

    if (installModal) {
        installModal.addEventListener('click', (e) => {
            if (e.target === installModal) closeInstallModal();
        });
    }

    document.addEventListener('keydown', (e) => {
        if (e.key !== 'Escape') return;
        if (installModal && installModal.classList.contains('active')) closeInstallModal();
    });
