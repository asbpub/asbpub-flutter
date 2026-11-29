#!/usr/bin/env python3
"""Publish only the public site, then remove build inputs on Vercel.

The site is built from markdown on Vercel, so the build container must contain
the manuscripts and templates. They are never copied into public/; --clean also
removes them from the build root so a wrong output-directory setting cannot
serve them.
"""

import argparse
import fnmatch
import json
import shutil
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent
PUBLIC = ROOT / "public"

ROOT_FILES = {
    "manifest.json",
    "sw.js",
    "robots.txt",
    "sitemap.xml",
    "search.json",
    "favicon.ico",
}
# vercel.json is deliberately absent. Vercel reads it from the project root on
# its own; a copy in public/ is served to anybody who asks for /vercel.json,
# which published every redirect rule and the whole Content-Security-Policy.
# A fixed download link that always serves the current Android release. The
# real file keeps its versioned name; this copy is made at publish time from
# download/version.json, so a release never has to touch this script.
STABLE_APK = "download/asbpub.apk"
# Pages at their short addresses (2026-11-26): build.py writes every section
# (/short-story, /short-story/<creator>/<slug>, ...), /creators, /tags and
# /latest at the root. A section is any folder under main/ that holds works,
# so a new section needs no edit here. Pages only -- never a source file --
# so these trees publish .html and nothing else.
_NOT_SECTIONS = {"creators", "tags", "gift", "latest"}
PAGE_TREES = tuple(sorted(
    {p.name for p in (ROOT / "main").iterdir() if p.is_dir() and p.name not in _NOT_SECTIONS}
    | {"creators", "tags", "latest"}
)) if (ROOT / "main").is_dir() else ("creators", "tags", "latest")
PUBLIC_TREES = ("images", "fonts", "donate", ".well-known", "download") + PAGE_TREES
MAIN_SUFFIXES = {".html", ".jpg", ".jpeg", ".png", ".webp", ".svg", ".gif", ".avif"}
REQUIRED = (
    "index.html",
    "library.html",
    "privacy.html",
    "css/style.css",
    "js/main.js",
    "js/vendor/supabase-js-2.118.0.min.js",
    "sw.js",
    "manifest.json",
    "robots.txt",
    "sitemap.xml",
    "search.json",
    "data/books.json",
    "images/icons/asblogo.svg",
    "fonts/webfonts/Vazirmatn-Regular.woff2",
    ".well-known/assetlinks.json",
    "donate/donate.svg",
)
BUILD_ONLY_DIRS = (
    "templates",
    "css/src",
    "js/src",
    "vendor",
    "asb-backend",
    "supabase",
    "tests",
    ".github",
    ".vscode",
    ".qoder",
    "__pycache__",
    ".wrangler",
)
BUILD_ONLY_FILES = (
    "build.py",
    "requirements.txt",
    "direction_patch.py",
    "freeze_ids.py",
    "vercel_publish.py",
    "check.py",
    "tmp_cleanup.py",
    "build_out.txt",
    "README.md",
    "sw.src.js",
    ".gitignore",
    ".vercelignore",
)
FORBIDDEN_PREFIXES = tuple(
    name.rstrip("/") + "/" for name in BUILD_ONLY_DIRS
) + ("data/authors.json", "data/latest.json")
FORBIDDEN_SUFFIXES = {".md", ".py", ".pyc", ".sql", ".toml", ".yml", ".yaml", ".dump"}

# D-04: public/ has one shape. Anything outside it is a build mistake, not a
# page the site meant to publish, so the build fails before a deployment can
# serve it. The lists are deliberately explicit: a new file type or tree must
# be added here on purpose.
PUBLIC_SUFFIXES = {
    ".html", ".css", ".js", ".json", ".txt", ".xml",
    ".jpg", ".jpeg", ".png", ".webp", ".svg", ".gif", ".avif", ".ico",
    ".woff2", ".woff", ".ttf", ".otf", ".eot",
    ".apk",  # only under download/: the signed Android app
}
TREE_SUFFIXES = {
    "images": {".jpg", ".jpeg", ".png", ".webp", ".svg", ".gif", ".avif", ".ico"},
    "fonts": {".woff2", ".woff", ".ttf", ".otf", ".eot"},
    "donate": {".svg", ".png", ".jpg", ".jpeg", ".webp"},
    ".well-known": {".json", ".txt"},
    "download": {".apk", ".json"},
}
TREE_SUFFIXES.update({tree: {".html"} for tree in PAGE_TREES})
MUST_BLOCK_FILES = {
    "vercel.json",
    "sw.src.js",
    "build.py",
    "vercel_publish.py",
    "requirements.txt",
    "direction_patch.py",
    "freeze_ids.py",
    "check.py",
    "tmp_cleanup.py",
    ".gitignore",
    ".vercelignore",
}
MUST_BLOCK_PREFIXES = (
    "asb-backend/",
    "supabase/",
    "vendor/",
    "js/src/",
    "css/src/",
    "templates/",
    "tests/",
    ".github/",
    ".vscode/",
    ".qoder/",
    "__pycache__/",
    ".wrangler/",
)
MUST_BLOCK_PATTERNS = ("main/**/index.md", "main/index.md")


def must_block(rel):
    return (
        rel in MUST_BLOCK_FILES
        or any(rel.startswith(prefix) for prefix in MUST_BLOCK_PREFIXES)
        or any(fnmatch.fnmatchcase(rel, pattern) for pattern in MUST_BLOCK_PATTERNS)
    )


def source_public_files():
    files = []
    for path in sorted(ROOT.iterdir()):
        if path.is_file() and path.suffix.lower() == ".html":
            files.append(path)
    for name in sorted(ROOT_FILES):
        path = ROOT / name
        if path.is_file():
            files.append(path)
    for name in ("css/style.css", "js/main.js",
                 "js/vendor/supabase-js-2.118.0.min.js", "data/books.json"):
        path = ROOT / name
        if path.is_file():
            files.append(path)
    for tree in PUBLIC_TREES:
        base = ROOT / tree
        if base.is_dir():
            for path in sorted(base.rglob("*")):
                if path.is_file() and not path.is_symlink():
                    files.append(path)
    main = ROOT / "main"
    if main.is_dir():
        for path in sorted(main.rglob("*")):
            if path.is_file() and not path.is_symlink() and path.suffix.lower() in MAIN_SUFFIXES:
                files.append(path)
    return files


def is_public(rel):
    if rel in ROOT_FILES:
        return True
    if "/" not in rel and rel.endswith(".html"):
        return True
    if rel in ("css/style.css", "js/main.js",
               "js/vendor/supabase-js-2.118.0.min.js", "data/books.json"):
        return True
    for tree in PUBLIC_TREES:
        if rel.startswith(tree + "/"):
            return Path(rel).suffix.lower() in TREE_SUFFIXES[tree]
    return rel.startswith("main/") and Path(rel).suffix.lower() in MAIN_SUFFIXES


def remove_path(path):
    if path.is_dir() and not path.is_symlink():
        shutil.rmtree(path)
    elif path.exists() or path.is_symlink():
        path.unlink()


def clean_root():
    for name in BUILD_ONLY_DIRS:
        remove_path(ROOT / name)
    for name in BUILD_ONLY_FILES:
        remove_path(ROOT / name)
    main = ROOT / "main"
    if main.is_dir():
        for path in main.rglob("*.md"):
            path.unlink()
    for path in ROOT.glob("*.md"):
        path.unlink()
    remove_path(ROOT / "data" / "authors.json")
    remove_path(ROOT / "data" / "latest.json")


def violations(directory):
    found = []
    for path in directory.rglob("*"):
        if not path.is_file():
            continue
        rel = path.relative_to(directory).as_posix()
        if any(part in (".git", ".vercel", "node_modules") for part in path.parts):
            continue
        bad = (
            path.suffix.lower() in FORBIDDEN_SUFFIXES
            or path.name.startswith(".env")
            or rel in FORBIDDEN_PREFIXES
            or any(rel.startswith(prefix) for prefix in FORBIDDEN_PREFIXES)
            or any(part == "__pycache__" for part in path.parts)
        )
        if bad:
            found.append(rel)
    return found


def public_tree_violations():
    found = []
    for path in sorted(PUBLIC.rglob("*")):
        rel = path.relative_to(PUBLIC).as_posix()
        if path.is_symlink():
            found.append(rel)
            continue
        if not path.is_file():
            continue
        if must_block(rel) or path.suffix.lower() not in PUBLIC_SUFFIXES or not is_public(rel):
            found.append(rel)
    return found


def publish_stable_apk():
    """Copy the release named in download/version.json to STABLE_APK.

    version.json is the single source of truth: the Android app reads it to
    find updates, and this copy follows the same url. If the url points to a
    file that does not exist, the build fails instead of deploying a dead link.
    """
    meta_path = ROOT / "download" / "version.json"
    if not meta_path.is_file():
        fail("download/version.json is missing")
    try:
        url = json.loads(meta_path.read_text(encoding="utf-8"))["url"]
    except (ValueError, KeyError, TypeError) as exc:
        fail("download/version.json is unreadable: %s" % exc)
    rel = str(url).lstrip("/")
    name = rel[len("download/"):]
    if not rel.startswith("download/") or "/" in name or not name.endswith(".apk"):
        fail("download/version.json url is not a download/*.apk path: %s" % url)
    source = PUBLIC / rel
    if not source.is_file():
        fail("download/version.json points to a missing apk: %s" % url)
    if rel != STABLE_APK:
        shutil.copy2(source, PUBLIC / STABLE_APK)


def fail(message, paths=()):
    print(message, file=sys.stderr)
    for path in sorted(paths)[:40]:
        print("  " + path, file=sys.stderr)
    raise SystemExit(1)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--clean", action="store_true")
    args = parser.parse_args()

    sources = source_public_files()
    expected = [path.relative_to(ROOT).as_posix() for path in sources]

    if PUBLIC.exists():
        shutil.rmtree(PUBLIC)
    PUBLIC.mkdir()
    for source in sources:
        rel = source.relative_to(ROOT)
        target = PUBLIC / rel
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(source, target)
    publish_stable_apk()

    missing = [rel for rel in REQUIRED if not (PUBLIC / rel).is_file()]
    if missing:
        fail("public site is missing required files", missing)
    absent = [rel for rel in expected if not (PUBLIC / rel).is_file()]
    if absent:
        fail("public site is missing copied files", absent)

    blocked = [
        path.relative_to(PUBLIC).as_posix()
        for path in sorted(PUBLIC.rglob("*"))
        if (path.is_file() or path.is_symlink())
        and must_block(path.relative_to(PUBLIC).as_posix())
    ]
    if blocked:
        fail("must-block paths reached public/", blocked)
    found = public_tree_violations()
    if found:
        fail("public/ holds files outside the allowed tree", found)

    source_main_html = len(list((ROOT / "main").rglob("*.html")))
    public_main_html = len(list((PUBLIC / "main").rglob("*.html")))
    if source_main_html != public_main_html:
        fail(f"main HTML count mismatch: {source_main_html} built, {public_main_html} published")

    if args.clean:
        clean_root()
        found = violations(ROOT)
        if found:
            fail("forbidden files remain in the build root", found)

    print(
        "published %d files; %d main pages; clean=%s"
        % (len(expected), public_main_html, "yes" if args.clean else "no")
    )


if __name__ == "__main__":
    main()
