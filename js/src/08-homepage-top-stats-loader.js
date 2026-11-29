    // ==========================================================================
    // 06. Homepage Top Stats Loader
    // ==========================================================================
    const mostViewedContainer = document.getElementById('most-viewed-container');
    const mostLikedContainer = document.getElementById('most-liked-container');

    /* On phones the two ranked lists share one block: a two-button switch
       built from the blocks' own headings. The stylesheet shows it only
       below 900px; on desktop both blocks stay side by side as before. */
    const rankSidebar = mostViewedContainer ? mostViewedContainer.closest('.editorial-sidebar') : null;
    if (rankSidebar && mostLikedContainer) {
        const rankBlocks = [mostViewedContainer, mostLikedContainer].map(c => c.closest('.side-block'));
        if (rankBlocks[0] && rankBlocks[1]) {
            const rankSwitch = document.createElement('div');
            rankSwitch.className = 'side-switch';
            const rankButtons = rankBlocks.map((block, i) => {
                block.classList.add('is-ranked');
                const heading = block.querySelector('.side-title');
                const btn = document.createElement('button');
                btn.type = 'button';
                btn.className = 'archive-sort-btn';
                btn.textContent = heading ? heading.textContent : '';
                btn.addEventListener('click', () => showRank(i));
                rankSwitch.appendChild(btn);
                return btn;
            });
            const showRank = (active) => {
                rankBlocks.forEach((block, i) => {
                    block.classList.toggle('is-off', i !== active);
                    rankButtons[i].classList.toggle('is-active', i === active);
                    rankButtons[i].setAttribute('aria-pressed', i === active ? 'true' : 'false');
                });
            };
            rankSidebar.insertBefore(rankSwitch, rankBlocks[0]);
            rankSidebar.classList.add('has-switch');
            showRank(0);
        }
    }

    const renderPostCard = (post, index) => {
        const safeTitle = escapeHTML(post.title);
        const safeAuthor = escapeHTML(post.author);
        const safeUrl = escapeHTML(post.url);
        const safeCover = escapeHTML(post.cover);
        const padded = String(index + 1).padStart(2, '0');
        const rank = typeof toPersianDigits === 'function' ? toPersianDigits(padded) : padded;
        const thumb = post.cover
            ? `<span class="rank-thumb"><img src="${safeCover}" alt="" loading="lazy" decoding="async" aria-hidden="true"></span>`
            : '';
        return `
            <a class="rank-item" href="${safeUrl}">
                <span class="rank-number">${rank}</span>
                ${thumb}
                <span class="rank-text">
                    <span class="rank-title">${safeTitle}</span>
                    <span class="rank-author">${safeAuthor}</span>
                </span>
            </a>
        `;
    };

    if (mostViewedContainer && mostLikedContainer) {
        const loadHomepageStats = async () => {
            mostViewedContainer.setAttribute('aria-busy', 'true');
            mostLikedContainer.setAttribute('aria-busy', 'true');
            try {
                const response = await fetch(`/api/top`);
                if (!response.ok) throw new Error("Failed to fetch top stats");

                const stats = await response.json();

                /* The lists are kept by the worker, and an entry it wrote while
                   it could not read the catalogue has no title or an old .jpg
                   cover that no longer exists. The page's own catalogue knows
                   every work by its first address (key), so each entry takes
                   its title, author, cover and short address from there. */
                try {
                    const res = await fetch(`${window.ASB_BASE_PATH || '/'}data/books.json`);
                    const books = res.ok ? await res.json() : [];
                    const byKey = new Map();
                    (Array.isArray(books) ? books : []).forEach(b => {
                        if (b && b.key) byKey.set(b.key, b);
                        if (b && b.url) byKey.set(b.url, b);
                    });
                    const fill = (item) => {
                        const b = item && byKey.get(item.url);
                        if (!b) return item;
                        return Object.assign({}, item, {
                            title: b.title || item.title,
                            author: b.author || item.author,
                            cover: b.cover || item.cover,
                            url: b.url || item.url
                        });
                    };
                    stats.topViews = (stats.topViews || []).map(fill);
                    stats.topLikes = (stats.topLikes || []).map(fill);
                } catch (e) { /* the worker's own entries stay as they are */ }

                if (stats.topViews && stats.topViews.length > 0) {
                    mostViewedContainer.innerHTML = stats.topViews.slice(0, 5).map(renderPostCard).join('');
                } else {
                    mostViewedContainer.innerHTML = '<div style="padding: 1rem; color: var(--text-muted-on-dark);">هنوز آماری ثبت نشده‌است.</div>';
                }

                if (stats.topLikes && stats.topLikes.length > 0) {
                    mostLikedContainer.innerHTML = stats.topLikes.slice(0, 5).map(renderPostCard).join('');
                } else {
                    mostLikedContainer.innerHTML = '<div style="padding: 1rem; color: var(--text-muted-on-dark);">هنوز محبوبیتی ثبت نشده‌است.</div>';
                }

            } catch (error) {
                console.error("Error loading homepage stats:", error);
                const errorHtml = '<div style="padding: 1rem; color: var(--text-muted-on-dark);">خطا در دریافت آمار.</div>';
                mostViewedContainer.innerHTML = errorHtml;
                mostLikedContainer.innerHTML = errorHtml;
            } finally {
                mostViewedContainer.setAttribute('aria-busy', 'false');
                mostLikedContainer.setAttribute('aria-busy', 'false');
            }
        };

        loadHomepageStats();
    }
