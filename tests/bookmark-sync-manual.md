# Bookmark sync — manual test script (Phase 1)

Run after migration 39 is applied and the build is deployed. Use two signed-in
sessions for the same account (two browsers or one normal + one private window).
Work on a published, readable story page. Replace `SLUG` and `p-…` below with
the real ones.

## 1. Add and pull

1. In session A, select text in paragraph `p-1` and press «نشان».
2. Wait for the save to settle (about two seconds), then open the same story in
   session B and enter reading mode.
3. Expected: `p-1` shows the bookmark ribbon in B.

## 2. Delete and tombstone-first

1. In session B, tap the ribbon on `p-1`.
2. Wait, then reload session A.
3. Expected: the ribbon is gone in A.
4. In the Supabase table editor, check:
   - `bookmarks` has no row for `SLUG` + `p-1`;
   - `bookmark_tombstones` has one row for `SLUG` + `p-1` with a fresh
     `deleted_at`.

## 3. Re-add wins over the tombstone

1. In session A, select text in `p-1` again and press «نشان».
2. Wait, then reload session B.
3. Expected: the ribbon is back in B.
4. In Supabase, check that the tombstone row for `p-1` is gone and the
   `bookmarks` row exists again.
5. In session A's DevTools, inspect
   `localStorage['asb_bookmarks_' + location.pathname]`. The item should no
   longer carry `readdedAt` after a successful sync.

## 4. Union pull (no absence delete)

1. Take session B offline (DevTools → Network → Offline).
2. In B, add a bookmark on `p-2`.
3. In A, add a bookmark on `p-3` while B stays offline.
4. Bring B online and enter the story again; then reload A.
5. Expected: both `p-2` and `p-3` are present in both sessions. Neither add
   removes the other.

## 5. Tombstone beats an old local copy

1. In session B's DevTools, write a stale local bookmark beside any live ones:
   `localStorage['asb_bookmarks_' + location.pathname]` should include
   `{"id":"p-1","text":"stale","at":1}` without `readdedAt`.
2. Delete `p-1` in session A and wait for the tombstone to appear in Supabase.
3. Reload B and enter the story.
4. Expected: B removes the stale `p-1` locally and deletes any remote row that
   came back; A's tombstone stays.

## 6. Queue survives a failed cloud write

1. In session B's DevTools, set
   `window.asbSupabase.from = () => { throw new Error('offline'); }` after the
   reader has loaded. (Reload clears it.)
2. Remove the bookmark on `p-2`.
3. Expected: the mark leaves the page, and
   `localStorage['asb_bookmark_deletes_SLUG']` contains one entry with a
   `tombstoneId`.
4. Reload the page normally, enter the story, wait.
5. Expected: the cloud row is deleted, the pending key disappears, and the
   tombstone exists.

## 7. Quota-safe local write

1. In DevTools, override only the bookmark list key so the queue can still
   write:
   ```js
   const originalSetItem = Storage.prototype.setItem;
   Storage.prototype.setItem = function (key, value) {
       if (String(key).startsWith('asb_bookmarks_')) {
           throw new DOMException('quota', 'QuotaExceededError');
       }
       return originalSetItem.call(this, key, value);
   };
   ```
2. Add a bookmark.
3. Expected: the reader shows «حافظه‌ی مرورگر پر است؛ نسخه‌ی محلی ذخیره نشد.»
   and does not claim the bookmark was saved.
4. Remove a different bookmark while the override is active. Expected: the mark
   leaves the page and stays hidden; the pending key contains its entry.
5. Reload the page (the override is gone), enter the story, and wait. Expected:
   both the queued deletion and the failed add settle correctly.

## 8. Old-bundle guard

1. Keep a tab open before deploying the new build.
2. On the new build, add bookmarks and confirm they reach the cloud.
3. Reload the old tab once (or press its update toast button if shown), then
   check that it can no longer absence-delete the new bookmarks. If the old
   tab is a heavy-update tab and its toast was dismissed, it can keep running
   old code until closed; close it and reload.
