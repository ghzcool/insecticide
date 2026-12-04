"""Нарезка атласа на клетки + вырезание фона.

    python tools/slice_atlas.py atlas.png --rows 2 --cols 2 --trim --out art/atlas/sliced/officer
    python tools/slice_atlas.py sheet.png --rows 1 --cols 4 --key-local --trim --out art/atlas/cells

Режимы фона:
    --key-local   выращивание области от краёв (лучше для градиентного фона)
    --key-bg      по цвету угла, простая заливка
"""

from __future__ import annotations

import argparse
from pathlib import Path

import numpy as np
from PIL import Image


def key_local(im: Image.Image, delta: int = 14) -> Image.Image:
    """Фон определяется как область, связная с краем и гладкая по цвету."""
    im = im.convert("RGBA")
    a = np.asarray(im).astype(np.int16)
    h, w, _ = a.shape
    alpha = np.full((h, w), 255, np.uint8)
    seen = np.zeros((h, w), bool)
    stack = [(y, x) for x in range(w) for y in (0, h - 1)]
    stack += [(y, x) for y in range(h) for x in (0, w - 1)]

    while stack:
        y, x = stack.pop()
        if y < 0 or x < 0 or y >= h or x >= w or seen[y, x]:
            continue
        seen[y, x] = True
        alpha[y, x] = 0
        cur = a[y, x, :3]
        for ny, nx in ((y + 1, x), (y - 1, x), (y, x + 1), (y, x - 1)):
            if 0 <= ny < h and 0 <= nx < w and not seen[ny, nx]:
                if np.abs(a[ny, nx, :3] - cur).sum() <= delta:
                    stack.append((ny, nx))

    out = a.astype(np.uint8)
    out[:, :, 3] = alpha
    return Image.fromarray(out, "RGBA")


def key_bg(im: Image.Image, tol: int = 18, feather: int = 26) -> Image.Image:
    im = im.convert("RGBA")
    a = np.asarray(im).astype(np.int16)
    bg = np.array([a[0, 0, 0], a[0, 0, 1], a[0, 0, 2]], dtype=np.int16)
    dist = np.abs(a[:, :, :3] - bg).sum(axis=2)
    a[:, :, 3] = (np.clip((dist - tol) / feather, 0, 1) * 255).astype(np.uint8)
    return Image.fromarray(a.astype(np.uint8), "RGBA")


def trim_alpha(im: Image.Image) -> Image.Image:
    a = np.asarray(im)
    alpha = a[:, :, 3] if a.shape[2] == 4 else np.full(a.shape[:2], 255)
    ys, xs = np.where(alpha > 8)
    if len(xs) == 0:
        return im
    return im.crop((int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1))


def key_dark(im: Image.Image, lo: int = 26, hi: int = 52) -> Image.Image:
    """Фон по яркости: тёмный фон, светлый объект."""
    im = im.convert("RGBA")
    a = np.asarray(im).astype(np.float32)
    luma = a[:, :, :3].max(axis=2)
    alpha = np.clip((luma - lo) / max(1, hi - lo), 0, 1) * 255
    a[:, :, 3] = alpha
    return Image.fromarray(a.astype(np.uint8), "RGBA")


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("atlas")
    ap.add_argument("--rows", type=int, default=2)
    ap.add_argument("--cols", type=int, default=2)
    ap.add_argument("--out", required=True, help="префикс пути для клеток")
    ap.add_argument("--key-local", action="store_true")
    ap.add_argument("--key-bg", action="store_true")
    ap.add_argument("--key-dark", action="store_true")
    ap.add_argument("--trim", action="store_true")
    ap.add_argument("--names", default="", help="через запятую: front,left,back,right")
    args = ap.parse_args()

    im = Image.open(args.atlas)
    w, h = im.size
    cw, ch = w // args.cols, h // args.rows
    names = [n.strip() for n in args.names.split(",") if n.strip()]

    out = Path(args.out)
    out.parent.mkdir(parents=True, exist_ok=True)

    idx = 0
    for r in range(args.rows):
        for c in range(args.cols):
            cell = im.crop((c * cw, r * ch, (c + 1) * cw, (r + 1) * ch))
            if args.key_local:
                cell = key_local(cell)
            if args.key_bg:
                cell = key_bg(cell)
            if args.key_dark:
                cell = key_dark(cell)
            if args.trim:
                cell = trim_alpha(cell)
            suffix = names[idx] if idx < len(names) else f"{r}_{c}"
            path = out.parent / f"{out.name}_{suffix}.png"
            cell.save(path)
            print(f"{path}  {cell.width}x{cell.height}")
            idx += 1


if __name__ == "__main__":
    main()
