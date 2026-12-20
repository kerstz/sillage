#!/usr/bin/env python3
"""Writes twelve abstract covers (SVG), drawn from a fixed seed: no third-party artwork."""

import random
import sys
from pathlib import Path

PALETTES = [
    ("#0b3c49", "#f2b880", "#e26d5c"),
    ("#1d3557", "#a8dadc", "#f1faee"),
    ("#5f0f40", "#fb8b24", "#e36414"),
    ("#264653", "#2a9d8f", "#e9c46a"),
    ("#14213d", "#fca311", "#e5e5e5"),
    ("#3d405b", "#e07a5f", "#f4f1de"),
    ("#233d4d", "#fe7f2d", "#a1c181"),
    ("#582f0e", "#c2c5aa", "#936639"),
    ("#012a4a", "#61a5c2", "#a9d6e5"),
    ("#6b2737", "#e08e45", "#f8f4a6"),
    ("#1b4332", "#95d5b2", "#d8f3dc"),
    ("#22223b", "#c9ada7", "#f2e9e4"),
]


def circles(r, a, b):
    x, y = r.randint(150, 450), r.randint(150, 450)
    return "".join(f'<circle cx="{x}" cy="{y}" r="{s}" fill="{a if i % 2 else b}"/>' for i, s in enumerate((250, 180, 115, 55)))


def waves(r, a, b):
    out = ""
    for i in range(5):
        y, k = 190 + i * 85, r.randint(60, 150)
        out += f'<path d="M0 {y} C150 {y - k} 300 {y + k} 600 {y - k // 2} V600 H0 Z" fill="{a if i % 2 else b}" opacity="0.85"/>'
    return out


def blocks(r, a, b):
    w = r.randint(180, 330)
    return f'<rect x="60" y="60" width="{w}" height="480" fill="{a}"/><circle cx="{w + 60}" cy="{r.randint(200, 400)}" r="160" fill="{b}" opacity="0.92"/>'


def main(folder):
    folder.mkdir(parents=True, exist_ok=True)
    for i, (bg, a, b) in enumerate(PALETTES):
        r = random.Random(i + 7)  # noqa: S311 (seeded drawing, not cryptography)
        art = (circles, waves, blocks)[i % 3](r, a, b)
        (folder / f"p{i}.svg").write_text(
            f'<svg xmlns="http://www.w3.org/2000/svg" width="600" height="600" viewBox="0 0 600 600"><rect width="600" height="600" fill="{bg}"/>{art}</svg>\n'
        )


if __name__ == "__main__":
    main(Path(sys.argv[1]))
