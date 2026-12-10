#!/usr/bin/env python3
"""Verify the MOTION-001 draft package. Run from the repository root.

Default checks are dependency-light: manifest hashes/sizes, PNG headers,
layer-spec JSON, decoded-texture budget, and ffprobe audio metadata.
Use --audio-deep to also decode MP3s and report seam/loudness metrics
(requires ffmpeg and NumPy).
"""
from __future__ import annotations

import argparse
import hashlib
import json
import re
import struct
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[4]
DRAFT = ROOT / "art/drafts/motion-001"


def sha256(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def png_info(path: Path):
    data = path.read_bytes()[:33]
    if data[:8] != b"\x89PNG\r\n\x1a\n" or data[12:16] != b"IHDR":
        raise ValueError(f"not a PNG: {path}")
    width, height = struct.unpack(">II", data[16:24])
    bit_depth, color_type = data[24], data[25]
    return width, height, bit_depth, color_type


def probe(path: Path):
    out = subprocess.check_output(
        ["ffprobe", "-v", "error", "-show_entries",
         "format=duration,size:stream=codec_name,sample_rate,channels,bit_rate",
         "-of", "json", str(path)], text=True)
    return json.loads(out)


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--audio-deep", action="store_true")
    args = ap.parse_args()
    errors = []

    manifest = json.loads((DRAFT / "draft_manifest.json").read_text())
    if manifest.get("status") != "draft":
        errors.append("draft_manifest status is not draft")
    for entry in manifest["files"]:
        path = ROOT / entry["path"]
        if entry["status"] == "missing":
            if path.exists():
                errors.append(f"marked missing but exists: {entry['path']}")
            continue
        if not path.exists():
            errors.append(f"missing file: {entry['path']}")
            continue
        if path.stat().st_size != entry["bytes"]:
            errors.append(f"size mismatch: {entry['path']}")
        if sha256(path) != entry["sha256"]:
            errors.append(f"sha256 mismatch: {entry['path']}")

    for rel, expected in {
        "overlays/water_shimmer.png": (384, 640),
        "overlays/foliage_dapple.png": (512, 472),
    }.items():
        w, h, depth, colour = png_info(DRAFT / rel)
        print(rel, f"{w}x{h}", f"bit_depth={depth}", f"color_type={colour}",
              f"decoded_rgba8={w*h*4}")
        if (w, h) != expected or depth != 8 or colour != 6:
            errors.append(f"unexpected PNG format: {rel}")

    spec = json.loads((DRAFT / "layer_spec.json").read_text())
    perf = spec["performance_estimate"]
    print("estimated steady-state RGBA8 bytes:",
          perf["estimated_steady_state_rgba8_bytes"])
    if perf["estimated_steady_state_rgba8_bytes"] > perf["budget_bytes_decimal_mb_36"]:
        errors.append("estimated texture budget exceeded")
    if any(layer.get("status") == "approved" for layer in spec["layers"]):
        errors.append("a layer is incorrectly marked approved")

    for rel in ["audio/ambient_mortal_dawn_loop.mp3",
                "audio/ambient_mortal_night_loop.mp3"]:
        info = probe(DRAFT / rel)
        stream, fmt = info["streams"][0], info["format"]
        print(rel, stream["codec_name"], stream["sample_rate"],
              stream["channels"], stream["bit_rate"], fmt["duration"])
        if not (45 <= float(fmt["duration"]) <= 90):
            errors.append(f"duration out of range: {rel}")
        if int(stream["sample_rate"]) != 44100 or int(stream["channels"]) != 2:
            errors.append(f"sample rate/channels mismatch: {rel}")
        if not (128000 <= int(stream["bit_rate"]) <= 192000):
            errors.append(f"bitrate out of range: {rel}")
        if int(fmt["size"]) > 3_000_000:
            errors.append(f"MP3 over 3 MB: {rel}")

    if args.audio_deep:
        import numpy as np
        for rel in ["audio/ambient_mortal_dawn_loop.mp3",
                    "audio/ambient_mortal_night_loop.mp3"]:
            path = DRAFT / rel
            raw = subprocess.check_output(
                ["ffmpeg", "-v", "error", "-i", str(path), "-f", "f32le",
                 "-ac", "2", "-ar", "44100", "-"])
            x = np.frombuffer(raw, dtype="<f4").reshape(-1, 2)
            seam = np.abs(x[0] - x[-1])
            p999 = np.percentile(np.abs(np.diff(x, axis=0)), 99.9, axis=0)
            print(rel, "decoded_samples", len(x), "seam", seam.tolist(),
                  "adjacent_p99.9", p999.tolist())
            if np.any(seam > p999):
                errors.append(f"seam discontinuity above p99.9: {rel}")
            out = subprocess.run(
                ["ffmpeg", "-hide_banner", "-i", str(path), "-af",
                 "loudnorm=I=-18:TP=-3:LRA=11:print_format=json",
                 "-f", "null", "-"], capture_output=True, text=True).stderr
            lufs = float(re.search(r'"input_i"\s*:\s*"(-?[\d.]+)"', out).group(1))
            peak = float(re.search(r'"input_tp"\s*:\s*"(-?[\d.]+)"', out).group(1))
            print(rel, "LUFS", lufs, "true_peak_dbtp", peak)
            if abs(lufs + 18) > 0.5 or peak > -3:
                errors.append(f"loudness/peak out of tolerance: {rel}")

    if errors:
        print("FAIL")
        for e in errors:
            print("-", e)
        return 1
    print("PASS")
    return 0


if __name__ == "__main__":
    sys.exit(main())
