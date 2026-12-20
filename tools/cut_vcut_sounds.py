"""Cuts the V cut's picked sounds (audio/gathering/wood/v/SOURCES.md) out of the decoded takes:
    python tools/cut_vcut_sounds.py <decoded wav dir> audio/gathering/wood/v audio/gathering/wood/chop_01.wav
(The takes are the CC0 MP3 previews, decoded to WAV with Blender's aud module.)"""
import numpy as np, wave, sys, os
SRC, OUT, REF = sys.argv[1], sys.argv[2], sys.argv[3]
SR = 44100
def load(p):
    w = wave.open(p); n = w.getnchannels(); sr = w.getframerate()
    a = np.frombuffer(w.readframes(w.getnframes()), np.int16).astype(np.float32) / 32768
    if n > 1: a = a.reshape(-1, n).mean(1)
    if sr != SR: a = np.interp(np.arange(0, len(a), sr / SR), np.arange(len(a)), a)
    return a
def peak_rms(a, win=0.03):
    h = int(SR * win)
    return max(np.sqrt(np.mean(a[i:i + h] ** 2)) for i in range(0, max(len(a) - h, 1), h // 2))
def save(name, a):
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((np.clip(a, -1, 1) * 32767).astype(np.int16).tobytes())
    print(name, "%.2fs" % (len(a) / SR))
target = peak_rms(load(REF))
def cut(src, start, end, name, gain_db=0.0):
    a = load(os.path.join(SRC, src + ".wav"))[int(start * SR):int(end * SR)].copy()
    a *= target / max(peak_rms(a), 1e-6) * 10 ** (gain_db / 20)
    fi = int(0.004 * SR); a[:fi] *= np.linspace(0, 1, fi)
    fo = int(len(a) * 0.4); a[-fo:] *= np.linspace(1, 0, fo) ** 1.5
    save(name, a)
os.makedirs(OUT, exist_ok=True)
for i, t in enumerate([0.9, 4.46, 6.63, 9.18, 14.06]):
    cut("stroke_d", t - 0.02, t + 0.7, "upper_%02d" % (i + 1))
for i, t in enumerate([1.84, 2.34, 3.15, 3.9, 4.47]):
    cut("stroke_e", t - 0.02, t + 0.45, "lower_%02d" % (i + 1))
cut("thunk_b", 0.68, 1.33, "thunk_01", 2.0)
cut("thunk_b", 2.12, 2.95, "thunk_02", 2.0)
cut("creak_d", 0.62, 2.2, "fibres_01", -3.0)
cut("creak_d", 1.95, 3.7, "fibres_02", -3.0)
