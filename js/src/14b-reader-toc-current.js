// ==========================================================================
// 14b. Reader table of contents: the chapter the reader is in.
//
//      Module 14 rebuilds the list on every open and has no notion of a
//      current row. This file only adds that mark. The position comes from
//      module 18 (the paragraph the progress tracker is standing on), the
//      chapter is the last heading before it, and its ancestors are the
//      nearest preceding headings of a smaller level. Nothing here loads a
//      chunk or moves the text: opening the contents must not disturb the
//      reader.
// ==========================================================================
(function () {
    var NOT_CONTENT = '.footnote, .sources-container, .story-support-box,'
        + ' .prelaunch, .comments-section, .story-nav, .story-tags-section,'
        + ' .paywall-overlay';
    var LEVELS = { H2: 2, H3: 3, H4: 4 };

    var tocBtn = document.getElementById('ereader-toc-btn');
    var tocMenu = document.getElementById('ereader-toc-dropdown');
    var tocBody = document.getElementById('ereader-toc-body');
    if (!tocBtn || !tocMenu || !tocBody) return;

    var headingsIn = function () {
        var root = document.getElementById('ereader-fluid-engine') || document.querySelector('.story-body');
        if (!root) return [];
        return Array.prototype.slice.call(root.querySelectorAll('h2, h3, h4'))
            .filter(function (heading) { return !heading.closest(NOT_CONTENT); });
    };

    var levelOf = function (heading) {
        return LEVELS[heading.tagName] || 0;
    };

    var itemFor = function (heading) {
        if (!heading || !heading.id) return null;
        var items = tocBody.querySelectorAll('.toc-item[data-target]');
        for (var i = 0; i < items.length; i++) {
            if (items[i].getAttribute('data-target') === heading.id) return items[i];
        }
        return null;
    };

    var clearMarks = function () {
        var items = tocBody.querySelectorAll('.toc-item');
        for (var i = 0; i < items.length; i++) {
            items[i].classList.remove('is-current', 'is-current-parent');
            items[i].removeAttribute('aria-current');
        }
    };

    /* The list scrolls inside #ereader-toc-body; the fixed sheet stays put.
       The item's offset is measured against the body's own box, so assigning
       scrollTop moves the list only -- never the page behind it. */
    var centerInBody = function (item) {
        var top = item.offsetTop;
        if (item.offsetParent !== tocBody) top -= tocBody.offsetTop;
        var target = top - (tocBody.clientHeight - item.offsetHeight) / 2;
        var max = Math.max(0, tocBody.scrollHeight - tocBody.clientHeight);
        tocBody.scrollTop = Math.max(0, Math.min(max, target));
    };

    var mark = function () {
        if (!tocMenu.classList.contains('active')) return;
        clearMarks();

        var positionId = typeof window.getReaderPositionId === 'function'
            ? window.getReaderPositionId()
            : null;
        var position = positionId ? document.getElementById(positionId) : null;
        if (!position) return;

        var headings = headingsIn();
        var before = headings.filter(function (heading) {
            return (heading.compareDocumentPosition(position) & 4) !== 0;
        });
        if (!before.length) return;

        var current = before[before.length - 1];
        var currentItem = itemFor(current);
        if (!currentItem) return;

        currentItem.classList.add('is-current');
        currentItem.setAttribute('aria-current', 'true');

        /* Walk up by level, not by DOM containment: the nearest preceding
           heading of a smaller level is the parent, and skipping a level
           (h2 straight to h4) simply makes the h2 the parent. */
        var level = levelOf(current);
        var at = headings.indexOf(current);
        while (level > 2) {
            var parent = null;
            for (var i = at - 1; i >= 0; i--) {
                if (levelOf(headings[i]) && levelOf(headings[i]) < level) {
                    parent = headings[i];
                    break;
                }
            }
            if (!parent) break;
            var parentItem = itemFor(parent);
            if (parentItem) parentItem.classList.add('is-current-parent');
            level = levelOf(parent);
            at = headings.indexOf(parent);
        }

        centerInBody(currentItem);
    };

    window.asbMarkCurrentTocItem = mark;

    /* Module 14 opens the sheet from its own listener on this same button.
       The frame callback runs after every listener, when .active has settled;
       a click that closed the sheet marks nothing. */
    tocBtn.addEventListener('click', function () {
        var frame = window.requestAnimationFrame || function (fn) { return setTimeout(fn, 0); };
        frame(mark);
    });
})();
