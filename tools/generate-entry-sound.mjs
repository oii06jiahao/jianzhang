import { mkdirSync, writeFileSync } from 'node:fs';

const sampleRate = 48000;
const length = Math.round(sampleRate * 0.24);
const samples = new Float64Array(length);
const impacts = [
  { offset: 0, frequency: 1840, gain: 0.8 },
  { offset: 0.048, frequency: 2310, gain: 0.5 },
  { offset: 0.084, frequency: 2690, gain: 0.24 },
];
const partials = [
  { ratio: 1, gain: 0.55, decay: 0.035 },
  { ratio: 1.49, gain: 0.32, decay: 0.023 },
  { ratio: 2.23, gain: 0.20, decay: 0.013 },
  { ratio: 2.91, gain: 0.11, decay: 0.008 },
];

// A short cluster of inharmonic, quickly damped resonances mimics coin impacts.
for (const { offset, frequency, gain } of impacts) {
  const start = Math.round(offset * sampleRate);
  for (let i = start; i < length; i++) {
    const time = (i - start) / sampleRate;
    const attack = Math.min(time / 0.0015, 1);
    let resonance = 0;
    for (const partial of partials) {
      const envelope = Math.exp(-time / partial.decay);
      resonance += Math.sin(2 * Math.PI * frequency * partial.ratio * time) * envelope * partial.gain;
    }
    samples[i] += resonance * attack * gain;
  }
}

for (let i = length - 720; i < length; i++) samples[i] *= (length - i - 1) / 720;
const peak = samples.reduce((highest, sample) => Math.max(highest, Math.abs(sample)), 0);
const wave = Buffer.alloc(44 + length * 2);
wave.write('RIFF', 0);
wave.writeUInt32LE(wave.length - 8, 4);
wave.write('WAVEfmt ', 8);
wave.writeUInt32LE(16, 16);
wave.writeUInt16LE(1, 20); // PCM
wave.writeUInt16LE(1, 22); // Mono
wave.writeUInt32LE(sampleRate, 24);
wave.writeUInt32LE(sampleRate * 2, 28);
wave.writeUInt16LE(2, 32);
wave.writeUInt16LE(16, 34);
wave.write('data', 36);
wave.writeUInt32LE(length * 2, 40);
for (let i = 0; i < length; i++) wave.writeInt16LE(Math.round(samples[i] * 12500 / peak), 44 + i * 2);

const output = new URL('../pilot/android/app/src/main/res/raw/', import.meta.url);
mkdirSync(output, { recursive: true });
writeFileSync(new URL('entry_saved.wav', output), wave);
