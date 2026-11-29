// ==========================================================================
// 40. Gift checkout
// ==========================================================================
// A gift is a different purchase, not a different setting on the same form. So
// this module owns one thing the payment overlay can wear -- a body of its own,
// written in the page's markup and swapped in when «هدیه» is pressed -- and the
// money machine in 16-premium-content-payments.js never learns the difference:
// the same rails, the same tiers, the same order, the same receipt. What is
// only ever gift business lives here: the three fields, and the door that lets a
// sender who already holds a card walk to the card instead of paying twice.
// The picture itself belongs to 41-gift-card.js.

(async () => {
    const overlay = document.getElementById('payment-modal-overlay');
    const giftTpl = document.getElementById('gift-checkout-tpl');
    if (!overlay || !giftTpl) return;

    /* The dialog's body is thrown away and rebuilt whenever the order moves on.
       So nothing here may hold on to an element: every lookup goes back to the
       document, the clicks are caught on the overlay that never gets replaced,
       and the words the reader typed are kept beside this module rather than
       inside the fields. */
    const box = () => overlay.querySelector('.auth-modal-box');
    const find = (id) => document.getElementById(id);

    const draft = { recipientName: '', recipientEmail: '', giftMessage: '', senderName: '' };

    /* The work this page is selling, in the same shape the paywall and the
       Worker use: the last segment of the path. */
    const currentSlug = (() => {
        const last = window.location.pathname.replace(/^\/|\/$/g, '').split('/').pop().replace('.html', '');
        return last || 'home';
    })();

    const liveToken = async () => {
        try {
            const { data } = await window.asbSupabase.auth.getSession();
            return (data && data.session && data.session.access_token) || '';
        } catch (e) { return ''; }
    };

    /* The client is built by the page's own library, which arrives from a
       script tag: when the gift dialog is opened in the page's first heartbeat
       it can be asking a question with nobody left to answer it. 33a waits for
       the same client before it asks who the reader is, and this waits too --
       a role that was never read is not a role that was denied. */
    const clientReady = async () => {
        const started = Date.now();
        while (!window.asbSupabase) {
            if (Date.now() - started > 10000) return null;
            await new Promise((resolve) => setTimeout(resolve, 120));
        }
        return window.asbSupabase;
    };

    /* ------------------------------------------------------------ the body */

    const bodyHTML = () => giftTpl.innerHTML;

    const typedValue = (id, key) => {
        const el = find(id);
        return String((el && el.value) || draft[key] || '').trim();
    };

    const restoreDraft = () => {
        const pairs = [
            ['gift-recipient-name', 'recipientName'],
            ['gift-recipient-email', 'recipientEmail'],
            ['gift-message', 'giftMessage'],
            ['buyer-name-input', 'senderName'],
        ];
        pairs.forEach(([id, key]) => {
            const el = find(id);
            if (el && !el.value) el.value = draft[key];
        });
    };

    /* ------------------------------------------------------ the price cards */
    /* The order is charged the tier lit on the paywall (selectedTier() in
       16-premium-content-payments.js), which sits hidden behind this dialog.
       So the gift shows that choice, a press here moves the paywall's own
       light, and each pay row prints the amount the press will cost. */
    const paywallCards = () => Array.from(document.querySelectorAll('#paywall-overlay .paywall-tier-btn'));
    const laneOf = (btn) => btn.dataset.lane || 'rial';

    const chosenTier = () => {
        const lit = paywallCards().find((btn) => btn.classList.contains('active'));
        return (lit && lit.dataset.tier) || 'base';
    };

    const paintTiers = () => {
        const tier = chosenTier();
        overlay.querySelectorAll('.gift-tier-btn').forEach((btn) => {
            const on = btn.dataset.giftTier === tier;
            btn.classList.toggle('active', on);
            btn.setAttribute('aria-checked', on ? 'true' : 'false');
        });
        overlay.querySelectorAll('.gift-pay-amount').forEach((hint) => {
            const text = tier === 'special' ? hint.dataset.special : hint.dataset.base;
            if (text) hint.textContent = text;
        });
    };

    const chooseTier = (tier) => {
        const cards = paywallCards();
        const lit = cards.find((btn) => btn.classList.contains('active'));
        const lane = lit ? laneOf(lit) : 'rial';
        const target = cards.find((btn) => (btn.dataset.tier || 'base') === tier && laneOf(btn) === lane);
        if (!target) return;
        cards.forEach((btn) => btn.classList.toggle('active', btn === target));
        paintTiers();
    };

    /* ------------------------------------------------------ the note's limit */
    /* The card prints a dedication in four lines at most, so the field stops
       where the picture does. `maxlength` is what actually refuses the next
       character — a browser cuts a pasted paragraph at the same limit — and the
       count under the field is only the sender's own view of that wall. At zero
       it wears the colour the rest of the form uses for bad news: a limit
       reached silently is a limit discovered later, in the card. */
    const MESSAGE_LIMIT = 140;
    const faDigits = (value) => String(value).replace(/[0-9]/g, (d) => '۰۱۲۳۴۵۶۷۸۹'[d]);

    const renderMessageCount = () => {
        const field = find('gift-message');
        const count = find('gift-message-count');
        if (!field || !count) return;
        const left = Math.max(0, MESSAGE_LIMIT - String(field.value || '').length);
        const full = left === 0;
        count.textContent = `${faDigits(left)} نویسه باقی‌مانده`;
        count.classList.toggle('is-full', full);
        field.classList.toggle('is-full', full);
        field.setAttribute('aria-describedby', count.id);
    };

    /* --------------------------------------------------- what the page knows */

    /* A friend's email address is very often the name of their account already.
       Asking the reader to type the name too, when they have just pasted the
       address, is the same question twice -- so the address is asked once and
       the name comes back by itself, and stays only a guess the sender is free
       to overwrite. */
    let guessWritten = false;

    const lookupRecipient = async (email) => {
        const bare = String(email || '').trim().toLowerCase();
        if (!/^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/.test(bare)) return;
        let token = '';
        try {
            const { data } = await window.asbSupabase.auth.getSession();
            token = (data && data.session && data.session.access_token) || '';
        } catch (e) { return; }
        if (!token) return;
        let name = '';
        try {
            const res = await fetch(`/api/profile/lookup?email=${encodeURIComponent(bare)}`, {
                headers: { 'Authorization': `Bearer ${token}` }
            });
            const answer = await res.json().catch(() => ({}));
            name = res.ok && answer && answer.name ? String(answer.name).trim() : '';
        } catch (e) { return; }
        const target = find('gift-recipient-name');
        if (!name || !target) return;
        /* Only ever replaces a name this lookup put there, never one the sender
           chose: the eye is on the address, and a form that edits what you typed
           while you watch is a form you stop trusting. */
        if (target.value.trim() && !guessWritten) return;
        target.value = name;
        guessWritten = true;
        draft.recipientName = name;
    };

    let lookupTimer = 0;
    const scheduleLookup = (email, immediate) => {
        clearTimeout(lookupTimer);
        if (!email) return;
        lookupTimer = setTimeout(() => lookupRecipient(email), immediate ? 0 : 550);
    };

    /* ------------------------------------------------------- keeping the form */

    overlay.addEventListener('input', (e) => {
        const id = e.target && e.target.id;
        if (id === 'gift-recipient-name') {
            draft.recipientName = e.target.value;
            guessWritten = false;
            const hint = find('gift-recipient-hint');
            if (hint) { hint.textContent = ''; hint.classList.remove('pay-name-error'); }
        } else if (id === 'gift-recipient-email') {
            draft.recipientEmail = e.target.value;
            const hint = find('gift-email-hint');
            if (hint) { hint.textContent = ''; hint.classList.remove('pay-name-error'); }
            scheduleLookup(e.target.value, false);
        } else if (id === 'gift-message') {
            draft.giftMessage = e.target.value;
            renderMessageCount();
        } else if (id === 'buyer-name-input') {
            draft.senderName = e.target.value;
        }
    });

    overlay.addEventListener('blur', (e) => {
        if (e.target && e.target.id === 'gift-recipient-email') {
            scheduleLookup(e.target.value, true);
        }
    }, true);

    /* A rebuilt dialog arrives empty, so whatever the reader typed has to be
       written back over it -- otherwise their own words vanish between the two
       rails and they are left guessing which one the money will move in. */
    let installedFor = null;

    /* --------------------------------------------------- who may give free */
    /* Two kinds of account issue a card without money moving: a site
       administrator, for any work, and a verified creator, for a work their
       own name stands on. The Worker answers which one this reader is; this
       screen only dresses the dialog for the answer. It is asked again behind
       the button, so a role that has since been taken away is refused there
       rather than trusted here. */
    let issuerRole = '';
    let eligibilityAt = 0;
    let eligibilityFor = '';

    const syncIssuerChrome = () => {
        const issue = find('gift-admin-issue-btn');
        const rails = document.querySelector('.gift-dialog-body .pay-options');
        if (!issue || !rails) return;
        const free = issuerRole === 'admin' || issuerRole === 'creator';
        rails.hidden = free;
        const desc = find('payment-modal-desc');
        if (desc) desc.hidden = free;
        issue.hidden = !free;
        if (free) {
            issue.textContent = issuerRole === 'creator'
                ? 'صدور رایگان کارت هدیه'
                : 'صدور آنی کارت هدیه (مدیر)';
        }
    };

    const refreshEligibility = async (force) => {
        if (!force && eligibilityFor === currentSlug && Date.now() - eligibilityAt < 60000) {
            syncIssuerChrome();
            return issuerRole;
        }
        const client = await clientReady();
        if (!client) return issuerRole;
        const token = await liveToken();
        if (!token) {
            /* Nobody is signed in, so there is no role to learn and the dialog
               keeps the money rails. The answer is deliberately not stamped
               into the cache: a reader who signs in without leaving this screen
               is a different reader, and the next time the form is built the
               question is worth asking again. */
            issuerRole = '';
            syncIssuerChrome();
            return '';
        }
        try {
            const res = await fetch(`/api/gift/eligibility?slug=${encodeURIComponent(currentSlug)}`, {
                headers: { 'Authorization': `Bearer ${token}` },
                cache: 'no-store'
            });
            const answer = await res.json().catch(() => ({}));
            if (res.ok && answer && answer.ok) {
                issuerRole = String(answer.role || '');
            }
        } catch (e) { /* the dialog keeps the paid rails */ }
        eligibilityFor = currentSlug;
        eligibilityAt = Date.now();
        syncIssuerChrome();
        return issuerRole;
    };

    const noteAdmin = () => {
        const admin = window.asbAdmin;
        if (admin && admin.ready) admin.ready.then(() => refreshEligibility(false)).catch(() => { });
        else refreshEligibility(false);
    };

    document.addEventListener('asb:site-admin', () => refreshEligibility(true));

    const install = () => {
        syncIssuerChrome();
        noteAdmin();
        const current = find('gift-recipient-name');
        if (!current) return;
        if (installedFor !== current) {
            installedFor = current;
            restoreDraft();
            if (draft.recipientEmail) scheduleLookup(draft.recipientEmail, false);
        }
        /* The count is restated on every look rather than only on a new body: a
           dialog rebuilt around the same field arrives with an empty line under
           the note, and a limit nobody can see is a limit nobody can plan by. */
        renderMessageCount();
        paintTiers();
    };

    if (box()) {
        const watcher = new MutationObserver(install);
        watcher.observe(box(), { childList: true });
    }

    /* ---------------------------------------------------- the «هدیه» button */
    /* Two different reasons bring a reader here, and both are the same gift:
       someone who owns the work and wants to hand a second copy on -- their buy
       button has become a receipt, so the row of actions carries the offer
       instead -- and someone who owns nothing and is buying purely for a
       friend. Holding a book is never a price on giving one, so nothing here
       asks who owns what; the paywall curtain simply is not what this button
       opens. The button itself only exists for a signed-in reader, and an
       order is refused before any money moves if the account is not real.

       The button is also always a blank order form. A reader who sent a copy
       last week and wants to send another is not asking for the first card
       back, and a shelf looked up on every tap made them hunt for the way out
       of an old gift before they could buy a new one. The card a payment
       produced still opens on its own -- the moment its code lands, and from
       the library shelf a sender goes to when they are looking for it. Nothing
       is revoked or expired to get here; the button simply stops assuming that
       a return visit is about the gift it already made. */
    const giftPick = find('gift-pick-btn');
    if (giftPick) {
        giftPick.addEventListener('click', () => {
            if (typeof window.asbOpenPayment === 'function') window.asbOpenPayment(true);
        });
    }

    window.asbGift = {
        bodyHTML,
        /* The form has one voice for bad news -- the hint under the field the
           news is about. The caller names that field; a refusal about a
           recipient belongs under the address that was just offered, which is
           the default. Typing in either field clears its own hint. */
        showError: (message, hintId = 'gift-email-hint') => {
            const hint = find(hintId) || find('gift-email-hint');
            if (!hint) return;
            hint.textContent = String(message || '');
            hint.classList.add('pay-name-error');
        },
        fields: () => ({
            recipientName: typedValue('gift-recipient-name', 'recipientName'),
            recipientEmail: typedValue('gift-recipient-email', 'recipientEmail'),
            giftMessage: typedValue('gift-message', 'giftMessage'),
            senderName: typedValue('buyer-name-input', 'senderName'),
            /* Every card is issued in the house's own face. The colour is not a
               question the order form asks, because a sender choosing a colour
               for a picture they have not seen yet is choosing blind -- the
               swatches live on the card window, where the card is on screen and
               the choice is saved to the code the moment it is made. */
            cardTheme: 'night',
        }),
    };

    /* --------------------------------------------------- issuing on the spot */
    /* The card is the gift, and for an administrator or a creator the card is
       ready before the form is closed. The Worker has already said who this
       account is; the bearer is read at the moment of sending because the page
       may have been open for an hour since that answer. */
    const EMAIL_RE = /^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/;
    /* The recipient field also takes an Iranian mobile; the Worker stores it. */
    const isGiftPhone = (value) => /^(?:\+98|0098|98|0)?9\d{9}$/.test(String(value || '').replace(/[۰-۹]/g, (d) => String(d.charCodeAt(0) - 0x06f0)).replace(/[٠-٩]/g, (d) => String(d.charCodeAt(0) - 0x0660)).replace(/[\s\-()]/g, ''));

    const renewedToken = async () => {
        try {
            const { data } = await window.asbSupabase.auth.refreshSession();
            return (data && data.session && data.session.access_token) || '';
        } catch (e) { return ''; }
    };

    const postInstant = (token, payload) => fetch('/api/gift/instant', {
        method: 'POST',
        headers: {
            'Content-Type': 'application/json',
            'Authorization': `Bearer ${token}`
        },
        body: JSON.stringify(payload)
    });

    const closeDialog = () => {
        overlay.setAttribute('aria-hidden', 'true');
        overlay.classList.remove('active');
        document.body.classList.remove('asb-modal-lock');
    };

    let issuing = false;

    const issueFreeGift = async () => {
        const btn = find('gift-admin-issue-btn');
        if (!btn || issuing) return;
        if (issuerRole !== 'admin' && issuerRole !== 'creator') {
            await refreshEligibility(true);
            if (issuerRole !== 'admin' && issuerRole !== 'creator') return;
        }

        const fields = window.asbGift.fields();
        if (!fields.recipientName) {
            window.asbGift.showError('لطفاً نام گیرنده را وارد کنید.', 'gift-recipient-hint');
            const input = find('gift-recipient-name');
            if (input) input.focus();
            return;
        }
        if (fields.recipientEmail && !EMAIL_RE.test(fields.recipientEmail) && !isGiftPhone(fields.recipientEmail)) {
            window.asbGift.showError('لطفاً ایمیل یا شماره را درست کنید یا جایش را خالی بگذارید.');
            const input = find('gift-recipient-email');
            if (input) input.focus();
            return;
        }
        if (!window.asbSupabase) return;

        issuing = true;
        btn.disabled = true;
        try {
            let token = await liveToken();
            if (!token) {
                if (typeof window.asbOpenLoginModal === 'function') window.asbOpenLoginModal();
                return;
            }
            let res = await postInstant(token, { slug: currentSlug, ...fields });
            if (res.status === 401) {
                token = await renewedToken();
                if (token) res = await postInstant(token, { slug: currentSlug, ...fields });
            }
            const answer = await res.json().catch(() => ({}));

            if (res.status === 401) {
                if (window.asbAdmin && window.asbAdmin.refresh) window.asbAdmin.refresh();
                if (typeof window.asbOpenLoginModal === 'function') window.asbOpenLoginModal();
                return;
            }
            if (res.status === 403) {
                await refreshEligibility(true);
                window.asbGift.showError('اجازه‌ی صدور رایگان این کارت هدیه را ندارید.');
                return;
            }
            if (res.status === 409 && answer.error === 'recipient_already_owns') {
                window.asbGift.showError('کاربر مورد نظرتان پیش‌تر این اثر را تهیه کرده‌است.');
                return;
            }
            if (!res.ok || !answer.ok || !answer.giftCode) {
                window.asbGift.showError(answer.message || 'خطا در برقراری ارتباط با سرور.');
                return;
            }

            closeDialog();
            if (window.asbGiftCard) {
                window.asbGiftCard.open(answer, { onNew: () => window.asbOpenPayment(true) });
            }
        } catch (e) {
            window.asbGift.showError('خطا در برقراری ارتباط با سرور.');
        } finally {
            issuing = false;
            btn.disabled = false;
        }
    };

    overlay.addEventListener('click', (e) => {
        const tierBtn = e.target.closest && e.target.closest('.gift-tier-btn');
        if (tierBtn) {
            e.preventDefault();
            chooseTier(tierBtn.dataset.giftTier);
            return;
        }
        const btn = e.target.closest && e.target.closest('#gift-admin-issue-btn');
        if (!btn) return;
        e.preventDefault();
        issueFreeGift();
    });
})();
