    // ==========================================================================
    // 39. Contact Form
    // ==========================================================================
    (() => {
        const form = document.getElementById('contact-form');
        if (!form) return;
        const accountEl = document.getElementById('contact-account');
        const submitBtn = form.querySelector('button[type="submit"]');
        const defaultBtnText = submitBtn ? submitBtn.innerText : '';

        /* The site speaks in its own strip at the foot of the screen, not in the
           browser's grey box -- which on a Persian page came up in English. */
        const notify = (msg) => {
            if (typeof window.asbToast === 'function') window.asbToast(msg);
            else alert(msg);
        };

        /* Same reason the donation box has it: with the browser left in charge,
           an empty field was answered in the phone's language, not ours. */
        form.noValidate = true;

        const fields = ['name', 'subject', 'message'].map(id => document.getElementById(id)).filter(Boolean);

        let waitingAfterSignIn = false;

        const readSession = () => {
            if (!window.asbSupabase) return Promise.resolve(null);
            return window.asbSupabase.auth.getSession()
                .then(({ data }) => (data && data.session) || null)
                .catch(() => null);
        };

        const paintAccount = (session) => {
            if (!accountEl) return;
            accountEl.value = (session && session.user && session.user.email) || '';
        };

        const send = async (session) => {
            if (submitBtn) {
                submitBtn.disabled = true;
                submitBtn.innerText = 'در حال ارسال...';
            }
            const payload = {
                name: (document.getElementById('name') || {}).value || '',
                subject: (document.getElementById('subject') || {}).value || '',
                message: (document.getElementById('message') || {}).value || ''
            };
            try {
                const res = await fetch('/api/contact', {
                    method: 'POST',
                    headers: {
                        'Content-Type': 'application/json',
                        'Authorization': `Bearer ${session.access_token}`
                    },
                    body: JSON.stringify(payload)
                });
                const data = await res.json().catch(() => ({}));
                if (res.ok) {
                    form.reset();
                    paintAccount(session);
                    notify('ایمیل شما ارسال شد.');
                } else {
                    /* Whatever the server's own reason is, in its own words. */
                    notify(data.error || 'پیام ارسال نشد.');
                }
            } catch (e) {
                notify('ارتباط با سرور برقرار نشد.');
            } finally {
                if (submitBtn) {
                    submitBtn.disabled = false;
                    submitBtn.innerText = defaultBtnText;
                }
            }
        };

        form.addEventListener('submit', (e) => {
            e.preventDefault();
            const empty = fields.find(f => !(f.value || '').trim());
            if (empty) {
                notify('لطفاً این بخش را پُر کنید.');
                empty.focus();
                return;
            }
            readSession().then((session) => {
                if (session) { send(session); return; }
                /* The door the comment box uses, with the box's own words: the
                   modal says what to do, so nothing is added above it, and the
                   message goes out by itself the moment they are back. */
                waitingAfterSignIn = true;
                if (typeof window.asbOpenLoginModal === 'function') {
                    window.asbOpenLoginModal();
                }
            });
        });

        const watchAuth = () => {
            if (!window.asbSupabase) {
                /* The client is built a few lines into the same pass over the
                   bundle; on a slow load it is not there yet when this runs. */
                if ((watchAuth.attempts = (watchAuth.attempts || 0) + 1) < 60) {
                    setTimeout(watchAuth, 100);
                }
                return;
            }
            readSession().then(paintAccount);
            try {
                window.asbSupabase.auth.onAuthStateChange((event, session) => {
                    paintAccount(session);
                    if (event === 'SIGNED_IN' && waitingAfterSignIn && session) {
                        waitingAfterSignIn = false;
                        send(session);
                    }
                });
            } catch (e) { }
        };

        watchAuth();
    })();
