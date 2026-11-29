// ==========================================================================
// 07. Interactive Comments System
// ==========================================================================
/* Option D: the page carries one stacked preview per top-level comment; the
   whole conversation lives in a single sheet, flat and in time order. Every
   node is built with createElement -- comment text is reader data and must
   never be read as markup. */
const notifyReader = (msg) => {
    if (typeof window.asbToast === 'function') window.asbToast(msg);
    else alert(msg);
};

const commentForm = document.getElementById('comment-form');
const commentsList = document.getElementById('comments-list');
const commentStatusMsg = document.getElementById('comment-status');
let currentReplyParentId = null;

if (commentsList) {

    const getMyComments = () => {
        try { return JSON.parse(safeGetStorage('asb_comments')) || []; }
        catch (e) { return []; }
    };

    const COMMENTS_BATCH_SIZE = 5;

    /* The four official labels are the site's existing strings, kept
       verbatim; the chip and composer words are the owner's approved copy,
       final as of 2026-11-10. */
    const ROLE_META = {
        admin: { label: 'پاسخ نشر اسب', to: 'نشر اسب', cls: 'admin-reply' },
        author: { label: 'پاسخ نویسنده‌ی اثر', to: 'نویسنده‌ی اثر', cls: 'author-reply' },
        translator: { label: 'پاسخ مترجم اثر', to: 'مترجم اثر', cls: 'translator-reply' },
        editor: { label: 'پاسخ ویراستار اثر', to: 'ویراستار اثر', cls: 'editor-reply' }
    };
    const CHIP_ROLE_WORD = {
        translator: 'مترجم پاسخ داده',
        author: 'نویسنده پاسخ داده',
        editor: 'ویراستار پاسخ داده',
        admin: 'نشر اسب پاسخ داده'
    };

    const makeNode = (tag, className, text) => {
        const el = document.createElement(tag);
        if (className) el.className = className;
        if (text !== undefined) el.textContent = text;
        return el;
    };

    const svgIcon = (size, parts) => {
        const svg = document.createElementNS('http://www.w3.org/2000/svg', 'svg');
        svg.setAttribute('viewBox', '0 0 24 24');
        svg.setAttribute('width', size);
        svg.setAttribute('height', size);
        svg.setAttribute('fill', 'none');
        svg.setAttribute('stroke', 'currentColor');
        svg.setAttribute('stroke-width', '2');
        svg.setAttribute('stroke-linecap', 'round');
        svg.setAttribute('stroke-linejoin', 'round');
        svg.setAttribute('aria-hidden', 'true');
        parts.forEach(([tag, attrs]) => {
            const node = document.createElementNS('http://www.w3.org/2000/svg', tag);
            Object.entries(attrs).forEach(([k, v]) => node.setAttribute(k, v));
            svg.appendChild(node);
        });
        return svg;
    };

    const ICON_HEART = [['path', { d: 'M19 14c1.49-1.46 3-3.21 3-5.5A5.5 5.5 0 0 0 16.5 3c-1.76 0-3 .5-4.5 2-1.5-1.5-2.74-2-4.5-2A5.5 5.5 0 0 0 2 8.5c0 2.3 1.5 4.05 3 5.5l7 7Z' }]];
    const ICON_REPLY = [['polyline', { points: '9 10 4 15 9 20' }], ['path', { d: 'M20 4v7a4 4 0 0 1-4 4H4' }]];
    const ICON_TRASH = [['polyline', { points: '3 6 5 6 21 6' }], ['path', { d: 'M19 6v14a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2V6m3 0V4a2 2 0 0 1 2-2h4a2 2 0 0 1 2 2v2' }]];
    const ICON_CLOSE = [['line', { x1: '18', y1: '6', x2: '6', y2: '18' }], ['line', { x1: '6', y1: '6', x2: '18', y2: '18' }]];
    const ICON_SEND = [['line', { x1: '22', y1: '2', x2: '11', y2: '13' }], ['polygon', { points: '22 2 15 22 11 13 2 9 22 2' }]];
    const ICON_CHEVRON = [['polyline', { points: '6 9 12 15 18 9' }]];
    const ICON_PENCIL = [['path', { d: 'M12 20h9' }], ['path', { d: 'M16.5 3.5a2.1 2.1 0 0 1 3 3L7 19l-4 1 1-4Z' }]];

    /* ------------------------------------------------------------------
       Data. The public API already hands over parentId, role and
       timestamp, so the flat conversation is built here without any
       change to the worker: every parentId chain ends at one top-level
       comment, and that root's descendants sorted by time are the whole
       conversation.
       ------------------------------------------------------------------ */
    let allComments = [];
    const byId = new Map();
    let roots = [];
    const descendants = new Map();
    const pendingComments = new Map();
    let batchExpanded = false;

    const rootIdOf = (id) => {
        let cursor = byId.get(id) || pendingComments.get(id);
        let guard = 0;
        while (cursor && cursor.parentId && guard < 100) {
            const parent = byId.get(cursor.parentId) || pendingComments.get(cursor.parentId);
            if (!parent) break;
            cursor = parent;
            guard++;
        }
        return cursor ? cursor.id : id;
    };

    const byTime = (a, b) => (a.timestamp || 0) - (b.timestamp || 0);

    const indexComments = () => {
        byId.clear();
        descendants.clear();
        allComments.forEach(c => byId.set(c.id, c));
        roots = allComments.filter(c => !c.parentId).sort(byTime);
        roots.forEach(r => descendants.set(r.id, []));
        allComments.forEach(c => {
            if (!c.parentId) return;
            const rootId = rootIdOf(c.id);
            if (!descendants.has(rootId)) descendants.set(rootId, []);
            descendants.get(rootId).push(c);
        });
        descendants.forEach(list => list.sort(byTime));
    };

    /* The conversation is flat: the top-level comment stands first, then
       every reply in created order whatever its parent in the tree, so a
       deep answer never holds its branch position above a newer sibling.
       The root is pinned rather than sorted in, because a row without a
       timestamp would otherwise drop to the front of its own thread. */
    const conversationFor = (rootId) => {
        const root = byId.get(rootId) || pendingComments.get(rootId);
        const approved = descendants.get(rootId) || [];
        const pending = Array.from(pendingComments.values())
            .filter(c => c.parentId && rootIdOf(c.id) === rootId);
        const replies = approved.concat(pending).sort(byTime);
        return root ? [root].concat(replies) : replies;
    };

    const descendantIdsOf = (id) => {
        const out = [];
        const queue = [id];
        while (queue.length) {
            const current = queue.shift();
            allComments.forEach(c => {
                if (c.parentId === current) { out.push(c.id); queue.push(c.id); }
            });
            pendingComments.forEach(c => {
                if (c.parentId === current) { out.push(c.id); queue.push(c.id); }
            });
        }
        return out;
    };

    /* ------------------------------------------------------------------
       Card and message builders.
       ------------------------------------------------------------------ */
    const buildLikeBtn = (comment) => {
        const btn = makeNode('button', 'comment-like-btn');
        btn.type = 'button';
        btn.dataset.id = comment.id;
        btn.setAttribute('aria-label', 'پسندیدن این دیدگاه');
        if (safeGetStorage(`liked_c_${comment.id}`) === 'true') btn.classList.add('liked');
        btn.appendChild(svgIcon(16, ICON_HEART));
        btn.appendChild(makeNode('span', 'c-like-count', toPersianDigits(comment.likes || 0)));
        return btn;
    };

    const buildDeleteBtn = (comment) => {
        const mine = getMyComments().find(c => c.id === comment.id);
        if (!mine) return null;
        const btn = makeNode('button', 'delete-own-comment-btn');
        btn.type = 'button';
        btn.dataset.id = comment.id;
        btn.dataset.token = mine.token;
        btn.setAttribute('aria-label', 'حذف دیدگاه من');
        btn.setAttribute('title', 'حذف این دیدگاه');
        btn.appendChild(svgIcon(16, ICON_TRASH));
        return btn;
    };

    const buildHead = (comment, inSheet) => {
        const role = comment.role && ROLE_META[comment.role];
        const head = makeNode('div', inSheet ? 'comment-header sheet-message-head' : 'comment-header');
        const meta = makeNode('div', 'comment-meta');
        const authorRow = makeNode('div', 'meta-author-row');
        if (role) authorRow.appendChild(makeNode('span', 'sheet-role-label', role.label));
        else authorRow.appendChild(makeNode('span', 'comment-author', comment.name || ''));
        const del = buildDeleteBtn(comment);
        if (del) authorRow.appendChild(del);
        meta.appendChild(authorRow);
        meta.appendChild(makeNode('span', 'comment-date', comment.date || ''));
        head.appendChild(meta);
        return head;
    };

    /* A staff comment is addressed by its role, a reader by their name. */
    const nameOrRole = (comment) => {
        const role = comment.role && ROLE_META[comment.role];
        return role ? role.to : (comment.name || '');
    };

    const buildReplyBtn = (comment) => {
        const btn = makeNode('button', 'reply-btn sheet-reply-btn');
        btn.type = 'button';
        btn.dataset.id = comment.id;
        btn.setAttribute('aria-label', `پاسخ به ${nameOrRole(comment)}`);
        btn.appendChild(svgIcon(14, ICON_REPLY));
        btn.appendChild(document.createTextNode('پاسخ'));
        return btn;
    };

    const buildPreview = (root) => {
        const card = makeNode('article', 'comment-preview');
        card.id = `comment-${root.id}`;
        card.dataset.commentId = root.id;
        card.setAttribute('tabindex', '0');
        card.appendChild(buildHead(root, false));
        card.appendChild(makeNode('div', 'comment-body preview-clamp', root.text || ''));

        const foot = makeNode('div', 'comment-actions comment-preview-foot');
        foot.appendChild(buildLikeBtn(root));
        const replies = descendants.get(root.id) || [];
        if (replies.length > 0) {
            const official = replies.find(c => c.role && CHIP_ROLE_WORD[c.role]);
            const chipText = `${toPersianDigits(replies.length)} پاسخ${official ? ' · ' + CHIP_ROLE_WORD[official.role] : ''}`;
            foot.appendChild(makeNode('span', 'comment-replies-chip', chipText));
        } else {
            const replyBtn = makeNode('button', 'reply-btn');
            replyBtn.type = 'button';
            replyBtn.dataset.id = root.id;
            replyBtn.setAttribute('aria-label', `پاسخ به ${root.name || ''}`);
            replyBtn.appendChild(svgIcon(14, ICON_REPLY));
            replyBtn.appendChild(document.createTextNode('پاسخ'));
            foot.appendChild(replyBtn);
        }
        card.appendChild(foot);
        if (root.pending) card.appendChild(makeNode('div', 'comment-pending-note', 'دیدگاه شما در حال ثبت است…'));
        return card;
    };

    /* An answer that answers another answer quotes its parent, because the
       sheet is flat and the reader would otherwise lose the thread. Only a
       reply parent counts: an answer to the top-level comment needs no
       quote, and a staff parent is named by its role rather than a person —
       without the «پاسخ» the row header already carries. */
    const quoteParentOf = (comment) => {
        if (!comment.parentId) return null;
        const parent = byId.get(comment.parentId) || pendingComments.get(comment.parentId);
        if (!parent || !parent.parentId) return null;
        return parent;
    };

    const buildMessage = (comment, isRoot) => {
        const role = comment.role && ROLE_META[comment.role];
        const cls = isRoot ? 'sheet-message sheet-root' : 'sheet-message sheet-reply';
        const msg = makeNode('div', cls + (role ? ` official-message ${role.cls}` : ''));
        msg.dataset.commentId = comment.id;
        if (!isRoot) {
            const parent = quoteParentOf(comment);
            if (parent) {
                const quote = makeNode('button', 'sheet-quote');
                quote.type = 'button';
                quote.dataset.id = parent.id;
                quote.appendChild(makeNode('b', 'sheet-quote-name', nameOrRole(parent)));
                quote.appendChild(makeNode('span', 'sheet-quote-text', parent.text || ''));
                msg.appendChild(quote);
            }
        }
        msg.appendChild(buildHead(comment, true));
        msg.appendChild(makeNode('div', 'comment-body', comment.text || ''));
        const actions = makeNode('div', 'comment-actions sheet-message-actions');
        actions.appendChild(buildLikeBtn(comment));
        if (!comment.pending) actions.appendChild(buildReplyBtn(comment));
        msg.appendChild(actions);
        if (comment.pending) msg.appendChild(makeNode('div', 'comment-pending-note', 'دیدگاه شما در حال ثبت است…'));
        return msg;
    };

    /* ------------------------------------------------------------------
       The preview list.
       ------------------------------------------------------------------ */
    const updateCount = () => {
        const countEl = document.getElementById('comments-count');
        if (!countEl) return;
        countEl.textContent = `(${toPersianDigits(roots.length)})`;
        countEl.hidden = roots.length === 0;
    };

    const emptyState = (text) => makeNode('div', 'empty-state padded-empty-state', text);

    /* The fold at the foot of a long list goes both ways now: it opens the
       rest of the comments and, as «نمایش کم‌تر», folds them away again --
       before, it vanished once pressed and the list could not be shortened.
       The button stays in the DOM through both, so focus is never stranded. */
    const allLabel = () => `همه‌ی ${toPersianDigits(roots.length)} دیدگاه`;

    const paintLoadMore = (btn) => {
        const label = btn.querySelector('.comments-load-more-text');
        if (label) label.textContent = batchExpanded ? 'نمایش کم‌تر' : allLabel();
        btn.setAttribute('aria-expanded', batchExpanded ? 'true' : 'false');
    };

    const foldBatch = () => {
        roots.slice(COMMENTS_BATCH_SIZE).forEach((r) => {
            const card = document.getElementById(`comment-${r.id}`);
            if (card) card.classList.add('is-batch-hidden');
        });
    };

    const appendLoadMore = () => {
        if (roots.length <= COMMENTS_BATCH_SIZE) return;
        const btn = makeNode('button', 'comments-load-more');
        btn.type = 'button';
        btn.setAttribute('aria-controls', 'comments-list');
        btn.appendChild(makeNode('span', 'comments-load-more-text', ''));
        btn.appendChild(svgIcon(14, ICON_CHEVRON));
        paintLoadMore(btn);
        btn.addEventListener('click', () => {
            batchExpanded = !batchExpanded;
            if (batchExpanded) {
                commentsList.querySelectorAll('.comment-preview.is-batch-hidden')
                    .forEach(c => c.classList.remove('is-batch-hidden'));
            } else {
                foldBatch();
            }
            paintLoadMore(btn);
            if (!batchExpanded && window.asbScrollBelowHeader) window.asbScrollBelowHeader(btn);
        });
        commentsList.appendChild(btn);
    };

    const reconcileLoadMore = () => {
        const btn = commentsList.querySelector('.comments-load-more');
        if (roots.length <= COMMENTS_BATCH_SIZE) {
            commentsList.querySelectorAll('.comment-preview.is-batch-hidden')
                .forEach(c => c.classList.remove('is-batch-hidden'));
            if (btn) btn.remove();
            return;
        }
        if (btn) paintLoadMore(btn);
        else appendLoadMore();
    };

    const renderList = () => {
        commentsList.replaceChildren();
        roots.forEach((root, i) => {
            const card = buildPreview(root);
            if (i >= COMMENTS_BATCH_SIZE && !batchExpanded) card.classList.add('is-batch-hidden');
            commentsList.appendChild(card);
        });
        pendingComments.forEach(c => {
            if (!c.parentId) commentsList.appendChild(buildPreview(c));
        });
        appendLoadMore();
    };

    const refreshPreviewCard = (rootId) => {
        const root = byId.get(rootId) || pendingComments.get(rootId);
        const old = document.getElementById(`comment-${rootId}`);
        if (!root || !old || !old.classList.contains('comment-preview') || !old.parentNode) return;
        const fresh = buildPreview(root);
        if (old.classList.contains('is-batch-hidden')) fresh.classList.add('is-batch-hidden');
        old.parentNode.insertBefore(fresh, old);
        old.remove();
    };

    const loadComments = async () => {
        commentsList.setAttribute('aria-busy', 'true');
        try {
            const response = await fetch(`/api/comments?url=${encodeURIComponent(currentPath)}`);
            if (!response.ok) throw new Error('Failed to load comments');
            allComments = await response.json();
            indexComments();
            if (roots.length > 0) renderList();
            else commentsList.replaceChildren(emptyState('هنوز دیدگاهی برای این مطلب ثبت نشده‌است. اولین نفر باشید!'));
            updateCount();
        } catch (error) {
            console.error('Error loading comments:', error);
            commentsList.replaceChildren(emptyState('خطا در دریافت دیدگاه‌ها.'));
        } finally {
            commentsList.setAttribute('aria-busy', 'false');
        }
    };

    /* ------------------------------------------------------------------
       The conversation sheet: a bottom sheet on the phone, a centered
       dialog on the desktop. It sits above the bottom navigation and
       below the login box, so a guest's sign-in opens over it.
       ------------------------------------------------------------------ */
    let sheetOverlay = null;
    let sheetBox = null;
    let sheetMessages = null;
    let sheetInput = null;
    let sheetSend = null;
    let sheetStatus = null;
    let sheetTargetName = null;
    let sheetTargetExcerpt = null;
    let sheetTargetCancel = null;
    let sheetAsName = null;
    let sheetAsPencil = null;
    let sheetAsInput = null;
    let sheetAsRow = null;
    let sheetTargetId = null;
    let openRootId = null;
    let sheetIsOpen = false;
    let savedFocus = null;
    let savedTeaserOverflow = '';
    let savedRootPaddingRight = '';

    /* The composer always names who it answers: the root author by
       default, or the message the reader tapped پاسخ on. The excerpt and
       the X belong to a picked target only. */
    const renderSheetTarget = () => {
        if (!sheetTargetName || !openRootId) return;
        const root = byId.get(openRootId) || pendingComments.get(openRootId);
        const picked = sheetTargetId ? (byId.get(sheetTargetId) || pendingComments.get(sheetTargetId)) : null;
        const target = picked || root;
        if (!target) return;
        sheetTargetName.textContent = `به ${nameOrRole(target)}`;
        const isDefault = target.id === openRootId;
        sheetTargetExcerpt.textContent = isDefault ? '' : (target.text || '');
        sheetTargetExcerpt.hidden = isDefault;
        sheetTargetCancel.hidden = isDefault;
    };

    const selectSheetTarget = (id) => {
        sheetTargetId = id === openRootId ? null : id;
        renderSheetTarget();
        sheetInput.focus();
    };

    const cancelSheetTarget = () => {
        sheetTargetId = null;
        renderSheetTarget();
        sheetInput.focus();
    };

    /* Tapping a quote jumps to its parent inside the sheet and marks it
       briefly, so the reader sees which message the answer belongs to. */
    const jumpToMessage = (id) => {
        const row = Array.from(sheetMessages.querySelectorAll('.sheet-message'))
            .find(m => m.dataset.commentId === id);
        if (!row) return;
        const reduced = window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches;
        row.scrollIntoView({ behavior: reduced ? 'auto' : 'smooth', block: 'center' });
        row.classList.remove('is-flash');
        void row.offsetWidth;
        row.classList.add('is-flash');
        setTimeout(() => row.classList.remove('is-flash'), 1200);
    };

    /* The composer's name line mirrors #comment-name, the one field both
       the form and the sheet edit. A guest cannot post from the sheet —
       submit opens the sign-in box — so the line stays hidden until the
       reader is signed in. */
    const renderSheetAs = () => {
        if (!sheetAsRow) return;
        sheetAsRow.hidden = !currentCommentSession;
        if (!currentCommentSession) return;
        const nameInput = document.getElementById('comment-name');
        sheetAsName.textContent = nameInput ? nameInput.value : '';
        if (!sheetAsInput.hidden && document.activeElement === sheetAsInput) return;
        sheetAsName.hidden = false;
        sheetAsPencil.hidden = false;
        sheetAsInput.hidden = true;
    };

    const startSheetNameEdit = () => {
        const nameInput = document.getElementById('comment-name');
        sheetAsInput.value = nameInput ? nameInput.value : '';
        sheetAsName.hidden = true;
        sheetAsPencil.hidden = true;
        sheetAsInput.hidden = false;
        sheetAsInput.focus();
    };

    const endSheetNameEdit = () => {
        sheetAsInput.hidden = true;
        sheetAsName.hidden = false;
        sheetAsPencil.hidden = false;
        renderSheetAs();
    };

    const renderSheetMessages = (rootId) => {
        sheetMessages.replaceChildren();
        const conversation = conversationFor(rootId);
        const isRoot = (c) => c.id === rootId;
        const root = conversation.find(isRoot);
        const replies = conversation.filter((c) => c !== root);
        if (root) sheetMessages.appendChild(buildMessage(root, true));
        if (replies.length) {
            const divider = makeNode('div', 'sheet-replies-label');
            divider.appendChild(svgIcon(13, ICON_REPLY));
            divider.appendChild(makeNode('span', 'sheet-replies-count',
                `پاسخ‌ها (${toPersianDigits(replies.length)})`));
            sheetMessages.appendChild(divider);
        }
        replies.forEach(c => sheetMessages.appendChild(buildMessage(c, false)));
    };

    /* The soft keyboard shrinks the visual viewport but not the layout
       one; the sheet rides the visible area so the composer never hides
       under the keys. */
    const syncViewport = () => {
        if (!sheetIsOpen || !sheetOverlay) return;
        const vv = window.visualViewport;
        if (!vv) return;
        if (vv.height < window.innerHeight * 0.75) {
            sheetOverlay.style.height = Math.round(vv.height) + 'px';
            sheetOverlay.style.transform = `translateY(${Math.round(vv.offsetTop || 0)}px)`;
            sheetBox.style.height = Math.round(vv.height - 8) + 'px';
        } else {
            sheetOverlay.style.height = '';
            sheetOverlay.style.transform = '';
            sheetBox.style.height = '';
        }
    };

    /* The page behind the sheet is still with the site's shared
       asb-modal-lock class, the same lock every other modal uses. An
       inline body overflow cannot do it: html owns overflow-x: clip, so
       the body's overflow never propagates to the viewport (the lock's
       own comment in 21-reader-annotations.css). In reading mode the
       real scroller is #content-teaser, still inline exactly the way the
       reader's own dialogs still it. */
    const lockSheetBackground = () => {
        /* Measure before the lock lands: once overflow is hidden the root
           spans the whole window and the scrollbar reads as zero width.
           scrollbar-gutter: stable reserves nothing under overflow:hidden
           in current Chromium, so hold that width as root padding instead
           and the desktop page keeps its exact layout while open. */
        const rootEl = document.documentElement;
        const scrollbarWidth = window.innerWidth - rootEl.clientWidth;
        savedRootPaddingRight = rootEl.style.paddingRight || '';
        if (scrollbarWidth > 0) rootEl.style.paddingRight = scrollbarWidth + 'px';
        document.body.classList.add('asb-modal-lock');
        const teaser = document.getElementById('content-teaser');
        if (teaser) {
            savedTeaserOverflow = teaser.style.overflow || '';
            teaser.style.overflow = 'hidden';
        }
    };

    const unlockSheetBackground = () => {
        document.body.classList.remove('asb-modal-lock');
        document.documentElement.style.paddingRight = savedRootPaddingRight;
        savedRootPaddingRight = '';
        const teaser = document.getElementById('content-teaser');
        if (teaser) teaser.style.overflow = savedTeaserOverflow;
        savedTeaserOverflow = '';
    };

    /* The sign-in box drops the lock class unconditionally when it
       closes, even when it opened over the sheet. While the sheet is up,
       take the lock back -- the same re-assertion the reader performs
       after its own dialogs tear down. */
    const sheetLockObserver = new MutationObserver(() => {
        if (sheetIsOpen && !document.body.classList.contains('asb-modal-lock')) {
            document.body.classList.add('asb-modal-lock');
        }
    });
    sheetLockObserver.observe(document.body, { attributes: true, attributeFilter: ['class'] });

    const openSheet = (rootId, focusComposer) => {
        const root = byId.get(rootId) || pendingComments.get(rootId);
        if (!root) return;
        buildSheet();
        openRootId = rootId;
        sheetTargetId = null;
        savedFocus = document.activeElement;
        renderSheetMessages(rootId);
        renderSheetTarget();
        renderSheetAs();
        sheetInput.value = '';
        sheetStatus.textContent = '';
        sheetStatus.className = 'comments-sheet-status';
        sheetIsOpen = true;
        sheetOverlay.setAttribute('aria-hidden', 'false');
        sheetOverlay.style.display = 'flex';
        lockSheetBackground();
        requestAnimationFrame(() => {
            if (sheetIsOpen) sheetOverlay.classList.add('active');
        });
        syncViewport();
        sheetMessages.scrollTop = 0;
        if (focusComposer) sheetInput.focus();
        else sheetBox.focus();
    };

    const closeSheet = () => {
        if (!sheetIsOpen) return;
        sheetIsOpen = false;
        openRootId = null;
        sheetOverlay.classList.remove('active');
        sheetOverlay.setAttribute('aria-hidden', 'true');
        sheetOverlay.style.height = '';
        sheetOverlay.style.transform = '';
        sheetBox.style.height = '';
        sheetBox.style.transform = '';
        unlockSheetBackground();
        setTimeout(() => {
            if (!sheetIsOpen) sheetOverlay.style.display = 'none';
        }, 300);
        if (savedFocus && typeof savedFocus.focus === 'function') savedFocus.focus();
        savedFocus = null;
    };

    /* The composer does not own a second submit path: it hands the text
       to the existing form engine, which already knows the guest door,
       the token, the pending state and every status string. The reply is
       parented to the picked message, or to the root when nothing is
       picked, so the conversation stays one flat thread. */
    const submitSheetReply = () => {
        if (!openRootId) return;
        const text = sheetInput.value.trim();
        if (!text) { sheetInput.focus(); return; }
        const textInput = document.getElementById('comment-text');
        if (!textInput || !commentForm) return;
        textInput.value = text;
        currentReplyParentId = sheetTargetId || openRootId;
        commentForm.dispatchEvent(new Event('submit', { cancelable: true }));
    };

    const trapFocus = (e) => {
        if (e.key !== 'Tab') return;
        const items = Array.from(sheetBox.querySelectorAll('button, input')).filter(el => !el.disabled && !el.hidden);
        if (!items.length) return;
        const first = items[0];
        const last = items[items.length - 1];
        if (e.shiftKey && document.activeElement === first) { e.preventDefault(); last.focus(); }
        else if (!e.shiftKey && document.activeElement === last) { e.preventDefault(); first.focus(); }
    };

    const buildSheet = () => {
        if (sheetOverlay) return;
        sheetOverlay = makeNode('div', 'comments-sheet-overlay');
        sheetOverlay.id = 'comments-sheet-overlay';
        sheetOverlay.setAttribute('aria-hidden', 'true');
        sheetOverlay.style.display = 'none';

        sheetBox = makeNode('div', 'comments-sheet');
        sheetBox.setAttribute('role', 'dialog');
        sheetBox.setAttribute('aria-modal', 'true');
        sheetBox.setAttribute('aria-labelledby', 'comments-sheet-title');
        sheetBox.setAttribute('tabindex', '-1');

        const handle = makeNode('div', 'comments-sheet-handle');
        sheetBox.appendChild(handle);

        const head = makeNode('div', 'comments-sheet-head');
        const title = makeNode('h4', 'comments-sheet-title', 'گفت‌وگو');
        title.id = 'comments-sheet-title';
        head.appendChild(title);
        const closeBtn = makeNode('button', 'comments-sheet-close');
        closeBtn.type = 'button';
        closeBtn.setAttribute('aria-label', 'بستن');
        closeBtn.appendChild(svgIcon(18, ICON_CLOSE));
        head.appendChild(closeBtn);
        sheetBox.appendChild(head);

        sheetMessages = makeNode('div', 'comments-sheet-messages');
        sheetBox.appendChild(sheetMessages);

        sheetStatus = makeNode('p', 'comments-sheet-status');
        sheetStatus.setAttribute('aria-live', 'polite');
        sheetBox.appendChild(sheetStatus);

        const composer = makeNode('div', 'comments-sheet-composer');

        const targetRow = makeNode('div', 'comments-sheet-target');
        const targetQuote = makeNode('div', 'sheet-quote');
        sheetTargetName = makeNode('b', 'sheet-quote-name');
        sheetTargetExcerpt = makeNode('span', 'sheet-quote-text');
        sheetTargetExcerpt.hidden = true;
        targetQuote.appendChild(sheetTargetName);
        targetQuote.appendChild(sheetTargetExcerpt);
        targetRow.appendChild(targetQuote);
        sheetTargetCancel = makeNode('button', 'comments-sheet-target-cancel');
        sheetTargetCancel.type = 'button';
        sheetTargetCancel.setAttribute('aria-label', 'لغو پاسخ');
        sheetTargetCancel.appendChild(svgIcon(16, ICON_CLOSE));
        sheetTargetCancel.hidden = true;
        targetRow.appendChild(sheetTargetCancel);
        composer.appendChild(targetRow);

        const asRow = makeNode('div', 'comments-sheet-as');
        sheetAsRow = asRow;
        sheetAsName = makeNode('b', 'comments-sheet-as-name');
        sheetAsPencil = makeNode('button', 'comments-sheet-as-pencil');
        sheetAsPencil.type = 'button';
        sheetAsPencil.setAttribute('aria-label', 'تغییر نام');
        sheetAsPencil.appendChild(svgIcon(14, ICON_PENCIL));
        sheetAsInput = makeNode('input', 'comments-sheet-as-input');
        sheetAsInput.type = 'text';
        sheetAsInput.setAttribute('maxlength', '50');
        sheetAsInput.setAttribute('aria-label', 'نام شما');
        sheetAsInput.hidden = true;
        asRow.appendChild(sheetAsName);
        asRow.appendChild(sheetAsPencil);
        asRow.appendChild(sheetAsInput);
        composer.appendChild(asRow);

        const row = makeNode('div', 'comments-sheet-row');
        sheetInput = makeNode('input', 'comments-sheet-input');
        sheetInput.id = 'comments-sheet-input';
        sheetInput.type = 'text';
        sheetInput.setAttribute('maxlength', '3000');
        sheetInput.setAttribute('placeholder', 'پاسخ خود را بنویسید…');
        sheetInput.setAttribute('aria-label', 'پاسخ');
        row.appendChild(sheetInput);
        sheetSend = makeNode('button', 'comments-sheet-send');
        sheetSend.type = 'button';
        sheetSend.setAttribute('aria-label', 'پاسخ');
        sheetSend.appendChild(svgIcon(18, ICON_SEND));
        row.appendChild(sheetSend);
        composer.appendChild(row);
        sheetBox.appendChild(composer);

        sheetOverlay.appendChild(sheetBox);
        document.body.appendChild(sheetOverlay);

        closeBtn.addEventListener('click', closeSheet);
        sheetOverlay.addEventListener('click', (e) => {
            if (e.target === sheetOverlay) closeSheet();
        });
        sheetSend.addEventListener('click', submitSheetReply);
        sheetInput.addEventListener('keydown', (e) => {
            if (e.key === 'Enter') { e.preventDefault(); submitSheetReply(); }
        });
        sheetTargetCancel.addEventListener('click', cancelSheetTarget);
        sheetAsPencil.addEventListener('click', startSheetNameEdit);
        sheetAsInput.addEventListener('input', () => {
            const nameInput = document.getElementById('comment-name');
            if (nameInput) nameInput.value = sheetAsInput.value;
        });
        sheetAsInput.addEventListener('blur', endSheetNameEdit);
        sheetAsInput.addEventListener('keydown', (e) => {
            if (e.key === 'Enter') { e.preventDefault(); sheetAsInput.blur(); }
        });
        sheetBox.addEventListener('keydown', trapFocus);
        sheetMessages.addEventListener('click', onActionClick);

        /* Drag the handle or the head down to dismiss; a short pull
           springs back, a long one closes. */
        let dragStartY = null;
        let dragDelta = 0;
        const onDragMove = (e) => {
            if (dragStartY === null) return;
            dragDelta = Math.max(0, e.clientY - dragStartY);
            sheetBox.style.transform = `translateY(${dragDelta}px)`;
        };
        const onDragEnd = () => {
            document.removeEventListener('pointermove', onDragMove);
            document.removeEventListener('pointerup', onDragEnd);
            sheetBox.style.transition = '';
            sheetBox.style.transform = '';
            if (dragDelta > 120) closeSheet();
            dragStartY = null;
        };
        const onDragStart = (e) => {
            if (e.target.closest && e.target.closest('button')) return;
            dragStartY = e.clientY;
            dragDelta = 0;
            sheetBox.style.transition = 'none';
            document.addEventListener('pointermove', onDragMove);
            document.addEventListener('pointerup', onDragEnd);
        };
        handle.addEventListener('pointerdown', onDragStart);
        head.addEventListener('pointerdown', onDragStart);

        if (window.visualViewport) window.visualViewport.addEventListener('resize', syncViewport);
    };

    /* Escape closes the sheet, but belongs to the login box or the
       confirm box while either of them is up. */
    document.addEventListener('keydown', (e) => {
        if (e.key !== 'Escape' || !sheetIsOpen) return;
        const auth = document.getElementById('auth-modal-overlay');
        if (auth && auth.classList.contains('active')) return;
        const confirmModal = document.getElementById('global-confirm-modal');
        if (confirmModal && confirmModal.style.display === 'flex') return;
        closeSheet();
    });

    /* ------------------------------------------------------------------
       Likes and deletion, shared by the preview and the sheet.
       ------------------------------------------------------------------ */
    const likeTimers = new Map();

    const toggleLike = (btn) => {
        const id = btn.dataset.id;
        const action = btn.classList.contains('liked') ? 'unlike' : 'like';
        const countSpan = btn.querySelector('.c-like-count');
        let currentLikes = parseInt(countSpan.innerText.replace(/[۰-۹]/g, d => '۰۱۲۳۴۵۶۷۸۹'.indexOf(d)), 10) || 0;
        currentLikes = action === 'like' ? currentLikes + 1 : Math.max(0, currentLikes - 1);

        if (action === 'like') safeSetStorage(`liked_c_${id}`, 'true');
        else safeRemoveStorage(`liked_c_${id}`);

        const comment = byId.get(id) || pendingComments.get(id);
        if (comment) comment.likes = currentLikes;

        /* The same comment can wear a heart on the page and in the
           sheet; both light up together. */
        document.querySelectorAll('.comment-like-btn').forEach(other => {
            if (other.dataset.id !== id) return;
            other.classList.toggle('liked', action === 'like');
            const span = other.querySelector('.c-like-count');
            if (span) span.innerText = toPersianDigits(currentLikes);
        });

        clearTimeout(likeTimers.get(id));
        likeTimers.set(id, setTimeout(async () => {
            try {
                const res = await fetch('/api/comment/like', {
                    method: 'POST',
                    headers: { 'Content-Type': 'application/json' },
                    body: JSON.stringify({ url: currentPath, id: id, action: action })
                });
                if (!res.ok) throw new Error('Server rejected the like');
            } catch (e) {
                console.error('Failed to sync comment like:', e);
            }
        }, 500));
    };

    const deleteMyComment = async (commentId, token, btnEl) => {
        const isConfirmed = await showConfirmModal('آیا از حذف دیدگاه خود مطمئن هستید؟');
        if (!isConfirmed) return;
        btnEl.disabled = true;
        try {
            const res = await fetch('/api/comment/delete', {
                method: 'POST',
                headers: { 'Content-Type': 'application/json' },
                body: JSON.stringify({ url: currentPath, id: commentId, token: token })
            });
            if (!res.ok) {
                notifyReader('خطا در حذف دیدگاه. ممکن است منقضی شده باشد.');
                btnEl.disabled = false;
                return;
            }

            /* The server removes the whole subtree; mirror that here so
               the page and the open sheet agree with what was deleted. */
            const target = byId.get(commentId) || pendingComments.get(commentId);
            const wasRoot = !(target && target.parentId);
            const rootId = rootIdOf(commentId);
            const removed = new Set([commentId].concat(descendantIdsOf(commentId)));

            document.querySelectorAll('.comment-preview, .sheet-message').forEach(node => {
                if (!removed.has(node.dataset.commentId)) return;
                node.style.opacity = '0.3';
                setTimeout(() => node.remove(), 500);
            });

            allComments = allComments.filter(c => !removed.has(c.id));
            removed.forEach(id => pendingComments.delete(id));
            safeSetStorage('asb_comments', JSON.stringify(getMyComments().filter(c => !removed.has(c.id))));
            indexComments();
            updateCount();
            reconcileLoadMore();
            if (sheetIsOpen && sheetTargetId && removed.has(sheetTargetId)) {
                sheetTargetId = null;
                renderSheetTarget();
            }
            if (wasRoot && sheetIsOpen && openRootId === rootId) closeSheet();
            else if (!wasRoot) refreshPreviewCard(rootId);
        } catch (err) {
            notifyReader('ارتباط با سرور برقرار نشد.');
            btnEl.disabled = false;
        }
    };

    const onActionClick = (e) => {
        const likeBtn = e.target.closest('.comment-like-btn');
        if (likeBtn) { toggleLike(likeBtn); return; }
        const delBtn = e.target.closest('.delete-own-comment-btn');
        if (delBtn) { deleteMyComment(delBtn.dataset.id, delBtn.dataset.token, delBtn); return; }
        const quoteBtn = e.target.closest('.sheet-quote');
        if (quoteBtn && quoteBtn.tagName === 'BUTTON') { jumpToMessage(quoteBtn.dataset.id); return; }
        const sheetReplyBtn = e.target.closest('.sheet-reply-btn');
        if (sheetReplyBtn) { selectSheetTarget(sheetReplyBtn.dataset.id); return; }
        const replyBtn = e.target.closest('.reply-btn');
        if (replyBtn) { openSheet(replyBtn.dataset.id, true); return; }
        const card = e.target.closest('.comment-preview');
        if (card) openSheet(card.dataset.commentId, false);
    };

    commentsList.addEventListener('click', onActionClick);
    commentsList.addEventListener('keydown', (e) => {
        if ((e.key === 'Enter' || e.key === ' ') && e.target.classList && e.target.classList.contains('comment-preview')) {
            e.preventDefault();
            openSheet(e.target.dataset.commentId, false);
        }
    });

    /* ------------------------------------------------------------------
       Comments are signed, but the door stays open: the form is always
       here. A reader inside their account finds their name ready and
       locked behind a pencil; a reader who is not writes anyway, and the
       moment they press submit the sign-in box opens over a stashed copy
       of what they wrote -- the instant they are in, the site returns
       here and posts the comment for them.

       And one ordering fact this file must live with: 09 runs before
       15 in main.js, so window.asbSupabase does not exist yet when
       these lines execute. Nothing is decided until the client has
       actually arrived.
       ------------------------------------------------------------------ */
    let currentCommentSession = null;
    let pendingCommentDraft = null;

    /* The work template carries the field wrapper and its pencil; the
       magazine template and the test world do not, so they are created
       here when missing. */
    const ensureFormPencil = (nameInput, nameGroup, signedIn) => {
        if (!nameGroup) return;
        let field = nameGroup.querySelector('.comment-name-field');
        if (!field) {
            field = makeNode('div', 'comment-name-field');
            nameGroup.appendChild(field);
            field.appendChild(nameInput);
        }
        let pencil = field.querySelector('.comment-name-pencil');
        if (!pencil) {
            pencil = makeNode('button', 'comment-name-pencil');
            pencil.type = 'button';
            pencil.setAttribute('aria-label', 'تغییر نام');
            pencil.appendChild(svgIcon(16, ICON_PENCIL));
            field.appendChild(pencil);
        }
        pencil.hidden = !signedIn;
        if (pencil.dataset.wired) return;
        pencil.dataset.wired = 'true';
        pencil.addEventListener('click', () => {
            nameInput.readOnly = false;
            nameGroup.classList.add('comment-name-editing');
            pencil.hidden = true;
            nameInput.focus();
        });
    };

    const applyCommentSession = () => {
        if (!commentForm) return;
        const nameInput = document.getElementById('comment-name');
        if (!nameInput) return;
        const nameGroup = nameInput.closest('.form-group');
        const signedIn = Boolean(currentCommentSession);
        if (nameGroup) {
            nameGroup.hidden = false;
            nameGroup.classList.toggle('comment-name-locked', signedIn);
            nameGroup.classList.remove('comment-name-editing');
        }
        nameInput.readOnly = signedIn;
        if (signedIn && !nameInput.value.trim()) {
            const meta = currentCommentSession.user && currentCommentSession.user.user_metadata
                ? currentCommentSession.user.user_metadata : {};
            nameInput.value = (String(meta.full_name || '').trim()) || 'خواننده‌ی نشر اسب';
        }
        ensureFormPencil(nameInput, nameGroup, signedIn);
        renderSheetAs();
    };

    const formNameInput = document.getElementById('comment-name');
    if (formNameInput) formNameInput.addEventListener('input', renderSheetAs);

    const waitForSupabase = (attempt) => {
        attempt = attempt || 0;
        if (window.asbSupabase) {
            try {
                window.asbSupabase.auth.getSession().then(({ data }) => {
                    currentCommentSession = data && data.session ? data.session : null;
                    applyCommentSession();
                }).catch(() => { });
                window.asbSupabase.auth.onAuthStateChange((event, session) => {
                    currentCommentSession = session || null;
                    applyCommentSession();
                    /* A first-time commenter: they wrote the comment, the
                       sign-in box took them, and now the site has brought
                       them back here and posts what they wrote. */
                    if (event === 'SIGNED_IN' && pendingCommentDraft && commentForm) {
                        const draft = pendingCommentDraft;
                        pendingCommentDraft = null;
                        const nameInput = document.getElementById('comment-name');
                        const textInput = document.getElementById('comment-text');
                        if (nameInput && !nameInput.value.trim() && session && session.user) {
                            const meta = session.user.user_metadata || {};
                            nameInput.value = (String(meta.full_name || '').trim()) || 'خواننده‌ی نشر اسب';
                        }
                        if (textInput && draft.text) textInput.value = draft.text;
                        if (draft.parentId) currentReplyParentId = draft.parentId;
                        commentForm.dispatchEvent(new Event('submit', { cancelable: true }));
                    }
                });
            } catch (e) { }
            return;
        }
        if (attempt < 60) setTimeout(() => waitForSupabase(attempt + 1), 100);
    };

    const writeBtn = document.getElementById('comments-write-btn');
    const formWrapper = document.getElementById('comment-form-wrapper');
    if (writeBtn && formWrapper) {
        writeBtn.addEventListener('click', () => {
            formWrapper.hidden = !formWrapper.hidden;
            if (!formWrapper.hidden) {
                const textInput = document.getElementById('comment-text');
                if (textInput) textInput.focus();
            }
        });
    }

    /* One voice for both status lines: the form's own and the sheet's.
       The sheet send button rides the form button's busy state. */
    const setCommentStatus = (text, kind) => {
        if (commentStatusMsg) {
            commentStatusMsg.className = 'comment-status-msg' + (kind ? ` ${kind}` : '');
            commentStatusMsg.innerText = text;
        }
        if (sheetStatus) {
            sheetStatus.className = 'comments-sheet-status' + (kind ? ` ${kind}` : '');
            sheetStatus.textContent = text;
        }
    };

    if (commentForm) {
        commentForm.addEventListener('submit', async (e) => {
            e.preventDefault();

            const submitBtn = document.getElementById('comment-submit');
            const nameInput = document.getElementById('comment-name');
            const textInput = document.getElementById('comment-text');

            const nameVal = nameInput ? nameInput.value.trim() : '';
            const textVal = textInput.value.trim();

            if (!textVal) {
                setCommentStatus('لطفاً دیدگاه خود را بنویسید.', '');
                textInput.focus();
                return;
            }

            if (textVal.length > 3000) {
                setCommentStatus('متن دیدگاه شما طولانی‌تر از حد مجاز (۳۰۰۰ نویسه) است.', 'error');
                return;
            }

            /* The name rides on the session, not in this body: the worker
               takes it from the account the token belongs to and refuses
               anything else. */
            let accessToken = null;
            if (window.asbSupabase) {
                try {
                    const { data } = await window.asbSupabase.auth.getSession();
                    if (data && data.session) accessToken = data.session.access_token;
                } catch (err) { }
            }
            if (!accessToken) {
                pendingCommentDraft = { text: textVal, parentId: currentReplyParentId };
                setCommentStatus('برای ثبت دیدگاه وارد شوید.', '');
                if (typeof window.asbOpenLoginModal === 'function') {
                    window.asbOpenLoginModal(
                        'دیدگاه شما',
                        'برای ثبت دیدگاه لطفاً وارد شوید یا ثبت‌نام کنید.'
                    );
                } else {
                    const overlay = document.getElementById('auth-modal-overlay');
                    if (overlay) overlay.classList.add('active');
                }
                return;
            }

            submitBtn.disabled = true;
            submitBtn.innerText = 'در حال ارسال...';
            submitBtn.style.opacity = '0.7';
            if (sheetSend) sheetSend.disabled = true;
            setCommentStatus('', '');

            try {
                const response = await fetch('/api/comment/add', {
                    method: 'POST',
                    headers: { 'Content-Type': 'application/json', 'Authorization': `Bearer ${accessToken}` },
                    body: JSON.stringify({
                        url: currentPath,
                        name: nameVal || undefined,
                        text: textVal,
                        parentId: currentReplyParentId
                    })
                });

                if (response.status === 401) {
                    currentCommentSession = null;
                    applyCommentSession();
                    throw new Error('Unauthorized');
                }
                if (!response.ok) throw new Error('Failed to send comment');
                const resData = await response.json();

                if (resData.success && resData.deleteToken && resData.id) {
                    const myComs = getMyComments();
                    myComs.push({ id: resData.id, token: resData.deleteToken });
                    safeSetStorage('asb_comments', JSON.stringify(myComs));
                }

                /* A comment waits for approval before the public list
                   carries it, and that wait must not look like silence:
                   the reader sees their own message straight away, marked
                   as pending, deletable like any of theirs. A reply lands
                   in the open conversation; a top-level comment joins the
                   preview list ahead of the show-more button. */
                const sentParentId = currentReplyParentId;
                if (resData.id) {
                    const pending = {
                        id: resData.id,
                        name: nameVal || 'خواننده‌ی نشر اسب',
                        text: textVal,
                        date: 'همین حالا',
                        timestamp: Date.now(),
                        parentId: sentParentId,
                        likes: 0,
                        role: null,
                        pending: true
                    };
                    pendingComments.set(resData.id, pending);
                    const empty = commentsList.querySelector('.empty-state');
                    if (empty) empty.remove();
                    if (sentParentId) {
                        const rootId = rootIdOf(sentParentId);
                        if (sheetIsOpen && openRootId === rootId) {
                            renderSheetMessages(rootId);
                            sheetMessages.scrollTop = sheetMessages.scrollHeight;
                        } else {
                            refreshPreviewCard(rootId);
                        }
                    } else {
                        const card = buildPreview(pending);
                        const more = commentsList.querySelector('.comments-load-more');
                        if (more) commentsList.insertBefore(card, more);
                        else commentsList.appendChild(card);
                    }
                }

                setCommentStatus('دیدگاه شما با موفقیت ارسال شد و در صف ثبت قرار گرفت.', 'success');
                commentForm.reset();
                /* reset() cleared the name the reader chose; it is put
                   straight back. */
                if (nameInput) nameInput.value = nameVal;
                applyCommentSession();
                if (sheetInput) sheetInput.value = '';
                sheetTargetId = null;
                renderSheetTarget();
                currentReplyParentId = null;

            } catch (error) {
                console.error('Error sending comment:', error);
                setCommentStatus('خطا در ارسال دیدگاه. لطفاً اتصال اینترنت را بررسی کنید و مطمئن شوید وارد حساب شده‌اید.', 'error');
            } finally {
                submitBtn.disabled = false;
                submitBtn.innerText = 'ثبت دیدگاه';
                submitBtn.style.opacity = '1';
                if (sheetSend) sheetSend.disabled = false;

                setTimeout(() => {
                    setCommentStatus('', '');
                }, 6000);
            }
        });
    }

    loadComments();
    if (commentForm) waitForSupabase();
}