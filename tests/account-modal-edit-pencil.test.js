'use strict';

/* The account dialog shows an identity the reader already owns instead of
   putting a fresh code button under it: the value sits in a disabled, read-only
   field and a pencil beside the label is the only way into the change flow. */

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

const ROOT = path.join(__dirname, '..');
const read = (rel) => fs.readFileSync(path.join(ROOT, rel), 'utf8').replace(/\r\n/g, '\n');

const html = read('templates/profile_template.html');
const css = read('css/src/35-profile.css');

const IDENTITY_BLOCK = html.match(
    /\/\* --- START: Profile identity rows --- \*\/([\s\S]*?)\/\* --- END: Profile identity rows --- \*\//);
const BLOCK = html.match(
    /\/\* --- START: Account modal --- \*\/([\s\S]*?)\/\* --- END: Account modal --- \*\//);

const PENCIL_LABEL = 'ویرایش';

const ruleBlock = (sheet, selector) => {
    const needle = `${selector} {`;
    const start = sheet.indexOf(needle);
    assert.notEqual(start, -1, `${selector} has no rule in css/src/35-profile.css`);
    const open = sheet.indexOf('{', start);
    const close = sheet.indexOf('}', open);
    return sheet.slice(open + 1, close);
};

const tagOf = (id) => {
    const match = html.match(new RegExp(`<[^>]*id="${id}"[^>]*>`));
    return match ? match[0] : null;
};

const attrOf = (id, name) => {
    const tag = tagOf(id);
    if (!tag) return null;
    const attr = tag.match(new RegExp(`${name}="([^"]*)"`));
    return attr ? attr[1] : null;
};

const makeElement = (id) => {
    const classes = new Set();
    return {
        id,
        hidden: false,
        value: '',
        textContent: '',
        innerText: '',
        disabled: false,
        readOnly: false,
        focusCount: 0,
        focus() { this.focusCount += 1; },
        classList: {
            add: (name) => classes.add(name),
            remove: (name) => classes.delete(name),
            toggle: (name, force) => {
                const shouldAdd = force === undefined ? !classes.has(name) : !!force;
                if (shouldAdd) classes.add(name);
                else classes.delete(name);
                return shouldAdd;
            },
            contains: (name) => classes.has(name)
        },
        addEventListener: () => {}
    };
};

const ELEMENT_IDS = [
    'account-modal-title',
    'profile-name-input', 'save-profile-name-btn', 'profile-modal-msg',
    'profile-email-section', 'profile-email-add', 'profile-email-verify',
    'profile-email-input', 'profile-email-otp', 'send-email-code-btn',
    'verify-email-btn', 'edit-email-btn', 'resend-email-code-btn', 'profile-email-msg',
    'edit-email-pencil-btn',
    'profile-phone-section', 'profile-phone-add', 'profile-phone-verify',
    'profile-phone-input', 'profile-phone-otp', 'send-phone-code-btn',
    'verify-phone-btn', 'resend-phone-code-btn', 'profile-phone-msg',
    'edit-phone-pencil-btn',
    'open-delete-account'
];

const makeDoc = () => {
    const elements = {};
    for (const id of ELEMENT_IDS) elements[id] = makeElement(id);
    elements['account-modal-title'].textContent = 'اطلاعات حساب';
    return { elements, getElementById: (id) => elements[id] || null };
};

const makeSupabase = () => {
    const calls = { updateUser: [], verifyOtp: [], resend: [], getUser: [] };
    const auth = {
        async updateUser(payload) {
            calls.updateUser.push(payload);
            return { data: {}, error: null };
        },
        async verifyOtp(payload) {
            calls.verifyOtp.push(payload);
            return payload.type === 'phone_change'
                ? { data: { user: { phone: payload.phone } }, error: null }
                : { data: { user: { email: payload.email } }, error: null };
        },
        async resend(payload) {
            calls.resend.push(payload);
            return { data: { message_id: '' }, error: null };
        },
        async getUser() {
            calls.getUser.push([]);
            return { data: { user: null }, error: null };
        }
    };
    const from = () => {
        const chain = { update() { return chain; }, eq() { return chain; } };
        return chain;
    };
    return { supabase: { auth, from }, calls };
};

const load = () => {
    assert.ok(IDENTITY_BLOCK, 'the profile identity block is missing');
    assert.ok(BLOCK, 'the account modal block is missing');
    const context = vm.createContext({});
    vm.runInContext(
        IDENTITY_BLOCK[1]
        + BLOCK[1]
        + '\n;globalThis.__account = { mountAccountModal };',
        context,
        { filename: 'account-modal-pencil.js' }
    );
    return context.__account;
};

const setup = (user) => {
    const { supabase, calls } = makeSupabase();
    const doc = makeDoc();
    const account = load();
    const modal = account.mountAccountModal({
        supabase, doc, user: user || { id: 'user-1', email: '' },
        onNameSaved: () => {}, onEmailConnected: () => {}, onPhoneConnected: () => {},
        now: () => 0
    });
    modal.show();
    return { account, modal, doc, calls, user: user || { id: 'user-1', email: '' } };
};

const el = (h, id) => h.doc.elements[id];

/* mountAccountModal writes the confirmed address back onto the account, so every
   case needs its own copy or the last verified change would leak into the next. */
const readOnlyAccount = () => ({ id: 'user-2', email: 'reader@example.test', phone: '+989121234567' });

test('an account that already has an email opens that field read-only with its value', () => {
    const h = setup(readOnlyAccount());

    assert.equal(el(h, 'profile-email-input').value, 'reader@example.test');
    assert.equal(el(h, 'profile-email-input').disabled, true);
    assert.equal(el(h, 'profile-email-input').readOnly, true);
    assert.equal(el(h, 'send-email-code-btn').hidden, true);
    assert.equal(el(h, 'edit-email-pencil-btn').hidden, false);
    assert.equal(el(h, 'profile-email-add').hidden, false);
});

test('the pencil turns the email field into the ordinary add form', () => {
    const h = setup(readOnlyAccount());

    h.modal.toggleEmailEdit();

    assert.equal(el(h, 'profile-email-input').value, '');
    assert.equal(el(h, 'profile-email-input').disabled, false);
    assert.equal(el(h, 'profile-email-input').readOnly, false);
    assert.equal(el(h, 'profile-email-input').focusCount, 1);
    assert.equal(el(h, 'send-email-code-btn').hidden, false);
    assert.equal(el(h, 'edit-email-pencil-btn').hidden, false);
});

test('the pencil again cancels and puts the current email back', () => {
    const h = setup(readOnlyAccount());
    h.modal.toggleEmailEdit();
    el(h, 'profile-email-input').value = 'half-typed@example.test';

    h.modal.toggleEmailEdit();

    assert.equal(el(h, 'profile-email-input').value, 'reader@example.test');
    assert.equal(el(h, 'profile-email-input').disabled, true);
    assert.equal(el(h, 'send-email-code-btn').hidden, true);
});

test('an account without an email keeps the empty field and the code button', () => {
    const h = setup({ id: 'user-1', email: '', phone: '' });

    assert.equal(el(h, 'profile-email-input').value, '');
    assert.equal(el(h, 'profile-email-input').disabled, false);
    assert.equal(el(h, 'profile-email-input').readOnly, false);
    assert.equal(el(h, 'send-email-code-btn').hidden, false);
    assert.equal(el(h, 'edit-email-pencil-btn').hidden, true);
});

test('the phone field shows the number the reader has in its local form', () => {
    const h = setup(readOnlyAccount());

    assert.equal(el(h, 'profile-phone-input').value, '09121234567');
    assert.equal(el(h, 'profile-phone-input').disabled, true);
    assert.equal(el(h, 'profile-phone-input').readOnly, true);
    assert.equal(el(h, 'send-phone-code-btn').hidden, true);
    assert.equal(el(h, 'edit-phone-pencil-btn').hidden, false);
    assert.equal(el(h, 'profile-phone-add').hidden, false);
});

test('the phone pencil opens and cancels the same way', () => {
    const h = setup(readOnlyAccount());

    h.modal.togglePhoneEdit();

    assert.equal(el(h, 'profile-phone-input').value, '');
    assert.equal(el(h, 'profile-phone-input').disabled, false);
    assert.equal(el(h, 'profile-phone-input').focusCount, 1);
    assert.equal(el(h, 'send-phone-code-btn').hidden, false);

    h.modal.togglePhoneEdit();

    assert.equal(el(h, 'profile-phone-input').value, '09121234567');
    assert.equal(el(h, 'profile-phone-input').disabled, true);
    assert.equal(el(h, 'send-phone-code-btn').hidden, true);
});

test('a phone-only account keeps its phone editable-with-pencil and its email plain', () => {
    const h = setup({ id: 'user-3', email: '', phone: '+989351112233' });

    assert.equal(el(h, 'profile-phone-input').value, '09351112233');
    assert.equal(el(h, 'profile-phone-input').disabled, true);
    assert.equal(el(h, 'edit-phone-pencil-btn').hidden, false);
    assert.equal(el(h, 'profile-email-input').value, '');
    assert.equal(el(h, 'profile-email-input').disabled, false);
    assert.equal(el(h, 'edit-email-pencil-btn').hidden, true);
    assert.equal(el(h, 'send-email-code-btn').hidden, false);
});

test('a verified change lands back on the read-only field holding the new value', async () => {
    const h = setup(readOnlyAccount());
    h.modal.toggleEmailEdit();
    el(h, 'profile-email-input').value = 'moved@example.test';

    const sent = await h.modal.sendCode();
    assert.equal(sent.ok, true);
    el(h, 'profile-email-otp').value = '123456';
    const verified = await h.modal.verifyCode();
    assert.equal(verified.ok, true);

    assert.equal(el(h, 'profile-email-input').value, 'moved@example.test');
    assert.equal(el(h, 'profile-email-input').disabled, true);
    assert.equal(el(h, 'profile-email-input').readOnly, true);
    assert.equal(el(h, 'send-email-code-btn').hidden, true);
    assert.equal(el(h, 'edit-email-pencil-btn').hidden, false);
    assert.equal(el(h, 'profile-email-verify').hidden, true);
});

test('a verified phone change lands back on the read-only field', async () => {
    const h = setup(readOnlyAccount());
    h.modal.togglePhoneEdit();
    el(h, 'profile-phone-input').value = '09990001122';

    const sent = await h.modal.sendPhoneCode();
    assert.equal(sent.ok, true);
    el(h, 'profile-phone-otp').value = '123456';
    const verified = await h.modal.verifyPhoneCode();
    assert.equal(verified.ok, true);

    assert.equal(el(h, 'profile-phone-input').value, '09990001122');
    assert.equal(el(h, 'profile-phone-input').disabled, true);
    assert.equal(el(h, 'send-phone-code-btn').hidden, true);
    assert.equal(el(h, 'edit-phone-pencil-btn').hidden, false);
});

test('the change flow still refuses the address already on the account', async () => {
    const h = setup(readOnlyAccount());
    h.modal.toggleEmailEdit();
    el(h, 'profile-email-input').value = 'reader@example.test';

    const result = await h.modal.sendCode();

    assert.equal(result.ok, false);
    assert.equal(el(h, 'profile-email-msg').textContent, 'ایمیلی غیر از ایمیل فعلی‌تان وارد کنید.');
    assert.deepEqual(h.calls.updateUser, []);
});

test('the change flow still refuses the number already on the account', async () => {
    const h = setup(readOnlyAccount());
    h.modal.togglePhoneEdit();
    el(h, 'profile-phone-input').value = '۰۹۱۲ ۱۲۳ ۴۵۶۷';

    const result = await h.modal.sendPhoneCode();

    assert.equal(result.ok, false);
    assert.equal(el(h, 'profile-phone-msg').textContent, 'شماره‌ای غیر از شماره‌ی فعلی‌تان وارد کنید.');
    assert.deepEqual(h.calls.updateUser, []);
});

test('reopening the dialog drops a half-typed edit back to the read-only value', () => {
    const h = setup(readOnlyAccount());
    h.modal.toggleEmailEdit();
    el(h, 'profile-email-input').value = 'typo@';

    h.modal.show();

    assert.equal(el(h, 'profile-email-input').value, 'reader@example.test');
    assert.equal(el(h, 'profile-email-input').disabled, true);
    assert.equal(el(h, 'send-email-code-btn').hidden, true);
});

test('the pencils are real buttons carrying only the word ویرایش', () => {
    for (const id of ['edit-email-pencil-btn', 'edit-phone-pencil-btn']) {
        const tag = tagOf(id);
        assert.ok(tag, `${id} is not in the account modal`);
        assert.match(tag, /<button/, `${id} is a button`);
        assert.equal(attrOf(id, 'type'), 'button');
        assert.equal(attrOf(id, 'aria-label'), PENCIL_LABEL);
        assert.equal(attrOf(id, 'title'), PENCIL_LABEL);
        assert.match(tag, /\bhidden\b/, `${id} starts hidden until a value is painted`);
    }
});

test('the pencil sits beside the label it edits', () => {
    const emailRow = html.slice(
        html.indexOf('<label for="profile-email-input"'),
        html.indexOf('id="profile-email-input"'));
    assert.match(emailRow, /id="edit-email-pencil-btn"/);

    const phoneRow = html.slice(
        html.indexOf('<label for="profile-phone-input"'),
        html.indexOf('id="profile-phone-input"'));
    assert.match(phoneRow, /id="edit-phone-pencil-btn"/);
});

test('the pencil gives the reader a real touch target', () => {
    const block = ruleBlock(css, '.profile-field-edit');
    const width = Number(block.match(/min-width:\s*(\d+)px/)[1]);
    const height = Number(block.match(/min-height:\s*(\d+)px/)[1]);
    assert.ok(width >= 40, `the pencil is only ${width}px wide`);
    assert.ok(height >= 40, `the pencil is only ${height}px tall`);
});

test('a pencil the account has no use for hides with its attribute', () => {
    /* An author display rule out-specifies the browser's own [hidden], so a
       display declared on the plain selector would leave the pencil on screen
       for an account that has nothing to edit. */
    const base = ruleBlock(css, '#edit-profile-modal .profile-field-edit');
    assert.doesNotMatch(base, /display:/);
    assert.match(
        ruleBlock(css, '#edit-profile-modal .profile-field-edit:not([hidden])'),
        /display:\s*inline-flex;/
    );
});

test('a hidden send button really leaves the layout', () => {
    /* 02-foundation.css gives .btn-primary its own display, and an author
       declaration outranks the browser's [hidden] rule, so setting the
       attribute on «ارسال کد تأیید» changed nothing on screen. The dialog has
       to say the hiding itself. */
    const shell = read('css/src/02-foundation.css');
    assert.match(
        ruleBlock(shell, '.submit-btn,\n.btn-primary'),
        /display:\s*inline-block;/,
        'the reason this override is needed disappeared from the shell'
    );
    for (const id of ['send-email-code-btn', 'send-phone-code-btn']) {
        assert.match(tagOf(id), /class="[^"]*\bbtn-primary\b/, `${id} no longer uses the class that broke [hidden]`);
    }
    assert.match(
        ruleBlock(css, '#edit-profile-modal .btn-primary[hidden]'),
        /display:\s*none;/
    );
});

test('a disabled read-only field still reads as a value, not a broken input', () => {
    const block = ruleBlock(css, '#edit-profile-modal .auth-modal-body .form-control:disabled');
    assert.match(block, /-webkit-text-fill-color:/);
    assert.match(block, /background(-color)?:\s*var\(--bg-body\);/);
    assert.match(block, /color:/);
});

test('each identity section starts below its own clear gap', () => {
    for (const id of ['profile-email-section', 'profile-phone-section']) {
        const block = ruleBlock(css, `#${id}`);
        assert.match(block, /margin-top:\s*1\.25rem/, `${id} needs a 1.25rem top margin`);
    }
});

test('the page wires both pencils to the dialog', () => {
    assert.match(
        html,
        /getElementById\('edit-email-pencil-btn'\)\s*\n\s*\.addEventListener\('click', \(\) => accountModal\.toggleEmailEdit\(\)\)/);
    assert.match(
        html,
        /getElementById\('edit-phone-pencil-btn'\)\s*\n\s*\.addEventListener\('click', \(\) => accountModal\.togglePhoneEdit\(\)\)/);
});
