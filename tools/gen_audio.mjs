import fs from 'node:fs';
import path from 'node:path';

const ROOT = import.meta.dirname ? path.resolve(import.meta.dirname, '..') : process.cwd();
const SFX_DIR = path.join(ROOT, 'game', 'assets', 'audio', 'sfx');
const MUSIC_DIR = path.join(ROOT, 'game', 'assets', 'audio', 'music');

const SFX_SR = 44100;
const MUSIC_SR = 32000;
const LOOP_XFADE_SEC = 0.4;

// ---------------------------------------------------------------------------
// Deterministic PRNG (FNV-1a seed + Mulberry32)
// ---------------------------------------------------------------------------
function hashSeed(str) {
  let h = 2166136261 >>> 0;
  for (let i = 0; i < str.length; i++) {
    h ^= str.charCodeAt(i);
    h = Math.imul(h, 16777619);
  }
  return h >>> 0;
}

function createRng(seedStr) {
  let a = hashSeed(`ashline:${seedStr}`) || 1;
  const rand = () => {
    a |= 0;
    a = (a + 0x6d2b79f5) | 0;
    let t = Math.imul(a ^ (a >>> 15), 1 | a);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
  return {
    rand,
    range: (min, max) => min + (max - min) * rand(),
    signed: () => rand() * 2 - 1,
    gaussian: () => {
      const u1 = Math.max(1e-7, rand());
      const u2 = rand();
      return Math.sqrt(-2 * Math.log(u1)) * Math.cos(2 * Math.PI * u2);
    },
  };
}

// ---------------------------------------------------------------------------
// DSP Primitives
// ---------------------------------------------------------------------------
const TWO_PI = Math.PI * 2;

function clamp(x, lo, hi) {
  return x < lo ? lo : x > hi ? hi : x;
}

function tanhDrive(x, drive = 1) {
  if (drive <= 0) return x;
  const d = Math.tanh(drive);
  return Math.tanh(x * drive) / d;
}

function softLimit(x, threshold = 0.9) {
  const ax = Math.abs(x);
  if (ax <= threshold) return x;
  const excess = ax - threshold;
  const sign = x < 0 ? -1 : 1;
  return sign * (threshold + (1 - threshold) * Math.tanh(excess / (1 - threshold)));
}

// Cytomic TPT State Variable Filter (unconditionally stable under rapid sweeps)
function createSVF(sr) {
  let ic1eq = 0;
  let ic2eq = 0;
  return {
    process(x, mode, cutoff, q = 0.707) {
      const fc = clamp(cutoff, 15, sr * 0.45);
      const g = Math.tan(Math.PI * (fc / sr));
      const k = 1 / Math.max(0.15, q);
      const a1 = 1 / (1 + g * (g + k));
      const a2 = g * a1;
      const a3 = g * a2;
      const v3 = x - ic2eq;
      const v1 = a1 * ic1eq + a2 * v3;
      const v2 = ic2eq + a2 * ic1eq + a3 * v3;
      ic1eq = 2 * v1 - ic1eq;
      ic2eq = 2 * v2 - ic2eq;
      if (mode === 'lp') return v2;
      if (mode === 'bp') return v1;
      if (mode === 'hp') return x - k * v1 - v2;
      if (mode === 'notch') return x - k * v1;
      return v2;
    },
    reset() {
      ic1eq = 0;
      ic2eq = 0;
    },
  };
}

// Pink-ish noise generator using Paul Kellet's 7-pole approximation
function createPinkNoise(rng) {
  let b0 = 0, b1 = 0, b2 = 0, b3 = 0, b4 = 0, b5 = 0, b6 = 0;
  return () => {
    const white = rng.signed();
    b0 = 0.99886 * b0 + white * 0.0555179;
    b1 = 0.99332 * b1 + white * 0.0750759;
    b2 = 0.96900 * b2 + white * 0.1538520;
    b3 = 0.86650 * b3 + white * 0.3104856;
    b4 = 0.55000 * b4 + white * 0.5329522;
    b5 = -0.7616 * b5 - white * 0.0168980;
    const out = (b0 + b1 + b2 + b3 + b4 + b5 + b6 + white * 0.5362) * 0.11;
    b6 = white * 0.115926;
    return out;
  };
}

// Short multi-tap early reflections + damped tail for cohesive tactical space
function applyShortRoom(buf, sr, mix = 0.18, decay = 0.55) {
  const tapsMs = [7.3, 13.7, 21.1, 31.9, 44.3, 61.7];
  const gains = [0.48, 0.38, 0.30, 0.22, 0.16, 0.10];
  const out = new Float64Array(buf.length);
  const lp = createSVF(sr);
  for (let i = 0; i < buf.length; i++) {
    let wet = 0;
    for (let t = 0; t < tapsMs.length; t++) {
      const idx = i - Math.round((tapsMs[t] * 0.001) * sr);
      if (idx >= 0) {
        wet += buf[idx] * gains[t] * decay;
      }
    }
    wet = lp.process(wet, 'lp', 3400, 0.65);
    out[i] = buf[i] * (1 - mix * 0.5) + wet * mix;
  }
  return out;
}

function applyEdgeFade(buf, sr, fadeInMs = 0.4, fadeOutMs = 12) {
  const inN = Math.min(buf.length, Math.round((fadeInMs * 0.001) * sr));
  const outN = Math.min(buf.length, Math.round((fadeOutMs * 0.001) * sr));
  for (let i = 0; i < inN; i++) {
    const g = 0.5 * (1 - Math.cos(Math.PI * i / Math.max(1, inN)));
    buf[i] *= g;
  }
  for (let i = 0; i < outN; i++) {
    const idx = buf.length - 1 - i;
    const g = 0.5 * (1 - Math.cos(Math.PI * i / Math.max(1, outN)));
    buf[idx] *= g;
  }
  return buf;
}

function removeDC(buf) {
  let mean = 0;
  for (let i = 0; i < buf.length; i++) mean += buf[i];
  mean /= Math.max(1, buf.length);
  for (let i = 0; i < buf.length; i++) buf[i] -= mean;
  return buf;
}

function normalizePeak(channels, targetPeak = 0.85) {
  let maxAbs = 0;
  for (const ch of channels) {
    for (let i = 0; i < ch.length; i++) {
      const a = Math.abs(ch[i]);
      if (a > maxAbs) maxAbs = a;
    }
  }
  if (maxAbs > 1e-9) {
    const scale = targetPeak / maxAbs;
    for (const ch of channels) {
      for (let i = 0; i < ch.length; i++) {
        ch[i] *= scale;
      }
    }
  }
  return channels;
}

// ---------------------------------------------------------------------------
// WAV Writer (16-bit Signed PCM)
// ---------------------------------------------------------------------------
function writeWav(filePath, channels, sampleRate) {
  const numChannels = channels.length;
  const numSamples = channels[0].length;
  const bitsPerSample = 16;
  const blockAlign = numChannels * (bitsPerSample / 8);
  const byteRate = sampleRate * blockAlign;
  const dataSize = numSamples * blockAlign;
  const buf = Buffer.alloc(44 + dataSize);

  buf.write('RIFF', 0);
  buf.writeUInt32LE(36 + dataSize, 4);
  buf.write('WAVE', 8);
  buf.write('fmt ', 12);
  buf.writeUInt32LE(16, 16); // PCM chunk size
  buf.writeUInt16LE(1, 20); // PCM format
  buf.writeUInt16LE(numChannels, 22);
  buf.writeUInt32LE(sampleRate, 24);
  buf.writeUInt32LE(byteRate, 28);
  buf.writeUInt16LE(blockAlign, 32);
  buf.writeUInt16LE(bitsPerSample, 34);
  buf.write('data', 36);
  buf.writeUInt32LE(dataSize, 40);

  let offset = 44;
  for (let i = 0; i < numSamples; i++) {
    for (let c = 0; c < numChannels; c++) {
      const s = clamp(channels[c][i], -1, 1);
      const pcm = Math.round(s * 32767);
      buf.writeInt16LE(clamp(pcm, -32768, 32767), offset);
      offset += 2;
    }
  }

  fs.mkdirSync(path.dirname(filePath), { recursive: true });
  fs.writeFileSync(filePath, buf);
}

// ---------------------------------------------------------------------------
// Seamless Stereo Loop Cross-fader (0.4s tail -> start)
// ---------------------------------------------------------------------------
function makeSeamlessLoop(genFn, durationSec, sr, targetPeak = 0.80) {
  const loopSamples = Math.round(durationSec * sr);
  const xfadeSamples = Math.round(LOOP_XFADE_SEC * sr);
  const totalSamples = loopSamples + xfadeSamples;

  const rawL = new Float64Array(totalSamples);
  const rawR = new Float64Array(totalSamples);
  genFn(rawL, rawR, sr, durationSec, totalSamples);

  removeDC(rawL);
  removeDC(rawR);

  const outL = new Float64Array(loopSamples);
  const outR = new Float64Array(loopSamples);

  for (let i = 0; i < loopSamples; i++) {
    if (i < xfadeSamples) {
      const w = 0.5 * (1 - Math.cos(Math.PI * i / xfadeSamples));
      outL[i] = rawL[loopSamples + i] * (1 - w) + rawL[i] * w;
      outR[i] = rawR[loopSamples + i] * (1 - w) + rawR[i] * w;
    } else {
      outL[i] = rawL[i];
      outR[i] = rawR[i];
    }
  }

  normalizePeak([outL, outR], targetPeak);
  return [outL, outR];
}

// Quantize frequency to an exact integer number of cycles in loopDur
function loopFreq(hz, loopDur) {
  const cycles = Math.max(1, Math.round(hz * loopDur));
  return cycles / loopDur;
}

// ---------------------------------------------------------------------------
// Synthesis Helpers
// ---------------------------------------------------------------------------
function renderMono(durationSec, fn, { fadeInMs = 0.4, fadeOutMs = 12, roomMix = 0, roomDecay = 0.5, peak = 0.85 } = {}) {
  const sr = SFX_SR;
  const n = Math.round(durationSec * sr);
  let buf = new Float64Array(n);
  fn(buf, sr, n);
  if (roomMix > 0) {
    buf = applyShortRoom(buf, sr, roomMix, roomDecay);
  }
  removeDC(buf);
  applyEdgeFade(buf, sr, fadeInMs, fadeOutMs);
  normalizePeak([buf], peak);
  return [buf];
}

// Modal metallic resonance helper
function modalSum(t, modes, baseDecay = 0.04) {
  let s = 0;
  for (let m = 0; m < modes.length; m++) {
    const [freq, amp, decScale = 1, phase = 0] = modes[m];
    const env = Math.exp(-t / (baseDecay * decScale));
    s += Math.sin(TWO_PI * freq * t + phase) * amp * env;
  }
  return s;
}

// ---------------------------------------------------------------------------
// 1-5: Weapon Fire SFX
// ---------------------------------------------------------------------------
function genFireRifle(rng) {
  return renderMono(0.18, (buf, sr, n) => {
    const lp = createSVF(sr);
    const bp = createSVF(sr);
    let bodyPhase = 0;
    let crackPhase = 0;

    for (let i = 0; i < n; i++) {
      const t = i / sr;
      // Punchy transient crack
      const crackFreq = 260 + 2400 * Math.exp(-t / 0.0035);
      crackPhase += TWO_PI * crackFreq / sr;
      const crack = Math.sin(crackPhase) * Math.exp(-t / 0.005) * 0.9;

      // Low body punch
      const bodyFreq = 58 + 135 * Math.exp(-t / 0.012);
      bodyPhase += TWO_PI * bodyFreq / sr;
      const body = Math.sin(bodyPhase) * Math.exp(-t / 0.026) * 0.95;

      // Filtered muzzle blast noise
      const w = rng.signed();
      const blastCutoff = 450 + 5800 * Math.exp(-t / 0.028);
      const blast = lp.process(w, 'lp', blastCutoff, 0.8) * Math.exp(-t / 0.036) * 1.1;
      const snap = bp.process(w, 'bp', 3100, 1.3) * Math.exp(-t / 0.011) * 1.2;

      // Short metallic receiver tail
      const tail = modalSum(t, [
        [1380, 0.14, 1.0, 0.2],
        [2640, 0.09, 0.7, 1.1],
        [4120, 0.06, 0.5, 2.0],
      ], 0.042);

      const raw = crack + body + blast + snap + tail;
      buf[i] = softLimit(tanhDrive(raw, 2.2), 0.92);
    }
  }, { fadeInMs: 0.2, fadeOutMs: 18, roomMix: 0.18, roomDecay: 0.5 });
}

function genFireSmg(rng) {
  return renderMono(0.11, (buf, sr, n) => {
    const lp = createSVF(sr);
    const bp = createSVF(sr);
    let bodyPhase = 0;
    let snapPhase = 0;

    for (let i = 0; i < n; i++) {
      const t = i / sr;
      const snapFreq = 320 + 3000 * Math.exp(-t / 0.0025);
      snapPhase += TWO_PI * snapFreq / sr;
      const snapTone = Math.sin(snapPhase) * Math.exp(-t / 0.004) * 0.85;

      const bodyFreq = 92 + 165 * Math.exp(-t / 0.008);
      bodyPhase += TWO_PI * bodyFreq / sr;
      const body = Math.sin(bodyPhase) * Math.exp(-t / 0.016) * 0.85;

      const w = rng.signed();
      const blast = lp.process(w, 'lp', 650 + 4200 * Math.exp(-t / 0.018), 0.9) * Math.exp(-t / 0.022) * 1.0;
      const crisp = bp.process(w, 'bp', 2800, 1.4) * Math.exp(-t / 0.009) * 1.3;

      // Tight mechanical bolt click around 18ms
      const dt = Math.max(0, t - 0.018);
      const bolt = t >= 0.018 ? modalSum(dt, [[2450, 0.15, 0.5], [4100, 0.1, 0.4]], 0.012) : 0;

      buf[i] = softLimit(tanhDrive(snapTone + body + blast + crisp + bolt, 2.0), 0.92);
    }
  }, { fadeInMs: 0.2, fadeOutMs: 14, roomMix: 0.12, roomDecay: 0.4 });
}

function genFireShotgun(rng) {
  return renderMono(0.32, (buf, sr, n) => {
    const lp = createSVF(sr);
    const hp = createSVF(sr);
    const mid = createSVF(sr);
    let subPhase = 0;
    let crackPhase = 0;

    for (let i = 0; i < n; i++) {
      const t = i / sr;
      const crackFreq = 220 + 2600 * Math.exp(-t / 0.004);
      crackPhase += TWO_PI * crackFreq / sr;
      const crack = Math.sin(crackPhase) * Math.exp(-t / 0.007) * 0.8;

      const subFreq = 38 + 125 * Math.exp(-t / 0.028);
      subPhase += TWO_PI * subFreq / sr;
      const boom = Math.sin(subPhase) * Math.exp(-t / 0.085) * 1.15;

      const w = rng.signed();
      const wideCutoff = 320 + 6800 * Math.exp(-t / 0.055);
      const blast = lp.process(w, 'lp', wideCutoff, 0.7) * Math.exp(-t / 0.075) * 1.35;
      const punch = mid.process(w, 'bp', 1100, 1.0) * Math.exp(-t / 0.032) * 1.1;
      const air = hp.process(w, 'hp', 2800, 0.7) * Math.exp(-t / 0.022) * 0.8;

      buf[i] = softLimit(tanhDrive(crack + boom + blast + punch + air, 2.6), 0.94);
    }
  }, { fadeInMs: 0.2, fadeOutMs: 28, roomMix: 0.25, roomDecay: 0.65 });
}

function genFireSniper(rng) {
  return renderMono(0.45, (buf, sr, n) => {
    const lp = createSVF(sr);
    const hp = createSVF(sr);
    const res = createSVF(sr);
    let whipPhase = 0;
    let subPhase = 0;

    for (let i = 0; i < n; i++) {
      const t = i / sr;
      // Supersonic whip crack
      const whipFreq = 320 + 4600 * Math.exp(-t / 0.0028);
      whipPhase += TWO_PI * whipFreq / sr;
      const whip = Math.sin(whipPhase) * Math.exp(-t / 0.0055) * 1.05;

      // Deep punch
      const subFreq = 42 + 190 * Math.exp(-t / 0.022);
      subPhase += TWO_PI * subFreq / sr;
      const punch = Math.sin(subPhase) * Math.exp(-t / 0.068) * 1.0;

      // High-velocity crack + rolling tail
      const w = rng.signed();
      const airCrack = hp.process(w, 'hp', 2400, 0.75) * Math.exp(-t / 0.012) * 1.4;
      const tailCut = 180 + 4400 * Math.exp(-t / 0.09);
      const tail = lp.process(w, 'lp', tailCut, 0.85) * Math.exp(-t / 0.14) * 1.05;
      const deepRes = res.process(w, 'bp', 95, 1.8) * Math.exp(-t / 0.16) * 0.85;

      buf[i] = softLimit(tanhDrive(whip + punch + airCrack + tail + deepRes, 2.5), 0.94);
    }
  }, { fadeInMs: 0.15, fadeOutMs: 45, roomMix: 0.30, roomDecay: 0.75 });
}

function genFireLmg(rng) {
  return renderMono(0.20, (buf, sr, n) => {
    const lp = createSVF(sr);
    const bark = createSVF(sr);
    let bodyPhase = 0;
    let mechPhase = 0;

    for (let i = 0; i < n; i++) {
      const t = i / sr;
      const bodyFreq = 50 + 120 * Math.exp(-t / 0.015);
      bodyPhase += TWO_PI * bodyFreq / sr;
      const thump = Math.sin(bodyPhase) * Math.exp(-t / 0.032) * 1.1;

      const mechFreq = 210 + 1200 * Math.exp(-t / 0.004);
      mechPhase += TWO_PI * mechFreq / sr;
      const mech = Math.sin(mechPhase) * Math.exp(-t / 0.007) * 0.75;

      const w = rng.signed();
      const blast = lp.process(w, 'lp', 420 + 4000 * Math.exp(-t / 0.035), 0.85) * Math.exp(-t / 0.042) * 1.0;
      const barkMid = bark.process(w, 'bp', 1350, 1.35) * Math.exp(-t / 0.025) * 1.4;

      // Heavy mechanical follower clack at 26ms
      const dt = Math.max(0, t - 0.026);
      const follower = t >= 0.026 ? modalSum(dt, [[1120, 0.22, 0.7], [2180, 0.14, 0.5]], 0.02) : 0;

      buf[i] = softLimit(tanhDrive(thump + mech + blast + barkMid + follower, 3.0), 0.92);
    }
  }, { fadeInMs: 0.2, fadeOutMs: 20, roomMix: 0.18, roomDecay: 0.52 });
}

// ---------------------------------------------------------------------------
// 6-8: Reloads & Empty Click
// ---------------------------------------------------------------------------
function genReloadStart(rng) {
  return renderMono(0.22, (buf, sr, n) => {
    const bp = createSVF(sr);
    const scrape = createSVF(sr);
    for (let i = 0; i < n; i++) {
      const t = i / sr;
      const w = rng.signed();

      // 0.00s: Mag release thumb button click
      const latch = modalSum(t, [
        [2750, 0.45, 0.35],
        [4350, 0.35, 0.25],
        [6100, 0.20, 0.20],
      ], 0.025) + bp.process(w, 'bp', 3400, 1.5) * Math.exp(-t / 0.004) * 0.7;

      // 0.04s - 0.18s: Magazine sliding out of steel well
      let slide = 0;
      if (t >= 0.038 && t <= 0.185) {
        const st = t - 0.038;
        const env = Math.sin(Math.PI * st / 0.147) * (0.7 + 0.3 * Math.sin(TWO_PI * 48 * st));
        const fc = 1500 + 1100 * (st / 0.147);
        slide = scrape.process(w, 'bp', fc, 2.2) * env * 0.45;
      }

      // 0.145s: Small bottom-edge mag lip clink
      const dt2 = t - 0.145;
      const clink = dt2 >= 0 ? modalSum(dt2, [[1650, 0.28, 0.7], [3120, 0.18, 0.5], [190, 0.22, 0.4]], 0.022) : 0;

      buf[i] = softLimit(latch + slide + clink, 0.9);
    }
  }, { fadeInMs: 0.5, fadeOutMs: 14, roomMix: 0.14, roomDecay: 0.4 });
}

function genReloadEnd(rng) {
  return renderMono(0.25, (buf, sr, n) => {
    const bp = createSVF(sr);
    const hp = createSVF(sr);
    for (let i = 0; i < n; i++) {
      const t = i / sr;
      const w = rng.signed();

      // 0.00s: Pull bolt back (steel slide + spring catch)
      let pull = 0;
      if (t < 0.09) {
        const env = Math.exp(-t / 0.035);
        pull = bp.process(w, 'bp', 2100 + t * 8000, 2.0) * env * 0.42
          + modalSum(t, [[1920, 0.22, 0.5], [3580, 0.16, 0.4]], 0.022);
      }

      // 0.105s: Crisp bolt rack slam forward
      const dt = t - 0.105;
      let slam = 0;
      if (dt >= 0) {
        const mechKnock = Math.sin(TWO_PI * (155 + 220 * Math.exp(-dt / 0.005)) * dt) * Math.exp(-dt / 0.014) * 0.65;
        const steelClack = modalSum(dt, [
          [1240, 0.40, 1.0, 0.1],
          [2460, 0.35, 0.75, 0.7],
          [4080, 0.25, 0.55, 1.3],
          [5650, 0.14, 0.35, 0.4],
        ], 0.032);
        const transient = hp.process(w, 'hp', 2200, 0.8) * Math.exp(-dt / 0.006) * 0.7;
        slam = mechKnock + steelClack + transient;
      }

      buf[i] = softLimit(tanhDrive(pull + slam, 1.4), 0.92);
    }
  }, { fadeInMs: 0.5, fadeOutMs: 16, roomMix: 0.15, roomDecay: 0.42 });
}

function genEmptyClick(rng) {
  return renderMono(0.08, (buf, sr, n) => {
    const bp = createSVF(sr);
    for (let i = 0; i < n; i++) {
      const t = i / sr;
      const w = rng.signed();
      const pin = modalSum(t, [
        [3150, 0.55, 0.55],
        [4820, 0.42, 0.40],
        [6900, 0.25, 0.28],
      ], 0.014);
      const housing = Math.sin(TWO_PI * 240 * t) * Math.exp(-t / 0.005) * 0.35;
      const snap = bp.process(w, 'bp', 3800, 1.6) * Math.exp(-t / 0.003) * 0.65;
      buf[i] = softLimit(pin + housing + snap, 0.9);
    }
  }, { fadeInMs: 0.2, fadeOutMs: 10, roomMix: 0.04, roomDecay: 0.2 });
}

// ---------------------------------------------------------------------------
// 9-14: Footsteps (Concrete, Dirt, Metal x2)
// ---------------------------------------------------------------------------
function genFootstepConcrete(rng, pitchMul = 1.0) {
  return renderMono(0.10, (buf, sr, n) => {
    const bp = createSVF(sr);
    const hp = createSVF(sr);
    let phase = 0;
    for (let i = 0; i < n; i++) {
      const t = i / sr;
      const w = rng.signed();

      // Main heel tap
      const f = (62 + 88 * Math.exp(-t / 0.007)) * pitchMul;
      phase += TWO_PI * f / sr;
      const thud = Math.sin(phase) * Math.exp(-t / 0.016) * 0.85;
      const slap = bp.process(w, 'bp', 1450 * pitchMul, 1.2) * Math.exp(-t / 0.011) * 0.9;
      const grit = hp.process(w, 'hp', 3100, 0.8) * Math.exp(-t / 0.008) * 0.4;

      // Subtle toe tap 24ms later
      const dt = t - 0.024;
      const toe = dt >= 0 ? (Math.sin(TWO_PI * 115 * pitchMul * dt) * Math.exp(-dt / 0.010) * 0.28
        + bp.process(w, 'bp', 1900 * pitchMul, 1.4) * Math.exp(-dt / 0.007) * 0.25) : 0;

      buf[i] = softLimit(thud + slap + grit + toe, 0.9);
    }
  }, { fadeInMs: 0.5, fadeOutMs: 12, roomMix: 0.14, roomDecay: 0.35 });
}

function genFootstepDirt(rng, variant = 0) {
  const numGrains = 16;
  const grains = [];
  for (let g = 0; g < numGrains; g++) {
    grains.push({
      t0: 0.004 + rng.range(0, 0.072),
      freq: rng.range(1800, 5200) * (variant ? 1.07 : 0.95),
      amp: rng.range(0.15, 0.55) * (1 - g / (numGrains * 1.4)),
      dec: rng.range(0.0025, 0.0065),
    });
  }

  return renderMono(0.12, (buf, sr, n) => {
    const lp = createSVF(sr);
    const bp = createSVF(sr);
    let phase = 0;
    for (let i = 0; i < n; i++) {
      const t = i / sr;
      const w = rng.signed();

      // Muted earthy thump
      const f = (48 + 58 * Math.exp(-t / 0.010)) * (variant ? 1.08 : 1.0);
      phase += TWO_PI * f / sr;
      const thump = Math.sin(phase) * Math.exp(-t / 0.022) * 0.65;
      const brush = lp.process(w, 'lp', 1800, 0.7) * Math.exp(-t / 0.032) * 0.45;

      // Gravel pebble crackles
      let grainEnv = 0;
      let grainFc = 3000;
      for (let g = 0; g < grains.length; g++) {
        const dt = t - grains[g].t0;
        if (dt >= 0 && dt < 0.025) {
          const e = Math.exp(-dt / grains[g].dec) * grains[g].amp;
          if (e > grainEnv) grainFc = grains[g].freq;
          grainEnv += e;
        }
      }
      const crunch = bp.process(w, 'bp', grainFc, 1.5) * grainEnv * 1.25;

      buf[i] = softLimit(thump + brush + crunch, 0.9);
    }
  }, { fadeInMs: 1.0, fadeOutMs: 16, roomMix: 0.08, roomDecay: 0.3 });
}

function genFootstepMetal(rng, variant = 0) {
  const shift = variant ? 1.075 : 1.0;
  return renderMono(0.14, (buf, sr, n) => {
    const bp = createSVF(sr);
    let phase = 0;
    for (let i = 0; i < n; i++) {
      const t = i / sr;
      const w = rng.signed();

      const f = (78 + 95 * Math.exp(-t / 0.007)) * shift;
      phase += TWO_PI * f / sr;
      const thud = Math.sin(phase) * Math.exp(-t / 0.018) * 0.6;
      const tap = bp.process(w, 'bp', 2200 * shift, 1.4) * Math.exp(-t / 0.008) * 0.65;

      // Steel grate modal ring
      const ring = modalSum(t, [
        [418 * shift, 0.34, 1.3, 0.1],
        [716 * shift, 0.28, 1.0, 0.8],
        [1184 * shift, 0.24, 0.75, 1.5],
        [1890 * shift, 0.16, 0.50, 0.3],
        [2740 * shift, 0.10, 0.35, 1.9],
      ], 0.048);

      // Subtle grate rattle 22ms later
      const dt = t - 0.022;
      const rattle = dt >= 0 ? modalSum(dt, [[940 * shift, 0.12, 0.4], [1740 * shift, 0.09, 0.3]], 0.02) : 0;

      buf[i] = softLimit(thud + tap + ring + rattle, 0.92);
    }
  }, { fadeInMs: 0.4, fadeOutMs: 18, roomMix: 0.18, roomDecay: 0.45 });
}

// ---------------------------------------------------------------------------
// 15-18: Impacts, Death, Pickup
// ---------------------------------------------------------------------------
function genHitFlesh(rng) {
  return renderMono(0.12, (buf, sr, n) => {
    const lp = createSVF(sr);
    const bp = createSVF(sr);
    let phase = 0;
    for (let i = 0; i < n; i++) {
      const t = i / sr;
      const w = rng.signed();

      const f = 46 + 135 * Math.exp(-t / 0.011);
      phase += TWO_PI * f / sr;
      const thud = Math.sin(phase) * Math.exp(-t / 0.028) * 1.1;

      const meat = lp.process(w, 'lp', 280 + 750 * Math.exp(-t / 0.018), 0.8) * Math.exp(-t / 0.026) * 0.85;
      const cloth = bp.process(w, 'bp', 1200, 1.1) * Math.exp(-t / 0.008) * 0.45;

      buf[i] = softLimit(tanhDrive(thud + meat + cloth, 1.8), 0.9);
    }
  }, { fadeInMs: 0.3, fadeOutMs: 15, roomMix: 0.08, roomDecay: 0.3 });
}

function genHitWall(rng) {
  return renderMono(0.12, (buf, sr, n) => {
    const bp = createSVF(sr);
    const hp = createSVF(sr);
    let pingPhase = 0;
    for (let i = 0; i < n; i++) {
      const t = i / sr;
      const w = rng.signed();

      // Ricochet ping chirp
      const pingFreq = 1350 + 2250 * Math.exp(-t / 0.018);
      pingPhase += TWO_PI * pingFreq / sr;
      const ping = Math.sin(pingPhase) * Math.exp(-t / 0.026) * 0.65;

      // Stone impact crack + debris chips
      const crack = bp.process(w, 'bp', 3100, 1.4) * Math.exp(-t / 0.007) * 0.95;
      const chips = hp.process(w, 'hp', 3800, 0.9) * Math.exp(-t / 0.028) * 0.35 * (0.6 + 0.4 * Math.sin(TWO_PI * 95 * t));

      buf[i] = softLimit(ping + crack + chips, 0.9);
    }
  }, { fadeInMs: 0.2, fadeOutMs: 14, roomMix: 0.16, roomDecay: 0.45 });
}

function genDeath(rng) {
  return renderMono(0.45, (buf, sr, n) => {
    const lp = createSVF(sr);
    const breath = createSVF(sr);
    const rattle = createSVF(sr);
    let p1 = 0, p2 = 0;
    for (let i = 0; i < n; i++) {
      const t = i / sr;
      const w = rng.signed();

      // Initial heavy body drop
      const f1 = 36 + 85 * Math.exp(-t / 0.024);
      p1 += TWO_PI * f1 / sr;
      const drop1 = Math.sin(p1) * Math.exp(-t / 0.075) * 0.95;

      // Secondary torso/plate hit at 145ms
      const dt2 = t - 0.145;
      let drop2 = 0;
      if (dt2 >= 0) {
        const f2 = 34 + 62 * Math.exp(-dt2 / 0.020);
        p2 += TWO_PI * f2 / sr;
        drop2 = Math.sin(p2) * Math.exp(-dt2 / 0.065) * 0.7;
      }

      const ground = lp.process(w, 'lp', 150 + 480 * Math.exp(-t / 0.07), 0.8) * Math.exp(-t / 0.12) * 0.85;

      // Exhale / breath drop
      const exEnv = t > 0.04 ? Math.sin(Math.min(1, (t - 0.04) / 0.06) * Math.PI * 0.5) * Math.exp(-(t - 0.04) / 0.14) : 0;
      const exhale = breath.process(w, 'bp', 440 - 200 * (t / 0.45), 1.6) * exEnv * 0.45;

      // Gear / sling rattle clinks
      let gear = 0;
      const clinks = [0.06, 0.115, 0.165, 0.23, 0.30];
      for (let c = 0; c < clinks.length; c++) {
        const dtc = t - clinks[c];
        if (dtc >= 0) {
          gear += modalSum(dtc, [[1420 + c * 180, 0.12, 0.45], [2780 + c * 220, 0.08, 0.3]], 0.025);
        }
      }
      gear += rattle.process(w, 'bp', 2300, 1.5) * (t > 0.05 ? Math.exp(-(t - 0.05) / 0.10) * 0.25 : 0);

      buf[i] = softLimit(tanhDrive(drop1 + drop2 + ground + exhale + gear, 1.6), 0.92);
    }
  }, { fadeInMs: 1.0, fadeOutMs: 35, roomMix: 0.20, roomDecay: 0.55 });
}

function genPickup(rng) {
  return renderMono(0.18, (buf, sr, n) => {
    const bp = createSVF(sr);
    for (let i = 0; i < n; i++) {
      const t = i / sr;
      const w = rng.signed();

      // Mechanical pouch/ammo latch at 0ms
      const latch = bp.process(w, 'bp', 2600, 1.6) * Math.exp(-t / 0.005) * 0.45
        + Math.sin(TWO_PI * 240 * t) * Math.exp(-t / 0.008) * 0.35;

      // Crisp two-tone tactical chime (A5 -> E6)
      let tone1 = 0;
      if (t >= 0.010) {
        const dt1 = t - 0.010;
        const env1 = (1 - Math.exp(-dt1 / 0.002)) * Math.exp(-dt1 / 0.045);
        tone1 = (Math.sin(TWO_PI * 880 * dt1) * 0.6 + Math.sin(TWO_PI * 1760 * dt1) * 0.2) * env1;
      }

      let tone2 = 0;
      if (t >= 0.068) {
        const dt2 = t - 0.068;
        const env2 = (1 - Math.exp(-dt2 / 0.002)) * Math.exp(-dt2 / 0.055);
        tone2 = (Math.sin(TWO_PI * 1318.51 * dt2) * 0.65 + Math.sin(TWO_PI * 2637.02 * dt2) * 0.18) * env2;
      }

      buf[i] = softLimit(latch + tone1 + tone2, 0.9);
    }
  }, { fadeInMs: 0.4, fadeOutMs: 18, roomMix: 0.10, roomDecay: 0.35 });
}

// ---------------------------------------------------------------------------
// 19-22: Abilities, Door, Zone Warning
// ---------------------------------------------------------------------------
function genAbilityActivate(rng) {
  return renderMono(0.35, (buf, sr, n) => {
    const bp = createSVF(sr);
    let p1 = 0, p2 = 0, pMod = 0;
    for (let i = 0; i < n; i++) {
      const t = i / sr;
      const w = rng.signed();
      const prog = t / 0.35;

      // Rising tactical harmonic sweep
      const f1 = 220 + 440 * Math.pow(prog, 0.85);
      p1 += TWO_PI * f1 / sr;
      p2 += TWO_PI * (f1 * 1.5) / sr;
      pMod += TWO_PI * 36 / sr;

      const env = Math.sin(Math.min(1, t / 0.04) * Math.PI * 0.5) * Math.exp(-Math.max(0, t - 0.08) / 0.12);
      const pulse = 0.85 + 0.15 * Math.sin(pMod);
      const synth = (Math.sin(p1) * 0.6 + Math.sin(p2) * 0.32 + Math.sin(p1 * 2) * 0.15) * env * pulse;

      // Opening filtered air sweep
      const air = bp.process(w, 'bp', 450 + 3400 * prog, 2.2) * env * 0.38;

      // Crisp lock-in ping at 0.16s
      const dtp = t - 0.16;
      const lock = dtp >= 0 ? Math.sin(TWO_PI * 1320 * dtp) * (1 - Math.exp(-dtp / 0.002)) * Math.exp(-dtp / 0.065) * 0.42 : 0;

      buf[i] = softLimit(synth + air + lock, 0.9);
    }
  }, { fadeInMs: 2.0, fadeOutMs: 28, roomMix: 0.16, roomDecay: 0.45 });
}

function genAbilityEnd(rng) {
  return renderMono(0.25, (buf, sr, n) => {
    const lp = createSVF(sr);
    let p1 = 0, p2 = 0;
    for (let i = 0; i < n; i++) {
      const t = i / sr;
      const w = rng.signed();
      const prog = t / 0.25;

      const f1 = 620 * Math.pow(0.28, prog);
      p1 += TWO_PI * f1 / sr;
      p2 += TWO_PI * (f1 * 2) / sr;

      const env = (1 - Math.exp(-t / 0.008)) * Math.exp(-t / 0.095);
      const rawTone = (Math.sin(p1) * 0.65 + Math.sin(p2) * 0.25) * env;
      const tone = lp.process(rawTone + w * env * 0.08, 'lp', 2800 * (1 - prog * 0.85), 0.9);

      // Soft power-down relay click at 0.18s
      const dtc = t - 0.18;
      const relay = dtc >= 0 ? modalSum(dtc, [[1480, 0.14, 0.35], [2600, 0.09, 0.25]], 0.015) : 0;

      buf[i] = softLimit(tone + relay, 0.9);
    }
  }, { fadeInMs: 2.0, fadeOutMs: 24, roomMix: 0.10, roomDecay: 0.35 });
}

function genDoor(rng) {
  return renderMono(0.35, (buf, sr, n) => {
    const hp = createSVF(sr);
    const lp = createSVF(sr);
    const rail = createSVF(sr);
    let p1 = 0, p2 = 0;
    for (let i = 0; i < n; i++) {
      const t = i / sr;
      const w = rng.signed();

      // 0.00s: Pneumatic seal hiss + latch clunk
      const hiss = hp.process(w, 'hp', 2300, 0.8) * Math.exp(-t / 0.025) * 0.55;
      const unlatch = modalSum(t, [[110, 0.45, 0.6], [890, 0.25, 0.5], [1640, 0.18, 0.4]], 0.028);

      // 0.03s - 0.30s: Heavy steel door sliding rumble
      let slide = 0;
      if (t >= 0.025 && t <= 0.31) {
        const st = t - 0.025;
        const env = Math.sin(Math.PI * st / 0.285);
        const rumble = lp.process(w, 'lp', 480, 0.9) * env * 0.7;
        const scrape = rail.process(w, 'bp', 340 - 110 * (st / 0.285), 2.8) * env * 0.5;
        slide = rumble + scrape;
      }

      // 0.275s: Heavy damped rubber/steel end stop thud
      const dts = t - 0.275;
      let stop = 0;
      if (dts >= 0) {
        const fs = 46 + 65 * Math.exp(-dts / 0.012);
        p1 += TWO_PI * fs / sr;
        p2 += TWO_PI * (fs * 2.1) / sr;
        stop = (Math.sin(p1) * 0.65 + Math.sin(p2) * 0.22) * Math.exp(-dts / 0.026);
      }

      buf[i] = softLimit(tanhDrive(hiss + unlatch + slide + stop, 1.5), 0.92);
    }
  }, { fadeInMs: 1.0, fadeOutMs: 25, roomMix: 0.20, roomDecay: 0.5 });
}

function genZoneWarning(rng) {
  return renderMono(0.50, (buf, sr, n) => {
    const bp = createSVF(sr);
    let phase = 0;
    const pulses = [
      { start: 0.00, end: 0.17 },
      { start: 0.23, end: 0.43 },
    ];
    for (let i = 0; i < n; i++) {
      const t = i / sr;
      const w = rng.signed();

      let s = 0;
      for (const p of pulses) {
        if (t >= p.start && t <= p.end) {
          const dt = t - p.start;
          const dur = p.end - p.start;
          const atk = Math.min(1, dt / 0.008);
          const rel = Math.min(1, (p.end - t) / 0.022);
          const env = atk * rel;
          const fc = 980 + 80 * Math.min(1, dt / 0.02); // crisp radar chirp up to ~1060Hz
          phase += TWO_PI * fc / sr;
          const osc = Math.sin(phase) * 0.62 + Math.sin(phase * 2) * 0.22 + Math.sin(phase * 0.5) * 0.16;
          const air = bp.process(w, 'bp', 1900, 2.0) * 0.10;
          s += (osc + air) * env;
        }
      }
      buf[i] = softLimit(s, 0.9);
    }
  }, { fadeInMs: 1.0, fadeOutMs: 25, roomMix: 0.14, roomDecay: 0.45 });
}

// ---------------------------------------------------------------------------
// 23-25: UI SFX
// ---------------------------------------------------------------------------
function genUiClick(rng) {
  return renderMono(0.05, (buf, sr, n) => {
    const bp = createSVF(sr);
    let phase = 0;
    for (let i = 0; i < n; i++) {
      const t = i / sr;
      const w = rng.signed();
      const f = 880 + 1100 * Math.exp(-t / 0.0025);
      phase += TWO_PI * f / sr;
      const tone = Math.sin(phase) * Math.exp(-t / 0.0065) * 0.75;
      const tick = bp.process(w, 'bp', 3400, 1.5) * Math.exp(-t / 0.003) * 0.55;
      buf[i] = softLimit(tone + tick, 0.9);
    }
  }, { fadeInMs: 0.2, fadeOutMs: 8, roomMix: 0, peak: 0.85 });
}

function genUiConfirm() {
  return renderMono(0.15, (buf, sr, n) => {
    const notes = [
      { t0: 0.00, f: 659.25, dec: 0.036 }, // E5
      { t0: 0.052, f: 987.77, dec: 0.050 }, // B5
    ];
    for (let i = 0; i < n; i++) {
      const t = i / sr;
      let s = 0;
      for (const note of notes) {
        if (t >= note.t0) {
          const dt = t - note.t0;
          const env = (1 - Math.exp(-dt / 0.0025)) * Math.exp(-dt / note.dec);
          s += (Math.sin(TWO_PI * note.f * dt) * 0.72 + Math.sin(TWO_PI * note.f * 2 * dt) * 0.16) * env;
        }
      }
      buf[i] = softLimit(s, 0.9);
    }
  }, { fadeInMs: 0.5, fadeOutMs: 16, roomMix: 0.06, roomDecay: 0.3 });
}

function genUiError() {
  return renderMono(0.20, (buf, sr, n) => {
    const lp = createSVF(sr);
    const buzzes = [
      { t0: 0.00, dur: 0.072 },
      { t0: 0.095, dur: 0.088 },
    ];
    for (let i = 0; i < n; i++) {
      const t = i / sr;
      let s = 0;
      for (const b of buzzes) {
        if (t >= b.t0 && t <= b.t0 + b.dur) {
          const dt = t - b.t0;
          const env = Math.min(1, dt / 0.004) * Math.min(1, (b.t0 + b.dur - t) / 0.015);
          // Muted dissonant pair (145 Hz + 206 Hz) with odd harmonics
          const raw = Math.sin(TWO_PI * 145 * dt) * 0.55
            + Math.sin(TWO_PI * 206 * dt) * 0.45
            + Math.sin(TWO_PI * 435 * dt) * 0.18;
          s += raw * env;
        }
      }
      buf[i] = softLimit(lp.process(s, 'lp', 520, 0.8), 0.9);
    }
  }, { fadeInMs: 0.5, fadeOutMs: 16, roomMix: 0.05, roomDecay: 0.25 });
}

// ---------------------------------------------------------------------------
// 26: Ambience Wind Loop (6.0s seamless stereo)
// ---------------------------------------------------------------------------
function genAmbWindLoop(rng) {
  return makeSeamlessLoop((outL, outR, sr, loopDur, totalSamples) => {
    const pinkL = createPinkNoise(rng);
    const pinkR = createPinkNoise(rng);
    const svfLowL = createSVF(sr);
    const svfLowR = createSVF(sr);
    const svfMidL = createSVF(sr);
    const svfMidR = createSVF(sr);
    const svfSubL = createSVF(sr);
    const svfSubR = createSVF(sr);

    // Groan frequencies quantized to loopDur for clean phase continuity
    const g1 = loopFreq(112, loopDur);
    const g2 = loopFreq(168.5, loopDur);
    const g3 = loopFreq(291, loopDur);

    const fLfo1 = loopFreq(1 / loopDur, loopDur);
    const fLfo2 = loopFreq(2 / loopDur, loopDur);
    const fLfo3 = loopFreq(3 / loopDur, loopDur);

    for (let i = 0; i < totalSamples; i++) {
      const t = i / sr;
      const nL = pinkL();
      const nR = pinkR();

      // Slow swirling industrial wind bands
      const fcLowL = 240 + 115 * Math.sin(TWO_PI * fLfo1 * t) + 45 * Math.sin(TWO_PI * fLfo2 * t + 0.6);
      const fcLowR = 240 + 115 * Math.sin(TWO_PI * fLfo1 * t + 1.1) + 45 * Math.sin(TWO_PI * fLfo2 * t + 1.7);
      const fcMidL = 720 + 260 * Math.sin(TWO_PI * fLfo2 * t + 0.3);
      const fcMidR = 720 + 260 * Math.sin(TWO_PI * fLfo2 * t + 1.5);

      const windLowL = svfLowL.process(nL, 'bp', fcLowL, 1.35) * 0.9;
      const windLowR = svfLowR.process(nR, 'bp', fcLowR, 1.35) * 0.9;
      const windMidL = svfMidL.process(nL, 'bp', fcMidL, 1.8) * (0.28 + 0.14 * Math.sin(TWO_PI * fLfo3 * t));
      const windMidR = svfMidR.process(nR, 'bp', fcMidR, 1.8) * (0.28 + 0.14 * Math.sin(TWO_PI * fLfo3 * t + 0.9));

      const subL = svfSubL.process(nL, 'lp', 85, 0.7) * 0.55;
      const subR = svfSubR.process(nR, 'lp', 85, 0.7) * 0.55;

      // Distant faint metallic girder groan (modulated cleanly inside loop)
      const tm = t % loopDur;
      const groanEnv1 = Math.exp(-Math.pow((tm - 2.35) / 0.75, 2));
      const groanEnv2 = Math.exp(-Math.pow((tm - 4.75) / 0.55, 2)) * 0.55;
      const gEnv = groanEnv1 + groanEnv2;
      const groan = (Math.sin(TWO_PI * g1 * t) * 0.5 + Math.sin(TWO_PI * g2 * t) * 0.35 + Math.sin(TWO_PI * g3 * t) * 0.15) * gEnv * 0.085;

      // Slight stereo placement for groan
      outL[i] = windLowL + windMidL + subL + groan * 0.85;
      outR[i] = windLowR + windMidR + subR + groan * 1.15;
    }
  }, 6.0, MUSIC_SR, 0.72);
}

// ---------------------------------------------------------------------------
// 27: Music Menu Loop (8.0s seamless stereo, 120 BPM minor-key pad + pulse)
// ---------------------------------------------------------------------------
function genMusicMenuLoop(rng) {
  return makeSeamlessLoop((outL, outR, sr, loopDur, totalSamples) => {
    const pinkL = createPinkNoise(rng);
    const pinkR = createPinkNoise(rng);
    const lpL = createSVF(sr);
    const lpR = createSVF(sr);
    const airL = createSVF(sr);
    const airR = createSVF(sr);

    // Chords over 4 bars (2.0s per bar): Dm9 -> Dm9 -> BbMaj7 -> C6/A7sus4
    const q = (hz) => loopFreq(hz, loopDur);
    const bars = [
      { t0: 0.0, t1: 2.0, notes: [q(73.42), q(110.0), q(174.61), q(261.63), q(329.63)] },
      { t0: 2.0, t1: 4.0, notes: [q(73.42), q(110.0), q(174.61), q(220.0), q(293.66)] },
      { t0: 4.0, t1: 6.0, notes: [q(58.27), q(87.31), q(146.83), q(220.0), q(293.66)] },
      { t0: 6.0, t1: 8.0, notes: [q(65.41), q(98.00), q(164.81), q(220.0), q(293.66)] },
    ];

    const fSwirl = loopFreq(0.25, loopDur);
    const beatDur = 0.5; // 120 BPM

    for (let i = 0; i < totalSamples; i++) {
      const t = i / sr;
      const tm = t % loopDur;

      let padL = 0;
      let padR = 0;

      // Crossfaded bar pads (with 0.35s smooth modular overlap)
      for (let b = 0; b < bars.length; b++) {
        const bar = bars[b];
        const fade = 0.35;
        const distIn = (tm - bar.t0 + loopDur) % loopDur;
        const len = bar.t1 - bar.t0;
        let bw = 0;
        if (distIn < len + fade) {
          if (distIn < fade) {
            bw = Math.sin(Math.PI * 0.5 * distIn / fade);
          } else if (distIn < len) {
            bw = 1;
          } else {
            bw = Math.cos(Math.PI * 0.5 * (distIn - len) / fade);
          }
        }
        if (bw > 0.0001) {
          let sumL = 0, sumR = 0;
          for (let nIdx = 0; nIdx < bar.notes.length; nIdx++) {
            const f = bar.notes[nIdx];
            const detune = nIdx === 0 ? 0 : 0.375; // exact integer cycles in 8s (3 cycles/8s)
            const pan = nIdx === 0 ? 0.5 : (nIdx % 2 === 0 ? 0.35 : 0.65);
            const oscA = Math.sin(TWO_PI * f * t) + 0.18 * Math.sin(TWO_PI * f * 2 * t);
            const oscB = Math.sin(TWO_PI * (f + detune) * t + 0.7) + 0.18 * Math.sin(TWO_PI * (f + detune) * 2 * t);
            const gain = nIdx === 0 ? 0.42 : 0.20;
            sumL += (oscA * (1 - pan) + oscB * pan) * gain;
            sumR += (oscB * (1 - pan) + oscA * pan) * gain;
          }
          padL += sumL * bw;
          padR += sumR * bw;
        }
      }

      // Subtle atmospheric pulse every quarter note (120 BPM)
      const beatIdx = Math.floor(tm / beatDur);
      const bt = tm - beatIdx * beatDur;
      const pEnv = (1 - Math.exp(-bt / 0.006)) * Math.exp(-bt / 0.16);
      const barIdx = Math.floor(tm / 2.0) % 4;
      const pulseRoots = [q(73.42), q(73.42), q(58.27), q(65.41)];
      const pf = pulseRoots[barIdx] * (beatIdx % 2 === 0 ? 1 : 2);
      const pulseTone = (Math.sin(TWO_PI * pf * t) * 0.65 + Math.sin(TWO_PI * pf * 2 * t) * 0.25) * pEnv * 0.22;
      const pulsePan = beatIdx % 2 === 0 ? 0.42 : 0.58;

      // Subtle desolate ash air bed
      const airLVal = airL.process(pinkL(), 'bp', 950 + 250 * Math.sin(TWO_PI * fSwirl * t), 1.4) * 0.08;
      const airRVal = airR.process(pinkR(), 'bp', 950 + 250 * Math.sin(TWO_PI * fSwirl * t + 1.2), 1.4) * 0.08;

      const mixL = lpL.process(padL + pulseTone * (1 - pulsePan) * 2, 'lp', 1350 + 400 * Math.sin(TWO_PI * fSwirl * t), 0.75);
      const mixR = lpR.process(padR + pulseTone * pulsePan * 2, 'lp', 1350 + 400 * Math.sin(TWO_PI * fSwirl * t + 0.8), 0.75);

      outL[i] = mixL + airLVal;
      outR[i] = mixR + airRVal;
    }
  }, 8.0, MUSIC_SR, 0.74);
}

// ---------------------------------------------------------------------------
// 28: Music Match Loop (8.0s seamless stereo, low-profile tactical ostinato)
// ---------------------------------------------------------------------------
function genMusicMatchLoop(rng) {
  return makeSeamlessLoop((outL, outR, sr, loopDur, totalSamples) => {
    const pinkL = createPinkNoise(rng);
    const pinkR = createPinkNoise(rng);
    const bassLpL = createSVF(sr);
    const bassLpR = createSVF(sr);
    const percLp = createSVF(sr);
    const tickBp = createSVF(sr);

    const q = (hz) => loopFreq(hz, loopDur);
    // 120 BPM -> 0.25s per eighth note (32 eighth notes in 8.0s)
    const stepDur = 0.25;

    // Low-profile D minor tactical bass ostinato (32 eighth-note steps)
    // Rests/accents give breathing room and zero fatigue
    const D2 = q(73.42), F2 = q(87.31), G2 = q(98.00), A1 = q(55.00), Bb1 = q(58.27), C2 = q(65.41);
    const pattern = [
      // Bar 1
      [D2, 1.0], [D2, 0.45], [0, 0], [D2, 0.75], [F2, 0.85], [D2, 0.50], [G2, 0.70], [D2, 0.45],
      // Bar 2
      [D2, 1.0], [D2, 0.45], [0, 0], [D2, 0.75], [A1, 0.85], [D2, 0.50], [C2, 0.75], [D2, 0.45],
      // Bar 3
      [Bb1, 1.0], [Bb1, 0.45], [0, 0], [Bb1, 0.75], [D2, 0.80], [Bb1, 0.50], [F2, 0.70], [Bb1, 0.45],
      // Bar 4
      [C2, 0.95], [C2, 0.45], [0, 0], [C2, 0.75], [A1, 0.90], [A1, 0.50], [C2, 0.70], [A1, 0.55],
    ];

    const droneD = q(73.42);
    const droneA = q(110.0);
    const fMod = loopFreq(0.25, loopDur);

    for (let i = 0; i < totalSamples; i++) {
      const t = i / sr;
      const tm = t % loopDur;
      const stepIdx = Math.floor(tm / stepDur) % 32;
      const st = tm - Math.floor(tm / stepDur) * stepDur;
      const [noteHz, vel] = pattern[stepIdx];

      // Warm, low-passed tactical bass ostinato (never harsh, sits under gunfire)
      let bass = 0;
      if (noteHz > 0) {
        const bEnv = (1 - Math.exp(-st / 0.005)) * Math.exp(-st / 0.13);
        const raw = Math.sin(TWO_PI * noteHz * t) * 0.72
          + Math.sin(TWO_PI * noteHz * 2 * t) * 0.25
          + Math.sin(TWO_PI * noteHz * 3 * t) * 0.10;
        bass = tanhDrive(raw, 1.35) * bEnv * vel * 0.52;
      }

      const bassCut = 420 + 180 * (vel || 0.5) + 80 * Math.sin(TWO_PI * fMod * t);
      const bL = bassLpL.process(bass, 'lp', bassCut, 0.85);
      const bR = bassLpR.process(bass, 'lp', bassCut, 0.85);

      // Muted tactical percussion pulse (soft beat thump + quiet brushed 16th tick)
      const beatPhase = tm % 0.5;
      const kickEnv = (1 - Math.exp(-beatPhase / 0.003)) * Math.exp(-beatPhase / 0.045);
      const kickInstPhase = TWO_PI * (44 * beatPhase + 42 * 0.015 * (1 - Math.exp(-beatPhase / 0.015)));
      const kick = percLp.process(Math.sin(kickInstPhase) * kickEnv, 'lp', 180, 0.7) * 0.34;

      // Very subtle muted tactical brush on 8th/16th offbeats (band-limited so it never masks shots)
      const tickStep = tm % 0.125;
      const tickIdx = Math.floor(tm / 0.125) % 4;
      const tickVel = tickIdx === 2 ? 0.12 : tickIdx === 1 || tickIdx === 3 ? 0.05 : 0.02;
      const tickEnv = Math.exp(-tickStep / 0.012);
      const tNoise = (pinkL() + pinkR()) * 0.5;
      const tick = tickBp.process(tNoise, 'bp', 1450, 1.8) * tickEnv * tickVel;

      // Subtle low tension drone (soft stereo glue)
      const dEnv = 0.065 + 0.02 * Math.sin(TWO_PI * fMod * t);
      const droneL = (Math.sin(TWO_PI * droneD * t) * 0.6 + Math.sin(TWO_PI * droneA * t + 0.3) * 0.4) * dEnv;
      const droneR = (Math.sin(TWO_PI * droneD * t) * 0.6 + Math.sin(TWO_PI * droneA * t + 0.8) * 0.4) * dEnv;

      outL[i] = softLimit(bL + kick + tick * 0.85 + droneL, 0.9);
      outR[i] = softLimit(bR + kick + tick * 1.15 + droneR, 0.9);
    }
  }, 8.0, MUSIC_SR, 0.68);
}

// ---------------------------------------------------------------------------
// Manifest & Execution
// ---------------------------------------------------------------------------
const SFX_JOBS = [
  ['sfx_fire_rifle.wav', genFireRifle],
  ['sfx_fire_smg.wav', genFireSmg],
  ['sfx_fire_shotgun.wav', genFireShotgun],
  ['sfx_fire_sniper.wav', genFireSniper],
  ['sfx_fire_lmg.wav', genFireLmg],
  ['sfx_reload_start.wav', genReloadStart],
  ['sfx_reload_end.wav', genReloadEnd],
  ['sfx_empty_click.wav', genEmptyClick],
  ['sfx_footstep_concrete_01.wav', (rng) => genFootstepConcrete(rng, 1.0)],
  ['sfx_footstep_concrete_02.wav', (rng) => genFootstepConcrete(rng, 1.09)],
  ['sfx_footstep_dirt_01.wav', (rng) => genFootstepDirt(rng, 0)],
  ['sfx_footstep_dirt_02.wav', (rng) => genFootstepDirt(rng, 1)],
  ['sfx_footstep_metal_01.wav', (rng) => genFootstepMetal(rng, 0)],
  ['sfx_footstep_metal_02.wav', (rng) => genFootstepMetal(rng, 1)],
  ['sfx_hit_flesh.wav', genHitFlesh],
  ['sfx_hit_wall.wav', genHitWall],
  ['sfx_death.wav', genDeath],
  ['sfx_pickup.wav', genPickup],
  ['sfx_ability_activate.wav', genAbilityActivate],
  ['sfx_ability_end.wav', genAbilityEnd],
  ['sfx_door.wav', genDoor],
  ['sfx_zone_warning.wav', genZoneWarning],
  ['ui_click.wav', genUiClick],
  ['ui_confirm.wav', genUiConfirm],
  ['ui_error.wav', genUiError],
];

const MUSIC_JOBS = [
  ['amb_wind_loop.wav', genAmbWindLoop],
  ['music_menu_loop.wav', genMusicMenuLoop],
  ['music_match_loop.wav', genMusicMatchLoop],
];

function main() {
  let count = 0;

  for (const [name, fn] of SFX_JOBS) {
    const rng = createRng(name);
    const channels = fn(rng);
    const outPath = path.join(SFX_DIR, name);
    writeWav(outPath, channels, SFX_SR);
    const dur = (channels[0].length / SFX_SR).toFixed(3);
    const bytes = fs.statSync(outPath).size;
    console.log(`[SFX]   ${name.padEnd(28)} ${dur}s  44100Hz mono    ${bytes} bytes`);
    count++;
  }

  for (const [name, fn] of MUSIC_JOBS) {
    const rng = createRng(name);
    const channels = fn(rng);
    const outPath = path.join(MUSIC_DIR, name);
    writeWav(outPath, channels, MUSIC_SR);
    const dur = (channels[0].length / MUSIC_SR).toFixed(3);
    const bytes = fs.statSync(outPath).size;
    const seamL = Math.abs(channels[0][channels[0].length - 1] - channels[0][0]);
    const seamR = Math.abs(channels[1][channels[1].length - 1] - channels[1][0]);
    console.log(
      `[MUSIC] ${name.padEnd(28)} ${dur}s  32000Hz stereo  ${bytes} bytes  seamDelta=(${seamL.toFixed(5)}, ${seamR.toFixed(5)})`
    );
    count++;
  }

  console.log(`Generated ${count} WAV files.`);
}

main();
