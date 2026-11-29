    // ==========================================================================
    // 05. Story Interactions
    // ==========================================================================
    const viewCountEl = document.getElementById('view-count');
    const likeCountEl = document.getElementById('like-count');
    const likeBtn = document.getElementById('like-btn');

    /* The work's key, not the address bar: a work moved to a short address
       keeps its views, likes and comments under the address it was first
       published at (00c-work-key.top.js). */
    let currentPath = window.asbWorkKey || window.location.pathname
        .replace(/\/index\.html$/, '')
        .replace(/\.html$/, '')
        .replace(/\/$/, '');

    if (currentPath === '') currentPath = '/';

    if (viewCountEl && likeCountEl && likeBtn) {
        // Read the work's details from the template's own metadata block. The
        // old code hunted for them by CSS class, so redesigning the page left
        // every new work recorded as "بدون عنوان" in the popular lists. The
        // class lookups stay as a fallback for pages not yet rebuilt.
        const workMeta = document.getElementById('work-meta');
        const metaOf = (key, selector) => {
            const fromData = workMeta ? (workMeta.dataset[key] || '').trim() : '';
            if (fromData) return fromData;
            const el = selector ? document.querySelector(selector) : null;
            return el ? (el.innerText || '').trim() : '';
        };

        const storyTitle = metaOf('title', 'h1') || "بدون عنوان";
        const storyAuthor = metaOf('author', '.byline-author');
        const storyDate = metaOf('date', '.meta-date time');
        const coverImg = document.querySelector('.content-cover img, .hero img, .story-cover');
        const storyCover = (workMeta && workMeta.dataset.cover) || (coverImg ? coverImg.src : "");

        const likeStorageKey = `liked_${currentPath}`;
        const viewStorageKey = `viewed_${currentPath}`;
        const visitorIdKey = 'asb_visitor_id';
        /* Guarded, like everything else that touches storage at the top of a
           file. A browser set to block site data throws on the read, and a
           throw here takes every file below this one in the bundle with it. */
        let visitorId = safeGetStorage(visitorIdKey);
        if (!visitorId) {
            visitorId = (crypto && crypto.randomUUID) ? crypto.randomUUID() : String(Math.random()).slice(2);
            safeSetStorage(visitorIdKey, visitorId);
        }

        let hasLiked = safeGetStorage(likeStorageKey) === 'true';
        let hasViewed = safeGetStorage(viewStorageKey) === 'true';

        if (hasLiked) {
            likeBtn.classList.add('liked');
            likeBtn.setAttribute('aria-label', 'لغو پسندیدن');
        }

        const registerView = async () => {
            const actionType = hasViewed ? 'get_stats' : 'add_view';
            try {
                const response = await fetch(`/api/view`, {
                    method: 'POST',
                    headers: { 'Content-Type': 'application/json' },
                    body: JSON.stringify({
                        url: currentPath, title: storyTitle, author: storyAuthor, cover: storyCover, date: storyDate,
                        action: actionType, visitorId
                    })
                });

                if (response.ok) {
                    const stats = await response.json();
                    let fetchedViews = parseInt(stats.views) || 0;
                    let fetchedLikes = parseInt(stats.likes) || 0;

                    if (hasLiked && fetchedLikes === 0) {
                        fetchedLikes = 1;
                    }

                    viewCountEl.innerText = toPersianDigits(fetchedViews);
                    likeCountEl.innerText = toPersianDigits(fetchedLikes);

                    if (actionType === 'add_view') {
                        safeSetStorage(viewStorageKey, 'true');
                    }
                }
            } catch (error) {
                console.error("Failed to register view/fetch stats:", error);
                viewCountEl.innerText = "-";
                likeCountEl.innerText = "-";
            }
        };

        registerView();

        let storyLikeTimeout;
        likeBtn.addEventListener('click', () => {
            const isCurrentlyLiked = likeBtn.classList.contains('liked');
            const action = isCurrentlyLiked ? 'unlike' : 'like';

            if (action === 'like') {
                safeSetStorage(likeStorageKey, 'true');
                hasLiked = true;
                likeBtn.classList.add('liked');
                likeBtn.setAttribute('aria-label', 'لغو پسندیدن');
            } else {
                safeRemoveStorage(likeStorageKey);
                hasLiked = false;
                likeBtn.classList.remove('liked');
                likeBtn.setAttribute('aria-label', 'پسندیدن این مطلب');
            }

            let currentLikesStr = likeCountEl.innerText;
            let currentLikesEng = currentLikesStr.replace(/[۰-۹]/g, d => '۰۱۲۳۴۵۶۷۸۹'.indexOf(d));
            let currentLikes = parseInt(currentLikesEng) || 0;

            let newLikes = action === 'like' ? currentLikes + 1 : Math.max(0, currentLikes - 1);
            likeCountEl.innerText = toPersianDigits(newLikes);

            clearTimeout(storyLikeTimeout);
            storyLikeTimeout = setTimeout(async () => {
                try {
                    const response = await fetch(`/api/like`, {
                        method: 'POST',
                        headers: { 'Content-Type': 'application/json' },
                        body: JSON.stringify({
                            url: currentPath, title: storyTitle, author: storyAuthor, cover: storyCover, date: storyDate,
                            action: action, visitorId
                        })
                    });

                    if (response.ok) {
                        const serverStats = await response.json();
                        const finalLikes = serverStats.likes > 0 ? serverStats.likes : newLikes;
                        likeCountEl.innerText = toPersianDigits(finalLikes);
                    }
                } catch (error) {
                    console.error("Failed to sync like with server:", error);
                }
            }, 500);
        });
    }
