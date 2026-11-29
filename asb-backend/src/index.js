import { DurableObject } from "cloudflare:workers";
import { renderAdminNotice, isTwinRename, isFirstNamingRename } from "./admin-notices.mjs";

// ==========================================================================
// DURABLE OBJECTS: ArticleStats & SiteStats (Phase 2 Implementation)
// ==========================================================================

export class ArticleStats extends DurableObject {
    constructor(ctx, env) {
        super(ctx, env);
    }

    async fetch(request) {
        const body = await request.json();
        let stats = (await this.ctx.storage.get("stats")) || {
            views: 0, likes: 0, title: "", author: "", cover: "", date: "", likedBy: {}
        };
        if (!stats.likedBy) stats.likedBy = {};

        if (body.op === "seed") {
            const seeded = { ...body.stats };
            if (!seeded.likedBy) seeded.likedBy = {};
            await this.ctx.storage.put("stats", seeded);
            const { likedBy, seenBy, ...pub } = seeded;
            return new Response(JSON.stringify(pub), { headers: { "Content-Type": "application/json" } });
        }

        let changed = false;

        if (body.op === "view") {
            /* The guard against counting the same reader twice within an hour
               used to be a Workers KV write -- one for every new view. The free
               tier allows a thousand writes a day, and a crawler that runs
               JavaScript arrives with an empty localStorage every single time,
               so crawlers alone could spend the whole allowance and take the
               comments, the newsletter and the bans down with it.

               The same guard lives here now. Durable Object storage is not
               metered against KV, and this object is already being written to on
               this very request, so the guard costs nothing at all. */
            const now = Date.now();
            const seen = stats.seenBy || {};
            const visitor = body.visitorId || "";
            const fromIp = body.clientIP || "";

            const done = () => {
                const { likedBy: _l, seenBy: _s, byIp: _b, ...alreadyCounted } = stats;
                return new Response(JSON.stringify(alreadyCounted), { headers: { "Content-Type": "application/json" } });
            };

            if (visitor && seen[visitor] && now - seen[visitor] < 3600000) return done();

            /* visitorId comes from the browser, so a script can mint a fresh one
               for every request and pump the figure as high as it likes. The
               address it comes from is harder to change, so the same address
               may add at most a few views an hour to any one work.

               Not one -- a few. Iranian readers share carrier addresses in
               large numbers, and a limit of one would quietly lose most of a
               real audience to protect against a rare fake one.

               This lives here rather than in a KV rate-limit key on purpose:
               KV writes are the scarce thing, and this object is already being
               written to on this request. */
            const byIp = stats.byIp || {};
            if (fromIp && fromIp !== "unknown") {
                for (const k of Object.keys(byIp)) {
                    if (now - byIp[k].at > 3600000) delete byIp[k];
                }
                const rec = byIp[fromIp];
                if (rec && rec.n >= 6) { stats.byIp = byIp; await this.ctx.storage.put("stats", stats); return done(); }
                byIp[fromIp] = rec ? { n: rec.n + 1, at: rec.at } : { n: 1, at: now };
                stats.byIp = byIp;
            }

            // Stale entries go as we pass. The map stays the size of one hour of
            // readers instead of growing for ever.
            for (const k of Object.keys(seen)) {
                if (now - seen[k] > 3600000) delete seen[k];
            }
            if (visitor) seen[visitor] = now;

            stats.seenBy = seen;
            stats.views += 1;
            changed = true;
        } else if (body.op === "like") {
            const visitor = body.visitorId;
            const alreadyLiked = !!stats.likedBy[visitor];
            if (body.action === "unlike") {
                if (alreadyLiked) {
                    stats.likes = Math.max(0, stats.likes - 1);
                    delete stats.likedBy[visitor];
                }
            } else {
                if (!alreadyLiked) {
                    stats.likes += 1;
                    stats.likedBy[visitor] = Date.now();

                    /* A Durable Object key holds 128 KB, and this object is written
                       whole on every view. likedBy was never pruned, so the most
                       loved work on the site would be the first to stop counting
                       anything at all -- likes and views together.

                       Past the cap the oldest marks are dropped. The count itself
                       is never touched; all that is lost is the memory of who,
                       which only decides whether someone may take a like back. */
                    const keys = Object.keys(stats.likedBy);
                    if (keys.length > 2000) {
                        keys.sort((a, b) => (stats.likedBy[a] || 0) - (stats.likedBy[b] || 0));
                        for (const old of keys.slice(0, keys.length - 2000)) delete stats.likedBy[old];
                    }
                }
            }
            changed = true;
        }

        /* A work's title, author and cover used to be written from whatever
           the browser sent with a like or a view, and neither of those asks
           who is calling. One unauthenticated request could therefore rename
           any work on the front page and point its cover at any image on the
           internet, and the nightly rebuild preferred the stored value, so it
           stayed renamed.
           These now come from data/books.json, which this site builds from its
           own markdown. Nothing a reader sends can reach them. */
        if (body.op === "meta") {
            if (body.title) { stats.title = body.title; changed = true; }
            if (body.author) { stats.author = body.author; changed = true; }
            if (body.cover) { stats.cover = body.cover; changed = true; }
            if (body.date) { stats.date = body.date; changed = true; }
        }

        if (changed) await this.ctx.storage.put("stats", stats);

        // Bookkeeping, not figures anyone should read.
        const { likedBy, seenBy, byIp, ...publicStats } = stats;
        return new Response(JSON.stringify(publicStats), { headers: { "Content-Type": "application/json" } });
    }
}

export class SiteStats extends DurableObject {
    constructor(ctx, env) {
        super(ctx, env);
    }

    async fetch(request) {
        const body = await request.json();

        if (body.op === "seed") {
            await this.ctx.storage.put("top", body.data);
            return new Response(JSON.stringify(body.data), { headers: { "Content-Type": "application/json" } });
        }

        let topList = (await this.ctx.storage.get("top")) || { topViews: [], topLikes: [] };

        if (body.op === "update") {
            const item = body.item;
            /* A view whose catalogue lookup missed (a stale copy of
               books.json somewhere on the way) arrives without title or
               cover. It must not wipe the ones the list already holds. */
            const known = topList.topViews.concat(topList.topLikes).find(i => i.url === item.url);
            if (known) {
                if (!item.title || item.title === "بدون عنوان") item.title = known.title || item.title;
                if (!item.cover || /\.jpe?g$/i.test(item.cover)) item.cover = known.cover || item.cover;
                if (!item.author) item.author = known.author || "";
            }
            let viewsArray = topList.topViews.filter(i => i.url !== item.url);
            viewsArray.push(item);
            viewsArray.sort((a, b) => b.views - a.views);
            topList.topViews = viewsArray.slice(0, 10);

            let likesArray = topList.topLikes.filter(i => i.url !== item.url);
            likesArray.push(item);
            likesArray.sort((a, b) => b.likes - a.likes);
            topList.topLikes = likesArray.slice(0, 10);

            await this.ctx.storage.put("top", topList);
        }

        return new Response(JSON.stringify(topList), { headers: { "Content-Type": "application/json" } });
    }
}

/* ==========================================================================
   CommentsDO
   Every comment on one page lives in one Durable Object.

   Why this exists: the old code kept the whole comment list in a single KV
   key and did read - change - write on every add, like and delete. Two people
   commenting in the same second both read the same list, both wrote their own
   version, and the second write erased the first. That is a lost comment, and
   nothing in the logs would ever show it.

   A Durable Object is the fix Cloudflare provides for exactly this. There is
   only ever one instance per name in the whole world, and requests to it are
   handled one at a time. Read - change - write inside it is safe.

   The KV key is still read once, the first time a page's object is used, so
   comments written before this change are carried over without a migration
   step. After that the object is the only copy that matters.
   ========================================================================== */
export class CommentsDO extends DurableObject {
    constructor(ctx, env) {
        super(ctx, env);
        this.env = env;
    }

    async load(url) {
        let list = await this.ctx.storage.get("comments");
        if (list) return list;

        // First use: take whatever the old KV key holds, then remember that
        // the hand-over has happened even when the key was empty.
        let seeded = [];
        try {
            seeded = (await this.env.ASB_DATA.get(`comments_${url}`, { type: "json" })) || [];
        } catch (e) {
            seeded = [];
        }
        await this.ctx.storage.put("comments", seeded);
        return seeded;
    }

    async save(list) {
        await this.ctx.storage.put("comments", list);
    }

    async fetch(request) {
        const body = await request.json();
        const url = body.url || "";
        let list = await this.load(url);

        const ok = (payload) => new Response(JSON.stringify(payload), {
            headers: { "Content-Type": "application/json" }
        });

        const removeWithChildren = (id) => {
            const doomed = new Set([id]);
            let grew = true;
            while (grew) {
                grew = false;
                for (const c of list) {
                    if (c.parent_id && doomed.has(c.parent_id) && !doomed.has(c.id)) {
                        doomed.add(c.id);
                        grew = true;
                    }
                }
            }
            list = list.filter(c => !doomed.has(c.id));
        };

        switch (body.op) {
            case "list":
                return ok({ comments: list });

            case "add":
                list.push(body.comment);
                await this.save(list);
                return ok({ comments: list, added: body.comment });

            case "like": {
                const target = list.find(c => c.id === body.id);
                if (!target) return ok({ error: "not_found" });
                target.likes = target.likes || 0;
                target.liked_by = target.liked_by || [];
                const already = target.liked_by.includes(body.visitorId);
                if (body.action === "unlike") {
                    if (already) {
                        target.likes = Math.max(0, target.likes - 1);
                        target.liked_by = target.liked_by.filter(v => v !== body.visitorId);
                    }
                } else if (!already) {
                    target.likes += 1;
                    target.liked_by.push(body.visitorId);
                }
                await this.save(list);
                return ok({ likes: target.likes });
            }

            case "deleteByToken": {
                const target = list.find(c => c.id === body.id && c.delete_token === body.token);
                if (!target) return ok({ error: "unauthorized" });
                removeWithChildren(body.id);
                await this.save(list);
                return ok({ success: true });
            }

            case "deleteById": {
                const exists = list.some(c => c.id === body.id);
                if (!exists) return ok({ error: "not_found" });
                removeWithChildren(body.id);
                await this.save(list);
                return ok({ success: true });
            }

            case "patch": {
                const target = list.find(c => c.id === body.id);
                if (!target) return ok({ error: "not_found" });
                if (typeof body.status === "string") target.status = body.status;
                if (typeof body.content === "string") target.content = body.content;
                await this.save(list);
                return ok({ comment: target });
            }

            /* Account deletion happens in Postgres, not here. The cron asks
               for this op after the account is gone: the comment and the
               author's chosen name stay, the link to the account does not. */
            case "scrubUser": {
                let changed = 0;
                for (const c of list) {
                    if (c.user_id === body.userId) {
                        c.user_id = null;
                        changed++;
                    }
                }
                if (changed) await this.save(list);
                return ok({ changed });
            }

            default:
                return ok({ comments: list });
        }
    }
}

function getCommentsStub(env, articleUrl) {
    const id = env.COMMENTS_DO.idFromName(articleUrl);
    return env.COMMENTS_DO.get(id);
}

// One place that knows how to talk to a CommentsDO, so no caller has to
// remember the shape of the request.
async function commentsOp(env, articleUrl, payload) {
    const stub = getCommentsStub(env, articleUrl);
    const res = await stub.fetch("https://do/", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ url: articleUrl, ...payload })
    });
    if (payload.op === "scrubUser" && !res.ok) {
        throw new Error(`commentsOp HTTP ${res.status}`);
    }
    return res.json();
}

/* A work whose address changed keeps its history: views, likes and comments
   are stored under the address they were first counted at, so the new
   address is read and written under the old key. Add a line here whenever a
   published work's folder is renamed (and a 301 in vercel.json). */
/* The site's catalogue, asked for with a query that changes every ten
   minutes. The CDN in front of the site (Arvan) keeps files far longer than
   the site asks, and once served the worker a copy hours old -- the popular
   lists then lost their titles. A changing query is a different file to the
   CDN, so the worker always reads one at most ten minutes old. */
const booksJsonUrl = () => `https://www.asbpub.ir/data/books.json?v=${Math.floor(Date.now() / 600000)}`;

const URL_ALIASES = {
    // 2026-11-15: the author folder lost its o-acute (quim-monzó -> quim-monzo).
    '/main/short-story/single/quim-monzo/dos-ramos-de-rosas': '/main/short-story/single/quim-monz%C3%B3/dos-ramos-de-rosas',
};
const aliasUrl = (u) => URL_ALIASES[u] || u;

function getArticleStatsStub(env, articleUrl) {
    const id = env.ARTICLE_STATS_DO.idFromName(articleUrl);
    return env.ARTICLE_STATS_DO.get(id);
}

function isExcludedFromStats(urlStr) {
    return urlStr.includes('/magazine') || urlStr.includes('/creators');
}

/* The one place a work's title, author and cover may come from: the file this
   site builds from its own markdown. Held in KV for an hour so a busy evening
   of likes does not fetch it a thousand times, and a miss is not an error --
   the entry simply carries no title, which the homepage already tolerates. */
async function bookMeta(env, workUrl) {
    try {
        let books = null;
        const cached = await env.ASB_DATA.get("books:meta", { type: "json" }).catch(() => null);
        if (cached) {
            books = cached;
        } else {
            const res = await fetch(booksJsonUrl());
            if (!res.ok) return null;
            books = await res.json();
            await env.ASB_DATA.put("books:meta", JSON.stringify(books), { expirationTtl: 3600 }).catch(() => { });
        }
        if (!Array.isArray(books)) return null;
        /* A page reports the address its counters live under (the work's
           first address); books.json gives that as key, beside the short url. */
        return books.find(b => b && (b.key || b.url) === workUrl) || null;
    } catch (e) {
        return null;
    }
}

async function updateTopLists(env, currentUrl, currentStats) {
    if (isExcludedFromStats(currentUrl)) return;
    try {
        const id = env.SITE_STATS_DO.idFromName("global");
        const stub = env.SITE_STATS_DO.get(id);
        const meta = await bookMeta(env, currentUrl);
        const item = {
            url: currentUrl,
            title: (meta && meta.title) || currentStats.title || "بدون عنوان",
            author: (meta && meta.author) || currentStats.author || "",
            cover: (meta && meta.cover) || currentStats.cover || "",
            date: (meta && meta.date) || currentStats.date || "",
            views: currentStats.views || 0,
            likes: currentStats.likes || 0
        };
        await stub.fetch("https://do/", {
            method: "POST", headers: { "Content-Type": "application/json" },
            body: JSON.stringify({ op: "update", item })
        });
    } catch (e) {
        console.error("Failed to update top lists:", e);
    }
}

async function rebuildTopLists(env) {
    // Called from a background task and from the nightly schedule. If the
    // book list cannot be fetched there is nothing to rebuild, and throwing
    // here would surface as a 500 on a reader's page.
    let books = [];
    try {
        const res = await fetch(booksJsonUrl());
        if (!res.ok) return;
        books = await res.json();
    } catch (e) {
        return;
    }
    if (!Array.isArray(books) || books.length === 0) return;
    const results = [];
    for (const book of books) {
        try {
            /* The counter a page writes to is named after the address the
               browser sends, where a letter such as the o-acute in
               quim-monzo arrives percent-encoded. books.json holds it as a
               plain letter, so the name is put through the same URL parser
               before the lookup, or such a work reads 0 views here. */
            /* Counters are named after the work's first address (key); the
               short url is only what the archive cards carry. */
            const workKey = book.key || book.url;
            let statsName = workKey;
            try { statsName = new URL(workKey, "https://www.asbpub.ir").pathname.replace(/\/$/, '') || workKey; } catch (e) { }
            const id = env.ARTICLE_STATS_DO.idFromName(aliasUrl(statsName));
            const stub = env.ARTICLE_STATS_DO.get(id);
            const r = await stub.fetch("https://do/", { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ op: "read" }) });
            const stats = await r.json();
            results.push({ url: workKey, cardUrl: book.url, title: book.title || stats.title, author: book.author || stats.author, cover: book.cover || stats.cover, date: book.date || stats.date || '', views: stats.views || 0, likes: stats.likes || 0 });
        } catch (e) { }
    }
    const rankable = results.filter(r => !isExcludedFromStats(r.url));
    const topViews = [...rankable].sort((a, b) => b.views - a.views).slice(0, 10);
    const topLikes = [...rankable].sort((a, b) => b.likes - a.likes).slice(0, 10);
    const statsMap = {};
    for (const r of results) statsMap[r.cardUrl || r.url] = { views: r.views, likes: r.likes };
    await env.ASB_DATA.put("stats_map", JSON.stringify(statsMap), { expirationTtl: 86400 });
    const siteId = env.SITE_STATS_DO.idFromName("global");
    const siteStub = env.SITE_STATS_DO.get(siteId);
    await siteStub.fetch("https://do/", { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ op: "seed", data: { topViews, topLikes } }) });
}

/* The orders table has an "expired" status that nothing ever set, so every
   abandoned checkout stayed as pending_payment for ever. After three days a
   payment is not coming. Marking them keeps the reader's own transaction list
   honest -- "ناموفق" rather than a row that waits for a payment that will
   never arrive.

   Three days and not two: the office settles card-to-card payments by hand
   between 9 and 23, so an order that arrives on a Thursday evening is read on
   Saturday morning at the earliest, and a two-day sweep closed orders the
   reader had paid and the office had simply not reached yet. Those orders can
   be approved again -- see approveOrder -- but a window that stops producing
   them is worth more than the repair. */
const ORDER_EXPIRY_HOURS = 72;

async function expireStaleOrders(env) {
    const SUPABASE_URL = env.SUPABASE_URL;
    const SUPABASE_SERVICE_KEY = env.SUPABASE_SERVICE_KEY;
    if (!SUPABASE_URL || !SUPABASE_SERVICE_KEY) return;

    const cutoff = new Date(Date.now() - ORDER_EXPIRY_HOURS * 3600 * 1000).toISOString();
    try {
        await fetch(`${SUPABASE_URL}/rest/v1/orders?status=eq.pending_payment&created_at=lt.${encodeURIComponent(cutoff)}`, {
            method: "PATCH",
            headers: {
                "apikey": SUPABASE_SERVICE_KEY,
                "Authorization": `Bearer ${SUPABASE_SERVICE_KEY}`,
                "Content-Type": "application/json",
                "Prefer": "return=minimal"
            },
            body: JSON.stringify({ status: 'expired' })
        });
    } catch (e) {
        console.error("expireStaleOrders failed:", e);
    }
}

/* ==========================================================================
   Creator lane
   --------------------------------------------------------------------------
   A creator answers comments on their own work, in a one-to-one chat with the
   bot, and can do nothing else. They never see the private group, never see a
   comment on someone else's work, never see a comment moderation has not yet
   passed, and cannot delete, suspend or ban anything.

   Two tables carry this. work_creators is the map of which work belongs to
   whom, rewritten by build.py on every build from the frontmatter.
   creator_bot_access is the list of people allowed to speak and the role each
   speaks in -- filled by hand, one row per creator. New signups no longer land
   there: the panel binds creators through the creators table instead, and the
   Mini App's replies enter through POST /api/creator/reply, which re-derives
   the role from work_creators. This legacy lane keeps serving whoever is
   already in creator_bot_access.

   The role is read from that row and never from what the sender types, so a
   translator cannot decide to answer as the press.
   ========================================================================== */

const CREATOR_ROLE_NAMES = {
    author: 'نویسنده‌ی اثر',
    translator: 'مترجم اثر',
    editor: 'ویراستار اثر'
};

async function sbSelect(env, pathAndQuery) {
    if (!env.SUPABASE_URL || !env.SUPABASE_SERVICE_KEY) return [];
    try {
        const res = await fetch(`${env.SUPABASE_URL}/rest/v1/${pathAndQuery}`, {
            headers: {
                "apikey": env.SUPABASE_SERVICE_KEY,
                "Authorization": `Bearer ${env.SUPABASE_SERVICE_KEY}`
            }
        });
        if (!res.ok) return [];
        const data = await res.json();
        return Array.isArray(data) ? data : [];
    } catch (e) {
        return [];
    }
}

async function creatorByTelegramId(env, tgId) {
    if (!tgId) return null;
    const rows = await sbSelect(env,
        `creator_bot_access?telegram_user_id=eq.${encodeURIComponent(tgId)}&enabled=eq.true&select=*`);
    return rows[0] || null;
}

/* One command, four ways of typing it. Telegram rewrites a command the client
   recognises into "/name@botname", and it inserts a space or a newline
   depending on how the person pressed it -- and people type a full stop after
   the bot's name. So all four of these have to land on the same command:

       /translator  متن      /translator\nمتن
       /translator@asb_pub_bot  متن      /translator@asb_pub_bot\nمتن

   The handlers used to ask for a literal space with startsWith("/translator "),
   which quietly turned the other three into silence. Splitting the name from the
   body once, here, is what makes the space irrelevant. */
function splitCommand(raw) {
    let t = String(raw == null ? "" : raw).trim();
    t = t.replace(/^(\/\w+)@[a-zA-Z0-9_]+[.,:;!?؟،]*/i, '$1');
    const m = t.match(/^\/(\w+)(?:\s+([\s\S]*))?$/);
    if (!m) return { name: null, body: "" };
    return { name: m[1].toLowerCase(), body: String(m[2] || "").trim() };
}

async function workByUrl(env, workUrl) {
    if (!workUrl) return null;
    /* build.py stores the path as the markdown spells it, so a non-ASCII slug
       sits in the table raw. Every request that reaches this function has been
       through the URL API first, which percent-encodes that same path. Ask for
       both spellings, raw first; an ASCII path offers only one candidate. */
    const candidates = [workUrl];
    try {
        const decoded = decodeURIComponent(workUrl);
        if (decoded !== workUrl) candidates.push(decoded);
    } catch (e) { /* a malformed escape is not another spelling */ }
    /* A renamed work is keyed by its old address (URL_ALIASES) while the table
       holds the new one, so the new address is asked for too. */
    for (const [fresh, kept] of Object.entries(URL_ALIASES)) {
        if (candidates.includes(kept)) candidates.push(fresh);
    }
    for (const candidate of candidates) {
        const rows = await sbSelect(env,
            `work_creators?url=eq.${encodeURIComponent(candidate)}&select=*`);
        if (rows[0]) return rows[0];
    }
    return null;
}

/* The gate. A creator may speak on a work only where their own name stands in
   the field their own role names. The comparison is against the exact string
   build.py read out of the frontmatter; a work with two translators is split
   on the comma so both of them still match. */
function creatorOwnsWork(access, work) {
    if (!access || !work) return false;
    const field = String(work[access.role] || "").trim();
    if (!field) return false;
    const want = String(access.creator_name || "").trim();
    if (!want) return false;
    return field.split(/[،,]/).map(s => s.trim()).includes(want);
}

const escHtml = (str) => String(str == null ? "" : str)
    .replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');

/* Called when a comment is approved, never when it arrives. Moderation exists
   to catch abuse, and handing a creator the thing moderation was going to
   throw away would defeat it. Our own official replies are skipped, or every
   answer would bounce back to the person who wrote it.

   The people list comes from creators -- the rows the panel itself binds by
   telegram id -- and the role is read off THIS work, translator first, so a
   person who is an author on one book and a translator on another is notified
   under the right hat for each. Someone the work lists only as editor is not
   in this loop at all: the panel is for authors and translators.

   The creators bot only, with no fallback to the site's own token. A creator
   never spoke to @asb_pub_bot, so sending through it is a request that cannot
   be answered -- and because the send was swallowed by a catch, the office
   watched a comment go approved while the creator's chat stayed silent. The
   line «کد: comment:…» is what the panel bot parses back out of a reply, so it
   has to stay exactly the shape COMMENT_CODE expects in
   asb-creators-miniapp/tgcloud/handlers/message.js. */
async function notifyCreatorsOfComment(env, commentUrl, comment) {
    try {
        const botToken = env.CREATOR_BOT_TOKEN;
        if (!botToken) {
            await reportPushFailure(env, "CREATOR_BOT_TOKEN تنظیم نشده؛ دیدگاه به پدیدآورنده نرفت");
            return;
        }

        const work = await workByUrl(env, commentUrl);
        if (!work) return;

        const people = await sbSelect(env,
            `creators?telegram_user_id=not.is.null&select=full_name,telegram_user_id`);

        let parentContext = "";
        if (comment.parent_id) {
            const { comments = [] } = await commentsOp(env, commentUrl, { op: "list" });
            parentContext = replyParentContext(comments.find(p => p.id === comment.parent_id));
        }

        const missed = [];
        for (const person of people) {
            const want = String(person.full_name || "").trim();
            if (!want) continue;
            const nameIn = (field) => String(field || "").split(/[،,]/).map(s => s.trim()).includes(want);
            const role = nameIn(work.translator) ? 'translator' : nameIn(work.author) ? 'author' : null;
            if (!role) continue;
            const text =
                `💬 <b>دیدگاه جدیدی برای اثر «${escHtml(work.title)}» ثبت شد:</b>\n\n` +
                `👤 <b>${escHtml(comment.name)}</b>:\n` +
                `«${escHtml(comment.content)}»` + parentContext + `\n\n` +
                `↩︎ می‌توانید با ریپلای روی همین پیام، پاسخ خود را برای خواننده بنویسید یا از طریق پنل، بخش دیدگاه‌ها، اقدام کنید.\n` +
                `کد: <code>comment:${work.url}:${comment.id}</code>`;

            const res = await fetch(`https://api.telegram.org/bot${botToken}/sendMessage`, {
                method: "POST", headers: { "Content-Type": "application/json" },
                body: JSON.stringify({
                    chat_id: person.telegram_user_id,
                    text,
                    parse_mode: "HTML"
                })
            }).catch(() => null);
            if (!res || !res.ok) missed.push(`${want} ${res ? res.status : "بی‌پاسخ"}`);
        }
        if (missed.length) await reportPushFailure(env, `پیام دیدگاه به ${missed.length} پدیدآورنده نرفت: ${missed.join("، ")}`);
    } catch (e) {
        console.error("notifyCreatorsOfComment failed:", e);
    }
}
/* The «in reply to» line a creator notice carries when the approved comment
   answers another comment. It mirrors the office desk's parentContext: the
   parent's name -- or, for an official reply, the role label it speaks under --
   and the first sixty characters of its text. Empty for a top-level comment,
   which keeps that notice byte-for-byte as it was. */
function replyParentContext(parent) {
    if (!parent) return "";
    const label = parent.official_role
        ? (CREATOR_ROLE_NAMES[parent.official_role] || parent.name)
        : parent.name;
    const snippet = String(parent.content == null ? "" : parent.content).substring(0, 60);
    return `\n\n🔄 <b>در پاسخ به ${escHtml(label)}:</b>\n<i>${escHtml(snippet)}...</i>`;
}
/* The site account(s) behind an official reply's role on a work. work_creators
   names who holds the role; creator_accounts (migration 32) binds each name to
   a site user_id. An official reply carries no user_id of its own, so this is
   how a reader's reply reaches the creator who answered. Returns [] when no
   name is linked, and the caller then skips the push in silence. */
async function creatorUserIdsForRole(env, work, role) {
    if (!work || !role) return [];
    const field = role === "translator" ? work.translator : role === "author" ? work.author : null;
    if (!field) return [];
    const names = String(field).split(/[،,]/).map(s => s.trim()).filter(Boolean);
    const ids = [];
    for (const name of names) {
        const rows = await sbSelect(env,
            `creator_accounts?creator_name=eq.${encodeURIComponent(name)}&select=user_id`);
        for (const row of rows) {
            if (row && row.user_id && !ids.includes(row.user_id)) ids.push(row.user_id);
        }
    }
    return ids;
}
/* Web-push delivery for a single user -- at MODULE level, not inside the
   fetch handler's closure: the creator's private lane (which pings a reader
   when their comment gets an official answer) lives outside that closure and
   used to hit "sendWebPushToUser is not defined" AFTER the reply was already
   saved, reporting an error for a posted reply. */
/* One line per device for the single-user lane. The user prefix is the only
   identity allowed here: never the token, title, body, link or comment. */
const pushOutcomeLine = (userId, fields) => {
    try {
        console.log(JSON.stringify({ event: "push_send", u: String(userId || "").slice(0, 8), ...fields }));
    } catch (e) { /* a log line must never break a send */ }
};

async function sendWebPushToUser(envRef, userId, title, bodyText, linkUrl, kind) {
    /* SUPABASE_URL is a LOCAL of the fetch handler -- at module level the bare
       name does not exist, and the ReferenceError was swallowed by every catch
       on the way: every comment push since the hoist died in silence. The env
       rides in on envRef, exactly like the service key below. */
    try {
        if (!userId) {
            pushOutcomeLine(userId, { outcome: "skipped", reason: "no_user" });
            return;
        }
        if (await pushBlocked(envRef, userId, kind)) {
            pushOutcomeLine(userId, { outcome: "skipped", reason: "blocked" });
            return;
        }
        const rowsRes = await fetch(`${envRef.SUPABASE_URL}/rest/v1/push_subscriptions?user_id=eq.${encodeURIComponent(userId)}&select=fcm_token`, {
            headers: { "apikey": envRef.SUPABASE_SERVICE_KEY, "Authorization": "Bearer " + envRef.SUPABASE_SERVICE_KEY }
        });
        if (!rowsRes.ok) throw new Error("push subs lookup failed: " + rowsRes.status);
        const subs = await rowsRes.json();
        if (!Array.isArray(subs) || !subs.length) {
            pushOutcomeLine(userId, { outcome: "skipped", reason: "no_rows" });
            return;
        }
        const access = await fcmAccessToken(envRef);
        await Promise.all(subs.map(async (s) => {
            const payload = { token: s.fcm_token, title: title, body: bodyText, link: linkUrl };
            let fcmRes = null;
            let errText = "";
            try {
                fcmRes = await fetch("https://fcm.googleapis.com/v1/projects/asb-pub/messages:send", {
                    method: "POST",
                    headers: { "Authorization": "Bearer " + access, "Content-Type": "application/json" },
                    body: JSON.stringify({
                        message: {
                            token: s.fcm_token,
                            android: androidPush(title, bodyText, linkUrl),
                            webpush: {
                                notification: { title: title, body: bodyText, icon: "https://www.asbpub.ir/images/icons/asb-push-icon-v3.png", lang: "fa", dir: "rtl" },
                                fcm_options: { link: linkUrl }
                            }
                        }
                    })
                });
                if (fcmRes && fcmRes.ok) {
                    pushOutcomeLine(userId, { outcome: "sent", fcm_status: fcmRes.status });
                    return;
                }
                errText = fcmRes ? await fcmRes.text().catch(() => "") : "";
            } catch (e) {
                pushOutcomeLine(userId, { outcome: "failed", fcm_status: null, error_code: null });
                console.error("push send failed:", e);
                await reportPushFailure(envRef, `${title} — ${e && e.message ? e.message : e}`);
                return;
            }
            /* The single-user lane prunes only a structured UNREGISTERED with a
               valid payload: INVALID_ARGUMENT and SENDER_ID_MISMATCH are
               recorded in the outcome line but never delete a row here. */
            const failure = inspectFcmFailure(errText, payload);
            pushOutcomeLine(userId, { outcome: "failed", fcm_status: fcmRes ? fcmRes.status : null, error_code: failure.code });
            if (failure.code === "UNREGISTERED" && failure.payloadValid) {
                await fetch(`${envRef.SUPABASE_URL}/rest/v1/push_subscriptions?user_id=eq.${encodeURIComponent(userId)}&fcm_token=eq.${encodeURIComponent(String(s.fcm_token))}`, {
                    method: "DELETE",
                    headers: { "apikey": envRef.SUPABASE_SERVICE_KEY, "Authorization": "Bearer " + envRef.SUPABASE_SERVICE_KEY }
                }).catch(() => null);
            }
            console.error("push send failed:", new Error("FCM " + (fcmRes ? fcmRes.status : "no-response") + ": " + String(errText).slice(0, 100)));
            await reportPushFailure(envRef, `${title} — FCM ${fcmRes ? fcmRes.status : "no-response"}: ${String(errText).slice(0, 100)}`);
        }));
    } catch (e) {
        await reportPushFailure(envRef, `${title} — ${e && e.message ? e.message : e}`);
    }
}

/* A dead ping must never be silent again: the office hears exactly what
   failed and why, and the comment itself is untouched by any of this. */
async function reportPushFailure(envRef, detail) {
    try {
        if (!envRef.CHAT_ID || !envRef.BOT_TOKEN) return;
        await fetch(`https://api.telegram.org/bot${envRef.BOT_TOKEN}/sendMessage`, {
            method: "POST", headers: { "Content-Type": "application/json" },
            body: JSON.stringify({ chat_id: envRef.CHAT_ID, text: `🧯 اعلان ارسال نشد — ${String(detail).slice(0, 150)}` })
        });
    } catch (e) { /* the siren cannot ring the fire alarm */ }
}

async function pushBlocked(envRef, userId, kind) {
    if (!kind) return false;
    const col = kind === "comments" ? "notify_comments" : kind === "new_works" ? "notify_new_works" : kind === "preorder" ? "notify_preorder" : "notify_news";
    const r = await fetch(`${envRef.SUPABASE_URL}/rest/v1/push_prefs?${col}=eq.false&user_id=eq.${encodeURIComponent(userId)}&select=user_id`, {
        headers: { "apikey": envRef.SUPABASE_SERVICE_KEY, "Authorization": "Bearer " + envRef.SUPABASE_SERVICE_KEY }
    }).catch(() => null);
    if (!r || !r.ok) return false;
    const rows = await r.json().catch(() => null);
    return Array.isArray(rows) && rows.length > 0;
}

const pushPreview = (t) => {
    const x = String(t || "").replace(/\s+/g, " ").trim();
    return x.length > 80 ? x.slice(0, 80) + "…" : x;
};

/* A push body is the work's title and nothing else: notification text must
   never carry a reader's comment. A failed or empty lookup sends an empty
   body and never the comment. */
async function workTitleForPush(envRef, pageUrl) {
    try {
        const parsed = new URL(String(pageUrl || ""), "https://www.asbpub.ir");
        let path = parsed.pathname
            .replace(/\/index\.html$/, "")
            .replace(/\.html$/, "")
            .replace(/\/$/, "");
        if (!path) path = "/";
        /* build.py writes the filesystem path as it is, while a browser sends
           the same path percent-encoded. Ask for both spellings, raw first. */
        const candidates = [];
        try {
            const decoded = decodeURIComponent(path);
            if (decoded !== path) candidates.push(decoded);
        } catch (e) { /* a malformed escape is not a title */ }
        candidates.push(path);
        for (const candidate of candidates) {
            const work = await workByUrl(envRef, candidate);
            if (work) return typeof work.title === "string" ? work.title : "";
        }
        return "";
    } catch (e) {
        return "";
    }
}

/* Everything that arrives from outside the private group lands here. Almost
   all of it leaves in silence: an unknown sender gets no reply, no error, and
   no hint that this bot does anything at all. */
/* The outer half exists so that a failure is never silence. Anything thrown
   inside used to reach the worker's own catch, which answers Telegram with a
   500 and says nothing to the person waiting -- exactly what happened on the
   night Workers KV hit its daily ceiling and the rate-limit write below threw.
   A creator typed an answer, saw nothing at all, and had no way to know why. */
async function handleCreatorPrivateUpdate(env, botToken, update, ctx) {
    try {
        return await creatorPrivateLane(env, botToken, update, ctx);
    } catch (e) {
        console.error("creator lane failed:", e);
        try {
            const chat = update && update.message && update.message.chat;
            if (chat) {
                await fetch(`https://api.telegram.org/bot${botToken}/sendMessage`, {
                    method: "POST", headers: { "Content-Type": "application/json" },
                    body: JSON.stringify({
                        chat_id: chat.id,
                        text: "ثبت پاسخ با خطا روبه‌رو شد. لطفاً چند لحظه بعد دوباره تلاش کنید."
                            + (e && e.message ? `\n\n🔧 جزئیات فنی: ${escHtml(String(e.message).slice(0, 160))}` : "")
                    })
                });
            }
        } catch (e2) { /* nothing further to be done */ }
        return new Response("OK", { status: 200 });
    }
}

async function creatorPrivateLane(env, botToken, update, ctx) {
    const ok = () => new Response("OK", { status: 200 });

    const msg = update && update.message;
    if (!msg || !msg.text || !msg.chat) return ok();

    // Private chats only. If someone adds the bot to a group of their own,
    // nothing happens there.
    if (msg.chat.type !== 'private') return ok();

    const tgId = msg.from && msg.from.id;
    const text = String(msg.text).trim();

    const say = (t) => fetch(`https://api.telegram.org/bot${botToken}/sendMessage`, {
        method: "POST", headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
            chat_id: msg.chat.id, text: t, parse_mode: "HTML",
            reply_to_message_id: msg.message_id
        })
    }).catch(() => { });

    let access = await creatorByTelegramId(env, tgId);

    /* Registration no longer happens here: the invite-code door is gone, and
       creators sign up through the panel's own bot and its Mini App. Anyone
       who still holds an old code is pointed there; every other message from
       a stranger keeps meeting the silence it always met. */
    if (!access && /^\/start(\s|$)/.test(text)) {
        await say(
            "ثبت‌نام پدیدآورندگان از این‌جا برداشته شده‌است.\n\n" +
            "لطفاً در ربات «پدیدآورندگان نشر اسب» (@asb_pub_creators_bot) دستور /start را بفرستید، " +
            "یا در پنل پدیدآورندگان با نام کاربری و رمزی که از نشر گرفته‌اید وارد شوید.");
        return ok();
    }

    // Not a registered creator. Silence is the whole defence here.
    if (!access) return ok();

    if (text === '/start' || text === '/help') {
        await say(
            `برای پاسخ دادن به یک دیدگاه پیام همان دیدگاه را <b>ریپلای</b> کنید و ` +
            `جوابتان را بنویسید.\n\nدیدگاه‌های تازه‌ی آثار شما خودشان همین‌جا می‌آیند.\n\n` +
            `برای حذف یا ویرایش پاسخ‌هایتان: پیام «✅ پاسخ شما منتشر شد» یا پیام خود دیدگاه را ` +
            `ریپلای کنید با <code>/del</code> یا <code>/edit</code> و متن تازه — یا <code>/myreplies</code> را بزنید.`
        );
        return ok();
    }

    /* Every official reply this creator has ever written, latest first. The
       old success messages predate the code line, so this list is the only
       remaining handle on them: each item carries its own code, and a /del
       or /edit reply on it walks the normal path below. */
    if (text === '/myreplies' || (text === '/del' && !msg.reply_to_message)) {
        const roleCol = access.role === 'author' ? 'author' : access.role === 'translator' ? 'translator' : 'editor';
        let works = [];
        try {
            works = await sbSelect(env,
                `work_creators?${roleCol}=eq.${encodeURIComponent(access.creator_name)}&select=url,title`);
        } catch (e) { works = []; }
        const tell = (t) => fetch(`https://api.telegram.org/bot${botToken}/sendMessage`, {
            method: "POST", headers: { "Content-Type": "application/json" },
            body: JSON.stringify({ chat_id: msg.chat.id, text: t, parse_mode: "HTML" })
        }).catch(() => { });
        const mine = [];
        for (const w of (works || [])) {
            try {
                const { comments = [] } = await commentsOp(env, w.url, { op: "list" });
                for (const c of comments) {
                    if (c.official_role === access.role) mine.push({ w, c });
                }
            } catch (e) { /* one stuck work must not empty the list */ }
        }
        mine.sort((a, b) => (b.c.created_at || 0) - (a.c.created_at || 0));
        const top = mine.slice(0, 10);
        if (!top.length) {
            await say("تا حالا پاسخ رسمی‌ای ثبت نکرده‌اید.");
            return ok();
        }
        await tell(`🗒 پاسخ‌های رسمی شما (۱۰ مورد آخر) — روی هر کدام ریپلای بزنید: <code>/del</code> برای حذف، <code>/edit</code> و متن تازه برای ویرایش.`);
        for (const { w, c } of top) {
            await tell(
                `📖 ${escHtml(w.title || w.url)}\n` +
                `🗓 ${escHtml(String(c.persian_date || ''))}\n\n` +
                `${escHtml(pushPreview(String(c.content || '')))}\n\n` +
                `🔑 <b>کد:</b> <code>comment:${w.url}:${c.id}</code>`
            );
        }
        return ok();
    }

    const replied = msg.reply_to_message;
    if (!replied) {
        await say("برای پاسخ دادن، پیام همان دیدگاه را ریپلای کنید.");
        return ok();
    }

    /* The code has to come from a message this bot wrote. A hand-made
       look-alike would still be stopped by the ownership check below, but
       there is no reason to let it get that far. */
    if (!replied.from || !replied.from.is_bot) {
        await say("این پیام کد دیدگاه ندارد. برای پاسخ، حذف یا ویرایشْ پیامتان را روی «✅ پاسخ شما منتشر شد» بنویسید.");
        return ok();
    }

    const codeMatch = String(replied.text || "").match(/کد:\s*(comment:\S+:\S+)/);
    if (!codeMatch) {
        await say("این پیام کد دیدگاه ندارد. برای پاسخ، حذف یا ویرایشْ پیامتان را روی «✅ پاسخ شما منتشر شد» بنویسید.");
        return ok();
    }

    const parts = codeMatch[1].split(':');
    const commentUrl = parts[1];
    const targetId = parts[2];

    const work = await workByUrl(env, commentUrl);
    if (!creatorOwnsWork(access, work)) {
        await say("این اثر در فهرست آثار شما ثبت نشده‌است و امکان پاسخ‌گویی به آن را ندارید.");
        return ok();
    }

    /* Moderating one's own published replies, from the same private chat
       they were written in: reply to the message carrying the code with
       /del, or with "/edit and the new text". Reader comments are not
       touched here -- that moderation lives in the office lane. */
    const privCmd = splitCommand(text);
    if (privCmd.name === "del" || privCmd.name === "edit") {
        const { comments = [] } = await commentsOp(env, commentUrl, { op: "list" });
        let target = comments.find(c => c.id === targetId);
        /* Replying with /del or /edit to the READER's comment means "manage
           MY official reply under it" -- the natural gesture, since the only
           code-bearing message at hand in this chat is that notification. */
        if (target && (!target.official_role || target.official_role !== access.role)) {
            const mine = comments
                .filter(c => c.parent_id === target.id && c.official_role === access.role)
                .sort((a, b) => (b.created_at || 0) - (a.created_at || 0))[0];
            if (mine) target = mine;
        }
        if (!target) {
            await say("این دیدگاه از روی وبگاه برداشته شده‌است.");
            return ok();
        }
        if (!target.official_role || target.official_role !== access.role) {
            await say("پاسخ رسمی خودتان را پیدا نکردم. برای حذف یا ویرایش، پیام «✅ پاسخ شما منتشر شد» یا پیام خود دیدگاه را ریپلای کنید.");
            return ok();
        }
        if (privCmd.name === 'del') {
            await commentsOp(env, commentUrl, { op: "deleteById", id: target.id });
            await say("پاسخ رسمی شما حذف شد.");
            return ok();
        }
        const editBody = privCmd.body.toString().trim().substring(0, 3000);
        if (!editBody) {
            await say("متن تازه را بعد از /edit بنویسید.");
            return ok();
        }
        await commentsOp(env, commentUrl, { op: "patch", id: target.id, content: editBody });
        await say("پاسخ رسمی شما ویرایش شد.");
        return ok();
    }

    const bodyText = privCmd.body;
    if (!bodyText) {
        await say("لطفاً پاسختان را بنویسید.");
        return ok();
    }

    // A light brake, per creator. Twenty seconds is nothing for a human and
    // stops a runaway script.
    /* A brake, not a gate. It used to be neither: when the KV write threw --
       a daily quota, a bad minute at Cloudflare -- the whole reply was lost.
       A brake that cannot be applied should let the car through, not stop it. */
    const rlKey = `crl:${tgId}`;
    if (env.ASB_DATA) {
        try {
            if (await env.ASB_DATA.get(rlKey)) {
                await say("لطفاً چند لحظه صبر کنید و سپس پاسخ خود را ارسال کنید.");
                return ok();
            }
            await env.ASB_DATA.put(rlKey, "1", { expirationTtl: 20 });
        } catch (e) {
            console.error("creator rate-limit unavailable:", e);
        }
    }

    const { comments = [] } = await commentsOp(env, commentUrl, { op: "list" });
    const parent = comments.find(c => c.id === targetId);
    if (!parent) {
        await say("این دیدگاه از روی وبگاه برداشته شده‌است.");
        return ok();
    }

    const roleName = CREATOR_ROLE_NAMES[access.role] || 'پدیدآورنده';
    const timestamp = Date.now();
    const replyComment = {
        id: timestamp.toString(),
        url: commentUrl,
        name: roleName,
        content: String(bodyText).substring(0, 3000),
        persian_date: new Intl.DateTimeFormat('fa-IR', {
            year: 'numeric', month: 'long', day: 'numeric'
        }).format(new Date()),
        created_at: timestamp,
        status: 'approved',
        ip_address: "telegram-creator",
        delete_token: crypto.randomUUID(),
        parent_id: parent.id,
        likes: 0,
        liked_by: [],
        official_role: access.role
    };

    await commentsOp(env, commentUrl, { op: "add", comment: replyComment });
    /* Stage 2: a creator reply is auto-approved, so the parent
       comment's author (only them) hears about it right away. */
    if (parent && parent.user_id) {
        const parentPing = (async () => sendWebPushToUser(env, parent.user_id, `${CREATOR_ROLE_NAMES[access.role] || 'پدیدآورنده'} به دیدگاه شما پاسخ داده‌است.`, await workTitleForPush(env, "https://www.asbpub.ir" + commentUrl), "https://www.asbpub.ir" + commentUrl, "comments"))().catch((e) => console.error("push notify failed:", e));
        /* ctx rides the whole chain from the webhook handler; the guard is
           so this one line can never again kill a reply that was already
           saved (it used to: a comment from a logged-in reader and the
           undefined name threw after the add, the success message never
           went out, and the creator read an error for a posted reply). */
        if (ctx && typeof ctx.waitUntil === "function") ctx.waitUntil(parentPing);
    }


    await say(`✅ پاسخ شما منتشر شد.\n\n🔗 https://www.asbpub.ir${commentUrl}\n\n🔑 <b>کد:</b> <code>comment:${commentUrl}:${replyComment.id}</code>\n\nبرای حذف یا ویرایش این پاسخ، همین پیام را ریپلای کنید: <code>/del</code> یا <code>/edit</code> و متن تازه`);

    /* The group always sees what went out under the press's name, and gets the
       code with it, so /del still reaches this reply if it ever has to. */
    if (env.CHAT_ID) {
        await fetch(`https://api.telegram.org/bot${botToken}/sendMessage`, {
            method: "POST", headers: { "Content-Type": "application/json" },
            body: JSON.stringify({
                chat_id: env.CHAT_ID,
                text:
                    `✍️ <b>${escHtml(access.creator_name)}</b> (${escHtml(roleName)}) ` +
                    `به دیدگاهی روی «${escHtml(work.title)}» پاسخ داد:\n\n` +
                    `${escHtml(replyComment.content)}\n\n` +
                    `🔗 https://www.asbpub.ir${commentUrl}\n\n` +
                    `🔑 <b>کد:</b> <code>comment:${commentUrl}:${replyComment.id}</code>`,
                parse_mode: "HTML"
            })
        }).catch(() => { });
    }

    return ok();
}

// ==========================================================================
// ADMIN NOTICES: the bot_admin_notices outbox
//
// Supabase triggers write two kinds of news into this table -- a reader
// deleting their account, and a reader changing their name -- and this
// drain carries them to the notifications chat. Every run reads what is
// still unsent, sends each one to the chat, and only the rows Telegram
// actually accepted are marked sent; a failed send stays in the table and
// rides the next cron instead of being lost.
// ==========================================================================

async function drainBotAdminNotices(env) {
    if (!env.SUPABASE_URL || !env.SUPABASE_SERVICE_KEY || !env.BOT_TOKEN) {
        const missing = [
            !env.SUPABASE_URL ? "SUPABASE_URL" : "",
            !env.SUPABASE_SERVICE_KEY ? "SUPABASE_SERVICE_KEY" : "",
            !env.BOT_TOKEN ? "BOT_TOKEN" : ""
        ].filter(Boolean);
        console.error(`[drain] skip: missing ${missing.join(", ")}`);
        return;
    }
    /* The notices go to the quiet room, NOTICE_CHAT_ID, and fall back to the
       comments desk, CHAT_ID, when the room is unset.
       The publisher's private chat (ADMIN_CHAT_ID) is not used: sends from
       BOT_TOKEN to it fail with "chat not found". */
    const chatId = env.NOTICE_CHAT_ID || env.CHAT_ID;
    if (!chatId) {
        console.error("[drain] skip: no chat id (NOTICE_CHAT_ID and CHAT_ID are both unset)");
        return;
    }

    const svc = {
        "apikey": env.SUPABASE_SERVICE_KEY,
        "Authorization": `Bearer ${env.SUPABASE_SERVICE_KEY}`,
        "Content-Type": "application/json"
    };

    let rows = [];
    try {
        const res = await fetch(
            `${env.SUPABASE_URL}/rest/v1/bot_admin_notices?sent_at=is.null&order=created_at.asc&limit=20`,
            { headers: { "apikey": svc.apikey, "Authorization": svc.Authorization } }
        );
        if (!res.ok) {
            console.error(`[drain] SELECT failed: HTTP ${res.status}`);
            return;
        }
        rows = await res.json();
        if (!Array.isArray(rows)) {
            console.error("[drain] SELECT returned a non-array body");
            rows = [];
        }
    } catch (e) {
        console.error(`[drain] SELECT threw: ${e && e.name ? e.name : "unknown"}`);
        return;
    }
    if (!rows.length) {
        console.log("[drain] summary fetched=0 attempted=0 sent=0 failed=0 skipped=0 to_mark=0");
        return;
    }

    /* The clock and the calendar are two separate lines, never one: a line
       like "۱۴۰۵/۶/۱۱، ۰۰:۴۲:۴۷" reads as a muddle, while
       "ساعت: ... / تاریخ: ..." reads at a glance. Stamped in Tehran. */
    const clockOf = (t) => {
        try { return new Date(t).toLocaleTimeString("fa-IR", { timeZone: "Asia/Tehran", hour12: false }); } catch (e) { return "—"; }
    };
    const dayOf = (t) => {
        try { return new Date(t).toLocaleDateString("fa-IR", { timeZone: "Asia/Tehran" }); } catch (e) { return "—"; }
    };

    /* The rename used to be written into this outbox twice -- once by the
       trigger on auth.users and once by the sibling trigger on profiles --
       and the chat received the same news as a pair of near-identical
       messages. Only the first row of each identical pair travels; the twin
       is marked sent without a message of its own. */
    const seenRenames = [];

    const sentIds = [];
    const twinIds = [];
    let attempted = 0;
    let sentOk = 0;
    let failed = 0;
    let skipped = 0;
    for (const row of rows) {
        let text = "";

        if (isFirstNamingRename(row)) {
            /* The first naming already travels on the welcome hook; there is
               no old name to rename from. Mark it handled so it never retries. */
            sentIds.push(row.id);
            skipped++;
            continue;
        }
        if (isTwinRename(row, seenRenames)) {
            twinIds.push(row.id);
            skipped++;
            continue;
        }
        if (row.kind === "name_changed") seenRenames.push(row);

        text = renderAdminNotice(row, clockOf, dayOf);
        if (!text) {
            /* An unknown kind would never render, so it is marked read
               rather than being retried on every cron forever. */
            sentIds.push(row.id);
            skipped++;
            continue;
        }

        attempted++;
        try {
            const sent = await fetch(`https://api.telegram.org/bot${env.BOT_TOKEN}/sendMessage`, {
                method: "POST",
                headers: { "Content-Type": "application/json" },
                body: JSON.stringify({ chat_id: chatId, text, parse_mode: "HTML" })
            });
            if (sent.ok) {
                sentOk++;
                sentIds.push(row.id);
            } else {
                failed++;
                const tgErr = await sent.json().catch(() => ({}));
                const tgCode = (tgErr && tgErr.error_code) || "-";
                const tgDesc = String((tgErr && tgErr.description) || "")
                    .replaceAll(String(row.old_name || "\u0000"), "[name]")
                    .replaceAll(String(row.new_name || "\u0000"), "[name]")
                    .replaceAll(String(chatId), "[chat]")
                    .replace(/\S+@\S+/g, "[email]")
                    .replace(/\s+/g, " ")
                    .slice(0, 200);
                console.error(`[drain] send failed row=${row.id} kind=${row.kind} status=${sent.status} error_code=${tgCode} description=${tgDesc || "-"}`);
            }
        } catch (e) {
            failed++;
            console.error(`[drain] send threw row=${row.id} kind=${row.kind} error=${e && e.name ? e.name : "unknown"}`);
            // Left unsent on purpose: the next run picks it up again.
        }
    }

    /* The twins are marked sent even though no message carried them: their
       news already reached the chat in the first copy. */
    const markIds = sentIds.concat(twinIds);
    if (markIds.length) {
        await fetch(`${env.SUPABASE_URL}/rest/v1/bot_admin_notices?id=in.(${markIds.join(",")})`, {
            method: "PATCH",
            headers: svc,
            body: JSON.stringify({ sent_at: new Date().toISOString() })
        }).then((r) => {
            console.log(`[drain] mark PATCH: HTTP ${r.status} to_mark=${markIds.length}`);
        }).catch((e) => {
            console.error(`[drain] mark PATCH threw: ${e && e.name ? e.name : "unknown"}`);
        });
    } else {
        console.log("[drain] mark PATCH: skipped (no ids)");
    }
    console.log(`[drain] summary fetched=${rows.length} attempted=${attempted} sent=${sentOk} failed=${failed} skipped=${skipped} to_mark=${markIds.length}`);
}

/* The retention rule lives beside the outbox, in the database, so the only
   thing the Worker has to do is ask. Sent notices go after thirty days; a
   notice that never reached Telegram goes after ninety, which leaves plenty
   of room for a failed send to ride a later cron without keeping a name for
   ever. */
async function purgeBotAdminNotices(env) {
    if (!env.SUPABASE_URL || !env.SUPABASE_SERVICE_KEY) {
        console.error("[purge] skip: missing SUPABASE_URL or SUPABASE_SERVICE_KEY");
        return;
    }
    try {
        const res = await fetch(`${env.SUPABASE_URL}/rest/v1/rpc/purge_bot_admin_notices`, {
            method: "POST",
            headers: {
                "apikey": env.SUPABASE_SERVICE_KEY,
                "Authorization": `Bearer ${env.SUPABASE_SERVICE_KEY}`,
                "Content-Type": "application/json"
            },
            body: "{}"
        });
        if (!res.ok) {
            console.error(`[purge] RPC failed: HTTP ${res.status}`);
            return;
        }
        const removed = await res.json().catch(() => null);
        console.log(`[purge] removed=${Number.isFinite(removed) ? removed : "-"}`);
    } catch (e) {
        console.error(`[purge] threw: ${e && e.name ? e.name : "unknown"}`);
    }
}

/* Account deletion runs inside Postgres, so the comment stores and the
   per-account index are cleaned here, on the next cron, from the queue the
   auth.users trigger fills. The queue row is removed only after every
   indexed page has been scrubbed and the index is gone, so a failed pass is
   simply retried a minute later. */
async function scrubDeletedAccountComments(env) {
    if (!env.SUPABASE_URL || !env.SUPABASE_SERVICE_KEY) {
        console.error("[cleanup] skip: missing SUPABASE_URL or SUPABASE_SERVICE_KEY");
        return;
    }
    const svc = {
        "apikey": env.SUPABASE_SERVICE_KEY,
        "Authorization": `Bearer ${env.SUPABASE_SERVICE_KEY}`,
        "Content-Type": "application/json"
    };

    let rows = [];
    try {
        const res = await fetch(`${env.SUPABASE_URL}/rest/v1/account_cleanup_queue?select=user_id&order=created_at.asc&limit=25`, { headers: svc });
        if (!res.ok) {
            console.error(`[cleanup] SELECT failed: HTTP ${res.status}`);
            return;
        }
        rows = await res.json().catch(() => []);
        if (!Array.isArray(rows)) rows = [];
    } catch (e) {
        console.error(`[cleanup] SELECT threw: ${e && e.name ? e.name : "unknown"}`);
        return;
    }

    for (const row of rows) {
        const uid = row && row.user_id;
        if (!uid) continue;
        const idxKey = `myc:${uid}`;
        try {
            let entries = [];
            const raw = await env.ASB_DATA.get(idxKey);
            entries = raw ? JSON.parse(raw) : [];
            if (!Array.isArray(entries)) entries = [];

            for (const entry of entries) {
                if (!entry || !entry.u) continue;
                await commentsOp(env, String(entry.u), { op: "scrubUser", userId: uid });
            }
            await env.ASB_DATA.delete(idxKey);

            const deleted = await fetch(`${env.SUPABASE_URL}/rest/v1/account_cleanup_queue?user_id=eq.${encodeURIComponent(uid)}`, {
                method: "DELETE",
                headers: svc
            });
            if (!deleted.ok) throw new Error(`delete HTTP ${deleted.status}`);
            console.log(`[cleanup] scrubbed=${entries.length}`);
        } catch (e) {
            console.error(`[cleanup] retry: ${e && e.name ? e.name : "unknown"}`);
        }
    }
}

// ==========================================================================
// Shared push helpers (module scope: the broadcast Durable Object uses
// them too -- an alarm runs outside the fetch handler's scope).
// ==========================================================================

/* Persian counts for user-facing text: 0-20 are spelled out in words and
   anything above takes Persian digits. The bot's reports read like the
   site's copy: "پنج دستگاه موفق", "۴۵ دستگاه موفق". */
const FA_COUNT_WORDS = ["صفر", "یک", "دو", "سه", "چهار", "پنج", "شش", "هفت",
    "هشت", "نه", "ده", "یازده", "دوازده", "سیزده", "چهارده", "پانزده",
    "شانزده", "هفده", "هجده", "نوزده", "بیست"];

function faCount(n) {
    const v = Math.round(Number(n) || 0);
    if (v >= 0 && v <= 20) return FA_COUNT_WORDS[v];
    return String(v).replace(/\d/g, (d) => "۰۱۲۳۴۵۶۷۸۹"[d]);
}

/* The office writes the whole notification itself, like a native app: the
   first line of their message is the push TITLE, the remaining lines are
   the BODY -- the bot prepends nothing and invents nothing. When the first
   line is a bare URL it is peeled off as the tap-through link instead, and
   the NEXT line becomes the title. Web-push text and ZWNJ: Chromium's
   notification text pipeline drops U+200C on some devices (words weld:
   "هم‌اکنون" renders as "هماکنون") and renders U+200A as a plain visible
   gap. Neither substitute can reproduce a true ZWNJ there -- a device-level
   renderer limitation no site can override. The body is therefore passed
   through verbatim; the notification text keeps whatever the author typed. */
const PUSH_FALLBACK_LINK = "https://www.asbpub.ir/main/latest";
const PUSH_URL_ONLY_BODY = "برای مطالعه، لمس کنید.";

function parseBroadcastText(text) {
    const raw = String(text || "").replace(/\r\n/g, "\n").trim();
    let lines = raw.split("\n");
    let link = PUSH_FALLBACK_LINK;
    if (lines.length && /^https:\/\/\S+$/i.test((lines[0] || "").trim())) {
        link = lines[0].trim();
        lines = lines.slice(1);
    }
    const title = (lines[0] || "").trim();
    const body = lines.slice(1).join("\n").trim();
    return { link: link, title: title, body: body };
}

/* A reader-facing label for why one device's send failed -- it goes into
   the broadcast report's failed-subscriber list, next to the name. */
function fcmFailLabel(status, rawMsg) {
    const m = String(rawMsg || "").toLowerCase();
    if (m.includes("not found") || m.includes("unregistered") || status === 404) return "توکن منقضی یا نامعتبر";
    if (status === 429 || m.includes("quota")) return "محدودیت موقت سرویس";
    if (status === 401 || status === 403) return "خطای مجوز سرویس";
    if (status >= 500) return "خطای سرور سرویس اعلان";
    return "خطای نامشخص (کد " + faCount(status) + ")";
}

/* These caps sit below FCM's 4096-byte message ceiling. Their only job is
   pruning: a malformed broadcast must never look like a list of dead devices. */
const PUSH_MAX_TOKEN_CHARS = 512;
const PUSH_MAX_TITLE_BYTES = 1024;
const PUSH_MAX_BODY_BYTES = 2048;

function pushTextBytes(value) {
    try { return new TextEncoder().encode(String(value)).length; } catch (e) { return Infinity; }
}

function pushPayloadValid(payload) {
    const p = payload || {};
    if (typeof p.token !== "string" || !p.token.trim() || p.token.length > PUSH_MAX_TOKEN_CHARS) return false;
    if (typeof p.title !== "string" || pushTextBytes(p.title) > PUSH_MAX_TITLE_BYTES) return false;
    if (typeof p.body !== "string" || pushTextBytes(p.body) > PUSH_MAX_BODY_BYTES) return false;
    if (typeof p.link !== "string") return false;
    try {
        const link = new URL(p.link);
        if (link.protocol !== "https:") return false;
        const host = link.hostname.toLowerCase();
        return host === "asbpub.ir" || host.endsWith(".asbpub.ir");
    } catch (e) {
        return false;
    }
}

function fcmStructuredCode(rawText) {
    try {
        const parsed = JSON.parse(String(rawText || ""));
        const error = parsed && parsed.error;
        if (!error) return null;
        const codes = (Array.isArray(error.details) ? error.details : [])
            .map((detail) => detail && detail.errorCode)
            .filter((code) => typeof code === "string" && code)
            .map((code) => code.toUpperCase());
        const known = codes.find((code) => code === "UNREGISTERED" || code === "INVALID_ARGUMENT" || code === "SENDER_ID_MISMATCH");
        if (known) return known;
        if (codes.length) return codes[0];
        const status = typeof error.status === "string" ? error.status.toUpperCase() : "";
        return status === "UNREGISTERED" || status === "INVALID_ARGUMENT" || status === "SENDER_ID_MISMATCH" ? status : null;
    } catch (e) {
        return null;
    }
}

function inspectFcmFailure(rawText, payload) {
    return { code: fcmStructuredCode(rawText), payloadValid: pushPayloadValid(payload) };
}

/* The post-broadcast report: counts first, then the humans whose device
   did not get the message and why -- capped so one wide outage cannot
   flood the admin chat. */
function finalBroadcastReport(job) {
    let text = "✅ پیام شما پخش شد.\n\n"
        + `موفق: ${faCount(job.sent)} دستگاه\n`
        + `ناموفق: ${faCount(job.failed)} دستگاه`;
    const fails = Array.isArray(job.failures) ? job.failures : [];
    if (fails.length) {
        const shown = fails.slice(0, 20).map((f) => `• ${f.name} — ${f.reason}`);
        text += `\n\nفهرست مشترک‌های ناموفق:\n${shown.join("\n")}`;
        if (fails.length > 20) text += `\n… و ${faCount(fails.length - 20)} مورد دیگر`;
    }
    if (job.purged > 0) text += `\n🧹 ${faCount(job.purged)} توکن مرده هم از فهرست حذف شد.`;
    if (job.heldPrune > 0) text += `\n⚠️ ${faCount(job.heldPrune)} توکن خطای اعتبار داد، اما چون منشأ خطا احتمالاً پیام یا تنظیمات بود و نه دستگاه کاربر، حذف نشد.`;
    if (job.purgeLeft > 0) text += `\n⚠️ تلاش برای حذف ${faCount(job.purgeLeft)} توکن مُرده سه بار به خطا خورد و این توکن‌ها هنوز در فهرست مانده‌اند.`;
    return text;
}

/* -----------------------------------------------------------------------
   Web Push — Stage 1 plumbing (the FCM access token).
   FCM HTTP v1 by hand: an RS256 JWT signed with the service account's
   private key through SubtleCrypto, exchanged for an OAuth2 access token,
   then a plain fetch to messages:send. firebase-admin is not used: its
   http2 transport does not survive Workers, and this project keeps zero
   npm dependencies.

   This lives at module scope on purpose: the broadcast Durable Object's
   alarm sends its chunk with the same token, and an alarm runs outside
   the fetch handler's scope.
   ----------------------------------------------------------------------- */
/* The Android app's own notifications (ir.asbpub.app). A browser token
   reads only the webpush part of a message and an app token only this one,
   so every send carries both and each device shows its own. The link rides
   in data; the app opens it when the notification is tapped. */
function androidPush(title, body, link) {
    return {
        priority: "high",
        notification: { title: title, body: body, sound: "default" },
        data: { link: String(link || "https://www.asbpub.ir/") }
    };
}

async function fcmAccessToken(envRef) {
    if (envRef.ASB_DATA) {
        try {
            const cached = await envRef.ASB_DATA.get("fcm:access_token");
            if (cached) return cached;
        } catch (e) { /* a cache miss is not fatal */ }
    }
    const svc = JSON.parse(envRef.FIREBASE_SERVICE_ACCOUNT_KEY);
    const b64urlJson = (obj) => {
        const bytes = new TextEncoder().encode(JSON.stringify(obj));
        let bin = "";
        for (const b of bytes) bin += String.fromCharCode(b);
        return btoa(bin).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
    };
    const b64urlBytes = (buf) => {
        let bin = "";
        for (const b of new Uint8Array(buf)) bin += String.fromCharCode(b);
        return btoa(bin).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
    };
    const now = Math.floor(Date.now() / 1000);
    const head = b64urlJson({ alg: "RS256", typ: "JWT" });
    const body = b64urlJson({ iss: svc.client_email, scope: "https://www.googleapis.com/auth/firebase.messaging", aud: "https://oauth2.googleapis.com/token", iat: now, exp: now + 3600 });
    const pemBody = svc.private_key.replace(/-----[A-Z ]*-----/g, "").replace(/\s+/g, "");
    const der = Uint8Array.from(atob(pemBody), (c) => c.charCodeAt(0));
    const alg = { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" };
    const key = await crypto.subtle.importKey("pkcs8", der, alg, false, ["sign"]);
    const sig = await crypto.subtle.sign(alg, key, new TextEncoder().encode(head + "." + body));
    const jwt = head + "." + body + "." + b64urlBytes(sig);
    const tokRes = await fetch("https://oauth2.googleapis.com/token", {
        method: "POST",
        headers: { "Content-Type": "application/x-www-form-urlencoded" },
        body: new URLSearchParams({ grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer", assertion: jwt })
    });
    if (!tokRes.ok) throw new Error("fcm token exchange failed: " + tokRes.status);
    const tok = await tokRes.json();
    if (envRef.ASB_DATA) {
        try { await envRef.ASB_DATA.put("fcm:access_token", tok.access_token, { expirationTtl: 3300 }); } catch (e) { }
    }
    return tok.access_token;
}

/* -----------------------------------------------------------------------
   The broadcast Durable Object.

   Cloudflare's Free plan caps a single Worker invocation at 50 external
   subrequests. The old broadcast fired one FCM fetch per subscriber inside
   one Promise.all -- the send list would have started silently dying
   somewhere past the mid-forties. This object carries a broadcast instead:
   the webhook stores one job here, and an alarm walks the token list in
   chunks of 30 (every alarm is a fresh invocation with a fresh budget),
   ticking forward every two seconds until the list is done, then reporting
   the final count to the admin chat. One job at a time; /cancel sets a
   flag the next alarm honours.
   ----------------------------------------------------------------------- */
export class PushBroadcastDO extends DurableObject {
    constructor(ctx, env) {
        super(ctx, env);
    }

    async fetch(request) {
        const url = new URL(request.url);
        const json = (obj, status) => new Response(JSON.stringify(obj), { status: status || 200, headers: { "Content-Type": "application/json" } });

        if (request.method === "POST" && url.pathname === "/start") {
            const job = await request.json().catch(() => null);
            if (!job) return json({ started: false });
            const existing = await this.ctx.storage.get("job");
            if (existing) return json({ started: false, busy: true });
            const fresh = {
                title: String(job.title || ""), body: String(job.body || ""),
                link: String(job.link || PUSH_FALLBACK_LINK),
                /* Each recipient carries its device token and the display
                   name the failure report should use for it. */
                entries: Array.isArray(job.entries)
                    ? job.entries.map((e) => ({
                        token: String(e && e.token ? e.token : ""),
                        name: String(e && e.name ? e.name : "").trim() || "خواننده‌ی نشر اسب"
                    })).filter((e) => e.token)
                    : [],
                adminChat: String(job.adminChat || ""),
                cursor: 0, sent: 0, failed: 0, cancelled: false,
                failures: [],
                /* Tokens FCM reports as unregistered are queued here and
                   deleted from push_subscriptions on the next alarm pass --
                   18 deletes + 30 sends stay inside the 50-subrequest
                   ceiling of the Free plan. Permanent INVALID_ARGUMENT and
                   SENDER_ID_MISMATCH wait in suspect until the job's final
                   report can decide, so a uniform failure never mass-prunes. */
                dead: [], purged: 0, purgeLeft: 0, heldPrune: 0,
                suspect: []
            };
            await this.ctx.storage.put("job", fresh);
            await this.ctx.storage.setAlarm(Date.now() + 2000);
            return json({ started: true, total: fresh.entries.length });
        }

        if (request.method === "POST" && url.pathname === "/cancel") {
            const job = await this.ctx.storage.get("job");
            if (!job) return json({ cancelled: false });
            job.cancelled = true;
            await this.ctx.storage.put("job", job);
            /* The next alarm sees the flag, stops the walk where it stands,
               and reports to the chat how far the send got. */
            await this.ctx.storage.setAlarm(Date.now() + 500);
            return json({ cancelled: true, delivered: job.sent });
        }

        return json({ error: "Not found" }, 404);
    }

    async alarm() {
        const job = await this.ctx.storage.get("job");
        if (!job) return;

        if (job.cancelled) {
            await this.ctx.storage.delete("job");
            if (job.adminChat) {
                await this.report(job.adminChat, `⏹ پخش لغو شد — ${faCount(job.sent)} دستگاه تا آن‌جا پیام گرفت.`);
            }
            return;
        }

        /* A job stored before this alarm shape existed may still be picked up
           after a deploy: default the newer fields instead of trusting them.
           Older dead entries were bare token strings. */
        if (!Array.isArray(job.dead)) job.dead = [];
        if (!Array.isArray(job.suspect)) job.suspect = [];
        if (!Number.isFinite(job.purged)) job.purged = 0;
        if (!Number.isFinite(job.purgeLeft)) job.purgeLeft = 0;
        if (!Number.isFinite(job.heldPrune)) job.heldPrune = 0;

        /* Dead tokens collected by earlier chunks are deleted from
           push_subscriptions here, before the next send pass: 18 deletes
           + 30 sends never pass the Free plan's 50-subrequest ceiling.
           A DELETE that keeps failing is retried for three passes, then
           dropped without being counted and reported in the final line. */
        if (job.dead.length) {
            const taken = job.dead.splice(0, 18);
            for (const item of taken) {
                const entry = typeof item === "string"
                    ? { token: item, tries: 0 }
                    : { token: String((item && item.token) || ""), tries: Number(item && item.tries) || 0 };
                if (!entry.token) continue;
                let removed = false;
                try {
                    const delRes = await fetch(`${this.env.SUPABASE_URL}/rest/v1/push_subscriptions?fcm_token=eq.${encodeURIComponent(entry.token)}`, {
                        method: "DELETE",
                        headers: { "apikey": this.env.SUPABASE_SERVICE_KEY, "Authorization": "Bearer " + this.env.SUPABASE_SERVICE_KEY }
                    });
                    removed = !!delRes && delRes.ok;
                } catch (e) {
                    removed = false;
                }
                if (removed) job.purged += 1;
                else if (entry.tries + 1 < 3) job.dead.push({ token: entry.token, tries: entry.tries + 1 });
                else job.purgeLeft += 1;
            }
        }

        const CHUNK = 30;
        const chunk = job.entries.slice(job.cursor, job.cursor + CHUNK);
        if (!chunk.length) {
            this.releaseSuspects(job);
            if (job.dead.length) {
                /* Only cleanup remains: keep the job one more pass. */
                await this.ctx.storage.put("job", job);
                await this.ctx.storage.setAlarm(Date.now() + 1000);
                return;
            }
            await this.ctx.storage.delete("job");
            if (job.adminChat) {
                await this.report(job.adminChat, finalBroadcastReport(job));
            }
            return;
        }

        let access;
        try {
            access = await fcmAccessToken(this.env);
        } catch (e) {
            /* A token hiccup must not burn the job: retry the same chunk. */
            await this.ctx.storage.setAlarm(Date.now() + 15000);
            return;
        }

        const payload = { title: job.title, body: job.body, link: job.link };
        const outcomes = await Promise.all(chunk.map(async (entry) => {
            try {
                const res = await fetch("https://fcm.googleapis.com/v1/projects/asb-pub/messages:send", {
                    method: "POST",
                    headers: { "Authorization": "Bearer " + access, "Content-Type": "application/json" },
                    body: JSON.stringify({
                        message: {
                            token: entry.token,
                            android: androidPush(job.title, job.body, job.link),
                            webpush: {
                                notification: { title: job.title, body: job.body, icon: "https://www.asbpub.ir/images/icons/asb-push-icon-v3.png", lang: "fa", dir: "rtl" },
                                fcm_options: { link: job.link }
                            }
                        }
                    })
                });
                if (res.ok) return null;
                /* A failed device is recorded as a human + a reason, not a
                   bare number: the report answers "who did not get it?" */
                const raw = await res.text().catch(() => "");
                let msg = "";
                try {
                    const err = JSON.parse(raw);
                    if (err && err.error && err.error.message) msg = String(err.error.message);
                } catch (e) { }
                const failure = inspectFcmFailure(raw, { token: entry.token, ...payload });
                return {
                    name: entry.name,
                    reason: fcmFailLabel(res.status, msg),
                    code: failure.code,
                    payloadValid: failure.payloadValid,
                    token: entry.token
                };
            } catch (e) {
                return { name: entry.name, reason: "خطای شبکه در ارسال", code: null, payloadValid: false, token: entry.token };
            }
        }));
        const fails = outcomes.filter(Boolean);
        job.sent += chunk.length - fails.length;
        job.failed += fails.length;
        for (const f of fails) {
            if (job.failures.length < 200) job.failures.push({ name: f.name, reason: f.reason });
            if (!f.payloadValid) continue;
            if (f.code === "UNREGISTERED") {
                if (job.dead.length < 500) job.dead.push({ token: f.token, tries: 0 });
            } else if (f.code === "INVALID_ARGUMENT" || f.code === "SENDER_ID_MISMATCH") {
                if (job.suspect.length < 500) job.suspect.push({ token: f.token, code: f.code });
            }
        }
        job.cursor += chunk.length;

        if (job.cursor >= job.entries.length) {
            this.releaseSuspects(job);
            if (job.dead.length) {
                await this.ctx.storage.put("job", job);
                await this.ctx.storage.setAlarm(Date.now() + 1000);
                return;
            }
            await this.ctx.storage.delete("job");
            if (job.adminChat) {
                await this.report(job.adminChat, finalBroadcastReport(job));
            }
        } else {
            await this.ctx.storage.put("job", job);
            await this.ctx.storage.setAlarm(Date.now() + 2000);
        }
    }

    /* INVALID_ARGUMENT and SENDER_ID_MISMATCH suspects are pruned only when
       something was delivered and they are a minority of all attempts:
       a uniform or majority failure is a payload/project problem, not a
       list of dead devices. */
    releaseSuspects(job) {
        if (!Array.isArray(job.suspect) || !job.suspect.length) return;
        const suspects = job.suspect;
        job.suspect = [];
        const attempts = (job.sent || 0) + (job.failed || 0);
        if ((job.sent || 0) > 0 && suspects.length * 2 <= attempts) {
            for (const suspect of suspects) {
                if (job.dead.length >= 500) { job.heldPrune += 1; continue; }
                job.dead.push({ token: suspect.token, tries: 0 });
            }
            return;
        }
        job.heldPrune += suspects.length;
    }

    async report(chatId, text) {
        const token = this.env.NOTIFICATIONS_BOT_TOKEN;
        if (!token || !chatId) return;
        await fetch(`https://api.telegram.org/bot${token}/sendMessage`, {
            method: "POST", headers: { "Content-Type": "application/json" },
            body: JSON.stringify({ chat_id: chatId, text })
        }).catch(() => { });
    }
}

// ==========================================================================
// MAIN WORKER
// ==========================================================================

/* A reader's admin status is asked on page load, on every paid work they open,
   and on every gift they issue. The list changes by hand in a dashboard and
   almost never, so a minute of memory per isolate is enough -- and short enough
   that removing somebody from the list takes effect without a deploy. Kept
   outside fetch on purpose: inside, it would be rebuilt for every request and
   would remember nothing. */
const SITE_ADMIN_CACHE = new Map();
const SITE_ADMIN_TTL = 60 * 1000;

export default {
    async fetch(request, env, ctx) {
        const BOT_TOKEN = env.BOT_TOKEN;
        if (!BOT_TOKEN) throw new Error("BOT_TOKEN is missing from Cloudflare Secrets.");

        const CHAT_ID = env.CHAT_ID;
        if (!CHAT_ID) throw new Error("CHAT_ID is missing from Cloudflare Secrets.");

        /* Two groups, two jobs. CHAT_ID is the comments desk: it answers the
           /del, /edit, /approve commands, so it has to stay a chat a human is
           sitting in. NOTICE_CHAT_ID is where the news that nobody acts on goes:
           newsletter signups and cancellations, new accounts, name changes, the
           contact form. Those used to land on the desk and bury the comments
           under a column of "عضو تازه" lines nobody can act on.

           Falling back to CHAT_ID rather than to nowhere: an unset variable is a
           typo, and a typo should not silently swallow a subscriber. */
        const NOTICE_CHAT_ID = env.NOTICE_CHAT_ID || CHAT_ID;

        const SUPABASE_URL = env.SUPABASE_URL;
        const SUPABASE_ANON_KEY = env.SUPABASE_ANON_KEY;
        const SUPABASE_SERVICE_KEY = env.SUPABASE_SERVICE_KEY;

        const ALLOWED_ORIGINS = [
            "https://www.asbpub.ir",
            "https://asbpub.ir"
        ];
        const requestOrigin = request.headers.get("Origin") || "";
        const corsHeaders = {
            "Access-Control-Allow-Origin": ALLOWED_ORIGINS.includes(requestOrigin) ? requestOrigin : ALLOWED_ORIGINS[0],
            "Access-Control-Allow-Methods": "GET, POST, OPTIONS, DELETE, PATCH",
            "Access-Control-Allow-Headers": "Content-Type, Authorization",
            "Vary": "Origin",
        };

        if (request.method === "OPTIONS") {
            return new Response(null, { headers: corsHeaders });
        }

        const url = new URL(request.url);
        const path = url.pathname;

        /* Two doors reach this Worker, and they disagree about who is calling.

           Through www.asbpub.ir the request is rewritten by Vercel, so the
           address that connects here is Vercel's egress rather than the reader's.
           Keyed on that, every reader in the country shared one rate-limit
           bucket: one script could spend it and a paying stranger would be told
           to wait. On that path Vercel writes the reader's address into
           x-vercel-forwarded-for, and it overwrites the header instead of
           forwarding an outer proxy's value, so the caller cannot choose it.

           The other door is the workers.dev address, which Telegram's webhooks
           use. Nothing there sets the Vercel headers, and a caller who sent them
           anyway would be picking their own key -- so on that door they are
           ignored and cf-connecting-ip, the address Cloudflare saw connect, is
           the key.

           An address is used only when it parses as a public IPv4 or IPv6
           literal. A forwarded list is often "client, proxy, proxy", and taking
           its leftmost entry blindly lets a private or loopback value from any
           hop become the key, which would put everybody behind a NAT back into
           the shared bucket this exists to break up. */
        const isPublicIp = (host) => {
            if (host.includes(":")) {
                if (!/^[0-9a-f:]+$/.test(host)) return false;
                if (host.includes(":::")) return false;
                if ((host.startsWith(":") && !host.startsWith("::"))
                    || (host.endsWith(":") && !host.endsWith("::"))) return false;
                const halves = host.split("::");
                if (halves.length > 2) return false;
                const groups = host.split(":").filter((g) => g !== "");
                if (groups.some((g) => g.length > 4)) return false;
                /* Eight groups written out, or fewer with one "::" standing in
                   for the rest. Anything else is not an address, and a string
                   this cannot recognise must not become the key a brake counts
                   against: whoever can choose the key can choose a fresh one on
                   every request. */
                if (halves.length === 2 ? groups.length > 7 : groups.length !== 8) return false;
                if (host === "::" || host === "::1") return false;
                if (/^f[cd]/.test(host)) return false;
                if (/^fe[89ab]/.test(host)) return false;
                if (/^ff/.test(host)) return false;
                return true;
            }
            if (!/^\d{1,3}(\.\d{1,3}){3}$/.test(host)) return false;
            const parts = host.split(".").map(Number);
            if (parts.some((n) => !Number.isInteger(n) || n > 255)) return false;
            const [a, b] = parts;
            if (a === 0 || a === 10 || a === 127) return false;
            if (a === 100 && b >= 64 && b <= 127) return false;
            if (a === 169 && b === 254) return false;
            if (a === 172 && b >= 16 && b <= 31) return false;
            if (a === 192 && (b === 0 || b === 168)) return false;
            if (a === 198 && (b === 18 || b === 19 || b === 51)) return false;
            if (a === 203 && b === 0) return false;
            if (a >= 224) return false;
            return true;
        };
        /* One bucket per reader, not per spelling of the reader: the mapped form
           an IPv6 socket hands up for an IPv4 caller is normalised to the dotted
           quad, and IPv6 is folded to lower case. */
        const firstPublicIp = (header) => {
            for (const part of String(header || "").split(",")) {
                const trimmed = part.trim().replace(/^\[|\]$/g, "");
                if (!trimmed) continue;
                const host = trimmed.toLowerCase().replace(/^::ffff:(?=\d)/, "");
                if (isPublicIp(host)) return host;
            }
            return "";
        };
        const viaVercel = request.headers.get("x-vercel-forwarded-for") !== null
            || request.headers.get("x-vercel-id") !== null;
        const clientIP = (viaVercel ? (
            firstPublicIp(request.headers.get("x-vercel-forwarded-for"))
            || firstPublicIp(request.headers.get("x-real-ip"))
            || firstPublicIp(request.headers.get("x-forwarded-for"))
        ) : "")
            || request.headers.get("cf-connecting-ip")
            || "unknown";

        /* On-demand drain of the admin notices outbox, so a test or an urgent
           read never waits for the next cron. Guarded by HOOK_SECRET:
           /api/bot/admin-notices/drain?secret=...  */
        if (path === "/api/bot/admin-notices/drain") {
            const secret = url.searchParams.get("secret") || request.headers.get("x-hook-secret") || "";
            if (!env.HOOK_SECRET || secret !== env.HOOK_SECRET) {
                return new Response(JSON.stringify({ error: "forbidden" }), {
                    status: 403, headers: { "Content-Type": "application/json" }
                });
            }
            const countPending = async () => {
                try {
                    const peek = await fetch(
                        `${env.SUPABASE_URL}/rest/v1/bot_admin_notices?sent_at=is.null&select=id`,
                        { headers: { "apikey": env.SUPABASE_SERVICE_KEY, "Authorization": `Bearer ${env.SUPABASE_SERVICE_KEY}` } }
                    );
                    if (!peek.ok) return -1;
                    const rows = await peek.json();
                    return Array.isArray(rows) ? rows.length : -1;
                } catch (e) { return -1; }
            };
            const pendingBefore = await countPending();
            await drainBotAdminNotices(env);
            const remaining = await countPending();
            return new Response(JSON.stringify({ ok: true, pending_before: pendingBefore, remaining }), {
                headers: { "Content-Type": "application/json" }
            });
        }

        const escTg = (str) => (str || "").replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');

        /* A comment record used to carry the writer's real address, for ever,
           in the object and in your Telegram history. It kept it so that two
           comments from the same person could be recognised -- and a short
           fingerprint does that just as well, while telling nobody who they are.
           The real address is kept for thirty days, separately, only so that the
           block button has something to block. */
        const hashIp = async (ip) => {
            if (!ip || ip === "unknown") return "unknown";
            /* No literal fallback for the salt. A fingerprint taken under a
               string that sits in the source is one anybody who can read the
               source can recompute from an address, which is exactly what the
               fingerprint is here to prevent -- and it would be
               indistinguishable from a real one, so the leak would never
               announce itself. A missing salt is a deployment mistake, and it is
               answered with a 500 on the one route that stores a fingerprint
               rather than quietly storing a guessable one. */
            if (!env.IP_SALT) throw new Error("IP_SALT is not set");
            const data = new TextEncoder().encode(`${env.IP_SALT}:${ip}`);
            const digest = await crypto.subtle.digest("SHA-256", data);
            return [...new Uint8Array(digest)].slice(0, 8)
                .map(b => b.toString(16).padStart(2, "0")).join("");
        };

        /* Every access type that means "this person may read the work". A
           bookmark ('saved') is deliberately absent: saving a work for later
           must never unlock it. This is the same list the paywall policy in
           Supabase uses, and the two must not drift apart.
           'creator' is the author's or translator's own copy of their work --
           minted by a database trigger off a registry the publisher fills in by
           hand, never off a name the account holder types about themselves. */
        const READING_ACCESS = ["purchase", "gift", "subscription", "admin", "promo", "creator"];

        /* The reading accesses a real order replaces. A gift or a promo code opens
           the same door, but it is not money the publisher received and the row
           carries no order behind it -- while the sale, the ledger line and the
           reader's own shelf all hang off order_id. A purchase already earned
           stays a purchase, and what an office handed out (subscription, admin) is
           nobody's to rewrite from a checkout. */
        const GIFTED_ACCESS = ["gift", "promo"];

        /* Granting access used to be written out by hand in three places, and
           each one asked the same wrong question first: "is there any
           entitlements row for this person and this work?" A bookmark is such a
           row. So a reader who saved a work to read later and then paid for it
           tripped that check, the grant was skipped, and the paywall stayed shut
           on a completed order. The unique key is (user_id, content_slug), so a
           plain insert on top of a bookmark fails with a conflict instead.

           One helper for all three. It lifts a bookmark to real access rather
           than tripping over it, and it never downgrades access somebody
           already has. */
        const grantEntitlement = async (userId, slug, accessType, orderId, provenance) => {
            if (!userId || !slug || !SUPABASE_SERVICE_KEY) return false;
            const svcHeaders = {
                "apikey": SUPABASE_SERVICE_KEY,
                "Authorization": `Bearer ${SUPABASE_SERVICE_KEY}`,
                "Content-Type": "application/json"
            };
            /* Where a gift row came from. Both halves are written only when they
               are actually known, and never cleared again below: a gifted door
               that loses its gift_code_id is a door whose provenance nobody can
               recover once the code has been spent. */
            const marks = {};
            if (provenance && provenance.giftCodeId) marks.gift_code_id = provenance.giftCodeId;
            if (provenance && provenance.senderName) marks.sender_name = provenance.senderName;

            const lookup = await fetch(`${SUPABASE_URL}/rest/v1/entitlements?user_id=eq.${encodeURIComponent(userId)}&content_slug=eq.${encodeURIComponent(slug)}&select=id,access_type`, {
                headers: svcHeaders
            }).catch(() => null);
            if (!lookup || !lookup.ok) return false;
            const rows = await lookup.json().catch(() => null);
            const current = Array.isArray(rows) && rows.length ? rows[0] : null;

            if (current && READING_ACCESS.includes(current.access_type)) {
                /* The door is already open, so the reader needs nothing -- but a
                   gifted row under a paid order is the ledger's missing line, and
                   this is the only place both facts are in one hand. */
                const lift = accessType === "purchase" && orderId && GIFTED_ACCESS.includes(current.access_type);
                if (!lift) return true;
                const upgraded = await fetch(`${SUPABASE_URL}/rest/v1/entitlements?id=eq.${encodeURIComponent(current.id)}`, {
                    method: "PATCH",
                    headers: svcHeaders,
                    body: JSON.stringify({ access_type: "purchase", order_id: orderId })
                }).catch(() => null);
                return !!(upgraded && upgraded.ok);
            }

            if (current) {
                /* A bookmark, lifted in place. The row keeps its id, so the
                   reader's own shelf and notes do not have to be moved. */
                const patch = { access_type: accessType, ...marks };
                if (orderId) patch.order_id = orderId;
                const lifted = await fetch(`${SUPABASE_URL}/rest/v1/entitlements?id=eq.${encodeURIComponent(current.id)}`, {
                    method: "PATCH",
                    headers: svcHeaders,
                    body: JSON.stringify(patch)
                }).catch(() => null);
                return !!(lifted && lifted.ok);
            }

            const fresh = { user_id: userId, content_slug: slug, access_type: accessType, ...marks };
            if (orderId) fresh.order_id = orderId;
            const made = await fetch(`${SUPABASE_URL}/rest/v1/entitlements`, {
                method: "POST",
                headers: svcHeaders,
                body: JSON.stringify(fresh)
            }).catch(() => null);
            return !!(made && made.ok);
        };

        /* ======================================================================
           Gifting (Stage 3A).

           A gift is an ordinary sale whose door is left shut. The money is
           booked the moment the office approves -- the publisher and the creator
           are paid exactly as in any other order, because the sender really did
           pay -- and instead of an entitlements row the order mints a code. The
           recipient redeems it, and only then does a row appear, carrying
           gift_code_id and sender_name so the provenance survives.

           Every write here happens with the service key. The browser holds a
           SELECT grant and nothing more, which is what stops a hand-made request
           from un-spending a gift by setting its status back to pending.
           ====================================================================== */

        /* The alphabet drops the four shapes that get mistyped off a receipt or
           a screenshot: no zero, no one, no letter that looks like either. It is
           the same set the CHECK constraint in 30_hadyeh.sql accepts, so a code
           this generates is always a code the database will hold. */
        const GIFT_ALPHABET = "23456789ABCDEFGHJKMNPQRSTUVWXYZ";
        const GIFT_CODE_RE = /^GIFT-[23456789ABCDEFGHJKMNPQRSTUVWXYZ]{4}-[23456789ABCDEFGHJKMNPQRSTUVWXYZ]{4}$/;

        /* A code is a bearer secret, so it is drawn from the runtime's CSPRNG
           and not from Math.random(), which is seeded predictably. 256 is not a
           multiple of 31, so bytes from 248 up are thrown away rather than
           folded in: folding would make the first eight symbols likelier than
           the rest, and a skew is a hint. */
        const GIFT_CUTOFF = 256 - (256 % GIFT_ALPHABET.length);

        const giftBlock = () => {
            let out = "";
            while (out.length < 4) {
                for (const b of crypto.getRandomValues(new Uint8Array(8))) {
                    if (out.length === 4) break;
                    if (b < GIFT_CUTOFF) out += GIFT_ALPHABET[b % GIFT_ALPHABET.length];
                }
            }
            return out;
        };

        const makeGiftCode = () => `GIFT-${giftBlock()}-${giftBlock()}`;

        /* Codes are typed by hand, so the shape a reader types is forgiven even
           though the shape stored is not: spaces and hyphens are folded, letters
           are raised, and the two separators are put back. A code pasted from a
           message with a non-breaking space in it then still reads. */
        const normaliseGiftCode = (raw) => {
            const bare = String(raw || "").toUpperCase().replace(/[\s\u00A0\u200B_-]/g, "");
            const body = bare.startsWith("GIFT") ? bare.slice(4) : bare;
            if (!/^[23456789ABCDEFGHJKMNPQRSTUVWXYZ]{8}$/.test(body)) return "";
            return `GIFT-${body.slice(0, 4)}-${body.slice(4)}`;
        };

        /* The five sentences a reader meets. Kept in one object because the same
           words are needed by three routes and a bot, and a gift that tells a
           reader two different things depending on which door they came through
           is a gift nobody trusts.

           Two of them end at the billing chat, because a reader holding a code
           that will not work has nothing left to try: the sender's money is
           already spent, so a dead end is a loss, not an inconvenience. A wrong
           code says so, and so does a failure on our side -- the one difference
           a reader can act on is whether to check what they typed or ask for
           help. */
        const BILLING_SUPPORT = "در صورت بروز مشکل، لطفاً به پشتیبانی نشر اسب پیام دهید: https://t.me/asb_pub_billing";
        const GIFT_TEXTS = {
            invalid: `کد هدیه معتبر نیست. ${BILLING_SUPPORT}`,
            used: "این کد هدیه پیش از این استفاده شده‌است.",
            owned: "این اثر پیش از این در کتابخانه‌ی شما قرار گرفته‌است.",
            signIn: "برای دریافت هدیه، ابتدا وارد حساب کاربری خود شوید.",
            systemError: `دریافت هدیه انجام نشد. ${BILLING_SUPPORT}`,
            slow: "لطفاً چند لحظه صبر کنید و دوباره تلاش کنید."
        };

        /* The five faces 41-gift-card.js draws. The browser owns the palette;
           the Worker only owns the name, so a theme the database accepts is a
           theme the card can actually wear. */
        const GIFT_THEMES = ["night", "paper", "ochre", "blue", "red"];

        /* Every route that reads a code asks for the same columns, including
           the ones this phase added. Kept here rather than beside one route
           because the bots read codes too. */
        const GIFT_FIELDS = "id,code,order_id,content_slug,tier,currency,amount,sender_user_id,sender_name,recipient_name,recipient_email,message,is_publisher_gift,status,redeemed_by,redeemed_at,created_at,card_theme,source,edited_at,revoked_at";

        const giftSvcHeaders = () => ({
            "apikey": SUPABASE_SERVICE_KEY,
            "Authorization": `Bearer ${SUPABASE_SERVICE_KEY}`,
            "Content-Type": "application/json"
        });

        /* The work's own words for a gift screen: what it is called, who wrote
           it, who carried it into Persian, and its cover. books.json is the only
           source the site builds from, and bookMeta() above already keeps it in
           KV for an hour, so this rides on that cache rather than fetching the
           list again. A miss is not an error: the code still redeems, the screen
           just says less.

           The translator travels as their own field rather than baked into
           `workCreator`, because the gift card joins the two with «·» and the
           word «ترجمه‌ی» in the middle -- and a card that reads the author out of
           a string it has to unpick is a card that will one day print the unpicking. */
        const giftWorkMeta = async (env, slug) => {
            try {
                let books = await env.ASB_DATA.get("books:meta", { type: "json" }).catch(() => null);
                if (!Array.isArray(books)) {
                    const res = await fetch(booksJsonUrl());
                    if (!res.ok) return { title: slug, workCreator: "", workTranslator: "", cover: "" };
                    books = await res.json();
                    if (Array.isArray(books)) {
                        await env.ASB_DATA.put("books:meta", JSON.stringify(books), { expirationTtl: 3600 }).catch(() => { });
                    }
                }
                const b = Array.isArray(books) ? books.find(x => x && x.slug === slug) : null;
                return {
                    title: (b && b.title) || slug,
                    workCreator: (b && b.author) || "",
                    workTranslator: (b && b.translator) || "",
                    cover: (b && b.cover) || ""
                };
            } catch (e) {
                return { title: slug, workCreator: "", workTranslator: "", cover: "" };
            }
        };

        /* The row that becomes a code. Retries on a collision: the unique index
           is the referee and eight random characters make one unlikely, but
           "unlikely" is not "impossible" and the office should never see this
           fail. Returns the row, or null if every attempt was refused.

           The payload is built by the caller, because an office-minted code has
           no order behind it and a paid one has no future without it; what the
           two share is this write and its retry. */
        /* A gift addressed to a mobile is announced by one SMS, through the
           sms.ir template named in SMS_GIFT_TEMPLATE_ID with one variable,
           SENDER. Sent once per code (a KV mark), never allowed to fail the
           gift, and skipped quietly while the key or the template is missing.
           The sender's name is cut to SMS_GIFT_NAME_MAX characters so the
           message stays a single SMS. */
        const sendGiftSms = async (gift) => {
            const phone = String((gift && gift.recipient_phone) || "");
            const templateId = Number(env.SMS_GIFT_TEMPLATE_ID || 0);
            if (!/^989\d{9}$/.test(phone) || !templateId || !env.SMS_IR_API_KEY) return;
            const once = `giftsms:${gift.code}`;
            try {
                if (await env.ASB_DATA.get(once)) return;
                await env.ASB_DATA.put(once, "1", { expirationTtl: 30 * 86400 });
            } catch (e) { return; }
            const max = Math.max(4, Number(env.SMS_GIFT_NAME_MAX || 20));
            let sender = String(gift.sender_name || "").trim();
            if (sender.length > max) sender = sender.slice(0, max - 1).trim() + "…";
            const controller = new AbortController();
            const timer = setTimeout(() => controller.abort(), 4000);
            try {
                const res = await fetch("https://api.sms.ir/v1/send/verify", {
                    method: "POST",
                    headers: { "Content-Type": "application/json", "Accept": "application/json", "x-api-key": env.SMS_IR_API_KEY },
                    body: JSON.stringify({ mobile: phone.slice(2), templateId, parameters: [{ name: "SENDER", value: sender }] }),
                    signal: controller.signal
                });
                if (!res.ok) console.error("(error) gift sms failed:", res.status);
            } catch (e) {
                console.error("(error) gift sms failed:", e && e.message);
            } finally {
                clearTimeout(timer);
            }
        };

        const insertGiftCode = async (payload) => {
            for (let attempt = 0; attempt < 5; attempt++) {
                const row = await fetch(`${SUPABASE_URL}/rest/v1/gift_codes`, {
                    method: "POST",
                    headers: { ...giftSvcHeaders(), "Prefer": "return=representation" },
                    body: JSON.stringify({ code: makeGiftCode(), ...payload })
                }).catch(() => null);
                if (!row || !row.ok) {
                    const text = row ? await row.text().catch(() => "") : "";
                    /* 23505 is the unique violation on code, which is the one
                       failure worth trying again. Anything else -- a missing
                       table, a rejected email -- will reject again, so say so
                       loudly and stop. */
                    if (text.includes("23505") || text.includes("duplicate key")) continue;
                    console.error("(error) gift mint failed:", row ? row.status : "no response", text.slice(0, 200));
                    return null;
                }
                const made = await row.json().catch(() => null);
                const gift = Array.isArray(made) && made.length ? made[0] : null;
                if (gift && gift.recipient_phone) await sendGiftSms(gift);
                return gift;
            }
            console.error("(error) gift mint collided five times over");
            return null;
        };

        /* Mint the code for an approved gift order. A complimentary issue has
           already written its code and never reaches this function; the one
           thing it leaves behind is the rule that only a paid order can be a
           publisher gift, and an order is only marked 'admin' by not charging
           for it.

           No name is required to mint one: money moved for a friend is a gift
           whether or not the sender wrote that friend's name, and the reader who
           opens the code fills their own name in below. The column is NOT NULL,
           so the blank is an empty string rather than nothing. */
        const mintGiftCode = async (env, order, slug, gift) => {
            if (!slug || !gift) return null;
            return insertGiftCode({
                order_id: order.id,
                content_slug: slug,
                tier: gift.tier || "base",
                currency: order.provider === "paypal" ? "eur" : "toman",
                amount: Number(order.total_amount) || 0,
                sender_user_id: order.user_id,
                sender_name: gift.senderName || "یک خواننده",
                recipient_name: gift.recipientName || "",
                recipient_email: gift.recipientEmail || null,
                ...(gift.recipientPhone ? { recipient_phone: gift.recipientPhone } : {}),
                message: gift.giftMessage || null,
                is_publisher_gift: order.provider === "admin",
                source: order.provider === "admin" ? "admin" : "purchase",
                card_theme: giftThemeOf(gift.cardTheme),
                status: "pending"
            });
        };

        /* The sender's words travel with the order until the office approves it,
           which may be hours later and in a different request. They live in KV
           under the tracking code for the same reason the buyer's name does --
           see buy:name: below -- and for thirty days, which is longer than the
           payment window this file already enforces. */
        const GIFT_INTENT_TTL = 30 * 86400;
        const saveGiftIntent = async (env, trackingCode, gift) => {
            await env.ASB_DATA.put(`gift:${trackingCode}`, JSON.stringify(gift),
                { expirationTtl: GIFT_INTENT_TTL }).catch(() => { });
        };
        const readGiftIntent = async (env, trackingCode) => {
            try {
                const raw = await env.ASB_DATA.get(`gift:${trackingCode}`);
                if (!raw) return null;
                const gift = JSON.parse(raw);
                /* An intent with nobody named or addressed is not a gift. One
                   checkout bug once wrote such an intent for every ordinary
                   purchase, and an order that mints a code at approval would
                   leave its buyer with no door and someone else's code. All
                   three readers of the intent -- approval, verification and
                   the sender's pending list -- meet the same rule here. */
                const named = String((gift && gift.recipientName) || "").trim();
                const mailed = String((gift && gift.recipientEmail) || "").trim();
                const phoned = String((gift && gift.recipientPhone) || "").trim();
                return (named || mailed || phoned) ? gift : null;
            } catch (e) { return null; }
        };

        /* Is this address one of the publisher's own readers? Only Supabase Auth
           answers that, and it answers case-insensitively -- so an address that
           matches more than one row is not a member of anything, it is a
           coincidence. Anything but exactly one clean hit reads as "unknown",
           which is the honest answer and the safe one to print in a chat.

           The endpoint takes a "filter" and nothing else. Asking it with
           ?email=... is not a mistake the server reports: the parameter is read
           by nobody, so the request comes back as the first page of every
           account on the site, and the old "exactly one row and it matches"
           test therefore failed for every reader but a site with one user. This
           is why two known accounts were carried to the office as "کاربر جدید".
           The filter is a substring test --  LIKE '%' || filter || '%'  run over
           the email and over the stored display name -- so the answer is
           re-matched here, trimmed and lower-cased, before it is believed. The
           row is returned whole because its id is what the duplicate-gift gate
           below needs; nobody but this file ever sees it. */
        /* A gift recipient may be named by an Iranian mobile instead of an
           address. One shape is stored and compared: 98 and the ten digits,
           the same shape GoTrue keeps in auth.users.phone. Persian and Arabic
           digits, spaces, dashes and the 0 / +98 / 0098 prefixes are all
           accepted; anything else is not a phone. */
        const giftPhoneOf = (value) => {
            const plain = String(value || "")
                .replace(/[۰-۹]/g, (d) => String(d.charCodeAt(0) - 0x06f0))
                .replace(/[٠-٩]/g, (d) => String(d.charCodeAt(0) - 0x0660))
                .replace(/[\s\-()]/g, "");
            const m = plain.match(/^(?:\+98|0098|98|0)?(9\d{9})$/);
            return m ? "98" + m[1] : "";
        };

        /* The phone twin of recipientAlreadyHolds: a waiting or spent gift
           code for this work already filed under the same number. */
        const recipientPhoneAlreadyHolds = async (slug, phone) => {
            if (!slug || !phone) return false;
            const req = await fetch(`${SUPABASE_URL}/rest/v1/gift_codes?recipient_phone=eq.${encodeURIComponent(phone)}&content_slug=eq.${encodeURIComponent(slug)}&status=in.(pending,redeemed)&select=code&limit=1`, {
                headers: giftSvcHeaders()
            }).catch(() => null);
            const rows = req && req.ok ? await req.json().catch(() => []) : [];
            return Array.isArray(rows) && rows.length > 0;
        };

        const memberByEmail = async (email) => {
            const asked = String(email || "").trim().toLowerCase();
            if (!/^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/.test(asked)) return null;
            try {
                /* page and per_page are sent so the server takes its offset
                   pagination; without either it answers with a keyset cursor
                   instead, and a cursor is not a list this can re-match. */
                const url = `${SUPABASE_URL}/auth/v1/admin/users`
                    + `?filter=${encodeURIComponent(asked)}&page=1&per_page=50`;
                const req = await fetch(url, {
                    headers: { "apikey": SUPABASE_SERVICE_KEY, "Authorization": `Bearer ${SUPABASE_SERVICE_KEY}` }
                });
                if (!req.ok) return null;
                const found = await req.json().catch(() => null);
                const rows = found && Array.isArray(found.users) ? found.users : [];
                const hits = rows.filter((row) => String(row.email || "").trim().toLowerCase() === asked);
                return hits.length === 1 ? hits[0] : null;
            } catch (e) { return null; }
        };

        /* Is the token's owner one of the site-wide admins? The list lives in
           public.site_admins, keyed by address and normalized there, and is read
           only with the service key -- no browser can see who is on it.

           Checked on the miss of an entitlement and never before it: an ordinary
           reader's paywall pays for exactly the one query it always did. A
           missing table (the migration not applied yet) reads as "nobody is an
           admin" rather than as an outage, and a transient refusal is not cached
           -- otherwise a minute of network trouble would demote an admin. */
        const siteAdminEmail = (user) => String((user && user.email) || "").trim().toLowerCase();

        const isSiteAdmin = async (user) => {
            const email = siteAdminEmail(user);
            if (!email) return false;
            const remembered = SITE_ADMIN_CACHE.get(email);
            if (remembered && Date.now() - remembered.at < SITE_ADMIN_TTL) return remembered.allowed;

            let allowed = false;
            let decided = true;
            try {
                const req = await fetch(`${SUPABASE_URL}/rest/v1/site_admins?email=eq.${encodeURIComponent(email)}&select=email&limit=1`, {
                    headers: giftSvcHeaders()
                });
                if (req.ok) {
                    const rows = await req.json().catch(() => []);
                    allowed = Array.isArray(rows) && rows.length > 0;
                } else if (req.status === 404) {
                    allowed = false;
                } else {
                    decided = false;
                }
            } catch (e) {
                decided = false;
            }
            if (!decided) return false;
            SITE_ADMIN_CACHE.set(email, { allowed, at: Date.now() });
            return allowed;
        };

        /* A guest reader (public.site_readers, migration 50) reads every paid
           work, like an admin, and nothing more: no free gifts, no admin flag,
           no office. Asked only where reading is decided, and only on the miss
           of an entitlement, so ordinary readers pay no extra query. */
        const SITE_READER_CACHE = new Map();
        const isSiteReader = async (user) => {
            const email = siteAdminEmail(user);
            if (!email) return false;
            const remembered = SITE_READER_CACHE.get(email);
            if (remembered && Date.now() - remembered.at < SITE_ADMIN_TTL) return remembered.allowed;
            try {
                const req = await fetch(`${SUPABASE_URL}/rest/v1/site_readers?email=eq.${encodeURIComponent(email)}&select=email&limit=1`, {
                    headers: giftSvcHeaders()
                });
                if (!req.ok) return false;
                const rows = await req.json().catch(() => []);
                const allowed = Array.isArray(rows) && rows.length > 0;
                SITE_READER_CACHE.set(email, { allowed, at: Date.now() });
                return allowed;
            } catch (e) {
                return false;
            }
        };
        const canReadEverything = async (user) => (await isSiteAdmin(user)) || (await isSiteReader(user));

        /* The approval lane knows the buyer only by id. An order made before
           this rule existed has no 'admin' provider to read, so the address
           behind that id is asked the same question every other door asks. A
           missing user or a missing email reads as "not an admin". */
        const isSiteAdminById = async (userId) => {
            if (!userId) return false;
            const email = await emailOfId(userId);
            return email ? isSiteAdmin({ email }) : false;
        };

        /* Does this address already hold this work, by a door or by a code that
           is still waiting to be spent? The checkout and the admin's one-tap
           gift both ask the same question, and an answer that drifted between
           them would let one route mints a code the other route refuses. A
           sender who wrote no address is asked nothing -- a name alone is not an
           identity to look up. */
        const recipientAlreadyHolds = async (slug, email) => {
            const asked = String(email || "").trim().toLowerCase();
            if (!slug || !asked) return false;

            const member = await memberByEmail(asked);
            if (member) {
                const holdsReq = await fetch(`${SUPABASE_URL}/rest/v1/entitlements?user_id=eq.${encodeURIComponent(member.id)}&content_slug=eq.${encodeURIComponent(slug)}&access_type=in.(${READING_ACCESS.join(",")})&select=id&limit=1`, {
                    headers: giftSvcHeaders()
                });
                const holdsRows = holdsReq.ok ? await holdsReq.json().catch(() => []) : [];
                if (Array.isArray(holdsRows) && holdsRows.length > 0) return true;
            }

            const codesReq = await fetch(`${SUPABASE_URL}/rest/v1/gift_codes?recipient_email=ilike.${encodeURIComponent(asked)}&content_slug=eq.${encodeURIComponent(slug)}&status=in.(pending,redeemed)&select=code&limit=1`, {
                headers: giftSvcHeaders()
            });
            const codeRows = codesReq.ok ? await codesReq.json().catch(() => []) : [];
            return Array.isArray(codeRows) && codeRows.length > 0;
        };

        /* ------------------------------------------------------------
           Gift management: identity, permission and the private log
           ------------------------------------------------------------ */

        const giftThemeOf = (value) => GIFT_THEMES.includes(String(value || "")) ? String(value) : "night";

        const creatorNameOfUser = async (env, user) => {
            if (!user || !user.id) return "";
            const rows = await sbSelect(env,
                `creator_accounts?user_id=eq.${encodeURIComponent(user.id)}&select=creator_name&limit=1`);
            return rows.length ? String(rows[0].creator_name || "").trim() : "";
        };

        const nameInRole = (field, name) => {
            const want = String(name || "").trim();
            if (!want) return false;
            return String(field || "").split(/[،,]/).map((part) => part.trim()).includes(want);
        };

        /* The platform's definition of a creator, unchanged from migration 32:
           the name must stand in the work's author or translator field. Editor
           is a credit, not a door -- the same rule the entitlement triggers and
           the comment lane already use. */
        const creatorRoleOnWork = (creatorName, work) => {
            if (!creatorName || !work) return "";
            if (nameInRole(work.author, creatorName)) return "author";
            if (nameInRole(work.translator, creatorName)) return "translator";
            return "";
        };

        const workCreatorRow = async (slug) => {
            const rows = await sbSelect(env,
                `work_creators?slug=eq.${encodeURIComponent(slug)}&select=slug,title,author,translator,cover&limit=1`);
            return rows[0] || null;
        };

        /* The history is written by the service key only. A failure to log must
           never undo the action the reader asked for, so it is reported in the
           Worker's own log and swallowed here. */
        const logGiftEvent = async (env, code, action, actorRole, actorName, actorUserId, detail) => {
            if (!code) return;
            try {
                const res = await fetch(`${SUPABASE_URL}/rest/v1/gift_events`, {
                    method: "POST",
                    headers: { ...giftSvcHeaders(), "Prefer": "return=minimal" },
                    body: JSON.stringify({
                        gift_code: code,
                        action,
                        actor_role: actorRole,
                        actor_user_id: actorUserId || null,
                        actor_name: enforceLimit(actorName, 80) || null,
                        detail: detail ? enforceLimit(detail, 500) : null
                    })
                });
                if (!res.ok) {
                    console.error("(error) gift event failed:", res.status,
                        (await res.text().catch(() => "")).slice(0, 200));
                }
            } catch (e) {
                console.error("(error) gift event failed:", e);
            }
        };

        const giftOfficeChats = async (env) => {
            const [main, acc] = await Promise.all([
                env.ASB_DATA.get("buy:chat:main").catch(() => null),
                env.ASB_DATA.get("buy:chat:accounting").catch(() => null)
            ]);
            return [main, acc].filter(Boolean);
        };

        /* Only a creator's actions are announced here. An administrator's are
           logged in gift_events and nowhere else, so a creator never learns the
           publisher touched their work's gift. What is said is who issued it and
           which work it is for -- never the recipient's name, address or note,
           which stay between the two people the card was written for. */
        const notifyGiftOffice = async (env, html) => {
            const token = env.BUY_BOT_TOKEN;
            if (!token || !html) return;
            const chats = await giftOfficeChats(env);
            for (const chat of chats) {
                await fetch(`https://api.telegram.org/bot${token}/sendMessage`, {
                    method: "POST",
                    headers: { "Content-Type": "application/json" },
                    body: JSON.stringify({
                        chat_id: chat, text: html, parse_mode: "HTML",
                        disable_web_page_preview: true
                    })
                }).catch(() => { });
            }
        };

        const giftIssuerRole = (gift) => {
            if (!gift) return "user";
            if (gift.source === "admin" || gift.is_publisher_gift) return "admin";
            return gift.source === "creator" ? "creator" : "user";
        };

        /* One answer for both doors -- the website and the creators' bot. A card
           belongs to the person who issued it and only while it is still waiting
           to be opened; an administrator gets nothing extra here, because a gift
           is somebody's letter, not a row the office may reorder. The door that
           used to open for the publisher made another person's greeting card
           editable by whoever happened to sign in with an admin email. */
        const canManageGift = (gift, user, creatorName) => {
            if (!gift || !user) return false;
            if (gift.status !== "pending") return false;
            /* A creator registered only in the bot has no website id, and the
               card it issued carries no sender_user_id. An empty id must not
               match an empty column, or every bot-issued card would belong to
               whoever is asking. */
            const mine = !!user.id && String(gift.sender_user_id || "") === String(user.id || "");
            const creators = giftIssuerRole(gift) === "creator" && creatorName
                && String(gift.sender_name || "").trim() === creatorName;
            return !!(mine || creators);
        };

        const giftChangedDetail = (before, after) => {
            const changed = [];
            if (String(before.recipient_name || "") !== String(after.recipient_name || "")) changed.push("نام گیرنده");
            if (String(before.message || "") !== String(after.message || "")) changed.push("یادداشت");
            if (giftThemeOf(before.card_theme) !== giftThemeOf(after.card_theme)) changed.push("رنگ کارت");
            return changed.length ? changed.join("، ") : "بدون تغییر";
        };

        /* The one write path for an edit. The PATCH carries status=eq.pending so
           a code that was redeemed between the read and the write is refused
           rather than edited after its door opened. */
        const patchGiftRecord = async (env, gift, fields, actor) => {
            if (!gift) return { ok: false, status: 404, error: "not_found" };
            if (gift.status !== "pending") return { ok: false, status: 409, error: "not_pending" };

            const recipientName = enforceLimit(fields.recipientName === undefined
                ? gift.recipient_name : fields.recipientName, 60).trim();
            const message = enforceLimit(fields.message === undefined
                ? (gift.message || "") : fields.message, 300).trim();
            const cardTheme = fields.cardTheme === undefined
                ? giftThemeOf(gift.card_theme) : String(fields.cardTheme || "");
            if (!recipientName) return { ok: false, status: 400, error: "recipient_name_required" };
            if (!GIFT_THEMES.includes(cardTheme)) return { ok: false, status: 400, error: "invalid_theme" };

            const res = await fetch(`${SUPABASE_URL}/rest/v1/gift_codes?id=eq.${encodeURIComponent(gift.id)}&status=eq.pending&select=${GIFT_FIELDS}`, {
                method: "PATCH",
                headers: { ...giftSvcHeaders(), "Prefer": "return=representation" },
                body: JSON.stringify({
                    recipient_name: recipientName,
                    message: message || null,
                    card_theme: cardTheme,
                    edited_at: new Date().toISOString()
                })
            }).catch(() => null);
            const rows = res && res.ok ? await res.json().catch(() => null) : null;
            const updated = Array.isArray(rows) && rows.length ? rows[0] : null;
            if (!updated) return { ok: false, status: 409, error: "not_pending" };

            await logGiftEvent(env, gift.code, "edited", actor.role, actor.name, actor.userId,
                giftChangedDetail(gift, updated));
            const themeOnlyEdit = giftThemeOf(gift.card_theme) !== giftThemeOf(updated.card_theme)
                && String(gift.recipient_name || "") === String(updated.recipient_name || "")
                && String(gift.message || "") === String(updated.message || "");
            if (actor.role === "creator" && !themeOnlyEdit) {
                const meta = await giftWorkMeta(env, gift.content_slug);
                await notifyGiftOffice(env,
                    `🎁 <b>${escHtml(actor.name || "پدیدآورنده")}</b> کارت هدیه‌ی «${escHtml(meta.title)}» را ویرایش کرد.\n\n` +
                    `🔑 <code>${escHtml(updated.code)}</code>`);
            }
            return { ok: true, gift: updated };
        };

        const revokeGiftRecord = async (env, gift, actor) => {
            if (!gift) return { ok: false, status: 404, error: "not_found" };
            if (gift.status === "revoked") return { ok: true, gift };
            const res = await fetch(`${SUPABASE_URL}/rest/v1/gift_codes?id=eq.${encodeURIComponent(gift.id)}&status=neq.revoked&select=${GIFT_FIELDS}`, {
                method: "PATCH",
                headers: { ...giftSvcHeaders(), "Prefer": "return=representation" },
                body: JSON.stringify({ status: "revoked", revoked_at: new Date().toISOString() })
            }).catch(() => null);
            const rows = res && res.ok ? await res.json().catch(() => null) : null;
            const updated = Array.isArray(rows) && rows.length ? rows[0] : null;
            if (!updated) return { ok: true, gift };
            await logGiftEvent(env, gift.code, "revoked", actor.role, actor.name, actor.userId,
                gift.status === "redeemed" ? "کد دریافت‌شده لغو شد" : "کد در انتظار دریافت لغو شد");
            if (actor.role === "creator") {
                const meta = await giftWorkMeta(env, gift.content_slug);
                await notifyGiftOffice(env,
                    `🗑 <b>${escHtml(actor.name || "پدیدآورنده")}</b> کارت هدیه‌ی «${escHtml(meta.title)}» را لغو کرد.\n\n` +
                    `🔑 <code>${escHtml(updated.code)}</code>`);
            }
            return { ok: true, gift: updated };
        };

        /* A gift an administrator gives away is not a sale, and this is the one
           place that makes one. It writes the three rows the rest of the site
           reads -- an order, its single line, and the code -- with every money
           field at zero and the provider named 'admin', so the office's lists
           can tell a complimentary copy from a paid one at a glance. Nothing
           here touches royalty_ledger or the creator's bot: no money moved, so
           there is no share to book and nobody to tell. The code, not the
           order, is what the sender carries away; the order is the receipt
           that says why it was free.

           A creator's complimentary issue uses the same lane with source
           'creator'. A creator registered only in the bot may have no website
           profile, and orders.user_id is NOT NULL, so the audit order is
           skipped in that case; the code row carries the provenance instead.

           The order is written before the code and taken back if the code
           cannot be made, so a failed issue leaves neither a free book on the
           shelf nor an audit line claiming one was handed out. */
        const issueAdminGift = async (env, issuer, fields) => {
            if (!issuer || (!issuer.id && !issuer.creatorName)) {
                return { ok: false, status: 401, error: "Unauthorized" };
            }
            const slug = enforceLimit(fields && fields.slug, 200);
            if (!slug || !/^[A-Za-z0-9/_-]{1,200}$/.test(slug)) {
                return { ok: false, status: 400, error: "Missing parameters" };
            }

            /* The same catalog the checkout prices from. A slug that names no
               paid work would mint a code that opens nothing, so it is refused
               before any row exists. */
            const workReq = await fetch(`${SUPABASE_URL}/rest/v1/premium_contents?slug=eq.${encodeURIComponent(slug)}&select=slug&limit=1`, {
                headers: giftSvcHeaders()
            });
            const workRows = workReq.ok ? await workReq.json().catch(() => []) : [];
            if (!Array.isArray(workRows) || workRows.length === 0) {
                return { ok: false, status: 404, error: "not_giftable" };
            }

            const source = fields && fields.source === "creator" ? "creator" : "admin";
            const recipientName = enforceLimit(fields && fields.recipientName, 60);
            const recipientRaw = enforceLimit(fields && fields.recipientEmail, 160);
            const recipientPhone = giftPhoneOf(recipientRaw);
            const recipientEmail = recipientPhone ? "" : recipientRaw.toLowerCase();
            const giftMessage = enforceLimit(fields && fields.giftMessage, 300);
            const cardTheme = GIFT_THEMES.includes(String((fields && fields.cardTheme) || ""))
                ? fields.cardTheme : "night";
            /* A creator's own name is the provenance, not a field they can edit
               away in the checkout: the card may say anything, but the ledger
               must say who issued it. */
            const senderName = source === "creator"
                ? (String(issuer.creatorName || "").trim() || "پدیدآورنده")
                : (enforceLimit(fields && fields.senderName, 60) || "نشر اسب");
            const tier = fields && fields.tier === "special" ? "special" : "base";

            if (!recipientName) {
                return { ok: false, status: 400, error: "recipient_name_required" };
            }
            if (recipientEmail && !/^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/.test(recipientEmail)) {
                return { ok: false, status: 400, error: "invalid_email" };
            }
            if ((recipientEmail && await recipientAlreadyHolds(slug, recipientEmail))
                || (recipientPhone && await recipientPhoneAlreadyHolds(slug, recipientPhone))) {
                return { ok: false, status: 409, error: "recipient_already_owns" };
            }

            const shortUserId = String(issuer.id || "creator").substring(0, 6).toUpperCase();
            const orderCode = `${source === "creator" ? "CREATOR" : "ADMIN"}-${slug}-${shortUserId}-${Date.now().toString().slice(-6)}`;

            /* orders.user_id is NOT NULL, so a creator registered only in the
               bot -- with no website profile -- cannot carry an audit order.
               The code row still records the issue, its source and its issuer;
               only the receipt is missing. */
            let order = null;
            if (issuer.id) {
                const orderReq = await fetch(`${SUPABASE_URL}/rest/v1/orders`, {
                    method: "POST",
                    headers: { ...giftSvcHeaders(), "Prefer": "return=representation" },
                    body: JSON.stringify({
                        user_id: issuer.id,
                        order_code: orderCode,
                        total_amount: 0,
                        status: "completed",
                        provider: "admin",
                        is_gift: true
                    })
                }).catch(() => null);
                const orderRows = orderReq && orderReq.ok ? await orderReq.json().catch(() => null) : null;
                order = Array.isArray(orderRows) && orderRows.length ? orderRows[0] : null;
                if (!order) {
                    console.error("(error) gift order failed:", orderReq ? orderReq.status : "no response");
                    return { ok: false, status: 500, error: "gift_order_failed" };
                }

                const itemReq = await fetch(`${SUPABASE_URL}/rest/v1/order_items`, {
                    method: "POST",
                    headers: giftSvcHeaders(),
                    body: JSON.stringify({
                        order_id: order.id,
                        content_slug: slug,
                        price_at_purchase: 0
                    })
                }).catch(() => null);
                if (!itemReq || !itemReq.ok) {
                    await fetch(`${SUPABASE_URL}/rest/v1/orders?id=eq.${encodeURIComponent(order.id)}`, {
                        method: "DELETE",
                        headers: giftSvcHeaders()
                    }).catch(() => { });
                    return { ok: false, status: 500, error: "gift_order_failed" };
                }
            }

            const made = await insertGiftCode({
                order_id: order ? order.id : null,
                content_slug: slug,
                tier,
                currency: "toman",
                amount: 0,
                sender_user_id: issuer.id || null,
                sender_name: senderName,
                recipient_name: recipientName,
                recipient_email: recipientEmail || null,
                ...(recipientPhone ? { recipient_phone: recipientPhone } : {}),
                message: giftMessage || null,
                is_publisher_gift: source === "admin",
                source,
                card_theme: cardTheme,
                status: "pending"
            });
            if (!made) {
                if (order) {
                    await fetch(`${SUPABASE_URL}/rest/v1/orders?id=eq.${encodeURIComponent(order.id)}`, {
                        method: "PATCH",
                        headers: giftSvcHeaders(),
                        body: JSON.stringify({ status: "failed" })
                    }).catch(() => { });
                }
                return { ok: false, status: 500, error: "gift_mint_failed" };
            }

            const meta = await giftWorkMeta(env, slug);
            /* The ledger of events is read beside the card, so it says which
               work the card is for and nothing else: naming the recipient here
               would copy a private fact into a table the office can query. */
            await logGiftEvent(env, made.code, "issued", source, issuer.creatorName || senderName,
                issuer.id || null, `«${meta.title}»`);
            if (source === "creator") {
                await notifyGiftOffice(env,
                    `🎁 <b>${escHtml(issuer.creatorName || senderName)}</b> کارت هدیه‌ی «${escHtml(meta.title)}» را صادر کرد.\n\n` +
                    `🔑 <code>${escHtml(made.code)}</code>`);
            }

            return {
                ok: true,
                card: {
                    ok: true,
                    isGift: true,
                    giftCode: made.code,
                    giftStatus: made.status,
                    slug,
                    workTitle: meta.title,
                    workCreator: meta.workCreator,
                    workTranslator: meta.workTranslator,
                    cover: meta.cover,
                    senderName: made.sender_name,
                    recipientName: made.recipient_name,
                    recipientEmail: made.recipient_email || "",
                    giftMessage: made.message || "",
                    cardTheme: made.card_theme || cardTheme,
                    source: made.source || source,
                    canEdit: true,
                    canDelete: true,
                    orderCode,
                    totalAmount: 0,
                    provider: source
                }
            };
        };

        /* The two bots read the same rows the website does, so they wear the
           same words. Kept together here rather than twice in the two webhook
           bodies: a status renamed in one place must not stay old in the other. */
        const GIFT_THEME_LABELS = { night: "شب", paper: "کاغذ", ochre: "اخرایی", blue: "آبی", red: "سرخ" };
        const GIFT_STATUS_LABELS = { pending: "در انتظار دریافت", redeemed: "دریافت‌شده", revoked: "لغو‌شده", expired: "منقضی" };
        const GIFT_ACTOR_LABELS = { user: "کاربر", creator: "پدیدآورنده", admin: "مدیر", system: "سامانه" };

        const giftBotDate = (value) => {
            if (!value) return "—";
            try {
                return new Date(value).toLocaleDateString("fa-IR",
                    { timeZone: "Asia/Tehran", year: "numeric", month: "long", day: "numeric" });
            } catch (e) { return "—"; }
        };

        /* One card, read aloud. A card is a private letter that happens to have
           a code attached, so this says everything EXCEPT the two things that
           belong to the two people who wrote and received it: who the gift is
           for, and what the card says to them. A bot message is a screen three
           administrators and one creator can all be standing in front of, and
           neither of those two facts is ever useful to a stranger. The address
           is gone for the same reason: it is how a note gets delivered, not how
           a card gets answered. */
        const giftBotText = (meta, gift, opts = {}) => {
            const lines = [
                `🎁 <b>${escTg((meta && meta.title) || gift.content_slug)}</b>`,
                ``,
                `📌 وضعیت: <b>${GIFT_STATUS_LABELS[gift.status] || gift.status}</b>`
            ];
            if (opts.showSender) {
                lines.push(`✍️ صادرکننده: <b>${escTg(gift.sender_name || "—")}</b> (${GIFT_ACTOR_LABELS[giftIssuerRole(gift)] || GIFT_ACTOR_LABELS.user})`);
            }
            lines.push(`🎨 رنگ کارت: ${GIFT_THEME_LABELS[giftThemeOf(gift.card_theme)]}`);
            lines.push(`🔑 کد هدیه: <code>${escTg(gift.code)}</code>`);
            lines.push(`📅 تاریخ صدور: ${giftBotDate(gift.created_at)}`);
            if (gift.edited_at) lines.push(`✏️ آخرین ویرایش: ${giftBotDate(gift.edited_at)}`);
            if (gift.status === "redeemed") lines.push(`📅 تاریخ دریافت: ${giftBotDate(gift.redeemed_at)}`);
            if (gift.status === "revoked") lines.push(`🗑 تاریخ لغو: ${giftBotDate(gift.revoked_at)}`);
            return lines.join("\n");
        };

        const giftThemeButtons = (callbackOf) => ({
            inline_keyboard: [GIFT_THEMES.map((key) => ({
                text: GIFT_THEME_LABELS[key],
                callback_data: callbackOf(key)
            }))]
        });

        /* -------------------------------------------------------------------------
           The domestic deposit: card-to-card, confirmed by the office. The
           tracking code alone is anonymous, so every order carries a
           three-digit suffix derived from its own code -- the buyer deposits
           the order amount plus that suffix, and a bank transfer whose last
           three digits match belongs to exactly one pending order. The
           suffix is computed from the code, never stored: the same order
           always shows the same deposit amount, no matter how often its
           screen is reopened, and there is no third party to go down.
           ------------------------------------------------------------------------- */
        const depositSuffix = (code) => {
            let h = 0;
            for (const ch of String(code)) h = (h * 31 + ch.charCodeAt(0)) % 9973;
            return 100 + (h % 900); /* 100..999 -- never a round number */
        };

        /* The creator's side of a sale. A ledger row is written once per
           order (unique on the order id, so a second tap on the approve
           button cannot pay twice) and the payee's wallet bot hears about
           it, if they have registered. The payee is the translator for a
           translated work, otherwise the author. The share is per-work --
           creator_share in the work's frontmatter, carried into
           work_creators by the build -- and a work without a share writes
           no ledger line and sends no message. */

        /* A sale that cannot be booked must never pass in silence: the money
           has arrived, the reader has the book, and the order reads as
           finished. Only the ledger is missing its line, and nothing down the
           line would ever notice.
           The missing-share warning is keyed on the work, not the order. Many
           works legitimately have no share set yet, and every sale of one
           would ring this again; one notice per work per day is enough to get
           it fixed. A failed insert is a different animal -- it is attempted
           once per order at most, and each one is a payout lost -- so it
           always speaks. */
        const alertSaleGap = async (text, dedupeKey) => {
            if (dedupeKey && env.ASB_DATA) {
                if (await env.ASB_DATA.get(dedupeKey).catch(() => null)) return;
                await env.ASB_DATA.put(dedupeKey, "1", { expirationTtl: 86400 }).catch(() => { });
            }
            try {
                await fetch(`https://api.telegram.org/bot${BOT_TOKEN}/sendMessage`, {
                    method: "POST", headers: { "Content-Type": "application/json" },
                    body: JSON.stringify({ chat_id: NOTICE_CHAT_ID, text })
                });
            } catch (e) { /* the siren cannot ring the fire alarm */ }
        };

        /* Books the creator's share and tells them about the sale. It also hands
           back the four numbers it wrote, because the office's gift notice and
           the panel's record are the same split said in two more voices, and a
           second copy of this arithmetic would be a second chance to get it
           wrong. Returns null when nothing was booked -- a complimentary issue,
           an unknown work, a share that was never set. */
        const creditCreatorSale = async (env, order, slug, opts = {}) => {
            try {
                if (!slug || !SUPABASE_SERVICE_KEY) return null;
                /* A complimentary issue is not a sale, and this is the one
                   function that books a share and wakes a creator. The guard
                   sits here as well as at the callers so that any future route
                   reaching it with an admin order -- or with no money at all --
                   still passes in silence. Checked before the work lookup and
                   its missing-share warning: there is no share to miss. */
                const amount = Math.round(Number(order.total_amount) || 0);
                if (order.provider === "admin" || !(amount > 0)) return null;
                const svc = {
                    "apikey": SUPABASE_SERVICE_KEY,
                    "Authorization": `Bearer ${SUPABASE_SERVICE_KEY}`,
                    "Content-Type": "application/json"
                };
                const wcReq = await fetch(`${SUPABASE_URL}/rest/v1/work_creators?slug=eq.${encodeURIComponent(slug)}&select=slug,title,author,translator,creator_share`, { headers: svc }).catch(() => null);
                const wcRows = wcReq && wcReq.ok ? await wcReq.json().catch(() => null) : null;
                const wc = Array.isArray(wcRows) && wcRows.length ? wcRows[0] : null;
                const payee = wc ? (wc.translator || wc.author) : null;
                const share = wc && wc.creator_share != null ? Number(wc.creator_share) : 0;
                if (!payee || !(share > 0 && share <= 100)) {
                    const reason = !wc ? "اثر در work_creators نیست"
                        : !payee ? "نام پدیدآورنده ثبت نشده"
                            : "سهم پدیدآورنده تنظیم نشده";
                    await alertSaleGap(
                        `🧯 فروش بدون سهم: سفارش ${order.order_code || "—"} برای اثر ${slug} — ${reason}`,
                        `sale:uncredited:${slug}`
                    );
                    return null;
                }

                /* PayPal orders carry euro cents in total_amount, so every money
                   word here names the currency instead of reading as toman. Euros
                   print the Persian way — ۵٫۰۰ یورو — never a Latin decimal point
                   in a Persian sentence. */
                const isPaypalOrder = order.provider === "paypal";
                const cAmount = Math.round(amount * share / 100);
                const ins = await fetch(`${SUPABASE_URL}/rest/v1/royalty_ledger?on_conflict=order_id`, {
                    method: "POST",
                    headers: { ...svc, "Prefer": "resolution=ignore-duplicates" },
                    body: JSON.stringify({
                        order_id: order.id,
                        order_code: order.order_code,
                        slug: slug,
                        title: wc.title || "",
                        payee_name: payee,
                        payee_role: wc.translator ? "مترجم" : "نویسنده",
                        share_percent: Math.round(share),
                        order_amount: amount,
                        creator_amount: cAmount,
                        publisher_amount: amount - cAmount,
                        /* PayPal orders carry euro cents; domestic ones toman.
                           Stamping the row here keeps every later reader (the
                           panel's wallet, the office's lists) from having to
                           re-join orders just to know which money it holds. */
                        currency: order.provider === "paypal" ? "eur" : "toman"
                    })
                }).catch(() => null);
                if (!ins || !ins.ok) {
                    console.error("(error) royalty ledger insert failed");
                    await alertSaleGap(
                        `🧯 فروش ثبت نشد: سفارش ${order.order_code || "—"} برای اثر ${slug} — سطر royalty_ledger نوشته نشد`
                    );
                    return null;
                }

                /* Read off the numbers that were just written, not recomputed
                   afterwards: what the office is told and what the panel shows
                   are the two halves of the row the creator is paid from. */
                const booked = {
                    payee,
                    percent: Math.round(share),
                    amount,
                    creatorAmount: cAmount,
                    publisherAmount: amount - cAmount,
                    currency: isPaypalOrder ? "eur" : "toman",
                    title: wc.title || slug
                };

                const crReq = await fetch(`${SUPABASE_URL}/rest/v1/creators?full_name=eq.${encodeURIComponent(payee)}&select=telegram_user_id`, { headers: svc }).catch(() => null);
                const crRows = crReq && crReq.ok ? await crReq.json().catch(() => null) : null;
                const tgId = Array.isArray(crRows) && crRows.length ? crRows[0].telegram_user_id : null;
                if (!tgId) {
                    /* The share is already in the ledger; what did not happen is
                       the creator hearing about it. The panel writes this id on
                       the first sign-in, so this is the sentence saying that
                       sign-in has not come yet. */
                    await reportPushFailure(env, `پیام فروش به «${payee}» نرفت: شناسه‌ی تلگرام ندارد`);
                    return booked;
                }
                if (!env.CREATOR_BOT_TOKEN) {
                    await reportPushFailure(env, "CREATOR_BOT_TOKEN تنظیم نشده؛ پیام فروش به پدیدآورنده نرفت");
                    return booked;
                }

                const faEur = (cents) => (cents / 100).toFixed(2)
                    .replace('.', '٫')
                    .replace(/\d/g, d => "۰۱۲۳۴۵۶۷۸۹"[d]);
                const moneyOf = (minor) => isPaypalOrder
                    ? `${faEur(minor)} یورو`
                    : `${faMoney(minor)} تومان`;

                /* The creator never learns who bought; buyer identity stays in the office lane. */
                const sent = await fetch(`https://api.telegram.org/bot${env.CREATOR_BOT_TOKEN}/sendMessage`, {
                    method: "POST",
                    headers: { "Content-Type": "application/json" },
                    body: JSON.stringify({
                        chat_id: tgId,
                        parse_mode: "HTML",
                        text: `🎉 <b>${opts.isGift ? "هدیه خریداری شد!" : "خرید جدید!"}</b>\n` +
                            `کاربری «${escTg(wc.title || slug)}» را ${opts.isGift ? "به‌عنوان هدیه خرید" : "خرید"}.\n` +
                            `💰 سهم شما از این فروش ${moneyOf(cAmount)} است.\n\n` +
                            `ممنون که اثرتان را در اختیار ما گذاشته‌اید. 💛`
                    })
                }).catch(() => null);
                if (!sent || !sent.ok) await reportPushFailure(env, `پیام فروش به «${payee}» نرفت${sent ? ": " + sent.status : ": بی‌پاسخ"}`);
                return booked;
            } catch (e) {
                console.error("(error) creator credit failed: " + (e && e.message));
            }
        };

        /* ======================================================================
           One approve, three doorways.

           The office settles card-to-card payments by hand, against a bank
           statement, and approves from wherever the receipt happens to be: the
           typed command, the ✅ button under a receipt or under an intent, or
           the same command in the other bot. That used to be three separate
           implementations and they disagreed. Two of them filtered on the
           order's own status, so an order the office had not reached inside
           ORDER_EXPIRY_HOURS could never be approved at all, and the ✅ button
           answered "قبلاً رسیدگی شده است" over an order nothing had ever
           touched -- a sentence that reads as success and means the opposite.

           This is the one implementation now, and it refuses nothing: an
           expired, cancelled or failed order is approved exactly like a fresh
           one, because the office holding the receipt is the authority and the
           status is bookkeeping. Every doorway reads its words out of the same
           three sentences and runs the same three steps -- the status to
           completed, an entitlements row for the reader, and the creator's
           share in the ledger.
           ====================================================================== */
        const APPROVE_TEXTS = {
            notFound: "سفارشی با این شناسه یافت نشد.",
            already: "این سفارش پیش‌تر تأیید شده‌است و دسترسی کاربر فعال است.",
            done: "✅ سفارش با موفقیت به صورت دستی تأیید شد و قفل اثر برای خریدار باز گردید.",
            updateFailed: "⚠️ ثبت تأیید در پایگاه داده انجام نشد. لطفاً دوباره تلاش کنید.",
            /* A gift approval opens nothing, and the office is told so by the
               message the mint itself produces -- see giftApprovedReply below,
               which carries the code, the buyer and the two shares the money
               split into. What is left here is the two answers a fresh approval
               cannot make: the code that already existed, and the code that
               would not come. */
            giftAlready: "این سفارش تأیید شده‌است و کد هدیه‌ی آن پیش‌تر صادر شده‌است.\n🎁 کد: <code>{code}</code>",
            giftFailed: "⚠️ سفارش <code>{order}</code> تأیید شد، اما کد هدیه صادر نشد. لطفاً کد را دستی بسازید و به فرستنده اطلاع دهید."
        };

        const ORDER_FIELDS = "id,user_id,status,total_amount,provider,order_code,is_gift,order_items(content_slug)";

        const findOrder = async (env, filter) => {
            if (!env.SUPABASE_URL || !env.SUPABASE_SERVICE_KEY) return null;
            try {
                const req = await fetch(`${env.SUPABASE_URL}/rest/v1/orders?${filter}&select=${ORDER_FIELDS}`, {
                    headers: { "apikey": env.SUPABASE_SERVICE_KEY, "Authorization": `Bearer ${env.SUPABASE_SERVICE_KEY}` }
                });
                const rows = req.ok ? await req.json().catch(() => null) : null;
                return Array.isArray(rows) && rows.length ? rows[0] : null;
            } catch (e) {
                return null;
            }
        };

        /* The three steps, in the order that keeps a reader from being told the
           door is open before it is: the status first, because it is the record;
           then the access row, because that is the lock the reader actually
           meets; then the creator's share, which must not be paid on an order
           the reader never opened. No message goes to the buyer: the office
           approves for readers who never opened the bot, and a bot that talks
           to a chat it was never given is a bot talking to the wrong place. */
        const findGiftByOrder = async (env, orderId) => {
            try {
                const req = await fetch(`${SUPABASE_URL}/rest/v1/gift_codes?order_id=eq.${encodeURIComponent(orderId)}&select=*`, {
                    headers: giftSvcHeaders()
                });
                const rows = req.ok ? await req.json().catch(() => null) : null;
                return Array.isArray(rows) && rows.length ? rows[0] : null;
            } catch (e) { return null; }
        };

        /* A code is a gift only when it names or addresses someone -- or when
           it has already been redeemed, because a real reader behind it is
           proof enough even if the sender left the fields blank. An empty,
           unredeemed row is the fingerprint of the checkout bug that sent
           ordinary purchases through the gift lane: approving that order must
           open the buyer's own door instead of reporting or minting a code
           nobody can claim. */
        const giftHasRecipient = (gift) => !!(String((gift && gift.recipient_name) || "").trim()
            || String((gift && gift.recipient_email) || "").trim()
            || String((gift && gift.recipient_phone) || "").trim());
        const effectiveGift = (gift) => !!gift && (gift.status === "redeemed" || giftHasRecipient(gift));

        /* Orders are financial records, and a gift is a fact about the money: the
           office's list has to say so. This is written best-effort -- the column
           arrives with 30_hadyeh.sql, and an order that was paid must never be
           answered with an error because a label could not be stuck on it. */
        const markOrderGift = async (env, orderId) => {
            await fetch(`${SUPABASE_URL}/rest/v1/orders?id=eq.${encodeURIComponent(orderId)}`, {
                method: "PATCH",
                headers: giftSvcHeaders(),
                body: JSON.stringify({ is_gift: true })
            }).catch(() => { });
        };

        /* The audit correction for a complimentary issue that reached the paid
           lane before it had a word for itself. The order stops claiming money
           it never took and its price line follows; the code that may already
           be minted is not touched. Best-effort, like the label above: a
           correction that cannot be written must never cost the sender the
           card they were promised. */
        const markOrderComplimentary = async (env, orderId) => {
            await fetch(`${SUPABASE_URL}/rest/v1/orders?id=eq.${encodeURIComponent(orderId)}`, {
                method: "PATCH",
                headers: giftSvcHeaders(),
                body: JSON.stringify({ total_amount: 0, provider: "admin", is_gift: true })
            }).catch(() => { });
            await fetch(`${SUPABASE_URL}/rest/v1/order_items?order_id=eq.${encodeURIComponent(orderId)}`, {
                method: "PATCH",
                headers: giftSvcHeaders(),
                body: JSON.stringify({ price_at_purchase: 0 })
            }).catch(() => { });
        };

        /* The label has to tell the truth after a misrouted order is settled:
           the money bought a door for the buyer, not a code for a friend. */
        const markOrderPurchase = async (env, orderId) => {
            await fetch(`${SUPABASE_URL}/rest/v1/orders?id=eq.${encodeURIComponent(orderId)}`, {
                method: "PATCH",
                headers: giftSvcHeaders(),
                body: JSON.stringify({ is_gift: false })
            }).catch(() => { });
        };

        /* An orphan code is unredeemable by design (nobody was named), but a
           pending row shared by hand would still open a second copy. Retire it
           before the order settles as a purchase. */
        const revokeOrphanGift = async (env, gift) => {
            if (!gift || gift.status !== "pending") return;
            await fetch(`${SUPABASE_URL}/rest/v1/gift_codes?id=eq.${encodeURIComponent(gift.id)}`, {
                method: "PATCH",
                headers: giftSvcHeaders(),
                body: JSON.stringify({ status: "revoked" })
            }).catch(() => { });
        };

        /* What the office is handed when a gift order is approved. The code is
           the whole product of this transaction, so it travels with the receipt
           that paid for it -- but the money says the rest: the amount paid and
           the two halves it splits into, which is everything the publisher needs
           in order to settle the creator's wallet. Who the present is for is not
           among them. That name and that note belong to the buyer and the person
           they bought it for, and a notice copied into an office chat is a notice
           read by the whole office. Read off the minted row and the booked row,
           not the sender's form: those are what a retry would hand back, so the
           notice cannot describe words that never reached the database. */
        const faDigits = (value) => String(value).replace(/\d/g, (d) => "۰۱۲۳۴۵۶۷۸۹"[d]);
        const giftMoneyWord = (minor, currency) => (currency === "eur"
            ? `${faDigits((Number(minor) / 100).toFixed(2)).replace('.', '٫')} یورو`
            : `${faMoney(minor)} تومان`);

        const giftApprovedReply = async (env, order, made, booked) => {
            const meta = await giftWorkMeta(env, made.content_slug || "");
            const buyerEmail = await emailOfId(order.user_id);
            const senderName = String(made.sender_name || "").trim() || "—";
            const lines = [
                "✅ سفارش هدیه تأیید شد و کد هدیه صادر شد.\n",
                `📚 اثر: <b>${escTg(meta.title)}</b>`,
                `🔑 کد پیگیری: <code>${escTg(order.order_code)}</code>`,
                `🎁 کد هدیه: <code>${escTg(made.code)}</code>`,
                `👤 اهداکننده: <b>${escTg(senderName)}</b>` +
                (buyerEmail ? ` (<code>${escTg(buyerEmail)}</code>)` : "")
            ];
            if (booked) {
                lines.push(`💰 مبلغ: <b>${giftMoneyWord(booked.amount, booked.currency)}</b>`);
                lines.push(`🤝 سهم پدیدآورنده: <b>${giftMoneyWord(booked.creatorAmount, booked.currency)}</b> (${faDigits(booked.percent)}٪)`);
                lines.push(`🏷 سهم نشر: <b>${giftMoneyWord(booked.publisherAmount, booked.currency)}</b>`);
            } else {
                lines.push("💰 این کارت به‌صورت رایگان صادر شد و فاقد گردش مالی است.");
            }
            return lines.join("\n");
        };

        const approveOrder = async (env, order) => {
            if (!order) return { ok: false, key: "notFound", reply: APPROVE_TEXTS.notFound };
            const slug = order.order_items && order.order_items[0] ? order.order_items[0].content_slug : "";
            const svcHeaders = {
                "apikey": env.SUPABASE_SERVICE_KEY,
                "Authorization": `Bearer ${env.SUPABASE_SERVICE_KEY}`,
                "Content-Type": "application/json"
            };

            const giftIntent = await readGiftIntent(env, order.order_code);
            const existingGift = await findGiftByOrder(env, order.id);
            const isGift = !!giftIntent || effectiveGift(existingGift);
            if (!isGift && existingGift) {
                /* A code left behind by the misrouted-purchase bug. Retire it
                   (pending only) and relabel the order so the ledger and the
                   office's list say what the money actually bought. */
                await revokeOrphanGift(env, existingGift);
                await markOrderPurchase(env, order.id);
            }

            /* Three fingerprints of a complimentary issue: the order already
               says so, it carries no money, or its buyer is on the site
               administrator list. The last is what catches an order made
               before provider='admin' existed -- the exact bug this guard was
               written for. Normalised once, here, before anything is minted:
               the code then carries a zero amount and the publisher-gift flag,
               and the ledger below has no sale to book. */
            const adminGift = isGift && (
                order.provider === "admin"
                || !(Number(order.total_amount) > 0)
                || await isSiteAdminById(order.user_id)
            );
            if (adminGift) {
                await markOrderComplimentary(env, order.id);
                order.total_amount = 0;
                order.provider = "admin";
                order.is_gift = true;
            }

            if (order.status === "completed") {
                /* Paid already -- and paid is only half a promise. A row can sit
                   at completed with no entitlements row behind it, which a reader
                   meets as having paid for a locked door. The access row is
                   finished here as well, and the sentence says that it was. */
                if (isGift) {
                    /* A completed gift order with no code behind it is the same
                       locked-door case wearing a different face: the office
                       approved, the mint failed, and nobody holds the key. Make
                       the code now rather than repeating the failure.

                       A failed mint returns before the share is booked, so this
                       doorway owes both halves of the original approval -- the
                       code, and the money the receipt below reads out. */
                    const made = existingGift || await mintGiftCode(env, order, slug, giftIntent);
                    if (!made) return { ok: false, key: "giftFailed", reply: APPROVE_TEXTS.giftFailed.replace("{order}", escTg(order.order_code)), slug };
                    /* Only a card minted here is missing its money: a code that
                       already existed was made by an approval that booked the
                       share, and re-reading it here would wake the creator a
                       second time for one sale. */
                    let booked = null;
                    if (!existingGift && !adminGift) booked = await creditCreatorSale(env, order, slug, { isGift: true });
                    if (!existingGift) await markOrderGift(env, order.id);
                    return {
                        ok: true, key: existingGift ? "giftAlready" : "giftDone",
                        reply: existingGift
                            ? APPROVE_TEXTS.giftAlready.replace("{code}", escTg(made.code))
                            : await giftApprovedReply(env, order, made, booked),
                        slug, giftCode: made.code
                    };
                }
                if (slug) await grantEntitlement(order.user_id, slug, "purchase", order.id);
                return { ok: true, key: "already", reply: APPROVE_TEXTS.already, slug: slug };
            }

            /* No status filter, on purpose: expired, cancelled and failed orders
               are all approvable. The office has the bank statement in hand, and
               the status is not evidence against it. */
            const upd = await fetch(`${env.SUPABASE_URL}/rest/v1/orders?id=eq.${encodeURIComponent(order.id)}`, {
                method: "PATCH",
                headers: { ...svcHeaders, "Prefer": "return=representation" },
                body: JSON.stringify({ status: "completed", updated_at: new Date().toISOString() })
            }).catch(() => null);
            const updRows = upd && upd.ok ? await upd.json().catch(() => null) : null;
            if (!Array.isArray(updRows) || !updRows.length) {
                return { ok: false, key: "updateFailed", reply: APPROVE_TEXTS.updateFailed, slug: slug };
            }

            if (isGift) {
                /* The sale is booked first, then the code. Nothing is granted to
                   the buyer: a reader who already owns the book must still be able
                   to buy it for a friend, and the friend's door is the code, not
                   the buyer's library. */
                const made = existingGift || await mintGiftCode(env, order, slug, giftIntent);
                if (!made) {
                    return {
                        ok: false, key: "giftFailed",
                        reply: APPROVE_TEXTS.giftFailed.replace("{order}", escTg(order.order_code)),
                        slug: slug
                    };
                }
                await markOrderGift(env, order.id);
                /* The code is handed over in both cases; the difference is
                   whether anyone was paid. A complimentary copy books no share
                   and wakes no creator. */
                const booked = adminGift ? null : await creditCreatorSale(env, order, slug, { isGift: true });
                return {
                    ok: true, key: existingGift ? "giftAlready" : "giftDone",
                    reply: existingGift
                        ? APPROVE_TEXTS.giftAlready.replace("{code}", escTg(made.code))
                        : await giftApprovedReply(env, order, made, booked),
                    slug: slug, giftCode: made.code
                };
            }

            const granted = slug ? await grantEntitlement(order.user_id, slug, "purchase", order.id) : false;
            if (!granted) {
                /* The order is marked paid and the door is still shut. Say so in
                   the chat: the status alone would leave the office believing an
                   approval that the reader cannot feel. */
                return {
                    ok: false,
                    key: "entitlementFailed",
                    reply: `⚠️ سفارش <code>${escTg(order.order_code)}</code> تأیید شد، اما ایجاد دسترسی خودکار با خطا روبه‌رو گردید. لطفاً دسترسی را به‌صورت دستی فعال کنید و به خریدار اطلاع دهید.`,
                    slug: slug
                };
            }

            await creditCreatorSale(env, order, slug);

            return { ok: true, key: "done", reply: APPROVE_TEXTS.done, slug: slug };
        };

        const cleanReqUrl = (str) => {
            if (!str) return "/";
            try {
                const parsedUrl = new URL(str, "https://www.asbpub.ir");
                let cleaned = parsedUrl.pathname.replace(/\/index\.html$/, '').replace(/\.html$/, '').replace(/\/$/, '');
                return cleaned === "" ? "/" : aliasUrl(cleaned);
            } catch (e) {
                return "/";
            }
        };

        const safeJsonParse = async (req) => {
            try { return await req.json(); }
            catch (e) { return {}; }
        };

        const enforceLimit = (str, max) => (str || "").toString().trim().substring(0, max);

        /* The work's title, for the Telegram messages. Reads the public
           book list; a miss costs nothing and falls back to the raw slug. */
        const titleOfSlug = async (slug) => {
            try {
                const res = await fetch(booksJsonUrl());
                if (!res.ok) return slug;
                const books = await res.json();
                const b = Array.isArray(books) ? books.find(x => x.slug === slug) : null;
                return b ? b.title : slug;
            } catch (e) { return slug; }
        };

        /* The buyer's email, for the office messages. Kept beside the other
           payment helpers so every message carries it the same way. */
        const emailOfId = async (userId) => {
            try {
                if (!userId || !SUPABASE_SERVICE_KEY) return "";
                const res = await fetch(`${SUPABASE_URL}/auth/v1/admin/users/${encodeURIComponent(userId)}`, {
                    headers: { "apikey": SUPABASE_SERVICE_KEY, "Authorization": `Bearer ${SUPABASE_SERVICE_KEY}` }
                });
                if (!res.ok) return "";
                const u = await res.json();
                return (u && u.email) ? String(u.email) : "";
            } catch (e) { return ""; }
        };

        /* The buyer's phone, read from the same auth user as the email. It is
           a fallback for the office intent only: an account with an email
           keeps its email line, and the phone fills that same line when there
           is no email to fill it. */
        const phoneOfId = async (userId) => {
            try {
                if (!userId || !SUPABASE_SERVICE_KEY) return "";
                const res = await fetch(`${SUPABASE_URL}/auth/v1/admin/users/${encodeURIComponent(userId)}`, {
                    headers: { "apikey": SUPABASE_SERVICE_KEY, "Authorization": `Bearer ${SUPABASE_SERVICE_KEY}` }
                });
                if (!res.ok) return "";
                const u = await res.json();
                return (u && u.phone) ? String(u.phone).trim() : "";
            } catch (e) { return ""; }
        };

        /* The gateway's payment screen has no name field, so the office
           message reads the name the reader already has on their profile. */
        const profileNameOfId = async (userId) => {
            try {
                if (!userId || !SUPABASE_SERVICE_KEY) return "";
                const res = await fetch(`${SUPABASE_URL}/rest/v1/profiles?id=eq.${encodeURIComponent(userId)}&select=full_name&limit=1`, {
                    headers: { "apikey": SUPABASE_SERVICE_KEY, "Authorization": `Bearer ${SUPABASE_SERVICE_KEY}` }
                });
                if (!res.ok) return "";
                const rows = await res.json().catch(() => null);
                const name = Array.isArray(rows) && rows.length ? String(rows[0].full_name || "").trim() : "";
                return enforceLimit(name, 60);
            } catch (e) { return ""; }
        };

        /* Persian digits with the thousands separator, for the amounts in
           the messages below. */
        const faMoney = (n) => String(Math.round(Number(n) || 0))
            .replace(/\B(?=(\d{3})+(?!\d))/g, "٬")
            .replace(/\d/g, d => "۰۱۲۳۴۵۶۷۸۹"[d]);


        try {
            if (!env.ASB_DATA) return new Response(JSON.stringify({ error: "KV namespace not bound" }), { status: 500, headers: corsHeaders });

            /* A ban used to be for ever, with no way back. In Iran a whole town
               can sit behind one carrier address, and this check runs above every
               route -- including the one that hands a reader the text they paid
               for. One bad comment could lock a paying stranger out of their own
               purchase, permanently, with nothing but "Access Denied" to go on.

               Thirty days now, and /unban in the group lifts it sooner. Long
               enough to see off whoever it was for; short enough that a mistake
               heals itself. */
            const isBanned = await env.ASB_DATA.get(`ban:${clientIP}`);
            if (isBanned) return new Response(JSON.stringify({ error: "Access Denied" }), { status: 403, headers: corsHeaders });

            /* An address that cannot be resolved is still an address: it is
               counted under the literal key "unknown" rather than let through.
               Letting it through made a missing header the cheapest brake defeat
               on the site, and since resolution now falls back to the address
               Cloudflare saw connect, reaching "unknown" means something is
               wrong with the platform -- in which case one shared bucket that
               refuses the twenty-first request a minute is the safer shape. */
            const checkRateLimit = async (actionKey, ttl) => {
                const rlKey = `rl:${actionKey}:${clientIP}`;
                const isLimited = await env.ASB_DATA.get(rlKey);
                if (isLimited) return true;
                const safeTtl = Math.max(60, ttl);
                /* Every allowed request writes a key, and KV has a daily write
                   quota. Once it ran out this throw reached the outer handler
                   and answered 500 -- so exhausting the quota closed comments,
                   the newsletter and checkout for the rest of the day. A brake
                   that cannot be applied should let the car through, not stop
                   it, which is what the other two brakes in this file do. */
                try {
                    await env.ASB_DATA.put(rlKey, "1", { expirationTtl: safeTtl });
                } catch (e) {
                    return false;
                }
                return false;
            };

            /* A ceiling for the whole day on top of the two-minute brake, for the
               lanes where one sender can keep producing. KV is eventually
               consistent, so a burst of parallel requests can slip a few past the
               number; the brake above is what makes a burst impossible in the
               first place, and this is the backstop behind it. The window is
               rewritten on every accepted request, so the day of a sender who
               keeps going really does last a day. */
            const countLimit = async (actionKey, max) => {
                const rlKey = `rlc:${actionKey}`;
                let seen = 0;
                try {
                    const raw = await env.ASB_DATA.get(rlKey);
                    seen = raw ? (parseInt(raw, 10) || 0) : 0;
                } catch (e) {
                    return false;
                }
                if (seen >= max) return true;
                try {
                    await env.ASB_DATA.put(rlKey, String(seen + 1), { expirationTtl: 86400 });
                } catch (e) {
                    return false;
                }
                return false;
            };

            /* Watching a payment land is the one thing on this site that has to
               ask again and again: the office settles card-to-card money by hand,
               and a sender staring at a waiting screen should see their card the
               moment it is minted -- which is a four-second question, not the
               sixty-second one checkRateLimit can give. Its floor of 60 is right
               for the write lanes (a comment can wait a minute and nothing is
               lost); it is also precisely why this page could only ever look once
               a minute, and why every poll but the first came back 429.
               So this is the same brake with a floor of its own, low enough to
               let a genuine watch and the reader's own "check now" through and
               high enough that a script cannot lean on the endpoint. It costs one
               KV write per poll, which every brake in this file already costs, and
               it follows the same rule: a KV that cannot be read or written lets
               the request through rather than answering 500, because running out
               of quota must not close a paying reader's book. */
            const pollSlot = async (actionKey, seconds) => {
                const rlKey = `rlp:${actionKey}:${clientIP}`;
                if (await env.ASB_DATA.get(rlKey).catch(() => null)) return true;
                try {
                    await env.ASB_DATA.put(rlKey, "1", { expirationTtl: seconds });
                } catch (e) { return false; }
                return false;
            };

            /* A count, not a switch. checkRateLimit above is a one-shot brake:
               the first request writes the key and every later one inside the
               window is refused, which suits a like button and does not suit
               these doors. Read as a brake, a reader who mistypes one letter of a
               code cannot correct it for a minute, and the retry that a failed
               spend asks them to make is answered with "wait a moment". So these
               count instead, and the window keeps sliding while a sender really
               does keep knocking. Requests that already reached the ceiling cost
               a read and no write, so this cannot be turned into a KV quota
               burn. */
            const giftRateLimited = async (bucket, max) => {
                const rlKey = `rg:${bucket}:${clientIP}`;
                let seen = 0;
                try {
                    const raw = await env.ASB_DATA.get(rlKey);
                    seen = raw ? (parseInt(raw, 10) || 0) : 0;
                } catch (e) { return false; }
                if (seen >= max) return true;
                try {
                    await env.ASB_DATA.put(rlKey, String(seen + 1), { expirationTtl: 60 });
                } catch (e) { return false; }
                return false;
            };

            // ======================================================================
            // 1-3. Forms, Stats, and Comments
            // ======================================================================

            /* The last write lane with nothing on it but a two-minute brake: an
               empty body, a made-up address and a scripted loop all reached the
               notices chat. It now asks what the comments already ask -- who is
               sending this -- and takes the reply address from the account
               instead of from the form, so a message can be answered without
               trusting anything a stranger typed. */
            if (path === "/api/contact") {
                if (request.method !== "POST") return new Response("Method Not Allowed", { status: 405, headers: corsHeaders });

                /* CORS decides whether a browser may read the answer, never
                   whether it may send one. Without this, any page on the
                   internet can carry a form that posts here. */
                const sentFrom = request.headers.get("Origin") || request.headers.get("Referer") || "";
                if (!ALLOWED_ORIGINS.some((o) => sentFrom === o || sentFrom.startsWith(`${o}/`))) {
                    return new Response(JSON.stringify({ error: "پیام فقط از همین سایت فرستاده می‌شود." }), { status: 403, headers: { ...corsHeaders, "Content-Type": "application/json" } });
                }

                const authHeader = request.headers.get("Authorization");
                if (!authHeader) {
                    return new Response(JSON.stringify({ error: "برای فرستادن پیام وارد حساب خود شوید." }), { status: 401, headers: { ...corsHeaders, "Content-Type": "application/json" } });
                }
                const contactUserReq = await fetch(`${SUPABASE_URL}/auth/v1/user`, {
                    headers: { "apikey": SUPABASE_ANON_KEY, "Authorization": authHeader }
                });
                if (!contactUserReq.ok) {
                    return new Response(JSON.stringify({ error: "نشست شما معتبر نیست. دوباره وارد شوید." }), { status: 401, headers: { ...corsHeaders, "Content-Type": "application/json" } });
                }
                const contactUser = await contactUserReq.json();
                const accountEmail = enforceLimit(contactUser && contactUser.email, 150);
                /* A phone-only account has no address to answer; the office gets
                   the number instead, in the same line the billing notices use. */
                const accountPhone = accountEmail ? "" : enforceLimit(contactUser && contactUser.phone, 20);

                const body = await safeJsonParse(request);
                const senderName = enforceLimit(body.name, 100);
                const senderSubject = enforceLimit(body.subject, 200);
                const senderText = enforceLimit(body.message, 4000);
                if (senderName.length < 2 || senderSubject.length < 2 || senderText.length < 10) {
                    return new Response(JSON.stringify({ error: "نام، موضوع و متن پیام را کامل بنویسید." }), { status: 400, headers: { ...corsHeaders, "Content-Type": "application/json" } });
                }

                /* Checked after the body, not before it: a reader who forgot one
                   word should be told so and allowed to fix it at once, not put
                   in the corner for two minutes. An invalid body costs a string
                   comparison and never reaches the notices chat, so nothing is
                   gained by braking it. */
                if (await checkRateLimit("contact", 120)) {
                    return new Response(JSON.stringify({ error: "هنوز از پیام آخرتان دو دقیقه نگذشته است." }), { status: 429, headers: { ...corsHeaders, "Content-Type": "application/json" } });
                }
                if (await countLimit(`contact:${contactUser.id}`, 20)) {
                    return new Response(JSON.stringify({ error: "شما امروز بیش از اندازه‌ی معمول پیام فرستاده‌اید. فردا دوباره تلاش کنید." }), { status: 429, headers: { ...corsHeaders, "Content-Type": "application/json" } });
                }

                const message = `<b>📬 پیام جدید از فرم تماس</b>\n\n<b>👤 نام:</b> ${escTg(senderName)}\n${accountPhone ? `📱 شماره: <code>${escTg(accountPhone)}</code>` : `<b>📧 ای‌میل حساب:</b> ${escTg(accountEmail)}`}\n<b>📌 موضوع:</b> ${escTg(senderSubject)}\n\n<b>📝 پیام:</b>\n${escTg(senderText)}`;

                ctx.waitUntil(fetch(`https://api.telegram.org/bot${BOT_TOKEN}/sendMessage`, {
                    method: "POST", headers: { "Content-Type": "application/json" },
                    body: JSON.stringify({ chat_id: NOTICE_CHAT_ID, text: message, parse_mode: "HTML" })
                }));
                return new Response(JSON.stringify({ ok: true }), { status: 200, headers: { ...corsHeaders, "Content-Type": "application/json" } });
            }

            if (path === "/api/newsletter" && request.method === "POST") {
                if (await checkRateLimit("newsletter", 120)) {
                    return new Response(JSON.stringify({ error: "لطفاً کمی صبر کنید و دوباره تلاش کنید." }), { status: 429, headers: { ...corsHeaders, "Content-Type": "application/json" } });
                }

                const body = await safeJsonParse(request);
                const email = enforceLimit(body.email, 150).toLowerCase();

                if (!/^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/.test(email)) {
                    return new Response(JSON.stringify({ error: "نشانی ایمیل معتبر نیست." }), { status: 400, headers: { ...corsHeaders, "Content-Type": "application/json" } });
                }

                const subKey = `news:${email}`;
                const existing = await env.ASB_DATA.get(subKey);

                /* One sentence for both answers. This box used to say "this
                   address is already on the list" to an address it recognised
                   and "welcome" to one it did not, which made a public form with
                   no account behind it into a directory: type an address and the
                   wording told you whether a reader here owns it. Both replies
                   are the same truth -- the address is on the list either way --
                   and the form only ever prints this string, so nothing downstream
                   has to change. */
                const subscribedReply = { success: true, message: "شما با موفقیت به عضویت خبرنامه‌ی نشر اسب درآمدید. سپاسگزاریم." };

                if (existing) {
                    return new Response(JSON.stringify(subscribedReply), { headers: { ...corsHeaders, "Content-Type": "application/json" } });
                }

                const persianDate = new Intl.DateTimeFormat('fa-IR', { year: 'numeric', month: 'long', day: 'numeric' }).format(new Date());
                const unsubToken = crypto.randomUUID();
                // The address is the record. Where it was typed from is not ours to
                // keep, and data not kept cannot leak.
                await env.ASB_DATA.put(subKey, JSON.stringify({ email, at: Date.now(), token: unsubToken }));
                await env.ASB_DATA.put(`newstoken:${unsubToken}`, email);

                ctx.waitUntil(fetch(`https://api.telegram.org/bot${BOT_TOKEN}/sendMessage`, {
                    method: "POST",
                    headers: { "Content-Type": "application/json" },
                    body: JSON.stringify({
                        chat_id: NOTICE_CHAT_ID,
                        text: `📮 <b>عضو تازه‌ی خبرنامه</b>\n\n<b>ایمیل:</b> <code>${escTg(email)}</code>\n<b>تاریخ:</b> ${persianDate}\n\n<b>پیوند لغو این عضویت این کاربر:</b>\nhttps://www.asbpub.ir/api/newsletter/unsubscribe?token=${unsubToken}`,
                        parse_mode: "HTML",
                        disable_web_page_preview: true
                    })
                }));

                return new Response(JSON.stringify(subscribedReply), { headers: { ...corsHeaders, "Content-Type": "application/json" } });
            }

            /* --------------------------------------------------------------
               The account page needs two things the public form cannot give
               it: whether the signed-in reader is on the list, and a way to
               join or leave without typing their address again.

               Subscriptions are keyed by email, and the only trustworthy
               source of a reader's email is their Supabase token -- never the
               request body, which anyone can write. Every route here asks
               Supabase who the caller is before it touches anything.
               -------------------------------------------------------------- */
            const userFromToken = async (authHeader) => {
                if (!authHeader || !SUPABASE_URL || !SUPABASE_ANON_KEY) return null;
                try {
                    const res = await fetch(`${SUPABASE_URL}/auth/v1/user`, {
                        headers: { "apikey": SUPABASE_ANON_KEY, "Authorization": authHeader }
                    });
                    if (!res.ok) return null;
                    return (await res.json()) || null;
                } catch (e) {
                    return null;
                }
            };
            const emailFromToken = async (authHeader) => {
                const user = await userFromToken(authHeader);
                return (user && user.email) ? String(user.email).toLowerCase() : null;
            };

            if (path === "/api/newsletter/status" && request.method === "GET") {
                const email = await emailFromToken(request.headers.get("Authorization"));
                if (!email) return new Response(JSON.stringify({ error: "Unauthorized" }), { status: 401, headers: { ...corsHeaders, "Content-Type": "application/json" } });

                const record = await env.ASB_DATA.get(`news:${email}`);
                return new Response(JSON.stringify({ email, subscribed: !!record }), {
                    headers: { ...corsHeaders, "Content-Type": "application/json", "Cache-Control": "no-store" }
                });
            }

            if (path === "/api/newsletter/toggle" && request.method === "POST") {
                const email = await emailFromToken(request.headers.get("Authorization"));
                if (!email) return new Response(JSON.stringify({ error: "Unauthorized" }), { status: 401, headers: { ...corsHeaders, "Content-Type": "application/json" } });

                const body = await safeJsonParse(request);
                const wantsIn = body.subscribe !== false;
                const subKey = `news:${email}`;
                const existing = await env.ASB_DATA.get(subKey);

                if (wantsIn) {
                    if (!existing) {
                        const unsubToken = crypto.randomUUID();
                        /* The same rule the public form keeps: the address is the
                           record. Where the switch was thrown from is not ours to
                           hold, and this route knows the account it belongs to
                           anyway -- an address adds nothing a reader can use and
                           everything a leak would cost. */
                        await env.ASB_DATA.put(subKey, JSON.stringify({ email, at: Date.now(), token: unsubToken, via: "account" }));
                        await env.ASB_DATA.put(`newstoken:${unsubToken}`, email);
                        ctx.waitUntil(fetch(`https://api.telegram.org/bot${BOT_TOKEN}/sendMessage`, {
                            method: "POST",
                            headers: { "Content-Type": "application/json" },
                            body: JSON.stringify({
                                chat_id: NOTICE_CHAT_ID,
                                text: `📮 <b>عضو تازه‌ی خبرنامه</b> (از صفحه‌ی حساب)\n\n<b>ایمیل:</b> <code>${escTg(email)}</code>`,
                                parse_mode: "HTML",
                                disable_web_page_preview: true
                            })
                        }));
                    }
                    return new Response(JSON.stringify({ subscribed: true }), { headers: { ...corsHeaders, "Content-Type": "application/json" } });
                }

                if (existing) {
                    try {
                        const rec = JSON.parse(existing);
                        if (rec.token) await env.ASB_DATA.delete(`newstoken:${rec.token}`);
                    } catch (e) { }
                    await env.ASB_DATA.delete(subKey);
                    ctx.waitUntil(fetch(`https://api.telegram.org/bot${BOT_TOKEN}/sendMessage`, {
                        method: "POST",
                        headers: { "Content-Type": "application/json" },
                        body: JSON.stringify({
                            chat_id: NOTICE_CHAT_ID,
                            text: `🚫 <b>لغو عضویت خبرنامه</b> (از صفحه‌ی حساب)\n\n<b>ایمیل:</b> <code>${escTg(email)}</code>`,
                            parse_mode: "HTML",
                            disable_web_page_preview: true
                        })
                    }));
                }
                return new Response(JSON.stringify({ subscribed: false }), { headers: { ...corsHeaders, "Content-Type": "application/json" } });
            }

            /* --------------------------------------------------------------
               Changing the login address takes the subscription with it.

               Once the change is confirmed the token carries only the new
               address, and the old one is gone from the only place this Worker
               may read it from. So the reader records it while they still have
               it and collects it afterwards. The note is keyed by the token's
               user id and never by anything in the body: one reader must not be
               able to spend another reader's note.

               Both lanes answer the same whether or not a subscription exists,
               for the reason the public form gives -- this must not turn into a
               directory of who is on the list. They keep separate brakes: the
               code arrives within a minute or two, and one shared bucket would
               refuse the very finish that prepare just made possible.
               -------------------------------------------------------------- */
            if (path === "/api/newsletter/prepare-email-change" && request.method === "POST") {
                if (await checkRateLimit("newsletter-prepare", 120)) {
                    return new Response(JSON.stringify({ error: "Rate limit exceeded." }), { status: 429, headers: { ...corsHeaders, "Content-Type": "application/json" } });
                }
                const user = await userFromToken(request.headers.get("Authorization"));
                if (!user || !user.id || !user.email) return new Response(JSON.stringify({ error: "Unauthorized" }), { status: 401, headers: { ...corsHeaders, "Content-Type": "application/json" } });

                const email = String(user.email).toLowerCase();
                if (await env.ASB_DATA.get(`news:${email}`)) {
                    await env.ASB_DATA.put(`nlmove:${user.id}`, JSON.stringify({ email }), { expirationTtl: 3600 });
                }
                return new Response(JSON.stringify({ ok: true }), { headers: { ...corsHeaders, "Content-Type": "application/json", "Cache-Control": "no-store" } });
            }

            if (path === "/api/newsletter/finish-email-change" && request.method === "POST") {
                if (await checkRateLimit("newsletter-finish", 120)) {
                    return new Response(JSON.stringify({ error: "Rate limit exceeded." }), { status: 429, headers: { ...corsHeaders, "Content-Type": "application/json" } });
                }
                const user = await userFromToken(request.headers.get("Authorization"));
                if (!user || !user.id || !user.email) return new Response(JSON.stringify({ error: "Unauthorized" }), { status: 401, headers: { ...corsHeaders, "Content-Type": "application/json" } });

                const newEmail = String(user.email).toLowerCase();
                const moveKey = `nlmove:${user.id}`;
                const rawMove = await env.ASB_DATA.get(moveKey);
                /* Spent or not the note goes, and it goes first: a second finish
                   must find nothing, and a note this request cannot use must not
                   survive it to be tried again later. */
                await env.ASB_DATA.delete(moveKey);

                let oldEmail = "";
                if (rawMove) {
                    try { oldEmail = String(JSON.parse(rawMove).email || "").toLowerCase(); } catch (e) { }
                }
                if (oldEmail && oldEmail !== newEmail) {
                    const oldRaw = await env.ASB_DATA.get(`news:${oldEmail}`);
                    if (oldRaw) {
                        /* The list did not gain a reader, it moved one, so the
                           news desk hears nothing. An address already on the list
                           keeps its own record and its own unsubscribe link;
                           only the old one is retired. */
                        if (!await env.ASB_DATA.get(`news:${newEmail}`)) {
                            const unsubToken = crypto.randomUUID();
                            await env.ASB_DATA.put(`news:${newEmail}`, JSON.stringify({ email: newEmail, at: Date.now(), token: unsubToken, via: "account" }));
                            await env.ASB_DATA.put(`newstoken:${unsubToken}`, newEmail);
                        }
                        try {
                            const rec = JSON.parse(oldRaw);
                            if (rec.token) await env.ASB_DATA.delete(`newstoken:${rec.token}`);
                        } catch (e) { }
                        await env.ASB_DATA.delete(`news:${oldEmail}`);
                    }
                }
                return new Response(JSON.stringify({ ok: true }), { headers: { ...corsHeaders, "Content-Type": "application/json", "Cache-Control": "no-store" } });
            }

            if (path === "/api/newsletter/unsubscribe") {
                const isPost = request.method === "POST";
                let token = enforceLimit(url.searchParams.get("token"), 100);
                /* The e-mail-only path is gone. It removed anybody whose address
                   you happened to know, with no proof of any kind -- one short
                   script could have emptied the whole list. Only the signed link
                   from the newsletter itself unsubscribes now; a reader who wants
                   out and has lost the link does it from their account page. */

                if (isPost) {
                    try {
                        const form = await request.formData();
                        token = enforceLimit(form.get("token"), 100) || token;

                    } catch (e) { }
                }

                const safeToken = /^[a-f0-9-]{0,64}$/i.test(token) ? token : "";

                const shell = (inner) => new Response(
                    `<!DOCTYPE html><html lang="fa-IR" dir="rtl"><head><meta charset="UTF-8"><meta name="viewport" content="width=device-width, initial-scale=1.0"><meta name="robots" content="noindex"><title>لغو عضویت خبرنامه | نشر اسب</title><style>body{margin:0;min-height:100vh;display:flex;align-items:center;justify-content:center;background:#F9F8F5;color:#1A1A1A;font-family:system-ui,-apple-system,'Segoe UI',Roboto,sans-serif;padding:20px}.box{max-width:460px;width:100%;text-align:center;background:#fff;border:1px solid #E6E2D6;border-radius:16px;padding:2.5rem 2rem}h1{font-size:1.35rem;margin:0 0 1rem}p{line-height:2;color:#555;margin:0 0 1.5rem;font-size:.95rem}input{width:100%;box-sizing:border-box;border:1px solid #E6E2D6;border-radius:8px;padding:12px 14px;font-family:inherit;font-size:.95rem;margin-bottom:1rem;direction:ltr;text-align:left}button,a.btn{display:inline-block;background:#D49A00;color:#fff;border:0;text-decoration:none;font-family:inherit;font-weight:700;font-size:.95rem;padding:12px 28px;border-radius:8px;cursor:pointer}a.plain{display:block;margin-top:1rem;color:#555;font-size:.85rem}</style></head><body><div class="box">${inner}</div></body></html>`,
                    { status: 200, headers: { "Content-Type": "text/html; charset=utf-8", "Cache-Control": "no-store" } }
                );

                const doneMsg = `<h1>عضویت شما لغو شد</h1><p>ارسال خبرنامه برای شما متوقف شد. هر زمان که مایل بودید می‌توانید از پایین صفحات وبگاه نشر اسب دوباره عضو شوید.</p><a class="btn" href="https://www.asbpub.ir/">بازگشت به نشر اسب</a>`;

                const invalidMsg = `<h1>این پیوند معتبر نیست</h1><p>پیوند لغو عضویت نامعتبر است یا پیش‌تر استفاده شده است. از پیوندی که در پایین نامه‌های خبرنامه آمده استفاده کنید، یا عضویت را از صفحه‌ی حساب کاربری‌تان مدیریت کنید.</p><a class="btn" href="https://www.asbpub.ir/">بازگشت به نشر اسب</a>`;

                const removeEmail = async (email) => {
                    const raw = await env.ASB_DATA.get(`news:${email}`);
                    if (!raw) return;
                    try {
                        const rec = JSON.parse(raw);
                        if (rec.token) await env.ASB_DATA.delete(`newstoken:${rec.token}`);
                    } catch (e) { }
                    await env.ASB_DATA.delete(`news:${email}`);
                    ctx.waitUntil(fetch(`https://api.telegram.org/bot${BOT_TOKEN}/sendMessage`, {
                        method: "POST",
                        headers: { "Content-Type": "application/json" },
                        body: JSON.stringify({
                            chat_id: NOTICE_CHAT_ID,
                            text: `🚫 <b>لغو عضویت خبرنامه</b>\n\n<b>ایمیل:</b> <code>${escTg(email)}</code>`,
                            parse_mode: "HTML",
                            disable_web_page_preview: true
                        })
                    }));
                };

                if (safeToken) {
                    const email = await env.ASB_DATA.get(`newstoken:${safeToken}`);
                    if (email) {
                        if (!isPost) {
                            return shell(`<h1>لغو عضویت خبرنامه</h1><p>می‌خواهید نشانی <b>${escTg(email)}</b> از فهرست خبرنامه‌ی نشر اسب خارج شود؟</p><form method="POST" action="/api/newsletter/unsubscribe"><input type="hidden" name="token" value="${safeToken}"><button type="submit">بله، لغو عضویت</button></form><a class="plain" href="https://www.asbpub.ir/">انصراف و بازگشت</a>`);
                        }
                        await removeEmail(email);
                        return shell(doneMsg);
                    }
                }

                return shell(invalidMsg);
            }

            /* Supabase tells us about a new member. Signing up happens entirely
               between the browser and Supabase, so the worker never sees it; a
               database trigger posts here instead.

               The shared secret is the whole of the authentication, and that is
               proportionate: this route reads nothing and writes nothing. It only
               speaks into the private group, so a forged call costs one false
               message and no more. */
            if (path === "/api/hooks/new-user" && request.method === "POST") {
                if (!env.HOOK_SECRET || request.headers.get("X-Asb-Hook-Secret") !== env.HOOK_SECRET) {
                    return new Response("Forbidden", { status: 403, headers: corsHeaders });
                }

                const hookBody = await safeJsonParse(request);
                const memberEmail = enforceLimit(hookBody.email, 150);
                const memberName = enforceLimit(hookBody.name, 120);
                const memberPhone = enforceLimit(hookBody.phone, 20);
                const hookKind = enforceLimit(hookBody.kind, 20);
                if (!memberEmail && !memberName && !memberPhone) {
                    return new Response(JSON.stringify({ ok: true }), { headers: { ...corsHeaders, "Content-Type": "application/json" } });
                }

                const joinedAt = new Intl.DateTimeFormat("fa-IR", {
                    year: "numeric", month: "long", day: "numeric",
                    hour: "2-digit", minute: "2-digit", timeZone: "Asia/Tehran"
                }).format(new Date());

                /* GoTrue stores auth.users.phone without the leading "+", so an
                   Iranian mobile arrives as 989xxxxxxxxx. Show it the way the
                   profile page does (09xxxxxxxxx) and leave anything unexpected
                   untouched. */
                const memberPhoneLabel = /^989\d{9}$/.test(memberPhone) ? `0${memberPhone.slice(2)}` : memberPhone;

                const identityLines = [
                    memberName ? `<b>نام:</b> ${escTg(memberName)}` : "",
                    memberEmail ? `<b>ایمیل:</b> <code>${escTg(memberEmail)}</code>` : "",
                    memberPhoneLabel ? `<b>شماره‌ی همراه:</b> <code>${escTg(memberPhoneLabel)}</code>` : ""
                ].filter(Boolean).join("\n");

                const hookText = hookKind === "named"
                    ? `✍️ <b>عضو تازه نامش را گذاشت</b>\n\n${identityLines}`
                    : `🎉 <b>عضو تازه‌ی نشر اسب</b>\n\n${identityLines}\n<b>تاریخ:</b> ${joinedAt}`;

                ctx.waitUntil(fetch(`https://api.telegram.org/bot${BOT_TOKEN}/sendMessage`, {
                    method: "POST",
                    headers: { "Content-Type": "application/json" },
                    body: JSON.stringify({
                        chat_id: NOTICE_CHAT_ID, text: hookText,
                        parse_mode: "HTML", disable_web_page_preview: true
                    })
                }));

                return new Response(JSON.stringify({ ok: true }), { headers: { ...corsHeaders, "Content-Type": "application/json" } });
            }

            if (path === "/api/view" && request.method === "POST") {
                const body = await safeJsonParse(request);
                if (!body.url) return new Response(JSON.stringify({ error: "Missing URL" }), { status: 400, headers: corsHeaders });
                const safeUrl = cleanReqUrl(body.url);
                const visitorId = enforceLimit(body.visitorId, 100) || clientIP;
                const stub = getArticleStatsStub(env, safeUrl);

                /* A crawler that runs JavaScript looks exactly like a first-time
                   reader, and there are far more of them than of us. They are
                   welcome to read the figures; they do not get to add to them. */
                const viewUA = (request.headers.get("User-Agent") || "").toLowerCase();
                const looksAutomated = !viewUA || /bot|crawl|spider|slurp|preview|headless|lighthouse|monitor|python|curl|wget|scrap|http-client/.test(viewUA);

                if (body.action !== "get_stats" && !looksAutomated) {
                    const doRes = await stub.fetch("https://do/", {
                        method: "POST",
                        headers: { "Content-Type": "application/json" },
                        body: JSON.stringify({
                            op: "view",
                            visitorId,
                            clientIP
                        })
                    });
                    const stats = await doRes.json();
                    ctx.waitUntil(updateTopLists(env, safeUrl, stats));
                    return new Response(JSON.stringify({ views: stats.views, likes: stats.likes }), { headers: { ...corsHeaders, "Content-Type": "application/json", "Cache-Control": "no-store, no-cache, must-revalidate" } });
                }

                const readRes = await stub.fetch("https://do/", { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ op: "read" }) });
                const stats = await readRes.json();
                return new Response(JSON.stringify({ views: stats.views, likes: stats.likes }), { headers: { ...corsHeaders, "Content-Type": "application/json", "Cache-Control": "no-store, no-cache, must-revalidate" } });
            }

            if (path === "/api/like" && request.method === "POST") {
                if (await checkRateLimit("like", 60)) {
                    return new Response(JSON.stringify({ error: "Rate limit exceeded." }), { status: 429, headers: { ...corsHeaders, "Content-Type": "application/json" } });
                }
                const body = await safeJsonParse(request);
                if (!body.url) return new Response(JSON.stringify({ error: "Missing URL" }), { status: 400, headers: corsHeaders });
                const safeUrl = cleanReqUrl(body.url);
                const visitorId = enforceLimit(body.visitorId, 100) || clientIP;
                const stub = getArticleStatsStub(env, safeUrl);
                const doRes = await stub.fetch("https://do/", {
                    method: "POST",
                    headers: { "Content-Type": "application/json" },
                    body: JSON.stringify({
                        op: "like",
                        action: body.action,
                        visitorId: visitorId
                    })
                });
                const stats = await doRes.json();
                ctx.waitUntil(updateTopLists(env, safeUrl, stats));
                return new Response(JSON.stringify({ views: stats.views, likes: stats.likes }), { headers: { ...corsHeaders, "Content-Type": "application/json", "Cache-Control": "no-store, no-cache, must-revalidate" } });
            }

            if (path === "/api/top" && request.method === "GET") {
                const id = env.SITE_STATS_DO.idFromName("global");
                const stub = env.SITE_STATS_DO.get(id);
                const res = await stub.fetch("https://do/", { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ op: "read" }) });
                let topStats = await res.json();
                topStats.topViews = topStats.topViews.filter(i => !isExcludedFromStats(i.url)).slice(0, 10);
                topStats.topLikes = topStats.topLikes.filter(i => !isExcludedFromStats(i.url)).slice(0, 10);
                return new Response(JSON.stringify(topStats), { headers: { ...corsHeaders, "Content-Type": "application/json", "Cache-Control": "public, max-age=300" } });
            }

            /* The supporters count on the home page: everyone who supported the
               press through Daramet (its own public API, Total) plus everyone
               who supported a work through our gateway (tip_supporter_count).
               Numbers only, kept for ten minutes. Without DARAMET_TOKEN the
               Daramet part is null and the page keeps the number it was built
               with; the token is the owner's to set (wrangler secret put). */
            if (path === "/api/supporters" && request.method === "GET") {
                const cacheKey = "supporters:v1";
                try {
                    const kept = await env.ASB_DATA.get(cacheKey);
                    if (kept) return new Response(kept, { headers: { ...corsHeaders, "Content-Type": "application/json", "Cache-Control": "public, max-age=300" } });
                } catch (e) { /* ask afresh */ }
                const bounded = (url, init) => fetch(url, { ...init, signal: AbortSignal.timeout(6000) });
                let daramet = null;
                if (env.DARAMET_TOKEN) {
                    try {
                        const res = await bounded("https://daramet.com/api/v2/Total", { headers: { "Authorization": env.DARAMET_TOKEN } });
                        if (res.ok) {
                            const body = await res.json();
                            const n = Number(body && body.total_donates);
                            if (Number.isFinite(n) && n >= 0) daramet = Math.floor(n);
                        }
                    } catch (e) { daramet = null; }
                }
                let gateway = null;
                if (env.SUPABASE_URL && env.SUPABASE_SERVICE_KEY) {
                    try {
                        const res = await bounded(`${env.SUPABASE_URL}/rest/v1/rpc/tip_supporter_count`, {
                            method: "POST",
                            headers: { "apikey": env.SUPABASE_SERVICE_KEY, "Authorization": `Bearer ${env.SUPABASE_SERVICE_KEY}`, "Content-Type": "application/json" },
                            body: "{}"
                        });
                        if (res.ok) {
                            const n = Number(await res.json());
                            if (Number.isFinite(n) && n >= 0) gateway = Math.floor(n);
                        }
                    } catch (e) { gateway = null; }
                }
                const out = JSON.stringify({ daramet, gateway });
                if (daramet !== null && gateway !== null) {
                    try { ctx.waitUntil(env.ASB_DATA.put(cacheKey, out, { expirationTtl: 600 })); } catch (e) { /* uncached is fine */ }
                }
                return new Response(out, { headers: { ...corsHeaders, "Content-Type": "application/json", "Cache-Control": "public, max-age=300" } });
            }

            if (path === "/api/stats" && request.method === "GET") {
                let cached = await env.ASB_DATA.get("stats_map");
                /* A map in which every work has 0 views was built from a
                   catalogue the worker could not match (an old copy, before the
                   works' first addresses were in it): the «most read» sort then
                   changed nothing. Such a map counts as no map at all. */
                if (cached) {
                    try {
                        const vals = Object.values(JSON.parse(cached) || {});
                        if (vals.length && vals.every(v => !(v && v.views))) cached = null;
                    } catch (e) { cached = null; }
                }
                if (!cached) {
                    /* Every reader who arrives while the cache is cold used to start
                       a rebuild of their own, and a rebuild asks every Durable Object
                       in turn. Twenty readers at once meant twenty full sweeps. One
                       short-lived flag lets the first of them do the work and the
                       rest walk past. */
                    let rebuilding = null;
                    try { rebuilding = await env.ASB_DATA.get("stats_map:building"); }
                    catch (e) { /* if KV cannot answer, rebuilding once too often is the smaller harm */ }
                    if (!rebuilding) {
                        ctx.waitUntil((async () => {
                            try { await env.ASB_DATA.put("stats_map:building", "1", { expirationTtl: 120 }); }
                            catch (e) { }
                            await rebuildTopLists(env).catch(() => { });
                        })());
                    }
                    // The cache is cold. rebuildTopLists asks every Durable
                    // Object in turn, one round trip each, so with fifty works
                    // the first reader after the cache expired used to sit and
                    // wait for fifty of them. It runs in the background now and
                    // this reader gets an empty answer instead of a long pause;
                    // the next one gets the real numbers.
                    return new Response("{}", {
                        headers: { ...corsHeaders, "Content-Type": "application/json", "Cache-Control": "no-store" }
                    });
                }
                return new Response(cached, {
                    headers: { ...corsHeaders, "Content-Type": "application/json", "Cache-Control": "public, max-age=600" }
                });
            }

            if (path === "/api/preorder/counts" && request.method === "GET") {
                /* Social proof for the home band's preorder card: how many
                   readers actually PAID for a work. entitlements rows are
                   UNIQUE(user_id, content_slug), so one row per buyer; only
                   access_type = 'purchase' counts -- gifts, staff grants and
                   saved marks are not buyers. The home script draws its own
                   line: nothing below ten buyers is ever shown.

                   A KV cache answers in one hop. When it is cold this endpoint
                   counts the slugs in front of the reader and answers with the
                   real numbers, then writes the cache on the way out; it no
                   longer hands back an empty map and counts behind the reader's
                   back, which made the first visitor after every ten-minute
                   expiry see a card with no line on it at all. /api/stats below
                   keeps its own older arrangement on purpose -- its rebuild is
                   genuinely expensive -- so the two read differently on
                   purpose. */
                const proofSlugs = (url.searchParams.get("slugs") || "")
                    .split(",").map((s) => s.trim().toLowerCase())
                    .filter((s) => /^[a-z0-9][a-z0-9-]{0,79}$/.test(s)).slice(0, 12);
                if (!proofSlugs.length) {
                    return new Response("{}", {
                        headers: { ...corsHeaders, "Content-Type": "application/json", "Cache-Control": "public, max-age=600" }
                    });
                }
                const proofKey = "preorder_counts:" + proofSlugs.slice().sort().join(",");

                /* count=exact with a 0-0 window: Postgres counts the matching
                   rows and returns the total in Content-Range without shipping
                   them. One indexed COUNT per slug, so the whole map costs at
                   most a dozen such queries -- cheap enough to answer the
                   reader standing in front of us. Its own function so the cold
                   path below and any later fill share one definition of what
                   "count" means. */
                const countProofSlugs = async () => {
                    const counts = {};
                    for (const slug of proofSlugs) {
                        try {
                            const r = await fetch(`${env.SUPABASE_URL}/rest/v1/entitlements?content_slug=eq.${encodeURIComponent(slug)}&access_type=eq.purchase&select=content_slug`, {
                                headers: {
                                    "apikey": env.SUPABASE_SERVICE_KEY,
                                    "Authorization": "Bearer " + env.SUPABASE_SERVICE_KEY,
                                    "Prefer": "count=exact",
                                    "Range": "0-0"
                                }
                            });
                            if (!r.ok) continue;
                            const range = r.headers.get("content-range") || "";
                            const total = parseInt(range.split("/")[1] || "0", 10);
                            if (Number.isFinite(total) && total >= 0) counts[slug] = total;
                        } catch (e) { /* one slug failing leaves the others whole */ }
                    }
                    return counts;
                };

                let proofCached = null;
                try { proofCached = await env.ASB_DATA.get(proofKey); } catch (e) { }
                if (proofCached) {
                    return new Response(proofCached, {
                        headers: { ...corsHeaders, "Content-Type": "application/json", "Cache-Control": "public, max-age=600" }
                    });
                }
                const proofBuilding = proofKey + ":building";
                let proofBusy = null;
                try { proofBusy = await env.ASB_DATA.get(proofBuilding); } catch (e) { }

                /* The cache is cold. This used to hand back an empty map and do
                   the counting in the background, on the reasoning that /api/stats
                   does: there a rebuild means one round trip to every Durable
                   Object in turn, so making a reader wait for it would be a long
                   pause. Here a rebuild is a single indexed COUNT per slug, and
                   there is at most a dozen. Paying it in front of the reader costs
                   that reader one quick query and saves the site a card that
                   silently says nobody has bought the book yet -- a wrong answer
                   reads far worse than a slightly slower one. The background fill
                   stays, so the readers after this one still come out of the cache
                   in one hop and this only ever happens once per expiry. */
                if (proofBusy) {
                    /* Someone else is already counting this same set. Asking KV
                       again is cheap and this path only runs while a build is in
                       flight, so the reader waits the moment it takes rather than
                       repeating the queries. If that build died before writing,
                       we fall through and count it here instead. */
                    for (let i = 0; i < 3 && !proofCached; i++) {
                        await new Promise((r) => setTimeout(r, 150));
                        try { proofCached = await env.ASB_DATA.get(proofKey); } catch (e) { }
                    }
                    if (proofCached) {
                        return new Response(proofCached, {
                            headers: { ...corsHeaders, "Content-Type": "application/json", "Cache-Control": "public, max-age=600" }
                        });
                    }
                } else {
                    try { await env.ASB_DATA.put(proofBuilding, "1", { expirationTtl: 120 }); } catch (e) { }
                    const proofCounts = await countProofSlugs();
                    if (Object.keys(proofCounts).length) {
                        const body = JSON.stringify(proofCounts);
                        /* The write rides along on this request's own lifetime
                           rather than a waitUntil: the response below is about to
                           claim these numbers, and the cache behind it should not
                           be a promise a cancelled request might not keep. */
                        await env.ASB_DATA.put(proofKey, body, { expirationTtl: 600 }).catch(() => { });
                        await env.ASB_DATA.delete(proofBuilding).catch(() => { });
                        return new Response(body, {
                            headers: { ...corsHeaders, "Content-Type": "application/json", "Cache-Control": "public, max-age=600" }
                        });
                    }
                    /* Every count failed -- a Supabase hiccup, not an absence of
                       buyers. Report nothing rather than a zero, release the flag
                       so the next reader retries, and let them draw no line. */
                    await env.ASB_DATA.delete(proofBuilding).catch(() => { });
                }

                return new Response("{}", {
                    headers: { ...corsHeaders, "Content-Type": "application/json", "Cache-Control": "no-store" }
                });
            }

            if (path === "/api/comments" && request.method === "GET") {
                const targetUrl = cleanReqUrl(url.searchParams.get("url"));
                if (!targetUrl) return new Response("[]", { headers: corsHeaders });

                const { comments: commentsList = [] } = await commentsOp(env, targetUrl, { op: "list" });
                const approvedComments = commentsList.filter(c => c.status === 'approved');

                const formattedComments = approvedComments.map(c => ({
                    id: c.id, url: c.url, name: c.name, text: c.content,
                    date: c.persian_date, timestamp: c.created_at, parentId: c.parent_id,
                    likes: c.likes || 0, role: c.official_role || null
                }));

                return new Response(JSON.stringify(formattedComments), { headers: { ...corsHeaders, "Content-Type": "application/json", "Cache-Control": "no-store, no-cache, must-revalidate" } });
            }

            /* The reader's own comments, for the library's دیدگاه tab.
               Each indexed entry is re-verified against its page's comment
               store: ones the office deleted are pruned from the shelf,
               suspended ones are hidden, pending ones are reported as
               pending, and approved ones reach the shelf with the same
               date the reader saw under the work itself. */
            if (path === "/api/my/comments" && request.method === "GET") {
                const mycAuth = request.headers.get("Authorization");
                if (!mycAuth) return new Response(JSON.stringify({ error: "Unauthorized" }), { status: 401, headers: corsHeaders });
                const mycUserReq = await fetch(`${SUPABASE_URL}/auth/v1/user`, {
                    headers: { "apikey": SUPABASE_ANON_KEY, "Authorization": mycAuth }
                });
                if (!mycUserReq.ok) return new Response(JSON.stringify({ error: "Invalid Token" }), { status: 401, headers: corsHeaders });
                const mycUser = await mycUserReq.json().catch(() => null);
                if (!mycUser || !mycUser.id) return new Response(JSON.stringify({ error: "Invalid Token" }), { status: 401, headers: corsHeaders });

                const idxKey = `myc:${mycUser.id}`;
                const raw = await env.ASB_DATA.get(idxKey);
                let entries = null;
                try { entries = raw ? JSON.parse(raw) : null; } catch (e) { entries = null; }
                if (!Array.isArray(entries)) {
                    return new Response(JSON.stringify([]), { headers: { ...corsHeaders, "Content-Type": "application/json" } });
                }

                const results = [];
                const kept = [];
                for (const entry of entries) {
                    if (!entry || !entry.u || !entry.i) continue;
                    let comment = null;
                    try {
                        const { comments: pageComments = [] } = await commentsOp(env, entry.u, { op: "list" });
                        comment = pageComments.find(c => c.id === entry.i) || null;
                    } catch (e) { comment = null; }
                    if (!comment) continue; /* deleted by the office: pruned */
                    kept.push(entry);
                    if (comment.status === 'approved' || comment.status === 'pending') {
                        results.push({
                            url: comment.url,
                            id: comment.id,
                            status: comment.status,
                            excerpt: comment.content,
                            date: comment.persian_date || '',
                            created_at: comment.created_at,
                            parent: !!comment.parent_id
                        });
                    }
                }
                if (kept.length !== entries.length) {
                    ctx.waitUntil(env.ASB_DATA.put(idxKey, JSON.stringify(kept), { expirationTtl: 31536000 }).catch(() => { }));
                }

                return new Response(JSON.stringify(results), { headers: { ...corsHeaders, "Content-Type": "application/json" } });
            }

            if (path === "/api/comment/like" && request.method === "POST") {
                /* Not to protect anything valuable -- a like is not money. Only so
                   that one script cannot decide which comment looks loved. */
                if (await checkRateLimit("comment_like", 60)) {
                    return new Response(JSON.stringify({ error: "Rate limit exceeded." }), { status: 429, headers: { ...corsHeaders, "Content-Type": "application/json" } });
                }
                const body = await safeJsonParse(request);
                if (!body.url || !body.id) return new Response(JSON.stringify({ error: "Invalid payload" }), { status: 400, headers: corsHeaders });

                const safeUrl = cleanReqUrl(body.url);
                const visitorId = body.visitorId ? enforceLimit(body.visitorId, 100) : clientIP;

                // The counting happens inside the Durable Object, where two
                // people liking at once cannot overwrite each other.
                const result = await commentsOp(env, safeUrl, {
                    op: "like", id: body.id, action: body.action, visitorId
                });
                if (result.error) {
                    return new Response(JSON.stringify({ error: "Comment not found" }), { status: 404, headers: corsHeaders });
                }
                return new Response(JSON.stringify({ success: true, likes: result.likes }), { headers: { ...corsHeaders, "Content-Type": "application/json" } });
            }

            /* POST /api/creator/reply — the official reply a creator writes from
               inside the Mini App, entering through the same door the private
               chat replies use. The panel is never allowed to touch the comment
               store directly: this route is the one door, and it re-derives the
               role from work_creators itself instead of trusting whatever the
               request body says, so a reply always goes out under the role the
               creator holds on THAT work. */
            if (path === "/api/creator/reply" && request.method === "POST") {
                const json = (code, obj) => new Response(JSON.stringify(obj), {
                    status: code, headers: { ...corsHeaders, "Content-Type": "application/json" }
                });

                /* Same shared string as the panel's bridge_token. A missing
                   secret here is a closed door, never an open one. */
                const panelToken = request.headers.get("X-Panel-Token");
                if (!env.PANEL_TOKEN || !panelToken || panelToken !== env.PANEL_TOKEN) {
                    return json(401, { error: "Unauthorized" });
                }

                const body = await safeJsonParse(request);
                const safeUrl = cleanReqUrl(body && body.url);
                const parentId = enforceLimit(String((body && body.parent_id) || ""), 50);
                const content = enforceLimit(String((body && body.content) || ""), 3000);
                const creatorName = enforceLimit(String((body && body.creator_name) || ""), 80);
                const tgId = enforceLimit(String((body && body.telegram_user_id) || ""), 40);

                if (!safeUrl || !parentId || !content || !creatorName) {
                    return json(400, { error: "Missing required fields" });
                }

                /* The role is read from the work, never from the wire. A
                   translator-first order keeps this consistent with the panel's
                   own list and with the payee rule. Someone who is neither the
                   author nor the translator of this work has no door here. */
                const work = await workByUrl(env, safeUrl);
                const nameIn = (field, want) => String(field || "").split(/[،,]/).map(s => s.trim()).includes(want);
                const role = work && nameIn(work.translator, creatorName) ? "translator"
                    : work && nameIn(work.author, creatorName) ? "author" : null;
                if (!role) {
                    return json(403, { error: "این اثر در فهرست آثار شما ثبت نشده‌است و امکان پاسخ‌گویی به آن را ندارید." });
                }

                /* The private chat's brake, the private chat's key: a creator
                   who answers from the chat and the panel inside twenty seconds
                   is stopped once, not twice. A brake that cannot be applied
                   lets the car through. */
                const rlKey = tgId ? `crl:${tgId}` : `crl:name:${creatorName}`;
                try {
                    if (await env.ASB_DATA.get(rlKey)) return json(429, { error: "Rate limit exceeded." });
                    await env.ASB_DATA.put(rlKey, "1", { expirationTtl: 20 });
                } catch (e) {
                    console.error("creator reply rate-limit unavailable:", e);
                }

                const { comments = [] } = await commentsOp(env, safeUrl, { op: "list" });
                const parent = comments.find(c => c.id === parentId);
                if (!parent) return json(404, { error: "این دیدگاه از روی وبگاه برداشته شده‌است." });

                const roleName = CREATOR_ROLE_NAMES[role] || 'پدیدآورنده';
                const timestamp = Date.now();
                const replyComment = {
                    id: timestamp.toString(),
                    url: safeUrl,
                    name: roleName,
                    content: content,
                    persian_date: new Intl.DateTimeFormat('fa-IR', {
                        year: 'numeric', month: 'long', day: 'numeric'
                    }).format(new Date()),
                    created_at: timestamp,
                    status: 'approved',
                    ip_address: "telegram-panel",
                    delete_token: crypto.randomUUID(),
                    parent_id: parent.id,
                    likes: 0,
                    liked_by: [],
                    official_role: role
                };

                await commentsOp(env, safeUrl, { op: "add", comment: replyComment });

                /* An official reply is auto-approved, so the reader under it
                   hears right away — and a push that fails must never read as
                   a reply that failed. The comment is already saved by now. */
                if (parent.user_id) {
                    ctx.waitUntil((async () => sendWebPushToUser(
                        env,
                        parent.user_id,
                        `${roleName} به دیدگاه شما پاسخ داده‌است.`,
                        await workTitleForPush(env, "https://www.asbpub.ir" + safeUrl),
                        "https://www.asbpub.ir" + safeUrl,
                        "comments"
                    ))().catch((e) => console.error("creator reply push failed:", e)));
                }

                /* The comments desk sees what went out under the press's name,
                   with the code, so /del and /edit reach it the way they reach
                   a reply written in the private chat. */
                if (env.CHAT_ID) {
                    ctx.waitUntil(fetch(`https://api.telegram.org/bot${BOT_TOKEN}/sendMessage`, {
                        method: "POST", headers: { "Content-Type": "application/json" },
                        body: JSON.stringify({
                            chat_id: env.CHAT_ID,
                            text:
                                `✍️ <b>${escHtml(creatorName)}</b> (${escHtml(roleName)}) ` +
                                `از پنل پدیدآورندگان به دیدگاهی روی «${escHtml(work.title || safeUrl)}» پاسخ داد:\n\n` +
                                `${escHtml(replyComment.content)}\n\n` +
                                `🔗 https://www.asbpub.ir${safeUrl}\n\n` +
                                `🔑 <b>کد:</b> <code>comment:${safeUrl}:${replyComment.id}</code>`,
                            parse_mode: "HTML"
                        })
                    }).catch(() => { }));
                }

                return json(200, { ok: true, id: replyComment.id, role });
            }

            /* POST /api/creator/reply/edit and /delete — the two doors a creator
               needs after an answer is already out: change its words, or take it
               away. Both stand beside /api/creator/reply and keep its rules whole:
               the shared token on the wire, the role re-derived from the work
               rather than read off the body, and the comment store reached only
               through the same commentsOp the private chat's /edit and /del have
               always used. Two paths, one door below, because the checks are the
               same checks in both cases. */
            if ((path === "/api/creator/reply/edit" || path === "/api/creator/reply/delete") && request.method === "POST") {
                const wantDelete = path.endsWith("/delete");
                const json = (code, obj) => new Response(JSON.stringify(obj), {
                    status: code, headers: { ...corsHeaders, "Content-Type": "application/json" }
                });

                const panelToken = request.headers.get("X-Panel-Token");
                if (!env.PANEL_TOKEN || !panelToken || panelToken !== env.PANEL_TOKEN) {
                    return json(401, { error: "Unauthorized" });
                }

                const body = await safeJsonParse(request);
                const safeUrl = cleanReqUrl(body && body.url);
                const replyId = enforceLimit(String((body && body.reply_id) || ""), 50);
                const creatorName = enforceLimit(String((body && body.creator_name) || ""), 80);
                const tgId = enforceLimit(String((body && body.telegram_user_id) || ""), 40);
                const content = wantDelete ? "" : enforceLimit(String((body && body.content) || ""), 3000);

                if (!safeUrl || !replyId || !creatorName || (!wantDelete && !content)) {
                    return json(400, { error: "Missing required fields" });
                }

                /* The role again, taken from the work. Everything the ownership
                   check below means, rests on this line not trusting the caller. */
                const work = await workByUrl(env, safeUrl);
                const nameIn = (field, want) => String(field || "").split(/[،,]/).map(s => s.trim()).includes(want);
                const role = work && nameIn(work.translator, creatorName) ? "translator"
                    : work && nameIn(work.author, creatorName) ? "author" : null;
                if (!role) {
                    return json(403, { error: "این اثر در فهرست آثار شما ثبت نشده‌است و امکان پاسخ‌گویی به آن را ندارید." });
                }

                /* A brake of its own. The reply route's twenty seconds is the
                   pause between two answers, not a ban on correcting the one you
                   have just sent — and three seconds here is enough to stop a
                   button pressed twice. Keyed by the reply, so one creator can
                   still fix two different answers back to back. */
                const writeKey = `crw:${tgId || creatorName}:${replyId}`;
                try {
                    if (await env.ASB_DATA.get(writeKey)) return json(429, { error: "Rate limit exceeded." });
                    await env.ASB_DATA.put(writeKey, "1", { expirationTtl: 3 });
                } catch (e) {
                    console.error("creator reply write brake unavailable:", e);
                }

                const { comments = [] } = await commentsOp(env, safeUrl, { op: "list" });
                const target = comments.find(c => c.id === replyId);
                if (!target) return json(404, { error: "این دیدگاه از روی وبگاه برداشته شده‌است." });

                /* Ownership is the role the reply was published under. A reader's
                   comment carries no official_role at all, so nothing a reader
                   wrote can be reached from here. What this cannot tell apart is
                   two people who both hold the same role on one work: the store
                   keeps a role beside an official name, not a person. That is the
                   same limit the private chat's /edit and /del already accept, so
                   the panel is not quietly being given more than the bot has. */
                if (target.official_role !== role) {
                    return json(403, { error: "این پاسخ زیر نام شما منتشر نشده‌است." });
                }

                /* deleteById is the store's own removal: it takes what hangs
                   under the reply with it, exactly as /del does in the chat. */
                const result = wantDelete
                    ? await commentsOp(env, safeUrl, { op: "deleteById", id: replyId })
                    : await commentsOp(env, safeUrl, { op: "patch", id: replyId, content });
                if (result && result.error) {
                    return json(404, { error: "این دیدگاه از روی وبگاه برداشته شده‌است." });
                }

                /* The desk already hears about an answer going out; it hears
                   about the two endings too, with the same code, so an amended
                   line and a removed one both stay traceable. */
                if (env.CHAT_ID) {
                    const roleName = CREATOR_ROLE_NAMES[role] || 'پدیدآورنده';
                    ctx.waitUntil(fetch(`https://api.telegram.org/bot${BOT_TOKEN}/sendMessage`, {
                        method: "POST", headers: { "Content-Type": "application/json" },
                        body: JSON.stringify({
                            chat_id: env.CHAT_ID,
                            text: wantDelete
                                ? `🗑 <b>${escHtml(creatorName)}</b> (${escHtml(roleName)}) پاسخ خود را روی «${escHtml(work.title || safeUrl)}» حذف کرد.\n\n🔗 https://www.asbpub.ir${safeUrl}\n\n🔑 <b>کد:</b> <code>comment:${safeUrl}:${replyId}</code>`
                                : `✏️ <b>${escHtml(creatorName)}</b> (${escHtml(roleName)}) پاسخ خود را روی «${escHtml(work.title || safeUrl)}» ویرایش کرد:\n\n${escHtml(content)}\n\n🔗 https://www.asbpub.ir${safeUrl}\n\n🔑 <b>کد:</b> <code>comment:${safeUrl}:${replyId}</code>`,
                            parse_mode: "HTML"
                        })
                    }).catch(() => { }));
                }

                return json(200, { ok: true, id: replyId, op: wantDelete ? "deleted" : "edited" });
            }

            if (path === "/api/comment/add" && request.method === "POST") {
                if (await checkRateLimit("comment", 60)) return new Response(JSON.stringify({ error: "Rate limit exceeded." }), { status: 429, headers: { ...corsHeaders, "Content-Type": "application/json" } });

                /* Comments are signed. The name is no longer asked from the
                   keyboard and never accepted from the request body: the
                   caller proves who they are with their Supabase session
                   token -- the same check the newsletter routes and the
                   paid-text endpoint already make -- and the name comes off
                   that account. A stranger cannot sign another stranger's
                   name under a comment, and a bot with no account has no
                   door here at all. */
                const commentAuth = request.headers.get("Authorization");
                if (!commentAuth || !SUPABASE_URL || !SUPABASE_ANON_KEY) {
                    return new Response(JSON.stringify({ error: "برای ثبت دیدگاه ابتدا وارد حساب خود شوید." }), { status: 401, headers: { ...corsHeaders, "Content-Type": "application/json" } });
                }
                const commenterReq = await fetch(`${SUPABASE_URL}/auth/v1/user`, {
                    headers: { "apikey": SUPABASE_ANON_KEY, "Authorization": commentAuth }
                });
                if (!commenterReq.ok) {
                    return new Response(JSON.stringify({ error: "نشست شما معتبر نیست. دوباره وارد شوید." }), { status: 401, headers: { ...corsHeaders, "Content-Type": "application/json" } });
                }
                const commenter = await commenterReq.json().catch(() => null);
                if (!commenter || !commenter.id) {
                    return new Response(JSON.stringify({ error: "نشست شما معتبر نیست. دوباره وارد شوید." }), { status: 401, headers: { ...corsHeaders, "Content-Type": "application/json" } });
                }

                /* The ban follows the account too, not only the address: a
                   VPN changes the address in a second, the account stays. */
                if (await env.ASB_DATA.get(`banuser:${commenter.id}`)) {
                    return new Response(JSON.stringify({ error: "Access Denied" }), { status: 403, headers: corsHeaders });
                }

                const body = await safeJsonParse(request);
                if (!body.url || !body.text) return new Response(JSON.stringify({ error: "Missing required fields" }), { status: 400, headers: corsHeaders });

                const safeUrl = cleanReqUrl(body.url);
                const timestamp = Date.now();
                const commentId = timestamp.toString();
                const deleteToken = crypto.randomUUID();
                const persianDate = new Intl.DateTimeFormat('fa-IR', { year: 'numeric', month: 'long', day: 'numeric' }).format(new Date());

                /* The display name starts from the account the token belongs
                   to. The form sends it along so the reader may adjust the
                   wording of their own signature -- an edited name is kept,
                   an empty one falls back to the account, and an account
                   with no name signs as the site's generic reader. */
                const metaName = commenter.user_metadata && commenter.user_metadata.full_name
                    ? String(commenter.user_metadata.full_name).trim() : "";
                const providedName = body.name ? enforceLimit(String(body.name).trim(), 50) : "";
                const commentName = enforceLimit(providedName || metaName || "خواننده‌ی نشر اسب", 50);

                const commentFingerprint = await hashIp(clientIP);
                // Thirty days is long enough for abuse to show itself, and short
                // enough that an old comment stops being a record of where someone was.
                ctx.waitUntil(env.ASB_DATA.put(`cip:${commentId}`, clientIP, { expirationTtl: 2592000 }).catch(() => { }));

                const newComment = {
                    id: commentId, url: safeUrl, name: commentName, content: enforceLimit(body.text, 3000),
                    user_id: commenter.id,
                    persian_date: persianDate, created_at: timestamp, status: 'pending',
                    ip_address: commentFingerprint, delete_token: deleteToken,
                    parent_id: body.parentId ? enforceLimit(body.parentId, 50) : null,
                    likes: 0, liked_by: [], official_role: null
                };

                const { comments = [] } = await commentsOp(env, safeUrl, { op: "add", comment: newComment });

                /* The reader's own-comment index: one KV shelf per account that
                   the library's دیدگاه tab walks. The truth stays in the page's
                   comment store; this shelf only remembers where to look. */
                ctx.waitUntil((async () => {
                    try {
                        const idxKey = `myc:${commenter.id}`;
                        const prev = await env.ASB_DATA.get(idxKey);
                        const idx = prev ? JSON.parse(prev) : [];
                        if (!Array.isArray(idx)) return;
                        if (idx.some(e => e && e.i === commentId)) return;
                        idx.unshift({ u: safeUrl, i: commentId, at: timestamp });
                        await env.ASB_DATA.put(idxKey, JSON.stringify(idx.slice(0, 30)), { expirationTtl: 31536000 });
                    } catch (e) { }
                })());

                let parentContext = "";
                if (newComment.parent_id) {
                    const parent = comments.find(c => c.id === newComment.parent_id);
                    if (parent) {
                        parentContext = `\n\n🔄 <b>در پاسخ به ${escTg(parent.name)}:</b>\n<i>${escTg(parent.content.substring(0, 60))}...</i>`;
                    }
                }

                const rBadge = newComment.parent_id ? " <i>(پاسخ به کاربر دیگر)</i>" : "";
                const tgMessage = `💬 <b>دیدگاه جدید (نیازمند تأیید)</b>${rBadge}${parentContext}\n\n📄 <b>پیوند:</b> https://www.asbpub.ir${safeUrl}\n👤 <b>نام:</b> ${escTg(newComment.name)}\n🌐 <b>نشان:</b> <code>${commentFingerprint}</code>\n\n📝 <b>متن:</b>\n${escTg(newComment.content)}\n\n🔑 <b>کد:</b> <code>comment:${safeUrl}:${commentId}</code>`;

                const inlineKeyboard = {
                    inline_keyboard: [
                        [{ text: "✅ تأیید", callback_data: `A_${commentId}` }, { text: "⏸ تعلیق", callback_data: `S_${commentId}` }],
                        [{ text: "🗑 حذف کامل", callback_data: `DR_${commentId}` }, { text: "🚫 مسدود کردن", callback_data: `BR_${commentId}` }]
                    ]
                };

                ctx.waitUntil(fetch(`https://api.telegram.org/bot${BOT_TOKEN}/sendMessage`, {
                    method: "POST", headers: { "Content-Type": "application/json" },
                    body: JSON.stringify({ chat_id: CHAT_ID, text: tgMessage, parse_mode: "HTML", reply_markup: inlineKeyboard })
                }));

                /* Nothing goes to the creators bot here, on purpose. A comment
                   that has not been approved is the office's business, and the
                   office is the comments desk above -- @asb_pub_bot, with its
                   buttons. The creators bot speaks to a panel owner exactly once
                   per comment: after the ✅, with the text in
                   notifyCreatorsOfComment. A ping to ADMIN_CHAT_ID used to ride
                   on CREATOR_BOT_TOKEN from here, which put two messages in the
                   same chat and made the bot that answers replies also announce
                   things no reply is possible to. */

                return new Response(JSON.stringify({ success: true, deleteToken: deleteToken, id: commentId }), { headers: { ...corsHeaders, "Content-Type": "application/json" } });
            }

            /* fcmAccessToken now lives at module scope: the broadcast
               Durable Object's alarm needs it too, and an alarm runs
               outside this handler's scope. */

            /* A user may silence a channel from their profile (اعلان‌ها).
               A missing prefs row means every channel is on; only an
               explicit false blocks. */
            /* pushBlocked now lives at module level -- the module-level push
               sender needs it, exactly like sendWebPushToUser before it. */

            /* Broadcast a text the office composed in Telegram to every
               subscriber of a channel (the notifications bot uses this).
               The send itself never happens here: one Worker invocation may
               not pass ~50 external subrequests on the Free plan, so this
               only resolves the recipient list, parses the tap-through link
               out of the message, and hands the job to the broadcast
               Durable Object, whose alarm walks the list in 30-token chunks.
               An empty list is answered immediately; anything else reports
               back through the object when the last chunk lands. */
            async function broadcastPush(envRef, kind, text, adminChat) {
                const col = kind === "new_works" ? "notify_new_works" : kind === "preorder" ? "notify_preorder" : "notify_news";
                const blockReq = await fetch(`${SUPABASE_URL}/rest/v1/push_prefs?${col}=eq.false&select=user_id`, {
                    headers: { "apikey": envRef.SUPABASE_SERVICE_KEY, "Authorization": "Bearer " + envRef.SUPABASE_SERVICE_KEY }
                }).catch(() => null);
                const blocked = new Set();
                if (blockReq && blockReq.ok) {
                    const rows = await blockReq.json().catch(() => null);
                    for (const row of (Array.isArray(rows) ? rows : [])) blocked.add(row.user_id);
                }
                const subsReq = await fetch(`${SUPABASE_URL}/rest/v1/push_subscriptions?select=user_id,fcm_token`, {
                    headers: { "apikey": envRef.SUPABASE_SERVICE_KEY, "Authorization": "Bearer " + envRef.SUPABASE_SERVICE_KEY }
                }).catch(() => null);
                if (!subsReq || !subsReq.ok) return { failed_start: true };
                const subs = await subsReq.json().catch(() => null);
                const list = (Array.isArray(subs) ? subs : []).filter((s) => !blocked.has(s.user_id));
                if (!list.length) return { empty: true };
                const { link, title, body } = parseBroadcastText(text);
                /* No editorial title here: the office's first line IS the
                   title. The only fallback covers the degenerate "URL only"
                   message, which has no line left to be a title. */
                const pushTitle = title || "نشر اسب";
                const pushBody = body || (title ? "" : PUSH_URL_ONLY_BODY);
                /* The failure report names humans, so resolve a display name
                   per subscriber here, before the walk starts. */
                const ids = [...new Set(list.map((s) => s.user_id))];
                const nameMap = {};
                const namesReq = await fetch(`${SUPABASE_URL}/rest/v1/profiles?id=in.(${ids.map(encodeURIComponent).join(",")})&select=id,full_name`, {
                    headers: { "apikey": envRef.SUPABASE_SERVICE_KEY, "Authorization": "Bearer " + envRef.SUPABASE_SERVICE_KEY }
                }).catch(() => null);
                if (namesReq && namesReq.ok) {
                    const nameRows = await namesReq.json().catch(() => null);
                    for (const r of (Array.isArray(nameRows) ? nameRows : [])) nameMap[r.id] = String(r.full_name || "").trim();
                }
                const entries = list.map((s) => ({ token: s.fcm_token, name: nameMap[s.user_id] || "خواننده‌ی نشر اسب" }));
                const id = envRef.PUSH_BROADCAST_DO.idFromName("push-broadcast");
                const stub = envRef.PUSH_BROADCAST_DO.get(id);
                const startRes = await stub.fetch("https://do/start", {
                    method: "POST", headers: { "Content-Type": "application/json" },
                    body: JSON.stringify({ title: pushTitle, body: pushBody, link: link, entries: entries, adminChat: adminChat })
                }).catch(() => null);
                if (!startRes || !startRes.ok) return { failed_start: true };
                const state = await startRes.json().catch(() => ({}));
                return { queued: true, busy: !!state.busy, total: state.total || 0 };
            }

            /* sendWebPushToUser and pushPreview now live at module level --
               the creator's private lane needs them and sits outside this
               closure (that mismatch was the "sendWebPushToUser is not
               defined" error after an already-saved reply). */

            if (path === "/api/push/subscribe" && request.method === "POST") {
                const pushAuth = request.headers.get("Authorization");
                if (!pushAuth || !SUPABASE_URL || !SUPABASE_ANON_KEY) {
                    return new Response(JSON.stringify({ error: "برای ثبت اعلان ابتدا وارد حساب خود شوید." }), { status: 401, headers: { ...corsHeaders, "Content-Type": "application/json" } });
                }
                const pushUserReq = await fetch(`${SUPABASE_URL}/auth/v1/user`, { headers: { "apikey": SUPABASE_ANON_KEY, "Authorization": pushAuth } });
                if (!pushUserReq.ok) {
                    return new Response(JSON.stringify({ error: "نشست شما معتبر نیست. دوباره وارد شوید." }), { status: 401, headers: { ...corsHeaders, "Content-Type": "application/json" } });
                }
                const pushUser = await pushUserReq.json().catch(() => null);
                if (!pushUser || !pushUser.id) {
                    return new Response(JSON.stringify({ error: "نشست شما معتبر نیست. دوباره وارد شوید." }), { status: 401, headers: { ...corsHeaders, "Content-Type": "application/json" } });
                }
                const pushBody = await safeJsonParse(request);
                if (!pushBody || !pushBody.fcm_token) {
                    return new Response(JSON.stringify({ error: "Missing fcm_token" }), { status: 400, headers: corsHeaders });
                }
                /* Only the literal boolean silences the ping: a truthy string
                   from an older or hand-written client must not. */
                const silentSubscribe = pushBody.silent === true;
                const svcHeaders = {
                    "apikey": env.SUPABASE_SERVICE_KEY,
                    "Authorization": "Bearer " + env.SUPABASE_SERVICE_KEY,
                    "Content-Type": "application/json",
                    "Prefer": "resolution=merge-duplicates"
                };
                /* Upsert on fcm_token, not the primary key: a device that is
                   already registered (this browser re-enabling, or the test
                   page) must refresh its owner instead of tripping the
                   unique constraint on fcm_token with a 409. */
                /* The office wants to know the moment someone turns
                   notifications on: a brand-new token (not a refresh of an
                   already-registered row) rings the notifications chat. */
                let isNewToken = true;
                try {
                    const exRes = await fetch(`${SUPABASE_URL}/rest/v1/push_subscriptions?fcm_token=eq.${encodeURIComponent(String(pushBody.fcm_token).slice(0, 512))}&select=user_id`, {
                        headers: { "apikey": env.SUPABASE_SERVICE_KEY, "Authorization": "Bearer " + env.SUPABASE_SERVICE_KEY }
                    });
                    if (exRes.ok) {
                        const exRows = await exRes.json().catch(() => null);
                        if (Array.isArray(exRows) && exRows.length > 0) isNewToken = false;
                    }
                } catch (e) { /* an existence hiccup must not block the signup */ }
                const upRes = await fetch(`${SUPABASE_URL}/rest/v1/push_subscriptions?on_conflict=fcm_token`, {
                    method: "POST",
                    headers: svcHeaders,
                    body: JSON.stringify({ user_id: pushUser.id, fcm_token: String(pushBody.fcm_token).slice(0, 512), updated_at: new Date().toISOString() })
                });
                if (!upRes.ok) {
                    const detail = await upRes.text();
                    console.error("push subscribe failed:", upRes.status, detail);
                    return new Response(JSON.stringify({ error: "ثبت اشتراک انجام نشد." }), { status: 500, headers: { ...corsHeaders, "Content-Type": "application/json" } });
                }
                if (isNewToken && !silentSubscribe) {
                    try {
                        let total = 0;
                        const cntRes = await fetch(`${SUPABASE_URL}/rest/v1/push_subscriptions?select=fcm_token`, {
                            headers: { "apikey": env.SUPABASE_SERVICE_KEY, "Authorization": "Bearer " + env.SUPABASE_SERVICE_KEY }
                        });
                        if (cntRes.ok) {
                            const cntRows = await cntRes.json().catch(() => null);
                            if (Array.isArray(cntRows)) total = cntRows.length;
                        }
                        const adminChat = await env.ASB_DATA.get("notifications:admin:chat").catch(() => null);
                        const notifBotToken = env.NOTIFICATIONS_BOT_TOKEN;
                        if (adminChat && notifBotToken) {
                            const who = (pushUser.user_metadata && pushUser.user_metadata.full_name) || "خواننده‌ی نشر اسب";
                            await fetch(`https://api.telegram.org/bot${notifBotToken}/sendMessage`, {
                                method: "POST", headers: { "Content-Type": "application/json" },
                                body: JSON.stringify({ chat_id: adminChat, text: `🔔 ${who} اعلان‌ها را روشن کرد. ${faCount(total)} کاربر اعلان‌ها را دریافت می‌کنند.` })
                            });
                        }
                    } catch (e) { /* the ping must never fail the signup */ }
                }
                return new Response(JSON.stringify({ success: true }), { headers: { ...corsHeaders, "Content-Type": "application/json" } });
            }

            /* A browser renewed its push subscription and Firebase handed the
               page a new token. The old row is moved to the new token, but only
               when that row still belongs to the caller: nothing is created
               here, so a switch the reader turned off stays off. */
            if (path === "/api/push/renew" && request.method === "POST") {
                const renewAuth = request.headers.get("Authorization");
                if (!renewAuth || !SUPABASE_URL || !SUPABASE_ANON_KEY || !env.SUPABASE_SERVICE_KEY) {
                    return new Response(JSON.stringify({ renewed: false }), { status: 401, headers: { ...corsHeaders, "Content-Type": "application/json" } });
                }
                const renewUserReq = await fetch(`${SUPABASE_URL}/auth/v1/user`, { headers: { "apikey": SUPABASE_ANON_KEY, "Authorization": renewAuth } });
                const renewUser = renewUserReq.ok ? await renewUserReq.json().catch(() => null) : null;
                if (!renewUser || !renewUser.id) {
                    return new Response(JSON.stringify({ renewed: false }), { status: 401, headers: { ...corsHeaders, "Content-Type": "application/json" } });
                }
                const renewBody = await safeJsonParse(request);
                const oldToken = String((renewBody && renewBody.old_token) || "").slice(0, 512);
                const newToken = String((renewBody && renewBody.new_token) || "").slice(0, 512);
                if (!oldToken || !newToken || oldToken === newToken) {
                    return new Response(JSON.stringify({ renewed: false }), { status: 400, headers: { ...corsHeaders, "Content-Type": "application/json" } });
                }
                const renewSvc = { "apikey": env.SUPABASE_SERVICE_KEY, "Authorization": "Bearer " + env.SUPABASE_SERVICE_KEY, "Content-Type": "application/json" };
                const ownRow = `${SUPABASE_URL}/rest/v1/push_subscriptions?fcm_token=eq.${encodeURIComponent(oldToken)}&user_id=eq.${encodeURIComponent(renewUser.id)}`;
                const moved = await fetch(ownRow, {
                    method: "PATCH",
                    headers: { ...renewSvc, "Prefer": "return=representation" },
                    body: JSON.stringify({ fcm_token: newToken, updated_at: new Date().toISOString() })
                }).catch(() => null);
                let renewed = false;
                if (moved && moved.ok) {
                    const rows = await moved.json().catch(() => []);
                    renewed = Array.isArray(rows) && rows.length > 0;
                } else if (moved && moved.status === 409) {
                    /* The new token is already registered: drop the dead row. */
                    await fetch(ownRow, { method: "DELETE", headers: renewSvc }).catch(() => null);
                    renewed = true;
                }
                return new Response(JSON.stringify({ renewed }), { headers: { ...corsHeaders, "Content-Type": "application/json" } });
            }

            if (path === "/api/push/unsubscribe" && request.method === "POST") {
                const pushAuth2 = request.headers.get("Authorization");
                if (!pushAuth2 || !SUPABASE_URL || !SUPABASE_ANON_KEY) {
                    return new Response(JSON.stringify({ error: "برای تغییر اعلان‌ها ابتدا وارد حساب خود شوید." }), { status: 401, headers: { ...corsHeaders, "Content-Type": "application/json" } });
                }
                const pushUserReq2 = await fetch(`${SUPABASE_URL}/auth/v1/user`, { headers: { "apikey": SUPABASE_ANON_KEY, "Authorization": pushAuth2 } });
                if (!pushUserReq2.ok) {
                    return new Response(JSON.stringify({ error: "نشست شما معتبر نیست. دوباره وارد شوید." }), { status: 401, headers: { ...corsHeaders, "Content-Type": "application/json" } });
                }
                const pushUser2 = await pushUserReq2.json().catch(() => null);
                if (!pushUser2 || !pushUser2.id) {
                    return new Response(JSON.stringify({ error: "نشست شما معتبر نیست. دوباره وارد شوید." }), { status: 401, headers: { ...corsHeaders, "Content-Type": "application/json" } });
                }
                /* A token means "turn this device off"; absence or null keeps
                   the old account-wide path for clients that send no body.
                   A present but unusable token is rejected instead of falling
                   through to that path and wiping every device. */
                const unsubBody = await safeJsonParse(request);
                const hasTokenKey = unsubBody && Object.prototype.hasOwnProperty.call(unsubBody, "fcm_token");
                const rawUnsubToken = hasTokenKey ? unsubBody.fcm_token : undefined;
                let unsubToken = null;
                if (rawUnsubToken !== undefined && rawUnsubToken !== null) {
                    if (typeof rawUnsubToken !== "string" || !rawUnsubToken.trim()) {
                        return new Response(JSON.stringify({ error: "invalid_fcm_token" }), { status: 400, headers: { ...corsHeaders, "Content-Type": "application/json" } });
                    }
                    unsubToken = rawUnsubToken.slice(0, 512);
                }
                const unsubQuery = unsubToken === null
                    ? `user_id=eq.${encodeURIComponent(pushUser2.id)}`
                    : `user_id=eq.${encodeURIComponent(pushUser2.id)}&fcm_token=eq.${encodeURIComponent(unsubToken)}`;
                const delRes = await fetch(`${SUPABASE_URL}/rest/v1/push_subscriptions?${unsubQuery}`, {
                    method: "DELETE",
                    headers: { "apikey": env.SUPABASE_SERVICE_KEY, "Authorization": "Bearer " + env.SUPABASE_SERVICE_KEY }
                });
                if (!delRes.ok) {
                    console.error("push unsubscribe failed:", delRes.status);
                    return new Response(JSON.stringify({ error: "خاموش‌کردن اعلان‌ها انجام نشد." }), { status: 500, headers: { ...corsHeaders, "Content-Type": "application/json" } });
                }
                return new Response(JSON.stringify({ success: true }), { headers: { ...corsHeaders, "Content-Type": "application/json" } });
            }

            /* A phone has just installed the app (the Android app on its
               first launch, or the web app on a home screen): the office
               hears of it in the notices group. One notice per device, and
               none for an Android version older than the one on the site. */
            if (path === "/api/app-installed" && request.method === "POST") {
                const body = await safeJsonParse(request);
                const kinds = { "android": "نسخه‌ی اندروید", "pwa-android": "وب‌برنامه (اندروید)", "pwa-ios": "وب‌برنامه (آیفون)", "pwa-desktop": "وب‌برنامه (رایانه)" };
                const kind = body && typeof body.kind === "string" && kinds[body.kind] ? body.kind : null;
                if (!kind) return new Response(JSON.stringify({ ok: false }), { status: 400, headers: { ...corsHeaders, "Content-Type": "application/json" } });
                /* One notice per device, not per address: two phones on one
                   Wi-Fi share an address, and the second install was lost. */
                const ip = request.headers.get("CF-Connecting-IP") || request.headers.get("X-Forwarded-For") || "?";
                const device = body && typeof body.device === "string" && /^[A-Za-z0-9-]{8,64}$/.test(body.device) ? body.device : ip;
                /* The phone pings until one ping lands, so a phone that had
                   the app for days can report late, carrying an old version.
                   The site only hands out the newest APK, so an Android
                   notice older than download/version.json is not a fresh
                   install and the office does not hear of it. The ping is
                   still answered ok, so the phone stops asking. */
                const reqVersion = body && typeof body.version === "string" ? body.version.trim() : "";
                if (kind === "android" && reqVersion) {
                    const vParts = (v) => String(v).split(".").map((n) => parseInt(n, 10) || 0);
                    const older = (a, b) => {
                        const x = vParts(a), y = vParts(b);
                        for (let i = 0; i < Math.max(x.length, y.length); i += 1) {
                            if ((x[i] || 0) !== (y[i] || 0)) return (x[i] || 0) < (y[i] || 0);
                        }
                        return false;
                    };
                    let current = "";
                    try {
                        const vr = await fetch("https://www.asbpub.ir/download/version.json", { cf: { cacheTtl: 600 } });
                        if (vr.ok) current = String((await vr.json()).versionName || "");
                    } catch (e) { }
                    if (current && older(reqVersion, current)) {
                        return new Response(JSON.stringify({ ok: true }), { headers: { ...corsHeaders, "Content-Type": "application/json" } });
                    }
                }
                const seenKey = `appinst:${kind}:${device}`;
                const seen = await env.ASB_DATA.get(seenKey).catch(() => null);
                if (!seen) {
                    /* A device id is remembered for good: the same phone is
                       one install, however often it reports. An address is
                       shared and changes, so it is held for a day only. */
                    const keep = device === ip ? { expirationTtl: 86400 } : {};
                    await env.ASB_DATA.put(seenKey, "1", keep).catch(() => {});
                    let who = "";
                    const auth = request.headers.get("Authorization");
                    if (auth && SUPABASE_URL && SUPABASE_ANON_KEY) {
                        try {
                            const u = await fetch(`${SUPABASE_URL}/auth/v1/user`, { headers: { "apikey": SUPABASE_ANON_KEY, "Authorization": auth } });
                            if (u.ok) {
                                const user = await u.json();
                                const name = user && user.user_metadata && user.user_metadata.full_name;
                                const contact = (user && (user.email || user.phone)) || "";
                                who = `
<b>کاربر:</b> ${escTg(name || "")} <code>${escTg(contact)}</code>`;
                            }
                        } catch (e) { }
                    }
                    const version = body && typeof body.version === "string" ? body.version.slice(0, 20) : "";
                    ctx.waitUntil(fetch(`https://api.telegram.org/bot${BOT_TOKEN}/sendMessage`, {
                        method: "POST",
                        headers: { "Content-Type": "application/json" },
                        body: JSON.stringify({
                            chat_id: NOTICE_CHAT_ID,
                            text: `📲 <b>نصب تازه‌ی برنامه</b>

<b>نوع:</b> ${kinds[kind]}${version ? `
<b>نسخه:</b> ${escTg(version)}` : ""}${who}`,
                            parse_mode: "HTML",
                            disable_web_page_preview: true
                        })
                    }));
                }
                return new Response(JSON.stringify({ ok: true }), { headers: { ...corsHeaders, "Content-Type": "application/json" } });
            }
            if (path === "/api/push/test" && request.method === "POST") {
                if (!env.SETUP_SECRET || request.headers.get("X-Setup-Secret") !== env.SETUP_SECRET) {
                    return new Response(JSON.stringify({ error: "Unauthorized" }), { status: 401, headers: { ...corsHeaders, "Content-Type": "application/json" } });
                }
                const testBody = await safeJsonParse(request);
                if (!testBody || !testBody.fcm_token) {
                    return new Response(JSON.stringify({ error: "Missing fcm_token" }), { status: 400, headers: corsHeaders });
                }
                const access = await fcmAccessToken(env);
                const sendRes = await fetch("https://fcm.googleapis.com/v1/projects/asb-pub/messages:send", {
                    method: "POST",
                    headers: { "Authorization": "Bearer " + access, "Content-Type": "application/json" },
                    body: JSON.stringify({
                        message: {
                            token: String(testBody.fcm_token).slice(0, 512),
                            android: androidPush(testBody.title || "تست شد!", testBody.body || "اگر این را می‌بینید، خط لوله‌ی اعلان کار می‌کند.", "https://www.asbpub.ir/"),
                            webpush: {
                                notification: {
                                    title: testBody.title || "تست شد!",
                                    body: testBody.body || "اگر این را می‌بینید، خط لوله‌ی اعلان کار می‌کند.",
                                    icon: "https://www.asbpub.ir/images/icons/asb-push-icon-v3.png",
                                    lang: "fa",
                                    dir: "rtl"
                                },
                                fcm_options: { link: "https://www.asbpub.ir/" }
                            }
                        }
                    })
                });
                const detail = await sendRes.text();
                if (!sendRes.ok) console.error("fcm test send failed:", sendRes.status, detail);
                return new Response(detail, { status: sendRes.status, headers: { ...corsHeaders, "Content-Type": "application/json" } });
            }
            if (path === "/api/comment/delete" && request.method === "POST") {
                const body = await safeJsonParse(request);
                if (!body.url || !body.id || !body.token) return new Response(JSON.stringify({ error: "Invalid payload" }), { status: 400, headers: corsHeaders });

                const safeUrl = cleanReqUrl(body.url);

                // The token is the proof. The object checks it and removes the
                // comment and its replies in one uninterrupted step.
                const delRes = await commentsOp(env, safeUrl, {
                    op: "deleteByToken", id: body.id, token: body.token
                });
                if (!delRes.error) {
                    ctx.waitUntil(fetch(`https://api.telegram.org/bot${BOT_TOKEN}/sendMessage`, {
                        method: "POST", headers: { "Content-Type": "application/json" },
                        body: JSON.stringify({ chat_id: CHAT_ID, text: `🗑 کاربر دیدگاه خود را در پیوند زیر حذف کرد:\nhttps://www.asbpub.ir${safeUrl}`, parse_mode: "HTML" })
                    }));
                    return new Response(JSON.stringify({ success: true }), { headers: { ...corsHeaders, "Content-Type": "application/json" } });
                }
                return new Response(JSON.stringify({ error: "Unauthorized" }), { status: 403, headers: corsHeaders });
            }

            if (path === "/api/content/chunk" && request.method === "GET") {
                const targetSlug = enforceLimit(url.searchParams.get("slug"), 200);
                const chunkIndex = parseInt(url.searchParams.get("index") || "0", 10);

                const authHeader = request.headers.get("Authorization");

                if (!authHeader) {
                    return new Response(JSON.stringify({ error: "Unauthorized. Please login." }), { status: 401, headers: corsHeaders });
                }
                /* The service key is not an optional extra here: it is what the
                   entitlement check below asks its question with. Without it the
                   check used to be skipped quietly, leaving the paid text to the
                   single database policy this file cannot see -- precisely the
                   arrangement the paragraph under it was written to end. So a
                   deployment missing the key answers 500 rather than opening the
                   door on the strength of a token alone. */
                if (!SUPABASE_URL || !SUPABASE_ANON_KEY || !SUPABASE_SERVICE_KEY) return new Response(JSON.stringify({ error: "Server Configuration Error" }), { status: 500, headers: corsHeaders });

                /* This is the endpoint that hands out the paid text, and it was
                   the only authenticated one in the file that never asked who
                   was calling. An empty check on the header is not a check: the
                   anon key ships in the browser bundle, so anyone could send it
                   as a bearer token and the whole question of whether they got
                   the work back came down to one row-level policy in the
                   database that this code cannot see.
                   The token is verified here now, and the entitlement is
                   checked here too, with the service key, exactly the way
                   /api/payment/init checks it. The policy in the database stays
                   as the second lock; it is no longer the only one. */
                const chunkUserReq = await fetch(`${SUPABASE_URL}/auth/v1/user`, {
                    headers: { "apikey": SUPABASE_ANON_KEY, "Authorization": authHeader }
                });
                if (!chunkUserReq.ok) {
                    return new Response(JSON.stringify({ error: "Unauthorized. Please login." }), { status: 401, headers: corsHeaders });
                }
                const chunkUser = await chunkUserReq.json();
                if (!chunkUser || !chunkUser.id) {
                    return new Response(JSON.stringify({ error: "Unauthorized. Please login." }), { status: 401, headers: corsHeaders });
                }

                const entReq = await fetch(`${SUPABASE_URL}/rest/v1/entitlements?user_id=eq.${encodeURIComponent(chunkUser.id)}&content_slug=eq.${encodeURIComponent(targetSlug)}&access_type=in.(${READING_ACCESS.join(",")})&select=content_slug`, {
                    headers: { "apikey": SUPABASE_SERVICE_KEY, "Authorization": `Bearer ${SUPABASE_SERVICE_KEY}` }
                });
                const entRows = await entReq.json().catch(() => null);
                if (!entReq.ok || !Array.isArray(entRows) || entRows.length === 0) {
                    /* A site admin reads every paid work without a row in
                       entitlements. Asked only on the miss, so a normal
                       reader's refusal costs the one query it always did.
                       The database policy below asks the same question in
                       SQL; both locks have to know the admin, or the text
                       still comes back 403 after this door has opened. */
                    if (!(await canReadEverything(chunkUser))) {
                        return new Response(JSON.stringify({ error: "Purchase required to read this content." }), { status: 403, headers: corsHeaders });
                    }
                }

                const supaReq = await fetch(`${SUPABASE_URL}/rest/v1/premium_contents?slug=eq.${encodeURIComponent(targetSlug)}&select=content_chunks`, {
                    method: "GET",
                    headers: {
                        "apikey": SUPABASE_ANON_KEY,
                        "Authorization": authHeader,
                        "Content-Type": "application/json"
                    }
                });

                if (!supaReq.ok) return new Response(JSON.stringify({ error: "Access Denied by Database Policy." }), { status: 403, headers: corsHeaders });

                const data = await supaReq.json();
                /* The entitlement (or admin) check above has already passed, so
                   an empty answer from the reader's own policy has one cause:
                   the release gate of a pre-order work. The database decides on
                   its own now(), never this Worker's clock or the reader's. */
                if (!data || data.length === 0) {
                    /* Confirm the row exists before naming the gate: a work that
                       was never uploaded must not tell its owner to wait. */
                    const rowReq = await fetch(`${SUPABASE_URL}/rest/v1/premium_contents?slug=eq.${encodeURIComponent(targetSlug)}&select=slug`, {
                        headers: { "apikey": SUPABASE_SERVICE_KEY, "Authorization": `Bearer ${SUPABASE_SERVICE_KEY}` }
                    });
                    const rowData = rowReq.ok ? await rowReq.json().catch(() => null) : null;
                    const gated = Array.isArray(rowData) && rowData.length > 0;
                    return new Response(JSON.stringify({ error: gated ? "not_released" : "Purchase required to read this content." }), { status: 403, headers: { ...corsHeaders, "Content-Type": "application/json" } });
                }

                const chunks = data[0].content_chunks;

                if (chunkIndex >= chunks.length) {
                    return new Response(JSON.stringify({ end: true }), { headers: { ...corsHeaders, "Content-Type": "application/json" } });
                }

                return new Response(JSON.stringify({
                    chunk: chunks[chunkIndex],
                    /* The count lets the reader's page give a percentage from the
                       first chunk instead of waiting for the last one. */
                    total: chunks.length,
                    isLast: chunkIndex === chunks.length - 1
                }), { headers: { ...corsHeaders, "Content-Type": "application/json", "Cache-Control": "private, no-store" } });
            }

            /* ==================================================================
               BitPay automatic gateway (the domestic toman lane).

               The gateway sits beside card-to-card and never replaces it: the
               manual dialog is what a reader gets when the switch is off, when
               the API key is missing, or when the gateway refuses a request.
               The order row is the record; KV holds only the short map from
               BitPay's id_get back to that row, plus the switch itself.

               Nothing is sent to BitPay but the API key, the amount in rial,
               the one registered redirect and a numeric factor id. No name,
               no email, no card number, no description: the gateway needs an
               amount and a way back, not a person.
               ================================================================== */
            const BITPAY_SEND_URL = "https://bitpay.ir/payment/gateway-send";
            const BITPAY_VERIFY_URL = "https://bitpay.ir/payment/gateway-result-second";
            const BITPAY_CALLBACK = "https://asbpub.ir/api/payment/bitpay/callback";
            const BITPAY_TTL = 7 * 86400;
            const BITPAY_MIN_RIAL = 5000;

            /* The key is the whole gate: without exactly 52 characters the
               gateway reads as off, whatever the switch says. */
            const bitpayKey = () => (typeof env.BITPAY_API === "string" && env.BITPAY_API.length === 52 ? env.BITPAY_API : "");
            const bitpayMode = async () => {
                const raw = await env.ASB_DATA.get("pay:gateway:bitpay").catch(() => null);
                return raw === "all" ? "all" : raw === "admins" ? "admins" : "off";
            };
            const bitpayOpenFor = async (user) => {
                if (!bitpayKey()) return false;
                const mode = await bitpayMode();
                if (mode === "all") return true;
                if (mode === "admins") return !!(user && await isSiteAdmin(user));
                return false;
            };

            /* A return target is a path on this site, never an address
               somewhere else: one leading slash, no scheme, no network-path
               form, no backslash, no control characters. A bad value is not
               an error the reader has to see -- it is simply the home page. */
            const bitpayReturnTo = (raw) => {
                const value = enforceLimit(raw, 200);
                if (!value || value[0] !== "/") return "/";
                if (value[1] === "/" || value.includes("\\")) return "/";
                if (/[\u0000-\u001f\u007f]/.test(value)) return "/";
                return value;
            };
            const bitpayPayUrl = (idGet) => `https://bitpay.ir/payment/gateway-${idGet}-get`;

            /* Every call to BitPay is bounded: a gateway that does not answer
               must not hold a reader's request open, and it must not be read
               as a success. */
            const bitpayCall = async (address, fields) => {
                const controller = new AbortController();
                const timer = setTimeout(() => controller.abort(), 8000);
                try {
                    return await fetch(address, {
                        method: "POST",
                        headers: { "Content-Type": "application/x-www-form-urlencoded" },
                        body: new URLSearchParams(fields).toString(),
                        signal: controller.signal
                    });
                } finally {
                    clearTimeout(timer);
                }
            };

            /* Office alerts are diagnostic, not reader-facing. They are
               marked placeholders in English on purpose: no new Persian copy
               is written here, and the office can translate them once. */
            const bitpayAlert = async (text) => {
                try {
                    const offices = [
                        await env.ASB_DATA.get("buy:chat:main").catch(() => null),
                        await env.ASB_DATA.get("buy:chat:accounting").catch(() => null)
                    ].filter(Boolean);
                    const dests = offices.length ? offices : [env.ADMIN_CHAT_ID || env.NOTICE_CHAT_ID].filter(Boolean);
                    /* The office chats were registered by the billing bot, and
                       Telegram refuses a send from any other bot -- silently,
                       because these sends swallow their errors. The quiet rooms
                       are the notifications bot's own, so each destination
                       keeps the bot that actually lives there. */
                    const token = offices.length ? (env.BUY_BOT_TOKEN || env.BOT_TOKEN) : env.BOT_TOKEN;
                    if (!token) return;
                    for (const chat of dests) {
                        await fetch(`https://api.telegram.org/bot${token}/sendMessage`, {
                            method: "POST", headers: { "Content-Type": "application/json" },
                            body: JSON.stringify({ chat_id: chat, text })
                        }).catch(() => { });
                    }
                } catch (e) { }
            };

            const bitpayStore = async (idGet, record) => {
                await env.ASB_DATA.put(`pay:bp:id:${idGet}`, JSON.stringify(record), { expirationTtl: BITPAY_TTL }).catch(() => { });
            };
            const bitpayRead = async (idGet) => {
                const raw = await env.ASB_DATA.get(`pay:bp:id:${idGet}`).catch(() => null);
                if (!raw) return null;
                try { return JSON.parse(raw); } catch (e) { return null; }
            };

            /* One completion, through the same door the office's approve
               button uses -- approveOrder mints the gift or grants the door,
               books the sale and speaks to the creator. Only the caller that
               wins the conditional status update reaches it, so two callbacks
               cannot mint two codes or grant the same door twice. The order
               object is the pre-update copy on purpose: approveOrder expects
               to do the completing. */
            const bitpayComplete = async (record, transId) => {
                const svc = {
                    "apikey": SUPABASE_SERVICE_KEY,
                    "Authorization": `Bearer ${SUPABASE_SERVICE_KEY}`,
                    "Content-Type": "application/json"
                };
                const orderReq = await fetch(`${SUPABASE_URL}/rest/v1/orders?id=eq.${encodeURIComponent(record.orderId)}&select=id,user_id,order_code,total_amount,status,provider,order_items(content_slug)`, { headers: svc }).catch(() => null);
                const rows = orderReq && orderReq.ok ? await orderReq.json().catch(() => null) : null;
                const order = Array.isArray(rows) && rows.length ? rows[0] : null;
                if (!order) return { ok: false, key: "missing" };
                if (order.status === "completed") return { ok: true, key: "already" };
                /* A gift whose words are gone would be completed as a purchase
                   and open the sender's own door. Stop instead and let the
                   office decide. */
                if (record.gift && !(await readGiftIntent(env, order.order_code))) return { ok: false, key: "giftIntent" };
                const won = await fetch(`${SUPABASE_URL}/rest/v1/orders?id=eq.${encodeURIComponent(order.id)}&status=in.(pending_payment,pending_verification,cancelled,failed,expired)`, {
                    method: "PATCH",
                    headers: { ...svc, "Prefer": "return=representation" },
                    body: JSON.stringify({ status: "completed", payment_reference: transId, updated_at: new Date().toISOString() })
                }).catch(() => null);
                const wonRows = won && won.ok ? await won.json().catch(() => null) : null;
                if (!Array.isArray(wonRows) || !wonRows.length) return { ok: true, key: "raced" };
                const finished = await approveOrder(env, order);
                return { ok: !!(finished && finished.ok), key: finished ? finished.key : "approveFailed" };
            };

            if (path === "/api/payment/init" && request.method === "POST") {
                const authHeader = request.headers.get("Authorization");
                if (!authHeader) return new Response(JSON.stringify({ error: "Unauthorized" }), { status: 401, headers: corsHeaders });

                const body = await safeJsonParse(request);
                const { slug, type, contentType } = body;

                if (!slug || !type) console.error("init: missing params:", JSON.stringify(Object.keys(body || {})));
                if (!slug || !type) return new Response(JSON.stringify({ error: "Missing parameters" }), { status: 400, headers: corsHeaders });
                /* Three rails: the domestic card-to-card bot, the manual
                   international PayPal lane, and the automatic domestic
                   gateway. Anything else is a typo, not a provider. */
                if (type !== "telegram" && type !== "paypal" && type !== "bitpay") console.error("init: invalid type:", type);
                if (type !== "telegram" && type !== "paypal" && type !== "bitpay") return new Response(JSON.stringify({ error: "Missing parameters" }), { status: 400, headers: corsHeaders });
                if (!/^[A-Za-z0-9/_-]{1,200}$/.test(slug)) console.error("init: invalid slug:", slug);

                /* A receipt is a photograph of a transfer and carries no order
                   inside it, so the buyer writes their name on the payment
                   screen and it travels with the order. It is shown to us and
                   to nobody else, and it decides nothing. */
                const buyerName = enforceLimit(body.buyerName, 60);

                /* A gift is the same order with a different recipient, so it
                   arrives on the same route and carries four more words. At
                   least one of the two recipient words must be present: a gift
                   nobody is named or addressed to is indistinguishable from a
                   purchase that took a wrong turn, and approving one mints a
                   code that opens no door for the person who paid. An order
                   that says isGift but names no recipient is therefore settled
                   as a purchase for the buyer, never as a gift to nobody.
                   The address is lower-cased here and nowhere else, so the one
                   comparison that matters -- "is this the gift waiting for me?" --
                   has only one shape to match. */
                const wantsGift = body.isGift === true;
                const giftSenderName = enforceLimit(body.senderName, 60);
                const giftRecipientName = enforceLimit(body.recipientName, 60);
                /* The one field takes an address or an Iranian mobile; a phone
                   is stored apart, in its canonical shape, and the email stays
                   empty for it. */
                const giftRecipientRaw = enforceLimit(body.recipientEmail, 160);
                const giftRecipientPhone = giftPhoneOf(giftRecipientRaw);
                const giftRecipientEmail = giftRecipientPhone ? "" : giftRecipientRaw.toLowerCase();
                const giftMessage = enforceLimit(body.giftMessage, 300);
                const giftCardTheme = giftThemeOf(body.cardTheme);
                const isGift = wantsGift && !!(giftRecipientName || giftRecipientEmail || giftRecipientPhone);
                if (wantsGift && !isGift) console.warn("init: gift without a recipient; settling as a purchase:", slug);

                /* Refused rather than dropped: a sender who meant to tell the
                   library where the gift is waiting should learn now, in the
                   field they just typed in, not after paying. */
                if (isGift && giftRecipientEmail && !/^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/.test(giftRecipientEmail)) {
                    return new Response(JSON.stringify({ error: "ایمیل یا شماره‌ی گیرنده معتبر نیست." }), { status: 400, headers: corsHeaders });
                }

                /* The token is checked before any lookup, so an invalid one costs
                   a single call rather than a walk through the database. */
                const userReq = await fetch(`${SUPABASE_URL}/auth/v1/user`, {
                    headers: { "apikey": SUPABASE_ANON_KEY, "Authorization": authHeader }
                });
                if (!userReq.ok) console.error("init: token check failed:", userReq.status);
                if (!userReq.ok) return new Response(JSON.stringify({ error: "Invalid Token" }), { status: 401, headers: corsHeaders });
                const user = await userReq.json();
                const userId = user.id;

                /* An administrator's gift is not a purchase and never becomes
                   one. The card is ready the moment the form is sent: a
                   zero-amount audit order and a code, with no payment link, no
                   office intent, and no creator sale to wait for. Checked after
                   the token -- nobody can ask for this by calling themselves an
                   admin -- and only for gifts: an administrator buying an
                   ordinary copy still goes through the office like everyone
                   else. The browser reaches this route when its admin flag has
                   not landed yet; /api/gift/instant is the same issue with the
                   admin door already open. */
                if (isGift && await isSiteAdmin(user)) {
                    if (await giftRateLimited("giftinstant", 20)) {
                        return new Response(JSON.stringify({ error: GIFT_TEXTS.slow }), { status: 429, headers: { ...corsHeaders, "Content-Type": "application/json" } });
                    }
                    const issued = await issueAdminGift(env, user, {
                        slug,
                        recipientName: giftRecipientName,
                        recipientEmail: giftRecipientPhone || giftRecipientEmail,
                        giftMessage,
                        senderName: giftSenderName || buyerName,
                        cardTheme: giftCardTheme,
                        tier: body.tier === "special" ? "special" : "base"
                    });
                    if (!issued.ok) {
                        console.error("init: admin gift failed:", issued.status, issued.error);
                        return new Response(JSON.stringify({ error: issued.error }), {
                            status: issued.status,
                            headers: { ...corsHeaders, "Content-Type": "application/json" }
                        });
                    }
                    return new Response(JSON.stringify(issued.card), {
                        headers: { ...corsHeaders, "Content-Type": "application/json", "Cache-Control": "private, no-store" }
                    });
                }

                const priceHeaders = { "apikey": SUPABASE_SERVICE_KEY, "Authorization": `Bearer ${SUPABASE_SERVICE_KEY}` };
                const priceBase = `${SUPABASE_URL}/rest/v1/premium_contents?slug=eq.${encodeURIComponent(slug)}`;
                /* The euro columns arrive with a database migration; a worker
                   running ahead of that migration must not break a single
                   purchase by asking for columns it has not got. Ask with the
                   newest first and step down through the sets -- each refusal
                   drops to the prices that do exist, so a missing tier simply
                   reads as "this work has no such tier" rather than as a
                   failed purchase. */
                const priceSets = [
                    "price,special_price,paypal_price_eur_cents,special_paypal_price_eur_cents,price_eur_cents",
                    "price,special_price,paypal_price_eur_cents,price_eur_cents",
                    "price,special_price",
                ];
                let priceReq = null, priceData = null;
                for (const cols of priceSets) {
                    priceReq = await fetch(`${priceBase}&select=${cols}`, { headers: priceHeaders });
                    if (priceReq.ok) break;
                }
                priceData = await priceReq.json();

                if (!priceReq.ok || !priceData || priceData.length === 0) {
                    console.error("price lookup failed:", priceReq.status, JSON.stringify(priceData));
                    return new Response(JSON.stringify({ error: "اثر مورد نظر پیدا نشد." }), { status: 404, headers: corsHeaders });
                }

                const basePrice = priceData[0].price;
                if (!basePrice || basePrice <= 0) console.error("init: bad base price:", basePrice);
                if (!basePrice || basePrice <= 0) {
                    return new Response(JSON.stringify({ error: "بهای تعیین‌شده برای اثر معتبر نیست." }), { status: 400, headers: corsHeaders });
                }

                /* One price, read here and not taken from the browser, so a
                   hand-made request cannot name its own amount. The reader's
                   tier choice is the one word that is believed, and even it
                   only selects between two database numbers: a request that
                   asks for the special tier of a work that has none, or a
                   work whose column is empty or stale, pays the base price. */
                const tier = body.tier === "special" ? "special" : "base";
                const specialPrice = priceData[0].special_price || 0;
                let realAmount = (tier === "special" && specialPrice > 0) ? specialPrice : basePrice;

                /* PayPal (international) is manual from end to end: no card, no
                   gateway. The euro price is the work's own, read from the
                   database and never taken from the browser, so a hand-made
                   request cannot talk the order into another amount. PayPal
                   amounts are stored in euro cents -- the office message and
                   the creator's sale message both say euro explicitly. A work
                   whose frontmatter carries no paypal price simply has no
                   PayPal lane, and a hand-made request is told so. */
                const isPaypal = type === "paypal";
                const paypalPriceEurCents = Number(priceData[0].paypal_price_eur_cents) || 0;
                /* The euro lane carries the same two tiers the rial one does,
                   and the same rule: a work whose special euro column is empty
                   or stale is sold at its base euro price however the browser
                   asks. Nothing here is taken from the request but the word. */
                const specialPaypalEurCents = Number(priceData[0].special_paypal_price_eur_cents) || 0;
                const euroCents = (tier === "special" && specialPaypalEurCents > 0)
                    ? specialPaypalEurCents : paypalPriceEurCents;
                if (isPaypal && !paypalPriceEurCents) {
                    return new Response(JSON.stringify({ error: "این اثر پرداخت بین‌المللی (پی‌پال) ندارد." }), { status: 400, headers: corsHeaders });
                }
                if (isPaypal) realAmount = euroCents;

                const entCheckReq = await fetch(`${SUPABASE_URL}/rest/v1/entitlements?user_id=eq.${encodeURIComponent(userId)}&content_slug=eq.${encodeURIComponent(slug)}&access_type=in.(${READING_ACCESS.join(",")})`, {
                    headers: { "apikey": SUPABASE_SERVICE_KEY, "Authorization": `Bearer ${SUPABASE_SERVICE_KEY}` }
                });
                const entCheckData = await entCheckReq.json();
                /* A site admin reads everything without an entitlement row, so
                   the row check alone would let one open an order for a work
                   already open to them. Ask the same door the chunk endpoint
                   trusts, and only when the rows came back empty. */
                const selfOwned = !isGift && (
                    (entCheckReq.ok && entCheckData && entCheckData.length > 0) ||
                    await canReadEverything(user)
                );
                if (selfOwned) {
                    console.error("init: reader already entitled", entCheckReq.status);
                    return new Response(JSON.stringify({ error: "شما قبلاً دسترسی به این اثر را دریافت کرده‌اید." }), { status: 409, headers: corsHeaders });
                }
                /* A reader who already bought and loved a book must be able to buy
                   it as a gift for a friend. That is the whole reason this line
                   reads !isGift: ownership is a reason not to buy a copy for
                   yourself, and no reason at all not to give one away. The gate
                   moves to the recipient's side, where /api/gift/redeem refuses a
                   code whose door is already open. */

                /* The gate that moved, closing before any money is asked rather
                   than at the redeem. A sender who means a second copy for a
                   friend who already holds it is rarely greedy -- they mistyped an
                   address, or paid once and never heard back, so they paid again.
                   Either way the answer is one sentence and no order, because a
                   code for a book the reader can already open is money the office
                   ends up having to explain.
                   Two ways to hold a work: a door already on the shelf, whatever
                   opened it; and a gift code filed under this same address that is
                   waiting or has been spent. An expired or revoked code is neither,
                   and must not block a fresh one. A sender who wrote no address is
                   asked nothing -- a name alone is not an identity to look up. */
                if (isGift && ((giftRecipientEmail && await recipientAlreadyHolds(slug, giftRecipientEmail))
                    || (giftRecipientPhone && await recipientPhoneAlreadyHolds(slug, giftRecipientPhone)))) {
                    console.error("init: recipient already owns", slug);
                    return new Response(JSON.stringify({ error: "recipient_already_owns" }), { status: 409, headers: { ...corsHeaders, "Content-Type": "application/json" } });
                }

                /* The gateway is asked after every other gate, so a reader who
                   cannot buy at all gets the refusal the manual lane would give
                   them, and a gateway that is off leaves no trace. The answer
                   is one word and no order: the browser opens the card-to-card
                   dialog it always opened. */
                const wantsBitpay = type === "bitpay";
                if (wantsBitpay && !(await bitpayOpenFor(user))) {
                    return new Response(JSON.stringify({ fallback: "manual", reason: "off" }), { headers: { ...corsHeaders, "Content-Type": "application/json" } });
                }
                if (wantsBitpay && Math.round(Number(realAmount) * 10) < BITPAY_MIN_RIAL) {
                    console.error("init: gateway amount below the floor:", realAmount);
                    return new Response(JSON.stringify({ fallback: "manual", reason: "amount" }), { headers: { ...corsHeaders, "Content-Type": "application/json" } });
                }


                /* One payment remains: the billing bot. The code opens its chat
   with the tracking code already loaded. The deposit amount carries the
   order's own three-digit suffix -- what the buyer actually deposits,
   cardNumber the card the office expects it on. */
                const paymentLink = async (provider, amount, code) => {
                    /* PayPal hands back no URL at all: the front-end opens its
                       own instruction sheet with the tracking code on it. The
                       euro amount is exact -- no suffix on this lane. It is the
                       amount on this order, not a fresh read of the price
                       column: a reopened order keeps the tier it was made on
                       even if the work's prices moved since. */
                    if (isPaypal) {
                        return { url: "", trackingCode: code, amount, amountEur: (Number(amount) / 100).toFixed(2), provider };
                    }
                    /* Card-to-card: the publisher's card travels as a worker
                       secret and never lives in the repository, and the deposit
                       amount carries the order's own three-digit suffix -- that
                       suffix is what ties a bank transfer to this one order. */
                    return {
                        url: `https://t.me/asb_pub_billing_bot?start=BUY-${code}`,
                        trackingCode: code,
                        amount,
                        finalAmount: amount + depositSuffix(code),
                        cardNumber: env.FALLBACK_CARD || "",
                        provider
                    };
                };

                /* A reader who closes the dialog by accident comes back and
                   presses the button again. A new order for the same work was
                   the old answer -- a fresh code, a second row, and sometimes
                   a rate-limit refusal in between. For half an hour a pending
                   order is reopened instead: same code, same screen, nothing
                   new created.

                   That reopen has been dead since it was written. The filter
                   below names order_items, but the select list did not, and
                   the database refuses that shape with a 400; reuseReq.ok was
                   false, the block was walked past, and every tap silently
                   made a fresh order with a fresh three-digit suffix. One
                   reader paid 92,581, then 92,490, then 92,177 for the same
                   book and the office saw three invoices. The embed is named
                   in the select now, the way every other order query in this
                   file already spells it.

                   Only the order is returned; order_items is there to be
                   filtered on, not read, so the shape is kept narrow.

                   A gift never takes this path. The reopen is a convenience for
                   somebody who lost their own payment screen, and a gift order
                   carries a recipient's name that lives in this request, not in
                   the orders row -- reopening the older order would quietly drop
                   it and mint a code addressed to nobody. So a gift always makes
                   a fresh order, and a careless second tap is handled the way it
                   always was: the first order expires on its own. */
                const reuseCutoff = new Date(Date.now() - 30 * 60 * 1000).toISOString();
                /* The embedded item is part of the lookup, not only the select:
                   without the slug filter a pending order for another work at
                   the same price is reopened as if it were this one. */
                /* A gateway start must never reopen a pending card-to-card order
                   and put the "carry on?" question in front of a one-click
                   press, so its lookup is narrowed to its own provider. A
                   manual order left half finished stays exactly where it was. */
                const reuseProvider = wantsBitpay ? "&provider=eq.bitpay" : "";
                const reuseReq = isGift ? null : await fetch(`${SUPABASE_URL}/rest/v1/orders?user_id=eq.${encodeURIComponent(userId)}&status=eq.pending_payment${reuseProvider}&created_at=gte.${encodeURIComponent(reuseCutoff)}&order_items.content_slug=eq.${encodeURIComponent(slug)}&select=id,order_code,total_amount,provider,order_items!inner(content_slug)`, {
                    headers: { "apikey": SUPABASE_SERVICE_KEY, "Authorization": `Bearer ${SUPABASE_SERVICE_KEY}` }
                });
                if (reuseReq && !reuseReq.ok) console.error("init: pending-order lookup failed:", reuseReq.status);
                if (reuseReq && reuseReq.ok) {
                    const reuseRows = await reuseReq.json().catch(() => []);
                    /* A pending gateway order is not a manual order: a reader
                       who started one and came back to the card gets the card
                       screen, not a question carrying a transaction whose pay
                       page is still open elsewhere. Skipped here rather than
                       filtered in SQL so the manual lane never has to name an
                       enum value that a not-yet-applied migration owns. */
                    let open = Array.isArray(reuseRows) ? reuseRows.find(r => Number(r.total_amount) === Number(realAmount) && (wantsBitpay || r.provider !== "bitpay")) : null;
                    /* A gift never reuses this path, but the reverse was left
                       open: a purchase made within the half hour could reopen a
                       gift's pending order, and the intent still in KV would
                       then turn the payment into a code for somebody else. An
                       order with recipient's words is not a purchase screen;
                       leave it to expire and make the reader a fresh one. */
                    if (open && await readGiftIntent(env, open.order_code)) open = null;
                    if (open) {
                        /* Two rails, and a reader who pressed the wrong one has
                           to be told rather than moved silently. Swapping the
                           provider on a live order used to happen here without
                           a word: someone meant to pay by PayPal, tapped
                           card-to-card by accident, came back, and was shown a
                           card number with no explanation for the change. So
                           the same rail is reopened as before, and a different
                           one is put back to the reader as a question -- yes
                           keeps that order and its own amount, no cancels it
                           and lets them choose again. The pending order is
                           carried in the answer so the browser can cancel the
                           exact row rather than guessing. */
                        if (open.provider === type) {
                            if (wantsBitpay) {
                                /* The pay page of an order already on its way
                                   out is remembered, so a second press lands on
                                   the same transaction instead of asking BitPay
                                   for a second one. A map that expired under a
                                   still-pending order retires the order and
                                   lets a fresh id_get be made below. */
                                const known = await env.ASB_DATA.get(`pay:bp:order:${open.id}`).catch(() => null);
                                if (known) {
                                    return new Response(JSON.stringify({
                                        url: bitpayPayUrl(known),
                                        trackingCode: open.order_code,
                                        amount: open.total_amount,
                                        provider: "bitpay"
                                    }), { headers: { ...corsHeaders, "Content-Type": "application/json" } });
                                }
                                await fetch(`${SUPABASE_URL}/rest/v1/orders?id=eq.${encodeURIComponent(open.id)}&status=eq.pending_payment`, {
                                    method: "PATCH",
                                    headers: { "apikey": SUPABASE_SERVICE_KEY, "Authorization": `Bearer ${SUPABASE_SERVICE_KEY}`, "Content-Type": "application/json" },
                                    body: JSON.stringify({ status: "failed", updated_at: new Date().toISOString() })
                                }).catch(() => { });
                            } else {
                                return new Response(JSON.stringify(await paymentLink(type, open.total_amount, open.order_code)), { headers: { ...corsHeaders, "Content-Type": "application/json" } });
                            }
                        }
                        /* "Yes, carry on" arrives back here as adoptOrderId, because
                           the browser must not be able to name an order of its own:
                           it only echoes the id this answer just handed out. The
                           order is read again, with the same ownership and status
                           filters the question was built on, and the provider is
                           moved onto it only once that has been confirmed. A
                           second tap on "yes" is harmless -- the row is already
                           the requested provider, so it is simply reopened. */
                        const adoptId = enforceLimit(body.adoptOrderId, 60);
                        if (adoptId === open.id) {
                            await fetch(`${SUPABASE_URL}/rest/v1/orders?id=eq.${encodeURIComponent(open.id)}&user_id=eq.${encodeURIComponent(userId)}&status=eq.pending_payment`, {
                                method: "PATCH",
                                headers: { "apikey": SUPABASE_SERVICE_KEY, "Authorization": `Bearer ${SUPABASE_SERVICE_KEY}`, "Content-Type": "application/json" },
                                body: JSON.stringify({ provider: type, updated_at: new Date().toISOString() })
                            }).catch(() => { });
                            return new Response(JSON.stringify(await paymentLink(type, open.total_amount, open.order_code)), { headers: { ...corsHeaders, "Content-Type": "application/json" } });
                        }

                        return new Response(JSON.stringify({
                            needsDecision: true,
                            pendingOrderId: open.id,
                            pendingCode: open.order_code,
                            pendingProvider: open.provider,
                            pendingAmount: open.total_amount
                        }), { headers: { ...corsHeaders, "Content-Type": "application/json" } });
                    }
                }

                /* The limit guards the making of a new order, and nothing
                   before it. Reopening a window whose invoice is still alive
                   comes back above this line and is never refused, which is
                   what a reader actually does when they close the dialog by
                   accident.
                   The wait is a minute, not less: KV cannot hold a key for
                   any shorter time, so anything smaller here would quietly
                   become sixty seconds anyway. Better to say so. */
                if (await checkRateLimit("payinit", 60)) {
                    console.error("init: rate limited");
                    return new Response(JSON.stringify({ error: "لطفاً پس از یک دقیقه دوباره تلاش کنید." }), { status: 429, headers: { ...corsHeaders, "Content-Type": "application/json" } });
                }

                const shortUserId = userId.substring(0, 6).toUpperCase();
                const trackingCode = `BUY-${slug}-${shortUserId}-${Date.now().toString().slice(-4)}`;

                const insertReq = await fetch(`${SUPABASE_URL}/rest/v1/orders`, {
                    method: "POST",
                    headers: {
                        "apikey": SUPABASE_SERVICE_KEY,
                        "Authorization": `Bearer ${SUPABASE_SERVICE_KEY}`,
                        "Content-Type": "application/json",
                        "Prefer": "return=representation"
                    },
                    body: JSON.stringify({
                        user_id: userId,
                        order_code: trackingCode,
                        total_amount: realAmount,
                        status: 'pending_payment',
                        provider: type
                    })
                });

                if (!insertReq.ok) {
                    const errBody = await insertReq.text();
                    console.error("orders insert failed:", insertReq.status, errBody);
                    if (errBody.includes("duplicate key")) {
                        return new Response(JSON.stringify({ error: "شما قبلاً دسترسی به این اثر را دریافت کرده‌اید." }), { status: 409, headers: corsHeaders });
                    }
                    return new Response(JSON.stringify({ error: "Database error" }), { status: 500, headers: { ...corsHeaders, "Content-Type": "application/json" } });
                }
                const newOrder = (await insertReq.json())[0];
                const itemReq = await fetch(`${SUPABASE_URL}/rest/v1/order_items`, {
                    method: "POST",
                    headers: {
                        "apikey": SUPABASE_SERVICE_KEY,
                        "Authorization": `Bearer ${SUPABASE_SERVICE_KEY}`,
                        "Content-Type": "application/json"
                    },
                    body: JSON.stringify({
                        order_id: newOrder.id,
                        content_slug: slug,
                        price_at_purchase: realAmount
                    })
                });
                if (!itemReq.ok) {
                    const itemErr = await itemReq.text().catch(() => "");
                    console.error("order_items insert failed:", itemReq.status, itemErr);
                    // The order row exists but has nothing in it. Left alone it
                    // would sit as pending for ever, and if the reader ever
                    // tried to verify it they would be told their order was
                    // incomplete with no way to start again. Remove it.
                    await fetch(`${SUPABASE_URL}/rest/v1/orders?id=eq.${encodeURIComponent(newOrder.id)}`, {
                        method: "DELETE",
                        headers: { "apikey": SUPABASE_SERVICE_KEY, "Authorization": `Bearer ${SUPABASE_SERVICE_KEY}` }
                    }).catch(() => { });
                    return new Response(JSON.stringify({ error: "خطا در ثبت جزئیات سفارش. لطفاً دوباره تلاش کنید." }), { status: 500, headers: corsHeaders });
                }

                /* The name is kept beside the order for a day, which is longer
                   than any receipt takes to arrive. The bot reads it when the
                   buyer opens the chat, so the office sees who paid. */
                if (buyerName) {
                    await env.ASB_DATA.put(`buy:name:${trackingCode}`, buyerName, { expirationTtl: 86400 }).catch(() => { });
                }

                /* The sender's words ride along with the order until the office
                   approves it, which is a different request hours later. They are
                   kept here rather than in a new column on orders because the
                   buyer's name above already set that precedent, and because it
                   keeps this route from depending on the migration: an order made
                   before 30_hadyeh.sql is applied still checks out. The one place
                   is_gift is written is markOrderGift(), at approval, and that
                   write is allowed to fail. */
                if (isGift) {
                    await saveGiftIntent(env, trackingCode, {
                        recipientName: giftRecipientName,
                        recipientEmail: giftRecipientEmail || "",
                        recipientPhone: giftRecipientPhone || "",
                        senderName: giftSenderName || buyerName || "",
                        giftMessage: giftMessage,
                        cardTheme: giftCardTheme,
                        slug: slug,
                        tier: tier
                    });
                }

                /* The office hears about the intent the moment it is made,
                   not when the receipt finally arrives. One caption serves
                   every lane; the automatic one differs in exactly the lines
                   that say what makes it automatic -- no deposit suffix to
                   identify, its own method, and nobody sitting to approve it.
                   The two buttons run the same wiring the receipt messages
                   use, so a reader who paid and never sent anything can be
                   unlocked with one tap -- or with /approve BUY-… typed by
                   hand. */
                const sendOrderIntent = async (viaBitpay) => {
                    const intentOffices = [await env.ASB_DATA.get("buy:chat:main"), await env.ASB_DATA.get("buy:chat:accounting")].filter(Boolean);
                    if (intentOffices.length && ctx) {
                        ctx.waitUntil((async () => {
                            const intentEmail = await emailOfId(userId);
                            /* No second admin lookup when an email exists: the
                               phone is only ever the stand-in for a missing
                               email. */
                            const intentPhone = intentEmail ? "" : await phoneOfId(userId);
                            /* The gateway screen has no name field. On that
                               lane alone the profile speaks in place of the
                               missing word; a receipt keeps its typed name. */
                            const intentName = buyerName || (viaBitpay ? await profileNameOfId(userId) : "");
                            const intentTitle = enforceLimit(body.workTitle, 120) || await titleOfSlug(slug);
                            /* A gift is the same money with a different door behind it,
                               and the office has to know which one it is holding before
                               it taps anything: approving this order opens no library for
                               the person who paid, it mints a code. So the notice names
                               the order type and what the button actually produces -- but
                               not who the present is for. That name belongs to the buyer
                               and the person they bought it for, and a notice copied into
                               an office chat is a notice read by the whole office. */
                            const intentCaption =
                                `🛎 <b>${intentName
                                    ? escTg(intentName) + (isGift ? " قصد خرید هدیه دارد 🎁" : " قصد پرداخت دارد")
                                    : (isGift ? "کاربری قصد خرید هدیه دارد 🎁" : "کاربری قصد پرداخت دارد")}</b>\n\n` +
                                `📚 اثر: <b>${escTg(intentTitle)}</b>\n` +
                                (isGift ? `🎁 نوع سفارش: <b>هدیه</b>\n` : "") +
                                (isPaypal
                                    ? `💶 مبلغ: <b>€${(realAmount / 100).toFixed(2)}</b>\n` +
                                    `🌍 شیوه‌ی پرداخت: <b>پی‌پال (بین‌المللی)</b>\n` +
                                    `📮 مقصد پی‌پال: <code>ashoolius@yahoo.com</code> (Arash Gitu)\n`
                                    : viaBitpay
                                        ? `💰 مبلغ: <b>${faMoney(realAmount)} تومان</b>\n` +
                                        `💳 شیوه‌ی پرداخت: <b>بیت‌پِی</b>\n`
                                        : `💰 مبلغ: <b>${faMoney(realAmount + depositSuffix(trackingCode))} تومان</b> (مبلغ دقیق، با پسوند شناسایی)\n` +
                                        `💳 شیوه‌ی پرداخت: <b>کارت‌به‌کارت</b>\n`) +
                                (intentEmail
                                    ? `${isGift ? "📧 ایمیل اهداکننده" : "📧 ایمیل"}: <code>${escTg(intentEmail)}</code>\n`
                                    : intentPhone
                                        ? `📱 شماره: <code>${escTg(intentPhone)}</code>\n`
                                        : "") +
                                `🔑 کد پیگیری: <code>${escTg(trackingCode)}</code>\n` +
                                `🕐 ${new Date().toLocaleString("fa-IR", { timeZone: "Asia/Tehran" })}\n` +
                                (viaBitpay
                                    ? `⏱ تأیید پرداخت‌ها خودکار است.\n\n`
                                    : `⏱ تأیید پرداخت‌ها از ساعت ۹ تا ۲۳ انجام می‌شود.\n\n`) +
                                `برای ${isGift ? "تأیید و صدور کد هدیه" : "باز کردن قفل"}: <code>/approve ${escTg(trackingCode)}</code>`;
                            const intentKeyboard = {
                                inline_keyboard: [[
                                    { text: isGift ? "✅ تأیید و صدور کد هدیه" : "✅ تأیید و باز کردن قفل", callback_data: `PI_${newOrder.id}` },
                                    { text: "❌ رد", callback_data: `PR_${newOrder.id}` }
                                ]]
                            };
                            for (const dest of intentOffices) {
                                await fetch(`https://api.telegram.org/bot${env.BUY_BOT_TOKEN}/sendMessage`, {
                                    method: "POST", headers: { "Content-Type": "application/json" },
                                    body: JSON.stringify({ chat_id: dest, text: intentCaption, parse_mode: "HTML", reply_markup: intentKeyboard })
                                }).catch(() => { });
                            }
                        })());
                    }
                };

                /* The gateway's half of the order. The amount is the order's
                   own stored toman price times ten -- the engine of the whole
                   lane, and the one place the two currencies meet. The return
                   target is a path on this site, and it is stored with the
                   order so the callback can send the reader back even when the
                   session is gone. */
                if (wantsBitpay) {
                    const amountRial = Math.round(Number(realAmount) * 10);
                    const returnTo = bitpayReturnTo(body.returnTo);
                    /* factorId is a correlation hint, never a credential: a
                       nine-digit number of our own, checked against the live
                       map so two orders cannot share one. Nothing unlocks on
                       it; the unlock is id_get plus BitPay's own verify. */
                    let factorId = Number(String(Date.now()).slice(-9));
                    for (let i = 0; i < 3; i++) {
                        if (!(await env.ASB_DATA.get(`pay:bp:factor:${factorId}`).catch(() => null))) break;
                        factorId = (factorId % 999999999) + 1;
                    }
                    let sentText = "";
                    try {
                        const sent = await bitpayCall(BITPAY_SEND_URL, {
                            api: bitpayKey(),
                            amount: String(amountRial),
                            redirect: BITPAY_CALLBACK,
                            factorId: String(factorId)
                        });
                        sentText = sent && sent.ok ? String(await sent.text().catch(() => "")).trim() : "";
                    } catch (e) { sentText = ""; }
                    const idGet = /^\d{1,20}$/.test(sentText) ? Number(sentText) : 0;
                    if (idGet > 0) {
                        await bitpayStore(idGet, {
                            orderId: newOrder.id,
                            orderCode: trackingCode,
                            amountRial,
                            factorId,
                            returnTo,
                            gift: isGift,
                            /* The completion message names the work; kept with
                               the order so it reads the same title the intent
                               did, even if the catalogue row moves later. */
                            workTitle: enforceLimit(body.workTitle, 120) || await titleOfSlug(slug),
                            verifiedOk: false,
                            createdAt: new Date().toISOString()
                        });
                        await env.ASB_DATA.put(`pay:bp:order:${newOrder.id}`, String(idGet), { expirationTtl: BITPAY_TTL }).catch(() => { });
                        await env.ASB_DATA.put(`pay:bp:factor:${factorId}`, String(idGet), { expirationTtl: BITPAY_TTL }).catch(() => { });
                        await sendOrderIntent(true);
                        return new Response(JSON.stringify({
                            url: bitpayPayUrl(idGet),
                            trackingCode,
                            amount: realAmount,
                            amountRial,
                            provider: "bitpay",
                            orderId: newOrder.id
                        }), { headers: { ...corsHeaders, "Content-Type": "application/json" } });
                    }
                    /* No transaction was created, so the order must not sit in
                       the way of the manual path. It is kept as a failed row:
                       the office can see an attempt that never reached the
                       gateway, and the reuse lookup ignores it. */
                    await fetch(`${SUPABASE_URL}/rest/v1/orders?id=eq.${encodeURIComponent(newOrder.id)}`, {
                        method: "PATCH",
                        headers: { "apikey": SUPABASE_SERVICE_KEY, "Authorization": `Bearer ${SUPABASE_SERVICE_KEY}`, "Content-Type": "application/json" },
                        body: JSON.stringify({ status: "failed", updated_at: new Date().toISOString() })
                    }).catch(() => { });
                    /* The manual attempt that follows is a second init inside
                       the same minute, and the brake just written would answer
                       it with a wait. The gateway failed, not the reader. */
                    await env.ASB_DATA.delete(`rl:payinit:${clientIP}`).catch(() => { });
                    if (sentText === "-4") {
                        await bitpayAlert(`[BITPAY-ALERT] gateway-send refused the redirect (-4) for order ${trackingCode}. Check the address registered at BitPay (asbpub.ir vs www).`);
                    }
                    return new Response(JSON.stringify({ fallback: "manual", reason: "gateway" }), { headers: { ...corsHeaders, "Content-Type": "application/json" } });
                }

                const link = await paymentLink(type, realAmount, trackingCode);

                await sendOrderIntent(false);

                return new Response(JSON.stringify(link), { headers: { ...corsHeaders, "Content-Type": "application/json" } });
            }

            /* The one question the client cannot answer for itself: is this
               reader a site-wide admin? It is asked once per page and it never
               carries the list back -- only a boolean about the caller. The
               address is read from the verified token, never from the query,
               so nobody can ask about anybody but themselves. */
            if (path === "/api/site/admin" && request.method === "GET") {
                const adminAuth = request.headers.get("Authorization");
                if (!adminAuth) return new Response(JSON.stringify({ ok: false, isAdmin: false }), { status: 401, headers: corsHeaders });
                if (!SUPABASE_URL || !SUPABASE_ANON_KEY) return new Response(JSON.stringify({ error: "Server Configuration Error" }), { status: 500, headers: corsHeaders });

                const adminUserReq = await fetch(`${SUPABASE_URL}/auth/v1/user`, {
                    headers: { "apikey": SUPABASE_ANON_KEY, "Authorization": adminAuth }
                });
                if (!adminUserReq.ok) return new Response(JSON.stringify({ ok: false, isAdmin: false }), { status: 401, headers: corsHeaders });
                const adminUser = await adminUserReq.json();
                if (!adminUser || !adminUser.id) return new Response(JSON.stringify({ ok: false, isAdmin: false }), { status: 401, headers: corsHeaders });

                return new Response(JSON.stringify({ ok: true, isAdmin: await isSiteAdmin(adminUser) }), {
                    headers: { ...corsHeaders, "Content-Type": "application/json", "Cache-Control": "private, no-store" }
                });
            }

            /* One quiet question a page may ask while loading: does this
               reader already hold this work? The template's buy verb cannot
               know -- the order that bought it settled long ago, its code
               long forgotten -- so ownership is asked here, from the same
               table the paywall is guarded with, and never from the browser.
               A refusal (429, 401) is not an answer: only { owned: true }
               may paint the receipt. */
            if (path === "/api/payment/owned" && request.method === "GET") {
                const authHeader = request.headers.get("Authorization");
                if (!authHeader) return new Response(JSON.stringify({ error: "Unauthorized" }), { status: 401, headers: corsHeaders });

                if (await checkRateLimit("owned", 10)) {
                    return new Response(JSON.stringify({ error: "\u0644\u0637\u0641\u0627\u064b \u0686\u0646\u062f \u0644\u062d\u0638\u0647 \u0635\u0628\u0631 \u06a9\u0646\u06cc\u062f \u0648 \u062f\u0648\u0628\u0627\u0631\u0647 \u062a\u0644\u0627\u0634 \u06a9\u0646\u06cc\u062f." }), { status: 429, headers: { ...corsHeaders, "Content-Type": "application/json" } });
                }

                const ownedUserReq = await fetch(`${SUPABASE_URL}/auth/v1/user`, {
                    headers: { "apikey": SUPABASE_ANON_KEY, "Authorization": authHeader }
                });
                if (!ownedUserReq.ok) return new Response(JSON.stringify({ error: "Invalid Token" }), { status: 401, headers: corsHeaders });
                const ownedUser = await ownedUserReq.json();

                const ownedUrl = new URL(request.url);
                const ownedSlug = enforceLimit(ownedUrl.searchParams.get("slug") || "", 200);
                if (!ownedSlug) return new Response(JSON.stringify({ error: "Missing slug" }), { status: 400, headers: corsHeaders });

                /* Which kind of access came back matters as much as the fact
                   that one did: the page must not thank a reader for a purchase
                   they never made, tell a translator they bought their own book,
                   or hide the name of the friend who sent a copy. Only the
                   sender's name is sent, and it is the one the sender typed --
                   it is a label on a gift, never a key to anything.
                   The two new columns arrive with a migration, so the question
                   steps down through the column sets the database has actually
                   got. A worker running ahead of the migration still answers the
                   one thing this route is asked: owned, or not. */
                const ownedBase = `${SUPABASE_URL}/rest/v1/entitlements?user_id=eq.${encodeURIComponent(ownedUser.id)}&content_slug=eq.${encodeURIComponent(ownedSlug)}&access_type=in.(${READING_ACCESS.join(",")})`;
                let ownedRow = null;
                for (const ownedSelect of ["id,access_type,sender_name", "id,access_type", "id"]) {
                    const ownedReq = await fetch(`${ownedBase}&select=${ownedSelect}&limit=1`, {
                        headers: { "apikey": SUPABASE_SERVICE_KEY, "Authorization": `Bearer ${SUPABASE_SERVICE_KEY}` }
                    });
                    if (!ownedReq.ok) continue;
                    const ownedRows = await ownedReq.json().catch(() => []);
                    if (Array.isArray(ownedRows) && ownedRows.length) ownedRow = ownedRows[0];
                    break;
                }
                /* The site admin holds every work without an entitlements row,
                   and the page should say so in the same shape it uses for a
                   purchase -- otherwise the admin's primary button stays a buy
                   button on a book they can already read. The lookup happens
                   only on the miss, so a reader with a door never pays for it. */
                const adminDoor = !ownedRow && await isSiteAdmin(ownedUser);
                const readerDoor = !ownedRow && !adminDoor && await isSiteReader(ownedUser);

                return new Response(JSON.stringify({
                    owned: !!ownedRow || adminDoor || readerDoor,
                    accessType: ownedRow ? ownedRow.access_type || null : (adminDoor ? "admin" : (readerDoor ? "reader" : null)),
                    senderName: ownedRow ? ownedRow.sender_name || null : null
                }), { headers: { ...corsHeaders, "Content-Type": "application/json" } });
            }

            if (path === "/api/payment/verify" && request.method === "POST") {
                /* No answer on this route may be stored anywhere between the
                   office and the waiting screen -- a cached "not yet approved" is
                   worse than no answer at all, because the reader is watching for
                   exactly the moment it stops being true. */
                const verifyHeaders = { ...corsHeaders, "Content-Type": "application/json", "Cache-Control": "no-store" };
                const authHeader = request.headers.get("Authorization");
                if (!authHeader) return new Response(JSON.stringify({ error: "Unauthorized" }), { status: 401, headers: verifyHeaders });

                if (await pollSlot("verify", 2)) {
                    return new Response(JSON.stringify({ success: false, error: "لطفاً چند لحظه صبر کنید و دوباره تلاش کنید." }), { status: 429, headers: verifyHeaders });
                }

                const verifyUserReq = await fetch(`${SUPABASE_URL}/auth/v1/user`, {
                    headers: { "apikey": SUPABASE_ANON_KEY, "Authorization": authHeader }
                });
                if (!verifyUserReq.ok) return new Response(JSON.stringify({ error: "Invalid Token" }), { status: 401, headers: verifyHeaders });
                const verifyUser = await verifyUserReq.json();

                const body = await safeJsonParse(request);
                const trackingCode = enforceLimit(body.trackingCode, 120);
                if (!trackingCode) return new Response(JSON.stringify({ error: "Missing tracking code" }), { status: 400, headers: verifyHeaders });

                const checkReq = await fetch(`${SUPABASE_URL}/rest/v1/orders?order_code=eq.${encodeURIComponent(trackingCode)}&select=id,user_id,status,total_amount,provider,created_at,order_items(content_slug)`, {
                    headers: {
                        "apikey": SUPABASE_SERVICE_KEY,
                        "Authorization": `Bearer ${SUPABASE_SERVICE_KEY}`
                    }
                });
                const checkData = await checkReq.json();

                if (!checkData || checkData.length === 0) {
                    return new Response(JSON.stringify({ success: false, error: "سفارشی با این کد پیگیری پیدا نشد." }), { status: 404, headers: verifyHeaders });
                }

                const order = checkData[0];

                // A tracking code is not a password. Only the buyer may verify it.
                if (order.user_id !== verifyUser.id) {
                    return new Response(JSON.stringify({ success: false, error: "این سفارش متعلق به حساب کاربری شما نیست." }), { status: 403, headers: verifyHeaders });
                }

                const slugFromOrder = order.order_items && order.order_items[0] ? order.order_items[0].content_slug : null;

                const ensureEntitlement = async () => {
                    if (!slugFromOrder) return false;
                    return await grantEntitlement(order.user_id, slugFromOrder, 'purchase', order.id);
                };

                if (order.status === 'completed') {
                    /* A gift order that has reached the reader's screen has
                       already been approved, and approving it minted a code
                       rather than opening a door. Re-granting here would be the
                       worst possible reading of the request: the sender pays for
                       a friend, then taps "بررسی پرداخت" and takes the book for
                       themselves. So the code is what comes back, and the buyer
                       is told plainly whose copy it is.
                       If the mint never happened -- the office approved and the
                       insert failed -- this finishes it, the same way
                       approveOrder() finishes a missing access row. */
                    let giftRow = await findGiftByOrder(env, order.id);
                    /* A revoked or empty code is not a gift the sender can
                       hand on; falling through opens the buyer's own door,
                       which is what they paid for. */
                    if (giftRow && !effectiveGift(giftRow)) giftRow = null;
                    if (!giftRow) {
                        const intent = await readGiftIntent(env, order.order_code);
                        if (intent) giftRow = await mintGiftCode(env, order, slugFromOrder, intent);
                    }
                    if (giftRow) {
                        const giftMeta = await giftWorkMeta(env, slugFromOrder);
                        return new Response(JSON.stringify({
                            success: true,
                            isGift: true,
                            giftCode: giftRow.code,
                            giftStatus: giftRow.status,
                            senderName: giftRow.sender_name,
                            recipientName: giftRow.recipient_name,
                            giftMessage: giftRow.message || "",
                            slug: slugFromOrder,
                            workTitle: giftMeta.title,
                            workCreator: giftMeta.workCreator,
                            message: "هدیه‌ی شما آماده است. تصویر کارت یا لینک دریافت را برای گیرنده بفرستید."
                        }), { headers: verifyHeaders });
                    }

                    const ok = await ensureEntitlement();
                    return new Response(JSON.stringify({
                        success: ok,
                        message: ok ? "دسترسی شما فعال است." : undefined,
                        error: ok ? undefined : "ثبت دسترسی ناموفق بود. با پشتیبانی تماس بگیرید."
                    }), { status: ok ? 200 : 500, headers: verifyHeaders });
                }

                /* Card-to-card orders are verified by the billing bot's approve
                   button, not here. This route now only answers one question:
                   has the order already been completed and entitled? The status
                   travels along so the page can tell "still waiting" from "the
                   buyer cancelled this" -- a cancelled order must not read as a
                   live pre-order. */
                return new Response(JSON.stringify({ success: false, orderStatus: order.status, error: "پرداخت هنوز تأیید نشده‌است. اگر واریز را انجام داده‌اید، لطفاً چند لحظه بعد دوباره بررسی کنید." }), { status: 200, headers: verifyHeaders });
            }

            // Lets a buyer close an order they never paid for, so their list of
            // transactions stays honest. Orders are financial records, so nothing is
            // deleted here — the row is marked 'cancelled' and folded away in the UI.
            if (path === "/api/payment/cancel" && request.method === "POST") {
                const authHeader = request.headers.get("Authorization");
                if (!authHeader) return new Response(JSON.stringify({ error: "Unauthorized" }), { status: 401, headers: corsHeaders });

                if (await checkRateLimit("cancel", 20)) {
                    return new Response(JSON.stringify({ success: false, error: "لطفاً چند لحظه صبر کنید و دوباره تلاش کنید." }), { status: 429, headers: { ...corsHeaders, "Content-Type": "application/json" } });
                }

                // Identity comes from Supabase, never from what the browser claims.
                const cancelUserReq = await fetch(`${SUPABASE_URL}/auth/v1/user`, {
                    headers: { "apikey": SUPABASE_ANON_KEY, "Authorization": authHeader }
                });
                if (!cancelUserReq.ok) return new Response(JSON.stringify({ error: "Invalid Token" }), { status: 401, headers: corsHeaders });
                const cancelUser = await cancelUserReq.json();

                const cancelBody = await safeJsonParse(request);
                const cancelCode = enforceLimit(cancelBody.order_code || cancelBody.trackingCode, 120);
                if (!cancelCode) return new Response(JSON.stringify({ error: "Missing order code" }), { status: 400, headers: corsHeaders });

                // Both filters matter. user_id keeps one buyer from touching another's
                // order, and the status list makes a paid or already-closed order
                // impossible to cancel even with a hand-made request.
                const cancelReq = await fetch(
                    `${SUPABASE_URL}/rest/v1/orders` +
                    `?order_code=eq.${encodeURIComponent(cancelCode)}` +
                    `&user_id=eq.${encodeURIComponent(cancelUser.id)}` +
                    `&status=in.(created,pending_payment,pending_verification)`,
                    {
                        method: "PATCH",
                        headers: {
                            "apikey": SUPABASE_SERVICE_KEY,
                            "Authorization": `Bearer ${SUPABASE_SERVICE_KEY}`,
                            "Content-Type": "application/json",
                            "Prefer": "return=representation"
                        },
                        body: JSON.stringify({ status: "cancelled", updated_at: new Date().toISOString() })
                    }
                );

                if (!cancelReq.ok) {
                    return new Response(JSON.stringify({ success: false, error: "خطا در همگام‌سازی پایگاه داده." }), { status: 500, headers: corsHeaders });
                }

                const cancelRows = await cancelReq.json();

                // An empty result means the order was not this user's, or it had already
                // been paid, cancelled or expired. Both deserve the same flat refusal.
                if (!Array.isArray(cancelRows) || cancelRows.length === 0) {
                    return new Response(JSON.stringify({ success: false, error: "این سفارش قابل لغو نیست. اگر پرداخت کرده‌اید، «بررسی پرداخت» را بزنید." }), { status: 409, headers: corsHeaders });
                }

                return new Response(JSON.stringify({ success: true, message: "سفارش لغو شد." }), { headers: { ...corsHeaders, "Content-Type": "application/json" } });
            }

            /* The one door BitPay sends the reader back through. It is a plain
               GET with no session: the browser may arrive on a phone that never
               signed in, and the money must still find its order. Everything
               that decides anything is read from our own record and from
               BitPay's verify, never from the query. Every branch answers with
               a redirect: there is no page to cache and no parameter to echo. */
            /* ==================================================================
               Support for the people behind a free work.

               A free work has no price, so a reader who wants to give has
               nothing to buy: this is a gift of money, through the same BitPay
               gateway and the same callback as a purchase, and it is recorded
               apart from purchases. Half of it goes to the work's creator --
               the translator when there is one, the author otherwise, the same
               person a sale of the work would credit -- by a royalty_ledger row
               that points at the tip (tip_id) instead of an order. The other
               half stays with the publisher. The reader must be signed in, like
               everywhere else that money moves.

               The note is for the creator alone: it travels to their bot and
               is stored with the tip, and appears nowhere on the site.
               ================================================================== */
            const TIP_MIN = 20000;            // toman, the floor the site has always kept
            const TIP_MAX = 50000000;         // toman, one gift of money
            const TIP_SHARE_PERCENT = 50;

            if (path === "/api/tip/init" && request.method === "POST") {
                const tipAuth = request.headers.get("Authorization");
                if (!tipAuth) return new Response(JSON.stringify({ error: "Unauthorized" }), { status: 401, headers: corsHeaders });
                const tipBody = await safeJsonParse(request);
                const tipSlug = enforceLimit(tipBody && tipBody.slug, 200);
                const tipAmount = Math.round(Number(tipBody && tipBody.amount));
                if (!/^[A-Za-z0-9/_-]{1,200}$/.test(tipSlug) || !(tipAmount >= TIP_MIN && tipAmount <= TIP_MAX)) {
                    return new Response(JSON.stringify({ error: "invalid" }), { status: 400, headers: { ...corsHeaders, "Content-Type": "application/json" } });
                }
                const tipUserReq = await fetch(`${SUPABASE_URL}/auth/v1/user`, {
                    headers: { "apikey": SUPABASE_ANON_KEY, "Authorization": tipAuth }
                });
                if (!tipUserReq.ok) return new Response(JSON.stringify({ error: "Invalid Token" }), { status: 401, headers: corsHeaders });
                const tipUser = await tipUserReq.json();

                /* Only a free work with a named creator can be supported: a
                   paid one is bought, and a work nobody is credited for has no
                   one to hand half to. */
                const tipSvc = {
                    "apikey": SUPABASE_SERVICE_KEY,
                    "Authorization": `Bearer ${SUPABASE_SERVICE_KEY}`,
                    "Content-Type": "application/json"
                };
                const tipWcReq = await fetch(`${SUPABASE_URL}/rest/v1/work_creators?slug=eq.${encodeURIComponent(tipSlug)}&select=slug,title,author,translator,is_premium`, { headers: tipSvc }).catch(() => null);
                const tipWcRows = tipWcReq && tipWcReq.ok ? await tipWcReq.json().catch(() => null) : null;
                const tipWc = Array.isArray(tipWcRows) && tipWcRows.length ? tipWcRows[0] : null;
                const tipPayee = tipWc ? (tipWc.translator || tipWc.author) : "";
                if (!tipWc || tipWc.is_premium || !tipPayee) {
                    return new Response(JSON.stringify({ error: "not_supported" }), { status: 400, headers: { ...corsHeaders, "Content-Type": "application/json" } });
                }

                /* Support for a creator goes through the gateway for every
                   signed-in reader, whatever the purchases are set to: the
                   switch's "admins" only holds back buying. Only "off" (or no
                   key) stops tips too, as the emergency brake. */
                if (!bitpayKey() || (await bitpayMode()) === "off") {
                    return new Response(JSON.stringify({ fallback: "off" }), { headers: { ...corsHeaders, "Content-Type": "application/json" } });
                }
                if (await checkRateLimit("tipinit", 60)) {
                    return new Response(JSON.stringify({ error: "slow" }), { status: 429, headers: { ...corsHeaders, "Content-Type": "application/json" } });
                }

                const tipAmountRial = tipAmount * 10;
                let tipFactor = Number(String(Date.now()).slice(-9));
                for (let i = 0; i < 3; i++) {
                    if (!(await env.ASB_DATA.get(`pay:bp:factor:${tipFactor}`).catch(() => null))) break;
                    tipFactor = (tipFactor % 999999999) + 1;
                }
                let tipSent = "";
                try {
                    const sent = await bitpayCall(BITPAY_SEND_URL, {
                        api: bitpayKey(),
                        amount: String(tipAmountRial),
                        redirect: BITPAY_CALLBACK,
                        factorId: String(tipFactor)
                    });
                    tipSent = sent && sent.ok ? String(await sent.text().catch(() => "")).trim() : "";
                } catch (e) { tipSent = ""; }
                const tipIdGet = /^\d{1,20}$/.test(tipSent) ? Number(tipSent) : 0;
                if (!(tipIdGet > 0)) {
                    await env.ASB_DATA.delete(`rl:tipinit:${clientIP}`).catch(() => { });
                    if (tipSent === "-4") {
                        await bitpayAlert(`[BITPAY-ALERT] gateway-send refused the redirect (-4) for a tip on ${tipSlug}. Check the address registered at BitPay (asbpub.ir vs www).`);
                    }
                    return new Response(JSON.stringify({ fallback: "gateway" }), { headers: { ...corsHeaders, "Content-Type": "application/json" } });
                }
                await bitpayStore(tipIdGet, {
                    idGet: tipIdGet,
                    tip: {
                        slug: tipSlug,
                        title: tipWc.title || tipSlug,
                        payee: tipPayee,
                        payeeRole: tipWc.translator ? "مترجم" : "نویسنده",
                        userId: tipUser.id,
                        name: enforceLimit(tipBody.name, 60),
                        note: enforceLimit(tipBody.note, 500),
                        amount: tipAmount
                    },
                    amountRial: tipAmountRial,
                    factorId: tipFactor,
                    returnTo: bitpayReturnTo(tipBody.returnTo),
                    verifiedOk: false,
                    createdAt: new Date().toISOString()
                });
                await env.ASB_DATA.put(`pay:bp:factor:${tipFactor}`, String(tipIdGet), { expirationTtl: BITPAY_TTL }).catch(() => { });
                return new Response(JSON.stringify({ url: bitpayPayUrl(tipIdGet), amount: tipAmount, provider: "bitpay" }), {
                    headers: { ...corsHeaders, "Content-Type": "application/json", "Cache-Control": "private, no-store" }
                });
            }

            /* The gateway has confirmed the money. The tip row is written first
               and is the guard: its transaction id is unique, so a callback that
               arrives twice books once. If the ledger line then fails the tip
               row is taken back, so the next callback can try the whole thing
               again instead of finding a tip that was never split. */
            const tipComplete = async (record, transId) => {
                const t = record.tip || {};
                const svc = {
                    "apikey": SUPABASE_SERVICE_KEY,
                    "Authorization": `Bearer ${SUPABASE_SERVICE_KEY}`,
                    "Content-Type": "application/json"
                };
                const amount = Math.round(Number(t.amount) || 0);
                if (!(amount > 0) || !t.slug || !t.payee) return { ok: false, key: "badRecord" };
                const creatorAmount = Math.floor(amount * TIP_SHARE_PERCENT / 100);
                const publisherAmount = amount - creatorAmount;

                const ins = await fetch(`${SUPABASE_URL}/rest/v1/tips?on_conflict=gateway_trans_id`, {
                    method: "POST",
                    headers: { ...svc, "Prefer": "resolution=ignore-duplicates,return=representation" },
                    body: JSON.stringify({
                        slug: t.slug,
                        title: t.title || "",
                        payee_name: t.payee,
                        payee_role: t.payeeRole || null,
                        user_id: t.userId || null,
                        donor_name: t.name || null,
                        note: t.note || null,
                        amount,
                        creator_amount: creatorAmount,
                        publisher_amount: publisherAmount,
                        gateway: "bitpay",
                        gateway_trans_id: String(transId),
                        gateway_id_get: String(record.idGet || "")
                    })
                }).catch(() => null);
                if (!ins || !ins.ok) return { ok: false, key: "tipInsert" };
                const rows = await ins.json().catch(() => null);
                if (!Array.isArray(rows) || !rows.length) return { ok: true, key: "already" };
                const tip = rows[0];

                const led = await fetch(`${SUPABASE_URL}/rest/v1/royalty_ledger`, {
                    method: "POST",
                    headers: svc,
                    body: JSON.stringify({
                        tip_id: tip.id,
                        order_id: null,
                        order_code: `TIP-${transId}`,
                        slug: t.slug,
                        title: t.title || "",
                        payee_name: t.payee,
                        payee_role: t.payeeRole || null,
                        share_percent: TIP_SHARE_PERCENT,
                        order_amount: amount,
                        creator_amount: creatorAmount,
                        publisher_amount: publisherAmount,
                        currency: "toman"
                    })
                }).catch(() => null);
                if (!led || !led.ok) {
                    await fetch(`${SUPABASE_URL}/rest/v1/tips?id=eq.${encodeURIComponent(tip.id)}`, { method: "DELETE", headers: svc }).catch(() => { });
                    return { ok: false, key: "ledger" };
                }

                /* The creator hears about it with the reader's note; the
                   reader's identity is only what the reader chose to write.
                   The wording is the owner's, word for word. */
                const workName = t.title || t.slug;
                const donor = String(t.name || "").trim();
                const note = String(t.note || "").trim();
                try {
                    const crReq = await fetch(`${SUPABASE_URL}/rest/v1/creators?full_name=eq.${encodeURIComponent(t.payee)}&select=telegram_user_id`, { headers: svc }).catch(() => null);
                    const crRows = crReq && crReq.ok ? await crReq.json().catch(() => null) : null;
                    const tgId = Array.isArray(crRows) && crRows.length ? crRows[0].telegram_user_id : null;
                    if (!tgId || !env.CREATOR_BOT_TOKEN) {
                        await reportPushFailure(env, `tip message to the creator ${t.payee} was not sent: ${!tgId ? "no Telegram id" : "no creator bot token"}`);
                    } else {
                        /* The owner's wording (2026-11-27); the reader's note,
                           when there is one, comes last. */
                        const lines = [
                            `🎉 <b>حمایت جدید!</b>`,
                            `${donor ? escTg(donor) : "کاربری"} از «${escTg(workName)}» حمایت کرد.`,
                            `💰 سهم شما از این حمایت ${faMoney(creatorAmount)} تومان است.`,
                            ``,
                            `ممنون که اثرتان را رایگان در اختیار ما گذاشته‌اید. 💛`
                        ];
                        if (note) lines.push(``, `پیام کاربر برای شما:`, `<i>${escTg(note)}</i>`);
                        const sent = await fetch(`https://api.telegram.org/bot${env.CREATOR_BOT_TOKEN}/sendMessage`, {
                            method: "POST",
                            headers: { "Content-Type": "application/json" },
                            body: JSON.stringify({ chat_id: tgId, parse_mode: "HTML", text: lines.join("\n") })
                        }).catch(() => null);
                        if (sent && sent.ok) {
                            await fetch(`${SUPABASE_URL}/rest/v1/tips?id=eq.${encodeURIComponent(tip.id)}`, {
                                method: "PATCH", headers: svc, body: JSON.stringify({ creator_told: true })
                            }).catch(() => { });
                        } else {
                            await reportPushFailure(env, `tip message to the creator ${t.payee} was not delivered: ${sent ? sent.status : "no answer"}`);
                        }
                    }
                } catch (e) { /* the ledger line is what matters */ }
                /* Only the office sees this one: who, which work, the money
                   and how it splits, and the note the creator also got. The
                   office knows the reader by their account -- name and email --
                   whatever name they typed for the creator (owner, 2026-11-28). */
                let accountName = "", accountContact = "";
                if (t.userId) {
                    try {
                        const ur = await fetch(`${SUPABASE_URL}/auth/v1/admin/users/${encodeURIComponent(t.userId)}`, {
                            headers: { "apikey": SUPABASE_SERVICE_KEY, "Authorization": `Bearer ${SUPABASE_SERVICE_KEY}` }
                        }).catch(() => null);
                        const u = ur && ur.ok ? await ur.json().catch(() => null) : null;
                        if (u) {
                            accountName = String((u.user_metadata && u.user_metadata.full_name) || "").trim();
                            accountContact = String(u.email || u.phone || "").trim();
                        }
                    } catch (e) { }
                }
                const who = [accountName || donor || "کاربری", accountContact ? `(${accountContact})` : ""].filter(Boolean).join(" ");
                const office = [
                    `🎉 ${who} از «${workName}» حمایت کرد.`,
                    `💰 مبلغ حمایت: ${faMoney(amount)} تومان`,
                    `🐎 سهم نشر اسب: ${faMoney(publisherAmount)} تومان`,
                    `✍️ سهم پدیدآورنده (${t.payee}): ${faMoney(creatorAmount)} تومان`
                ];
                if (note) office.push(``, `💬 متن پیام او:`, note);
                await bitpayAlert(office.join("\n"));
                return { ok: true, key: "done" };
            };

            if (path === "/api/payment/bitpay/callback" && request.method === "GET") {
                const cbUrl = new URL(request.url);
                const transId = enforceLimit(cbUrl.searchParams.get("trans_id"), 20);
                const idGet = enforceLimit(cbUrl.searchParams.get("id_get"), 20);
                const back = (where) => new Response(null, {
                    status: 302,
                    headers: { "Location": where || "/", "Cache-Control": "no-store" }
                });
                if (!/^\d{1,20}$/.test(transId) || !/^\d{1,20}$/.test(idGet)) return back("/");

                /* An id_get we never issued is a wrong turn, not a question for
                   BitPay: the lookup comes first so a guessed number costs one
                   KV read and never a call to the gateway. */
                const record = await bitpayRead(idGet);
                if (!record || !(record.orderId || record.tip)) return back("/");
                const home = bitpayReturnTo(record.returnTo);
                if (record.done) return back(home);
                if (!bitpayKey()) return back(home);
                if (await checkRateLimit("bitpaycb", 20)) return back(home);

                let answer = null;
                try {
                    const verified = await bitpayCall(BITPAY_VERIFY_URL, {
                        trans_id: transId, id_get: idGet, api: bitpayKey(), json: "1"
                    });
                    answer = verified && verified.ok ? await verified.json().catch(() => null) : null;
                } catch (e) { answer = null; }
                if (!answer) {
                    /* A gateway we could not hear from is not a payment: keep
                       the transaction id so a later pass can ask again, and
                       leave the door exactly as it was. */
                    await bitpayStore(idGet, { ...record, transId });
                    return back(home);
                }

                const status = Number(answer.status);
                const paid = Number(answer.amount);
                const amountOk = Number.isFinite(paid) && paid === Number(record.amountRial);
                if (status !== 1 && status !== 11) {
                    if (status === -4 && record.verifiedOk) {
                        await bitpayAlert(`[BITPAY-ALERT] verify returned -4 for order ${record.orderCode || record.orderId} after a confirmed amount.`);
                    }
                    await bitpayStore(idGet, { ...record, transId });
                    return back(home);
                }

                /* 11 means BitPay remembers verifying this transaction before
                   we managed to record it. That is proof only when our own
                   record says the amount matched on an earlier attempt, or when
                   this very answer carries the matching amount. Otherwise it is
                   a fact about BitPay, not about this order, and it opens
                   nothing. */
                if (!amountOk && !(status === 11 && record.verifiedOk)) {
                    await bitpayAlert(`[BITPAY-ALERT] status ${status} without a matching amount for order ${record.orderCode || record.orderId}: expected ${record.amountRial}, saw ${answer.amount}.`);
                    await bitpayStore(idGet, { ...record, transId });
                    return back(home);
                }

                const marked = { ...record, transId, verifiedOk: true };
                await bitpayStore(idGet, marked);
                if (marked.tip) {
                    const tipDone = await tipComplete(marked, transId);
                    if (tipDone.ok) {
                        await bitpayStore(idGet, { ...marked, done: true });
                        /* The page the reader came from is told, with one word,
                           that the support went through. */
                        return back(home + (home.includes("?") ? "&" : "?") + "tip=thanks");
                    }
                    await bitpayAlert(`[BITPAY-ALERT] a confirmed tip could not be booked (${tipDone.key}) for ${marked.tip.slug}; transaction ${transId}.`);
                    return back(home);
                }
                const finished = await bitpayComplete(marked, transId);
                if (finished.ok) {
                    await bitpayStore(idGet, { ...marked, done: true });
                    /* The office's record of the automatic completion. The
                       intent said the gateway would confirm by itself; this is
                       the line that says it did. */
                    await bitpayAlert('✅ سفارش با موفقیت به صورت خودکار تأیید شد و قفل اثر برای خریدار باز گردید.');
                } else if (finished.key === "giftIntent") {
                    await bitpayAlert(`[BITPAY-ALERT] gift intent missing for order ${record.orderCode || record.orderId}; not completed.`);
                }
                return back(home);
            }

            /* ==================================================================
               Three doors on the gift itself.

               lookup is the only one a stranger may knock on, and it answers one
               question -- what is this code? -- without spending it. It is public
               because a reader who has been sent a code in a private chat has not
               necessarily signed in yet, and a screen that says "log in first"
               before they have seen who the gift is from is a screen they close.
               Everything that changes state is behind the other two, and both
               require a real Supabase token.
               ================================================================== */

            const giftByCode = async (code) => {
                try {
                    const req = await fetch(`${SUPABASE_URL}/rest/v1/gift_codes?code=eq.${encodeURIComponent(code)}&select=${GIFT_FIELDS}&limit=1`, {
                        headers: giftSvcHeaders()
                    });
                    const rows = req.ok ? await req.json().catch(() => null) : null;
                    return Array.isArray(rows) && rows.length ? rows[0] : null;
                } catch (e) { return null; }
            };

            /* A friend's email address very often *is* the name of their account,
               and the checkout that asks for both is asking twice. This answers
               the second question from the first, so the sender who pastes an
               address sees the name come back by itself -- and stays free to
               overwrite it, because «مریم» on the card is what a gift says even
               when the account reads «m.rezaei».

               It is behind a real token and a hard brake, and it returns nothing
               but a display name: no id, no email of its own, no count, no
               history. An address that belongs to nobody and one with no name
               written on it get the same answer, so this is not a directory that
               grows. What it cannot help being is a way to ask "does this address
               have an account here?" and get yes back — which is why the ceiling
               is six a minute from one address and not sixty. */
            if (path === "/api/profile/lookup" && request.method === "GET") {
                const lookupAuth = request.headers.get("Authorization");
                if (!lookupAuth) return new Response(JSON.stringify({ ok: false, error: GIFT_TEXTS.signIn }), { status: 401, headers: corsHeaders });

                if (await giftRateLimited("membername", 6)) {
                    return new Response(JSON.stringify({ ok: true, name: "" }), { status: 200, headers: { ...corsHeaders, "Content-Type": "application/json" } });
                }

                const lookupUserReq = await fetch(`${SUPABASE_URL}/auth/v1/user`, {
                    headers: { "apikey": SUPABASE_ANON_KEY, "Authorization": lookupAuth }
                });
                if (!lookupUserReq.ok) return new Response(JSON.stringify({ ok: false, error: GIFT_TEXTS.signIn }), { status: 401, headers: corsHeaders });

                const askedEmail = String(url.searchParams.get("email") || "").trim().toLowerCase().slice(0, 160);
                if (!/^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/.test(askedEmail)) {
                    return new Response(JSON.stringify({ ok: true, name: "" }), { headers: { ...corsHeaders, "Content-Type": "application/json" } });
                }

                /* The same question the office caption asks, and now the same
                   answer: memberByEmail is the only place in this file that
                   knows how the admin endpoint is really queried. Asking it in
                   two places is how the two of them drifted apart. */
                const member = await memberByEmail(askedEmail);

                if (!member) {
                    return new Response(JSON.stringify({ ok: true, name: "" }), { headers: { ...corsHeaders, "Content-Type": "application/json" } });
                }

                /* profiles.full_name is the name the office ledger reads; the
                   one on the auth record is what the member typed at signup and
                   is only a fallback. */
                let name = "";
                try {
                    const nameReq = await fetch(`${SUPABASE_URL}/rest/v1/profiles?id=eq.${encodeURIComponent(member.id)}&select=full_name&limit=1`, {
                        headers: giftSvcHeaders()
                    });
                    if (nameReq.ok) {
                        const nameRows = await nameReq.json().catch(() => []);
                        name = Array.isArray(nameRows) && nameRows.length ? String(nameRows[0].full_name || "").trim() : "";
                    }
                } catch (e) { name = ""; }
                if (!name) {
                    const meta = member.user_metadata || {};
                    name = String(meta.full_name || meta.name || "").trim();
                }

                return new Response(JSON.stringify({ ok: true, name: enforceLimit(name, 60) }), {
                    headers: { ...corsHeaders, "Content-Type": "application/json" }
                });
            }

            if (path === "/api/gift/lookup" && request.method === "GET") {
                /* Nothing this route says may sit in a cache. The code rides in
                   the query string, which is exactly the shape shared caches and
                   proxies keep, and one stored answer would hand a stranger the
                   card a sender paid for. */
                const lookupHeaders = { ...corsHeaders, "Content-Type": "application/json", "Cache-Control": "no-store" };

                /* Twenty guesses a minute per address is plenty for a reader who
                   mistyped, and nothing like plenty for somebody walking the
                   alphabet. What a guess can win is limited further below: the
                   work a code opens is catalogue copy anybody may read, but the
                   three people on the card are not. */
                if (await giftRateLimited("giftlookup", 20)) {
                    return new Response(JSON.stringify({ ok: false, error: GIFT_TEXTS.slow }), { status: 429, headers: lookupHeaders });
                }

                const askedCode = normaliseGiftCode(url.searchParams.get("code") || "");
                if (!askedCode) {
                    return new Response(JSON.stringify({ ok: false, error: GIFT_TEXTS.invalid }), { status: 404, headers: lookupHeaders });
                }

                const gift = await giftByCode(askedCode);
                if (!gift) {
                    /* One sentence for "no such code" and "not in the shape of a
                       code", so a wrong guess tells an attacker nothing about
                       which half they got right. */
                    return new Response(JSON.stringify({ ok: false, error: GIFT_TEXTS.invalid }), { status: 404, headers: lookupHeaders });
                }
                if (gift.status === "redeemed") {
                    return new Response(JSON.stringify({ ok: false, status: "redeemed", error: GIFT_TEXTS.used }), { status: 200, headers: lookupHeaders });
                }
                if (gift.status !== "pending") {
                    return new Response(JSON.stringify({ ok: false, status: gift.status, error: GIFT_TEXTS.invalid }), { status: 200, headers: lookupHeaders });
                }

                /* The sender's name, the recipient's and the message on the card
                   go only to a signed-in reader, which is every reader the box
                   can actually serve: the redeem form asks for a session before
                   it will spend anything, so the greeting still arrives for the
                   person it was written to. An anonymous caller gets the work
                   and nothing personal -- enough to know a code is real and what
                   it opens, not enough to make a guessed code worth guessing.

                   A token that does not verify is treated as no token rather
                   than as a failure, so a reader whose session went stale while
                   the page was open still sees the public half of their own
                   card instead of an error they cannot act on. */
                let cardNames = null;
                const giftLookupAuth = request.headers.get("Authorization");
                if (giftLookupAuth) {
                    try {
                        const giftLookupUserReq = await fetch(`${SUPABASE_URL}/auth/v1/user`, {
                            headers: { "apikey": SUPABASE_ANON_KEY, "Authorization": giftLookupAuth }
                        });
                        if (giftLookupUserReq.ok) {
                            const giftLookupUser = await giftLookupUserReq.json().catch(() => null);
                            const lookupCreatorName = giftLookupUser
                                ? await creatorNameOfUser(env, giftLookupUser) : "";
                            cardNames = {
                                senderName: gift.sender_name,
                                recipientName: gift.recipient_name,
                                message: gift.message || "",
                                canEdit: !!(giftLookupUser && canManageGift(gift, giftLookupUser, lookupCreatorName)),
                                canDelete: !!(giftLookupUser && canManageGift(gift, giftLookupUser, lookupCreatorName))
                            };
                        }
                    } catch (e) { cardNames = null; }
                }

                const meta = await giftWorkMeta(env, gift.content_slug);
                return new Response(JSON.stringify({
                    ok: true,
                    code: gift.code,
                    status: gift.status,
                    content_slug: gift.content_slug,
                    workTitle: meta.title,
                    workCreator: meta.workCreator,
                    cover: meta.cover,
                    cardTheme: giftThemeOf(gift.card_theme),
                    ...(cardNames || {})
                }), { headers: lookupHeaders });
            }

            /* A free issue -- the publisher's for any work, a verified
               creator's for their own -- skips the money and the office: the
               code is minted here instead of waiting for /approve, and the
               card is ready in the dialog that asked for the name. A zero
               amount audit order records who handed it out. The code is not
               spent here: it is the sender's to hand over, and a gift that
               redeemed itself would invalidate the card before it ever left
               the screen. */
            if (path === "/api/gift/instant" && request.method === "POST") {
                const authHeader = request.headers.get("Authorization");
                if (!authHeader) return new Response(JSON.stringify({ ok: false, error: GIFT_TEXTS.signIn }), { status: 401, headers: corsHeaders });

                if (await giftRateLimited("giftinstant", 20)) {
                    return new Response(JSON.stringify({ ok: false, error: GIFT_TEXTS.slow }), { status: 429, headers: { ...corsHeaders, "Content-Type": "application/json" } });
                }

                const instantUserReq = await fetch(`${SUPABASE_URL}/auth/v1/user`, {
                    headers: { "apikey": SUPABASE_ANON_KEY, "Authorization": authHeader }
                });
                if (!instantUserReq.ok) return new Response(JSON.stringify({ ok: false, error: GIFT_TEXTS.signIn }), { status: 401, headers: corsHeaders });
                const instantUser = await instantUserReq.json();
                if (!instantUser || !instantUser.id) return new Response(JSON.stringify({ ok: false, error: GIFT_TEXTS.signIn }), { status: 401, headers: corsHeaders });

                const instantBody = await safeJsonParse(request);
                const instantSlug = enforceLimit(instantBody.slug, 200);
                if (!instantSlug || !/^[A-Za-z0-9/_-]{1,200}$/.test(instantSlug)) {
                    return new Response(JSON.stringify({ ok: false, error: "Missing parameters" }), { status: 400, headers: corsHeaders });
                }

                /* Two kinds of account may issue without paying: the publisher,
                   for any work, and a verified creator for a work their own name
                   stands on. The role is derived here, never read off the body. */
                const instantAdmin = await isSiteAdmin(instantUser);
                const instantCreatorName = instantAdmin ? "" : await creatorNameOfUser(env, instantUser);
                let instantSource = instantAdmin ? "admin" : "user";
                if (!instantAdmin && instantCreatorName) {
                    const instantWork = await workCreatorRow(instantSlug);
                    if (creatorRoleOnWork(instantCreatorName, instantWork)) instantSource = "creator";
                }
                if (instantSource === "user") {
                    return new Response(JSON.stringify({ ok: false, error: "forbidden" }), { status: 403, headers: corsHeaders });
                }

                /* One issue route, shared with the checkout fallback: the code
                   and its zero-amount audit order are written together, and
                   nothing here can book a royalty or ring the creator's bot. */
                const instantIssued = await issueAdminGift(env,
                    instantSource === "creator"
                        ? { id: instantUser.id, creatorName: instantCreatorName }
                        : instantUser,
                    {
                        slug: instantSlug,
                        recipientName: instantBody.recipientName,
                        recipientEmail: instantBody.recipientEmail,
                        giftMessage: instantBody.giftMessage,
                        senderName: instantBody.senderName,
                        cardTheme: instantBody.cardTheme,
                        source: instantSource,
                        tier: instantBody.tier
                    });
                if (!instantIssued.ok) {
                    return new Response(JSON.stringify({ ok: false, error: instantIssued.error }), {
                        status: instantIssued.status,
                        headers: { ...corsHeaders, "Content-Type": "application/json" }
                    });
                }
                return new Response(JSON.stringify(instantIssued.card), {
                    headers: { ...corsHeaders, "Content-Type": "application/json", "Cache-Control": "private, no-store" }
                });
            }

            /* What the checkout asks before it draws its two money rails: can
               this account hand this work on without paying? The answer is a
               role, not a yes, because the button's wording differs for a
               creator and for the publisher. */
            if (path === "/api/gift/eligibility" && request.method === "GET") {
                const eligHeaders = { ...corsHeaders, "Content-Type": "application/json", "Cache-Control": "private, no-store" };
                const eligAuth = request.headers.get("Authorization");
                if (!eligAuth) {
                    return new Response(JSON.stringify({ ok: true, role: "guest", canIssueFree: false }), { headers: eligHeaders });
                }
                const eligUserReq = await fetch(`${SUPABASE_URL}/auth/v1/user`, {
                    headers: { "apikey": SUPABASE_ANON_KEY, "Authorization": eligAuth }
                }).catch(() => null);
                if (!eligUserReq || !eligUserReq.ok) {
                    return new Response(JSON.stringify({ ok: true, role: "guest", canIssueFree: false }), { headers: eligHeaders });
                }
                const eligUser = await eligUserReq.json().catch(() => null);
                if (!eligUser || !eligUser.id) {
                    return new Response(JSON.stringify({ ok: true, role: "guest", canIssueFree: false }), { headers: eligHeaders });
                }

                const eligSlug = enforceLimit(url.searchParams.get("slug"), 200);
                const eligAdmin = await isSiteAdmin(eligUser);
                const eligCreatorName = eligAdmin ? "" : await creatorNameOfUser(env, eligUser);
                let eligRole = eligAdmin ? "admin" : "user";
                if (!eligAdmin && eligCreatorName && eligSlug) {
                    const eligWork = await workCreatorRow(eligSlug);
                    if (creatorRoleOnWork(eligCreatorName, eligWork)) eligRole = "creator";
                }
                return new Response(JSON.stringify({
                    ok: true,
                    role: eligRole,
                    creatorName: eligCreatorName,
                    canIssueFree: eligRole === "admin" || eligRole === "creator"
                }), { headers: eligHeaders });
            }

            /* Editing a code, from the library or the card window. The body
               may carry any of the three editable fields; a missing one keeps
               its old value. Pending is the whole permission, and the PATCH
               itself is guarded by status=eq.pending. */
            if (path === "/api/gift/update" && request.method === "POST") {
                const updateHeaders = { ...corsHeaders, "Content-Type": "application/json" };
                const updateAuth = request.headers.get("Authorization");
                if (!updateAuth) return new Response(JSON.stringify({ ok: false, error: GIFT_TEXTS.signIn }), { status: 401, headers: updateHeaders });
                if (await giftRateLimited("giftupdate", 30)) {
                    return new Response(JSON.stringify({ ok: false, error: GIFT_TEXTS.slow }), { status: 429, headers: updateHeaders });
                }

                const updateUserReq = await fetch(`${SUPABASE_URL}/auth/v1/user`, {
                    headers: { "apikey": SUPABASE_ANON_KEY, "Authorization": updateAuth }
                }).catch(() => null);
                if (!updateUserReq || !updateUserReq.ok) {
                    return new Response(JSON.stringify({ ok: false, error: GIFT_TEXTS.signIn }), { status: 401, headers: updateHeaders });
                }
                const updateUser = await updateUserReq.json().catch(() => null);
                if (!updateUser || !updateUser.id) {
                    return new Response(JSON.stringify({ ok: false, error: GIFT_TEXTS.signIn }), { status: 401, headers: updateHeaders });
                }

                const updateBody = await safeJsonParse(request);
                const updateCode = normaliseGiftCode(updateBody.code);
                const updateGift = updateCode ? await giftByCode(updateCode) : null;
                if (!updateGift) {
                    return new Response(JSON.stringify({ ok: false, error: "not_found", message: GIFT_TEXTS.invalid }), { status: 404, headers: updateHeaders });
                }

                const updateCreatorName = await creatorNameOfUser(env, updateUser);
                if (!canManageGift(updateGift, updateUser, updateCreatorName)) {
                    return new Response(JSON.stringify({
                        ok: false,
                        error: updateGift.status === "pending" ? "forbidden" : "not_pending",
                        message: updateGift.status === "pending"
                            ? "اجازه‌ی ویرایش این کارت هدیه را ندارید."
                            : "این کارت هدیه دیگر در انتظار دریافت نیست و قابل ویرایش نیست."
                    }), { status: updateGift.status === "pending" ? 403 : 409, headers: updateHeaders });
                }

                /* The card's own source says who issued it, and only the issuer
                   reaches this line, so the event is labelled from the row rather
                   than from a second lookup of the caller's privileges. */
                const actor = {
                    role: giftIssuerRole(updateGift),
                    name: updateCreatorName || String(updateGift.sender_name || ""),
                    userId: updateUser.id
                };
                const updateResult = await patchGiftRecord(env, updateGift, {
                    recipientName: updateBody.recipientName,
                    message: updateBody.message === undefined ? updateBody.giftMessage : updateBody.message,
                    cardTheme: updateBody.cardTheme
                }, actor);
                if (!updateResult.ok) {
                    const said = updateResult.error === "recipient_name_required" ? "لطفاً نام گیرنده را وارد کنید."
                        : updateResult.error === "invalid_theme" ? "رنگ انتخاب‌شده معتبر نیست."
                            : updateResult.error === "not_found" ? GIFT_TEXTS.invalid
                                : "این کارت هدیه دیگر در انتظار دریافت نیست و قابل ویرایش نیست.";
                    return new Response(JSON.stringify({ ok: false, error: updateResult.error, message: said }), {
                        status: updateResult.status, headers: updateHeaders
                    });
                }
                return new Response(JSON.stringify({
                    ok: true,
                    gift: {
                        code: updateResult.gift.code,
                        status: updateResult.gift.status,
                        recipientName: updateResult.gift.recipient_name,
                        message: updateResult.gift.message || "",
                        cardTheme: giftThemeOf(updateResult.gift.card_theme),
                        editedAt: updateResult.gift.edited_at || null
                    }
                }), { headers: updateHeaders });
            }

            /* Deleting a card is revoking it. The row stays as the ledger's
               record; migration 34 drops the entitlement when the code had
               already been redeemed. Only the person who issued a pending card
               reaches the end of this handler. */
            if (path === "/api/gift/revoke" && request.method === "POST") {
                const revokeHeaders = { ...corsHeaders, "Content-Type": "application/json" };
                const revokeAuth = request.headers.get("Authorization");
                if (!revokeAuth) return new Response(JSON.stringify({ ok: false, error: GIFT_TEXTS.signIn }), { status: 401, headers: revokeHeaders });
                if (await giftRateLimited("giftrevoke", 30)) {
                    return new Response(JSON.stringify({ ok: false, error: GIFT_TEXTS.slow }), { status: 429, headers: revokeHeaders });
                }

                const revokeUserReq = await fetch(`${SUPABASE_URL}/auth/v1/user`, {
                    headers: { "apikey": SUPABASE_ANON_KEY, "Authorization": revokeAuth }
                }).catch(() => null);
                if (!revokeUserReq || !revokeUserReq.ok) {
                    return new Response(JSON.stringify({ ok: false, error: GIFT_TEXTS.signIn }), { status: 401, headers: revokeHeaders });
                }
                const revokeUser = await revokeUserReq.json().catch(() => null);
                if (!revokeUser || !revokeUser.id) {
                    return new Response(JSON.stringify({ ok: false, error: GIFT_TEXTS.signIn }), { status: 401, headers: revokeHeaders });
                }

                const revokeBody = await safeJsonParse(request);
                const revokeCode = normaliseGiftCode(revokeBody.code);
                const revokeGift = revokeCode ? await giftByCode(revokeCode) : null;
                if (!revokeGift) {
                    return new Response(JSON.stringify({ ok: false, error: "not_found", message: GIFT_TEXTS.invalid }), { status: 404, headers: revokeHeaders });
                }

                const revokeCreatorName = await creatorNameOfUser(env, revokeUser);
                if (!canManageGift(revokeGift, revokeUser, revokeCreatorName)) {
                    return new Response(JSON.stringify({
                        ok: false,
                        error: revokeGift.status === "pending" ? "forbidden" : "not_pending",
                        message: revokeGift.status === "pending"
                            ? "اجازه‌ی حذف این کارت هدیه را ندارید."
                            : "این کارت هدیه دیگر در انتظار دریافت نیست و قابل حذف نیست."
                    }), { status: revokeGift.status === "pending" ? 403 : 409, headers: revokeHeaders });
                }

                const revokeResult = await revokeGiftRecord(env, revokeGift, {
                    role: giftIssuerRole(revokeGift),
                    name: revokeCreatorName || String(revokeGift.sender_name || ""),
                    userId: revokeUser.id
                });
                if (!revokeResult.ok) {
                    return new Response(JSON.stringify({ ok: false, error: revokeResult.error, message: GIFT_TEXTS.invalid }), {
                        status: revokeResult.status, headers: revokeHeaders
                    });
                }
                return new Response(JSON.stringify({ ok: true, code: revokeGift.code, status: "revoked" }), { headers: revokeHeaders });
            }

            if (path === "/api/gift/redeem" && request.method === "POST") {
                const authHeader = request.headers.get("Authorization");
                if (!authHeader) return new Response(JSON.stringify({ ok: false, error: GIFT_TEXTS.signIn }), { status: 401, headers: corsHeaders });

                if (await giftRateLimited("giftredeem", 10)) {
                    return new Response(JSON.stringify({ ok: false, error: GIFT_TEXTS.slow }), { status: 429, headers: { ...corsHeaders, "Content-Type": "application/json" } });
                }

                const redeemUserReq = await fetch(`${SUPABASE_URL}/auth/v1/user`, {
                    headers: { "apikey": SUPABASE_ANON_KEY, "Authorization": authHeader }
                });
                if (!redeemUserReq.ok) return new Response(JSON.stringify({ ok: false, error: GIFT_TEXTS.signIn }), { status: 401, headers: corsHeaders });
                const redeemUser = await redeemUserReq.json();

                const redeemBody = await safeJsonParse(request);
                const askedCode = normaliseGiftCode(redeemBody.code || redeemBody.giftCode);
                if (!askedCode) {
                    return new Response(JSON.stringify({ ok: false, error: GIFT_TEXTS.invalid }), { status: 404, headers: corsHeaders });
                }

                const gift = await giftByCode(askedCode);
                if (!gift) return new Response(JSON.stringify({ ok: false, error: GIFT_TEXTS.invalid }), { status: 404, headers: corsHeaders });

                if (gift.status === "redeemed") {
                    /* The same person tapping twice is not a second spend: the
                       first tap worked, and this one is answered with the door
                       already open rather than with a refusal that reads as
                       "somebody else got your gift". */
                    if (gift.redeemed_by === redeemUser.id) {
                        return new Response(JSON.stringify({ ok: true, alreadyYours: true, slug: gift.content_slug }), { headers: { ...corsHeaders, "Content-Type": "application/json" } });
                    }
                    return new Response(JSON.stringify({ ok: false, status: "redeemed", error: GIFT_TEXTS.used }), { status: 409, headers: corsHeaders });
                }
                if (gift.status !== "pending") {
                    return new Response(JSON.stringify({ ok: false, status: gift.status, error: GIFT_TEXTS.invalid }), { status: 409, headers: corsHeaders });
                }

                const heldReq = await fetch(`${SUPABASE_URL}/rest/v1/entitlements?user_id=eq.${encodeURIComponent(redeemUser.id)}&content_slug=eq.${encodeURIComponent(gift.content_slug)}&access_type=in.(${READING_ACCESS.join(",")})&select=id&limit=1`, {
                    headers: giftSvcHeaders()
                });
                const heldRows = heldReq.ok ? await heldReq.json().catch(() => []) : [];
                if (Array.isArray(heldRows) && heldRows.length) {
                    /* Refused before the code is burned, so nothing is lost: the
                       sender's money is already spent and the code stays valid
                       for a friend who can actually use it. */
                    return new Response(JSON.stringify({ ok: false, error: GIFT_TEXTS.owned }), { status: 409, headers: corsHeaders });
                }

                /* The claim and the check above are two statements, so two
                   readers typing the same code at once can both pass the gate.
                   The filter here is what closes that: status is matched in the
                   database, and the row is only handed back if this request was
                   the one that moved it. Whoever loses gets an empty array and a
                   polite 409.

                   A sender who wrote no name still gave a real gift, and the
                   person opening it is the one whose name belongs on the row. It
                   is read from profiles -- never from the browser -- and only
                   when the row is blank, so a name a friend chose is never
                   overwritten by the account that spent the code. */
                let claimName = String(gift.recipient_name || "").trim();
                if (!claimName) {
                    const whoReq = await fetch(`${SUPABASE_URL}/rest/v1/profiles?id=eq.${encodeURIComponent(redeemUser.id)}&select=full_name&limit=1`, {
                        headers: giftSvcHeaders()
                    }).catch(() => null);
                    const whoRows = whoReq && whoReq.ok ? await whoReq.json().catch(() => []) : [];
                    claimName = String(Array.isArray(whoRows) && whoRows.length ? whoRows[0].full_name : "").trim();
                }

                const claimBody = { status: "redeemed", redeemed_by: redeemUser.id, redeemed_at: new Date().toISOString() };
                if (claimName) claimBody.recipient_name = enforceLimit(claimName, 60);

                const claimReq = await fetch(`${SUPABASE_URL}/rest/v1/gift_codes?code=eq.${encodeURIComponent(askedCode)}&status=eq.pending`, {
                    method: "PATCH",
                    headers: { ...giftSvcHeaders(), "Prefer": "return=representation" },
                    body: JSON.stringify(claimBody)
                });
                if (!claimReq.ok) {
                    return new Response(JSON.stringify({ ok: false, error: GIFT_TEXTS.systemError }), { status: 500, headers: corsHeaders });
                }
                const claimed = await claimReq.json().catch(() => null);
                if (!Array.isArray(claimed) || !claimed.length) {
                    return new Response(JSON.stringify({ ok: false, status: "redeemed", error: GIFT_TEXTS.used }), { status: 409, headers: corsHeaders });
                }

                const granted = await grantEntitlement(redeemUser.id, gift.content_slug, "gift", gift.order_id || null,
                    { giftCodeId: claimed[0].id, senderName: gift.sender_name });
                if (!granted) {
                    /* The reader holds no door and the code says spent. Put the
                       code back rather than leave a gift that was paid for
                       nowhere: a retry that fails again ends at the billing
                       chat, which is the address the reader is now holding, and
                       the code is still spendable when they or the office get
                       to it. */
                    await fetch(`${SUPABASE_URL}/rest/v1/gift_codes?id=eq.${encodeURIComponent(claimed[0].id)}&redeemed_by=eq.${encodeURIComponent(redeemUser.id)}`, {
                        method: "PATCH",
                        headers: giftSvcHeaders(),
                        body: JSON.stringify({ status: "pending", redeemed_by: null, redeemed_at: null })
                    }).catch(() => { });
                    console.error("(error) gift redeemed but entitlement failed:", gift.code);
                    return new Response(JSON.stringify({ ok: false, error: GIFT_TEXTS.systemError }), { status: 500, headers: corsHeaders });
                }

                const meta = await giftWorkMeta(env, gift.content_slug);
                return new Response(JSON.stringify({
                    ok: true,
                    slug: gift.content_slug,
                    workTitle: meta.title,
                    senderName: gift.sender_name,
                    recipientName: gift.recipient_name,
                    message: gift.message || ""
                }), { headers: { ...corsHeaders, "Content-Type": "application/json" } });
            }

            if (path === "/api/my/gifts" && request.method === "GET") {
                const authHeader = request.headers.get("Authorization");
                if (!authHeader) return new Response(JSON.stringify({ ok: false, error: GIFT_TEXTS.signIn }), { status: 401, headers: corsHeaders });

                /* Deliberately unbraked: this answers only with rows that belong
                   to the token that asked, so it leaks nothing about anybody else,
                   and the library knocks on it on every visit. A minute-long brake
                   here would turn a second page load into an error the reader did
                   nothing to earn. */
                const giftsUserReq = await fetch(`${SUPABASE_URL}/auth/v1/user`, {
                    headers: { "apikey": SUPABASE_ANON_KEY, "Authorization": authHeader }
                });
                if (!giftsUserReq.ok) return new Response(JSON.stringify({ ok: false, error: GIFT_TEXTS.signIn }), { status: 401, headers: corsHeaders });
                const giftsUser = await giftsUserReq.json();

                /* Three lists, because they answer three different questions and
                   only one of them is "what do I hold". `sent` is the sender's
                   receipt -- they paid and want to know whether the friend has
                   read it yet. `received` is what has been unlocked. `waiting` is
                   the reason the address is on the row at all: a gift bought for
                   somebody who has not been told the code yet, found here from
                   their own email so a library can say "somebody sent you a book"
                   before the code ever arrives.

                   An address nobody typed in turns all three into empty arrays;
                   the route still answers, because a library with no gifts is a
                   normal library, not an error. */
                /* The address comes from the token, not the browser, so it is
                   already trusted -- but it goes into a LIKE, where % and _ are
                   wildcards and a comma ends the filter. Anything outside the
                   plain shape is treated as no address at all: the reader simply
                   loses the banner, which costs less than a wrong match on
                   somebody else's gift. */
                const plainEmail = /^[A-Za-z0-9.+-]{1,64}@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$/.test(giftsUser.email || "")
                    ? giftsUser.email : "";

                const [sentRows, receivedRows, waitingRows] = await Promise.all([
                    fetch(`${SUPABASE_URL}/rest/v1/gift_codes?sender_user_id=eq.${encodeURIComponent(giftsUser.id)}&select=${GIFT_FIELDS}&order=created_at.desc`, { headers: giftSvcHeaders() })
                        .then(r => r.ok ? r.json() : []).catch(() => []),
                    fetch(`${SUPABASE_URL}/rest/v1/gift_codes?redeemed_by=eq.${encodeURIComponent(giftsUser.id)}&select=${GIFT_FIELDS}&order=redeemed_at.desc`, { headers: giftSvcHeaders() })
                        .then(r => r.ok ? r.json() : []).catch(() => []),
                    Promise.all([
                        plainEmail
                            ? fetch(`${SUPABASE_URL}/rest/v1/gift_codes?status=eq.pending&recipient_email=ilike.${encodeURIComponent(plainEmail)}&select=${GIFT_FIELDS}&order=created_at.desc`, { headers: giftSvcHeaders() })
                                .then(r => r.ok ? r.json() : []).catch(() => [])
                            : Promise.resolve([]),
                        /* A gift filed under this account's phone waits here too. */
                        giftPhoneOf(giftsUser.phone)
                            ? fetch(`${SUPABASE_URL}/rest/v1/gift_codes?status=eq.pending&recipient_phone=eq.${encodeURIComponent(giftPhoneOf(giftsUser.phone))}&select=${GIFT_FIELDS}&order=created_at.desc`, { headers: giftSvcHeaders() })
                                .then(r => r.ok ? r.json() : []).catch(() => [])
                            : Promise.resolve([])
                    ]).then(([byMail, byPhone]) => {
                        const all = (Array.isArray(byMail) ? byMail : []).concat(Array.isArray(byPhone) ? byPhone : []);
                        const seen = new Set();
                        return all.filter((g) => !seen.has(g.code) && seen.add(g.code));
                    })
                ]);

                const giftsCreatorName = await creatorNameOfUser(env, giftsUser);
                /* A creator may have issued a card from the bot, where there is
                   no website profile to hang sender_user_id on. The name is the
                   provenance on those rows, and it must bring them to the same
                   shelf as the ones issued here, or the creator would have two
                   different answers to "what have I given away?". */
                let sentRowsAll = sentRows;
                if (giftsCreatorName) {
                    const creatorRows = await fetch(`${SUPABASE_URL}/rest/v1/gift_codes?source=eq.creator&sender_name=eq.${encodeURIComponent(giftsCreatorName)}&select=${GIFT_FIELDS}&order=created_at.desc`, { headers: giftSvcHeaders() })
                        .then(r => r.ok ? r.json() : []).catch(() => []);
                    const seen = new Set(sentRows.map((g) => g.code));
                    sentRowsAll = sentRows.concat((Array.isArray(creatorRows) ? creatorRows : [])
                        .filter((g) => !seen.has(g.code)));
                    sentRowsAll.sort((a, b) => String(b.created_at || "").localeCompare(String(a.created_at || "")));
                }
                const shape = (g) => {
                    const gift = {
                        code: g.code,
                        status: g.status,
                        source: g.source || (g.is_publisher_gift ? "admin" : "purchase"),
                        is_publisher_gift: !!g.is_publisher_gift,
                        issuerRole: giftIssuerRole(g),
                        content_slug: g.content_slug,
                        sender_user_id: g.sender_user_id || null,
                        senderName: g.sender_name,
                        recipientName: g.recipient_name,
                        message: g.message || "",
                        cardTheme: giftThemeOf(g.card_theme),
                        created_at: g.created_at,
                        edited_at: g.edited_at || null,
                        redeemed_at: g.redeemed_at || null
                    };
                    return {
                        ...gift,
                        canEdit: canManageGift(gift, giftsUser, giftsCreatorName),
                        canDelete: canManageGift(gift, giftsUser, giftsCreatorName)
                    };
                };

                /* A fourth list, and it is the one the sender actually looks for
                   the morning after: a gift that has been paid for but not yet
                   approved has no row in gift_codes at all, because the code is
                   minted when the office presses تأیید. Without it the shelf
                   shows nothing for a book somebody has already bought for a
                   friend, and the only answer they get is a silent page.

                   The order is the record and the checkout's own KV note is what
                   marks that order a gift -- exactly the two sources the approval
                   path reads, so this cannot invent a gift the office never saw.
                   Only orders still open for payment are asked about, so a row
                   that has been approved, cancelled or left to expire drops out
                   of this list on its own. */
                const pendingOrders = await fetch(`${SUPABASE_URL}/rest/v1/orders?user_id=eq.${encodeURIComponent(giftsUser.id)}&status=in.(created,pending_payment,pending_verification)&select=order_code,status,created_at,order_items!inner(content_slug)&order=created_at.desc&limit=10`, { headers: giftSvcHeaders() })
                    .then(r => r.ok ? r.json() : []).catch(() => []);
                const openGifts = Array.isArray(pendingOrders) ? pendingOrders : [];
                const pending = (await Promise.all(openGifts.map(async (o) => {
                    const intent = await readGiftIntent(env, o.order_code);
                    if (!intent) return null;
                    return {
                        orderCode: o.order_code,
                        status: o.status,
                        content_slug: o.order_items && o.order_items[0] ? o.order_items[0].content_slug : "",
                        senderName: intent.senderName || "",
                        recipientName: intent.recipientName || "",
                        message: intent.giftMessage || "",
                        created_at: o.created_at
                    };
                }))).filter(Boolean);

                const slugs = [...sentRowsAll, ...receivedRows, ...waitingRows]
                    .map(g => g.content_slug).concat(pending.map(p => p.content_slug));
                const titles = {};
                for (const slugOne of [...new Set(slugs.filter(Boolean))]) {
                    const m = await giftWorkMeta(env, slugOne);
                    titles[slugOne] = { workTitle: m.title, workCreator: m.workCreator, workTranslator: m.workTranslator, cover: m.cover };
                }
                const withMeta = (g) => ({ ...shape(g), ...titles[g.content_slug] });
                const withPendingMeta = (p) => ({ ...p, ...titles[p.content_slug] });

                return new Response(JSON.stringify({
                    ok: true,
                    sent: sentRowsAll.map(withMeta),
                    received: receivedRows.map(withMeta),
                    waiting: waitingRows.map(withMeta),
                    pending: pending.map(withPendingMeta)
                }), { headers: { ...corsHeaders, "Content-Type": "application/json" } });
            }

            /* -------------------------------------------------------------------------
               The creators' wallet bot (asb_pub_billing_for_creators_bot).
               A creator registers once -- name exactly as the site spells it,
               then a 16-digit card number -- and from then on the bot keeps
               their ledger: what sold, what each work earned, what is
               withdrawable. A withdrawal request is not paid here; it walks
               over to the billing account (t.me/asb_pub_billing) as a message
               with the amount and the registered card, and the office settles
               it by hand. The bot never holds money and never needs to.
               ------------------------------------------------------------------------- */
            /* -------------------------------------------------------------------------
               Notifications bot: an office-only bot that fans web pushes out.
               /publish     -> the NEXT message goes to "new works" verbatim
               /news        -> the NEXT message goes to the news channel
               /preorder    -> the NEXT message goes to "preorders"
               The message IS the notification, native-app style: its first
               line is the push title, the rest is the body; a bare URL on
               the first line becomes the tap-through link instead. Nothing
               is hardcoded or decorated.
               /subscribers -> who is subscribed, and to which channels
               /cancel      -> drop the waiting state, OR stop a broadcast
               already in flight (whichever is active). /start registers the
               admin chat (first come), everyone else is ignored silently.
               ------------------------------------------------------------------------- */
            if (path === "/webhook/notifications" && request.method === "POST") {
                const notifSecret = request.headers.get("X-Telegram-Bot-Api-Secret-Token");
                if (!env.NOTIFICATIONS_BOT_WEBHOOK_SECRET || notifSecret !== env.NOTIFICATIONS_BOT_WEBHOOK_SECRET) {
                    return new Response("Unauthorized", { status: 403 });
                }
                const update = await safeJsonParse(request);
                const ok = () => new Response("OK", { status: 200 });
                const notifToken = env.NOTIFICATIONS_BOT_TOKEN;
                if (!notifToken) return ok();
                const nSay = (chatId, text) => fetch(`https://api.telegram.org/bot${notifToken}/sendMessage`, {
                    method: "POST", headers: { "Content-Type": "application/json" },
                    body: JSON.stringify({ chat_id: chatId, text })
                }).catch(() => { });

                if (update.message && update.message.chat && update.message.text) {
                    const chat = String(update.message.chat.id);
                    const text = String(update.message.text).trim();
                    const adminKey = "notifications:admin:chat";
                    const pendingKey = `notifications:pending:${chat}`;

                    if (text === "/start") {
                        const mine = await env.ASB_DATA.get(adminKey).catch(() => null);
                        if (!mine) await env.ASB_DATA.put(adminKey, chat).catch(() => { });
                        if (mine === chat || !mine) {
                            await nSay(chat, "🛰 ربات اعلان‌های نشر اسب\n\n/publish — پخش به «آثار تازه»\n/news — پخش به «خبرها»\n/preorder — پخش به «پیش‌خرید»\n\nپیام بعدی شما عیناً اعلان می‌شود: سطر اول تیتر، بقیه متن. لینکی که سطر اول باشد، مقصد لمس اعلان است.\n\n/subscribers — فهرست مشترکان\n/cancel — لغو انتظار پیام یا توقف پخش در جریان");
                        } else {
                            await nSay(chat, "این ربات مخصوص دفتر نشر اسب است.");
                        }
                        return ok();
                    }

                    const adminChat = await env.ASB_DATA.get(adminKey).catch(() => null);
                    if (adminChat !== chat) return ok();

                    const broadcastStub = () => {
                        const id = env.PUSH_BROADCAST_DO.idFromName("push-broadcast");
                        return env.PUSH_BROADCAST_DO.get(id);
                    };

                    const cmdMatch = text.match(/^\/(publish|news|preorder)(?:\s+([\s\S]+))?$/);
                    if (cmdMatch) {
                        const kind = cmdMatch[1] === "publish" ? "new_works" : cmdMatch[1] === "news" ? "news" : "preorder";
                        if (cmdMatch[2] && cmdMatch[2].trim()) {
                            /* One-shot: the text rides ON the command line.
                               Everything after the command is the whole
                               notification -- first line title, rest body. */
                            const payload = cmdMatch[2].trim();
                            const res = await broadcastPush(env, kind, payload, chat).catch((e) => {
                                console.error("notifications broadcast failed:", e);
                                return { failed_start: true };
                            });
                            if (res.queued && res.busy) {
                                await nSay(chat, "⏳ یک پخش دیگر هنوز در جریان است؛ تا پایانش صبر کنید و دوباره بفرستید.");
                            } else if (res.empty) {
                                await nSay(chat, "👥 هنوز کسی اعلان‌ها را فعال نکرده است؛ پیامی برای پخش نیست.");
                            } else if (res.failed_start) {
                                await nSay(chat, "⚠️ پخش آغاز نشد؛ لطفاً کمی بعد دوباره تلاش کنید.");
                            } else if (res.queued) {
                                await nSay(chat, "⏳ پخش آغاز شد.");
                            }
                            return ok();
                        }
                        /* Two-step: the bare command arms the bot, and the
                           NEXT message becomes the notification. */
                        await env.ASB_DATA.put(pendingKey, kind, { expirationTtl: 3600 }).catch(() => { });
                        await nSay(chat, "📨 پیام بعدی‌تان را بنویسید.\n\nسطر اول، تیتر اعلان می‌شود و بقیه‌ی سطرها متن آن — هیچ چیزی به آن اضافه نمی‌شود. اگر سطر اول یک لینک باشد، لمس اعلان به همان لینک می‌رود و سطر بعدی تیتر می‌شود.\n\n⏳ پس از ارسال گزارشش را می‌فرستم.");
                        return ok();
                    }
                    if (text === "/cancel") {
                        /* The original behaviour stands: drop the waiting
                           state and say so. The one addition: when a broadcast
                           job is walking its chunks, this same command flags
                           it off and the alarm stops where it is. */
                        const cancelRes = await broadcastStub().fetch("https://do/cancel", { method: "POST" }).catch(() => null);
                        let cancelState = null;
                        try { cancelState = cancelRes && cancelRes.ok ? await cancelRes.json() : null; } catch (e) { }
                        await env.ASB_DATA.delete(pendingKey).catch(() => { });
                        if (cancelState && cancelState.cancelled) {
                            await nSay(chat, "لغو شد — پخش در جریان هم متوقف می‌شود.");
                        } else {
                            await nSay(chat, "لغو شد.");
                        }
                        return ok();
                    }
                    if (text === "/subscribers") {
                        const svcHeaders = { "apikey": env.SUPABASE_SERVICE_KEY, "Authorization": "Bearer " + env.SUPABASE_SERVICE_KEY };
                        const subsRes = await fetch(`${SUPABASE_URL}/rest/v1/push_subscriptions?select=user_id`, { headers: svcHeaders }).catch(() => null);
                        const subRows = subsRes && subsRes.ok ? await subsRes.json().catch(() => null) : null;
                        const users = [...new Set((Array.isArray(subRows) ? subRows : []).map((r) => r.user_id))];
                        if (!users.length) {
                            await nSay(chat, "👥 مشترکان اعلان‌ها\n\nدر حال حاضر هیچ‌کس اعلان‌ها را فعال نکرده است.");
                            return ok();
                        }
                        const namesReq = await fetch(`${SUPABASE_URL}/rest/v1/profiles?id=in.(${users.map(encodeURIComponent).join(",")})&select=id,full_name`, { headers: svcHeaders }).catch(() => null);
                        const nameRows = namesReq && namesReq.ok ? await namesReq.json().catch(() => null) : null;
                        const names = {};
                        for (const r of (Array.isArray(nameRows) ? nameRows : [])) names[r.id] = String(r.full_name || "").trim();
                        const prefsReq = await fetch(`${SUPABASE_URL}/rest/v1/push_prefs?select=user_id,notify_new_works,notify_comments,notify_news,notify_preorder`, { headers: svcHeaders }).catch(() => null);
                        const prefRows = prefsReq && prefsReq.ok ? await prefsReq.json().catch(() => null) : null;
                        const prefs = {};
                        for (const r of (Array.isArray(prefRows) ? prefRows : [])) prefs[r.user_id] = r;
                        const CATS = [["notify_new_works", "آثار تازه"], ["notify_comments", "دیدگاه‌ها"], ["notify_news", "خبرها"], ["notify_preorder", "پیش‌خرید"]];
                        const lines = users.map((uid) => {
                            const p = prefs[uid] || {};
                            const on = CATS.filter(([c]) => p[c] !== false).map(([, label]) => label).join("، ");
                            return `• ${names[uid] || "خواننده‌ی نشر اسب"}: ${on}`;
                        }).sort((a, b) => a.localeCompare(b, "fa"));
                        const shown = lines.slice(0, 30);
                        let report = `👥 مشترکان اعلان‌ها\n\nدر حال حاضر ${faCount(lines.length)} نفر اعلان‌ها را فعال کرده‌اند.\n\n${shown.join("\n")}`;
                        if (lines.length > shown.length) report += `\n… و ${faCount(lines.length - shown.length)} نفر دیگر`;
                        await nSay(chat, report);
                        return ok();
                    }
                    const pending = await env.ASB_DATA.get(pendingKey).catch(() => null);
                    if (pending) {
                        await env.ASB_DATA.delete(pendingKey).catch(() => { });
                        const res = await broadcastPush(env, pending, text, chat).catch((e) => {
                            console.error("notifications broadcast failed:", e);
                            return { failed_start: true };
                        });
                        if (res.queued && res.busy) {
                            await nSay(chat, "⏳ یک پخش دیگر هنوز در جریان است؛ تا پایانش صبر کنید و دوباره بفرستید.");
                        } else if (res.empty) {
                            await nSay(chat, "👥 هنوز کسی اعلان‌ها را فعال نکرده است؛ پیامی برای پخش نیست.");
                        } else if (res.failed_start) {
                            await nSay(chat, "⚠️ پخش آغاز نشد؛ لطفاً کمی بعد دوباره تلاش کنید.");
                        } else if (res.queued) {
                            await nSay(chat, "⏳ پخش آغاز شد.");
                        }
                        return ok();
                    }
                }
                return ok();
            }

            if (path === "/webhook/creator" && request.method === "POST") {
                const creatorSecret = request.headers.get("X-Telegram-Bot-Api-Secret-Token");
                if (!env.CREATOR_BOT_WEBHOOK_SECRET || creatorSecret !== env.CREATOR_BOT_WEBHOOK_SECRET) {
                    return new Response("Unauthorized", { status: 403 });
                }
                const update = await safeJsonParse(request);
                const ok = () => new Response("OK", { status: 200 });
                const creatorToken = env.CREATOR_BOT_TOKEN;
                if (!creatorToken) return ok();

                const svc = { "apikey": SUPABASE_SERVICE_KEY, "Authorization": `Bearer ${SUPABASE_SERVICE_KEY}` };
                const faNum = (n) => String(Math.round(Number(n) || 0))
                    .replace(/\B(?=(\d{3})+(?!\d))/g, "٬")
                    .replace(/\d/g, d => "۰۱۲۳۴۵۶۷۸۹"[d]);
                const cSay = (chatId, text, keyboard) => fetch(`https://api.telegram.org/bot${creatorToken}/sendMessage`, {
                    method: "POST", headers: { "Content-Type": "application/json" },
                    body: JSON.stringify(Object.assign({ chat_id: chatId, text, parse_mode: "HTML" }, keyboard ? { reply_markup: keyboard } : {}))
                }).catch(() => { });

                const menuKeyboard = {
                    inline_keyboard: [
                        [{ text: "💼 کیف پول", callback_data: "CW_BAL" }],
                        [{ text: "🎁 کارت‌های هدیه", callback_data: "CWGIFTS" }],
                        [{ text: "📚 آثار فروخته‌شده", callback_data: "CW_SOLD" }],
                        [{ text: "💸 برداشت وجه", callback_data: "CW_WD" }]
                    ]
                };

                const creatorByChat = async (cid) => {
                    const r = await fetch(`${SUPABASE_URL}/rest/v1/creators?telegram_user_id=eq.${encodeURIComponent(String(cid))}&select=full_name,card_number`, { headers: svc }).catch(() => null);
                    const rows = r && r.ok ? await r.json().catch(() => null) : null;
                    return Array.isArray(rows) && rows.length ? rows[0] : null;
                };

                /* The gift wizard keeps its half-finished answers under its own
                   key, apart from the registration state that reuses the same
                   chat. A creator who typed half a gift and then walked away
                   finds the menu again after an hour, not a card nobody asked
                   for. */
                const readGiftState = async (cid) => {
                    try {
                        const value = await env.ASB_DATA.get(`creator:gift:${cid}`, { type: "json" });
                        return value && typeof value === "object" ? value : null;
                    } catch (e) { return null; }
                };
                const writeGiftState = async (cid, value) => {
                    await env.ASB_DATA.put(`creator:gift:${cid}`, JSON.stringify(value),
                        { expirationTtl: 3600 }).catch(() => { });
                };
                const clearGiftState = async (cid) => {
                    await env.ASB_DATA.delete(`creator:gift:${cid}`).catch(() => { });
                };

                /* Only a work whose author or translator field names this
                   creator, and only a work the checkout actually sells. A free
                   page has no gift to mint, and offering it would end in a
                   refusal after the sender had typed a friend's name. */
                const creatorWorks = async (name) => {
                    const [wcReq, premium] = await Promise.all([
                        fetch(`${SUPABASE_URL}/rest/v1/work_creators?select=slug,title,author,translator&order=title.asc`, { headers: svc }).catch(() => null),
                        sbSelect(env, "premium_contents?select=slug").catch(() => [])
                    ]);
                    const wc = wcReq && wcReq.ok ? await wcReq.json().catch(() => null) : null;
                    const paid = new Set((Array.isArray(premium) ? premium : []).map((row) => row.slug));
                    return (Array.isArray(wc) ? wc : [])
                        .filter((work) => paid.has(work.slug) && creatorRoleOnWork(name, work));
                };

                const creatorGifts = async (name) => {
                    const r = await fetch(`${SUPABASE_URL}/rest/v1/gift_codes?source=eq.creator&sender_name=eq.${encodeURIComponent(name)}&select=${GIFT_FIELDS}&order=created_at.desc`, { headers: svc }).catch(() => null);
                    const rows = r && r.ok ? await r.json().catch(() => null) : null;
                    return Array.isArray(rows) ? rows : [];
                };

                const giftMenuKeyboard = {
                    inline_keyboard: [
                        [{ text: "🎁 صدور کارت هدیه", callback_data: "CGNEW" }],
                        [{ text: "بازگشت به منو", callback_data: "CWMENU" }]
                    ]
                };
                const GIFT_PAGE = 5;
                const WORK_PAGE = 8;

                /* Balance = everything the ledger ever credited, minus every
                   withdrawal requested or settled. Requested money is already
                   spoken for -- the office simply has not paid it yet.
                   Two pockets, never one number: the euro rows of the ledger are
                   cents and the domestic ones are toman, and the sum of the two
                   is a figure with no unit -- which this lane then wrote into the
                   withdrawals table as if it had been toman. */
                const walletOf = async (name) => {
                    const royReq = await fetch(`${SUPABASE_URL}/rest/v1/royalty_ledger?payee_name=eq.${encodeURIComponent(name)}&select=creator_amount,currency`, { headers: svc }).catch(() => null);
                    const roy = royReq && royReq.ok ? await royReq.json().catch(() => null) : null;
                    const wdReq = await fetch(`${SUPABASE_URL}/rest/v1/withdrawals?full_name=eq.${encodeURIComponent(name)}&status=in.(requested,settled)&select=amount,currency`, { headers: svc }).catch(() => null);
                    const wd = wdReq && wdReq.ok ? await wdReq.json().catch(() => null) : null;
                    /* A row older than the currency column is a domestic one: the
                       column arrived with the euro orders, and everything before
                       it was card-to-card. */
                    const coinOf = (r) => (r && r.currency === "eur" ? "eur" : "toman");
                    const pocket = (coin) => {
                        const total = (Array.isArray(roy) ? roy : []).filter((r) => coinOf(r) === coin).reduce((s, r) => s + (Number(r.creator_amount) || 0), 0);
                        const taken = (Array.isArray(wd) ? wd : []).filter((r) => coinOf(r) === coin).reduce((s, r) => s + (Number(r.amount) || 0), 0);
                        return { total, taken, balance: total - taken };
                    };
                    return { toman: pocket("toman"), eur: pocket("eur") };
                };

                /* یورو در همین‌جا با یکای خودش خوانده می‌شود: سنت با تومان جمع
                   نمی‌شود و رقم یورو هم نقطه‌ی لاتین نمی‌گیرد. */
                const faEur = (cents) => (cents / 100).toFixed(2)
                    .replace('.', '٫')
                    .replace(/\d/g, d => "۰۱۲۳۴۵۶۷۸۹"[d]);

                /* Every gift message in this bot is answered with the same two
                   lines the website's shelf prints: what state the card is in
                   and who it is for. A card that has left «در انتظار دریافت»
                   loses its buttons here too, not only on the website. */
                const sendCreatorGift = async (cid, gift) => {
                    const meta = await giftWorkMeta(env, gift.content_slug);
                    const keyboard = [];
                    if (gift.status === "pending") {
                        keyboard.push([
                            { text: "✏️ ویرایش", callback_data: `CGE:${gift.code}` },
                            { text: "🗑 حذف", callback_data: `CGD:${gift.code}` }
                        ]);
                    }
                    await cSay(cid, giftBotText(meta, gift),
                        keyboard.length ? { inline_keyboard: keyboard } : undefined);
                };

                const sendCreatorGifts = async (cid, name, offset) => {
                    const all = await creatorGifts(name);
                    if (!all.length) {
                        await cSay(cid, "🎁 هنوز کارت هدیه‌ای صادر نکرده‌اید.\n\nبرای یکی از آثار خودتان می‌توانید کارت هدیه‌ی رایگان بسازید.", giftMenuKeyboard);
                        return;
                    }
                    const start = Math.max(0, Math.min(Number(offset) || 0, Math.floor((all.length - 1) / GIFT_PAGE) * GIFT_PAGE));
                    await cSay(cid, `🎁 <b>کارت‌های هدیه‌ی شما</b>\n\nمجموع: ${faNum(all.length)} کارت`, giftMenuKeyboard);
                    for (const gift of all.slice(start, start + GIFT_PAGE)) {
                        await sendCreatorGift(cid, gift);
                    }
                    const nav = [];
                    if (start > 0) nav.push({ text: "◀️ قبلی", callback_data: `CGL:${Math.max(0, start - GIFT_PAGE)}` });
                    if (start + GIFT_PAGE < all.length) nav.push({ text: "بعدی ▶️", callback_data: `CGL:${start + GIFT_PAGE}` });
                    const rows = nav.length ? [nav] : [];
                    rows.push([{ text: "بازگشت به منو", callback_data: "CWMENU" }]);
                    await cSay(cid, `صفحه‌ی ${faNum(Math.floor(start / GIFT_PAGE) + 1)} از ${faNum(Math.ceil(all.length / GIFT_PAGE))}`, { inline_keyboard: rows });
                };

                const sendCreatorWorkPicker = async (cid, name, page, saved) => {
                    const works = saved && Array.isArray(saved.works) ? saved.works : await creatorWorks(name);
                    if (!works.length) {
                        await cSay(cid, "اثری با نام شما در فهرست آثار فروشی وبگاه پیدا نشد.\n\nاگر نام شما در صفحه‌ی اثری ثبت شده و این‌جا نمی‌بینید، با نشر اسب در تماس باشید.", giftMenuKeyboard);
                        return;
                    }
                    await writeGiftState(cid, { step: "work", works });
                    const start = Math.max(0, Math.min(Number(page) || 0, Math.floor((works.length - 1) / WORK_PAGE) * WORK_PAGE));
                    const rows = works.slice(start, start + WORK_PAGE).map((work, index) => [{
                        text: String(work.title || work.slug).substring(0, 55),
                        callback_data: `CGW:${start + index}`
                    }]);
                    const nav = [];
                    if (start > 0) nav.push({ text: "◀️ قبلی", callback_data: `CGWP:${Math.max(0, start - WORK_PAGE)}` });
                    if (start + WORK_PAGE < works.length) nav.push({ text: "بعدی ▶️", callback_data: `CGWP:${start + WORK_PAGE}` });
                    if (nav.length) rows.push(nav);
                    rows.push([{ text: "انصراف", callback_data: "CWGIFTS" }]);
                    await cSay(cid, "🎁 <b>صدور کارت هدیه</b>\n\nکارت هدیه برای کدام اثر باشد؟", { inline_keyboard: rows });
                };

                const sendCreatorGiftEditor = async (cid, gift) => {
                    const meta = await giftWorkMeta(env, gift.content_slug);
                    await cSay(cid, giftBotText(meta, gift) + "\n\nچه چیزی را ویرایش می‌کنید؟", {
                        inline_keyboard: [
                            [
                                { text: "✏️ نام گیرنده", callback_data: `CGEN:${gift.code}` },
                                { text: "💬 یادداشت", callback_data: `CGEM:${gift.code}` }
                            ],
                            [{ text: "🎨 رنگ کارت", callback_data: `CGEC:${gift.code}` }],
                            [{ text: "بازگشت به فهرست", callback_data: "CGL:0" }]
                        ]
                    });
                };

                /* The one gate every creator action passes: the row belongs to
                   this creator, the code is still waiting, and no other door
                   would let it through either. */
                const creatorGiftFor = async (cid, name, code, action) => {
                    const gift = await giftByCode(code);
                    if (!gift) {
                        await cSay(cid, "این کارت هدیه پیدا نشد.");
                        return null;
                    }
                    if (!canManageGift(gift, { id: null }, name)) {
                        await cSay(cid, action === "edit"
                            ? "این کارت دیگر در انتظار دریافت نیست و ویرایش نمی‌شود."
                            : "این کارت دیگر در انتظار دریافت نیست و حذف نمی‌شود.");
                        return null;
                    }
                    return gift;
                };

                if (update.callback_query) {
                    const q = update.callback_query;
                    const qChat = q.message && q.message.chat ? q.message.chat.id : null;
                    const qData = q.data || "";
                    const cAnswer = (notice) => fetch(`https://api.telegram.org/bot${creatorToken}/answerCallbackQuery`, {
                        method: "POST", headers: { "Content-Type": "application/json" },
                        body: JSON.stringify(Object.assign({ callback_query_id: q.id }, notice ? { text: notice } : {}))
                    }).catch(() => { });
                    const me = qChat != null ? await creatorByChat(qChat) : null;
                    if (!me) { await cSay(qChat, "برای استفاده از ربات، ابتدا با دستور /start ثبت‌نام کنید."); await cAnswer(); return ok(); }

                    if (qData === "CWMENU") {
                        await clearGiftState(qChat);
                        await cSay(qChat, "از دکمه‌های زیر استفاده کنید:", menuKeyboard);
                        await cAnswer(); return ok();
                    }
                    if (qData === "CWGIFTS") {
                        await clearGiftState(qChat);
                        await sendCreatorGifts(qChat, me.full_name, 0);
                        await cAnswer(); return ok();
                    }
                    if (qData.startsWith("CGL:")) {
                        await sendCreatorGifts(qChat, me.full_name, Number(qData.substring(4)));
                        await cAnswer(); return ok();
                    }
                    if (qData === "CGNEW") {
                        await sendCreatorWorkPicker(qChat, me.full_name, 0, null);
                        await cAnswer(); return ok();
                    }
                    if (qData.startsWith("CGWP:")) {
                        const saved = await readGiftState(qChat);
                        await sendCreatorWorkPicker(qChat, me.full_name, Number(qData.substring(5)), saved);
                        await cAnswer(); return ok();
                    }
                    if (qData.startsWith("CGW:")) {
                        const saved = await readGiftState(qChat);
                        const work = saved && Array.isArray(saved.works) ? saved.works[Number(qData.substring(4))] : null;
                        if (!work) {
                            await cSay(qChat, "این فهرست منقضی شده‌است. دوباره از دکمه‌ی «صدور کارت هدیه» شروع کنید.", giftMenuKeyboard);
                            await cAnswer(); return ok();
                        }
                        await writeGiftState(qChat, { step: "name", slug: work.slug, title: work.title || work.slug });
                        await cSay(qChat, `🎁 کارت هدیه برای «${escTg(work.title || work.slug)}»\n\nنام گیرنده را بنویسید.`);
                        await cAnswer(); return ok();
                    }
                    if (qData === "CGSKIP") {
                        const saved = await readGiftState(qChat);
                        if (!saved || saved.step !== "message" || !saved.recipientName) {
                            await cSay(qChat, "این فرم منقضی شده‌است. دوباره از دکمه‌ی «صدور کارت هدیه» شروع کنید.", giftMenuKeyboard);
                            await cAnswer(); return ok();
                        }
                        await writeGiftState(qChat, { ...saved, step: "theme", message: "" });
                        await cSay(qChat, "🎨 رنگ کارت را انتخاب کنید:", giftThemeButtons((key) => `CGT:${key}`));
                        await cAnswer(); return ok();
                    }
                    if (qData.startsWith("CGT:")) {
                        const theme = qData.substring(4);
                        const saved = await readGiftState(qChat);
                        if (!saved || !GIFT_THEMES.includes(theme)) {
                            await cSay(qChat, "این فرم منقضی شده‌است. دوباره از دکمه‌ی «صدور کارت هدیه» شروع کنید.", giftMenuKeyboard);
                            await cAnswer(); return ok();
                        }
                        const actor = { role: "creator", name: me.full_name, userId: null };
                        if (saved.step === "theme") {
                            const issued = await issueAdminGift(env, { creatorName: me.full_name, id: null }, {
                                slug: saved.slug,
                                recipientName: saved.recipientName,
                                giftMessage: saved.message || "",
                                cardTheme: theme,
                                source: "creator"
                            });
                            await clearGiftState(qChat);
                            if (!issued.ok) {
                                await cSay(qChat, issued.error === "not_giftable"
                                    ? "این اثر در فهرست آثار فروشی وبگاه نیست و کارت هدیه برایش صادر نمی‌شود."
                                    : issued.error === "recipient_name_required"
                                        ? "نام گیرنده را بنویسید."
                                        : "صدور کارت هدیه انجام نشد. لطفاً چند دقیقه بعد دوباره تلاش کنید.");
                                await cAnswer(); return ok();
                            }
                            await cSay(qChat,
                                `🎁 <b>کارت هدیه صادر شد.</b>\n\n` +
                                `📚 اثر: <b>${escTg(issued.card.workTitle)}</b>\n` +
                                `🎨 رنگ: ${GIFT_THEME_LABELS[issued.card.cardTheme] || GIFT_THEME_LABELS.night}\n` +
                                `🔑 کد: <code>${escTg(issued.card.giftCode)}</code>\n\n` +
                                `این کد را برای گیرنده بفرستید تا در کتابخانه‌ی خودش ثبت کند.`,
                                {
                                    inline_keyboard: [
                                        [{ text: "🎁 کارت‌های هدیه‌ی من", callback_data: "CWGIFTS" }],
                                        [{ text: "بازگشت به منو", callback_data: "CWMENU" }]
                                    ]
                                });
                            await cAnswer("صادر شد"); return ok();
                        }
                        if (saved.step === "edit-theme") {
                            const gift = await creatorGiftFor(qChat, me.full_name, saved.code, "edit");
                            if (!gift) { await clearGiftState(qChat); await cAnswer(); return ok(); }
                            const updated = await patchGiftRecord(env, gift, { cardTheme: theme }, actor);
                            await clearGiftState(qChat);
                            if (!updated.ok) {
                                await cSay(qChat, updated.status === 409
                                    ? "این کارت دیگر در انتظار دریافت نیست و ویرایش نمی‌شود."
                                    : "ویرایش کارت هدیه انجام نشد.");
                                await cAnswer(); return ok();
                            }
                            const meta = await giftWorkMeta(env, gift.content_slug);
                            await cSay(qChat, "✅ رنگ کارت تغییر کرد.\n\n" + giftBotText(meta, updated.gift),
                                { inline_keyboard: [[{ text: "بازگشت به فهرست", callback_data: "CGL:0" }]] });
                            await cAnswer("ذخیره شد"); return ok();
                        }
                        await cSay(qChat, "این فرم منقضی شده‌است. دوباره تلاش کنید.", giftMenuKeyboard);
                        await cAnswer(); return ok();
                    }
                    if (qData.startsWith("CGE:")) {
                        const gift = await creatorGiftFor(qChat, me.full_name, qData.substring(4), "edit");
                        if (gift) await sendCreatorGiftEditor(qChat, gift);
                        await cAnswer(); return ok();
                    }
                    if (qData.startsWith("CGEN:")) {
                        const gift = await creatorGiftFor(qChat, me.full_name, qData.substring(5), "edit");
                        if (gift) {
                            await writeGiftState(qChat, { step: "edit-name", code: gift.code });
                            await cSay(qChat, "نام تازه‌ی گیرنده را بنویسید.");
                        }
                        await cAnswer(); return ok();
                    }
                    if (qData.startsWith("CGEM:")) {
                        const gift = await creatorGiftFor(qChat, me.full_name, qData.substring(5), "edit");
                        if (gift) {
                            await writeGiftState(qChat, { step: "edit-message", code: gift.code });
                            await cSay(qChat, "یادداشت تازه‌ی کارت را بنویسید.", {
                                inline_keyboard: [[{ text: "پاک‌کردن یادداشت", callback_data: `CGMC:${gift.code}` }]]
                            });
                        }
                        await cAnswer(); return ok();
                    }
                    if (qData.startsWith("CGEC:")) {
                        const gift = await creatorGiftFor(qChat, me.full_name, qData.substring(5), "edit");
                        if (gift) {
                            await writeGiftState(qChat, { step: "edit-theme", code: gift.code });
                            await cSay(qChat, `🎨 رنگ تازه‌ی کارت را انتخاب کنید.\n\nرنگ کنونی: ${GIFT_THEME_LABELS[giftThemeOf(gift.card_theme)]}`,
                                giftThemeButtons((key) => `CGT:${key}`));
                        }
                        await cAnswer(); return ok();
                    }
                    if (qData.startsWith("CGMC:")) {
                        const gift = await creatorGiftFor(qChat, me.full_name, qData.substring(5), "edit");
                        if (gift) {
                            const updated = await patchGiftRecord(env, gift, { message: "" },
                                { role: "creator", name: me.full_name, userId: null });
                            await clearGiftState(qChat);
                            if (updated.ok) {
                                const meta = await giftWorkMeta(env, gift.content_slug);
                                await cSay(qChat, "✅ یادداشت کارت پاک شد.\n\n" + giftBotText(meta, updated.gift),
                                    { inline_keyboard: [[{ text: "بازگشت به فهرست", callback_data: "CGL:0" }]] });
                                await cAnswer("ذخیره شد");
                            } else {
                                await cSay(qChat, updated.status === 409
                                    ? "این کارت دیگر در انتظار دریافت نیست و ویرایش نمی‌شود."
                                    : "ویرایش کارت هدیه انجام نشد.");
                                await cAnswer();
                            }
                        } else await cAnswer();
                        return ok();
                    }
                    if (qData.startsWith("CGD:")) {
                        const gift = await creatorGiftFor(qChat, me.full_name, qData.substring(4), "delete");
                        if (gift) {
                            await cSay(qChat,
                                `آیا از حذف این کارت هدیه مطمئن هستید؟\n\n` +
                                `🎁 <b>${escTg((await giftWorkMeta(env, gift.content_slug)).title)}</b>\n` +
                                `🔑 کد: <code>${escTg(gift.code)}</code>`,
                                {
                                    inline_keyboard: [[
                                        { text: "بله، حذف شود", callback_data: `CGDY:${gift.code}` },
                                        { text: "انصراف", callback_data: "CGL:0" }
                                    ]]
                                });
                        }
                        await cAnswer(); return ok();
                    }
                    if (qData.startsWith("CGDY:")) {
                        const gift = await creatorGiftFor(qChat, me.full_name, qData.substring(5), "delete");
                        if (gift) {
                            const result = await revokeGiftRecord(env, gift,
                                { role: "creator", name: me.full_name, userId: null });
                            await clearGiftState(qChat);
                            await cSay(qChat, result.ok
                                ? "🗑 کارت هدیه حذف شد."
                                : "حذف کارت هدیه انجام نشد. لطفاً دوباره تلاش کنید.",
                                { inline_keyboard: [[{ text: "بازگشت به فهرست", callback_data: "CGL:0" }]] });
                            await cAnswer(result.ok ? "حذف شد" : "");
                        } else await cAnswer();
                        return ok();
                    }

                    if (qData === "CW_BAL") {
                        const w = await walletOf(me.full_name);
                        await cSay(qChat,
                            `💼 <b>کیف پول شما</b>\n\n` +
                            `پدیدآورنده: <b>${escTg(me.full_name)}</b>\n\n` +
                            `💰 <b>تومانی</b>\n` +
                            `مجموع: ${faNum(w.toman.total)}\n` +
                            `تسویه‌شده و در انتظار تسویه: ${faNum(w.toman.taken)}\n` +
                            `موجودی قابل برداشت: <b>${faNum(w.toman.balance)}</b>\n\n` +
                            `🌍 <b>یورویی</b>\n` +
                            `مجموع: ${faEur(w.eur.total)}\n` +
                            `تسویه‌شده و در انتظار تسویه: ${faEur(w.eur.taken)}\n` +
                            `موجودی قابل برداشت: <b>${faEur(w.eur.balance)}</b>`, menuKeyboard);
                        await cAnswer(); return ok();
                    }
                    if (qData === "CW_SOLD") {
                        const r = await fetch(`${SUPABASE_URL}/rest/v1/royalty_ledger?payee_name=eq.${encodeURIComponent(me.full_name)}&select=slug,title,share_percent,creator_amount,currency&order=created_at.desc`, { headers: svc }).catch(() => null);
                        const rows = r && r.ok ? await r.json().catch(() => null) : null;
                        const list = Array.isArray(rows) ? rows : [];
                        if (!list.length) {
                            await cSay(qChat, "📚 هنوز فروشی برای شما ثبت نشده‌است.", menuKeyboard);
                            await cAnswer(); return ok();
                        }
                        const byWork = {};
                        for (const row of list) {
                            const k = row.slug || row.title;
                            if (!byWork[k]) byWork[k] = { title: row.title, count: 0, toman: 0, eur: 0 };
                            byWork[k].count += 1;
                            byWork[k][row.currency === "eur" ? "eur" : "toman"] += Number(row.creator_amount) || 0;
                        }
                        /* یکای هر عدد خودش را می‌آورد و هیچ‌کدام در دیگری نمی‌ریزد:
                           اثری که فقط یورویی فروخته، خط تومانی صفر ندارد. */
                        const coins = (w) => [
                            w.toman ? `${faNum(w.toman)} تومان` : "",
                            w.eur ? `${faEur(w.eur)} یورو` : "",
                        ].filter(Boolean).join(" — ") || `${faNum(0)} تومان`;
                        let msg = `📚 <b>آثار فروخته‌شده‌ی شما</b>\n\n`;
                        let count = 0, sumToman = 0, sumEur = 0;
                        for (const k of Object.keys(byWork)) {
                            const w = byWork[k];
                            count += w.count; sumToman += w.toman; sumEur += w.eur;
                            msg += `«${escTg(w.title || k)}» — ${faNum(w.count)} فروش — مجموع سهم شما: <b>${coins(w)}</b>\n`;
                        }
                        msg += `\n📦 جمع کل: ${faNum(count)} فروش\n` +
                            `مجموع تومانی: <b>${faNum(sumToman)}</b>\n` +
                            `مجموع یورویی: <b>${faEur(sumEur)}</b>`;
                        await cSay(qChat, msg, menuKeyboard);
                        await cAnswer(); return ok();
                    }
                    if (qData === "CW_WD") {
                        const w = await walletOf(me.full_name);
                        /* This lane withdraws toman and nothing else: the money it
                           can move is a card-to-card payout, and a euro pocket has
                           no card to land on. The row says which currency it holds,
                           instead of leaving the office to guess from a number that
                           used to be both of them summed. */
                        if (w.toman.balance <= 0) {
                            await cSay(qChat, w.eur.balance > 0
                                ? "💸 در حال حاضر موجودی قابل برداشتی ندارید.\n\n🌍 این ربات فقط تومان را برداشت می‌کند؛ برای تسویه‌ی یورو با نشر اسب در تماس باشید."
                                : "💸 در حال حاضر موجودی قابل برداشتی ندارید.", menuKeyboard);
                            await cAnswer(); return ok();
                        }
                        const card = String(me.card_number || "").replace(/\D/g, "");
                        await fetch(`${SUPABASE_URL}/rest/v1/withdrawals`, {
                            method: "POST",
                            headers: { ...svc, "Content-Type": "application/json", "Prefer": "return=minimal" },
                            body: JSON.stringify({ full_name: me.full_name, telegram_user_id: String(qChat), amount: w.toman.balance, currency: "toman", card_number: card })
                        }).catch(() => { });
                        const offices = [await env.ASB_DATA.get("buy:chat:main"), await env.ASB_DATA.get("buy:chat:accounting")].filter(Boolean);
                        const officeText = `💸 <b>${escTg(me.full_name)} قصد برداشت دارد.</b>\n\n` +
                            `💰 مبلغ: <b>${faNum(w.toman.balance)} تومان</b>\n` +
                            `💳 شماره‌کارت: <code>${escTg(card)}</code>\n` +
                            `🕐 ${new Date().toLocaleString("fa-IR", { timeZone: "Asia/Tehran" })}`;
                        for (const dest of offices) {
                            await fetch(`https://api.telegram.org/bot${env.BUY_BOT_TOKEN}/sendMessage`, {
                                method: "POST", headers: { "Content-Type": "application/json" },
                                body: JSON.stringify({ chat_id: dest, text: officeText, parse_mode: "HTML" })
                            }).catch(() => { });
                        }
                        await cSay(qChat,
                            `💸 <b>درخواست برداشت شما ثبت شد.</b>\n\n` +
                            `مبلغ: <b>${faNum(w.toman.balance)} تومان</b>\n` +
                            `شماره‌کارت: <code>${escTg(card)}</code>\n\n` +
                            `تسویه از حساب نشر اسب انجام می‌شود و پس از واریز، همین‌جا به شما خبر داده خواهد شد.`, menuKeyboard);
                        await cAnswer(); return ok();
                    }
                    await cAnswer(); return ok();
                }
                if (!update.message || !update.message.text) return ok();
                const chatId = update.message.chat.id;
                const text = update.message.text.trim();
                const stateKey = `creator:reg:${chatId}`;
                const state = await env.ASB_DATA.get(stateKey).catch(() => null);

                if (/^\/start(\s|$)/.test(text)) {
                    const me = await creatorByChat(chatId);
                    if (me) {
                        await clearGiftState(chatId);
                        await cSay(chatId, `دروود، ${escTg(me.full_name)}! 🐎\nاز این‌جا می‌توانید کیف پول، فروش آثار و کارت‌های هدیه‌ی خود را دنبال کنید.`, menuKeyboard);
                        return ok();
                    }
                    await clearGiftState(chatId);
                    await env.ASB_DATA.put(stateKey, "code", { expirationTtl: 3600 }).catch(() => { });
                    await cSay(chatId,
                        `دروود! به ربات پدیدآورندگان نشر اسب خوش آمدید. 🐎\n\n` +
                        `این ربات مخصوص پدیدآورندگان نشر اسب است.\n\n` +
                        `🔑 لطفاً <b>کد دعوت</b> خود را بفرستید.\n` +
                        `اگر کد دعوت ندارید، با نشر اسب در تماس باشید.`);
                    return ok();
                }

                /* The menu carries the same door as a button; the word is here
                   for a creator who is used to typing it. */
                if (!state && /^\/gifts(\s|$)/.test(text)) {
                    const me = await creatorByChat(chatId);
                    if (!me) {
                        await cSay(chatId, "برای استفاده از ربات، ابتدا با دستور /start ثبت‌نام کنید.");
                        return ok();
                    }
                    await clearGiftState(chatId);
                    await sendCreatorGifts(chatId, me.full_name, 0);
                    return ok();
                }

                if (state === "code") {
                    const expected = String(env.CREATOR_INVITE_CODE || "").trim();
                    if (!expected || text !== expected) {
                        await cSay(chatId, `❌ کد دعوت درست نیست.\nاین ربات فقط برای پدیدآورندگان نشر اسب است. برای دریافت کد دعوت با نشر اسب در تماس باشید.\n\nدوباره تلاش کنید یا /start را بزنید.`);
                        return ok();
                    }
                    await env.ASB_DATA.put(stateKey, "name", { expirationTtl: 3600 }).catch(() => { });
                    await cSay(chatId,
                        `✅ کد دعوت پذیرفته شد.\n\nحالا <b>نام و نام خانوادگی</b> خود را بفرستید.\n\n` +
                        `⚠️ لطفاً دقیقاً همان نامی را بنویسید که در وبگاه نشر اسب کنار اثر شما آمده‌است (به‌عنوان نویسنده یا مترجم)؛ در غیر این صورت نتوانیم حساب شما را پیدا کنیم.`);
                    return ok();
                }

                if (state === "name") {
                    const name = enforceLimit(text, 80);
                    const wcReq = await fetch(`${SUPABASE_URL}/rest/v1/work_creators?select=author,translator`, { headers: svc }).catch(() => null);
                    const wc = wcReq && wcReq.ok ? await wcReq.json().catch(() => null) : null;
                    const names = new Set();
                    (Array.isArray(wc) ? wc : []).forEach(r => {
                        if (r.author) names.add(String(r.author).trim());
                        if (r.translator) names.add(String(r.translator).trim());
                    });
                    if (!names.has(name)) {
                        await cSay(chatId, `❌ این نام در فهرست پدیدآورندگان وبگاه پیدا نشد.\nلطفاً دقیقاً همان نامی را بفرستید که کنار اثر شما در وبگاه نشر اسب نوشته شده‌است.`);
                        return ok();
                    }
                    await env.ASB_DATA.put(stateKey, "card:" + name, { expirationTtl: 3600 }).catch(() => { });
                    await cSay(chatId, `✅ نام شما تأیید شد: <b>${escTg(name)}</b>\n\nحالا <b>شماره‌کارت بانکی</b> خود را بفرستید (۱۶ رقم؛ می‌توانید با فاصله بنویسید).`);
                    return ok();
                }

                if (state && state.startsWith("card:")) {
                    const name = state.substring(5);
                    const digits = text
                        .replace(/[۰-۹]/g, d => String("۰۱۲۳۴۵۶۷۸۹".indexOf(d)))
                        .replace(/[٠-٩]/g, d => String("٠١٢٣٤٥٦٧٨٩".indexOf(d)))
                        .replace(/\D/g, "");
                    if (digits.length !== 16) {
                        await cSay(chatId, "❌ شماره‌کارت باید ۱۶ رقم باشد. لطفاً دوباره بفرستید.");
                        return ok();
                    }
                    const spaced = digits.replace(/(\d{4})(?=\d)/g, "$1 ");
                    await fetch(`${SUPABASE_URL}/rest/v1/creators?on_conflict=full_name`, {
                        method: "POST",
                        headers: { ...svc, "Content-Type": "application/json", "Prefer": "resolution=merge-duplicates" },
                        body: JSON.stringify({ full_name: name, telegram_user_id: String(chatId), card_number: spaced })
                    }).catch(() => { });
                    await env.ASB_DATA.delete(stateKey).catch(() => { });
                    await cSay(chatId,
                        `🎉 <b>ثبت‌نام شما کامل شد.</b>\n\n` +
                        `👤 نام: <b>${escTg(name)}</b>\n💳 کارت: <code>${escTg(spaced)}</code>\n\n` +
                        `از این پس هر فروش آثار شما این‌جا ثبت می‌شود.`, menuKeyboard);
                    return ok();
                }

                /* The wizard's typed answers. A gift half-typed is not a
                   registration step, so it lives in its own state and is read
                   only once the registration lane has passed it by. */
                const giftState = state ? null : await readGiftState(chatId);
                if (giftState && giftState.step === "name") {
                    const recipientName = enforceLimit(text, 60).trim();
                    if (!recipientName) {
                        await cSay(chatId, "نام گیرنده نمی‌تواند خالی باشد. دوباره بنویسید.");
                        return ok();
                    }
                    await writeGiftState(chatId, { ...giftState, step: "message", recipientName });
                    await cSay(chatId,
                        "حالا اگر یادداشتی برای کارت دارید بنویسید؛ یا دکمه‌ی «بدون یادداشت» را بزنید.",
                        { inline_keyboard: [[{ text: "بدون یادداشت", callback_data: "CGSKIP" }]] });
                    return ok();
                }
                if (giftState && giftState.step === "message") {
                    const message = enforceLimit(text, 300);
                    await writeGiftState(chatId, { ...giftState, step: "theme", message });
                    await cSay(chatId, "🎨 رنگ کارت را انتخاب کنید:", giftThemeButtons((key) => `CGT:${key}`));
                    return ok();
                }
                if (giftState && (giftState.step === "edit-name" || giftState.step === "edit-message")) {
                    const me = await creatorByChat(chatId);
                    if (!me) {
                        await clearGiftState(chatId);
                        await cSay(chatId, "برای استفاده از ربات، ابتدا با دستور /start ثبت‌نام کنید.");
                        return ok();
                    }
                    const gift = await creatorGiftFor(chatId, me.full_name, giftState.code, "edit");
                    if (!gift) { await clearGiftState(chatId); return ok(); }
                    const isName = giftState.step === "edit-name";
                    let value = enforceLimit(text, isName ? 60 : 300);
                    if (isName && !value.trim()) {
                        await cSay(chatId, "نام گیرنده نمی‌تواند خالی باشد. دوباره بنویسید.");
                        return ok();
                    }
                    value = isName ? value.trim() : value;
                    const updated = await patchGiftRecord(env, gift,
                        isName ? { recipientName: value } : { message: value },
                        { role: "creator", name: me.full_name, userId: null });
                    await clearGiftState(chatId);
                    if (!updated.ok) {
                        await cSay(chatId, updated.status === 409
                            ? "این کارت دیگر در انتظار دریافت نیست و ویرایش نمی‌شود."
                            : "ویرایش کارت هدیه انجام نشد. لطفاً دوباره تلاش کنید.");
                        return ok();
                    }
                    const meta = await giftWorkMeta(env, gift.content_slug);
                    await cSay(chatId, "✅ کارت هدیه ویرایش شد.\n\n" + giftBotText(meta, updated.gift),
                        { inline_keyboard: [[{ text: "بازگشت به فهرست", callback_data: "CGL:0" }]] });
                    return ok();
                }

                /* Anything else from a registered creator re-opens the menu;
                   from a stranger, the same /start invitation. */
                const known = await creatorByChat(chatId);
                if (known) await cSay(chatId, "از دکمه‌های زیر استفاده کنید:", menuKeyboard);
                else await cSay(chatId, "برای شروع، دستور /start را بفرستید.");
                return ok();
            }

            if (path === "/webhook/billing" && request.method === "POST") {
                const billingSecret = request.headers.get("X-Telegram-Bot-Api-Secret-Token");
                if (!env.BUY_BOT_WEBHOOK_SECRET || billingSecret !== env.BUY_BOT_WEBHOOK_SECRET) {
                    return new Response("Unauthorized", { status: 403 });
                }

                const update = await safeJsonParse(request);
                const ok = () => new Response("OK", { status: 200 });
                const buyBotToken = env.BUY_BOT_TOKEN;
                const faNum = (n) => String(Math.round(Number(n) || 0))
                    .replace(/\B(?=(\d{3})+(?!\d))/g, "٬")
                    .replace(/\d/g, d => "۰۱۲۳۴۵۶۷۸۹"[d]);

                const say = (chatId, text) => fetch(`https://api.telegram.org/bot${buyBotToken}/sendMessage`, {
                    method: "POST", headers: { "Content-Type": "application/json" },
                    body: JSON.stringify({ chat_id: chatId, text, parse_mode: "HTML" })
                }).catch(() => { });
                const sayKb = (chatId, text, keyboard) => fetch(`https://api.telegram.org/bot${buyBotToken}/sendMessage`, {
                    method: "POST", headers: { "Content-Type": "application/json" },
                    body: JSON.stringify(Object.assign({ chat_id: chatId, text, parse_mode: "HTML" }, keyboard ? { reply_markup: keyboard } : {}))
                }).catch(() => { });

                const orderById = async (id) => findOrder(env, `id=eq.${encodeURIComponent(id)}`);
                const orderByCode = async (code) => findOrder(env, `order_code=eq.${encodeURIComponent(code)}`);
                const emailOf = async (userId) => {
                    try {
                        const res = await fetch(`${SUPABASE_URL}/auth/v1/admin/users/${userId}`, {
                            headers: { "apikey": SUPABASE_SERVICE_KEY, "Authorization": `Bearer ${SUPABASE_SERVICE_KEY}` }
                        });
                        if (!res.ok) return "";
                        const u = await res.json();
                        return (u && u.email) ? String(u.email) : "";
                    } catch (e) { return ""; }
                };
                const titleOf = async (slug) => {
                    try {
                        const res = await fetch(booksJsonUrl());
                        if (!res.ok) return slug;
                        const books = await res.json();
                        const b = Array.isArray(books) ? books.find(x => x.slug === slug) : null;
                        return b ? b.title : slug;
                    } catch (e) { return slug; }
                };

                /* The switch that moves the automatic gateway. It answers only
                   in the two office chats (or the owner's own account), so a
                   stranger who found the bot cannot open or close the money.
                   The reply is a marked placeholder, not new reader copy. */
                if (update.message && update.message.text && /^\/gateway(@\w+)?\s+(off|admins|all)\s*$/i.test(update.message.text.trim())) {
                    const chatId = String(update.message.chat.id);
                    const offices = [
                        await env.ASB_DATA.get("buy:chat:main").catch(() => null),
                        await env.ASB_DATA.get("buy:chat:accounting").catch(() => null),
                        await env.ASB_DATA.get("buy:owner").catch(() => null)
                    ].filter(Boolean).map(String);
                    if (!offices.includes(chatId)) {
                        await say(chatId, "[BITPAY] this command belongs to the office chats.");
                        return ok();
                    }
                    const mode = update.message.text.trim().split(/\s+/)[1].toLowerCase();
                    await env.ASB_DATA.put("pay:gateway:bitpay", mode);
                    await say(chatId, `[BITPAY] gateway: ${mode}`);
                    return ok();
                }

                /* A wrong password used to be answered with silence, so the only
                   way to tell a typo from a success was to make a purchase and
                   see whether the receipt arrived. It says so now. The password
                   itself is never echoed back.
                   The old test also demanded a trailing space after /setup, and
                   anything in the role slot that was not "accounting" became
                   "main" without a word, so a mistyped role registered the wrong
                   chat quietly. */
                if (update.message && update.message.text && update.message.text.trim().startsWith("/setup")) {
                    const chatId = update.message.chat.id;
                    const senderId = update.message.from ? String(update.message.from.id) : "";
                    const parts = update.message.text.trim().split(/\s+/);
                    if (parts.length < 3) {
                        await say(chatId, "برای ثبت این چت بنویسید:\n<code>/setup رمز main</code>\nیا\n<code>/setup رمز accounting</code>");
                        return ok();
                    }
                    /* Its own password, not the webhook one. The webhook secret
                       travels in a header and nobody ever sees it; this one is typed
                       into a chat and stays in that history for ever. While they were
                       the same string, anyone who scrolled back far enough could read
                       it and then speak to /webhook/billing as if they were Telegram.
                       SETUP_SECRET is the new one. The old secret is still accepted
                       so that setting SETUP_SECRET is not a flag day -- but once you
                       have set it, change BUY_BOT_WEBHOOK_SECRET too and the string
                       in the chat history stops being worth anything. */
                    const setupPassword = env.SETUP_SECRET || env.BUY_BOT_WEBHOOK_SECRET;
                    if (parts[1] !== setupPassword) {
                        await say(chatId, "رمز درست نیست. دوباره نگاه کنید و بی‌کم‌وکاست بنویسید. نقطه یا فاصله‌ی اضافه هم رمز را خراب می‌کند.");
                        return ok();
                    }

                    /* The password alone used to be the whole door, and that
                       password is typed into a chat message in plain sight and
                       is the same string the webhook header uses. Anyone who
                       ever saw it could point the office chat at themselves and
                       start receiving every receipt, with the buyer's name and
                       email on it.
                       So the password now proves the command, and the sender
                       proves the person. The first account to register a chat
                       becomes the owner and is written down; after that only
                       that account may move anything. Setting OWNER_TG_USER_ID
                       pins it explicitly and overrides what was learned. */
                    const pinnedOwner = env.OWNER_TG_USER_ID ? String(env.OWNER_TG_USER_ID) : "";
                    const learnedOwner = await env.ASB_DATA.get("buy:owner");
                    const owner = pinnedOwner || learnedOwner || "";
                    if (owner && senderId !== owner) {
                        await say(chatId, "این دستور فقط از حساب صاحب نشر پذیرفته می‌شود.");
                        return ok();
                    }

                    if (parts[2] !== "main" && parts[2] !== "accounting") {
                        await say(chatId, "بعد از رمز باید یکی از این دو را بنویسید: <code>main</code> برای حساب اصلی یا <code>accounting</code> برای پشتیبانی نشر اسب.");
                        return ok();
                    }
                    const role = parts[2];
                    if (!owner && senderId) await env.ASB_DATA.put("buy:owner", senderId);
                    await env.ASB_DATA.put(`buy:chat:${role}`, String(chatId));
                    /* Whoever just registered one chat is told plainly whether
                       the other is still missing, so a half finished setup is
                       visible now instead of being discovered by a lost receipt. */
                    const other = role === "main" ? "accounting" : "main";
                    const otherChat = await env.ASB_DATA.get(`buy:chat:${other}`);
                    const otherName = other === "main" ? "حساب اصلی" : "پشتیبانی نشر اسب";
                    const ownerNote = (!owner && senderId)
                        ? `\n\nاز این پس تنها همین حساب می‌تواند گفت‌وگوها را جابه‌جا کند. شناسه‌ی عددی شما <code>${senderId}</code> است؛ برای امنیت بیشتر می‌توانید این شناسه را در کلادفلر به‌عنوان <code>OWNER_TG_USER_ID</code> تنظیم کنید.`
                        : "";
                    await say(chatId,
                        (role === "main" ? "✅ این گفت‌وگو به‌عنوان <b>حساب اصلی</b> ثبت شد." : "✅ این گفت‌وگو به‌عنوان <b>پشتیبانی نشر اسب</b> ثبت شد.") + ownerNote +
                        (otherChat
                            ? "\n\nاکنون هر دو حساب ثبت شده‌اند و رسیدها برای هر دو ارسال خواهند شد."
                            : `\n\nهنوز <b>${otherName}</b> ثبت نشده‌است. رسیدها فعلاً فقط به همین گفت‌وگو ارسال می‌شوند. برای دریافت نسخه‌ی دوم رسیدها، همین دستور را با نقش <code>${other}</code> در حساب دیگر وارد کنید.`));
                    return ok();
                }

                /* A way to ask the bot what it knows, without changing anything. */
                if (update.message && update.message.text && update.message.text.trim() === "/status") {
                    const mainChat = await env.ASB_DATA.get("buy:chat:main");
                    const accChat = await env.ASB_DATA.get("buy:chat:accounting");
                    const here = String(update.message.chat.id);
                    const mark = (v) => v ? (String(v) === here ? "✅ ثبت شده (همین گفت‌وگو)" : "✅ ثبت شده") : "❌ ثبت نشده";
                    await say(update.message.chat.id,
                        `<b>وضعیت ربات</b>\n\nحساب اصلی: ${mark(mainChat)}\nپشتیبانی نشر اسب: ${mark(accChat)}\n\n` +
                        (mainChat && accChat
                            ? "همه‌چیز آماده است. رسیدها برای هر دو حساب ارسال می‌شوند."
                            : (mainChat || accChat
                                ? "رسیدها فعلاً فقط به حسابی که ثبت شده ارسال می‌شوند. لطفاً حساب دوم را نیز ثبت کنید."
                                : "هیچ حسابی ثبت نشده است و رسیدها دریافت نخواهند شد.")));
                    return ok();
                }
                /* Approving by hand, from the same bot that carried the receipt.
                   It used to live in the other bot, which meant looking at a
                   receipt in one place and typing the command in another. The
                   ✅ button under each receipt does the same thing; this is for
                   the times there is no button -- a receipt sent before the chat
                   was registered, or a buyer who paid and never opened Telegram.

                   Only in a chat this bot has been told about. Anywhere else it
                   is silent, exactly as /setup is, because a tracking code is
                   guessable and must never be a key on its own. */
                if (update.message && update.message.text && update.message.text.trim().startsWith("/approve")) {
                    const chatId = update.message.chat.id;
                    const here = String(chatId);
                    const mainChat = await env.ASB_DATA.get("buy:chat:main");
                    const accChat = await env.ASB_DATA.get("buy:chat:accounting");
                    if (here !== String(mainChat || "") && here !== String(accChat || "")) return ok();

                    const code = (update.message.text.trim().split(/\s+/)[1] || "").trim();
                    if (!code.startsWith("BUY-")) {
                        await say(chatId, "بنویسید:\n<code>/approve BUY-…</code>");
                        return ok();
                    }

                    const order = await orderByCode(code);
                    const res = await approveOrder(env, order);
                    await say(chatId, res.reply);
                    return ok();
                }

                if (update.message && update.message.text && /^\/start(\s|$)/.test(update.message.text)) {
                    const chatId = update.message.chat.id;
                    const param = update.message.text.trim().split(/\s+/)[1] || "";
                    if (param.startsWith("BUY-")) {
                        const code = enforceLimit(param.substring(4), 120);
                        const order = await orderByCode(code);
                        if (!order) {
                            await say(chatId, "سفارشی با این مشخصات پیدا نشد. لطفاً کد را از پنجره‌ی پرداخت در وبگاه بردارید.");
                            return ok();
                        }
                        if (order.status === "completed") {
                            await say(chatId, "این سفارش قبلاً تأیید شده و قفل اثر باز شده‌است. لطفاً به صفحه‌ی اثر در وبگاه بازگردید و صفحه را تازه کنید.");
                            return ok();
                        }
                        if (["failed", "cancelled", "expired"].includes(order.status)) {
                            await say(chatId, "مهلت این سفارش به پایان رسیده یا لغو شده‌است. لطفاً به صفحه‌ی اثر بازگردید و فرایند خرید را دوباره آغاز کنید.");
                            return ok();
                        }
                        const slug = order.order_items && order.order_items[0] ? order.order_items[0].content_slug : "";
                        const title = await titleOf(slug);
                        /* A tracking code was treated here as though it were a
                           password. It is not: it travels in a link, it is on
                           screen in the buy window, and it sits in browser
                           history. Whoever opened this second used to take the
                           order over -- they saw the buyer's email and the
                           "your payment was approved" message went to them
                           instead of the person who had paid.
                           The first chat to open an order keeps it. A second
                           one is turned away rather than served. */
                        const boundChat = await env.ASB_DATA.get(`buy:buyer:${code}`);
                        if (boundChat && String(boundChat) !== String(chatId)) {
                            await say(chatId,
                                "⚠️ <b>این سفارش به یکی دیگر از حساب‌های تلگرام شما متصل است.</b>\n\n" +
                                "کافی است تصویر یا متن رسید را از همان حساب ارسال کنید. اگر ترجیح می‌دهید با همین حساب تلگرامی‌تان پیش بروید، به صفحه‌ی اثر در وبگاه بازگردید و دوباره روی دکمه‌ی «پرداخت» بزنید تا به این‌جا وصل شود."
                            );
                            return ok();
                        }
                        await env.ASB_DATA.put(`buy:pending:${chatId}`, code, { expirationTtl: 86400 });
                        await env.ASB_DATA.put(`buy:buyer:${code}`, String(chatId), { expirationTtl: 86400 });
                        const buyerName = await env.ASB_DATA.get(`buy:name:${code}`).catch(() => null);
                        await say(chatId,
                            `🧾 <b>اطلاعات سفارش</b>\n\n` +
                            `📚 اثر: <b>${escTg(title)}</b>\n` +
                            `💰 مبلغ: <b>${faNum(order.total_amount)} تومان</b>\n` +
                            (buyerName ? `👤 واریزکننده: <b>${escTg(buyerName)}</b>\n` : "") +
                            `🔑 کد پیگیری: <code>${escTg(code)}</code>\n\n` +
                            `لطفاً تصویر یا متن رسید واریز را در همین گفت‌وگو ارسال کنید.\n\n` +
                            `⏱ بررسی رسیدها همه‌روزه از ساعت ۹ تا ۲۲ انجام می‌شود. نیازی نیست در ربات منتظر بمانید؛ به‌محض تأیید، قفل اثر باز می‌شود و همین‌جا به شما خبر می‌دهیم.`
                        );
                        return ok();
                    }
                    await say(update.message.chat.id,
                        "درود! به ربات پرداخت نشر اسب خوش آمدید. 🐎\n\n" +
                        "اگر در وبگاه سفارشی ثبت کرده‌اید، از صفحه‌ی همان اثر با دکمه‌ی «ارسال رسید در تلگرام» این‌جا بیایید تا سفارش‌تان شناخته شود.\n\n" +
                        "🌐 <a href=\"https://www.asbpub.ir\">ورود به وبگاه نشر اسب</a>");
                    /* The office sees who came in -- useful when a reader opens
                       the bot but never gets as far as sending a receipt. */
                    const officeChats = [await env.ASB_DATA.get("buy:chat:main"), await env.ASB_DATA.get("buy:chat:accounting")].filter(Boolean);
                    if (officeChats.length) {
                        const fromUser = update.message.from || {};
                        const who = [fromUser.first_name, fromUser.last_name].filter(Boolean).join(" ");
                        const handle = fromUser.username ? ` (@${fromUser.username})` : "";
                        for (const dest of officeChats) {
                            await say(dest, `👤 خواننده‌ای وارد ربات شد: <b>${escTg(who)}${escTg(handle)}</b>`);
                        }
                    }
                    return ok();
                }

                /* A receipt arrives as a picture most of the time, but some banks
                   answer with a text message and nothing else, and a buyer with
                   no screenshot was left with no way through. Both are accepted
                   now: a picture is forwarded as a picture, a text is passed on
                   as text, and either one carries the same details and the same
                   two buttons to the office. */
                const receiptPhoto = update.message && update.message.photo;
                const receiptText = update.message && update.message.text
                    && !update.message.text.trim().startsWith("/")
                    && !update.message.reply_to_message;
                if (receiptPhoto || receiptText) {
                    const chatId = update.message.chat.id;
                    const code = await env.ASB_DATA.get(`buy:pending:${chatId}`);
                    if (!code) {
                        await say(chatId, "سفارش فعالی برای این گفت‌وگو پیدا نشد.\n\nبرای شروع در صفحه‌ی اثر در وبگاه دکمه‌ی «پرداخت» و سپس «ارسال رسید در تلگرام» را انتخاب کنید تا سفارش به این‌جا متصل شود.");
                        return ok();
                    }
                    const order = await orderByCode(code);
                    if (!order || ["failed", "cancelled", "expired", "completed"].includes(order.status)) {
                        await say(chatId, "این سفارش دیگر در وضعیت انتظار نیست. لطفاً از صفحه‌ی اثر در وبگاه درخواست خرید تازه‌ای ثبت کنید.");
                        return ok();
                    }
                    /* One registered chat is enough. This used to demand both,
                       and because /setup answered a wrong password with silence
                       nobody knew one of them had never registered: every
                       receipt was turned away and the buyer was told to try
                       again later, for ever. The receipt now goes wherever it
                       can go, and only a bot with no office chat at all
                       refuses it. */
                    const mainChat = await env.ASB_DATA.get("buy:chat:main");
                    const accChat = await env.ASB_DATA.get("buy:chat:accounting");
                    const offices = [mainChat, accChat].filter(Boolean);
                    if (!offices.length) {
                        await say(chatId, "دریافت رسید موقتاً با اختلال روبه‌رو شده است. لطفاً چند دقیقه بعد دوباره ارسال کنید؛ یا تصویر رسید و کد پیگیری‌تان را به <a href=\"https://t.me/asb_pub_contact\">پیام‌گیر تلگرام نشر اسب</a> بفرستید.");
                        return ok();
                    }
                    const slug = order.order_items && order.order_items[0] ? order.order_items[0].content_slug : "";
                    const title = await titleOf(slug);
                    const email = await emailOf(order.user_id);
                    const buyerName = await env.ASB_DATA.get(`buy:name:${order.order_code}`).catch(() => null);
                    /* Which bank the money came from tells us nothing we act on,
                       so it is not asked for and not shown.
                       The clock is stamped in Tehran. A worker runs on UTC, so
                       without the zone every receipt was marked three and a half
                       hours before it arrived. Time and date are two lines,
                       never one squeezed together. */
                    const clockOf = (t) => {
                        try { return new Date(t).toLocaleTimeString("fa-IR", { timeZone: "Asia/Tehran", hour12: false }); } catch (e) { return "—"; }
                    };
                    const dayOf = (t) => {
                        try { return new Date(t).toLocaleDateString("fa-IR", { timeZone: "Asia/Tehran" }); } catch (e) { return "—"; }
                    };
                    const caption =
                        `🧾 <b>رسید تازه</b>\n\n` +
                        `📚 اثر: <b>${escTg(title)}</b>\n` +
                        `💰 مبلغ: <b>${faNum(order.total_amount)} تومان</b>\n` +
                        (buyerName ? `👤 خریدار: <b>${escTg(buyerName)}</b>\n` : "") +
                        (email ? `📧 ایمیل: <code>${escTg(email)}</code>\n` : "") +
                        `🔑 کد: <code>${escTg(order.order_code)}</code>\n` +
                        `ساعت: ${clockOf(new Date())}\n` +
                        `تاریخ: ${dayOf(new Date())}`;
                    const keyboard = {
                        inline_keyboard: [[
                            { text: "✅ تأیید", callback_data: `BA_${order.id}` },
                            { text: "❌ رد", callback_data: `BR_${order.id}` }
                        ]]
                    };
                    for (const dest of offices) {
                        if (String(dest) === String(chatId)) continue;
                        if (receiptPhoto) {
                            await fetch(`https://api.telegram.org/bot${buyBotToken}/copyMessage`, {
                                method: "POST", headers: { "Content-Type": "application/json" },
                                body: JSON.stringify({ chat_id: dest, from_chat_id: chatId, message_id: update.message.message_id, caption, parse_mode: "HTML", reply_markup: keyboard })
                            }).catch(() => { });
                        } else {
                            await fetch(`https://api.telegram.org/bot${buyBotToken}/sendMessage`, {
                                method: "POST", headers: { "Content-Type": "application/json" },
                                body: JSON.stringify({ chat_id: dest, text: caption + `\n\n📝 <b>متن رسید</b>\n${escTg(enforceLimit(update.message.text, 900))}`, parse_mode: "HTML", reply_markup: keyboard })
                            }).catch(() => { });
                        }
                    }
                    await say(chatId,
                        "✅ <b>رسید شما دریافت شد و در صف بررسی قرار گرفت.</b>\n\n" +
                        "⏱ بررسی رسیدها همه‌روزه از ساعت ۹ تا ۲۲ انجام می‌شود. نیازی نیست در ربات منتظر بمانید؛ به‌محض تأیید، قفل اثر باز می‌شود و همین‌جا به شما خبر می‌دهیم."
                    );
                    return ok();
                }

                if (update.callback_query) {
                    const cq = update.callback_query;
                    const data = cq.data || "";
                    const chatId = cq.message && cq.message.chat ? cq.message.chat.id : null;
                    if (!chatId) return ok();
                    const mainChat = await env.ASB_DATA.get("buy:chat:main");
                    const accChat = await env.ASB_DATA.get("buy:chat:accounting");
                    const here = String(chatId);
                    const inOffice = here === String(mainChat) || here === String(accChat);
                    if (!inOffice) return ok();

                    const answer = (text) => fetch(`https://api.telegram.org/bot${buyBotToken}/answerCallbackQuery`, {
                        method: "POST", headers: { "Content-Type": "application/json" },
                        body: JSON.stringify(Object.assign({ callback_query_id: cq.id }, text ? { text } : {}))
                    }).catch(() => { });

                    /* PI_/PR_ are the same two buttons on the intent message
                       the office receives the moment an order is created --
                       before any receipt exists. Same wiring, same outcomes. */
                    if (data.startsWith("BA_") || data.startsWith("BR_") || data.startsWith("PI_") || data.startsWith("PR_")) {
                        const approve = data.startsWith("BA_") || data.startsWith("PI_");
                        const orderId = enforceLimit(data.substring(3), 64);
                        const order = await orderById(orderId);
                        if (!order) { await answer(APPROVE_TEXTS.notFound); return ok(); }

                        if (approve) {
                            const res = await approveOrder(env, order);
                            await answer(res.key === "done" ? "تأیید شد ✅"
                                : res.key === "already" ? "قبلاً تأیید شده ✅"
                                    : res.key === "giftDone" ? "کد هدیه صادر شد 🎁"
                                        : res.key === "giftAlready" ? "کد هدیه از قبل صادر شده 🎁"
                                            : res.key === "notFound" ? APPROVE_TEXTS.notFound
                                                : "انجام نشد");
                            await say(chatId, res.reply);
                            return ok();
                        }

                        if (["failed", "cancelled", "expired", "completed"].includes(order.status)) {
                            await answer("این سفارش قبلاً بسته شده است.");
                            return ok();
                        }
                        await fetch(`${SUPABASE_URL}/rest/v1/orders?id=eq.${encodeURIComponent(order.id)}&status=in.(created,pending_payment,pending_verification)`, {
                            method: "PATCH",
                            headers: {
                                "apikey": SUPABASE_SERVICE_KEY,
                                "Authorization": `Bearer ${SUPABASE_SERVICE_KEY}`,
                                "Content-Type": "application/json",
                                "Prefer": "return=minimal"
                            },
                            body: JSON.stringify({ status: "cancelled", updated_at: new Date().toISOString() })
                        });
                        await answer("رد شد.");
                        const buyerChat = await env.ASB_DATA.get(`buy:buyer:${order.order_code}`);
                        /* PR_ is the reject button on the intent message, sent
                           before any receipt exists -- the receipt wording
                           would be a lie there, so a bound buyer hears the
                           short version and the office note carries the rest. */
                        if (buyerChat) await say(buyerChat, data.startsWith("PR_")
                            ? "❌ <b>سفارش شما رد شد.</b>\nاگر فکر می‌کنید اشتباهی رخ داده، لطفاً به <a href=\"https://t.me/asb_pub_contact\">پیام‌گیر تلگرام نشر اسب</a> پیام بدهید."
                            : "❌ <b>رسید ارسالی شما تأیید نشد.</b>\nعلت معمولاً ناخوانا بودن تصویر، مغایرت در مبلغ یا ناقص بودن اطلاعات رسید است.\n\nاگر واریز را انجام داده‌اید، لطفاً رسید را به همراه کد پیگیری به <a href=\"https://t.me/asb_pub_contact\">پیام‌گیر تلگرام نشر اسب</a> بفرستید یا فرایند خرید را از ابتدا آغاز کنید.");
                        await say(chatId, `❌ سفارش <code>${escTg(order.order_code)}</code> رد و بسته شد.`);
                        if (buyerChat) await env.ASB_DATA.delete(`buy:pending:${buyerChat}`);
                        await env.ASB_DATA.delete(`buy:buyer:${order.order_code}`);
                        return ok();
                    }
                    return ok();
                }

                return ok();
            }



            if (path === "/webhook/telegram" && request.method === "POST") {
                const secretToken = request.headers.get("X-Telegram-Bot-Api-Secret-Token");
                if (!env.TELEGRAM_SECRET_TOKEN || secretToken !== env.TELEGRAM_SECRET_TOKEN) {
                    return new Response("Unauthorized Webhook Request", { status: 403, headers: corsHeaders });
                }

                const update = await safeJsonParse(request);

                // Telegram delivers updates from every chat the bot can see, including
                // private messages from strangers. Without this gate any user who knows
                // a tracking code could send /approve to the bot and unlock paid work.
                const updateChatId = String(
                    (update.message && update.message.chat && update.message.chat.id) ||
                    (update.callback_query && update.callback_query.message && update.callback_query.message.chat.id) ||
                    ""
                );
                if (updateChatId !== String(CHAT_ID)) {
                    // Not the private group. The only other lane is a creator in a
                    // one-to-one chat, and that lane can post one reply on their own
                    // work and nothing else. Everyone else falls through it in
                    // silence -- see handleCreatorPrivateUpdate above.
                    return await handleCreatorPrivateUpdate(env, BOT_TOKEN, update, ctx);
                }

                if (update.message && update.message.text) {
                    let text = update.message.text.trim();

                    /* Lifting a ban. A ban is a blunt thing -- one address can
                       carry a whole neighbourhood -- so there has to be a way
                       back that does not involve waiting a month. Group only,
                       like every other command here. */
                    if (text.startsWith("/unban ")) {
                        const target = text.split(/\s+/)[1] || "";
                        let saidBack;
                        if (!target) {
                            saidBack = "بنویسید: <code>/unban نشانی</code>";
                        } else {
                            const wasBanned = await env.ASB_DATA.get(`ban:${target}`);
                            if (!wasBanned) {
                                saidBack = `این نشانی مسدود نیست:\n<code>${escTg(target)}</code>`;
                            } else {
                                await env.ASB_DATA.delete(`ban:${target}`);
                                // The account banned with this address is let back too.
                                if (String(wasBanned).startsWith("user:")) {
                                    await env.ASB_DATA.delete(`banuser:${String(wasBanned).slice(5)}`);
                                }
                                saidBack = `✅ مسدودیت رفع شد:\n<code>${escTg(target)}</code>`;
                            }
                        }
                        await fetch(`https://api.telegram.org/bot${BOT_TOKEN}/sendMessage`, {
                            method: "POST", headers: { "Content-Type": "application/json" },
                            body: JSON.stringify({
                                chat_id: update.message.chat.id,
                                reply_to_message_id: update.message.message_id,
                                text: saidBack, parse_mode: "HTML"
                            })
                        }).catch(() => { });
                        return new Response("OK", { status: 200 });
                    }

                    if (text.startsWith("/approve BUY-")) {
                        const tCode = enforceLimit((text.split(" ")[1] || "").trim(), 120);
                        const order = await findOrder(env, `order_code=eq.${encodeURIComponent(tCode)}`);
                        const res = await approveOrder(env, order);

                        /* Always answers, and always says which of the two
                           happened; a failed approval used to look exactly like
                           a message that never arrived. */
                        await fetch(`https://api.telegram.org/bot${BOT_TOKEN}/sendMessage`, {
                            method: "POST", headers: { "Content-Type": "application/json" },
                            body: JSON.stringify({
                                chat_id: update.message.chat.id,
                                reply_to_message_id: update.message.message_id,
                                text: res.reply,
                                parse_mode: "HTML"
                            })
                        }).catch(() => { });
                        return new Response("OK", { status: 200 });
                    }

                    if (update.message.reply_to_message) {
                        const repliedText = update.message.reply_to_message.text || "";
                        const codeMatch = repliedText.match(/کد:\s*(comment:\S+:\S+)/);

                        if (codeMatch) {
                            const parts = codeMatch[1].split(':');
                            const cUrl = parts[1];
                            const extractedId = parts[2];

                            const { comments = [] } = await commentsOp(env, cUrl, { op: "list" });
                            let cIndex = comments.findIndex(c => c.id === extractedId);

                            if (cIndex !== -1) {
                                let c = comments[cIndex];
                                const cmd = splitCommand(text);
                                let updatedParent = false;
                                let newOfficialReply = null;
                                let role = null, roleName = null;

                                if (cmd.name === "del") {
                                    await commentsOp(env, cUrl, { op: "deleteById", id: c.id });

                                    await fetch(`https://api.telegram.org/bot${BOT_TOKEN}/sendMessage`, {
                                        method: "POST", headers: { "Content-Type": "application/json" },
                                        body: JSON.stringify({ chat_id: update.message.chat.id, reply_to_message_id: update.message.message_id, text: `🗑 این دیدگاه با موفقیت حذف شد.` })
                                    });
                                    return new Response("OK", { status: 200 });
                                }
                                else if (cmd.name === "edit") {
                                    if (!cmd.body) {
                                        await fetch(`https://api.telegram.org/bot${BOT_TOKEN}/sendMessage`, {
                                            method: "POST", headers: { "Content-Type": "application/json" },
                                            body: JSON.stringify({ chat_id: update.message.chat.id, reply_to_message_id: update.message.message_id, text: "متن تازه را بعد از /edit بنویسید." })
                                        });
                                        return new Response("OK", { status: 200 });
                                    }
                                    c.content = enforceLimit(cmd.body, 3000);
                                    await commentsOp(env, cUrl, { op: "patch", id: c.id, content: c.content });
                                    updatedParent = true;
                                }
                                else if (cmd.name === "admin") {
                                    role = 'admin'; roleName = 'نشر اسب';
                                    newOfficialReply = enforceLimit(cmd.body, 3000);
                                }
                                else if (cmd.name === "author") {
                                    role = 'author'; roleName = 'نویسنده‌ی اثر';
                                    newOfficialReply = enforceLimit(cmd.body, 3000);
                                }
                                else if (cmd.name === "translator") {
                                    role = 'translator'; roleName = 'مترجم اثر';
                                    newOfficialReply = enforceLimit(cmd.body, 3000);
                                }

                                else if (cmd.name === "editor") {
                                    role = 'editor'; roleName = 'ویراستار اثر';
                                    newOfficialReply = enforceLimit(cmd.body, 3000);
                                }

                                if (newOfficialReply && !String(newOfficialReply).trim()) {
                                    /* The command arrived but the sentence did not --
                                       usually the newline form with nothing after it.
                                       Saying so beats sitting on the reply, which is
                                       indistinguishable from a bot that is down. */
                                    await fetch(`https://api.telegram.org/bot${BOT_TOKEN}/sendMessage`, {
                                        method: "POST", headers: { "Content-Type": "application/json" },
                                        body: JSON.stringify({ chat_id: update.message.chat.id, reply_to_message_id: update.message.message_id, text: "متن پاسخ را بعد از فرمان بنویسید." })
                                    });
                                    return new Response("OK", { status: 200 });
                                }

                                if (newOfficialReply) {
                                    const timestamp = Date.now();
                                    const replyId = timestamp.toString();
                                    const persianDate = new Intl.DateTimeFormat('fa-IR', { year: 'numeric', month: 'long', day: 'numeric' }).format(new Date());

                                    const replyComment = {
                                        id: replyId, url: c.url, name: roleName, content: newOfficialReply,
                                        persian_date: persianDate, created_at: timestamp, status: 'approved',
                                        ip_address: "telegram-bot", delete_token: crypto.randomUUID(),
                                        parent_id: c.id, likes: 0, official_role: role
                                    };

                                    await commentsOp(env, cUrl, { op: "add", comment: replyComment });

                                    /* The comment's author hears about the official reply
                                       right away -- the same ping the creator's private
                                       lane sends. This office path never had one: a reply
                                       went out under the press's name and the reader
                                       never knew. Fire-and-forget; never touches the reply. */
                                    if (c.user_id && ctx) {
                                        try {
                                            ctx.waitUntil((async () => sendWebPushToUser(env, c.user_id, `${roleName} به دیدگاه شما پاسخ داده‌است.`, await workTitleForPush(env, "https://www.asbpub.ir" + cUrl), "https://www.asbpub.ir" + cUrl, "comments"))().catch(() => { }));
                                        } catch (e) { /* the reply is already saved */ }
                                    }

                                    const tgMessage = `✅ <b>پاسخ شما با موفقیت ثبت شد.</b>\n\n📝 <b>متن:</b>\n${escTg(newOfficialReply)}\n\n🔑 <b>کد:</b> <code>comment:${c.url}:${replyId}</code>`;
                                    await fetch(`https://api.telegram.org/bot${BOT_TOKEN}/sendMessage`, {
                                        method: "POST", headers: { "Content-Type": "application/json" },
                                        body: JSON.stringify({ chat_id: update.message.chat.id, reply_to_message_id: update.message.message_id, text: tgMessage, parse_mode: "HTML" })
                                    });
                                }
                                else if (updatedParent) {
                                    const renderTgMsgInline = (com) => {
                                        let sTxt = com.status === "approved" ? "✅ تأیید شده" : com.status === "suspended" ? "⏸ معلق (پنهان)" : "💬 در انتظار تأیید";
                                        let roleBadge = com.official_role ? ` <i>(نقش: ${com.name})</i>` : "";
                                        let t = `<b>${sTxt}</b>${com.parent_id ? " <i>(پاسخ)</i>" : ""}${roleBadge}\n\n📄 <b>پیوند:</b> https://www.asbpub.ir${com.url}\n👤 <b>نام:</b> ${escTg(com.name)}\n🌐 <b>نشان:</b> <code>${com.ip_address}</code>\n\n📝 <b>متن:</b>\n${escTg(com.content)}`;
                                        return t + `\n\n🔑 <b>کد:</b> <code>comment:${com.url}:${com.id}</code>`;
                                    };
                                    const renderTgKbdInline = (status, id) => {
                                        if (status === "approved") return [[{ text: "⏸ تعلیق", callback_data: `S_${id}` }, { text: "🗑 حذف کامل", callback_data: `DR_${id}` }]];
                                        if (status === "suspended") return [[{ text: "✅ تأیید مجدد", callback_data: `A_${id}` }, { text: "🗑 حذف کامل", callback_data: `DR_${id}` }]];
                                        return [[{ text: "✅ تأیید", callback_data: `A_${id}` }, { text: "⏸ تعلیق", callback_data: `S_${id}` }], [{ text: "🗑 حذف کامل", callback_data: `DR_${id}` }, { text: "🚫 مسدود کردن", callback_data: `BR_${id}` }]];
                                    };

                                    await fetch(`https://api.telegram.org/bot${BOT_TOKEN}/editMessageText`, {
                                        method: "POST", headers: { "Content-Type": "application/json" },
                                        body: JSON.stringify({ chat_id: update.message.chat.id, message_id: update.message.reply_to_message.message_id, text: renderTgMsgInline(c), parse_mode: "HTML", reply_markup: { inline_keyboard: renderTgKbdInline(c.status, c.id) } })
                                    });
                                }
                            }
                        }
                    }
                    return new Response("OK", { status: 200 });
                }

                if (update.callback_query) {
                    const data = update.callback_query.data;
                    const msgId = update.callback_query.message.message_id;
                    const tgChatId = update.callback_query.message.chat.id;
                    const text = update.callback_query.message.text || "";
                    const codeMatch = text.match(/کد:\s*(comment:\S+:\S+)/);

                    if (codeMatch) {
                        const parts = codeMatch[1].split(':');
                        const cUrl = parts[1];
                        const extractedId = parts[2];

                        const { comments = [] } = await commentsOp(env, cUrl, { op: "list" });
                        let cIndex = comments.findIndex(c => c.id === extractedId);

                        if (cIndex !== -1) {
                            let c = comments[cIndex];
                            let newText = text;
                            let newKbd = [];
                            let needsUpdate = true;

                            const renderTgMsgInline = (com) => {
                                let sTxt = com.status === "approved" ? "✅ تأیید شده" : com.status === "suspended" ? "⏸ معلق (پنهان)" : "💬 در انتظار تأیید";
                                let roleBadge = com.official_role ? ` <i>(نقش: ${com.name})</i>` : "";
                                let t = `<b>${sTxt}</b>${com.parent_id ? " <i>(پاسخ)</i>" : ""}${roleBadge}\n\n📄 <b>پیوند:</b> https://www.asbpub.ir${com.url}\n👤 <b>نام:</b> ${escTg(com.name)}\n🌐 <b>نشان:</b> <code>${com.ip_address}</code>\n\n📝 <b>متن:</b>\n${escTg(com.content)}`;
                                return t + `\n\n🔑 <b>کد:</b> <code>comment:${com.url}:${com.id}</code>`;
                            };
                            const renderTgKbdInline = (status, id) => {
                                if (status === "approved") return [[{ text: "⏸ تعلیق", callback_data: `S_${id}` }, { text: "🗑 حذف کامل", callback_data: `DR_${id}` }]];
                                if (status === "suspended") return [[{ text: "✅ تأیید مجدد", callback_data: `A_${id}` }, { text: "🗑 حذف کامل", callback_data: `DR_${id}` }]];
                                return [[{ text: "✅ تأیید", callback_data: `A_${id}` }, { text: "⏸ تعلیق", callback_data: `S_${id}` }], [{ text: "🗑 حذف کامل", callback_data: `DR_${id}` }, { text: "🚫 مسدود کردن", callback_data: `BR_${id}` }]];
                            };

                            if (data.startsWith("A_")) {
                                c.status = 'approved'; newText = renderTgMsgInline(c); newKbd = renderTgKbdInline('approved', c.id);
                            }
                            else if (data.startsWith("S_")) {
                                c.status = 'suspended'; newText = renderTgMsgInline(c); newKbd = renderTgKbdInline('suspended', c.id);
                            }
                            else if (data.startsWith("DR_")) {
                                newKbd = [[{ text: "بله، برای همیشه حذف شود 🗑", callback_data: `DX_${c.id}` }, { text: "انصراف", callback_data: `C_${c.id}` }]];
                                needsUpdate = false;
                            }
                            else if (data.startsWith("DX_")) {
                                await commentsOp(env, cUrl, { op: "deleteById", id: c.id });
                                newText = "🗑 <b>این دیدگاه برای همیشه حذف شد.</b>\n\n" + text; newKbd = [];
                                needsUpdate = false;
                            }
                            /* There used to be a second BX_ branch above this one,
                               which only suspended the comment. Being first, it won
                               every time -- so the block button has never blocked
                               anybody since it was written. It only ever suspended.
                               That branch is gone and this one does both.
 
                               The comment record no longer holds a real address, so
                               the address is fetched from the thirty-day store. Past
                               that, there is nothing to block, and the button says so
                               rather than pretending. */
                            else if (data.startsWith("BR_")) {
                                const rawIp = await env.ASB_DATA.get(`cip:${c.id}`);
                                newText = `⚠️ <b>آیا از مسدودسازی دائم نشانی این دیدگاه مطمئن هستید؟</b>${rawIp ? "" : "\n\n<i>نشانی دیگر نگهداری نمی‌شود (بیش از ۳۰ روز گذشته).</i>"}\n\n` + renderTgMsgInline(c);
                                newKbd = rawIp
                                    ? [[{ text: "بله، مسدود شود 🚫", callback_data: `BX_${c.id}` }, { text: "انصراف", callback_data: `C_${c.id}` }]]
                                    : [[{ text: "بازگشت", callback_data: `C_${c.id}` }]];
                                needsUpdate = false;
                            }
                            else if (data.startsWith("BX_")) {
                                const rawIp = await env.ASB_DATA.get(`cip:${c.id}`);
                                // BAN_DAYS, not for ever. See the note by the ban check.
                                if (rawIp) await env.ASB_DATA.put(`ban:${rawIp}`, c.user_id ? `user:${c.user_id}` : "true", { expirationTtl: 30 * 86400 });
                                if (c.user_id) await env.ASB_DATA.put(`banuser:${c.user_id}`, "true", { expirationTtl: 30 * 86400 });
                                c.status = 'suspended';
                                /* The address is printed so that /unban has something to
                                   be given. It appears only here, in the private group, at
                                   the moment somebody is being shut out -- which is the one
                                   moment it is genuinely needed. */
                                newText = (rawIp
                                    ? `🚫 <b>نشانی مسدود شد (۳۰ روز) و دیدگاه به حالت معلق درآمد.</b>${c.user_id ? "\nحساب کاربری هم مسدود شد." : ""}\nبرای رفع: <code>/unban ${escTg(rawIp)}</code>`
                                    : (c.user_id
                                        ? `🚫 <b>حساب کاربری مسدود شد (۳۰ روز) و دیدگاه به حالت معلق درآمد.</b>`
                                        : `⚠️ <b>دیدگاه معلق شد، اما نشانی فرستنده دیگر در دسترس نیست و مسدودسازی انجام نشد.</b>`))
                                    + `\n\n` + renderTgMsgInline(c);
                                newKbd = renderTgKbdInline('suspended', c.id);
                            }
                            else if (data.startsWith("C_")) {
                                newText = renderTgMsgInline(c); newKbd = renderTgKbdInline(c.status, c.id);
                                needsUpdate = false;
                            }

                            // Only a status change needs writing back. Deletes have
                            // already been done inside the object.
                            if (needsUpdate) {
                                await commentsOp(env, cUrl, { op: "patch", id: c.id, status: c.status });
                            }

                            // A creator hears about a comment only once it has passed
                            // moderation. Our own official replies are skipped, or
                            // every answer would bounce back to whoever wrote it.
                            // The ping travels on the creators bot, so the reply
                            // lands in a chat the panel bot itself answers.
                            if (data.startsWith("A_") && c.status === 'approved' && !c.official_role) {
                                ctx.waitUntil(notifyCreatorsOfComment(env, cUrl, c));
                            }

                            /* Stage 2: web push. The approved comment's author
                               hears "approved"; if the comment was a reply, the
                               PARENT comment's author (and nobody else) hears
                                       "a reply was posted". Both fire-and-forget. */
                            if (data.startsWith("A_") && c.status === 'approved') {
                                ctx.waitUntil((async () => {
                                    try {
                                        const pageUrl = "https://www.asbpub.ir" + cUrl;
                                        if (c.user_id) {
                                            await sendWebPushToUser(env, c.user_id, "دیدگاه شما ثبت شد.", await workTitleForPush(env, pageUrl), pageUrl, "comments");
                                        }
                                        if (c.parent_id) {
                                            const parentC = comments.find((p) => p.id === c.parent_id);
                                            if (parentC) {
                                                const replyPingTitle = c.official_role
                                                    ? `${CREATOR_ROLE_NAMES[c.official_role] || 'پدیدآورنده'} به دیدگاه شما پاسخ داده‌است.`
                                                    : "کاربری به دیدگاه شما پاسخ داده‌است.";
                                                if (parentC.user_id) {
                                                    if (parentC.user_id !== c.user_id) {
                                                        await sendWebPushToUser(env, parentC.user_id, replyPingTitle, await workTitleForPush(env, pageUrl), pageUrl, "comments");
                                                    }
                                                } else if (parentC.official_role) {
                                                    /* An official reply has no user_id. Reach the creator
                                                       through the work's role name and the account bound to
                                                       it (migration 32). No linked account means silence. */
                                                    const work = await workByUrl(env, cUrl);
                                                    const creatorIds = await creatorUserIdsForRole(env, work, parentC.official_role);
                                                    for (const uid of creatorIds) {
                                                        if (uid !== c.user_id) {
                                                            await sendWebPushToUser(env, uid, replyPingTitle, await workTitleForPush(env, pageUrl), pageUrl, "comments");
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    } catch (e) { console.error("push notify failed:", e); }
                                })());
                            }

                            await fetch(`https://api.telegram.org/bot${BOT_TOKEN}/editMessageText`, {
                                method: "POST", headers: { "Content-Type": "application/json" },
                                body: JSON.stringify({ chat_id: tgChatId, message_id: msgId, text: newText, parse_mode: "HTML", reply_markup: { inline_keyboard: newKbd } })
                            });
                        }
                    }
                    await fetch(`https://api.telegram.org/bot${BOT_TOKEN}/answerCallbackQuery`, {
                        method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ callback_query_id: update.callback_query.id })
                    });
                }
                return new Response("OK", { status: 200 });
            }

            return new Response("Endpoint Not Found", { status: 404, headers: corsHeaders });
        } catch (error) {
            // The message can name a table, a key or a path. That belongs in
            // the log, not in a reply anyone on the internet can read.
            console.error("Worker error:", path, error && error.stack ? error.stack : error);
            return new Response(JSON.stringify({ error: "خطای داخلی سرور." }), {
                status: 500, headers: { ...corsHeaders, "Content-Type": "application/json" }
            });
        }
    },

    async scheduled(event, env, ctx) {
        // The admin notices ride every cron, so a deleted account or a
        // renamed reader reaches the chat within five minutes. The heavier
        // rebuilds keep their six-hour rhythm exactly as before.
        ctx.waitUntil(drainBotAdminNotices(env));
        // The queue is filled by the deletion trigger; a minute is the
        // longest the account link should outlive the account.
        ctx.waitUntil(scrubDeletedAccountComments(env));
        if (event.cron === "0 */6 * * *") {
            ctx.waitUntil(purgeBotAdminNotices(env));
            ctx.waitUntil(rebuildTopLists(env));
            ctx.waitUntil(expireStaleOrders(env));
        }
    }
};