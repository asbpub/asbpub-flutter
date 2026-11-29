// ==========================================================================
// 20. Continue Reading Row (home page)
// ==========================================================================
const initContinueRow = () => {
    const row = document.getElementById('continue-row');
    const grid = document.getElementById('continue-grid');
    if (!row || !grid) return;

    const CARDS = 3;

    const buildCard = (book, percentage, sample) => {
        const pct = Math.max(1, Math.min(99, Math.round(percentage)));
        const cover = book.cover || '';
        const title = escapeHTML(book.title || 'بدون عنوان');
        const author = escapeHTML(book.author || '');
        const faPct = toPersianDigits(pct);

        return `
                <a class="continue-card" href="${book.url}#reader" aria-label="ادامه‌ی مطالعه ${title}">
                    <div class="continue-cover">
                        ${cover ? `<img src="${cover}" alt="" loading="lazy">` : ''}
                    </div>
                    <div class="continue-info">
                        <h3 class="continue-book-title">${title}</h3>
                        ${author ? `<p class="continue-book-author">${author}</p>` : ''}
                        ${sample ? '<span class="continue-pct">نمونه</span>' : `<div class="continue-bar" role="progressbar" aria-valuenow="${pct}"
                             aria-valuemin="0" aria-valuemax="100" aria-label="پیشرفت مطالعه">
                            <span class="continue-bar-fill" style="inline-size:${pct}%"></span>
                        </div>
                        <span class="continue-pct">${faPct}٪ مطالعه کرده‌اید</span>`}
                    </div>
                </a>`;
    };

    window.refreshContinueRow = async () => {
        if (!window.asbSupabase) return;

        let session = null;
        try {
            const result = await window.asbSupabase.auth.getSession();
            session = result.data.session;
        } catch (e) {
            return;
        }
        if (!session) {
            row.hidden = true;
            grid.innerHTML = '';
            return;
        }

        try {
            const { data } = await window.asbSupabase
                .from('reading_progress')
                .select('content_slug, chunk_key, percentage, updated_at, is_completed')
                .eq('user_id', session.user.id)
                .order('updated_at', { ascending: false })
                .limit(30);

            if (!data || data.length === 0) {
                row.hidden = true;
                return;
            }

            const basePath = window.ASB_BASE_PATH || '/';
            const res = await fetch(`${basePath}data/books.json`);
            const books = await res.json();

            // Only works that are genuinely mid-read belong here: started,
            // not finished, and with a reader to return to.
            const picks = [];
            for (const entry of data) {
                if (picks.length >= CARDS) break;
                const book = books.find(b => b.slug === entry.content_slug);
                if (!book || !book.is_reader_enabled) continue;
                // A finished work is finished. It belongs on the shelf, not
                // in a row that asks the reader to carry on with it.
                /* Percentage is the truth about "in progress"; is_completed
is the truth about "read at least once", and the two are
not the same question. A reader who opens a finished work
again and gets to a fifth of it is mid-read, and the row
should say so. Pressing «خواندمش» writes 100, and pressing
it again writes 0, so both land outside this window. */
                if (!(entry.percentage > 0 && entry.percentage < 95)) continue;
                picks.push({ book, percentage: entry.percentage, sample: entry.chunk_key === 'sample' });
            }

            if (picks.length === 0) {
                row.hidden = true;
                return;
            }

            grid.innerHTML = picks.map(p => buildCard(p.book, p.percentage, p.sample)).join('');
            row.hidden = false;
        } catch (e) {
            row.hidden = true;
        }
    };

    // The Supabase client is built asynchronously, after its script has
    // loaded, so it is almost never ready at DOMContentLoaded. Wait for it
    // instead of giving up, and refresh again whenever the session changes
    // so the row appears the moment a reader signs in.
    let waited = 0;
    const startWhenReady = () => {
        if (!window.asbSupabase) {
            waited += 150;
            if (waited < 20000) setTimeout(startWhenReady, 150);
            return;
        }
        window.refreshContinueRow();
        try {
            window.asbSupabase.auth.onAuthStateChange(() => {
                window.refreshContinueRow();
            });
        } catch (e) { }
    };
    startWhenReady();
};

initContinueRow();
