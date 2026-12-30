/* Run For Life 2D: the small browser game on /run/for/life/2d/. One file, no libraries, no network.
   Part 1 (Sim) is the rules and knows nothing about the screen, so tests can run it in Node.
   Part 2 draws, plays sound and reads keys, touches and controllers. All art and sound is made by this code. */
(function () {
'use strict';

/* ================= 1. rules ================= */
const PX = 40;                 // world units in a metre
const ZONE_M = 420;            // length of one world
const G = 2300, JUMP = 820;    // units per second (squared)
const BOSS = [{ type: 'foreman', n: 6 }, { type: 'weeper', n: 8 }, { type: 'nest', n: 9 }, { type: 'warden', n: 11 }];
const clamp = (v, a, b) => (v < a ? a : v > b ? b : v);
const lerp = (a, b, t) => a + (b - a) * t;
function rngOf(seed) {
  let s = seed >>> 0 || 1;
  return () => { s = (s + 0x6d2b79f5) >>> 0; let t = Math.imul(s ^ (s >>> 15), 1 | s); t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t; return ((t ^ (t >>> 14)) >>> 0) / 4294967296; };
}

class Sim {
  constructor({ players = 1, seed = 1, zone = 0, loop = 0, W = 960 } = {}) {
    this.n = players; this.rnd = rngOf(seed); this.W = W;
    this.cam = 0; this.t = 0; this.light = 1; this.sparks = 0; this.saved = 0;
    this.zone = zone; this.loop = loop; this.shrine = zone;
    this.obs = []; this.gaps = []; this.motes = []; this.items = []; this.ev = [];
    this.phase = 'run'; this.zoneX = 0; this.nextX = 1250; this.boss = null; this.wisp = null; this.over = null;
    this.oilIn = 7;
    this.p = [0, 1].map((id) => ({ id, h: id ? 62 : 84, y: 0, vy: 0, ground: true, slide: 0, buf: 0, coy: 0, hold: false, downHeld: false, inv: 0, down: false, phase: id * 1.7, human: id < players }));
    this.trail = [];
  }
  get frac() { return clamp((this.cam - this.zoneX) / (ZONE_M * PX), 0, 1); }
  get speed() { return Math.min(700, 325 + (this.zone + (this.phase === 'run' ? this.frac : 1)) * 42 + this.loop * 95); }
  get metres() { return Math.floor(this.cam / PX); }
  px(p) { const s = clamp(this.W * 0.24, 150, 230); return this.cam + (p.id ? s - 80 : s); }
  emit(k, d) { this.ev.push(Object.assign({ k }, d)); }
  press(id, what) {
    const p = this.p[id]; if (!p || p.down || this.over) return;
    if (what === 'jump') { p.buf = 0.13; p.hold = true; }
    else { p.downHeld = true; if (p.ground) { if (!p.slide) this.emit('slide', { id }); p.slide = 0.5; } else { p.vy = Math.min(p.vy, -900); p.slide = 0.35; } }
  }
  release(id, what) { const p = this.p[id]; if (!p) return; if (what === 'jump') p.hold = false; else p.downHeld = false; }
  hole(x) { return this.gaps.some((g) => x > g.x && x < g.x + g.w); }

  /* ---------- what comes next ---------- */
  add(kind, x, o) { const b = Object.assign({ kind, x, w: 40, y0: 0, h: 40, vx: 0, seed: this.rnd() * 1e6 | 0 }, o); this.obs.push(b); return b; }
  arc(x, n = 5, top = 128) { const s = this.speed * 0.52; for (let i = 0; i < n; i++) { const u = i / (n - 1); this.motes.push({ x: x + (u - 0.5) * s, y: 34 + Math.sin(u * Math.PI) * (top - 34) }); } }
  line(x, n = 5, y = 20) { for (let i = 0; i < n; i++) this.motes.push({ x: x + i * 34, y }); }
  piece(kind, x) {
    const v = this.speed, r = this.rnd;
    if (kind === 'rock') { const w = 34 + r() * 26; this.add('rock', x, { w, h: 34 + r() * 16 }); this.arc(x + w / 2); return w; }
    if (kind === 'spikes') { const w = Math.min(96, v * 0.17); this.add('spikes', x, { w, h: 50 }); this.arc(x + w / 2, 5, 140); return w; }
    if (kind === 'gap') { const w = v * (0.3 + r() * 0.12); this.gaps.push({ x, w }); this.arc(x + w / 2, 5, 120); return w; }
    if (kind === 'crawler') { this.add('crawler', x + v * 0.35, { w: 54, h: 32, wake: -(50 + r() * 60) }); return v * 0.35; }
    const w = 60 + r() * 50; this.add('low', x, { w, y0: 48, h: 400 }); this.line(x - 20, 4, 16); return w; // slide under
  }
  spawn() {
    const v = this.speed, r = this.rnd, z = this.zone + this.loop * 2;
    const singles = ['rock', 'gap', 'low', 'crawler', 'spikes'];
    const pool = [singles.slice(0, 3), singles.slice(0, 4), ['rock', 'low', 'crawler', 'crawler', 'gap', 'spikes'], singles][Math.min(3, z)];
    const early = this.cam < 60 * PX && !this.loop && this.zone === 0;
    let x = this.nextX, last;
    const count = early ? 1 : r() < 0.16 + z * 0.1 ? 2 : 1;
    for (let i = 0; i < count; i++) {
      const k = early ? ['rock', 'low', 'rock', 'gap'][(this.made = (this.made || 0) + 1) - 1 & 3] : pool[r() * pool.length | 0];
      if (i) x += v * (last === 'low' ? 0.72 : 1.02);
      x += this.piece(k, x); last = k;
    }
    const ease = this.wisp ? 1.3 : 1;
    const wait = (early ? 1.9 : lerp(1.45, 0.98, clamp((z + this.frac) / 5, 0, 1)) + r() * 0.55) * ease;
    if (r() < 0.35) this.line(x + v * wait * 0.45, 4, 24);
    this.nextX = x + v * wait;
  }

  /* ---------- getting hurt, getting up ---------- */
  hurt(p, why) {
    if (p.inv > 0 || p.down || this.over) return;
    this.light -= 0.19; p.inv = 1.5; this.emit('hit', { id: p.id, why });
    if (this.light <= 0) return;
    const other = this.p[1 - p.id];
    if (other.down) { if (this.wisp) this.wisp.t -= 2; } // hurt while looking for the other one: less time left
    else this.takeAway(this.n === 2 ? p : other);
  }
  takeAway(p) { p.down = true; p.slide = 0; p.hold = p.downHeld = false; this.wisp = { who: p.id, sx: this.W + 260, y: 118, t: 9.5 }; this.emit('down', { id: p.id }); }
  bringBack() {
    const p = this.p[this.wisp.who]; p.down = false; p.inv = 1.6; p.y = 60; p.vy = 200; p.ground = false; this.trail.length = 0;
    this.light = Math.min(1, this.light + 0.12); this.saved++; this.wisp = null; this.emit('rescue', { id: p.id });
  }
  end(how) { if (this.over) return; this.over = how; this.emit('over', { how }); }

  /* ---------- the end of a world ---------- */
  startBoss() {
    const b = BOSS[this.zone]; this.phase = 'boss';
    this.boss = { type: b.type, left: b.n + this.loop * 2, wait: 2.1, t: 0, tell: 0, next: null, out: 0 };
    this.emit('bossIn', { type: b.type });
  }
  bossStep(dt) {
    const b = this.boss, v = this.speed; b.t += dt;
    if (b.out) { b.out += dt; if (b.out > 1.7) { this.boss = null; if (this.zone === 3) { this.phase = 'portal'; this.portalX = this.cam + this.W + 500; this.emit('portal'); } else this.nextZone(); } return; }
    const clear = !this.obs.some((o) => o.boss && o.x > this.cam);
    if (b.left <= 0) { if (clear) { b.out = 0.01; this.light = Math.min(1, this.light + 0.3); this.sparks += 10; this.emit('bossOut', { type: b.type }); } return; }
    b.wait -= dt;
    if (!b.next && b.wait < 0.55) {
      const r = this.rnd();
      b.next = b.type === 'nest' ? 'crawler' : b.type === 'foreman' ? (r < 0.72 ? 'wave' : 'orb') : b.type === 'weeper' ? (r < 0.65 ? 'orb' : 'wave') : r < 0.5 ? 'wave' : 'orb';
      this.emit('tell', { what: b.next });
    }
    b.tell = b.next ? clamp(1 - b.wait / 0.55, 0, 1) : 0;
    if (b.wait <= 0) {
      const x = this.cam + this.W - (b.type === 'nest' ? -40 : 150), rel = Math.max(430, v * 0.95), vx = v - rel;
      if (b.next === 'wave') this.add('wave', x, { w: 32, h: 42, vx, boss: 1 });
      else if (b.next === 'orb') this.add('orb', x, { w: 38, y0: 50, h: 46, vx, boss: 1 });
      else this.add('crawler', x, { w: 54, h: 32, vx: -40 - this.rnd() * 40, boss: 1 });
      this.emit(b.next); b.next = null; b.left--;
      b.wait = lerp(1.42, 1.02, clamp((this.zone + this.loop) / 4, 0, 1)) + this.rnd() * 0.35;
    }
  }
  nextZone() {
    this.zone++; this.phase = 'run'; this.zoneX = this.cam + 600; this.nextX = this.cam + Math.max(1500, this.W + 700); this.shrine = this.zone;
    this.items.push({ kind: 'shrine', x: this.cam + this.W + 60 }); this.emit('zone', { zone: this.zone });
  }
  again() { // through the portal and back to the first world, faster
    this.loop++; this.zone = -1; this.over = null; this.nextZone();
  }

  /* ---------- one step ---------- */
  step(dt) {
    if (this.over) return;
    this.t += dt; const v = this.speed; this.cam += v * dt;
    this.light -= dt * (this.boss ? 0.013 : 0.029);
    if (this.phase === 'run') {
      const end = this.zoneX + ZONE_M * PX;
      while (this.nextX < this.cam + this.W + 700 && this.nextX < end) this.spawn();
      this.oilIn -= dt; if (this.oilIn < 0) { this.oilIn = 11 + this.rnd() * 4; this.items.push({ kind: 'oil', x: this.nextX - v * 0.5, y: 92 }); }
      if (this.cam > end + 260 && !this.wisp) this.startBoss();
    } else if (this.phase === 'boss') this.bossStep(dt);
    else if (this.phase === 'portal' && this.px(this.p[0]) > this.portalX) { this.sparks += 25; return this.end('win'); }

    for (const o of this.obs) { if (o.wake && o.x < this.px(this.p[0]) + v * 1.25) { o.vx = o.wake; o.wake = 0; } o.x += o.vx * dt; }
    for (const p of this.p) this.move(p, dt, v);
    if (this.over) return;

    if (this.wisp) {
      const w = this.wisp, r = this.p[1 - w.who], at = this.px(r) - this.cam;
      w.t -= dt; w.sx -= dt * (this.W + 260 - at) / 2.3; w.y = 118 + Math.sin(this.t * 3) * 8;
      if (!r.down && Math.abs(w.sx - at) < 34 && r.y + r.h > w.y - 20 && r.y < w.y + 24) this.bringBack();
      else if (w.t <= 0) return this.end('lost');
      else if (w.sx < -50) w.sx = this.W + 60;
    }
    const left = this.cam - 260;
    if (this.obs.length && this.obs.some((o) => o.x + o.w < left || o.dead > 0.5)) this.obs = this.obs.filter((o) => o.x + o.w >= left && !(o.dead > 0.5));
    if (this.gaps.length && this.gaps[0].x + this.gaps[0].w < left) this.gaps.shift();
    if (this.motes.length > 0) this.motes = this.motes.filter((m) => !m.got && m.x > left);
    if (this.items.length) this.items = this.items.filter((m) => !m.got && m.x > left);
    if (this.light <= 0) { this.light = 0; this.end('dark'); }
  }
  move(p, dt, v) {
    const x = this.px(p);
    p.inv = Math.max(0, p.inv - dt); p.phase += dt * v * 0.031;
    if (p.down) return;
    if (!p.human) { // Luka alone: he does what his father did, where his father did it
      const f = this.p[0]; this.trail.push([this.px(f), f.y, f.slide, f.ground]);
      while (this.trail.length > 2 && this.trail[1][0] <= x) this.trail.shift();
      if (this.trail[0][0] <= x) { const was = p.ground; p.y = Math.max(0, this.trail[0][1]); p.slide = this.trail[0][2]; p.vy = this.trail[1] ? (this.trail[1][1] - p.y) / dt : 0; p.ground = this.trail[0][3]; if (!was && p.ground) this.emit('land', { id: 1 }); }
      return;
    }
    p.buf = Math.max(0, p.buf - dt); p.coy = p.ground ? 0.09 : Math.max(0, p.coy - dt);
    p.slide = p.downHeld && p.ground && p.slide > 0 ? Math.max(p.slide, 0.12) : Math.max(0, p.slide - dt);
    if (p.buf > 0 && p.coy > 0) { p.vy = JUMP; p.ground = false; p.buf = p.coy = p.slide = 0; this.emit('jump', { id: p.id }); }
    const hole = this.hole(x);
    if (p.ground && hole) p.ground = false;
    if (!p.ground) {
      p.vy -= G * (p.vy > 0 && !p.hold ? 1.9 : 1) * dt; p.y += p.vy * dt;
      if (p.y <= 0 && !hole && p.y > -34) { p.y = 0; p.vy = 0; p.ground = true; this.emit('land', { id: p.id }); }
      else if (p.y < -90) { p.y = 40; p.vy = 520; const inv = p.inv; p.inv = 0; if (inv <= 0) this.hurt(p, 'gap'); p.inv = Math.max(p.inv, 1.2); if (this.over) return; }
      else if (p.y <= -34 && !hole) p.y = Math.min(p.y, -34);
    }
    const h = p.slide > 0 && p.ground ? 34 : p.h, half = 12;
    for (const o of this.obs) {
      if (o.dead) { o.dead += dt; continue; }
      const pad = Math.min(7, o.w * 0.16);
      if (x + half < o.x + pad || x - half > o.x + o.w - pad) continue;
      if (p.y + h < o.y0 + 3 || p.y > o.y0 + o.h - 5) continue;
      if (o.kind === 'crawler' && p.vy < 0 && p.y > 8) {
        o.dead = 0.01; o.vx = v * 0.4; p.vy = p.hold ? 700 : 540; this.sparks += 3; this.light = Math.min(1, this.light + 0.04); this.emit('stomp', { id: p.id, x: o.x + o.w / 2 }); continue;
      }
      this.hurt(p, o.kind); if (this.over) return;
    }
    for (const m of this.motes) if (!m.got && Math.abs(m.x - x) < 26 && m.y > p.y - 10 && m.y < p.y + h + 16) { m.got = true; this.sparks++; this.light = Math.min(1, this.light + 0.011); this.emit('mote', { id: p.id, x: m.x, y: m.y }); }
    for (const m of this.items) if (Math.abs(m.x - x) < 32) {
      if (m.kind === 'oil' && m.y > p.y - 14 && m.y < p.y + h + 20) { m.got = true; this.light = Math.min(1, this.light + 0.25); this.emit('oil', { id: p.id, x: m.x, y: m.y }); }
      if (m.kind === 'shrine' && !m.lit) { m.lit = true; this.light = Math.min(1, this.light + 0.35); this.emit('shrine'); }
    }
  }
}

/* Plays by itself: behind the menu, and in the tests. miss = how often it does not react (0 = never). */
class Bot {
  constructor(sim, miss = 0, seed = 7) { this.s = sim; this.miss = miss; this.r = rngOf(seed); this.skip = new Map(); }
  think() {
    const s = this.s, v = s.speed;
    for (const p of s.p) {
      if (!p.human || p.down) continue;
      const x = s.px(p); let slide = false, jump = false, busy = false;
      const see = (o, f) => { if (!this.skip.has(o)) this.skip.set(o, [0, 1].map(() => this.r() < this.miss)); if (!this.skip.get(o)[p.id]) f(); };
      for (const g of s.gaps) { const d = g.x - x; if (d > -4 && d < v * 0.5) busy = true; if (d > -4 && d < v * 0.09) see(g, () => { jump = true; }); }
      for (const o of s.obs) {
        if (o.dead) continue;
        const rel = v - o.vx, d = o.x + o.w / 2 - x;
        if (d < -o.w / 2 - 14) continue;
        if (o.y0 > 20) { if (d - o.w / 2 < rel * 0.16 + 12) see(o, () => { slide = true; }); if (d - o.w / 2 < rel * 0.75) busy = true; }
        else { if (d < rel * 0.34 + 4 && d > 0) see(o, () => { jump = true; }); if (d < rel * 0.7 && d > 0) busy = true; }
      }
      if (s.wisp && s.wisp.who !== p.id && !busy) { const d = s.wisp.sx - (x - s.cam), sp = (s.W + 100) / 2.3; if (d > 0 && d < sp * 0.22) jump = true; }
      if (slide) { if (p.ground) s.press(p.id, 'down'); } else { s.release(p.id, 'down'); if (jump && p.ground) s.press(p.id, 'jump'); }
      if (!p.ground && p.vy < 0) s.release(p.id, 'jump');
    }
  }
}
if (typeof module !== 'undefined' && module.exports) { module.exports = { Sim, Bot }; return; }

/* ================= 2. words ================= */
const SRB = document.documentElement.lang === 'sr';
const T = SRB ? {
  title: 'Run For Life 2D', lead: 'Otac, sin i jedna lampa. Ne dajte da se ugasi.',
  one: '1 igrač', two: '2 igrača', worlds: ['Crni rudnik', 'Pećine plača', 'Kosturnica', 'Kapija Koprene'],
  boss: { foreman: 'Nadzornik', weeper: 'Naričača', nest: 'Gnezdo puzavaca', warden: 'Šuplji čuvar' },
  m: 'm', best: 'Rekord', sparks: 'iskri', pause: 'Pauza', go: 'Nastavi', mute: 'Zvuk', full: 'Ceo ekran', quit: 'Meni',
  over: { dark: 'Lampa se ugasila', lost: ['Koprena je uzela Stefana', 'Koprena je uzela Luku'], win: 'Izašli ste zajedno' },
  ran: 'Pretrčali ste', again: 'Trči ponovo', shrine: 'Od svetilišta:', on: 'Trči dalje, brže', share: 'Podeli', copied: 'Kopirano',
  full3d: 'Preuzmi celu igru besplatno', full3dUrl: '/sr/games/run-for-life/', wintext: 'Prošli ste kroz portal. Otac i sin, jedan pored drugog.',
  overtext: { dark: 'Skupljajte iskre i ulje, one hrane lampu.', lost: 'Kad jedan padne, skoči i uhvati njegovo svetlo.' },
  shareText: (m, w) => (w ? `Pobegli smo iz Koprene! ${m} m u igri Run For Life 2D.` : `${m} m u igri Run For Life 2D. Možeš li dalje?`),
  h1: ['Skok', 'Klizanje'], k1: ['Razmak ili ↑', '↓'], k2: ['Stefan: W i S', 'Luka: ↑ i ↓'], t1: ['Dodirni', 'Prevuci nadole'], t2: ['Desna strana: Stefan', 'Leva strana: Luka'],
  pad: 'Radi i sa kontrolerom.', turn: 'Okreni telefon vodoravno za širi pogled.', tips: { jump: 'SKOČI', down: 'KLIZAJ', wisp: ['Uhvati Stefanovo svetlo!', 'Uhvati Lukino svetlo!'], stomp: 'Skoči na puzavca', shrine: 'Svetilište: odavde možete ponovo' },
  aria: 'Igra Run For Life 2D: Stefan i Luka trče kroz mračnu pećinu sa lampom',
} : {
  title: 'Run For Life 2D', lead: 'A father, a son and one lantern. Don’t let it go out.',
  one: '1 player', two: '2 players', worlds: ['The Black Mine', 'The Weeping Caves', 'The Bone Hollow', 'The Veil Gate'],
  boss: { foreman: 'The Foreman', weeper: 'The Weeper', nest: 'The crawler nest', warden: 'The Hollow Warden' },
  m: 'm', best: 'Best', sparks: 'sparks', pause: 'Paused', go: 'Continue', mute: 'Sound', full: 'Full screen', quit: 'Menu',
  over: { dark: 'The lantern went out', lost: ['The Veil took Stefan', 'The Veil took Luka'], win: 'You walked out together' },
  ran: 'You ran', again: 'Run again', shrine: 'From the shrine:', on: 'Keep running, faster', share: 'Share', copied: 'Copied',
  full3d: 'Get the full game free', full3dUrl: '/games/run-for-life/', wintext: 'You made it through the portal. Father and son, side by side.',
  overtext: { dark: 'Sparks and oil feed the lantern. Grab what you can.', lost: 'When one falls, jump and catch his light.' },
  shareText: (m, w) => (w ? `We escaped the Veil! ${m} m in Run For Life 2D.` : `${m} m in Run For Life 2D. Can you get further?`),
  h1: ['Jump', 'Slide'], k1: ['Space or ↑', '↓'], k2: ['Stefan: W and S', 'Luka: ↑ and ↓'], t1: ['Tap', 'Swipe down'], t2: ['Right side: Stefan', 'Left side: Luka'],
  pad: 'Controllers work too.', turn: 'Turn your phone sideways for a wider view.', tips: { jump: 'JUMP', down: 'SLIDE', wisp: ['Catch Stefan’s light!', 'Catch Luka’s light!'], stomp: 'Jump on the crawler', shrine: 'Shrine: you can start again from here' },
  aria: 'Run For Life 2D: Stefan and Luka run through a dark cave with a lantern',
};

const root = document.querySelector('[data-veilrun]');
if (!root) return;
const store = { get(k, d) { try { return JSON.parse(localStorage.getItem('pb.veilrun.' + k)) ?? d; } catch (e) { return d; } }, set(k, v) { try { localStorage.setItem('pb.veilrun.' + k, JSON.stringify(v)); } catch (e) { /* private mode */ } } };
const CALM = matchMedia('(prefers-reduced-motion: reduce)').matches;
const TOUCH = matchMedia('(pointer: coarse)').matches;

/* ================= 3. picture ================= */
const cv = document.createElement('canvas'); cv.className = 'vr-c'; cv.setAttribute('role', 'img'); cv.setAttribute('aria-label', T.aria);
const ui = document.createElement('div'); ui.className = 'vr-ui';
const bar = document.createElement('div'); bar.className = 'vr-bar';
root.textContent = ''; root.append(cv, ui, bar);
const g = cv.getContext('2d', { alpha: false });
const dark = document.createElement('canvas'), dg = dark.getContext('2d');
const TAU = Math.PI * 2, sin = Math.sin, cos = Math.cos;
let W = 960, H = 540, K = 1, GY = 420, cssW = 960;

const PAL = [
  { sky: ['#0d0705', '#2a160c', '#6b3a1a'], fog: '255,150,72', rock: ['#38200f', '#231308', '#140a05'], top: '#7a4a26', acc: '255,180,94' },
  { sky: ['#030b10', '#0d2a36', '#2f7488'], fog: '120,205,235', rock: ['#17404e', '#0d2732', '#06161d'], top: '#3f8296', acc: '143,227,255' },
  { sky: ['#0b0a06', '#292617', '#6d6844'], fog: '220,214,160', rock: ['#403c27', '#282517', '#15130b'], top: '#8b8258', acc: '217,227,140' },
  { sky: ['#080514', '#1f1645', '#5c46ad'], fog: '165,135,255', rock: ['#30245f', '#1d153f', '#0e0924'], top: '#6a55b8', acc: '190,160,255' },
];

/* soft round light, drawn once and reused */
const glowCache = {};
function glow(rgb) {
  if (glowCache[rgb]) return glowCache[rgb];
  const c = document.createElement('canvas'); c.width = c.height = 128; const x = c.getContext('2d');
  const r = x.createRadialGradient(64, 64, 0, 64, 64, 64);
  r.addColorStop(0, `rgba(${rgb},1)`); r.addColorStop(0.25, `rgba(${rgb},.45)`); r.addColorStop(0.6, `rgba(${rgb},.12)`); r.addColorStop(1, `rgba(${rgb},0)`);
  x.fillStyle = r; x.fillRect(0, 0, 128, 128); return (glowCache[rgb] = c);
}
function shine(x, y, r, rgb, a) { g.globalAlpha = a; g.drawImage(glow(rgb), x - r, y - r, r * 2, r * 2); g.globalAlpha = 1; }

/* rock walls: long strips that repeat, made once for every world and depth */
const TW = 1600, strips = {};
function strip(z, d) {
  const key = z * 10 + d; if (strips[key]) return strips[key];
  const r = rngOf(900 + key * 77), P = PAL[z], col = P.rock[d];
  const mk = (h) => { const c = document.createElement('canvas'); c.width = TW; c.height = h; return [c, c.getContext('2d')]; };
  const [fc, f] = mk(300), [cc, c] = mk(420);
  const ridge = (x, h, base, amp, up) => {
    const n = 40, pts = []; const a = [1, 2, 3, 5, 8, 13].map((k) => [k, r() * TAU, amp / Math.pow(k, 0.75) * (0.5 + r() * 0.7)]);
    for (let i = 0; i <= n * 2; i++) { const u = i / (n * 2); let y = base; for (const [k, p, m] of a) y += sin(u * TAU * k + p) * m * 0.5; if (i % 2 && i < n * 2) y += (r() - 0.5) * amp * 0.35; pts.push([u * TW, y]); }
    pts[n * 2][1] = pts[0][1];
    x.fillStyle = col; x.beginPath(); x.moveTo(0, up ? h : 0); for (const [px, y] of pts) x.lineTo(px, up ? h - y : y); x.lineTo(TW, up ? h : 0); x.closePath(); x.fill(); return pts;
  };
  const floor = ridge(f, 300, [120, 86, 58][d], [70, 52, 30][d], true), roof = ridge(c, 420, [150, 110, 74][d], [90, 80, 52][d], false);
  const at = (pts, x) => pts[clamp(Math.round(x / TW * (pts.length - 1)), 0, pts.length - 1)][1];
  const spike = (x, px, y, w, h, lean) => { x.beginPath(); x.moveTo(px - w, y); x.quadraticCurveTo(px - w * 0.3 + lean * 0.4, y + h * 0.5, px + lean, y + h); x.quadraticCurveTo(px + w * 0.4 + lean * 0.4, y + h * 0.45, px + w, y); x.fill(); };
  const each = (n, fn) => { for (let i = 0; i < n; i++) fn(60 + (i + 0.15 + r() * 0.7) * (TW - 120) / n); };
  f.fillStyle = c.fillStyle = col;
  each([14, 11, 8][d], (x) => spike(c, x, at(roof, x) - 14, 9 + r() * 20, 50 + r() * [120, 130, 90][d], (r() - 0.5) * 14));
  if (d === 0) each(9, (x) => spike(f, x, 300 - at(floor, x) + 12, 10 + r() * 18, -(40 + r() * 90), (r() - 0.5) * 14));
  const bright = (x, fn, a) => { x.save(); x.globalCompositeOperation = 'lighter'; x.globalAlpha = a; fn(); x.restore(); };
  if (z === 0 && d < 2) each(d ? 3 : 4, (x) => { // timber frames with a lamp
    const w = 74 + r() * 26, th = 11 - d; f.lineWidth = c.lineWidth = th; f.strokeStyle = c.strokeStyle = col;
    for (const s of [-1, 1]) { f.beginPath(); f.moveTo(x + s * w * 0.5, 300); f.lineTo(x + s * w * 0.44, 0); f.stroke(); c.beginPath(); c.moveTo(x + s * w * 0.44, 420); c.lineTo(x + s * w * 0.4, 150); c.stroke(); }
    c.fillRect(x - w * 0.72, 205, w * 1.44, th + 4);
    c.fillRect(x - 1, 216, 2, 34); bright(c, () => { c.drawImage(glow(P.acc), x - 70, 190, 140, 140); c.drawImage(glow('255,235,190'), x - 14, 246, 28, 28); }, 0.75);
  });
  if (z === 1) { each(d === 2 ? 3 : 7, (x) => { const up = r() < 0.5, k = up ? f : c, y = up ? 300 - at(floor, x) + 8 : at(roof, x) - 6; // blue crystals
      for (let i = 0; i < 4; i++) { const a = (i - 1.5) * 0.42 + (r() - 0.5) * 0.2, h = (26 + r() * 40) * (d === 0 ? 0.8 : 1), dir = up ? -1 : 1; k.fillStyle = `rgba(${P.acc},${[0.55, 0.75, 0.5][d]})`; k.beginPath(); k.moveTo(x + i * 7 - 14, y); k.lineTo(x + i * 7 - 10 + sin(a) * h, y + dir * h); k.lineTo(x + i * 7 - 5, y); k.fill(); }
      bright(k, () => k.drawImage(glow(P.acc), x - 80, y - 80, 160, 160), 0.35); k.fillStyle = col; }); }
  if (z === 2 && d < 2) each(d ? 3 : 4, (x) => { // ribs of something huge
    f.strokeStyle = col; f.lineCap = 'round'; const s = 0.8 + r() * 0.5; for (let i = 0; i < 5; i++) { f.lineWidth = (9 - i * 0.6) * s; f.beginPath(); f.moveTo(x + i * 30 * s, 300); f.bezierCurveTo(x + i * 30 * s - 36 * s, 180, x + i * 30 * s - 10 * s, 70 + i * 12, x + i * 30 * s + 44 * s, 54 + i * 16); f.stroke(); } });
  if (z === 2) each(4, (x) => { const y = 300 - at(floor, x) + 4, s = [13, 12, 9][d]; f.fillStyle = col; f.beginPath(); f.arc(x, y - s, s, 0, TAU); f.fill(); f.fillRect(x - s * 0.55, y - s, s * 1.1, s * 1.5); f.fillStyle = `rgba(${P.fog},.35)`; f.beginPath(); f.arc(x - s * 0.4, y - s, s * 0.26, 0, TAU); f.arc(x + s * 0.4, y - s, s * 0.26, 0, TAU); f.fill(); });
  if (z === 3) each(6, (x) => { const y = 60 + r() * 200, s = 10 + r() * 26; f.save(); f.translate(x, y); f.rotate(r() * TAU); f.fillStyle = r() < 0.4 ? `rgba(${P.acc},.6)` : col; f.beginPath(); f.moveTo(0, -s * 1.6); f.lineTo(s * 0.6, 0); f.lineTo(0, s); f.lineTo(-s * 0.5, -s * 0.2); f.fill(); f.restore(); });
  return (strips[key] = [fc, cc]);
}

function backdrop(z, cam, t) {
  const P = PAL[z], s = g.createLinearGradient(0, GY - 460, 0, GY + 20);
  s.addColorStop(0, P.sky[0]); s.addColorStop(0.55, P.sky[1]); s.addColorStop(1, P.sky[2]);
  g.fillStyle = s; g.fillRect(0, 0, W, H);
  const span = W + 700, ox = (n, k) => span - ((cam * k + n * span * 0.61) % span) - 350;
  g.globalCompositeOperation = 'lighter';
  shine(ox(0, 0.05), GY - 130, 330, P.fog, 0.55); shine(ox(1, 0.08), GY - 90, 240, P.fog, 0.4);
  g.globalCompositeOperation = 'source-over';
  if (z === 3) { // the torn Veil hangs from the roof
    for (let i = 0; i < 4; i++) { const x = ox(i, 0.12), w = 90 + i * 20; g.fillStyle = `rgba(120,95,225,${0.16 + 0.05 * sin(t + i)})`; g.beginPath(); g.moveTo(x - w, GY - 480); for (let k = 0; k <= 6; k++) g.lineTo(x - w + k * w / 3 + sin(t * 0.8 + k + i) * 10, GY - 150 - 90 * ((k * 7 + i * 3) % 4) / 4 + sin(t * 0.9 + k * 2) * 12); g.lineTo(x + w, GY - 480); g.fill(); }
  }
  for (let d = 0; d < 3; d++) {
    const [f, c] = strip(z, d), k = [0.16, 0.34, 0.6][d], off = -((cam * k) % TW), fy = GY - 300 + [66, 74, 62][d], cy = GY - [430, 470, 520][d];
    if (cy > 0) { g.fillStyle = P.rock[d]; g.fillRect(0, 0, W, cy + 1); }
    for (let x = off; x < W; x += TW) { g.drawImage(c, x, cy); g.drawImage(f, x, fy); }
    if (d < 2) { const m = g.createLinearGradient(0, GY - 240, 0, GY + 10); m.addColorStop(0, `rgba(${P.fog},0)`); m.addColorStop(1, `rgba(${P.fog},${d ? 0.1 : 0.17})`); g.fillStyle = m; g.fillRect(0, GY - 240, W, 260); }
  }
}

function ground(S, z, t) {
  const P = PAL[z], cam = S.cam, edges = [];
  let x = -40; for (const q of S.gaps) { const a = q.x - cam, b = a + q.w; if (b < -40 || a > W + 40) continue; edges.push([x, a]); x = b; } edges.push([x, W + 40]);
  const bump = (wx) => sin(wx * 0.031) * 1.6 + sin(wx * 0.083 + 2) * 1.2;
  const pit = g.createLinearGradient(0, GY, 0, GY + 70); pit.addColorStop(0, 'rgba(3,1,4,.55)'); pit.addColorStop(1, '#030104'); g.fillStyle = pit; g.fillRect(-20, GY, W + 40, H - GY + 20);
  for (const [a, b] of edges) {
    if (b <= a) continue;
    const s = g.createLinearGradient(0, GY, 0, GY + 130); s.addColorStop(0, P.rock[1]); s.addColorStop(0.35, P.rock[2]); s.addColorStop(1, '#020101');
    g.fillStyle = s; g.beginPath(); g.moveTo(a, H + 10);
    const inA = a > -40 ? 7 : 0, inB = b < W + 40 ? 7 : 0;
    g.lineTo(a + inA, GY + 46); g.lineTo(a, GY + 2);
    for (let q = Math.ceil((a + cam) / 18) * 18 - cam; q < b; q += 18) g.lineTo(q, GY + 1 + bump(q + cam));
    g.lineTo(b, GY + 2); g.lineTo(b - inB, GY + 46); g.lineTo(b, H + 10); g.fill();
    g.strokeStyle = P.top; g.lineWidth = 2.2; g.beginPath(); g.moveTo(a, GY + 2); for (let q = Math.ceil((a + cam) / 18) * 18 - cam; q < b; q += 18) g.lineTo(q, GY + 1 + bump(q + cam)); g.lineTo(b, GY + 2); g.stroke();
    g.save(); g.beginPath(); g.rect(a + 4, GY - 6, b - a - 8, 100); g.clip();
    if (z === 0) { // rails
      g.fillStyle = '#3a2413'; for (let q = Math.floor((cam - 40) / 46) * 46 - cam; q < b; q += 46) if (q > a - 30) g.fillRect(q, GY + 5, 26, 5);
      g.fillStyle = '#8d6a4c'; g.fillRect(a, GY + 2, b - a, 2.4);
    } else if (z === 1) { // water
      g.fillStyle = `rgba(${P.acc},.13)`; for (let q = Math.floor(cam / 210) * 210 - cam - 210; q < b; q += 210) { g.beginPath(); g.ellipse(q + 90, GY + 7, 68, 5, 0, 0, TAU); g.fill(); }
      g.strokeStyle = `rgba(${P.acc},.4)`; g.lineWidth = 1.2; for (let q = Math.floor(cam / 210) * 210 - cam - 210; q < b; q += 210) { const w = 20 + 30 * ((t * 0.7 + q * 0) % 1); g.globalAlpha = 1 - ((t * 0.7) % 1); g.beginPath(); g.ellipse(q + 90, GY + 7, w, w * 0.08, 0, 0, TAU); g.stroke(); } g.globalAlpha = 1;
    } else for (let q = Math.floor(cam / 74) * 74 - cam - 74; q < b; q += 74) { const n = (Math.round((q + cam) / 74) * 7919) % 97; g.strokeStyle = z === 2 ? 'rgba(214,205,160,.35)' : `rgba(${P.acc},.4)`; g.lineWidth = z === 2 ? 3 : 1.4; g.beginPath(); g.moveTo(q + n * 0.5, GY + 16 + n * 0.3); g.lineTo(q + n * 0.5 + 16, GY + 13 + n * 0.32 + (n % 9)); g.stroke(); }
    g.restore();
  }
}

/* ---------- people ---------- */
function limb(x, y, a1, l1, a2, l2, w1, w2, col) {
  const kx = x + sin(a1) * l1, ky = y + cos(a1) * l1, ex = kx + sin(a2) * l2, ey = ky + cos(a2) * l2;
  g.strokeStyle = col; g.lineCap = 'round'; g.lineWidth = w1; g.beginPath(); g.moveTo(x, y); g.lineTo(kx, ky); g.stroke();
  g.lineWidth = w2; g.beginPath(); g.moveTo(kx, ky); g.lineTo(ex, ey); g.stroke(); return [ex, ey];
}
/* who: 0 Stefan (long coat, mace), 1 Luka (rust shirt, slingshot). Returns where the lantern hand is. */
function hero(who, x, y, o) {
  const s = who ? 0.76 : 1, ph = o.phase, sl = o.slide, air = o.air, t = o.t;
  g.save(); g.translate(x, y); g.scale(s, s);
  if (o.ghost) g.globalAlpha = o.ghost;
  const C = who ? { skin: '#c98d62', top: '#8c3f1c', topD: '#43190b', leg: '#2b1a14', hair: '#1a0d08', boot: '#160d0a' } : { skin: '#c08a63', top: '#5a2f1b', topD: '#1f100a', leg: '#1b1210', hair: '#120a07', boot: '#0e0806' };
  let hipY = -38, lean = 0.2, legs, arms;
  const run = (q) => { const a = sin(q) * 0.82 + 0.12; return [a, a - Math.max(0.12, sin(q - 1.05) * 1.25 + 0.55)]; };
  if (sl) { hipY = -13; lean = -0.95; legs = [[1.35, 1.5], [1.1, 0.2]]; arms = [[0.9, 1.6], [-1.3, -1.5]]; }
  else if (air !== null) { const u = clamp(air / 800, -1, 1); hipY = -40; lean = 0.12 + u * 0.12; legs = [[1.05 + u * 0.25, 0.15 - u * 0.3], [-0.45 - u * 0.3, -1.25]]; arms = [[1.5 + u * 0.5, 2.2 + u * 0.4], [-1.0 - u * 0.4, -0.6]]; }
  else { hipY = -38 - Math.abs(cos(ph)) * 3.4; legs = [run(ph), run(ph + Math.PI)]; arms = [[0.55 + sin(ph) * 0.18, 1.5], [sin(ph) * 0.9 - 0.15, sin(ph) * 0.9 + 0.95]]; }
  const sx = sin(lean) * 27, sy = hipY - cos(lean) * 27, hx = sx + sin(lean * 0.7) * 12, hy = sy - cos(lean * 0.7) * 12;
  const far = (c) => c; // the far side stays dark
  // far arm and leg
  limb(sx - 1, sy + 3, arms[1][0], 13, arms[1][1], 12, 6, 5, far(C.topD));
  limb(-1, hipY, legs[1][0], 19, legs[1][1], 19, 8.5, 6.5, far('#0d0705'));
  const fl = sin(t * 11) * 4;
  if (!who) { // mace on the back
    g.save(); g.translate(sx - 8, sy + 8); g.rotate(sl ? -1.9 : -0.62 + sin(ph * 2) * 0.03); g.strokeStyle = '#3b2415'; g.lineWidth = 3.6; g.beginPath(); g.moveTo(0, 30); g.lineTo(0, -26); g.stroke(); g.fillStyle = '#50474a'; g.fillRect(-7, -40, 14, 16); g.fillStyle = '#8d8487'; for (const q of [-9, 5]) g.fillRect(q, -38, 4, 12); g.restore();
    const lift = air !== null ? clamp(-air / 800, -0.6, 1) * 14 : 0; // the coat behind him
    g.fillStyle = C.topD; g.beginPath(); g.moveTo(sx - 7, sy); g.quadraticCurveTo(-15, hipY - 4, -24 - fl, hipY + (sl ? 6 : 24) - lift); g.lineTo(-13, hipY + (sl ? 9 : 29) - lift * 0.6 + fl * 0.4); g.lineTo(5, hipY + 6); g.lineTo(sx + 6, sy); g.fill();
  }
  const foot = limb(1, hipY, legs[0][0], 19, legs[0][1], 19, 9, 7, C.leg);
  g.strokeStyle = C.boot; g.lineWidth = 7; g.beginPath(); g.moveTo(foot[0] - 1, foot[1] - 1); g.lineTo(foot[0] + 6, foot[1] - 0.5); g.stroke();
  const tg = g.createLinearGradient(sx - 12, 0, sx + 13, 0); tg.addColorStop(0, C.topD); tg.addColorStop(0.55, C.top); tg.addColorStop(1, o.lit ? '#e08a45' : C.top);
  g.fillStyle = tg; g.beginPath(); g.moveTo(sx - 9, sy + 1); g.quadraticCurveTo(sx, sy - 6, sx + 8, sy + 1); g.lineTo(9, hipY + (who ? 2 : 5)); g.lineTo(-8, hipY + (who ? 2 : 5)); g.fill();
  if (!who) { g.beginPath(); g.moveTo(9, hipY); g.quadraticCurveTo(13, hipY + 10, 10 - fl * 0.5, hipY + (sl ? 5 : 20)); g.lineTo(-6, hipY + (sl ? 6 : 16)); g.lineTo(-8, hipY); g.fill(); }
  g.strokeStyle = who ? '#1a0d08' : '#120a07'; g.lineWidth = 2.6; g.beginPath(); g.moveTo(-8, hipY); g.lineTo(9, hipY - 1); g.stroke();
  // head
  g.strokeStyle = C.skin; g.lineWidth = 6; g.beginPath(); g.moveTo(sx + 1, sy); g.lineTo(hx, hy + 3); g.stroke();
  const hr = who ? 9.4 : 8.2; g.fillStyle = C.skin; g.beginPath(); g.ellipse(hx + 1.4, hy, hr * 0.88, hr, 0.1, 0, TAU); g.fill();
  g.fillStyle = C.hair; g.beginPath(); g.arc(hx - 0.6, hy - 2, hr + 1.4, Math.PI * 0.78, Math.PI * 1.9); g.lineTo(hx + 6.5, hy - 5.2); g.lineTo(hx + 3.4, hy - 3); g.lineTo(hx + 1.4, hy - 5.4); g.lineTo(hx - 0.6, hy - 1); g.lineTo(hx - 2, hy + 4.5); g.fill();
  if (who) { g.beginPath(); for (let i = 0; i < 5; i++) { const a = -2.7 + i * 0.5; g.moveTo(hx + cos(a - 0.22) * hr, hy - 1 + sin(a - 0.22) * hr); g.lineTo(hx + cos(a - 0.12) * (hr + 5 + fl * 0.3), hy - 1 + sin(a - 0.12) * (hr + 5)); g.lineTo(hx + cos(a + 0.2) * hr, hy - 1 + sin(a + 0.2) * hr); } g.fill(); }
  else { g.fillStyle = 'rgba(18,10,7,.75)'; g.beginPath(); g.arc(hx + 3, hy + 4, 4.6, 0, Math.PI); g.fill(); }
  g.fillStyle = '#150a06'; g.fillRect(hx + hr * 0.5, hy - 1.4, 1.8, 2.4);
  // front arm
  const hand = limb(sx + 1, sy + 4, arms[0][0], 13, arms[0][1], 12, 6.6, 5.4, C.top); g.fillStyle = C.skin; g.beginPath(); g.arc(hand[0], hand[1], 3, 0, TAU); g.fill();
  if (o.lit) { // warm edge from the lantern
    g.strokeStyle = 'rgba(255,190,110,.75)'; g.lineWidth = 1.5; g.beginPath(); g.moveTo(sx + 8, sy + 2); g.lineTo(9.4, hipY); g.stroke(); g.beginPath(); g.arc(hx + 1.4, hy, hr, -0.9, 0.9); g.stroke();
  }
  if (who) { g.strokeStyle = '#6b4526'; g.lineWidth = 2; g.beginPath(); g.moveTo(-9, hipY + 1); g.lineTo(-12, hipY - 7); g.moveTo(-12, hipY - 7); g.lineTo(-16, hipY - 11); g.moveTo(-12, hipY - 7); g.lineTo(-9, hipY - 13); g.stroke(); }
  g.restore();
  return [x + hand[0] * s, y + hand[1] * s];
}
function lantern(x, y, f, t) {
  const a = sin(t * 9) * 0.16; g.save(); g.translate(x, y); g.rotate(a); g.strokeStyle = '#8b6236'; g.lineWidth = 1.6; g.beginPath(); g.arc(0, 4, 4.5, Math.PI, 0); g.stroke();
  g.fillStyle = '#4a2e17'; g.fillRect(-5.5, 4, 11, 3); g.fillRect(-6, 18, 12, 3.4); g.fillStyle = `rgba(255,${190 + 40 * f | 0},110,${0.45 + 0.5 * f})`; g.fillRect(-4.6, 7, 9.2, 11);
  g.fillStyle = '#fff3cf'; g.beginPath(); g.ellipse(0, 13.5, 1.6 + f, 2 + 3 * f, 0, 0, TAU); g.fill(); g.restore(); return [x - sin(a) * 12, y + 13];
}

/* ---------- things in the way ---------- */
function thing(o, x, z, t) {
  const P = PAL[z], r = rngOf(o.seed), y = GY - o.y0, w = o.w;
  if (o.kind === 'rock') {
    if (z === 0 && o.seed % 2) { // mine cart, off its wheels
      g.fillStyle = '#4b2e1c'; g.beginPath(); g.moveTo(x - 2, y - o.h); g.lineTo(x + w + 2, y - o.h); g.lineTo(x + w - 5, y - 7); g.lineTo(x + 5, y - 7); g.fill(); g.strokeStyle = '#a8703f'; g.lineWidth = 2; g.beginPath(); g.moveTo(x - 3, y - o.h); g.lineTo(x + w + 3, y - o.h); g.stroke(); g.fillStyle = '#1a100b'; for (const q of [0.25, 0.75]) { g.beginPath(); g.arc(x + w * q, y - 6, 6.5, 0, TAU); g.fill(); g.strokeStyle = '#7a5333'; g.lineWidth = 1.5; g.stroke(); }
      g.fillStyle = '#17100c'; for (let i = 0; i < 4; i++) { g.beginPath(); g.arc(x + w * (0.2 + i * 0.2), y - o.h - 1, 5 + r() * 3, Math.PI, 0); g.fill(); } return; }
    if (z === 2) { g.fillStyle = '#8f8560'; const s = o.h * 0.5; g.beginPath(); g.arc(x + w / 2, y - s, s, 0, TAU); g.fill(); g.fillRect(x + w / 2 - s * 0.6, y - s, s * 1.2, s); g.fillStyle = '#15120a'; for (const q of [-0.42, 0.3]) { g.beginPath(); g.ellipse(x + w / 2 + s * q, y - s * 0.95, s * 0.25, s * 0.3, 0, 0, TAU); g.fill(); } g.fillRect(x + w / 2 - s * 0.45, y - s * 0.32, s * 0.9, 2); for (let i = 0; i < 4; i++) g.fillRect(x + w / 2 - s * 0.4 + i * s * 0.25, y - s * 0.32, 1.6, s * 0.3); return; }
    g.fillStyle = P.rock[0]; g.beginPath(); g.moveTo(x - 5, y + 3); g.lineTo(x + w * 0.1, y - o.h * 0.7); g.lineTo(x + w * (0.35 + r() * 0.2), y - o.h); g.lineTo(x + w * 0.8, y - o.h * (0.7 + r() * 0.2)); g.lineTo(x + w + 5, y + 3); g.fill();
    g.fillStyle = 'rgba(0,0,0,.28)'; g.beginPath(); g.moveTo(x + w * 0.45, y - o.h * 0.96); g.lineTo(x + w * 0.8, y - o.h * 0.75); g.lineTo(x + w + 5, y + 3); g.lineTo(x + w * 0.5, y + 3); g.fill(); g.strokeStyle = `rgba(${P.acc},.8)`; g.lineWidth = 2.4; g.beginPath(); g.moveTo(x - 5, y); g.lineTo(x + w * 0.1, y - o.h * 0.7); g.lineTo(x + w * 0.45, y - o.h * 0.97); g.stroke(); return;
  }
  if (o.kind === 'spikes') { const n = Math.max(3, w / 17 | 0); for (let i = 0; i < n; i++) { const cx = x + (i + 0.5) * w / n, h = o.h * (0.65 + r() * 0.4), l = (r() - 0.5) * 9; g.fillStyle = P.rock[0]; g.beginPath(); g.moveTo(cx - 9, y + 2); g.lineTo(cx + l, y - h); g.lineTo(cx + 9, y + 2); g.fill(); g.fillStyle = `rgba(${P.acc},.75)`; g.beginPath(); g.moveTo(cx - 8, y + 2); g.lineTo(cx + l, y - h); g.lineTo(cx - 1, y + 2); g.fill(); } return; }
  if (o.kind === 'low') {
    const b = y; // the lower edge
    if (z === 0) { g.fillStyle = '#1d110a'; g.fillRect(x + 6, 0, 8, b - 16); g.fillRect(x + w - 14, 0, 8, b - 16); g.fillStyle = '#5a3a22'; g.fillRect(x - 10, b - 20, w + 20, 18); g.strokeStyle = '#b0794a'; g.lineWidth = 2; g.beginPath(); g.moveTo(x - 10, b - 3); g.lineTo(x + w + 10, b - 3); g.stroke(); g.strokeStyle = '#2c1a0e'; g.lineWidth = 1.4; for (const q of [7, 13]) { g.beginPath(); g.moveTo(x - 8, b - q); g.lineTo(x + w + 8, b - q - 1); g.stroke(); } }
    else if (z === 2) { const n = Math.max(3, w / 22 | 0); for (let i = 0; i < n; i++) { const cx = x + (i + 0.5) * w / n, tip = b - (i % 2) * 10, top = cx + 46 + i * 9; g.fillStyle = i % 2 ? '#7d7452' : '#a0956a'; g.beginPath(); g.moveTo(top - 15, 0); g.bezierCurveTo(top + 4, b - 190, cx - 14, b - 110, cx - 2, tip); g.bezierCurveTo(cx + 10, b - 100, top + 34, b - 180, top + 17, 0); g.fill(); g.strokeStyle = 'rgba(250,240,200,.6)'; g.lineWidth = 2; g.beginPath(); g.moveTo(top - 10, b - 210); g.bezierCurveTo(top - 6, b - 160, cx - 13, b - 100, cx - 2, tip); g.stroke(); } }
    else if (z === 3) { const f = sin(t * 2 + o.seed) * 3; g.fillStyle = '#0f0a26'; g.beginPath(); g.moveTo(x + w / 2, b - 150); g.bezierCurveTo(x - 14, b - 130, x, b - 60, x - 8 + f, b); for (let i = 1; i < 6; i++) g.lineTo(x - 8 + (w + 16) * i / 6, b - (i % 2 ? 16 : 0) + f * 0.5); g.lineTo(x + w + 8, b); g.bezierCurveTo(x + w, b - 60, x + w + 14, b - 130, x + w / 2, b - 150); g.fill(); g.strokeStyle = `rgba(${P.acc},.6)`; g.lineWidth = 1.8; g.stroke(); g.fillStyle = '#e9e0ff'; for (const q of [-7, 5]) { g.beginPath(); g.arc(x + w / 2 + q, b - 122, 2.6, 0, TAU); g.fill(); } }
    else { g.fillStyle = P.rock[0]; const n = Math.max(3, w / 20 | 0); g.beginPath(); g.moveTo(x - 70, 0); g.quadraticCurveTo(x - 34, b - 240, x - 12, b - 118); g.lineTo(x + w + 12, b - 118); g.quadraticCurveTo(x + w + 30, b - 260, x + w + 80, 0); g.fill(); for (let i = 0; i < n; i++) { const cx = x + (i + 0.5) * w / n; g.beginPath(); g.moveTo(cx - 17, b - 122); g.quadraticCurveTo(cx - 6, b - 50, cx, b - (i % 2) * 9); g.quadraticCurveTo(cx + 7, b - 50, cx + 17, b - 122); g.fill(); } g.strokeStyle = `rgba(${P.acc},.8)`; g.lineWidth = 2.4; for (let i = 0; i < n; i++) { const cx = x + (i + 0.5) * w / n; g.beginPath(); g.moveTo(cx - 14, b - 110); g.quadraticCurveTo(cx - 6, b - 50, cx, b - (i % 2) * 9); g.stroke(); } }
    return;
  }
  if (o.kind === 'crawler') { crawler(x + w / 2, GY, t * 1 + o.seed, o.dead, r() * 0.2 + 1); return; }
  if (o.kind === 'wave') { const c = o.nest || PAL[z].acc; g.fillStyle = P.rock[0]; for (let i = 0; i < 4; i++) { const h = o.h * [0.5, 1, 0.85, 0.4][i], cx = x + i * w / 3; g.beginPath(); g.moveTo(cx - 8, GY + 3); g.lineTo(cx - 5 - i, GY - h); g.lineTo(cx + 9, GY + 3); g.fill(); } g.strokeStyle = `rgba(${c},.95)`; g.lineWidth = 3; g.beginPath(); g.moveTo(x - 12, GY); g.quadraticCurveTo(x - 4, GY - o.h * 1.05, x + w * 0.5, GY - o.h); g.stroke(); return; }
  if (o.kind === 'orb') { const cy = y - o.h / 2, cx = x + w / 2; if (z === 0) { g.save(); g.translate(cx, cy); g.rotate(-t * 14); g.strokeStyle = '#7a5230'; g.lineWidth = 5; g.beginPath(); g.moveTo(0, 24); g.lineTo(0, -20); g.stroke(); g.strokeStyle = '#d9cfc6'; g.lineWidth = 6; g.beginPath(); g.arc(0, 0, 24, -2.4, -0.7); g.stroke(); g.restore(); } else { g.strokeStyle = `rgba(${P.acc},.9)`; g.lineWidth = 3; for (let i = 0; i < 3; i++) { g.globalAlpha = 1 - i * 0.28; g.beginPath(); g.ellipse(cx + i * 13, cy, 7, o.h * 0.52 - i * 4, 0, Math.PI * 0.6, Math.PI * 1.4); g.stroke(); } g.globalAlpha = 1; g.fillStyle = '#f4f0ff'; g.beginPath(); g.arc(cx, cy, 6, 0, TAU); g.fill(); } }
}
function crawler(x, y, t, dead, k) {
  g.save(); g.translate(x, y + (dead ? dead * 40 : 0)); g.scale(k, dead ? Math.max(0.15, 0.5 - dead) : k); if (dead) g.globalAlpha = 1 - dead * 2;
  const q = t * 9, skin = '#8f6a50', sh = '#4b3226';
  limb(12, -17, -0.7 + sin(q + 2) * 0.5, 12, 0.5 + sin(q + 2) * 0.4, 12, 5, 4, sh); limb(-12, -18, -0.9 + sin(q) * 0.5, 12, 0.3 + sin(q) * 0.4, 12, 5, 4, sh);
  g.fillStyle = skin; g.beginPath(); g.moveTo(-18, -20); g.quadraticCurveTo(-4, -34 + sin(q * 2) * 2, 16, -26); g.quadraticCurveTo(24, -18, 14, -13); g.quadraticCurveTo(-2, -15, -16, -13); g.fill();
  g.strokeStyle = sh; g.lineWidth = 1.3; for (let i = 0; i < 4; i++) { g.beginPath(); g.moveTo(-8 + i * 6, -27); g.lineTo(-9 + i * 6, -17); g.stroke(); }
  limb(14, -16, 0.7 + sin(q) * 0.5, 13, -0.4 + sin(q) * 0.4, 11, 5.4, 4, skin); limb(-13, -17, -0.4 + sin(q + 2.6) * 0.6, 13, -0.9 + sin(q + 2.6) * 0.3, 12, 5.4, 4, skin);
  g.fillStyle = skin; g.beginPath(); g.ellipse(-23, -20, 8, 7, 0.3, 0, TAU); g.fill(); g.fillStyle = '#1a0a06'; g.beginPath(); g.ellipse(-28, -17, 3.6, 2.4 + sin(q) * 1.2, 0, 0, TAU); g.fill(); g.fillStyle = '#ffd9a0'; g.beginPath(); g.arc(-26, -23, 1.8, 0, TAU); g.fill(); g.restore();
}

/* ---------- the three (and the nest) ---------- */
function bossArt(S, t) {
  const b = S.boss; if (!b || b.type === 'nest') return null;
  const come = clamp(b.t / 1.4, 0, 1), e = 1 - Math.pow(1 - come, 3), out = b.out, x = W - 92 + (1 - e) * 300 + (out ? out * 130 : 0), k = b.tell, up = b.next === 'orb';
  g.save(); g.translate(x, GY + 6); if (out) { g.globalAlpha = clamp(1.4 - out, 0, 1); g.rotate(out * 0.25); }
  const P = PAL[S.zone], bob = sin(t * 3) * 4; let eye;
  if (b.type === 'foreman') {
    g.scale(1.12, 1.12); const st = sin(t * 6) * 0.25;
    limb(14, -86, 0.1 - st, 46, 0.05 - st, 44, 26, 20, '#120a06'); limb(-14, -86, -0.15 + st, 46, 0.05 + st, 44, 28, 22, '#1d110a');
    g.fillStyle = '#24140b'; g.beginPath(); g.moveTo(-34, -80); g.quadraticCurveTo(-58, -150, -36, -182 + bob); g.quadraticCurveTo(4, -204 + bob, 40, -176 + bob); g.quadraticCurveTo(50, -130, 34, -80); g.fill(); g.strokeStyle = 'rgba(255,170,90,.55)'; g.lineWidth = 2.5; g.beginPath(); g.moveTo(-34, -80); g.quadraticCurveTo(-58, -150, -36, -182 + bob); g.stroke();
    const a = up ? -1.7 - k * 1.2 : -0.7 - k * 2.1; const hd = limb(-26, -166 + bob, a, 42, a - 0.35, 40, 21, 17, '#2c190e');
    g.save(); g.translate(hd[0], hd[1]); g.rotate(-a + 2.6 + k * 0.5); g.strokeStyle = '#6b4526'; g.lineWidth = 7; g.beginPath(); g.moveTo(0, 34); g.lineTo(0, -78); g.stroke(); g.strokeStyle = '#9b9088'; g.lineWidth = 9; g.beginPath(); g.arc(0, -28, 56, -2.35, -0.8); g.stroke(); g.restore();
    g.fillStyle = '#2c190e'; g.beginPath(); g.ellipse(-20, -196 + bob, 19, 21, 0, 0, TAU); g.fill(); g.fillStyle = '#4b3320'; g.beginPath(); g.ellipse(-20, -206 + bob, 25, 14, 0, Math.PI, 0); g.fill(); g.fillRect(-48, -208 + bob, 56, 5);
    eye = [[-31, -194 + bob], [-20, -194 + bob]]; g.fillStyle = '#ffe2a8'; g.beginPath(); g.arc(-34, -214 + bob, 6, 0, TAU); g.fill(); g.globalCompositeOperation = 'lighter'; shine(-34, -214 + bob, 60, '255,190,110', 0.8); g.globalCompositeOperation = 'source-over';
  } else if (b.type === 'weeper') {
    g.translate(0, -18 + bob); g.fillStyle = '#0a1c24'; g.beginPath(); g.moveTo(-10, -178); g.bezierCurveTo(-30, -120, -26, -60, -46, 4); for (let i = 0; i < 7; i++) g.lineTo(-46 + i * 15, 4 - (i % 2) * 22 + sin(t * 4 + i) * 5); g.bezierCurveTo(26, -60, 30, -120, 12, -178); g.fill(); g.strokeStyle = 'rgba(143,227,255,.6)'; g.lineWidth = 2; g.beginPath(); g.moveTo(-10, -178); g.bezierCurveTo(-30, -120, -26, -60, -46, 4); g.stroke();
    const s = 0.4 + k * 0.9; for (const d of [-1, 1]) { const h = limb(d * 9, -168, d * (1.2 + s * 0.5), 52, d * (1.5 + s), 58, 8, 6, d < 0 ? '#5b7f8b' : '#1d3a45'); g.strokeStyle = d < 0 ? '#86aeba' : '#1d3a45'; g.lineWidth = 2.4; for (let i = -1; i < 2; i++) { g.beginPath(); g.moveTo(h[0], h[1]); g.lineTo(h[0] + d * 13, h[1] + i * 9 - 5); g.stroke(); } }
    g.fillStyle = '#7fa3ae'; g.beginPath(); g.ellipse(-3, -196, 11, 15, 0, 0, TAU); g.fill(); g.fillStyle = '#04090c'; g.beginPath(); g.moveTo(-3, -216); g.bezierCurveTo(22, -214, 22, -160, 16, -112); g.lineTo(4, -140); g.quadraticCurveTo(10, -190, -4, -204); g.quadraticCurveTo(-15, -196, -14, -160); g.bezierCurveTo(-24, -190, -20, -216, -3, -216); g.fill(); g.beginPath(); g.ellipse(-4, -186, 3, 2 + k * 6, 0, 0, TAU); g.fill(); eye = [[-8, -198], [0, -198]];
  } else {
    g.translate(0, -8 + bob); g.globalCompositeOperation = 'lighter'; shine(4, -128, 170, '150,120,255', 0.5); g.globalCompositeOperation = 'source-over';
    g.strokeStyle = 'rgba(190,165,255,.85)'; g.lineWidth = 5; g.setLineDash([26, 9]); g.lineDashOffset = t * 40; g.beginPath(); g.arc(6, -130, 98, 0, TAU); g.stroke(); g.setLineDash([]);
    limb(12, -84, 0.12, 44, 0, 42, 22, 17, '#07040f'); limb(-12, -84, -0.18, 44, 0, 42, 24, 18, '#120b26');
    g.fillStyle = '#1a1036'; g.beginPath(); g.moveTo(-26, -76); g.lineTo(-44, -160); g.lineTo(-18, -186); g.lineTo(26, -186); g.lineTo(46, -160); g.lineTo(26, -76); g.fill(); g.strokeStyle = 'rgba(190,160,255,.7)'; g.lineWidth = 2; g.stroke();
    g.fillStyle = '#000'; g.beginPath(); g.ellipse(-2, -138, 15, 24, 0, 0, TAU); g.fill(); g.globalCompositeOperation = 'lighter'; shine(-2, -138, 40 + k * 40, '200,170,255', 0.6 + k * 0.4); g.globalCompositeOperation = 'source-over';
    const a = up ? -1.75 - k * 0.7 : -0.6 - k * 2.2; limb(-36, -164, a, 44, a - 0.3, 44, 17, 13, '#2a1c55'); limb(38, -164, 0.4, 42, 0.1, 40, 17, 13, '#0c0720');
    g.fillStyle = '#24184a'; g.beginPath(); g.ellipse(-6, -202, 15, 18, 0, 0, TAU); g.fill(); g.fillStyle = '#bda6ff'; for (let i = 0; i < 5; i++) { g.beginPath(); g.moveTo(-20 + i * 7, -212); g.lineTo(-19 + i * 7, -236 - (i === 2 ? 12 : i % 2 * 7)); g.lineTo(-13 + i * 7, -212); g.fill(); } eye = [[-13, -202], [-3, -202]];
  }
  g.fillStyle = b.type === 'foreman' ? '#ffb347' : '#f3f8ff'; for (const [a, c] of eye) { g.beginPath(); g.arc(a, c, 2.6 + k * 1.6, 0, TAU); g.fill(); }
  g.restore(); return x;
}

/* ---------- small things that fly ---------- */
let parts = [], shake = 0, flash = 0, note = null, banner = null, shot = null, tipsSeen = {};
function puff(n, x, y, o) { if (parts.length > 240) return; for (let i = 0; i < n; i++) { const a = Math.random() * TAU, s = o.s * (0.3 + Math.random()); parts.push({ x, y, vx: cos(a) * s + (o.vx || 0), vy: sin(a) * s + (o.vy || 0), l: o.l * (0.5 + Math.random() * 0.5), m: o.l, r: o.r * (0.5 + Math.random()), c: o.c, g: o.g || 0, add: o.add }); } }
const DUST = Array.from({ length: 46 }, (_, i) => ({ x: Math.random(), y: Math.random(), d: 0.3 + Math.random() * 0.9, s: i }));

function curtain(S, t, z) { // the Veil, always behind them; closer when the light is low
  const reach = lerp(28, S.px(S.p[S.n === 2 ? 1 : 0]) - S.cam - 8, Math.pow(1 - S.light, 1.6));
  for (let k = 2; k >= 0; k--) { const r = reach + k * 24; const q = g.createLinearGradient(0, 0, r + 60, 0); q.addColorStop(0, k ? 'rgba(70,45,150,.5)' : 'rgba(8,4,22,.97)'); q.addColorStop(1, 'rgba(110,80,220,0)'); g.fillStyle = q; g.beginPath(); g.moveTo(-10, -10); for (let i = 0; i <= 44; i++) { const u = i * 12 / 44; g.lineTo(r + 26 * sin(t * (1.6 + k * 0.3) + u * 1.15 + k * 2) + 14 * sin(t * 3.1 + u * 2.3), H * i / 44); } g.lineTo(-10, H + 10); g.fill(); }
  g.strokeStyle = 'rgba(175,150,255,.35)'; g.lineWidth = 2; for (let i = 0; i < 5; i++) { const y = GY - 20 - i * 62; g.beginPath(); g.moveTo(0, y); g.bezierCurveTo(reach * 0.4, y - 26 * sin(t * 2 + i), reach * 0.8, y + 26 * sin(t * 2.6 + i * 2), reach + 34 + 18 * sin(t * 3 + i * 1.7), y - 8 * sin(t * 4 + i)); g.stroke(); }
}

function draw(S, t, dt, fx) {
  const z = S.zone; g.setTransform(K, 0, 0, K, 0, 0);
  let jx = 0, jy = 0; if (shake > 0 && !CALM) { jx = (Math.random() - 0.5) * shake; jy = (Math.random() - 0.5) * shake; } shake = Math.max(0, shake - dt * 40);
  g.save(); g.translate(jx, jy);
  backdrop(z, S.cam + z * 5000, t);
  if (fx.fade > 0) { g.globalAlpha = 1; g.fillStyle = `rgba(4,2,8,${fx.fade})`; g.fillRect(-20, -20, W + 40, H + 40); }
  const lights = []; const X = (wx) => wx - S.cam;
  bossArt(S, t); if (S.boss && S.boss.type !== 'nest') lights.push([W - 110, GY - 170, 210, 0.75]);
  ground(S, z, t);

  for (const q of S.items) { const x = X(q.x); if (x < -120 || x > W + 120) continue;
    if (q.kind === 'shrine') { g.fillStyle = PAL[z].rock[0]; g.fillRect(x - 24, GY - 14, 48, 16); g.fillRect(x - 16, GY - 44, 32, 32); g.beginPath(); g.moveTo(x - 24, GY - 44); g.lineTo(x, GY - 62); g.lineTo(x + 24, GY - 44); g.fill(); g.strokeStyle = PAL[z].top; g.lineWidth = 2; g.stroke(); g.fillStyle = '#0a0503'; g.fillRect(x - 9, GY - 38, 18, 22); const a = q.lit ? 1 : 0.35; g.fillStyle = `rgba(255,200,110,${a})`; g.beginPath(); g.ellipse(x, GY - 25, 4, 8 + sin(t * 12) * 1.5, 0, 0, TAU); g.fill(); g.globalCompositeOperation = 'lighter'; shine(x, GY - 28, q.lit ? 130 : 60, '255,190,100', a * 0.8); g.globalCompositeOperation = 'source-over'; lights.push([x, GY - 28, q.lit ? 230 : 110, 0.95]); }
    else { const y = GY - q.y + sin(t * 3 + q.x) * 4; g.globalCompositeOperation = 'lighter'; shine(x, y, 52, '255,170,70', 0.75); g.globalCompositeOperation = 'source-over'; g.fillStyle = '#6b4120'; g.beginPath(); g.moveTo(x - 9, y + 12); g.lineTo(x - 9, y - 2); g.quadraticCurveTo(x - 8, y - 8, x - 3, y - 9); g.lineTo(x - 3, y - 15); g.lineTo(x + 3, y - 15); g.lineTo(x + 3, y - 9); g.quadraticCurveTo(x + 8, y - 8, x + 9, y - 2); g.lineTo(x + 9, y + 12); g.fill(); g.fillStyle = '#ffb24a'; g.fillRect(x - 6.5, y, 13, 9.5); lights.push([x, y, 100, 0.9]); } }
  if (S.phase === 'portal' || S.over === 'win') { const x = X(S.portalX) + 40, y = GY - 92; g.globalCompositeOperation = 'lighter'; shine(x, y, 330, '255,225,170', 0.9); shine(x, y, 170, '255,250,230', 1); g.globalCompositeOperation = 'source-over'; g.fillStyle = '#fff6dc'; g.beginPath(); g.ellipse(x, y, 40, 90, 0, 0, TAU); g.fill(); for (let i = 0; i < 3; i++) { g.strokeStyle = `rgba(200,170,255,${0.9 - i * 0.25})`; g.lineWidth = 6 - i; g.setLineDash([30, 12]); g.lineDashOffset = t * (60 + i * 30) * (i % 2 ? -1 : 1); g.beginPath(); g.ellipse(x, y, 50 + i * 13, 102 + i * 13, 0, 0, TAU); g.stroke(); } g.setLineDash([]); lights.push([x, y, 480, 1]); }
  for (const o of S.obs) { const x = X(o.x); if (x < -200 || x > W + 80) continue; thing(o, x, z, t); if (o.kind === 'spikes' || o.kind === 'orb' || o.kind === 'wave') lights.push([x + o.w / 2, GY - o.y0 - o.h / 2, o.kind === 'spikes' ? 95 : 130, 0.75]); else lights.push([x + o.w / 2, GY - (o.y0 > 20 ? o.y0 + 24 : 20), 112, 0.85]); if (o.kind === 'low' && z === 3) lights.push([x + o.w / 2, GY - o.y0 - 100, 90, 0.6]); }
  // people: Luka behind, Stefan in front
  const fl = 0.93 + sin(t * 17) * 0.03 + sin(t * 41) * 0.02; let lampAt = null;
  for (const id of [1, 0]) { const p = S.p[id]; if (p.down) continue; const x = X(S.px(p)) + (S.over === 'win' ? 30 : 0), y = GY - p.y; const blink = p.inv > 0 && !S.over && sin(t * 38) > 0.2 ? 0.45 : 0; const lit = id === 0 || S.p[0].down;
    g.fillStyle = 'rgba(0,0,0,.35)'; if (p.y > -5 && !S.hole(S.px(p))) { g.beginPath(); g.ellipse(x, GY + 4, 22 * (1 - Math.min(0.6, p.y / 260)), 4, 0, 0, TAU); g.fill(); }
    const h = hero(id, x, y, { phase: p.phase, slide: p.slide > 0 && p.ground, air: p.ground ? null : p.vy, t: t + id * 3, lit: true, ghost: blink }); if (lit) lampAt = lantern(h[0], h[1], S.light, t); }
  if (!lampAt) lampAt = [X(S.px(S.p[0])), GY - 40];
  if (S.wisp) { const w = S.wisp, x = w.sx, y = GY - w.y, c = w.who ? '255,150,90' : '255,205,130'; g.globalCompositeOperation = 'lighter'; shine(x, y, 74 + sin(t * 9) * 6, c, 0.9); shine(x, y, 30, '255,250,235', 1); g.globalCompositeOperation = 'source-over'; hero(w.who, x, y + (w.who ? 24 : 34), { phase: 0.6, slide: false, air: 60, t, lit: true, ghost: 0.6 }); g.strokeStyle = 'rgba(255,240,215,.95)'; g.lineWidth = 3; g.beginPath(); g.arc(x, y, 42, -Math.PI / 2, -Math.PI / 2 + TAU * clamp(w.t / 9.5, 0, 1)); g.stroke(); lights.push([x, y, 170, 1]); }
  if (shot) { shot.u += dt * 1.6; const u = shot.u, x = lerp(shot.x, W - 100, u), y = GY - lerp(50, 150, u) - sin(u * Math.PI) * 60; g.globalCompositeOperation = 'lighter'; shine(x, y, 60, '255,230,160', 1); g.globalCompositeOperation = 'source-over'; lights.push([x, y, 160, 1]); if (u >= 1) { puff(46, W - 100, GY - 150, { s: 330, l: 1.1, r: 5, c: PAL[z].acc, add: 1 }); shake = 12; shot = null; } }

  parts = parts.filter((p) => (p.l -= dt) > 0); for (const add of [0, 1]) { g.globalCompositeOperation = add ? 'lighter' : 'source-over'; for (const p of parts) { if (!!p.add !== !!add) continue; if (add) { p.x += p.vx * dt; p.y += p.vy * dt; p.vy += p.g * dt; } else { p.x += p.vx * dt; p.y += p.vy * dt; p.vy += p.g * dt; } const a = p.l / p.m; if (add) shine(p.x, p.y, p.r * 3, p.c, a); else { g.fillStyle = `rgba(${p.c},${a * 0.6})`; g.beginPath(); g.arc(p.x, p.y, p.r * (1.4 - a * 0.4), 0, TAU); g.fill(); } } } g.globalCompositeOperation = 'source-over';

  // darkness with holes burned in it
  const q = 0.25, dw = Math.ceil(W * q), dh = Math.ceil(H * q); if (dark.width !== dw || dark.height !== dh) { dark.width = dw; dark.height = dh; }
  const R = lerp(120, 400, S.light) * fl; dg.globalCompositeOperation = 'source-over'; dg.clearRect(0, 0, dw, dh); dg.fillStyle = `rgba(3,1,5,${lerp(0.93, 0.7, S.light)})`; dg.fillRect(0, 0, dw, dh); dg.globalCompositeOperation = 'destination-out'; dg.imageSmoothingEnabled = true;
  const cut = (x, y, r, a) => { dg.globalAlpha = a; dg.drawImage(glow('0,0,0'), (x - r) * q, (y - r) * q, r * 2 * q, r * 2 * q); };
  cut(lampAt[0], lampAt[1], R * 1.55, 1); cut(lampAt[0] + 30, lampAt[1], R, 1); cut(lampAt[0] + R * 0.8, GY - 40, R * 1.1, 0.75); for (const [x, y, r, a] of lights) cut(x, y, r * 1.5, a); dg.globalAlpha = 1;
  g.drawImage(dark, 0, 0, W, H);
  g.globalCompositeOperation = 'lighter'; shine(lampAt[0], lampAt[1], R * 0.95, '255,140,56', 0.42 * fl); shine(lampAt[0], lampAt[1], 40, '255,220,150', 0.9);
  for (const d of DUST) { const x = W - ((S.cam * 0.5 * d.d + d.x * 1300 + t * 12) % (W + 60)), y = GY - 20 - ((d.y * 420 + sin(t * d.d + d.s) * 16) % 420); shine(x, y, 3 + d.d * 3, PAL[z].acc, 0.3 + 0.25 * sin(t * 2 + d.s)); }
  g.globalCompositeOperation = 'source-over';
  curtain(S, t, z);
  g.globalCompositeOperation = 'lighter';
  for (const m of S.motes) { if (m.got) continue; const x = X(m.x); if (x < -30 || x > W + 30) continue; const y = GY - m.y + sin(t * 4 + m.x * 0.02) * 2.5, s = 15 + sin(t * 7 + m.x) * 2; shine(x, y, s, '255,196,110', 0.95); g.fillStyle = '#fff3d0'; g.beginPath(); g.arc(x, y, 2.6, 0, TAU); g.fill(); }
  g.globalCompositeOperation = 'source-over';
  // rocks right in front of the camera
  const span = W + 900; for (let i = 0; i < 2; i++) { const x = span - ((S.cam * 1.5 + i * span * 0.53) % span) - 300; g.fillStyle = 'rgba(2,1,3,.93)'; g.beginPath(); g.moveTo(x - 150, H + 5); g.quadraticCurveTo(x - 60, H - 40, x, H - 42 - i * 8); g.quadraticCurveTo(x + 90, H - 40, x + 190, H + 5); g.fill(); }
  g.restore();
  if (flash > 0) { g.fillStyle = `rgba(150,60,255,${flash * 0.3})`; g.fillRect(0, 0, W, H); flash = Math.max(0, flash - dt * 3); }
  if (S.over === 'win') { fx.white = Math.min(1, fx.white + dt * 0.9); g.fillStyle = `rgba(255,214,150,${fx.white * 0.42})`; g.fillRect(0, 0, W, H); }
  if (fx.hud) hud(S, t, dt);
}

/* ---------- numbers and words on the picture ---------- */
const DISP = '"Big Shoulders Display", "Arial Narrow", Impact, sans-serif', SANS = '"Alegreya Sans", system-ui, sans-serif';
function hud(S, t, dt) {
  const u = Math.max(1, 0.86 / (cssW / W)), pad = 18 * u, bw = Math.min(210 * u, W * 0.36), low = S.light < 0.28;
  g.textBaseline = 'alphabetic'; g.lineJoin = 'round';
  const text = (s, x, y, size, font, col, al, w = 800) => { g.font = `${w} ${size}px ${font}`; g.textAlign = al; g.strokeStyle = 'rgba(5,2,2,.75)'; g.lineWidth = size * 0.18; g.strokeText(s, x, y); g.fillStyle = col; g.fillText(s, x, y); };
  g.fillStyle = 'rgba(8,4,3,.7)'; g.fillRect(pad - 3 * u, pad - 3 * u, bw + 6 * u, 16 * u + 6 * u); g.fillStyle = low && sin(t * 12) > 0 ? '#ff5a2a' : '#ffb24a'; g.fillRect(pad, pad, bw * S.light, 16 * u); g.fillStyle = 'rgba(255,245,215,.6)'; g.fillRect(pad, pad, bw * S.light, 4 * u);
  text(S.loop ? `${T.worlds[S.zone]} · ${S.loop + 1}` : T.worlds[S.zone], pad, pad + 40 * u, 19 * u, SANS, '#f3e6cf', 'left', 700);
  for (let i = 0; i < 4; i++) { const w = (bw - 9 * u) / 4, x = pad + i * (w + 3 * u), y = pad + 49 * u; g.fillStyle = 'rgba(255,235,205,.22)'; g.fillRect(x, y, w, 4 * u); g.fillStyle = '#f0561d'; g.fillRect(x, y, w * (i < S.zone ? 1 : i > S.zone ? 0 : S.phase === 'run' ? S.frac : 1), 4 * u); }
  const rx = W - pad - fxBtn() , m = `${S.metres} ${T.m}`; text(m, rx, pad + 26 * u, 36 * u, DISP, '#fbeedb', 'right'); g.globalCompositeOperation = 'lighter'; shine(rx - 6 * u, pad + 42 * u, 11 * u, '255,196,110', 0.95); g.globalCompositeOperation = 'source-over'; text(String(S.sparks), rx - 18 * u, pad + 49 * u, 20 * u, SANS, '#ffd59a', 'right', 700);
  if (banner) { banner.t += dt; const a = clamp(Math.min(banner.t * 4, (2.6 - banner.t) * 2), 0, 1); g.globalAlpha = a; const s = Math.min(68 * u, W / (banner.s.length * 0.47)); text(banner.s, W / 2, GY - 230, s, DISP, '#fbeedb', 'center'); g.globalAlpha = 1; if (banner.t > 2.6) banner = null; }
  if (note) { note.t += dt; const a = clamp(Math.min(note.t * 6, (note.d - note.t) * 3), 0, 1); g.globalAlpha = a; text(note.s, W / 2, GY + 74 + (H - GY > 170 ? 14 : 0), Math.min(26 * u, W / (note.s.length * 0.5)), SANS, '#ffd9a6', 'center', 800); g.globalAlpha = 1; if (note.t > note.d) note = null; }
  // first obstacles: say what to do, right above them
  if (S.zone === 0 && !S.loop && !S.over && (S.metres < 62 || (S.boss && S.boss.left > 2))) for (const o of [...S.obs, ...S.gaps.map((q) => ({ x: q.x, w: q.w, y0: 0, h: 20, vx: 0 }))]) { const x = o.x - S.cam; if (x > 170 && x < W - 40) text(o.y0 > 20 ? T.tips.down : T.tips.jump, x + o.w / 2, GY - (o.y0 > 20 ? 84 : 158), 25 * u, DISP, '#ffffff', 'center'); }
}
let fxBtn = () => 0;

/* ================= 4. sound ================= */
const snd = { on: store.get('sound', true), ctx: null };
function audio() {
  if (snd.ctx || !snd.on) { if (snd.ctx && snd.ctx.state === 'suspended') snd.ctx.resume(); return; }
  const AC = window.AudioContext || window.webkitAudioContext; if (!AC) return;
  const a = (snd.ctx = new AC()), comp = a.createDynamicsCompressor(); snd.out = a.createGain(); snd.out.gain.value = 0.55; snd.out.connect(comp); comp.connect(a.destination);
  const len = a.sampleRate * 1.6 | 0, nb = a.createBuffer(1, a.sampleRate, a.sampleRate), nd = nb.getChannelData(0); for (let i = 0; i < nd.length; i++) nd[i] = Math.random() * 2 - 1; snd.noise = nb;
  const ir = a.createBuffer(2, len, a.sampleRate); for (let c = 0; c < 2; c++) { const d = ir.getChannelData(c); for (let i = 0; i < len; i++) d[i] = (Math.random() * 2 - 1) * Math.pow(1 - i / len, 2.6); }
  snd.cave = a.createConvolver(); snd.cave.buffer = ir; const cg = a.createGain(); cg.gain.value = 0.5; snd.cave.connect(cg); cg.connect(snd.out);
  snd.music = a.createGain(); snd.music.gain.value = 0; snd.music.connect(snd.out); snd.music.connect(snd.cave);
  snd.lp = a.createBiquadFilter(); snd.lp.type = 'lowpass'; snd.lp.frequency.value = 260; snd.lp.Q.value = 3; snd.lp.connect(snd.music);
  snd.drone = [0, 7, -9].map((c) => { const o = a.createOscillator(), v = a.createGain(); o.type = 'sawtooth'; o.detune.value = c; o.frequency.value = 55; v.gain.value = 0.09; o.connect(v); v.connect(snd.lp); o.start(); return o; });
  const w = a.createBufferSource(), wf = a.createBiquadFilter(), wg = a.createGain(); w.buffer = nb; w.loop = true; wf.type = 'bandpass'; wf.frequency.value = 340; wf.Q.value = 1.4; wg.gain.value = 0.05; w.connect(wf); wf.connect(wg); wg.connect(snd.music); w.start(); snd.next = a.currentTime + 0.1; snd.beat = 0;
}
function tone(f, d, v, type = 'sine', to = 0, wet = 0.4, when = 0, dest) { const a = snd.ctx; if (!a || !snd.on) return; const t = when || a.currentTime, o = a.createOscillator(), e = a.createGain(); o.type = type; o.frequency.setValueAtTime(f, t); if (to) o.frequency.exponentialRampToValueAtTime(to, t + d); e.gain.setValueAtTime(0, t); e.gain.linearRampToValueAtTime(v, t + 0.006); e.gain.exponentialRampToValueAtTime(0.0008, t + d); o.connect(e); e.connect(dest || snd.out); if (wet) { const w = a.createGain(); w.gain.value = wet; e.connect(w); w.connect(snd.cave); } o.start(t); o.stop(t + d + 0.02); }
function hiss(d, v, f, q = 1, to = 0) { const a = snd.ctx; if (!a || !snd.on) return; const t = a.currentTime, s = a.createBufferSource(), b = a.createBiquadFilter(), e = a.createGain(); s.buffer = snd.noise; s.loop = true; b.type = 'bandpass'; b.Q.value = q; b.frequency.setValueAtTime(f, t); if (to) b.frequency.exponentialRampToValueAtTime(to, t + d); e.gain.setValueAtTime(v, t); e.gain.exponentialRampToValueAtTime(0.0008, t + d); s.connect(b); b.connect(e); e.connect(snd.out); e.connect(snd.cave); s.start(t, Math.random()); s.stop(t + d); }
const ROOT = [55, 65.41, 49, 58.27], SCALE = [0, 3, 5, 7, 10, 12, 15, 17];
let combo = 0, comboT = 0;
function music(S, playing) {
  const a = snd.ctx; if (!a || a.state !== 'running') return; const root = ROOT[S.zone] || 55;
  snd.music.gain.setTargetAtTime(snd.on && playing ? 0.8 : 0, a.currentTime, 0.4); snd.lp.frequency.setTargetAtTime(200 + 420 * (1 - S.light) + (S.boss ? 260 : 0), a.currentTime, 0.5);
  snd.drone.forEach((o, i) => o.frequency.setTargetAtTime(root * (i === 2 ? 1.5 : 1), a.currentTime, 0.6));
  const step = 60 / (96 + S.zone * 7 + S.loop * 8) / 2;
  if (snd.next < a.currentTime - 0.5) snd.next = a.currentTime + 0.05;
  while (snd.next < a.currentTime + 0.12) { const b = snd.beat++, t = snd.next; snd.next += step; if (!playing || !snd.on) continue;
    if (b % 8 === 0 || b % 8 === 1) tone(b % 8 ? 62 : 70, 0.22, S.light < 0.3 ? 0.55 : 0.34, 'sine', 34, 0, t, snd.music);
    if (S.boss && b % 2 === 0) tone(root * [1, 1, 1.5, 1.2][(b >> 1) % 4], 0.16, 0.16, 'sawtooth', 0, 0.2, t, snd.lp);
    const n = (b * 7 + (b >> 4) * 3) % 16; if (n < 5 && b % 2 === 0) tone(root * 4 * Math.pow(2, SCALE[(b * 5 + (b >> 3)) % 8] / 12), 0.9, 0.045, 'triangle', 0, 1.3, t, snd.music); }
}
function sound(e, S) {
  if (!snd.ctx) return;
  switch (e.k) {
    case 'jump': tone(e.id ? 330 : 220, 0.16, 0.13, 'triangle', e.id ? 560 : 390, 0.2); hiss(0.1, 0.05, 900); break;
    case 'land': hiss(0.09, e.id ? 0.07 : 0.12, 260, 0.8); break;
    case 'slide': hiss(0.38, 0.13, 1500, 0.7, 500); break;
    case 'mote': combo = comboT > 0 ? Math.min(combo + 1, 14) : 0; comboT = 0.7; tone(523.25 * Math.pow(2, [0, 2, 4, 7, 9][combo % 5] / 12 + (combo / 5 | 0)), 0.3, 0.075, 'sine', 0, 0.7); break;
    case 'oil': [392, 523, 659].forEach((f, i) => tone(f, 0.5, 0.11, 'triangle', 0, 0.7, snd.ctx.currentTime + i * 0.07)); break;
    case 'hit': tone(150, 0.4, 0.4, 'sawtooth', 44, 0.6); hiss(0.3, 0.3, 700, 0.7, 180); break;
    case 'down': tone(880, 1.0, 0.13, 'sine', 210, 1.2); break;
    case 'rescue': [523, 659, 784, 1047].forEach((f, i) => tone(f, 0.7, 0.13, 'triangle', 0, 0.9, snd.ctx.currentTime + i * 0.08)); break;
    case 'stomp': tone(120, 0.18, 0.45, 'square', 46, 0.3); hiss(0.14, 0.26, 420, 0.6); break;
    case 'shrine': [262, 392, 523, 784].forEach((f, i) => tone(f, 1.8, 0.1, 'sine', 0, 1.2, snd.ctx.currentTime + i * 0.13)); break;
    case 'bossIn': tone(82, 1.8, 0.38, 'sawtooth', 38, 1.1); tone(61, 1.8, 0.3, 'square', 33, 1.1); break;
    case 'tell': tone(e.what === 'orb' ? 700 : 170, 0.2, 0.12, 'square', e.what === 'orb' ? 980 : 120, 0.5); break;
    case 'wave': tone(80, 0.35, 0.5, 'sine', 32, 0.5); hiss(0.3, 0.2, 240, 0.7); break;
    case 'orb': hiss(0.45, 0.16, 1900, 3, 700); break;
    case 'bossOut': tone(1200, 0.25, 0.16, 'triangle', 500, 0.6); tone(110, 1.6, 0.32, 'sawtooth', 30, 1.2, snd.ctx.currentTime + 0.6); break;
    case 'over': if (e.how === 'win') [262, 330, 392, 523, 659, 784].forEach((f, i) => tone(f, 2.4, 0.1, 'triangle', 0, 1, snd.ctx.currentTime + i * 0.16)); else { tone(196, 1.8, 0.22, 'triangle', 65, 1.2); hiss(1.4, 0.18, 500, 0.6, 90); } break;
  }
}

/* ================= 5. the show ================= */
let S, bot = null, mode = 'menu', acc = 0, last = 0, T0 = 0, players = 1, lastZone = 0, demoSeed = 11; const fx = { hud: false, fade: 0, white: 0 };
function size() {
  const r = root.getBoundingClientRect(); if (r.width < 10) return; cssW = r.width; const asp = r.width / r.height, dpr = Math.min(window.devicePixelRatio || 1, 2);
  W = asp < 1 ? 620 : Math.max(760, Math.min(1280, 540 * asp)); H = W / asp; GY = Math.round(H - Math.max(118, H * (asp < 1 ? 0.3 : 0.2)));
  K = Math.min(dpr * r.width / W, 2.2); cv.width = Math.round(W * K); cv.height = Math.round(H * K); if (S) S.W = W;
  fxBtn = () => 0;
}
function demo() { S = new Sim({ players: 1, seed: demoSeed++, zone: demoSeed % 4, W }); bot = new Bot(S, 0); fx.hud = false; fx.white = 0; }
function start(n, zone = 0) {
  players = n; S = new Sim({ players: n, seed: Date.now() % 1e9, zone, W }); bot = null; mode = 'play'; parts = []; note = banner = shot = null; fx.hud = true; fx.white = 0; fx.fade = 1; tipsSeen = {}; combo = 0;
  banner = { s: T.worlds[zone], t: 0 }; audio(); show(null); root.classList.add('is-on'); if (TOUCH) setFull(true); root.focus({ preventScroll: true });
}
function toMenu() { mode = 'menu'; demo(); root.classList.remove('is-on'); setFull(false); menu(); }
function pause(on) { if (on && mode === 'play' && !S.over) { mode = 'pause'; for (const p of S.p) p.hold = p.downHeld = false; pausePanel(); } else if (!on && mode === 'pause') { mode = 'play'; show(null); audio(); root.focus({ preventScroll: true }); } }

function events() {
  for (const e of S.ev) {
    if (mode !== 'menu') sound(e, S);
    const p = e.id !== undefined ? S.p[e.id] : null, x = p ? S.px(p) - S.cam : 0, y = p ? GY - p.y : 0;
    switch (e.k) {
      case 'land': puff(5, x, GY, { s: 46, vy: -24, vx: -120, l: 0.4, r: 4, c: '120,95,75' }); break;
      case 'jump': puff(4, x, GY, { s: 40, vx: -140, l: 0.35, r: 3.6, c: '120,95,75' }); break;
      case 'slide': puff(9, x, GY - 4, { s: 60, vx: -190, vy: -30, l: 0.5, r: 4, c: '130,105,85' }); break;
      case 'mote': puff(3, e.x - S.cam, GY - e.y, { s: 80, l: 0.35, r: 2.6, c: '255,196,110', add: 1 }); break;
      case 'oil': puff(16, x + 10, y - 60, { s: 170, l: 0.7, r: 4, c: '255,170,70', add: 1 }); break;
      case 'hit': puff(20, x, y - 40, { s: 230, l: 0.7, r: 5, c: '150,110,255', add: 1 }); shake = 13; flash = 1; if (navigator.vibrate && mode === 'play') navigator.vibrate(60); break;
      case 'down': note = { s: T.tips.wisp[e.id], t: 0, d: 4 }; break;
      case 'rescue': puff(30, x, y - 50, { s: 240, l: 0.9, r: 5, c: '255,205,130', add: 1 }); note = null; break;
      case 'stomp': puff(14, e.x - S.cam, GY - 18, { s: 170, l: 0.5, r: 5, c: '150,100,80' }); shake = 6; break;
      case 'shrine': note = { s: T.tips.shrine, t: 0, d: 3.2 }; break;
      case 'zone': banner = { s: T.worlds[e.zone], t: 0 }; lastZone = e.zone; fx.fade = 1; break;
      case 'bossIn': banner = { s: T.boss[e.type], t: 0 }; shake = 9; if (e.type === 'nest') note = { s: T.tips.stomp, t: 0, d: 3.5 }; break;
      case 'wave': shake = 8; puff(10, W - 150, GY, { s: 130, vy: -80, l: 0.6, r: 6, c: '120,95,75', g: 300 }); break;
      case 'bossOut': if (e.type !== 'nest') shot = { u: 0, x: S.px(S.p[1]) - S.cam }; break;
      case 'over': if (mode === 'play') { mode = 'over'; setTimeout(result, e.how === 'win' ? 1500 : 900); } break;
    }
  }
  S.ev.length = 0;
}
function frame(now) {
  requestAnimationFrame(frame); const dt = Math.min(0.05, (now - last) / 1000 || 0); last = now;
  if (!visible) return; T0 += mode === 'pause' ? 0 : dt; fx.fade = Math.max(0, fx.fade - dt * 1.4); comboT -= dt; pads();
  if (mode !== 'pause') { acc += dt; let n = 0; while (acc >= 1 / 120 && n++ < 8) { acc -= 1 / 120; if (bot) bot.think(); S.step(1 / 120); } if (n > 8) acc = 0; events(); if (mode === 'menu' && S.over) demo(); }
  draw(S, T0, mode === 'pause' ? 0 : dt, fx); music(S, mode === 'play');
}

/* ---------- menus (real buttons, so keyboards and screen readers can use them) ---------- */
const el = (tag, cls, text) => { const e = document.createElement(tag); if (cls) e.className = cls; if (text) e.textContent = text; return e; };
const btn = (label, fn, cls = 'btn btn-primary') => { const b = el('button', cls); b.type = 'button'; b.append(el('span', '', label)); b.addEventListener('click', fn); return b; };
function show(box) { ui.textContent = ''; ui.classList.toggle('is-open', !!box); if (box) ui.append(box); }
function menu() {
  const b = el('div', 'vr-box vr-menu'); b.append(el('h2', '', T.title), el('p', 'vr-lead', T.lead));
  const row = el('div', 'row'); row.append(btn(T.one, () => start(1)), btn(T.two, () => start(2))); b.append(row);
  const h = el('dl', 'vr-how'), add = (a, c) => { const d = el('div'); d.append(el('dt', '', a), el('dd', '', c)); h.append(d); };
  if (TOUCH) { T.h1.forEach((x, i) => add(x, T.t1[i])); add(T.two, T.t2.join('. ')); } else { T.h1.forEach((x, i) => add(x, T.k1[i])); add(T.two, T.k2.join(', ')); }
  b.append(h); const best = store.get('best', 0); const s = [best ? `${T.best}: ${best} ${T.m}` : '', TOUCH ? (innerHeight > innerWidth ? T.turn : '') : T.pad].filter(Boolean).join('  ·  '); if (s) b.append(el('p', 'vr-small', s)); show(b);
}
function pausePanel() { const b = el('div', 'vr-box'); b.append(el('h2', '', T.pause)); const r = el('div', 'row'); const c = btn(T.go, () => pause(false)); r.append(c, btn(T.quit, toMenu, 'btn btn-ghost')); b.append(r); show(b); c.focus({ preventScroll: true }); }
function result() {
  banner = note = null; fx.hud = false;
  const win = S.over === 'win', b = el('div', 'vr-box' + (win ? ' is-win' : '')), m = S.metres, best = store.get('best', 0); if (m > best) store.set('best', m);
  const who = S.wisp ? S.wisp.who : 1; b.append(el('h2', '', S.over === 'lost' ? T.over.lost[who] : T.over[S.over]));
  const n = el('p', 'vr-num'); n.append(el('span', '', T.ran + ' '), el('b', '', `${m} ${T.m}`), el('span', '', `  ·  ${S.sparks} ${T.sparks}  ·  ${T.best} ${Math.max(m, best)} ${T.m}`)); b.append(n);
  b.append(el('p', 'vr-lead', win ? T.wintext : T.overtext[S.over]));
  const r = el('div', 'row'), z = S.zone, first = win ? btn(T.on, () => { S.again(); S.light = 1; mode = 'play'; fx.hud = true; fx.white = 0; show(null); root.focus({ preventScroll: true }); }) : z > 0 ? btn(`${T.shrine} ${T.worlds[z]}`, () => start(players, z)) : btn(T.again, () => start(players));
  r.append(first); if (win || z > 0) r.append(btn(T.again, () => start(players), 'btn btn-ghost')); r.append(btn(T.quit, toMenu, 'btn btn-ghost')); b.append(r);
  const r2 = el('div', 'row vr-more'), a = el('a', 'vr-link', T.full3d); a.href = T.full3dUrl; const sh = btn(T.share, async () => { const text = T.shareText(m, win), url = location.origin + location.pathname; try { if (navigator.share && TOUCH) await navigator.share({ text, url }); else { await navigator.clipboard.writeText(`${text} ${url}`); sh.firstChild.textContent = T.copied; } } catch (e) { /* closed by the player */ } }, 'vr-link'); r2.append(a, sh); b.append(r2); show(b); first.focus({ preventScroll: true });
}

/* ---------- buttons in the corner ---------- */
const IC = { pause: 'M8 5v14M16 5v14', on: 'M4 9v6h4l5 4V5L8 9zM16.5 9a4 4 0 0 1 0 6M19 6.5a8 8 0 0 1 0 11', off: 'M4 9v6h4l5 4V5L8 9zM17 9.5l5 5M22 9.5l-5 5', full: 'M4 9V4h5M20 9V4h-5M4 15v5h5M20 15v5h-5' };
const icon = (b, k) => { b.innerHTML = `<svg viewBox="0 0 24 24" aria-hidden="true"><path fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" d="${IC[k]}"/></svg>`; };
const corner = (k, label, fn) => { const b = el('button', 'vr-ic'); b.type = 'button'; b.title = label; b.setAttribute('aria-label', label); icon(b, k); b.addEventListener('click', () => { fn(b); if (mode === 'play') root.focus({ preventScroll: true }); }); bar.append(b); return b; };
const bPause = corner('pause', T.pause, () => pause(mode === 'play')); bPause.classList.add('vr-p');
const bSnd = corner(snd.on ? 'on' : 'off', T.mute, (b) => { snd.on = !snd.on; store.set('sound', snd.on); icon(b, snd.on ? 'on' : 'off'); b.setAttribute('aria-pressed', String(snd.on)); if (snd.on) audio(); }); bSnd.setAttribute('aria-pressed', String(snd.on));
corner('full', T.full, () => setFull(!root.classList.contains('is-full')));
function setFull(on) {
  if (on === root.classList.contains('is-full')) return; root.classList.toggle('is-full', on); document.documentElement.classList.toggle('vr-lock', on);
  try { if (on && root.requestFullscreen) root.requestFullscreen().catch(() => {}); else if (!on && document.fullscreenElement) document.exitFullscreen().catch(() => {}); } catch (e) { /* not allowed here */ } size();
}
document.addEventListener('fullscreenchange', () => { if (!document.fullscreenElement && root.classList.contains('is-full')) { setFull(false); pause(true); } size(); });

/* ---------- hands ---------- */
const KEYS = { ArrowUp: [1, 'jump'], ArrowDown: [1, 'down'], Space: [0, 'jump'], KeyW: [0, 'jump'], KeyS: [0, 'down'] };
const keyOf = (e) => { const k = KEYS[e.code]; return k && [players === 1 ? 0 : k[0], k[1]]; };
addEventListener('keydown', (e) => {
  if (e.ctrlKey || e.metaKey || e.altKey) return;
  if (e.code === 'Escape' || e.code === 'KeyP') { if (mode === 'play') { e.preventDefault(); pause(true); } else if (mode === 'pause') { e.preventDefault(); pause(false); } return; }
  if (mode !== 'play') return; const k = keyOf(e); if (!k) return; e.preventDefault(); if (!e.repeat) S.press(k[0], k[1]);
});
addEventListener('keyup', (e) => { const k = keyOf(e); if (k && S) { if (mode === 'play') e.preventDefault(); S.release(k[0], k[1]); } });
const fingers = new Map();
cv.addEventListener('pointerdown', (e) => { if (mode !== 'play') return; e.preventDefault(); const r = cv.getBoundingClientRect(), id = players === 2 && e.pointerType === 'touch' && e.clientX - r.left < r.width / 2 ? 1 : 0; fingers.set(e.pointerId, { id, y: e.clientY, slid: false }); try { cv.setPointerCapture(e.pointerId); } catch (x) { /* gone already */ } S.press(id, 'jump'); });
cv.addEventListener('pointermove', (e) => { const f = fingers.get(e.pointerId); if (f && !f.slid && e.clientY - f.y > 24) { f.slid = true; S.release(f.id, 'jump'); S.press(f.id, 'down'); } });
const lift = (e) => { const f = fingers.get(e.pointerId); if (f) { fingers.delete(e.pointerId); S.release(f.id, 'jump'); S.release(f.id, 'down'); } };
cv.addEventListener('pointerup', lift); cv.addEventListener('pointercancel', lift); cv.addEventListener('contextmenu', (e) => { if (mode === 'play') e.preventDefault(); });
const was = {};
function pads() {
  if (!navigator.getGamepads) return; let n = 0;
  for (const p of navigator.getGamepads()) { if (!p || !p.connected) continue; const id = players === 2 ? Math.min(n, 1) : 0, k = p.index; n++; const now = { j: !!(p.buttons[0]?.pressed || p.buttons[12]?.pressed || p.axes[1] < -0.6), d: !!(p.buttons[1]?.pressed || p.buttons[13]?.pressed || p.axes[1] > 0.6), s: !!p.buttons[9]?.pressed }, old = was[k] || {};
    if (mode === 'play') { if (now.j && !old.j) S.press(id, 'jump'); if (!now.j && old.j) S.release(id, 'jump'); if (now.d && !old.d) S.press(id, 'down'); if (!now.d && old.d) S.release(id, 'down'); if (now.s && !old.s) pause(true); }
    else if ((now.j && !old.j) || (now.s && !old.s)) { if (mode === 'pause') pause(false); else { const b = ui.querySelector('button'); if (b) b.click(); } } was[k] = now; }
}

/* ---------- go ---------- */
let visible = true; new IntersectionObserver((e) => { visible = e[0].isIntersecting; if (!visible) pause(true); }).observe(root);
document.addEventListener('visibilitychange', () => { if (document.hidden) { pause(true); if (snd.ctx) snd.ctx.suspend(); } else if (snd.ctx && snd.on) snd.ctx.resume(); });
addEventListener('blur', () => pause(true)); new ResizeObserver(size).observe(root);
root.tabIndex = -1; size(); demo(); menu(); requestAnimationFrame(frame);
if (location.hash === '#test') window.veilrun = { get S() { return S; }, get mode() { return mode; }, start, pause, clean() { fx.hud = false; fx.fade = 0; bar.style.display = 'none'; parts = []; }, setBot(m) { bot = new Bot(S, m); }, skip(s) { for (let i = 0; i < s * 120 && !S.over; i++) { if (bot) bot.think(); S.step(1 / 120); } S.ev.length = 0; }, set(k, v) { S[k] = v; }, draw: () => { const a = performance.now(); draw(S, T0, 0.016, fx); g.getImageData(0, 0, 1, 1); return performance.now() - a; } };
})();
