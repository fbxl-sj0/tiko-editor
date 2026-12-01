#!/usr/bin/env python3
"""
Project: Tiko Editor Visual Checks
File: compare_tiko_screenshots.py
Purpose: Pair the saved Windows references with real native widget captures.
Responsibilities: Read capture bounds, preserve full-size pairs, and make an overview.
This file intentionally does not run the editor, change references, or score fidelity.
"""

import argparse
from pathlib import Path

from PIL import Image, ImageDraw


# Each reference is a screen or popup from the original screenshot session.
REFERENCE_CAPTURES = (
    ("071126", "menu-0", "File menu"),
    ("071207", "menu-1", "Edit menu"),
    ("071230", "menu-2", "Search menu"),
    ("071254", "menu-3", "View menu"),
    ("071317", "menu-4", "Project menu"),
    ("071338", "menu-5", "Compile menu"),
    ("071401", "menu-6", "Debug menu"),
    ("071425", "menu-7", "Help menu"),
    ("071501", "editor-help", "Editor help"),
    ("071525", "about", "About"),
    ("071603", "user-tools", "User Tools"),
    ("071633", "options-0", "General Options"),
    ("071651", "options-1", "Code Editor"),
    ("071711", "options-2", "Code completion"),
    ("071734", "options-3", "Themes and Fonts"),
    ("071752", "options-4", "Compiler Setup"),
    ("071814", "options-5", "Localization"),
    ("071853", "options-7", "Windows API Keywords"),
    ("071916", "build-configurations", "Build Configurations"),
    ("071940", "keyboard-shortcuts", "Keyboard Shortcuts"),
    ("072017", "new-project", "New Project"),
)


def reference_bounds(image, capture_name):
    """Remove the desktop around the original popup without rescaling it."""
    pixels = image.load()
    if capture_name.startswith("menu-"):
        background = (53, 59, 69)
        rows = []
        for y in range(image.height):
            columns = [x for x in range(image.width) if pixels[x, y] == background]
            if len(columns) > image.width // 4:
                rows.append((y, min(columns), max(columns)))
        if not rows:
            raise ValueError("reference menu surface was not found")
        return min(row[1] for row in rows), rows[0][0], max(row[2] for row in rows) + 1, rows[-1][0] + 1

    if capture_name == "editor-help":
        # The saved help capture includes the editor behind its separate window.
        # These are that window's recorded bounds in the original 1060x734 image.
        return 269, 137, 1055, 730

    mask = Image.new("L", image.size)
    mask.putdata([255 if min(pixel) >= 220 else 0 for pixel in image.get_flattened_data()])
    bounds = mask.getbbox()
    if bounds is None:
        raise ValueError("reference dialog surface was not found")
    return bounds


def native_capture(directory, name):
    path = directory / (name + ".bmp")
    with Image.open(path) as source:
        image = source.convert("RGB")
    rectangle = (directory / (name + ".rect")).read_text().strip().split(",")
    if len(rectangle) != 4:
        raise ValueError(f"invalid widget bounds for {name}")
    x, y, width, height = map(int, rectangle)
    if x < 0 or y < 0 or width < 1 or height < 1 or x + width > image.width or y + height > image.height:
        raise ValueError(f"widget bounds leave the captured viewport for {name}")
    return image, image.crop((x, y, x + width, y + height))


def make_pair(reference, native, title):
    width = reference.width + native.width + 36
    height = max(reference.height, native.height) + 48
    pair = Image.new("RGB", (width, height), (224, 224, 224))
    draw = ImageDraw.Draw(pair)
    draw.text((12, 6), title + " | Reference", fill="black")
    draw.text((reference.width + 24, 6), "Native", fill="black")
    pair.paste(reference, (12, 30))
    pair.paste(native, (reference.width + 24, 30))
    return pair


def main():
    repository = Path(__file__).resolve().parents[1]
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--captures", required=True, type=Path, help="BMP and .rect output from tiko_dialog_smoke")
    parser.add_argument("--output", type=Path, default=repository / "screenshots" / "native")
    arguments = parser.parse_args()
    pairs_directory = arguments.output / "comparisons"
    pairs_directory.mkdir(parents=True, exist_ok=True)
    overview = Image.new("RGB", (1500, 7 * 310), (224, 224, 224))
    draw = ImageDraw.Draw(overview)

    for index, (reference_id, capture_name, title) in enumerate(REFERENCE_CAPTURES):
        reference_path = repository / "screenshots" / "tiko_shots" / f"Screenshot 2026-10-01 {reference_id}.png"
        with Image.open(reference_path) as source:
            reference = source.convert("RGB")
        reference = reference.crop(reference_bounds(reference, capture_name))
        complete_native, native = native_capture(arguments.captures, capture_name)
        complete_native.save(arguments.output / (capture_name + ".png"))
        pair = make_pair(reference, native, title)
        pair.save(pairs_directory / (capture_name + ".png"))
        pair.thumbnail((488, 276))
        x = index % 3 * 500
        y = index // 3 * 310
        draw.text((x + 8, y + 7), title, fill="black")
        overview.paste(pair, (x + (500 - pair.width) // 2, y + 25))

    overview.save(arguments.output / "comparison-overview.png")
    print(f"Saved all {len(REFERENCE_CAPTURES)} reference pairs to {pairs_directory}")


if __name__ == "__main__":
    main()

# end of compare_tiko_screenshots.py
