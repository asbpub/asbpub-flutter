// ==========================================================================
// 11. Support for a free work (tip sheet + thank-you)
// ==========================================================================
// The box at the end of a free work no longer sends the reader to Daramet.
// Its amounts open one sheet -- from the floor on a phone, in the middle on a
// computer, the same object as the shelf sheet -- where the reader can leave a
// name and a message for the creator, and pays through our own gateway
// (worker: /api/tip/init). Half of the amount and the message reach the
// creator through the creators' bot. /support still uses Daramet.
//
// Every word on the sheet is the owner's.
const donateForm = document.getElementById('story-donate-form');
const donateInput = document.getElementById('donate-amount-input');
const quickAmountBtns = document.querySelectorAll('.quick-amount-btn');

const toEnDigits = (s) => String(s)
    .replace(/[۰-۹]/g, d => '۰۱۲۳۴۵۶۷۸۹'.indexOf(d))
    .replace(/[^\d]/g, '');
const faNumber = (n) => Number(n).toLocaleString('fa-IR');

/* "۵۰ هزار تومان", the way the box's own buttons say it; anything that is
   not a round thousand is written out in full. */
const faAmount = (n) => (n % 1000 === 0)
    ? `${faNumber(n / 1000)} هزار تومان`
    : `${faNumber(n)} تومان`;

if (donateForm && donateInput) {
    donateForm.noValidate = true;
    donateInput.type = 'text';
    donateInput.setAttribute('inputmode', 'numeric');

    donateInput.addEventListener('input', () => {
        const digits = toEnDigits(donateInput.value);
        donateInput.value = digits ? faNumber(digits) : '';
    });

    /* The gateway takes nothing smaller, and neither does the worker. */
    const MIN_AMOUNT = 20000;
    const MAX_AMOUNT = 50000000;

    const workTitle = (donateForm.getAttribute('data-title') || '').trim();
    const creator = (donateForm.getAttribute('data-creator') || '').trim();
    const slug = window.location.pathname.replace(/^\/|\/$/g, '').split('/').pop().replace('.html', '');

    const T = {
        title: 'حمایت از پدیدآورنده',
        name: 'نام و نام خانوادگی شما (اختیاری)',
        note: 'پیام شما برای پدیدآورنده',
        notePh: 'می‌توانید نظرتان را درباره‌ی این اثر بنویسید…',
        pay: 'پرداخت حمایتی',
        reach: (who) => `پیام و بخشی از مبلغ حمایتی شما مستقیم به دست «${who}» می‌رسد. با تشکر از همراهی‌تان.`,
        failed: 'پرداخت حمایتی انجام نشد. لطفاً دوباره تلاش کنید.',
        login: 'برای حمایت از آثار رایگان ما، لطفاً وارد حسابتان شوید یا ثبت‌نام کنید.',
        tooSmall: `حداقل مبلغ برای حمایت ${faNumber(MIN_AMOUNT)} تومان است.`
    };
    const esc = (s) => String(s).replace(/[&<>"']/g, (c) => ({
        '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;'
    }[c]));
    const say = (msg) => { if (typeof window.asbToast === 'function') window.asbToast(msg); };

    /* --- the sheet ---------------------------------------------------------- */
    let overlay = null;
    let returnFocus = null;
    let amount = 0;
    let busy = false;

    const build = () => {
        overlay = document.createElement('div');
        overlay.className = 'lib-sheet-overlay tip-sheet';
        overlay.id = 'tip-sheet-overlay';
        overlay.setAttribute('aria-hidden', 'true');
        const subtitle = [creator, workTitle ? `«${workTitle}»` : ''].filter(Boolean).join(' · ');
        overlay.innerHTML = `
            <div class="lib-sheet" role="dialog" aria-modal="true" aria-labelledby="tip-sheet-title">
                <span class="lib-sheet-grip" aria-hidden="true"></span>
                <header class="lib-sheet-head">
                    <div class="tip-sheet-heading">
                        <h3 class="lib-sheet-title" id="tip-sheet-title">${T.title}</h3>
                        ${subtitle ? `<p class="tip-sheet-sub">${esc(subtitle)}</p>` : ''}
                    </div>
                    <button type="button" class="lib-sheet-close" data-tip-close aria-label="بستن">
                        <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"
                            stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">
                            <polyline points="6 9 12 15 18 9"></polyline>
                        </svg>
                    </button>
                </header>
                <form class="tip-sheet-form" novalidate>
                    <p class="tip-amount-line">مبلغ: <b id="tip-amount"></b></p>
                    <label class="tip-label" for="tip-name">${T.name}</label>
                    <input type="text" class="lib-sheet-input" id="tip-name" maxlength="60" autocomplete="name">
                    <label class="tip-label" for="tip-note">${T.note}</label>
                    <textarea class="lib-sheet-input tip-note" id="tip-note" maxlength="500" rows="3"
                        placeholder="${T.notePh}"></textarea>
                    <button type="submit" class="lib-sheet-cta" id="tip-pay">${T.pay}</button>
                    ${creator ? `<p class="tip-reach">${esc(T.reach(creator))}</p>` : ''}
                </form>
            </div>`;
        document.body.appendChild(overlay);

        overlay.addEventListener('click', (e) => {
            if (e.target === overlay || e.target.closest('[data-tip-close]')) close();
        });
        overlay.querySelector('form').addEventListener('submit', (e) => {
            e.preventDefault();
            pay();
        });
        document.addEventListener('keydown', (e) => {
            if (e.key === 'Escape' && overlay.classList.contains('is-open')) close();
        });
    };

    /* The amount was chosen in the box, so the sheet only names it. */
    const setAmount = (n) => {
        amount = n;
        overlay.querySelector('#tip-amount').textContent = faAmount(n);
    };

    const open = (n, trigger) => {
        if (!overlay) build();
        setAmount(n);
        returnFocus = trigger && trigger.focus ? trigger : null;
        overlay.classList.add('is-open');
        overlay.setAttribute('aria-hidden', 'false');
        document.body.classList.add('asb-modal-lock');
    };

    const close = () => {
        if (!overlay || !overlay.classList.contains('is-open')) return;
        overlay.classList.remove('is-open');
        overlay.setAttribute('aria-hidden', 'true');
        document.body.classList.remove('asb-modal-lock');
        if (returnFocus) returnFocus.focus();
        returnFocus = null;
    };

    const token = async () => {
        try {
            if (!window.asbSupabase) return '';
            const { data } = await window.asbSupabase.auth.getSession();
            return (data && data.session && data.session.access_token) || '';
        } catch (e) { return ''; }
    };

    /* Until the owner switches the gateway on for everyone the worker answers
       "off" (or, before the worker is deployed, nothing at all). The reader
       is then sent to Daramet with the amount, exactly as before, so the box
       never stops working in between. */
    const toDaramet = (n) => {
        const message = encodeURIComponent(workTitle ? `حمایت از «${workTitle}»💛` : 'حمایت از نشر اسب💛');
        window.location.href = `https://daramet.com/asbpub?webintent&donate=${n}&message=${message}`;
    };

    const pay = async () => {
        if (busy) return;
        if (!(amount >= MIN_AMOUNT)) { close(); say(T.tooSmall); return; }
        const n = Math.min(amount, MAX_AMOUNT);
        const auth = await token();
        if (!auth) { close(); askLogin(); return; }

        busy = true;
        const btn = overlay.querySelector('#tip-pay');
        btn.disabled = true;
        let res = null;
        let data = {};
        try {
            res = await fetch('/api/tip/init', {
                method: 'POST',
                headers: { 'Content-Type': 'application/json', 'Authorization': `Bearer ${auth}` },
                body: JSON.stringify({
                    slug,
                    amount: n,
                    name: overlay.querySelector('#tip-name').value.trim(),
                    note: overlay.querySelector('#tip-note').value.trim(),
                    returnTo: window.location.pathname
                })
            });
            data = await res.json().catch(() => ({}));
        } catch (e) { res = null; }

        if (res && res.ok && data && typeof data.url === 'string' && data.url) {
            window.location.assign(data.url);
            return;
        }
        busy = false;
        btn.disabled = false;
        if (!res || res.status === 404 || (data && data.fallback === 'off')) { toDaramet(n); return; }
        if (res.status === 401) { close(); askLogin(); return; }
        say(T.failed);
    };

    const askLogin = () => {
        if (typeof window.asbOpenLoginModal === 'function') window.asbOpenLoginModal(null, T.login);
        else say(T.login);
    };

    /* The box itself: an amount opens the sheet with that amount chosen. A
       signed-out reader meets the sign-in box first. */
    const start = async (n, trigger) => {
        if (!(await token())) { askLogin(); return; }
        open(n, trigger);
    };

    quickAmountBtns.forEach(btn => {
        btn.addEventListener('click', () => {
            const n = Number(toEnDigits(btn.getAttribute('data-val')));
            if (!n) return;
            quickAmountBtns.forEach(b => b.classList.remove('active'));
            btn.classList.add('active');
            start(n, btn);
        });
    });

    donateForm.addEventListener('submit', (e) => {
        e.preventDefault();
        const n = Number(toEnDigits(donateInput.value));
        if (!n || n < MIN_AMOUNT) {
            say(T.tooSmall);
            donateInput.focus();
            return;
        }
        start(n, donateForm.querySelector('button[type="submit"]'));
    });

    const wrapper = donateInput.closest('.support-input-wrapper');
    const settle = () => { if (wrapper) wrapper.classList.add('is-settled'); };
    donateInput.addEventListener('focus', settle);
    donateInput.addEventListener('input', settle);
}

/* --- thank-you on return from the gateway ---------------------------------
   The worker sends the reader back with ?tip=thanks. The page softens and
   «سپاسگزاریم» appears in the middle beside a beating gold heart, then it
   goes and the page is the page again. The word
   leaves the address at once, so a reload or a shared link does not replay
   it. */
(() => {
    let params;
    try { params = new URLSearchParams(window.location.search); } catch (e) { return; }
    if (params.get('tip') !== 'thanks') return;
    params.delete('tip');
    const rest = params.toString();
    try {
        history.replaceState(history.state, '', window.location.pathname + (rest ? `?${rest}` : '') + window.location.hash);
    } catch (e) { /* the moment still plays */ }

    const calm = window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches;
    const HEART = '<svg viewBox="0 0 24 24" aria-hidden="true"><path fill="currentColor" d="M12 21s-7.5-4.6-9.6-9.3C.9 8.3 3 4.5 6.7 4.5c2.1 0 3.6 1.2 5.3 3.1 1.7-1.9 3.2-3.1 5.3-3.1 3.7 0 5.8 3.8 4.3 7.2C19.5 16.4 12 21 12 21z"/></svg>';

    /* The gateway's answer can land while the reader is still elsewhere (the
       bank's page, another app), so nothing starts until the page is in front
       of them, and the words stay until they have had time to be seen. */
    const play = () => {
        const layer = document.createElement('div');
        layer.className = 'tip-thanks' + (calm ? ' is-calm' : '');
        layer.setAttribute('role', 'status');
        layer.innerHTML = `<p class="tip-thanks-word"><span class="tip-thanks-heart">${HEART}</span><span>سپاسگزاریم</span></p>`;
        document.body.appendChild(layer);
        setTimeout(() => layer.classList.add('is-on'), 30);

        let gone = false;
        const end = () => {
            if (gone) return;
            gone = true;
            layer.classList.remove('is-on');
            layer.classList.add('is-leaving');
            setTimeout(() => layer.remove(), 700);
        };
        layer.addEventListener('click', end);
        setTimeout(end, 4200);
    };

    const whenSeen = () => {
        if (!document.hidden) { play(); return; }
        const onShow = () => {
            if (document.hidden) return;
            document.removeEventListener('visibilitychange', onShow);
            play();
        };
        document.addEventListener('visibilitychange', onShow);
    };
    if (document.readyState === 'complete') whenSeen();
    else window.addEventListener('load', whenSeen, { once: true });
})();
