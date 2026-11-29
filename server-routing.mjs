import fs from 'node:fs';
import path from 'node:path';

const BLOCKED_ROOT_FILES = new Set([
  'vercel.json',
  'package.json',
  'package-lock.json',
  'metadata.json',
  'server.mjs',
  'server-routing.mjs',
  'server-routing.test.mjs',
  'sw.src.js',
  'build.py',
  'vercel_publish.py',
  'requirements.txt',
  'direction_patch.py',
  'freeze_ids.py',
  'check.py',
  'readme.md',
  '.gitignore',
  '.gitattributes',
  '.vercelignore',
  '.env',
  '.env.example',
]);

const BLOCKED_PREFIXES = [
  'asb-backend/',
  'asb-guard/',
  'asb-sms-hook/',
  'supabase/',
  'js/src/',
  'css/src/',
  'templates/',
  'tests/',
  'tools/',
  'node_modules/',
  '.github/',
  '.vscode/',
  '.git/',
  '.playwright-cli/',
  'flutter_app/',
  'data/authors.json',
  'data/latest.json',
];

const BLOCKED_SUFFIXES = new Set([
  '.md',
  '.py',
  '.pyc',
  '.sql',
  '.toml',
  '.yml',
  '.yaml',
  '.dump',
  '.mjs',
]);

const SHORT_SECTION_PREFIXES = new Set([
  'flash-fiction',
  'short-story',
  'novelette',
  'novel',
  'non-fiction',
  'magazine',
  'creators',
  'tags',
  'latest',
  'gift',
]);

export function decodePathname(rawPathname) {
  if (typeof rawPathname !== 'string') return null;
  let decoded;
  try {
    decoded = decodeURIComponent(rawPathname);
  } catch {
    return null;
  }
  if (decoded.includes('\0') || decoded.includes('\\')) return null;
  return decoded;
}

export function normalizeRelativePath(decodedPath) {
  const stripped = decodedPath.replace(/^\/+/, '').replace(/\/+$/, '');
  if (!stripped) return '';
  const segments = stripped.split('/');
  for (const seg of segments) {
    if (!seg || seg === '.' || seg === '..') return null;
  }
  return segments.join('/');
}

export function isBlockedRelativePath(relPath) {
  if (!relPath) return false;
  const lower = relPath.toLowerCase();
  if (BLOCKED_ROOT_FILES.has(lower)) return true;
  for (const prefix of BLOCKED_PREFIXES) {
    if (lower === prefix || lower.startsWith(prefix)) return true;
  }
  const base = path.posix.basename(lower);
  if (base.startsWith('.env')) return true;
  const ext = path.posix.extname(lower);
  if (BLOCKED_SUFFIXES.has(ext)) return true;
  return false;
}

function isFileInsideRoot(rootDir, candidateRel) {
  const resolvedRoot = path.resolve(rootDir);
  const fullPath = path.resolve(resolvedRoot, candidateRel);
  if (fullPath !== resolvedRoot && !fullPath.startsWith(resolvedRoot + path.sep)) {
    return null;
  }
  try {
    const stat = fs.statSync(fullPath);
    if (stat.isFile()) return fullPath;
  } catch {
    return null;
  }
  return null;
}

/**
 * Resolves a request pathname to a safe static file path within rootDir,
 * supporting Vercel-style cleanUrls (e.g. /library -> /library.html,
 * /main/flash-fiction -> /main/flash-fiction/index.html), vendor alias,
 * and short section URLs (/flash-fiction -> /main/flash-fiction/index.html).
 */
export function resolveStaticFile(rootDir, rawPathname) {
  const decoded = decodePathname(rawPathname);
  if (decoded === null) return { status: 400, filePath: null };

  const rel = normalizeRelativePath(decoded);
  if (rel === null) return { status: 400, filePath: null };

  if (rel === '') {
    const idx = isFileInsideRoot(rootDir, 'index.html');
    return idx ? { status: 200, filePath: idx } : { status: 404, filePath: null };
  }

  // Vendor alias: templates reference /js/vendor/supabase-js-2.118.0.min.js
  if (rel === 'js/vendor/supabase-js-2.118.0.min.js') {
    const vendorFile = isFileInsideRoot(rootDir, 'vendor/supabase-js-2.118.0.min.js');
    if (vendorFile) return { status: 200, filePath: vendorFile };
  }

  if (isBlockedRelativePath(rel)) {
    return { status: 404, filePath: null };
  }

  const candidates = [rel];
  if (!path.posix.extname(rel)) {
    candidates.push(`${rel}.html`, `${rel}/index.html`);
  }

  // Short-URL fallback to main/ (e.g. /flash-fiction -> /main/flash-fiction)
  const firstSeg = rel.split('/')[0];
  if (SHORT_SECTION_PREFIXES.has(firstSeg)) {
    const mainRel = `main/${rel}`;
    candidates.push(mainRel);
    if (!path.posix.extname(mainRel)) {
      candidates.push(`${mainRel}.html`, `${mainRel}/index.html`);
    }
    // Single-work short URLs like /short-story/<creator>/<slug>
    const parts = rel.split('/');
    if ((firstSeg === 'short-story' || firstSeg === 'flash-fiction') && parts.length === 3) {
      const singleRel = `main/${firstSeg}/single/${parts[1]}/${parts[2]}`;
      candidates.push(`${singleRel}/index.html`, `${singleRel}.html`);
    } else if (firstSeg === 'non-fiction' && parts.length === 3) {
      const essayRel = `main/non-fiction/essay/single/${parts[1]}/${parts[2]}`;
      candidates.push(`${essayRel}/index.html`, `${essayRel}.html`);
    }
  }

  for (const candidate of candidates) {
    if (isBlockedRelativePath(candidate)) continue;
    const hit = isFileInsideRoot(rootDir, candidate);
    if (hit) return { status: 200, filePath: hit };
  }

  return { status: 404, filePath: null };
}
