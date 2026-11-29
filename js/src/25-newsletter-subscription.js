    // ==========================================================================
    // 23. Newsletter Subscription
    // ==========================================================================
    const newsletterForm = document.getElementById('newsletter-form');
    if (newsletterForm) {
        const emailInput = document.getElementById('newsletter-email');
        const submitBtn = document.getElementById('newsletter-submit');
        const statusBox = document.getElementById('newsletter-status');

        const setStatus = (msg, ok) => {
            if (!statusBox) return;
            statusBox.innerText = msg;
            statusBox.classList.toggle('is-ok', ok);
            statusBox.classList.toggle('is-error', !ok);
        };

        /* Same reason as the sign-in form: without this the browser shows its
           own validation bubble, in the phone's language, on a Persian page.
           And an empty box used to return in silence, which reads as broken. */
        newsletterForm.noValidate = true;
        const looksLikeNewsletterEmail = (value) => /^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/.test(value);

        newsletterForm.addEventListener('submit', async (e) => {
            e.preventDefault();
            const email = (emailInput.value || '').trim();
            if (!email) {
                setStatus('نشانی ایمیلتان را وارد کنید.', false);
                emailInput.focus();
                return;
            }
            if (!looksLikeNewsletterEmail(email)) {
                setStatus('این نشانی ایمیل درست به نظر نمی‌رسد.', false);
                emailInput.focus();
                return;
            }

            submitBtn.disabled = true;
            const originalText = submitBtn.innerText;
            submitBtn.innerText = 'در حال ثبت…';
            setStatus('', true);

            try {
                const response = await fetch('/api/newsletter', {
                    method: 'POST',
                    headers: { 'Content-Type': 'application/json' },
                    body: JSON.stringify({ email })
                });
                const data = await response.json();

                if (response.ok && data.success) {
                    setStatus(data.message || 'شما عضو خبرنامه‌ی اسب شدید. سپاسگزاریم.', true);
                    emailInput.value = '';
                } else {
                    setStatus(data.error || 'خطا در ثبت عضویت.', false);
                }
            } catch (err) {
                setStatus('ارتباط با سرور برقرار نشد.', false);
            } finally {
                submitBtn.disabled = false;
                submitBtn.innerText = originalText;
            }
        });
    }
