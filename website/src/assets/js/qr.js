/* A small QR code maker (byte mode, error correction M, versions 1 to 10: up to 213 bytes).
   It exists so the secret of the authenticator app never has to leave this page.
   qrSvg(text) returns an <svg> string. */

// [codewords per block for error correction, blocks in group 1, data in each, blocks in group 2, data in each]
const LEVEL_M = [null, [10, 1, 16, 0, 0], [16, 1, 28, 0, 0], [26, 1, 44, 0, 0], [18, 2, 32, 0, 0], [24, 2, 43, 0, 0],
  [16, 4, 27, 0, 0], [18, 4, 31, 0, 0], [22, 2, 38, 2, 39], [22, 3, 36, 2, 37], [26, 4, 43, 1, 44]];
const ALIGN = [null, [], [6, 18], [6, 22], [6, 26], [6, 30], [6, 34], [6, 22, 38], [6, 24, 42], [6, 26, 46], [6, 28, 50]];

/* GF(256) */
const EXP = new Uint8Array(512);
const LOG = new Uint8Array(256);
for (let i = 0, x = 1; i < 255; i++) { EXP[i] = x; LOG[x] = i; x <<= 1; if (x & 256) x ^= 0x11d; }
for (let i = 255; i < 512; i++) EXP[i] = EXP[i - 255];
const mul = (a, b) => (a && b ? EXP[LOG[a] + LOG[b]] : 0);

function ecc(data, n) {
  let gen = [1];
  for (let i = 0; i < n; i++) {
    const next = new Array(gen.length + 1).fill(0);
    gen.forEach((g, k) => { next[k] ^= g; next[k + 1] ^= mul(g, EXP[i]); });
    gen = next;
  }
  const rem = [...data, ...new Array(n).fill(0)];
  for (let i = 0; i < data.length; i++) {
    const f = rem[i];
    if (f) for (let k = 0; k < gen.length; k++) rem[i + k] ^= mul(gen[k], f);
  }
  return rem.slice(data.length);
}

function codewords(bytes) {
  let version = 0;
  let total = 0;
  for (let v = 1; v <= 10 && !version; v++) {
    const [, b1, d1, b2, d2] = LEVEL_M[v];
    total = b1 * d1 + b2 * d2;
    if (4 + (v < 10 ? 8 : 16) + bytes.length * 8 <= total * 8) version = v;
  }
  if (!version) throw new Error('qr-too-long');
  const bits = [];
  const put = (value, n) => { for (let i = n - 1; i >= 0; i--) bits.push((value >> i) & 1); };
  put(4, 4);
  put(bytes.length, version < 10 ? 8 : 16);
  bytes.forEach((b) => put(b, 8));
  put(0, Math.min(4, total * 8 - bits.length));
  while (bits.length % 8) bits.push(0);
  const data = [];
  for (let i = 0; i < bits.length; i += 8) data.push(parseInt(bits.slice(i, i + 8).join(''), 2));
  for (let pad = 0xec; data.length < total; pad ^= 0xec ^ 0x11) data.push(pad);

  const [n, b1, d1, b2, d2] = LEVEL_M[version];
  const blocks = [];
  let at = 0;
  for (let i = 0; i < b1 + b2; i++) { const len = i < b1 ? d1 : d2; blocks.push(data.slice(at, at + len)); at += len; }
  const checks = blocks.map((b) => ecc(b, n));
  const out = [];
  for (let i = 0; i < Math.max(d1, d2); i++) blocks.forEach((b) => { if (i < b.length) out.push(b[i]); });
  for (let i = 0; i < n; i++) checks.forEach((c) => out.push(c[i]));
  return { version, out };
}

const MASKS = [
  (r, c) => (r + c) % 2 === 0, (r) => r % 2 === 0, (r, c) => c % 3 === 0, (r, c) => (r + c) % 3 === 0,
  (r, c) => (Math.floor(r / 2) + Math.floor(c / 3)) % 2 === 0, (r, c) => ((r * c) % 2) + ((r * c) % 3) === 0,
  (r, c) => (((r * c) % 2) + ((r * c) % 3)) % 2 === 0, (r, c) => (((r + c) % 2) + ((r * c) % 3)) % 2 === 0,
];

function bch(value, poly, shift) {
  const top = 31 - Math.clz32(poly);
  let v = value << shift;
  while (v && 31 - Math.clz32(v) >= top) v ^= poly << (31 - Math.clz32(v) - top);
  return (value << shift) | v;
}

export function qrMatrix(text) {
  const { version, out } = codewords(Array.from(new TextEncoder().encode(text)));
  const S = 17 + version * 4;
  const base = Array.from({ length: S }, () => new Array(S).fill(null));
  const set = (r, c, v) => { if (r >= 0 && c >= 0 && r < S && c < S) base[r][c] = v ? 1 : 0; };

  for (const [r0, c0] of [[0, 0], [0, S - 7], [S - 7, 0]]) {
    for (let r = -1; r <= 7; r++) for (let c = -1; c <= 7; c++) {
      const ring = Math.max(Math.abs(r - 3), Math.abs(c - 3));
      set(r0 + r, c0 + c, ring !== 2 && ring < 4);
    }
  }
  const al = ALIGN[version];
  for (const r of al) for (const c of al) {
    if (base[r][c] !== null) continue;             // under a corner square
    for (let y = -2; y <= 2; y++) for (let x = -2; x <= 2; x++) set(r + y, c + x, Math.max(Math.abs(x), Math.abs(y)) !== 1);
  }
  for (let i = 8; i < S - 8; i++) { if (base[6][i] === null) set(6, i, i % 2 === 0); if (base[i][6] === null) set(i, 6, i % 2 === 0); }
  if (version >= 7) {
    const v = bch(version, 0x1f25, 12);
    for (let i = 0; i < 18; i++) { const b = (v >> i) & 1; set(Math.floor(i / 3), S - 11 + (i % 3), b); set(S - 11 + (i % 3), Math.floor(i / 3), b); }
  }
  const format = (m, mask) => {
    const f = bch(mask, 0x537, 10) ^ 0x5412;       // level M is 00
    for (let i = 0; i < 15; i++) {
      const b = (f >> i) & 1;
      if (i < 6) m[i][8] = b; else if (i < 8) m[i + 1][8] = b; else m[S - 15 + i][8] = b;
      if (i < 8) m[8][S - 1 - i] = b; else if (i === 8) m[8][7] = b; else m[8][14 - i] = b;
    }
    m[S - 8][8] = 1;
  };
  format(base, 0);

  let best = null;
  for (let mask = 0; mask < 8; mask++) {
    const m = base.map((row) => row.slice());
    let i = 0;
    let up = true;
    for (let c = S - 1; c > 0; c -= 2) {
      if (c === 6) c--;
      for (let k = 0; k < S; k++) {
        const r = up ? S - 1 - k : k;
        for (const x of [c, c - 1]) {
          if (base[r][x] !== null) continue;
          const bit = i < out.length * 8 ? (out[i >> 3] >> (7 - (i & 7))) & 1 : 0;
          m[r][x] = bit ^ (MASKS[mask](r, x) ? 1 : 0);
          i++;
        }
      }
      up = !up;
    }
    format(m, mask);
    const score = penalty(m, S);
    if (!best || score < best.score) best = { score, m };
  }
  return best.m;
}

function penalty(m, S) {
  let p = 0;
  let dark = 0;
  const line = (get) => {
    let run = 1;
    let s = '' + get(0);
    for (let i = 1; i < S; i++) {
      s += get(i);
      if (get(i) === get(i - 1)) { run++; if (run === 5) p += 3; else if (run > 5) p++; } else run = 1;
    }
    for (const pat of ['10111010000', '00001011101']) for (let at = s.indexOf(pat); at >= 0; at = s.indexOf(pat, at + 1)) p += 40;
  };
  for (let r = 0; r < S; r++) { line((i) => m[r][i]); line((i) => m[i][r]); }
  for (let r = 0; r < S; r++) for (let c = 0; c < S; c++) {
    dark += m[r][c];
    if (r + 1 < S && c + 1 < S && m[r][c] === m[r][c + 1] && m[r][c] === m[r + 1][c] && m[r][c] === m[r + 1][c + 1]) p += 3;
  }
  return p + Math.floor(Math.abs((dark * 100) / (S * S) - 50) / 5) * 10;
}

export function qrSvg(text) {
  const m = qrMatrix(text);
  const S = m.length + 8;
  let d = '';
  m.forEach((row, r) => row.forEach((v, c) => { if (v) d += `M${c + 4} ${r + 4}h1v1h-1z`; }));
  return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ${S} ${S}" shape-rendering="crispEdges"><path fill="#fff" d="M0 0h${S}v${S}H0z"/><path fill="#000" d="${d}"/></svg>`;
}
