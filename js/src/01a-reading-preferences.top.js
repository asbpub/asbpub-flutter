// ==========================================================================
// 01a. Reading preferences (applied before anything paints)
// ==========================================================================
// The reader owns three settings: font family, font size, and line spacing.
// They are chosen inside the reader and nowhere else, and they are meant to
// stay chosen -- open the next work and it opens the way the last one was
// left. That is what this file is for.
//
// localStorage is the source of truth for what is on screen. The row in
// user_settings is a copy, written after a change and read once at sign-in,
// so the same three settings follow the reader to another device. That order
// matters: the page must never wait on the network before it can lay out
// text, and it must keep working when the table is unreachable.
//
// This file runs outside the DOMContentLoaded handler so the custom property
// is in place before the first paint, which is what stops the flash of text
// at the wrong spacing.
//
// Nothing here touches the site theme. Day and night belong to the header
// toggle alone.

(() => {
    'use strict';

    const KEY_FONT = 'asb_reading_font';
    const KEY_SIZE = 'asb_font_size';
    const KEY_LEADING = 'asb_line_height';

    const FONT_FAMILY_MAP = {
        vazirmatn: "'Vazirmatn', var(--font-primary)",
        arad: "'Arad', var(--font-primary)",
        lotus: "'Lotus', var(--font-primary)",
        nazanin: "'Nazanin', var(--font-primary)"
    };

    // Line spacing is stored as a multiplier of whatever leading the current
    // font family already uses, not as an absolute number. Four steps, tight
    // to loose, with the middle one being the face's own leading.
    const LEADING_STEPS = [0.9, 1, 1.12, 1.26];
    const DEFAULT_LEADING = 1;

    const clampSize = (n) => Math.min(1.8, Math.max(0.9, Math.round(n * 100) / 100));

    // Snap to the nearest step rather than trusting the number. A value that
    // came from another device, or from an older build, then still lands on a
    // button the reader can see is selected.
    const snapLeading = (n) => {
        if (!Number.isFinite(n)) return DEFAULT_LEADING;
        return LEADING_STEPS.reduce((best, step) =>
            Math.abs(step - n) < Math.abs(best - n) ? step : best, LEADING_STEPS[0]);
    };

    const read = (key) => {
        try { return localStorage.getItem(key); } catch (e) { return null; }
    };
    const write = (key, value) => {
        try { localStorage.setItem(key, value); } catch (e) { /* private mode */ }
    };

    const prefs = {
        get font() {
            const v = read(KEY_FONT);
            return FONT_FAMILY_MAP[v] ? v : 'vazirmatn';
        },
        get size() {
            const v = parseFloat(read(KEY_SIZE));
            return Number.isFinite(v) ? clampSize(v) : 1.15;
        },
        get leading() {
            const raw = read(KEY_LEADING);
            return raw === null ? DEFAULT_LEADING : snapLeading(parseFloat(raw));
        }
    };

    // Only the spacing is applied here. Font family and size belong to the
    // reader engine, which owns the elements they are measured against.
    // The property is scoped by the stylesheet to
    //   body.reading-mode-active .ereader-text-stream p
    // so setting it on the root element cannot reach the rest of the site.
    const applyLeading = () => {
        document.documentElement.style.setProperty(
            '--reading-leading-scale', String(prefs.leading));
    };

    applyLeading();

    window.asbReadingPrefs = {
        steps: LEADING_STEPS.slice(),

        read: () => ({
            font: prefs.font,
            size: prefs.size,
            leading: prefs.leading
        }),

        // Writes one or more values, applies them, and lets the rest of the
        // page know. Returns the settled values so a caller can redraw from
        // them rather than from what it asked for.
        set(patch) {
            if (patch.font && FONT_FAMILY_MAP[patch.font]) {
                write(KEY_FONT, patch.font);
                document.documentElement.style.setProperty(
                    '--ereader-font-family', FONT_FAMILY_MAP[patch.font]);
                document.body.setAttribute('data-reading-font', patch.font);
            }
            if (Number.isFinite(patch.size)) {
                const size = clampSize(patch.size);
                write(KEY_SIZE, size);
                const engine = document.getElementById('ereader-fluid-engine');
                if (engine) engine.style.setProperty('--ereader-font-size', `${size}rem`);
            }
            if (Number.isFinite(patch.leading)) {
                write(KEY_LEADING, snapLeading(patch.leading));
                applyLeading();
            }

            const settled = window.asbReadingPrefs.read();
            document.dispatchEvent(new CustomEvent('asb:reading-prefs', { detail: settled }));
            return settled;
        },

        // Called once, after sign-in, with whatever the table holds. A stored
        // value is used only when this browser has none of its own, so a
        // change made on this device is never overwritten by an older one.
        adoptRemote(row) {
            if (!row) return;
            const patch = {};
            if (!read(KEY_FONT) && row.font_family) patch.font = row.font_family;
            if (!read(KEY_SIZE) && Number.isFinite(parseFloat(row.font_size))) {
                patch.size = parseFloat(row.font_size);
            }
            if (read(KEY_LEADING) === null && Number.isFinite(parseFloat(row.line_height))) {
                patch.leading = parseFloat(row.line_height);
            }
            if (Object.keys(patch).length) window.asbReadingPrefs.set(patch);
        },

        // Best effort. A failure here must not surface to the reader: the
        // setting they just chose is already saved in this browser.
        async push() {
            try {
                if (!window.asbSupabase) return false;
                const { data: { session } } = await window.asbSupabase.auth.getSession();
                if (!session) return false;
                const current = window.asbReadingPrefs.read();
                const { error } = await window.asbSupabase.from('user_settings').upsert({
                    user_id: session.user.id,
                    font_family: current.font,
                    font_size: current.size,
                    line_height: current.leading,
                    updated_at: new Date().toISOString()
                }, { onConflict: 'user_id' });
                return !error;
            } catch (e) {
                return false;
            }
        },

        async pull() {
            try {
                if (!window.asbSupabase) return null;
                const { data: { session } } = await window.asbSupabase.auth.getSession();
                if (!session) return null;
                const { data, error } = await window.asbSupabase
                    .from('user_settings')
                    .select('font_family, font_size, line_height')
                    .eq('user_id', session.user.id)
                    .maybeSingle();
                if (error) return null;
                window.asbReadingPrefs.adoptRemote(data);
                return data;
            } catch (e) {
                return null;
            }
        }
    };
})();
