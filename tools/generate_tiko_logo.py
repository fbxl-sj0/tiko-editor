#!/usr/bin/env python3
"""
Project: Tiko Editor
File: generate_tiko_logo.py
Purpose: Produce the stable-gfxlib BMP copy of Tiko's existing logo.
Responsibilities: Preserve RGBA pixels and alpha while changing the container.
This file intentionally does not draw or redesign the application logo.
"""

from pathlib import Path

from PIL import Image


def main():
    image_directory = Path(__file__).resolve().parents[1] / "src" / "Images"
    with Image.open(image_directory / "app.png") as logo:
        logo.convert("RGBA").save(image_directory / "app.bmp")


if __name__ == "__main__":
    main()

# end of generate_tiko_logo.py
