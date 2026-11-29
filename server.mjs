import express from 'express';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { resolveStaticFile } from './server-routing.mjs';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const ROOT_DIR = __dirname;

const PORT = Number(process.env.PORT) || 3000;
const HOST = '0.0.0.0';
const API_UPSTREAM = 'https://forms.asbpub.workers.dev';
const SUPABASE_UPSTREAM = 'https://wwngxntkhaaplbtxhnuf.supabase.co';

const app = express();
app.disable('x-powered-by');

// Stub Vercel analytics & speed-insights scripts so preview does not log 404 console noise
app.use('/_vercel', (_req, res) => {
  res.type('application/javascript').send('/* Vercel telemetry stub for local preview */\n');
});

// Helper to proxy /api/* and /sb/* matching vercel.json rewrites
function createProxyHandler(upstreamBase, stripPrefix = '') {
  return async (req, res) => {
    const suffix = stripPrefix && req.originalUrl.startsWith(stripPrefix)
      ? req.originalUrl.slice(stripPrefix.length) || '/'
      : req.originalUrl;
    const targetUrl = `${upstreamBase}${suffix}`;

    const controller = new AbortController();
    const timeout = setTimeout(() => controller.abort(), 12000);

    try {
      const headers = new Headers();
      for (const [key, value] of Object.entries(req.headers)) {
        const lower = key.toLowerCase();
        if (
          lower === 'host' ||
          lower === 'connection' ||
          lower === 'content-length' ||
          lower === 'accept-encoding' ||
          lower === 'origin' ||
          lower === 'referer'
        ) {
          continue;
        }
        if (Array.isArray(value)) {
          headers.set(key, value.join(', '));
        } else if (typeof value === 'string') {
          headers.set(key, value);
        }
      }

      let body;
      if (req.method !== 'GET' && req.method !== 'HEAD') {
        const chunks = [];
        for await (const chunk of req) chunks.push(chunk);
        if (chunks.length > 0) body = Buffer.concat(chunks);
      }

      const upstreamRes = await fetch(targetUrl, {
        method: req.method,
        headers,
        body,
        redirect: 'manual',
        signal: controller.signal,
      });

      res.status(upstreamRes.status);
      upstreamRes.headers.forEach((value, key) => {
        const lower = key.toLowerCase();
        if (
          lower === 'content-encoding' ||
          lower === 'content-length' ||
          lower === 'transfer-encoding' ||
          lower === 'connection'
        ) {
          return;
        }
        res.setHeader(key, value);
      });

      const buffer = Buffer.from(await upstreamRes.arrayBuffer());
      res.send(buffer);
    } catch (err) {
      const status = err && err.name === 'AbortError' ? 504 : 502;
      res.status(status).json({ error: 'Upstream unavailable in local preview' });
    } finally {
      clearTimeout(timeout);
    }
  };
}

app.use('/api', createProxyHandler(API_UPSTREAM, ''));
app.use('/sb', createProxyHandler(SUPABASE_UPSTREAM, '/sb'));

// Static files & cleanUrls routing
app.use((req, res, next) => {
  if (req.method !== 'GET' && req.method !== 'HEAD') {
    return next();
  }
  const result = resolveStaticFile(ROOT_DIR, req.path);
  if (result.status === 400) {
    return res.status(400).send('Bad Request');
  }
  if (result.status === 200 && result.filePath) {
    if (result.filePath.endsWith('.apk')) {
      res.setHeader('Content-Type', 'application/vnd.android.package-archive');
      res.setHeader('Content-Disposition', 'attachment');
    }
    return res.sendFile(result.filePath);
  }
  return next();
});

const NOT_FOUND_PAGE = path.join(ROOT_DIR, '404.html');

app.use((_req, res) => {
  if (fs.existsSync(NOT_FOUND_PAGE)) {
    return res.status(404).sendFile(NOT_FOUND_PAGE);
  }
  res.status(404).type('text/html; charset=utf-8').send(
    '<!DOCTYPE html><html lang="fa-IR" dir="rtl"><head><meta charset="UTF-8"><title>صفحه یافت نشد | نشر اسب</title></head><body style="font-family:sans-serif;text-align:center;padding:4rem"><h1>۴۰۴ — صفحه یافت نشد</h1><p><a href="/">بازگشت به صفحه‌ی اصلی</a></p></body></html>'
  );
});

app.listen(PORT, HOST, () => {
  console.log(`Asb Publishing dev server running at http://${HOST}:${PORT}`);
});
