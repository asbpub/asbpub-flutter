    // ==========================================================================
    // 36. Cover pointer tilt: featured preorder card, work detail page, and
    //     the landing page's main cover.
    //
    //     The cover leans with the pointer on mouse devices and eases back
    //     to its resting angle on leave. Touch devices keep the fixed
    //     resting angle and get no listeners at all, so scrolling is never
    //     intercepted. Reduced motion keeps the rest angle too. Only
    //     `transform` and the shadow blob's position are animated, through
    //     CSS custom properties the stylesheet reads. The default tilt
    //     ceiling is 8 degrees; a cover can ask for its own with
    //     data-tilt-max -- the work detail page's cover and the landing
    //     page's main cover set 24, the featured home card keeps the
    //     original 8.
    // ==========================================================================
    (function () {
        /* Mouse-pointer devices only; touch and reduced motion never bind. */
        var fine = window.matchMedia('(hover: hover) and (pointer: fine)');
        var calm = window.matchMedia('(prefers-reduced-motion: reduce)');
        if (!fine.matches || calm.matches) return;

        var MAX_DEG = 8; /* default ceiling; data-tilt-max overrides */
        var SHADOW_SHIFT = 22; /* px the shadow pool slides at full tilt */

        document
            .querySelectorAll('.preorder-card.is-featured .preorder-cover, .content-card .cover .story-cover, .pl-cover--main')
            .forEach(function (cover) {
                var frame = null;
                var px = 0; /* pointer offset from centre, -0.5..0.5 */
                var py = 0;
                var maxDeg = parseFloat(cover.dataset.tiltMax) || MAX_DEG;

                /* Applied on the next animation frame, so a burst of
                   pointermove events costs at most one style write each. */
                var apply = function () {
                    frame = null;
                    /* 0..1 -- how far into the corner the pointer has gone
                       (the smaller of the two axes, so a corner hover does
                       not double-count). Drives the shadow's softness. */
                    var depth = Math.min(Math.abs(px), Math.abs(py)) * 2;
                    cover.style.setProperty('--pl-tilt-y', (px * maxDeg).toFixed(2) + 'deg');
                    cover.style.setProperty('--pl-tilt-x', (-py * maxDeg).toFixed(2) + 'deg');
                    /* The counter-shadow: the cover leans toward the
                       pointer, so its shadow pool falls on the far side --
                       it slides AWAY from the tilt and grows larger and
                       softer the deeper the lean. That slide against the
                       lean is what sells the lift, more than the angle. */
                    cover.style.setProperty('--pl-shadow-x', (-px * SHADOW_SHIFT * 2).toFixed(1) + 'px');
                    cover.style.setProperty('--pl-shadow-y', (-py * SHADOW_SHIFT * 2).toFixed(1) + 'px');
                    cover.style.setProperty('--pl-tilt-depth', depth.toFixed(3));
                };

                cover.addEventListener('pointermove', function (e) {
                    var r = cover.getBoundingClientRect();
                    px = (e.clientX - r.left) / r.width - 0.5;
                    py = (e.clientY - r.top) / r.height - 0.5;
                    if (frame === null) frame = requestAnimationFrame(apply);
                });

                /* Leaving the cover eases it back: zeroing the variables lets
                   the stylesheet's transform transition do the easing. */
                cover.addEventListener('pointerleave', function () {
                    if (frame !== null) {
                        cancelAnimationFrame(frame);
                        frame = null;
                    }
                    cover.style.setProperty('--pl-tilt-x', '0deg');
                    cover.style.setProperty('--pl-tilt-y', '0deg');
                    cover.style.setProperty('--pl-shadow-x', '0px');
                    cover.style.setProperty('--pl-shadow-y', '0px');
                    cover.style.setProperty('--pl-tilt-depth', '0');
                });
            });
    })();