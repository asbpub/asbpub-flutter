'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const SOURCE = path.join(__dirname, '..', 'js/src/15-unified-auth-navigation-system.js');
const source = fs.readFileSync(SOURCE, 'utf8');

const SDK_FAILURE_MSG = 'ارتباط با سرور ورود برقرار نشد. وضعیت اینترنت یا فیلترشکن خود را بررسی و صفحه را تازه کنید.';

const count = (needle) => source.split(needle).length - 1;

const functionBody = (signature) => {
    const start = source.indexOf(signature);
    assert.notEqual(start, -1, `missing: ${signature}`);
    const open = source.indexOf('{', start);
    assert.notEqual(open, -1, `missing opening brace: ${signature}`);
    let depth = 0;
    for (let i = open; i < source.length; i += 1) {
        if (source[i] === '{') depth += 1;
        else if (source[i] === '}') {
            depth -= 1;
            if (depth === 0) return source.slice(open + 1, i);
        }
    }
    throw new Error(`unbalanced braces: ${signature}`);
};

test('one shared constant holds the existing SDK-failure sentence verbatim', () => {
    assert.equal(count(SDK_FAILURE_MSG), 1,
        'the sentence must appear once, as the shared constant');
    assert.ok(source.includes(`const SDK_FAILURE_MSG = '${SDK_FAILURE_MSG}';`),
        'SDK_FAILURE_MSG must equal the existing sentence exactly');
});

test('both login anchors are wired before the SDK availability check', () => {
    const anchors = source.indexOf("['global-auth-btn', 'mobile-nav-profile']");
    const add = source.indexOf("addEventListener('click', earlyGuestClick)");
    const sdkCheck = source.indexOf('if (!window.supabase)');
    assert.notEqual(anchors, -1, 'the two login anchor ids must be listed');
    assert.notEqual(add, -1, 'the early handler must be attached to the anchors');
    assert.notEqual(sdkCheck, -1, 'the SDK availability check must remain');
    assert.ok(add > anchors && add < sdkCheck,
        'the early handler must be installed before the SDK check returns');
});

test('an anchor press opens the modal and keeps submit disabled at once', () => {
    const body = functionBody('function earlyGuestClick(e)');
    assert.match(body, /e\.preventDefault\(\)/);
    assert.match(body, /classList\.add\('active'\)/);
    assert.match(body, /submitBtn\.disabled = true/);
    assert.match(body, /indexOf\('#login'\)/,
        'a signed-in anchor pointed at /profile must not be hijacked');
});

test('the failure message waits for a three-second grace period', () => {
    assert.match(source, /const SDK_FAILURE_GRACE_MS = 3000;/);
    const body = functionBody('function earlyGuestClick(e)');
    assert.match(body, /if \(window\.supabase\) return;/,
        'a late-arriving SDK must cancel the pending failure');
    assert.match(body, /setTimeout\(\(\) => \{/);
    assert.match(body, /SDK_FAILURE_GRACE_MS/);
    assert.match(body, /innerText = SDK_FAILURE_MSG/);
});

test('a late SDK clears only the grace timer and its own message', () => {
    const body = functionBody('const clearEarlySdkFailure = () =>');
    assert.match(body, /clearTimeout\(earlySdkTimer\)/);
    assert.match(body, /removeEventListener\('click', earlyGuestClick\)/);
    assert.match(body, /innerText === SDK_FAILURE_MSG/);
    assert.match(body, /innerText = ''/);
    const clearCall = source.indexOf('clearEarlySdkFailure();');
    const normalInit = source.indexOf('const SUPABASE_URL');
    assert.notEqual(clearCall, -1, 'normal initialization must clear the early state');
    assert.ok(clearCall < normalInit);
});

test('the existing retry ceiling remains the no-click fallback', () => {
    assert.match(source, /setTimeout\(initAuthSystem, 100\);/);
    const ceiling = functionBody('if (authLibTries > 200)');
    assert.match(ceiling, /innerText = SDK_FAILURE_MSG/);
});
