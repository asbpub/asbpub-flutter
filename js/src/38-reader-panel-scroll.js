// ==========================================================================
// 38. Reader panel scroll glow: the notebook, table of contents, search and
//     settings sheets scroll on a thin thumb that rests nearly invisible and
//     warms to the house ochre while it is actually moving. CSS cannot see a
//     scroll in progress, so this module lends the scrolling panel an
//     is-scrolling class for the length of the motion and takes it away once
//     the panel settles; the stylesheet owns both colours and the fade.
//     Hover needs no help here -- that half lives in the CSS alone.
// ==========================================================================
(function () {
    var SETTLE_MS = 700;

    document.querySelectorAll('.ereader-sheet, .annotations-body')
        .forEach(function (panel) {
            var timer = null;
            panel.addEventListener('scroll', function () {
                panel.classList.add('is-scrolling');
                if (timer) clearTimeout(timer);
                timer = setTimeout(function () {
                    panel.classList.remove('is-scrolling');
                    timer = null;
                }, SETTLE_MS);
            }, { passive: true });
        });
})();
