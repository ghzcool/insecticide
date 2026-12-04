"""Ð¡Ð±Ð¾Ñ€ÐºÐ° Ð°Ñ‚Ð»Ð°ÑÐ° Ð¸Ð· Ð¾Ñ‚Ð´ÐµÐ»ÑŒÐ½Ñ‹Ñ… Ð²Ð¸Ð´Ð¾Ð²: Ð½Ð¾Ñ€Ð¼Ð°Ð»Ð¸Ð·ÑƒÐµÑ‚ Ð¼Ð°ÑÑˆÑ‚Ð°Ð± Ð¸ ÑÑ‚Ð°Ð²Ð¸Ñ‚ Ð² ÑÐµÑ‚ÐºÑƒ.

    python tools/build_atlas.py front.png left.png back.png right.png -o art/atlas/base_human.png
"""

from __future__ import annotations

import argparse
from pathlib import Path

import numpy as np
from PIL import Image


def bg_color(im: Image.Image) -> tuple[int, int, int]:
    a = np.asarray(im.convert("RGB"))
    border = np.concatenate([a[0:4].reshape(-1, 3), a[-4:].reshape(-1, 3), a[:, 0:4].reshape(-1, 3), a[:, -4:].reshape(-1, 3)])
    return tuple(int(v) for v in np.median(border, axis=0))


def trim(im: Image.Image, tol: int = 22) -> Image.Image:
    a = np.asarray(im.convert("RGB")).astype(np.int16)
    bg = np.array(bg_color(im), dtype=np.int16)
    mask = np.abs(a - bg).sum(axis=2) > tol
    ys, xs = np.where(mask)
    if len(xs) == 0:
        return im
    return im.crop((int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1))


def key_bg(im: Image.Image, tol: int = 30, feather: int = 45) -> Image.Image:
    im = im.convert("RGBA")
    a = np.asarray(im).astype(np.int16)
    bg = np.array([a[0, 0, 0], a[0, 0, 1], a[0, 0, 2]], dtype=np.int16)
    dist = np.abs(a[:, :, :3] - bg).sum(axis=2)
    a[:, :, 3] = (np.clip((dist - tol) / feather, 0, 1) * 255).astype(np.uint8)
    return Image.fromarray(a.astype(np.uint8), "RGBA")


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("views", nargs=4, help="front left back right")
    ap.add_argument("-o", "--out", required=True)
    ap.add_argument("--cell", type=int, default=512)
    ap.add_argument("--pad", type=int, default=18)
    args = ap.parse_args()

    cell = args.cell
    canvas = Image.new("RGB", (cell * 2, cell * 2), (128, 128, 128))

    for i, path in enumerate(args.views):
        src = Image.open(path).convert("RGBA")
        bg = bg_color(src)
        fig = trim(key_bg(src))
        # Ð²Ñ‹ÑÐ¾Ñ‚Ð° Ñ„Ð¸Ð³ÑƒÑ€Ñ‹ â€” 92% ÐºÐ»ÐµÑ‚ÐºÐ¸ Ñ ÑƒÑ‡Ñ‘Ñ‚Ð¾Ð¼ Ð¾Ñ‚ÑÑ‚ÑƒÐ¿Ð°
        target_h = cell - args.pad * 2
        w = max(1, round(fig.width * target_h / fig.height))
        fig = fig.resize((w, target_h), Image.LANCZOS)

        tile = Image.new("RGB", (cell, cell), bg)
        x = (cell - w) // 2
        y = cell - args.pad - target_h
        tile.paste(fig, (x, y), fig)

        gx, gy = (i % 2) * cell, (i // 2) * cell
        canvas.paste(tile, (gx, gy))

    out = Path(args.out)
    out.parent.mkdir(parents=True, exist_ok=True)
    canvas.save(out)
    print(f"atlas -> {out}  ({canvas.width}x{canvas.height})")


if __name__ == "__main__":
    main()

