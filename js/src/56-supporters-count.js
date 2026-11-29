// ==========================================================================
// 56. The supporters count on the home page, kept current
// --------------------------------------------------------------------------
// The number is everyone who supported the press through Daramet plus
// everyone who supported a work through the site's own gateway.
//
// First the worker is asked (/api/supporters): it reads Daramet's own count
// through Daramet's API and the gateway's from the database. If the worker
// cannot say what Daramet holds (no token yet, or Daramet does not answer),
// the page falls back to the Daramet number written into it at build time
// plus the database's gateway count (tip_supporter_count: one number,
// nothing else). Either way it only ever raises the number shown.
// ==========================================================================
(() => {
    const el = document.querySelector('[data-supporters-base]');
    if (!el) return;
    const base = Number(el.getAttribute('data-supporters-base')) || 0;
    const fa = (n) => String(n).replace(/\d/g, (d) => '۰۱۲۳۴۵۶۷۸۹'[d]);

    const show = (total) => {
        const shown = Number(el.getAttribute('data-supporters')) || 0;
        if (!(total > shown)) return;
        el.textContent = fa(total);
        el.setAttribute('data-supporters', String(total));
    };

    let tries = 0;
    const fromDatabase = async () => {
        const sb = window.asbSupabase;
        if (!sb || typeof sb.rpc !== 'function') {
            if (++tries < 4) setTimeout(fromDatabase, 3000);
            return;
        }
        try {
            const { data, error } = await sb.rpc('tip_supporter_count');
            if (error || typeof data !== 'number') return;
            show(base + Math.max(0, data));
        } catch (e) { /* the built number stays */ }
    };

    const ask = async () => {
        try {
            const res = await fetch('/api/supporters', { cache: 'no-store' });
            if (res.ok) {
                const { daramet, gateway } = await res.json();
                if (typeof daramet === 'number') {
                    show(daramet + (typeof gateway === 'number' ? gateway : 0));
                    return;
                }
            }
        } catch (e) { /* fall back below */ }
        fromDatabase();
    };

    if ('requestIdleCallback' in window) window.requestIdleCallback(ask, { timeout: 4000 });
    else setTimeout(ask, 2500);
})();
