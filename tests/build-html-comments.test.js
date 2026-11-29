'use strict';

/* The site ships its HTML without the build-time section comments, so a reader
   who opens view-source sees the page, not the scaffolding. Every page builder
   goes through write_html() for that. The creators pages were written with a
   bare open(...) and shipped 83 and 100 comments -- visible on
   https://www.asbpub.ir/main/creators and every profile under it. */

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const ROOT = path.join(__dirname, '..');
const build = fs.readFileSync(path.join(ROOT, 'build.py'), 'utf8');

test('write_html is the only door for an .html page', () => {
    const bare = [...build.matchAll(/open\(\s*([^\n]*?\.html[^\n]*?),\s*'w'/g)];
    assert.deepEqual(bare.map((m) => m[1].trim()), [],
        'an .html page written with open() keeps its comments in the served file');
});

test('the creators index goes through write_html', () => {
    assert.match(build, /write_html\(\s*creators_dir \/ 'index\.html'/,
        'the creators index must use the stripping writer');
    assert.doesNotMatch(build, /f\.write\(creators_index_html\)/,
        'the raw render must not be written');
});

test('every creator profile goes through write_html', () => {
    assert.match(build, /write_html\(\s*profile_path/,
        'a creator profile must use the stripping writer');
    assert.doesNotMatch(build, /f\.write\(profile_html\)/,
        'the raw render must not be written');
});

test('the stripper keeps comments inside script, style, pre and textarea', () => {
    assert.match(build, /r'<\(script\|style\|pre\|textarea\)/,
        'a comment marker inside those elements is content, not scaffolding');
});
