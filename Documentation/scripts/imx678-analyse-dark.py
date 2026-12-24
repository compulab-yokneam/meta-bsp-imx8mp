#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
"""Measure black levels from lens-covered Bayer DNGs, ignoring fallback tags."""
import argparse
import json
from pathlib import Path

import numpy as np
import rawpy


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path, help="Selected DNGs from a lens-covered capture")
    parser.add_argument("--output", type=Path, help="Optional JSON report path")
    args = parser.parse_args()
    files = sorted(args.directory.glob("*.dng"))
    if not files:
        parser.error("No DNG files found")
    planes = {name: [] for name in ("R", "Gr", "Gb", "B")}
    metadata = []
    white_level = None
    for path in files:
        with rawpy.imread(str(path)) as raw:
            if raw.raw_pattern is None or raw.raw_pattern.shape != (2, 2):
                parser.error(f"{path}: expected a 2x2 Bayer pattern")
            if white_level is not None and raw.white_level != white_level:
                parser.error("Do not combine different RAW bit depths")
            white_level = raw.white_level
            colours = raw.color_desc.decode("ascii")
            pattern = [[colours[index] for index in row] for row in raw.raw_pattern]
            red_positions = [(y, x) for y in range(2) for x in range(2) if pattern[y][x] == "R"]
            if len(red_positions) != 1 or sum(row.count("B") for row in pattern) != 1:
                parser.error(f"{path}: expected a colour Bayer sensor")
            red_row = red_positions[0][0]
            for y in range(2):
                for x in range(2):
                    colour = pattern[y][x]
                    label = ("Gr" if y == red_row else "Gb") if colour == "G" else colour
                    if label not in planes:
                        parser.error(f"{path}: unsupported Bayer colour {colour!r}")
                    planes[label].append(raw.raw_image_visible[y::2, x::2].copy().ravel())
            metadata.append({"file": path.name, "unmeasured_dng_black_level_tags": raw.black_level_per_channel})
    # DNG white levels may describe headroom; scaling requires a full-bit-depth maximum.
    bit_depth = int(white_level).bit_length()
    if white_level != (1 << bit_depth) - 1:
        parser.error("Non-full-scale white level: determine RAW bit depth before scaling")
    report = {
        "requires_lens_covered": True,
        "frames": len(files),
        "white_level": white_level,
        "raw_bit_depth": bit_depth,
        "channels": {},
        "metadata_not_used_for_measurement": metadata,
    }
    scale = 65536.0 / (white_level + 1)
    for colour, values in planes.items():
        samples = np.concatenate(values)
        median = float(np.median(samples))
        report["channels"][colour] = {
            "raw_median": median,
            "raw_mean": float(np.mean(samples)),
            "raw_stddev": float(np.std(samples)),
            "raw_percentile_1": float(np.percentile(samples, 1)),
            "raw_percentile_99": float(np.percentile(samples, 99)),
            "zero_fraction": float(np.mean(samples == 0)),
            "saturated_fraction": float(np.mean(samples >= white_level)),
            "median_16bit_scale": round(median * scale),
        }
    text = json.dumps(report, indent=2)
    print(text)
    if args.output:
        args.output.write_text(text + "\n")


if __name__ == "__main__":
    main()
