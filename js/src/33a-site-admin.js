// ==========================================================================
// 33a. Site admin
// ==========================================================================
// One question, asked once per visit: does this account belong to the
// site-wide administrators? The Worker holds the answer -- the table is
// closed to every client key -- and this module only carries the yes/no to
// the page. Nothing here guards a door: the Worker checks again behind the
// paywall and the gift mint, so a stale yes can only misplace a button,
// never open one.
//
// The answer is kept in memory, not localStorage. An administrator who is
// removed should lose the decoration on the next page, and a cached yes on
// a shared machine would outlive the session that earned it.

(() => {
    const ENDPOINT = '/api/site/admin';
    const POLL_MS = 120;
    const WAIT_MS = 10000;
    const RETRY_MS = 1500;
    const REASK_MS = 60000;

    let allowed = false;
    let decided = false;
    let heldEmail = '';
    let heldToken = '';
    let askedAt = 0;
    let running = null;
    let resolveReady = null;
    const ready = new Promise((resolve) => { resolveReady = resolve; });

    const announce = (value) => {
        const next = value === true;
        const changed = allowed !== next;
        allowed = next;
        if (!decided) {
            decided = true;
            resolveReady(next);
        }
        if (changed) {
            document.dispatchEvent(new CustomEvent('asb:site-admin', {
                detail: { isAdmin: next }
            }));
        }
    };

    /* `true` and `false` are answers; `null` is a question that did not
       reach the Worker. The two are kept apart because a minute of bad
       network is not the same fact as a row that is not in the table. */
    const askWorker = async (session) => {
        const token = String((session && session.access_token) || '');
        if (!token) return false;
        try {
            const res = await fetch(ENDPOINT, {
                headers: { 'Authorization': `Bearer ${token}` },
                cache: 'no-store'
            });
            if (res.status === 401) return false;
            if (!res.ok) return null;
            const answer = await res.json().catch(() => null);
            return !!(answer && answer.isAdmin === true);
        } catch (e) {
            return null;
        }
    };

    const decide = async (session, force) => {
        const user = session && session.user;
        const email = String((user && user.email) || '').trim().toLowerCase();
        const token = String((session && session.access_token) || '');
        if (!email || !token) {
            heldEmail = '';
            heldToken = '';
            announce(false);
            return false;
        }
        if (!force && email === heldEmail && token === heldToken
            && Date.now() - askedAt < REASK_MS) {
            return allowed;
        }
        let answer = await askWorker(session);
        if (answer === null) {
            await new Promise((resolve) => setTimeout(resolve, RETRY_MS));
            answer = await askWorker(session);
        }
        /* Two failures in a row are not a verdict. Keep the last answer
           rather than undress an administrator's page over a bad minute. */
        if (answer === null) return allowed;
        heldEmail = email;
        heldToken = token;
        askedAt = Date.now();
        announce(answer);
        return answer;
    };

    /* 15 builds the client after the Supabase library arrives, which can be
       a second after this file runs. The ceiling keeps a page whose library
       never arrives from holding its own decoration hostage forever. */
    const clientReady = async () => {
        const started = Date.now();
        while (!window.asbSupabase) {
            if (Date.now() - started > WAIT_MS) return null;
            await new Promise((resolve) => setTimeout(resolve, POLL_MS));
        }
        return window.asbSupabase;
    };

    const start = async () => {
        const client = await clientReady();
        if (!client) {
            announce(false);
            return;
        }
        let session = null;
        try {
            const { data } = await client.auth.getSession();
            session = (data && data.session) || null;
        } catch (e) {
            announce(false);
            return;
        }
        await decide(session, true);
        try {
            client.auth.onAuthStateChange((event, nextSession) => {
                /* A renewal carries a new bearer but the same person; the
                   table did not move with it. */
                if (event === 'TOKEN_REFRESHED') return;
                decide(nextSession, false).catch(() => { });
            });
        } catch (e) { /* the page still has its first answer */ }
    };

    const refresh = () => {
        if (running) return running;
        running = (async () => {
            const client = await clientReady();
            if (!client) {
                announce(false);
                return false;
            }
            let session = null;
            try {
                const { data } = await client.auth.getSession();
                session = (data && data.session) || null;
            } catch (e) {
                return allowed;
            }
            return decide(session, true);
        })().finally(() => { running = null; });
        return running;
    };

    window.asbAdmin = {
        ready,
        get isAdmin() { return allowed === true; },
        refresh
    };

    start();
})();
