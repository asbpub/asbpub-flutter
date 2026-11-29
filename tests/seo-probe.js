'use strict';

const { execFileSync } = require('node:child_process');
const path = require('node:path');

const ROOT = path.join(__dirname, '..');
const PYTHON = process.env.PYTHON || 'python';

/* Everything here is read-only: build.py is imported and the real templates
   are rendered in memory. Nothing is written into the repository. */
const SCRIPT = String.raw`
import inspect
import json
import re

import build

SITE = build.SITE_URL
PAIRS = [(1405, 1, 1), (1404, 12, 29), (1405, 4, 23), (1405, 8, 8)]
DATES = ['1405-01-01', '1404-12-29', '1405-04-23', '1405-08-08']
WORK_TEMPLATES = ['template.html', 'magazine_template.html']
PAGE_TEMPLATES = [
    'template.html', 'magazine_template.html', 'preorder_template.html',
    'index_template.html', 'home_template.html', 'creators_index_template.html',
    'creator_profile_template.html', 'about_template.html', 'privacy_template.html',
    'support_template.html', 'contact_template.html', 'collab_template.html',
    'profile_template.html', 'library_template.html', 'gift_template.html'
]


def read(name):
    with open('templates/' + name, encoding='utf-8') as handle:
        return handle.read()


def maybe_iso(value):
    fn = getattr(build, 'iso_date', None)
    if not fn:
        return None
    try:
        return fn(value)
    except Exception as error:
        return 'ERROR: ' + str(error)


def maybe_state(posts):
    fn = getattr(build, 'collection_page_state', None)
    if not fn:
        return None
    try:
        return fn(posts)
    except Exception as error:
        return 'ERROR: ' + str(error)


date_published = {}
time_datetime = {}
logo_urls = {}
for name in WORK_TEMPLATES:
    source = read(name)
    start = source.find('<script type="application/ld+json">')
    end = source.find('</script>', start)
    block = source[start + len('<script type="application/ld+json">'):end]
    rendered = build.env.from_string(block).render(
        title='Test Title',
        canonical_url=SITE + '/main/example',
        og_image='',
        author='',
        date='1405-08-08',
        date_iso=maybe_iso('1405-08-08'))
    try:
        data = json.loads(rendered)
        nodes = data.get('@graph') or [data]
        date_published[name] = None
        logo_urls[name] = None
        for node in nodes:
            if not isinstance(node, dict):
                continue
            if node.get('datePublished'):
                date_published[name] = node['datePublished']
            publisher = node.get('publisher')
            if isinstance(publisher, dict) and isinstance(publisher.get('logo'), dict):
                logo_urls[name] = publisher['logo'].get('url')
    except Exception as error:
        date_published[name] = 'ERROR: ' + str(error)

    match = re.search(r'<time[^>]*>.*?</time>', source, re.S)
    if match:
        rendered_time = build.env.from_string(match.group(0)).render(
            date='1405-08-08',
            date_iso=maybe_iso('1405-08-08'),
            formatted_date='23 Tir 1405')
        value = re.search(r'datetime="([^"]*)"', rendered_time)
        time_datetime[name] = value.group(1) if value else None

og_url = {}
for name in PAGE_TEMPLATES:
    source = read(name)
    match = re.search(r'<meta property="og:url" content="([^"]*)">', source)
    if not match:
        og_url[name] = None
        continue
    rendered = build.env.from_string(match.group(0)).render(
        canonical_url=SITE + '/main/example',
        base_path='../../')
    value = re.search(r'content="([^"]*)"', rendered)
    og_url[name] = value.group(1) if value else None

robots_line = re.search(
    r'<meta name="robots" content="([^"]*)">',
    read('index_template.html')).group(0)
robots = {}
for flag in (True, False):
    rendered = build.env.from_string(robots_line).render(noindex=flag)
    robots['true' if flag else 'false'] = re.search(
        r'content="([^"]*)"', rendered).group(1)

empty_posts = []
flip_before = maybe_state(empty_posts)
empty_posts.append({'slug': 'work-1'})
flip_after = maybe_state(empty_posts)

try:
    build_source = inspect.getsource(build.build_site)
except Exception:
    build_source = ''

print(json.dumps({
    'site_url': SITE,
    'pairs': [list(build.jalali_to_gregorian(*pair)) for pair in PAIRS],
    'iso_pairs': [maybe_iso(date) for date in DATES],
    'date_published': date_published,
    'time_datetime': time_datetime,
    'publisher_logo_url': getattr(build, 'PUBLISHER_LOGO_URL', None),
    'logo_urls': logo_urls,
    'og_url': og_url,
    'robots': robots,
    'collection_state': {
        'empty': maybe_state([]),
        'one': maybe_state([{'slug': 'work-1'}]),
        'flip_before': flip_before,
        'flip_after': flip_after
    },
    'wiring': {
        'noindex': "noindex=page_state['noindex']" in build_source,
        'sitemap': "page_state['in_sitemap']" in build_source
    }
}))
`;

let cache = null;

const probe = () => {
    if (cache) return cache;
    const output = execFileSync(PYTHON, ['-c', SCRIPT], {
        cwd: ROOT,
        encoding: 'utf8',
        env: { ...process.env, PYTHONIOENCODING: 'utf-8' }
    });
    cache = JSON.parse(output);
    return cache;
};

module.exports = { probe };
