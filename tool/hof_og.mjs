// Draws the share image of every Hall of Fame profile page
// (`/hall-of-fame/dev/<handle>`, `/hall-of-fame/project/<id>`) into
// `<site>/og/hof/<kind>/<slug>.png`.
//
//   node tool/hof_og.mjs apps/web/build/jaspr
//
// Each profile page carries its own 1200×630 card, hidden (`HofOgCard`).
// This serves the built site on a local port, opens each page in headless
// Chrome, sets `data-og` on `<html>` to put the card over the page, and
// screenshots it. Needs `puppeteer-core` and a Chrome; set CHROME_PATH if it
// isn't on PATH. Portraits come from github.com, so it needs the network.
//
// A page it can't draw gets a copy of the site's own `og.png`, so no page
// ever points at a missing image. Run with `--fallback-only` to do just
// that, which the deploy does if this script fails.

import { mkdir, readdir } from 'node:fs/promises';
import { join, resolve } from 'node:path';

import { chromePath, exists, fillMissing, serve } from './og_lib.mjs';

const args = process.argv.slice(2);
const fallbackOnly = args.includes('--fallback-only');
const site = resolve(args.find((a) => !a.startsWith('--')) ?? 'apps/web/build/jaspr');
const out = join(site, 'og', 'hof');
const kinds = ['dev', 'project'];

/** Every built profile page, as `{ kind, slug }`. */
async function profiles() {
  const found = [];
  for (const kind of kinds) {
    let slugs = [];
    try {
      slugs = await readdir(join(site, 'hall-of-fame', kind));
    } catch {
      // No pages of this kind.
    }
    for (const slug of slugs) {
      if (await exists(join(site, 'hall-of-fame', kind, slug, 'index.html'))) found.push({ kind, slug });
    }
  }
  return found;
}

const fileOf = ({ kind, slug }) => join(out, kind, `${slug}.png`);

async function draw(pages) {
  const { default: puppeteer } = await import('puppeteer-core');
  const server = await serve(site);
  const browser = await puppeteer.launch({ executablePath: chromePath(), headless: true, args: ['--no-sandbox'] });
  let drawn = 0;
  try {
    const page = await browser.newPage();
    await page.setViewport({ width: 1200, height: 630 });
    // The site follows the system theme; pin it so every deploy draws the same card.
    await page.emulateMediaFeatures([{ name: 'prefers-color-scheme', value: 'dark' }]);
    for (const p of pages) {
      try {
        const url = `http://127.0.0.1:${server.address().port}/hall-of-fame/${p.kind}/${p.slug}/`;
        await page.goto(url, { waitUntil: 'domcontentloaded', timeout: 60000 });
        // The card's picture only starts loading once the card is shown.
        await page.evaluate(() => document.documentElement.setAttribute('data-og', ''));
        await page.waitForSelector('.hof-og', { visible: true, timeout: 10000 });
        await page.waitForNetworkIdle({ idleTime: 500, timeout: 20000 }).catch(() => {});
        await page.evaluate(() => document.fonts.ready);
        await page.screenshot({ path: fileOf(p), clip: { x: 0, y: 0, width: 1200, height: 630 } });
        drawn++;
      } catch (e) {
        console.warn(`WARN: ${p.kind}/${p.slug}: ${e.message}`);
      }
    }
  } finally {
    await browser.close();
    server.close();
  }
  return drawn;
}

const pages = await profiles();
if (pages.length === 0) {
  console.log('No Hall of Fame profile pages; nothing to draw.');
  process.exit(0);
}
for (const kind of kinds) await mkdir(join(out, kind), { recursive: true });

let drawn = 0, failure;
if (!fallbackOnly) {
  try {
    drawn = await draw(pages);
  } catch (e) {
    failure = e;
  }
}

const filled = await fillMissing(site, pages.map(fileOf));
console.log(`Hall of Fame images: ${drawn} drawn, ${filled} filled with og.png, of ${pages.length}.`);
if (failure) {
  console.error(`ERROR: ${failure.message}`);
  process.exit(1);
}
