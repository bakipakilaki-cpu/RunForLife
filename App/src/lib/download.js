/* Fast downloader: splits a file into parts and downloads them over several connections at
   once (GitHub's CDN supports byte ranges), retries broken parts, then checks the SHA-256. */
const fs = require('fs');
const crypto = require('crypto');
const { UA } = require('./util');

const PARTS = 6;
const MIN_PART = 8 * 1024 * 1024;

class Cancelled extends Error { constructor() { super('cancelled'); this.cancelled = true; } }

// Follow redirects once and learn the real file address, its size and whether ranges work.
async function probe(url, signal) {
  const r = await fetch(url, { headers: { 'User-Agent': UA, Range: 'bytes=0-0' }, redirect: 'follow', signal });
  if (!r.ok) throw new Error(`Download failed (HTTP ${r.status})`);
  const range = r.status === 206 && /\/(\d+)$/.exec(r.headers.get('content-range') || '');
  try { await r.body?.cancel(); } catch { /* ignore */ }
  return { url: r.url || url, size: range ? Number(range[1]) : Number(r.headers.get('content-length') || 0), ranges: !!range };
}

async function pump(res, fh, start, onBytes, signal) {
  const reader = res.body.getReader();
  let pos = start;
  for (;;) {
    if (signal.aborted) { try { await reader.cancel(); } catch { /* ignore */ } throw new Cancelled(); }
    const { done, value } = await reader.read();
    if (done) break;
    await fh.write(value, 0, value.length, pos);
    pos += value.length;
    onBytes(value.length);
  }
  return pos;
}

/**
 * download({ url, dest, size?, sha256?, signal, onProgress({ done, total, speed }) })
 */
async function download({ url, dest, size: expected, sha256, signal, onProgress = () => {} }) {
  let info = await probe(url, signal);
  const total = info.size || expected || 0;
  const fh = await fs.promises.open(dest, 'w');
  let done = 0;
  let last = Date.now(), lastDone = 0, speed = 0;
  const tick = (n) => {
    done += n;
    const now = Date.now();
    if (now - last >= 250) {
      const inst = ((done - lastDone) * 1000) / (now - last);
      speed = speed ? speed * 0.7 + inst * 0.3 : inst;
      last = now; lastDone = done;
      onProgress({ done, total, speed });
    }
  };
  try {
    if (info.ranges && total > MIN_PART) {
      const n = Math.min(PARTS, Math.ceil(total / MIN_PART));
      const step = Math.ceil(total / n);
      await fh.truncate(total);
      const part = async (from, to) => {
        let pos = from;
        for (let attempt = 0; pos <= to; attempt++) {
          if (signal.aborted) throw new Cancelled();
          try {
            const r = await fetch(info.url, { headers: { 'User-Agent': UA, Range: `bytes=${pos}-${to}` }, signal });
            if (r.status === 403 || r.status === 410) { info = await probe(url, signal); throw new Error('link expired'); }
            if (r.status !== 206) throw new Error(`HTTP ${r.status}`);
            pos = await pump(r, fh, pos, tick, signal);
          } catch (e) {
            if (e.cancelled || signal.aborted) throw new Cancelled();
            if (attempt >= 6) throw e;
            await new Promise((ok) => setTimeout(ok, 800 * (attempt + 1)));
          }
        }
      };
      const jobs = [];
      for (let i = 0; i < n; i++) jobs.push(part(i * step, Math.min(total, (i + 1) * step) - 1));
      await Promise.all(jobs);
    } else {
      const r = await fetch(info.url, { headers: { 'User-Agent': UA }, signal });
      if (!r.ok) throw new Error(`Download failed (HTTP ${r.status})`);
      await pump(r, fh, 0, tick, signal);
    }
  } catch (e) {
    await fh.close().catch(() => {});
    fs.rmSync(dest, { force: true });
    if (e.name === 'AbortError' || signal.aborted) throw new Cancelled();
    throw e;
  }
  await fh.close();
  onProgress({ done, total: total || done, speed });
  const got = fs.statSync(dest).size;
  if (total && got !== total) throw new Error('The download is incomplete. Please try again.');
  if (sha256) {
    const hash = crypto.createHash('sha256');
    await new Promise((ok, bad) => fs.createReadStream(dest).on('data', (c) => hash.update(c)).on('end', ok).on('error', bad));
    if (hash.digest('hex') !== sha256.toLowerCase()) { fs.rmSync(dest, { force: true }); throw new Error('The downloaded file is damaged (checksum mismatch). Please try again.'); }
  }
  return got;
}

module.exports = { download, Cancelled };
