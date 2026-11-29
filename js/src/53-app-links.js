    // ==========================================================================
    // 53. A link to the site, opened by the Android app
    // --------------------------------------------------------------------------
    // From the app version that declares www.asbpub.ir as its own address,
    // tapping a link to the site on the phone opens the app. The app's window
    // always starts on the home page, so it is told here where the link led:
    // while the app is open (appUrlOpen) and when the link itself launched it
    // (getLaunchUrl, answered once per launch). A link to another address, or
    // to the page already shown, changes nothing; an app version without the
    // declaration never receives such a link, so this stays idle there.
    // ==========================================================================
    (() => {
        if ((navigator.userAgent || '').indexOf(' AsbApp/') === -1) return;
        const plugins = window.Capacitor && window.Capacitor.Plugins;
        const appPlugin = plugins && plugins.App;
        if (!appPlugin || typeof appPlugin.addListener !== 'function') return;

        const go = (raw) => {
            try {
                const u = new URL(raw);
                if (u.protocol !== 'https:' || (u.hostname !== 'www.asbpub.ir' && u.hostname !== 'asbpub.ir')) return;
                const target = u.pathname + u.search + u.hash;
                if (target === location.pathname + location.search + location.hash) return;
                location.href = 'https://www.asbpub.ir' + target;
            } catch (e) { /* not an address */ }
        };

        appPlugin.addListener('appUrlOpen', (e) => go(e && e.url));

        if (typeof appPlugin.getLaunchUrl === 'function') {
            try {
                if (sessionStorage.getItem('asb_launch_link_done')) return;
                sessionStorage.setItem('asb_launch_link_done', '1');
            } catch (e) { return; }
            appPlugin.getLaunchUrl().then((r) => { if (r && r.url) go(r.url); }).catch(() => { });
        }
    })();
