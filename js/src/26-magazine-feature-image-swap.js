    // ==========================================================================
    // 24. Magazine Feature Image Swap
    // ==========================================================================
    document.querySelectorAll('.mag-feature').forEach(magFeature => {
        const imgs = magFeature.querySelectorAll('.mag-feature-img');
        const items = magFeature.querySelectorAll('.mag-feature-item');
        const activate = (i) => {
            imgs.forEach(el => el.classList.toggle('is-active', el.dataset.index === String(i)));
            items.forEach(el => el.classList.toggle('is-active', el.dataset.index === String(i)));
        };
        items.forEach(item => {
            item.addEventListener('mouseenter', () => activate(item.dataset.index));
            item.addEventListener('focus', () => activate(item.dataset.index));
        });

        if (window.matchMedia('(max-width: 860px)').matches && items.length > 1) {
            let magIndex = 0;
            setInterval(() => {
                magIndex = (magIndex + 1) % items.length;
                activate(magIndex);
            }, 4500);
        }
    });
