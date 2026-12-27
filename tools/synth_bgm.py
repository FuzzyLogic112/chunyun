#!/usr/bin/env python3
"""《春运》背景音乐合成（v0.3：过年味的锣鼓 + 唢呐/笛子主旋律）。

用法：python3 tools/synth_bgm.py assets/audio      （需要 numpy；ffmpeg 用来转 OGG）
生成：
  bgm.ogg       平时：132 BPM，16 小节（约 29 秒），G 宫五声音阶
                 唢呐（A/B/D 段）+ 笛子（C 段）主旋律、扬琴十六分音分解和弦、低音、
                 大鼓 / 镲 / 小锣 / 大锣 / 堂鼓滚奏
  bgm_fast.ogg  除夕前几天：150 BPM，唢呐高八度加厚、鼓点更密、每 8 小节一挂鞭炮
另外两个打击感叠层音效（v0.3）：
  coin.ogg      铜钱“叮铃”（售票、得奖励时叠在盖章声后面）
  thump.ogg     低频闷击（点击、抓黄牛、搬开行李时垫底，让手感更“重”）
两段音乐都是“首尾相接”渲染：超出结尾的余音折回开头，所以循环没有缝。
全部从零合成，无采样，随本项目许可。
"""
import os, subprocess, sys
import numpy as np

SR = 32000
rng = np.random.default_rng(2027)

# ---------- 乐谱（G 宫五声：G A B D E），(音名, 拍数)；音名 None = 休止 ----------
NOTE = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}


def midi(n):
    return 12 * (int(n[-1]) + 1) + NOTE[n[0]]


def hz(m):
    return 440.0 * 2 ** ((m - 69) / 12)


MELODY = [
    # A 段（唢呐）
    [("D5", 1), ("E5", .5), ("D5", .5), ("B4", .5), ("A4", .5), ("G4", 1)],
    [("A4", .5), ("B4", .5), ("D5", 1), ("E5", .5), ("G5", .5), ("E5", 1)],
    [("D5", .5), ("E5", .25), ("D5", .25), ("B4", .5), ("D5", .5), ("A4", 1), ("G4", .5), ("A4", .5)],
    [("B4", 1.5), ("A4", .5), ("G4", 2)],
    # B 段（唢呐，往上走）
    [("G5", 1), ("E5", .5), ("G5", .5), ("A5", 1), ("G5", 1)],
    [("E5", .5), ("D5", .5), ("E5", .5), ("G5", .5), ("D5", 2)],
    [("B4", .5), ("D5", .5), ("E5", .5), ("D5", .5), ("B4", .5), ("A4", .5), ("G4", .5), ("A4", .5)],
    [("B4", 1), ("D5", 1), ("A4", 2)],
    # C 段（笛子）
    [("G4", .5), ("A4", .5), ("B4", .5), ("D5", .5), ("E5", 1), ("D5", 1)],
    [("E5", .5), ("G5", .5), ("A5", .5), ("G5", .5), ("E5", 1), ("D5", 1)],
    [("B4", .5), ("D5", .5), ("B4", .5), ("A4", .5), ("G4", 1), ("E4", 1)],
    [("G4", .5), ("A4", .5), ("B4", 1), ("A4", 2)],
    # D 段（唢呐，高潮）
    [("D5", .5), ("E5", .5), ("G5", .5), ("A5", .5), ("B5", 1), ("A5", 1)],
    [("G5", .5), ("A5", .5), ("G5", .5), ("E5", .5), ("D5", 2)],
    [("E5", .5), ("G5", .5), ("E5", .5), ("D5", .5), ("B4", .5), ("D5", .5), ("A4", .5), ("B4", .5)],
    [("G4", 3), (None, 1)],
]
LEAD = ["suona"] * 8 + ["dizi"] * 4 + ["suona"] * 4
ROOTS = ["G2", "E2", "D2", "G2", "G2", "E2", "D2", "D2", "G2", "E2", "E2", "D2", "G2", "E2", "D2", "G2"]
# 扬琴分解：根音上的五声音型（半音偏移）
ARP = {"G": [0, 7, 12, 16, 19, 16, 12, 7], "E": [0, 3, 7, 12, 15, 12, 7, 3], "D": [0, 7, 9, 14, 12, 9, 7, 2]}


# ---------- 乐器 ----------
def tt(n):
    return np.arange(n) / SR


def adsr(n, a=0.01, r=0.05, s=1.0, d=0.0):
    e = np.full(n, s, dtype=np.float64)
    A, R, D = int(a * SR), int(r * SR), int(d * SR)
    if A:
        e[:A] = np.linspace(0, 1, A)
    if D:
        e[A:A + D] = np.linspace(1, s, len(e[A:A + D]))
    if R and R < n:
        e[-R:] *= np.linspace(1, 0, R)
    return e


def osc_phase(freq_curve):
    return 2 * np.pi * np.cumsum(freq_curve) / SR


def suona(f, dur, amp=1.0):
    """唢呐：明亮、带鼻音的簧管——起音向上滑、很多奇次谐波、快颤音。"""
    n = int(dur * SR)
    t = tt(n)
    slide = np.where(t < 0.045, 2 ** (-1.2 / 12 * (1 - t / 0.045)), 1.0)
    vib = 1 + 0.009 * np.sin(2 * np.pi * 6.2 * t) * np.clip((t - 0.12) / 0.2, 0, 1)
    ph = osc_phase(f * slide * vib)
    v = np.zeros(n)
    for k, a in [(1, 1.0), (2, .55), (3, .75), (4, .35), (5, .5), (6, .22), (7, .3), (8, .12), (9, .14), (11, .07)]:
        if f * k < SR / 2.2:
            v += a * np.sin(k * ph)
    v = np.tanh(1.6 * v) * 0.6
    v += 0.04 * rng.standard_normal(n) * np.exp(-t / 0.05)  # 簧片起音的气声
    return v * adsr(n, 0.012, min(0.06, dur * 0.3), 0.85, 0.08) * amp


def dizi(f, dur, amp=1.0):
    """笛子：近似正弦 + 少量谐波 + 笛膜的“嗡” + 气声，颤音慢一点。"""
    n = int(dur * SR)
    t = tt(n)
    vib = 1 + 0.006 * np.sin(2 * np.pi * 5.2 * t) * np.clip((t - 0.15) / 0.25, 0, 1)
    ph = osc_phase(f * vib)
    v = np.sin(ph) + 0.18 * np.sin(2 * ph) + 0.12 * np.sin(3 * ph)
    v += 0.05 * np.sin(5 * ph + 0.3 * np.sin(ph))  # 笛膜的嗡嗡
    br = rng.standard_normal(n)
    br = np.convolve(br, np.ones(6) / 6, mode="same")
    v += 0.06 * br
    return v * adsr(n, 0.03, min(0.08, dur * 0.3), 0.9, 0.05) * 0.8 * amp


def yangqin(f, dur=0.5, amp=1.0):
    """扬琴：琴竹敲弦，亮、衰减快，两根弦略微走音产生“沙”感。"""
    n = int(dur * SR)
    t = tt(n)
    v = np.zeros(n)
    for det in (1.0, 1.0035):
        ph = 2 * np.pi * f * det * t
        v += np.sin(ph) * np.exp(-t * 5) + .45 * np.sin(2 * ph) * np.exp(-t * 9) + .25 * np.sin(3 * ph) * np.exp(-t * 14)
    v += 0.25 * rng.standard_normal(n) * np.exp(-t / 0.004)
    return v * 0.35 * amp * adsr(n, 0.001, 0.02)


def bass(f, dur, amp=1.0):
    n = int(dur * SR)
    t = tt(n)
    ph = 2 * np.pi * f * t
    v = np.sin(ph) + 0.3 * np.sin(2 * ph) + 0.1 * np.sin(3 * ph)
    return v * np.exp(-t * 2.2) * adsr(n, 0.005, 0.05) * amp


def dagu(amp=1.0):
    """大鼓：低频“咚”，音高下滑 + 鼓皮噪声。"""
    n = int(0.45 * SR)
    t = tt(n)
    f = 58 + 70 * np.exp(-t / 0.03)
    v = np.sin(osc_phase(f)) * np.exp(-t / 0.16)
    v += 0.35 * rng.standard_normal(n) * np.exp(-t / 0.012)
    return np.tanh(1.4 * v) * amp


def tanggu(amp=1.0):
    """堂鼓：比大鼓高、短。"""
    n = int(0.22 * SR)
    t = tt(n)
    f = 150 + 90 * np.exp(-t / 0.015)
    v = np.sin(osc_phase(f)) * np.exp(-t / 0.07) + 0.3 * rng.standard_normal(n) * np.exp(-t / 0.006)
    return v * amp


def metal(partials, dur, decay, noise=0.0, noise_decay=0.05, amp=1.0, bend=0.0):
    n = int(dur * SR)
    t = tt(n)
    v = np.zeros(n)
    for fr, a, dk in partials:
        fcurve = fr * (1 + bend * (1 - np.exp(-t / 0.08)))
        v += a * np.sin(osc_phase(np.full(n, 1.0) * fcurve)) * np.exp(-t * dk / decay)
    if noise:
        nz = rng.standard_normal(n)
        nz = nz - np.convolve(nz, np.ones(4) / 4, mode="same")  # 高通，留下“嚓”
        v += noise * nz * np.exp(-t / noise_decay)
    return v * adsr(n, 0.001, 0.02) * amp


def cha(amp=1.0, open_=False):
    """镲（铙钹）：高频金属噪声 + 不和谐泛音。"""
    p = [(3150, .25, 1), (4270, .2, 1.3), (5630, .18, 1.6), (6900, .12, 2.0), (2210, .15, 1.2)]
    return metal(p, 0.6 if open_ else 0.25, 0.35 if open_ else 0.09, noise=1.0, noise_decay=0.12 if open_ else 0.04, amp=0.5 * amp)


def xiaoluo(amp=1.0):
    """小锣：“台”，敲下去音高往上翘。"""
    p = [(880, 1.0, 1), (1390, .45, 1.5), (2110, .25, 2.2), (2950, .12, 3)]
    return metal(p, 0.35, 0.16, noise=0.25, noise_decay=0.01, amp=0.42 * amp, bend=0.12)


def daluo(amp=1.0):
    """大锣：低沉、长、音高往下沉一点的“哐——”。"""
    p = [(98, 1.0, 1), (147, .7, 1.1), (201, .5, 1.3), (263, .35, 1.6), (331, .3, 1.8), (419, .2, 2.2), (523, .15, 2.6)]
    return metal(p, 2.4, 1.1, noise=0.3, noise_decay=0.03, amp=0.5 * amp, bend=-0.03)


def firecracker_burst(dur=1.4, density=55, amp=1.0):
    """一小挂鞭炮：随机的短促爆裂。"""
    n = int(dur * SR)
    out = np.zeros(n)
    for _ in range(int(dur * density)):
        at = int(rng.uniform(0, dur - 0.03) * SR)
        m = int(rng.uniform(0.008, 0.022) * SR)
        b = rng.standard_normal(m) * np.exp(-np.arange(m) / (m / 4)) * rng.uniform(0.4, 1.0)
        out[at:at + m] += b
    return out * 0.5 * amp


# ---------- 编曲 ----------
def render(bpm, fast=False):
    beat = 60.0 / bpm
    bar = 4 * beat
    total = int(round(16 * bar * SR))
    buf = np.zeros(total + int(3 * SR))  # 尾巴折回开头
    stems = {k: np.zeros_like(buf) for k in ("lead", "acc", "bass", "drum", "metal", "fx")}

    def put(stem, sig, sec, gain=1.0):
        i = int(round(sec * SR))
        j = min(len(buf), i + len(sig))
        stems[stem][i:j] += sig[: j - i] * gain

    for b in range(16):
        t0 = b * bar
        # 主旋律
        pos = t0
        for name, beats in MELODY[b]:
            d = beats * beat
            if name:
                f = hz(midi(name))
                if LEAD[b] == "suona":
                    put("lead", suona(f, d * 0.97), pos)
                    if fast:
                        put("lead", suona(f * 2, d * 0.97, 0.38), pos)  # 高八度加厚
                else:
                    put("lead", dizi(f * 2 if not fast else f * 2, d * 0.98), pos, 0.95)
                    if fast:
                        put("lead", suona(f, d * 0.97, 0.35), pos)
            pos += d
        # 扬琴分解和弦（十六分）
        root = ROOTS[b]
        pat = ARP[root[0]]
        rm = midi(root) + 24
        for s in range(16):
            semi = pat[s % 8]
            g = 0.75 if s % 4 == 0 else 0.5
            put("acc", yangqin(hz(rm + semi), 0.45, g), t0 + s * beat / 4)
        # 低音：一拍一个，第 3 拍上五度
        for k in range(4):
            m = midi(root) + (7 if k == 2 else 0) + 12
            put("bass", bass(hz(m), beat * 0.95, 0.9 if k % 2 == 0 else 0.6), t0 + k * beat)
        # 锣鼓经（八分格）
        e = beat / 2
        drum_steps = [0, 3, 4, 6] if not fast else [0, 2, 3, 4, 6, 7]
        for s in drum_steps:
            put("drum", dagu(1.0 if s in (0, 4) else 0.7), t0 + s * e)
        for s in ([2, 6] if not fast else [0, 2, 4, 6]):
            put("metal", cha(0.9 if s in (2, 6) else 0.6, open_=(fast and s == 6)), t0 + s * e)
        for s in [1, 3, 5, 7]:
            put("metal", xiaoluo(0.8 if s in (1, 5) else 0.55), t0 + s * e)
        if b % 4 == 0:
            put("metal", daluo(1.0 if b % 8 == 0 else 0.75), t0)
        if b % 4 == 3:  # 段尾堂鼓滚奏
            for s in range(8 if not fast else 16):
                st = t0 + 2 * beat + s * (beat / 4 if not fast else beat / 8)
                put("drum", tanggu(0.5 + 0.06 * s if not fast else 0.4 + 0.035 * s), st)
            put("metal", cha(1.1, open_=True), t0 + 3.5 * beat)
        if fast and b % 8 == 7:
            put("fx", firecracker_burst(1.6), t0 + 2 * beat)
        if not fast and b == 15:
            put("fx", firecracker_burst(0.9, 40, 0.6), t0 + 2.5 * beat)

    mix = (stems["lead"] * (0.55 if not fast else 0.6) + stems["acc"] * 0.32 + stems["bass"] * 0.45
           + stems["drum"] * 0.6 + stems["metal"] * 0.5 + stems["fx"] * 0.45)
    out = mix[:total].copy()
    tail = mix[total:]
    out[: len(tail)] += tail  # 首尾相接
    out = np.tanh(out / (np.max(np.abs(out)) + 1e-9) * 1.25)  # 轻压缩
    out = out / np.max(np.abs(out)) * 0.92
    return out


def save(path_ogg, sig):
    wav = path_ogg[:-4] + ".tmp.wav"
    import wave
    with wave.open(wav, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((sig * 32767).astype("<i2").tobytes())
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", wav, "-c:a", "libvorbis", "-q:a", "4", path_ogg], check=True)
    os.remove(wav)
    print(path_ogg, f"{len(sig) / SR:.2f}s", os.path.getsize(path_ogg) // 1024, "KB")


def coin():
    """铜钱：两声很快的高频金属“叮铃”，带不和谐泛音。"""
    n = int(0.42 * SR)
    t = tt(n)
    out = np.zeros(n)
    for start, f in ((0.0, 2093.0), (0.055, 2637.0)):
        i = int(start * SR)
        tl = t[: n - i]
        v = (np.sin(2 * np.pi * f * tl) + .5 * np.sin(2 * np.pi * f * 2.76 * tl) * np.exp(-tl * 25)
             + .3 * np.sin(2 * np.pi * f * 1.5 * tl)) * np.exp(-tl * 11)
        v += 0.2 * rng.standard_normal(len(tl)) * np.exp(-tl / 0.002)
        out[i:] += v
    return out / np.max(np.abs(out)) * 0.9


def thump():
    """低频闷击：60–120 Hz 的一下“咚”，短，给点击垫重量。"""
    n = int(0.22 * SR)
    t = tt(n)
    f = 52 + 95 * np.exp(-t / 0.02)
    v = np.sin(osc_phase(f)) * np.exp(-t / 0.06) + 0.5 * rng.standard_normal(n) * np.exp(-t / 0.004)
    v = np.tanh(2.0 * v)
    return v / np.max(np.abs(v)) * 0.95


if __name__ == "__main__":
    out_dir = sys.argv[1] if len(sys.argv) > 1 else "assets/audio"
    save(os.path.join(out_dir, "bgm.ogg"), render(132))
    save(os.path.join(out_dir, "bgm_fast.ogg"), render(150, fast=True))
    save(os.path.join(out_dir, "coin.ogg"), coin())
    save(os.path.join(out_dir, "thump.ogg"), thump())
