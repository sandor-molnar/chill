// Csend – generált zajok referencia-implementációja.
// Szándékosan függőség nélküli, mintánként futó kód, hogy 1:1 átírható legyen Dartra
// (vagy C++-ra, ha a flutter_soloud-hoz natív forrás kell).
// Minden generátor sztereó, a két csatorna külön véletlenforrást kap (dekorrelált = "tág" hangkép).

export const SR = 44100;

// ---------- Véletlen ----------
// mulberry32: gyors, determinisztikus, seedelhető. Minden indítás új seedet kap.
export class Rng {
  constructor(seed) { this.s = seed >>> 0; }
  next() { // [0,1)
    let t = (this.s += 0x6d2b79f5) >>> 0;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  }
  bi() { return this.next() * 2 - 1; } // [-1,1)
  gauss() { // Box–Muller
    const u = Math.max(this.next(), 1e-12), v = this.next();
    return Math.sqrt(-2 * Math.log(u)) * Math.cos(2 * Math.PI * v);
  }
}

// ---------- Szűrők ----------
// RBJ biquad (Audio EQ Cookbook). A paraméterek lassan változhatnak futás közben.
export class Biquad {
  constructor(type, freq, q = 0.707) { this.type = type; this.x1 = this.x2 = this.y1 = this.y2 = 0; this.set(freq, q); }
  set(freq, q = this.q) {
    this.freq = freq; this.q = q;
    const w = 2 * Math.PI * Math.min(freq, SR * 0.45) / SR, cw = Math.cos(w), sw = Math.sin(w), a = sw / (2 * q);
    let b0, b1, b2;
    if (this.type === 'lp') { b0 = (1 - cw) / 2; b1 = 1 - cw; b2 = b0; }
    else if (this.type === 'hp') { b0 = (1 + cw) / 2; b1 = -(1 + cw); b2 = b0; }
    else { b0 = a; b1 = 0; b2 = -a; } // 'bp' (konstans 0 dB csúcs)
    const a0 = 1 + a;
    this.b0 = b0 / a0; this.b1 = b1 / a0; this.b2 = b2 / a0; this.a1 = -2 * cw / a0; this.a2 = (1 - a) / a0;
  }
  tick(x) {
    const y = this.b0 * x + this.b1 * this.x1 + this.b2 * this.x2 - this.a1 * this.y1 - this.a2 * this.y2;
    this.x2 = this.x1; this.x1 = x; this.y2 = this.y1; this.y1 = y;
    return y;
  }
}

// ---------- Modulátor ----------
// Ornstein–Uhlenbeck folyamat: középérték felé húzó véletlen bolyongás (random walk).
// rate: mennyire gyorsan tér vissza (1/s), sigma: mennyit ugrál. Kimenet [0,1]-re vágva.
export class Wander {
  constructor(rng, mean, sigma, rate) { this.rng = rng; this.mean = mean; this.sigma = sigma; this.rate = rate; this.x = mean; }
  // dt másodpercben; nem kell mintánként hívni (pl. 64 mintánként elég)
  step(dt) {
    this.x += this.rate * (this.mean - this.x) * dt + this.sigma * Math.sqrt(dt) * this.rng.gauss();
    if (this.x < 0) this.x = -this.x * 0.5; if (this.x > 1) this.x = 1 - (this.x - 1) * 0.5;
    return this.x;
  }
}

// Egyszerű paraméter-simító, hogy a modulált értékek ne "lépcsőzzenek".
const smooth = (cur, target, coef) => cur + (target - cur) * coef;

// ---------- Alapzajok ----------
class PinkState { // Paul Kellet "refined" rózsaszín-zaj szűrője
  constructor() { this.b = new Float64Array(7); }
  tick(w) {
    const b = this.b;
    b[0] = 0.99886 * b[0] + w * 0.0555179; b[1] = 0.99332 * b[1] + w * 0.0750759;
    b[2] = 0.96900 * b[2] + w * 0.1538520; b[3] = 0.86650 * b[3] + w * 0.3104856;
    b[4] = 0.55000 * b[4] + w * 0.5329522; b[5] = -0.7616 * b[5] - w * 0.0168980;
    const p = b[0] + b[1] + b[2] + b[3] + b[4] + b[5] + b[6] + w * 0.5362;
    b[6] = w * 0.115926;
    return p * 0.11;
  }
}
class BrownState { // szivárgó integrátor (nem szalad el)
  constructor() { this.y = 0; }
  tick(w) { this.y = (this.y + 0.02 * w) / 1.02; return this.y * 3.5; }
}

// Szín: 0 = fehér, 0.5 = rózsaszín, 1 = barna, köztük equal-power átúsztatás.
export class ColoredNoise {
  constructor(seed, color = 0.5) {
    this.ch = [0, 1].map(i => ({ rng: new Rng(seed + i * 7919), pink: new PinkState(), brown: new BrownState() }));
    this.color = color;
  }
  render(L, R) {
    const c = this.color;
    const gw = c < 0.5 ? Math.cos(c * Math.PI) : 0;               // fehér súly
    const gp = c < 0.5 ? Math.sin(c * Math.PI) : Math.cos((c - 0.5) * Math.PI); // rózsaszín
    const gb = c > 0.5 ? Math.sin((c - 0.5) * Math.PI) : 0;       // barna
    for (let k = 0; k < 2; k++) {
      const s = this.ch[k], out = k ? R : L;
      for (let i = 0; i < out.length; i++) {
        const w = s.rng.bi();
        out[i] += 0.4 * w * gw + s.pink.tick(w) * gp + s.brown.tick(w) * gb;
      }
    }
  }
}

// ---------- Szél ----------
// Rózsaszín zaj sávszűrőn. Egy lassan vándorló "erősség" egyszerre mozgatja a hangerőt,
// a szűrő frekvenciáját és egy halk "süvítés" réteget. gusts: 0 = egyenletes, 1 = nagyon lökéses.
export class Wind {
  constructor(seed, gusts = 0.5) {
    const mr = new Rng(seed ^ 0xa5a5);
    this.strength = new Wander(mr, 0.45, 0.08 + gusts * 0.45, 0.25 + gusts * 0.4);
    this.sway = new Wander(mr, 0.5, 0.15, 0.3); // sztereó vándorlás
    this.ch = [0, 1].map(i => ({
      rng: new Rng(seed + i * 104729), pink: new PinkState(),
      body: new Biquad('bp', 400, 0.9), whistle: new Biquad('bp', 900, 9), lp: new Biquad('lp', 2800, 0.7),
    }));
    this.s = 0.45; this.p = 0.5; this.cnt = 0;
  }
  render(L, R) {
    const n = L.length;
    for (let i = 0; i < n; i++) {
      if (this.cnt-- <= 0) { // vezérlő-ráta: 64 mintánként
        this.cnt = 64;
        const st = this.strength.step(64 / SR), sw = this.sway.step(64 / SR);
        for (const c of this.ch) {
          c.body.set(180 + 1100 * st ** 1.6, 0.7 + st * 0.8);
          c.whistle.set(700 + 1300 * st, 9);
        }
        this._st = st; this._sw = sw;
      }
      this.s = smooth(this.s, this._st, 0.002); this.p = smooth(this.p, this._sw, 0.002);
      const gain = 0.25 + 0.95 * this.s * this.s, wh = Math.max(0, this.s - 0.55) * 0.9;
      const pan = [Math.cos(this.p * Math.PI / 2) * 1.2, Math.sin(this.p * Math.PI / 2) * 1.2];
      for (let k = 0; k < 2; k++) {
        const c = this.ch[k];
        const x = c.pink.tick(c.rng.bi()) * 4.4;
        const y = c.lp.tick(c.body.tick(x) * gain + c.whistle.tick(x) * wh);
        (k ? R : L)[i] += y * pan[k];
      }
    }
  }
}

// ---------- Ventilátor ----------
// Barna+rózsaszín alap tompítva, enyhe lapát-moduláció (lapátátmenet ~ 17 Hz), és nagyon halk motorzúgás.
export class Fan {
  constructor(seed, speed = 0.5) {
    this.ch = [0, 1].map(i => ({ rng: new Rng(seed + i * 31337), pink: new PinkState(), brown: new BrownState(), lp: new Biquad('lp', 900, 0.6), air: new Biquad('bp', 1600, 0.8) }));
    this.speed = speed; this.ph = 0; this.hum = 0;
    this.jit = new Wander(new Rng(seed ^ 0x51), 0.5, 0.05, 1.0); this.j = 0.5; this.cnt = 0;
  }
  render(L, R) {
    const blade = 12 + this.speed * 10;
    for (let i = 0; i < L.length; i++) {
      if (this.cnt-- <= 0) { this.cnt = 128; this._j = this.jit.step(128 / SR); }
      this.j = smooth(this.j, this._j, 0.001);
      const f = blade * (0.97 + 0.06 * this.j);
      this.ph += f / SR; if (this.ph >= 1) this.ph -= 1;
      this.hum += 100 / SR; if (this.hum >= 1) this.hum -= 1;
      const am = 1 + 0.06 * Math.sin(2 * Math.PI * this.ph);
      const motor = 0.004 * Math.sin(2 * Math.PI * this.hum) + 0.002 * Math.sin(4 * Math.PI * this.hum);
      for (let k = 0; k < 2; k++) {
        const c = this.ch[k], w = c.rng.bi();
        const base = c.lp.tick(c.brown.tick(w) * 0.8 + c.pink.tick(w) * 0.5);
        const air = c.air.tick(c.pink.tick(c.rng.bi())) * 0.35 * this.speed;
        (k ? R : L)[i] += (base + air) * am * 0.9 + motor;
      }
    }
  }
}

// ---------- Távoli eső (szőnyeg) ----------
// Szűrt rózsaszín zaj "suhogás" + sűrű, apró, véletlen cseppek (rövid, lecsengő zajlöketek).
// intensity: 0 = szemerkélés, 1 = zuhé. muffle: 0 = tiszta, 1 = ablakon át, tompa.
export class RainBed {
  constructor(seed, intensity = 0.6, muffle = 0.2) {
    this.intensity = intensity; this.muffle = muffle;
    this.mod = new Wander(new Rng(seed ^ 0x77), intensity, 0.06, 0.15); this.m = intensity; this.cnt = 0;
    this.ch = [0, 1].map(i => ({
      rng: new Rng(seed + i * 65537), pink: new PinkState(),
      hp: new Biquad('hp', 350, 0.7), lp: new Biquad('lp', 7000 - muffle * 5500, 0.7),
      drops: [], // aktív cseppek: {env, decay, bp}
    }));
  }
  render(L, R) {
    for (let i = 0; i < L.length; i++) {
      if (this.cnt-- <= 0) { this.cnt = 256; this._m = this.mod.step(256 / SR); }
      this.m = smooth(this.m, this._m, 0.0005);
      const rate = 150 + 1400 * this.m; // csepp / mp / csatorna
      for (let k = 0; k < 2; k++) {
        const c = this.ch[k];
        if (c.rng.next() < rate / SR && c.drops.length < 48) {
          const bp = new Biquad('bp', 1800 + c.rng.next() * 5200, 2.5 + c.rng.next() * 3);
          c.drops.push({ env: 0.15 + 0.85 * c.rng.next() ** 3, decay: Math.exp(-1 / (SR * (0.002 + 0.01 * c.rng.next()))), bp });
        }
        let d = 0;
        for (let j = c.drops.length - 1; j >= 0; j--) {
          const dr = c.drops[j];
          d += dr.bp.tick(c.rng.bi() * dr.env); dr.env *= dr.decay;
          if (dr.env < 1e-3) c.drops.splice(j, 1);
        }
        const hiss = c.hp.tick(c.pink.tick(c.rng.bi())) * (0.5 + 0.8 * this.m);
        (k ? R : L)[i] += c.lp.tick(hiss + d * 0.7);
      }
    }
  }
}

// ---------- Master: fő gain (felúsztatás / leúsztatás) + limiter ----------
export const smoothstep = t => (t <= 0 ? 0 : t >= 1 ? 1 : t * t * (3 - 2 * t));

// -0.9 alatt/fölött lágyan hajlik, ±1-et sosem lépi át (nincs recsegés)
export const softClip = x => { const a = Math.abs(x); if (a <= 0.9) return x; return Math.sign(x) * (0.9 + 0.1 * Math.tanh((a - 0.9) / 0.1)); };

export class Master {
  constructor() { this.env = 0; this.thr = 0.89; /* ~ -1 dBFS */ this.att = Math.exp(-1 / (SR * 0.001)); this.rel = Math.exp(-1 / (SR * 0.25)); }
  // fadeIn / fadeOut: [startSec, lenSec]; t0: a blokk első mintájának ideje
  process(L, R, t0, fadeIn, fadeOut) {
    for (let i = 0; i < L.length; i++) {
      const t = t0 + i / SR;
      let g = smoothstep((t - fadeIn[0]) / fadeIn[1]);
      if (fadeOut) g *= 1 - smoothstep((t - fadeOut[0]) / fadeOut[1]);
      let l = L[i] * g, r = R[i] * g;
      const pk = Math.max(Math.abs(l), Math.abs(r));
      this.env = pk > this.env ? this.att * this.env + (1 - this.att) * pk : this.rel * this.env + (1 - this.rel) * pk;
      const lg = this.env > this.thr ? this.thr / this.env : 1;
      l *= lg; r *= lg;
      L[i] = Math.max(-1, Math.min(1, l)); R[i] = Math.max(-1, Math.min(1, r)); // végső biztonsági vágás
    }
  }
}
