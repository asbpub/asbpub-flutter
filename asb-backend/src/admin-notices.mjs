/* The two notices the office still needs, rendered without the identity of
   the reader. An account deletion says only that it happened and when; a
   rename carries the two names because that is the news, and never the
   email. Legacy rows may still hold an address or a name in the deletion
   row; nothing here reads those columns, so a row written before the
   database stopped storing them cannot put them back on a screen. */

const escHtml = (value) => String(value == null ? "" : value)
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;");

/* The trigger fires on any change of full_name, including the first one,
   where there is no old name to report. The welcome hook already carries
   that news; a rename message whose old name is empty or a dash is noise. */
export function isFirstNamingRename(row) {
    if (!row || row.kind !== "name_changed") return false;
    const oldName = String(row.old_name == null ? "" : row.old_name).trim();
    return oldName === "" || oldName === "—";
}

export function renderAdminNotice(row, clockOf, dayOf) {
    if (!row || typeof row !== "object") return "";

    const when = `🕒 ساعت: ${clockOf(row.created_at)}\n📅 تاریخ: ${dayOf(row.created_at)}`;

    if (row.kind === "account_deleted") {
        return `🗑 <b>حذف حساب کاربری</b>\n\n${when}`;
    }

    if (row.kind === "name_changed") {
        const oldName = escHtml(row.old_name).trim() || "—";
        const newName = escHtml(row.new_name).trim() || "—";
        return `✏️ <b>کاربری تغییر نام داد</b>\n\n` +
            `👤 نام قدیمی: ${oldName}\n` +
            `🆕 نام جدید: <b>${newName}</b>\n` +
            when;
    }

    return "";
}

/* Two triggers used to write the same rename -- one on auth.users and one on
   profiles -- and the chat received a pair of near-identical messages. The
   profile trigger is gone, but a row already in the outbox can still have a
   twin. Matching is by the two names and the clock only, never by email: the
   address is no longer stored, and a null must still pair with a null. */
export function isTwinRename(row, seenRenames) {
    return !!row
        && row.kind === "name_changed"
        && Array.isArray(seenRenames)
        && seenRenames.some((seen) =>
            seen
            && seen.old_name === row.old_name
            && seen.new_name === row.new_name
            && Math.abs(new Date(seen.created_at) - new Date(row.created_at)) < 5 * 60 * 1000
        );
}
