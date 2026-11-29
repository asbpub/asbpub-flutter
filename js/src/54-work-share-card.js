// ==========================================================================
// 54. Work share card
// ==========================================================================
// On a phone the share button on a work page hands the phone's own share
// sheet a picture of the work with a caption carrying its link:
//
//     «نام اثر» را در نشر اسب بخوانید:          (a paid work)
//     «نام اثر» را در نشر اسب رایگان بخوانید:   (a free one)
//     https://www.asbpub.ir/...
//
// The picture is the owner's design A: upright, the cover large at the top,
// the section's icon and name, the title, the author, the translator under
// it, and a gold band with «در نشر اسب مطالعه کنید: asbpub.ir» and the horse.
// The wording is the owner's.
//
// A phone only opens the share sheet straight from a tap, so the picture is
// painted ahead of time, while the page is idle. A computer (no share sheet
// for files) keeps the small window with the links, as before.
(() => {
    const meta = document.getElementById('work-meta');
    const shareButtons = document.querySelectorAll('.js-open-share');
    if (!meta || !shareButtons.length) return;

    const title = (meta.dataset.title || '').trim();
    if (!title) return;
    const author = (meta.dataset.author || '').trim();
    const translator = (meta.dataset.translator || '').trim();
    const cover = (meta.dataset.cover || '').trim();
    const link = window.location.origin + window.location.pathname;
    /* A free work says so: «… را در نشر اسب رایگان بخوانید:» (the owner's wording). */
    const isFree = meta.dataset.premium === '0';
    const sentenceText = isFree
        ? `«${title}» را در نشر اسب رایگان بخوانید:`
        : `«${title}» را در نشر اسب بخوانید:`;
    const caption = `${sentenceText}\n${link}`;
    const slug = window.location.pathname.replace(/^\/|\/$/g, '').split('/').pop() || 'work';

    /* The quote card's horse, drawn in the same 1024 box. */
    const HORSE = 'M378 172.1c-46.5 5.2-97.7 22.5-133.7 45.2-4.6 2.8-8.3 5.4-8.3 5.7s2.2 1.6 4.8 3.1c5.2 2.8 38.5 21.9 39.1 22.5.2.1-1.5 4.5-3.7 9.6-8.7 20.4-13.7 42.7-14.8 66.9-1.1 23.8 1.4 41.8 11.1 80.9 10.2 41.1 14.8 70.3 16.4 105.3 1.2 24.4 1.8 26 12.9 34.8 17.5 14 27.9 19.5 34.5 18.5 7.4-1.2 35.7-20.4 40.4-27.4 3-4.6 4.3-11.6 4.3-23.7 0-27.1 6-45.4 19.5-59.1 5.9-6.1 8.9-8.1 19.4-13.4 20.1-10 27.7-19.9 32.3-41.6 4.3-21.1 0-55.1-9.4-73.7-3.5-7-1.1-5 4.9 4 11.5 17.1 17.2 29.7 21.4 46.4 2 8 2.3 11.9 2.3 25.9 0 17.5-1.3 24.8-8 46.9-7.9 25.9-25.5 56.6-56.5 98.1-37.2 50-56.3 85.3-69.2 128-9.1 29.9-12 51.7-12.1 91l-.1 29.5 2.8 5.7c3.4 6.9 9.2 12 16.2 14.2 4.6 1.5 24.2 1.6 219 1.4l214-.3 5.1-2.7c5.3-2.8 10.1-7.6 13.1-13.1 1.6-2.9 1.8-6.4 1.7-34.7-.1-41.1-2.5-72.6-8.5-113.9-3.7-25.1-11.5-65.5-13.6-69.8-2.7-5.7-6.6-6.7-23.3-5.9-56.7 2.6-120.5 17.1-175.2 40-45.9 19.1-89.6 46.2-126.7 78.2-17.6 15.3-19.3 16.5-9.6 6.5 11.3-11.6 28.3-26.9 43.1-38.7C551 608.5 644.1 570.5 744.5 556c17.2-2.5 20.2-3.2 21.8-5.1.9-1.2 1.7-3 1.7-4 0-2.6-9.5-31.1-18.1-54-50.2-135-106.9-218-185.3-271.4-43.2-29.4-85.2-44.8-135.1-49.5-12.7-1.2-40.6-1.1-51.5.1z';

    /* The owner's design A (2026-11-26), square. The cover stands large at the top (a magazine's wide picture
       stands wide), under it the section's own icon and name, the title in
       gold (smaller, balanced over up to three lines), the author and, on
       its own line and quieter, the translator; a gold band at the foot
       carries the address and the horse. */
    const PAL = { bg: '#151515', gold: '#D49A00', ink: '#151515', author: '#EDEDED', translator: '#8F8F8F', edge: 'rgba(255, 255, 255, 0.08)', panel: '#1E1E1E' };
    /* Square, as book shops send theirs: a chat app shows a square whole,
       never cropped, and a story fits it with room around. */
    const W = 1080, H = 1080, SCALE = 1, PAD_X = 96, TOP = 64, BAND_H = 100, BAND_PAD = 56;
    const PORTRAIT = { w: 390, h: 520, r: 12 }, WIDE = { w: 800, h: 533, r: 16 };
    const HORSE_SIZE = 58, ICON = 26;
    const TEXT_W = 860;
    const UI = (weight, size) => `${weight} ${size}px Arad, Vazirmatn, sans-serif`;

    const loadImage = (src, cross) => new Promise((resolve) => {
        if (!src) { resolve(null); return; }
        const img = new Image();
        if (cross) {
            try { if (new URL(src, location.href).origin !== location.origin) img.crossOrigin = 'anonymous'; } catch (e) { }
        }
        const timer = setTimeout(() => resolve(null), 6000);
        img.onload = () => { clearTimeout(timer); resolve(img.naturalWidth ? img : null); };
        img.onerror = () => { clearTimeout(timer); resolve(null); };
        img.src = src;
    });
    const loadCover = () => loadImage(cover, true);

    /* The section's icon is the one the site's own menu shows for it, taken
       from the page and painted gold, so the card and the menu never differ. */
    /* The section is the first folder of the work's key (/main/<section>/...),
       or of its short address (/<section>/...). */
    const keyParts = String(window.asbWorkKey || window.location.pathname).split('/');
    const section = (keyParts[1] === 'main' ? keyParts[2] : keyParts[1]) || '';
    const navLink = section ? document.querySelector(`.nav-link[href="/${section}"]`) : null;
    const loadIcon = () => {
        const svg = navLink && navLink.querySelector('svg');
        if (!svg) return Promise.resolve(null);
        const copy = svg.cloneNode(true);
        copy.setAttribute('xmlns', 'http://www.w3.org/2000/svg');
        copy.setAttribute('width', String(ICON * 2));
        copy.setAttribute('height', String(ICON * 2));
        copy.removeAttribute('class');
        copy.setAttribute('color', PAL.gold);
        copy.setAttribute('style', `color:${PAL.gold}`);
        const src = `data:image/svg+xml;charset=utf-8,${encodeURIComponent(copy.outerHTML)}`;
        return loadImage(src, false);
    };
    /* The section's name as the menu says it («ناداستان», «مجله‌ی اسب»),
       not the work's finer kind («جستار»). */
    const kindText = navLink ? navLink.textContent.trim() : '';

    const fitLine = (ctx, text, maxW) => {
        if (ctx.measureText(text).width <= maxW) return text;
        let t = text;
        while (t.length > 1 && ctx.measureText(`${t}…`).width > maxW) t = t.slice(0, -1);
        return `${t.trimEnd()}…`;
    };

    /* Words broken into lines no wider than maxW, then evened out: the
       narrowest width that still needs the same number of lines, so a title
       never leaves one word alone on its last line. */
    const breakLines = (ctx, text, maxW) => {
        const words = text.split(/\s+/).filter(Boolean);
        const wrap = (limit) => {
            const lines = [];
            let line = '';
            words.forEach((w) => {
                const t = line ? `${line} ${w}` : w;
                if (!line || ctx.measureText(t).width <= limit) line = t;
                else { lines.push(line); line = w; }
            });
            if (line) lines.push(line);
            return lines;
        };
        const first = wrap(maxW);
        if (first.length < 2) return first;
        let lo = maxW / first.length, hi = maxW;
        for (let i = 0; i < 14; i++) {
            const mid = (lo + hi) / 2;
            if (wrap(mid).length > first.length) lo = mid; else hi = mid;
        }
        return wrap(hi);
    };

    const roundRect = (ctx, x, y, w, h, r) => {
        ctx.beginPath();
        if (ctx.roundRect) ctx.roundRect(x, y, w, h, r); else ctx.rect(x, y, w, h);
    };

    const draw = async () => {
        if (document.fonts) {
            await Promise.all([
                document.fonts.load(UI(800, 44), title),
                document.fonts.load(UI(400, 28), `${author} ${translator}`),
                document.fonts.load(UI(700, 24), kindText || 'نشر اسب'),
                document.fonts.load(UI(800, 25), 'asbpub.ir')
            ].map(p => p.catch(() => null)));
        }
        const [img, icon] = await Promise.all([loadCover(), loadIcon()]);
        const canvas = document.createElement('canvas');
        canvas.width = W * SCALE;
        canvas.height = H * SCALE;
        const ctx = canvas.getContext('2d');
        ctx.scale(SCALE, SCALE);

        ctx.fillStyle = PAL.bg;
        ctx.fillRect(0, 0, W, H);

        /* The band at the foot: the address on the right, the horse on the left. */
        const bandY = H - BAND_H;
        ctx.fillStyle = PAL.gold;
        ctx.fillRect(0, bandY, W, BAND_H);
        ctx.save();
        ctx.translate(BAND_PAD, bandY + (BAND_H - HORSE_SIZE) / 2);
        ctx.scale(HORSE_SIZE / 1024, HORSE_SIZE / 1024);
        ctx.fillStyle = PAL.ink;
        ctx.fill(new Path2D(HORSE));
        ctx.restore();
        const bandBase = bandY + BAND_H / 2 + 25 * 0.36;
        const footLabel = 'در نشر اسب مطالعه کنید:';
        ctx.direction = 'rtl';
        ctx.textAlign = 'right';
        ctx.font = UI(400, 25);
        ctx.fillStyle = PAL.ink;
        ctx.fillText(footLabel, W - BAND_PAD, bandBase);
        const labelW = ctx.measureText(footLabel).width;
        ctx.direction = 'ltr';
        ctx.textAlign = 'right';
        ctx.font = UI(800, 25);
        ctx.fillText('asbpub.ir', W - BAND_PAD - labelW - 10, bandBase);

        /* The picture: upright for a book, wide for a magazine's picture. */
        let mediaBottom = TOP;
        if (img) {
            const box = img.naturalWidth > img.naturalHeight ? WIDE : PORTRAIT;
            const x = (W - box.w) / 2;
            ctx.save();
            ctx.shadowColor = 'rgba(0, 0, 0, 0.55)';
            ctx.shadowBlur = 50;
            ctx.shadowOffsetY = 22;
            ctx.fillStyle = PAL.panel;
            roundRect(ctx, x, TOP, box.w, box.h, box.r);
            ctx.fill();
            ctx.restore();
            ctx.save();
            roundRect(ctx, x, TOP, box.w, box.h, box.r);
            ctx.clip();
            const ratio = Math.max(box.w / img.naturalWidth, box.h / img.naturalHeight);
            const dw = img.naturalWidth * ratio, dh = img.naturalHeight * ratio;
            ctx.drawImage(img, x + (box.w - dw) / 2, TOP + (box.h - dh) / 2, dw, dh);
            ctx.restore();
            ctx.strokeStyle = PAL.edge;
            ctx.lineWidth = 1;
            roundRect(ctx, x + 0.5, TOP + 0.5, box.w - 1, box.h - 1, box.r);
            ctx.stroke();
            mediaBottom = TOP + box.h;
        }

        /* The words, as one block in the middle of what is left. */
        ctx.direction = 'rtl';
        let titleSize = 44, titleLines = [];
        const quoted = `«${title}»`;
        do {
            ctx.font = UI(800, titleSize);
            titleLines = breakLines(ctx, quoted, TEXT_W);
            if (titleLines.length <= 3) break;
            titleSize -= 4;
        } while (titleSize >= 34);
        if (titleLines.length > 3) {
            titleLines = titleLines.slice(0, 3);
            titleLines[2] = fitLine(ctx, `${titleLines[2]} …`, TEXT_W);
        }
        const rows = [];
        if (kindText) rows.push({ kind: true, h: 24 * 1.6 });
        rows.push({ gap: kindText ? 12 : 0 });
        titleLines.forEach(t => rows.push({ font: UI(800, titleSize), color: PAL.gold, text: t, h: titleSize * 1.45, size: titleSize }));
        if (author) { rows.push({ gap: 16 }); rows.push({ font: UI(400, 28), color: PAL.author, text: `نوشته‌ی ${author}`, h: 28 * 1.6, size: 28 }); }
        if (translator) { rows.push({ gap: author ? 2 : 16 }); rows.push({ font: UI(400, 22), color: PAL.translator, text: `ترجمه‌ی ${translator}`, h: 22 * 1.6, size: 22 }); }
        const total = rows.reduce((a, r) => a + (r.gap !== undefined ? r.gap : r.h), 0);
        const areaTop = mediaBottom + 20, areaBottom = bandY - 28;
        let y = areaTop + Math.max(0, (areaBottom - areaTop - total) / 2);
        const cx = W / 2;
        rows.forEach((r) => {
            if (r.gap !== undefined) { y += r.gap; return; }
            if (r.kind) {
                ctx.font = UI(700, 24);
                ctx.fillStyle = PAL.gold;
                const tw = ctx.measureText(kindText).width;
                const iw = icon ? ICON + 12 : 0;
                const right = cx + (tw + iw) / 2;
                if (icon) ctx.drawImage(icon, right - ICON, y + (r.h - ICON) / 2, ICON, ICON);
                ctx.textAlign = 'right';
                ctx.fillText(kindText, right - iw, y + r.h / 2 + 24 * 0.36);
                y += r.h;
                return;
            }
            ctx.font = r.font;
            ctx.fillStyle = r.color;
            ctx.textAlign = 'center';
            ctx.fillText(fitLine(ctx, r.text, TEXT_W), cx, y + r.h / 2 + r.size * 0.36);
            y += r.h;
        });

        return new Promise((resolve) => {
            try { canvas.toBlob(b => resolve(b), 'image/png'); } catch (e) { resolve(null); }
        });
    };

    let blob = null;
    let file = null;
    const prepare = async () => {
        try {
            blob = await draw();
            if (blob && typeof File === 'function') file = new File([blob], `asbpub-${slug}.png`, { type: 'image/png' });
        } catch (e) { blob = null; file = null; }
    };

    const appPlugin = () => {
        const plugins = window.Capacitor && window.Capacitor.Plugins;
        return plugins && plugins.AsbApp && typeof plugins.AsbApp.shareImage === 'function' ? plugins.AsbApp : null;
    };
    const phoneCanShare = () => {
        try {
            return !!(file && navigator.canShare && navigator.share && navigator.canShare({ files: [file] })
                && /Android|iPhone|iPad|iPod/i.test(navigator.userAgent));
        } catch (e) { return false; }
    };

    /* Ahead of the tap, when the page has nothing else to do. */
    /* A computer has no share sheet for pictures, so the link window shows
       the card itself and offers it as a file to save, beside the links. */
    const addPreview = () => {
        const box = document.querySelector('#share-modal-overlay .share-modal');
        const head = box && box.querySelector('.share-modal-head');
        if (!head || !blob || box.querySelector('.share-card-preview')) return;
        const url = URL.createObjectURL(blob);
        const wrap = document.createElement('div');
        wrap.className = 'share-card-preview';
        const img = document.createElement('img');
        img.src = url;
        img.alt = title;
        img.width = W;
        img.height = H;
        const save = document.createElement('a');
        save.className = 'share-modal-copy share-card-download';
        save.href = url;
        save.download = `asbpub-${slug}.png`;
        save.innerHTML = '<svg viewBox="0 0 24 24" width="16" height="16" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M12 3v12M7 10l5 5 5-5M5 21h14"/></svg><span>بارگیری تصویر کارت</span>';
        wrap.append(img, save);
        head.after(wrap);
        box.classList.add('has-card-preview');
    };
    const start = () => prepare().then(addPreview);
    if ('requestIdleCallback' in window) window.requestIdleCallback(start, { timeout: 4000 });
    else setTimeout(start, 1500);

    /* Runs before the button's own handler (which opens the link window):
       when the phone can take the picture, the window is not opened. */
    shareButtons.forEach((btn) => {
        btn.addEventListener('click', async (e) => {
            const app = appPlugin();
            if (app && blob) {
                e.stopImmediatePropagation();
                try {
                    const data = await new Promise((res, rej) => {
                        const reader = new FileReader();
                        reader.onload = () => res(String(reader.result).split(',')[1] || '');
                        reader.onerror = () => rej(reader.error);
                        reader.readAsDataURL(blob);
                    });
                    await app.shareImage({ data, name: `asbpub-${slug}.png`, text: caption, title: 'نشر اسب' });
                } catch (err) { /* the reader closed the sheet */ }
                return;
            }
            if (phoneCanShare()) {
                e.stopImmediatePropagation();
                try {
                    await navigator.share({ files: [file], text: caption });
                } catch (err) { /* closed, or refused: nothing to undo */ }
            }
        }, true);
    });

    /* The link window's Telegram and X buttons carry the same sentence. */
    const sentence = encodeURIComponent(sentenceText);
    const url = encodeURIComponent(link);
    const tg = document.getElementById('share-tg');
    if (tg) tg.href = `https://t.me/share/url?url=${url}&text=${sentence}`;
    const x = document.getElementById('share-x');
    if (x) x.href = `https://twitter.com/intent/tweet?url=${url}&text=${sentence}`;
})();
