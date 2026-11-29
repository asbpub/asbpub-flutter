    // ==========================================================================
    // 03. Smart Header & Back-To-Top System
    // ==========================================================================
    const header = document.getElementById('mainHeader');
    const backToTopBtn = document.getElementById('back-to-top');
    let lastScrollY = window.scrollY;

    // Toggle Back-To-Top visibility (every width)
    window.addEventListener('scroll', () => {
        if (backToTopBtn) {
            if (window.scrollY > 400) {
                backToTopBtn.classList.add('visible');
            } else {
                backToTopBtn.classList.remove('visible');
            }
        }
    }, { passive: true });

    /* Header hide/reveal is a desktop behavior only. On phones the header is
       a different layout altogether (23-mobile-header-pwa.css) and this file
       must leave it untouched, so the hiding listener is not even attached
       below the breakpoint. The media query is re-consulted when a window
       crosses 900px (resized desktop window, rotated tablet) so neither
       width ever inherits the other's behavior. */
    const desktopHeader = window.matchMedia('(min-width: 900px)');
    const onHeaderScroll = () => {
        const currentScrollY = window.scrollY;
        if (currentScrollY > lastScrollY && currentScrollY > 120) {
            header.classList.add('header-hidden');
        } else {
            header.classList.remove('header-hidden');
        }
        lastScrollY = currentScrollY;
    };
    const syncHeaderListener = () => {
        if (!header) return;
        if (desktopHeader.matches) {
            lastScrollY = window.scrollY;
            window.addEventListener('scroll', onHeaderScroll, { passive: true });
        } else {
            window.removeEventListener('scroll', onHeaderScroll);
            /* Crossing down must not leave a hidden header behind. */
            header.classList.remove('header-hidden');
        }
    };
    if (header) {
        syncHeaderListener();
        if (desktopHeader.addEventListener) {
            desktopHeader.addEventListener('change', syncHeaderListener);
        }
    }

    if (backToTopBtn) {
        backToTopBtn.addEventListener('click', () => {
            window.scrollTo({ top: 0, behavior: 'smooth' });
            document.body.setAttribute('tabindex', '-1');
            document.body.focus({ preventScroll: true });
        });
    }
