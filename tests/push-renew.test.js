// A renewed push token replaces the reader's own row, once a day, and never creates one.
const test = require('node:test');
const assert = require('node:assert');
const fs = require('fs');
const path = require('path');
const read = (p) => fs.readFileSync(path.join(__dirname, '..', p), 'utf8');
const site = read('js/src/15-unified-auth-navigation-system.js');
const w = read('asb-backend/src/index.js');

test('the site asks for the token at most once a day and only with permission and a stored token', () => {
    assert.match(site, /Notification\.permission !== 'granted'/);
    assert.match(site, /const stored = readPushDeviceToken\(\);\s*if \(!stored\) return;/);
    assert.match(site, /Date\.now\(\) - last < PUSH_CHECK_EVERY_MS/);
    assert.match(site, /setTimeout\(\(\) => refreshPushToken\(renewBearer\), 5000\)/);
});

test('a changed token goes to the renew route, not subscribe', () => {
    assert.match(site, /fetch\('\/api\/push\/renew'/);
    assert.match(site, /if \(answer && answer\.renewed\) rememberPushDeviceToken\(token\)/);
});

test('the Worker only moves a row the caller owns and creates nothing', () => {
    const route = w.slice(w.indexOf('path === "/api/push/renew"'), w.indexOf('path === "/api/push/unsubscribe"'));
    assert.match(route, /fcm_token=eq\.\$\{encodeURIComponent\(oldToken\)\}&user_id=eq\.\$\{encodeURIComponent\(renewUser\.id\)\}/);
    assert.match(route, /method: "PATCH"/);
    assert.doesNotMatch(route, /method: "POST"/);
});
