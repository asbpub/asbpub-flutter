'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { probe } = require('./seo-probe.js');

/* Every page type gets a canonical URL from build.py. og:url must repeat that
   same absolute address; a relative value left behind in a template is wrong
   no matter which folder the page is rendered into. */

const CANONICAL = 'https://www.asbpub.ir/main/example';

test('every page type carries an absolute og:url built from its canonical URL', () => {
    const data = probe();
    const missing = [];
    const relative = [];
    const mismatched = [];

    for (const [name, value] of Object.entries(data.og_url)) {
        if (!value) {
            missing.push(name);
            continue;
        }
        let url;
        try {
            url = new URL(value);
        } catch {
            relative.push(`${name}: ${value}`);
            continue;
        }
        if (url.origin !== data.site_url) {
            relative.push(`${name}: ${value}`);
            continue;
        }
        if (value !== CANONICAL) mismatched.push(`${name}: ${value}`);
    }

    assert.deepEqual(missing, [], 'page templates with no og:url');
    assert.deepEqual(relative, [], 'og:url values that are not on ' + data.site_url);
    assert.deepEqual(mismatched, [], 'og:url values not taken from canonical_url');
});
