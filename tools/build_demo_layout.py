"""Генерирует раскладку демо-уровня (JSON) из простых прямоугольников.

    python tools/build_demo_layout.py
"""

from __future__ import annotations

import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "art" / "levels" / "demo_warehouse.json"

COLS, ROWS = 22, 14

ROOMS = [
    {"name": "ЖИЛОЙ ОТСЕК", "x": 1, "y": 1, "w": 7, "h": 5, "doors": [(4, 5)]},
    {"name": "ОРУЖЕЙНАЯ", "x": 14, "y": 1, "w": 7, "h": 5, "doors": [(17, 5)]},
    {"name": "АНГАР", "x": 6, "y": 9, "w": 11, "h": 4, "doors": [(11, 9)]},
]


def perimeter(room: dict) -> list[tuple[int, int]]:
    x, y, w, h = room["x"], room["y"], room["w"], room["h"]
    cells = []
    for i in range(w):
        cells.append((x + i, y))
        cells.append((x + i, y + h - 1))
    for j in range(1, h - 1):
        cells.append((x, y + j))
        cells.append((x + w - 1, y + j))
    return cells


def main() -> None:
    walls = []
    for room in ROOMS:
        doors = set(room["doors"])
        for cell in perimeter(room):
            if cell in doors:
                walls.append({"x": cell[0], "y": cell[1], "asset": "wall_door", "scale": 1.5})
            elif cell[0] in (room["x"], room["x"] + room["w"] - 1):
                walls.append({"x": cell[0], "y": cell[1], "asset": "wall_corner", "scale": 1.5})
            else:
                walls.append({"x": cell[0], "y": cell[1], "asset": "wall_wall", "scale": 1.5})

    floor_cells = {}
    for x in range(1, 21):
        floor_cells[f"{x},6"] = "floor_grate"
        floor_cells[f"{x},7"] = "floor_grate"
    for x in range(9, 14):
        floor_cells[f"{x},8"] = "floor_hazard"
    floor_cells["18,4"] = "floor_blood"
    floor_cells["19,4"] = "floor_blood"

    props = [
        {"x": 2, "y": 2, "asset": "props_room_table", "scale": 1.15},
        {"x": 6, "y": 2, "asset": "props_room_cabinet", "scale": 1.3},
        {"x": 2, "y": 4, "asset": "props_room_crate", "scale": 1.0},
        {"x": 6, "y": 4, "asset": "props_room_barrel", "scale": 1.1},
        {"x": 15, "y": 2, "asset": "props_combat_locker", "scale": 1.35},
        {"x": 18, "y": 2, "asset": "props_combat_ammo", "scale": 1.0},
        {"x": 16, "y": 4, "asset": "props_tech_server", "scale": 1.35},
        {"x": 7, "y": 10, "asset": "props_room_barrel", "scale": 1.1},
        {"x": 8, "y": 11, "asset": "props_room_crate", "scale": 1.0},
        {"x": 14, "y": 10, "asset": "props_tech_server", "scale": 1.35},
        {"x": 15, "y": 11, "asset": "props_tech_chemical", "scale": 1.1},
        {"x": 12, "y": 11, "asset": "props_tech_equipment", "scale": 1.0},
    ]

    units = [
        {"x": 4, "y": 7, "asset": "officer_b_front", "scale": 1.45},
        {"x": 5, "y": 7, "asset": "medic_b_front", "scale": 1.45},
        {"x": 16, "y": 7, "asset": "heavy_b_front", "scale": 1.5},
        {"x": 17, "y": 7, "asset": "sniper_b_front", "scale": 1.45},
    ]

    markers = [
        {"x": 3, "y": 7, "asset": "marker_spawn", "scale": 0.9},
        {"x": 19, "y": 7, "asset": "marker_exit", "scale": 0.9},
        {"x": 13, "y": 11, "asset": "marker_loot", "scale": 0.8},
        {"x": 10, "y": 11, "asset": "marker_hazard", "scale": 0.8},
    ]

    spec = {
        "name": "ДЕМО-УРОВЕНЬ · СКЛАДЫ",
        "subtitle": "Плейсхолдеры из атласов · три помещения, коридор, точки спавна и выхода",
        "cell": 64,
        "size": [COLS, ROWS],
        "floor": {"default": "floor_deck", "cells": floor_cells},
        "walls": walls,
        "props": props,
        "units": units,
        "markers": markers,
        "legend": [
            {"asset": "floor_deck", "label": "пол"},
            {"asset": "wall_wall", "label": "стена"},
            {"asset": "wall_door", "label": "дверь"},
            {"asset": "props_room_crate", "label": "ящик"},
            {"asset": "officer_front", "label": "отряд"},
            {"asset": "marker_loot", "label": "лут"},
        ],
    }

    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(json.dumps(spec, ensure_ascii=False, indent=2), encoding="utf-8")
    print(f"layout -> {OUT}  walls={len(walls)} props={len(props)}")


if __name__ == "__main__":
    main()
