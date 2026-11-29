    // ==========================================================================
    // 15. Carousel Drag-to-Scroll & Navigation
    // ==========================================================================
    const carousels = document.querySelectorAll('.carousel-container');

    carousels.forEach(carousel => {
        let isDown = false;
        let isDragging = false;
        let startX;
        let scrollLeft;

        // Drag-to-scroll implementation
        carousel.addEventListener('mousedown', (e) => {
            isDown = true;
            isDragging = false;
            carousel.classList.add('dragging');
            startX = e.pageX - carousel.offsetLeft;
            scrollLeft = carousel.scrollLeft;
            carousel.style.scrollSnapType = 'none';
        });

        carousel.addEventListener('mouseleave', () => {
            isDown = false;
            carousel.classList.remove('dragging');
            carousel.style.scrollSnapType = '';
        });

        carousel.addEventListener('mouseup', () => {
            isDown = false;
            carousel.classList.remove('dragging');
            carousel.style.scrollSnapType = '';
            setTimeout(() => { isDragging = false; }, 50);
        });

        carousel.addEventListener('mousemove', (e) => {
            if (!isDown) return;

            const x = e.pageX - carousel.offsetLeft;
            const walk = (x - startX) * 1.5;

            if (Math.abs(walk) > 5) {
                isDragging = true;
                e.preventDefault();
                carousel.scrollLeft = scrollLeft - walk;
            }
        });

        // Prevent link navigation during drag
        const links = carousel.querySelectorAll('a');
        links.forEach(link => {
            link.addEventListener('click', (e) => {
                if (isDragging) {
                    e.preventDefault();
                }
            });
        });

        // Arrow navigation. The buttons live in the wrapper right around the
        // carousel; '.section' was looked up here before and never existed, so
        // the arrows were dead.
        const wrap = carousel.closest('.shelf-body, .carousel-wrap, .section') || carousel.parentElement;
        const nextBtn = wrap && wrap.querySelector('.next-arrow');
        const prevBtn = wrap && wrap.querySelector('.prev-arrow');

        if (nextBtn || prevBtn) {
            // Scroll by roughly one screenful of the row, never less than one card.
            const step = () => Math.max(240, Math.round(carousel.clientWidth * 0.8));

            // In RTL, scrollLeft runs negative, so 'next' means a negative delta.
            const isRtl = getComputedStyle(carousel).direction === 'rtl';
            const dir = isRtl ? -1 : 1;

            if (nextBtn) {
                nextBtn.addEventListener('click', () => {
                    carousel.scrollBy({ left: dir * step(), behavior: 'smooth' });
                });
            }
            if (prevBtn) {
                prevBtn.addEventListener('click', () => {
                    carousel.scrollBy({ left: -dir * step(), behavior: 'smooth' });
                });
            }

            // A row that fits on screen has nothing to scroll to: hide the arrows
            // instead of offering a control that does nothing.
            // The arrows are on screen the whole time now, so each one also has
            // to say when it is spent. scrollLeft is negative in a right-to-left
            // row, which is why the two ends are read through Math.abs.
            const syncArrows = () => {
                const overflows = carousel.scrollWidth - carousel.clientWidth > 4;
                if (nextBtn) nextBtn.hidden = !overflows;
                if (prevBtn) prevBtn.hidden = !overflows;
                if (!overflows) return;

                const pos = Math.abs(carousel.scrollLeft);
                const max = carousel.scrollWidth - carousel.clientWidth;
                const atStart = pos <= 4;
                const atEnd = pos >= max - 4;
                if (nextBtn) nextBtn.classList.toggle('is-spent', atEnd);
                if (prevBtn) prevBtn.classList.toggle('is-spent', atStart);
            };
            syncArrows();
            carousel.addEventListener('scroll', syncArrows, { passive: true });
            window.addEventListener('resize', syncArrows, { passive: true });
            if ('ResizeObserver' in window) {
                new ResizeObserver(syncArrows).observe(carousel);
            }
        }
    });
