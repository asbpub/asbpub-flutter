'use strict';

/* Option D, the owner-approved comments redesign: stacked previews on the
   page, the whole conversation flat in one sheet. Behavioral tests run the
   real module (with the real 02 utilities) in the comments-sheet harness;
   the last group reads the templates, the module and the stylesheet as
   text, the way the other contract suites in this folder do. */

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const { makeWorld, load, SESSION, FIXTURE } = require('./comments-sheet-harness');

const ROOT = path.join(__dirname, '..');
const read = (rel) => fs.readFileSync(path.join(ROOT, rel), 'utf8');

const loaded = async (options = {}) => {
    const world = makeWorld(options);
    load(world);
    await world.flush();
    return world;
};

const openCard = async (world, id, viaReply = false) => {
    const card = world.card(id);
    assert.ok(card, `preview card ${id} exists`);
    if (viaReply) {
        const replyBtn = card.querySelector('.reply-btn');
        assert.ok(replyBtn, `card ${id} offers the reply action`);
        replyBtn.click();
    } else {
        card.click();
    }
    await world.flush();
};

test('B1: one stacked preview per top-level comment, replies are not cards', async () => {
    const world = await loaded({ comments: FIXTURE });
    const cards = world.previews();
    assert.equal(cards.length, 3, 'three roots, three cards');
    assert.deepEqual(cards.map((c) => c.dataset.commentId), ['r1', 'r3', 'r2'], 'time order, oldest first');
    cards.forEach((card) => {
        assert.ok(card.classList.contains('comment-preview'));
        assert.ok(card.querySelector('.comment-author'), 'name on the card');
        assert.ok(card.querySelector('.comment-date'), 'date on the card');
        const body = card.querySelector('.comment-body');
        assert.ok(body, 'text on the card');
        assert.ok(body.classList.contains('preview-clamp'), 'text clamped for the preview');
    });
    assert.equal(world.list.querySelectorAll('.sheet-message').length, 0, 'no conversation on the page itself');
});

test('B2: the header carries the count in Persian digits', async () => {
    const world = await loaded({ comments: FIXTURE });
    assert.equal(world.count.hidden, false);
    assert.equal(world.count.textContent, '(۳)');
});

test('B3: chips count the whole conversation and flag the translator', async () => {
    const world = await loaded({ comments: FIXTURE });
    const chipOf = (id) => {
        const chip = world.card(id).querySelector('.comment-replies-chip');
        return chip ? chip.textContent : null;
    };
    assert.equal(chipOf('r1'), '۳ پاسخ · مترجم پاسخ داده', 'deep replies count, translator flagged');
    assert.equal(chipOf('r2'), '۱ پاسخ');
    assert.equal(chipOf('r3'), null, 'no chip when there is nothing to open');
    const replyBtn = world.card('r3').querySelector('.reply-btn');
    assert.ok(replyBtn, 'a comment with no replies offers the small reply action');
    assert.ok(replyBtn.textContent.includes('پاسخ'));
});

test('B4: five previews stand open, the rest wait behind one all-comments button that folds back', async () => {
    const roots = Array.from({ length: 8 }, (_, i) => ({
        id: `n${i}`, name: `خواننده‌ی ${i}`, text: 'متن', date: '۱ مهر',
        timestamp: 1000 + i, parentId: null, likes: 0, role: null
    }));
    const world = await loaded({ comments: roots });
    const cards = world.previews();
    assert.equal(cards.length, 8);
    assert.equal(cards.filter((c) => c.classList.contains('is-batch-hidden')).length, 3);
    const more = world.list.querySelector('.comments-load-more');
    assert.ok(more, 'the show-more button exists');
    assert.ok(more.textContent.includes('همه‌ی ۸ دیدگاه'), 'the button names the whole count');
    assert.equal(more.getAttribute('aria-expanded'), 'false');
    more.click();
    assert.equal(world.previews().filter((c) => c.classList.contains('is-batch-hidden')).length, 0);
    // Two-way since 2026-11-20: the button stays and offers to fold back.
    const open = world.list.querySelector('.comments-load-more');
    assert.ok(open, 'the button stays once everything is out');
    assert.ok(open.textContent.includes('نمایش کم‌تر'), 'it now offers to show less');
    assert.equal(open.getAttribute('aria-expanded'), 'true');
    open.click();
    assert.equal(world.previews().filter((c) => c.classList.contains('is-batch-hidden')).length, 3,
        'folding back hides the same three again');
    assert.ok(open.textContent.includes('همه‌ی ۸ دیدگاه'));
});

test('B5: tapping a card opens the conversation flat, in time order', async () => {
    const world = await loaded({ comments: FIXTURE });
    await openCard(world, 'r1');
    const overlay = world.sheet();
    assert.ok(overlay, 'the sheet overlay exists');
    assert.equal(overlay.style.display, 'flex');
    assert.ok(overlay.classList.contains('active'));
    assert.equal(overlay.getAttribute('aria-hidden'), 'false');
    const msgs = world.messages();
    assert.deepEqual(msgs.map((m) => m.dataset.commentId), ['r1', 'a1', 'a3', 'a2'],
        'root first, then every descendant by timestamp, however deep');
    assert.ok(world.sheetBox().getAttribute('aria-modal') === 'true');
    assert.ok(world.sheetInput(), 'the composer input is pinned in the sheet');
});

test('B6: no tree connectors and no addressee lines survive', async () => {
    const world = await loaded({ comments: FIXTURE });
    await openCard(world, 'r1');
    const everything = world.doc.body.textContent;
    assert.equal(everything.includes('در پاسخ به'), false);
    assert.equal(world.doc.querySelectorAll('.thread-connector').length, 0);
    assert.equal(world.doc.querySelectorAll('.reply-target').length, 0);
    assert.equal(world.doc.querySelectorAll('.nested-comments-wrapper').length, 0);
});

test('B7: official replies wear their role label instead of a name', async () => {
    const world = await loaded({ comments: FIXTURE });
    await openCard(world, 'r1');
    const translator = world.messages().find((m) => m.dataset.commentId === 'a1');
    assert.ok(translator.classList.contains('official-message'));
    assert.ok(translator.classList.contains('translator-reply'));
    const label = translator.querySelector('.sheet-role-label');
    assert.ok(label, 'role label present');
    assert.equal(label.textContent, 'پاسخ مترجم اثر');
    assert.equal(translator.querySelector('.comment-author'), null, 'no personal name on an official reply');
    assert.ok(translator.querySelector('.comment-like-btn'), 'likes stay on every message');
});

test('B8: the other creator roles keep their existing labels', async () => {
    const roles = [
        ['author', 'پاسخ نویسنده‌ی اثر'],
        ['editor', 'پاسخ ویراستار اثر'],
        ['admin', 'پاسخ نشر اسب']
    ];
    for (const [role, label] of roles) {
        const comments = [
            { id: 'root', name: 'خواننده', text: 'متن', date: '۱ مهر', timestamp: 1, parentId: null, likes: 0, role: null },
            { id: 'off', name: 'پدیدآورنده', text: 'پاسخ رسمی', date: '۲ مهر', timestamp: 2, parentId: 'root', likes: 0, role }
        ];
        const world = await loaded({ comments });
        await openCard(world, 'root');
        const msg = world.messages().find((m) => m.dataset.commentId === 'off');
        assert.equal(msg.querySelector('.sheet-role-label').textContent, label);
        assert.ok(msg.classList.contains(`${role}-reply`));
        const chip = world.card('root').querySelector('.comment-replies-chip');
        assert.ok(chip.textContent.startsWith('۱ پاسخ · '), `chip flags the ${role} reply too`);
    }
});

test('B9: the composer posts through the existing reply call, parented to the root', async () => {
    const world = await loaded({ comments: FIXTURE, session: SESSION });
    await openCard(world, 'r1');
    world.sheetInput().value = 'پاسخ آزمایشی';
    world.sheetSend().click();
    await world.flush();
    const add = world.fetchCalls.find((c) => c.method === 'POST' && c.url === '/api/comment/add');
    assert.ok(add, 'the existing add call fired');
    assert.equal(add.body.parentId, 'r1', 'the reply belongs to the top-level comment');
    assert.equal(add.body.text, 'پاسخ آزمایشی');
    assert.equal(add.headers.Authorization, 'Bearer test-token');
    const msgs = world.messages();
    assert.equal(msgs.length, 5, 'the pending reply joins the conversation');
    const last = msgs[msgs.length - 1];
    assert.equal(last.dataset.commentId, 'pending-1');
    assert.ok(last.querySelector('.comment-pending-note'), 'marked as awaiting approval');
    assert.ok(world.sheetStatus().textContent.includes('با موفقیت ارسال شد'), 'success is visible inside the sheet');
    assert.equal(world.sheetInput().value, '', 'composer clears after a successful send');
});

test('B10: Escape, backdrop and the close button all close the sheet', async () => {
    const world = await loaded({ comments: FIXTURE });
    await openCard(world, 'r1');
    world.pressKey('Escape');
    assert.equal(world.sheet().classList.contains('active'), false, 'Escape closes');
    assert.equal(world.sheet().getAttribute('aria-hidden'), 'true');

    await openCard(world, 'r2');
    const overlay = world.sheet();
    overlay.dispatchEvent(Object.assign(new world.sandbox.Event('click'), { target: overlay }));
    await world.flush();
    assert.equal(overlay.classList.contains('active'), false, 'backdrop closes');

    await openCard(world, 'r3', true);
    assert.ok(world.sheet().classList.contains('active'), 'the reply action opens the sheet');
    const closeBtn = world.sheet().querySelector('.comments-sheet-close');
    assert.ok(closeBtn);
    closeBtn.click();
    assert.equal(world.sheet().classList.contains('active'), false, 'the X closes');
});

test('B11: focus returns to the card that opened the sheet', async () => {
    const world = await loaded({ comments: FIXTURE });
    const card = world.card('r1');
    card.focus();
    await openCard(world, 'r1');
    assert.notEqual(world.doc.activeElement, card, 'focus moved into the sheet');
    world.pressKey('Escape');
    assert.equal(world.doc.activeElement, card, 'focus came back');
});

test('B12: Escape belongs to the login box while it is up', async () => {
    const world = await loaded({ comments: FIXTURE });
    await openCard(world, 'r1');
    world.authOverlay.classList.add('active');
    world.pressKey('Escape');
    assert.ok(world.sheet().classList.contains('active'), 'the sheet stays while the login box is open');
    world.authOverlay.classList.remove('active');
    world.pressKey('Escape');
    assert.equal(world.sheet().classList.contains('active'), false);
});

test('B13: signed-in readers see the name pre-filled and locked; guests edit freely', async () => {
    const member = await loaded({ comments: FIXTURE, session: SESSION });
    assert.equal(member.nameGroup.hidden, false, 'the name field stays visible');
    assert.equal(member.nameInput.value, 'خواننده‌ی آزمایش');
    assert.equal(member.nameInput.readOnly, true, 'the account name is locked until the pencil');
    const pencil = member.nameGroup.querySelector('.comment-name-pencil');
    assert.ok(pencil, 'the pencil is there');
    assert.equal(pencil.hidden, false);
    assert.equal(pencil.getAttribute('aria-label'), 'تغییر نام');

    const guest = await loaded({ comments: FIXTURE });
    assert.equal(guest.nameGroup.hidden, false, 'guests keep today’s form');
    assert.notEqual(guest.nameInput.readOnly, true, 'a guest types their name directly');
    const guestPencil = guest.nameGroup.querySelector('.comment-name-pencil');
    assert.ok(!guestPencil || guestPencil.hidden, 'no pencil for a guest');
});

test('B14: a guest reply keeps today’s login door and posts after sign-in', async () => {
    const world = await loaded({ comments: FIXTURE });
    await openCard(world, 'r1');
    world.sheetInput().value = 'پاسخ مهمان';
    world.sheetSend().click();
    await world.flush();
    assert.equal(world.fetchCalls.some((c) => c.url === '/api/comment/add'), false, 'nothing posts before sign-in');
    assert.equal(world.loginPrompts.length, 1);
    assert.equal(world.loginPrompts[0].title, 'دیدگاه شما');
    assert.equal(world.loginPrompts[0].message, 'برای ثبت دیدگاه لطفاً وارد شوید یا ثبت‌نام کنید.');
    world.signIn(SESSION);
    await world.flush();
    const add = world.fetchCalls.find((c) => c.method === 'POST' && c.url === '/api/comment/add');
    assert.ok(add, 'the stashed draft posts once the reader is in');
    assert.equal(add.body.parentId, 'r1');
    assert.equal(add.body.text, 'پاسخ مهمان');
    assert.equal(world.messages().length, 5, 'the pending reply lands in the still-open conversation');
});

test('B15: the write action opens and closes the write box', async () => {
    const world = await loaded({ comments: FIXTURE, session: SESSION });
    assert.equal(world.formWrapper.hidden, true, 'the form waits closed');
    world.writeBtn.click();
    assert.equal(world.formWrapper.hidden, false);
    assert.equal(world.doc.activeElement, world.textInput, 'focus lands in the textarea');
    world.writeBtn.click();
    assert.equal(world.formWrapper.hidden, true);
});

test('B16: a like in the sheet syncs the preview and posts once', async () => {
    const world = await loaded({ comments: FIXTURE });
    await openCard(world, 'r1');
    const sheetLike = world.messages()[0].querySelector('.comment-like-btn');
    sheetLike.click();
    const previewLike = world.card('r1').querySelector('.comment-like-btn');
    assert.ok(sheetLike.classList.contains('liked'));
    assert.ok(previewLike.classList.contains('liked'), 'the preview heart lights too');
    assert.equal(previewLike.querySelector('.c-like-count').textContent, '۶');
    await world.flush(650);
    const likes = world.fetchCalls.filter((c) => c.url === '/api/comment/like');
    assert.equal(likes.length, 1, 'one debounced sync');
    assert.equal(likes[0].body.id, 'r1');
    assert.equal(likes[0].body.action, 'like');
});

test('B17: deleting one’s own comment removes the card and refreshes the count', async () => {
    const world = makeWorld({ comments: FIXTURE });
    world.storage.set('asb_comments', JSON.stringify([{ id: 'r3', token: 'tok-r3' }]));
    load(world);
    await world.flush();
    const del = world.card('r3').querySelector('.delete-own-comment-btn');
    assert.ok(del, 'the owner sees the delete control');
    del.click();
    await world.flush(650);
    const call = world.fetchCalls.find((c) => c.url === '/api/comment/delete');
    assert.ok(call);
    assert.equal(call.body.id, 'r3');
    assert.equal(call.body.token, 'tok-r3');
    assert.equal(world.card('r3'), null, 'the card is gone');
    assert.equal(world.count.textContent, '(۲)');
});

test('B18: the empty and error states keep today’s words', async () => {
    const empty = await loaded({ comments: [] });
    assert.ok(empty.list.textContent.includes('هنوز دیدگاهی برای این مطلب ثبت نشده‌است. اولین نفر باشید!'));
    assert.equal(empty.count.hidden, true);
    const broken = await loaded({ comments: FIXTURE, commentsFail: true });
    assert.ok(broken.list.textContent.includes('خطا در دریافت دیدگاه‌ها.'));
});

test('B19: the sheet rides the visual keyboard, not under it', async () => {
    const world = await loaded({ comments: FIXTURE });
    await openCard(world, 'r1');
    const box = world.sheetBox();
    world.window.visualViewport.height = 400;
    world.vvListeners.resize();
    assert.equal(box.style.height, '392px', 'the sheet shrinks to the visible viewport');
    assert.equal(world.sheet().style.height, '400px');
    world.window.visualViewport.height = 800;
    world.vvListeners.resize();
    assert.equal(box.style.height, '', 'and returns to its CSS height when the keyboard leaves');
});

test('B20: the reply action opens the sheet with the composer ready', async () => {
    const world = await loaded({ comments: FIXTURE, session: SESSION });
    await openCard(world, 'r3', true);
    assert.ok(world.sheet().classList.contains('active'));
    assert.equal(world.doc.activeElement, world.sheetInput(), 'the keyboard comes up for the reply action');
    assert.deepEqual(world.messages().map((m) => m.dataset.commentId), ['r3']);
});

test('B21: nested replies interleave by created time, whatever their parent', async () => {
    /* The API hands these over already in time order inside each branch, so
       a tree walk would emit x3 before x4. Created time says otherwise. */
    const comments = [
        { id: 'x1', name: 'خواننده‌ی یک', text: 'ریشه', date: '۲۰ شهریور', timestamp: 1000, parentId: null, likes: 0, role: null },
        { id: 'x2', name: 'مترجم اثر', text: 'پاسخ مترجم', date: '۲۱ شهریور', timestamp: 2000, parentId: 'x1', likes: 0, role: 'translator' },
        { id: 'x3', name: 'خواننده‌ی دو', text: 'پاسخِ پاسخ', date: '۲۳ شهریور', timestamp: 4000, parentId: 'x2', likes: 0, role: null },
        { id: 'x4', name: 'خواننده‌ی سه', text: 'پاسخ مستقیم', date: '۲۲ شهریور', timestamp: 3000, parentId: 'x1', likes: 0, role: null },
        { id: 'x5', name: 'خواننده‌ی چهار', text: 'ریشه‌ی دیگر', date: '۲۴ شهریور', timestamp: 5000, parentId: null, likes: 0, role: null }
    ];
    const world = await loaded({ comments });
    await openCard(world, 'x1');
    assert.deepEqual(world.messages().map((m) => m.dataset.commentId), ['x1', 'x2', 'x4', 'x3'],
        'the top-level comment first, then every reply by created time');
});

test('B22: the conversation belongs to the viewport, not the comments column', async () => {
    const world = await loaded({ comments: FIXTURE });
    await openCard(world, 'r1');
    assert.equal(world.sheet().parentNode, world.doc.body, 'the scrim is a child of the body');
    assert.equal(world.doc.getElementById('comments').contains(world.sheet()), false,
        'nothing in the section can clip or offset the dialog');
});

test('B23: the top-level comment stands unboxed and every reply wears a box', async () => {
    const world = await loaded({ comments: FIXTURE });
    await openCard(world, 'r1');
    const msgs = world.messages();
    assert.ok(msgs[0].classList.contains('sheet-root'), 'the root row is marked as the root');
    assert.equal(msgs[0].classList.contains('sheet-reply'), false, 'the root is not one of the boxed replies');
    msgs.slice(1).forEach((m) => {
        assert.ok(m.classList.contains('sheet-reply'), `${m.dataset.commentId} sits in a reply box`);
        assert.equal(m.classList.contains('sheet-root'), false, 'a reply is never the root');
    });
});

test('B24: a muted «پاسخ‌ها (N)» line divides the root from its replies', async () => {
    const world = await loaded({ comments: FIXTURE });
    await openCard(world, 'r1');
    const labels = world.sheetMessages().querySelectorAll('.sheet-replies-label');
    assert.equal(labels.length, 1, 'one divider per conversation');
    assert.equal(labels[0].textContent, 'پاسخ‌ها (۳)', 'the count is in Persian digits');
    assert.ok(labels[0].querySelector('svg'), 'the divider carries the reply arrow');

    world.sheet().querySelector('.comments-sheet-close').click();
    await world.flush();
    await openCard(world, 'r3');
    assert.equal(world.sheetMessages().querySelectorAll('.sheet-replies-label').length, 0,
        'a conversation without replies shows no divider');
});

test('B25: an answer to an answer quotes its parent above the header', async () => {
    const world = await loaded({ comments: FIXTURE });
    await openCard(world, 'r1');
    const rows = {};
    world.messages().forEach((m) => { rows[m.dataset.commentId] = m; });
    /* a2 answers a1, whose author is the translator, so the role stands in
       for a personal name — without the «پاسخ» the row header uses and
       without the «به» the composer target carries. */
    const quote = rows['a2'].querySelector('.sheet-quote');
    assert.ok(quote, 'the reply-to-reply row carries the quote');
    assert.equal(quote.querySelector('.sheet-quote-name').textContent, 'مترجم اثر');
    assert.equal(quote.querySelector('.sheet-quote-text').textContent, 'پاسخ مترجم');
    assert.equal(quote.dataset.id, 'a1', 'the quote points at its parent');
    assert.equal(rows['a2'].querySelector('.sheet-reply-to'), null, 'the old addressee line is gone');

    const staffParent = [
        { id: 'n1', name: 'خواننده‌ی یک', text: 'ریشه', date: '۱ شهریور', timestamp: 1000, parentId: null, likes: 0, role: null }
    ];
    const staffExpected = {
        translator: 'مترجم اثر',
        author: 'نویسنده‌ی اثر',
        editor: 'ویراستار اثر',
        admin: 'نشر اسب'
    };
    Object.keys(staffExpected).forEach((role, i) => {
        staffParent.push({ id: `s${i}`, name: 'همکار', text: 'پاسخ رسمی', date: '۲ شهریور',
            timestamp: 2000 + i, parentId: 'n1', likes: 0, role });
        staffParent.push({ id: `q${i}`, name: 'خواننده‌ی دو', text: 'پاسخِ آن پاسخ', date: '۳ شهریور',
            timestamp: 3000 + i, parentId: `s${i}`, likes: 0, role: null });
    });
    const staffWorld = await loaded({ comments: staffParent });
    await openCard(staffWorld, 'n1');
    const byRole = {};
    staffWorld.messages().forEach((m) => { byRole[m.dataset.commentId] = m; });
    Object.keys(staffExpected).forEach((role, i) => {
        assert.equal(byRole[`q${i}`].querySelector('.sheet-quote-name').textContent, staffExpected[role],
            `${role} is addressed by its role, not by a name`);
    });

    const readerParent = [
        { id: 'k1', name: 'خواننده‌ی یک', text: 'ریشه', date: '۱ شهریور', timestamp: 1000, parentId: null, likes: 0, role: null },
        { id: 'k2', name: 'خواننده‌ی دو', text: 'پاسخِ یک خواننده', date: '۲ شهریور', timestamp: 2000, parentId: 'k1', likes: 0, role: null },
        { id: 'k3', name: 'خواننده‌ی سه', text: 'پاسخِ آن پاسخ', date: '۳ شهریور', timestamp: 3000, parentId: 'k2', likes: 0, role: null }
    ];
    const second = await loaded({ comments: readerParent });
    await openCard(second, 'k1');
    const more = {};
    second.messages().forEach((m) => { more[m.dataset.commentId] = m; });
    assert.equal(more['k3'].querySelector('.sheet-quote-name').textContent, 'خواننده‌ی دو',
        'a reader parent is named, not labelled');
    assert.equal(more['k3'].querySelector('.sheet-quote-text').textContent, 'پاسخِ یک خواننده',
        'the quote carries the parent text as its excerpt');
});

test('B26: an answer to the top-level comment carries no quote', async () => {
    const world = await loaded({ comments: FIXTURE });
    await openCard(world, 'r1');
    const msgs = world.messages();
    assert.equal(msgs[0].querySelector('.sheet-quote'), null, 'the root never shows a quote');
    ['a1', 'a3'].forEach((id) => {
        const row = msgs.find((m) => m.dataset.commentId === id);
        assert.equal(row.querySelector('.sheet-quote'), null,
            `${id} answers the root, so nothing extra is shown`);
    });
});

/* ----------------------------------------------------------------------
   Static contracts: the templates, the module and the stylesheet.
   ---------------------------------------------------------------------- */

const WORK = 'templates/template.html';
const MAG = 'templates/magazine_template.html';
const JS = 'js/src/09-interactive-comments-system.js';
const CSS = 'css/src/12-comments.css';

const sectionOf = (html) => {
    const a = html.indexOf('<!-- --- START: Comments Section --- -->');
    const b = html.indexOf('<!-- --- END: Comments Section --- -->');
    assert.notEqual(a, -1);
    assert.notEqual(b, -1);
    return html.slice(a, b);
};

test('S1: both templates carry the new header and the closed write box', () => {
    for (const file of [WORK, MAG]) {
        const section = sectionOf(read(file));
        assert.ok(section.includes('id="comments-write-btn"'), `${file}: write action`);
        assert.ok(section.includes('نوشتن دیدگاه'), `${file}: write action wording`);
        assert.ok(section.includes('id="comments-count"'), `${file}: count slot`);
        assert.ok(section.includes('id="comment-form-wrapper" hidden'), `${file}: the form waits closed`);
        assert.ok(section.includes('id="comment-submit"'), `${file}: the submit button is addressable`);
    }
});

test('S2: every existing Persian string in the section survives verbatim', () => {
    for (const file of [WORK, MAG]) {
        const section = sectionOf(read(file));
        for (const s of [
            'دیدگاه خوانندگان', 'نام شما', 'دیدگاه شما', 'ثبت دیدگاه',
            'لطفاً دیدگاه خود را بنویسید…', 'در حال بارگذاری دیدگاه‌ها...'
        ]) {
            assert.ok(section.includes(s), `${file} keeps «${s}»`);
        }
    }
});

test('S3: the module drops the tree and keeps the role labels', () => {
    const js = read(JS);
    for (const gone of ['در پاسخ به', 'thread-connector', 'reply-target', 'nested-comments-wrapper', 'replying-badge']) {
        assert.equal(js.includes(gone), false, `the module no longer carries ${gone}`);
    }
    for (const kept of ['پاسخ مترجم اثر', 'پاسخ نویسنده‌ی اثر', 'پاسخ ویراستار اثر', 'پاسخ نشر اسب']) {
        assert.ok(js.includes(kept), `role label kept: ${kept}`);
    }
    for (const placeholder of ['گفت‌وگو', 'پاسخ خود را بنویسید…', 'همه‌ی', 'مترجم پاسخ داده']) {
        assert.ok(js.includes(placeholder), `listed placeholder present: ${placeholder}`);
    }
});

test('S4: the stylesheet is variables only, clamps at three lines, and clears the nav', () => {
    const css = read(CSS);
    for (const gone of ['.thread-connector', '.reply-target', '.nested-comments-wrapper', '.replies-toggle', '.replying-badge']) {
        assert.equal(css.includes(gone), false, `tree rule removed: ${gone}`);
    }
    assert.ok(/-webkit-line-clamp:\s*3/.test(css), 'previews clamp at three lines');
    assert.ok(/height:\s*86%/.test(css), 'the mobile sheet stands at 86 percent');
    assert.ok(/z-index:\s*var\(--z-drawer\)/.test(css), 'the sheet sits above the bottom nav, below the login box');
    assert.ok(/env\(safe-area-inset-bottom/.test(css), 'the composer respects the home indicator');
    assert.equal(/#[0-9a-fA-F]{3,8}\b|rgba?\(|hsla?\(/.test(css), false,
        'no color literals: every hue comes from the site variables');
});

test('S5: the open sheet owns the screen — no floating button, no container ring, one-line title', () => {
    const css = read(CSS);
    assert.ok(/body:has\(\.comments-sheet-overlay\.active\) \.back-to-top[\s\S]*?visibility:\s*hidden/.test(css),
        'the back-to-top button yields while the sheet is open');
    assert.ok(/\.comments-sheet:focus-visible\s*\{\s*outline:\s*none/.test(css),
        'the dialog container does not wear the global focus ring');
    assert.ok(/@media \(max-width: 600px\)\s*\{\s*\.comments-title\s*\{\s*font-size:\s*1\.15rem/.test(css),
        'the section title fits one line on a phone');
});

test('S6: an official answer is ochre text on a warmer surface, nothing else', () => {
    const css = read(CSS);
    const block = css.slice(css.indexOf('/* Official answers'), css.indexOf('.comments-sheet-status'));
    assert.ok(block.length > 100, 'the official block was found');
    assert.equal(/border-inline-start/.test(block), false, 'no coloured side border on an official answer');
    for (const role of ['admin', 'author', 'translator', 'editor']) {
        assert.equal(new RegExp(`\\.${role}-reply[^}]*\\bcolor:`).test(block), false,
            `${role} keeps the ochre label, not its own hue`);
    }
    assert.ok(/\.sheet-role-label\s*\{[^}]*color:\s*color-mix\(in srgb,\s*var\(--clr-ochre\)\s+\d+%,\s*var\(--text-primary\)\)/.test(block),
        'the role label wears the site ochre, in both themes');
    assert.ok(/\.official-message\s*\{[^}]*background:\s*color-mix\(in srgb,\s*var\(--clr-ochre\)/.test(block),
        'the slightly warmer surface stays');
});

test('S7: on a desktop the conversation is a dialog over the whole viewport', () => {
    const css = read(CSS);
    const base = css.slice(css.indexOf('.comments-sheet-overlay {'), css.indexOf('.comments-sheet-overlay.active {'));
    assert.ok(/position:\s*fixed/.test(base) && /inset:\s*0/.test(base), 'the scrim covers the viewport');
    assert.ok(/justify-content:\s*center/.test(base), 'centered across');
    assert.ok(/background:\s*color-mix\(in srgb,\s*var\(--charcoal-dark\)/.test(base), 'the page dims behind it');

    const desktop = css.slice(css.indexOf('@media (min-width: 768px)'));
    assert.ok(/\.comments-sheet-overlay\s*\{[^}]*align-items:\s*center/, 'centered down');
    assert.ok(/\.comments-sheet\s*\{[^}]*width:\s*min\(560px/, 'about 560px wide');
    assert.ok(/max-height:\s*80vh/.test(desktop), 'capped against the viewport, not the scrim');
    assert.ok(/backdrop-filter:\s*blur/.test(desktop), 'the page behind frosts, so the dialog reads in dark mode too');
});

test('S8: the five owner-approved strings are final copy, not placeholders', () => {
    const js = read(JS);
    assert.equal(/owner placeholders/i.test(js), false, 'the copy is approved, not provisional');
    assert.ok(js.includes('`${toPersianDigits(replies.length)} پاسخ'), 'the reply count');
    assert.ok(js.includes("'مترجم پاسخ داده'"), 'the translator flag in the same chip');
    assert.ok(js.includes('`همه‌ی ${toPersianDigits(roots.length)} دیدگاه`'), 'the all-comments pill');
    assert.ok(js.includes("'گفت‌وگو'"), 'the dialog title');
    assert.ok(js.includes("'پاسخ خود را بنویسید…'"), 'the composer placeholder');
    for (const file of [WORK, MAG]) {
        assert.ok(sectionOf(read(file)).includes('>نوشتن دیدگاه<'), `${file}: the write action`);
    }
});

const ruleBody = (css, selector) => {
    const at = css.indexOf(`${selector} {`);
    assert.notEqual(at, -1, `${selector} is styled`);
    return css.slice(at + selector.length + 1, css.indexOf('}', at));
};

const remOf = (css, selector) => {
    const body = ruleBody(css, selector);
    const m = body.match(/font-size:\s*([\d.]+)rem/);
    assert.ok(m, `${selector} declares a font size in rem`);
    return Number(m[1]);
};

test('S9: the root is bare, the replies are boxed, the divider is muted and the quote is ochre', () => {
    const css = read(CSS);
    const root = ruleBody(css, '.sheet-root');
    assert.equal(/background/.test(root), false, 'the root wears no box');
    assert.equal(/border/.test(root), false, 'not even a border');
    assert.ok(remOf(css, '.sheet-root .comment-author') > remOf(css, '.sheet-reply .comment-author'),
        'the root name reads larger than a reply name');
    assert.ok(remOf(css, '.sheet-root .comment-body') > remOf(css, '.sheet-reply .comment-body'),
        'the root text reads larger than a reply body');

    const reply = ruleBody(css, '.sheet-reply');
    assert.ok(/background:\s*color-mix\(/.test(reply), 'a reply sits on a light background');
    assert.ok(/border-radius:/.test(reply), 'the reply box is rounded');
    assert.ok(/padding-inline-start:\s*\d/.test(reply), 'indented from the start side, so it flips with the script');

    assert.ok(/var\(--text-secondary\)/.test(ruleBody(css, '.sheet-replies-label')),
        'the divider is muted, not a headline');
    assert.ok(/border-inline-start:\s*2px solid var\(--clr-ochre\)/.test(ruleBody(css, '.sheet-quote')),
        'the quote wears the ochre side rule');
    assert.ok(/var\(--clr-ochre\)/.test(ruleBody(css, '.sheet-quote-name')),
        'the quoted name is ochre');
});

test('S10: the new strings are the owner wording, nothing invented', () => {
    const js = read(JS);
    assert.ok(js.includes('`پاسخ‌ها (${toPersianDigits(replies.length)})`'), 'the divider string');
    assert.ok(js.includes('`به ${nameOrRole(target)}`'), 'the composer target line');
    for (const gone of ['در پاسخ به', 'توسط']) {
        assert.equal(js.includes(gone), false, `no invented wording: ${gone}`);
    }
});