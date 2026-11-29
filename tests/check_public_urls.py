"""Assert that the live site serves public pages only.

Vercel matches its redirect rules against the literal path and then resolves
the decoded path against the deployment. In C-01 a percent-encoded source path
therefore missed every redirect and was served. This suite requests the literal
path plus three encoded forms for each blocked path, and it fails on any 2xx or
5xx: only a redirect or a 4xx counts as a block.

The edge rate-limits a client that sends a few hundred requests in a row, and a
rate-limit 403 looks exactly like a blocked path. So every run keeps a canary:
the public home page must answer 200. When it stops answering, the suite backs
off until the edge recovers and retries the probe, instead of recording a 403 it
cannot attribute. A 403 is only accepted as a block while the canary is healthy.

Usage:
    python tests/check_public_urls.py https://www.asbpub.ir

Pacing (seconds between requests) can be raised without editing the file:
    ASB_CHECK_DELAY=2 python tests/check_public_urls.py https://www.asbpub.ir
"""

import os
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

BASE = (sys.argv[1] if len(sys.argv) > 1 else "https://www.asbpub.ir").rstrip("/")
REPO = Path(__file__).resolve().parent.parent

DELAY = float(os.environ.get("ASB_CHECK_DELAY", "0.8"))
MAX_DELAY = 4.0
CANARY = "/"
CANARY_EVERY = 20
BACKOFFS = (30, 60, 120, 180, 300)

UA = {"User-Agent": "asbpub-public-url-check/2.0"}
LEAK_MARKERS = (
    b"PAYWALL",
    b"#!/usr/bin/env",
    b"import ",
    b"create table",
    b"[vars]",
    b'name = "forms"',
    b"frame-ancestors",
)


def tracked(patterns):
    """Ask git which source files exist NOW, so a new work's .md is checked
    automatically even though no per-file rule was ever written for it."""
    out = []
    for pat in patterns:
        try:
            r = subprocess.run(
                ["git", "ls-files", pat],
                cwd=REPO,
                capture_output=True,
                text=True,
                timeout=20,
            )
            out += [
                "/" + line.strip().replace("\\", "/")
                for line in r.stdout.splitlines()
                if line.strip()
            ]
        except Exception:
            pass
    return out


MUST_BLOCK = [
    ("/main/short-story/single/daniel-f-galouye/blessed-are-the-meekbots/index.md", "paid work source"),
    ("/main/novel/mohsin-hamid/exit-west/index.md", "paid work source"),
    ("/main/non-fiction/essay/single/paul-auster/the-story-of-my-typewriter/index.md", "paid work source"),
    ("/main/creators/amirmohammad-shiraziyan.md", "creator source"),
    ("/README.md", "repo readme"),
    ("/.env", "environment file with secrets"),
    ("/.gitignore", "repo metadata"),
    ("/.github/workflows/daily-build.yml", "workflow source"),
    ("/.github/workflows/backup.yml", "workflow source"),
    ("/.vscode/settings.json", "editor settings"),
    ("/supabase/migrations/01_schema.sql", "database schema"),
    ("/supabase/migrations/03_rls.sql", "database policies"),
    ("/supabase/migrations/33_site_admins.sql", "admin emails"),
    ("/supabase/99_rename_slug.sql", "database script"),
    ("/asb-backend/src/index.js", "worker source"),
    ("/asb-backend/wrangler.toml", "worker config"),
    ("/asb-backend/.wrangler/cache/wrangler-account.json", "worker cache"),
    ("/templates/template.html", "build template"),
    ("/templates/magazine_template.html", "build template"),
    ("/templates/preorder_template.html", "build template"),
    ("/build.py", "build script"),
    ("/vercel_publish.py", "publish script"),
    ("/vercel.json", "deployment config: redirects, rewrites and the CSP"),
    ("/direction_patch.py", "build helper"),
    ("/freeze_ids.py", "build helper"),
    ("/tmp_cleanup.py", "utility script"),
    ("/check.py", "utility script"),
    ("/requirements.txt", "python deps"),
    ("/build_out.txt", "build log"),
    ("/data/authors.json", "build-time data"),
    ("/data/latest.json", "build-time data"),
    # Source trees that never had a redirect rule at all. C-01 served them.
    ("/js/src/14-e-reader-engine.js", "reader source"),
    ("/js/src/16-premium-content-payments.js", "paywall source"),
    ("/css/src/01-tokens.css", "style source"),
    ("/sw.src.js", "service worker source"),
]

# Auto-discovery: every tracked .md / .py / SQL / workflow file must be blocked,
# so future works and creators are covered without editing this script.
MUST_BLOCK += [
    (path, "auto-discovered source")
    for path in tracked(["*.md", "*.py", "supabase/**/*.sql", ".github/**/*"])
    if all(path != entry[0] for entry in MUST_BLOCK)
]

_seen = set()
_deduped = []
for _entry in MUST_BLOCK:
    if _entry[0] not in _seen:
        _seen.add(_entry[0])
        _deduped.append(_entry)
MUST_BLOCK = _deduped

MUST_WORK = [
    ("/", "home"),
    ("/main/short-story/single/daniel-f-galouye/blessed-are-the-meekbots", "paid work PAGE (no .md)"),
    ("/main/creators/amirmohammad-shiraziyan", "creators page"),
    ("/search.json", "search index"),
    ("/sw.js", "service worker"),
    ("/js/main.js", "app bundle"),
    ("/css/style.css", "styles bundle"),
    ("/sitemap.xml", "sitemap"),
    ("/robots.txt", "crawler rules"),
    ("/manifest.json", "pwa manifest"),
    ("/data/books.json", "library data"),
    ("/images/icons/asblogo.svg", "logo"),
    ("/fonts/webfonts/Vazirmatn-Regular.woff2", "font"),
    ("/donate/donate.svg", "donation badge"),
    ("/.well-known/assetlinks.json", "android app links"),
    ("/about", "static page (cleanUrls form)"),
    ("/payment-return", "payment return page (cleanUrls form)"),
]

# cleanUrls: true makes Vercel 308-redirect the .html form to the clean form;
# a 308 here is the CORRECT behaviour, not a failure.
MUST_REDIRECT_CLEAN = [
    ("/about.html", "cleanUrls redirect target"),
    ("/payment-return.html", "cleanUrls redirect target"),
]


class _NoRedirect(urllib.request.HTTPRedirectHandler):
    """Do not follow redirects: for blocked paths, the redirect ITSELF is the pass condition."""

    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None


_OPENER = urllib.request.build_opener(_NoRedirect)

_pace = {"delay": DELAY, "since_canary": 0, "backoffs": 0}


def fetch(path):
    time.sleep(_pace["delay"])
    url = BASE + urllib.parse.quote(path, safe="/%")
    req = urllib.request.Request(url, headers=UA)
    _pace["since_canary"] += 1
    try:
        with _OPENER.open(req, timeout=20) as r:
            return r.status, r.headers.get("content-type", ""), r.read(4096)
    except urllib.error.HTTPError as e:
        try:
            body = e.read(4096)
        except Exception:
            body = b""
        return e.code, e.headers.get("content-type", ""), body
    except Exception as e:
        return -1, str(e), b""


def canary_healthy():
    code, _, _ = fetch(CANARY)
    return code == 200


def wait_for_edge():
    """The edge stopped answering the public home page. Back off until it does."""
    for wait in BACKOFFS:
        print(f"  .. edge is limiting this client; waiting {wait}s", flush=True)
        time.sleep(wait)
        _pace["delay"] = min(_pace["delay"] * 2, MAX_DELAY)
        _pace["backoffs"] += 1
        if canary_healthy():
            print(f"  .. recovered; pacing is now {_pace['delay']}s", flush=True)
            return True
    return False


def check_canary_periodically():
    if _pace["since_canary"] >= CANARY_EVERY and not canary_healthy():
        return wait_for_edge()
    return True


def variants(path):
    """Literal path plus the three bypass shapes used in C-01."""
    yield "literal", path

    if len(path) > 1:
        first = "".join("%%%02X" % byte for byte in path[1].encode("utf-8"))
        yield "first-char %XX", "/" + first + path[2:]

    if path.count("/") > 1:
        yield "%2F separators", "/" + path[1:].replace("/", "%2F")

    head, dot, ext = path.rpartition(".")
    if dot and "/" in head and ext:
        yield "%2E extension", head + "%2E" + ext


def classify(code, body):
    """Return (passed, verdict) for a path that must not be served."""
    if 200 <= code < 300:
        marker = next((m.decode("ascii", "replace") for m in LEAK_MARKERS if m in body), "")
        return False, "SERVED" + (f" (source-like: {marker})" if marker else "")
    if code in (404, 410):
        return True, "not deployed"
    if 300 <= code < 400:
        return True, "redirected"
    if code in (400, 401, 403):
        return True, "edge block"
    if code == 429:
        return False, "rate limited (inconclusive)"
    if code >= 500:
        return False, "server error"
    return False, "network error"


def probe_blocked(path):
    """Request one blocked path, retrying while the edge is rate-limiting us."""
    for attempt in range(4):
        code, ctype, body = fetch(path)
        if code in (403, 429) and not canary_healthy():
            if not wait_for_edge():
                return code, False, "inconclusive: edge rate limit"
            continue
        passed, verdict = classify(code, body)
        if not passed and attempt < 3 and not canary_healthy():
            if not wait_for_edge():
                return code, False, "inconclusive: edge rate limit"
            continue
        return code, passed, verdict
    return code, False, "inconclusive: retries exhausted"


def probe_public(path):
    for attempt in range(4):
        code, ctype, body = fetch(path)
        if code == 200:
            return code, ctype, True
        if attempt < 3 and not canary_healthy():
            if not wait_for_edge():
                return code, ctype, False
            continue
        return code, ctype, False
    return code, ctype, False


failures = 0
probes = 0

print(f"TARGET {BASE}")
print(f"pacing {DELAY}s; a 403 counts as a block only while {CANARY} answers 200")

print("== MUST WORK (expect 200) ==", flush=True)
for path, why in MUST_WORK:
    code, ctype, ok = probe_public(path)
    probes += 1
    if not ok:
        failures += 1
    print(f"{'OK' if ok else 'FAIL'} {code:>3} {path}  ({why})  {ctype}", flush=True)

print("== MUST REDIRECT (cleanUrls: .html -> clean form, expect 308) ==", flush=True)
for path, why in MUST_REDIRECT_CLEAN:
    code, _, _ = fetch(path)
    probes += 1
    ok = code in (307, 308)
    if not ok:
        failures += 1
    print(f"{'OK' if ok else 'FAIL'} {code:>3} {path}  ({why})", flush=True)

print(f"== MUST BLOCK: literal + encoded variants ({len(MUST_BLOCK)} paths) ==", flush=True)
for path, why in MUST_BLOCK:
    for label, probe in variants(path):
        if not check_canary_periodically():
            failures += 1
            print(f"FAIL --- {probe}  ({label}; edge never recovered; {why})", flush=True)
            continue
        code, ok, verdict = probe_blocked(probe)
        probes += 1
        if not ok:
            failures += 1
        print(f"{'OK' if ok else 'FAIL'} {code:>3} {probe}  ({label}; {verdict}; {why})", flush=True)

print(
    f"\nRESULT: {'PASS' if failures == 0 else 'FAIL'} "
    f"({failures} mismatches; {probes} probes; {_pace['backoffs']} backoffs; final pacing {_pace['delay']}s)"
)
sys.exit(1 if failures else 0)
