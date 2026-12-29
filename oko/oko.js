/* OKO – rozpoznaje rzecz na zdjęciu w samym telefonie. Zdjęcie nigdzie nie jest wysyłane.
   Model: MobileNetV2 (ImageNet) z ONNX Model Zoo, licencja Apache 2.0, wagi zapisane w 8 bitach. */
(function () {
let L = null, W = [];
function read(buf) {
  const v = new DataView(buf), n = v.getUint32(4, true); if (v.getUint32(0, true) !== 0x314f4b4f) throw Error('model'); L = JSON.parse(new TextDecoder().decode(new Uint8Array(buf, 8, n))); let p = 8 + n; W = [];
  for (const [t, i, o, k] of L) { const s = new Float32Array(buf, p, o); p += o * 4; const b = new Float32Array(buf, p, o); p += o * 4; const m = i * k * k, q = new Int8Array(buf, p, o * m); p += o * m; p += (4 - p % 4) % 4; const w = new Float32Array(o * m); for (let c = 0; c < o; c++) for (let j = 0, e = c * m; j < m; j++) w[e + j] = q[e + j] * s[c]; W.push([w, b]); }
}
function run(x) {
  let S = 224, C = 3; const keep = {}, need = new Set(L.map(l => l[6]).filter(v => v >= 0)); if (need.has(0)) keep[0] = x;
  L.forEach(([t, inp, o, k, st, relu, add], n) => {
    const [w, b] = W[n]; let y;
    if (t === 'f') { const g = new Float32Array(C), A = S * S; for (let c = 0; c < C; c++) { let s = 0; for (let i = c * A, e = i + A; i < e; i++) s += x[i]; g[c] = s / A; } y = new Float32Array(o); for (let c = 0; c < o; c++) { let s = b[c]; for (let i = 0, e = c * C; i < C; i++) s += w[e + i] * g[i]; y[c] = s; } }
    else if (k === 1) {
      const A = S * S; y = new Float32Array(o * A); for (let c = 0; c < o; c++) { const Y = y.subarray(c * A, c * A + A), e = c * inp; Y.fill(b[c]); let i = 0; for (; i + 3 < inp; i += 4) { const a0 = w[e + i], a1 = w[e + i + 1], a2 = w[e + i + 2], a3 = w[e + i + 3], p0 = i * A, p1 = p0 + A, p2 = p1 + A, p3 = p2 + A; for (let j = 0; j < A; j++) Y[j] += a0 * x[p0 + j] + a1 * x[p1 + j] + a2 * x[p2 + j] + a3 * x[p3 + j]; } for (; i < inp; i++) { const a0 = w[e + i], p0 = i * A; for (let j = 0; j < A; j++) Y[j] += a0 * x[p0 + j]; } }
    } else {
      const s2 = Math.ceil(S / st), A = S * S, B = s2 * s2; y = new Float32Array(o * B); for (let c = 0; c < o; c++) for (let i = 0; i < inp; i++) { const X = (t === 'd' ? c : i) * A, e = (c * inp + i) * 9, Y = c * B; for (let r = 0; r < s2; r++) for (let q = 0; q < s2; q++) { let s = i ? 0 : b[c]; const r0 = r * st - 1, q0 = q * st - 1; if (r0 >= 0 && q0 >= 0 && r0 + 2 < S && q0 + 2 < S) { const a = X + r0 * S + q0, d = a + S, f = d + S; s += w[e] * x[a] + w[e + 1] * x[a + 1] + w[e + 2] * x[a + 2] + w[e + 3] * x[d] + w[e + 4] * x[d + 1] + w[e + 5] * x[d + 2] + w[e + 6] * x[f] + w[e + 7] * x[f + 1] + w[e + 8] * x[f + 2]; } else for (let u = 0; u < 3; u++) for (let v = 0; v < 3; v++) { const a = r0 + u, d = q0 + v; if (a >= 0 && d >= 0 && a < S && d < S) s += w[e + u * 3 + v] * x[X + a * S + d]; } y[Y + r * s2 + q] += s; } } S = s2;
    }
    if (relu) for (let i = 0; i < y.length; i++) y[i] = y[i] < 0 ? 0 : y[i] > 6 ? 6 : y[i]; if (add >= 0) { const z = keep[add]; for (let i = 0; i < y.length; i++) y[i] += z[i]; } if (need.has(n + 1)) keep[n + 1] = y; x = y; C = o;
  }); return x;
}
/* obraz RGBA 224x224 → prawdopodobieństwa 1000 klas */
function look(d) { const x = new Float32Array(3 * 50176), M = [.485, .456, .406], D = [.229, .224, .225]; for (let i = 0; i < 50176; i++) for (let c = 0; c < 3; c++) x[c * 50176 + i] = (d[i * 4 + c] / 255 - M[c]) / D[c]; const y = run(x); let m = -1e9, s = 0; for (const v of y) if (v > m) m = v; for (let i = 0; i < y.length; i++) s += y[i] = Math.exp(y[i] - m); for (let i = 0; i < y.length; i++) y[i] /= s; return y; }
if (typeof self !== 'undefined' && typeof window === 'undefined' && self.addEventListener) self.onmessage = e => { const d = e.data; try { if (d.m) { read(d.m); self.postMessage({ ok: 1 }); } else if (d.p) { const t = performance.now(), r = d.p.map(look), o = new Float32Array(1000); r.forEach(a => a.forEach((v, i) => { o[i] += v / r.length; })); self.postMessage({ id: d.id, o, ms: performance.now() - t }); } } catch (x) { self.postMessage({ id: d.id, err: String(x) }); } };
else if (typeof window !== "undefined") window.__okoM = { read, look };
})();
