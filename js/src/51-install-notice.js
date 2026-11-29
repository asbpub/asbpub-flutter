    // ==========================================================================
    // 51. Telling the office about a new install
    // --------------------------------------------------------------------------
    // Once per device: the first time the Android app opens, or the web app
    // opens from a home screen (Android, iPhone or a computer), the server
    // posts a line to the notices group. A signed-in reader's name rides along.
    // ==========================================================================
    (() => {
        try { if (localStorage.getItem('asb_install_noticed')) return; } catch (e) { return; }
        const ua = navigator.userAgent || '';
        const native = ua.indexOf(' AsbApp/') !== -1;
        let standalone = false;
        try { standalone = window.matchMedia('(display-mode: standalone)').matches || navigator.standalone === true; } catch (e) { }
        if (!native && !standalone) return;
        const ios = /iPhone|iPad|iPod/i.test(ua) || (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1);
        const kind = native ? 'android' : ios ? 'pwa-ios' : /Android/i.test(ua) ? 'pwa-android' : 'pwa-desktop';

        setTimeout(async () => {
            try {
                let version = '';
                const app = window.Capacitor && window.Capacitor.Plugins && window.Capacitor.Plugins.App;
                if (native && app && app.getInfo) {
                    const info = await app.getInfo();
                    version = (info && info.version) || '';
                }
                const headers = { 'Content-Type': 'application/json' };
                const sb = window.asbSupabase;
                /* A fresh install is usually not signed in yet: wait up to two
                   minutes for the reader to sign in, so their name comes with
                   the notice; without it, it goes anyway. */
                if (sb && sb.auth) {
                    for (let i = 0; i < 12; i += 1) {
                        const { data } = await sb.auth.getSession();
                        if (data && data.session) { headers.Authorization = 'Bearer ' + data.session.access_token; break; }
                        await new Promise((r) => setTimeout(r, 10000));
                    }
                }
                let device = '';
                try {
                    device = localStorage.getItem('asb_visitor_id') || '';
                    if (!device) { device = (crypto.randomUUID ? crypto.randomUUID() : String(Date.now()) + Math.random().toString(36).slice(2)); localStorage.setItem('asb_visitor_id', device); }
                } catch (e) { }
                const res = await fetch('/api/app-installed', { method: 'POST', headers, body: JSON.stringify({ kind, version, device }) });
                if (res.ok) localStorage.setItem('asb_install_noticed', '1');
            } catch (e) { /* tried again on the next launch */ }
        }, 8000);
    })();
