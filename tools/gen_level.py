"""Генерирует большую карту станции для демо.

    python tools/gen_level.py
"""

from __future__ import annotations

import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "data" / "maps" / "station_01.json"
OUT_GAME = ROOT / "game" / "data" / "maps" / "station_01.json"

W, H = 24, 18

# комнаты: x, y, w, h
ROOMS = [
    (1, 1, 8, 5),      # старт
    (11, 1, 9, 5),     # лаборатория
    (1, 10, 8, 6),     # склад
    (11, 8, 8, 8),     # зал
    (20, 8, 3, 8),     # выход
]

# проходы: список клеток
CORRIDORS = [
    (9, 3), (10, 3),                    # старт -> лаборатория
    (4, 6), (4, 7), (4, 8), (4, 9),     # старт -> склад
    (16, 6), (16, 7),                   # лаборатория -> зал
    (9, 12), (10, 12),                  # склад -> зал
    (19, 12), (19, 13),                 # зал -> выход
]


def main() -> None:
    grid = [["#" for _ in range(W)] for _ in range(H)]

    for (x, y, w, h) in ROOMS:
        for yy in range(y, y + h):
            for xx in range(x, x + w):
                grid[yy][xx] = "."

    for (x, y) in CORRIDORS:
        grid[y][x] = "."

    # решётка в зале (декор пола)
    for (x, y) in [(12, 9), (13, 9), (14, 9), (15, 9)]:
        grid[y][x] = "="
    # опасная разметка у выхода
    for (x, y) in [(18, 11), (18, 12), (18, 13)]:
        grid[y][x] = "!"

    terrain = ["".join(row) for row in grid]

    props = [
        {"cell": [3, 2], "type": "cover_low"},
        {"cell": [6, 4], "type": "cover_low"},
        {"cell": [13, 2], "type": "cover_high"},
        {"cell": [17, 4], "type": "cover_low"},
        {"cell": [3, 12], "type": "cover_high"},
        {"cell": [6, 14], "type": "cover_low"},
        {"cell": [12, 10], "type": "cover_low"},
        {"cell": [15, 13], "type": "cover_high"},
        {"cell": [21, 10], "type": "cover_low"},
    ]

    enemy_cells = [
        [13, 3], [15, 2], [17, 3],
        [3, 11], [6, 13],
        [12, 9], [16, 12],
        [21, 12],
    ]
    enemy_kinds = [
        "large_cockroach", "large_wasp", "large_ant",
        "large_spider", "large_cockroach",
        "huge_mantis", "large_wasp",
        "huge_bug",
    ]

    spec = {
        "id": "station_01",
        "zone": "P1",
        "seed": 424242,
        "size": [W, H],
        "terrain": terrain,
        "props": props,
        "markers": {
            "player_start": [[2, 2], [3, 2], [2, 3], [3, 3]],
            "enemy_spawns": enemy_cells,
            "enemy_kinds": enemy_kinds,
            "exit": [[21, 9], [22, 9], [21, 10]],
            "loot_large": [[5, 4], [14, 14]],
        },
    }

    text = json.dumps(spec, ensure_ascii=False, indent=2)
    OUT.write_text(text, encoding="utf-8")
    OUT_GAME.parent.mkdir(parents=True, exist_ok=True)
    OUT_GAME.write_text(text, encoding="utf-8")
    print(f"level -> {OUT}  {W}x{H}  enemies={len(enemy_cells)}")


if __name__ == "__main__":
    main()
