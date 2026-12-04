"""Сборка демо-уровня из нарезанных клеток атласов.

    python tools/render_level.py art/levels/demo_warehouse.json -o out/level_demo.png
"""

from __future__ import annotations

import argparse
import json
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
SLICED = ROOT / "art" / "atlas" / "sliced"

C_BG = (20, 24, 26)
C_PANEL = (22, 27, 29)
C_GRID = (58, 68, 63)
C_TEXT = (214, 228, 224)
C_MUTED = (140, 133, 120)
C_AMBER = (242, 160, 61)


def font(size: int, bold: bool = False):
    name = "segoeuib.ttf" if bold else "segoeui.ttf"
    try:
        return ImageFont.truetype(name, size)
    except OSError:
        return ImageFont.load_default()


def load(name: str) -> Image.Image:
    path = SLICED / f"{name}.png"
    if not path.exists():
        raise FileNotFoundError(f"нет клетки: {path}")
    return Image.open(path).convert("RGBA")


def paste_bottom(canvas: Image.Image, sprite: Image.Image, cx: int, cy_bottom: int, height: int) -> None:
    w = max(1, round(sprite.width * height / sprite.height))
    s = sprite.resize((w, height), Image.LANCZOS)
    canvas.alpha_composite(s, (cx - w // 2, cy_bottom - height))


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("layout")
    ap.add_argument("-o", "--out", default=str(ROOT / "out" / "level_demo.png"))
    ap.add_argument("--cell", type=int, default=0)
    ap.add_argument("--show-grid", action="store_true", default=True)
    args = ap.parse_args()

    spec = json.loads(Path(args.layout).read_text(encoding="utf-8"))
    cell = args.cell or spec.get("cell", 64)
    cols, rows = spec["size"]

    left, top = 120, 150
    width = left * 2 + cols * cell
    height = top + rows * cell + 170
    canvas = Image.new("RGBA", (width, height), C_BG)
    draw = ImageDraw.Draw(canvas)

    draw.text((left, 44), "LEVEL · " + spec.get("name", ""), font=font(30, True), fill=C_TEXT)
    draw.text((left, 84), spec.get("subtitle", ""), font=font(14), fill=C_MUTED)
    draw.text((width - left, 46), f"{cols} × {rows} · клетка {cell}px", font=font(12), fill=C_AMBER, anchor="ra")

    # пол
    floor_default = spec.get("floor", {}).get("default", "floor_deck")
    floor_cells = spec.get("floor", {}).get("cells", {})
    for y in range(rows):
        for x in range(cols):
            name = floor_cells.get(f"{x},{y}", floor_default)
            tile = load(name).resize((cell, cell), Image.LANCZOS)
            canvas.alpha_composite(tile, (left + x * cell, top + y * cell))

    # сетка
    if args.show_grid:
        for x in range(cols + 1):
            draw.line([(left + x * cell, top), (left + x * cell, top + rows * cell)], fill=C_GRID, width=1)
        for y in range(rows + 1):
            draw.line([(left, top + y * cell), (left + cols * cell, top + y * cell)], fill=C_GRID, width=1)

    # маркеры (под объектами)
    for m in spec.get("markers", []):
        sprite = load(m["asset"])
        size = cell * m.get("scale", 1.0)
        s = sprite.resize((int(size), int(sprite.height * size / sprite.width)), Image.LANCZOS)
        s.putalpha(s.getchannel("A").point(lambda a: int(a * 0.85)))
        canvas.alpha_composite(s, (left + m["x"] * cell + cell // 2 - s.width // 2,
                                   top + m["y"] * cell + cell // 2 - s.height // 2))

    # стены и объекты — от дальнего края к ближнему
    objects = []
    for w in spec.get("walls", []):
        objects.append({**w, "h": w.get("h", 0)})
    for p in spec.get("props", []):
        objects.append(p)
    for u in spec.get("units", []):
        objects.append({**u, "h": u.get("h", 0)})

    for obj in sorted(objects, key=lambda o: (o["y"], o.get("h", 0))):
        sprite = load(obj["asset"])
        h = int(cell * obj.get("scale", 1.0))
        cx = left + obj["x"] * cell + cell // 2
        base = top + obj["y"] * cell + cell
        paste_bottom(canvas, sprite, cx, base, h)

    # легенда
    ly = top + rows * cell + 40
    draw.text((left, ly), "СЛОИ", font=font(12), fill=C_MUTED)
    legend = spec.get("legend", [])
    lx = left
    for item in legend:
        sprite = load(item["asset"])
        s = sprite.resize((28, max(1, int(sprite.height * 28 / sprite.width))), Image.LANCZOS)
        canvas.alpha_composite(s, (int(lx), int(ly + 22)))
        draw.text((lx + 34, ly + 26), item["label"], font=font(12), fill=C_TEXT)
        lx += int(34 + draw.textlength(item["label"], font=font(12)) + 26)

    draw.text((width - left, height - 28), "Плейсхолдеры · art/atlas/sliced", font=font(11), fill=C_MUTED, anchor="ra")

    out = Path(args.out)
    out.parent.mkdir(parents=True, exist_ok=True)
    canvas.convert("RGB").save(out)
    print(f"level -> {out} ({canvas.width}x{canvas.height})")


if __name__ == "__main__":
    main()
