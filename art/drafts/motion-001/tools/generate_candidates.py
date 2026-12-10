#!/usr/bin/env python3
"""Generate MOTION-001 draft overlays, synthetic preview and procedural audio.

No third-party samples are used. Existing DOJO-001-R1 draft art is read only
for the preview composite; it is not copied into the delivery.
Run from the repository root:
  python3 art/drafts/motion-001/tools/generate_candidates.py
Requires Pillow, NumPy and ffmpeg/ffprobe for FLAC/MP3 encoding.
"""
from __future__ import annotations

import math
import subprocess
import wave
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parents[4]
OUT = ROOT / "art/drafts/motion-001"
SR = 44100
DURATION = 60.0
RNG = np.random.default_rng(20261210)


def edge_fade(size, fx=0.08, fy=0.08):
    w, h = size
    x = np.linspace(0, 1, w)
    y = np.linspace(0, 1, h)
    ex = np.clip(np.minimum(x, 1 - x) / fx, 0, 1)
    ey = np.clip(np.minimum(y, 1 - y) / fy, 0, 1)
    return np.outer(ey, ex)


def make_water():
    size = (384, 640)
    img = Image.new("RGBA", size, (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    # Stream centre in overlay-local coordinates, traced from R1 composition.
    path = [(0.50, 0.02), (0.43, 0.16), (0.36, 0.32), (0.29, 0.48),
            (0.23, 0.64), (0.18, 0.80), (0.14, 0.98)]
    for i in range(150):
        t = RNG.random()
        seg = min(int(t * (len(path) - 1)), len(path) - 2)
        u = t * (len(path) - 1) - seg
        cx = (path[seg][0] * (1 - u) + path[seg + 1][0] * u) * size[0]
        cy = (path[seg][1] * (1 - u) + path[seg + 1][1] * u) * size[1]
        spread = 10 + 34 * t
        cx += RNG.normal(0, spread * 0.45)
        length = RNG.uniform(10, 42) * (0.7 + t * 0.7)
        slope = RNG.uniform(0.08, 0.30)
        alpha = int(RNG.uniform(14, 52))
        colour = (238, 233, 218, alpha) if i % 4 else (150, 184, 190, alpha)
        d.line([(cx - length / 2, cy - length * slope / 2),
                (cx + length / 2, cy + length * slope / 2)],
               fill=colour, width=int(RNG.integers(1, 4)))
    img = img.filter(ImageFilter.GaussianBlur(1.15))
    a = np.asarray(img).astype(np.float32)
    a[..., 3] *= edge_fade(size, 0.10, 0.05)
    Image.fromarray(np.clip(a, 0, 255).astype(np.uint8)).save(
        OUT / "overlays/water_shimmer.png", optimize=True)


def make_foliage():
    size = (512, 472)
    img = Image.new("RGBA", size, (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    # Pine canopy (upper/right) and bamboo (mid/right), in overlay-local coords.
    clusters = [(0.58, 0.20, 0.34, 0.15), (0.82, 0.30, 0.20, 0.22),
                (0.68, 0.55, 0.24, 0.24), (0.20, 0.62, 0.16, 0.16)]
    for i in range(260):
        cx0, cy0, sx, sy = clusters[i % len(clusters)]
        cx = RNG.normal(cx0, sx * 0.42) * size[0]
        cy = RNG.normal(cy0, sy * 0.42) * size[1]
        rx, ry = RNG.uniform(8, 30), RNG.uniform(3, 10)
        alpha = int(RNG.uniform(7, 26))
        colour = (195, 161, 106, alpha) if i % 5 == 0 else (150, 178, 145, alpha)
        d.ellipse([cx - rx, cy - ry, cx + rx, cy + ry], fill=colour)
    img = img.filter(ImageFilter.GaussianBlur(5.0))
    a = np.asarray(img).astype(np.float32)
    a[..., 3] *= edge_fade(size, 0.07, 0.09)
    Image.fromarray(np.clip(a, 0, 255).astype(np.uint8)).save(
        OUT / "overlays/foliage_dapple.png", optimize=True)


def tint(img, mul, add=(0, 0, 0)):
    a = np.asarray(img.convert("RGBA")).astype(np.float32)
    for c in range(3):
        a[..., c] = a[..., c] * mul[c] + add[c]
    return Image.fromarray(np.clip(a, 0, 255).astype(np.uint8))


def composite(gender="male", night=False, progress=0.65):
    W, H = 720, 1280
    bg = Image.open(ROOT / ("assets/mortal/background_night.webp" if night
                            else "assets/mortal/background.webp")).convert("RGBA")
    canvas = bg.resize((W, H), Image.LANCZOS)
    # Existing mist texture, R1 band y=550/2560 h=810/2560, phase 0.18.
    mist = Image.open(ROOT / "assets/shared/mist.png").convert("RGBA")
    band_h = round(H * 810 / 2560)
    tile = mist.resize((band_h, band_h), Image.LANCZOS)
    if night:
        tile = tint(tile, (0.58, 0.66, 0.86), (0, 6, 18))
    alpha = 0.42 * (0.90 + 0.24 * progress)
    tile.putalpha(tile.getchannel("A").point(lambda v: int(v * alpha)))
    offset = -int(0.18 * band_h)
    for x in range(offset, W, band_h):
        canvas.alpha_composite(tile, (x, round(H * 550 / 2560)))
    # Proposed local overlays.
    water = Image.open(OUT / "overlays/water_shimmer.png").convert("RGBA")
    water = water.resize((round(W * 0.36), round(H * 0.33)), Image.LANCZOS)
    if night:
        water = tint(water, (0.62, 0.72, 0.92), (0, 2, 8))
    canvas.alpha_composite(water, (0, round(H * 0.55)))
    foliage = Image.open(OUT / "overlays/foliage_dapple.png").convert("RGBA")
    foliage = foliage.resize((round(W * 0.58), round(H * 0.30)), Image.LANCZOS)
    if night:
        foliage = tint(foliage, (0.55, 0.68, 0.88), (0, 2, 8))
    canvas.alpha_composite(foliage, (round(W * 0.42), round(H * 0.28)))
    # Proposed restrained dantian aura, gender-specific R1 anchor.
    anchor = (0.5050556, 0.6399375) if gender == "female" else (0.5062222, 0.6513125)
    cx, cy = anchor[0] * W, anchor[1] * H
    radius = W * (0.10 + 0.08 * progress)
    yy, xx = np.mgrid[0:H, 0:W]
    dist = np.sqrt((xx - cx) ** 2 + (yy - cy) ** 2) / radius
    glow = np.clip(1 - dist, 0, 1) ** 2
    overlay = np.zeros((H, W, 4), np.float32)
    overlay[..., 0], overlay[..., 1], overlay[..., 2] = 195, 161, 106
    overlay[..., 3] = glow * 255 * (0.04 + 0.20 * progress)
    canvas.alpha_composite(Image.fromarray(overlay.astype(np.uint8)))
    # Character: texture height 42% of scene, seated base at ny=0.72.
    char = Image.open(ROOT / f"assets/characters/{gender}_mortal.png").convert("RGBA")
    ch = round(H * 0.42)
    cw = round(ch * 1080 / 1920)
    char = char.resize((cw, ch), Image.LANCZOS)
    if night:
        char = tint(char, (0.64, 0.70, 0.84), (-4, 0, 10))
    top = round(H * (0.72 - 0.42 * 1766 / 1920))
    canvas.alpha_composite(char, (round(W / 2 - cw / 2), top))
    # Fixed paired foreground, zero parallax.
    fg = Image.open(ROOT / ("assets/mortal/foreground_night.png" if night
                            else "assets/mortal/foreground.png")).convert("RGBA")
    canvas.alpha_composite(fg.resize((W, H), Image.LANCZOS))
    # Deterministic low-density qi motes (proposed mapping, static frame).
    d = ImageDraw.Draw(canvas, "RGBA")
    count = round(2 + 20 * progress)
    rng = np.random.default_rng(7101)
    for i in range(count):
        x = W * (0.16 + 0.68 * rng.random())
        y = H * (0.80 - 0.48 * rng.random())
        r = 1.2 + (i % 3) * 0.7
        a = int(255 * (0.10 + 0.30 * progress) * rng.uniform(0.45, 1.0))
        d.ellipse([x - r * 2.4, y - r * 2.4, x + r * 2.4, y + r * 2.4],
                  fill=(195, 161, 106, a // 3))
        d.ellipse([x - r, y - r, x + r, y + r], fill=(238, 233, 218, a))
    return canvas.convert("RGB")


def centre_crop(img, ratio):
    w = round(img.height * ratio)
    x = (img.width - w) // 2
    return img.crop((x, 0, x + w, img.height))


def make_contact_sheet():
    panels = [
        (composite("male", False, 0.00), "清晨·男 0%"),
        (composite("male", False, 0.25), "清晨·男 25%"),
        (composite("male", False, 0.65), "清晨·男 65%"),
        (composite("male", False, 1.00), "清晨·男 100%*"),
        (composite("female", True, 0.65), "月夜·女 65%"),
        (centre_crop(composite("male", False, 0.65), 9 / 19.5), "9:19.5 清晨·男 65%"),
        (centre_crop(composite("female", True, 0.65), 9 / 20), "9:20 月夜·女 65%"),
    ]
    ph, gap, label_h = 640, 12, 34
    rows = [panels[:4], panels[4:]]
    widths = []
    for row in rows:
        widths.append(sum(round(p.width * ph / p.height) for p, _ in row)
                      + gap * (len(row) + 1))
    sheet = Image.new("RGB", (max(widths), gap + 2 * (ph + label_h) + gap),
                      (238, 233, 218))
    font_path = "/usr/share/fonts/opentype/noto/NotoSerifCJK-Bold.ttc"
    try:
        font = ImageFont.truetype(font_path, 20)
    except OSError:
        font = ImageFont.load_default()
    d = ImageDraw.Draw(sheet)
    y = gap
    for row in rows:
        x = gap
        for panel, label in row:
            pw = round(panel.width * ph / panel.height)
            sheet.paste(panel.resize((pw, ph), Image.LANCZOS), (x, y))
            d.text((x + 4, y + ph + 5), label, fill=(40, 59, 50), font=font)
            x += pw + gap
        y += ph + label_h + gap
    sheet.save(OUT / "preview/contact_sheet.webp", quality=88, method=6)


def periodic_noise(n, exponent, low_hz, high_hz, seed):
    """Circular (exactly loopable) spectrally shaped noise."""
    rng = np.random.default_rng(seed)
    freqs = np.fft.rfftfreq(n, 1 / SR)
    shape = np.zeros_like(freqs)
    band = (freqs >= low_hz) & (freqs <= high_hz)
    shape[band] = (freqs[band] / 1000.0) ** exponent
    # Smooth band edges in log-frequency.
    shape *= 1 / (1 + np.exp(-(np.log(np.maximum(freqs, 1)) - math.log(low_hz)) * 4))
    shape *= 1 / (1 + np.exp((np.log(np.maximum(freqs, 1)) - math.log(high_hz)) * 4))
    spectrum = shape * np.exp(1j * rng.uniform(0, 2 * np.pi, len(freqs)))
    x = np.fft.irfft(spectrum, n)
    return x / (np.std(x) + 1e-12)


def add_wrapped(buf, start_s, signal, pan=0.0):
    start = int(start_s * SR) % len(buf)
    left = math.sqrt((1 - pan) / 2) * math.sqrt(2)
    right = math.sqrt((1 + pan) / 2) * math.sqrt(2)
    idx = (start + np.arange(len(signal))) % len(buf)
    buf[idx, 0] += signal * left
    buf[idx, 1] += signal * right


def pluck(freq, seconds=6.0):
    t = np.arange(int(seconds * SR)) / SR
    y = np.zeros_like(t)
    for harmonic, amp, decay in [(1, 1.0, 1.15), (2, 0.42, 1.9),
                                 (3, 0.18, 3.0), (4, 0.07, 4.5)]:
        y += amp * np.sin(2 * np.pi * freq * harmonic * t
                          + 0.15 * harmonic) * np.exp(-decay * t)
    y *= 1 - np.exp(-t * 180)  # soft attack, no click
    return y


def chirp(f0, f1, seconds=0.32):
    t = np.arange(int(seconds * SR)) / SR
    phase = 2 * np.pi * (f0 * t + (f1 - f0) * t ** 2 / (2 * seconds))
    env = np.sin(np.pi * t / seconds) ** 2
    return np.sin(phase) * env


def make_audio(night=False):
    n = int(DURATION * SR)
    t = np.arange(n) / SR
    buf = np.zeros((n, 2))
    # Stream: brighter at dawn, darker/quieter at night. Integer-cycle LFOs.
    for ch, seed in enumerate([11, 23] if not night else [31, 47]):
        stream = periodic_noise(n, -0.55, 350, 6500 if not night else 4200, seed)
        lfo = 0.88 + 0.12 * np.sin(2 * np.pi * (3 * t / DURATION) + ch)
        buf[:, ch] += stream * lfo * (0.20 if not night else 0.15)
        wind = periodic_noise(n, -1.25, 60, 900, seed + 100)
        gust = 0.65 + 0.35 * np.sin(2 * np.pi * (2 * t / DURATION) + 1.3 + ch * 0.4)
        buf[:, ch] += wind * gust * (0.075 if not night else 0.055)
    if not night:
        for start, f0, pan in [(4.2, 3100, -0.5), (11.7, 2600, 0.45),
                               (19.4, 3400, -0.25), (28.9, 2800, 0.6),
                               (37.6, 3200, -0.55), (47.1, 2500, 0.3),
                               (55.3, 3000, -0.35)]:
            add_wrapped(buf, start, chirp(f0, f0 * 1.28, 0.30) * 0.035, pan)
            add_wrapped(buf, start + 0.42, chirp(f0 * 1.12, f0 * 0.92, 0.24) * 0.026, pan)
        notes = [(7.5, 146.83, -0.18), (16.0, 220.00, 0.12),
                 (25.5, 293.66, -0.08), (36.0, 220.00, 0.16),
                 (46.5, 174.61, -0.14), (55.0, 146.83, 0.05)]
    else:
        # Sparse crickets: pulsed high sine, wrapped so tails cross the seam.
        for start, freq, pan in [(2.0, 4200, -0.6), (13.0, 4600, 0.55),
                                 (24.0, 4000, -0.35), (35.0, 4500, 0.65),
                                 (46.0, 4300, -0.5), (56.0, 4100, 0.4)]:
            tt = np.arange(int(7 * SR)) / SR
            pulse = (0.5 + 0.5 * np.sin(2 * np.pi * 13 * tt)) ** 6
            env = np.sin(np.pi * tt / 7) ** 2
            add_wrapped(buf, start, np.sin(2 * np.pi * freq * tt) * pulse * env * 0.012, pan)
        notes = [(9.0, 110.00, -0.15), (27.0, 146.83, 0.10),
                 (44.0, 130.81, -0.08)]
    for start, freq, pan in notes:
        add_wrapped(buf, start, pluck(freq) * 0.055, pan)
    # Gentle safety ceiling; final loudness gain is applied in encode step.
    peak = np.max(np.abs(buf))
    if peak > 0.89:
        buf *= 0.89 / peak
    return buf


def write_wav(path, buf):
    pcm = np.clip(buf, -1, 1)
    frames = (pcm * 32767).astype("<i2").tobytes()
    with wave.open(str(path), "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(frames)


def loudness_lufs(path):
    out = subprocess.run(
        ["ffmpeg", "-hide_banner", "-i", str(path), "-af",
         "loudnorm=I=-18:TP=-3:LRA=11:print_format=json", "-f", "null", "-"],
        capture_output=True, text=True, check=True).stderr
    import re
    return float(re.search(r'"input_i"\s*:\s*"(-?[\d.]+)"', out).group(1))


def encode_audio(name, buf):
    tmp = OUT / f"audio/{name}.tmp.wav"
    write_wav(tmp, buf)
    measured = loudness_lufs(tmp)
    gain_db = -18.0 - measured
    # Re-render at target loudness, then verify peak stays below -3 dBFS.
    buf2 = buf * (10 ** (gain_db / 20))
    peak_db = 20 * math.log10(np.max(np.abs(buf2)) + 1e-12)
    if peak_db > -3.0:
        buf2 *= 10 ** ((-3.0 - peak_db) / 20)
    write_wav(tmp, buf2)
    subprocess.run(["ffmpeg", "-y", "-v", "error", "-i", str(tmp),
                    "-c:a", "flac", "-compression_level", "8",
                    str(OUT / f"audio/{name}_master.flac")], check=True)
    subprocess.run(["ffmpeg", "-y", "-v", "error", "-i", str(tmp),
                    "-c:a", "libmp3lame", "-b:a", "160k", "-ar", "44100",
                    "-ac", "2", str(OUT / f"audio/{name}.mp3")], check=True)
    tmp.unlink()
    print(name, "pre-gain LUFS", measured, "gain dB", round(gain_db, 2),
          "peak dBFS", round(20 * math.log10(np.max(np.abs(buf2))), 2))


def main():
    (OUT / "overlays").mkdir(parents=True, exist_ok=True)
    (OUT / "preview").mkdir(parents=True, exist_ok=True)
    (OUT / "audio").mkdir(parents=True, exist_ok=True)
    make_water()
    make_foliage()
    make_contact_sheet()
    encode_audio("ambient_mortal_dawn_loop", make_audio(night=False))
    encode_audio("ambient_mortal_night_loop", make_audio(night=True))


if __name__ == "__main__":
    main()
