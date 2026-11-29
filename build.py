import os
import re
import sys
import json
import time
import markdown
import frontmatter
import hashlib
import html
import urllib.request
import urllib.error
import urllib.parse
from markupsafe import Markup, escape
import random
from direction_patch import text_direction
from bs4 import BeautifulSoup
from jinja2 import Environment, FileSystemLoader
from collections import defaultdict
from pathlib import Path
from urllib.parse import urlparse, quote
from datetime import datetime, timezone, timedelta
from typing import Dict, List, Any
from freeze_ids import assign_permanent_ids

# Windows hands Python a stdout wired to the console's code page, and here that
# is cp1252. Every Persian print inside an upload block then raises
# UnicodeEncodeError -- and because those blocks end in a bare `except
# Exception`, the build reports the failure as a one-line English sentence and
# carries on as if nothing had been skipped. The catalog ends up half uploaded.
# Reconfiguring the stream once, at the top, is the root fix: the writes stay
# honest whatever the terminal is, and no future Persian print can abort a sync.
for _stream in (sys.stdout, sys.stderr):
    if hasattr(_stream, 'reconfigure'):
        try:
            _stream.reconfigure(encoding='utf-8', errors='replace')
        except Exception:
            pass

# ==========================================================================
# Configuration & Global Constants
# ==========================================================================
SITE_URL = 'https://www.asbpub.ir'
PUBLISHER_LOGO_URL = f'{SITE_URL}/images/icons/asblogo.png'
 
def load_env_file(path='.env'):
     p = Path(path)
     if not p.exists():
         return
     for line in p.read_text(encoding='utf-8').splitlines():
         line = line.strip()
         if not line or line.startswith('#') or '=' not in line:
             continue
         key, _, value = line.partition('=')
         os.environ.setdefault(key.strip(), value.strip())
 
load_env_file()
SUPABASE_URL = os.environ.get('SUPABASE_URL', '').rstrip('/')
SUPABASE_SERVICE_KEY = os.environ.get('SUPABASE_SERVICE_KEY', '')

def slugify(text):
    """تبدیل متن فارسی/انگلیسی به اسلاگ URL-safe"""
    if not text:
        return ''
    # حذف فاصله‌های اضافی و تبدیل به حروف کوچک برای انگلیسی
    text = text.strip().lower()
    # جایگزینی فاصله و کاراکترهای خاص با خط تیره
    text = re.sub(r'[\s\-]+', '-', text)
    # حذف کاراکترهای غیر از حروف فارسی، انگلیسی، اعداد و خط تیره
    text = re.sub(r'[^\u0600-\u06FF\u0750-\u077F\uFB50-\uFDFF\uFE70-\uFEFFa-z0-9\-]', '', text)
    return text[:80]  # محدود کردن طول

# ==========================================================================
# Unified Category Configuration (Single Source of Truth)
# Format: 'slug': ('Title', Is_Valid_For_Latest_Page, 'Sort_Group')
# ==========================================================================
CATEGORY_CONFIG: Dict[str, tuple] = {
    'novel': ('رمان', True, 'novel'),
    'novelette': ('داستان بلند', True, 'novelette'),
    'short-story/single': ('داستان کوتاه', True, 'short-story'),
    'short-story/collection': ('مجموعه‌داستان کوتاه', True, 'short-story'),
    'flash-fiction/single': ('داستان برق‌آسا', True, 'flash-fiction'),
    'flash-fiction/collection': ('مجموعه‌داستان برق‌آسا', True, 'flash-fiction'),
    'non-fiction/essay/single': ('جستار', True, 'essay'),
    'non-fiction/essay/collection': ('مجموعه‌جستار', True, 'essay'),
    'magazine': ('مجله‌ی اسب', False, 'magazine'),
    'creators': ('پدیدآورندگان', False, 'creators')
}

# ==========================================================================
# Home page shelves
# Title, folder prefix, archive URL, one-line subtitle.
# Edit the wording here; nothing else in the file needs touching.
# ==========================================================================
HOME_SHELVES: List[tuple] = [
    ('داستان برق‌آسا', 'flash-fiction', '/flash-fiction',
     'جهانی بزرگ در کلماتی اندک'),
    ('داستان کوتاه', 'short-story', '/short-story',
     'لمس جهان در مجالی کوتاه'),
    ('داستان بلند', 'novelette', '/novelette',
     'پرسه در امتداد جهان'),
    ('رمان', 'novel', '/novel',
     'زیستن دوباره‌ی جهان'),
    ('ناداستان', 'non-fiction', '/non-fiction',
     'کشف جهان واقعی از دریچه‌ی روایت'),
]

# Derived dictionaries to keep the rest of the code working seamlessly
CATEGORY_TITLES = {k: v[0] for k, v in CATEGORY_CONFIG.items()}
VALID_LATEST_CATS = [k for k, v in CATEGORY_CONFIG.items() if v[1]]

# ==========================================================================
# Tuning numbers
# Everything the home page and the feeds count. Named here so a number in the
# middle of the code never has to be guessed at.
# ==========================================================================
WORDS_PER_MINUTE = 200          # reading-speed estimate
HOME_LATEST_COUNT = 20          # newest works kept for the home page
HOME_MAGAZINE_COUNT = 6         # magazine pieces kept for the home page
HOME_HERO_POOL = 10             # works the hero rotation draws from
HOME_HERO_SLIDES = 5            # slides actually shown
HOME_TOP_TAGS = 12              # topics listed in the sidebar
HOME_SHELF_ITEMS = 10           # covers per shelf row
HOME_SHELF_MINIMUM = 3          # a shelf with fewer works is not rendered
HOME_PREORDER_COUNT = 4         # cards in the preorder band
LATEST_PAGE_COUNT = 40          # works listed on /latest
BOOKS_JSON_COUNT = 20           # entries written to data/latest.json
PARAGRAPH_ID_LENGTH = 8         # characters of the permanent paragraph hash
ASSET_HASH_LENGTH = 10          # characters of the cache-busting hash
PREMIUM_CHUNK_ELEMENTS = 15     # top-level elements per paid-content chunk
DARAMET_SUPPORTERS = 63         # people who supported the press through Daramet; edit by hand
# The home page shows DARAMET_SUPPORTERS plus everyone who has supported a work
# through the site's own gateway (BitPay). That second number is read live from
# the database (tip_supporter_count) by the page, and once more at build time
# so the page never starts lower than the truth.

# Categories that never open in the reader. Read where this is used before
# adding to it: a category listed here loses reading mode for every one of its
# works, whatever their frontmatter says.
NO_READER_CATEGORIES = [
    'magazine', 'article', 'مجله', 'مجله‌ی اسب',
    'flash-fiction/single',
]

# Directory Paths
MAIN_DIR = Path('main')
TAGS_DIR = MAIN_DIR / 'tags'

# Template Definitions
BASE_TEMPLATE_NAME = 'template.html'
INDEX_TEMPLATE_NAME = 'index_template.html'
HOME_TEMPLATE_NAME = 'home_template.html'
CREATORS_INDEX_TEMPLATE = 'creators_index_template.html'
CREATOR_PROFILE_TEMPLATE = 'creator_profile_template.html'
MAGAZINE_TEMPLATE_NAME = 'magazine_template.html'
# A work still in preorder is built on its own template. The switch is the
# frontmatter key `landing`, and it stops mattering the moment release_date
# passes: from then on is_upcoming is False and the ordinary template runs.
LANDING_TEMPLATE_NAME = 'preorder_template.html'

# Initialize Jinja2 Environment
env = Environment(loader=FileSystemLoader('templates'))
env.globals['publisher_logo_url'] = PUBLISHER_LOGO_URL

def to_persian_digits(value):
    return str(value).translate(str.maketrans('0123456789', '۰۱۲۳۴۵۶۷۸۹'))

env.filters['fa_num'] = to_persian_digits

def to_persian_digits(value):
    return str(value).translate(str.maketrans('0123456789', '۰۱۲۳۴۵۶۷۸۹'))


# The Persian alphabet in its own order. Plain string sorting follows the
# Unicode code points, which put the four letters Arabic lacks -- پ چ ژ گ --
# and ک ی after every Arabic letter, so «چارلز» landed at the end of the
# list. Short vowels, the ZWNJ and the tatweel are ignored; Arabic ي ك ة
# count as ی ک ه.
PERSIAN_ALPHABET = 'آابپتثجچحخدذرزژسشصضطظعغفقکگلمنوهی'
_FA_RANK = {ch: i for i, ch in enumerate(PERSIAN_ALPHABET)}
_FA_FOLD = str.maketrans({'ي': 'ی', 'ى': 'ی', 'ئ': 'ی', 'ك': 'ک', 'ة': 'ه',
                          'أ': 'ا', 'إ': 'ا', 'ؤ': 'و'})
_FA_DROP = dict.fromkeys(map(ord, 'ًٌٍَُِّْٰ‌ـ'), None)


def persian_sort_key(text):
    """A sort key that orders Persian names the way a Persian index does."""
    folded = str(text or '').translate(_FA_FOLD).translate(_FA_DROP).strip()
    # A space ranks before every letter, so «علی» comes before «علیرضا».
    return [(-1 if ch == ' ' else _FA_RANK.get(ch, 1000 + ord(ch))) for ch in folded]


def reading_time_of(minutes):
    """A reading estimate in figures, rounded the way a reader would round it.

    A reader compares this against a bus ride, not against a sentence, so «۲۸
    دقیقه» is scanned where «بیست و هشت دقیقه» has to be read, and under an hour
    the figure stays exact -- a quarter hour is the whole claim.

    Past an hour the leftover minutes only earn a place when they still say
    something. Fifty or more are the next hour arriving early, and five or fewer
    are the hour that was just named, so both are folded away: «۳ ساعت و ۵۹
    دقیقه» is a four-hour book and «۱ ساعت و ۲ دقیقه» is a one-hour one. What is
    left between them -- «۱ ساعت و ۱۰ دقیقه» -- is printed in full, because that
    is the part a reader actually plans around.

    Past a day the same judgement one step up: twenty-two hours or more of
    remainder is tomorrow's reading, not the tail of today's, so it becomes
    another whole day. Hours below that keep their place and minutes never do,
    because nobody plans a book in the minutes left over from a day.
    """
    minutes = max(1, int(minutes))
    if minutes < 60:
        return f"{to_persian_digits(minutes)} دقیقه"
    hours, rest = divmod(minutes, 60)
    if minutes < 1440:
        if rest >= 50:
            hours, rest = hours + 1, 0
        elif rest <= 5:
            rest = 0
    # A rounding up to exactly twenty-four hours is a day, and the site has a
    # word for one: «۲۴ ساعت» is a figure nobody says out loud.
    if hours < 24:
        if not rest:
            return f"{to_persian_digits(hours)} ساعت"
        return f"{to_persian_digits(hours)} ساعت و {to_persian_digits(rest)} دقیقه"
    days, rest = divmod(minutes, 1440)
    hours = (rest + 30) // 60
    if hours >= 22:
        days, hours = days + 1, 0
    if not hours:
        return f"{to_persian_digits(days)} روز"
    return f"{to_persian_digits(days)} روز و {to_persian_digits(hours)} ساعت"


def dominant_cover_color(path, default='212 154 0'):
    """The cover's own dominant hue, as 'R G B' -- food for a CSS variable.

    The work page paints a soft ambient glow behind its cover. A generic
    shadow ignores the cover; a glow keyed to the cover's real colour makes
    the frame feel grown from the artwork. Sampled here, at build time,
    rather than in the browser: the build already holds Pillow, the covers
    are static assets, and this way no page ships colour-sampling code and
    no theme flickers in while an image decodes.

    The dominant bucket wins only when it clearly outweighs the runner-up
    (>= 1.5x the pixels); a genuine tie means a busy illustration whose
    "dominant" colour would be an accident of quantization, and the honest
    answer is the site's default gold. Any failure -- no Pillow, missing
    file, weird format -- also falls back quietly. A cover must never
    break a build.
    """
    try:
        from PIL import Image
        with Image.open(path) as im:
            im = im.convert('RGB').resize((64, 64))
            buckets = {}
            for px in im.getdata():
                buckets[(px[0] // 32, px[1] // 32, px[2] // 32)] = \
                    buckets.get((px[0] // 32, px[1] // 32, px[2] // 32), 0) + 1
            top = sorted(buckets.items(), key=lambda kv: kv[1], reverse=True)
            if len(top) >= 2 and top[0][1] < 1.5 * top[1][1]:
                return default
            r, g, b = top[0][0]
            return f"{r * 32 + 16} {g * 32 + 16} {b * 32 + 16}"
    except Exception:
        return default


# Smaller copies of a cover, for the places that show it small.
#
# Covers are kept large (about 1536 x 2048) on purpose: the gift card and the
# share picture need the full quality, and they keep using the original. A
# card on the home page shows the same picture 100-250 pixels wide, so the
# browser is offered a 480- and a 960-pixel copy as well (srcset) and takes
# the smallest one that is still sharp on that screen. The copies are made
# here, at build time, next to the original (name-480w.webp, name-960w.webp);
# they are build output and never committed. Anything that goes wrong -- no
# Pillow, a missing file -- leaves the tag as it was: one plain src.
COVER_WIDTHS = (480, 960)
_cover_variants = {}


def _cover_variant_urls(url):
    if not url or not isinstance(url, str):
        return []
    if url in _cover_variants:
        return _cover_variants[url]
    found = []
    try:
        clean = url.split('?', 1)[0]
        for prefix in ('https://www.asbpub.ir', 'https://asbpub.ir'):
            if clean.startswith(prefix):
                clean = clean[len(prefix):]
        src = Path(urllib.parse.unquote(clean.lstrip('/')))
        if src.suffix.lower() in ('.webp', '.jpg', '.jpeg', '.png') and src.is_file():
            from PIL import Image
            with Image.open(src) as im:
                width, height = im.size
                for w in COVER_WIDTHS:
                    if w >= width:
                        continue
                    out = src.with_name(f"{src.stem}-{w}w.webp")
                    if not out.is_file() or out.stat().st_mtime < src.stat().st_mtime:
                        copy = im.convert('RGB').resize(
                            (w, round(height * w / width)), Image.LANCZOS)
                        copy.save(out, 'WEBP', quality=82, method=6)
                    found.append((clean.rsplit('/', 1)[0] + '/' + urllib.parse.quote(out.name), w))
                if found:
                    found.append((clean, width))
    except Exception:
        found = []
    _cover_variants[url] = found
    return found


def cover_attrs(url, sizes):
    """' srcset="..." sizes="..."' for a cover <img>, or nothing at all."""
    variants = _cover_variant_urls(url)
    if not variants:
        return Markup('')
    srcset = ', '.join(f"{u} {w}w" for u, w in variants)
    return Markup(f' srcset="{escape(srcset)}" sizes="{escape(sizes)}"')


env.filters['cover_attrs'] = cover_attrs


def merge_adjacent_blockquotes(html_text):
    """Join <blockquote>s that follow one another with only whitespace between.

    Each paragraph of a letter is its own '>' line in the manuscript, so the
    letter arrived as many quotes in a row. One quote keeps the letter whole;
    its paragraphs keep their ids (the reader's highlights hang on them).
    """
    if '<blockquote' not in (html_text or ''):
        return html_text
    soup = BeautifulSoup(html_text, 'html.parser')
    changed = False
    for quote in soup.find_all('blockquote'):
        if quote.parent is None:
            continue
        nxt = quote.next_sibling
        while nxt is not None:
            if isinstance(nxt, str) and not nxt.strip():
                after = nxt.next_sibling
                if getattr(after, 'name', None) == 'blockquote':
                    nxt.extract()
                    nxt = after
                    continue
                break
            if getattr(nxt, 'name', None) != 'blockquote':
                break
            following = nxt.next_sibling
            quote.append(' ')
            for child in list(nxt.contents):
                quote.append(child.extract())
            nxt.decompose()
            changed = True
            nxt = following
    return str(soup) if changed else html_text


def to_persian_money(value):
    """Thousands-separated amount in Persian digits: 75000 -> ۷۵٬۰۰۰"""
    try:
        amount = int(value)
    except (TypeError, ValueError):
        return to_persian_digits(value)
    return to_persian_digits(f"{amount:,}").replace(',', '٬')

env.filters['fa_money'] = to_persian_money

# The landing page's palette lives in ten CSS custom properties. A book may
# recolour its own landing page by putting a `theme` block in its frontmatter;
# only these ten keys pass, and only as a plain hex or rgba() colour, so a
# frontmatter file can never inject CSS of its own into the page.
THEME_VAR_MAP = {
    'ink': '--pl-ink', 'ink2': '--pl-ink-2', 'ink3': '--pl-ink-3',
    'paper': '--pl-paper', 'gold': '--pl-gold', 'gold_soft': '--pl-gold-soft',
    'muted': '--pl-muted', 'faint': '--pl-faint',
    'line': '--pl-line', 'line2': '--pl-line-2',
}
_COLOR_VALUE_RE = re.compile(
    r'^#[0-9a-fA-F]{3,8}$'
    r'|^rgba?\(\s*\d{1,3}\s*,\s*\d{1,3}\s*,\s*\d{1,3}\s*(,\s*(0|1|0?\.\d+)\s*)?\)$')


def sanitize_theme(raw):
    """Check a frontmatter `theme` block; return only the safe colours."""
    if not isinstance(raw, dict):
        return {}
    out = {}
    for key in THEME_VAR_MAP:
        val = raw.get(key)
        if isinstance(val, str) and _COLOR_VALUE_RE.match(val.strip()):
            out[key] = val.strip()
    return out


def landing_theme_attr(theme):
    """Turn the checked palette into an inline style attribute for <body>.

    The variables sit on the body element itself instead of a <style> block in
    the head: same cascade, one less moving part, and editors that lint the
    CSS inside template files never meet a rule they cannot parse.
    """
    if not theme:
        return ''
    decls = ';'.join(f'{THEME_VAR_MAP[k]}:{v}' for k, v in theme.items())
    return f'style="{decls}"'


def fm_text(post, key, default=''):
    """Read a frontmatter field as a clean string.

    An empty YAML value ("author:" with nothing after it) parses to None, not to
    the missing-key default, so post.get(key, '') returns None and .strip() blows
    up. str(None) is worse: it silently writes the word "None" into the page.
    This helper collapses None and empty values to the default.
    """
    value = post.get(key)
    if value is None:
        return default
    text = str(value).strip()
    return text if text else default


# ==========================================================================
# Stylesheet assembly
# css/src/*.css are the files you edit. css/style.css is generated from them
# in filename order and must never be edited by hand.
# ==========================================================================
CSS_SRC_DIR = Path('css') / 'src'
CSS_OUT = Path('css') / 'style.css'


def strip_css_comments(text: str) -> str:
    """Remove /* ... */ comments without touching quoted strings."""
    out = []
    i = 0
    n = len(text)
    quote = ''
    while i < n:
        ch = text[i]
        if quote:
            out.append(ch)
            if ch == '\\' and i + 1 < n:
                out.append(text[i + 1])
                i += 2
                continue
            if ch == quote:
                quote = ''
            i += 1
            continue
        if ch == '"' or ch == "'":
            quote = ch
            out.append(ch)
            i += 1
            continue
        if ch == '/' and i + 1 < n and text[i + 1] == '*':
            end = text.find('*/', i + 2)
            i = n if end == -1 else end + 2
            continue
        out.append(ch)
        i += 1
    return ''.join(out)


def build_stylesheet() -> None:
    """Concatenate css/src/*.css into css/style.css."""
    if not CSS_SRC_DIR.is_dir():
        print("[css] css/src not found; leaving css/style.css untouched.")
        return

    parts = sorted(CSS_SRC_DIR.glob('*.css'))
    if not parts:
        print("[css] css/src is empty; leaving css/style.css untouched.")
        return

    chunks = ["/* GENERATED FILE - do not edit. Edit css/src/*.css instead. */"]
    for part in parts:
        body = strip_css_comments(part.read_text(encoding='utf-8'))
        body = re.sub(r'[ \t]+$', '', body, flags=re.M)
        body = re.sub(r'\n{3,}', '\n\n', body).strip()
        if body:
            chunks.append(body)

    CSS_OUT.write_text('\n\n'.join(chunks) + '\n', encoding='utf-8')

    before = sum(part.stat().st_size for part in parts)
    after = CSS_OUT.stat().st_size
    print("[css] %d source files -> css/style.css (%d KB -> %d KB)"
          % (len(parts), before // 1024, after // 1024))


# ==========================================================================
# Output helpers
# ==========================================================================
def strip_html_comments(text: str) -> str:
    """Drop <!-- ... --> comments from rendered HTML.

    Anything inside script, style, pre or textarea is left alone: a comment
    marker there is content, not a comment.
    """
    protected = re.compile(r'<(script|style|pre|textarea)\b.*?</\1\s*>', re.S | re.I)
    parts = []
    last = 0
    for m in protected.finditer(text):
        parts.append(('strip', text[last:m.start()]))
        parts.append(('keep', m.group(0)))
        last = m.end()
    parts.append(('strip', text[last:]))

    out = []
    for kind, chunk in parts:
        if kind == 'keep':
            out.append(chunk)
        else:
            out.append(re.sub(r'<!--(?!\[if).*?-->', '', chunk, flags=re.S))
    cleaned = ''.join(out)
    cleaned = re.sub(r'[ \t]+\n', '\n', cleaned)
    return re.sub(r'\n{3,}', '\n\n', cleaned)


def write_html(path, html: str) -> None:
    """Write a rendered page, without the build-time comments."""
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    Path(path).write_text(strip_html_comments(html), encoding='utf-8')


def strip_js_comments(text: str) -> str:
    """Remove // and /* */ comments from JavaScript.

    Strings, template literals and regex literals are skipped, so a comment
    marker inside them survives. A '/' starts a regex only when the previous
    meaningful character cannot end an expression.
    """
    out = []
    i = 0
    n = len(text)
    prev = ''

    while i < n:
        ch = text[i]

        if ch == '/' and i + 1 < n and text[i + 1] == '/':
            j = text.find('\n', i)
            i = n if j == -1 else j
            continue

        if ch == '/' and i + 1 < n and text[i + 1] == '*':
            j = text.find('*/', i + 2)
            end = n if j == -1 else j + 2
            out.append('\n' * text.count('\n', i, end))
            i = end
            continue

        if ch in ('"', "'"):
            quote = ch
            out.append(ch)
            i += 1
            while i < n:
                c = text[i]
                out.append(c)
                if c == '\\':
                    if i + 1 < n:
                        out.append(text[i + 1])
                        i += 2
                        continue
                elif c == quote:
                    i += 1
                    break
                i += 1
            prev = quote
            continue

        if ch == '`':
            out.append(ch)
            i += 1
            depth = 0
            while i < n:
                c = text[i]
                out.append(c)
                if c == '\\':
                    if i + 1 < n:
                        out.append(text[i + 1])
                        i += 2
                        continue
                elif c == '$' and i + 1 < n and text[i + 1] == '{':
                    out.append('{')
                    depth += 1
                    i += 2
                    continue
                elif c == '}' and depth:
                    depth -= 1
                elif c == '`' and depth == 0:
                    i += 1
                    break
                i += 1
            prev = '`'
            continue

        if ch == '/' and prev not in (')', ']', '}') and not (prev.isalnum() or prev in '_$'):
            out.append(ch)
            i += 1
            in_class = False
            while i < n:
                c = text[i]
                out.append(c)
                if c == '\\':
                    if i + 1 < n:
                        out.append(text[i + 1])
                        i += 2
                        continue
                elif c == '[':
                    in_class = True
                elif c == ']':
                    in_class = False
                elif c == '/' and not in_class:
                    i += 1
                    break
                elif c == '\n':
                    break
                i += 1
            prev = '/'
            continue

        out.append(ch)
        if not ch.isspace():
            prev = ch
        i += 1

    return ''.join(out)


JS_SRC_DIR = Path('js') / 'src'
JS_OUT = Path('js') / 'main.js'


DOM_READY_OPEN = "document.addEventListener('DOMContentLoaded', () => {"
DOM_READY_CLOSE = "});"


def javascript_sources():
    """The source files that make up js/main.js, split into their two kinds.

    Files ending in .top.js run at once, outside the DOMContentLoaded handler.
    Every other file is one section of that handler's body, and the build wraps
    them. Keeping the wrapper here instead of inside the first and last files is
    what lets each source file be valid JavaScript on its own, so an editor can
    check it without reporting a brace that closes in some other file.

    A leftover js/src/main.js is ignored, so keeping the old single file around
    as a backup cannot double the output.
    """
    if not JS_SRC_DIR.is_dir():
        return [], []
    everything = sorted(p for p in JS_SRC_DIR.glob('*.js') if p.name != 'main.js')
    top = [p for p in everything if p.name.endswith('.top.js')]
    body = [p for p in everything if not p.name.endswith('.top.js')]
    return top, body


def build_javascript() -> None:
    """Concatenate js/src/*.js into js/main.js, without the comments."""
    top, sections = javascript_sources()
    if not top and not sections:
        print("[js] no sources in js/src; leaving js/main.js untouched.")
        return

    def read(paths):
        return '\n'.join(part.read_text(encoding='utf-8') for part in paths)

    pieces = [read(top)]
    if sections:
        pieces.append(DOM_READY_OPEN)
        pieces.append(read(sections))
        pieces.append(DOM_READY_CLOSE)

    body = strip_js_comments('\n'.join(pieces))
    body = re.sub(r'[ \t]+$', '', body, flags=re.M)
    body = re.sub(r'\n{3,}', '\n\n', body).strip()
    JS_OUT.write_text("/* GENERATED FILE - do not edit. Edit js/src/*.js instead. */\n"
                      + body + "\n", encoding='utf-8')

    parts = top + sections
    before = sum(part.stat().st_size for part in parts)
    print("[js] %d source files -> js/main.js (%d KB -> %d KB)"
          % (len(parts), before // 1024, JS_OUT.stat().st_size // 1024))


SW_SRC = Path('sw.src.js')
SW_OUT = Path('sw.js')


def build_service_worker() -> None:
    """Emit the minified service worker from sw.src.js.

    sw.js is downloaded on every visit and never read by a person, so its
    notes belong in the source rather than the payload. Same treatment as
    js/main.js -- comments out, trailing whitespace gone -- but without the
    generated-file banner: the served worker is code and nothing else. The
    cache name and update flag are stamped later by update_service_worker_cache().
    """
    if not SW_SRC.exists():
        print("[sw] no sw.src.js; leaving sw.js untouched.")
        return
    before = SW_SRC.stat().st_size
    body = strip_js_comments(SW_SRC.read_text(encoding='utf-8'))
    body = re.sub(r'[ \t]+$', '', body, flags=re.M)
    body = re.sub(r'\n{3,}', '\n\n', body).strip()
    SW_OUT.write_text(body + '\n', encoding='utf-8')
    print("[sw] sw.src.js -> sw.js (%d KB -> %d KB)"
          % (before // 1024, SW_OUT.stat().st_size // 1024))


SUPABASE_SDK = Path('vendor') / 'supabase-js-2.118.0.min.js'
SUPABASE_SDK_OUT = Path('js') / 'vendor' / SUPABASE_SDK.name


def build_vendor() -> None:
    """Copy the pinned Supabase UMD build into the published js tree.

    To update: download dist/umd/supabase.min.js for the new version into
    vendor/, bump the filename here and in the template script tags,
    sw.src.js and vercel_publish.py, then rebuild.
    """
    if not SUPABASE_SDK.exists():
        raise SystemExit(f"[vendor] missing {SUPABASE_SDK}")
    SUPABASE_SDK_OUT.parent.mkdir(parents=True, exist_ok=True)
    SUPABASE_SDK_OUT.write_bytes(SUPABASE_SDK.read_bytes())
    print(f"[vendor] {SUPABASE_SDK} -> {SUPABASE_SDK_OUT}")


def explain_build_error(exc):
    """Turn a raw exception into a plain-language hint about the markdown file.

    Most build failures are frontmatter typos, not code bugs. Saying which typo
    saves a lot of guessing.
    """
    message = str(exc)
    if 'mapping values are not allowed' in message:
        return ("a frontmatter line has an unquoted colon. Wrap the whole value "
                "in double quotes, e.g. title: \"Sub: title\"")
    if 'could not find expected' in message or 'found unexpected' in message:
        return "unbalanced quote or bracket in the frontmatter"
    if 'block sequence entries are not allowed' in message:
        return "a list item under the wrong indentation in the frontmatter"
    if isinstance(exc, AttributeError) and "'NoneType'" in message:
        return "a frontmatter key was left empty; give it a value or delete the line"
    if isinstance(exc, FileNotFoundError):
        return "a cover or image path in the frontmatter points at a missing file"
    return ""


def tag_to_slug(tag):
    """Convert a tag label into a URL-safe folder name."""
    return str(tag).strip().replace(' ', '-').replace('‌', '-')

env.filters['tag_slug'] = tag_to_slug

template = env.get_template(BASE_TEMPLATE_NAME)
index_template = env.get_template(INDEX_TEMPLATE_NAME)
home_template = env.get_template(HOME_TEMPLATE_NAME)
creators_index_template = env.get_template(CREATORS_INDEX_TEMPLATE)
creator_profile_template = env.get_template(CREATOR_PROFILE_TEMPLATE)
magazine_template = env.get_template(MAGAZINE_TEMPLATE_NAME)
landing_template = env.get_template(LANDING_TEMPLATE_NAME)

# Initialize Markdown processor with extra features AND pymdownx blocks for clean HTML
md_processor = markdown.Markdown(
    extensions=['extra', 'tables', 'attr_list', 'footnotes',
                'pymdownx.blocks.html', 'pymdownx.tilde',
                'pymdownx.blocks.admonition', 'pymdownx.blocks.details',
                'codehilite'],
    extension_configs={
        'footnotes': {'SEPARATOR': '-',
                      'BACKLINK_TITLE': 'بازگشتن به عدد توک %d در متن'},
        'pymdownx.tilde': {'subscript': False},
        # Pygments colours only a block that names its language. Guessing reads
        # a fenced block of Persian prose as code more often than not, and the
        # result is a paragraph sprayed with syntax colours.
        'codehilite': {'guess_lang': False, 'css_class': 'codehilite'},
    }
)

# ==========================================================================
# Helper Functions
# ==========================================================================

def is_english(text: str) -> bool:
    """Checks if a given string contains English characters."""
    return bool(re.search(r'[a-zA-Z]', text))

def format_persian_date(date_str: str) -> str:
    if not date_str:
        return ""

    # 1. Convert any Persian digits to English first for safe processing
    fa_to_en = str.maketrans('۰۱۲۳۴۵۶۷۸۹', '0123456789')
    en_to_fa = str.maketrans('0123456789', '۰۱۲۳۴۵۶۷۸۹')

    clean_date = str(date_str).translate(fa_to_en).replace('/', '-')
    if '-' not in clean_date:
        return clean_date.translate(en_to_fa)

    months = {
        '01': 'فروردین', '1': 'فروردین', '02': 'اردیبهشت', '2': 'اردیبهشت',
        '03': 'خرداد', '3': 'خرداد', '04': 'تیر', '4': 'تیر',
        '05': 'مرداد', '5': 'مرداد', '06': 'شهریور', '6': 'شهریور',
        '07': 'مهر', '7': 'مهر', '08': 'آبان', '8': 'آبان',
        '09': 'آذر', '9': 'آذر', '10': 'دی', '11': 'بهمن', '12': 'اسفند'
    }

    parts = clean_date.split('-')
    if len(parts) == 3:
        year, month, day = parts
        month_name = months.get(month, month)
        return f"{day.translate(en_to_fa)} {month_name} {year.translate(en_to_fa)}"
    return clean_date.translate(en_to_fa)


def jalali_to_gregorian(jy: int, jm: int, jd: int):
    """Convert a Jalali date to a Gregorian date tuple."""
    jy += 1595
    days = -355668 + (365 * jy) + ((jy // 33) * 8) + (((jy % 33) + 3) // 4) + jd
    days += (jm - 1) * 31 if jm < 7 else ((jm - 7) * 30) + 186
    gy = 400 * (days // 146097)
    days %= 146097
    if days > 36524:
        days -= 1
        gy += 100 * (days // 36524)
        days %= 36524
        if days >= 365:
            days += 1
    gy += 4 * (days // 1461)
    days %= 1461
    if days > 365:
        gy += (days - 1) // 365
        days = (days - 1) % 365
    gd = days + 1
    months = [0, 31, 29 if (gy % 4 == 0 and gy % 100 != 0) or gy % 400 == 0 else 28,
              31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
    gm = 0
    for i in range(1, 13):
        if gd <= months[i]:
            gm = i
            break
        gd -= months[i]
    return gy, gm, gd


def iso_date(date_str: str) -> str:
    """Turn a Jalali front-matter date into a Gregorian ISO date.

    The editors write `date: "1405-04-23"`; search engines read
    datePublished and <time datetime> as Gregorian, so the page carries the
    converted YYYY-MM-DD while the display date stays Persian.
    """
    if not date_str:
        return ''
    fa_to_en = str.maketrans('۰۱۲۳۴۵۶۷۸۹', '0123456789')
    clean = str(date_str).translate(fa_to_en).replace('/', '-')
    parts = clean.split('-')
    if len(parts) != 3:
        return ''
    try:
        gy, gm, gd = jalali_to_gregorian(int(parts[0]), int(parts[1]), int(parts[2]))
        return f"{gy:04d}-{gm:02d}-{gd:02d}"
    except Exception:
        return ''


def strip_paragraph_ids(md_text: str) -> str:
    """Drop only the {: #p-xxxx } ids from a markdown block, keeping classes.

    The excerpt repeats paragraphs that also appear in the reader. Two elements
    with the same id break anchors and highlight lookups, so the ids go — but the
    class attributes have to survive, otherwise the excerpt loses the centring and
    colouring the reader gives the very same lines.
    """
    def clean(match):
        inner = re.sub(r'#[\w-]+', '', match.group(1)).strip()
        return '{: ' + inner + ' }' if inner else ''

    cleaned = re.sub(r'\{:\s*([^}]*)\}', clean, md_text)
    return re.sub(r'\n[ \t]*\n[ \t]*\n+', '\n\n', cleaned)


def parse_release(date_str: str, time_str: str = '20:00'):
    """Turn a Jalali release date into an ISO timestamp (Tehran time)."""
    if not date_str:
        return None, False
    fa_to_en = str.maketrans('۰۱۲۳۴۵۶۷۸۹', '0123456789')
    clean = str(date_str).translate(fa_to_en).replace('/', '-')
    parts = clean.split('-')
    if len(parts) != 3:
        return None, False
    try:
        jy, jm, jd = int(parts[0]), int(parts[1]), int(parts[2])
        gy, gm, gd = jalali_to_gregorian(jy, jm, jd)
        hh, mm = 20, 0
        t = str(time_str).translate(fa_to_en).split(':')
        if len(t) == 2:
            hh, mm = int(t[0]), int(t[1])
        tehran = timezone(timedelta(hours=3, minutes=30))
        dt = datetime(gy, gm, gd, hh, mm, tzinfo=tehran)
        return dt.isoformat(), dt > datetime.now(tehran)
    except Exception:
        return None, False

def get_clean_url(rel_path: str) -> str:
    """Removes .html and index.html for Vercel Clean URLs to ensure perfect SEO routing."""
    if rel_path == 'index.html':
        return ''
    if rel_path.endswith('/index.html'):
        return rel_path[:-11]
    if rel_path.endswith('.html'):
        return rel_path[:-5]
    return rel_path


# New address -> the folder address it replaced; written into sw.js so a
# work saved for offline reading under the old address still opens offline
# when asked for by the new one.
MOVED_PAGES = {}


_MD_IMAGE = re.compile(r'(!\[[^\]]*\]\()\s*([^)\s]+)')
_HTML_SRC = re.compile(r"""(<(?:img|source|video|audio)\s[^>]*?(?:src|poster)=["'])([^"']+)""", re.I)


def absolutize_media(md_text: str, folder: Path) -> str:
    """Turn bare picture names in a work's text into root addresses.

    Only names with no scheme and no leading slash are touched, and only when
    the file is really there, so an address someone typed in full is left
    exactly as it was."""
    try:
        rel = folder.resolve().relative_to(Path('.').resolve()).as_posix()
    except ValueError:
        return md_text

    def fix(m):
        src = m.group(2)
        if re.match(r'^(?:[a-z]+:|/|#|data:)', src, re.I):
            return m.group(0)
        if not (folder / src).is_file():
            return m.group(0)
        return m.group(1) + '/' + rel + '/' + src

    return _HTML_SRC.sub(fix, _MD_IMAGE.sub(fix, md_text))


def gateway_supporter_count() -> int:
    """People who supported a work through the site's gateway, from the
    database's own count (tip_supporter_count). Nought if it cannot be read:
    the page asks again live."""
    if not SUPABASE_URL or not SUPABASE_SERVICE_KEY:
        return 0
    try:
        req = urllib.request.Request(
            f"{SUPABASE_URL}/rest/v1/rpc/tip_supporter_count", data=b"{}", method="POST",
            headers={"apikey": SUPABASE_SERVICE_KEY, "Authorization": f"Bearer {SUPABASE_SERVICE_KEY}",
                     "Content-Type": "application/json"})
        with urllib.request.urlopen(req, timeout=10) as res:
            return max(0, int(json.loads(res.read().decode("utf-8")) or 0))
    except Exception:
        return 0


def short_work_path(folder_url: str) -> str:
    """main/<section>/.../<creator>/<slug> -> <section>/<creator>/<slug>.

    The work's public address: its section, the folder named after its
    creator, and its own slug. Anything that is not a work folder of that
    shape is returned as it was."""
    parts = folder_url.strip('/').split('/')
    if len(parts) >= 4 and parts[0] == 'main' and parts[1] not in ('creators', 'tags'):
        return f"{parts[1]}/{parts[-2]}/{parts[-1]}"
    return folder_url.strip('/')


def redirect_page(target: str) -> str:
    """A page whose only job is to send the reader on to target, keeping any
    #fragment or ?query they arrived with. Search engines read the canonical
    link and the instant refresh as a permanent move."""
    # The canonical link names the site; the move itself stays on whatever
    # host served the old page (a preview build must not jump to production).
    path = urlparse(target).path or '/'
    t = html.escape(target, quote=True)
    pe = html.escape(path, quote=True)
    return (
        '<!DOCTYPE html><html lang="fa-IR" dir="rtl"><head><meta charset="UTF-8">'
        f'<link rel="canonical" href="{t}">'
        '<meta name="robots" content="noindex, follow">'
        f'<meta http-equiv="refresh" content="0; url={pe}">'
        f'<script>location.replace({json.dumps(path)} + location.search + location.hash);</script>'
        '</head><body></body></html>'
    )
def group_and_sort_posts(posts_list: List[Dict[str, Any]]) -> List[tuple]:
    """Group and sort posts for archive display using unified config."""
    order = ['novel', 'novelette', 'short-story', 'flash-fiction', 'non-fiction', 'magazine']
    groups = defaultdict(list)
    
    for p in posts_list:
        cat = p.get('category', '')
        conf = CATEGORY_CONFIG.get(cat)
        
        if conf:
            norm_cat = conf[2] # The sort group (e.g., 'short-story')
        else:
            # Fallback for legacy categories just in case
            # "novelette" contains "novel", so it has to be tested first.
            if 'novelette' in cat: norm_cat = 'novelette'
            elif 'novel' in cat: norm_cat = 'novel'
            elif 'short-story' in cat: norm_cat = 'short-story'
            elif 'flash-fiction' in cat: norm_cat = 'flash-fiction'
            elif 'non-fiction' in cat or 'essay' in cat: norm_cat = 'non-fiction'
            elif 'magazine' in cat: norm_cat = 'magazine'
            else: continue
            
        groups[norm_cat].append(p)
        
    ordered_groups = []
    for cat in order:
        if cat in groups and len(groups[cat]) > 0:
            ordered_groups.append((cat, groups[cat]))
            
    return ordered_groups

def asset_version() -> str:
    """The content hash of this build's stylesheet and script together.

    It names the service worker's cache (update_service_worker_cache) and is
    stamped onto every page's links to the two files (stamp_asset_versions),
    so a page always asks for exactly the bytes it was built with."""
    hasher = hashlib.md5()
    for path in (Path('css/style.css'), Path('js/main.js')):
        if path.exists():
            hasher.update(path.read_bytes())
    return hasher.hexdigest()[:ASSET_HASH_LENGTH]


# --------------------------------------------------------------------------
# Versioned links to the stylesheet and the script.
#
# Every page used to link plain css/style.css and js/main.js, and the service
# worker had to ask the server on every page whether either had changed --
# measured on a phone in Iran, 0.4 to 2.4 seconds per file per page, with the
# page blank until the stylesheet answered. Each page now links the two files
# with ?v=<the build's hash>. A versioned address never changes its bytes, so
# the worker keeps it and answers from the phone at once; the next deploy
# writes a new hash into every page, and only then is a new copy fetched.
# Pages, not templates, are stamped -- after every page is written -- so no
# render call can forget it.
# --------------------------------------------------------------------------
ASSET_LINK_RE = re.compile(r'(css/style\.css|js/main\.js)(?:\?v=[0-9a-f]*)?(?=["\x27])')
ASSET_STAMP_SKIP_DIRS = {'.git', 'node_modules', '__pycache__', '.vercel', '.claude',
                         'templates', 'asb-backend', 'asb-guard', 'tests', 'vendor'}


def stamp_asset_versions(root: Path = Path('.'), version: str = '') -> int:
    """Write ?v=<version> onto every page's stylesheet and script links.
    Returns the number of pages changed. Idempotent: an old stamp is replaced."""
    version = version or asset_version()
    changed = 0
    for page in root.rglob('*.html'):
        rel_parts = page.relative_to(root).parts
        if any(part in ASSET_STAMP_SKIP_DIRS for part in rel_parts[:-1]):
            continue
        try:
            text = page.read_text(encoding='utf-8')
        except (OSError, UnicodeDecodeError):
            continue
        stamped = ASSET_LINK_RE.sub(lambda m: f"{m.group(1)}?v={version}", text)
        if stamped != text:
            page.write_text(stamped, encoding='utf-8')
            changed += 1
    return changed


def update_service_worker_cache():
    try:
        sw_path = Path('sw.js')
        asset_hash = asset_version()

        heavy = compute_update_severity()

        if sw_path.exists():
            content = sw_path.read_text(encoding='utf-8')
            new_cache_name = f"asb-cache-{asset_hash}"

            content = re.sub(r"const CACHE_NAME = 'asb-cache-[^']+';", f"const CACHE_NAME = '{new_cache_name}';", content)
            content = re.sub(r"const ASSET_VERSION = '[^']*';", f"const ASSET_VERSION = '{asset_hash}';", content)
            content = re.sub(r"const UPDATE_HEAVY = (?:true|false);", f"const UPDATE_HEAVY = {'true' if heavy else 'false'};", content)
            content = re.sub(r"const MOVED_PAGES = \{[^;]*\};", lambda _m: "const MOVED_PAGES = " + json.dumps(MOVED_PAGES, ensure_ascii=False, sort_keys=True) + ";", content)
            sw_path.write_text(content, encoding='utf-8')
            print(f"Service Worker cache updated to: {new_cache_name}")
    except Exception as e:
        print(f"Error updating sw.js: {e}")

# --------------------------------------------------------------------------
# Update severity: how much this build really changed, measured so the
# reader-facing update toast fires only for the heavy redesigns and stays
# silent for the everyday content refreshes.
#
# The snapshot is taken at the very start of the build (every generated file
# still holds last deploy's bytes), and each file is diffed against it with a
# common-head/common-tail trim: for minified CSS that lands within a few
# hundred bytes of the true edit size. Code and templates weigh in full;
# content (story pages, data JSONs) weighs a tenth, so publishing a work is
# never mistaken for a redesign.
# --------------------------------------------------------------------------
HEAVY_UPDATE_BYTES = 20000
UPDATE_SCAN_SKIP_DIRS = {'.git', 'node_modules', '__pycache__', '.vercel',
                         'asb-backend', 'fonts', 'images', 'vendor'}
# The readable worker source is not shipped; edits to its notes must not
# register as a reader-facing change.
UPDATE_SCAN_SKIP_FILES = {'sw.src.js'}
UPDATE_SCAN_SUFFIXES = ('.html', '.json', '.css', '.js')
UPDATE_CODE_WEIGHT_PATHS = ('css/', 'js/', 'templates/', 'sw.js')
BUILD_SEVERITY_SNAPSHOT: Dict[str, bytes] = {}


def capture_build_snapshot() -> None:
    """Remember last deploy's bytes for every generated file. Runs before
    anything is rebuilt; compute_update_severity() diffs against it."""
    BUILD_SEVERITY_SNAPSHOT.clear()
    for p in scan_fingerprint_files():
        try:
            BUILD_SEVERITY_SNAPSHOT[p.as_posix()] = p.read_bytes()
        except OSError:
            pass


def scan_fingerprint_files() -> List[Path]:
    found = []
    for p in Path('.').rglob('*'):
        if p.is_file() and p.suffix.lower() in UPDATE_SCAN_SUFFIXES \
                and p.as_posix() not in UPDATE_SCAN_SKIP_FILES \
                and not any(part in UPDATE_SCAN_SKIP_DIRS for part in p.parts):
            found.append(p)
    return found


def changed_bytes_estimate(old: bytes, new: bytes) -> int:
    """Cheap O(n) diff size: trim the shared head and tail, whatever remains
    in the middle is the edit. A one-line tweak inside a 330KB stylesheet
    measures a few hundred bytes, not the whole file."""
    if old == new:
        return 0
    n = min(len(old), len(new))
    i = 0
    while i < n and old[i] == new[i]:
        i += 1
    j = 0
    while j < (n - i) and old[len(old) - 1 - j] == new[len(new) - 1 - j]:
        j += 1
    return max(len(new) - i - j, 1)


def compute_update_severity() -> bool:
    changed_total = 0
    for p in scan_fingerprint_files():
        rel = p.as_posix()
        try:
            new_bytes = p.read_bytes()
        except OSError:
            continue
        old_bytes = BUILD_SEVERITY_SNAPSHOT.get(rel)
        if old_bytes is None:
            # A file last deploy did not have: a new page or asset arriving.
            weight = 0.1 if not rel.startswith(UPDATE_CODE_WEIGHT_PATHS) else 1.0
            changed_total += int(len(new_bytes) * weight)
        elif old_bytes != new_bytes:
            weight = 0.1 if not rel.startswith(UPDATE_CODE_WEIGHT_PATHS) else 1.0
            changed_total += int(changed_bytes_estimate(old_bytes, new_bytes) * weight)
    heavy = changed_total >= HEAVY_UPDATE_BYTES or Path('HEAVY_UPDATE').exists()
    print(f"Update severity: {'HEAVY' if heavy else 'light'} "
          f"(~{changed_total:,} changed bytes, threshold {HEAVY_UPDATE_BYTES:,})")
    return heavy

def upload_premium_content_to_supabase(slug: str, price: int, chunks: List[str],
                                       special_price: int = 0,
                                       paypal_price_eur_cents: int = 0,
                                       special_paypal_price_eur_cents: int = 0,
                                       price_eur_cents: int = 0,
                                       release_at: str = '') -> None:
    if not SUPABASE_URL or not SUPABASE_SERVICE_KEY:
        print(f"  [!] SUPABASE_URL/SUPABASE_SERVICE_KEY تنظیم نشده — آپلود «{slug}» رد شد.")
        return

    # The worker reads these columns back when a reader picks a tier or a
    # payment lane, so the amount charged is never the one the browser asked
    # for. A work with no special_price in its frontmatter uploads 0, which
    # the worker reads as "no special tier"; a work with no PayPal price
    # uploads 0/0, which the worker reads as "no PayPal lane". Euro amounts
    # travel in cents, the same unit the worker stores orders in.
    body = {"slug": slug, "content_chunks": chunks, "price": price,
            "special_price": special_price,
            "paypal_price_eur_cents": paypal_price_eur_cents,
            "special_paypal_price_eur_cents": special_paypal_price_eur_cents,
            "price_eur_cents": price_eur_cents,
            # The release gate: an upcoming pre-order work carries the exact
            # instant its countdown targets, and the database keeps the text
            # shut until then. Every other work sends null, so a date taken out
            # of the frontmatter also lifts the gate on the next build.
            "release_at": release_at or None}

    def _post(body: bytes):
        req = urllib.request.Request(
            f"{SUPABASE_URL}/rest/v1/premium_contents",
            data=body, method="POST",
            headers={
                "apikey": SUPABASE_SERVICE_KEY,
                "Authorization": f"Bearer {SUPABASE_SERVICE_KEY}",
                "Content-Type": "application/json",
                "Prefer": "resolution=merge-duplicates"
            }
        )
        return urllib.request.urlopen(req)

    def _safe_print(msg: str) -> None:
        """Windows consoles answer a Persian-ASCII mix with a codec error at
           the strangest spots; a status line must never kill the build."""
        try:
            print(msg)
        except UnicodeEncodeError:
            print(msg.encode('ascii', 'replace').decode('ascii'))

    # Each euro column arrived with its own migration, and a build that runs
    # ahead of one would fail the whole upsert on an unknown column -- content
    # must never be held hostage by a payment column. So the price sets are
    # tried newest-first and each refusal drops down to the set before it.
    ladder = [
        (dict(body), "full"),
        ({k: v for k, v in body.items() if k not in ("special_paypal_price_eur_cents", "release_at")},
         "no special euro price"),
        ({"slug": slug, "content_chunks": chunks, "price": price,
          "special_price": special_price}, "no euro price at all"),
    ]
    for i, (row, label) in enumerate(ladder):
        try:
            _post(json.dumps(row).encode('utf-8'))
            note = "" if label == "full" else f" ({label} - migration not applied yet)"
            _safe_print(f"  آپلود موفق: {slug} ({len(chunks)} chunk){note}")
            return
        except urllib.error.HTTPError as e:
            # 400/404 is the unknown-column answer this ladder exists for; a
            # second rung is only worth climbing while the refusal is one.
            if e.code not in (400, 404) or i == len(ladder) - 1:
                _safe_print(f"  [!] upload failed {slug}: {e.code} {e.read().decode('utf-8', errors='ignore')}")
                return



def upload_work_creators_to_supabase(posts: List[Dict[str, Any]]) -> None:
    """نقشه‌ی «هر اثر مالِ کیست» را برای ربات تلگرام بالا می‌فرستد.

    ربات باید بداند کامنتی که روی یک نشانی ثبت شده مالِ کدام اثر است و
    نویسنده و مترجم و ویراستارش چه کسانی‌اند، وگرنه نمی‌تواند تصمیم بگیرد
    این کامنت را برای چه کسی بفرستد. اطلاعاتش همان فرانت‌متر است، پس این‌جا
    فقط منتقلش می‌کنیم — نه چیزی محرمانه است، نه متن اثر.

    نشانی بدون اسلشِ آخر ذخیره می‌شود، چون وُرکر هم نشانی کامنت را همان‌طور
    تمیز می‌کند. اگر این دو یکی نباشند هیچ اثری پیدا نمی‌شود.
    """
    if not SUPABASE_URL or not SUPABASE_SERVICE_KEY:
        return

    rows = []
    for p in posts:
        # Keyed by the folder address, not the short one: the worker finds a
        # comment's work by the address the comment is filed under, and
        # comments stay filed under the folder address (00c-work-key.top.js).
        url = (p.get('storage_path') or p.get('url') or '').rstrip('/')
        if not url or p.get('category') == 'creators':
            continue
        rows.append({
            "url": url,
            "slug": p.get('slug', ''),
            "title": p.get('title', ''),
            "author": p.get('author') or None,
            "translator": p.get('translator') or None,
            "editor": p.get('editor') or None,
            # کاور و وضعیت انتشار آزاد: کارت اثر در پنل پدیدآورندگان با همان
            # چهره‌ای ساخته شود که در کتابخانه سایت دارد.
            "cover": p.get('cover') or '',
            "is_premium": bool(p.get('is_premium', False)),
            # سهم پدیدآورنده از فروش همین اثر، به درصد. از فرانت‌مترِ خودِ
            # اثر خوانده می‌شود (کلید creator_share)؛ اثری که آن را ننویسد
            # سهمی ندارد و خط کیف پولش نیز ساخته نمی‌شود.
            "creator_share": int(p['creator_share']) if p.get('creator_share') is not None else None,
        })

    if not rows:
        return

    # سهم پدیدآورنده از پنل مدیریت هم قابل ویرایش است و آپلود با
    # merge-duplicates هر ستون همراهِ payload را بازنویسی می‌کند. پس پیش از
    # فرستادن، سهم‌های مقداردار پایگاه داده خوانده می‌شود:
    #   • پایگاه داده مقدار ندارد (اثر تازه است) ← سهم فرانت‌متر می‌رود؛
    #   • مقدار پایگاه داده با فرانت‌متر یکی است ← فرستادنش بی‌اثر است؛
    #   • مقدارها فرق دارند ← سهم همراه نمی‌رود و دست ناشر در پنل می‌ماند،
    #     با یک نکته در گزارش ساخت تا فرانت‌متر هم‌سو شود.
    # اگر خود این پرس‌وجو از کار بیفتد، هیچ سهمی همراه نمی‌رود — ندانستن
    # یعنی پرسیدن دوباره در ساخت بعدی، نه پاک‌کردن دست ناشر.
    db_shares = {}
    try:
        req = urllib.request.Request(
            f"{SUPABASE_URL}/rest/v1/work_creators?creator_share=not.is.null&select=slug,creator_share",
            headers={
                "apikey": SUPABASE_SERVICE_KEY,
                "Authorization": f"Bearer {SUPABASE_SERVICE_KEY}",
            }
        )
        with urllib.request.urlopen(req) as res:
            for row in json.loads(res.read().decode('utf-8')):
                if row.get('slug') is not None:
                    db_shares[str(row['slug'])] = row.get('creator_share')
    except Exception as e:
        print(f"  [!] خواندن سهم‌های فعلی ناکام ماند؛ سهم‌ها این بار آپلود نمی‌شوند: {e}")
        db_shares = None

    if db_shares is None:
        # ندانستن، ندانستن است: هیچ سهمی همراه نمی‌رود تا دست ناشر در پنل
        # بماند و ساخت بعدی دوباره بپرسد.
        for row in rows:
            row.pop('creator_share', None)
    else:
        for row in rows:
            fm_share = row.get('creator_share')
            if row['slug'] not in db_shares or db_shares[row['slug']] == fm_share:
                continue
            row.pop('creator_share', None)
            print(f"  [i] سهم «{row['slug']}» از پنل مدیریت ویرایش شده "
                  f"({db_shares[row['slug']]}٪) و با فرانت‌متر ({fm_share}٪) فرق دارد؛ مقدار پنل ماند.")

    # یک آپلودِ PostgREST کلیدهای شیءِ نخست را ملاک همه می‌گیرد و هر بدنه‌ی
    # ناهم‌کلید را با ۴۰۰ PGRST102 رد می‌کند. ردیفی که سهمش می‌ماند و ردیفی که
    # سهمش برداشته شده، پس در یک درخواست جا نمی‌شوند؛ دسته‌دسته فرستاده
    # می‌شوند، یک دسته به ازای هر مجموعهٔ کلید.
    batches: Dict[tuple, List[Dict[str, Any]]] = defaultdict(list)
    for row in rows:
        batches[tuple(sorted(row))].append(row)

    sent = 0
    for group in batches.values():
        req = urllib.request.Request(
            f"{SUPABASE_URL}/rest/v1/work_creators",
            data=json.dumps(group).encode('utf-8'), method="POST",
            headers={
                "apikey": SUPABASE_SERVICE_KEY,
                "Authorization": f"Bearer {SUPABASE_SERVICE_KEY}",
                "Content-Type": "application/json",
                "Prefer": "resolution=merge-duplicates"
            }
        )
        try:
            urllib.request.urlopen(req)
            sent += len(group)
        except urllib.error.HTTPError as e:
            # این یکی نباید ساخت را متوقف کند. اگر جدولش هنوز ساخته نشده باشد
            # یا ستونی کم داشته باشد فقط ربات پدیدآورنده کار نمی‌کند؛ سایت سرِ
            # جایش است.
            print(f"  [!] {len(group)} اثر از نقشه‌ی پدیدآورندگان بالا نرفت: {e.code} "
                  f"{e.read().decode('utf-8', errors='ignore')}")
        except Exception as e:
            print(f"  [!] {len(group)} اثر از نقشه‌ی پدیدآورندگان بالا نرفت: {e}")

    # Prune orphan rows only after a fully successful upload; a partial build must not delete a healthy map.
    if sent == len(rows):
        try:
            req = urllib.request.Request(
                f"{SUPABASE_URL}/rest/v1/work_creators?select=url",
                headers={
                    "apikey": SUPABASE_SERVICE_KEY,
                    "Authorization": f"Bearer {SUPABASE_SERVICE_KEY}",
                }
            )
            with urllib.request.urlopen(req) as res:
                live = {r['url'] for r in json.loads(res.read().decode('utf-8'))}
            orphans = sorted(live - {r['url'] for r in rows})
            if orphans:
                listed = ','.join('"' + u.replace('\\', '\\\\').replace('"', '\\"') + '"' for u in orphans)
                req = urllib.request.Request(
                    f"{SUPABASE_URL}/rest/v1/work_creators?url={quote('in.(' + listed + ')', safe='(),')}",
                    method="DELETE",
                    headers={
                        "apikey": SUPABASE_SERVICE_KEY,
                        "Authorization": f"Bearer {SUPABASE_SERVICE_KEY}",
                    }
                )
                urllib.request.urlopen(req)
                print(f"  pruned {len(orphans)} orphan row(s) from work_creators")
        except Exception as e:
            print(f"  [!] orphan prune failed: {e}")

    if sent:
        print(f"  نقشه‌ی پدیدآورندگان به‌روز شد ({sent} اثر).")


# ==========================================================================
# The creator portfolio
# ==========================================================================

# The four crafts a hand may have worked, in the order the site ranks them.
CREATOR_ROLES = (
    ('نویسنده', 'authored_works'),
    ('مترجم', 'translated_works'),
    ('ویراستار', 'edited_works'),
    ('طراح جلد', 'designed_works'),
)


def build_creator_portfolio(creator: Dict[str, Any]) -> None:
    """Merge a creator's four work lists into one, and count each role.

    The page used to print one stacked section per craft, so a hand with 18
    translations, 11 edits and 2 books read as an endless wall of full-width
    bars with nothing on them but a title. One grid needs one list, and one
    filter bar needs to know how many works each craft holds.

    A work translated AND edited by the same person is one work, not two, so
    the merged list is keyed by URL while each role keeps its own count -- the
    tabs add up to more than «همه‌ی آثار» whenever a hand wore two hats on the
    same book, which is the truth of it rather than a rounding error.
    """
    merged: Dict[str, Dict[str, Any]] = {}
    for role, key in CREATOR_ROLES:
        for work in creator[key]:
            url = work.get('url') or work.get('slug') or work.get('title') or ''
            row = merged.get(url)
            if row:
                row['roles'].append(role)
                continue
            # The byline names the pen, not this hand. When the creator is the
            # only author there is nothing left to say, so the line is dropped
            # rather than repeating the page's own headline back at the reader.
            everyone = [n.strip() for n in
                        re.split(r'[،,]', str(work.get('authors_plain') or '')) if n.strip()]
            merged[url] = {
                'url': work.get('url', ''),
                'title': work.get('title', ''),
                'cover': work.get('cover') or work.get('image') or '',
                'category': work.get('category_title') or '',
                'byline': '، '.join(n for n in everyone if n != creator['name']),
                'roles': [role],
                'sort_key': str(work.get('date') or ''),
            }

    rows = sorted(merged.values(), key=lambda r: r['sort_key'], reverse=True)
    for row in rows:
        row['roles_attr'] = ' '.join(row['roles'])
        row['role_label'] = ' · '.join(row['roles'])

    counts = [{'role': role, 'count': len(creator[key])}
              for role, key in CREATOR_ROLES if creator[key]]
    # Busiest craft first: the tab bar is a map of where this hand actually
    # works, and a rank order would bury the 18 translations under the 2 books.
    counts.sort(key=lambda c: (-c['count'],
                               [r for r, _ in CREATOR_ROLES].index(c['role'])))

    creator['portfolio'] = rows
    creator['portfolio_total'] = len(rows)
    creator['role_counts'] = counts


# ==========================================================================
# Core Static Site Generator Engine
# ==========================================================================

def collection_page_state(posts) -> dict:
    """Decide how a collection page presents itself to search engines.

    The category list is fixed, so a still-empty shelf renders with nothing on
    it. Answering `noindex` and staying out of the sitemap keeps that page out
    of search until its first published work arrives; both read the same list
    the page renders, so they flip back automatically.
    """
    has_works = bool(posts)
    return {'noindex': not has_works, 'in_sitemap': has_works}


def build_site() -> None:
    print("Starting build process for ASB Publishing...")
    # Last deploy's bytes, before anything is rebuilt: the baseline the
    # update-severity check in update_service_worker_cache() diffs against.
    capture_build_snapshot()
    build_stylesheet()
    build_javascript()
    build_service_worker()
    build_vendor()

    categories: Dict[str, List[Dict[str, Any]]] = defaultdict(list)
    tags_map: Dict[str, List[Dict[str, Any]]] = defaultdict(list)
    all_posts: List[Dict[str, Any]] = [] 
    build_errors: List[tuple] = []

    # Freeze the paragraph ids before anything is rendered. This was imported at
    # the top of the file and never called, so ids fell back to an md5 of the
    # paragraph text -- and editing a single comma silently destroyed every
    # reader's highlights, notes and bookmarks on that paragraph.
    try:
        assign_permanent_ids()
    except Exception as e:
        print(f"[!] assign_permanent_ids failed: {e}")
    search_index: List[Dict[str, Any]] = [] 
    sitemap_urls: List[str] = [''] 
    # A sitemap's lastmod is a promise about the content, not about the
    # deploy. Every URL used to carry the build's own date, so each day's
    # deploy told Google all 118 pages had changed -- and a crawler learns to
    # discount the whole file. The date now comes from the work itself (its
    # Jalali frontmatter date) or from the newest work an archive lists; a
    # page with no content date carries no lastmod rather than a false one.
    sitemap_lastmods: Dict[str, str] = {}

    def add_sitemap(url: str, date_str: str = '') -> None:
        if url not in sitemap_urls:
            sitemap_urls.append(url)
        if not date_str:
            return
        iso, _ = parse_release(date_str, '00:00')
        if iso:
            day = iso[:10]
            if day > sitemap_lastmods.get(url, ''):
                sitemap_lastmods[url] = day
    
    # Creator Management Dictionary
    creators_dict: Dict[str, Dict[str, Any]] = {}
    
    # Cache list to hold parsed markdown data for Two-Phase Rendering
    parsed_files_cache: List[Dict[str, Any]] = []
    
    root_abs = Path('.').resolve()
    
    # ----------------------------------------------------------------------
    # PHASE 1: Parse all Markdown files & Extract Metadata
    # ----------------------------------------------------------------------
    for md_path in MAIN_DIR.rglob('*.md'):
        try:
            with open(md_path, 'r', encoding='utf-8-sig') as f:
                post = frontmatter.load(f)
            
            # --- SECURITY GATEKEEPER & CONTENT SPLITTER ---
            is_premium = post.get('premium', False)
            release_iso, is_upcoming = parse_release(
                post.get('release_date', ''), post.get('release_time', '20:00'))
            preorder_price = post.get('preorder_price', 0)
            base_price = post.get('price', 0) or 0

            # A sale is the same shape as a preorder: a lower price for a while.
            # sale_until is optional; without it the sale runs until the line is
            # taken out of the frontmatter. The price must actually be lower, so
            # a typo cannot quietly raise it.
            sale_price = post.get('sale_price', 0) or 0
            sale_until = fm_text(post, 'sale_until')
            sale_open = parse_release(sale_until, '23:59')[1] if sale_until else True
            is_on_sale = bool(is_premium and sale_price and not is_upcoming
                              and sale_open and 0 < sale_price < base_price)
            sale_percent = round((base_price - sale_price) * 100 / base_price) if is_on_sale else 0

            if is_upcoming and preorder_price:
                active_price = preorder_price
            elif is_on_sale:
                active_price = sale_price
            else:
                active_price = base_price
            # The higher tier is a per-work decision, read from the frontmatter
            # alone. No fallback multiplier: a work that sets no special_price
            # simply has no special tier, and the paywall shows one price.
            special_price = post.get('special_price', 0) or 0
            # The euro lane is the same shape as the rial one, and it has to
            # be: a pre-order that ends its discount in tomans but not in euros
            # leaves the buyer abroad paying the launch price for ever. In the
            # frontmatter `paypal_price` is the euro list price and
            # `preorder_paypal_price` the discounted one, exactly like `price`
            # and `preorder_price`. Downstream, the templates and the two euro
            # columns keep their old names: `paypal_price` is what a buyer is
            # asked to pay right now, `price_eur` the list price it is cut from.
            paypal_price_list = post.get('paypal_price', 0) or 0
            preorder_paypal_price = post.get('preorder_paypal_price', 0) or 0
            # A frontmatter that names only the discounted figure still means
            # something after release: the discount becomes the price. Without
            # this the euro lane would quietly switch itself off at the release
            # build, because an empty list price is read as "no PayPal here".
            paypal_price_list = paypal_price_list or preorder_paypal_price
            # The special tier has a euro price of its own. Like the rial one
            # it has no pre-order discount -- the discount is a launch offer on
            # a single price, not on a choice between two -- so this figure
            # means the same thing before and after the release build.
            # A "support more" tier that asks less than the base is a typo, and
            # the same guard the sale price gets: better a quiet drop and a
            # warning than a launch price charged to the most generous reader.
            special_paypal_price = post.get('special_paypal_price', 0) or 0
            if special_paypal_price and paypal_price_list and \
                    float(special_paypal_price) <= float(paypal_price_list):
                print(f"  [!] {md_path}: «special_paypal_price» ({special_paypal_price}) از "
                      f"«paypal_price» ({paypal_price_list}) کم‌تر یا برابر — سطحِ ویژه‌ی یورو نادیده گرفته شد.")
                special_paypal_price = 0
            has_paypal = bool(post.get('paypal', False))
            if not has_paypal:
                special_paypal_price = 0
            if is_upcoming and preorder_paypal_price:
                active_paypal_price = preorder_paypal_price
            else:
                active_paypal_price = paypal_price_list
            raw_md_content = post.content
            # A picture may be named by its file alone (![...](image1.jpg)):
            # it is kept beside the work's index.md, so the name is made a full
            # address here. The page is read at its short address, where a bare
            # name would point at a folder that holds no pictures.
            raw_md_content = absolutize_media(raw_md_content, md_path.parent)
            
            # Identify specific categories to bypass the landing gate (Creators & Magazine)
            temp_cat = fm_text(post, 'category').lower()
            is_excluded_from_gate = 'creators' in str(md_path) or 'magazine' in str(md_path) or 'magazine' in temp_cat or 'creators' in temp_cat
            
            # 1. Split Intro (Landing) and Story (E-Reader)
            ereader_marker = '<!-- EREADER-START -->'
            intro_md = ""
            story_md = raw_md_content
            
            # Apply the split ONLY to Novels, Short Stories, Flash Fiction, and Essays
            excerpt_start = '<' + '!-- EXCERPT-START --' + '>'
            excerpt_end = '<' + '!-- EXCERPT-END --' + '>'
            excerpt_md = ""
            if not is_excluded_from_gate and ereader_marker in raw_md_content:
                parts = raw_md_content.split(ereader_marker, 1)
                intro_md = parts[0].strip()
                story_md = parts[1].strip()
                if excerpt_start in story_md and excerpt_end in story_md:
                    after = story_md.split(excerpt_start, 1)[1]
                    excerpt_md = after.split(excerpt_end, 1)[0].strip()
                    excerpt_md = strip_paragraph_ids(excerpt_md)
                    excerpt_md = re.sub(r'\[\^[^\]]+\]', '', excerpt_md).strip()
                story_md = story_md.replace(excerpt_start, '', 1).replace(excerpt_end, '', 1).strip()

            # 1b. Frontmatter excerpts -- the preorder's `excerpts:` list, on a
            #     story page. Each entry becomes one leaf of the flippable
            #     carousel on the page (below the fold of the reader chrome).
            #     Frontmatter wins; the in-text EXCERPT markers stay as the
            #     fallback so already-published works keep rendering until the
            #     editor migrates them, one file at a time.
            excerpt_panels = []
            fm_excerpts = post.get('excerpts', []) or []
            if isinstance(fm_excerpts, list):
                for ex in fm_excerpts:
                    if not isinstance(ex, dict):
                        continue
                    ex_text = str(ex.get('text', '') or '').strip()
                    if not ex_text:
                        continue
                    ex_text = strip_paragraph_ids(ex_text)
                    # The same cleaning the in-text excerpt gets: paragraph
                    # ids are reader plumbing and footnote references would
                    # point at notes that live in the full text.
                    ex_text = re.sub(r'\[\^[^\]]+\]', '', ex_text).strip()
                    # Each line the editor wrote is its own paragraph: the
                    # dialogue lines of a scene arrive one per line, and
                    # markdown would weld them into one run-on paragraph
                    # (single newlines are soft breaks). Blank lines are
                    # normalised away, real breaks are doubled.
                    ex_text = '\n\n'.join(ln.strip() for ln in ex_text.splitlines() if ln.strip())
                    md_processor.reset()
                    excerpt_panels.append({
                        'html': md_processor.convert(ex_text),
                        'source': str(ex.get('source', '') or '').strip(),
                    })

            # 2. Premium Paywall Gatekeeper (Applies ONLY to the Story chunk)
            paywall_marker = '<' + '!-- PAYWALL --' + '>'
            paywall_split = 'ASBPAYWALLSPLITPOINT'
            has_paywall = bool(is_premium and paywall_marker in story_md)
            # Set when the marker is missing and the text was withheld; the
            # premium-upload step further down reads it so the same file is
            # not reported twice in one build.
            blocked_for_missing_paywall = False

            # Soft paywall: a FREE MAGAZINE piece may cut its own text at the
            # marker (editorial decision: magazine only -- never stories, never
            # premium). The words are never withheld -- they stay in the page
            # for search engines and for readers without JavaScript -- and the
            # visual cut is applied by CSS (see 09-paywall.css, soft-paywall).
            has_soft_paywall = False
            soft_split = 'ASBSOFTSPLITPOINT'

            if has_paywall:
                story_md = story_md.replace(paywall_marker, '\n\n' + paywall_split + '\n\n', 1)
            elif is_premium:
                # A paid work with no paywall marker would publish whole, so
                # the text is withheld -- but what the reader meets is not an
                # alarm. The technical truth (the missing marker, the file,
                # the fix) belongs to the build terminal, where the editor
                # can act on it; the page says only that the work is on its
                # way, politely, in the site's own note voice.
                blocked_for_missing_paywall = True
                story_md = (
                    "/// note | در حال آماده‌سازی\n"
                    "این اثر در حال بازبینی در تحریریه‌ی نشر اسب است و به‌زودی در دسترس قرار می‌گیرد.\n"
                    "///"
                )
                # And said out loud where the person building the site will
                # see it, so it is caught before anyone reads it on the live
                # page.
                print(f"\n[خطای دیوار پرداخت] {md_path.name}")
                print("  اثر پولی است اما <!-- PAYWALL --> ندارد. متن اثر موقتاً مسدود شد.")
                build_errors.append((md_path, "نشانه‌ی <!-- PAYWALL --> در متن پیدا نشد"))
            elif paywall_marker in story_md and ('magazine' in str(md_path) or 'magazine' in temp_cat):
                # A free magazine piece asking for the soft cut: split at the
                # marker so the CSS layer can gate the second half visually.
                # Stories and premium works never reach this branch.
                has_soft_paywall = True
                story_md = story_md.replace(paywall_marker, '\n\n' + soft_split + '\n\n', 1)

            # 3. Convert both sections to HTML separately
            md_processor.reset()
            intro_html = md_processor.convert(intro_md)
            
            md_processor.reset()
            raw_story_html = md_processor.convert(story_md)
            excerpt_html = ""
            if excerpt_md:
                md_processor.reset()
                excerpt_html = md_processor.convert(excerpt_md)
            paid_html = ""
            
            # Extract book_id from frontmatter (Fallback to URL slug if missing)
            book_id = fm_text(post, 'book_id')
            if not book_id:
                # Fallback temporary logic to prevent breaking existing files
                book_id = get_clean_url(os.path.relpath(md_path.with_suffix('.html').resolve(), root_abs).replace('\\', '/'))

            # --- FALLBACK: Inject temporary IDs for paragraphs missing permanent IDs ---
            def inject_fallback_id(match):
                p_attrs = match.group(1)
                p_content = match.group(2)
                
                if 'id=' in p_attrs:
                    return match.group(0)
                    
                text_to_hash = re.sub(r'<[^>]+>', '', p_content).strip().encode('utf-8')
                if not text_to_hash:
                    text_to_hash = p_content.encode('utf-8')
                    
                p_hash = hashlib.md5(text_to_hash).hexdigest()[:PARAGRAPH_ID_LENGTH]
                return f'<p{p_attrs} id="p-temp-{p_hash}">{p_content}</p>'

            raw_story_html = re.sub(r'<p([^>]*)>(.*?)</p>', inject_fallback_id, raw_story_html, flags=re.DOTALL)
            if paid_html:
                paid_html = re.sub(r'<p([^>]*)>(.*?)</p>', inject_fallback_id, paid_html, flags=re.DOTALL)
            # ---------------------------------------------------------
            
            # A letter (or any quoted text) of several paragraphs is written as
            # one '>' line per paragraph, each with its own id line under it,
            # which Markdown turns into a row of separate quotes -- the ochre
            # bar broke between every paragraph. Quotes that follow one another
            # with nothing between them are one quote: join them.
            raw_story_html = merge_adjacent_blockquotes(raw_story_html)
            if paid_html:
                paid_html = merge_adjacent_blockquotes(paid_html)

            # --- Interactive Footnotes Tooltip Injection (Powered by BeautifulSoup) ---
            soup = BeautifulSoup(raw_story_html, 'html.parser')
            en_to_fa = str.maketrans('0123456789', '۰۱۲۳۴۵۶۷۸۹')
            
            for sup in soup.find_all('sup'):
                a_tag = sup.find('a', class_='footnote-ref')
                if a_tag and a_tag.string:
                    a_tag.string = a_tag.string.translate(en_to_fa)
            
            footnote_div = soup.find('div', class_='footnote')
            if footnote_div:
                fn_items = footnote_div.find_all('li')
                
                title_tag = soup.new_tag('h3')
                title_tag.string = 'پانویس' if len(fn_items) == 1 else 'پانویس‌ها'
                footnote_div.insert(0, title_tag)
                
                for li in fn_items:
                    li['dir'] = text_direction(li.get_text())
                    fn_id = li.get('id')
                    if not fn_id: 
                        continue
                    
                    backlink = li.find('a', class_='footnote-backref')
                    if backlink:
                        backlink.extract()

                    # The tooltip bubble is plain text (textContent), so any
                    # inline tag markdown left in the footnote -- <em> around a
                    # book title, <strong>, a link -- must not survive here.
                    # Serialising the contents str()s each tag back into the
                    # attribute and it shows up literally on hover. Only the
                    # words go in; the footnote list keeps the full markup.
                    raw_text = li.p.get_text() if li.p else li.get_text()
                    clean_text = ' '.join(raw_text.split()).replace('"', '&quot;')

                    if backlink:
                        # The extension stamps the title with Latin digits (%d),
                        # but the site reads in Persian: the title is rebuilt here
                        # from the backlink's own target -- #fnref-166 yields
                        # «بازگشتن به عدد توک ۱۶۶ در متن» -- so the digits come
                        # out Persian and the spacing is exact by construction.
                        fn_num = (backlink.get('href') or '').rsplit('-', 1)[-1]
                        backlink['title'] = f'بازگشتن به عدد توک {to_persian_digits(fn_num)} در متن'
                        if li.p:
                            li.p.append(backlink)
                        else:
                            li.append(backlink)
                        
                    ref_link = soup.find('a', href=f'#{fn_id}')
                    if ref_link:
                        ref_link['data-tooltip'] = clean_text

            # --- A note on the title (front matter `title_note`) ---
            # The title is not part of the text, so its note takes no number:
            # it is marked with a star, the way printed books mark a title's
            # note, and stands first in the list. The numbered notes keep
            # their own count from ۱.
            title_note = fm_text(post, 'title_note')
            if title_note:
                if not footnote_div:
                    footnote_div = soup.new_tag('div', attrs={'class': 'footnote'})
                    heading = soup.new_tag('h3')
                    footnote_div.append(heading)
                    footnote_div.append(soup.new_tag('ol'))
                    soup.append(footnote_div)
                note_list = footnote_div.find('ol')
                if note_list is None:
                    note_list = soup.new_tag('ol')
                    footnote_div.append(note_list)
                note_li = soup.new_tag('li', attrs={'id': 'fn-title', 'class': 'title-note',
                                                    'dir': text_direction(title_note)})
                note_p = soup.new_tag('p')
                note_p.string = title_note
                note_li.append(note_p)
                note_list.insert(0, note_li)
                count = len(note_list.find_all('li', recursive=False))
                footnote_div.find('h3').string = 'پانویس' if count == 1 else 'پانویس‌ها'

            # --- Clean Architecture for Sources ---
            SOURCES_HEADINGS = ['سرچشمه‌ها', 'سرچشمه', 'کتابنامه', 'کتاب‌نامه', 'منابع']
            sources_heading = soup.find(lambda tag: tag.name in ['h2', 'h3', 'h4'] and any(w in tag.get_text() for w in SOURCES_HEADINGS))

            if sources_heading:
                if footnote_div:
                    sources_heading.insert_before(footnote_div)

                wrapper = soup.new_tag('div', attrs={'class': 'sources-container'})
                sources_heading.insert_before(wrapper)
                wrapper.append(sources_heading)

                while wrapper.next_sibling:
                    wrapper.append(wrapper.next_sibling)

                # Not just list items. A bibliography is usually written as plain
                # paragraphs, and without a direction those lines stay in the
                # Persian run: justified, stretched, with the full stop thrown to
                # the wrong end of the line.
                for item in wrapper.find_all(['li', 'p']):
                    item['dir'] = text_direction(item.get_text())

            for container in soup.select('.footnote, .sources-container'):
                for p_tag in container.find_all('p'):
                    if p_tag.get('id', '').startswith('p-temp-'):
                        del p_tag['id']

            for cap in soup.find_all('blockquote'):
                prev = cap.find_previous_sibling()
                if not prev:
                    continue
                img = None
                if prev.name == 'img':
                    img = prev
                elif prev.name == 'p':
                    imgs = prev.find_all('img')
                    if len(imgs) == 1 and not prev.get_text(strip=True):
                        img = imgs[0]
                if not img:
                    continue
                figure = soup.new_tag('figure', attrs={'class': 'figure'})
                caption = soup.new_tag('figcaption', attrs={'class': 'figure-caption'})
                inner = cap.find('p')
                for child in list((inner or cap).contents):
                    caption.append(child.extract())
                prev.insert_before(figure)
                figure.append(img.extract())
                figure.append(caption)
                cap.decompose()
                if prev.name == 'p' and not prev.get_text(strip=True) and not prev.find('img'):
                    prev.decompose()
            if has_paywall:
                cut = None
                for candidate in soup.find_all('p'):
                    if candidate.get_text(strip=True) == paywall_split:
                        cut = candidate
                        break
                if cut is None:
                    soup.clear()
                    print(f"  [!] {md_path}: نشانه‌ی دیوار پرداخت در HTML پیدا نشد؛ رندر متن مسدود شد.")
                    # Blanking the page is the safe half of the answer; it is
                    # only safe if the person building the site is told. Without
                    # this line the build ends green and a story page ships with
                    # no text at all, while the paid rows in Supabase quietly
                    # keep whatever the last good build put there.
                    build_errors.append((md_path, "the <!-- PAYWALL --> marker did not survive into the HTML"))
                else:
                    tail = []
                    node = cut
                    while node is not None and node is not soup:
                        while node.next_sibling is not None:
                            tail.append(node.next_sibling.extract())
                        node = node.parent
                    cut.decompose()
                    paid_html = ''.join(str(part) for part in tail).strip()

            elif has_soft_paywall:
                # The soft cut uses the same walk as the hard one above, but the
                # tail's fate is the opposite: nothing is withheld. Every node
                # after the marker moves inside a fade wrapper, the CTA rides at
                # its bottom, and the wrapper returns to the page exactly where
                # the tail used to sit. The text stays readable in the DOM --
                # the visual gate is CSS alone (09-paywall.css, soft-paywall).
                cut = None
                for candidate in soup.find_all('p'):
                    if candidate.get_text(strip=True) == soft_split:
                        cut = candidate
                        break
                if cut is not None:
                    tail = []
                    node = cut
                    while node is not None and node is not soup:
                        while node.next_sibling is not None:
                            tail.append(node.next_sibling.extract())
                        node = node.parent
                    fade = soup.new_tag('div', attrs={'class': 'soft-paywall-fade'})
                    for part in tail:
                        fade.append(part)
                    cta = soup.new_tag('div', attrs={'class': 'soft-paywall-cta asb-gate-box'})
                    # The gate asks for an account, so the badge draws a person.
                    cta_icon = BeautifulSoup(
                        '<div class="gate-icon-badge">'
                        '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" '
                        'stroke-linecap="round" stroke-linejoin="round">'
                        '<path d="M20 21v-2a4 4 0 0 0-4-4H8a4 4 0 0 0-4 4v2"></path>'
                        '<circle cx="12" cy="7" r="4"></circle>'
                        '</svg></div>', 'html.parser')
                    cta.append(cta_icon.div)
                    cta_desc = soup.new_tag('p', attrs={'class': 'soft-paywall-cta-desc'})
                    cta_desc.string = 'برای ادامه‌ی خواندن لطفاً وارد شوید یا ثبت‌نام کنید.'
                    cta_btn = soup.new_tag('a', attrs={'href': '#login', 'class': 'soft-paywall-cta-btn'})
                    cta_btn.string = 'ورود | ثبت‌نام'
                    cta.append(cta_desc)
                    cta.append(cta_btn)
                    # The CTA is a SIBLING after the fade, not a child: the
                    # fade's mask-image fades EVERYTHING inside it, and an
                    # absolutely-positioned child contributes no height, so a
                    # short tail used to clip and ghost the CTA. In normal
                    # flow the CTA always renders at its own full size.
                    cut.insert_before(fade)
                    cut.insert_before(cta)
                    cut.decompose()
                    # The fade div breaks the story's p+p sibling chain: the
                    # tail's first paragraph would print flush even though it
                    # continues the paragraph run the marker interrupted. If
                    # the block before the cut is a paragraph, tag the tail's
                    # first element child (itself a paragraph) so the CSS
                    # restores its first-line indent.
                    _prev = fade.previous_sibling
                    while _prev is not None and getattr(_prev, 'name', None) is None:
                        _prev = _prev.previous_sibling
                    _first_kid = None
                    for _kid in fade.children:
                        if getattr(_kid, 'name', None) is not None:
                            _first_kid = _kid
                            break
                    if _prev is not None and _prev.name == 'p' and _first_kid is not None and _first_kid.name == 'p':
                        _first_kid['class'] = (_first_kid.get('class') or []) + ['cont-para']

            raw_story_html = str(soup)
            html_content = raw_story_html
            if is_upcoming and not is_premium:
                final_content_to_render = ""
            else:
                final_content_to_render = html_content

            # Extract Frontmatter Metadata
            title = post.get('title', 'Untitled')
            slug = fm_text(post, 'slug', md_path.stem)
            series = post.get('series')
            language = fm_text(post, 'language', 'fa')
            
            author_raw = fm_text(post, 'author')
            # چند نویسنده را با کاما جدا کن
            author_list = [a.strip() for a in author_raw.split(',') if a.strip()] if author_raw else []
            author = author_list[0] if author_list else ''  # نویسنده‌ی اول برای سازگاری
            authors_plain = '، '.join(author_list)  # همه‌ی نویسندگان با ویرگول، برای کارت‌ها و «نوشته‌ی»
            translator = fm_text(post, 'translator')
            editor = fm_text(post, 'editor')
            designer = fm_text(post, 'designer')
            
            clean_text_for_reading = re.sub(r'<[^>]+>', '', raw_md_content)
            # Kramdown's attribute-list lines -- {: .text-center .small #p-5a6bcdce }
            # -- are written by freeze_ids so a paragraph keeps its anchor across
            # builds. They are markup, not prose, and counted as words they added
            # nine minutes to a two-hundred-and-forty-eight minute book.
            clean_text_for_reading = re.sub(r'\{:[^}]*\}', '', clean_text_for_reading)
            word_count = len(clean_text_for_reading.split())
            rt_int = max(1, round(word_count / WORDS_PER_MINUTE))
            
            reading_time = f"زمان مطالعه: {reading_time_of(rt_int)}"
            
            # --- Smart Cover & Author Image Logic ---
            raw_cover = fm_text(post, 'cover')
            raw_image = fm_text(post, 'image')

            def resolve_asset_path(raw):
                # A leading slash speaks from the site root, not from beside
                # the .md file. Joined literally, '/images/x.jpg' once became
                # a drive-root path (C:\images\...) on Windows, and the
                # site-root relpath then walked out of the repository five
                # times -- which is how 'https://www.asbpub.ir/../../..'
                # ended up inside og:image and the JSON-LD.
                if not raw:
                    return None
                if raw.startswith('/'):
                    return (root_abs / raw.lstrip('/')).resolve()
                return (md_path.parent / raw).resolve()

            cover_abs = None
            if raw_cover:
                cover_abs = resolve_asset_path(raw_cover)
                # A cover declared but not yet on disk -- a Persian cover still
                # with its designer -- must not become a broken <img> on the
                # landing page. The template renders its "soon" frame instead,
                # and the file drops in whenever it arrives.
                if not cover_abs.exists():
                    cover_abs = None

            image_abs = None
            if raw_image:
                # 1. Root-relative: straight from the site root, and only if
                #    the file is really there.
                if raw_image.startswith('/'):
                    candidate = (root_abs / raw_image.lstrip('/')).resolve()
                    if candidate.exists():
                        image_abs = candidate
                # 2. Smart Lookup: check if the image is right next to the .md
                #    file, then in the parent folder (shared author image).
                # 3. A declared image that is nowhere on disk yields no URL at
                #    all -- the same rule the cover follows -- so no broken
                #    reference ships in the SEO tags.
                else:
                    if (md_path.parent / raw_image).exists():
                        image_abs = (md_path.parent / raw_image).resolve()
                    elif (md_path.parent.parent / raw_image).exists():
                        image_abs = (md_path.parent.parent / raw_image).resolve()
                    else:
                        image_abs = None
                    
            # Fallbacks
            if not cover_abs and image_abs: cover_abs = image_abs
            if not image_abs and cover_abs: image_abs = cover_abs
                
            template_image = os.path.relpath(image_abs, md_path.parent).replace('\\', '/') if image_abs else ''
            
            date = fm_text(post, 'date')
            date_iso = iso_date(date)
            formatted_date = format_persian_date(date)
            
            # Segregate Tags by Language for CSS targeting
            tags = post.get('tags', [])
            if isinstance(tags, str): tags = [t.strip() for t in tags.split(',')]
            tags_en = [t for t in tags if is_english(t)]
            tags_fa = [t for t in tags if not is_english(t)]
                
            # Smart Category Routing & Normalization (Handles Nested Dirs)
            parts = md_path.parts
            if len(parts) >= 4 and parts[0] == str(MAIN_DIR):
                folder_category = f"{parts[1]}/{parts[2]}"
            elif len(parts) >= 3 and parts[0] == str(MAIN_DIR):
                folder_category = parts[1]
            else:
                folder_category = parts[1] if len(parts) >= 2 else ''
                
            category_raw = post.get('category', folder_category)
            category = category_raw.strip().lower() if isinstance(category_raw, str) else category_raw
            
            # Auto-correct legacy or mistyped frontmatter categories
            # Handle Flash Fiction
            if category == 'flash-fiction' or 'flash-fiction/single' in category:
                if 'collection' in folder_category:
                    category = 'flash-fiction/collection'
                else:
                    category = 'flash-fiction/single'
            
            # Handle Short Story
            elif category == 'short-story' or 'short-story/single' in category:
                if 'collection' in folder_category:
                    category = 'short-story/collection'
                else:
                    category = 'short-story/single'

            # Handle Non-Fiction (Legacy Essay routing)
            elif 'essay' in category and 'non-fiction' not in category:
                if 'collection' in folder_category or 'collection' in category:
                    category = 'non-fiction/essay/collection'
                else:
                    category = 'non-fiction/essay/single'
            
            # Clean URL Generation
            depth = len(parts) - 1
            base_path = '../' * depth
            
            html_path = md_path.with_suffix('.html')
            html_abs = html_path.resolve()
            rel_path_to_post_from_root = os.path.relpath(html_abs, root_abs).replace('\\', '/')
            clean_url_from_root = get_clean_url(rel_path_to_post_from_root)
            # Short addresses (2026-11-26): a work lives at /section/creator/slug
            # (/non-fiction/paul-auster/the-story-of-my-typewriter), not at the
            # folder it is kept in (/main/non-fiction/essay/single/...). The
            # folder path stays the work's identity -- its views, likes,
            # comments, highlights and offline copy are filed under it -- and
            # is handed to the page as storage_path. The old address answers
            # with a permanent redirect (vercel.json, and a redirect page here
            # for any work vercel.json does not list yet).
            storage_path = f"/{clean_url_from_root}"
            legacy_html_path = html_path
            short_rel = short_work_path(clean_url_from_root)
            html_path = Path(short_rel) / 'index.html'
            # Root-absolute: the same page is saved for offline reading under
            # both its addresses, and a relative base would point its styles
            # and scripts at the wrong folder under one of them.
            base_path = '/'
            MOVED_PAGES[f"/{short_rel}"] = storage_path
            clean_url_from_root = short_rel
            canonical_url = f"{SITE_URL}/{clean_url_from_root}"
            
            rel_path_to_cover_from_root = os.path.relpath(cover_abs, root_abs).replace('\\', '/') if cover_abs else ''
            rel_path_to_image_from_root = os.path.relpath(image_abs, root_abs).replace('\\', '/') if image_abs else ''
            
            root_post_url = f"/{clean_url_from_root}"
            root_cover_url = f"/{rel_path_to_cover_from_root}" if rel_path_to_cover_from_root else ''
            root_image_url = f"/{rel_path_to_image_from_root}" if rel_path_to_image_from_root else ''
            
            # The landing page carries two more images of its own: the
            # publisher's original cover beside the Persian one, and a
            # photograph of the author. Both are named next to the .md file,
            # exactly like the cover, and are turned into site-root paths the
            # same way -- so a work in one folder and a work in another both
            # come out with a path that works from any page.
            def landing_asset_url(field_name):
                raw = fm_text(post, field_name)
                if not raw:
                    return ''
                asset = md_path.parent / raw
                # Same rule as the cover: a named asset that is not on disk
                # yields no URL at all, so the template hides its block instead
                # of shipping a reference to a 404.
                if not asset.exists():
                    return ''
                return '/' + os.path.relpath(asset.resolve(), root_abs).replace('\\', '/')

            original_cover_url = landing_asset_url('original_cover')
            creator_portrait_url = landing_asset_url('creator_portrait')
            doors_image_url = landing_asset_url('doors_image')
            landing_theme = sanitize_theme(post.get('theme'))

            # Absolute URL reserved strictly for SEO tags, NOT for UI loading
            absolute_cover_url = f"{SITE_URL}{root_cover_url}" if root_cover_url else ''
            absolute_image_url = f"{SITE_URL}{root_image_url}" if root_image_url else ''
            
            # ==================================================================
            # >>> CREATORS BRANCH LOGIC <<<
            # Intercept creator profiles to build identity entities instead of stories
            # ==================================================================
            if category == 'creators':
                slug = fm_text(post, 'slug', md_path.stem)
                creator_name = fm_text(post, 'name', title)

                # The badge row keeps the craft's own hierarchy no matter how
                # the .md happens to list them: author -> translator -> editor
                # -> cover designer; anything else trails in the order given.
                ROLE_HIERARCHY = ['نویسنده', 'مترجم', 'ویراستار', 'طراح جلد']
                creator_roles = list(post.get('roles', []) or [])
                creator_roles.sort(
                    key=lambda r: ROLE_HIERARCHY.index(r)
                    if r in ROLE_HIERARCHY else len(ROLE_HIERARCHY))

                socials = post.get('socials', {}) or {}
                # sameAs در داده‌های ساخت‌یافته باید همان پیوندهای روی صفحه
                # باشد؛ ترتیب، ترتیبِ ردیفِ آیکون‌ها در قالب است.
                same_as = [socials[key] for key in
                           ('website', 'x', 'telegram', 'instagram',
                            'facebook', 'goodreads', 'linkedin')
                           if socials.get(key)]
                # The person's Wikidata and Wikipedia pages: never shown on the
                # page, only named in the structured data, so search engines
                # and AI assistants know which writer this is.
                wiki_pages = post.get('wikipedia') or []
                if isinstance(wiki_pages, str):
                    wiki_pages = [wiki_pages]
                for extra in [post.get('wikidata')] + list(wiki_pages):
                    if extra and extra not in same_as:
                        same_as.append(extra)

                creators_dict[creator_name] = {
                    'name': creator_name,
                    'slug': slug,
                    'image': absolute_image_url,
                    'roles': creator_roles,
                    'socials': socials,
                    'same_as': same_as,
                    'bio': html_content,
                    # quote(): a Persian slug is legal in an href, but the
                    # structured data and the og:url want a URL that survives
                    # every parser byte for byte.
                    'canonical_url': f"{SITE_URL}/creators/{quote(slug)}",
                    'translated_works': [],
                    'authored_works': [],
                    'edited_works': [],
                    'designed_works': []
                }
                continue # Skip adding creator profiles to normal post arrays
            
            # ==================================================================
            # STANDARD POST LOGIC (Stories, magazine, etc.)
            # ==================================================================
            add_sitemap(clean_url_from_root, date)
            # The home page is a list of the newest works, so its honest
            # lastmod is the newest work on it.
            add_sitemap('', date)
            
            # Smart Access & Monetization Metadata extraction
            raw_summary = fm_text(post, 'summary')
            if raw_summary:
                md_processor.reset()
                summary_text = md_processor.convert(raw_summary).strip()
                summary_text = re.sub(r'^<p>', '', summary_text)
                summary_text = re.sub(r'</p>$', '', summary_text)
            else:
                summary_text = ''
                
            price = post.get('price', 0)
            
            # --- UI ARCHITECTURE: Reader Mode Gatekeeper ---
            # Some categories never get reading mode. The magazine and a single
            # flash fiction are short enough to be read on the page itself, and
            # a reader that opens over three paragraphs is more ceremony than
            # help. That is a decision about the category, not about one file,
            # so it is checked first: a stray "reader: true" in the frontmatter
            # of a magazine piece cannot switch it back on.
            # Everywhere else the frontmatter still has the last word.
            if category in NO_READER_CATEGORIES:
                is_reader_enabled = False
            elif 'reader' in post:
                is_reader_enabled = bool(post.get('reader'))
            else:
                is_reader_enabled = True
            
            # Populate Post Data Dictionaries
            # Fields shared by the listing data and the page render. Defined once:
            # adding a field to only one of the two was a standing source of
            # "the value is there on the home page but missing on the page itself".
            shared_fields = {
                'title': title,
                # Optional display name (home band card / announcement bar);
                # falls back to the real title when the work sets none.
                'home_title': fm_text(post, 'home_title') or title,
                'title_note': fm_text(post, 'title_note'),
                'slug': slug, 'series': series, 'language': language,
                'author': author, 'translator': translator, 'editor': editor,
                'designer': designer,
                'cover': root_cover_url,
                'date': date, 'formatted_date': formatted_date, 'category': category,
                'is_premium': is_premium, 'summary': summary_text, 'price': price,
                'is_reader_enabled': is_reader_enabled, 'reading_time': reading_time,
                'tags': tags,
                'section': fm_text(post, 'section'),
                'issue': fm_text(post, 'issue'),
                'release_iso': release_iso,
                'formatted_release': format_persian_date(fm_text(post, 'release_date')),
                'is_upcoming': is_upcoming,
                'preorder_price': preorder_price,
                'active_price': active_price,
                'special_price': special_price,
                # PayPal (international, manual). Any work carrying
                # `paypal: true` gets the EUR price row on its landing page,
                # the second method row in the checkout modal, and the
                # office's PayPal intent message -- nothing else to set.
                # `paypal_price` rides out as the amount asked now, `price_eur`
                # as the euro list price the templates strike through.
                'paypal': has_paypal,
                'paypal_price': active_paypal_price if has_paypal else None,
                'price_eur': paypal_price_list if has_paypal else None,
                'special_paypal_price': special_paypal_price if has_paypal else None,
                'creator_share': post.get('creator_share') if isinstance(post.get('creator_share'), int) else None,
                'author_list': author_list,  # لیست نویسندگان (چندتایی)
                'authors_plain': authors_plain,  # همه‌ی نویسندگان با ویرگول، برای کارت‌های فهرست
                'sale_price': sale_price,
                'is_on_sale': is_on_sale,
                'sale_percent': sale_percent,
                'formatted_sale_until': format_persian_date(sale_until),
                'hook': fm_text(post, 'hook'),
                'teaser': fm_text(post, 'teaser'),
                'original_cover': original_cover_url,
                'creator_portrait': creator_portrait_url,
                'proofreader': fm_text(post, 'proofreader'),
                'landing': bool(post.get('landing', False)),
                'creator_note': fm_text(post, 'creator_note'),
                'quotes': post.get('quotes', []) or [],
                'timeline': post.get('timeline', []) or [],
                'formats': post.get('formats', []),
                'summary_en': fm_text(post, 'summary_en'),
                'category_title': CATEGORY_TITLES.get(category, category),
                'theme': landing_theme,
                'theme_attr': landing_theme_attr(landing_theme),
                'doors_image': doors_image_url,
                'faq': post.get('faq', []) or [],
                'excerpts': post.get('excerpts', []) or [],
                'excerpt_panels': excerpt_panels,
                'accolades': post.get('accolades', []) or [],
                'why': post.get('why', []) or [],
                'constellations': bool(post.get('constellations', False)),
            }

            post_data = {
                **shared_fields,
                'book_id': book_id,
                'url': root_post_url,
                # The folder address the work's comments, views and creator map
                # are filed under (short addresses, 2026-11-26).
                'storage_path': storage_path,
                # Listings need the site-root path; the page itself needs the path
                # relative to its own folder. This is the one field that differs.
                'image': root_image_url,
            }
            
            all_posts.append(post_data)
            search_index.append({
                'title': title, 'author': author, 'tags': tags,
                'category': CATEGORY_TITLES.get(category, category), 'url': root_post_url,
                # The guard bot's new-work notice (asb-guard) names the translator.
                'translator': translator
            })
            
            if category:
                category_dir = MAIN_DIR / category
                category_dir.mkdir(parents=True, exist_ok=True)
                categories[category].append(post_data)
                
            for tag in tags:
                tag_dir = TAGS_DIR / tag_to_slug(tag)
                tag_dir.mkdir(parents=True, exist_ok=True)
                tags_map[tag].append(post_data)

            # ==================================================================
            # >>> SMART CROSS-LINKING LOGIC <<<
            # Check if creators exist to generate dynamic profile URLs
            # ==================================================================
            author_slug = creators_dict[author]['slug'] if author in creators_dict else None
            translator_slug = creators_dict[translator]['slug'] if translator in creators_dict else None
            editor_slug = creators_dict[editor]['slug'] if editor in creators_dict else None
            designer_slug = creators_dict[designer]['slug'] if designer in creators_dict else None
            
            # ساخت author_display: HTML با لینک‌های جدا برای نویسندگان چندتایی
            author_display_parts = []
            for a_name in (post_data.get('author_list') or [author]):
                a_slug = creators_dict.get(a_name, {}).get('slug')
                if a_slug:
                    author_display_parts.append(f'<a href="{base_path}creators/{a_slug}">{a_name}</a>')
                else:
                    author_display_parts.append(a_name)
            author_display = '، '.join(author_display_parts)  # ویرگول فارسی

            # ==================================================================
            # >>> PREMIUM CHUNKING ENGINE (Powered by BeautifulSoup) <<<
            # ==================================================================
            chunks = []
            # The reader's table of contents is built from the page, and the paid
            # headings are not on the page. Hand them over separately so the list
            # can be whole, with the locked part shown but not clickable.
            locked_headings = []
            if is_premium and category != 'creators':
                # The chunks are built in memory and uploaded to Supabase. They
                # used to also be written to premium_chunks/ on disk. That folder
                # is in .gitignore, which keeps it out of the repository -- but
                # Vercel runs this script itself after checkout, so the files
                # were created inside the deployment and served from a path
                # anyone could guess. Nothing ever read them back.
                #
                # And no fallback to html_content. That fallback meant a work
                # whose paywall marker failed to cut uploaded the FREE sample as
                # the paid text, under a cheerful success message.
                soup = BeautifulSoup(paid_html, 'html.parser')
                locked_headings = [
                    {'level': h.name, 'text': h.get_text(strip=True)}
                    for h in soup.find_all(['h2', 'h3', 'h4'])
                    if h.get_text(strip=True)
                ]
                
                top_level_elements = soup.find_all(recursive=False)
                
                current_chunk_html = ""
                element_count = 0
                
                for el in top_level_elements:
                    current_chunk_html += str(el)
                    element_count += 1
                    
                    if element_count >= PREMIUM_CHUNK_ELEMENTS:
                        chunks.append(current_chunk_html)
                        current_chunk_html = ""
                        element_count = 0
                        
                if current_chunk_html:
                    chunks.append(current_chunk_html)
                    
            if is_premium:
                slug_for_supabase = clean_url_from_root.rstrip('/').split('/')[-1]
                if chunks:
                    # The euro prices ride along in euro cents, and the amount
                    # stored is the one in effect at build time: pre-order
                    # discount while the work is unreleased, list price from the
                    # release build on -- so the euro lane does not keep selling
                    # at its launch price. A work with no `paypal: true` sends
                    # zeros: the worker then refuses the PayPal lane for it, no
                    # matter what a request claims.
                    upload_premium_content_to_supabase(
                        slug_for_supabase, active_price, chunks,
                        special_price,
                        int(round(float(post_data['paypal_price']) * 100)) if post_data.get('paypal_price') else 0,
                        int(round(float(post_data['special_paypal_price']) * 100)) if post_data.get('special_paypal_price') else 0,
                        int(round(float(post_data.get('price_eur') or 0) * 100)),
                        release_iso if (is_upcoming and release_iso) else '')
                else:
                    # Refuse to write nothing over something. The upsert replaces
                    # content_chunks on the existing row, so an empty list here
                    # used to wipe the text of a work people had already paid
                    # for, silently, with the build still reporting success.
                    print(f"  [!] {clean_url_from_root}: هیچ متن پولی‌ای ساخته نشد. آپلود انجام نشد تا ردیف موجود پاک نشود. نشانه‌ی <!-- PAYWALL --> را بررسی کن.")
                    if not blocked_for_missing_paywall:
                        # The missing-marker case already filed its error at
                        # the gatekeeper above; a second row for the same file
                        # would only shout the same news twice.
                        build_errors.append((md_path, "no paid chunks were produced"))

            # Store payload for Phase 3 rendering instead of rendering immediately
            parsed_files_cache.append({
                'html_path': html_path,
                'legacy_html_path': legacy_html_path,
                'storage_path': storage_path,
                'render_kwargs': {
                    **shared_fields,
                    # Gregorian YYYY-MM-DD for datePublished and <time datetime>;
                    # `date` stays the Jalali source the editors wrote.
                    'date_iso': date_iso,
                    # The ambient glow behind the story cover is tinted with
                    # the cover's own dominant colour, sampled from the file
                    # at build time (dominant_cover_color above). Page-render
                    # only: the JSON listing data stays clean of it.
                    'cover_glow': dominant_cover_color(cover_abs) if cover_abs else None,
                    'image': template_image,
                    'og_image': absolute_cover_url,
                    'author_slug': author_slug,
                    'translator_slug': translator_slug,
                    'editor_slug': editor_slug,
                    'designer_slug': designer_slug,
                    'author_display': author_display,  # HTML با لینک‌های جدا
                    'tags_fa': tags_fa,
                    'tags_en': tags_en,
                    'cover_caption': fm_text(post, 'cover_caption'),
                    'intro_content': intro_html,
                    'excerpt_content': excerpt_html,
                    'locked_headings': locked_headings,
                    'content': final_content_to_render,
                    'has_soft_paywall': has_soft_paywall,
                    'base_path': base_path,
                    'canonical_url': canonical_url,
                    'storage_path': storage_path,
                },
                'url': root_post_url
            })
                    
        except Exception as e:
            build_errors.append((md_path, e))
            print(f"[SKIPPED] {md_path}")
            print(f"          {type(e).__name__}: {e}")
            hint = explain_build_error(e)
            if hint:
                print(f"          fix: {hint}")

    # ----------------------------------------------------------------------
    # PHASE 1.5: Cross-Link Stories to Creator Profiles
    # ----------------------------------------------------------------------
    # Profile pages come from one place and one place only: a real
    # main/creators/*.md written by hand. The build used to invent a stub
    # profile (a Persian-slug "نام-فارسی.html") for every byline that had no
    # page yet -- junk pages that a proper profile would later have to
    # displace. An author without a profile simply stays plain text in the
    # byline; the moment their real .md lands, the links appear.
    for p in all_posts:
        for _a in (p.get('author_list') or ([p['author']] if p.get('author') else [])):
            if _a and _a in creators_dict:
                # اثر چندنویسنده‌ای در پرتفوی «هر» نویسنده می‌نشیند، نه فقط اولی
                creators_dict[_a]['authored_works'].append(p)
            
        if p.get('translator') and p['translator'] in creators_dict:
            creators_dict[p['translator']]['translated_works'].append(p)
            
        if p.get('editor') and p['editor'] in creators_dict:
            creators_dict[p['editor']]['edited_works'].append(p)

        if p.get('designer') and p['designer'] in creators_dict:
            creators_dict[p['designer']]['designed_works'].append(p)

    # ----------------------------------------------------------------------
    # PHASE 2: Map Contextual Navigation (Previous and Next Posts)
    # ----------------------------------------------------------------------
    url_to_nav: Dict[str, Dict[str, Any]] = {}
    
    for cat, posts in categories.items():
        posts.sort(key=lambda x: str(x['date']), reverse=True)
        
        for i, p in enumerate(posts):
            next_post = posts[i-1] if i > 0 else None
            prev_post = posts[i+1] if i < len(posts) - 1 else None
            
            url_to_nav[p['url']] = {
                'next_post': next_post,
                'prev_post': prev_post
            }

    # ----------------------------------------------------------------------
    # PHASE 3: Render and Save Final Story HTML Files
    # ----------------------------------------------------------------------
    for pf in parsed_files_cache:
        try:
            url = pf['url']
            nav = url_to_nav.get(url, {})
            
            pf['render_kwargs']['next_post'] = nav.get('next_post')
            pf['render_kwargs']['prev_post'] = nav.get('prev_post')

            # The three slugs are resolved again here, now that every creator
            # profile has certainly been read.
            #
            # They were first worked out in Phase 1, in the middle of the same
            # loop that fills creators_dict -- so whether a byline turned into a
            # link depended on whether the operating system happened to hand
            # main/creators/*.md to rglob() before main/novel/*.md. That order
            # is not sorted and not promised: the same repository could build
            # with the links on one machine and without them on another, with
            # nothing in the output to say why.
            for _role in ('author', 'translator', 'editor', 'designer'):
                _name = pf['render_kwargs'].get(_role)
                if _name and _name in creators_dict:
                    pf['render_kwargs'][_role + '_slug'] = creators_dict[_name]['slug']

            # author_display is recomputed here for the same reason the slugs
            # above are: it was first built in Phase 1, when creators_dict did
            # not yet hold the co-authors that Phase 1.5 registers -- so on a
            # two-author piece the second name rendered as plain text while
            # the first one got a link. Now the dictionary is complete.
            _al = pf['render_kwargs'].get('author_list') or (
                [pf['render_kwargs'].get('author')] if pf['render_kwargs'].get('author') else [])
            _bp = pf['render_kwargs'].get('base_path', '')
            _parts = []
            for _a in _al:
                _s = creators_dict.get(_a, {}).get('slug')
                _parts.append(f'<a href="{_bp}creators/{_s}">{_a}</a>' if _s else _a)
            pf['render_kwargs']['author_display'] = '، '.join(_parts)

            # The landing portrait: a photograph kept beside the work wins.
            # A work with no portrait in its folder borrows its author's
            # profile picture instead, so every book by a creator who has a
            # face on this site shows that face -- with no second copy of the
            # file to shepherd. This runs here, in Phase 2, because only now
            # is creators_dict guaranteed to be complete.
            if not pf['render_kwargs'].get('creator_portrait'):
                _author_image = creators_dict.get(
                    pf['render_kwargs'].get('author'), {}).get('image')
                if _author_image:
                    pf['render_kwargs']['creator_portrait'] = _author_image

            post_cat = pf['render_kwargs'].get('category', '')
            # Three shapes, one work. A magazine piece has always had its own;
            # a work still in preorder now has one too, and gives it back by
            # itself on release day without a redirect or a renamed file.
            kw = pf['render_kwargs']
            if post_cat == 'magazine':
                chosen_template = magazine_template
            elif kw.get('landing') and kw.get('is_upcoming'):
                chosen_template = landing_template
            else:
                chosen_template = template
            final_html = chosen_template.render(**pf['render_kwargs'])
            
            write_html(pf['html_path'], final_html)
            # The folder address keeps a page that sends the reader on to the
            # short one, for the rare request vercel.json's 301 does not catch.
            if pf.get('legacy_html_path') and Path(pf['legacy_html_path']) != Path(pf['html_path']):
                write_html(pf['legacy_html_path'], redirect_page(pf['render_kwargs']['canonical_url']))
        except Exception as e:
            print(f"Error rendering {pf['html_path']}: {e}")

    # ----------------------------------------------------------------------
    # PHASE 4: Generate Global Pages (Home, Archives, Search, Sitemap, Creators)
    # ----------------------------------------------------------------------
    try:
        all_posts.sort(key=lambda x: str(x['date']), reverse=True)
        
        # A work in preorder is not a new release: it has not come out yet. It gets
        # its own band at the top of the home page instead of sitting in "latest",
        # but it still shows up on its category shelf with the "soon" badge.
        upcoming_posts = sorted(
            [p for p in all_posts
             if p.get('is_upcoming') and p['category'] not in ['magazine', 'creators']],
            key=lambda p: p.get('release_iso') or '9999'
        )[:HOME_PREORDER_COUNT]

        # The thin announcement bar at the top of the page speaks for one work
        # only: the next preorder that carries a landing page.
        landing_post = next((p for p in upcoming_posts if p.get('landing')), None)

        # Exclude both 'magazine' and 'creators' from the newest stories list
        latest_stories = [p for p in all_posts
                          if p['category'] not in ['magazine', 'creators']
                          and not p.get('is_upcoming')][:HOME_LATEST_COUNT]
        latest_magazine = [p for p in all_posts if p['category'] == 'magazine'][:HOME_MAGAZINE_COUNT]
        hero_pool = latest_stories[:HOME_HERO_POOL]
        # The slides are drawn at random, but from a seed made of the works
        # themselves. Two builds of the same catalogue therefore pick the same
        # slides, so rebuilding without publishing anything leaves index.html
        # byte for byte unchanged -- and a build no longer shows up as a change
        # when nothing was changed. Publish a new work and the draw shifts.
        # The seed carries today's date as well as the works, so the slides are
        # a different five each day while two builds on the same day still match
        # each other -- variety for the reader, no churn in the repository.
        hero_seed = datetime.now().strftime('%Y-%m-%d') + '|' + '|'.join(
            str(p.get('slug', '')) for p in hero_pool)
        hero_posts = random.Random(hero_seed).sample(
            hero_pool, min(HOME_HERO_SLIDES, len(hero_pool)))
        tag_counts = sorted(((t, len(v)) for t, v in tags_map.items()),
                            key=lambda x: x[1], reverse=True)
        top_tags = [t for t, _ in tag_counts[:HOME_TOP_TAGS]]

        home_shelves = []
        for shelf_title, prefix, shelf_url, shelf_sub in HOME_SHELVES:
            items = [p for p in all_posts
                     if p['category'] == prefix or p['category'].startswith(prefix + '/')]
            if len(items) >= HOME_SHELF_MINIMUM:
                home_shelves.append({
                    'title': shelf_title,
                    'subtitle': shelf_sub,
                    'url': shelf_url,
                    'posts': items[:HOME_SHELF_ITEMS],
                })

        site_stats = {
            'works': len([p for p in all_posts if p['category'] not in ['magazine', 'creators']]),
            'creators': len(creators_dict),
            'magazine': len([p for p in all_posts if p['category'] == 'magazine']),
            'supporters': DARAMET_SUPPORTERS + gateway_supporter_count(),
            'supporters_base': DARAMET_SUPPORTERS,
        }
        featured_creators = sorted(
            [c for c in creators_dict.values()
             if len(c['authored_works']) + len(c['translated_works']) + len(c['edited_works']) + len(c['designed_works']) > 0],
            key=lambda c: len(c['authored_works']) + len(c['translated_works']) + len(c['edited_works']) + len(c['designed_works']),
            reverse=True
        )

        final_home = home_template.render(
            top_tags=top_tags,
            latest_posts=latest_stories, hero_posts=hero_posts, latest_magazine=latest_magazine,
            upcoming_posts=upcoming_posts,
            landing_post=landing_post,
            home_shelves=home_shelves, site_stats=site_stats,
            featured_creators=featured_creators,
            base_path='', canonical_url=f"{SITE_URL}/",
            category='home'
        )
        write_html('index.html', final_home)
    except Exception as e: 
        print(f"Error generating homepage: {e}")

    # Compile search data for live lookup
    try:
        with open('search.json', 'w', encoding='utf-8') as f: json.dump(search_index, f, ensure_ascii=False)
    except Exception as e: 
        print(f"Error generating search JSON: {e}")

    # ==========================================================
    # Build API / Data JSON files for Frontend (Dashboard & Library)
    # ==========================================================
    try:
        data_dir = Path('data')
        data_dir.mkdir(parents=True, exist_ok=True)

        # 1. books.json (Full catalog for library, dashboard, and orders)
        books_data = []
        for p in all_posts:
            books_data.append({
                'book_id': p.get('book_id', ''),
                'slug': p.get('slug', ''),
                'title': p['title'],
                'author': p['author'],
                # The gift card names the translator beside the author, and the
                # worker reads this file for it; a book with no translator of
                # their own gets an empty string rather than a Python None that
                # reaches the browser as null.
                'translator': p.get('translator') or '',
                'url': p['url'],
                # The address the work was first published at. Its views, likes
                # and comments are kept under it (short addresses came later),
                # and the worker finds the work in this file by it.
                'key': p.get('storage_path') or p['url'],
                'cover': p['cover'],
                'category': p['category'],
                'is_premium': p.get('is_premium', False),
                'price': p.get('price', 0),
                'is_reader_enabled': p.get('is_reader_enabled', False)
            })
        with open(data_dir / 'books.json', 'w', encoding='utf-8') as f:
            json.dump(books_data, f, ensure_ascii=False)

        # 2. latest.json (For dashboard "New Releases" or Continue Reading fallbacks)
        with open(data_dir / 'latest.json', 'w', encoding='utf-8') as f:
            json.dump(books_data[:BOOKS_JSON_COUNT], f, ensure_ascii=False)

        # 3. authors.json (For creator lookups)
        authors_data = []
        for creator in creators_dict.values():
            authors_data.append({
                'name': creator['name'],
                'slug': creator['slug'],
                'image': creator['image']
            })
        with open(data_dir / 'authors.json', 'w', encoding='utf-8') as f:
            json.dump(authors_data, f, ensure_ascii=False)

        print("Data JSON files generated successfully.")

        # نقشه‌ی «هر اثر مالِ کیست» برای ربات تلگرام.
        upload_work_creators_to_supabase(all_posts)
    except Exception as e:
        print(f"Error generating Data JSONs: {e}")

    # ==========================================================
    # Build "Latest Releases" Page
    # ==========================================================
    try:
        # Short address (2026-11-26): /latest. /main/latest sends the reader on.
        latest_dir = Path('latest')
        latest_dir.mkdir(parents=True, exist_ok=True)
        
        # Uses the unified VALID_LATEST_CATS derived from config at the top
        latest_posts_to_group = [p for p in all_posts
                                 if p['category'] in VALID_LATEST_CATS
                                 and not p.get('is_upcoming')][:LATEST_PAGE_COUNT]
        
        final_latest = index_template.render(
            section_title="تازه‌های نشر", 
            category='latest', 
            posts=latest_posts_to_group,
            grouped_posts=group_and_sort_posts(latest_posts_to_group),
            base_path='/',
            is_tag_page=True,
            canonical_url=f"{SITE_URL}/latest"
        )
        write_html(latest_dir / 'index.html', final_latest)
        write_html(MAIN_DIR / 'latest' / 'index.html', redirect_page(f"{SITE_URL}/latest"))
        add_sitemap("latest", max((str(p.get('date', '')) for p in latest_posts_to_group), default=''))
    except Exception as e: 
        print(f"Error generating latest page: {e}")

    # Parent archives aggregate the posts of their child categories.
    PARENT_CATEGORIES = {
        'short-story': 'داستان کوتاه',
        'flash-fiction': 'داستان برق‌آسا',
        'non-fiction': 'ناداستان',
        'non-fiction/essay': 'جستار',
    }

    def child_posts(parent):
        found = []
        for cat, cat_posts in categories.items():
            if cat.startswith(parent + '/'):
                found.extend(cat_posts)
        return found

    # A parent lists exactly what its children hold, so while one child carries
    # every post the two pages are the same listing and Google reports the pair as
    # duplicates. The shallower page keeps the URL and the deeper one points at it
    # -- reversible the day a second child is filled in.
    def duplicate_parent(cat, posts):
        wanted = {id(p) for p in posts}
        if not wanted:
            return None
        parts = cat.split('/')
        for i in range(1, len(parts)):
            ancestor = '/'.join(parts[:i])
            if ancestor in PARENT_CATEGORIES and {id(p) for p in child_posts(ancestor)} == wanted:
                return ancestor
        return None

    # Build Category Archive Indexes
    for cat, section_title in CATEGORY_TITLES.items():
        if cat == 'creators': 
            continue # Skipped here because we handle creators with a custom template below
            
        try:
            # Short address (2026-11-26): /<category>, e.g. /short-story/single.
            cat_dir = Path(cat)
            cat_dir.mkdir(parents=True, exist_ok=True) # Ensure nested dirs exist
            
            posts = categories.get(cat, [])
            posts.sort(key=lambda x: str(x['date']), reverse=True)
            
            # Dynamic depth calculation for correct CSS injection
            cat_base_path = '/'
            
            owner = duplicate_parent(cat, posts)
            page_state = collection_page_state(posts)
            final_index = index_template.render(
                section_title=section_title, category=cat, posts=posts,
                grouped_posts=group_and_sort_posts(posts),
                base_path=cat_base_path, is_tag_page=False,
                canonical_url=f"{SITE_URL}/{owner or cat}",
                noindex=page_state['noindex']
            )
            write_html(cat_dir / 'index.html', final_index)
            write_html(MAIN_DIR / cat / 'index.html', redirect_page(f"{SITE_URL}/{cat}"))
            if not owner and page_state['in_sitemap']:
                add_sitemap(f"{cat}", max((str(p.get('date', '')) for p in posts), default=''))
        except Exception as e: 
            print(f"Error generating index for {cat}: {e}")

    for parent, section_title in PARENT_CATEGORIES.items():
        try:
            parent_dir = Path(parent)
            parent_dir.mkdir(parents=True, exist_ok=True)

            posts = child_posts(parent)
            posts.sort(key=lambda x: str(x['date']), reverse=True)

            parent_base_path = '/'

            owner = duplicate_parent(parent, posts)
            page_state = collection_page_state(posts)
            final_index = index_template.render(
                section_title=section_title, category=parent, posts=posts,
                grouped_posts=group_and_sort_posts(posts),
                base_path=parent_base_path, is_tag_page=False,
                canonical_url=f"{SITE_URL}/{owner or parent}",
                noindex=page_state['noindex']
            )
            write_html(parent_dir / 'index.html', final_index)
            write_html(MAIN_DIR / parent / 'index.html', redirect_page(f"{SITE_URL}/{parent}"))
            if not owner and page_state['in_sitemap']:
                add_sitemap(f"{parent}", max((str(p.get('date', '')) for p in posts), default=''))
        except Exception as e:
            print(f"Error generating parent index for {parent}: {e}")

    # Build Tags Archive Indexes
    for tag, posts in tags_map.items():
        try:
            # Short address (2026-11-26): /tags/<tag>.
            tag_dir = Path('tags') / tag_to_slug(tag)
            posts.sort(key=lambda x: str(x['date']), reverse=True)
            
            final_index = index_template.render(
                section_title=tag, tag_name=tag, category='tags', posts=posts,
                grouped_posts=group_and_sort_posts(posts),
                base_path='/', is_tag_page=True, canonical_url=f"{SITE_URL}/tags/{quote(tag_to_slug(tag))}"
            )
            write_html(tag_dir / 'index.html', final_index)
            write_html(TAGS_DIR / tag_to_slug(tag) / 'index.html',
                       redirect_page(f"{SITE_URL}/tags/{quote(tag_to_slug(tag))}"))
            add_sitemap(f"tags/{quote(tag_to_slug(tag))}",
                        max((str(p.get('date', '')) for p in posts), default=''))
        except Exception as e: 
            print(f"Error generating tag index for {tag}: {e}")

    # Build Creators Directory & Individual Profiles
    try:
        all_creators = list(creators_dict.values())
        # In the Persian alphabet's own order (persian_sort_key), not by code point.
        all_creators.sort(key=lambda x: persian_sort_key(x['name']))
        
        # Creators live at /creators and /creators/<slug> (2026-11-26); the
        # old /main/creators addresses keep pages that send the reader on.
        creators_dir = Path('creators')
        creators_dir.mkdir(parents=True, exist_ok=True)
        legacy_creators_dir = MAIN_DIR / 'creators'
        
        # Render Directory Index
        creators_index_html = creators_index_template.render(
            creators=all_creators,
            base_path='/',
            canonical_url=f"{SITE_URL}/creators"
        )
        # write_html, not a bare open(): the served page must carry no
        # build-time section comments. Every other page already goes through it.
        write_html(creators_dir / 'index.html', creators_index_html)
        write_html(legacy_creators_dir / 'index.html', redirect_page(f"{SITE_URL}/creators"))
        add_sitemap("creators", max((str(p.get('date', '')) for p in all_posts), default=''))
        
        # Render Individual Profiles
        for creator in all_creators:
            # Sort works by date (newest first)
            creator['translated_works'].sort(key=lambda x: str(x['date']), reverse=True)
            creator['authored_works'].sort(key=lambda x: str(x['date']), reverse=True)
            creator['edited_works'].sort(key=lambda x: str(x['date']), reverse=True)
            creator['designed_works'].sort(key=lambda x: str(x['date']), reverse=True)
            build_creator_portfolio(creator)

            profile_html = creator_profile_template.render(**creator, base_path='/')
            profile_path = creators_dir / f"{creator['slug']}.html"
            
            write_html(profile_path, profile_html)
            write_html(legacy_creators_dir / f"{creator['slug']}.html",
                       redirect_page(creator['canonical_url']))
            MOVED_PAGES[f"/creators/{creator['slug']}"] = f"/main/creators/{creator['slug']}"
            creator_works = (creator['authored_works'] + creator['translated_works']
                             + creator['edited_works'] + creator['designed_works'])
            add_sitemap(f"creators/{creator['slug']}",
                        max((str(w.get('date', '')) for w in creator_works), default=''))
            
    except Exception as e:
        print(f"Error generating creators system: {e}")

    # Render About Page
    try:
        about_template = env.get_template('about_template.html')
        final_about = about_template.render(
            base_path='', canonical_url=f"{SITE_URL}/about", category='about'
        )
        write_html('about.html', final_about)
        add_sitemap('about')
    except Exception as e: 
        print(f"Error generating about page: {e}")

    # Render Privacy Page
    try:
        # The "not found" page. Vercel serves 404.html for any address the
        # site does not have, at whatever depth, so every link in it is
        # absolute (base_path '/'). Not in the sitemap: it is not a page.
        try:
            final_404 = env.get_template('404_template.html').render(
                base_path='/', canonical_url=f"{SITE_URL}/404", category='404'
            )
            write_html('404.html', final_404)
        except Exception as e:
            print(f"Error generating 404 page: {e}")

        privacy_template = env.get_template('privacy_template.html')
        final_privacy = privacy_template.render(
            base_path='', canonical_url=f"{SITE_URL}/privacy", category='privacy'
        )
        write_html('privacy.html', final_privacy)
        add_sitemap('privacy')
    except Exception as e:
        print(f"Error generating privacy page: {e}")

    # Render Support Page
    try:
        support_template = env.get_template('support_template.html')
        final_support = support_template.render(
            base_path='', canonical_url=f"{SITE_URL}/support", category='support'
        )
        write_html('support.html', final_support)
        add_sitemap('support')
    except Exception as e:
        print(f"Error generating support page: {e}")

    # Render App Page (the landing page of the Android app and the web app)
    try:
        app_template = env.get_template('app_template.html')
        # The phone screens are retaken now and then under the same names,
        # and the CDN keeps a picture for hours: each address carries a hash
        # of its bytes, so a new screen is a new address.
        def app_shot(name):
            data = Path('images/app', name).read_bytes()
            return f"images/app/{name}?v={hashlib.md5(data).hexdigest()[:10]}"
        final_app = app_template.render(
            base_path='', canonical_url=f"{SITE_URL}/app", category='app', shot=app_shot
        )
        write_html('app.html', final_app)
        add_sitemap('app')
    except Exception as e:
        print(f"Error generating app page: {e}")

    # Render Contact Page
    try:
        contact_template = env.get_template('contact_template.html')
        final_contact = contact_template.render(
            base_path='', canonical_url=f"{SITE_URL}/contact", category='contact'
        )
        write_html('contact.html', final_contact)
    except Exception as e: 
        print(f"Error generating contact page: {e}")

    # Render Collab Page
    try:
        collab_template = env.get_template('collab_template.html')
        final_collab = collab_template.render(
            base_path='', canonical_url=f"{SITE_URL}/collab", category='collab'
        )
        write_html('collab.html', final_collab)
    except Exception as e: 
        print(f"Error generating collab page: {e}")
        
    add_sitemap('contact')
    add_sitemap('collab')

    # Render Profile Page
    try:
        profile_template_env = env.get_template('profile_template.html')
        final_profile = profile_template_env.render(
            base_path='', canonical_url=f"{SITE_URL}/profile", category='profile'
        )
        write_html('profile.html', final_profile)
    except Exception as e: 
        print(f"Error generating profile page: {e}")

    # Render Library Page
    try:
        library_template_env = env.get_template('library_template.html')
        final_library = library_template_env.render(
            base_path='', canonical_url=f"{SITE_URL}/library", category='library'
        )
        write_html('library.html', final_library)
    except Exception as e: 
        print(f"Error generating library page: {e}")

    # Render the gift landing page. It is not in the sitemap on purpose: the
    # address carries nothing anybody should find, the code in its query string
    # is a one-time key, and a page that only says "this code is spent" has no
    # reason to be crawled. The sender shares the link; Google need not.
    try:
        gift_dir = MAIN_DIR / 'gift'
        gift_dir.mkdir(parents=True, exist_ok=True)
        gift_template_env = env.get_template('gift_template.html')
        final_gift = gift_template_env.render(
            base_path='../../', canonical_url=f"{SITE_URL}/main/gift"
        )
        write_html(gift_dir / 'index.html', final_gift)
    except Exception as e:
        print(f"Error generating gift page: {e}")
    
    # Generate XML Sitemap
    try:
        sitemap_content = ['<?xml version="1.0" encoding="UTF-8"?>', '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">']
        for url in sitemap_urls:
            full_url = f"{SITE_URL}/{url}" if url else f"{SITE_URL}/"
            lastmod = sitemap_lastmods.get(url, '')
            lastmod_tag = f'\n    <lastmod>{lastmod}</lastmod>' if lastmod else ''
            sitemap_content.append(f'  <url>\n    <loc>{full_url}</loc>{lastmod_tag}\n  </url>')
        sitemap_content.append('</urlset>')
        
        with open('sitemap.xml', 'w', encoding='utf-8') as f: f.write('\n'.join(sitemap_content))
    except Exception as e: 
        print(f"Error generating sitemap: {e}")

    # Crawler rules. Only paths with no markup of their own go here: a disallowed
    # page cannot report its own noindex tag, so this list stays narrow.
    try:
        robots_content = [
            'User-agent: *',
            'Disallow: /*.md',
            'Disallow: /*/index.html',
            'Disallow: /templates/',
            'Disallow: /tests/',
            'Disallow: /supabase/',
            'Disallow: /asb-backend/',
            'Disallow: /.github/',
            'Disallow: /.vscode/',
            '',
            f'Sitemap: {SITE_URL}/sitemap.xml',
            '',
        ]
        with open('robots.txt', 'w', encoding='utf-8', newline='\n') as f:
            f.write('\n'.join(robots_content))
    except Exception as e:
        print(f"Error generating robots.txt: {e}")

    try:
        stamped = stamp_asset_versions()
        print(f"[assets] stamped ?v={asset_version()} on {stamped} pages")
    except Exception as e:
        print(f"Error stamping asset versions: {e}")

    update_service_worker_cache()

    if build_errors:
        print()
        print("=" * 60)
        print(f"{len(build_errors)} file(s) were skipped and are NOT on the site:")
        for path, err in build_errors:
            print(f"  - {path}")
        print("Fix the frontmatter in those files, then build again.")
        print("=" * 60)
    else:
        print("All markdown files parsed cleanly.")

    return len(build_errors)


if __name__ == '__main__':
    failed = build_site()
    print("Build complete!")
    # A non-zero exit is the only thing Vercel reads. Without it a build that
    # skipped a work, or refused to upload its paid text, still went out green.
    if failed:
        sys.exit(1)