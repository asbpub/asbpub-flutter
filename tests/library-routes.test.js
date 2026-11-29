// Library: four tabs, every view has its own address, gifts and downloads live in their own views.
const test = require('node:test');
const assert = require('node:assert');
const fs = require('fs');
const path = require('path');
const lib = fs.readFileSync(path.join(__dirname, '..', 'templates/library_template.html'), 'utf8');

test('the library opens on its own page: six tiles, each with a route, and no pill row', () => {
    assert.doesNotMatch(lib, /class="tab-btn/);
    assert.match(lib, /<div id="tab-home" class="tab-pane active">/);
    const tiles = [...lib.matchAll(/class="lib-tile" data-tile-route="([a-z/]+)"/g)].map((m) => m[1]);
    assert.deepStrictEqual(tiles, ['books', 'notebook', 'stats', 'gifts', 'books/downloads', 'books/shelf/read']);
    assert.match(lib, /const head = ROUTE_PANE\[parts\[0\]\] \? parts\[0\] : 'home';/);
    assert.match(lib, /<div id="tab-gifts" class="tab-pane">\s*<div id="lib-gifts-slot"><\/div>/);
    assert.doesNotMatch(lib, /id="tab-comments"|id="tab-downloads"/);
});

test('«کتاب‌های من» is covers with shelf chips; downloads is a chip', () => {
    assert.match(lib, /<div id="library-grid" class="lib-book-grid">/);
    assert.match(lib, /chipHTML\('downloads', 'بارگیری‌شده', null\)/);
    assert.match(lib, /DEFAULT_SHELVES\.filter\(s => s\.id !== 'reading'\)/);
    assert.match(lib, /<span class="lib-book-state">مطالعه‌شده<\/span>/);
    assert.match(lib, /!flash && book\.percentage > 0/);
});

test('comments are a notebook filter', () => {
    assert.match(lib, /data-note-filter="comments">دیدگاه‌ها</);
    assert.match(lib, /<div id="my-comments-container" class="my-comments-list" hidden>/);
});

test('navigation goes through history so the back button steps back', () => {
    assert.match(lib, /history\.pushState\(\{ libFrom: currentRoute\(\) \|\| 'home' \}, '', hash\)/);
    assert.match(lib, /window\.addEventListener\('popstate', applyRoute\)/);
    assert.match(lib, /navigate\('books\/shelf\/' \+ card\.getAttribute\('data-open-shelf'\)\)/);
    // the first route runs only after the views it calls exist
    assert.ok(lib.indexOf('initRoute();') > lib.indexOf('const showShelfView = () =>'));
});

test('the work menu is book-app rows: shelves with ticks, a new-shelf row, then the actions', () => {
    assert.match(lib, /<p class="lib-menu-label">افزودن به قفسه<\/p>/);
    assert.match(lib, /class="lib-menu-row is-add" data-new-shelf-here/);
    assert.match(lib, /<button type="button" class="lib-menu-row is-danger" id="btn-menu-remove">[\s\S]*?حذف از کتابخانه/);
    assert.match(fs.readFileSync(path.join(__dirname, '..', 'templates/home_template.html'), 'utf8'), /href="\/library#reading" class="continue-all"/);
});

test('the sheet closes with an X, steps back to the panel below, and answers the phone back button', () => {
    assert.match(lib, /id="lib-sheet-back" aria-label="بازگشت" hidden/);
    assert.match(lib, /data-sheet-close aria-label="بستن">[\s\S]*?<line x1="18" y1="6" x2="6" y2="18"><\/line>/);
    assert.match(lib, /panelStack\.push\(currentPanel\)/);
    assert.match(lib, /history\.pushState\(Object\.assign\(\{\}, history\.state, \{ libSheet: true \}\)/);
});

test('«در حال مطالعه»: the last work read leads, the rest are covers', () => {
    assert.match(lib, /html \+= '<div class="path-cards">'/);
    assert.match(lib, /<a class="path-card2" href=/);
});

test('«کارنامه»: summary sentence, 12-week map, four numbers, finished covers', () => {
    assert.match(lib, /id="stats-summary"/);
    assert.match(lib, /const renderCalendar = \(counts\) =>/);
    assert.match(lib, /id="stats-cal-prev" aria-label="ماه قبل"/);
    assert.match(lib, /در این ماه <b>\$\{toPersianDigits\(days\)\} روز<\/b> مطالعه کرده‌اید/);
    assert.match(lib, /id="stats-finished"/);
    assert.match(lib, /book\.isCompleted && view\.shelfId !== 'read'/);
});

test('gifts tab: redeem bar, sent/received switch, status chips in the owner\'s order, code line with copy', () => {
    const gifts = fs.readFileSync(path.join(__dirname, '..', 'js/src/42-library-gifts.js'), 'utf8');
    assert.match(gifts, /class="lib-gift-redeem-bar" data-gift-redeem/);
    assert.match(gifts, /\['all', 'همه'[\s\S]*?\['redeemed', 'دریافت‌شده'[\s\S]*?\['pending', 'در انتظار دریافت'[\s\S]*?\['closed', 'لغوشده'/);
    assert.match(gifts, /data-gift-dir="sent">فرستاده‌ها/);
    assert.match(gifts, /'کد پیگیری' : 'کد هدیه'\}:/);
    assert.match(lib, /42 - weekIndex\(first\) - days\.length/);
});

test('round b: centred calendar label, finished sheet, gift fold and pending-only card', () => {
    const gifts = fs.readFileSync(path.join(__dirname, '..', 'js/src/42-library-gifts.js'), 'utf8');
    assert.match(lib, /<h2 class="stats-head">فعالیت‌های تازه<\/h2>/);
    assert.match(lib, /openSheet\('sheet-finished', 'تمام‌شده‌ها', btn\)/);
    assert.match(gifts, /sent && gift\.code && state === 'pending'/);
    assert.match(gifts, /const FOLD_AT = 5;/);
});

test('notebook: one row per work, opened in place', () => {
    assert.match(lib, /<section class="nb-group\$\{open \? ' is-open' : ''\}" data-nb-slug=/);
    assert.match(lib, /const nbOpen = new Set\(\);/);
});
