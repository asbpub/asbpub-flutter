    // ==========================================================================
    // 26. Shelf Group Rotation
    // ==========================================================================
    if (window.matchMedia('(min-width: 769px)').matches) {
        document.querySelectorAll('.shelf-stage').forEach(stage => {
            const groups = stage.querySelectorAll('.shelf-group');
            if (groups.length < 2) return;
            let gi = 0;
            let timer = setInterval(() => {
                gi = (gi + 1) % groups.length;
                groups.forEach(g => g.classList.toggle('is-active', Number(g.dataset.index) === gi));
            }, 10000);
            stage.addEventListener('mouseenter', () => clearInterval(timer));
        });
    }
