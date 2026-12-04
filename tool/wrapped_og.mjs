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

import { mkdir, readFile, writeFile } from 'node:fs/promises';
import { join, resolve } from 'node:path';

import { chromePath, fillMissing, serve } from './og_lib.mjs';

const args = process.argv.slice(2);
const fallbackOnly = args.includes('--fallback-only');
const site = resolve(args.find((a) => !a.startsWith('--')) ?? 'apps/web/build/jaspr');
const out = join(site, 'og', 'wrapped');

async function pagedIds() {
  let index;
  try {
    index = JSON.parse(await readFile(join(site, 'data', 'wrapped', 'index.json'), 'utf8'));
  } catch {
    return [];
  }
  return (index.entries ?? []).filter((e) => e.page).map((e) => e.id);
}

async function draw(ids) {
  const { default: puppeteer } = await import('puppeteer-core');
  const server = await serve(site);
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

const filled = await fillMissing(site, ids.map((id) => join(out, `${id}.png`)));
console.log(`Wrapped images: ${drawn} drawn, ${filled} filled with og.png, of ${ids.length}.`);
if (failure) {
  console.error(`ERROR: ${failure.message}`);
  process.exit(1);
}
