"""Техническая валидация сгенерированных изображений.

    python tools/img_check.py art/gen/*.png
    python tools/img_check.py art/gen/ingame_2000.png --expect 1024x576
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image


def check(path: Path, expect: str | None) -> dict:
    out: dict = {"file": str(path), "ok": True, "problems": []}
    if not path.exists():
        out["ok"] = False
        out["problems"].append("нет файла")
        return out

    size_kb = path.stat().st_size // 1024
    out["kb"] = size_kb
    if size_kb < 150:
        out["ok"] = False
        out["problems"].append(f"слишком мало данных: {size_kb} КБ")

    try:
        im = Image.open(path)
        im.load()
    except Exception as e:  # noqa: BLE001
        out["ok"] = False
        out["problems"].append(f"не читается: {e}")
        return out

    w, h = im.size
    out["size"] = f"{w}x{h}"
    if expect and f"{w}x{h}" != expect:
        out["ok"] = False
        out["problems"].append(f"размер {w}x{h}, ожидался {expect}")

    rgb = np.asarray(im.convert("RGB"), dtype=np.float32)
    std = float(rgb.std())
    mean = float(rgb.mean())
    out["std"] = round(std, 2)
    out["mean"] = round(mean, 1)

    if std < 8:
        out["ok"] = False
        out["problems"].append("почти однотонная картинка")

    q = (rgb // 16).astype(np.uint8)
    colors = len(np.unique(q.reshape(-1, 3), axis=0))
    out["colors16"] = colors
    if colors < 24:
        out["ok"] = False
        out["problems"].append("слишком мало цветов — возможно, битый кадр")

    return out


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("files", nargs="+")
    ap.add_argument("--expect", default=None, help="WxH")
    ap.add_argument("--json", action="store_true")
    args = ap.parse_args()

    results = [check(Path(f), args.expect) for f in args.files]
    if args.json:
        print(json.dumps(results, ensure_ascii=False, indent=1))
    else:
        for r in results:
            mark = "OK  " if r["ok"] else "FAIL"
            print(f"{mark} {Path(r['file']).name:28} {r.get('size','-'):9} {r.get('kb',0):5} KB  std={r.get('std','-')}  {', '.join(r['problems'])}")

    sys.exit(0 if all(r["ok"] for r in results) else 1)


if __name__ == "__main__":
    main()
