#!/usr/bin/env python3
"""Site self-check for Nashr Asb.

Run it before you push:

    python check.py

It does not change a single file. It reads what is on disk and reports five
kinds of problem that have actually cost this site working features before:

  1. JavaScript that looks for an element by id which no longer exists.
  2. The same CSS rule written twice -- identically, or with a later copy
     quietly overriding an earlier one.
  3. A class named in CSS that no template and no script ever uses.
  4. A class written into a template or a script that has no CSS anywhere,
     so the element renders with the browser's own default look.
  5. A JavaScript source file that will not parse.
  6. A template that will not compile.

Nothing here is clever. Each check is a plain text search, which is exactly
why it can be trusted: there is no place for it to be subtly wrong.
"""

import json
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent
TEMPLATES = ROOT / 'templates'
CSS_SRC = ROOT / 'css' / 'src'
JS_SRC = ROOT / 'js' / 'src'
CONTENT = ROOT / 'main'

RED = '\033[31m'
YELLOW = '\033[33m'
GREEN = '\033[32m'
DIM = '\033[2m'
OFF = '\033[0m'


def read(path):
    return path.read_text(encoding='utf-8')


def template_text():
    return '\n'.join(read(p) for p in sorted(TEMPLATES.glob('*.html')))


def js_text():
    return '\n'.join(read(p) for p in sorted(JS_SRC.glob('*.js')))


def content_text():
    """Every markdown file under main/.

    The works themselves carry classes: a drop cap, a scene break, a poem.
    Leaving them out made the unused-class check accuse the stylesheet of
    holding dead rules that the writing uses on every other page.
    """
    if not CONTENT.is_dir():
        return ''
    return '\n'.join(read(p) for p in sorted(CONTENT.rglob('*.md')))


def strip_comments(css):
    return re.sub(r'/\*.*?\*/', '', css, flags=re.S)


# --------------------------------------------------------------------------
# 1. Dead element lookups
# --------------------------------------------------------------------------
def check_dead_ids(report):
    """getElementById('x') where nothing anywhere produces an element with id x.

    An id can be produced two ways: written into a template as id="x", or
    given to an element by a script at run time. Both count as alive.
    """
    html = template_text()
    js = js_text()
    ids = sorted(set(re.findall(r"""getElementById\(['"]([^'"]+)['"]\)""", js)))

    dead = []
    for name in ids:
        in_markup = re.search(r'''id=["']%s["']''' % re.escape(name), html)
        made_by_js = re.search(r'''\.id\s*=\s*['"]%s['"]''' % re.escape(name), js)
        made_in_string = re.search(r'''id=\\?["']%s\\?["']''' % re.escape(name), js)
        if not (in_markup or made_by_js or made_in_string):
            dead.append(name)

    report('ارجاع به عنصری که وجود ندارد', dead, len(ids),
           'این خط هیچ‌وقت چیزی پیدا نمی‌کند. یا نشانه‌ی کد مرده است یا نشانه‌ی'
           ' این‌که نام در قالب عوض شده و کد به‌روز نشده.')


# --------------------------------------------------------------------------
# 2. Duplicate CSS rules
# --------------------------------------------------------------------------
def css_rules():
    """Yield (file, selector, body) for every top level rule.

    Rules nested inside @media are skipped: repeating a selector there is the
    normal way to write a breakpoint, not a mistake.
    """
    for path in sorted(CSS_SRC.glob('*.css')):
        text = strip_comments(read(path))
        depth = 0
        buffer = ''
        i = 0
        while i < len(text):
            ch = text[i]
            if ch == '{':
                depth += 1
                if depth == 1:
                    selector = ' '.join(buffer.split())
                    body_start = i + 1
                buffer = ''
            elif ch == '}':
                depth -= 1
                if depth == 0 and not selector.startswith('@'):
                    body = ' '.join(text[body_start:i].split())
                    yield path.name, selector, body
                buffer = ''
            else:
                buffer += ch
            i += 1


def check_duplicate_rules(report):
    seen = {}
    dupes = []
    total = 0
    for filename, selector, body in css_rules():
        total += 1
        key = (selector, body)
        if key in seen:
            dupes.append('%s  (%s و %s)' % (selector, seen[key], filename))
        else:
            seen[key] = filename

    report('قاعده‌ی سی‌اس‌اس تکراری', dupes, total,
           'دو قاعده با انتخاب‌گر و بدنه‌ی یکسان. یکی‌شان زیادی است.')


def check_shadowed_rules(report):
    """The same selector written twice in one file with different bodies.

    This is the one that bites hardest. Two blocks look like two separate
    rules, but the later one quietly wins on every property they share, and a
    change made in the earlier one has no effect at all. It happened here: a
    rewritten share-card rule sat above a leftover copy of itself, and the
    leftover was the one the browser used.
    """
    seen = {}
    shadowed = []
    total = 0
    for filename, selector, body in css_rules():
        total += 1
        key = (filename, selector)
        if key in seen and seen[key] != body:
            shadowed.append('%s  در %s' % (selector, filename))
        else:
            seen[key] = body

    report('انتخاب‌گری که خودش را پوشانده', shadowed, total,
           'یک انتخاب‌گر دو بار در یک فایل، با بدنه‌های متفاوت. دومی برنده است و'
           ' هر تغییری در اولی بی‌اثر می‌ماند. معمولاً یعنی نسخه‌ی قدیمی پاک نشده.')


# --------------------------------------------------------------------------
# 3. Class names defined in CSS but never used
# --------------------------------------------------------------------------
def check_unused_classes(report):
    haystack = template_text() + '\n' + js_text() + '\n' + content_text()

    names = set()
    for _, selector, _ in css_rules():
        for name in re.findall(r'\.(-?[_a-zA-Z][\w-]*)', selector):
            names.add(name)

    unused = sorted(n for n in names if n not in haystack)
    note = ('هیچ قالبی و هیچ اسکریپتی و هیچ فایل مارک‌دانی این نام را نمی‌نویسد.'
            ' احتمالاً کد مرده است، ولی پیش از حذف نگاه کن: ممکن است نامش را کد'
            ' تکه‌تکه در یک رشته بسازد، مثل toc-level-h2.')
    if not CONTENT.is_dir():
        note += ' — هشدار: پوشه‌ی main پیدا نشد، پس متن آثار بررسی نشد.'
    report('کلاس سی‌اس‌اس بدون استفاده', unused, len(names), note)


# --------------------------------------------------------------------------
# 4. Classes with no style
# --------------------------------------------------------------------------
def check_unstyled_classes(report):
    """The mirror image of the check above, and the more expensive mistake.

    An unused CSS rule wastes a few bytes. A class written into a template
    with no rule behind it means the reader is looking at a raw browser
    button where a designed one was intended -- and nothing anywhere says so.
    That is how the two support-tier boxes went out unstyled: the markup was
    written, the stylesheet was rewritten later, and no one noticed the pair
    had come apart.

    Names beginning js- are skipped: they exist to be gripped by scripts and
    are meant to carry no style at all.
    """
    styled = set()
    for _, selector, _ in css_rules():
        for name in re.findall(r'\.(-?[_a-zA-Z][\w-]*)', selector):
            styled.add(name)

    used = {}

    def note(name, where):
        if re.fullmatch(r'[A-Za-z][\w-]*', name) and not name.startswith('js-'):
            used.setdefault(name, set()).add(where)

    for path in sorted(TEMPLATES.glob('*.html')) + sorted(JS_SRC.glob('*.js')):
        text = read(path)
        # Jinja expressions sit inside class="" and would otherwise be read
        # as class names.
        text = re.sub(r'\{\{.*?\}\}|\{%.*?%\}', ' ', text, flags=re.S)
        for quote in ('"', "'"):
            pattern = 'class=%s([^%s]*)%s' % (quote, quote, quote)
            for group in re.findall(pattern, text):
                for name in group.split():
                    note(name, path.name)
        for name in re.findall(
                r"classList\.(?:add|remove|toggle|contains)\(\s*['\"]([\w-]+)['\"]", text):
            note(name, path.name)

    missing = sorted(n for n in used if n not in styled)
    items = ['%s  ← %s' % (n, '، '.join(sorted(used[n]))) for n in missing]
    report('کلاس بی‌استایل', items, len(used),
           'این نام در قالب یا اسکریپت نوشته شده ولی هیچ فایل سی‌اس‌اسی برایش'
           ' قاعده‌ای ندارد. یعنی آن عنصر با شکل پیش‌فرض مرورگر دیده می‌شود.'
           ' نام‌هایی که با js- شروع می‌شوند بررسی نمی‌شوند، چون قرار است'
           ' استایلی نداشته باشند.')


# --------------------------------------------------------------------------
# 5. JavaScript parses
# --------------------------------------------------------------------------
def check_js_parses(report):
    if not shutil_which('node'):
        report('نحو جاوااسکریپت', [], 0, 'node نصب نیست؛ این بررسی رد شد.', skipped=True)
        return
    broken = []
    files = sorted(JS_SRC.glob('*.js'))
    for path in files:
        result = subprocess.run(['node', '--check', str(path)],
                                capture_output=True, text=True)
        if result.returncode != 0:
            first = (result.stderr.strip().split('\n') or [''])[0]
            broken.append('%s — %s' % (path.name, first))
    report('فایل جاوااسکریپت که خوانده نمی‌شود', broken, len(files),
           'این فایل خطای نحوی دارد و کل main.js را از کار می‌اندازد.')


def shutil_which(name):
    from shutil import which
    return which(name)


# --------------------------------------------------------------------------
# 5. Templates compile
# --------------------------------------------------------------------------
def check_templates_compile(report):
    try:
        from jinja2 import Environment, FileSystemLoader
    except ImportError:
        report('نحو قالب‌ها', [], 0, 'jinja2 نصب نیست؛ این بررسی رد شد.', skipped=True)
        return

    env = Environment(loader=FileSystemLoader(str(TEMPLATES)))
    # Filters that build.py registers. Only their names matter here.
    for filter_name in ('tag_slug',):
        env.filters.setdefault(filter_name, lambda value: value)

    broken = []
    files = sorted(TEMPLATES.glob('*.html'))
    for path in files:
        try:
            env.parse(read(path), filename=path.name)
        except Exception as exc:
            broken.append('%s — %s' % (path.name, exc))
    report('قالبی که کامپایل نمی‌شود', broken, len(files),
           'ساخت سایت روی این قالب متوقف می‌شود.')


# --------------------------------------------------------------------------
# Reporting
# --------------------------------------------------------------------------
def main():
    findings = {}

    def report(title, items, checked, explanation, skipped=False):
        findings[title] = items
        if skipped:
            print('%s—%s %s  %s%s%s' % (DIM, OFF, title, DIM, explanation, OFF))
            return
        if items:
            colour = RED if 'کامپایل' in title or 'خوانده نمی‌شود' in title else YELLOW
            print('%s✗%s %s — %d مورد از %d بررسی‌شده'
                  % (colour, OFF, title, len(items), checked))
            print('  %s%s%s' % (DIM, explanation, OFF))
            for item in items:
                print('    • %s' % item)
        else:
            print('%s✓%s %s — پاک (%d مورد بررسی شد)' % (GREEN, OFF, title, checked))
        print()

    print()
    print('بررسی نشر اسب')
    print('=' * 40)
    print()

    check_templates_compile(report)
    check_js_parses(report)
    check_dead_ids(report)
    check_duplicate_rules(report)
    check_shadowed_rules(report)
    check_unused_classes(report)
    check_unstyled_classes(report)

    total = sum(len(v) for v in findings.values())
    if total == 0:
        print('%sهیچ موردی پیدا نشد.%s' % (GREEN, OFF))
    else:
        print('در مجموع %d مورد برای نگاه‌کردن.' % total)

    if '--json' in sys.argv:
        print(json.dumps(findings, ensure_ascii=False, indent=2))

    # Only a broken file or a broken template is a failure. The rest are
    # things to look at, not things that stop a release.
    fatal = (len(findings.get('قالبی که کامپایل نمی‌شود', []))
             + len(findings.get('فایل جاوااسکریپت که خوانده نمی‌شود', [])))
    return 1 if fatal else 0


if __name__ == '__main__':
    sys.exit(main())
