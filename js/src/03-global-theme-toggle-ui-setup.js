    // ==========================================================================
    // 01. Global Theme Toggle & UI Setup
    // ==========================================================================
    const themeToggleBtn = document.getElementById('themeToggle');
    const themeIcon = document.getElementById('themeIcon');
    const htmlElement = document.documentElement;

    const sunIconPath = '<circle cx="12" cy="12" r="5"></circle><line x1="12" y1="1" x2="12" y2="3"></line><line x1="12" y1="21" x2="12" y2="23"></line><line x1="4.22" y1="4.22" x2="5.64" y2="5.64"></line><line x1="18.36" y1="18.36" x2="19.78" y2="19.78"></line><line x1="1" y1="12" x2="3" y2="12"></line><line x1="21" y1="12" x2="23" y2="12"></line><line x1="4.22" y1="19.78" x2="5.64" y2="18.36"></line><line x1="18.36" y1="5.64" x2="19.78" y2="4.22"></line>';
    const moonIconPath = '<path d="M21 12.79A9 9 0 1 1 11.21 3 7 7 0 0 0 21 12.79z"></path>';

    /* Through safeGetStorage/safeSetStorage, never localStorage directly.
       Reading storage throws outright in a browser set to block site data, and
       this file sits near the top of the bundle: a throw here used to take
       every file after it down with it, leaving a page with no menu, no
       search, no reader and no sign-in. The theme is worth remembering. It is
       not worth the whole site. */
    const savedGlobalTheme = safeGetStorage('asb-theme') || 'light';

    function setGlobalTheme(themeName) {
        htmlElement.setAttribute('data-theme', themeName);
        safeSetStorage('asb-theme', themeName);
        /* In the Android app the launch screen and the phone's bars take the
           same theme, so the next launch opens in the colours the reader
           chose rather than the phone's own dark mode. */
        const asbApp = window.Capacitor && window.Capacitor.Plugins && window.Capacitor.Plugins.AsbApp;
        if (asbApp && navigator.userAgent.indexOf(' AsbApp/') !== -1) {
            asbApp.setTheme({ theme: themeName }).catch(() => {});
        }
        if (themeIcon) {
            themeIcon.innerHTML = themeName === 'dark' ? sunIconPath : moonIconPath;
        }
    }

    setGlobalTheme(savedGlobalTheme);

    /* The theme follows the reader's account, as the reading preferences do
       (01a): user_settings.theme is a copy, written when the reader presses
       the toggle and read at sign-in. The copy is adopted only by a browser
       where the reader has never pressed the toggle -- 'asb-theme' itself is
       written on every page load, so a separate mark records a real choice. */
    const KEY_THEME_CHOSEN = 'asb-theme-chosen';
    window.asbSiteTheme = {
        async push(themeName) {
            try {
                if (!window.asbSupabase) return;
                const { data: { session } } = await window.asbSupabase.auth.getSession();
                if (!session) return;
                await window.asbSupabase.from('user_settings').upsert({
                    user_id: session.user.id,
                    theme: themeName,
                    updated_at: new Date().toISOString()
                }, { onConflict: 'user_id' });
            } catch (e) { /* the choice is already saved in this browser */ }
        },
        async pull() {
            try {
                if (safeGetStorage(KEY_THEME_CHOSEN) || !window.asbSupabase) return;
                const { data: { session } } = await window.asbSupabase.auth.getSession();
                if (!session) return;
                const { data, error } = await window.asbSupabase
                    .from('user_settings')
                    .select('theme')
                    .eq('user_id', session.user.id)
                    .maybeSingle();
                if (error || !data) return;
                if ((data.theme === 'light' || data.theme === 'dark')
                    && data.theme !== htmlElement.getAttribute('data-theme')) {
                    setGlobalTheme(data.theme);
                }
            } catch (e) { }
        }
    };

    if (themeToggleBtn) {
        themeToggleBtn.addEventListener('click', () => {
            const currentTheme = htmlElement.getAttribute('data-theme');
            const next = currentTheme === 'light' ? 'dark' : 'light';
            setGlobalTheme(next);
            safeSetStorage(KEY_THEME_CHOSEN, '1');
            window.asbSiteTheme.push(next);
        });
    }
