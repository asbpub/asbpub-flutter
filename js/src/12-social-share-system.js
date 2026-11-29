// ==========================================================================
// 10. Social Share System
// ==========================================================================
// This used to be gated on .story-share-section, an element the redesign
// removed. The gate never opened, so the links kept their placeholder href
// of "#" and clicking one only jumped to the top of the page. Gate on the
// share dialog itself, which is what the buttons actually live in.
const shareSection = document.getElementById('share-modal-overlay')
    || document.querySelector('.story-share-section');
if (shareSection) {
    const currentUrl = encodeURIComponent(window.location.href);
    const shareMeta = document.getElementById('work-meta');
    const titleFromMeta = shareMeta ? (shareMeta.dataset.title || '').trim() : '';
    const titleElForShare = document.querySelector('h1');
    const storyTitleText = titleFromMeta
        || (titleElForShare ? titleElForShare.innerText.trim() : "نشر اسب");
    const shareText = encodeURIComponent(storyTitleText);

    const tgBtn = document.getElementById('share-tg');
    if (tgBtn) tgBtn.href = `https://t.me/share/url?url=${currentUrl}&text=${shareText}`;

    const xBtn = document.getElementById('share-x');
    if (xBtn) xBtn.href = `https://twitter.com/intent/tweet?url=${currentUrl}&text=${shareText}`;

    const inBtn = document.getElementById('share-in');
    if (inBtn) inBtn.href = `https://www.linkedin.com/sharing/share-offsite/?url=${currentUrl}`;

    const igCopyBtn = document.getElementById('share-ig-copy');
    if (igCopyBtn) {
        /* The label is remembered once, before any click. Read inside the
           handler, a second tap during those two seconds saved the tick as
           the original and put it back for good, so the button stayed
           stuck until the page was reloaded. And a copy that fails now
           says so instead of leaving the button looking asleep. */
        const igOriginalHTML = igCopyBtn.innerHTML;
        let igBusy = false;
        igCopyBtn.addEventListener('click', async () => {
            if (igBusy) return;
            igBusy = true;
            try {
                await navigator.clipboard.writeText(window.location.href);
                igCopyBtn.innerHTML = `<svg viewBox="0 0 24 24" fill="none" stroke="#2E7D32" stroke-width="2"><polyline points="20 6 9 17 4 12"></polyline></svg>`;
                igCopyBtn.style.background = 'rgba(46, 125, 50, 0.1)';
            } catch (err) {
                if (typeof window.asbToast === 'function') window.asbToast(navigator.userAgent.indexOf(' AsbApp/') !== -1
                    ? 'پیوند کپی نشد؛ لطفاً دوباره تلاش کنید.'
                    : 'پیوند کپی نشد؛ می‌توانید آن را از نوار نشانی مرورگر کپی کنید.');
            }
            setTimeout(() => {
                igCopyBtn.innerHTML = igOriginalHTML;
                igCopyBtn.style.background = '';
                igBusy = false;
            }, 2000);
        });
    }
}
