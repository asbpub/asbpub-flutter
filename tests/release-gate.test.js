// Pre-order works stay shut until their release instant, decided by the database.
const test = require('node:test');
const assert = require('node:assert');
const fs = require('fs');
const path = require('path');

const read = (p) => fs.readFileSync(path.join(__dirname, '..', p), 'utf8');
const mig = read('supabase/migrations/46_release_gate.sql');
const rollback = read('supabase/migrations/46_release_gate_ROLLBACK.sql');
const worker = read('asb-backend/src/index.js');
const build = read('build.py');
const reader = read('js/src/16-premium-content-payments.js');
const offline = read('js/src/15a-offline-library.js');

test('the policy gates buyers on release_at and lets admins and creators through', () => {
    assert.match(mig, /public\.is_site_admin\(\)/);
    assert.match(mig, /access_type IN \('admin', 'creator'\)/);
    assert.match(mig, /access_type IN \('purchase', 'gift', 'subscription', 'promo'\)\s*\)\s*AND \(premium_contents\.release_at IS NULL OR premium_contents\.release_at <= now\(\)\)/);
});

test('the rollback restores the policy from 33 word for word', () => {
    const body = (s) => s.slice(s.indexOf('CREATE POLICY'), s.indexOf(');', s.indexOf('CREATE POLICY')) + 2).replace(/\s+/g, ' ');
    assert.strictEqual(body(rollback), body(read('supabase/migrations/33_site_admins.sql')));
});

test('the Worker names the gate only for an entitled reader whose row exists', () => {
    assert.match(worker, /error: gated \? "not_released" : "Purchase required to read this content\."/);
});

test('build.py sends the release instant only while the work is upcoming', () => {
    assert.match(build, /"release_at": release_at or None/);
    assert.match(build, /release_iso if \(is_upcoming and release_iso\) else ''/);
});

test('reader and offline download tell a gated work apart from a refusal', () => {
    assert.match(reader, /notReleased = !!\(errBody && errBody\.error === 'not_released'\)/);
    assert.match(reader, /status === 403 && notReleased/);
    assert.match(offline, /'not-released' : 'no-access'/);
    assert.match(offline, /reason === 'not-released'/);
});
