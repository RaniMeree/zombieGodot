// The dead's voices (audio.js loadVoices / cutGrowls): the owner's recordings in
// assets/zvoice are Ogg Opus and m4a, which Godot can't play. Chrome decodes them,
// cuts each file into single growls (each brought to the same loudness), adds the
// same growls played backwards, and saves every growl as a 22050 Hz mono WAV:
// export_out/zv_<fast|slow>_<n>.wav and zv_raw_<n>.wav (the raw recordings whole).
import { execFileSync } from "node:child_process";
const run = (code) => JSON.parse(execFileSync("node", ["cdp.mjs", "-e", code], { encoding: "utf8", maxBuffer: 1 << 26 }));
const r = run(`
const ex = await import("/export/export.js?v=2");
const a = new OfflineAudioContext(1, 1, 22050);
const decode = async (url) => a.decodeAudioData(await (await fetch(url)).arrayBuffer());
const resample = async (buf, from, len, gain) => {
  const n = Math.max(1, Math.round(len * 22050)), o = new OfflineAudioContext(1, n, 22050), s = o.createBufferSource(), g = o.createGain();
  s.buffer = buf; g.gain.value = gain; s.connect(g).connect(o.destination); s.start(0, from, len);
  return (await o.startRendering()).getChannelData(0);
};
const wav = (d) => {
  const b = new ArrayBuffer(44 + d.length * 2), v = new DataView(b), w = (o, s) => { for (let i = 0; i < s.length; i++) v.setUint8(o + i, s.charCodeAt(i)); };
  w(0, "RIFF"); v.setUint32(4, 36 + d.length * 2, true); w(8, "WAVE"); w(12, "fmt "); v.setUint32(16, 16, true); v.setUint16(20, 1, true); v.setUint16(22, 1, true);
  v.setUint32(24, 22050, true); v.setUint32(28, 44100, true); v.setUint16(32, 2, true); v.setUint16(34, 16, true); w(36, "data"); v.setUint32(40, d.length * 2, true);
  for (let i = 0; i < d.length; i++) v.setInt16(44 + i * 2, Math.max(-1, Math.min(1, d[i])) * 32000, true);
  return new Uint8Array(b);
};
function cutGrowls(buf) {
  const d = buf.getChannelData(0), sr = buf.sampleRate, W = Math.round(sr * 0.05), env = [];
  for (let i = 0; i + W <= d.length; i += W) { let s = 0; for (let j = i; j < i + W; j++) s += d[j] * d[j]; env.push(Math.sqrt(s / W)); }
  const peak = Math.max(...env), on = env.map((e) => e > peak * 0.18), out = [];
  let st = -1, gap = 0;
  for (let i = 0; i <= on.length; i++) {
    if (i < on.length && on[i]) { if (st < 0) st = i; gap = 0; continue; }
    if (st < 0) continue;
    if (i < on.length && ++gap <= 4) continue;
    const b = i - gap + 1, from = Math.max(0, st - 1) * 0.05, len = Math.min(2.6, (b - st + 2) * 0.05);
    if (len >= 0.3) {
      let top = 0;
      for (let j = Math.floor(from * sr), e = Math.min(d.length, Math.floor((from + len) * sr)); j < e; j++) top = Math.max(top, Math.abs(d[j]));
      out.push([from, len, Math.min(8, 0.9 / (top || 1))]);
    }
    st = -1; gap = 0;
  }
  return out;
}
const reversed = (buf) => { const r = new AudioBuffer({ length: buf.length, sampleRate: buf.sampleRate, numberOfChannels: 1 }), d = buf.getChannelData(0), o = r.getChannelData(0); for (let i = 0, n = d.length; i < n; i++) o[i] = d[n - 1 - i]; return r; };
const count = { fast: 0, slow: 0, raw: 0 }, fails = [];
for (const [kind, n] of [["fast", 6], ["slow", 8]]) for (let i = 1; i <= n; i++) {
  try {
    const buf = await decode("/assets/zvoice/" + kind + i + ".ogg");
    for (const src of [buf, reversed(buf)]) for (const [from, len, g] of cutGrowls(src)) {
      count[kind]++;
      await ex.post("zv_" + kind + "_" + String(count[kind]).padStart(2, "0") + ".wav", wav(await resample(src, from, len, g)));
    }
  } catch (e) { fails.push(kind + i + ": " + e); }
}
for (let i = 1; i <= 7; i++) {
  try {
    const buf = await decode("/assets/zvoice/raw" + i + ".m4a");
    let pk = 0; for (const x of buf.getChannelData(0)) pk = Math.max(pk, Math.abs(x));
    count.raw++;
    await ex.post("zv_raw_" + count.raw + ".wav", wav(await resample(buf, 0, buf.duration, Math.min(2, 0.9 / (pk || 1)))));
  } catch (e) { fails.push("raw" + i + ": " + e); }
}
return { count, fails };`);
console.log(JSON.stringify(r));
