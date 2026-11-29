// ==========================================================================
// Iranian mobile normalisation and the phone-login constants
// ==========================================================================

/* The dashboard's SMS OTP settings are the source of truth: a six-digit
   code that expires after 300 seconds, so the pending window mirrors that.
   The resend cooldown is a client-side choice, not a dashboard setting. */
const PHONE_OTP_LENGTH = 6;
const PHONE_PENDING_TTL_MS = 300 * 1000;
const PHONE_RESEND_COOLDOWN_MS = 120 * 1000;

/* Returns canonical E.164 (+989xxxxxxxxx) for the four accepted local forms
   and the bare/00 country-code forms, or '' for everything else. */
const normalizeIranMobile = (raw) => {
    if (typeof raw !== 'string') return '';

    const digits = raw
        .replace(/[\u06F0-\u06F9]/g, (d) => String(d.charCodeAt(0) - 0x06F0))
        .replace(/[\u0660-\u0669]/g, (d) => String(d.charCodeAt(0) - 0x0660))
        .replace(/[\u200B-\u200F\u202A-\u202E\uFEFF]/g, '')
        .replace(/[\s\-().]/g, '');

    if (/^09\d{9}$/.test(digits)) return `+98${digits.slice(1)}`;
    if (/^9\d{9}$/.test(digits)) return `+98${digits}`;
    if (/^\+989\d{9}$/.test(digits)) return digits;
    if (/^00989\d{9}$/.test(digits)) return `+${digits.slice(2)}`;
    if (/^989\d{9}$/.test(digits)) return `+${digits}`;
    return '';
};

/* Display form only: 09xxxxxxxxx, derived from the canonical +989xxxxxxxxx.
   Storage, pending records and network calls keep the canonical value. */
const toLocalIranMobile = (canonical) => (typeof canonical === 'string' && canonical.startsWith('+98')
    ? `0${canonical.slice(3)}`
    : '');
