// ==========================================================================
// 34. Access Badges
// ==========================================================================
// Listing pages are static, so the paid pill is baked in at build time. For a
// signed-in reader this swaps the pill to say what they actually hold, because
// "خریده‌اید" is a story about a payment and the reader may have come by the
// work another way: opened a friend's code, or written the book themselves.
// The map is cached in localStorage, so the swap runs the moment the DOM is
// ready instead of after a network round trip. The cache only applies once a
// live session is confirmed, so a reader who has signed out never sees a stale
// badge. "saved" is excluded on purpose: it never unlocks the paywall, so it
// must not unlock the badge either.

const ACCESS_CACHE_KEY = 'asb_owned_slugs';
/* The cache belongs to one account, not to the device. A shared browser that
   signs out of one reader and into another must not paint the first reader's
   library over the second one's cards. */
const accessCacheKey = (uid) => `${ACCESS_CACHE_KEY}:${uid}`;

const ACCESS_PILLS = {
    purchase: {
        cls: 'access-owned',
        text: 'خریده‌اید',
        icon: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M20 6 9 17l-5-5"></path></svg>'
    },
    gift: {
        cls: 'access-gift',
        text: 'هدیه',
        icon: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">'
            + '<rect x="3" y="8" width="18" height="4" rx="1"></rect><path d="M12 8v13"></path>'
            + '<path d="M19 12v7a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2v-7"></path>'
            + '<path d="M7.5 8a2.5 2.5 0 0 1 0-5C11 3 12 8 12 8s1-5 4.5-5a2.5 2.5 0 0 1 0 5"></path></svg>'
    },
    creator: {
        cls: 'access-creator',
        text: 'اثر شما',
        icon: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">'
            + '<path d="M12 20h9"></path><path d="M16.5 3.5a2.12 2.12 0 0 1 3 3L7 19l-4 1 1-4Z"></path></svg>'
    },
    other: {
        cls: 'access-owned',
        text: 'دسترسی فعال',
        icon: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M20 6 9 17l-5-5"></path></svg>'
    }
};

/* A row in entitlements can already carry the admin type; it is the same
   kind of access as the site-wide door and reads the same on a chip. */
ACCESS_PILLS.admin = ACCESS_PILLS.other;

const readAccessCache = (key) => {
    try {
        const raw = JSON.parse(localStorage.getItem(key) || '{}');
        return raw && typeof raw === 'object' && !Array.isArray(raw) ? raw : {};
    } catch (e) {
        return {};
    }
};

const applyAccessPills = (bySlug) => {
    if (!bySlug) return;
    const slugs = Object.keys(bySlug);
    if (!slugs.length) return;
    document.querySelectorAll('.access-pill.access-paid[data-slug]').forEach(pill => {
        const held = bySlug[pill.dataset.slug];
        if (!held) return;
        const kind = ACCESS_PILLS[held.access_type] || ACCESS_PILLS.other;
        pill.classList.remove('access-paid');
        pill.classList.add(kind.cls);
        pill.innerHTML = `${kind.icon} ${kind.text}`;
    });
};

/* An administrator holds the whole catalogue without a row in entitlements,
   so there is no slug list to look up -- every paid pill on the page is
   theirs. The pill says «دسترسی فعال» rather than «خریده‌اید», because no
   payment happened; the Worker still answers the paywall, and this only
   stops the card from asking for money a reader does not owe. */
const paintAdminPills = () => {
    if (!window.asbAdmin || !window.asbAdmin.isAdmin) return;
    const kind = ACCESS_PILLS.other;
    document.querySelectorAll('.access-pill[data-slug]').forEach(pill => {
        pill.classList.remove('access-paid', 'access-gift', 'access-creator', 'access-owned');
        pill.classList.add(kind.cls);
        pill.innerHTML = `${kind.icon} ${kind.text}`;
    });
};

const loadAccess = async () => {
    if (!window.asbSupabase) return null;
    try {
        const { data } = await window.asbSupabase.auth.getSession();
        if (!data || !data.session) {
            try { localStorage.removeItem(ACCESS_CACHE_KEY); } catch (e) { }
            return null;
        }

        const cacheKey = accessCacheKey(data.session.user.id);
        /* The unscoped key predates per-account caching; it has no name on it,
           so it is cleared instead of guessed at. */
        try { localStorage.removeItem(ACCESS_CACHE_KEY); } catch (e) { }
        applyAccessPills(readAccessCache(cacheKey));
        paintAdminPills();

        /* The sender's name is a column the database may not have yet: the
           gift migration is applied by hand, and the site is sometimes ahead of
           it. Asking for a column that is not there fails the whole request, so
           the narrower question is asked next -- and a reader without that
           column still gets their badges, only without a name on them. */
        const askedFor = [
            'content_slug, access_type, sender_name',
            'content_slug, access_type',
            'content_slug'
        ];
        let rows = null;
        for (const select of askedFor) {
            const { data: ents, error } = await window.asbSupabase
                .from('entitlements')
                .select(select)
                .eq('user_id', data.session.user.id)
                .neq('access_type', 'saved');
            if (error) continue;
            rows = ents || [];
            break;
        }
        if (!rows) return null;

        const bySlug = {};
        rows.forEach(row => {
            bySlug[row.content_slug] = {
                access_type: row.access_type || 'purchase',
                sender_name: row.sender_name || null
            };
        });
        try { localStorage.setItem(cacheKey, JSON.stringify(bySlug)); } catch (e) { }
        applyAccessPills(bySlug);
        paintAdminPills();
        return bySlug;
    } catch (e) {
        return null;
    }
};

/* The admin answer arrives on its own schedule -- before or after the
   entitlement query above -- so the chips are repainted when it lands
   rather than trusting the order of two network trips. */
document.addEventListener('asb:site-admin', (e) => {
    if (e.detail && e.detail.isAdmin) paintAdminPills();
});

/* 41 and 42 call this the moment a gift is opened: the reader who redeems a
   code has a new shelf a page later, and a badge that stays «خریده‌اید» until
   the next reload says the site did not notice. */
/* What the button on the work page says once a reader holds the work. Same
   three words the card chips are made of, so the page and the shelf never tell
   two stories about one entitlement -- a gifted copy says so in both places. */
const ownedLabel = (kind, senderName) => {
    if (kind === 'creator') return 'شما پدیدآورنده‌ی این اثر هستید';
    if (kind === 'gift') return senderName ? `هدیه از طرف ${senderName}` : 'هدیه';
    if (kind && kind !== 'purchase') return 'دسترسی این اثر برای شما فعال است';
    return null;
};

window.asbAccess = { reload: loadAccess, ownedLabel };

loadAccess();
