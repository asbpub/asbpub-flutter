// ==========================================================================
// Core Utility Functions
// ==========================================================================
const escapeHTML = (str) => {
    /* String(...) first. This used to call .replace straight on whatever it
       was handed, so a number -- a date or an id arriving from the API without
       quotes -- threw a TypeError, and in the comments system that one throw
       turned the whole list into an error message. */
    if (str === null || str === undefined || str === '') return '';
    return String(str).replace(/[&<>'"]/g, tag => ({
        '&': '&amp;', '<': '&lt;', '>': '&gt;', "'": '&#39;', '"': '&quot;'
    }[tag]));
};

const toPersianDigits = (num) => {
    const farsiDigits = ['۰', '۱', '۲', '۳', '۴', '۵', '۶', '۷', '۸', '۹'];
    return num.toString().replace(/\d/g, x => farsiDigits[x]);
};

const safeSetStorage = (key, value) => {
    try { localStorage.setItem(key, value); return true; } catch (e) { console.warn('Storage full or disabled'); return false; }
};

const safeGetStorage = (key) => {
    try { return localStorage.getItem(key); } catch (e) { return null; }
};

const safeRemoveStorage = (key) => {
    try { localStorage.removeItem(key); } catch (e) { /* storage disabled */ }
};

/* Named on window as well, so a page's own inline script -- the profile
page has one -- can ask the same question in the same box. */
const showConfirmModal = window.asbConfirm = (message) => {
    return new Promise((resolve) => {
        const modal = document.getElementById('global-confirm-modal');
        if (!modal) return resolve(confirm(message));
        document.getElementById('confirm-modal-desc').innerText = message;
        modal.style.display = 'flex';
        document.body.classList.add('asb-modal-lock');
        setTimeout(() => modal.classList.add('active'), 10);

        const btnYes = document.getElementById('confirm-modal-yes');
        const btnNo = document.getElementById('confirm-modal-no');
        const btnClose = document.getElementById('close-confirm-modal');

        const cleanup = (result) => {
            modal.classList.remove('active');
            document.body.classList.remove('asb-modal-lock');
            setTimeout(() => modal.style.display = 'none', 300);
            btnYes.removeEventListener('click', onYes);
            btnNo.removeEventListener('click', onNo);
            btnClose.removeEventListener('click', onNo);
            resolve(result);
        };

        const onYes = () => cleanup(true);
        const onNo = () => cleanup(false);

        btnYes.addEventListener('click', onYes);
        btnNo.addEventListener('click', onNo);
        btnClose.addEventListener('click', onNo);
    });
};

const showPromptModal = (message) => {
    return new Promise((resolve) => {
        const modal = document.getElementById('global-prompt-modal');
        if (!modal) return resolve(prompt(message));
        document.getElementById('prompt-modal-desc').innerText = message;
        const input = document.getElementById('prompt-modal-input');
        input.value = '';
        modal.style.display = 'flex';
        document.body.classList.add('asb-modal-lock');
        setTimeout(() => { modal.classList.add('active'); input.focus(); }, 10);

        const btnSubmit = document.getElementById('prompt-modal-submit');
        const btnClose = document.getElementById('close-prompt-modal');

        const cleanup = (result) => {
            modal.classList.remove('active');
            document.body.classList.remove('asb-modal-lock');
            setTimeout(() => modal.style.display = 'none', 300);
            btnSubmit.removeEventListener('click', onSubmit);
            btnClose.removeEventListener('click', onClose);
            resolve(result);
        };

        const onSubmit = () => cleanup(input.value.trim());
        const onClose = () => cleanup(null);

        btnSubmit.addEventListener('click', onSubmit);
        btnClose.addEventListener('click', onClose);
    });
};
