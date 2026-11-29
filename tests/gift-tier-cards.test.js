// The gift form shows the price it will charge and lets the sender pick the tier.
const test = require('node:test');
const assert = require('node:assert');
const fs = require('fs');
const path = require('path');

const root = path.join(__dirname, '..');
const tpl = fs.readFileSync(path.join(root, 'templates/template.html'), 'utf8');
const js = fs.readFileSync(path.join(root, 'js/src/40-gift-checkout.js'), 'utf8');
const gift = tpl.slice(tpl.indexOf('<template id="gift-checkout-tpl">'), tpl.indexOf('</template>', tpl.indexOf('<template id="gift-checkout-tpl">')));

test('gift form carries both tier cards with their amounts', () => {
    assert.match(gift, /data-gift-tier="base"[\s\S]*?قیمت پایه[\s\S]*?active_price \| fa_money/);
    assert.match(gift, /data-gift-tier="special"[\s\S]*?حمایت ویژه[\s\S]*?special_price \| fa_money/);
});

test('domestic row says پرداخت آنلاین and prints the amount, «داخل ایران» only beside euro', () => {
    assert.ok(!gift.includes('کارت‌به‌کارت'));
    assert.match(gift, /پرداخت آنلاین/);
    assert.match(gift, /rial_lane = 'داخل ایران: ' if paypal_price else ''/);
    assert.ok(!gift.includes('داخل ایران: تومان'));
});

test('both name fields start empty, with no placeholder and no profile prefill', () => {
    assert.doesNotMatch(gift, /id="gift-recipient-name"[^>]*placeholder/);
    assert.doesNotMatch(gift, /id="buyer-name-input"[^>]*placeholder/);
    assert.ok(!js.includes('fillSender'));
});

test('a gift card press moves the paywall light, which is what selectedTier() reads', () => {
    assert.match(js, /#paywall-overlay \.paywall-tier-btn/);
    assert.match(js, /closest\('\.gift-tier-btn'\)/);
    assert.match(js, /paintTiers\(\);\r?\n    \};/);
});
