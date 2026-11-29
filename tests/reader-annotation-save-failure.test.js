'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

const READER_SOURCE = fs.readFileSync(
    path.join(__dirname, '..', 'js', 'src', '14-e-reader-engine.js'),
    'utf8'
);
const CORE_SOURCE = fs.readFileSync(
    path.join(__dirname, '..', 'js', 'src', '02-core-utility-functions.js'),
    'utf8'
);
const NOTEBOOK_SOURCE = fs.readFileSync(
    path.join(__dirname, '..', 'templates', 'library_template.html'),
    'utf8'
);

const T1 = 'فضای ذخیره‌ی اسب در این دستگاه پُر است؛ نشانک ذخیره نشد.';
const T2 = 'نشان برداشته شد، اما فضای ذخیره‌ی اسب در این دستگاه پُر است و ممکن است هنوز این‌جا دیده شود.';
const T2H = 'برجسته‌سازی حذف شد، اما فضای ذخیره‌ی اسب در این دستگاه پُر است و ممکن است هنوز این‌جا دیده شود.';
const T2N = 'یادداشت حذف شد، اما فضای ذخیره‌ی اسب در این دستگاه پُر است و ممکن است هنوز این‌جا دیده شود.';
const T3 = 'فضای ذخیره‌ی اسب در این دستگاه پُر است؛ نشانک حذف نشد.';
const T4 = 'فضای ذخیره‌ی اسب در این دستگاه پُر است؛ برجسته‌سازی ذخیره نشد.';
const T5 = 'فضای ذخیره‌ی اسب در این دستگاه پُر است؛ یادداشت ذخیره نشد.';

const constantLine = (name, text) => `const ${name} = '${text}';`;

const sourceBlock = (source, marker, length = 1200) => {
    const start = source.indexOf(marker);
    assert.ok(start !== -1, `missing source marker: ${marker}`);
    return source.slice(start, start + length);
};

const functionBlock = (source, marker) => {
    const start = source.indexOf(marker);
    assert.ok(start !== -1, `missing source marker: ${marker}`);
    const end = source.indexOf('\n    };', start);
    assert.ok(end > start, `unterminated source block: ${marker}`);
    return source.slice(start, end + 7);
};

const safeSetStorageSource = () => {
    const match = CORE_SOURCE.match(/const safeSetStorage = \(key, value\) => \{[\s\S]*?\n\};/);
    assert.ok(match, 'safeSetStorage should exist');
    return match[0];
};

const safeSetStorageWith = (storage) => {
    const context = vm.createContext({
        localStorage: storage,
        console: { warn() {} }
    });
    vm.runInContext(
        `${safeSetStorageSource()}\nglobalThis.run = safeSetStorage;`,
        context
    );
    return context.run;
};

test('safeSetStorage reports whether the local write succeeded', () => {
    const data = new Map();
    const write = safeSetStorageWith({
        setItem(key, value) { data.set(String(key), String(value)); },
        getItem() { return null; }
    });

    assert.equal(write('asb-test', 'value'), true);
    assert.equal(data.get('asb-test'), 'value');

    const quotaError = new Error('QuotaExceededError');
    quotaError.name = 'QuotaExceededError';
    const failingWrite = safeSetStorageWith({
        setItem() { throw quotaError; },
        getItem() { return null; }
    });

    assert.equal(failingWrite('asb-test', 'value'), false);
});

test('the three create/edit paths branch on the local write result', () => {
    const applyBlock = functionBlock(READER_SOURCE, 'const applyHighlightToSelection =');
    assert.match(applyBlock, /const localWritten = applied \? saveHighlightsToStorage\(\) : false;/);
    assert.match(applyBlock, /return \{ hlId, applied, localWritten \};/);

    const saveBlock = functionBlock(READER_SOURCE, 'const saveHighlightsToStorage = () => {');
    assert.match(saveBlock, /const localWritten = safeSetStorage\(highlightsKey, JSON\.stringify\(merged\)\);/);
    assert.match(saveBlock, /ensureOwner\(highlightsKey\)/);
    assert.match(saveBlock, /pushHighlights\(merged\)/);
    assert.match(saveBlock, /return localWritten;/);

    const highlightBlock = sourceBlock(READER_SOURCE, 'const result = applyHighlightToSelection(activeSelectionRange', 850);
    assert.match(highlightBlock, /if \(!result\.applied \|\| result\.localWritten\)/);
    assert.match(highlightBlock, /showReadingToast\('متن برجسته شد\.', 1500\);/);
    assert.match(highlightBlock, /showReadingToast\(highlightSaveFailedText, 3000\);/);
    assert.ok(
        highlightBlock.indexOf('highlightSaveFailedText') > highlightBlock.indexOf('متن برجسته شد'),
        'the failure toast belongs after the success branch'
    );

    const noteCreateBlock = sourceBlock(READER_SOURCE, 'const result = applyHighlightToSelection(pendingNoteRange', 800);
    assert.match(noteCreateBlock, /if \(!result\.applied \|\| result\.localWritten\)/);
    assert.match(noteCreateBlock, /showReadingToast\('یادداشتتان روی متن نشست\.', 2000\);/);
    assert.match(noteCreateBlock, /showReadingToast\(noteSaveFailedText, 3000\);/);

    const noteEditBlock = sourceBlock(READER_SOURCE, 'if (editingNoteId) {', 850);
    assert.match(noteEditBlock, /const localWritten = saveHighlightsToStorage\(\);/);
    assert.match(noteEditBlock, /if \(localWritten\)/);
    assert.match(noteEditBlock, /showReadingToast\('یادداشت به‌روز شد\.', 2000\);/);
    assert.match(noteEditBlock, /showReadingToast\(noteSaveFailedText, 3000\);/);

    assert.ok(
        !/if \(!result\.localWritten\)/.test(highlightBlock),
        'applied === false must not take the save-failed branch'
    );
});

test('the five storage-full call sites use the right constants and exact strings', () => {
    assert.ok(READER_SOURCE.includes(constantLine('bookmarkAddFailedText', T1)));
    assert.ok(READER_SOURCE.includes(constantLine('bookmarkRemoveQueueFailedText', T3)));
    assert.ok(READER_SOURCE.includes(constantLine('bookmarkRemovedLocalStaleText', T2)));
    assert.ok(READER_SOURCE.includes(constantLine('highlightRemovedLocalStaleText', T2H)));
    assert.ok(READER_SOURCE.includes(constantLine('highlightSaveFailedText', T4)));
    assert.ok(READER_SOURCE.includes(constantLine('noteSaveFailedText', T5)));

    const addBookmarkBlock = functionBlock(READER_SOURCE, 'window.toggleBookmarkForSelection = (range) => {');
    assert.match(addBookmarkBlock, /showReadingToast\(bookmarkAddFailedText, 3000\);/);

    const removeBookmarkBlock = functionBlock(READER_SOURCE, 'const removeBookmark = (paragraphId) => {');
    assert.match(removeBookmarkBlock, /showReadingToast\(bookmarkRemoveQueueFailedText, 3000\);/);
    assert.match(removeBookmarkBlock, /result\.localWritten \? '[^']*' : bookmarkRemovedLocalStaleText/);
    assert.match(
        removeBookmarkBlock,
        /if \(!window\.asbBookmarkSync\) \{[\s\S]*?showReadingToast\(annotationDeleteFailedText, 3000\);/
    );

    const forgetBlock = functionBlock(READER_SOURCE, 'const forgetHighlight = (hlId) => {');
    assert.match(forgetBlock, /showReadingToast\(highlightRemovedLocalStaleText, 3000\);/);

    assert.ok(NOTEBOOK_SOURCE.includes(`note: '${T2N}'`));
    assert.ok(NOTEBOOK_SOURCE.includes(`highlight: '${T2H}'`));
    assert.match(NOTEBOOK_SOURCE, /window\.asbToast\(localListNotUpdatedCopy\[entry\.kind\] \|\| localListNotUpdatedCopy\.highlight\);/);

    assert.ok(!READER_SOURCE.includes('localWriteFailedText'));
    assert.ok(!NOTEBOOK_SOURCE.includes('localWriteFailedText'));
});

test('the five messages carry no kasra and only U+200C for ZWNJ', () => {
    for (const text of [T1, T2, T2H, T2N, T3, T4, T5]) {
        assert.ok(!text.includes('\u0650'), `kasra found in: ${text}`);
        assert.ok(text.includes('\u200C'), `ZWNJ missing from: ${text}`);
        for (const char of text) {
            const codePoint = char.codePointAt(0);
            if (codePoint >= 0x200B && codePoint <= 0x200F) {
                assert.equal(codePoint, 0x200C, `unexpected invisible separator in: ${text}`);
            }
        }
    }
});
