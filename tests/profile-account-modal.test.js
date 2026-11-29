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
const NEWSLETTER_BLOCK = html.match(/\/\/ --- Newsletter ---([\s\S]*?)\/\/ --- Push notification preferences ---/);

const inner = (pattern) => {
    const match = html.match(pattern);
    return match ? match[1].replace(/<[^>]+>/g, '').replace(/\s+/g, ' ').trim() : null;
};

const attrOf = (id, name) => {
    const tag = html.match(new RegExp(`<[^>]*id="${id}"[^>]*>`));
    if (!tag) return null;
    const attr = tag[0].match(new RegExp(`${name}="([^"]*)"`));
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
        attributes: {},
        setAttribute(name, value) { this.attributes[name] = String(value); },
        getAttribute(name) { return this.attributes[name] ?? null; },
        addEventListener: () => {}
    };
};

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
    'newsletter-state', 'newsletter-toggle', 'newsletter-msg',
    'open-delete-account'
];

const makeDoc = () => {
    const elements = {};
    for (const id of ELEMENT_IDS) elements[id] = makeElement(id);
    elements['account-modal-title'].textContent = COPY.title;
    return { elements, getElementById: (id) => elements[id] || null };
};

const makeSupabase = (script = {}) => {
    const calls = { updateUser: [], verifyOtp: [], resend: [], getUser: [], from: [] };
    const auth = {
        async updateUser(payload) {
            calls.updateUser.push(payload);
            return script.updateUser ? script.updateUser(payload) : { data: {}, error: null };
        },
        async verifyOtp(payload) {
            calls.verifyOtp.push(payload);
            return script.verifyOtp
                ? script.verifyOtp(payload)
                : { data: { user: { email: payload.email } }, error: null };
        },
        async resend(payload) {
            calls.resend.push(payload);
            return script.resend ? script.resend(payload) : { data: { message_id: '' }, error: null };
        },
        /* The hosted client answers this from the network, so a test that does
           not script it means "the server gave us nothing extra". */
        async getUser() {
            calls.getUser.push([]);
            return script.getUser
                ? script.getUser()
                : { data: { user: null }, error: null };
        }
    };
    const from = (table) => {
        const chain = {
            update(row) { calls.from.push({ table, row }); return chain; },
            eq() { return chain; }
        };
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
        + '\n;globalThis.__account = { ACCOUNT_COPY, PHONE_COPY, accountErrorText,'
        + ' mountAccountModal, paintProfileIdentity };',
        context,
        { filename: 'account-modal.js' }
    );
    return context.__account;
};

const COPY = {
    button: 'اطلاعات حساب',
    title: 'اطلاعات حساب',
    nameLabel: 'نام و نام خانوادگی',
    namePlaceholder: 'نام و نام خانوادگی خود را بنویسید.',
    save: 'ذخیره',
    emailLabel: 'نشانی ایمیل',
    emailPlaceholder: 'نشانی ایمیل خود را بنویسید.',
    sendCode: 'ارسال کد تأیید',
    sentNotice: 'کد شش‌رقمی به نشانی ایمیل شما ارسال شد.',
    otpPlaceholder: 'کد تأیید',
    verify: 'تأیید و اتصال ایمیل',
    editEmail: 'اصلاح ایمیل',
    emailExists: 'این نشانی ایمیل پیش‌تر در نشر اسب ثبت شده است.',
    invalidOtp: 'کد واردشده معتبر نیست یا منقضی شده است.',
    rateLimit: 'تعداد درخواست‌ها بیش از حد مجاز است. لطفاً کمی بعد امتحان کنید.',
    emailSuccess: 'نشانی ایمیل با موفقیت ثبت شد.',
    emailSameAsCurrent: 'ایمیلی غیر از ایمیل فعلی‌تان وارد کنید.',
    sendFailed: 'ارسال کد انجام نشد. لطفاً کمی بعد دوباره تلاش کنید.',
    phoneLabel: 'شماره‌ی همراه',
    phonePlaceholder: 'شماره‌ی همراه خود را بنویسید.',
    verifyPhone: 'تأیید شماره',
    resendIdle: 'ارسال دوباره',
    resendCountdown: 'ارسال دوباره تا {seconds} ثانیه‌ی دیگر',
    phoneInvalid: 'شماره‌ی همراه معتبر نیست. لطفاً دوباره بررسی و وارد کنید.',
    phoneExists: 'این شماره‌ی همراه پیش‌تر در نشر اسب ثبت شده است.',
    phoneSuccess: 'شماره‌ی همراه با موفقیت ثبت شد.',
    phoneSameAsCurrent: 'شماره‌ای غیر از شماره‌ی فعلی‌تان وارد کنید.'
};

const setup = (options = {}) => {
    const { supabase, calls } = makeSupabase(options.script);
    const doc = makeDoc();
    const user = options.user || { id: 'user-1', email: '' };
    const account = load();
    const names = [];
    const connected = [];
    const phones = [];
    const modal = account.mountAccountModal({
        supabase,
        doc,
        user,
        onNameSaved: (name) => names.push(name),
        onEmailConnected: () => connected.push(user.email),
        // The page, not the dialog, owns the identity rows; the fake does the
        // same thing the real callback does.
        onPhoneConnected: (phone) => {
            phones.push(phone);
            account.paintProfileIdentity(user, doc);
        },
        now: options.now
    });
    if (options.show !== false) modal.show(options.mode);
    return { account, modal, doc, user, calls, names, connected, phones };
};

const el = (h, id) => h.doc.elements[id];

test('the card button and the modal title use the account wording', () => {
    assert.equal(inner(/<button[^>]*id="open-edit-profile"[^>]*>([\s\S]*?)<\/button>/), COPY.button);
    assert.equal(inner(/<h3[^>]*id="account-modal-title"[^>]*>([\s\S]*?)<\/h3>/), COPY.title);
    assert.equal(html.includes('ویرایش نام'), false);
});

test('the name section keeps its own label, placeholder and save button', () => {
    assert.equal(inner(/<label[^>]*for="profile-name-input"[^>]*>([\s\S]*?)<\/label>/), COPY.nameLabel);
    assert.equal(attrOf('profile-name-input', 'placeholder'), COPY.namePlaceholder);
    assert.equal(inner(/<button[^>]*id="save-profile-name-btn"[^>]*>([\s\S]*?)<\/button>/), COPY.save);
});

test('the email form carries its exact label, placeholder and action', () => {
    assert.equal(inner(/<label[^>]*for="profile-email-input"[^>]*>([\s\S]*?)<\/label>/), COPY.emailLabel);
    assert.equal(attrOf('profile-email-input', 'placeholder'), COPY.emailPlaceholder);
    assert.equal(inner(/<button[^>]*id="send-email-code-btn"[^>]*>([\s\S]*?)<\/button>/), COPY.sendCode);
});

test('the code step carries the sent notice, placeholder and both actions', () => {
    assert.equal(inner(/<p[^>]*id="profile-email-sent"[^>]*>([\s\S]*?)<\/p>/), COPY.sentNotice);
    assert.equal(attrOf('profile-email-otp', 'placeholder'), COPY.otpPlaceholder);
    assert.equal(inner(/<button[^>]*id="verify-email-btn"[^>]*>([\s\S]*?)<\/button>/), COPY.verify);
    assert.equal(inner(/<button[^>]*id="edit-email-btn"[^>]*>([\s\S]*?)<\/button>/), COPY.editEmail);
});

test('the email section starts hidden in the markup', () => {
    const tag = html.match(/<div[^>]*id="profile-email-section"[^>]*>/);
    assert.ok(tag, 'the email section exists');
    assert.match(tag[0], /\bhidden\b/);
});

const placeholderRule = (id) => {
    const styleText = (html.match(/<style[^>]*>([\s\S]*?)<\/style>/g) || [])
        .map((block) => block.replace(/<\/?style[^>]*>/g, ''))
        .join('\n');
    return [...styleText.matchAll(/([^{}]+)\{([^}]*)\}/g)]
        .filter((rule) => rule[1].includes(`#${id}:placeholder-shown`))
        .map((rule) => rule[2])
        .join(' ');
};

test('an empty email, phone or code field renders its Persian placeholder right to left', () => {
    // The identity fields now open holding the value on the account, so this
    // rule only ever speaks for a field the reader has not filled yet: an
    // address the account does not carry, and the two code boxes.
    for (const id of ['profile-email-input', 'profile-email-otp', 'profile-phone-input', 'profile-phone-otp']) {
        const body = placeholderRule(id);
        assert.match(body, /direction:\s*rtl/, `${id} needs direction: rtl while :placeholder-shown`);
        assert.match(body, /text-align:\s*right/, `${id} needs text-align: right while :placeholder-shown`);
    }
});

test('a filled email or code field keeps its left-to-right direction', () => {
    // All four carry their direction in the markup and not in CSS: a value the
    // dialog paints itself is not :placeholder-shown, so the rule above has
    // nothing to say about it and only dir= keeps an address or a number
    // reading left to right inside an RTL page.
    for (const id of ['profile-email-input', 'profile-email-otp', 'profile-phone-input', 'profile-phone-otp']) {
        assert.equal(attrOf(id, 'dir'), 'ltr', `${id} must not inherit the page direction`);
    }
});

test('the dynamic messages hold the exact provided strings', () => {
    const account = load();
    assert.equal(account.ACCOUNT_COPY.emailExists, COPY.emailExists);
    assert.equal(account.ACCOUNT_COPY.invalidOtp, COPY.invalidOtp);
    assert.equal(account.ACCOUNT_COPY.rateLimit, COPY.rateLimit);
    assert.equal(account.ACCOUNT_COPY.emailSuccess, COPY.emailSuccess);
    assert.equal(account.ACCOUNT_COPY.emailSameAsCurrent, COPY.emailSameAsCurrent);
    /* The email leg borrows the sentences the phone flow already owns rather
       than keeping a second copy of the same words. */
    assert.equal(account.PHONE_COPY.sendFailed, COPY.sendFailed);
    assert.equal(account.PHONE_COPY.resend, COPY.resendIdle);
    assert.equal(account.PHONE_COPY.resendCountdown, COPY.resendCountdown);
    assert.equal(account.PHONE_COPY.phoneSameAsCurrent, COPY.phoneSameAsCurrent);
    assert.equal(account.accountErrorText({ status: 500 }, 'send'), COPY.sendFailed);
});

test('the email section opens for anyone signed in, to add or to change', () => {
    const without = setup();
    assert.equal(el(without, 'profile-email-section').hidden, false);
    assert.equal(el(without, 'profile-email-add').hidden, false);
    assert.equal(el(without, 'profile-email-verify').hidden, true);

    const withEmail = setup({ user: { id: 'user-2', email: 'reader@example.test' } });
    assert.equal(el(withEmail, 'profile-email-section').hidden, false);
    assert.equal(el(withEmail, 'profile-email-add').hidden, false);
    assert.equal(el(withEmail, 'profile-email-verify').hidden, true);
});

const OWNER_FIRST_RUN_TITLE = 'نام شما در نشر اسب';

test('a first run for a phone-only user asks only for a name', () => {
    const h = setup({ user: { id: 'user-1', email: '' }, mode: 'first-run' });

    assert.equal(el(h, 'profile-email-section').hidden, true);
    assert.equal(el(h, 'open-delete-account').hidden, true);
    assert.equal(el(h, 'profile-name-input').hidden, false);
    assert.equal(el(h, 'save-profile-name-btn').hidden, false);
    assert.equal(el(h, 'account-modal-title').textContent, OWNER_FIRST_RUN_TITLE);
});

test('a first run for an email user still asks only for a name', () => {
    const h = setup({
        user: { id: 'user-2', email: 'reader@example.test' },
        mode: 'first-run'
    });

    assert.equal(el(h, 'profile-email-section').hidden, true);
    assert.equal(el(h, 'open-delete-account').hidden, true);
    assert.equal(el(h, 'profile-name-input').hidden, false);
    assert.equal(el(h, 'save-profile-name-btn').hidden, false);
});

test('a manual open for a phone-only user still offers the email section', () => {
    const h = setup({ user: { id: 'user-1', email: '' }, mode: 'first-run' });

    h.modal.show();

    assert.equal(el(h, 'profile-email-section').hidden, false);
    assert.equal(el(h, 'open-delete-account').hidden, false);
    assert.equal(el(h, 'account-modal-title').textContent, COPY.title);
});

test('after the first name is saved a later manual open shows the full modal', async () => {
    const h = setup({ user: { id: 'user-1', email: '' }, mode: 'first-run' });
    el(h, 'profile-name-input').value = 'نام تازه';

    const result = await h.modal.submitName();
    assert.equal(result.ok, true);
    assert.deepEqual(h.names, ['نام تازه']);

    h.modal.show();

    assert.equal(el(h, 'profile-email-section').hidden, false);
    assert.equal(el(h, 'open-delete-account').hidden, false);
    assert.equal(el(h, 'account-modal-title').textContent, COPY.title);
});

test('saving the name closes the account modal before the welcome', () => {
    assert.match(
        html,
        /onNameSaved:\s*\(newName\)\s*=>\s*\{[\s\S]*?closeEditModal\(\);/
    );
});

test('saving the name leaves the email flow untouched', async () => {
    const h = setup();
    el(h, 'profile-name-input').value = '  نام تازه  ';

    const result = await h.modal.submitName();

    assert.equal(result.ok, true);
    assert.deepEqual(JSON.parse(JSON.stringify(h.calls.updateUser)), [{ data: { full_name: 'نام تازه' } }]);
    assert.deepEqual(h.calls.verifyOtp, []);
    assert.equal(h.calls.from.length, 1);
    assert.equal(h.calls.from[0].table, 'profiles');
    assert.deepEqual(JSON.parse(JSON.stringify(h.calls.from[0].row)), { full_name: 'نام تازه' });
    assert.deepEqual(h.names, ['نام تازه']);
    assert.equal(el(h, 'profile-email-section').hidden, false);
    assert.equal(el(h, 'profile-email-add').hidden, false);
    assert.equal(el(h, 'profile-email-verify').hidden, true);
    assert.equal(el(h, 'profile-email-input').value, '');
});

test('a submitted address switches to the code step without closing the modal', async () => {
    const h = setup();
    el(h, 'profile-email-input').value = 'new@example.test';

    const result = await h.modal.sendCode();

    assert.equal(result.ok, true);
    assert.deepEqual(JSON.parse(JSON.stringify(h.calls.updateUser)), [{ email: 'new@example.test' }]);
    assert.equal(el(h, 'profile-email-add').hidden, true);
    assert.equal(el(h, 'profile-email-verify').hidden, false);
    assert.equal(el(h, 'edit-profile-modal').hidden, false);
    assert.equal(el(h, 'profile-email-msg').textContent, '');
});

test('an empty address submits nothing', async () => {
    const h = setup();
    el(h, 'profile-email-input').value = '   ';

    const result = await h.modal.sendCode();

    assert.equal(result.ok, false);
    assert.equal(h.calls.updateUser.length, 0);
    assert.equal(el(h, 'profile-email-add').hidden, false);
});

test('a duplicate address shows the exact email-exists message', async () => {
    const h = setup({
        script: { updateUser: () => ({ data: {}, error: { status: 422, code: 'email_exists' } }) }
    });
    el(h, 'profile-email-input').value = 'taken@example.test';

    const result = await h.modal.sendCode();

    assert.equal(result.ok, false);
    assert.equal(el(h, 'profile-email-msg').textContent, COPY.emailExists);
    assert.equal(el(h, 'profile-email-add').hidden, false);
    assert.equal(el(h, 'profile-email-verify').hidden, true);
});

test('a rate-limited address submission shows the exact message', async () => {
    const h = setup({
        script: { updateUser: () => ({ data: {}, error: { status: 429 } }) }
    });
    el(h, 'profile-email-input').value = 'new@example.test';

    await h.modal.sendCode();

    assert.equal(el(h, 'profile-email-msg').textContent, COPY.rateLimit);
    assert.equal(el(h, 'profile-email-add').hidden, false);
});

test('the code is verified against the address that was submitted', async () => {
    const h = setup();
    el(h, 'profile-email-input').value = ' new@example.test ';
    await h.modal.sendCode();
    el(h, 'profile-email-otp').value = ' 123456 ';

    const result = await h.modal.verifyCode();

    assert.equal(result.ok, true);
    assert.deepEqual(JSON.parse(JSON.stringify(h.calls.verifyOtp)), [{
        email: 'new@example.test',
        token: '123456',
        type: 'email_change'
    }]);
});

test('Persian digits with a space become ASCII digits in the payload', async () => {
    const h = setup();
    el(h, 'profile-email-input').value = 'new@example.test';
    await h.modal.sendCode();
    el(h, 'profile-email-otp').value = '۱۲۳۴ ۵۶';

    const result = await h.modal.verifyCode();

    assert.equal(result.ok, true);
    assert.deepEqual(JSON.parse(JSON.stringify(h.calls.verifyOtp)), [{
        email: 'new@example.test',
        token: '123456',
        type: 'email_change'
    }]);
});

test('Arabic digits with a zero-width non-joiner become ASCII digits in the payload', async () => {
    const h = setup();
    el(h, 'profile-email-input').value = 'new@example.test';
    await h.modal.sendCode();
    el(h, 'profile-email-otp').value = '١٢٣٤\u200C٥٦';

    const result = await h.modal.verifyCode();

    assert.equal(result.ok, true);
    assert.deepEqual(JSON.parse(JSON.stringify(h.calls.verifyOtp)), [{
        email: 'new@example.test',
        token: '123456',
        type: 'email_change'
    }]);
});

test('a verified address updates identity and shows the success notice', async () => {
    const h = setup();
    el(h, 'profile-email-input').value = 'new@example.test';
    await h.modal.sendCode();
    el(h, 'profile-email-otp').value = '123456';

    const result = await h.modal.verifyCode();

    assert.equal(result.ok, true);
    assert.equal(h.user.email, 'new@example.test');
    assert.deepEqual(h.connected, ['new@example.test']);
    assert.equal(el(h, 'profile-email-msg').textContent, COPY.emailSuccess);
    assert.equal(el(h, 'profile-email-add').hidden, true);
    assert.equal(el(h, 'profile-email-verify').hidden, true);
});

test('an invalid or expired code shows the exact message and keeps the code step', async () => {
    const h = setup({
        script: { verifyOtp: () => ({ data: {}, error: { status: 403, code: 'otp_expired' } }) }
    });
    el(h, 'profile-email-input').value = 'new@example.test';
    await h.modal.sendCode();
    el(h, 'profile-email-otp').value = '000000';

    const result = await h.modal.verifyCode();

    assert.equal(result.ok, false);
    assert.equal(el(h, 'profile-email-msg').textContent, COPY.invalidOtp);
    assert.equal(el(h, 'profile-email-verify').hidden, false);
    assert.equal(h.user.email, '');
    assert.deepEqual(h.connected, []);
});

test('a rate-limited verification shows the exact message', async () => {
    const h = setup({
        script: { verifyOtp: () => ({ data: {}, error: { status: 429 } }) }
    });
    el(h, 'profile-email-input').value = 'new@example.test';
    await h.modal.sendCode();
    el(h, 'profile-email-otp').value = '123456';

    await h.modal.verifyCode();

    assert.equal(el(h, 'profile-email-msg').textContent, COPY.rateLimit);
    assert.equal(el(h, 'profile-email-verify').hidden, false);
});

test('the edit button returns to the address form and clears the notice', async () => {
    const h = setup();
    el(h, 'profile-email-input').value = 'new@example.test';
    await h.modal.sendCode();

    h.modal.editEmail();

    assert.equal(el(h, 'profile-email-add').hidden, false);
    assert.equal(el(h, 'profile-email-verify').hidden, true);
    assert.equal(el(h, 'profile-email-msg').textContent, '');
    assert.equal(el(h, 'profile-email-input').value, 'new@example.test');
});

test('an empty code submits nothing', async () => {
    const h = setup();
    el(h, 'profile-email-input').value = 'new@example.test';
    await h.modal.sendCode();
    el(h, 'profile-email-otp').value = '   ';

    const result = await h.modal.verifyCode();

    assert.equal(result.ok, false);
    assert.equal(h.calls.verifyOtp.length, 0);
});

const EMAIL_ONLY = { id: 'user-3', email: 'reader@example.test', phone: '' };
const EMAIL_AND_PHONE = { id: 'user-4', email: 'reader@example.test', phone: '+989121234567' };

test('the phone form carries its exact label, placeholder and action', () => {
    assert.equal(inner(/<label[^>]*for="profile-phone-input"[^>]*>([\s\S]*?)<\/label>/), COPY.phoneLabel);
    assert.equal(attrOf('profile-phone-input', 'type'), 'tel');
    assert.equal(attrOf('profile-phone-input', 'dir'), 'ltr');
    assert.equal(attrOf('profile-phone-input', 'placeholder'), COPY.phonePlaceholder);
    assert.equal(inner(/<button[^>]*id="send-phone-code-btn"[^>]*>([\s\S]*?)<\/button>/), COPY.sendCode);
});

test('the phone code step carries its placeholder, action and resend', () => {
    assert.equal(attrOf('profile-phone-otp', 'type'), 'tel');
    assert.equal(attrOf('profile-phone-otp', 'dir'), 'ltr');
    assert.equal(attrOf('profile-phone-otp', 'placeholder'), COPY.otpPlaceholder);
    assert.equal(inner(/<button[^>]*id="verify-phone-btn"[^>]*>([\s\S]*?)<\/button>/), COPY.verifyPhone);
    assert.equal(inner(/<button[^>]*id="resend-phone-code-btn"[^>]*>([\s\S]*?)<\/button>/), COPY.resendIdle);
});

test('the phone section starts hidden in the markup', () => {
    const tag = html.match(/<div[^>]*id="profile-phone-section"[^>]*>/);
    assert.ok(tag, 'the phone section exists');
    assert.match(tag[0], /\bhidden\b/);
});

test('the phone messages hold the exact provided strings', () => {
    const account = load();
    assert.equal(account.PHONE_COPY.invalid, COPY.phoneInvalid);
    assert.equal(account.PHONE_COPY.exists, COPY.phoneExists);
    assert.equal(account.PHONE_COPY.rateLimit, COPY.rateLimit);
    assert.equal(account.PHONE_COPY.invalidOtp, COPY.invalidOtp);
    assert.equal(account.PHONE_COPY.success, COPY.phoneSuccess);
    assert.equal(account.PHONE_COPY.phoneSameAsCurrent, COPY.phoneSameAsCurrent);
});

test('an email-only user reaches both sections in a manual open', () => {
    const h = setup({ user: { ...EMAIL_ONLY } });

    assert.equal(el(h, 'profile-email-section').hidden, false);
    assert.equal(el(h, 'profile-phone-section').hidden, false);
    assert.equal(el(h, 'profile-phone-add').hidden, false);
    assert.equal(el(h, 'profile-phone-verify').hidden, true);
});

test('a user with both an email and a phone can change either', () => {
    const h = setup({ user: { ...EMAIL_AND_PHONE } });

    assert.equal(el(h, 'profile-email-section').hidden, false);
    assert.equal(el(h, 'profile-phone-section').hidden, false);
});

test('a phone-only user reaches both sections too', () => {
    const h = setup({ user: { id: 'user-5', email: '', phone: '+989121234567' } });

    assert.equal(el(h, 'profile-email-section').hidden, false);
    assert.equal(el(h, 'profile-phone-section').hidden, false);
});

test('a first run hides the phone section even after a full open', () => {
    const h = setup({ user: { ...EMAIL_ONLY }, mode: 'first-run' });
    assert.equal(el(h, 'profile-phone-section').hidden, true);

    h.modal.show();
    assert.equal(el(h, 'profile-phone-section').hidden, false);

    h.modal.show('first-run');
    assert.equal(el(h, 'profile-phone-section').hidden, true);
});

test('an invalid phone number sends nothing and shows the exact message', async () => {
    const h = setup({ user: { ...EMAIL_ONLY } });
    el(h, 'profile-phone-input').value = '12345';

    const result = await h.modal.sendPhoneCode();

    assert.equal(result.ok, false);
    assert.equal(h.calls.updateUser.length, 0);
    assert.equal(el(h, 'profile-phone-msg').textContent, COPY.phoneInvalid);
    assert.equal(el(h, 'profile-phone-add').hidden, false);
    assert.equal(el(h, 'profile-phone-verify').hidden, true);
});

test('a Persian-digit mobile is sent in canonical +98 form', async () => {
    const h = setup({ user: { ...EMAIL_ONLY } });
    el(h, 'profile-phone-input').value = '۰۹۱۲ ۱۲۳ ۴۵۶۷';

    const result = await h.modal.sendPhoneCode();

    assert.equal(result.ok, true);
    assert.deepEqual(JSON.parse(JSON.stringify(h.calls.updateUser)), [{ phone: '+989121234567' }]);
    assert.equal(el(h, 'profile-phone-add').hidden, true);
    assert.equal(el(h, 'profile-phone-verify').hidden, false);
    assert.equal(el(h, 'profile-phone-msg').textContent, '');
});

test('a duplicate phone shows the exact phone-exists message', async () => {
    const h = setup({
        user: { ...EMAIL_ONLY },
        script: { updateUser: () => ({ data: {}, error: { status: 422, code: 'phone_exists' } }) }
    });
    el(h, 'profile-phone-input').value = '09121234567';

    const result = await h.modal.sendPhoneCode();

    assert.equal(result.ok, false);
    assert.equal(el(h, 'profile-phone-msg').textContent, COPY.phoneExists);
    assert.equal(el(h, 'profile-phone-add').hidden, false);
    assert.equal(el(h, 'profile-phone-verify').hidden, true);
});

test('a rate-limited phone submission shows the exact message', async () => {
    const h = setup({
        user: { ...EMAIL_ONLY },
        script: { updateUser: () => ({ data: {}, error: { status: 429, code: 'over_sms_send_rate_limit' } }) }
    });
    el(h, 'profile-phone-input').value = '09121234567';

    await h.modal.sendPhoneCode();

    assert.equal(el(h, 'profile-phone-msg').textContent, COPY.rateLimit);
    assert.equal(el(h, 'profile-phone-add').hidden, false);
});

test('the code is verified against the submitted phone with phone_change', async () => {
    const h = setup({ user: { ...EMAIL_ONLY } });
    el(h, 'profile-phone-input').value = '09121234567';
    await h.modal.sendPhoneCode();
    el(h, 'profile-phone-otp').value = '۱۲۳۴ ۵۶';

    const result = await h.modal.verifyPhoneCode();

    assert.equal(result.ok, true);
    assert.deepEqual(JSON.parse(JSON.stringify(h.calls.verifyOtp)), [{
        phone: '+989121234567',
        token: '123456',
        type: 'phone_change'
    }]);
});

test('a verified phone updates identity, paints it and shows the success notice', async () => {
    const h = setup({ user: { ...EMAIL_ONLY } });
    el(h, 'profile-phone-input').value = '09121234567';
    await h.modal.sendPhoneCode();
    el(h, 'profile-phone-otp').value = '123456';

    const result = await h.modal.verifyPhoneCode();

    assert.equal(result.ok, true);
    assert.equal(h.user.phone, '+989121234567');
    assert.equal(el(h, 'profile-phone-msg').textContent, COPY.phoneSuccess);
    assert.equal(el(h, 'profile-phone-add').hidden, true);
    assert.equal(el(h, 'profile-phone-verify').hidden, true);
    assert.equal(el(h, 'profile-phone-line').hidden, false);
    assert.equal(el(h, 'profile-display-phone').textContent, '۰۹۱۲۱۲۳۴۵۶۷');
});

test('after the phone is connected a later open still offers it', async () => {
    const h = setup({ user: { ...EMAIL_ONLY } });
    el(h, 'profile-phone-input').value = '09121234567';
    await h.modal.sendPhoneCode();
    el(h, 'profile-phone-otp').value = '123456';
    await h.modal.verifyPhoneCode();

    h.modal.show();

    assert.equal(el(h, 'profile-phone-section').hidden, false);
    assert.equal(el(h, 'profile-phone-add').hidden, false);
    assert.equal(el(h, 'profile-phone-verify').hidden, true);
});

test('an invalid code shows the exact message and keeps the code step', async () => {
    const h = setup({
        user: { ...EMAIL_ONLY },
        script: { verifyOtp: () => ({ data: {}, error: { status: 403, code: 'otp_expired' } }) }
    });
    el(h, 'profile-phone-input').value = '09121234567';
    await h.modal.sendPhoneCode();
    el(h, 'profile-phone-otp').value = '000000';

    const result = await h.modal.verifyPhoneCode();

    assert.equal(result.ok, false);
    assert.equal(el(h, 'profile-phone-msg').textContent, COPY.invalidOtp);
    assert.equal(el(h, 'profile-phone-verify').hidden, false);
    assert.equal(h.user.phone, '');
});

test('resend waits out its cooldown and then asks for a new code', async () => {
    let clock = 1000000;
    const h = setup({ user: { ...EMAIL_ONLY }, now: () => clock });
    el(h, 'profile-phone-input').value = '09121234567';
    await h.modal.sendPhoneCode();
    assert.equal(h.calls.updateUser.length, 1);

    const early = await h.modal.resendPhoneCode();
    assert.equal(early.ok, false);
    assert.equal(h.calls.updateUser.length, 1);
    assert.equal(el(h, 'resend-phone-code-btn').disabled, true);

    clock += 121000;
    const later = await h.modal.resendPhoneCode();
    assert.equal(later.ok, true);
    assert.equal(h.calls.updateUser.length, 2);
    assert.deepEqual(JSON.parse(JSON.stringify(h.calls.updateUser[1])), { phone: '+989121234567' });
});

/* --- Changing an identity the account already has --- */

test('an address already on the account is refused before anything is sent', async () => {
    const h = setup({ user: { ...EMAIL_ONLY } });
    el(h, 'profile-email-input').value = 'reader@example.test';

    const result = await h.modal.sendCode();

    assert.equal(result.ok, false);
    assert.equal(h.calls.updateUser.length, 0);
    assert.equal(el(h, 'profile-email-msg').textContent, COPY.emailSameAsCurrent);
    assert.equal(el(h, 'profile-email-add').hidden, false);
    assert.equal(el(h, 'profile-email-verify').hidden, true);
});

test('the same-address check ignores case and the spaces around it', async () => {
    const h = setup({ user: { id: 'user-9', email: 'Reader@Example.test', phone: '' } });
    el(h, 'profile-email-input').value = '  reader@example.test  ';

    const result = await h.modal.sendCode();

    assert.equal(result.ok, false);
    assert.equal(h.calls.updateUser.length, 0);
    assert.equal(el(h, 'profile-email-msg').textContent, COPY.emailSameAsCurrent);
});

test('a different address on an account that has one starts the change', async () => {
    const h = setup({ user: { ...EMAIL_ONLY } });
    el(h, 'profile-email-input').value = 'moved@example.test';

    const result = await h.modal.sendCode();

    assert.equal(result.ok, true);
    assert.deepEqual(JSON.parse(JSON.stringify(h.calls.updateUser)), [{ email: 'moved@example.test' }]);
    assert.equal(el(h, 'profile-email-add').hidden, true);
    assert.equal(el(h, 'profile-email-verify').hidden, false);
});

test('a number already on the account is refused before anything is sent', async () => {
    const h = setup({ user: { id: 'user-10', email: '', phone: '+989121234567' } });
    el(h, 'profile-phone-input').value = '۰۹۱۲ ۱۲۳ ۴۵۶۷';

    const result = await h.modal.sendPhoneCode();

    assert.equal(result.ok, false);
    assert.equal(h.calls.updateUser.length, 0);
    assert.equal(el(h, 'profile-phone-msg').textContent, COPY.phoneSameAsCurrent);
    assert.equal(el(h, 'profile-phone-add').hidden, false);
    assert.equal(el(h, 'profile-phone-verify').hidden, true);
});

test('the email code step carries a resend button', () => {
    assert.equal(
        inner(/<button[^>]*id="resend-email-code-btn"[^>]*>([\s\S]*?)<\/button>/),
        COPY.resendIdle
    );
});

test('resending the email code waits out the cooldown, then asks auth.resend', async () => {
    let clock = 1000000;
    const h = setup({ user: { ...EMAIL_ONLY }, now: () => clock });
    el(h, 'profile-email-input').value = 'moved@example.test';
    await h.modal.sendCode();

    assert.equal(el(h, 'resend-email-code-btn').disabled, true);
    assert.equal(
        el(h, 'resend-email-code-btn').innerText,
        COPY.resendCountdown.replace('{seconds}', '۱۲۰')
    );

    const early = await h.modal.resendEmailCode();
    assert.equal(early.ok, false);
    assert.equal(h.calls.resend.length, 0);

    clock += 121000;
    const later = await h.modal.resendEmailCode();
    assert.equal(later.ok, true);
    assert.deepEqual(JSON.parse(JSON.stringify(h.calls.resend)), [
        { type: 'email_change', email: 'moved@example.test' }
    ]);
});

test('a failed email send says so instead of staying silent', async () => {
    const h = setup({
        user: { ...EMAIL_ONLY },
        script: { updateUser: () => ({ data: {}, error: { status: 500 } }) }
    });
    el(h, 'profile-email-input').value = 'moved@example.test';

    const result = await h.modal.sendCode();

    assert.equal(result.ok, false);
    assert.equal(el(h, 'profile-email-msg').textContent, COPY.sendFailed);
});

test('a wrong or expired email code keeps its own message, not the send one', async () => {
    const h = setup({
        user: { ...EMAIL_ONLY },
        script: { verifyOtp: () => ({ data: {}, error: { status: 403, code: 'otp_expired' } }) }
    });
    el(h, 'profile-email-input').value = 'moved@example.test';
    await h.modal.sendCode();
    el(h, 'profile-email-otp').value = '000000';

    await h.modal.verifyCode();

    assert.equal(el(h, 'profile-email-msg').textContent, COPY.invalidOtp);
});

test('a verified email takes the address the server reports, not the local guess', async () => {
    const h = setup({
        user: { ...EMAIL_ONLY },
        script: {
            verifyOtp: () => ({ data: { user: null }, error: null }),
            getUser: () => ({ data: { user: { email: 'server@example.test', phone: '' } }, error: null })
        }
    });
    el(h, 'profile-email-input').value = 'moved@example.test';
    await h.modal.sendCode();
    el(h, 'profile-email-otp').value = '123456';

    const result = await h.modal.verifyCode();

    assert.equal(result.ok, true);
    assert.equal(h.calls.getUser.length, 1);
    assert.equal(h.user.email, 'server@example.test');
    assert.deepEqual(h.connected, ['server@example.test']);
});

test('a verified phone tells the page and takes the number the server reports', async () => {
    const h = setup({
        user: { ...EMAIL_ONLY },
        script: {
            verifyOtp: () => ({ data: { user: null }, error: null }),
            getUser: () => ({
                data: { user: { email: 'reader@example.test', phone: '+989121234567' } },
                error: null
            })
        }
    });
    el(h, 'profile-phone-input').value = '09121234567';
    await h.modal.sendPhoneCode();
    el(h, 'profile-phone-otp').value = '123456';

    const result = await h.modal.verifyPhoneCode();

    assert.equal(result.ok, true);
    assert.equal(h.calls.getUser.length, 1);
    assert.equal(h.user.phone, '+989121234567');
    assert.deepEqual(h.phones, ['+989121234567']);
    assert.equal(el(h, 'profile-phone-line').hidden, false);
    assert.equal(el(h, 'profile-display-phone').textContent, '۰۹۱۲۱۲۳۴۵۶۷');
});

const NEWSLETTER_COPY = {
    addEmail: 'برای استفاده از خبرنامه لطفاً در قسمت اطلاعات حساب ایمیل خود را اضافه کنید.',
    unavailable: 'وضعیت خبرنامه در دسترس نیست.',
    subscribed: 'شما عضو خبرنامه هستید'
};

const newsletterStatus = (ok, subscribed = false) => ({
    ok,
    json: async () => ({ subscribed })
});

const setupNewsletter = async ({ user, status = newsletterStatus(false) } = {}) => {
    assert.ok(NEWSLETTER_BLOCK, 'the newsletter block is missing');
    const doc = makeDoc();
    const calls = [];
    const context = vm.createContext({
        user,
        document: doc,
        window: {
            asbSupabase: {
                auth: {
                    getSession: async () => ({
                        data: { session: { access_token: 'test-token' } }
                    })
                }
            }
        },
        fetch: async (...args) => {
            calls.push(args);
            return typeof status === 'function' ? status(...args) : status;
        }
    });

    await vm.runInContext(
        `(async () => {${NEWSLETTER_BLOCK[1]}\n`
        + ';globalThis.__newsletter = { loadNewsletter: typeof loadNewsletter === \'function\' ? loadNewsletter : null };})()',
        context,
        { filename: 'newsletter.js' }
    );
    // The status check no longer holds up the rest of the page; let it land.
    await new Promise((resolve) => setTimeout(resolve, 0));
    return { doc, user, calls, newsletter: context.__newsletter };
};

test('a phone-only account is told to add an email without querying its newsletter status', async () => {
    const h = await setupNewsletter({
        user: { id: 'user-6', email: '', phone: '+989121234567' },
        status: newsletterStatus(true, true)
    });

    assert.equal(el(h, 'newsletter-state').textContent, NEWSLETTER_COPY.addEmail);
    assert.equal(h.calls.length, 0);
    assert.equal(el(h, 'newsletter-toggle').hidden, true);
});

test('a signed-in account with an email still gets the general newsletter failure message', async () => {
    const h = await setupNewsletter({
        user: { id: 'user-7', email: 'reader@example.test', phone: '' },
        status: newsletterStatus(false)
    });

    assert.equal(el(h, 'newsletter-state').textContent, NEWSLETTER_COPY.unavailable);
    assert.equal(h.calls.length, 1);
});

test('connecting an email refreshes the newsletter card without reloading the page', async () => {
    const h = await setupNewsletter({
        user: { id: 'user-8', email: '', phone: '+989121234567' },
        status: newsletterStatus(true, true)
    });

    assert.equal(typeof h.newsletter.loadNewsletter, 'function');
    h.user.email = 'reader@example.test';
    await h.newsletter.loadNewsletter();

    assert.equal(h.calls.length, 1);
    assert.equal(String(h.calls[0][0]), '/api/newsletter/status');
    assert.equal(el(h, 'newsletter-state').textContent, NEWSLETTER_COPY.subscribed);
    assert.equal(el(h, 'newsletter-toggle').hidden, false);
});

test('the page callback paints the new email and reloads the newsletter card', async () => {
    const callbackSource = html.match(/^\s*onEmailConnected:\s*(\(\)\s*=>.*?)\s*,?\s*$/m);
    assert.ok(callbackSource, 'the account modal has an email-connection callback');
    let painted = 0;
    let refreshed = 0;
    const callback = vm.runInNewContext(`(${callbackSource[1]})`, {
        user: { id: 'user-9', email: 'reader@example.test', phone: '' },
        paintProfileIdentity: () => { painted++; },
        loadNewsletter: async () => { refreshed++; }
    });

    await callback();

    assert.equal(painted, 1);
    assert.equal(refreshed, 1);
});

test('the page repaints the identity rows when a phone is connected', () => {
    const callbackSource = html.match(/^\s*onPhoneConnected:\s*(\(\)\s*=>.*?)\s*,?\s*$/m);
    assert.ok(callbackSource, 'the account modal has a phone-connection callback');
    let painted = 0;
    const callback = vm.runInNewContext(`(${callbackSource[1]})`, {
        user: { id: 'user-11', email: 'reader@example.test', phone: '+989121234567' },
        paintProfileIdentity: () => { painted++; }
    });

    callback();

    assert.equal(painted, 1);
});

test('the resend button on the email code step is wired to the dialog', () => {
    assert.match(
        html,
        /getElementById\('resend-email-code-btn'\)\s*\n\s*\.addEventListener\('click', \(\) => accountModal\.resendEmailCode\(\)\)/
    );
});
