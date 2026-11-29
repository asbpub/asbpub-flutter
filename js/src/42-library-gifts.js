// ==========================================================================
// 42. Gifts in the library
// ==========================================================================
// The reader's own shelf of gifts: what was sent and not yet opened, what
// arrived, what has been paid for and is still waiting on the office, and the
// one banner that matters -- somebody paid for this reader and the code has not
// reached them yet. The worker answers all of it from the token, so nothing here
// trusts a browser-typed address, and a library with no gifts stays as it was.

(async () => {
    const slot = document.getElementById('lib-gifts-slot');
    if (!slot) return;

    const wait = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

    const waitForSupabase = async () => {
        for (let i = 0; i < 130; i++) {
            if (window.asbSupabase) return window.asbSupabase;
            await wait(150);
        }
        return null;
    };

    const say = (msg) => {
        if (typeof window.asbToast === 'function') window.asbToast(msg);
    };

    const GIFT_ICON = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" '
        + 'stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">'
        + '<rect x="3" y="8" width="18" height="4" rx="1"></rect>'
        + '<path d="M12 8v13"></path>'
        + '<path d="M19 12v7a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2v-7"></path>'
        + '<path d="M7.5 8a2.5 2.5 0 0 1 0-5C11 3 12 8 12 8s1-5 4.5-5a2.5 2.5 0 0 1 0 5"></path></svg>';

    const COPY_ICON = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" '
        + 'stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">'
        + '<rect x="9" y="9" width="12" height="12" rx="2"></rect>'
        + '<path d="M5 15H4a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h9a2 2 0 0 1 2 2v1"></path></svg>';

    /* The two pens the action bar needs. Both are drawn on the same 24-point
       grid as the gift and copy icons above, so a row's three buttons share one
       optical size instead of trading a gift for a chunky pencil. */
    const EDIT_ICON = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" '
        + 'stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">'
        + '<path d="M12 20h9"></path>'
        + '<path d="M16.5 3.5a2.12 2.12 0 0 1 3 3L7 19l-4 1 1-4Z"></path></svg>';

    const TRASH_ICON = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" '
        + 'stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">'
        + '<path d="M3 6h18"></path>'
        + '<path d="M8 6V4a1 1 0 0 1 1-1h6a1 1 0 0 1 1 1v2"></path>'
        + '<path d="M19 6l-1 14a2 2 0 0 1-2 2H8a2 2 0 0 1-2-2L5 6"></path></svg>';

    const head = (title) => `
        <div class="lib-section-head">
            <h2 class="lib-section-title">${title}</h2>
        </div>`;

    /* The four states a code can be in, in the shelf's own words. A paid order
       that has not been approved is a fifth row, but it is not a code yet and
       says so elsewhere. */
    const STATUS_LABELS = {
        pending: 'در انتظار دریافت',
        redeemed: 'دریافت‌شده',
        revoked: 'لغو‌شده',
        expired: 'منقضی'
    };
    const statusLabel = (status) => STATUS_LABELS[status] || STATUS_LABELS.pending;

    const dateLabel = (iso) => {
        if (!iso) return '';
        const date = new Date(iso);
        if (isNaN(date.getTime())) return '';
        try {
            return new Intl.DateTimeFormat('fa-IR', { year: 'numeric', month: 'short', day: 'numeric' }).format(date);
        } catch (e) { return ''; }
    };

    const themeSwatches = (activeKey, attribute) => {
        const themes = (window.asbGiftCard && window.asbGiftCard.CARD_THEMES) || [
            { key: 'night', name: 'شب' },
            { key: 'paper', name: 'کاغذ' },
            { key: 'ochre', name: 'اخرایی' },
            { key: 'blue', name: 'آبی' },
            { key: 'red', name: 'سرخ' }
        ];
        return themes.map((theme) => `
            <button type="button" class="gift-theme gift-card--${theme.key}${theme.key === activeKey ? ' is-on' : ''}"
                ${attribute}="${theme.key}" aria-label="حالت ${theme.name}"
                aria-pressed="${theme.key === activeKey}" title="حالت ${theme.name}">
                <span class="gift-theme-face"></span>
            </button>`).join('');
    };

    /* One button, and the modal that belongs to it lives in the page already.
       A code is eight letters, so the entry is a door rather than a section:
       the shelf underneath it stays where the reader left it. */
    const entryHTML = `
        <div class="lib-gift-entry" id="lib-gift-entry">
            <button type="button" class="lib-gift-entry-btn" data-gift-redeem>
                ${GIFT_ICON}<span>ثبت کد هدیه</span>
            </button>
        </div>`;

    const coverOf = (gift) => (gift.cover
        ? `<img class="lib-gift-cover" src="${escapeHTML(gift.cover)}" alt="" loading="lazy">`
        : `<span class="lib-gift-cover lib-gift-cover--empty" aria-hidden="true"></span>`);

    /* The gift's own words, handed to 41-gift-card.js so the picture drawn here
       is the same picture the checkout drew: the shelf knows the code, the work,
       the dedication and the two names, which is the whole card. */
    const giftsByCode = {};

    const cardOf = (gift) => ({
        giftCode: gift.code,
        slug: gift.content_slug,
        workTitle: gift.workTitle,
        workCreator: gift.workCreator,
        workTranslator: gift.workTranslator,
        workCover: gift.cover,
        recipientName: gift.recipientName,
        senderName: gift.senderName,
        giftMessage: gift.message,
        giftStatus: gift.status,
        cardTheme: gift.cardTheme || 'night',
        canEdit: !!gift.canEdit,
        canDelete: !!gift.canDelete,
    });

    /* One row, both rails. A sent gift shows its code because the sender is the
       only one who can deliver it, and a received one does not because there is
       nothing left to copy. A received row goes to the work itself: the code it
       was opened with is spent, and a rail that led back to «this code has been
       used» would be a shelf that takes the reader somewhere worse.

       A gift the office has not confirmed is a row too, not a silence. The
       sender paid and has one question -- where is it? -- and the only thing
       they can act on is the order's tracking code, the number to quote in the
       billing chat. It is not a gift code and is never called one: the real code
       is minted when the payment is approved. */
    /* One gift, one compact row: the work, who it went to (or came from)
       and when, the code with its copy button while it can still be used,
       and the status underneath. A sent row opens the gift card; a received
       row opens the work. */
    const stateOf = (gift, sent) => (sent && !gift.code) ? 'unpaid'
        : (gift.status === 'revoked' || gift.status === 'expired') ? 'closed'
        : gift.status === 'redeemed' ? 'redeemed' : 'pending';

    const rowHTML = (gift, sent, urlBySlug) => {
        const state = stateOf(gift, sent);
        const status = state === 'unpaid' ? 'در انتظار تأیید پرداخت' : statusLabel(gift.status);
        const date = dateLabel(gift.created_at);
        const who = sent ? `به ${gift.recipientName || 'گیرنده'}` : `از طرف ${gift.senderName || 'یک دوست'}`;
        const showCode = sent && (state === 'pending' || state === 'unpaid');
        const code = state === 'unpaid' ? gift.orderCode : gift.code;
        const codeLine = showCode && code ? `
                    <span class="lib-gift-code-line">${state === 'unpaid' ? 'کد پیگیری' : 'کد هدیه'}:
                        <button type="button" class="lib-gift-code" data-copy-code="${escapeHTML(code)}" dir="ltr"
                            title="${state === 'unpaid' ? 'کپی کد پیگیری سفارش' : 'کپی کد هدیه'}">${escapeHTML(code)}${COPY_ICON}</button>
                    </span>` : '';
        const actions = sent && gift.code && (gift.canEdit || gift.canDelete) ? `
                <span class="lib-gift-row-actions">
                    ${gift.canEdit ? `<button type="button" class="lib-gift-icon-btn" data-gift-edit="${escapeHTML(gift.code)}" aria-label="ویرایش">${EDIT_ICON}</button>` : ''}
                    ${gift.canDelete ? `<button type="button" class="lib-gift-icon-btn is-danger" data-gift-delete="${escapeHTML(gift.code)}" aria-label="حذف">${TRASH_ICON}</button>` : ''}
                </span>` : '';
        /* Only a gift still waiting to be claimed opens its card: that is the
           one with something left to send. A received or revoked gift has
           nothing to send any more, so its row opens the work instead. */
        const url = urlBySlug[gift.content_slug] || '';
        const opener = sent && gift.code && state === 'pending'
            ? `<button type="button" class="lib-gift-open" data-gift-card="${escapeHTML(gift.code)}" aria-label="مشاهده‌ی کارت هدیه‌ی ${escapeHTML(gift.workTitle || '')}"></button>`
            : (url ? `<a class="lib-gift-open" href="${escapeHTML(url)}" aria-label="${escapeHTML(gift.workTitle || '')}"></a>` : '');
        return `
            <div class="lib-gift-row" data-gift-state="${state}">
                ${opener}
                ${coverOf(gift)}
                <span class="lib-gift-row-body">
                    <span class="lib-gift-row-title">${escapeHTML(gift.workTitle || '')}</span>
                    <span class="lib-gift-row-byline">${escapeHTML(who)}${date ? ` · ${escapeHTML(date)}` : ''}</span>
                    ${codeLine}
                    <span class="lib-gift-row-status is-${state}">${status}</span>
                </span>
                ${actions}
            </div>`;
    };

    const render = (data, urlBySlug) => {
        const waiting = data.waiting || [];
        const received = data.received || [];
        const sent = data.sent || [];
        Object.keys(giftsByCode).forEach((key) => { delete giftsByCode[key]; });
        const outgoing = [...(data.pending || []), ...sent];
        outgoing.forEach((gift) => { if (gift.code) giftsByCode[gift.code] = gift; });

        const count = (state) => outgoing.filter((g) => stateOf(g, true) === state).length;
        /* Order the owner asked for: all, received, waiting, revoked. A status
           with nothing in it is left out, «همه» always stays. */
        const chips = [
            ['all', 'همه', outgoing.length],
            ['redeemed', 'دریافت‌شده', count('redeemed')],
            ['pending', 'در انتظار دریافت', count('pending')],
            ['closed', 'لغوشده', count('closed')]
        ]
            .map(([key, label, n]) => `<button type="button" class="lib-gift-chip${key === 'all' ? ' is-on' : ''}" data-gift-filter="${key}">${label} <b>${faDigits(n)}</b></button>`)
            .join('');
        /* The page has one shape for everyone: a reader with no gifts yet
           sees the same two tabs, each saying it is empty, instead of a bare
           code box. «رسیده‌ها» opens first only when it alone has rows. */
        const firstDir = outgoing.length || !received.length ? 'sent' : 'received';
        const lists = `
                <div class="lib-gift-seg" role="group" aria-label="هدیه‌ها">
                    <button type="button" class="${firstDir === 'sent' ? 'is-on' : ''}" data-gift-dir="sent">فرستاده‌ها <b>${faDigits(outgoing.length)}</b></button>
                    <button type="button" class="${firstDir === 'received' ? 'is-on' : ''}" data-gift-dir="received">رسیده‌ها <b>${faDigits(received.length)}</b></button>
                </div>
                <div class="lib-gift-chips" data-gift-chips${firstDir === 'sent' ? '' : ' hidden'}>${chips}</div>
                <div class="lib-gift-list" data-gift-list="sent"${firstDir === 'sent' ? '' : ' hidden'}>
                    ${outgoing.map((g) => rowHTML(g, true, urlBySlug)).join('') || '<p class="lib-gift-empty">هنوز هدیه‌ای نفرستاده‌اید.</p>'}
                    <button type="button" class="lib-gift-more-btn" data-gift-more aria-expanded="false" hidden><span data-gift-more-label></span><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><polyline points="6 9 12 15 18 9"></polyline></svg></button>
                </div>
                <div class="lib-gift-list" data-gift-list="received"${firstDir === 'received' ? '' : ' hidden'}>
                    ${received.map((g) => rowHTML(g, false, urlBySlug)).join('') || '<p class="lib-gift-empty">هنوز هدیه‌ای دریافت نکرده‌اید.</p>'}
                </div>`;

        slot.innerHTML = `
            <section class="lib-gifts">
                <button type="button" class="lib-gift-redeem-bar" data-gift-redeem>
                    <span class="lib-gift-redeem-ph">کد هدیه را وارد کنید</span>
                    <span class="lib-gift-redeem-btn">ثبت</span>
                </button>
                ${waiting.map((gift) => `
                    <div class="lib-gift-waiting">
                        <span class="lib-gift-waiting-icon" aria-hidden="true">🎁</span>
                        <span class="lib-gift-waiting-text">شما هدیه‌ای از طرف ${escapeHTML(gift.senderName || 'یک دوست')} دارید</span>
                        <a class="lib-gift-waiting-cta" data-gift-redeem data-gift-code="${escapeHTML(gift.code)}"
                            href="/library?gift=${encodeURIComponent(gift.code)}">مشاهده و دریافت</a>
                    </div>`).join('')}
                ${lists}
            </section>`;

        slot.querySelectorAll('[data-gift-dir]').forEach((btn) => {
            btn.addEventListener('click', () => {
                const dir = btn.getAttribute('data-gift-dir');
                slot.querySelectorAll('[data-gift-dir]').forEach((b) => b.classList.toggle('is-on', b === btn));
                slot.querySelectorAll('[data-gift-list]').forEach((l) => { l.hidden = l.getAttribute('data-gift-list') !== dir; });
                const chipRow = slot.querySelector('[data-gift-chips]');
                if (chipRow) chipRow.hidden = dir !== 'sent';
            });
        });

        /* A long list folds after five rows; «نمایش بیش‌تر» opens the rest and
           «نمایش کم‌تر» folds it again. The fold follows the chip in use. */
        const FOLD_AT = 5;
        let giftFilter = 'all';
        let giftOpen = false;
        const applyGiftList = () => {
            const rows = [...slot.querySelectorAll('[data-gift-list="sent"] .lib-gift-row')];
            const matching = rows.filter((row) => giftFilter === 'all' || row.getAttribute('data-gift-state') === giftFilter);
            rows.forEach((row) => { row.hidden = true; });
            matching.forEach((row, i) => { row.hidden = !giftOpen && i >= FOLD_AT; });
            const more = slot.querySelector('[data-gift-more]');
            if (more) {
                const extra = matching.length - FOLD_AT;
                more.hidden = extra <= 0;
                // The label lives in its own span so the chevron survives the rewrite.
                more.querySelector('[data-gift-more-label]').textContent = giftOpen ? 'نمایش کم‌تر' : `نمایش بیش‌تر (${faDigits(Math.max(0, extra))})`;
                more.setAttribute('aria-expanded', giftOpen ? 'true' : 'false');
            }
        };
        applyGiftList();
        const moreBtn = slot.querySelector('[data-gift-more]');
        if (moreBtn) {
            moreBtn.addEventListener('click', () => {
                const closing = giftOpen;
                giftOpen = !giftOpen;
                applyGiftList();
                // Folding back returns to the list's top instead of leaving the reader below it.
                const top = slot.querySelector('.lib-gift-seg') || slot;
                if (closing) window.asbScrollBelowHeader(top);
            });
        }

        slot.querySelectorAll('[data-gift-filter]').forEach((btn) => {
            btn.addEventListener('click', () => {
                giftFilter = btn.getAttribute('data-gift-filter');
                giftOpen = false;
                slot.querySelectorAll('[data-gift-filter]').forEach((b) => b.classList.toggle('is-on', b === btn));
                applyGiftList();
            });
        });

        slot.querySelectorAll('[data-copy-code]').forEach((btn) => {
            btn.addEventListener('click', async (e) => {
                e.stopPropagation();
                const code = btn.getAttribute('data-copy-code');
                const label = btn.title === 'کپی کد پیگیری سفارش'
                    ? 'کد پیگیری سفارش کپی شد.' : 'کد هدیه کپی شد.';
                try {
                    await navigator.clipboard.writeText(code);
                    say(label);
                } catch (err) {
                    say(code);
                }
            });
        });

        slot.querySelectorAll('[data-gift-card]').forEach((btn) => {
            btn.addEventListener('click', () => {
                const gift = giftsByCode[btn.getAttribute('data-gift-card')];
                if (!gift || !window.asbGiftCard) return;
                window.asbGiftCard.open(cardOf(gift));
            });
        });

        slot.querySelectorAll('[data-gift-edit]').forEach((btn) => {
            btn.addEventListener('click', () => {
                const gift = giftsByCode[btn.getAttribute('data-gift-edit')];
                if (gift) openEdit(gift);
            });
        });

        slot.querySelectorAll('[data-gift-delete]').forEach((btn) => {
            btn.addEventListener('click', () => {
                const gift = giftsByCode[btn.getAttribute('data-gift-delete')];
                if (gift) removeGift(gift);
            });
        });
    };

    /* A code from any chat app, typed here or pasted from the link a sender
       left behind. The library answers in place: the reader is already standing
       where their shelves are, and a trip to another page to type eight letters
       is a trip for nothing. The repair below is the one the gift page and the
       worker both run, so a paste with a line-break or eaten dashes is a lookup
       rather than a dead end. */
    const CODE_ALPHABET = /^[23456789ABCDEFGHJKMNPQRSTUVWXYZ]{8}$/;

    const tidy = (raw) => {
        const bare = String(raw || '').toUpperCase().replace(/[\s\u00A0\u200B_-]/g, '');
        const body = bare.startsWith('GIFT') ? bare.slice(4) : bare;
        return CODE_ALPHABET.test(body) ? `GIFT-${body.slice(0, 4)}-${body.slice(4)}` : '';
    };

    const overlay = document.getElementById('gift-redeem-modal');
    const input = document.getElementById('gift-redeem-input');
    const form = document.getElementById('gift-redeem-form');
    const note = document.getElementById('gift-redeem-note');
    const cta = document.getElementById('gift-redeem-cta');

    const writeNote = (msg) => {
        if (!note) return;
        if (!msg) { note.hidden = true; note.textContent = ''; return; }
        note.textContent = msg;
        note.hidden = false;
    };

    /* A reader standing at this box with a code that will not work has one
       place left to go, and both the sentence that turns a code away and the
       one that admits the site itself failed say so. The worker answers with
       the same words; these are for the failures that never reach it -- a code
       too mangled to send, a request that dies on the way. */
    const SUPPORT_NOTE = 'در صورت بروز مشکل، لطفاً به پشتیبانی نشر اسب پیام دهید: https://t.me/asb_pub_billing';
    const BAD_CODE_NOTE = `کد هدیه معتبر نیست. ${SUPPORT_NOTE}`;
    const SYSTEM_NOTE = `دریافت هدیه انجام نشد. ${SUPPORT_NOTE}`;

    const closeRedeem = () => {
        if (!overlay) return;
        overlay.setAttribute('aria-hidden', 'true');
        overlay.classList.remove('active');
        document.body.classList.remove('asb-modal-lock');
    };

    /* The code leaves the address only once it has been spent. A reader who
       closes the box to answer the door keeps the link that brought them, and
       a reload puts the gift back in front of them. */
    const clearCodeFromUrl = () => {
        if (!new URLSearchParams(window.location.search).get('gift')) return;
        window.history.replaceState({}, '', window.location.pathname);
    };

    const openRedeem = (code) => {
        if (!overlay || !input) return;
        input.value = code || '';
        writeNote('');
        overlay.setAttribute('aria-hidden', 'false');
        overlay.classList.add('active');
        document.body.classList.add('asb-modal-lock');
        setTimeout(() => {
            input.focus();
            if (code) input.setSelectionRange(code.length, code.length);
        }, 60);
    };

    const sessionOf = async () => {
        const client = await waitForSupabase();
        if (!client) return null;
        try {
            const { data } = await client.auth.getSession();
            return data && data.session ? data.session : null;
        } catch (e) {
            return null;
        }
    };

    /* ------------------------------------------------------ editing a card */
    /* A card is editable only while it is waiting to be received, and the
       Worker says who may hold that pen: its sender, its creator, or a site
       administrator. This window writes the same three fields the checkout
       first asked for, so an edit cannot quietly change what the gift is --
       only who it names, what it says, and what colour it wears. */
    let editOverlay = null;
    let editGift = null;
    let editTheme = 'night';
    let editSaving = false;

    const closeEdit = () => {
        if (!editOverlay) return;
        editOverlay.setAttribute('aria-hidden', 'true');
        editOverlay.classList.remove('active');
        if (!document.querySelector('.auth-modal-overlay.active')) {
            document.body.classList.remove('asb-modal-lock');
        }
        editGift = null;
    };

    const syncEditThemes = () => {
        if (!editOverlay) return;
        editOverlay.querySelectorAll('[data-edit-theme]').forEach((btn) => {
            const on = btn.getAttribute('data-edit-theme') === editTheme;
            btn.classList.toggle('is-on', on);
            btn.setAttribute('aria-pressed', String(on));
        });
    };

    /* The note has one limit across the house, and this window is the second of
       the two places it is typed: the card prints four lines at most, so the
       field stops where the picture does. `maxlength` refuses the next
       character; the count underneath is the sender's own view of the same
       wall, and at zero it wears the form's warning colour. */
    const MESSAGE_LIMIT = 140;
    const faDigits = (value) => String(value).replace(/[0-9]/g, (d) => '۰۱۲۳۴۵۶۷۸۹'[d]);

    const renderEditCount = () => {
        if (!editOverlay) return;
        const field = editOverlay.querySelector('#gift-edit-message');
        const count = editOverlay.querySelector('#gift-edit-message-count');
        if (!field || !count) return;
        const left = Math.max(0, MESSAGE_LIMIT - String(field.value || '').length);
        const full = left === 0;
        count.textContent = `${faDigits(left)} نویسه باقی‌مانده`;
        count.classList.toggle('is-full', full);
        field.classList.toggle('is-full', full);
        field.setAttribute('aria-describedby', count.id);
    };

    const saveEdit = async () => {
        if (!editGift || editSaving || !editOverlay) return;
        const nameInput = editOverlay.querySelector('#gift-edit-name');
        const messageInput = editOverlay.querySelector('#gift-edit-message');
        const hint = editOverlay.querySelector('#gift-edit-name-hint');
        const saveBtn = editOverlay.querySelector('[data-gift-edit-save]');
        const name = String(nameInput.value || '').trim();
        if (!name) {
            if (hint) {
                hint.textContent = 'لطفاً نام گیرنده را وارد کنید.';
                hint.classList.add('pay-name-error');
            }
            nameInput.focus();
            return;
        }
        const session = await sessionOf();
        if (!session) {
            say('برای ویرایش کارت هدیه، ابتدا وارد حساب خود شوید.');
            return;
        }
        editSaving = true;
        const label = saveBtn.textContent;
        saveBtn.disabled = true;
        saveBtn.textContent = 'در حال ذخیره…';
        try {
            const res = await fetch('/api/gift/update', {
                method: 'POST',
                headers: {
                    'Content-Type': 'application/json',
                    'Authorization': `Bearer ${session.access_token}`
                },
                body: JSON.stringify({
                    code: editGift.code,
                    recipientName: name,
                    message: String(messageInput.value || '').trim(),
                    cardTheme: editTheme
                })
            });
            const answer = await res.json().catch(() => ({}));
            if (!res.ok || !answer.ok) {
                say(answer.message || 'ذخیره‌ی تغییرات کارت هدیه انجام نشد.');
                if (res.status === 409) {
                    closeEdit();
                    await load();
                }
                return;
            }
            closeEdit();
            say('کارت هدیه ویرایش شد.');
            await load();
        } catch (e) {
            say('ذخیره‌ی تغییرات کارت هدیه انجام نشد.');
        } finally {
            editSaving = false;
            if (saveBtn) { saveBtn.disabled = false; saveBtn.textContent = label; }
        }
    };

    const deletingGifts = new Set();

    const removeGift = async (gift) => {
        if (!gift || !gift.code || !gift.canDelete || deletingGifts.has(gift.code)) return;
        const question = 'آیا از حذف این کارت هدیه مطمئن هستید؟';
        const confirmed = typeof window.asbConfirm === 'function'
            ? await window.asbConfirm(question)
            : window.confirm(question);
        if (!confirmed) return;

        const session = await sessionOf();
        if (!session) {
            say('برای حذف کارت هدیه، ابتدا وارد حساب خود شوید.');
            return;
        }
        deletingGifts.add(gift.code);
        try {
            const res = await fetch('/api/gift/revoke', {
                method: 'POST',
                headers: {
                    'Content-Type': 'application/json',
                    'Authorization': `Bearer ${session.access_token}`
                },
                body: JSON.stringify({ code: gift.code })
            });
            const answer = await res.json().catch(() => ({}));
            if (!res.ok || !answer.ok) {
                say(answer.message || 'حذف کارت هدیه انجام نشد.');
                return;
            }
            say('کارت هدیه حذف شد.');
            /* A received gift carried an entitlement with it, and migration 34
               drops that door when the code is revoked. The shelf behind this
               button may have been that reader's, so it is asked again. */
            if (gift.status === 'redeemed') {
                if (window.asbAccess && window.asbAccess.reload) await window.asbAccess.reload().catch(() => { });
                window.dispatchEvent(new CustomEvent('asb-access-changed'));
            }
            await load();
        } catch (e) {
            say('حذف کارت هدیه انجام نشد.');
        } finally {
            deletingGifts.delete(gift.code);
        }
    };

    const ensureEdit = () => {
        if (editOverlay && document.body.contains(editOverlay)) return editOverlay;
        editOverlay = document.createElement('div');
        editOverlay.id = 'gift-edit-overlay';
        editOverlay.className = 'auth-modal-overlay';
        editOverlay.setAttribute('aria-hidden', 'true');
        editOverlay.innerHTML = `
            <div class="auth-modal-box gift-edit-box" role="dialog" aria-modal="true" aria-labelledby="gift-edit-title">
                <div class="gift-dialog-head">
                    <button type="button" class="btn-icon close-modal-btn" aria-label="بستن" data-gift-edit-close>
                        <svg viewBox="0 0 24 24"><line x1="18" y1="6" x2="6" y2="18"></line><line x1="6" y1="6" x2="18" y2="18"></line></svg>
                    </button>
                    <h2 id="gift-edit-title" class="auth-modal-title">ویرایش کارت هدیه</h2>
                    <p class="auth-modal-desc">فقط تا پیش از دریافت هدیه می‌توانید نام، یادداشت و رنگ کارت را تغییر دهید.</p>
                </div>
                <div class="gift-dialog-body">
                    <div class="pay-name-field">
                        <label class="pay-name-label" for="gift-edit-name">نام گیرنده</label>
                        <input type="text" id="gift-edit-name" class="pay-name-input" maxlength="60"
                            autocomplete="off" spellcheck="false" aria-required="true">
                        <p class="pay-name-hint" id="gift-edit-name-hint"></p>
                    </div>
                    <div class="pay-name-field">
                        <label class="pay-name-label" for="gift-edit-message">یادداشت برای گیرنده (اختیاری)</label>
                        <textarea id="gift-edit-message" class="gift-message-input" rows="2" maxlength="140"
                            placeholder="یادداشتی کوتاه برای گیرنده…"></textarea>
                        <p class="pay-name-hint gift-msg-count" id="gift-edit-message-count"></p>
                    </div>
                    <div class="gift-theme-row" role="group" aria-label="رنگ کارت">
                        <span class="gift-theme-label">رنگ کارت</span>
                        <span class="gift-theme-swatches" id="gift-edit-themes">${themeSwatches(editTheme, 'data-edit-theme')}</span>
                    </div>
                    <div class="gift-edit-actions">
                        <button type="button" class="btn-primary" data-gift-edit-save>ذخیره</button>
                        <button type="button" class="btn-secondary" data-gift-edit-cancel>انصراف</button>
                    </div>
                </div>
            </div>`;
        document.body.appendChild(editOverlay);
        editOverlay.addEventListener('click', (e) => { if (e.target === editOverlay) closeEdit(); });
        editOverlay.querySelector('[data-gift-edit-close]').addEventListener('click', closeEdit);
        editOverlay.querySelector('[data-gift-edit-cancel]').addEventListener('click', closeEdit);
        editOverlay.querySelector('[data-gift-edit-save]').addEventListener('click', saveEdit);
        /* The swatch row is rebuilt on every open, so its taps are caught on
           the row itself rather than on the buttons that come and go. */
        const themes = editOverlay.querySelector('#gift-edit-themes');
        themes.addEventListener('click', (e) => {
            const btn = e.target.closest && e.target.closest('[data-edit-theme]');
            if (!btn) return;
            editTheme = btn.getAttribute('data-edit-theme') || editTheme;
            syncEditThemes();
        });
        const nameInput = editOverlay.querySelector('#gift-edit-name');
        nameInput.addEventListener('input', () => {
            const hint = editOverlay.querySelector('#gift-edit-name-hint');
            if (hint) { hint.textContent = ''; hint.classList.remove('pay-name-error'); }
        });
        editOverlay.querySelector('#gift-edit-message').addEventListener('input', renderEditCount);
        return editOverlay;
    };

    const openEdit = (gift) => {
        if (!gift || !gift.code || gift.status !== 'pending' || !gift.canEdit) return;
        editGift = gift;
        editTheme = gift.cardTheme || 'night';
        const el = ensureEdit();
        const nameInput = el.querySelector('#gift-edit-name');
        const messageInput = el.querySelector('#gift-edit-message');
        const hint = el.querySelector('#gift-edit-name-hint');
        nameInput.value = gift.recipientName || '';
        messageInput.value = gift.message || '';
        if (hint) { hint.textContent = ''; hint.classList.remove('pay-name-error'); }
        /* A note written before the limit existed is put in the field whole:
           cutting it here would throw away words the sender already chose, and
           a full count only refuses new ones. */
        renderEditCount();
        const themes = el.querySelector('#gift-edit-themes');
        if (themes) themes.innerHTML = themeSwatches(editTheme, 'data-edit-theme');
        el.setAttribute('aria-hidden', 'false');
        el.classList.add('active');
        document.body.classList.add('asb-modal-lock');
        syncEditThemes();
        setTimeout(() => nameInput.focus(), 60);
    };

    document.addEventListener('keydown', (e) => {
        if (e.key === 'Escape' && editOverlay && editOverlay.classList.contains('active')) closeEdit();
    });

    let busy = false;

    const submitRedeem = async () => {
        if (!form || busy) return;
        const code = tidy(input ? input.value : '');
        if (!code) {
            writeNote(BAD_CODE_NOTE);
            if (input) input.focus();
            return;
        }
        const session = await sessionOf();
        if (!session) {
            writeNote('برای دریافت هدیه، ابتدا وارد حساب کاربری خود شوید.');
            if (typeof window.asbOpenLoginModal === 'function') {
                window.asbOpenLoginModal('دریافت هدیه', 'برای دریافت هدیه، ابتدا وارد حساب کاربری خود شوید.');
            }
            return;
        }
        busy = true;
        const label = cta ? cta.textContent : '';
        if (cta) { cta.disabled = true; cta.textContent = 'در حال دریافت…'; }
        try {
            const res = await fetch('/api/gift/redeem', {
                method: 'POST',
                headers: {
                    'Content-Type': 'application/json',
                    'Authorization': `Bearer ${session.access_token}`
                },
                body: JSON.stringify({ code })
            });
            const answer = await res.json().catch(() => ({}));
            if (res.ok && answer && answer.ok) {
                clearCodeFromUrl();
                closeRedeem();
                say('هدیه در کتابخانه‌ی شما باز شد.');
                if (window.asbAccess && window.asbAccess.reload) await window.asbAccess.reload();
                /* The shelf behind this modal was loaded before the gift
                   existed. Announce the change so the library can ask again
                   instead of making the reader reload the page. */
                window.dispatchEvent(new CustomEvent('asb-access-changed'));
                await load();
                return;
            }
            /* A spent code, a cancelled one, one already on this shelf: the
               worker's own sentence, in the box the reader is standing at. */
            writeNote(answer.error || SYSTEM_NOTE);
        } catch (e) {
            writeNote(SYSTEM_NOTE);
        } finally {
            busy = false;
            if (cta) { cta.disabled = false; cta.textContent = label; }
        }
    };

    if (overlay && form) {
        form.addEventListener('submit', (e) => { e.preventDefault(); submitRedeem(); });
        const closeBtn = document.getElementById('close-gift-redeem-modal');
        if (closeBtn) closeBtn.addEventListener('click', closeRedeem);
        overlay.addEventListener('click', (e) => { if (e.target === overlay) closeRedeem(); });
        document.addEventListener('keydown', (e) => {
            if (e.key === 'Escape' && overlay.classList.contains('active')) closeRedeem();
        });
        /* Every door to the same box: the section button, a gift row that knows
           its own code, and a link from anywhere else that carries it. */
        document.addEventListener('click', (e) => {
            const trigger = e.target.closest && e.target.closest('[data-gift-redeem]');
            if (!trigger) return;
            e.preventDefault();
            openRedeem(trigger.getAttribute('data-gift-code') || '');
        });
    }

    /* The worker answers a gift with its slug; the shelf wants an address. The
       build's own list is the one place that knows which is which, and it is a
       static file -- so it costs one request on a page that already asks the
       worker three questions. */
    const urlsForSlugs = async () => {
        try {
            const res = await fetch(`${window.ASB_BASE_PATH || '/'}data/books.json`);
            const books = await res.json();
            const map = {};
            (books || []).forEach((b) => { map[b.slug] = b.url; });
            return map;
        } catch (e) {
            return {};
        }
    };

    const load = async () => {
        const client = await waitForSupabase();
        if (!client) return;
        let session = null;
        try {
            const { data } = await client.auth.getSession();
            session = data && data.session;
        } catch (e) { }
        if (!session) { slot.innerHTML = ''; return; }
        try {
            const res = await fetch('/api/my/gifts', {
                headers: { 'Authorization': `Bearer ${session.access_token}` }
            });
            const data = await res.json().catch(() => null);
            if (!res.ok || !data || !data.ok) { slot.innerHTML = ''; return; }
            render(data, await urlsForSlugs());
        } catch (e) {
            slot.innerHTML = '';
        }
    };

    load();
    window.addEventListener('asb-read-state-changed', load);
    try {
        const client = await waitForSupabase();
        if (client) client.auth.onAuthStateChange(() => load());
    } catch (e) { }

    /* The link a sender pastes carries the code, so the box opens on arrival
       with the code already typed in it. Claiming it stays one deliberate tap:
       a link that added an effect to a shelf by itself would be a gift the
       reader never agreed to open. */
    const fromUrl = tidy(new URLSearchParams(window.location.search).get('gift') || '');
    if (fromUrl) openRedeem(fromUrl);
})();
