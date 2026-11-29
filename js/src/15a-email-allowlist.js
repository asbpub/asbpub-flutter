// ==========================================================================
// 15a. Which email providers may open an account
// ==========================================================================
// The database refuses any other address when an account is created
// (supabase/migrations/49_signup_email_allowlist.sql, the "Before User
// Created" hook). This copy lets the sign-in box say so before a code is
// sent. Keep the two lists in step.

window.asbEmailAllowed = (email) => {
    const domain = String(email || '').trim().toLowerCase().split('@')[1] || '';
    return [
        'gmail.com', 'googlemail.com',
        'yahoo.com', 'ymail.com', 'rocketmail.com',
        'outlook.com', 'hotmail.com', 'live.com', 'msn.com',
        'icloud.com', 'me.com', 'mac.com',
        'proton.me', 'protonmail.com', 'pm.me',
        'aol.com', 'zoho.com', 'yandex.com', 'gmx.com'
    ].includes(domain);
};
