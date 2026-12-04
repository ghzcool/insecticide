"""Экспорт иконок оружия/брони из Figma в game/assets/icons.

    python tools/figma_icons.py
"""

from __future__ import annotations

import json
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "game" / "assets" / "icons"
TOKEN = Path.home() / ".config" / "figma" / "token.txt"
FILE_KEY = "72yIG3dMMuRjMGddsX8Ln5"

ITEMS = {
    "83:4535": "assault_rifle",
    "83:4531": "smg",
    "83:4532": "shotgun",
    "83:4533": "sniper_rifle",
    "83:4534": "mg",
    "83:4537": "pistol",
    "83:4538": "medkit",
    "83:4539": "grenade",
    "83:4540": "landmine",
    "83:4541": "knives",
    "83:4542": "shield",
    "83:4527": "officer_uniform",
    "83:4530": "light_armor",
    "83:4529": "medium_armor",
    "83:4528": "heavy_armor",
    "83:5981": "health",
}


def api(url: str) -> dict:
    req = urllib.request.Request(url, headers={"X-Figma-Token": TOKEN.read_text(encoding="utf-8").strip()})
    with urllib.request.urlopen(req, timeout=60) as r:
        return json.loads(r.read().decode("utf-8"))


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    ids = ",".join(ITEMS.keys())
    data = api(f"https://api.figma.com/v1/images/{FILE_KEY}?ids={ids}&format=png&scale=2")
    images: dict = data.get("images", {})
    for node_id, name in ITEMS.items():
        url = images.get(node_id)
        if not url:
            print("нет URL", name)
            continue
        with urllib.request.urlopen(url, timeout=60) as r:
            blob = r.read()
        path = OUT / f"{name}.png"
        path.write_bytes(blob)
        print(f"{name}.png  {len(blob) // 1024} KB")


if __name__ == "__main__":
    main()
