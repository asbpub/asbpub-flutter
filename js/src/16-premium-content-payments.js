// ==========================================================================
// 14. Premium Content & Payments
// ==========================================================================

(async () => {
    const paywallOverlay = document.getElementById('paywall-overlay');
    const premiumContainer = document.getElementById('premium-content-container');
    const lockedWrapper = document.querySelector('.is-premium-locked');

    const buyBtn = document.getElementById('purchase-premium-btn');
    const verifyPaymentBtn = document.getElementById('verify-payment-btn');

    const paymentModalOverlay = document.getElementById('payment-modal-overlay');
    const closePaymentBtn = document.getElementById('close-payment-modal');

    // Modal closing logic
    if (closePaymentBtn && paymentModalOverlay) {
        const closePayment = () => {
            paymentModalOverlay.setAttribute('aria-hidden', 'true');
            paymentModalOverlay.classList.remove('active');
            document.body.classList.remove('asb-modal-lock');
        };
        closePaymentBtn.addEventListener('click', closePayment);
        paymentModalOverlay.addEventListener('click', (e) => {
            if (e.target === paymentModalOverlay) closePayment();
        });
    }

    if (!premiumContainer || !lockedWrapper) {
        return;
    }
    window.isPremiumReader = true;

    const notify = (msg) => {
        if (typeof window.asbToast === 'function') window.asbToast(msg);
        else alert(msg);
    };

    const authHeaders = async () => {
        const h = { 'Content-Type': 'application/json' };
        try {
            const { data } = await window.asbSupabase.auth.getSession();
            if (data && data.session) h['Authorization'] = `Bearer ${data.session.access_token}`;
        } catch (e) { }
        return h;
    };

    let currentSlug = window.location.pathname.replace(/^\/|\/$/g, '').split('/').pop().replace('.html', '');
    if (!currentSlug) currentSlug = 'home';

    // Declared here because openPayment above needs it. The real polling
    // machinery is further down.
    let pollTimer = null;
    let pollOnVisible = null;
    const stopPolling = () => {
        if (pollTimer) { clearInterval(pollTimer); pollTimer = null; }
        if (pollOnVisible) { document.removeEventListener('visibilitychange', pollOnVisible); pollOnVisible = null; }
    };

    /* The payment is card-to-card only now. Daramat was taken off the paid
       flow (it stays on free works as the tip box, which needs none of this
       machinery), so there is no gateway tab to open, watch, or close. */

    let currentChunkIndex = 0;
    let isFetchingChunk = false;
    window.hasReachedEnd = false;
    let chunkObserver = null;
    /* A saved copy that ran out before the work did. The page says so once,
       and stops asking a device that has already answered. */
    let offlineIncomplete = false;

    const cachedUserId = () => {
        try {
            const session = typeof window.asbCachedSession === 'function' ? window.asbCachedSession() : null;
            return session && session.user ? session.user.id : '';
        } catch (e) { return ''; }
    };

    /* M-05: the paywall is a door to a purchase, and there is no purchase to
       make in a tunnel. What the reader needs instead is the truth about the
       copy on their device, in the one sentence the offline shelf uses. */
    const showOfflineIncomplete = () => {
        offlineIncomplete = true;
        window.hasReachedEnd = true;
        if (lockedWrapper) lockedWrapper.classList.remove('is-premium-locked');
        if (paywallOverlay) paywallOverlay.remove();
        if (document.getElementById('premium-offline-notice')) return;
        const notice = document.createElement('p');
        notice.id = 'premium-offline-notice';
        notice.className = 'premium-offline-notice';
        notice.textContent = 'نسخه‌ی آفلاین این اثر کامل نیست؛ برای بارگیری دوباره به اینترنت وصل شوید.';
        premiumContainer.appendChild(notice);
    };

    /* Showing "waiting for payment" overwrites the dialog's innerHTML, which
       destroys the two payment buttons for good. A reader whose payment failed,
       or who simply closed the gateway tab, then pressed buy again and got the
       same dead waiting screen with the same old tracking code, and the only
       way out was reloading the page.

       So the dialog's original markup is kept from the start and put back every
       time the dialog opens. innerHTML replaces the elements, so the listeners
       have to be attached again with it -- that is what wirePaymentDialog does. */
    const paymentModalBox = paymentModalOverlay
        ? paymentModalOverlay.querySelector('.auth-modal-box')
        : null;
    const paymentModalPristine = paymentModalBox ? paymentModalBox.innerHTML : '';
    const paymentModalLabelledBy = paymentModalBox
        ? paymentModalBox.getAttribute('aria-labelledby')
        : '';
    /* The control that opened the payment screen. The gratitude card returns
       focus to it when it closes; the payment can also open by itself (a code
       left waiting on the device), and then there is nothing to go back to. */
    let paymentOpener = null;
    let wirePaymentDialog = () => { };

    /* Which of the two stories the dialog is currently telling. It is decided
       here rather than asked of the gift module, because this file is the one
       that puts a body into the box -- and the money sentences, the payload and
       the receipt all have to agree about whose purchase this is. */
    let giftBody = false;

    const resetPaymentDialog = (bodyHtml) => {
        if (!paymentModalBox) return;
        const wanted = bodyHtml || paymentModalPristine;
        if (!wanted) return;
        giftBody = !!bodyHtml;
        /* Every opening starts from the retail dialog, never from whatever the
           last payment left on screen -- the centred thanks is one state of
           this overlay, not its new default. */
        paymentModalOverlay.classList.remove('is-thanks');
        if (paymentModalLabelledBy) {
            paymentModalBox.setAttribute('aria-labelledby', paymentModalLabelledBy);
        }
        paymentModalBox.innerHTML = wanted;
        wirePaymentDialog();
        markPreferredLane();
    };

    /* One choice, two lanes. A work sold abroad offers four cards on the
       paywall -- base and special in euro, base and special in toman -- and
       exactly one of them is selected at a time. The tier is what the worker
       charges on either rail; the lane is only which row of the chooser the
       reader had in mind, and a toman-only paywall carries no data-lane at
       all, so it reads as the domestic one. */
    const selectedTierBtn = () => document.querySelector('.paywall-tier-btn.active');
    const selectedTier = () => (selectedTierBtn() || {}).dataset?.tier || 'base';
    const selectedLane = () => (selectedTierBtn() || {}).dataset?.lane || 'rial';

    /* Restoring the dialog wipes its classes with it, so the preferred row is
       painted every time the chooser is rebuilt rather than once on click. */
    const markPreferredLane = () => {
        const wanted = selectedLane() === 'eur' ? 'pay-paypal-btn' : 'pay-telegram-btn';
        document.querySelectorAll('.pay-option').forEach((row) => {
            row.classList.toggle('is-preferred', row.id === wanted);
        });
    };

    /* The cards are plain page markup, present before anybody signs in, so
       they are wired here rather than inside the signed-in block further down
       -- there, a guest returned early and the four cards sat listener-less,
       which read as "the tier picker does nothing". One card is always lit, so
       the amount the reader sees chosen is the amount selectedTier() sends. */
    document.querySelectorAll('.paywall-tier-btn').forEach((btn) => {
        btn.addEventListener('click', () => {
            document.querySelectorAll('.paywall-tier-btn').forEach((b) => b.classList.remove('active'));
            btn.classList.add('active');
            markPreferredLane();
        });
    });

    /* "تازه‌سازی صفحه" is the plain reload it says on the tin. Nothing is lost
       by reloading: a payment still waiting for the office is re-asked on the
       next load by the pending-code watch below, which opens the text by
       itself when the answer comes back yes. */
    const paywallRefreshBtn = document.getElementById('paywall-refresh-btn');
    if (paywallRefreshBtn) {
        paywallRefreshBtn.addEventListener('click', () => window.location.reload());
    }

    /* The chooser's subtitle claims a payment method, and before a row is
       pressed there is no method to claim. It is read off the shipped markup
       once -- so the sentence the template chose (the question when both rails
       exist, the domestic answer when only one does) stays written in one place
       and only ever comes back to this module as a value. Pressing a row
       replaces it with that row's method for as long as the order is being
       registered, and a request that never became an order gives it back. */
    const chooserLine = (() => {
        const d = document.getElementById('payment-modal-desc');
        return d ? d.textContent : '';
    })();
    const laneLine = (rail) => (rail === 'paypal'
        ? 'پرداخت از طریق پی‌پال انجام می‌شود.'
        : 'پرداخت کارت‌به‌کارت انجام می‌شود.');
    const setChooserLine = (provider) => {
        const d = document.getElementById('payment-modal-desc');
        if (!d || !chooserLine || giftBody) return;
        /* Once the chooser holds a single row there is no question left to
           ask, so a request for the neutral line names that row instead --
           which is also what a toman-only work ships anyway. */
        const rail = provider || (document.querySelectorAll('.pay-option').length === 1
            ? (document.getElementById('pay-paypal-btn') ? 'paypal' : 'telegram')
            : '');
        const text = rail ? laneLine(rail) : chooserLine;
        if (!text) return;
        d.hidden = false;
        d.textContent = text;
    };

    // Wire the buy buttons up front, before any async work
    const openPayment = (asGift) => {
        if (!paymentModalOverlay) return;
        /* Two dialogs, one overlay. The gift form is not a mode this screen
           switches into -- it is a different screen, and the reader who clicked
           «هدیه» should never be able to arrive at a purchase for themselves by
           forgetting to press a toggle. Everything after this point is the same
           money machine: the rails, the tiers, the order and the receipt.
           Only the boolean `true` opens the gift screen. Truthiness was read
           here once, and because the buy button passed its click event straight
           in, every ordinary purchase opened the gift form and checked out as a
           gift addressed to nobody. */
        const giftMode = asGift === true && !!window.asbGift;
        if (!paymentModalOverlay.classList.contains('active')) {
            paymentOpener = document.activeElement && document.activeElement !== document.body
                ? document.activeElement
                : null;
        }
        stopPolling();
        resetPaymentDialog(giftMode ? window.asbGift.bodyHTML() : '');
        narrowToChosenLane();
        paymentModalOverlay.setAttribute('aria-hidden', 'false');
        paymentModalOverlay.classList.add('active');
        /* The page behind a dialog does not scroll under the finger. */
        document.body.classList.add('asb-modal-lock');
    };
    /* «هدیه» has to reach this dialog from a work the reader already owns, and
       on such a page the buy button is deliberately dead -- it is a receipt, not
       a control. So the dialog is handed out as a function instead of only
       being wired to one button. 40-gift-checkout.js asks for the gift body by
       name. */
    window.asbOpenPayment = (asGift) => openPayment(asGift === true);
    const openAuth = () => {
        if (typeof window.asbOpenLoginModal === 'function') {
            window.asbOpenLoginModal();
            return;
        }
        const m = document.getElementById('auth-modal-overlay');
        if (!m) return;
        m.setAttribute('aria-hidden', 'false');
        m.classList.add('active');
        document.body.classList.add('asb-modal-lock');
    };
    /* The template picks the base label per state («پیش‌خرید این اثر» while
       upcoming, «مطالعه‌ی متن کامل» once released). Guests get a sign-in hint
       built on that state, and a signed-in reader on a released work sees the
       buy verb, since for them the payment dialog is one click away. */
    const buyBtnOriginalLabel = buyBtn ? buyBtn.innerText.trim() : '';
    const isPreorderBtn = buyBtnOriginalLabel.indexOf('پیش\u200cخرید') !== -1;

    /* The reader already picked a rail on the paywall card -- outside Iran or
       inside -- so on a released work the payment screen is not asked to pick
       it a second time: the row that does not match the lit card leaves, and
       the subtitle names the rail that stayed. The name field stays on every
       shape of this screen, because no order is ever registered without a
       depositor. A pre-order keeps both rows, and its question line with
       them: the money is moving months before the work does, and the office
       wants the method chosen here, next to the name. */
    const narrowToChosenLane = () => {
        /* A gift is bought by somebody who is not the person who will read it,
           and very often that somebody is abroad. The lit paywall card only says
           which rail the *reader* pays on for themselves, so carrying it into the
           gift screen and sawing the other row off would ask a sender in Tehran to
           gift a book to a friend in Berlin through a card-to-card transfer. The
           gift body keeps both rows and paints the one the reader pressed;
           markPreferredLane already lights it. */
        if (isPreorderBtn || giftBody) return;
        const rows = document.querySelectorAll('.pay-option');
        if (rows.length < 2) return;
        const rail = selectedLane() === 'eur' ? 'paypal' : 'telegram';
        const wanted = rail === 'paypal' ? 'pay-paypal-btn' : 'pay-telegram-btn';
        rows.forEach((row) => { if (row.id !== wanted) row.remove(); });
        setChooserLine(rail);
    };
    /* The chooser put back in whichever story it was telling. Restoring the saved
       markup alone drops a sender out of the gift form into a purchase for
       themselves without asking them, and narrowing it then removes the rail the
       gift screen exists to offer. */
    const restoreChooser = () => {
        resetPaymentDialog(giftBody && window.asbGift ? window.asbGift.bodyHTML() : '');
        narrowToChosenLane();
    };
    /* The automatic gateway, always tried before the dialog is drawn. It asks
       the same init route with one different word in the body; the worker
       decides whether this reader is in the enabled group and whether the
       price clears the gateway's floor, and any answer that is not a pay link
       puts the reader back on the dialog they know. One refusal is enough for
       this page: a switch that is off will not turn itself on between two
       presses, and a reader who has already fallen back to the card does not
       need the gateway asked again before every retry.

       The tracking code goes down before the page leaves, so the work page
       reads it on return and waits on it exactly as it waits on a card-to-card
       order. Nothing personal travels with the reader to BitPay: the body
       below is for our own worker, which hands the gateway only api, amount,
       redirect and factorId. */
    let gatewayDown = false;
    const gatewayStart = async (extra) => {
        if (gatewayDown) return false;
        let token = '';
        try {
            const { data } = await window.asbSupabase.auth.getSession();
            token = (data && data.session && data.session.access_token) || '';
        } catch (e) { }
        if (!token) return false;
        let answer = null;
        try {
            answer = await fetch('/api/payment/init', {
                method: 'POST',
                headers: {
                    'Content-Type': 'application/json',
                    'Authorization': `Bearer ${token}`
                },
                body: JSON.stringify({
                    slug: currentSlug,
                    type: 'bitpay',
                    contentType: 'story',
                    tier: selectedTier(),
                    returnTo: window.location.pathname + window.location.search,
                    ...(extra || {})
                })
            });
        } catch (e) { }
        const data = answer ? await answer.json().catch(() => ({})) : {};
        if (answer && answer.ok && data && typeof data.url === 'string' && data.url) {
            try { localStorage.setItem(`asb_pending_payment_${currentSlug}`, data.trackingCode); } catch (e) { }
            window.location.assign(data.url);
            return true;
        }
        gatewayDown = true;
        return false;
    };
    const wireBuy = async () => {
        let signedIn = false;
        try {
            if (window.asbSupabase) {
                const { data } = await window.asbSupabase.auth.getSession();
                signedIn = !!(data && data.session);
            }
        } catch (e) { }
        /* The euro lane is PayPal and PayPal is manual, so it goes straight to
           the dialog. The domestic lane asks the gateway first: a reader whose
           press reaches BitPay never sees a dialog, and the dialog is what
           waits on the other side of every refusal. */
        const handler = signedIn
            ? async () => {
                if (selectedLane() === 'eur') return openPayment();
                /* The press waits for the answer, so a second press in the
                   same breath must not start a second order. */
                if (buyBtn) buyBtn.style.pointerEvents = 'none';
                const sent = await gatewayStart();
                if (buyBtn) buyBtn.style.pointerEvents = 'auto';
                if (sent) return;
                openPayment();
            }
            : openAuth;
        if (buyBtn) {
            /* An onclick handler is called with the click event, and assigning
               openPayment directly sent that event in as its `asGift` argument.
               The button only ever means one thing: a purchase for the reader. */
            buyBtn.onclick = () => handler();
            if (!signedIn) {
                buyBtn.innerText = isPreorderBtn
                    ? 'برای پیش\u200cخرید این اثر ابتدا وارد شوید یا ثبت\u200cنام کنید'
                    : 'برای خرید و مطالعه\u200cی متن کامل لطفاً ابتدا وارد شوید یا ثبت\u200cنام کنید';
            } else if (!isPreorderBtn) {
                buyBtn.innerText = 'پرداخت';
            }
        }
    };
    wireBuy();

    /* The receipt state. A reader who already owns the work must never see
       a buy verb again: the template's label goes stale the moment the
       office approves an order this device knows nothing about, so
       ownership is asked from the worker on every load and every buy
       button -- landing proxies and the real one alike -- becomes a quiet
       confirmation instead. This is also the double-purchase guard: a
       button that no longer buys cannot buy twice.

       Which kind of access landed matters as much as the fact that one did.
       A translator is not a buyer, a gifted copy did not cost its reader
       anything, and naming the friend who sent it is the whole point of the
       label. The worker answers with the access type and, for a gift, the
       name the sender typed.

       The gift and creator words belong to 34-owned-pill-badges.js, which puts
       the same two facts on the card chip; a page that kept its own copy of
       them would be free to drift away from its own shelf. A plain purchase is
       the one label this file knows better, because only here it is known
       whether the reader bought a work that has not been released yet. */
    const ownedLabel = (kind, senderName) => {
        const byKind = window.asbAccess && window.asbAccess.ownedLabel
            ? window.asbAccess.ownedLabel(kind, senderName) : null;
        if (byKind) return byKind;
        return isPreorderBtn
            ? 'این اثر را پیش‌خرید کرده‌اید'
            : 'این اثر را خریده‌اید';
    };
    const markOwned = (kind, senderName) => {
        const label = ownedLabel(kind, senderName);
        document.querySelectorAll('[data-pl-buy]').forEach((b) => {
            b.disabled = true;
            b.textContent = label;
        });
        if (buyBtn) {
            buyBtn.disabled = true;
            buyBtn.onclick = null;
            buyBtn.textContent = label;
        }
    };
    const askOwnership = async () => {
        try {
            const { data } = await window.asbSupabase.auth.getSession();
            if (!data || !data.session) return;
            const res = await fetch(`/api/payment/owned?slug=${encodeURIComponent(currentSlug)}`, {
                headers: { 'Authorization': `Bearer ${data.session.access_token}` }
            });
            if (!res.ok) return; /* a refusal is not an answer */
            const info = await res.json().catch(() => ({}));
            if (info.owned) markOwned(info.accessType, info.senderName);
        } catch (e) { }
    };
    askOwnership();

    /* A reader who signs in on this page gets the page again, signed in.
       But a session that was already there and only took a moment to come
       back -- the return from the bank, a slow network refreshing the token --
       also arrives as SIGNED_IN, and reloading for it made the page jump
       just as the thank-you opened. A real sign-in takes the reader at least
       a few seconds (a code by SMS); in the first ones the page only asks
       again what the reader owns. */
    if (window.asbSupabase) {
        let wasSignedIn = null;
        const pageOpenedAt = Date.now();
        window.asbSupabase.auth.getSession().then(({ data }) => {
            wasSignedIn = !!(data && data.session);
        });
        window.asbSupabase.auth.onAuthStateChange((event, session) => {
            if (event !== 'SIGNED_IN' || !session || wasSignedIn !== false) return;
            if (Date.now() - pageOpenedAt < 5000) {
                wasSignedIn = true;
                askOwnership();
                return;
            }
            window.location.reload();
        });
    }

    // Chunk Loader System
    const createTriggerElement = () => {
        let trigger = document.getElementById('chunk-trigger');
        if (!trigger) {
            trigger = document.createElement('div');
            trigger.id = 'chunk-trigger';
            trigger.style.height = '10px';
            trigger.style.width = '100%';
        }
        return trigger;
    };

    /* Set when the server answers not_released: a pre-order work the reader
       owns whose release instant has not come. Asking again cannot help until
       then, so the reader stops and names the day instead. */
    let notReleased = false;

    const loadNextChunk = window.loadNextChunk = async () => {
        if (isFetchingChunk || hasReachedEnd || offlineIncomplete || notReleased) return;

        /* Offline the session is beside the point. There is no line to check it
           over and no endpoint a token could be sent to, yet the SDK can still
           be on the page: save() keeps a copy of it on the device so that
           nothing throws before the chunk loader runs. Asking that copy for a
           session in a tunnel either fails or hands back one that cannot be
           refreshed, and both used to end the load here -- with the text
           sitting in IndexedDB and nothing allowed to ask for it. */
        const offline = navigator.onLine === false && !!window.asbOffline;

        /* The SDK is only one of the two ways a chunk can arrive, so its absence
           is not a reason to stop: the device path needs no SDK at all. The page
           bootstrap already asks for a load when there is no SDK, and refusing it
           here meant a cached page whose SDK was blocked rendered nothing. */
        if (!window.asbSupabase && !window.asbOffline) return;

        let token = '';
        if (window.asbSupabase && !offline) {
            try {
                const { data: { session: freshSession } } = await window.asbSupabase.auth.getSession();
                /* A missing session no longer ends the load. With no token there is no
                   request worth sending, so the copy on the device is asked for
                   directly, below -- see the comment on "offline" above. */
                token = freshSession ? freshSession.access_token : '';
            } catch (e) {
                /* The session call itself can die on a dead network -- the same
                   tunnel the device copy exists for. No token, no request. */
                token = '';
            }
        }

        isFetchingChunk = true;

        const loader = document.createElement('div');
        loader.className = 'chunk-loader fade-in-up';
        loader.innerHTML = '<span style="color: var(--text-secondary); font-size: 0.9rem;">در حال بارگذاری ادامه‌ی متن...</span>';
        premiumContainer.appendChild(loader);

        try {
            /* The worker stays the authority while there is a line to ask over
               and a token to send: online, the answer arrives exactly as before
               and a saved copy never quietly stands in for an entitlement. The
               device is asked for only when the worker cannot answer -- no line,
               no session, a request that threw, or a response that refused. All
               a refused answer proves is that this request could not be checked,
               which is not the same thing as the reader not owning the text; and
               the copy can only ever be text they already pressed "بارگیری" on.
               See 15a-offline-library.js for where the copy comes from. The copy
               is filed under the path, not the slug: two works in different
               folders can end in the same slug, and the path is what the
               Cache API already keys the page by. */
            const fromDevice = async () => {
                if (!window.asbOffline) return null;
                /* H-02: only the reader the copy was filed for may open it.
                   getChunk() checks the record's owner; this guard keeps a
                   device with no remembered reader from asking at all. */
                if (!cachedUserId()) return null;
                try { return await window.asbOffline.getChunk(window.asbWorkKey || window.location.pathname, currentChunkIndex); }
                catch (e) { return null; }
            };

            let data = null;
            let status = 0;

            if (navigator.onLine === false || !token) {
                data = await fromDevice();
            } else {
                try {
                    const res = await fetch(`/api/content/chunk?slug=${currentSlug}&index=${currentChunkIndex}`, {
                        headers: { 'Authorization': `Bearer ${token}` }
                    });
                    status = res.status;
                    if (res.ok) data = await res.json();
                    else if (res.status === 403) {
                        const errBody = await res.json().catch(() => null);
                        notReleased = !!(errBody && errBody.error === 'not_released');
                    }
                } catch (e) {
                    /* The request itself failed -- a dead tunnel, a lost
                       signal mid-page. That is exactly the moment the copy
                       on the device is for. */
                    data = await fromDevice();
                }

                /* A refused answer is the same dead end wearing a status code:
                   401 when the token could not be checked, 403 when RLS or the
                   entitlement refused, 500 when the worker itself fell over. */
                if (!data) data = await fromDevice();
            }

            loader.remove();

            if (data) {

                if (data.end) {
                    hasReachedEnd = true;
                    /* The device answered "nothing more", and offline that is
                       not the end of the work -- it is the end of the copy. */
                    if (data.offline) showOfflineIncomplete();
                } else if (data.chunk) {
                    // Unlock UI on first chunk load
                    if (currentChunkIndex === 0) {
                        if (lockedWrapper) lockedWrapper.classList.remove('is-premium-locked');
                        if (paywallOverlay) paywallOverlay.remove();
                    }

                    // Inject content chunk
                    const chunkDiv = document.createElement('div');
                    chunkDiv.className = 'dynamic-chunk fade-in-up';
                    chunkDiv.innerHTML = data.chunk;

                    /* The sample and the premium text live in different
                       containers, so no adjacent-sibling rule reaches the seam.
                       When the sample was cut mid-paragraph -- the element
                       before this container is a <p> and the chunk opens with a
                       <p> too -- tag that opening paragraph so it picks up the
                       indent of a continuing narrative. A chapter that opens
                       with its <h2> never gets the mark. */
                    if (currentChunkIndex === 0) {
                        const before = premiumContainer.previousElementSibling;
                        const firstPara = chunkDiv.firstElementChild;
                        if (before && before.tagName === 'P' && firstPara && firstPara.tagName === 'P') {
                            firstPara.classList.add('cont-para');
                        }
                    }

                    premiumContainer.appendChild(chunkDiv);

                    currentChunkIndex++;
                    /* How much of the work is in the page: the tracker turns a
                       position in the loaded text into a share of the whole. */
                    if (Number(data.total) > 0) window.premiumChunkTotal = Number(data.total);
                    window.premiumChunksLoaded = currentChunkIndex;
                    if (window.initProgressTracker) setTimeout(window.initProgressTracker, 100);
                    if (data.isLast) hasReachedEnd = true;

                    // Reposition intersection trigger
                    if (hasReachedEnd) {
                        /* The sentinel is only useful while there is a chunk left
                           to fetch. Left in the page it sits between the last two
                           chunks and cuts the adjacent-sibling chain that the
                           continuation indent is read from, so the first
                           paragraph of the final chunk prints flush. */
                        const stale = document.getElementById('chunk-trigger');
                        if (stale) stale.remove();
                    } else {
                        const trigger = createTriggerElement();
                        premiumContainer.appendChild(trigger);
                        if (chunkObserver) chunkObserver.observe(trigger);
                        if (!lockedWrapper.classList.contains('is-premium-locked')) {
                            setTimeout(loadNextChunk, 80);
                        }
                    }
                }
            } else if (status === 403 && notReleased) {
                /* The reader owns the work; it is simply not open yet. The date
                   comes from the page (build.py's formatted_release), never
                   recomputed here. */
                const hook = document.querySelector('[data-release-jalali]');
                const when = hook ? hook.getAttribute('data-release-jalali') : '';
                loader.className = 'chunk-loader fade-in-up';
                loader.innerHTML = '<span style="color: var(--text-secondary); font-size: 0.9rem;">این اثر از تاریخ ' +
                    (when || 'انتشار') + ' در دسترس خواهد بود.</span>';
                premiumContainer.appendChild(loader);
            } else if (status === 403) {
                /* Only reached when the device had no copy either, so this is a
                   reader who really has no text on this device. */
                if (currentChunkIndex === 0 && paywallOverlay) {
                    paywallOverlay.style.display = 'flex';
                }
            } else if (offline) {
                /* Offline with no chunk to show: no copy at all, a copy whose
                   paragraphs ran out, or one saved by a different reader. The
                   paywall cannot mend any of those in a tunnel. */
                showOfflineIncomplete();
            }
        } catch (e) {
            if (loader.parentNode) loader.remove();
            console.error("Chunk load error:", e);
        }
        isFetchingChunk = false;
    };

    // Intersection Observer Setup
    chunkObserver = new IntersectionObserver((entries) => {
        if (entries[0].isIntersecting) {
            chunkObserver.unobserve(entries[0].target); // Pause observation during fetch
            loadNextChunk();
        }
    }, { rootMargin: '300px' });

    // Initialize Auth State
    try {
        /* Offline there is no session to wait for, and no template carries a
           static chunk trigger, so this is the only place the first chunk of a
           downloaded work can ever be asked for. It is read off the device
           whether or not the SDK made it onto the page -- save() keeps a copy
           of the SDK, so "no SDK" is no longer the sign of being offline that
           it used to be, and a page served out of the cache can just as easily
           lose the SDK while navigator.onLine still claims there is a line.
           Everything below starts from a session: every payment, poll and
           webhook here needs one, and none of it can reach the network from a
           tunnel, so the rest is left alone. */
        if (window.asbOffline && (navigator.onLine === false || !window.asbSupabase)) {
            /* A page with no remembered reader has no device copy to open;
               asking is pointless, and the notice is the honest answer. */
            if (navigator.onLine === false && !cachedUserId()) {
                showOfflineIncomplete();
                return;
            }
            await loadNextChunk();
            if (currentChunkIndex > 0 && typeof window.asbSetReadButtonState === 'function') {
                window.asbSetReadButtonState('owner');
            }
            return;
        }

        if (!window.asbSupabase) return;
        /* On a dead network this call throws; the device copy is still the
           right answer, and the missing-session path below asks for it. */
        let initialSession = null;
        try {
            const { data: sessionData } = await window.asbSupabase.auth.getSession();
            initialSession = sessionData?.session;
        } catch (e) { }

        if (!initialSession) {
            /* No session while there is a line: either a reader who has not
               bought, or a session the cached SDK can no longer refresh. Only
               the copy on the device tells them apart, so ask for it once and
               leave the paywall standing if it is not there. */
            await loadNextChunk();
            if (currentChunkIndex > 0 && typeof window.asbSetReadButtonState === 'function') {
                window.asbSetReadButtonState('owner');
            }
            return;
        }

        // Attempt initial chunk load for authenticated user
        // Paywall visibility is handled by chunk load success
        await loadNextChunk();

        /* The first chunk arriving is the only proof of ownership the page
           has, so this is where the read button learns to say "خواندن"
           instead of "مطالعه‌ی نمونه و خرید". A refused chunk leaves the
           button as 15b set it. */
        if (currentChunkIndex > 0 && typeof window.asbSetReadButtonState === 'function') {
            window.asbSetReadButtonState('owner');
        }

        // Setup UI for pending purchases
        if (buyBtn && currentChunkIndex === 0 && !isPreorderBtn) {
            buyBtn.innerText = 'پرداخت';
        }

        /* Payment initialisation. Card-to-card only now: a human reads the
           transfer and approves it from the office bot. */
        const isPreorder = document.body.classList.contains('preorder-landing');

        /* What the page already knows about the work, sent along with the
           order so the office message can name it. The tip box reads the
           very same attributes, so the sentence is the same everywhere. */
        const workParts = () => {
            const form = document.getElementById('story-donate-form');
            return {
                workTitle: (form && form.getAttribute('data-title'))
                    || (buyBtn && buyBtn.getAttribute('data-title')) || '',
                workCreator: (form && form.getAttribute('data-creator'))
                    || (buyBtn && buyBtn.getAttribute('data-creator')) || ''
            };
        };

        /* The release date exactly as the page prints it next to «تاریخ انتشار»
           (for example ۲۰ مهر ۱۴۰۵). The pre-order sentences name the day the
           work arrives, so they read that same fact line; a page without the
           fact gets no date and the sentence drops the parenthetical. */
        const releaseDateFa = (() => {
            const fact = Array.from(document.querySelectorAll('.pl-fact'))
                .find((el) => el.textContent.indexOf('تاریخ انتشار') !== -1);
            if (!fact) return '';
            const label = fact.querySelector('b');
            return (label && label.nextSibling && label.nextSibling.textContent)
                ? label.nextSibling.textContent.trim() : '';
        })();

        /* One copy table for every payment dialog: method x purchase type.
           The shell and the blocks are shared; only these strings differ.
           [x] in the spec becomes the billing Telegram link, defined once. */
        const BILLING_TELEGRAM_URL = 'https://t.me/asb_pub_billing';
        const billingLink = `<a class="c2c-billing-link" href="${BILLING_TELEGRAM_URL}" target="_blank" rel="noopener noreferrer">پشتیبانی نشر اسب</a>`;
        const whenReleased = releaseDateFa ? ` (${releaseDateFa})` : '';
        /* The money sentences. An amount and its suffix are how a bank transfer
           finds its order, so nothing here may round, shuffle or reword them. The
           gift's own line says the same thing about those last three digits from
           the sender's side: for them they confirm a payment, they do not open a
           shelf. */
        const CC_STEP_PAY = '<span class="c2c-step-n">۱.</span> <b>واریز مبلغ دقیق:</b> مبلغ بالا را عیناً و بدون رُند کردن کارت‌به‌کارت کنید (سه رقم آخر برای فعال‌سازی خودکار سفارش شما ضروری است).';
        /* A gift's first step says the same thing in the gift's own words: the
           three last digits are not activating anything for the sender -- their
           own library does not open -- they are what lets the office match a
           bank transfer to the order and confirm it. */
        const CC_STEP_PAY_GIFT = '<span class="c2c-step-n">۱.</span> <b>واریز مبلغ دقیق:</b> مبلغ بالا را عیناً و بدون رُند کردن کارت‌به‌کارت کنید (سه رقم آخر برای تأیید خودکار پرداخت شما ضروری است).';
        const PP_STEP_PAY = '<span class="c2c-step-n">۱.</span> <b>انتقال در پی‌پال:</b> مبلغ بالا را به ایمیل مقصد بفرستید و حتماً کد پیگیری سفارش را در بخش یادداشت (Note) پی‌پال درج کنید.';
        const PP_STEP_PAY_GIFT = '<span class="c2c-step-n">۱.</span> <b>واریز مبلغ:</b> مبلغ نمایش‌داده‌شده را به حساب پی‌پال بالا واریز کنید.';
        /* What the sender is told after the money: a gift does not vanish into a
           chat. The card is issued in this window and then waits in one named
           place on the site, so closing the tab is a thing a reader may do without
           losing anything. */
        const GIFT_CARD_WHERE = 'بخش «کتابخانه» (قسمت هدیه‌ها)';
        const GIFT_CODE_NOTE = 'این کد صرفاً برای پیگیری بانکی سفارش است؛ کد اصلی هدیه پس از تأیید پرداخت صادر می‌شود.';
        const PAYMENT_COPY = {
            'cc-pre': {
                lead: 'مراحل تکمیل پیش‌خرید:',
                steps: [
                    CC_STEP_PAY,
                    `<span class="c2c-step-n">۲.</span> <b>بستن صفحه:</b> پس از واریز، می‌توانید این صفحه را ببندید. اثر هم‌زمان با انتشار${whenReleased} در بخش «کتابخانه‌ی من» در دسترس شما خواهد بود.`
                ],
                note: `(این کد در بخش «حساب من ← تراکنش‌ها» نیز ثبت شده‌است. اگر پس از انتشار، اثر در کتابخانه‌ی شما نبود، آن را برای ${billingLink} در تلگرام بفرستید.)`
            },
            'cc-now': {
                lead: 'مراحل تکمیل خرید:',
                steps: [
                    CC_STEP_PAY,
                    '<span class="c2c-step-n">۲.</span> <b>بستن صفحه و دریافت اثر:</b> پس از واریز، می‌توانید این صفحه را ببندید؛ قفل اثر طی چند دقیقه به‌طور خودکار باز می‌شود.'
                ],
                note: `(این کد در بخش «حساب من ← تراکنش‌ها» نیز ثبت شده‌است. اگر قفل باز نشد، آن را برای ${billingLink} در تلگرام بفرستید.)`
            },
            /* A gift is bought the same way and read by somebody else, so the
               money sentence stands and everything after it changes: what the
               sender gets is not a shelf that unlocks but a card and a code, and
               the tracking number underneath is not that code. A pre-order gift
               keeps its own note, because there the release day is the fact the
               sender has to be told. */
            'cc-gift': {
                lead: 'مراحل تکمیل هدیه:',
                steps: [
                    CC_STEP_PAY_GIFT,
                    `<span class="c2c-step-n">۲.</span> <b>دریافت کارت و کد هدیه:</b> پس از تأیید واریز، کارت و کد هدیه بلافاصله در همین پنجره نمایش داده می‌شود. اگر مایل بودید می‌توانید این صفحه را ببندید؛ پس از تأیید پرداخت، کارت و کد هدیه در ${GIFT_CARD_WHERE} و همچنین در همین صفحه همیشه در دسترس شما خواهد بود.`
                ],
                note: isPreorderBtn
                    ? `هدیه هم‌زمان با انتشار${whenReleased} برای گیرنده باز می‌شود. این اثر با این کد برای شما باز نخواهد شد.`
                    : GIFT_CODE_NOTE
            },
            'pp-pre': {
                lead: 'مراحل تکمیل پیش‌خرید:',
                steps: [
                    PP_STEP_PAY,
                    `<span class="c2c-step-n">۲.</span> <b>ارسال رسید:</b> پس از پرداخت، رسید یا Transaction ID را برای ${billingLink} در تلگرام بفرستید.`
                ],
                note: `پس از تأیید پرداخت، اثر هم‌زمان با انتشار${whenReleased} در بخش «کتابخانه‌ی من» در دسترس شما خواهد بود.`
            },
            /* Instant PayPal purchases: the copy already lives here, and the
               dialog switches to it the moment a released work is offered
               PayPal in the frontmatter. Nothing renders it today. */
            'pp-now': {
                lead: 'مراحل تکمیل خرید:',
                steps: [
                    PP_STEP_PAY,
                    `<span class="c2c-step-n">۲.</span> <b>ارسال رسید:</b> پس از پرداخت، رسید یا Transaction ID را برای ${billingLink} در تلگرام بفرستید.`
                ],
                note: 'پس از تأیید پرداخت، اثر در بخش «کتابخانه‌ی من» در دسترس شما خواهد بود.'
            },
            'pp-gift': {
                lead: 'مراحل تکمیل هدیه:',
                steps: [
                    PP_STEP_PAY_GIFT,
                    `<span class="c2c-step-n">۲.</span> <b>ارسال رسید و دریافت کارت هدیه:</b> تصویر رسید و کد پیگیری سفارش را به ${billingLink} در تلگرام بفرستید. پس از تأیید، کارت و کد هدیه در همین پنجره و همچنین در ${GIFT_CARD_WHERE} در دسترس شما خواهد بود.`
                ],
                note: GIFT_CODE_NOTE
            }
        };
        /* A gift is a third thing to buy, not a fourth way to pay: the rail
           still decides the money sentences and the dialog decides whose library
           opens. The gift rows answer for a pre-order too, and name the release
           day in their own note. */
        const paymentCopyKey = (provider) => (provider === 'paypal' ? 'pp' : 'cc')
            + (giftBody ? '-gift' : (isPreorderBtn ? '-pre' : '-now'));

        /* The way out when the lock has not opened: the billing chat, with
           the reader's message already written -- email and tracking code
           filled in from what the site knows, so nobody types anything. */
        const billingHelpUrl = async (trackingCode) => {
            let email = '';
            let phone = '';
            try {
                const { data } = await window.asbSupabase.auth.getSession();
                if (data && data.session && data.session.user) {
                    email = data.session.user.email || '';
                    phone = data.session.user.phone || '';
                }
            } catch (e) { }
            const message = [
                'سلام. وقت به‌خیر.',
                `پرداخت من با کد پیگیری ${trackingCode} انجام شده، اما قفل اثر هنوز باز نشده‌است.`,
                (!email && phone) ? `شماره‌ی من: ${phone}` : `ایمیل من: ${email || '—'}`,
                `کد پیگیری من: ${trackingCode}`,
                'لطفاً بررسی بفرمایید.',
                'با تشکر.'
            ].join('\n');
            return `https://t.me/asb_pub_billing?text=${encodeURIComponent(message)}`;
        };

        /* The one way a payment ends. The text loads under the dialog, and
            the reader comes back to a thank-you where the machinery used to
            be. */
        const finishPayment = async (celebrate) => {
            stopPolling();
            markOwned();
            localStorage.removeItem(`asb_pending_payment_${currentSlug}`);
            await loadNextChunk();
            if (celebrate && paymentModalOverlay) {
                const box = paymentModalOverlay.querySelector('.auth-modal-box');
                if (box) {
                    box.innerHTML = `
                        <button id="close-payment-modal-inner" class="btn-icon close-modal-btn" aria-label="بستن">
                            <svg viewBox="0 0 24 24"><line x1="18" y1="6" x2="6" y2="18"></line><line x1="6" y1="6" x2="18" y2="18"></line></svg>
                        </button>
                        <p id="pay-thanks-message" class="pay-thanks">امیدواریم از خواندن این اثر لذت ببرید. حمایت شما بسیار ارزشمند است. سپاسگزاریم. 💛</p>`;
                    /* The sentence is now the dialog's only content, so it is
                       also its name for a screen reader -- the heading the
                       labelledby used to point at is gone with the checkout. */
                    box.setAttribute('aria-labelledby', 'pay-thanks-message');
                    /* The dialog may have been closed while the payment waited;
                       the thank-you still has to be seen -- so the dialog opens
                       for it, and the page behind it keeps still until it goes.
                       It closes only by leaving: the X, the backdrop, Escape or
                       the timer. */
                    let thanksClosed = false;
                    const onThanksKey = (e) => {
                        if (e.key === 'Escape') {
                            e.preventDefault();
                            closeThanks();
                            return;
                        }
                        /* One control, one stop: the page behind the dialog is
                           out of reach, so Tab has nowhere else to go. */
                        if (e.key === 'Tab') {
                            e.preventDefault();
                            const only = document.getElementById('close-payment-modal-inner');
                            if (only) only.focus({ preventScroll: true });
                        }
                    };
                    const onThanksBackdrop = (e) => {
                        if (e.target === paymentModalOverlay) closeThanks();
                    };
                    const closeThanks = () => {
                        if (thanksClosed) return;
                        thanksClosed = true;
                        document.removeEventListener('keydown', onThanksKey, true);
                        paymentModalOverlay.removeEventListener('click', onThanksBackdrop);
                        /* A slow timer must not close a dialog that has already
                           moved on to a fresh checkout. */
                        if (!paymentModalOverlay.classList.contains('is-thanks')) return;
                        paymentModalOverlay.classList.remove('is-thanks');
                        paymentModalOverlay.setAttribute('aria-hidden', 'true');
                        paymentModalOverlay.classList.remove('active');
                        document.body.classList.remove('asb-modal-lock');
                        if (paymentModalLabelledBy) {
                            box.setAttribute('aria-labelledby', paymentModalLabelledBy);
                        }
                        /* Focus never stays on a node that just left the page:
                           it goes back to the button that opened the dialog, or
                           to the work itself when that button went with the
                           paywall it lived in. */
                        const thanksFocus = paymentOpener && paymentOpener.isConnected
                            && !paymentOpener.disabled ? paymentOpener : null;
                        if (thanksFocus) {
                            thanksFocus.focus({ preventScroll: true });
                        } else {
                            const main = document.querySelector('main');
                            if (main) {
                                if (!main.hasAttribute('tabindex')) main.setAttribute('tabindex', '-1');
                                main.focus({ preventScroll: true });
                            }
                        }
                    };
                    paymentModalOverlay.classList.add('is-thanks');
                    paymentModalOverlay.setAttribute('aria-hidden', 'false');
                    paymentModalOverlay.classList.add('active');
                    document.body.classList.add('asb-modal-lock');
                    document.addEventListener('keydown', onThanksKey, true);
                    paymentModalOverlay.addEventListener('click', onThanksBackdrop);
                    const thanksClose = document.getElementById('close-payment-modal-inner');
                    if (thanksClose) {
                        thanksClose.addEventListener('click', closeThanks);
                        /* Focus waits one frame for the card to be visible;
                           preventScroll keeps the page under a thumb still. */
                        setTimeout(() => {
                            if (!thanksClosed) thanksClose.focus({ preventScroll: true });
                        }, 60);
                    }
                    setTimeout(closeThanks, 6000);
                }
            } else {
                if (paymentModalOverlay) {
                    paymentModalOverlay.setAttribute('aria-hidden', 'true');
                    paymentModalOverlay.classList.remove('active');
                    document.body.classList.remove('asb-modal-lock');
                }
                notify('پرداخت تأیید شد. متن کامل بارگذاری شد.');
            }
        };

        /* What an approved payment means on this screen. A gift approval opens
           nothing: the worker answers /api/payment/verify with isGift and a
           code, and the book belongs to the friend, not to the reader holding
           this phone. So the one place that decides what happens next asks the
           answer rather than trusting what was clicked -- a reader who pays,
           closes the tab and comes back the next day lands here too, and must
           still be handed a code instead of a thank-you note. */
        const onPaymentLanded = async (info) => {
            if (info && info.isGift) {
                stopPolling();
                localStorage.removeItem(`asb_pending_payment_${currentSlug}`);
                /* The card is not another page of this dialog; it is a window of
                   its own, and it outlives the checkout that made it. So the
                   checkout steps away instead of being painted over -- and the
                   reader who approved the payment an hour ago, on a screen that
                   never showed a form at all, is handed the same window. */
                if (paymentModalOverlay) {
                    paymentModalOverlay.setAttribute('aria-hidden', 'true');
                    paymentModalOverlay.classList.remove('active');
                }
                document.body.classList.remove('asb-modal-lock');
                if (window.asbGiftCard) {
                    /* The way out of a finished card stays on the card itself: the
                       work page's gift button is a fresh order form and nothing
                       else, so a sender who wants to give a second copy asks for
                       it here, with the first one still in front of them. */
                    window.asbGiftCard.open(info, { onNew: () => openPayment(true) });
                    return;
                }
                notify(info.message || 'هدیه‌ی شما آماده است. تصویر کارت یا لینک دریافت را برای گیرنده بفرستید.');
                return;
            }
            await finishPayment(true);
        };

        /* The office approves gifts by hand, so the waiting screen is a promise
           that something will change underneath the reader. Four seconds is the
           shortest honest wait: the worker holds a two-second slot per address,
           so every ask here is really answered, and an approval that lands at
           12:00:03 should not look like a payment nobody has heard of until the
           next minute. */
        const VERIFY_POLL_MS = 4000;
        const VERIFY_WATCH_MS = 30 * 60 * 1000;

        /* The button on the waiting screen pulls this handle rather than writing
           its own fetch: one place asks, one place decides what "not yet" means
           and what "never" means, so the timer and a pressed button cannot grow
           two different answers to the same question. */
        let askVerify = null;

        const startVerifyPolling = (trackingCode, onPaid) => {
            stopPolling();
            let lastAsk = 0;
            const poll = async () => {
                lastAsk = Date.now();
                try {
                    const res = await fetch('/api/payment/verify', {
                        method: 'POST',
                        cache: 'no-store',
                        headers: await authHeaders(),
                        body: JSON.stringify({ trackingCode })
                    });
                    let data = null;
                    try { data = await res.json(); } catch (err) { }
                    if (res.ok && data && data.success) {
                        stopPolling();
                        await onPaid(data);
                        return 'paid';
                    }
                    /* A dead order never turns alive again: cancelled,
                       expired, deleted, someone else's. Stop the watch and
                       forget the code instead of dragging Cloudflare and
                       Supabase through another half hour of asking. */
                    if (res.status === 404 || res.status === 403
                        || data && (data.orderStatus === 'cancelled'
                            || data.orderStatus === 'failed'
                            || data.orderStatus === 'expired')) {
                        stopPolling();
                        localStorage.removeItem(`asb_pending_payment_${currentSlug}`);
                        return 'gone';
                    }
                } catch (e) { }
                return 'queued';
            };
            /* One ask at a time: a pressed button that arrives while the timer's
               own ask is still out would otherwise pay for a 429 and read it as
               "not approved", which is the one thing this screen must not say
               about a payment that just landed. */
            let inFlight = null;
            const ask = () => {
                if (inFlight) return inFlight;
                inFlight = poll().finally(() => { inFlight = null; });
                return inFlight;
            };
            /* Half an hour, counted by the clock. Counting asks instead would tie
               how long a reader is watched for to how often they are asked -- and
               then a pressed button would shorten it. */
            const deadline = Date.now() + VERIFY_WATCH_MS;
            const tick = () => {
                if (Date.now() > deadline) return stopPolling();
                ask();
            };
            pollTimer = setInterval(tick, VERIFY_POLL_MS);
            /* Coming back to the tab asks again as soon as the server's slot is
               free: four seconds spent in another tab is four seconds of not
               knowing, and the watch is supposed to end the moment the answer
               changes. */
            pollOnVisible = () => { if (!document.hidden && pollTimer && Date.now() - lastAsk > 2000) ask(); };
            document.addEventListener('visibilitychange', pollOnVisible);
            askVerify = ask;
        };

        /* A reader who has just sent the money should not have to guess whether
           the four-second watch is running, so the waiting screens carry one
           button that asks the same question at once. It goes through the poll's
           own handle, not a second fetch: a press landing while the timer's ask
           is still out would otherwise be told "not yet" about a payment the
           other request is about to report as approved.

           Assigned with onclick, not addEventListener -- the PayPal dialog is
           static markup that outlives the order, and a second gift in the same
           visit would otherwise answer one press twice. */
        const wireCheckButtons = (root) => {
            if (!root) return;
            root.querySelectorAll('[data-check-payment]').forEach((btn) => {
                const note = (btn.parentElement || root).querySelector('.c2c-check-note');
                /* A fresh order wipes the last one's answer: this dialog is
                   static markup, and a sentence about a gift that has since
                   been handed over must not be sitting under the button. */
                if (note) { note.hidden = true; note.textContent = ''; }
                btn.onclick = async () => {
                    if (btn.disabled || !askVerify) return;
                    const original = btn.innerHTML;
                    btn.disabled = true;
                    btn.setAttribute('aria-busy', 'true');
                    btn.insertAdjacentHTML('afterbegin', '<span class="c2c-check-spin" aria-hidden="true"></span>');
                    const answer = await askVerify().catch(() => 'queued');
                    if (note) {
                        /* A dead order is the one answer that has to be spoken: the
                           watch stops on it and clears the code, so a reader still
                           looking at a tracking number would otherwise be left
                           waiting for a gift that can never arrive. */
                        if (answer === 'gone') {
                            note.hidden = false;
                            note.textContent = 'این سفارش منقضی شده یا یافت نشد. لطفاً دوباره اقدام کنید.';
                        } else {
                            /* Only the gift has a sentence to wait for, and the card
                               is the fact the sender is watching. A plain purchase
                               that has not landed says nothing new here: the lock
                               opening is its own answer. */
                            const waiting = answer === 'queued' && !!giftBody;
                            note.hidden = !waiting;
                            if (waiting) {
                                note.textContent = 'پرداخت شما در صف بررسی است؛ به‌محض تأیید، کارت هدیه به‌طور خودکار نمایش داده می‌شود.';
                            }
                        }
                    }
                    btn.disabled = false;
                    btn.removeAttribute('aria-busy');
                    btn.innerHTML = original;
                };
            });
        };

        /* "You have an unpaid order from a moment ago. Carry on with it?"

           It appears for one reason only: the reader pressed one rail, an
           order was made, they closed the window and came back -- now
           pressing the other rail. Before this, the worker swapped the
           method on that order without a word, so the dialog quietly
           changed its contents under a reader who had asked for something
           else. Asking costs one round trip and one sentence.

           Yes goes back to /api/payment/init carrying the id the worker
           itself handed out, so the order reopened is the one the question
           was about and not one the page made up. No cancels it through the
           endpoint the transactions page already uses, then puts the
           dialog back on its two buttons. Either way the saved markup
           goes in first, so what is left on screen is something
           wirePaymentDialog knows how to wire again. */
        const askAboutPendingOrder = (pending, provider, btnRef) => new Promise((resolve) => {
            /* Nothing to ask inside if the dialog is not on the page. Leave
               the order alone -- an unanswered question must never quietly
               become a cancellation. */
            if (!paymentModalBox || !paymentModalPristine) {
                if (btnRef) { btnRef.innerHTML = ''; btnRef.style.pointerEvents = 'auto'; }
                resolve();
                return;
            }

            const wasPaypal = pending.pendingProvider === 'paypal';
            const how = wasPaypal ? 'پی‌پال' : 'کارت‌به‌کارت';
            const chosen = provider === 'paypal' ? 'پی‌پال' : 'کارت‌به‌کارت';

            paymentModalBox.innerHTML = `
                <button class="btn-icon close-modal-btn" id="pending-close-x" type="button" aria-label="بستن">
                    <svg viewBox="0 0 24 24"><line x1="18" y1="6" x2="6" y2="18"></line><line x1="6" y1="6" x2="18" y2="18"></line></svg>
                </button>
                <h2 class="auth-modal-title">سفارش پیشین شما هنوز پرداخت نشده‌است</h2>
                <p class="auth-modal-desc">
                    شما چند لحظه پیش برای این اثر یک سفارش با شیوه‌ی
                    <strong>${how}</strong> ثبت کرده‌اید و هنوز پرداخت نشده‌است.
                    آیا همان سفارش را ادامه می‌دهید؟
                    <br><br>
                    <span style="font-size:.85rem;opacity:.85;">
                        اگر ادامه ندهید، آن سفارش بسته می‌شود و می‌توانید شیوه‌ی
                        <strong>${chosen}</strong> را از نو انتخاب کنید.
                    </span>
                </p>
                <div class="modal-action-row" style="margin-top:1.4rem;">
                    <button class="btn-danger" id="pending-no" type="button">خیر</button>
                    <button class="btn-primary" id="pending-yes" type="button">بله، ادامه می‌دهم</button>
                </div>`;

            paymentModalOverlay.setAttribute('aria-hidden', 'false');
            paymentModalOverlay.classList.add('active');
            document.body.classList.add('asb-modal-lock');

            const closeQuietly = () => {
                paymentModalOverlay.setAttribute('aria-hidden', 'true');
                paymentModalOverlay.classList.remove('active');
                document.body.classList.remove('asb-modal-lock');
                resolve();
            };

            const x = document.getElementById('pending-close-x');
            if (x) x.onclick = closeQuietly;
            paymentModalOverlay.onclick = (e) => { if (e.target === paymentModalOverlay) closeQuietly(); };

            const yes = document.getElementById('pending-yes');
            const no = document.getElementById('pending-no');
            const lock = (on) => { if (yes) yes.disabled = on; if (no) no.disabled = on; };
            if (btnRef) { btnRef.innerHTML = ''; btnRef.style.pointerEvents = 'none'; }

            if (yes) yes.onclick = async () => {
                lock(true);
                /* The gift can still have been switched on while this question
                   was on the screen, and an adopted order that silently stops
                   being a gift is the worst of both: money moved for a friend
                   who never hears about it. So the same check runs here, and a
                   gift that no longer validates puts the chooser back rather
                   than guessing. */
                const gift = giftPayload(provider);
                if (gift === undefined) {
                    restoreChooser();
                    if (btnRef) { btnRef.innerHTML = ''; btnRef.style.pointerEvents = 'auto'; }
                    resolve();
                    return;
                }
                try {
                    const res = await fetch('/api/payment/init', {
                        method: 'POST',
                        headers: {
                            'Content-Type': 'application/json',
                            'Authorization': `Bearer ${await liveToken()}`
                        },
                        body: JSON.stringify({
                            slug: currentSlug,
                            type: provider,
                            contentType: 'story',
                            buyerName: (document.getElementById('buyer-name-input') || {}).value || '',
                            tier: selectedTier(),
                            adoptOrderId: pending.pendingOrderId,
                            ...workParts(),
                            ...(gift ? {
                                isGift: true,
                                senderName: (document.getElementById('buyer-name-input') || {}).value || '',
                                recipientName: gift.recipientName,
                                recipientEmail: gift.recipientEmail,
                                giftMessage: gift.giftMessage,
                                cardTheme: gift.cardTheme
                            } : {})
                        })
                    });
                    const data = await res.json().catch(() => ({}));
                    /* The admin flag can land while this question is open. An
                       issued gift has no tracking code and no payment step:
                       the card replaces both the question and the rails. */
                    if (res.ok && data.isGift && data.giftCode) {
                        if (btnRef) { btnRef.innerHTML = ''; btnRef.style.pointerEvents = 'auto'; }
                        await onPaymentLanded(data);
                        resolve();
                        return;
                    }
                    if (res.ok && data.trackingCode) {
                        localStorage.setItem(`asb_pending_payment_${currentSlug}`, data.trackingCode);
                        paymentModalBox.innerHTML = (paymentModalPristine || '');
                        if (btnRef) { btnRef.innerHTML = ''; btnRef.style.pointerEvents = 'auto'; }
                        renderPaymentStep(provider, data);
                        resolve();
                        return;
                    }
                    notify('ادامه‌ی سفارش قبلی انجام نشد. لطفاً دوباره تلاش کنید.');
                } catch (e) {
                    notify('خطا در برقراری ارتباط با سرور.');
                }
                /* Back to the rails either way, so the reader is never left
                   looking at a question that can no longer be answered -- and
                   back to the rail the paywall card picked for a purchase of
                   their own, or to both of them for a gift. */
                restoreChooser();
                if (btnRef) { btnRef.innerHTML = ''; btnRef.style.pointerEvents = 'auto'; }
                resolve();
            };

            if (no) no.onclick = async () => {
                lock(true);
                try {
                    await fetch('/api/payment/cancel', {
                        method: 'POST',
                        headers: {
                            'Content-Type': 'application/json',
                            'Authorization': `Bearer ${await liveToken()}`
                        },
                        body: JSON.stringify({ order_code: pending.pendingCode })
                    });
                } catch (e) { /* the order lapses on its own; the reader can press again */ }
                restoreChooser();
                if (btnRef) { btnRef.innerHTML = ''; btnRef.style.pointerEvents = 'auto'; }
                resolve();
            };
        });

        /* A gift is an ordinary order whose door is left shut. The worker takes
           three extra words and mints a code instead of granting the buyer
           access, so asking for those words well is this page's job. The name
           is the one word a gift cannot work without: it is the dedication the
           card carries and what the recipient is called when the code is
           redeemed. A blank name -- or one made of nothing but spaces -- stops
           the button here. The address stays a convenience and may be left
           empty; only a malformed address can also stop a button from moving. */
        const giftHint = (id, text) => {
            const el = document.getElementById(id);
            if (!el) return;
            el.textContent = text;
            el.classList.add('pay-name-error');
        };
        const giftPayload = () => {
            if (!giftBody || !window.asbGift) return null;
            const f = window.asbGift.fields();
            if (!f) return null;
            if (!f.recipientName) {
                giftHint('gift-recipient-hint', 'لطفاً نام گیرنده را وارد کنید.');
                const input = document.getElementById('gift-recipient-name');
                if (input) input.focus();
                return undefined;
            }
            const giftPhone = /^(?:\+98|0098|98|0)?9\d{9}$/.test(String(f.recipientEmail || '').replace(/[۰-۹]/g, (d) => String(d.charCodeAt(0) - 0x06f0)).replace(/[٠-٩]/g, (d) => String(d.charCodeAt(0) - 0x0660)).replace(/[\s\-()]/g, ''));
            if (f.recipientEmail && !giftPhone && !/^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/.test(f.recipientEmail)) {
                giftHint('gift-email-hint', 'لطفاً ایمیل یا شماره را درست کنید یا جایش را خالی بگذارید.');
                const input = document.getElementById('gift-recipient-email');
                if (input) input.focus();
                return undefined;
            }
            return f;
        };

        /* A bearer minted when the page opened is a minute older every minute the
           reader spends in the text, and an access token lives an hour -- so a
           reader who reads for ninety minutes and only then presses a payment
           button has been holding a token the worker will refuse outright.
           Every write from this screen therefore asks for its token at the
           moment of sending, and getSession() is the call that mints a fresh
           one out of the refresh token when the old has run out. */
        const liveToken = async () => {
            try {
                const { data } = await window.asbSupabase.auth.getSession();
                return (data && data.session && data.session.access_token) || '';
            } catch (e) { return ''; }
        };

        /* A refused token is not a refused reader. refreshSession() is asked
           once, and only if it also comes back with nothing is the reader told
           their visit has ended -- the same words the buy button uses for
           somebody who never signed in at all. */
        const renewedToken = async () => {
            try {
                const { data } = await window.asbSupabase.auth.refreshSession();
                return (data && data.session && data.session.access_token) || '';
            } catch (e) { return ''; }
        };
        const askToSignInAgain = () => {
            notify(isPreorderBtn
                ? 'برای پیش‌خرید این اثر ابتدا وارد شوید یا ثبت‌نام کنید'
                : 'برای خرید و مطالعه‌ی متن کامل لطفاً ابتدا وارد شوید یا ثبت‌نام کنید');
            openAuth();
        };

        const handlePaymentInit = async (provider) => {
            const btnRef = document.getElementById(provider === 'paypal' ? 'pay-paypal-btn' : 'pay-telegram-btn');
            if (!btnRef) return;
            const ogText = btnRef.innerHTML;

            /* The name is the thread tying a receipt photograph in Telegram
               to the person who bought the work -- and the ledger line the
               creator's wallet reads. Nothing on the field says "required";
               the button simply does not move until a Persian name sits in
               it, and the hint below it says why it came back. */
            const nameField = document.getElementById('buyer-name-input');
            const buyerName = nameField ? nameField.value.trim() : '';
            const nameHint = nameField && nameField.parentElement
                ? nameField.parentElement.querySelector('.pay-name-hint') : null;
            const nameCore = buyerName.replace(/[\s\u200c\u200e\u200f]+/g, '');
            /* PayPal buyers live outside Iran, so their name is only asked to
               be a real name -- the Persian-script rule is a domestic receipt
               convention and stays domestic. */
            const nameOk = provider === 'paypal'
                ? nameCore.length >= 2
                : nameCore.length >= 3
                    && /^[\u0621-\u06FF]+$/.test(nameCore)
                    && !/[0-9\u0660-\u0669\u06F0-\u06F9]/.test(nameCore);
            if (!nameOk) {
                if (nameHint) {
                    /* The line under the field is written by the template, so it
                       is put back from the element itself rather than from a
                       second copy kept here -- which is how a stale sentence
                       survived a template edit once already. */
                    if (!('asbPristine' in nameHint.dataset)) {
                        nameHint.dataset.asbPristine = nameHint.textContent;
                    }
                    nameHint.textContent = 'لطفاً نام و نام خانوادگی خود را وارد کنید.';
                    nameHint.classList.add('pay-name-error');
                }
                if (nameField) {
                    nameField.focus();
                    nameField.addEventListener('input', () => {
                        if (!nameHint) return;
                        nameHint.classList.remove('pay-name-error');
                        nameHint.textContent = nameHint.dataset.asbPristine || '';
                    }, { once: true });
                }
                return;
            }

            /* The work's state names the action: an unreleased work is a
               pre-order, a released one is a plain purchase. The two share
               one endpoint but never share a word -- isPreorderBtn was read
               off the button's own template label for exactly this. */
            const gift = giftPayload();
            if (gift === undefined) return;

            /* The same gateway, reached the second way: a gift is bought from
               this dialog, and a purchase whose earlier press fell back can be
               tried again here. The sender's words ride in the body for the
               order; the gateway itself is handed none of them, and a gift
               that pays automatically is finished by the same approval whose
               code the sender receives today. */
            if (provider === 'telegram') {
                btnRef.style.pointerEvents = 'none';
                const sent = await gatewayStart({
                    buyerName,
                    ...(gift ? {
                        isGift: true,
                        senderName: buyerName,
                        recipientName: gift.recipientName,
                        recipientEmail: gift.recipientEmail,
                        giftMessage: gift.giftMessage,
                        cardTheme: gift.cardTheme
                    } : {})
                });
                btnRef.style.pointerEvents = 'auto';
                if (sent) return;
            }

            btnRef.innerHTML = isPreorderBtn
                ? '<span style="font-size:0.9rem;">در حال ثبت پیش‌خرید...</span>'
                : '<span style="font-size:0.9rem;">در حال ثبت خرید…</span>';
            btnRef.style.pointerEvents = 'none';
            setChooserLine(provider);

            try {
                const postInit = async (token) => {
                    const answer = await fetch('/api/payment/init', {
                        method: 'POST',
                        headers: {
                            'Content-Type': 'application/json',
                            'Authorization': `Bearer ${token}`
                        },
                        body: JSON.stringify({
                            slug: currentSlug,
                            type: provider,
                            contentType: 'story',
                            buyerName: buyerName,
                            tier: selectedTier(),
                            ...workParts(),
                            ...(gift ? {
                                isGift: true,
                                senderName: buyerName,
                                recipientName: gift.recipientName,
                                recipientEmail: gift.recipientEmail,
                                giftMessage: gift.giftMessage,
                                cardTheme: gift.cardTheme
                            } : {})
                        })
                    });
                    return { res: answer, data: await answer.json().catch(() => ({})) };
                };

                /* One retry, and only for the one answer that proves the token
                   rather than the order was at fault. A 401 from a worker that
                   has just stopped accepting a live token is a reader whose
                   session ran out while they read; everything else -- a refused
                   name, a taken copy, an unreachable network -- has to reach the
                   branches below with the answer it came back with. */
                let attempt = await postInit(await liveToken());
                if (attempt.res.status === 401) {
                    const fresh = await renewedToken();
                    if (!fresh) {
                        askToSignInAgain();
                        return;
                    }
                    attempt = await postInit(fresh);
                    if (attempt.res.status === 401) {
                        askToSignInAgain();
                        return;
                    }
                }
                const res = attempt.res;
                const data = attempt.data;
                if (res.status === 409) {
                    /* Two refusals wear this one number. The reader's own copy:
                       say so and paint the receipt. A gift addressed to somebody
                       who already holds the book is the other thing -- no receipt
                       belongs on this page, because the shelf that has the work is
                       not this reader's. The worker answers that one with a machine
                       key, so the sentence is the page's own and the form has only
                       one place to speak: the hint under the address just offered. */
                    if (data.error === 'recipient_already_owns') {
                        const line = 'کاربر مورد نظرتان پیش‌تر این اثر را تهیه کرده‌است.';
                        if (window.asbGift && typeof window.asbGift.showError === 'function') {
                            window.asbGift.showError(line);
                        } else {
                            notify(line);
                        }
                        return;
                    }
                    notify(data.error || '\u0634\u0645\u0627 \u0642\u0628\u0644\u0627\u064b \u062f\u0633\u062a\u0631\u0633\u06cc \u0628\u0647 \u0627\u06cc\u0646 \u0627\u062b\u0631 \u0631\u0627 \u062f\u0631\u06cc\u0627\u0641\u062a \u06a9\u0631\u062f\u0647\u200c\u0627\u06cc\u062f.');
                    markOwned();
                    return;
                }
                if (!res.ok) {
                    console.log('asb init', res.status, data);
                    notify(isPreorderBtn
                        ? 'ثبت درخواست پیش‌خرید انجام نشد. لطفاً کمی بعد دوباره تلاش کنید.'
                        : 'ثبت درخواست خرید انجام نشد. لطفاً کمی بعد دوباره تلاش کنید.');
                    return;
                }

                /* An administrator's gift is issued, not ordered: the worker
                   answers with the card itself and there is no receipt to wait
                   for. The card window is the whole of the next step, so the
                   payment screen is never drawn. */
                if (data.isGift && data.giftCode) {
                    await onPaymentLanded(data);
                    return;
                }

                /* There is an order of this reader's still waiting to be paid, and
                   it was made for the other rail. The worker hands it back here
                   instead of quietly swapping its method, because a card number
                   that appears with no explanation is the moment a reader stops
                   trusting the amount printed on it. The dialog waits for the
                   word: yes carries that same order on and shows its own
                   amount, no closes it and brings the two choices back. */
                if (data.needsDecision) {
                    await askAboutPendingOrder(data, provider, btnRef);
                    return;
                }

                // Persist tracking code for verification
                localStorage.setItem(`asb_pending_payment_${currentSlug}`, data.trackingCode);

                renderPaymentStep(provider, data);
            } catch (err) {
                notify('خطا در برقراری ارتباط با سرور.');
            } finally {
                btnRef.innerHTML = ogText;
                btnRef.style.pointerEvents = 'auto';
                // Back on the chooser, the subtitle is a question again.
                setChooserLine();
            }
        };
        /* The two waiting screens. Card-to-card keeps the shape the
           stylesheet was rebuilt around; daramet is its own quiet screen
           with a spinner and no receipt to send. Everything the two share
           -- the code line, the copy buttons, the way out -- follows. */
        /* The PayPal dialog. Same shell as card-to-card, PayPal contents:
           the destination email, one amount box, the tracking code to put
           in the PayPal Note (it leads the steps, because the step uses
           it), and the receipt button into the billing chat. The worker's
           number wins if it answers one. */
        const renderPaypalStep = (data) => {
            const overlay = document.getElementById('paypal-modal-overlay');
            if (!overlay) return;
            const copy = PAYMENT_COPY[paymentCopyKey('paypal')];

            /* One visible figure, in the amount box only. */
            const priceEl = document.getElementById('pp-price-value');
            const amountEur = data.amountEur
                || (priceEl ? priceEl.textContent.replace('€', '').trim() : '');
            if (priceEl) priceEl.textContent = `€${amountEur}`;
            const trackEl = document.getElementById('pp-tracking');
            if (trackEl) trackEl.textContent = data.trackingCode || '—';

            /* Each copy button carries the exact text it puts on the
               clipboard; assigned onclick replaces itself on re-open
               instead of piling up. */
            const emailEl = document.getElementById('pp-email');
            const copyMap = {
                'pp-copy-email': emailEl ? emailEl.textContent.trim() : '',
                'pp-copy-amount': String(amountEur),
                'pp-copy-code': data.trackingCode || ''
            };
            overlay.querySelectorAll('.c2c-copy').forEach((btn) => {
                btn.dataset.copy = copyMap[btn.id] !== undefined
                    ? copyMap[btn.id] : (btn.dataset.copy || '');
                btn.onclick = async () => {
                    const original = btn.textContent;
                    try {
                        await navigator.clipboard.writeText(btn.dataset.copy);
                        btn.textContent = 'کپی شد';
                    } catch (e) {
                        btn.textContent = 'کپی نشد';
                    }
                    setTimeout(() => { btn.textContent = original; }, 1600);
                };
            });

            /* The variant copy: heading, steps and footnote come from the
               one table, so a pre-order and an instant buy never share a
               sentence by accident. */
            const lead = overlay.querySelector('[data-pp-lead]');
            if (lead) lead.textContent = copy.lead;
            const stepsEl = overlay.querySelector('[data-pp-steps]');
            if (stepsEl) stepsEl.innerHTML = copy.steps.map((s) => `<li>${s}</li>`).join('');
            const note = overlay.querySelector('[data-pp-note]');
            if (note) note.textContent = copy.note;

            const closePaypal = () => {
                overlay.setAttribute('aria-hidden', 'true');
                overlay.classList.remove('active');
                document.body.classList.remove('asb-modal-lock');
            };
            const innerClose = document.getElementById('close-paypal-modal');
            if (innerClose) innerClose.onclick = closePaypal;
            wireCheckButtons(overlay);
            overlay.onclick = (e) => {
                if (e.target === overlay) closePaypal();
            };

            /* The chooser gives way to the sheet. */
            paymentModalOverlay.setAttribute('aria-hidden', 'true');
            paymentModalOverlay.classList.remove('active');
            overlay.setAttribute('aria-hidden', 'false');
            overlay.classList.add('active');
            document.body.classList.add('asb-modal-lock');

            startVerifyPolling(data.trackingCode, onPaymentLanded);
        };

        const renderPaymentStep = (provider, data) => {
            const modalBox = document.querySelector('#payment-modal-overlay .auth-modal-box');
            if (!modalBox) return;
            if (provider === 'paypal') {
                renderPaypalStep(data);
                return;
            }
            /* The deposit screen: the publisher's card and the SUFFIXED
               amount -- the suffix (derived from the order code) is what
               lets a bank transfer be matched to this order on its own. */
            const faDigits = (s) => String(s).replace(/[0-9]/g, (d) => '۰۱۲۳۴۵۶۷۸۹'[d]);
            /* The card always comes from the worker -- the publisher's own
               card, carried as a worker secret. No card number lives in this
               repository. */
            const cardRaw = data.cardNumber
                ? String(data.cardNumber).replace(/\D/g, '')
                : '';
            const cardShown = faDigits(cardRaw.replace(/(\d{4})(?=\d)/g, '$1 '));
            const cardBlock = cardRaw ? `
                        <div class="c2c-card">
                            <span class="c2c-card-label">شماره‌کارت:</span>
                            <span class="c2c-card-number">${cardShown}</span>
                            <span class="c2c-card-owner">به نام امیرمحمد شیرازیان</span>
                            <button type="button" class="c2c-copy" data-copy="${cardRaw}">کپی شماره‌کارت</button>
                        </div>` : '';
            const rawAmount = data.finalAmount
                ? String(data.finalAmount)
                : (data.amount ? String(data.amount) : '');
            /* The deposit amount: the order total plus its own suffix, shown
               in toman but COPIED IN RIAL -- Iranian bank apps move rial, and
               a toman value pasted as-is transferred ten times less than the
               buyer meant. One shared block builds both modals (the released
               work's and the pre-order's), so this is the single place to
               convert: plain digits only, no separators, no label, no Persian
               numerals. The displayed amount keeps its toman label. */
            const copyAmount = rawAmount
                ? String(Math.round(Number(rawAmount) * 10))
                : '';
            const shownAmount = rawAmount
                ? Number(rawAmount).toLocaleString('fa-IR') + ' تومان'
                : '';
            const amountBlock = rawAmount ? `
                        <div class="c2c-amount">
                            <span class="c2c-amount-label">مبلغ قابل پرداخت:</span>
                            <span class="c2c-amount-value">${shownAmount}</span>
                            <button type="button" class="c2c-copy" data-copy="${copyAmount}">کپی مبلغ</button>
                        </div>` : '';
            const closeBtnHtml = `
                        <button id="close-payment-modal-inner" class="btn-icon close-modal-btn" aria-label="بستن">
                            <svg viewBox="0 0 24 24"><line x1="18" y1="6" x2="6" y2="18"></line><line x1="6" y1="6" x2="18" y2="18"></line></svg>
                        </button>`;

            /* The variant copy, from the one table: a pre-order names the
               release day; an instant buy promises the few-minutes unlock. */
            const copy = PAYMENT_COPY[paymentCopyKey(provider)];

            modalBox.innerHTML = `
                        ${closeBtnHtml}
                        <h2 class="auth-modal-title">پرداخت کارت‌به‌کارت</h2>

                        ${cardBlock}

                        ${amountBlock}

                        <p class="c2c-lead">${copy.lead}</p>

                        <ol class="c2c-steps">
                            <li>${copy.steps[0]}</li>
                            <li>${copy.steps[1]}</li>
                        </ol>

                        <div class="c2c-code">
                            <span class="c2c-code-label">کد پیگیری سفارش:</span>
                            <code class="c2c-code-value">${data.trackingCode}</code>
                            <button type="button" class="c2c-copy" data-copy="${data.trackingCode}">کپی</button>
                        </div>

                        <div class="c2c-check">
                            <button type="button" class="c2c-check-btn" data-check-payment>بررسی وضعیت پرداخت</button>
                            <p class="c2c-check-note" hidden></p>
                        </div>

                        <p class="c2c-note">${copy.note}</p>
                    `;

            modalBox.querySelectorAll('.c2c-copy').forEach(btn => {
                btn.addEventListener('click', async () => {
                    const original = btn.textContent;
                    try {
                        await navigator.clipboard.writeText(btn.dataset.copy);
                        btn.textContent = 'کپی شد';
                    } catch (e) {
                        btn.textContent = 'کپی نشد';
                    }
                    setTimeout(() => { btn.textContent = original; }, 1600);
                });
            });

            /* The lock opening by itself is the promise; the poll underneath
               keeps asking every few seconds whether it has happened yet,
               dialog open or closed. */
            const innerClose = document.getElementById('close-payment-modal-inner');
            if (innerClose) innerClose.addEventListener('click', () => {
                // No reload any more: the dialog rebuilds itself next time
                // it opens, so the reader keeps their place on the page.
                // The polling deliberately survives the closing -- the whole
                // point is the lock opening by itself, dialog or no dialog.
                paymentModalOverlay.setAttribute('aria-hidden', 'true');
                paymentModalOverlay.classList.remove('active');
                document.body.classList.remove('asb-modal-lock');
            });

            /* "The lock opens by itself" is a promise, so something has to
               keep asking. While this dialog is open the answer is checked
               every few seconds, and the moment the payment lands the
               dialog closes -- on daramet after the thank-you -- and the
               text arrives. */
            /* Card-to-card gets the same thank-you daramet does: a reader who
                stayed on the page and never sent a receipt still paid, and
                the moment the office approves, this screen says so. */
            wireCheckButtons(modalBox);
            startVerifyPolling(data.trackingCode, onPaymentLanded);
        };

        /* Re-run after every reset, because innerHTML swapped the elements out
           from under the old listeners. Queried fresh each time for the same
           reason -- the variables above point at nodes no longer in the page. */
        wirePaymentDialog = () => {
            const tg = document.getElementById('pay-telegram-btn');
            if (tg) tg.addEventListener('click', () => handlePaymentInit('telegram'));
            const pp = document.getElementById('pay-paypal-btn');
            if (pp) pp.addEventListener('click', () => handlePaymentInit('paypal'));
            const cl = document.getElementById('close-payment-modal');
            if (cl) cl.addEventListener('click', () => {
                // Closing the first dialog cancels nothing: a payment request
                // already registered keeps being checked in the background.
                paymentModalOverlay.setAttribute('aria-hidden', 'true');
                paymentModalOverlay.classList.remove('active');
                document.body.classList.remove('asb-modal-lock');
            });
        };
        wirePaymentDialog();

        /* A payment left waiting -- tab closed, page refreshed, the approval
           arriving late -- picks up where it stopped. The tracking code is on
           the device, so the question starts again the moment the page opens,
           and the thank-you arrives by itself when the answer turns yes. */
        const pendingPaymentCode = initialSession
            ? localStorage.getItem(`asb_pending_payment_${currentSlug}`)
            : null;
        if (pendingPaymentCode) {
            /* The stored code is only a rumour until the server confirms it:
               the order may have been deleted (a test purchase, a cleanup) or
               cancelled by the buyer from their transactions page. A dead code
               must be forgotten, and none of this -- registration included --
               is ownership: only an approved order opens the book. */
            (async () => {
                try {
                    const res = await fetch('/api/payment/verify', {
                        method: 'POST',
                        headers: await authHeaders(),
                        body: JSON.stringify({ trackingCode: pendingPaymentCode })
                    });
                    const data = await res.json().catch(() => ({}));
                    if (res.ok && data.success) {
                        /* Approved while away -- the book is theirs, unless what
                           they bought was a gift, in which case a code is. */
                        await onPaymentLanded(data);
                    } else if (res.status === 404 || res.status === 403
                        || data.orderStatus === 'cancelled'
                        || data.orderStatus === 'failed'
                        || data.orderStatus === 'expired') {
                        /* The order no longer exists, is not ours, or was
                           closed without payment: the code is dead. Forget it
                           and sell the book again. */
                        localStorage.removeItem(`asb_pending_payment_${currentSlug}`);
                    } else {
                        /* A live order still waiting for the office -- keep the
                           quiet one-question-a-minute watch, nothing more. The
                           button stays a buy button; a pending order is not a
                           purchase. */
                        startVerifyPolling(pendingPaymentCode, onPaymentLanded);
                    }
                } catch (e) {
                    /* The network said nothing; keep the watch as before. */
                    startVerifyPolling(pendingPaymentCode, onPaymentLanded);
                }
            })();
        }

        // Payment Verification Flow
        if (verifyPaymentBtn) {
            verifyPaymentBtn.addEventListener('click', async () => {
                let trackingCode = localStorage.getItem(`asb_pending_payment_${currentSlug}`);

                // Fallback for cross-browser and sandbox environments
                if (!trackingCode) {
                    trackingCode = await showPromptModal("لطفاً کد پیگیری سفارش خود را (مانند -BUY) وارد کنید:");
                    if (!trackingCode || !trackingCode.trim().startsWith('BUY-')) {
                        return notify('کد پیگیری واردشده معتبر نیست.');
                    }
                    trackingCode = trackingCode.trim();
                }

                const ogHtml = verifyPaymentBtn.innerHTML;
                verifyPaymentBtn.innerHTML = 'در حال بررسی وضعیت پرداخت...';
                verifyPaymentBtn.style.pointerEvents = 'none';

                try {
                    const res = await fetch('/api/payment/verify', {
                        method: 'POST',
                        headers: await authHeaders(),
                        body: JSON.stringify({ trackingCode: trackingCode })
                    });

                    const data = await res.json().catch(() => ({}));
                    console.log('asb verify', res.status, data);

                    if (res.ok && data.success) {
                        notify('پرداخت تأیید شد. در حال باز کردن متن کامل...');
                        localStorage.removeItem(`asb_pending_payment_${currentSlug}`);
                        await loadNextChunk();
                    } else if (res.status === 401 || res.status === 403) {
                        notify('برای بررسی وضعیت پرداخت، ابتدا باید وارد حساب کاربری خود شوید.');
                    } else {
                        // Not verified yet: no dead toast. Straight to the
                        // billing chat, with the reader's message written.
                        window.open(await billingHelpUrl(trackingCode), '_blank');
                    }
                } catch (err) {
                    notify('خطا در برقراری ارتباط با سرور تأیید پرداخت.');
                } finally {
                    verifyPaymentBtn.innerHTML = ogHtml;
                    verifyPaymentBtn.style.pointerEvents = 'auto';
                }
            });
        }

    } catch (err) {
        console.error('API Connection Error:', err);
    }
})();
