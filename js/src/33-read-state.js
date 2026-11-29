// ==========================================================================
// 33. Finished
// ==========================================================================
// One press marks the work read. Pressing the mark again clears it, so a
// mistap is not permanent -- but nothing invites the reader to do it, and
// opening a work again never clears the mark by itself.

/* The SDK is loaded by a separate script, so anything that needs a session has
   to wait for it rather than assume it is there at parse time. */
const whenSupabaseReady = (run) => {
    let waited = 0;
    const step = () => {
        if (window.asbSupabase) {
            run();
            return;
        }
        waited += 150;
        if (waited < 20000) setTimeout(step, 150);
    };
    step();
};

const initReadState = () => {
    const wrap = document.getElementById('read-state');
    const btn = document.getElementById('mark-read-btn');
    const label = document.getElementById('mark-read-text');
    if (!wrap || !btn || !label) return;

    let completed = false;
    let busy = false;
    /* Bumped by every change the reader makes; a look-up that began before
       it answers too late and is dropped, so an old «no» never undoes a
       fresh «yes». */
    let version = 0;

    const paint = () => {
        btn.classList.toggle('is-done', completed);
        label.textContent = completed ? 'مطالعه کرده‌ام' : 'مطالعه کرده‌اید؟';
        btn.title = completed
            ? 'با لمس «مطالعه کرده‌ام» می‌توانید این اثر را از مطالعه‌شده‌های خود حذف کنید.'
            : 'با لمس «مطالعه کرده‌اید؟» این اثر را به مطالعه‌شده‌های خود اضافه کنید.';
    };

    const say = (msg) => {
        if (typeof window.asbToast === 'function') window.asbToast(msg);
    };

    btn.addEventListener('click', async () => {
        if (busy || typeof window.setWorkCompleted !== 'function') return;
        busy = true;
        const next = !completed;
        const ok = await window.setWorkCompleted(next);
        if (ok) {
            version += 1;
            completed = next;
            paint();
            say(next ? 'در مطالعه‌شده‌ها ثبت شد.' : 'از مطالعه‌شده‌ها حذف شد.');
            // The shelf sheet shows the same fact as «مطالعه‌شده‌ها».
            window.dispatchEvent(new CustomEvent('asb-read-state-changed', { detail: { completed: next, from: 'pill' } }));
            if (typeof window.refreshContinueRow === 'function') window.refreshContinueRow();
        } else {
            say('انجام نشد. دوباره تلاش کنید.');
        }
        busy = false;
    });

    const load = async () => {
        if (typeof window.isWorkCompleted !== 'function') return;
        const asked = version;
        let answer;
        try {
            answer = await window.isWorkCompleted();
        } catch (e) {
            answer = false;
        }
        if (asked !== version) return;
        completed = !!answer;
        paint();
    };

    paint();
    whenSupabaseReady(() => {
        load();
        try {
            window.asbSupabase.auth.onAuthStateChange(() => load());
        } catch (e) { }
    });

    // The shelf sheet files the same fact the pill shows: when it changes the
    // mark, it says the new answer, and the pill takes it as it is.
    window.addEventListener('asb-read-state-changed', (e) => {
        const d = e && e.detail;
        if (d && d.from === 'pill') return;
        if (d && typeof d.completed === 'boolean') {
            version += 1;
            completed = d.completed;
            paint();
            return;
        }
        load();
    });
};

initReadState();

// ==========================================================================
// 33b. Shelves
// ==========================================================================
// One sheet files this work: the three standing shelves, the shelves the
// reader named, and a new one made on the spot. Two of the standing shelves
// describe something the reader has already done -- a work is read, or being
// read -- so they are read out rather than switched on by hand.
const initShelfPicker = () => {
    const btn = document.getElementById('shelf-pick-btn');
    const btnText = document.getElementById('shelf-pick-text');
    const wantBtn = document.getElementById('want-btn');
    const overlay = document.getElementById('shelf-sheet-overlay');
    if (!btn || !btnText || !overlay) return;

    const panels = overlay.querySelectorAll('.lib-sheet-panel');
    const standingList = document.getElementById('shelf-standing');
    const customList = document.getElementById('shelf-custom');
    const newTrigger = document.getElementById('shelf-new-trigger');
    const newInput = document.getElementById('shelf-new-input');
    const createBtn = document.getElementById('shelf-create-btn');

    const SHELF_STORE_KEY = 'asb_library_shelves_v1';
    const slug = window.location.pathname.replace(/^\/|\/$/g, '').split('/').pop() || 'unknown';

    const tick = '<span class="lib-sheet-tick"><svg viewBox="0 0 24 24" width="14" height="14" fill="none" stroke="currentColor"'
        + ' stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">'
        + '<polyline points="20 6 9 17 4 12"></polyline></svg></span>';
    const esc = (s) => String(s).replace(/[&<>"']/g, (c) => ({
        '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;'
    }[c]));

    let busy = false;
    let version = 0;
    let returnFocus = null;
    let customShelves = [];
    let state = { saved: false, owned: false, percentage: 0, completed: false };

    const say = (msg) => {
        if (typeof window.asbToast === 'function') window.asbToast(msg);
    };

    /* The shelves belong to the account (01b-shelf-store); the browser copy
       answers first and the account's list replaces it in load(). */
    const readShelves = () => {
        if (window.asbShelfStore) return window.asbShelfStore.readLocal();
        try {
            const raw = localStorage.getItem(SHELF_STORE_KEY);
            const list = raw ? JSON.parse(raw) : [];
            return Array.isArray(list) ? list : [];
        } catch (e) {
            return [];
        }
    };

    const writeShelves = () => {
        if (window.asbShelfStore) { window.asbShelfStore.save(customShelves); return; }
        try { localStorage.setItem(SHELF_STORE_KEY, JSON.stringify(customShelves)); } catch (e) { /* private mode */ }
    };

    const inNamedShelf = () => customShelves.some(s => Array.isArray(s.slugs) && s.slugs.includes(slug));

    /* «می‌خواهم مطالعه کنم» is its own list (01b: want()). A work being read
       or already read has left it, the same rule the library's shelf uses.
       Until the library has carried the old "saved, not started" works into
       the list (seeded), such a work still counts, as it did before. */
    const wantList = () => (window.asbShelfStore && window.asbShelfStore.want) ? window.asbShelfStore.want() : null;
    const legacyWant = () => state.saved && !state.owned;
    const inWantList = () => { const w = wantList(); return !!(w && w.slugs.includes(slug)); };
    const wantedNow = () => {
        if (state.completed || state.percentage) return false;
        const w = wantList();
        return inWantList() || (!(w && w.seeded) && legacyWant());
    };

    const paintButton = () => {
        /* Three separate paths: «مطالعه کرده‌ام» is the read mark, «می‌خواهم
           مطالعه کنم» the list for later, and this button says «در قفسه‌های
           من» only when the work sits in a shelf the reader named. */
        const filed = inNamedShelf();
        btn.classList.toggle('is-saved', filed);
        btnText.textContent = filed ? 'در قفسه‌های من' : 'افزودن به قفسه';
        if (wantBtn) {
            const on = wantedNow();
            wantBtn.classList.toggle('is-on', on);
            wantBtn.setAttribute('aria-pressed', on ? 'true' : 'false');
        }
    };

    const standingRow = (id, title, on) => `
        <li><button type="button" class="lib-sheet-item${on ? ' is-on' : ''}" data-standing="${id}">
            ${tick}<span>${title}</span>
        </button></li>`;

    const render = () => {
        /* The sheet holds only the reader's own shelves, as Fidibo's does:
           reading fills «در حال مطالعه» and «مطالعه‌شده‌ها» by itself, and
           «می‌خواهم مطالعه کنم» has its own button on the page. */
        if (standingList) {
            standingList.innerHTML = '';
            standingList.hidden = true;
            const head = standingList.previousElementSibling;
            if (head && head.classList.contains('lib-sheet-label')) head.hidden = true;
        }

        if (customList) {
            customList.innerHTML = customShelves.length
                ? customShelves.map(s => `
                    <li><button type="button" class="lib-sheet-item${(s.slugs || []).includes(slug) ? ' is-on' : ''}"
                            data-shelf-toggle="${esc(s.id)}">${tick}<span>${esc(s.title)}</span></button></li>`
                ).join('')
                /* No shelf of the reader's own yet: an invitation instead
                   of an empty list (the owner's words). */
                : '<li class="shelf-empty"><strong class="shelf-empty-title">چه نامی روی اولین قفسه‌تان می‌گذارید؟</strong>'
                    + '<span class="shelf-empty-line">با قفسه می‌توانید کتاب‌هایتان را تمیز بچینید.</span></li>';
        }

        paintButton();
    };

    const ensureSaved = async () => {
        if (state.saved || state.owned) return true;
        if (!window.asbCloudSync || !window.asbCloudSync.setLibrarySaved) return false;
        const ok = await window.asbCloudSync.setLibrarySaved(slug, true);
        if (ok) state.saved = true;
        return ok;
    };

    const setSaved = async (shouldSave) => {
        if (!window.asbCloudSync || !window.asbCloudSync.setLibrarySaved) return false;
        const ok = await window.asbCloudSync.setLibrarySaved(slug, shouldSave);
        if (ok) state.saved = shouldSave;
        return ok;
    };

    const setCompleted = async (completed) => {
        if (typeof window.setWorkCompleted !== 'function') return false;
        const ok = await window.setWorkCompleted(completed);
        if (ok) {
            version += 1;
            state.completed = completed;
            // Clearing the mark clears the position with it, which is what
            // setWorkCompleted does to the row and to local storage.
            state.percentage = completed ? 100 : 0;
            window.dispatchEvent(new CustomEvent('asb-read-state-changed', { detail: { completed, from: 'sheet' } }));
            if (typeof window.refreshContinueRow === 'function') window.refreshContinueRow();
        }
        return ok;
    };

    const onStanding = async (id) => {
        if (id === 'read') {
            const ok = await setCompleted(!state.completed);
            if (!ok) { say('انجام نشد. دوباره تلاش کنید.'); return; }
            say(state.completed ? 'در مطالعه‌شده‌ها ثبت شد.' : 'از مطالعه‌شده‌ها حذف شد.');
            return;
        }

        if (id === 'want') {
            // A bought work is in the library for good, so its row cannot be
            // switched off here, and saying so is the truth rather than a failure.
            if (state.owned) { say('این اثر برای همیشه در کتابخانه‌ی شماست.'); return; }
            const ok = await setSaved(!state.saved);
            if (!ok) { say('انجام نشد. دوباره تلاش کنید.'); return; }
            say(state.saved ? 'به کتابخانه افزوده شد.' : 'از کتابخانه حذف شد.');
            return;
        }

        // «در حال مطالعه» is a reading position, not a folder: the only thing a
        // press can honestly do is take the mark off and put the work where the
        // reader will find it again. Progress is written by reading it.
        if (state.completed) await setCompleted(false);
        const ok = await ensureSaved();
        if (!ok) say('انجام نشد. دوباره تلاش کنید.');
    };

    /* One tap, no sheet. On: the work goes into the list (and into the
       library, so it is found there); a work marked read leaves the read
       mark, since wanting to read it again is the opposite of having read
       it. Off: out of the list; a work counted only by the old rule leaves
       the library, as unticking the old shelf row did. */
    let wantBusy = false;
    const onWant = async () => {
        if (wantBusy || !window.asbShelfStore || !window.asbShelfStore.setWant) return;
        wantBusy = true;
        try {
            /* The account's copy of the list first, so a stale browser copy
               never overwrites the reader's shelves when the list is saved. */
            const fresh = await window.asbShelfStore.pull().catch(() => null);
            if (fresh) customShelves = fresh;
            if (wantedNow()) {
                if (inWantList()) window.asbShelfStore.setWant(slug, false);
                else if (legacyWant() && !(await setSaved(false))) { say('انجام نشد. دوباره تلاش کنید.'); return; }
            } else {
                if (state.completed && !(await setCompleted(false))) { say('انجام نشد. دوباره تلاش کنید.'); return; }
                if (!(await ensureSaved())) { say('انجام نشد. دوباره تلاش کنید.'); return; }
                window.asbShelfStore.setWant(slug, true);
            }
        } finally {
            wantBusy = false;
            render();
        }
    };
    if (wantBtn) wantBtn.addEventListener('click', onWant);

    const onCustom = async (id) => {
        const shelf = customShelves.find(s => s.id === id);
        if (!shelf) return;
        shelf.slugs = shelf.slugs || [];
        const at = shelf.slugs.indexOf(slug);
        if (at === -1) {
            shelf.slugs.push(slug);
            // Filing a work in a named shelf also puts it in the library, so it
            // is never lost between the shelf and the bookcase.
            await ensureSaved();
        } else {
            shelf.slugs.splice(at, 1);
        }
        writeShelves();
        render();
    };

    const openSheet = (panelId, trigger) => {
        panels.forEach(p => { p.hidden = p.id !== panelId; });
        returnFocus = trigger && trigger.focus ? trigger : null;
        overlay.classList.add('is-open');
        overlay.setAttribute('aria-hidden', 'false');
        btn.setAttribute('aria-expanded', 'true');
        document.body.classList.add('asb-modal-lock');
    };

    const closeSheet = () => {
        if (!overlay.classList.contains('is-open')) return;
        overlay.classList.remove('is-open');
        overlay.setAttribute('aria-hidden', 'true');
        btn.setAttribute('aria-expanded', 'false');
        document.body.classList.remove('asb-modal-lock');
        if (returnFocus) returnFocus.focus();
        returnFocus = null;
    };

    btn.addEventListener('click', () => {
        customShelves = readShelves();
        render();
        openSheet('shelf-panel-pick', btn);
        load();
    });

    overlay.addEventListener('click', async (e) => {
        if (e.target === overlay) { closeSheet(); return; }

        const closer = e.target.closest('[data-shelf-close]');
        if (closer) { closeSheet(); return; }

        if (busy) return;
        const standing = e.target.closest('[data-standing]');
        const toggle = e.target.closest('[data-shelf-toggle]');
        if (!standing && !toggle) return;

        busy = true;
        if (standing) await onStanding(standing.getAttribute('data-standing'));
        else await onCustom(toggle.getAttribute('data-shelf-toggle'));
        render();
        busy = false;
    });

    document.addEventListener('keydown', (e) => {
        if (e.key === 'Escape') closeSheet();
    });

    if (newTrigger) {
        newTrigger.addEventListener('click', () => {
            panels.forEach(p => { p.hidden = p.id !== 'shelf-panel-new'; });
            if (!newInput) return;
            newInput.value = '';
            if (createBtn) createBtn.disabled = true;
            // The sheet is still travelling; a focused input mid-animation drags
            // the page with it.
            setTimeout(() => newInput.focus(), 260);
        });
    }

    if (newInput) {
        newInput.addEventListener('input', () => {
            if (createBtn) createBtn.disabled = newInput.value.trim().length === 0;
        });
        newInput.addEventListener('keydown', (e) => {
            if (e.key === 'Enter' && createBtn && !createBtn.disabled) createBtn.click();
        });
    }

    if (createBtn) {
        createBtn.addEventListener('click', async () => {
            const title = (newInput ? newInput.value : '').trim();
            if (!title) return;
            customShelves.push({
                id: `shelf-${Date.now()}`,
                title: title,
                slugs: [slug],
                createdAt: new Date().toISOString()
            });
            writeShelves();
            await ensureSaved();
            render();
            panels.forEach(p => { p.hidden = p.id !== 'shelf-panel-pick'; });
            say('قفسه ساخته شد و اثر در آن گذاشته شد.');
        });
    }

    const load = async () => {
        const asked = version;
        customShelves = readShelves();
        if (!window.asbSupabase) { render(); return; }
        const { data: { session } } = await window.asbSupabase.auth.getSession();
        if (!session) { render(); return; }
        try {
            if (window.asbShelfStore) {
                const list = await window.asbShelfStore.pull().catch(() => null);
                if (list) customShelves = list;
            }
            if (window.asbCloudSync && window.asbCloudSync.getLibraryState) {
                const lib = await window.asbCloudSync.getLibraryState(slug);
                if (lib) { state.saved = lib.saved; state.owned = lib.owned; }
            }
            const { data } = await window.asbSupabase.from('reading_progress')
                .select('percentage, is_completed')
                .eq('user_id', session.user.id)
                .eq('content_slug', slug)
                .limit(1);
            const row = Array.isArray(data) && data.length ? data[0] : null;
            // The reader changed the mark while this was on its way.
            if (asked !== version) { render(); return; }
            state.percentage = row ? Math.round(row.percentage || 0) : 0;
            state.completed = !!(row && row.is_completed);
        } catch (e) {
            console.error('Shelf State Error:', e);
        }
        render();
    };

    render();
    whenSupabaseReady(load);
    window.addEventListener('asb-read-state-changed', (e) => {
        const d = e && e.detail;
        if (d && d.from === 'sheet') return;
        if (d && typeof d.completed === 'boolean') {
            version += 1;
            state.completed = d.completed;
            state.percentage = d.completed ? 100 : 0;
            /* Read now: it leaves «می‌خواهم مطالعه کنم». */
            if (d.completed && inWantList()) window.asbShelfStore.setWant(slug, false);
            render();
            return;
        }
        load();
    });
};

initShelfPicker();
