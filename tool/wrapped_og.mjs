// Draws the share image of every `/wrapped/<id>` page into
// `<site>/og/wrapped/<id>.png`, from the same canvas code the page's own
// card uses, so the preview a link unfurls to is the card the page offers.
//
//   node tool/wrapped_og.mjs apps/web/build/jaspr
//
// It serves the built site on a local port, opens `/wrapped/?og=1` once in
// headless Chrome and asks that page for each card (`window.fvWrappedCard`,
// see `wrapped_finder.dart`): one page load for all of them. Needs
// `puppeteer-core` and a Chrome; set CHROME_PATH if it isn't on PATH.
//
// A card it can't draw gets a copy of the site's own `og.png`, so no page
// ever points at a missing image. Run with `--fallback-only` to do just
// that, which the deploy does if this script fails.

import { createServer } from 'node:http';
import { copyFile, mkdir, readFile, stat, writeFile } from 'node:fs/promises';
import { execFileSync } from 'node:child_process';
import { extname, join, normalize, resolve } from 'node:path';

const args = process.argv.slice(2);
const fallbackOnly = args.includes('--fallback-only');
const site = resolve(args.find((a) => !a.startsWith('--')) ?? 'apps/web/build/jaspr');
const out = join(site, 'og', 'wrapped');

const types = { '.html': 'text/html', '.js': 'text/javascript', '.css': 'text/css', '.json': 'application/json', '.png': 'image/png', '.svg': 'image/svg+xml' };

async function pagedIds() {
  let index;
  try {
    index = JSON.parse(await readFile(join(site, 'data', 'wrapped', 'index.json'), 'utf8'));
  } catch {
    return [];
  }
  return (index.entries ?? []).filter((e) => e.page).map((e) => e.id);
}

async function exists(path) {
  try {
    return (await stat(path)).isFile();
  } catch {
    return false;
  }
}

function serve() {
  const server = createServer(async (req, res) => {
    try {
      let path = normalize(decodeURIComponent(new URL(req.url, 'http://x').pathname));
      if (path.includes('..')) throw new Error('outside the site');
      if (path.endsWith('/')) path += 'index.html';
      const file = join(site, path);
      res.writeHead(200, { 'content-type': types[extname(file)] ?? 'application/octet-stream' });
      res.end(await readFile(file));
    } catch {
      res.writeHead(404).end();
    }
  });
  return new Promise((done) => server.listen(0, '127.0.0.1', () => done(server)));
}

function chromePath() {
  if (process.env.CHROME_PATH) return process.env.CHROME_PATH;
  for (const name of ['google-chrome', 'google-chrome-stable', 'chromium', 'chromium-browser']) {
    try {
      return execFileSync('which', [name], { encoding: 'utf8' }).trim();
    } catch {
      // Try the next name.
    }
  }
  throw new Error('No Chrome found; set CHROME_PATH.');
}

async function draw(ids) {
  const { default: puppeteer } = await import('puppeteer-core');
  const server = await serve();
  const browser = await puppeteer.launch({ executablePath: chromePath(), headless: true, args: ['--no-sandbox'] });
  let drawn = 0;
  try {
    const page = await browser.newPage();
    await page.setViewport({ width: 1200, height: 630 });
    await page.goto(`http://127.0.0.1:${server.address().port}/wrapped/?og=1`, { waitUntil: 'networkidle0', timeout: 120000 });
    await page.waitForSelector('html[data-wr-og="ready"]', { timeout: 60000 });
    for (const id of ids) {
      try {
        const url = await page.evaluate((id) => window.fvWrappedCard(id), id);
        if (typeof url !== 'string' || !url.startsWith('data:image/png;base64,')) continue;
        await writeFile(join(out, `${id}.png`), Buffer.from(url.slice(url.indexOf(',') + 1), 'base64'));
        drawn++;
      } catch (e) {
        console.warn(`WARN: ${id}: ${e.message}`);
      }
    }
  } finally {
    await browser.close();
    server.close();
  }
  return drawn;
}

const ids = await pagedIds();
if (ids.length === 0) {
  console.log('No Wrapped pages; nothing to draw.');
  process.exit(0);
}
await mkdir(out, { recursive: true });

let drawn = 0, failure;
if (!fallbackOnly) {
  try {
    drawn = await draw(ids);
  } catch (e) {
    failure = e;
  }
}

let filled = 0;
for (const id of ids) {
  const file = join(out, `${id}.png`);
  if (await exists(file)) continue;
  await copyFile(join(site, 'og.png'), file);
  filled++;
}
console.log(`Wrapped images: ${drawn} drawn, ${filled} filled with og.png, of ${ids.length}.`);
if (failure) {
  console.error(`ERROR: ${failure.message}`);
  process.exit(1);
}
