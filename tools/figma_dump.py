"""Печатает тексты узлов Figma по префиксу имени.

    python tools/figma_dump.py PlayerCard
"""

from __future__ import annotations

import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
RAW = ROOT / "docs" / "03-content" / "figma_raw.json"


def walk(node):
    yield node
    for child in node.get("children") or []:
        yield from walk(child)


def main() -> None:
    prefix = sys.argv[1] if len(sys.argv) > 1 else "CardFront-"
    doc = json.loads(RAW.read_text(encoding="utf-8"))["document"]
    for node in walk(doc):
        if node.get("type") != "INSTANCE" or not node.get("name", "").startswith(prefix):
            continue
        texts = [n.get("characters") for n in walk(node) if n.get("type") == "TEXT" and n.get("characters")]
        print(f"{node['name']} [{node['id']}] {node.get('absoluteBoundingBox', {}).get('width')}x{node.get('absoluteBoundingBox', {}).get('height')}")
        print("   ", " | ".join(texts))


if __name__ == "__main__":
    main()
