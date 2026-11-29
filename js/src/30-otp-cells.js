    // ==========================================================================
    // 28. OTP Code Field — one real input over six visual boxes
    // --------------------------------------------------------------------------
    // Six separate inputs were fragile on iOS: an autofill drop landed in one
    // box and the per-box maxlength clamp threw the other five digits away
    // before any script ran. Here a single real input carries the whole code
    // (autocomplete="one-time-code", maxlength = the code length) and six boxes
    // only draw it. Paste, SMS autofill and backspace are the browser's own; the
    // script never moves focus between boxes.
    // ==========================================================================
    const otpGrid = document.getElementById('otp-grid');
    if (otpGrid) {
        const input = document.getElementById('auth-otp-input');
        const boxes = Array.from(otpGrid.querySelectorAll('.otp-box'));
        const otpFormEl = document.getElementById('otp-verify-form');

        // Accept Persian and Arabic-Indic digits, keep only digits, and normalise
        // to ASCII so the value posted to Supabase is always 0-9.
        const toEn = (s) => String(s || '')
            .replace(/[\u06F0-\u06F9]/g, d => String(d.charCodeAt(0) - 0x06F0))
            .replace(/[\u0660-\u0669]/g, d => String(d.charCodeAt(0) - 0x0660))
            .replace(/\D/g, '');

        /* The code length is data, not a fixed number of boxes. Email keeps the
           default; the phone path sets data-otp-length before showing the step. */
        const expectedLength = () => {
            const value = Number(otpGrid.dataset ? otpGrid.dataset.otpLength : 0);
            if (!Number.isFinite(value) || value < 1) return boxes.length || 6;
            return Math.floor(value);
        };

        const clean = (s) => toEn(s).slice(0, expectedLength());

        let focused = false;

        const paint = () => {
            const value = input ? input.value : '';
            const expected = expectedLength();
            const activeIndex = focused && value.length < expected ? value.length : -1;
            boxes.forEach((box, i) => {
                const digit = value[i] || '';
                box.textContent = digit;
                box.classList.toggle('is-filled', digit !== '');
                box.classList.toggle('is-active', i === activeIndex);
            });
        };

        const applyLength = () => {
            if (input) input.setAttribute('maxlength', String(expectedLength()));
        };

        // Submitting the moment the last digit lands removes a pointless tap.
        const maybeAutoSubmit = (code) => {
            if (code.length !== expectedLength() || !otpFormEl) return;
            if (otpFormEl.dataset.autoSubmitting === '1') return;
            otpFormEl.dataset.autoSubmitting = '1';
            if (typeof otpFormEl.requestSubmit === 'function') {
                otpFormEl.requestSubmit();
            } else {
                otpFormEl.dispatchEvent(new Event('submit', { cancelable: true, bubbles: true }));
            }
            setTimeout(() => { delete otpFormEl.dataset.autoSubmitting; }, 1200);
        };

        if (input) {
            input.addEventListener('focus', () => { focused = true; paint(); });
            input.addEventListener('blur', () => { focused = false; paint(); });

            input.addEventListener('input', () => {
                applyLength();
                const code = clean(input.value);
                if (input.value !== code) input.value = code;
                paint();
                otpGrid.dispatchEvent(new Event('otp:changed'));
                maybeAutoSubmit(code);
            });
        }

        /* The submit path re-reads the field through this event: normalise what
           is there (a programmatic write, or an autofill that fired no input
           event) and repaint, without submitting a second time. */
        otpGrid.addEventListener('otp:sync', () => {
            applyLength();
            if (input) {
                const code = clean(input.value);
                if (input.value !== code) input.value = code;
            }
            paint();
        });

        // Clearing when the modal reopens avoids a stale half-typed code.
        otpGrid.addEventListener('otp:clear', () => {
            applyLength();
            if (input) input.value = '';
            paint();
            otpGrid.dispatchEvent(new Event('otp:changed'));
            // Only grab focus when the grid is actually on screen, so closing the
            // modal does not yank the page around.
            if (input && otpGrid.offsetParent !== null) {
                setTimeout(() => input.focus(), 60);
            }
        });

        applyLength();
        paint();
    }