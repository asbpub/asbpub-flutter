    // ==========================================================================
    // 49. The notification card on the website, on the reader's second visit
    // --------------------------------------------------------------------------
    // The first visit belongs to the welcome; the card comes on a later one,
    // once, for a signed-in reader whose browser has not been asked yet. It is
    // the Android app's card (48) with the same words; «بله» opens the
    // browser's own question and subscribes this browser the way the account
    // page's switch does (same Firebase project and key, 15).
    // ==========================================================================
    (() => {
        if ((navigator.userAgent || '').indexOf(' AsbApp/') !== -1) return;
        if (!('Notification' in window) || !('serviceWorker' in navigator)) return;
        if (Notification.permission !== 'default') return;
        try {
            if (localStorage.getItem('asb_web_push_asked')) return;
            if (!localStorage.getItem('asb_seen_before')) {
                localStorage.setItem('asb_seen_before', '1');
                sessionStorage.setItem('asb_first_session', '1');
                return;
            }
            if (sessionStorage.getItem('asb_first_session')) return;
        } catch (e) { return; }

        const askCard = () => new Promise((resolve) => {
            const card = document.createElement('div');
            card.className = 'app-exit';
            card.innerHTML = `
                <div class="app-exit-card" role="alertdialog" aria-modal="true" aria-labelledby="web-push-title">
                    <p id="web-push-title" class="app-exit-title">با روشن کردن اعلان‌های اسب، خبرهای نشر را زودتر به شما می‌رسانیم. 💛</p>
                    <div class="app-exit-actions">
                        <button type="button" class="app-exit-no" data-push-yes>بله، روشن کن</button>
                        <button type="button" class="app-exit-yes" data-push-no>خیر</button>
                    </div>
                </div>`;
            const close = (answer) => {
                card.classList.remove('is-open');
                setTimeout(() => card.remove(), 250);
                resolve(answer);
            };
            card.querySelector('[data-push-yes]').addEventListener('click', () => close(true));
            card.querySelector('[data-push-no]').addEventListener('click', () => close(false));
            card.addEventListener('click', (e) => { if (e.target === card) close(false); });
            document.body.appendChild(card);
            requestAnimationFrame(() => requestAnimationFrame(() => card.classList.add('is-open')));
        });

        const run = async () => {
            try {
                const sb = window.asbSupabase;
                if (!sb || !sb.auth) return;
                const { data } = await sb.auth.getSession();
                const session = data && data.session;
                if (!session) return;
                // Another dialog on screen (a login, the welcome): not now.
                if (document.querySelector('.auth-modal-overlay.active, .app-exit.is-open')) return;
                localStorage.setItem('asb_web_push_asked', '1');
                if (!(await askCard())) return;
                if ((await Notification.requestPermission()) !== 'granted') return;
                const { initializeApp, getApps, getApp } = await import('https://www.gstatic.com/firebasejs/10.12.0/firebase-app.js');
                const { getMessaging, getToken, isSupported } = await import('https://www.gstatic.com/firebasejs/10.12.0/firebase-messaging.js');
                if (!(await isSupported())) return;
                const app = getApps().length ? getApp() : initializeApp(PUSH_FIREBASE_CONFIG);
                const swReg = await navigator.serviceWorker.register('/sw.js');
                const token = await getToken(getMessaging(app), { vapidKey: PUSH_VAPID_KEY, serviceWorkerRegistration: swReg });
                if (!token) return;
                const res = await fetch('/api/push/subscribe', {
                    method: 'POST',
                    headers: { 'Content-Type': 'application/json', 'Authorization': 'Bearer ' + session.access_token },
                    body: JSON.stringify({ fcm_token: token })
                });
                if (res.ok) rememberPushDeviceToken(token);
            } catch (e) { /* the account page's switch is still there */ }
        };
        setTimeout(run, 5000);
    })();
