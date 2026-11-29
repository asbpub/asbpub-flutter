'use strict';

/* GitHub Actions pins, before the 2026-11-19 deadline.
 *
 * `ubuntu-latest` moves with GitHub's image rotation, and `actions/checkout@v4`
 * runs on the Node 20 runtime GitHub is retiring. Both workflows are read here
 * as text: they are small, and a YAML parser is not a dependency of this repo.
 *
 * Two behaviour guards ride along: the backup job must not run twice at once
 * (two writers on the `backups` branch), and the daily rebuild must go red when
 * the deploy hook answers with a non-2xx/3xx status instead of printing it and
 * passing.
 */

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const DIR = path.join(__dirname, '..', '.github', 'workflows');
const files = fs.readdirSync(DIR).filter((name) => /\.ya?ml$/i.test(name)).sort();
const read = (name) => fs.readFileSync(path.join(DIR, name), 'utf8');

const runsOn = (text) => [...text.matchAll(/^\s*runs-on:\s*(\S+)\s*$/gm)].map((m) => m[1]);
const uses = (text) => [...text.matchAll(/^\s*(?:-\s*)?uses:\s*(\S+)\s*$/gm)].map((m) => m[1]);

test('the workflow directory holds the two files we expect', () => {
    assert.deepEqual(files, ['backup.yml', 'daily-build.yml']);
});

test('no workflow runs on a floating image', () => {
    for (const name of files) {
        assert.doesNotMatch(read(name), /^\s*runs-on:\s*ubuntu-latest\s*$/m,
            `${name} still runs on ubuntu-latest`);
    }
});

test('every job pins ubuntu-24.04', () => {
    for (const name of files) {
        const images = runsOn(read(name));
        assert.ok(images.length >= 1, `${name} declares no runs-on`);
        for (const image of images) {
            assert.equal(image, 'ubuntu-24.04', `${name} runs on ${image}`);
        }
    }
});

test('checkout is pinned to v5, never v4', () => {
    for (const name of files) {
        for (const action of uses(read(name))) {
            if (action.startsWith('actions/checkout')) {
                assert.equal(action, 'actions/checkout@v5', `${name} uses ${action}`);
            }
        }
    }
    assert.match(read('backup.yml'), /uses:\s*actions\/checkout@v5/,
        'the backup job must check out with the pinned major');
});

test('the backup job cannot run twice at once', () => {
    const text = read('backup.yml');
    assert.match(text, /^concurrency:/m, 'backup.yml needs a concurrency block');
    assert.match(text, /group:\s*backup\b/, 'the group must be named backup');
    assert.match(text, /cancel-in-progress:\s*false/,
        'a second run must wait, never cancel a dump in flight');
});

test('the daily rebuild fails on a rejected hook', () => {
    const text = read('daily-build.yml');
    assert.match(text, /HTTP_CODE=/, 'the step must capture the status code');
    assert.match(text, /2\*\|3\*/, 'it must accept only 2xx and 3xx');
    assert.match(text, /exit 1/, 'a rejected hook must fail the run');
    assert.match(text, /cat response\.json/, 'the body is still printed');
});

test('no workflow has a Node 20 action left at a floating version', () => {
    for (const name of files) {
        for (const action of uses(read(name))) {
            assert.doesNotMatch(action, /@(v?4)$/, `${name} pins ${action}`);
        }
    }
});
