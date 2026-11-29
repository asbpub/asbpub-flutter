// ==========================================================================
// 37. Footer trust badge: the Enamad logo comes from trustseal.enamad.ir and
//     may take up to a day to publish, while a missing image would leave a
//     broken glyph and alt text sitting in the footer. The card therefore
//     ships with is-hidden and only reveals itself once the logo has really
//     loaded; a failed or empty response leaves it hidden for that visit, and
//     it appears on its own once Enamad serves the image. Enamad's own
//     <a>/<img> attributes are never touched -- this only moves one class on
//     the site's wrapper.
// ==========================================================================
(function () {
    var badge = document.querySelector('.footer-trust-badge');
    if (!badge) return;
    var img = badge.querySelector('img');
    if (!img) return;

    var show = function () { badge.classList.remove('is-hidden'); };

    if (img.complete) {
        if (img.naturalWidth > 0) show();
    } else {
        img.addEventListener('load', function () {
            if (img.naturalWidth > 0) show();
        });
    }
})();
