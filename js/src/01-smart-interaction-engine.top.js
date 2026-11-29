// ==========================================================================
// 00. Smart Interaction Engine
// ==========================================================================

document.addEventListener('keydown', e => {
    if (document.body.classList.contains('reading-mode-active')) {
        if ((e.ctrlKey || e.metaKey) && (e.key === 'c' || e.key === 'C')) {
            const selection = window.getSelection().toString().trim();
            if (selection.length > 0) {
                e.preventDefault();
                if (typeof window.openShareCardFromSelection === 'function') {
                    window.openShareCardFromSelection();
                }
            }
        }
    }
});
