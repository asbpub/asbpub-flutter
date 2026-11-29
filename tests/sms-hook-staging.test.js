'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const ROOT = path.join(__dirname, '..');
const STAGING = path.join(ROOT, 'tools', 'sms-hook-staging');
const CONFIG = path.join(STAGING, 'wrangler.toml');
const ENTRY = path.join(STAGING, 'index.mjs');
const README = path.join(STAGING, 'README.md');
const PRODUCTION_CONFIG = path.join(ROOT, 'asb-backend', 'wrangler.toml');

const read = (file) => {
    assert.ok(fs.existsSync(file), 'missing ' + file);
    return fs.readFileSync(file, 'utf8');
};

test('staging is its own Worker with its own Durable Object namespace', () => {
    const config = read(CONFIG);

    assert.match(config, /^name = "asb-sms-hook-staging"$/m);
    assert.match(config, /^main = "index\.mjs"$/m);
    assert.match(config, /^workers_dev = true$/m);
    assert.match(config, /name = "SMS_HOOK_DO"/);
    assert.match(config, /class_name = "SmsHookDO"/);
    assert.match(config, /new_sqlite_classes = \["SmsHookDO"\]/);

    for (const forbidden of [
        'wwngxntkhaaplbtxhnuf',
        'SUPABASE_URL',
        'SUPABASE_ANON_KEY',
        'SUPABASE_SERVICE_KEY',
        'ASB_DATA',
        'name = "forms"',
        'ARTICLE_STATS_DO',
        'PUSH_BROADCAST_DO'
    ]) {
        assert.ok(!config.includes(forbidden), 'staging config must not contain ' + forbidden);
    }
});

test('staging entry imports the shared handler and keeps test switches staging-only', () => {
    const entry = read(ENTRY);

    assert.match(entry, /from ['"]\.\.\/\.\.\/asb-backend\/src\/sms-hook\.js['"]/);
    assert.match(entry, /export \{ SmsHookDO \}/);
    assert.ok(entry.includes('SMS_HOOK_FORCE_503'));
    assert.ok(entry.includes('SMS_HOOK_FAKE_SMS'));
});

test('the production wrangler config is untouched by this branch', () => {
    const production = read(PRODUCTION_CONFIG);
    assert.ok(!production.includes('SMS_HOOK_DO'), 'production DO binding must stay out of this branch');
    assert.ok(!production.includes('SmsHookDO'), 'production DO class must stay out of this branch');
});

test('staging instructions start with type wrangler.toml and document caps and stats', () => {
    const readme = read(README);

    assert.match(readme, /type wrangler\.toml/);
    assert.match(readme, /name = "asb-sms-hook-staging"/);
    assert.ok(readme.includes('SMS_CAP_PHONE_MINUTE'));
    assert.ok(readme.includes('SMS_CAP_PHONE_HOUR'));
    assert.ok(readme.includes('SMS_CAP_PHONE_DAY'));
    assert.ok(readme.includes('SMS_CAP_TOTAL_HOUR'));
    assert.ok(readme.includes('SMS_CAP_TOTAL_DAY'));
    assert.ok(readme.includes('X-Asb-Sms-Stats-Secret'));
    assert.ok(readme.includes('auth.users'));
    assert.ok(readme.includes('public.profiles'));
    assert.ok(readme.includes('SMS_HOOK_FORCE_503'));
    assert.ok(readme.includes('SMS_HOOK_FAKE_SMS'));
});

test('no wrangler.staging.toml is placed beside the production config', () => {
    assert.equal(fs.existsSync(path.join(ROOT, 'asb-backend', 'wrangler.staging.toml')), false);
});
