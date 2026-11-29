import test from 'node:test';
import assert from 'node:assert/strict';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { isBlockedRelativePath, resolveStaticFile } from './server-routing.mjs';

const ROOT_DIR = path.dirname(fileURLToPath(import.meta.url));

test('resolves root path to index.html', () => {
  const res = resolveStaticFile(ROOT_DIR, '/');
  assert.equal(res.status, 200);
  assert.equal(path.basename(res.filePath), 'index.html');
});

test('resolves cleanUrls for top-level HTML pages', () => {
  for (const route of ['/library', '/support', '/about', '/profile', '/contact']) {
    const res = resolveStaticFile(ROOT_DIR, route);
    assert.equal(res.status, 200, `expected 200 for ${route}`);
    assert.ok(res.filePath.endsWith(`${route.slice(1)}.html`));
  }
});

test('resolves cleanUrls for section and story directories under /main', () => {
  const section = resolveStaticFile(ROOT_DIR, '/main/flash-fiction');
  assert.equal(section.status, 200);
  assert.ok(section.filePath.endsWith(path.join('main', 'flash-fiction', 'index.html')));

  const story = resolveStaticFile(ROOT_DIR, '/main/flash-fiction/single/fredric-brown/answer');
  assert.equal(story.status, 200);
  assert.ok(story.filePath.endsWith(path.join('answer', 'index.html')));

  const creator = resolveStaticFile(ROOT_DIR, '/main/creators/fredric-brown');
  assert.equal(creator.status, 200);
  assert.ok(creator.filePath.endsWith(path.join('creators', 'fredric-brown.html')));
});

test('resolves short section and work URLs and built /app /privacy pages', () => {
  const flash = resolveStaticFile(ROOT_DIR, '/flash-fiction');
  assert.equal(flash.status, 200);
  assert.ok(flash.filePath.endsWith(path.join('flash-fiction', 'index.html')));

  const work = resolveStaticFile(ROOT_DIR, '/flash-fiction/fredric-brown/answer');
  assert.equal(work.status, 200);
  assert.ok(work.filePath.endsWith(path.join('answer', 'index.html')));

  const creators = resolveStaticFile(ROOT_DIR, '/creators');
  assert.equal(creators.status, 200);
  assert.ok(creators.filePath.endsWith(path.join('creators', 'index.html')));

  const appPage = resolveStaticFile(ROOT_DIR, '/app');
  assert.equal(appPage.status, 200);
  assert.ok(appPage.filePath.endsWith('app.html'));

  const privacyPage = resolveStaticFile(ROOT_DIR, '/privacy');
  assert.equal(privacyPage.status, 200);
  assert.ok(privacyPage.filePath.endsWith('privacy.html'));
});

test('resolves URL-encoded Persian tag pages', () => {
  const encoded = '/main/tags/' + encodeURIComponent('طنز-سیاه');
  const res = resolveStaticFile(ROOT_DIR, encoded);
  assert.equal(res.status, 200);
  assert.ok(res.filePath.endsWith(path.join('طنز-سیاه', 'index.html')));
});

test('serves /js/vendor/supabase-js-2.118.0.min.js', () => {
  const res = resolveStaticFile(ROOT_DIR, '/js/vendor/supabase-js-2.118.0.min.js');
  assert.equal(res.status, 200);
  assert.ok(res.filePath.endsWith(path.join('vendor', 'supabase-js-2.118.0.min.js')));
});

test('blocks internal/source files and path traversal', () => {
  for (const blocked of [
    '/vercel.json',
    '/build.py',
    '/server.mjs',
    '/package.json',
    '/README.md',
    '/supabase/migrations/01_schema.sql',
    '/templates/_header.html',
    '/main/flash-fiction/single/fredric-brown/answer/index.md',
  ]) {
    const res = resolveStaticFile(ROOT_DIR, blocked);
    assert.equal(res.status, 404, `expected 404 for ${blocked}`);
  }

  assert.equal(isBlockedRelativePath('asb-backend/src/index.js'), true);
  assert.equal(isBlockedRelativePath('flutter_app/pubspec.yaml'), true);
  assert.equal(isBlockedRelativePath('flutter_app/lib/main.dart'), true);

  const traversal = resolveStaticFile(ROOT_DIR, '/../etc/passwd');
  assert.equal(traversal.status, 400);
});
