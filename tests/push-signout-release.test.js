'use strict';

/* C-1: push_subscriptions is keyed by a browser-level FCM token, not by the
   session, so a sign-out that leaves the row behind hands the last reader's
   notifications to whoever signs in next on this browser. Leaving has to give
   the token back -- once, only for this device, and never at the cost of
   holding the reader on the button. */

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const { makeHarness } = require('./auth-harness');

const ROOT = path.join(__dirname, '..');
const read = (rel) => fs.readFileSync(path.join(ROOT, rel), 'utf8').replace(/\r\n/g, '\n');
const html = read('templates/profile_template.html');

const TOKEN_KEY = 'asb_push_device_token';
const IDENTITY_KEY = 'asb-cached-identity';
const CACHED_TOKEN = 'device-token-9f3a-cached';
const ASKED_TOKEN = 'device-token-71c2-from-firebase';
const BEARER_A = 'access-token-reader-a';
const BEARER_B = 'access-token-reader-b';
const ROUTE = '/api/push/unsubscribe';

const session = (bearer) => ({
    access_token: bearer,
    user: {
        id: bearer === BEARER_B ? 'reader-b' : 'reader-a',
        email: 'reader@example.test',
        user_metadata: { full_name: 'Reader A' }
    }
});

const releases = (h) => h.fetchCalls.filter((call) => String(call.input) === ROUTE);

const bodyOf = (call) => JSON.parse(call.init.body);

/* The sandbox has no Notification by default; the release must read it at the
   moment it runs, so a test can decide what this browser's permission is. */
const signedIn = async (options = {}) => {
    const h = makeHarness(options);
    if (options.permission !== null) {
        h.context.Notification = { permission: options.permission || 'granted' };
    }
    if (options.getter) h.window.asbPushDeviceToken = options.getter;
    await h.emitAuthState('SIGNED_IN', session(options.bearer || BEARER_A));
    return h;
};

const cached = (token) => ({ seedStorage: { [TOKEN_KEY]: token } });

const signOut = async (h) => {
    await h.emitAuthState('SIGNED_OUT', null);
    await h.flush();
};

test('sign-out hands this device\'s token back exactly once', async () => {
    const h = await signedIn(cached(CACHED_TOKEN));

    await signOut(h);

    const sent = releases(h);
    assert.equal(sent.length, 1, 'one device, one release');
    assert.equal(sent[0].init.method, 'POST');
    assert.deepEqual(bodyOf(sent[0]), { fcm_token: CACHED_TOKEN, silent: true });
    assert.equal(sent[0].init.headers.Authorization, `Bearer ${BEARER_A}`);
    assert.equal(sent[0].init.keepalive, true, 'the redirect must not cut the request off');
});

test('the release spends the bearer captured while the session was alive', async () => {
    /* SIGNED_OUT arrives after the SDK dropped the session, so getSession()
       cannot answer it. The Authorization header is the only evidence that
       the release did not go out anonymous. */
    const h = await signedIn(cached(CACHED_TOKEN));
    await h.resolveSession(null);

    await signOut(h);

    assert.equal(releases(h).length, 1);
    assert.equal(releases(h)[0].init.headers.Authorization, `Bearer ${BEARER_A}`);
});

test('a browser without granted permission sends nothing', async () => {
    for (const permission of ['default', 'denied']) {
        const h = await signedIn({ ...cached(CACHED_TOKEN), permission });

        await signOut(h);

        assert.deepEqual(releases(h), [], `${permission} must not reach the network`);
    }
});

test('a browser with no Notification API at all sends nothing', async () => {
    const h = await signedIn({ ...cached(CACHED_TOKEN), permission: null });

    await signOut(h);

    assert.deepEqual(releases(h), []);
});

test('a guest with no session sends nothing', async () => {
    const h = makeHarness(cached(CACHED_TOKEN));
    h.context.Notification = { permission: 'granted' };

    await signOut(h);

    assert.deepEqual(releases(h), [], 'there is no bearer to spend');
});

test('a rejected release still signs the reader out', async () => {
    let cleared = 0;
    const h = await signedIn({
        ...cached(CACHED_TOKEN),
        fetch: (input) => String(input) === ROUTE
            ? Promise.reject(new Error('network down'))
            : Promise.resolve({ ok: true, status: 200, json: async () => ({}) })
    });
    h.window.asbOffline = { clear: () => { cleared += 1; return Promise.resolve(); } };

    await signOut(h);

    assert.equal(releases(h).length, 1, 'the attempt was made');
    assert.equal(h.context.localStorage.data[IDENTITY_KEY], undefined, 'the identity is gone');
    assert.equal(cleared, 1, 'the shelf purge ran anyway');
});

test('a network that never answers is abandoned at the deadline', async () => {
    const signals = [];
    const h = await signedIn({
        ...cached(CACHED_TOKEN),
        fetch: (input, init) => {
            signals.push(init.signal);
            return new Promise(() => {});
        }
    });

    await signOut(h);
    assert.equal(signals.length, 1);
    assert.equal(signals[0].aborted, false, 'not aborted before the deadline');

    await h.advance(10000);

    assert.equal(signals[0].aborted, true, 'a hung request must not outlive sign-out');
    assert.equal(h.context.localStorage.data[IDENTITY_KEY], undefined);
});

test('the release the profile page awaits settles even when the network hangs', async () => {
    const h = await signedIn({
        ...cached(CACHED_TOKEN),
        fetch: () => new Promise(() => {})
    });
    assert.equal(typeof h.window.asbReleaseDevicePush, 'function', 'the page needs a release it can await');

    let settled = false;
    const pending = h.window.asbReleaseDevicePush().then(() => { settled = true; });
    await h.flush();
    assert.equal(settled, false, 'it waits for the network first');

    await h.advance(10000);
    await pending;

    assert.equal(settled, true);
});

test('the same sign-out cannot send the release twice', async () => {
    const h = await signedIn(cached(CACHED_TOKEN));

    /* The profile button awaits the release, then signOut() makes the SDK
       emit SIGNED_OUT through the same module. */
    await h.window.asbReleaseDevicePush();
    await signOut(h);

    assert.equal(releases(h).length, 1);
});

test('a second sign-out without a new sign-in stays quiet', async () => {
    const h = await signedIn(cached(CACHED_TOKEN));

    await signOut(h);
    await signOut(h);

    assert.equal(releases(h).length, 1);
});

test('the next reader\'s sign-out is armed again and spends their own bearer', async () => {
    const h = await signedIn(cached(CACHED_TOKEN));
    await signOut(h);

    await h.emitAuthState('SIGNED_IN', session(BEARER_B));
    await signOut(h);

    const sent = releases(h);
    assert.equal(sent.length, 2);
    assert.equal(sent[1].init.headers.Authorization, `Bearer ${BEARER_B}`);
});

test('with nothing cached the release asks the profile page for the token', async () => {
    let asked = 0;
    const h = await signedIn({
        getter: async () => { asked += 1; return ASKED_TOKEN; }
    });

    await signOut(h);

    assert.equal(asked, 1);
    const sent = releases(h);
    assert.equal(sent.length, 1);
    assert.deepEqual(bodyOf(sent[0]), { fcm_token: ASKED_TOKEN, silent: true });
});

test('a cached token wins over asking Firebase again', async () => {
    let asked = 0;
    const h = await signedIn({
        ...cached(CACHED_TOKEN),
        getter: async () => { asked += 1; return ASKED_TOKEN; }
    });

    await signOut(h);

    assert.equal(asked, 0, 'sign-out must not pay for a token it already has');
    assert.equal(releases(h).length, 1);
    assert.equal(bodyOf(releases(h)[0]).fcm_token, CACHED_TOKEN);
});

test('a getter that fails sends nothing and does not break sign-out', async () => {
    const h = await signedIn({
        getter: async () => { throw new Error('firebase unavailable'); }
    });

    await signOut(h);

    assert.deepEqual(releases(h), []);
    assert.equal(h.context.localStorage.data[IDENTITY_KEY], undefined);
});

test('no cached token and no getter means no request', async () => {
    const h = await signedIn();

    await signOut(h);

    assert.deepEqual(releases(h), []);
});

test('the token the profile page reports is the one sign-out hands back', async () => {
    const h = await signedIn();

    h.window.asbRememberPushDeviceToken(ASKED_TOKEN);
    await signOut(h);

    assert.equal(h.context.localStorage.data[TOKEN_KEY], ASKED_TOKEN);
    assert.equal(bodyOf(releases(h)[0]).fcm_token, ASKED_TOKEN);
});

test('an empty token is not remembered', async () => {
    const h = await signedIn();

    for (const value of ['', '   ', null, undefined, 42]) {
        h.window.asbRememberPushDeviceToken(value);
    }
    await signOut(h);

    assert.equal(h.context.localStorage.data[TOKEN_KEY], undefined);
    assert.deepEqual(releases(h), []);
});

/* ---------------------------------------------------------------------
   The profile button. Its own block is run in a sandbox, with the shared
   release standing in for the module the auth harness tests above drive
   for real: what is under test here is the page's ordering, not the POST.
   --------------------------------------------------------------------- */

const SIGN_OUT_BLOCK = html.match(
    /\/\* --- START: Sign-out --- \*\/([\s\S]*?)\/\* --- END: Sign-out --- \*\//);

const makeLogoutDoc = () => {
    const listeners = new Map();
    const button = {
        innerText: '',
        style: {},
        addEventListener(type, fn) { listeners.set(type, fn); }
    };
    return {
        button,
        getElementById: (id) => (id === 'profile-logout-btn' ? button : null),
        click: () => listeners.get('click')({ type: 'click' })
    };
};

const loadLogout = (options = {}) => {
    assert.ok(SIGN_OUT_BLOCK, 'the sign-out block is missing its markers');
    const order = [];
    const doc = makeLogoutDoc();
    let href = null;
    const window = {
        location: {
            get href() { return href; },
            set href(value) { href = value; order.push('redirect'); }
        },
        asbConfirm: () => Promise.resolve(true),
        asbSupabase: {
            auth: {
                signOut: async (args) => {
                    order.push('signOut');
                    if (options.signOutFails) throw new Error('offline');
                    return { error: null };
                }
            }
        },
        asbPurgeDeviceLibrary: () => {
            order.push('purge');
            return Promise.resolve();
        }
    };
    if (options.release !== null) {
        window.asbReleaseDevicePush = () => {
            order.push('release');
            return options.release ? options.release() : Promise.resolve();
        };
    }
    const context = vm.createContext({ window, document: doc, console });
    vm.runInContext(SIGN_OUT_BLOCK[1], context, { filename: 'profile-sign-out.js' });
    return { doc, order, window, href: () => href };
};

test('the profile button releases the device before the session is destroyed', async () => {
    const h = loadLogout();

    h.doc.click();
    await new Promise((resolve) => setImmediate(resolve));
    await new Promise((resolve) => setImmediate(resolve));

    /* The purge still starts first: it is what makes an offline sign-out safe,
       and it reads nothing the release needs. The release only has to land
       before signOut() takes the session away. */
    assert.deepEqual(h.order, ['purge', 'release', 'signOut', 'redirect']);
    assert.equal(h.href(), '/');
});

test('a release that rejects still signs the reader out', async () => {
    const h = loadLogout({ release: () => Promise.reject(new Error('network down')) });

    h.doc.click();
    await new Promise((resolve) => setImmediate(resolve));
    await new Promise((resolve) => setImmediate(resolve));

    assert.equal(h.href(), '/', 'the reader must not be stuck on the button');
    assert.ok(h.order.includes('signOut'));
    assert.equal(h.order[h.order.length - 1], 'redirect');
});

test('a page without the shared release still signs out', async () => {
    const h = loadLogout({ release: null });

    h.doc.click();
    await new Promise((resolve) => setImmediate(resolve));
    await new Promise((resolve) => setImmediate(resolve));

    assert.deepEqual(h.order, ['purge', 'signOut', 'redirect']);
});

test('the button asks once before leaving', async () => {
    const h = loadLogout();
    h.window.asbConfirm = () => Promise.resolve(false);

    h.doc.click();
    await new Promise((resolve) => setImmediate(resolve));

    assert.deepEqual(h.order, [], 'a cancelled confirmation releases nothing');
    assert.equal(h.href(), null);
});

/* The Firebase-facing half of the push card cannot run in this sandbox: the
   CDN modules arrive through import(), which node:vm refuses without
   --experimental-vm-modules. These two assertions guard the wiring the
   release depends on -- deleting either line silently disarms the fallback
   for every reader who subscribed before the cache existed. */

test('the push card offers the release a way to ask Firebase for the token', () => {
    assert.ok(/window\.asbPushDeviceToken\s*=\s*currentPushToken/.test(html),
        'window.asbPushDeviceToken must be wired to currentPushToken');
});

test('the token the push card obtains is reported to the shared cache', () => {
    assert.ok(/asbRememberPushDeviceToken\(token\)/.test(html),
        'the obtained token must be reported to asbRememberPushDeviceToken');
});