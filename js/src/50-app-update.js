    // ==========================================================================
    // 50. A new version of the Android app
    // --------------------------------------------------------------------------
    // Only in the Android app. Once per launch the app's own build number is
    // compared with download/version.json; when the site has a newer one, a
    // card asks. «بله» downloads and installs it inside the app where the app
    // can (AsbApp.installUpdate), and otherwise downloads the file for
    // Android's installer. Until it is installed, a line under the version on
    // «حساب من» and a sign in the home page's header offer it again.
    // ==========================================================================
    (() => {
        if ((navigator.userAgent || '').indexOf(' AsbApp/') === -1) return;
        const plugins = window.Capacitor && window.Capacitor.Plugins;
        const appInfo = plugins && plugins.App;
        if (!appInfo || typeof appInfo.getInfo !== 'function') return;
        const native = plugins.AsbApp;
        const startUpdate = async (latest) => {
            const url = new URL(latest.url, location.origin).href;
            if (native && typeof native.installUpdate === 'function') {
                if (window.asbToast) window.asbToast('در حال دریافت نسخه‌ی جدید…');
                await native.installUpdate({ url });
            } else {
                /* The app keeps https://www.asbpub.ir for itself, so the file
                   is asked for at dl.asbpub.ir: the same site (Vercel serves
                   it there too), an address the app does not own, so Android
                   hands it to the browser, which downloads it securely. It used
                   to be the http address, which browsers refused as an
                   insecure download and closed: «بله» seemed to do nothing. */
                const u = new URL(url);
                window.location.href = 'https://dl.asbpub.ir' + u.pathname;
            }
        };

        /* The site's newest version, kept for the visit so every page paints
           the signs at once and asks the server only once. */
        /* Kept for ten minutes, not for the whole visit: an app left open in
           the background lives one long session, and a copy kept "for the
           visit" hid a release published while it slept (a reader on 0.3
           never heard of 0.4). */
        const LATEST_TTL = 10 * 60 * 1000;
        const readLatest = async () => {
            try {
                const kept = JSON.parse(sessionStorage.getItem('asb_update_latest') || 'null');
                if (kept && kept.at && Date.now() - kept.at < LATEST_TTL && kept.v) return kept.v;
            } catch (e) { /* ask the server */ }
            const res = await fetch('/download/version.json', { cache: 'no-store' });
            if (!res.ok) return null;
            const latest = await res.json();
            try { sessionStorage.setItem('asb_update_latest', JSON.stringify({ at: Date.now(), v: latest })); } catch (e) { /* fine */ }
            return latest;
        };

        const askCard = () => new Promise((resolve) => {
            const card = document.createElement('div');
            card.className = 'app-exit';
            card.innerHTML = `
                <div class="app-exit-card" role="alertdialog" aria-modal="true" aria-labelledby="app-update-title">
                    <p id="app-update-title" class="app-exit-title">نسخه‌ی جدید برنامه‌ی نشر اسب در دسترس است. مایلید به‌روز کنید؟ 💛</p>
                    <div class="app-exit-actions">
                        <button type="button" class="app-exit-no" data-update-yes>بله</button>
                        <button type="button" class="app-exit-yes" data-update-no>خیر</button>
                    </div>
                </div>`;
            const close = (answer) => {
                card.classList.remove('is-open');
                setTimeout(() => card.remove(), 250);
                resolve(answer);
            };
            card.querySelector('[data-update-yes]').addEventListener('click', () => close(true));
            card.querySelector('[data-update-no]').addEventListener('click', () => close(false));
            card.addEventListener('click', (e) => { if (e.target === card) close(false); });
            document.body.appendChild(card);
            requestAnimationFrame(() => requestAnimationFrame(() => card.classList.add('is-open')));
        });

        let askPending = false;
        const check = async () => {
            let info;
            try { info = await appInfo.getInfo(); } catch (e) { return; }
            if (!info) return;

            /* The app's version at the foot of «حساب من», the way apps say
               which one is installed. */
            const list = document.querySelector('.account-list');
            if (list && info.version && !document.getElementById('app-version-line')) {
                const line = document.createElement('p');
                line.id = 'app-version-line';
                line.className = 'app-version-line';
                line.textContent = 'نسخه‌ی ' + String(info.version).replace(/\d/g, (d) => '۰۱۲۳۴۵۶۷۸۹'[d]);
                list.appendChild(line);
            }

            let latest;
            try { latest = await readLatest(); } catch (e) { return; }
            const mine = Number(info.build) || 0;
            if (!latest || !latest.url || !(Number(latest.versionCode) > mine)) return;

            /* A newer version that the reader has not installed yet stays in
               sight: a line under the version on «حساب من», and a sign in the
               home page's header corner (the place other pages give to back). */
            document.documentElement.classList.add('has-app-update');
            const headerBtn = document.getElementById('appUpdateBtn');
            if (headerBtn && !headerBtn.dataset.bound) {
                headerBtn.dataset.bound = '1';
                headerBtn.addEventListener('click', () => { startUpdate(latest).catch(() => {}); });
            }
            const versionLine = document.getElementById('app-version-line');
            if (versionLine && !document.getElementById('app-update-line')) {
                const btn = document.createElement('button');
                btn.type = 'button';
                btn.id = 'app-update-line';
                btn.className = 'app-update-line';
                btn.innerHTML = '<svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M21 15v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-4"></path><polyline points="7 10 12 15 17 10"></polyline><line x1="12" y1="15" x2="12" y2="3"></line></svg><span>نسخه‌ی جدیدی در دسترس است.</span>';
                btn.addEventListener('click', () => { startUpdate(latest).catch(() => {}); });
                versionLine.after(btn);
            }

            /* The card asks once for each new version in a session (an app
               left open asks again when a newer release appears). It counts
               as asked only once it is really on screen: a reader who moved
               to another page within the wait used to lose the question for
               the whole session (a reader on 0.3 saw the dot but never the
               card), so the next page now asks instead. */
            const askedKey = 'asb_update_asked_' + latest.versionCode;
            try { if (sessionStorage.getItem(askedKey)) return; } catch (e) { return; }
            if (askPending) return;
            askPending = true;
            setTimeout(async () => {
                askPending = false;
                try {
                    if (document.hidden || document.querySelector('.app-exit.is-open')) return;
                    try { if (sessionStorage.getItem(askedKey)) return; sessionStorage.setItem(askedKey, '1'); } catch (e) { return; }
                    if (!(await askCard())) return;
                    await startUpdate(latest);
                } catch (e) { /* the line and the sign are still there */ }
            }, 2500);
        };
        check();
        /* An app brought back from the background checks again. */
        document.addEventListener('visibilitychange', () => { if (!document.hidden) check(); });
    })();
