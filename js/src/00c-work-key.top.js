// ==========================================================================
// 00c. The work's key
// --------------------------------------------------------------------------
// Since 2026-11-26 a work is read at a short address
// (/non-fiction/paul-auster/the-story-of-my-typewriter), but everything kept
// about it -- views, likes, comments, highlights on the device, the offline
// copy -- is filed under the folder address it was first published at
// (/main/non-fiction/essay/single/paul-auster/...). The page names that
// address in <meta name="asb-work-key">; every script that files something
// under a work asks here, never the address bar. A page without the meta
// (the home page, the library) keys by its own path, as before.
// ==========================================================================
window.asbWorkKey = (() => {
    const meta = document.querySelector('meta[name="asb-work-key"]');
    const raw = (meta && meta.content) || window.location.pathname;
    /* Shaped exactly as the keys already on file were: the path as the
       address bar gives it, without index.html, .html or a trailing slash. */
    const key = raw.replace(/\/index\.html$/, '').replace(/\.html$/, '').replace(/\/$/, '');
    return key || '/';
})();
