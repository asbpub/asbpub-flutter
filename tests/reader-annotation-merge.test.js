'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');

const {
    mergeAnnotationSets,
    mergeRenderedAnnotations,
    removeAnnotationById,
    buildNoteWrites,
    resolveAnnotationOwnership,
    mergePendingDeletions,
    acknowledgePendingDeletions
} = require('../js/src/19a-annotation-merge.js');

const highlight = (id, overrides = {}) => ({
    id,
    paragraphId: `p-${id}`,
    startOffset: 1,
    endOffset: 5,
    text: `text-${id}`,
    color: 'ochre',
    isNote: false,
    noteData: null,
    ...overrides
});

test('an empty cloud does not remove local annotations', () => {
    const local = [highlight('local-1'), highlight('local-2')];

    assert.deepEqual(mergeAnnotationSets(local, []), local);
});

test('a cloud subset cannot remove local-only annotations', () => {
    const localOne = highlight('shared', { noteData: 'local edit' });
    const localTwo = highlight('local-only');
    const remoteShared = highlight('shared', { noteData: 'cloud edit' });

    const merged = mergeAnnotationSets([localOne, localTwo], [remoteShared]);

    assert.deepEqual(merged.map(item => item.id).sort(), ['local-only', 'shared']);
    assert.equal(merged.find(item => item.id === 'shared').noteData, 'local edit');
});

test('remote-only annotations are added during merge', () => {
    const merged = mergeAnnotationSets([highlight('local')], [highlight('remote')]);

    assert.deepEqual(merged.map(item => item.id).sort(), ['local', 'remote']);
});

test('the local version wins a same-id merge and keeps a remote note id', () => {
    const local = highlight('same', { noteData: 'device wording' });
    const remote = highlight('same', { noteData: 'cloud wording', noteId: 'note-remote' });

    const merged = mergeAnnotationSets([local], [remote]);

    assert.equal(merged.length, 1);
    assert.equal(merged[0].noteData, 'device wording');
    assert.equal(merged[0].noteId, 'note-remote');
});

test('a local highlight with no note adopts the remote note for the same id', () => {
    const local = highlight('same');
    const remote = highlight('same', {
        isNote: true,
        noteData: 'cloud note',
        noteId: 'note-remote'
    });

    const [merged] = mergeAnnotationSets([local], [remote]);

    assert.equal(merged.isNote, true);
    assert.equal(merged.noteData, 'cloud note');
    assert.equal(merged.noteId, 'note-remote');
    assert.equal(merged.paragraphId, 'p-same');
});

test('a local item missing note text adopts the remote note', () => {
    const local = highlight('same', { isNote: true, noteData: null });
    const remote = highlight('same', {
        isNote: true,
        noteData: 'cloud note',
        noteId: 'note-remote'
    });

    const [merged] = mergeAnnotationSets([local], [remote]);

    assert.equal(merged.isNote, true);
    assert.equal(merged.noteData, 'cloud note');
    assert.equal(merged.noteId, 'note-remote');
});

test('a local note wins over a remote note for the same id', () => {
    const local = highlight('same', {
        isNote: true,
        noteData: 'device wording',
        noteId: 'note-local'
    });
    const remote = highlight('same', {
        isNote: true,
        noteData: 'cloud wording',
        noteId: 'note-remote'
    });

    const [merged] = mergeAnnotationSets([local], [remote]);

    assert.equal(merged.noteData, 'device wording');
    assert.equal(merged.noteId, 'note-local');
});

test('a same-id merge with no note on either side stays a plain highlight', () => {
    const local = highlight('same', { color: 'red' });
    const remote = highlight('same', { color: 'blue' });

    const [merged] = mergeAnnotationSets([local], [remote]);

    assert.equal(merged.isNote, false);
    assert.equal(merged.noteData, null);
    assert.equal(merged.noteId, undefined);
    assert.equal(merged.color, 'red');
});

test('a pending deletion suppresses the matching cloud row but not other rows', () => {
    const remote = [highlight('deleted'), highlight('unrelated')];

    const merged = mergeAnnotationSets([], remote, [{ id: 'deleted' }]);

    assert.deepEqual(merged.map(item => item.id), ['unrelated']);
});

test('removing one annotation leaves every other annotation intact', () => {
    const annotations = [highlight('one'), highlight('two'), highlight('three')];

    const remaining = removeAnnotationById(annotations, 'two');

    assert.deepEqual(remaining.map(item => item.id), ['one', 'three']);
});

test('an unacknowledged deletion stays pending after another deletion succeeds', () => {
    const pending = [
        { id: 'deleted-ok', contentSlug: 'work', owner: 'user-a' },
        { id: 'still-pending', contentSlug: 'work', owner: 'user-a' }
    ];

    const remaining = acknowledgePendingDeletions(pending, ['deleted-ok']);

    assert.deepEqual(remaining.map(item => item.id), ['still-pending']);
});

test('pending deletions merge by owner, work and highlight id', () => {
    const oldEntry = { id: 'one', contentSlug: 'work', owner: 'user-a', at: 1 };
    const replacement = { id: 'one', contentSlug: 'work', owner: 'user-a', at: 2 };
    const otherOwner = { id: 'one', contentSlug: 'work', owner: 'user-b', at: 3 };

    const merged = mergePendingDeletions([oldEntry], [replacement, otherOwner]);

    assert.equal(merged.length, 2);
    assert.equal(merged.find(item => item.owner === 'user-a').at, 2);
});

test('a new note gets a deterministic id and reuses an existing note row', () => {
    const annotations = [
        highlight('highlight-new', { isNote: true, noteData: 'new note' }),
        highlight('highlight-existing', { isNote: true, noteData: 'edited note' })
    ];
    const existingNotes = [{
        id: 'note-existing',
        highlight_id: 'highlight-existing',
        note_text: 'old note',
        created_at: '2026-01-01T00:00:00Z'
    }];

    const writes = buildNoteWrites(annotations, existingNotes, 'user-a', 'work');

    assert.equal(writes.length, 2);
    assert.equal(writes.find(row => row.highlight_id === 'highlight-new').id, 'highlight-new');
    assert.equal(writes.find(row => row.highlight_id === 'highlight-existing').id, 'note-existing');
});

test('multiple existing notes for one highlight choose one deterministically', () => {
    const annotations = [highlight('highlight-1', { isNote: true, noteData: 'visible' })];
    const existingNotes = [
        { id: 'note-z', highlight_id: 'highlight-1', created_at: '2026-02-01T00:00:00Z' },
        { id: 'note-a', highlight_id: 'highlight-1', created_at: '2026-01-01T00:00:00Z' }
    ];

    const reversed = buildNoteWrites(annotations, [...existingNotes].reverse(), 'user-a', 'work');
    const ordered = buildNoteWrites(annotations, existingNotes, 'user-a', 'work');

    assert.equal(ordered.length, 1);
    assert.equal(ordered[0].id, 'note-a');
    assert.equal(reversed[0].id, 'note-a');
});

test('rendered annotations preserve off-screen rows and stored note ids', () => {
    const stored = [
        highlight('offscreen', { noteId: 'note-offscreen' }),
        highlight('visible', { noteId: 'note-visible', noteData: 'old wording' })
    ];
    const rendered = [
        highlight('visible', { noteData: 'new wording' }),
        highlight('new', { noteData: 'fresh' })
    ];

    const merged = mergeRenderedAnnotations(stored, rendered);
    const byId = Object.fromEntries(merged.map(item => [item.id, item]));

    assert.deepEqual(Object.keys(byId).sort(), ['new', 'offscreen', 'visible']);
    assert.equal(byId.visible.noteData, 'new wording');
    assert.equal(byId.visible.noteId, 'note-visible');
    assert.equal(byId.offscreen.noteData, null);
});

test('ownership adoption is explicit and never merges two signed-in accounts', () => {
    assert.equal(resolveAnnotationOwnership(null, 'user-a'), 'adopt_legacy');
    assert.equal(resolveAnnotationOwnership('anonymous', 'user-a'), 'adopt_anonymous');
    assert.equal(resolveAnnotationOwnership('user-a', 'user-a'), 'same_owner');
    assert.equal(resolveAnnotationOwnership('user-a', 'user-b'), 'switch_account');
    assert.equal(resolveAnnotationOwnership('user-a', null), 'signed_out');
});

test('different logical duplicates with different ids both survive', () => {
    const first = highlight('duplicate-a');
    const second = highlight('duplicate-b', {
        paragraphId: first.paragraphId,
        startOffset: first.startOffset,
        endOffset: first.endOffset,
        text: first.text
    });

    const merged = mergeAnnotationSets([first], [second]);

    assert.deepEqual(merged.map(item => item.id).sort(), ['duplicate-a', 'duplicate-b']);
});

test('merging the same response twice is idempotent', () => {
    const local = [highlight('local')];
    const remote = [highlight('remote')];

    const once = mergeAnnotationSets(local, remote);
    const twice = mergeAnnotationSets(once, remote);

    assert.deepEqual(twice, once);
});
