// ==========================================================================
// 41. The gift card
// ==========================================================================
// The picture a gift travels in, and the words written under it. This module
// knows nothing about money: it is handed a gift that already exists and draws
// it. That is why it is loaded on every page and why it owns its own window.
// The office approves a card-to-card payment by hand, often hours after the
// sender closed the dialog, so the card cannot live inside the checkout that
// made it -- a sender who comes back for the picture must be able to get it
// from their shelf, from the work's page, or from the payment window itself,
// and all three must be the same drawing of the same gift.

(() => {
    const find = (id) => document.getElementById(id);

    const say = (msg) => {
        if (typeof window.asbToast === 'function') window.asbToast(msg);
    };

    /* The address a gift is delivered at is not the address the sender happens
       to be reading. A card drawn on a preview host and then forwarded would
       tell a friend to type their code into a machine that no longer exists, so
       the house's own origin is written into the picture and the caption. The
       caption prints the host without a scheme, because the chat app a gift is
       pasted into links a bare domain and shows a scheme as noise. */
    const SITE_HOST = 'asbpub.ir';
    const SITE_ORIGIN = `https://www.${SITE_HOST}`;
    const LIBRARY_DISPLAY = `${SITE_HOST}/library`;
    const LIBRARY_URL = `${SITE_ORIGIN}/library`;
    const GIFT_LINK_BASE = `${LIBRARY_DISPLAY}?gift=`;
    const SUPPORT_HANDLE = 't.me/asb_pub_billing';

    /* ---------------------------------------------------- what the gift is */

    const firstOf = (...values) => {
        for (const value of values) {
            const text = String(value == null ? '' : value).trim();
            if (text) return text;
        }
        return '';
    };

    /* A page's own markup is the richer source: it names the translator, and a
       card that leaves the translation out makes a different claim about a
       book than the page it came from. The gift answer is the fallback for a
       screen with no markup of its own -- the library, which knows the gift but
       not the work's page. */
    const workOf = (info) => {
        const meta = find('work-meta');
        const title = firstOf(meta && meta.dataset.title, info.workTitle, info.title);
        const author = firstOf(meta && meta.dataset.author, info.workCreator, info.author);
        const translator = firstOf(meta && meta.dataset.translator, info.workTranslator, info.translator);
        const cover = firstOf(meta && meta.dataset.cover, info.workCover, info.cover);
        return {
            title: title || 'نشر اسب',
            author,
            translator,
            cover: absoluteUrl(cover),
        };
    };

    const absoluteUrl = (src) => {
        const raw = String(src || '').trim();
        if (!raw) return '';
        if (/^(?:https?:|data:|blob:)/i.test(raw)) return raw;
        try {
            return new URL(raw, `${window.location.origin}/`).href;
        } catch (e) {
            return '';
        }
    };

    /* An Iranian name is written with a space in it, and «از طرف» is the kind of
       prefix a sender will type into a field already labelled «از طرف». Left
       alone the card prints it twice. */
    const WITHOUT_PREFIX = /^\s*(?:از\s+)?(?:طرف|جانب|سوی|نماینده)(?:\s*[\u200C])?\s+/;
    const stripGiftPrefix = (name) => String(name || '')
        .replace(WITHOUT_PREFIX, '')
        .replace(/\s+/g, ' ')
        .trim();

    const senderOf = (info) => stripGiftPrefix(info && info.senderName);

    const recipientOf = (info) => String((info && info.recipientName) || '')
        .replace(/\s+/g, ' ')
        .trim();

    /* The checkout, the library and a card reopened days later must all name
       the friend in the same sentence, so the greeting is decided here once.
       One sentence serves both renderers and the caption: whoever is missing
       is replaced by «یک دوست», never by a dangling comma. */
    const greetingOf = (info) => {
        const sender = senderOf(info) || 'یک دوست';
        const recipient = recipientOf(info);
        return recipient
            ? `هدیه‌ای کتابی برای ${recipient}، از طرف ${sender}.`
            : `هدیه‌ای کتابی از طرف ${sender}.`;
    };

    /* The translator is one field in the source and a sentence on the card. The
       prefix is removed before it is written again, so a source that already
       carries «ترجمه‌ی» does not end up with the word twice. An empty translator
       is an authored work: the card then prints the author alone, with no
       second line and no dangling <br>. */
    const TRANSLATOR_PREFIX = /^ترجم(?:ه|ۀ)(?:\s*[‌ٔی])?\s*/;
    const translatorOf = (name) => {
        const raw = String(name || '').trim();
        if (!raw) return '';
        const bare = raw.replace(TRANSLATOR_PREFIX, '').trim();
        return bare ? `ترجمه‌ی ${bare}` : '';
    };

    const CARD_THEMES = [
        { key: 'night', name: 'شب' },
        { key: 'paper', name: 'کاغذ' },
        { key: 'ochre', name: 'اخرایی' },
        { key: 'blue', name: 'آبی' },
        { key: 'red', name: 'سرخ' },
    ];
    const themeOf = (key) => CARD_THEMES.find((theme) => theme.key === key) || CARD_THEMES[0];

    /* The saved file is named after the work and the code, so two gifts of one
       book never land in the download folder under the same name. Persian
       letters belong in a kebab-case identifier as much as Latin ones do. */
    const downloadNameOf = (info) => {
        const code = String(info.giftCode || '').trim();
        const work = String(info.slug || info.workTitle || info.title || '').trim();
        const key = work
            .toLowerCase()
            .replace(/[^\p{L}\p{N}]+/gu, '-')
            .replace(/^-+|-+$/g, '');
        return key ? `asb-gift-${key}-${code}.png` : `asb-gift-${code}.png`;
    };

    const cardOf = (info) => {
        const work = workOf(info);
        const sender = senderOf(info);
        return {
            slug: info.slug || '',
            code: String(info.giftCode || ''),
            title: work.title,
            author: work.author,
            translator: translatorOf(work.translator),
            cover: work.cover,
            message: String(info.giftMessage || '').trim(),
            sender,
            who: greetingOf(info),
        };
    };

    /* The caption that travels under the picture. A card image alone strands a
       gift -- nobody types a sixteen-character address off a photograph -- so the
       link comes with it. The code appears twice: once to read, once to paste.
       The support account travels under it, because a gift that will not open is
       otherwise a dead end the recipient has no way to report. */
    const giftText = (info) => {
        const code = String(info.giftCode || '');
        return [
            `🎁 ${greetingOf(info)}`,
            '',
            `🔑 کد هدیه: ${code}`,
            '',
            '🔗 دریافت:',
            `${GIFT_LINK_BASE}${code}`,
            '',
            '💬 اگر مشکلی پیش آمد پشتیبانی اسب همیشه همراه شماست:',
            SUPPORT_HANDLE,
        ].join('\n');
    };

    const copyToClipboard = async (text) => {
        try {
            await navigator.clipboard.writeText(text);
            return true;
        } catch (e) {
            /* A plain textarea and execCommand is the fallback browsers still
               allow when the clipboard API is refused -- which is what happens
               over plain http and in a webview. */
            try {
                const ta = document.createElement('textarea');
                ta.value = text;
                ta.setAttribute('readonly', '');
                ta.className = 'gift-copy-shuttle';
                document.body.appendChild(ta);
                ta.select();
                const ok = document.execCommand('copy');
                ta.remove();
                return ok;
            } catch (err) {
                return false;
            }
        }
    };

    /* --------------------------------------------------------- the card */

    /* One design, five faces. The layout is the 880x560 voucher: a ribbon on the
       right, and a body with the work's words on the reading side and its jacket
       on the far left. The colours live only in css/src/40-gift.css as
       .gift-card--<key> classes; this module reads the computed variables of a
       probe wearing that class, so the preview and the PNG cannot drift apart.

       A canvas cannot read a CSS variable, and a second palette here would be a
       second place to edit. The probe is never painted. */
    const paletteOf = (key) => {
        const probe = document.createElement('div');
        probe.className = `gift-card gift-card--${themeOf(key).key} gift-card--probe`;
        probe.setAttribute('aria-hidden', 'true');
        document.body.appendChild(probe);
        const style = getComputedStyle(probe);
        const read = (name) => style.getPropertyValue(name).trim();
        const palette = {
            bg: read('--gc-bg'),
            fg: read('--gc-fg'),
            muted: read('--gc-muted'),
            accent: read('--gc-accent'),
            on: read('--gc-on'),
            acct: read('--gc-acct'),
            line: read('--gc-line'),
            panel: read('--gc-panel'),
        };
        probe.remove();
        return palette;
    };

    const GIFT_MARK = '<svg viewBox="0 0 120 120" fill="none" stroke="currentColor" stroke-width="6" '
        + 'stroke-linejoin="round" aria-hidden="true"><rect x="14" y="48" width="92" height="20"/>'
        + '<path d="M20 68v38h80V68M60 48v58"/>'
        + '<path d="M60 48C40 48 30 40 36 30s24 0 24 18c0-18 18-28 24-18s-4 18-24 18z"/></svg>';

    const escapeHTML = (value) => String(value == null ? '' : value)
        .replace(/[&<>"']/g, (ch) => ({
            '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;',
        }[ch]));

    const metaHTML = (card) => {
        const lines = [];
        if (card.author) lines.push(`<span>${escapeHTML(card.author)}</span>`);
        if (card.translator) lines.push(`<span>${escapeHTML(card.translator)}</span>`);
        return lines.length ? `<div class="meta">${lines.join('')}</div>` : '';
    };

    const messageHTML = (card) => (card.message
        ? `<div class="msg"><span class="lbl">پیام:</span><p>${escapeHTML(card.message)}</p></div>`
        : '');

    const coverHTML = (card, plan) => (plan.hasCover
        ? `<div class="gift-card-cover"><img src="${escapeHTML(card.cover)}" alt="" decoding="async"></div>`
        : '');

    const cardClasses = (card, key, plan) => [
        'gift-card',
        `gift-card--${themeOf(key).key}`,
        plan.titleClass,
        plan.whoClass,
        plan.msgClass,
        plan.wide ? 'gift-card--wide-cover' : '',
        plan.hasCover ? '' : 'gift-card--no-cover',
    ].filter(Boolean).join(' ');

    /* The DOM preview. Classes carry the theme and the fit; there is not one
       inline style in this markup, and the canvas draws the same classes'
       colours rather than a copy of them. */
    const cardHTML = (card, key, plan) => {
        const classes = cardClasses(card, key, plan);
        return `
            <div class="${classes}" dir="rtl">
                <div class="rib">${GIFT_MARK}</div>
                <div class="body">
                    <div class="gift-card-text">
                        <div class="top">نشر اسب | هدیه‌ی کتابی</div>
                        <div class="who">${escapeHTML(card.who)}</div>
                        <div class="title">«${escapeHTML(card.title)}»</div>
                        ${metaHTML(card)}
                        ${messageHTML(card)}
                        <div class="code"><span class="lbl">کد هدیه:</span><code dir="ltr">${escapeHTML(card.code)}</code></div>
                    </div>
                    ${coverHTML(card, plan)}
                    <div class="foot"><span>لطفاً این کد را در کتابخانه ← هدیه‌ها وارد کنید:</span><bdi>${LIBRARY_DISPLAY}</bdi></div>
                </div>
            </div>`;
    };

    /* --------------------------------------------------------- the PNG card */

    /* The canvas is drawn in the same 880x560 coordinate system as the DOM, at
       twice the resolution. Every number below has a twin in 40-gift.css; the
       two are the same drawing seen through two renderers. */
    const W = 880;
    const H = 560;
    const SCALE = 2;
    const RIB_W = 150;
    const PAD_X = 48;
    const PAD_Y = 40;
    const BODY_W = W - RIB_W;
    const CONTENT_RIGHT = BODY_W - PAD_X;
    const TEXT_W = BODY_W - PAD_X * 2;
    const COVER_GAP = 26;
    const PORTRAIT_W = 170;
    const WIDE_W = 188;
    const FOOT_SIZE = 16;
    const FOOT_LH = FOOT_SIZE * 1.7;
    const FOOT_BASELINE = H - PAD_Y - FOOT_LH + (FOOT_LH - FOOT_SIZE) / 2 + FOOT_SIZE * 0.8;
    const GAP = 8;
    const WHO_MARGIN = 6;
    const MSG_MARGIN = 10;
    const MSG_GAP = 2;
    const CODE_MARGIN = 10;
    const TOP_SIZE = 17;
    const TOP_LH = TOP_SIZE * 1.7;
    const WHO_LH = 1.5;
    const TITLE_LH = 1.35;
    const META_SIZE = 17;
    const META_LH = META_SIZE * 1.6;
    const LBL_SIZE = 15;
    const MSG_LABEL_LH = LBL_SIZE * 1.7;
    const MSG_SIZE = 18;
    const MSG_LINE_H = MSG_SIZE * 1.6;
    const MSG_INSET = 17;
    const CODE_SIZE = 24;
    const PILL_H = CODE_SIZE * 1.7 + 8 * 2 + 2 * 2;
    /* The words may not grow into the footer's own line, and the row of dashes
       wants air of its own before that line, so the height the plan is allowed
       to spend stops one footer line and one gap above the bottom pad. */
    const FOOT_GAP = 6;
    const CODE_LIMIT = H - PAD_Y * 2 - FOOT_LH - FOOT_GAP;
    /* The code row does not follow the words above it. A dedication of one line
       and one of four would otherwise put the gift's own code in two different
       places, and the code is the one figure on the card that has to be found
       at a glance -- so it is pinned where the plan's budget ends. The plan
       still charges itself the margin above the pill, which is what keeps the
       words from growing into it. */
    const CODE_TOP = PAD_Y + CODE_LIMIT - PILL_H;

    const UI = (weight, size) => `${weight} ${size}px Arad, Vazirmatn, sans-serif`;
    const CODE_FONT = `700 ${CODE_SIZE}px ui-monospace, Menlo, Consolas, monospace`;

    const breakLines = (ctx, text, maxWidth) => {
        const words = String(text).split(/\s+/).filter(Boolean);
        const lines = [];
        let line = '';
        words.forEach((word) => {
            const tryLine = line ? `${line} ${word}` : word;
            if (ctx.measureText(tryLine).width <= maxWidth || !line) line = tryLine;
            else { lines.push(line); line = word; }
        });
        if (line) lines.push(line);
        return lines;
    };

    const wrapLines = (ctx, text, maxWidth, maxLines) => {
        const lines = breakLines(ctx, text, maxWidth);
        if (lines.length <= maxLines) return lines;
        const kept = lines.slice(0, maxLines);
        let last = kept[maxLines - 1];
        while (last.length > 1 && ctx.measureText(`${last}…`).width > maxWidth) {
            last = last.slice(0, -1).trimEnd();
        }
        kept[maxLines - 1] = `${last.replace(/[،؛,.\s]+$/, '')}…`;
        return kept;
    };

    const oneLine = (ctx, text, maxWidth) => {
        const source = String(text || '');
        if (ctx.measureText(source).width <= maxWidth) return source;
        let last = source;
        while (last.length > 1 && ctx.measureText(`${last}…`).width > maxWidth) {
            last = last.slice(0, -1);
        }
        return `${last.trimEnd()}…`;
    };

    const shape = (ctx, x, y, w, h, r) => {
        ctx.beginPath();
        if (ctx.roundRect) ctx.roundRect(x, y, w, h, r);
        else ctx.rect(x, y, w, h);
    };

    /* A canvas line box is not a DOM line box: the baseline sits below the
       half-leading and above the descender. Drawing every line at the same
       offset is what keeps the two renderers on one optical rhythm. */
    const lineBase = (lineHeight, fontSize) => (lineHeight - fontSize) / 2 + fontSize * 0.8;

    /* A canvas asks a font of the page, and a font the page has never drawn with
       is not necessarily on the machine yet. Every face is asked for by name,
       with the letters it is about to have to shape. */
    const ensureFonts = async (jobs) => {
        if (!document.fonts) return;
        await Promise.all(jobs.map((job) => document.fonts.load(job[0], job[1]).catch(() => null)));
        if (document.fonts.ready) await document.fonts.ready;
    };

    let probeCtx = null;

    /* The fit is decided once, in the design's own units, and the same answer
       is given to the DOM (as classes) and to the canvas (as sizes).

       A cover takes 196 of the 634 units the body has for words, so a long
       title and a dedication share a column narrower than the card. The plan
       walks down from the reference sizes until the whole stack -- title,
       names, dedication -- stops above the code row, which sits at a fixed
       height of its own. The dedication is measured first and kept whole for as
       long as a smaller title can hold it; only a note longer than four lines
       is ever shortened. */
    const planFor = (card, asset) => {
        if (!probeCtx) probeCtx = document.createElement('canvas').getContext('2d');
        const ctx = probeCtx;
        ctx.direction = 'rtl';
        const wide = !!(asset && asset.wide);
        const coverW = asset ? (wide ? WIDE_W : PORTRAIT_W) : 0;
        const textWidth = TEXT_W - (coverW ? coverW + COVER_GAP : 0);
        const quotedTitle = `«${card.title}»`;
        const metaCount = [card.author, card.translator].filter(Boolean).length;

        const titleAt = (size) => {
            ctx.font = UI(900, size);
            return breakLines(ctx, quotedTitle, textWidth);
        };
        const whoAt = (size) => {
            ctx.font = UI(700, size);
            return breakLines(ctx, card.who, textWidth);
        };

        let messageNatural = 0;
        if (card.message) {
            ctx.font = UI(400, MSG_SIZE);
            messageNatural = breakLines(ctx, card.message, textWidth - MSG_INSET).length;
        }
        /* Four is the room the card has for a dedication once the code row is
           pinned at the bottom of the column, and 140 characters -- the limit
           the two forms that write one both hold -- are three lines beside a
           jacket and two without one. */
        const messageTarget = Math.min(Math.max(messageNatural, 1), 4);

        const heightAt = (titleSize, whoSize, messageCount) => {
            const titleLines = titleAt(titleSize).length;
            const whoLines = whoAt(whoSize).length;
            return PAD_Y + TOP_LH + GAP + WHO_MARGIN
                + whoLines * whoSize * WHO_LH + GAP
                + titleLines * titleSize * TITLE_LH + GAP
                + metaCount * META_LH + GAP
                + (messageCount
                    ? MSG_MARGIN + MSG_LABEL_LH + MSG_GAP + messageCount * MSG_LINE_H + GAP
                    : 0)
                + CODE_MARGIN + PILL_H;
        };
        const combos = [[44, 28], [36, 28], [36, 22], [30, 22]];
        const fits = (titleSize, whoSize) => (titleAt(titleSize).length <= 2 || titleSize === 30)
            && (whoAt(whoSize).length <= 2 || whoSize === 22);

        let chosen = null;
        if (card.message) {
            for (let count = messageTarget; count >= 1 && !chosen; count -= 1) {
                for (const [titleSize, whoSize] of combos) {
                    if (!fits(titleSize, whoSize)) continue;
                    if (heightAt(titleSize, whoSize, count) <= CODE_LIMIT) {
                        chosen = { titleSize, whoSize, messageCount: count };
                        break;
                    }
                }
            }
        } else {
            for (const [titleSize, whoSize] of combos) {
                if (!fits(titleSize, whoSize)) continue;
                if (heightAt(titleSize, whoSize, 0) <= CODE_LIMIT) {
                    chosen = { titleSize, whoSize, messageCount: 0 };
                    break;
                }
            }
        }
        if (!chosen) chosen = { titleSize: 30, whoSize: 22, messageCount: card.message ? 1 : 0 };

        return {
            textWidth,
            wide,
            hasCover: !!asset,
            coverW,
            coverH: coverW ? Math.round(coverW * (wide ? 3 / 4 : 4 / 3)) : 0,
            titleSize: chosen.titleSize,
            titleClass: chosen.titleSize === 36 ? ' is-long-title'
                : chosen.titleSize === 30 ? ' is-very-long-title' : '',
            whoSize: chosen.whoSize,
            whoClass: chosen.whoSize === 22 ? ' is-long-who' : '',
            msgClass: chosen.messageCount === 1 ? ' is-msg-1'
                : chosen.messageCount === 2 ? ' is-msg-2'
                    : chosen.messageCount === 3 ? ' is-msg-3' : '',
            msgLines: chosen.messageCount,
        };
    };

    /* The jacket is loaded before either renderer starts, because its shape
       decides the text column the plan is measured against. A cover that never
       arrives is not a failure: the card simply sets its words across the free
       width. */
    const loadCover = (url) => new Promise((resolve) => {
        if (!url) { resolve(null); return; }
        const img = new Image();
        let settled = false;
        const finish = (value) => {
            if (settled) return;
            settled = true;
            resolve(value);
        };
        const timer = setTimeout(() => finish(null), 5000);
        try {
            if (new URL(url, window.location.href).origin !== window.location.origin) {
                img.crossOrigin = 'anonymous';
            }
        } catch (e) { /* the loader's own error handler will answer */ }
        img.onload = () => {
            clearTimeout(timer);
            finish(img.naturalWidth && img.naturalHeight
                ? { img, wide: img.naturalWidth > img.naturalHeight }
                : null);
        };
        img.onerror = () => {
            clearTimeout(timer);
            finish(null);
        };
        img.src = url;
    });

    const drawGiftMark = (ctx, centerX, top, size, color) => {
        const s = size / 120;
        ctx.save();
        ctx.translate(centerX - 60 * s, top);
        ctx.scale(s, s);
        ctx.strokeStyle = color;
        ctx.lineWidth = 6;
        ctx.lineJoin = 'round';
        try {
            ctx.stroke(new Path2D('M14 48h92v20H14z'));
            ctx.stroke(new Path2D('M20 68v38h80V68M60 48v58'));
            ctx.stroke(new Path2D('M60 48C40 48 30 40 36 30s24 0 24 18c0-18 18-28 24-18s-4 18-24 18z'));
        } catch (e) { /* an old renderer paints the ribbon without the figure */ }
        ctx.restore();
    };

    const drawCover = (ctx, asset, x, y, w, h, palette) => {
        ctx.save();
        ctx.shadowColor = 'rgba(0, 0, 0, 0.28)';
        ctx.shadowBlur = 18;
        ctx.shadowOffsetY = 8;
        ctx.fillStyle = palette.panel;
        shape(ctx, x, y, w, h, 10);
        ctx.fill();
        ctx.shadowColor = 'transparent';
        ctx.shadowBlur = 0;
        ctx.shadowOffsetY = 0;
        shape(ctx, x, y, w, h, 10);
        ctx.clip();
        const iw = asset.img.naturalWidth;
        const ih = asset.img.naturalHeight;
        const ratio = Math.min(w / iw, h / ih);
        const dw = iw * ratio;
        const dh = ih * ratio;
        ctx.drawImage(asset.img, x + (w - dw) / 2, y + (h - dh) / 2, dw, dh);
        ctx.restore();
        ctx.strokeStyle = palette.line;
        ctx.lineWidth = 1;
        shape(ctx, x + 0.5, y + 0.5, w - 1, h - 1, 10);
        ctx.stroke();
    };

    const drawCard = (card, key, plan, asset) => {
        const palette = paletteOf(key);
        const canvas = document.createElement('canvas');
        canvas.width = W * SCALE;
        canvas.height = H * SCALE;
        const ctx = canvas.getContext('2d');
        ctx.scale(SCALE, SCALE);
        ctx.textBaseline = 'alphabetic';

        /* --- the surface ---------------------------------------------------- */
        ctx.fillStyle = palette.bg;
        ctx.fillRect(0, 0, W, H);

        /* --- the ribbon ----------------------------------------------------- */
        ctx.fillStyle = palette.accent;
        ctx.fillRect(BODY_W, 0, RIB_W, H);
        const markSize = 84;
        drawGiftMark(ctx, BODY_W + RIB_W / 2, (H - markSize) / 2, markSize, palette.on);

        /* --- the text column ------------------------------------------------ */
        ctx.direction = 'rtl';
        ctx.textAlign = 'right';
        let y = PAD_Y;

        ctx.font = UI(700, TOP_SIZE);
        ctx.fillStyle = palette.acct;
        ctx.fillText('نشر اسب | هدیه‌ی کتابی', CONTENT_RIGHT, y + lineBase(TOP_LH, TOP_SIZE));
        y += TOP_LH + GAP + WHO_MARGIN;

        const whoLineH = plan.whoSize * WHO_LH;
        ctx.font = UI(700, plan.whoSize);
        ctx.fillStyle = palette.fg;
        const whoLines = breakLines(ctx, card.who, plan.textWidth);
        whoLines.forEach((line, index) => {
            ctx.fillText(line, CONTENT_RIGHT,
                y + lineBase(whoLineH, plan.whoSize) + index * whoLineH);
        });
        y += whoLines.length * whoLineH + GAP;

        const titleLineH = plan.titleSize * TITLE_LH;
        ctx.font = UI(900, plan.titleSize);
        ctx.fillStyle = palette.acct;
        const titleLines = breakLines(ctx, `«${card.title}»`, plan.textWidth);
        titleLines.forEach((line, index) => {
            ctx.fillText(line, CONTENT_RIGHT,
                y + lineBase(titleLineH, plan.titleSize) + index * titleLineH);
        });
        y += titleLines.length * titleLineH + GAP;

        ctx.font = UI(400, META_SIZE);
        ctx.fillStyle = palette.muted;
        const metaLines = [card.author, card.translator].filter(Boolean).slice(0, 2)
            .map((line) => oneLine(ctx, line, plan.textWidth));
        if (metaLines.length) {
            metaLines.forEach((line, index) => {
                ctx.fillText(line, CONTENT_RIGHT,
                    y + lineBase(META_LH, META_SIZE) + index * META_LH);
            });
            y += metaLines.length * META_LH;
        }
        y += GAP;

        if (card.message && plan.msgLines) {
            y += MSG_MARGIN;
            ctx.font = UI(400, LBL_SIZE);
            ctx.fillStyle = palette.muted;
            ctx.fillText('پیام:', CONTENT_RIGHT, y + lineBase(MSG_LABEL_LH, LBL_SIZE));
            y += MSG_LABEL_LH + MSG_GAP;
            ctx.font = UI(400, MSG_SIZE);
            const lines = wrapLines(ctx, card.message, plan.textWidth - MSG_INSET, plan.msgLines);
            const blockHeight = lines.length * MSG_LINE_H;
            ctx.fillStyle = palette.accent;
            ctx.fillRect(CONTENT_RIGHT - 3, y + 2, 3, Math.max(blockHeight - 6, 8));
            ctx.fillStyle = palette.fg;
            lines.forEach((line, index) => {
                ctx.fillText(line, CONTENT_RIGHT - MSG_INSET,
                    y + lineBase(MSG_LINE_H, MSG_SIZE) + index * MSG_LINE_H);
            });
            y += blockHeight + GAP;
        }

        /* The code row: a label and a dashed pill, at the one height it always
           occupies however long the dedication above it turned out to be. The
           code is LTR and in a fixed-width face, because it is transcribed
           character by character. */
        y = CODE_TOP;
        const mid = y + PILL_H / 2;
        ctx.direction = 'ltr';
        ctx.textAlign = 'left';
        ctx.font = CODE_FONT;
        if ('letterSpacing' in ctx) ctx.letterSpacing = '0.06em';
        const codeWidth = ctx.measureText(card.code).width;
        if ('letterSpacing' in ctx) ctx.letterSpacing = '0px';
        const pillW = codeWidth + 44;
        const pillTop = mid - PILL_H / 2;
        ctx.direction = 'rtl';
        ctx.textAlign = 'right';
        ctx.font = UI(400, LBL_SIZE);
        ctx.fillStyle = palette.muted;
        const codeLabel = 'کد هدیه:';
        const labelWidth = ctx.measureText(codeLabel).width;
        ctx.fillText(codeLabel, CONTENT_RIGHT, mid + LBL_SIZE * 0.36);
        const pillRight = CONTENT_RIGHT - labelWidth - 14;
        const pillLeft = pillRight - pillW;
        ctx.fillStyle = palette.panel;
        shape(ctx, pillLeft, pillTop, pillW, PILL_H, PILL_H / 2);
        ctx.fill();
        ctx.setLineDash([5, 4]);
        ctx.strokeStyle = palette.accent;
        ctx.lineWidth = 2;
        shape(ctx, pillLeft + 1, pillTop + 1, pillW - 2, PILL_H - 2, (PILL_H - 2) / 2);
        ctx.stroke();
        ctx.setLineDash([]);
        ctx.direction = 'ltr';
        ctx.textAlign = 'left';
        ctx.font = CODE_FONT;
        ctx.fillStyle = palette.fg;
        if ('letterSpacing' in ctx) ctx.letterSpacing = '0.06em';
        ctx.fillText(card.code, pillLeft + 22, mid + CODE_SIZE * 0.36);
        if ('letterSpacing' in ctx) ctx.letterSpacing = '0px';
        y += PILL_H;

        /* --- the jacket ----------------------------------------------------- */
        if (asset) {
            const coverH = plan.coverH;
            const columnHeight = Math.max(y - PAD_Y, coverH);
            const coverY = PAD_Y + (columnHeight - coverH) / 2;
            drawCover(ctx, asset, PAD_X, coverY, plan.coverW, coverH, palette);
        }

        /* --- the footer ----------------------------------------------------- */
        ctx.direction = 'rtl';
        ctx.textAlign = 'right';
        ctx.font = UI(400, FOOT_SIZE);
        ctx.fillStyle = palette.muted;
        const footLabel = 'لطفاً این کد را در کتابخانه ← هدیه‌ها وارد کنید:';
        ctx.fillText(footLabel, CONTENT_RIGHT, FOOT_BASELINE);
        const footLabelWidth = ctx.measureText(footLabel).width;
        ctx.direction = 'ltr';
        ctx.textAlign = 'right';
        ctx.font = UI(700, FOOT_SIZE);
        ctx.fillStyle = palette.fg;
        ctx.fillText(LIBRARY_DISPLAY, CONTENT_RIGHT - footLabelWidth - 10, FOOT_BASELINE);

        return canvas;
    };

    const composeCard = async (info) => {
        const card = cardOf(info);
        const asset = await loadCover(card.cover);
        await ensureFonts([
            [UI(900, 44), card.title],
            [UI(700, 28), card.who],
            [UI(400, META_SIZE), `${card.author} ${card.translator}`],
            [UI(400, MSG_SIZE), card.message],
            [UI(400, LBL_SIZE), 'پیام: کد هدیه:'],
            [UI(700, TOP_SIZE), 'نشر اسب | هدیه‌ی کتابی'],
            [CODE_FONT, card.code],
            [UI(400, FOOT_SIZE), `${LIBRARY_DISPLAY} لطفاً این کد را در کتابخانه ← هدیه‌ها وارد کنید:`],
        ]);
        const plan = planFor(card, asset);
        return { card, asset, plan };
    };

    const drawCardFor = async (info, key) => {
        const base = await composeCard(info);
        return { canvas: drawCard(base.card, key, base.plan, base.asset), ...base };
    };

    /* ------------------------------------------------------ the card's window */

    const CARD_WAIT = 'کارت هدیه ساخته می‌شود…';
    const SHARE_TITLE = 'هدیه‌ای از نشر اسب';
    const SHARE_TOAST = 'تصویر کارت ذخیره شد و متن و لینک دریافت هم کپی شد '
        + 'تا زیر تصویر جای‌گذاری کنید.';

    const ICON_DOWN = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" '
        + 'stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">'
        + '<path d="M12 3v12"></path><path d="M7 11l5 5 5-5"></path>'
        + '<path d="M4 20h16"></path></svg>';
    const ICON_COPY = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" '
        + 'stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">'
        + '<rect x="9" y="9" width="11" height="11" rx="2"></rect>'
        + '<path d="M15 5H6a2 2 0 0 0-2 2v9"></path></svg>';
    const ICON_SEND = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" '
        + 'stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">'
        + '<path d="M21 3L10.5 13.5"></path><path d="M21 3l-6.5 18-4-8.5L2 8.5 21 3z"></path></svg>';
    const ICON_BACK = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" '
        + 'stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">'
        + '<line x1="18" y1="6" x2="6" y2="18"></line><line x1="6" y1="6" x2="18" y2="18"></line></svg>';

    /* Whether this device will take a file through the share sheet is only
       answerable by asking it with one -- an empty probe stands in for the card,
       because the question is about the sheet, not about the bytes. */
    const canShareFile = () => {
        try {
            if (typeof navigator.share !== 'function' || typeof navigator.canShare !== 'function') return false;
            const probe = new File(['0'], 'probe.png', { type: 'image/png' });
            return navigator.canShare({ files: [probe] });
        } catch (e) {
            return false;
        }
    };

    /* The Android app's own window (AsbApp) can neither start a file download
       nor open the system share sheet with a picture, so the app does both
       itself; the picture goes over as plain base64. Absent in a browser and
       in an app version older than the one that brought it. */
    const nativeApp = () => {
        const plugins = window.Capacitor && window.Capacitor.Plugins;
        return plugins && plugins.AsbApp && typeof plugins.AsbApp.shareImage === 'function' ? plugins.AsbApp : null;
    };
    const base64Of = (dataUrl) => String(dataUrl || '').replace(/^data:image\/png;base64,/, '');

    /* The five faces, offered as the same kind of small card the sender is
       choosing: each chip wears its own theme class, so its face is painted by
       the same variables as the card above it. */
    const themeRowHTML = (activeKey) => `
            <div class="gift-theme-row" role="group" aria-label="رنگ کارت">
                <span class="gift-theme-label">رنگ کارت</span>
                <span class="gift-theme-swatches">${CARD_THEMES.map((theme) => `
                    <button type="button" class="gift-theme gift-card--${theme.key}${theme.key === activeKey ? ' is-on' : ''}"
                        data-card-theme="${theme.key}" aria-label="حالت ${theme.name}" aria-pressed="${theme.key === activeKey}"
                        title="حالت ${theme.name}">
                        <span class="gift-theme-face"></span>
                    </button>`).join('')}
                </span>
            </div>`;

    /* The bearer for the one write this window makes: a swatch chosen while
       the card is still pending is saved to the code, so the next screen that
       draws this gift -- the library, the receiver's page -- starts in the
       colour the sender picked. A card that is no longer pending has no
       swatches at all, so this is never called for one. */
    const sessionToken = async () => {
        if (!window.asbSupabase) return '';
        try {
            const { data } = await window.asbSupabase.auth.getSession();
            return (data && data.session && data.session.access_token) || '';
        } catch (e) { return ''; }
    };

    /* Written into the page rather than kept in a template: the three screens
       that can show a card are built by three different templates, and a window
       that had to be added to every one of them is a window that ends up in two.
       It is the same `.auth-modal-box` the rest of the site uses, so it arrives
       with the site's own dialog shape and needs no styles of its own. */
    let cardOverlay = null;

    const close = () => {
        if (!cardOverlay) return;
        cardOverlay.setAttribute('aria-hidden', 'true');
        cardOverlay.classList.remove('active');
        if (!document.querySelector('.auth-modal-overlay.active')) {
            document.body.classList.remove('asb-modal-lock');
        }
    };

    const overlayEl = () => {
        if (cardOverlay && document.body.contains(cardOverlay)) return cardOverlay;
        cardOverlay = document.createElement('div');
        cardOverlay.id = 'gift-card-overlay';
        cardOverlay.className = 'auth-modal-overlay';
        cardOverlay.setAttribute('aria-hidden', 'true');
        cardOverlay.innerHTML = '<div class="auth-modal-box" role="dialog" aria-modal="true" '
            + 'aria-labelledby="gift-card-title"></div>';
        document.body.appendChild(cardOverlay);
        cardOverlay.addEventListener('click', (e) => { if (e.target === cardOverlay) close(); });
        return cardOverlay;
    };

    /* Escape closes only the window that is actually up, so a card opened over
       the checkout -- or under it, once the checkout has stepped away -- is the
       one the key answers. */
    document.addEventListener('keydown', (e) => {
        if (e.key === 'Escape' && cardOverlay && cardOverlay.classList.contains('active')) close();
    });

    /* The one door to this module. `info` is a gift as some screen already knows
       it: the payment window's answer, or a row on the sender's shelf.
       `opts.onNew` is only passed where a reader is already looking at a card
       and might want a second copy for a different friend. */
    const open = async (info, opts) => {
        const options = opts || {};
        if (!info || !info.giftCode) {
            say(info && info.message ? info.message
                : 'هدیه‌ی شما آماده است. تصویر کارت یا لینک دریافت را برای گیرنده بفرستید.');
            return false;
        }

        const el = overlayEl();
        const modalBox = el.querySelector('.auth-modal-box');
        const shareable = canShareFile();
        /* A card is only its sender's to repaint while it is still waiting to
           be received. The library hands the row's own answer; the checkout's
           card is always a fresh pending one and carries no flag, which is why
           an absent flag reads as editable and an explicit false does not. */
        const cardState = String(info.giftStatus || info.status || 'pending');
        const manageable = info.canEdit !== false && cardState === 'pending';
        let themeKey = themeOf(info.cardTheme).key;

        modalBox.innerHTML = `
            <button type="button" class="btn-icon close-modal-btn" aria-label="بستن">${ICON_BACK}</button>
            <h2 id="gift-card-title" class="auth-modal-title">کارت هدیه‌ی شما آماده است</h2>
            <p class="gift-card-lead">تصویر کارت یا لینک دریافت را برای گیرنده بفرستید.</p>
            ${manageable ? themeRowHTML(themeKey) : ''}
            <div class="gift-card-stage"><span class="gift-card-wait">${CARD_WAIT}</span></div>
            <div class="gift-card-actions">
                <button type="button" class="btn-primary gift-card-share" disabled>
                    ${ICON_SEND}<span>فرستادن کارت و متن هدیه</span>
                </button>
                <div class="gift-card-actions-pair">
                    <button type="button" class="btn-secondary gift-card-download" disabled>
                        ${ICON_DOWN}<span>بارگیری تصویر کارت</span>
                    </button>
                    <button type="button" class="btn-secondary gift-card-copy-text">
                        ${ICON_COPY}<span>کپی متن و لینک</span>
                    </button>
                </div>
            </div>
            ${options.onNew ? `<button type="button" class="gift-card-new">ارسال هدیه‌ای دیگر</button>` : ''}`;

        el.setAttribute('aria-hidden', 'false');
        el.classList.add('active');
        document.body.classList.add('asb-modal-lock');
        const first = modalBox.querySelector('.close-modal-btn');
        if (first) setTimeout(() => first.focus(), 60);

        const stage = modalBox.querySelector('.gift-card-stage');
        const download = modalBox.querySelector('.gift-card-download');
        const share = modalBox.querySelector('.gift-card-share');
        const copyText = modalBox.querySelector('.gift-card-copy-text');
        const fileName = downloadNameOf(info);
        let canvas = null;
        let cardUrl = '';
        /* The picture as a file and as a short address, made while the card is
           painted, not when a button is pressed: a phone only opens its share
           sheet from inside the tap itself, and a file that is still being
           made after the tap is a sheet that never opens. */
        let cardFile = null;
        let cardBlobUrl = '';
        let cardEl = null;
        let composition = null;

        /* The code is the gift; the picture is how it travels. The card is
           composed once -- cover, plan, fonts -- and a chip then only changes
           the theme class on the live card and repaints the file from the same
           plan. The drawing is done after the screen is up, so a canvas that
           cannot be read out leaves the card on screen for a screenshot. */
        const paint = async (key) => {
            themeKey = themeOf(key).key;
            if (!composition) composition = await composeCard(info);
            const { card, plan, asset } = composition;
            canvas = drawCard(card, themeKey, plan, asset);
            try {
                cardUrl = canvas.toDataURL('image/png');
            } catch (e) {
                cardUrl = '';
            }
            cardFile = null;
            if (cardBlobUrl) { try { URL.revokeObjectURL(cardBlobUrl); } catch (e) { /* gone already */ } cardBlobUrl = ''; }
            await new Promise((done) => {
                try {
                    canvas.toBlob((blob) => {
                        if (blob) {
                            cardFile = new File([blob], fileName, { type: 'image/png' });
                            try { cardBlobUrl = URL.createObjectURL(blob); } catch (e) { cardBlobUrl = ''; }
                        }
                        done();
                    }, 'image/png');
                } catch (e) { done(); }
            });
            if (!cardEl) {
                stage.innerHTML = `<div class="gift-card-shell">${cardHTML(card, themeKey, plan)}</div>`;
                cardEl = stage.querySelector('.gift-card');
                const cover = cardEl && cardEl.querySelector('.gift-card-cover img');
                if (cover) {
                    cover.addEventListener('error', () => {
                        cardEl.classList.add('gift-card--no-cover');
                        const wrap = cardEl.querySelector('.gift-card-cover');
                        if (wrap) wrap.remove();
                    });
                }
            } else {
                cardEl.className = cardClasses(card, themeKey, plan);
            }
            modalBox.querySelectorAll('.gift-theme').forEach((btn) => {
                const on = btn.dataset.cardTheme === themeKey;
                btn.classList.toggle('is-on', on);
                btn.setAttribute('aria-pressed', String(on));
            });
            download.disabled = !(cardUrl || cardFile);
            if (share) share.disabled = false;
        };

        /* One listener per chip, not one delegate on the box: this box outlives
           the dialog it was first opened in, so a second gift in the same visit
           would otherwise answer one tap twice. A chip is a saved choice here,
           not only a way to redraw the picture: the PATCH is the same door the
           library's edit window uses, and a refused save puts the old colour
           back on screen rather than leaving a card that only lies on this
           device. */
        let savingTheme = false;

        modalBox.querySelectorAll('.gift-theme').forEach((btn) => {
            btn.addEventListener('click', async () => {
                const key = btn.dataset.cardTheme;
                if (!key || key === themeKey || savingTheme || !manageable) return;
                const previous = themeKey;
                savingTheme = true;
                modalBox.querySelectorAll('.gift-theme').forEach((chip) => { chip.disabled = true; });
                try {
                    await paint(key);
                } catch (e) {
                    await paint(previous).catch(() => { });
                    say('تصویر کارت هدیه ساخته نشد؛ متن و کد را می‌توانید بفرستید.');
                    savingTheme = false;
                    modalBox.querySelectorAll('.gift-theme').forEach((chip) => { chip.disabled = false; });
                    return;
                }

                const token = await sessionToken();
                if (!token) {
                    await paint(previous).catch(() => { });
                    say('برای ذخیره‌ی رنگ کارت، دوباره وارد حساب خود شوید.');
                    savingTheme = false;
                    modalBox.querySelectorAll('.gift-theme').forEach((chip) => { chip.disabled = false; });
                    return;
                }

                try {
                    const res = await fetch('/api/gift/update', {
                        method: 'POST',
                        headers: {
                            'Content-Type': 'application/json',
                            'Authorization': `Bearer ${token}`
                        },
                        body: JSON.stringify({ code: info.giftCode, cardTheme: key })
                    });
                    const answer = await res.json().catch(() => ({}));
                    if (!res.ok || !answer.ok) {
                        await paint(previous).catch(() => { });
                        say(answer.message || 'ذخیره‌ی رنگ کارت انجام نشد.');
                    } else {
                        info.cardTheme = key;
                        say('رنگ کارت هدیه ذخیره شد.');
                    }
                } catch (e) {
                    await paint(previous).catch(() => { });
                    say('ذخیره‌ی رنگ کارت انجام نشد.');
                } finally {
                    savingTheme = false;
                    modalBox.querySelectorAll('.gift-theme').forEach((chip) => { chip.disabled = false; });
                }
            });
        });

        try {
            await paint(themeKey);
        } catch (e) {
            stage.innerHTML = '';
            say('تصویر کارت هدیه ساخته نشد؛ متن و کد را می‌توانید بفرستید.');
        }

        /* One handler per button, not one delegate on the box: this box outlives
           the dialog, so a second gift in the same visit would add a second
           listener and one tap would then save the first card as well. */
        if (copyText) copyText.addEventListener('click', async () => {
            const label = copyText.querySelector('span') || copyText;
            const original = label.textContent;
            label.textContent = (await copyToClipboard(giftText(info))) ? 'کپی شد' : 'کپی نشد';
            setTimeout(() => { label.textContent = original; }, 1600);
        });

        /* Saving the picture, in the order that works where it is asked:
           the app saves it into the phone's Pictures itself; a browser follows
           an address to the file (a long data address is refused by phones, a
           short blob one is not). Returns whether the picture really went. */
        const savePng = async () => {
            if (!cardUrl && !cardFile) return false;
            const app = nativeApp();
            if (app && typeof app.saveImage === 'function' && cardUrl) {
                try {
                    await app.saveImage({ data: base64Of(cardUrl), name: fileName });
                    return true;
                } catch (e) { /* the share sheet below is the next way */ }
            }
            if (window.Capacitor && window.Capacitor.isNativePlatform && window.Capacitor.isNativePlatform() && !app) return false;
            const href = cardBlobUrl || cardUrl;
            if (!href) return false;
            const a = document.createElement('a');
            a.href = href;
            a.download = fileName;
            a.rel = 'noopener';
            document.body.appendChild(a);
            a.click();
            a.remove();
            return true;
        };

        /* The picture with the words under it, through the system's own sheet.
           The app opens that sheet itself; a browser is asked with the file
           already in hand, inside the tap. Resolves to 'sent', 'closed' (the
           reader backed out -- nothing else is tried) or 'failed'. */
        const sharePicture = async (text) => {
            const app = nativeApp();
            if (app && cardUrl) {
                try {
                    await app.shareImage({ data: base64Of(cardUrl), name: fileName, text, title: SHARE_TITLE });
                    return 'sent';
                } catch (err) { return 'failed'; }
            }
            if (cardFile && navigator.canShare && navigator.canShare({ files: [cardFile] })) {
                try {
                    await navigator.share({ files: [cardFile], title: SHARE_TITLE, text });
                    return 'sent';
                } catch (err) {
                    return err && err.name === 'AbortError' ? 'closed' : 'failed';
                }
            }
            return 'failed';
        };

        /* Three ways to get one gift out of this window, ranked the way a sender
           wants them. The first is the device's own sheet carrying the picture
           and the words. A sheet the reader closed is not a refusal, so nothing
           is tried underneath it. A device whose sheet takes only words (a
           desktop) gets the words there; a device that takes pictures but failed
           this once is NOT handed the words alone -- the picture is the gift --
           and falls to the other two buttons done in one tap. */
        if (share) share.addEventListener('click', async () => {
            const text = giftText(info);
            const outcome = await sharePicture(text);
            if (outcome !== 'failed') return;
            if (!shareable && !nativeApp() && typeof navigator.share === 'function') {
                try {
                    await navigator.share({ title: SHARE_TITLE, text });
                    return;
                } catch (err) {
                    if (err && err.name === 'AbortError') return;
                }
            }
            const copied = await copyToClipboard(text);
            const saved = await savePng();
            if (saved) say(copied ? SHARE_TOAST : 'تصویر کارت ذخیره شد؛ متن و لینک را خودتان کپی کنید.');
            else say('تصویر کارت هدیه ساخته نشد؛ متن و کد را می‌توانید بفرستید.');
        });

        if (download) download.addEventListener('click', async () => {
            /* This button hands over the picture and nothing else; the caption is
               the other button's job. */
            say((await savePng())
                ? 'تصویر کارت ذخیره شد؛ متن و لینک را خودتان کپی کنید.'
                : 'تصویر کارت هدیه ساخته نشد؛ متن و کد را می‌توانید بفرستید.');
        });

        if (options.onNew) {
            const again = modalBox.querySelector('.gift-card-new');
            if (again) again.addEventListener('click', () => {
                close();
                options.onNew();
            });
        }

        const closeBtn = modalBox.querySelector('.close-modal-btn');
        if (closeBtn) closeBtn.addEventListener('click', close);

        return true;
    };

    window.asbGiftCard = {
        open,
        giftText,
        drawCard: async (info, key) => (await drawCardFor(info, key)).canvas,
        cardOf,
        CARD_THEMES,
        LIBRARY_URL,
        GIFT_LINK_BASE,
    };
})();
