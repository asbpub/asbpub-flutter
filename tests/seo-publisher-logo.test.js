'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { probe } = require('./seo-probe');

const LOGO = 'https://www.asbpub.ir/images/icons/asblogo.png';

test('the publisher logo is the agreed URL and comes from one constant', () => {
    const facts = probe();
    assert.equal(facts.publisher_logo_url, LOGO);
    for (const name of ['template.html', 'magazine_template.html']) {
        assert.equal(facts.logo_urls[name], LOGO, name + ' publisher logo');
    }
});
