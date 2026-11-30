// Meghallgatható minták renderelése: node render.mjs [másodperc]
// Kimenet: out/*.wav (44.1 kHz, 16 bit, sztereó). Kiírja a csúcsot, az RMS-t és a valós idejű sebességet.
import { writeFileSync, mkdirSync } from 'node:fs';
import { SR, ColoredNoise, Wind, Fan, RainBed, Master } from './dsp.mjs';

const DUR = Number(process.argv[2] ?? 45);
const BLOCK = 512;
const seed = (Date.now() & 0x7fffffff); // minden futás új seed: nincs két egyforma éjszaka

const presets = {
  'feher-zaj':   () => [[new ColoredNoise(seed, 0.0), 0.8]],
  'rozsaszin-zaj': () => [[new ColoredNoise(seed, 0.5), 0.9]],
  'barna-zaj':   () => [[new ColoredNoise(seed, 1.0), 0.9]],
  'szel-lokeses': () => [[new Wind(seed, 0.8), 1.0]],
  'szel-egyenletes': () => [[new Wind(seed, 0.2), 1.0]],
  'ventilator':  () => [[new Fan(seed, 0.5), 1.0]],
  'eso-tavoli':  () => [[new RainBed(seed, 0.6, 0.2), 1.0]],
  'eso-ablakon-at': () => [[new RainBed(seed, 0.8, 0.85), 1.1]],
  'mix-vihar':   () => [[new RainBed(seed, 0.7, 0.3), 0.8], [new Wind(seed + 1, 0.6), 0.6], [new ColoredNoise(seed + 2, 1.0), 0.25]],
};

function wav(L, R) {
  const n = L.length, buf = Buffer.alloc(44 + n * 4);
  buf.write('RIFF', 0); buf.writeUInt32LE(36 + n * 4, 4); buf.write('WAVE', 8);
  buf.write('fmt ', 12); buf.writeUInt32LE(16, 16); buf.writeUInt16LE(1, 20); buf.writeUInt16LE(2, 22);
  buf.writeUInt32LE(SR, 24); buf.writeUInt32LE(SR * 4, 28); buf.writeUInt16LE(4, 32); buf.writeUInt16LE(16, 34);
  buf.write('data', 36); buf.writeUInt32LE(n * 4, 40);
  for (let i = 0; i < n; i++) {
    buf.writeInt16LE(Math.round(L[i] * 32767), 44 + i * 4);
    buf.writeInt16LE(Math.round(R[i] * 32767), 46 + i * 4);
  }
  return buf;
}

mkdirSync(new URL('./out/', import.meta.url), { recursive: true });
const total = DUR * SR;
for (const [name, make] of Object.entries(presets)) {
  const layers = make(), master = new Master();
  const L = new Float32Array(total), R = new Float32Array(total);
  const t0 = performance.now();
  for (let off = 0; off < total; off += BLOCK) {
    const len = Math.min(BLOCK, total - off);
    const l = new Float32Array(len), r = new Float32Array(len);
    for (const [gen, vol] of layers) {
      const tl = new Float32Array(len), tr = new Float32Array(len);
      gen.render(tl, tr);
      for (let i = 0; i < len; i++) { l[i] += tl[i] * vol; r[i] += tr[i] * vol; }
    }
    master.process(l, r, off / SR, [0, 1], [DUR - 5, 5]); // 1 mp felúszás, 5 mp leúszás a végén
    L.set(l, off); R.set(r, off);
  }
  const ms = performance.now() - t0;
  let pk = 0, sq = 0;
  for (let i = SR; i < total - 5 * SR; i++) { pk = Math.max(pk, Math.abs(L[i]), Math.abs(R[i])); sq += L[i] * L[i]; }
  const rms = Math.sqrt(sq / (total - 6 * SR));
  writeFileSync(new URL(`./out/${name}.wav`, import.meta.url), wav(L, R));
  console.log(`${name.padEnd(16)} csúcs ${(20 * Math.log10(pk)).toFixed(1)} dBFS  RMS ${(20 * Math.log10(rms)).toFixed(1)} dBFS  ${(DUR * 1000 / ms).toFixed(0)}x valós idő`);
}
