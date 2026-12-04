"""Экспорт данных карт из Figma в CSV.

Figma — приоритетный источник контента: в ней последняя, обкатанная на печати версия.

Использование:
    python tools/figma_export.py

Токен: C:\\Users\\Family\\.config\\figma\\token.txt  (или переменная FIGMA_TOKEN)
Выход:  docs/03-content/figma-cards.csv
        docs/03-content/figma_raw.json
"""

from __future__ import annotations

import csv
import json
import os
import sys
import urllib.request
from pathlib import Path

FILE_KEY = "72yIG3dMMuRjMGddsX8Ln5"
ROOT = Path(__file__).resolve().parents[1]
OUT_CSV = ROOT / "docs" / "03-content" / "figma-cards.csv"
OUT_RAW = ROOT / "docs" / "03-content" / "figma_raw.json"
TOKEN_FILE = Path.home() / ".config" / "figma" / "token.txt"

# Текст в макете набран с кириллической «С» — чиним при экспорте.
FIXUPS = {"Сlaw": "Claw", "Сlaw X2": "Claw X2"}


def token() -> str:
    if os.environ.get("FIGMA_TOKEN"):
        return os.environ["FIGMA_TOKEN"].strip()
    if TOKEN_FILE.exists():
        return TOKEN_FILE.read_text(encoding="utf-8").strip()
    sys.exit(f"Нет токена: {TOKEN_FILE}")


def fetch(key: str) -> dict:
    req = urllib.request.Request(
        f"https://api.figma.com/v1/files/{key}",
        headers={"X-Figma-Token": token()},
    )
    with urllib.request.urlopen(req, timeout=120) as r:
        return json.loads(r.read().decode("utf-8"))


def texts(node: dict) -> list[str]:
    out: list[str] = []
    if node.get("type") == "TEXT" and node.get("characters"):
        out.append(node["characters"])
    for child in node.get("children") or []:
        out.extend(texts(child))
    return out


def walk(node: dict):
    yield node
    for child in node.get("children") or []:
        yield from walk(child)


def after(items: list[str], label: str) -> str:
    try:
        return items[items.index(label) + 1]
    except (ValueError, IndexError):
        return ""


def extract(doc: dict) -> list[dict]:
    rows: list[dict] = []
    for node in walk(doc):
        if node.get("type") != "INSTANCE" or not node.get("name", "").startswith("CardFront-"):
            continue
        t = [FIXUPS.get(x, x).strip() for x in texts(node)]
        first = t.index("Damage:") if "Damage:" in t else -1
        last = len(t) - 1 - t[::-1].index("Damage:") if "Damage:" in t else -1
        secondary = the_last = ""
        if last >= 0 and last != first:
            secondary = t[last + 1] if last + 1 < len(t) else ""
        rows.append(
            {
                "card": node["name"],
                "node_id": node.get("id", ""),
                "primary": t[first + 2] if 0 <= first and first + 2 < len(t) else "",
                "damage": t[first + 1] if first >= 0 and first + 1 < len(t) else "",
                "armor": after(t, "Armor:"),
                "move": after(t, "Movement:"),
                "secondary": secondary,
            }
        )
    return rows


def main() -> None:
    doc = fetch(FILE_KEY)
    OUT_RAW.parent.mkdir(parents=True, exist_ok=True)
    OUT_RAW.write_text(json.dumps(doc, ensure_ascii=False, indent=1), encoding="utf-8")

    rows = extract(doc["document"])
    with OUT_CSV.open("w", encoding="utf-8-sig", newline="") as f:
        w = csv.DictWriter(f, fieldnames=["card", "node_id", "primary", "damage", "armor", "move", "secondary"])
        w.writeheader()
        w.writerows(rows)

    print(f"cards: {len(rows)} -> {OUT_CSV}")
    print(f"raw: {OUT_RAW}")


if __name__ == "__main__":
    main()
