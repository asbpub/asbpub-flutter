    // ==========================================================================
    // 21. Home Hero Carousel
    // ==========================================================================
    const heroCarousel = document.querySelector('.hero-carousel');
    if (heroCarousel) {
        const slides = heroCarousel.querySelectorAll('.hero-slide');
        const dots = heroCarousel.querySelectorAll('.hero-dot');
        const heroPrev = heroCarousel.querySelector('.hero-nav--prev');
        const heroNext = heroCarousel.querySelector('.hero-nav--next');

        if (slides.length > 1) {
            let heroIndex = 0;
            let heroTimer = null;
            const noMotion = window.matchMedia('(prefers-reduced-motion: reduce)').matches;

            const showSlide = (i) => {
                const prevIndex = heroIndex;
                heroIndex = (i + slides.length) % slides.length;
                if (prevIndex === heroIndex) return;

                slides.forEach(s => s.classList.remove('leaving'));
                slides[prevIndex].classList.add('leaving');

                slides.forEach((s, n) => s.classList.toggle('active', n === heroIndex));
                dots.forEach((d, n) => {
                    d.classList.toggle('active', n === heroIndex);
                    d.setAttribute('aria-current', n === heroIndex ? 'true' : 'false');
                });
            };

            slides.forEach(slide => {
                slide.addEventListener('transitionend', (e) => {
                    if (e.propertyName === 'transform' && slide.classList.contains('leaving')) {
                        slide.classList.remove('leaving');
                    }
                });
            });

            const startHero = () => {
                clearInterval(heroTimer);
                if (noMotion) return;
                heroTimer = setInterval(() => showSlide(heroIndex + 1), 7000);
            };

            dots.forEach(dot => {
                dot.addEventListener('click', () => {
                    showSlide(parseInt(dot.getAttribute('data-index'), 10));
                    startHero();
                });
            });

            if (heroPrev) {
                heroPrev.addEventListener('click', () => {
                    showSlide(heroIndex - 1);
                    startHero();
                });
            }
            if (heroNext) {
                heroNext.addEventListener('click', () => {
                    showSlide(heroIndex + 1);
                    startHero();
                });
            }

            let touchStartX = 0;
            let touchEndX = 0;
            heroCarousel.addEventListener('touchstart', (e) => {
                touchStartX = e.changedTouches[0].screenX;
            }, { passive: true });
            heroCarousel.addEventListener('touchend', (e) => {
                touchEndX = e.changedTouches[0].screenX;
                const diffX = touchStartX - touchEndX;
                if (Math.abs(diffX) > 40) {
                    if (diffX > 0) {
                        showSlide(heroIndex - 1);
                    } else {
                        showSlide(heroIndex + 1);
                    }
                    startHero();
                }
            }, { passive: true });

            heroCarousel.addEventListener('mouseenter', () => clearInterval(heroTimer));
            heroCarousel.addEventListener('mouseleave', startHero);
            heroCarousel.addEventListener('focusin', () => clearInterval(heroTimer));
            heroCarousel.addEventListener('focusout', startHero);

            startHero();
        } else {
            if (heroPrev) heroPrev.hidden = true;
            if (heroNext) heroNext.hidden = true;
        }
    }
