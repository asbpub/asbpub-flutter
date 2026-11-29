'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

const TEMPLATE = path.join(__dirname, '..', 'templates', 'profile_template.html');
const html = fs.readFileSync(TEMPLATE, 'utf8');
const IDENTITY_BLOCK = html.match(/\/\* --- START: Profile identity rows --- \*\/([\s\S]*?)\/\* --- END: Profile identity rows --- \*\//);
const BLOCK = html.match(/\/\* --- START: Account modal --- \*\/([\s\S]*?)\/\* --- END: Account modal --- \*\//);

const PREPARE = '/api/newsletter/prepare-email-change';
const FINISH = '/api/newsletter/finish-email-change';
const OLD = 'old@example.test';
const NEW = 'new@example.test';

const ELEMENT_IDS = [
    'edit-profile-modal', 'account-modal-title',
    'profile-name-input', 'save-profile-name-btn', 'profile-modal-msg',
    'profile-email-section', 'profile-email-add', 'profile-email-verify',
    'profile-email-input', 'profile-email-otp', 'send-email-code-btn',
    'verify-email-btn', 'edit-email-btn', 'resend-email-code-btn', 'profile-email-msg',
    'profile-phone-section', 'profile-phone-add', 'profile-phone-verify',
    'profile-phone-input', 'profile-phone-otp', 'send-phone-code-btn',
    'verify-phone-btn', 'resend-phone-code-btn', 'profile-phone-msg',
    'profile-phone-line', 'profile-display-phone',
    'profile-email-line', 'profile-display-email',
    'open-delete-account'
];

const makeElement = (id) => {
    const classes = new Set();
    return {
        id, hidden: false, value: '', textContent: '', innerText: '', disabled: false,
        classList: {
            add: (name) => classes.add(name),
            remove: (name) => classes.delete(name),
            toggle: (name, force) => {
                const add = force === undefined ? !classes.has(name) : !!force;
                if (add) classes.add(name); else classes.delete(name);
                return add;
            },
            contains: (name) => classes.has(name)
        },
        addEventListener: () => {},
        focus: () => {}
    };
};

const makeDoc = () => {
    const elements = {};
    for (const id of ELEMENT_IDS) elements[id] = makeElement(id);
    return { elements, getElementById: (id) => elements[id] || null };
};

/* The dialog must survive a call that never answers, so the clock is the
   test's: nothing fires until the test says so. */
const makeTimers = () => {
    const pending = new Map();
    let next = 1;
    return {
        pending,
        setTimeout(fn, ms) { const id = next++; pending.set(id, { fn, ms }); return id; },
        clearTimeout(id) { pending.delete(id); },
        fireAll() { for (const [id, timer] of [...pending]) { pending.delete(id); timer.fn(); } }
    };
};

const flush = () => new Promise((resolve) => setImmediate(resolve));

const hangUntilAbort = (init) => new Promise((_, reject) => {
    if (init && init.signal) init.signal.addEventListener('abort', () => reject(new Error('aborted')));
});

const answered = { ok: true, status: 200, json: async () => ({ ok: true }) };

const setup = (options = {}) => {
    assert.ok(IDENTITY_BLOCK, 'the profile identity block is missing');
    assert.ok(BLOCK, 'the account modal block is missing');

    const doc = makeDoc();
    const user = options.user || { id: 'user-a', email: OLD, phone: '' };
    const sequence = [];
    const fetchCalls = [];
    const updateUserCalls = [];
    const verifyCalls = [];
    const connected = [];
    const timers = makeTimers();

    const supabase = {
        auth: {
            async getSession() {
                if (typeof options.session === 'function') return options.session();
                return options.session === undefined
                    ? { data: { session: { access_token: 'token-a' } } }
                    : options.session;
            },
            async updateUser(payload) {
                sequence.push('updateUser');
                updateUserCalls.push(payload);
                return options.updateUser ? options.updateUser(payload) : { data: {}, error: null };
            },
            async verifyOtp(payload) {
                sequence.push('verifyOtp');
                verifyCalls.push(payload);
                return options.verifyOtp
                    ? options.verifyOtp(payload)
                    : { data: { user: { email: payload.email } }, error: null };
            },
            async getUser() {
                return options.getUser ? options.getUser() : { data: { user: null }, error: null };
            }
        },
        from: () => {
            const chain = { update: () => chain, eq: () => chain };
            return chain;
        }
    };

    const fetchImpl = async (url, init = {}) => {
        const name = String(url);
        fetchCalls.push({ url: name, init });
        sequence.push(name);
        if (options.fetch) return options.fetch(name, init);
        return answered;
    };

    const context = vm.createContext({
        fetch: fetchImpl,
        AbortController,
        setTimeout: timers.setTimeout,
        clearTimeout: timers.clearTimeout
    });
    vm.runInContext(
        IDENTITY_BLOCK[1] + BLOCK[1]
        + '\n;globalThis.__account = { mountAccountModal };',
        context,
        { filename: 'account-modal.js' }
    );

    const modal = context.__account.mountAccountModal({
        supabase,
        doc,
        user,
        onEmailConnected: (email) => connected.push(email),
        onPhoneConnected: () => {}
    });
    modal.show();

    const send = async (email = NEW) => {
        doc.elements['profile-email-input'].value = email;
        return modal.sendCode();
    };
    const verify = async (code = '123456') => {
        doc.elements['profile-email-otp'].value = code;
        return modal.verifyCode();
    };

    return {
        modal, doc, user, sequence, fetchCalls, updateUserCalls, verifyCalls,
        connected, timers, send, verify,
        urls: () => fetchCalls.map((call) => call.url)
    };
};

test('the code is asked for only after the move has been recorded', async () => {
    const h = setup();

    const result = await h.send();

    assert.equal(result.ok, true);
    assert.deepEqual(h.sequence, [PREPARE, 'updateUser']);
    assert.deepEqual(h.updateUserCalls.map((c) => ({ ...c })), [{ email: NEW }]);
    assert.equal(h.fetchCalls[0].init.method, 'POST');
    assert.equal(h.fetchCalls[0].init.headers['Authorization'], 'Bearer token-a');
});

test('the move is completed after the code is accepted, not before', async () => {
    const h = setup();
    await h.send();

    const result = await h.verify();

    assert.equal(result.ok, true);
    assert.deepEqual(h.sequence, [PREPARE, 'updateUser', 'verifyOtp', FINISH]);
    assert.equal(h.fetchCalls[1].init.method, 'POST');
    assert.equal(h.fetchCalls[1].init.headers['Authorization'], 'Bearer token-a');
    assert.equal(h.user.email, NEW);
    assert.deepEqual(h.connected, [NEW]);
});

test('a rejected code never completes a move', async () => {
    const h = setup({ verifyOtp: () => ({ data: {}, error: { status: 403, code: 'otp_expired' } }) });
    await h.send();

    const result = await h.verify('000000');

    assert.equal(result.ok, false);
    assert.deepEqual(h.urls(), [PREPARE]);
    assert.equal(h.user.email, OLD);
    assert.deepEqual(h.connected, []);
});

test('a failed send never completes a move', async () => {
    const h = setup({ updateUser: () => ({ data: {}, error: { status: 500 } }) });

    const result = await h.send();

    assert.equal(result.ok, false);
    assert.deepEqual(h.urls(), [PREPARE]);
});

test('a prepare that fails outright still sends the code', async () => {
    const h = setup({
        fetch: (url) => (url === PREPARE
            ? Promise.reject(new Error('offline'))
            : Promise.resolve(answered))
    });

    const result = await h.send();

    assert.equal(result.ok, true);
    assert.deepEqual(h.updateUserCalls.map((c) => ({ ...c })), [{ email: NEW }]);
    assert.equal(h.doc.elements['profile-email-add'].hidden, true);
    assert.equal(h.doc.elements['profile-email-verify'].hidden, false);
    assert.equal(h.doc.elements['profile-email-msg'].textContent, '');
});

test('a prepare the server refuses still sends the code', async () => {
    const h = setup({
        fetch: async () => ({ ok: false, status: 429, json: async () => ({ error: 'Rate limit exceeded.' }) })
    });

    const result = await h.send();

    assert.equal(result.ok, true);
    assert.deepEqual(h.sequence, [PREPARE, 'updateUser']);
});

test('a finish that fails outright keeps the verified address and its notice', async () => {
    const h = setup({
        fetch: (url) => (url === FINISH
            ? Promise.reject(new Error('offline'))
            : Promise.resolve(answered))
    });
    await h.send();

    const result = await h.verify();

    assert.equal(result.ok, true);
    assert.equal(h.user.email, NEW);
    assert.deepEqual(h.connected, [NEW]);
    assert.equal(h.doc.elements['profile-email-msg'].classList.contains('error'), false);
    assert.equal(h.doc.elements['profile-email-verify'].hidden, true);
});

test('a prepare that never answers does not hold the code back', async () => {
    const h = setup({ fetch: (url, init) => (url === PREPARE ? hangUntilAbort(init) : Promise.resolve(answered)) });

    const pending = h.send();
    await flush();
    assert.equal(h.updateUserCalls.length, 0, 'the code is still waiting on the move call');
    assert.equal(h.timers.pending.size, 1);

    h.timers.fireAll();
    const result = await pending;

    assert.equal(result.ok, true);
    assert.deepEqual(h.updateUserCalls.map((c) => ({ ...c })), [{ email: NEW }]);
    assert.equal(h.timers.pending.size, 0);
});

test('a finish that never answers does not hold the confirmation back', async () => {
    const h = setup({ fetch: (url, init) => (url === FINISH ? hangUntilAbort(init) : Promise.resolve(answered)) });
    await h.send();

    const pending = h.verify();
    await flush();
    assert.equal(h.user.email, OLD, 'the confirmation is still waiting on the move call');

    h.timers.fireAll();
    const result = await pending;

    assert.equal(result.ok, true);
    assert.equal(h.user.email, NEW);
    assert.deepEqual(h.connected, [NEW]);
    assert.equal(h.timers.pending.size, 0);
});

test('an answered call leaves no timer behind', async () => {
    const h = setup();
    await h.send();
    await h.verify();

    assert.equal(h.timers.pending.size, 0);
});

test('an address the account already has asks the newsletter for nothing', async () => {
    const h = setup();

    const result = await h.send(OLD);

    assert.equal(result.ok, false);
    assert.deepEqual(h.fetchCalls, []);
    assert.deepEqual(h.updateUserCalls, []);
});

test('an empty address asks the newsletter for nothing', async () => {
    const h = setup();

    const result = await h.send('   ');

    assert.equal(result.ok, false);
    assert.deepEqual(h.fetchCalls, []);
});

test('an empty code asks the newsletter for nothing', async () => {
    const h = setup();
    await h.send();
    const before = h.urls().length;

    const result = await h.verify('   ');

    assert.equal(result.ok, false);
    assert.equal(h.urls().length, before);
    assert.deepEqual(h.verifyCalls, []);
});

test('the phone flow never touches the newsletter move', async () => {
    const h = setup({ user: { id: 'user-a', email: OLD, phone: '' } });
    h.doc.elements['profile-phone-input'].value = '09121234567';
    await h.modal.sendPhoneCode();
    h.doc.elements['profile-phone-otp'].value = '123456';

    const result = await h.modal.verifyPhoneCode();

    assert.equal(result.ok, true);
    assert.deepEqual(h.fetchCalls, []);
});

test('without a session the email flow still works and nothing is sent', async () => {
    const h = setup({ session: { data: { session: null } } });

    const sent = await h.send();
    const verified = await h.verify();

    assert.equal(sent.ok, true);
    assert.equal(verified.ok, true);
    assert.deepEqual(h.fetchCalls, []);
    assert.equal(h.user.email, NEW);
});

test('a session lookup that throws does not stop the code', async () => {
    const h = setup({ session: () => { throw new Error('storage blocked'); } });

    const result = await h.send();

    assert.equal(result.ok, true);
    assert.deepEqual(h.fetchCalls, []);
    assert.deepEqual(h.updateUserCalls.map((c) => ({ ...c })), [{ email: NEW }]);
});