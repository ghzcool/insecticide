"""Карта «Склады» по мотивам листа Figma: ряды ящиков, простенки, улей, лут, эвакуация.

    python tools/gen_level2.py
"""

from __future__ import annotations

import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
W, H = 28, 22


def main() -> None:
    grid = [["#" for _ in range(W)] for _ in range(H)]
    for y in range(1, H - 1):
        for x in range(1, W - 1):
            grid[y][x] = "."

    # короткие простенки между рядами
    for x in range(8, 12):
        grid[7][x] = "#"
    for x in range(16, 20):
        grid[15][x] = "#"

    terrain = ["".join(row) for row in grid]

    props = []
    # ряды ящиков с проходами, как на листе
    for row_y in [4, 9, 14, 19]:
        x = 3
        while x < W - 3:
            seg = 2 if (x // 2) % 3 else 3
            for i in range(seg):
                if x + i < W - 3:
                    props.append({"cell": [x + i, row_y], "type": "crate"})
            x += seg + 2

    # вертикальные стеллажи-колонны
    for x in [9, 19]:
        for y in [2, 3]:
            props.append({"cell": [x, y], "type": "cabinet"})
        for y in [16, 17]:
            props.append({"cell": [x, y], "type": "cabinet"})

    # пульты (C на листе)
    for cell in [[5, 2], [22, 2], [5, 17], [22, 17]]:
        props.append({"cell": cell, "type": "console"})

    # лут: оружие и броня
    for cell in [[6, 3], [18, 10], [4, 18]]:
        props.append({"cell": cell, "type": "loot_weapon"})
    for cell in [[11, 3], [24, 10], [12, 18]]:
        props.append({"cell": cell, "type": "loot_armor"})

    enemy_cells = [[12, 2], [16, 2], [23, 6], [13, 8], [17, 11],
                   [22, 15], [10, 18], [16, 19]]
    enemy_kinds = ["large_cockroach", "large_wasp", "large_spider", "large_ant",
                   "huge_mantis", "large_cockroach", "large_wasp", "huge_hornet"]

    spec = {
        "id": "station_02",
        "zone": "P2",
        "seed": 777,
        "size": [W, H],
        "terrain": terrain,
        "props": props,
        "markers": {
            "player_start": [[2, 2], [3, 2], [2, 3], [3, 3]],
            "enemy_spawns": enemy_cells,
            "enemy_kinds": enemy_kinds,
            "hive": [[25, 3]],
            "exit": [[25, 18], [26, 18]],
            "extraction": [[25, 18], [26, 18], [25, 19], [26, 19]],
            "loot_large": [],
        },
    }

    text = json.dumps(spec, ensure_ascii=False, indent=2)
    out = ROOT / "data" / "maps" / "station_02.json"
    out.write_text(text, encoding="utf-8")
    game = ROOT / "game" / "data" / "maps" / "station_02.json"
    game.parent.mkdir(parents=True, exist_ok=True)
    game.write_text(text, encoding="utf-8")
    print("map ->", out, "props", len(props), "enemies", len(enemy_cells))


if __name__ == "__main__":
    main()
