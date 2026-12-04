// What the share-image scripts (`wrapped_og.mjs`, `hof_og.mjs`) have in
// common: serving the built site locally, finding a Chrome, and giving a
// page the site's own image when its own couldn't be drawn.

import { createServer } from 'node:http';
import { copyFile, readFile, stat } from 'node:fs/promises';
import { execFileSync } from 'node:child_process';
import { extname, join, normalize } from 'node:path';

const types = { '.html': 'text/html', '.js': 'text/javascript', '.css': 'text/css', '.json': 'application/json', '.png': 'image/png', '.svg': 'image/svg+xml' };

export async function exists(path) {
  try {
    return (await stat(path)).isFile();
  } catch {
    return false;
  }
}

/** Serves the built site at `site` on a free local port. */
export function serve(site) {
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

export function chromePath() {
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

/** Copies the site's `og.png` to each of `files` that is missing. Returns how many. */
export async function fillMissing(site, files) {
  let filled = 0;
  for (const file of files) {
    if (await exists(file)) continue;
    await copyFile(join(site, 'og.png'), file);
    filled++;
  }
  return filled;
}
