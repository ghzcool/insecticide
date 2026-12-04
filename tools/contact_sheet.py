"""Сборка контактного листа из сгенерированных вариантов.

    python tools/contact_sheet.py art/gen/*.png -o out/sheet.png --cols 3
"""

from __future__ import annotations

import argparse
import json
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]


def load_font(size: int = 18):
    for name in ("segoeui.ttf", "arial.ttf"):
        try:
            return ImageFont.truetype(name, size)
        except OSError:
            continue
    return ImageFont.load_default()


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("files", nargs="+")
    ap.add_argument("-o", "--out", default=str(ROOT / "out" / "sheet.png"))
    ap.add_argument("--cols", type=int, default=3)
    ap.add_argument("--thumb", type=int, default=480)
    args = ap.parse_args()

    paths = [Path(p) for p in args.files]
    if not paths:
        raise SystemExit("нет файлов")

    thumbs = []
    for p in paths:
        im = Image.open(p).convert("RGB")
        w, h = im.size
        nh = int(args.thumb * h / w)
        thumbs.append((p, im.resize((args.thumb, nh), Image.LANCZOS)))

    cols = max(1, args.cols)
    rows = (len(thumbs) + cols - 1) // cols
    cell_h = max(t.size[1] for _, t in thumbs) + 34
    sheet = Image.new("RGB", (cols * args.thumb, rows * cell_h), (20, 24, 26))
    draw = ImageDraw.Draw(sheet)
    font = load_font(16)

    for i, (p, t) in enumerate(thumbs):
        x = (i % cols) * args.thumb
        y = (i // cols) * cell_h
        sheet.paste(t, (x, y))
        draw.text((x + 8, y + t.size[1] + 8), p.stem[:42], fill=(214, 228, 224), font=font)

    out = Path(args.out)
    out.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(out, quality=92)
    print(json.dumps({"ok": True, "out": str(out), "tiles": len(thumbs)}, ensure_ascii=False))


if __name__ == "__main__":
    main()
