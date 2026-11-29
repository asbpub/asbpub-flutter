    // ==========================================================================
    // 48. The phone's own notifications in the Android app
    // --------------------------------------------------------------------------
    // The app's WebView has no browser notifications, so the account page's
    // switch asks the app instead: ask() shows Android's own permission
    // dialog, token() hands back the device's Firebase token (the same project
    // as the site, so the server sends to it as it does to a browser). A tap on
    // a notification opens the page it names.
    // ==========================================================================
    (() => {
        const ua = navigator.userAgent || '';
        if (ua.indexOf(' AsbApp/') === -1) return;
        const plugin = window.Capacitor && window.Capacitor.Plugins && window.Capacitor.Plugins.PushNotifications;
        if (!plugin) return;

        let pendingToken = null;
        const token = () => {
            if (pendingToken) return pendingToken;
            pendingToken = new Promise((resolve, reject) => {
                let done = false;
                const handles = [];
                const finish = (fn, value) => {
                    if (done) return;
                    done = true;
                    clearTimeout(timer);
                    handles.forEach((h) => { Promise.resolve(h).then((x) => x && x.remove && x.remove()).catch(() => {}); });
                    fn(value);
                };
                const timer = setTimeout(() => finish(reject, new Error('no-token')), 15000);
                handles.push(plugin.addListener('registration', (t) => finish(resolve, t && t.value)));
                handles.push(plugin.addListener('registrationError', (err) => finish(reject, new Error((err && err.error) || 'registration'))));
                plugin.register().catch((err) => finish(reject, err));
            });
            pendingToken.catch(() => { pendingToken = null; });
            return pendingToken;
        };
        const ask = async () => {
            let state = await plugin.checkPermissions();
            if (state.receive === 'prompt' || state.receive === 'prompt-with-rationale') {
                state = await plugin.requestPermissions();
            }
            return state.receive === 'granted';
        };
        window.asbNativePush = { ask, token };

        /* Turned on once, by itself: the first time a signed-in reader opens
           the app, Android's own dialog asks, and on «Allow» the phone is
           subscribed. The account page's switch still turns it off and on. */
        const AUTO_KEY = 'asb_app_push_auto';
        /* Our own question first, in the look of the app's other cards (here
           «بله» wears the gold, since it is the answer we hope for)
           (46-app-exit-card): only a «بله» brings Android's dialog. */
        const askCard = () => new Promise((resolve) => {
            const card = document.createElement('div');
            card.className = 'app-exit';
            card.innerHTML = `
                <div class="app-exit-card" role="alertdialog" aria-modal="true" aria-labelledby="app-push-title">
                    <p id="app-push-title" class="app-exit-title">با روشن کردن اعلان‌های اسب، خبرهای نشر را زودتر به شما می‌رسانیم. 💛</p>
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
        const autoSubscribe = async () => {
            try {
                if (localStorage.getItem(AUTO_KEY)) return;
                const sb = window.asbSupabase;
                if (!sb || !sb.auth) return;
                const { data } = await sb.auth.getSession();
                const session = data && data.session;
                if (!session) return;
                localStorage.setItem(AUTO_KEY, '1');
                if (!(await askCard())) return;
                if (!(await ask())) return;
                const t = await token();
                if (typeof window.asbRememberPushDeviceToken === 'function') window.asbRememberPushDeviceToken(t);
                await fetch('/api/push/subscribe', {
                    method: 'POST',
                    headers: { 'Content-Type': 'application/json', 'Authorization': 'Bearer ' + session.access_token },
                    body: JSON.stringify({ fcm_token: t })
                });
            } catch (e) { /* the switch on the account page is still there */ }
        };
        setTimeout(autoSubscribe, 4000);

        plugin.addListener('pushNotificationActionPerformed', (action) => {
            const data = (action && action.notification && action.notification.data) || {};
            const link = typeof data.link === 'string' ? data.link : '';
            if (/^https:\/\/(www\.)?asbpub\.ir(\/|$)/.test(link)) window.location.href = link;
        });
    })();
