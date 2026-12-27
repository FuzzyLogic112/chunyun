#!/usr/bin/env python3
"""《春运》程序合成音效 / 背景音乐（纯 Python，无第三方依赖；输出 WAV，再用 ffmpeg 转 OGG）。

用法：python3 tools/synth_audio.py assets/audio
生成：chime（车站广播“叮咚”）、beep（检票“滴”）、horn（内燃机车汽笛）、whistle（列车员哨子）、
      firecrackers（一挂鞭炮）
      （v0.3 起背景音乐改由 tools/synth_bgm.py 生成；这里的旧版 bgm() 只在传 --old-bgm 时输出为 bgm_v02.ogg）
全部由本脚本从零合成，无版权问题。
"""
import math, random, struct, subprocess, sys, wave, os

SR = 22050
random.seed(1990)


def env_adsr(n, a, d, s, r, total):
    """返回长度 total 的包络（秒为单位的 a/d/r，s 为 sustain 电平）。"""
    out = []
    A, D, R = int(a * SR), int(d * SR), int(r * SR)
    for i in range(total):
        if i < A:
            v = i / max(1, A)
        elif i < A + D:
            v = 1.0 - (1.0 - s) * (i - A) / max(1, D)
        elif i < total - R:
            v = s
        else:
            v = s * max(0.0, (total - i) / max(1, R))
        out.append(v)
    return out


def write(path, buf, peak=0.9):
    m = max(1e-9, max(abs(x) for x in buf))
    k = peak / m
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(b"".join(struct.pack("<h", int(max(-1, min(1, x * k)) * 32767)) for x in buf))


def mix_into(dst, src, at, gain=1.0):
    for i, v in enumerate(src):
        j = at + i
        if 0 <= j < len(dst):
            dst[j] += v * gain


def bell(f, dur, amp=1.0):
    n = int(dur * SR)
    parts = [(1.0, 1.0, 1.6), (2.0, 0.45, 2.6), (2.76, 0.25, 3.8), (5.4, 0.12, 6.0), (0.5, 0.15, 1.2)]
    out = []
    for i in range(n):
        t = i / SR
        v = 0.0
        for mul, a, dec in parts:
            v += a * math.sin(2 * math.pi * f * mul * t) * math.exp(-dec * t)
        att = min(1.0, t / 0.004)
        out.append(v * att * amp)
    return out


def chime():
    # 车站广播前的四声“叮咚叮咚”
    notes = [659.25, 523.25, 587.33, 392.0]
    buf = [0.0] * int(3.0 * SR)
    for k, f in enumerate(notes):
        mix_into(buf, bell(f, 2.0, 1.0 if k < 3 else 1.1), int(k * 0.42 * SR))
    return buf


def beep():
    n = int(0.11 * SR)
    out = []
    for i in range(n):
        t = i / SR
        e = min(1.0, t / 0.003) * min(1.0, (n - i) / (0.02 * SR))
        v = math.sin(2 * math.pi * 1975 * t) + 0.25 * math.sin(2 * math.pi * 1975 * 3 * t)
        out.append(v * e)
    return out


def saw(phase):
    return 2.0 * (phase - math.floor(phase + 0.5))


def horn():
    # 内燃机车双音汽笛：两路锯齿波（小三度）+ 一阶低通 + 轻微颤音
    dur = 1.55
    n = int(dur * SR)
    e = env_adsr(0, 0.07, 0.15, 0.85, 0.3, n)
    out = []
    p1 = p2 = 0.0
    lp = 0.0
    for i in range(n):
        t = i / SR
        vib = 1.0 + 0.004 * math.sin(2 * math.pi * 5.5 * t)
        p1 += 277.18 * vib / SR
        p2 += 329.63 * vib / SR
        x = saw(p1) + 0.85 * saw(p2) + 0.3 * saw(p1 * 0.5)
        lp += 0.18 * (x - lp)
        out.append(lp * e[i])
    # 一点站台回声
    d = int(0.13 * SR)
    for i in range(d, n):
        out[i] += 0.25 * out[i - d]
    return out + [0.0] * int(0.2 * SR)


def whistle():
    # 列车员哨子：高频 + 颤音 + 气声，两短一长
    out = []
    for blast_len, gap in [(0.16, 0.08), (0.5, 0.0)]:
        n = int(blast_len * SR)
        for i in range(n):
            t = i / SR
            trill = 0.6 + 0.4 * math.sin(2 * math.pi * 31 * t)
            e = min(1.0, t / 0.01) * min(1.0, (n - i) / (0.03 * SR))
            f = 2900 + 120 * math.sin(2 * math.pi * 31 * t)
            v = math.sin(2 * math.pi * f * t) * trill + 0.15 * (random.random() * 2 - 1)
            out.append(v * e)
        out += [0.0] * int(gap * SR)
    return out + [0.0] * int(0.1 * SR)


def firecrackers():
    # 一挂鞭炮：越炸越密，偶尔一声大的
    dur = 3.6
    buf = [0.0] * int(dur * SR)
    t = 0.02
    while t < dur - 0.25:
        density = 0.09 - 0.065 * min(1.0, t / 1.5)
        amp = random.uniform(0.35, 1.0)
        big = random.random() < 0.06
        n = int(0.05 * SR)
        pop = []
        lp = 0.0
        for i in range(n):
            tt = i / SR
            noise = random.random() * 2 - 1
            lp += 0.55 * (noise - lp)
            v = (noise * 0.6 + lp * 0.6) * math.exp(-tt / (0.006 if not big else 0.012))
            v += 0.6 * math.sin(2 * math.pi * (150 if not big else 90) * tt) * math.exp(-tt / 0.018)
            pop.append(v * amp * (1.6 if big else 1.0))
        mix_into(buf, pop, int(t * SR))
        t += random.uniform(density * 0.4, density * 1.3)
    # 简单混响（街巷回声）
    for d, g in [(int(0.045 * SR), 0.35), (int(0.11 * SR), 0.2)]:
        for i in range(d, len(buf)):
            buf[i] += g * buf[i - d]
    return buf


# ---------- BGM ----------
def ks_pluck(f, dur, bright=0.5, decay=0.996):
    """Karplus-Strong 拨弦（古筝/琵琶质感）。"""
    n = int(dur * SR)
    L = max(2, int(SR / f))
    line = [(random.random() * 2 - 1) for _ in range(L)]
    # 先低通一下噪声，让音色柔一点
    for k in range(1, L):
        line[k] = bright * line[k] + (1 - bright) * line[k - 1]
    out = []
    idx = 0
    for i in range(n):
        a = line[idx]
        b = line[(idx + 1) % L]
        line[idx] = decay * 0.5 * (a + b)
        out.append(a)
        idx = (idx + 1) % L
    # 起音和收尾
    fade = int(0.02 * SR)
    for i in range(min(fade, n)):
        out[n - 1 - i] *= i / fade
    return out


def woodblock(acc=1.0):
    n = int(0.08 * SR)
    out = []
    for i in range(n):
        t = i / SR
        out.append((math.sin(2 * math.pi * 1250 * t) * 0.7 + math.sin(2 * math.pi * 1830 * t) * 0.3) * math.exp(-t / 0.018) * acc)
    return out


NOTE = {"C4": 261.63, "D4": 293.66, "E4": 329.63, "G4": 392.0, "A4": 440.0,
        "C5": 523.25, "D5": 587.33, "E5": 659.25, "G5": 783.99, "A5": 880.0, "C6": 1046.5,
        "C3": 130.81, "D3": 146.83, "E3": 164.81, "F3": 174.61, "G3": 196.0, "A3": 220.0, "G2": 98.0, "A2": 110.0, "F2": 87.31}


def bgm():
    bpm = 104
    beat = 60.0 / bpm
    bars = 16
    total = int(bars * 4 * beat * SR)
    buf = [0.0] * total
    # 旋律（五声音阶，(音, 拍数)），16 小节
    mel = [
        ("E5", 1), ("G5", 0.5), ("A5", 0.5), ("G5", 1), ("E5", 1),
        ("D5", 1), ("E5", 0.5), ("D5", 0.5), ("C5", 2),
        ("A4", 1), ("C5", 0.5), ("D5", 0.5), ("E5", 1), ("G5", 1),
        ("E5", 1.5), ("D5", 0.5), ("D5", 2),
        ("E5", 1), ("G5", 0.5), ("A5", 0.5), ("C6", 1), ("A5", 1),
        ("G5", 1), ("A5", 0.5), ("G5", 0.5), ("E5", 2),
        ("D5", 1), ("E5", 0.5), ("G5", 0.5), ("E5", 1), ("D5", 0.5), ("C5", 0.5),
        ("C5", 3), (None, 1),
        ("G4", 0.5), ("A4", 0.5), ("C5", 1), ("D5", 1), ("E5", 1),
        ("G5", 1), ("E5", 0.5), ("D5", 0.5), ("C5", 2),
        ("A4", 1), ("G4", 0.5), ("A4", 0.5), ("C5", 1), ("D5", 1),
        ("E5", 1.5), ("G5", 0.5), ("E5", 2),
        ("A5", 1), ("G5", 0.5), ("E5", 0.5), ("G5", 1), ("A5", 1),
        ("C6", 1), ("A5", 0.5), ("G5", 0.5), ("E5", 2),
        ("D5", 0.5), ("E5", 0.5), ("D5", 0.5), ("C5", 0.5), ("A4", 1), ("D5", 1),
        ("C5", 3), (None, 1),
    ]
    t = 0.0
    for note, b in mel:
        if note:
            p = ks_pluck(NOTE[note], min(2.4, b * beat + 1.0), bright=0.55, decay=0.9965)
            mix_into(buf, p, int(t * SR), 0.55)
            # 古筝式的轻轻“回音”：高八度泛音很弱地跟一下
            if b >= 1:
                p2 = ks_pluck(NOTE[note] * 2, 0.6, bright=0.4, decay=0.993)
                mix_into(buf, p2, int((t + 0.02) * SR), 0.1)
        t += b * beat
    # 低音：每小节根音 + 五度
    roots = ["C3", "C3", "A2", "G2", "C3", "C3", "F2", "C3", "C3", "C3", "A2", "C3", "F2", "C3", "G2", "C3"]
    fifth = {"C3": "G3", "A2": "E3", "G2": "D3", "F2": "C3"}
    for bar, r in enumerate(roots):
        t0 = bar * 4 * beat
        mix_into(buf, ks_pluck(NOTE[r], 1.8, bright=0.3, decay=0.997), int(t0 * SR), 0.5)
        mix_into(buf, ks_pluck(NOTE[fifth[r]], 1.2, bright=0.3, decay=0.996), int((t0 + 2 * beat) * SR), 0.35)
    # 木鱼：2、4 拍，最后两小节加花
    for bar in range(bars):
        for k in (1, 3):
            mix_into(buf, woodblock(0.8), int((bar * 4 + k) * beat * SR), 0.22)
        if bar % 4 == 3:
            mix_into(buf, woodblock(0.6), int((bar * 4 + 3.5) * beat * SR), 0.18)
    # 无缝循环：把尾巴（超出总长的余音）叠回开头
    return buf


def main(outdir):
    os.makedirs(outdir, exist_ok=True)
    tmp = "/tmp/chunyun_synth"
    os.makedirs(tmp, exist_ok=True)
    jobs = {"chime": chime, "beep": beep, "horn": horn, "whistle": whistle, "firecrackers": firecrackers}
    if "--old-bgm" in sys.argv:
        jobs["bgm_v02"] = bgm
    for name, fn in jobs.items():
        buf = fn()
        wav = f"{tmp}/{name}.wav"
        write(wav, buf, 0.8 if name != "bgm_v02" else 0.7)
        out = f"{outdir}/{name}.ogg"
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", wav, "-c:a", "libvorbis", "-q:a", "4", out], check=True)
        print(name, len(buf) / SR, "s ->", out)


if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    main(args[0] if args else "assets/audio")
