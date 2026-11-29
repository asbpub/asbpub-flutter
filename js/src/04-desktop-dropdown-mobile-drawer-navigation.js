    // ==========================================================================
    // 02. Desktop Dropdown & Mobile Drawer Navigation
    // ==========================================================================

    // Desktop Dropdowns
    const dropdownBtns = document.querySelectorAll('.nav-item > button.nav-link');
    dropdownBtns.forEach(btn => {
        btn.addEventListener('click', (e) => {
            const isExpanded = btn.getAttribute('aria-expanded') === 'true';
            dropdownBtns.forEach(b => { if (b !== btn) b.setAttribute('aria-expanded', 'false'); });
            btn.setAttribute('aria-expanded', !isExpanded);
        });
    });

    document.addEventListener('click', (e) => {
        if (!e.target.closest('.nav-item')) {
            dropdownBtns.forEach(b => b.setAttribute('aria-expanded', 'false'));
        }
    });

    // Mobile Drawer
    const btnOpenCat = document.getElementById('btnOpenCategories');
    const catDrawer = document.getElementById('mobileCategoriesDrawer');
    const overlay = document.getElementById('drawerOverlay');

    function openDrawer() {
        if (catDrawer) catDrawer.classList.add('active');
        if (overlay) overlay.classList.add('active');
        // The drawer has no close button of its own; the overlay closes it.
        // Focus moves to the panel so the keyboard and the screen reader
        // follow the eye into it.
        if (catDrawer) {
            catDrawer.setAttribute('tabindex', '-1');
            catDrawer.focus();
        }
        document.body.classList.add('asb-modal-lock');
        document.body.classList.add('mobile-drawer-open');
    }

    function closeDrawer() {
        if (catDrawer) catDrawer.classList.remove('active');
        if (overlay) overlay.classList.remove('active');
        if (btnOpenCat) btnOpenCat.focus();
        document.body.classList.remove('asb-modal-lock');
        document.body.classList.remove('mobile-drawer-open');
    }

    if (btnOpenCat) btnOpenCat.addEventListener('click', (e) => { e.preventDefault(); openDrawer(); });
    if (overlay) overlay.addEventListener('click', closeDrawer);

    // Mobile Accordions
    const accordions = document.querySelectorAll('.accordion-header');
    accordions.forEach(acc => {
        acc.addEventListener('click', () => {
            const item = acc.parentElement;
            const content = acc.nextElementSibling;
            const isExpanded = acc.getAttribute('aria-expanded') === 'true';

            if (!isExpanded) {
                accordions.forEach(otherAcc => {
                    if (otherAcc !== acc) {
                        const otherItem = otherAcc.parentElement;
                        const otherContent = otherAcc.nextElementSibling;
                        otherItem.classList.remove('active');
                        otherAcc.setAttribute('aria-expanded', 'false');
                        if (otherContent) otherContent.style.maxHeight = null;
                    }
                });
            }

            item.classList.toggle('active');
            acc.setAttribute('aria-expanded', !isExpanded);
            if (content.style.maxHeight) {
                content.style.maxHeight = null;
            } else {
                content.style.maxHeight = content.scrollHeight + "px";
            }
        });
    });

    // Mobile Bottom Nav Highlights
    const bottomNavBtns = document.querySelectorAll('.bottom-nav-btn:not(#btnOpenCategories)');

    bottomNavBtns.forEach(btn => {
        btn.addEventListener('click', (e) => {
            if (btn.getAttribute('href') === '#') {
                e.preventDefault();
            }

            if (btn.id === 'mobile-nav-search') return;

            document.querySelectorAll('.bottom-nav-btn').forEach(b => b.classList.remove('active'));
            btn.classList.add('active');

            closeMobileSearch();
        });
    });
