// ==========================================================================
// 04. Inline Smart Search System
// ==========================================================================
const searchInput = document.getElementById('inline-search-input');
const searchDropdown = document.getElementById('search-dropdown');
const searchResultsList = document.getElementById('search-results-list');
let searchIndex = null;

if (searchInput && searchResultsList) {
    searchInput.setAttribute('role', 'combobox');
    searchInput.setAttribute('aria-autocomplete', 'list');
    searchInput.setAttribute('aria-expanded', 'false');
    searchInput.setAttribute('aria-controls', 'search-results-list');
    searchResultsList.setAttribute('role', 'listbox');
    searchResultsList.setAttribute('aria-live', 'polite');
}

const loadSearchData = async () => {
    if (searchIndex !== null) return;
    try {
        const basePath = window.ASB_BASE_PATH || '/';
        const response = await fetch(`${basePath}search.json`);
        searchIndex = await response.json();
    } catch (error) {
        console.error("Error loading search index:", error);
        if (searchResultsList) {
            searchResultsList.innerHTML = '<li class="sr-empty" role="option">خطا در بارگذاری اطلاعات.</li>';
        }
    }
};

const normalizePersian = (text) => {
    if (!text) return '';
    return String(text)
        .replace(/ي/g, 'ی')
        .replace(/ك/g, 'ک')
        .replace(/[آأإ]/g, 'ا')
        .replace(/[\s\u200C\u200B\-_،,./\\]/g, '')
        .toLowerCase();
};

if (searchInput && searchDropdown) {
    searchInput.addEventListener('focus', () => {
        loadSearchData();
        if (searchInput.value.trim() !== '') {
            searchDropdown.classList.add('active');
            searchInput.setAttribute('aria-expanded', 'true');
        }
    });

    searchInput.addEventListener('input', (e) => {
        const rawQuery = e.target.value.trim();
        const query = normalizePersian(rawQuery);

        searchResultsList.innerHTML = '';

        if (rawQuery === '') {
            searchDropdown.classList.remove('active');
            searchInput.setAttribute('aria-expanded', 'false');
            return;
        }

        searchDropdown.classList.add('active');
        searchInput.setAttribute('aria-expanded', 'true');

        if (!searchIndex) {
            searchResultsList.innerHTML = '<li class="sr-empty" role="option" aria-busy="true">در حال جست‌وجو...</li>';
            return;
        }

        const results = searchIndex.filter(post => {
            const matchTitle = normalizePersian(post.title).includes(query);
            const matchAuthor = normalizePersian(post.author).includes(query);
            const matchCategory = normalizePersian(post.category).includes(query);
            const matchTags = Array.isArray(post.tags) ? post.tags.some(tag => normalizePersian(tag).includes(query)) : false;
            return matchTitle || matchAuthor || matchCategory || matchTags;
        });

        if (results.length > 0) {
            results.forEach((post) => {
                const li = document.createElement('li');
                li.setAttribute('role', 'option');

                /* The bullet is a separator, so it only belongs between two
                   things. A gathered piece or a translation has no author,
                   and the old line printed the separator anyway: a stray dot
                   sitting alone in front of the category. The parts are
                   collected first and the bullet is put between whatever
                   actually survives; with nothing left, the whole line goes. */
                const meta = [post.author, post.category]
                    .map(part => (part == null ? '' : String(part).trim()))
                    .filter(Boolean)
                    .map(escapeHTML)
                    .join(' &bull; ');

                li.innerHTML = `
                        <a href="${escapeHTML(post.url)}">
                            <span class="sr-title">${escapeHTML(post.title)}</span>
                            ${meta ? `<span class="sr-meta">${meta}</span>` : ''}
                        </a>
                    `;
                searchResultsList.appendChild(li);
            });
        } else {
            searchResultsList.innerHTML = '<li class="sr-empty" role="option">متأسفانه نتیجه‌ای یافت نشد.</li>';
        }
    });

    document.addEventListener('click', (e) => {
        if (!searchInput.contains(e.target) && !searchDropdown.contains(e.target)) {
            searchDropdown.classList.remove('active');
            searchInput.setAttribute('aria-expanded', 'false');
        }
    });

    searchInput.addEventListener('keydown', (e) => {
        if (e.key === 'Escape') {
            searchDropdown.classList.remove('active');
            searchInput.setAttribute('aria-expanded', 'false');
            searchInput.blur();
        }
    });
}

const mobileNavSearchBtn = document.getElementById('mobile-nav-search');
const searchContainerDiv = document.querySelector('.search-container');

const closeMobileSearch = () => {
    if (!searchContainerDiv || !searchContainerDiv.classList.contains('active-mobile-search')) return;

    searchContainerDiv.classList.remove('active-mobile-search');

    if (searchDropdown) {
        searchDropdown.classList.remove('active');
    }

    if (searchInput) {
        searchInput.setAttribute('aria-expanded', 'false');
        searchInput.blur();
    }

    if (mobileNavSearchBtn) {
        mobileNavSearchBtn.classList.remove('active');
    }
};
let mobileSearchOpenedAt = 0;
let mobileSearchLastY = window.scrollY;

if (mobileNavSearchBtn && searchContainerDiv && searchInput) {
    mobileNavSearchBtn.addEventListener('click', (e) => {
        e.preventDefault();

        const isCurrentlyActive = searchContainerDiv.classList.contains('active-mobile-search');

        if (isCurrentlyActive) {
            closeMobileSearch();
        } else {
            mobileNavSearchBtn.classList.add('is-activating');
            mobileNavSearchBtn.addEventListener('animationend', () => {
                mobileNavSearchBtn.classList.remove('is-activating');
            }, { once: true });

            if (header) header.classList.remove('header-hidden');
            searchContainerDiv.classList.add('active-mobile-search');
            mobileNavSearchBtn.classList.add('active');
            mobileSearchOpenedAt = Date.now();
            mobileSearchLastY = window.scrollY;

            setTimeout(() => {
                searchInput.focus();
            }, 300);
        }
    });
    window.addEventListener('scroll', () => {
        if (!searchContainerDiv.classList.contains('active-mobile-search')) return;

        /* The box closes when the reader scrolls it away on purpose --
           downward, with intent. The scroll that focusing the input itself
           causes (up toward the header on a phone, mid-scroll) must not
           count, or the box would shut the very instant it opened -- which
           is exactly why the first tap used to look like it did nothing. */
        const y = window.scrollY;
        const dy = y - mobileSearchLastY;
        mobileSearchLastY = y;
        if (dy > 2 && y > 50 && Date.now() - mobileSearchOpenedAt > 700) {
            closeMobileSearch();
        }
    }, { passive: true });
}