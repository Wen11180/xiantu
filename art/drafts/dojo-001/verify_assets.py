#!/usr/bin/env python3
"""Verify DOJO-001-R1 draft image bytes, geometry and paired foregrounds."""

import argparse
import hashlib
import io
import json
import math
from pathlib import Path

import numpy as np
from PIL import Image, ImageCms

HERE = Path(__file__).resolve().parent
BASE_DAY_SHA = "e7f46f2cd12a972d0a9257b2b6f9e6e86fc82f2245c06ea3dbdfc75bd669fefd"
BASE_DAY_PATH = "assets/mortal/background.webp"
NIGHT_PATH = "optional/background-night.webp"
DAY_FG_LOW = "optional/foreground-720x1280.png"
NIGHT_FG_LOW = "optional/foreground-night-720x1280.png"
FULL_FG = "assets/mortal/foreground.png"
CHARACTERS = ("male_mortal", "female_mortal")

CONTRACT = {
    BASE_DAY_PATH: ((1440, 2560), "RGB", "WEBP", 800_000),
    "assets/characters/male_mortal.png": ((1080, 1920), "RGBA", "PNG", 1_200_000),
    "assets/characters/female_mortal.png": ((1080, 1920), "RGBA", "PNG", 1_200_000),
    FULL_FG: ((1440, 2560), "RGBA", "PNG", 600_000),
    "assets/shared/mist.png": ((1024, 1024), "RGBA", "PNG", 400_000),
    NIGHT_PATH: ((1440, 2560), "RGB", "WEBP", 800_000),
    DAY_FG_LOW: ((720, 1280), "RGBA", "PNG", 600_000),
    NIGHT_FG_LOW: ((720, 1280), "RGBA", "PNG", 600_000),
}


def require(condition, context):
    if not condition:
        raise ValueError(context)


def digest(data):
    return hashlib.sha256(data).hexdigest()


def open_checked(root, rel, record):
    size, mode, fmt, limit = CONTRACT[rel]
    data = (root / rel).read_bytes()
    require(len(data) == record["file_bytes"] and len(data) <= limit, f"{rel}: byte count")
    require(digest(data) == record["sha256"], f"{rel}: SHA-256 mismatch")
    require(record["status"] == "draft", f"{rel}: draft status")
    require(record["license"] is None and record["license_status"] == "pending_user_review",
            f"{rel}: license status")
    with Image.open(io.BytesIO(data)) as im:
        require((im.size, im.mode, im.format) == (size, mode, fmt), f"{rel}: format or size")
        profile = ImageCms.ImageCmsProfile(io.BytesIO(im.info["icc_profile"]))
        require("srgb" in ImageCms.getProfileName(profile).lower(), f"{rel}: ICC sRGB")
        if mode == "RGBA":
            require(data[:8] == b"\x89PNG\r\n\x1a\n" and data[24:26] == b"\x08\x06",
                    f"{rel}: IHDR must be 8-bit truecolor with alpha")
            a = np.asarray(im.getchannel("A"))
            require(np.any(a == 0) and np.any((a > 0) & (a < 255)), f"{rel}: alpha coverage")
        return im.copy()


def foreground_masks(size):
    w, h = size
    y, x = np.ogrid[:h, :w]
    x = x / w
    y = y / h
    core = (x >= .20) & (x <= .80) & (y >= .20) & (y <= .78)
    sides = (x < .18) | (x > .82)
    corners = ((x < .33) | (x > .67)) & ((y < .15) | (y > .85))
    return core, sides | corners


def verify_foreground(images):
    result = {}
    for rel in (FULL_FG, DAY_FG_LOW, NIGHT_FG_LOW):
        im = images[rel]
        core, allowed = foreground_masks(im.size)
        a = np.asarray(im.getchannel("A"))
        n_core = int(np.count_nonzero(a[core]))
        n_outside = int(np.count_nonzero(a[~allowed]))
        require(n_core == 0 and n_outside == 0, f"{rel}: foreground encroaches")
        result[rel] = {"core_pixels": int(core.sum()), "core_nonzero_alpha": n_core,
                       "outside_permitted_nonzero_alpha": n_outside}
    base_alpha = images[FULL_FG].getchannel("A")
    sampled_alpha = np.asarray(base_alpha.resize((720, 1280), Image.Resampling.BOX)).copy()
    _, allowed = foreground_masks((720, 1280))
    sampled_alpha[~allowed] = 0
    for bg, overlay in ((BASE_DAY_PATH, DAY_FG_LOW), (NIGHT_PATH, NIGHT_FG_LOW)):
        bg_small = images[bg].resize((720, 1280), Image.Resampling.BOX)
        fg = np.asarray(images[overlay])
        require(np.array_equal(fg[:, :, 3], sampled_alpha), f"{overlay}: alpha misregistered")
        mask = sampled_alpha > 0
        delta = np.abs(fg[:, :, :3][mask].astype(int) - np.asarray(bg_small)[mask].astype(int))
        require(delta.max() == 0, f"{overlay}: RGB misregistered against {bg}")
        composite = Image.alpha_composite(bg_small.convert("RGBA"), images[overlay]).convert("RGB")
        require(np.array_equal(np.asarray(composite), np.asarray(bg_small)),
                f"{overlay}: changes scene pixels at the native working size")
        result[overlay]["max_paired_rgb_error_at_nonzero_alpha"] = int(delta.max())
        result[overlay]["same_alpha_as_2x2_box_reference"] = True
        result[overlay]["native_composite_changed_pixels"] = 0
    return result


def verify_anchors(root, images):
    anchors = json.loads((root / "anchors.json").read_text())
    require(anchors["ground_world"] == [.5, .72], "ground anchor moved")
    require(anchors["reference_canvas_px"] == [1440, 2560], "unexpected anchor canvas")
    require(anchors["crop_views"]["9:16"]["source_x_px"] == [0, 1440], "9:16 crop")
    require(anchors["crop_views"]["9:19.5"]["source_x_px"] == [129, 1311], "9:19.5 crop")
    require(anchors["crop_views"]["9:20"]["source_x_px"] == [144, 1296], "9:20 crop")
    require(anchors["night_pair"]["foreground"] == NIGHT_FG_LOW, "night foreground binding")
    require(anchors["night_pair"]["apply_global_night_tint_again"] is False, "duplicate night tint")
    height_fraction = anchors["actor_texture_height_of_viewport"]
    require(height_fraction == .42, "actor texture scale differs from R0")
    result = {}
    for name in CHARACTERS:
        item = anchors["character_measurements"][name]
        im = images[f"assets/characters/{name}.png"]
        bbox = im.getbbox(alpha_only=True)
        require(list(bbox) == item["alpha_bbox_xyxy_px"], f"{name}: stale alpha bounds")
        require(bbox[3] == 1766, f"{name}: visible hem is off the shared seat")
        require(abs((bbox[0] + bbox[2]) / 2 - 540) <= 1, f"{name}: actor off-center")
        local_bottom = bbox[3] / im.height
        require(item["ground_local_normalized"] == [.5, local_bottom], f"{name}: texture ground")
        require(math.isclose(anchors["actor_texture_top_normalized"] + height_fraction * local_bottom, .72),
                f"{name}: world ground")
        x, y = item["glow_pixel_xy"]
        require(im.getpixel((x, y))[3] >= 220, f"{name}: glow mark is off the body")
        nx = .5 + (x / im.width - .5) * height_fraction
        ny = .72 + (y / im.height - local_bottom) * height_fraction
        require(np.allclose(item["glow_world_anchor"], [nx, ny], atol=1e-9), f"{name}: glow transform")
        require(np.allclose(anchors["dantian_world_effect_anchor"][name], [nx, ny], atol=1e-9),
                f"{name}: duplicate anchor disagrees")
        require(np.allclose(anchors["dantian_flutter_alignment"][name], [2 * nx - 1, 2 * ny - 1], atol=1e-9),
                f"{name}: alignment transform")
        result[name] = {"bbox": list(bbox), "glow_anchor": [nx, ny],
                        "glow_pixel_alpha": im.getpixel((x, y))[3],
                        "visible_height_fraction": (bbox[3] - bbox[1]) * height_fraction / im.height}
        require(math.isclose(result[name]["visible_height_fraction"], item["visible_height_fraction_of_scene"]),
                f"{name}: visible height")
    return result


def sample_rgb(im, box):
    x0, y0, x1, y1 = box
    return np.asarray(im.crop((round(x0 * im.width), round(y0 * im.height),
                               round(x1 * im.width), round(y1 * im.height))), dtype=float)


def luma_median(im, box):
    return float(np.median(sample_rgb(im, box) @ [0.2126, 0.7152, 0.0722]))


def contrast(im, center, left, right):
    median_l, median_r = luma_median(im, left), luma_median(im, right)
    return luma_median(im, center) - (median_l + median_r) * .5


def verify_lighting(images):
    day, night = images[BASE_DAY_PATH], images[NIGHT_PATH]
    prior_sun = ((.187, .239, .211, .252), (.145, .239, .163, .252), (.238, .239, .257, .252))
    new_moon = ((.617, .124, .633, .132), (.576, .124, .594, .132), (.658, .124, .675, .132))
    solar_before = contrast(day, *prior_sun)
    solar_after = contrast(night, *prior_sun)
    lunar_after = contrast(night, *new_moon)
    require(solar_before > 10 and abs(solar_after) < 4, "prior sun contrast remains in night candidate")
    require(lunar_after > 50, "new moon has no local luminance contrast")
    keys = ("left_pane_warmth_p95", "right_pane_warmth_p95", "roof_warmth_p95")
    areas = ((.686, .526, .726, .543), (.757, .525, .799, .543), (.704, .490, .762, .519))
    values = []
    for area in areas:
        rgb = sample_rgb(night, area)
        values.append(round(float(np.percentile(rgb[:, :, 0] - rgb[:, :, 2], 95)), 2))
    require(min(values[:2]) >= values[-1] + 25, "warmth spills beyond the glazing test region")
    return {"old_sun_luma_contrast_day":round(solar_before,2),
            "old_sun_luma_contrast_night":round(solar_after,2),
            "moon_luma_contrast_night":round(lunar_after,2),
            **dict(zip(keys,values))}


def verify_source(root, metadata):
    source_hashes = {record["path"]: record["sha256"] for record in metadata["source_ledger"]}
    for item in metadata["assets"]:
        source = item["source"]
        source_hashes[source["original_file"]] = source["original_sha256"]
    for record in metadata["optional_runtime_derivatives"]:
        for source in record["inputs"]:
            source_hashes[source["path"]] = source["sha256"]
    source_hashes.update(metadata["unchanged_since_base"])
    for rel, sha in source_hashes.items():
        require(digest((root / rel).read_bytes()) == sha, f"{rel}: source hash")
    require(source_hashes[BASE_DAY_PATH] == BASE_DAY_SHA, "accepted dawn bytes changed")
    return {"checked_unique_files": len(source_hashes), "immutable_dawn_sha256": BASE_DAY_SHA}


def verify(root):
    metadata = json.loads((root / "asset-metadata.json").read_text())
    records = metadata["assets"] + metadata["optional_runtime_derivatives"]
    indexed = {entry["delivery_path"]: entry for entry in records}
    require(len(records) == len(CONTRACT) and indexed.keys() == CONTRACT.keys(),
            "unexpected delivery inventory")
    images = {rel: open_checked(root, rel, indexed[rel]) for rel in CONTRACT}
    mist = np.asarray(images["assets/shared/mist.png"])
    require(np.array_equal(mist[:, 0], mist[:, -1]), "mist horizontal seam")
    return {
        "task":"DOJO-001-R1",
        "status":"pass",
        "required_and_optional_images":{rel:{"sha256":indexed[rel]["sha256"],
            "file_bytes":indexed[rel]["file_bytes"],"size_px":indexed[rel]["size_px"]} for rel in CONTRACT},
        "provenance":verify_source(root,metadata),
        "foreground_registration":verify_foreground(images),
        "anchor_geometry":verify_anchors(root, images),
        "lighting_sample_checks":verify_lighting(images),
        "mist_horizontal_edge_max_rgba_difference":0,
        "unverified":["Flutter rendering","physical device peak memory","commercial asset license",
                      "independent visual approval","front-view cultivation page placement"],
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root",type=Path,default=HERE,help="draft directory containing metadata")
    parser.add_argument("--write-json",type=Path,help="also write a machine-readable validation report")
    args = parser.parse_args()
    try:
        result = verify(args.root)
    except (OSError, ValueError, KeyError, IndexError) as err:
        parser.exit(1,f"FAIL: {err}\n")
    body = json.dumps(result, ensure_ascii=False, indent=2) + "\n"
    if args.write_json is not None:
        args.write_json.write_text(body)
    print(body,end="")


if __name__ == "__main__":
    main()
