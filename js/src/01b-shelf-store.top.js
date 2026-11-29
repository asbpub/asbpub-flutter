// ==========================================================================
// 01b. The reader's own shelves, kept with the account
// ==========================================================================
// A shelf the reader makes belongs to the account, not to one browser. The
// list lives in one row of public.library_shelves (migration 48); the
// browser keeps a copy so the shelves paint at once and survive a dead line.
//
// The rule between the two copies is simple on purpose:
//   - once the account has a row, the row wins and the browser copy follows;
//   - an account with no row yet takes the browser's shelves as its first row,
//     so shelves made before this change are carried over, not lost.
// Until the migration is run the cloud call fails and the shelves stay in the
// browser, exactly as before.
//
// «می‌خواهم مطالعه کنم» travels in the same row as one reserved entry
// (id WANT_ID). It is a path of its own on the work page -- one tap, beside
// «مطالعه کرده‌ام» and «افزودن به قفسه» -- so it must not be inferred from
// "in the library and not started" (a work filed in a named shelf is in the
// library too). readLocal()/pull() never hand the entry out with the reader's
// shelves, and save() never loses it, so every shelf list on the site is
// unchanged; want()/setWant() read and write it.

window.asbShelfStore = (() => {
    const KEY = 'asb_library_shelves_v1';
    const WANT_ID = '__want';

    const clean = (list) => (Array.isArray(list) ? list : [])
        .filter(s => s && typeof s.id === 'string' && typeof s.title === 'string')
        .map(s => {
            const out = {
                id: s.id,
                title: s.title.slice(0, 60),
                slugs: Array.isArray(s.slugs) ? s.slugs.filter(x => typeof x === 'string') : [],
                createdAt: s.createdAt || ''
            };
            // The want list remembers whether the library has carried the
            // old "saved, not started" works into it (see the library page).
            if (s.id === WANT_ID && s.seeded) out.seeded = true;
            return out;
        });

    const readAll = () => {
        try { return clean(JSON.parse(localStorage.getItem(KEY) || '[]')); } catch (e) { return []; }
    };
    const shelvesOf = (all) => all.filter(s => s.id !== WANT_ID);
    const wantOf = (all) => all.find(s => s.id === WANT_ID) || null;

    const readLocal = () => shelvesOf(readAll());

    const writeAll = (list) => {
        try { localStorage.setItem(KEY, JSON.stringify(clean(list))); } catch (e) { /* private mode */ }
    };

    const session = async () => {
        if (!window.asbSupabase) return null;
        try {
            const { data } = await window.asbSupabase.auth.getSession();
            return data && data.session ? data.session : null;
        } catch (e) { return null; }
    };

    const push = async (list) => {
        const s = await session();
        if (!s) return false;
        const { error } = await window.asbSupabase.from('library_shelves').upsert({
            user_id: s.user.id,
            shelves: clean(list),
            updated_at: new Date().toISOString()
        }, { onConflict: 'user_id' });
        return !error;
    };

    /* The account's shelves, or null when there is no account or no answer
       (the caller then keeps what it already shows). */
    const pull = async () => {
        const s = await session();
        if (!s) return null;
        const { data, error } = await window.asbSupabase
            .from('library_shelves').select('shelves').eq('user_id', s.user.id).limit(1);
        if (error || !Array.isArray(data)) return null;
        if (data.length) {
            const all = clean(data[0].shelves);
            writeAll(all);
            return shelvesOf(all);
        }
        const local = readAll();
        if (local.length) await push(local);
        return shelvesOf(local);
    };

    const commit = (all) => {
        writeAll(all);
        push(all).catch(() => { /* the browser copy still holds it */ });
    };

    /* The reader's shelves only; the want entry already stored rides along. */
    const save = (list) => {
        const want = wantOf(readAll());
        commit(want ? [...shelvesOf(clean(list)), want] : shelvesOf(clean(list)));
    };

    /* { slugs, seeded } or null when the reader has never used the list. */
    const want = () => {
        const w = wantOf(readAll());
        return w ? { slugs: w.slugs.slice(), seeded: !!w.seeded } : null;
    };

    const setWant = (slug, on, opts) => {
        const all = readAll();
        let w = wantOf(all);
        if (!w) {
            w = { id: WANT_ID, title: 'آن‌چه می‌خواهم مطالعه کنم', slugs: [], createdAt: new Date().toISOString() };
            all.push(w);
        }
        const list = Array.isArray(slug) ? slug : [slug];
        list.forEach((x) => {
            const at = w.slugs.indexOf(x);
            if (on && at === -1) w.slugs.push(x);
            if (!on && at !== -1) w.slugs.splice(at, 1);
        });
        if (opts && opts.seeded) w.seeded = true;
        commit(all);
    };

    return { readLocal, pull, save, want, setWant };
})();
