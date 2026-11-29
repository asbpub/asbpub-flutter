    // ==========================================================================
    // 22. Archive Sort Controls
    // ==========================================================================

    /* All / free / for sale. Cards are only hidden, never moved, so the sort
       above keeps working on the full list and the filter on top of it. */
    const archiveFilter = document.querySelector('.archive-filter');
    if (archiveFilter) {
        const filterButtons = archiveFilter.querySelectorAll('.archive-sort-btn');
        filterButtons.forEach(btn => {
            btn.addEventListener('click', () => {
                filterButtons.forEach(b => {
                    b.classList.remove('is-active');
                    b.setAttribute('aria-pressed', 'false');
                });
                btn.classList.add('is-active');
                btn.setAttribute('aria-pressed', 'true');
                const want = btn.dataset.filter;
                document.querySelectorAll('.content-grid .book-card').forEach(card => {
                    card.classList.toggle('is-filtered-out', want !== 'all' && card.dataset.access !== want);
                });
            });
        });
    }
    const archiveSort = document.querySelector('.archive-sort');
    if (archiveSort) {
        const grid = document.querySelector('.content-grid');
        const buttons = archiveSort.querySelectorAll('.archive-sort-btn');
        if (grid) {
            const originalOrder = Array.from(grid.querySelectorAll('.book-card'));
            let statsLoaded = false;
            const applySort = (mode) => {
                let ordered;
                if (mode === 'views') {
                    ordered = originalOrder.slice().sort(
                        (a, b) => Number(b.dataset.views || 0) - Number(a.dataset.views || 0)
                    );
                } else {
                    ordered = originalOrder;
                }
                ordered.forEach(card => grid.appendChild(card));
            };
            const loadStats = async () => {
                if (statsLoaded) return;
                try {
                    const response = await fetch('/api/stats');
                    if (!response.ok) return;
                    const map = await response.json();
                    originalOrder.forEach(card => {
                        const entry = map[card.dataset.url];
                        if (entry) {
                            card.dataset.views = entry.views || 0;
                            card.dataset.likes = entry.likes || 0;
                        }
                    });
                    statsLoaded = true;
                } catch (error) {
                    console.error('Failed to load archive stats:', error);
                }
            };
            buttons.forEach(btn => {
                btn.addEventListener('click', async () => {
                    buttons.forEach(b => {
                        b.classList.remove('is-active');
                        b.setAttribute('aria-pressed', 'false');
                    });
                    btn.classList.add('is-active');
                    btn.setAttribute('aria-pressed', 'true');
                    const mode = btn.dataset.sort;
                    if (mode === 'views') await loadStats();
                    applySort(mode);
                });
            });
        }
    }
