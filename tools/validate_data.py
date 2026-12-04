#!/usr/bin/env python3
"""Валидатор контента data/.

Проверяет JSON, обязательные поля, типы, уникальность id, перекрёстные
ссылки и геометрию карт. Внешние зависимости не обязательны: если пакет
jsonschema установлен, дополнительно прогоняются data/schema/*.schema.json,
иначе работает ручная проверка.

    python tools/validate_data.py
    python tools/validate_data.py --no-jsonschema
"""

from __future__ import annotations

import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DATA = ROOT / "data"
SCHEMA = DATA / "schema"

ID_RE = re.compile(r"^[a-z][a-z0-9_]*$")
DICE_RE = re.compile(r"^[1-9][0-9]*d[1-9][0-9]*(?:[+-][0-9]+)?$")
PARAM_ID_RE = re.compile(r"^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+$")

errors: list[str] = []


def error(message: str) -> None:
    errors.append(message)


def rel(path: Path) -> str:
    try:
        return path.relative_to(ROOT).as_posix()
    except ValueError:
        return path.as_posix()


def load(path: Path):
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except FileNotFoundError:
        error(f"{rel(path)}: file not found")
    except json.JSONDecodeError as exc:
        error(f"{rel(path)}: invalid JSON at line {exc.lineno}, column {exc.colno}: {exc.msg}")
    except OSError as exc:
        error(f"{rel(path)}: cannot read: {exc}")
    return None


def is_int(value) -> bool:
    return isinstance(value, int) and not isinstance(value, bool)


def is_number(value) -> bool:
    return isinstance(value, (int, float)) and not isinstance(value, bool)


def field(
    obj: dict,
    key: str,
    where: str,
    kind: str,
    *,
    required: bool = True,
    nullable: bool = False,
    enum: tuple | None = None,
    pattern: re.Pattern | None = None,
    minimum: float | None = None,
):
    if not isinstance(obj, dict):
        error(f"{where}: expected object, got {type(obj).__name__}")
        return None
    if key not in obj:
        if required:
            error(f"{where}: missing field '{key}'")
        return None

    value = obj[key]
    if value is None:
        if not nullable:
            error(f"{where}.{key}: must not be null")
        return None

    checks = {
        "str": lambda v: isinstance(v, str),
        "int": is_int,
        "num": is_number,
        "bool": lambda v: isinstance(v, bool),
        "list": lambda v: isinstance(v, list),
        "dict": lambda v: isinstance(v, dict),
        "any": lambda v: True,
    }
    if kind in checks and not checks[kind](value):
        error(f"{where}.{key}: expected {kind}, got {type(value).__name__}")
        return None
    if kind == "str" and value == "":
        error(f"{where}.{key}: must not be empty")
    if enum is not None and value not in enum:
        error(f"{where}.{key}: '{value}' not in {list(enum)}")
    if pattern is not None and isinstance(value, str) and not pattern.match(value):
        error(f"{where}.{key}: '{value}' does not match {pattern.pattern}")
    if minimum is not None and is_number(value) and value < minimum:
        error(f"{where}.{key}: {value} < {minimum}")
    return value


def check_ids(items: list, where: str) -> set[str]:
    seen: set[str] = set()
    for index, item in enumerate(items):
        label = f"{where}[{index}]"
        if not isinstance(item, dict):
            error(f"{label}: expected object, got {type(item).__name__}")
            continue
        item_id = field(item, "id", label, "str", pattern=ID_RE)
        if item_id is None:
            continue
        if item_id in seen:
            error(f"{label}: duplicate id '{item_id}'")
        seen.add(item_id)
    return seen


def check_dice(value, where: str) -> None:
    if value is not None and (not isinstance(value, str) or not DICE_RE.match(value)):
        error(f"{where}: invalid dice string {value!r}")


def check_unique_param_ids(groups: list) -> set[str]:
    seen: set[str] = set()
    for group_index, group in enumerate(groups):
        group_where = f"tunables.groups[{group_index}]"
        if not isinstance(group, dict):
            error(f"{group_where}: expected object")
            continue
        group_id = field(group, "id", group_where, "str", pattern=ID_RE)
        params = field(group, "params", group_where, "list")
        if not isinstance(params, list):
            continue
        for param_index, param in enumerate(params):
            where = f"{group_where}.params[{param_index}]"
            if not isinstance(param, dict):
                error(f"{where}: expected object")
                continue
            param_id = field(param, "id", where, "str", pattern=PARAM_ID_RE)
            if param_id is None:
                continue
            if group_id and not param_id.startswith(group_id + "."):
                error(f"{where}: id '{param_id}' must start with '{group_id}.'")
            if param_id in seen:
                error(f"{where}: duplicate parameter id '{param_id}'")
            seen.add(param_id)
    return seen


def validate_schema(path: Path, document, schema_name: str | None = None) -> None:
    schema_path = SCHEMA / (schema_name or f"{path.stem}.schema.json")
    schema = load(schema_path)
    if schema is None:
        return
    try:
        import jsonschema
    except ImportError:
        return
    try:
        jsonschema.Draft7Validator.check_schema(schema)
        validator = jsonschema.Draft7Validator(schema)
        for problem in sorted(validator.iter_errors(document), key=lambda e: list(e.path)):
            location = ".".join(str(part) for part in problem.path) or "<root>"
            error(f"{rel(path)}: schema {location}: {problem.message}")
    except Exception as exc:  # noqa: BLE001 - валидатор не должен падать
        error(f"{rel(schema_path)}: schema validation failed: {exc}")


def main() -> int:
    use_jsonschema = "--no-jsonschema" not in sys.argv

    units_doc = load(DATA / "units.json")
    weapons_doc = load(DATA / "weapons.json")
    attacks_doc = load(DATA / "attacks.json")
    enemies_doc = load(DATA / "enemies.json")
    bosses_doc = load(DATA / "bosses.json")
    items_doc = load(DATA / "items.json")
    tunables_doc = load(DATA / "tunables.json")

    map_paths = sorted((DATA / "maps").glob("*.json")) if (DATA / "maps").is_dir() else []
    if not map_paths:
        error("data/maps: no map files found")
    maps = []
    for path in map_paths:
        document = load(path)
        if document is not None:
            maps.append((path, document))

    if use_jsonschema:
        for path, document in (
            (DATA / "units.json", units_doc),
            (DATA / "weapons.json", weapons_doc),
            (DATA / "attacks.json", attacks_doc),
            (DATA / "enemies.json", enemies_doc),
            (DATA / "bosses.json", bosses_doc),
            (DATA / "items.json", items_doc),
            (DATA / "tunables.json", tunables_doc),
        ):
            if document is not None:
                validate_schema(path, document)
        for path, document in maps:
            validate_schema(path, document, "maps.schema.json")
    else:
        print("NOTE: JSON Schema validation disabled (--no-jsonschema)")

    weapon_ids: set[str] = set()
    attack_ids: set[str] = set()
    armor_ids: set[str] = set()
    item_ids: set[str] = set()
    object_count = 0

    # --- units ---------------------------------------------------------
    units = []
    if isinstance(units_doc, dict):
        field(units_doc, "version", "units", "int", enum=(1,))
        units = field(units_doc, "units", "units", "list") or []
        check_ids(units, "units.units")
    for index, unit in enumerate(units):
        where = f"units.units[{index}]"
        if not isinstance(unit, dict):
            continue
        field(unit, "name", where, "str")
        field(unit, "hp", where, "int", minimum=1)
        field(unit, "armor", where, "str", pattern=ID_RE)
        field(unit, "primary", where, "str", pattern=ID_RE)
        field(unit, "secondary", where, "str", pattern=ID_RE)
        perk = field(unit, "perk", where, "dict")
        if isinstance(perk, dict):
            field(perk, "stat", f"{where}.perk", "str", enum=("move", "heal", "armor", "damage"))
            field(perk, "bonus", f"{where}.perk", "int", minimum=1)
        field(unit, "needs_review", where, "bool")
        object_count += 1

    # --- weapons -------------------------------------------------------
    weapons = []
    if isinstance(weapons_doc, dict):
        field(weapons_doc, "version", "weapons", "int", enum=(1,))
        weapons = field(weapons_doc, "weapons", "weapons", "list") or []
        weapon_ids = check_ids(weapons, "weapons.weapons")
    weapon_properties = {
        "shoot_again",
        "distance_penalty",
        "reroll",
        "heal",
        "healing_icon",
        "throw",
        "aoe",
        "delayed_activation",
        "armor_bonus",
    }
    for index, weapon in enumerate(weapons):
        where = f"weapons.weapons[{index}]"
        if not isinstance(weapon, dict):
            continue
        field(weapon, "name", where, "str")
        field(weapon, "slot", where, "str", enum=("primary", "secondary"))
        damage = field(weapon, "damage", where, "str", nullable=True)
        check_dice(damage, f"{where}.damage")
        field(weapon, "range", where, "str", enum=("self", "melee", "ranged"))
        properties = field(weapon, "properties", where, "list")
        if isinstance(properties, list):
            for prop in properties:
                if prop not in weapon_properties:
                    error(f"{where}.properties: unknown property '{prop}'")
        field(weapon, "consumable", where, "bool")
        field(weapon, "needs_review", where, "bool")
        if "heal" in weapon:
            check_dice(weapon.get("heal"), f"{where}.heal")
        if "throw_distance" in weapon:
            check_dice(weapon.get("throw_distance"), f"{where}.throw_distance")
        if "aoe_radius" in weapon:
            field(weapon, "aoe_radius", where, "int", minimum=0)
        if "armor_bonus" in weapon:
            field(weapon, "armor_bonus", where, "int", minimum=0)
        object_count += 1

    # --- attacks -------------------------------------------------------
    attacks = []
    if isinstance(attacks_doc, dict):
        field(attacks_doc, "version", "attacks", "int", enum=(1,))
        attacks = field(attacks_doc, "attacks", "attacks", "list") or []
        attack_ids = check_ids(attacks, "attacks.attacks")
    attack_properties = {"melee", "distance_penalty", "multi_attack", "spawn", "aoe"}
    for index, attack in enumerate(attacks):
        where = f"attacks.attacks[{index}]"
        if not isinstance(attack, dict):
            continue
        field(attack, "name", where, "str")
        damage = field(attack, "damage", where, "str", nullable=True)
        check_dice(damage, f"{where}.damage")
        field(attack, "range", where, "str", enum=("self", "melee", "ranged", "special"))
        properties = field(attack, "properties", where, "list")
        if isinstance(properties, list):
            for prop in properties:
                if prop not in attack_properties:
                    error(f"{where}.properties: unknown property '{prop}'")
        field(attack, "needs_review", where, "bool")
        object_count += 1

    # --- enemies -------------------------------------------------------
    enemies = []
    if isinstance(enemies_doc, dict):
        field(enemies_doc, "version", "enemies", "int", enum=(1,))
        enemies = field(enemies_doc, "enemies", "enemies", "list") or []
        check_ids(enemies, "enemies.enemies")
    for index, enemy in enumerate(enemies):
        where = f"enemies.enemies[{index}]"
        if not isinstance(enemy, dict):
            continue
        field(enemy, "name", where, "str")
        field(enemy, "tier", where, "str", enum=("small", "large"))
        field(enemy, "hp", where, "int", minimum=1)
        field(enemy, "armor_class", where, "int", enum=(0, 1, 2, 3))
        field(enemy, "move", where, "int", minimum=0)
        field(enemy, "spawning", where, "str", enum=("spawn", "found"))
        field(enemy, "base_template", where, "str")
        field(enemy, "needs_review", where, "bool")
        enemy_attacks = field(enemy, "attacks", where, "list") or []
        if isinstance(enemy_attacks, list):
            if not enemy_attacks:
                error(f"{where}.attacks: must not be empty")
            for attack_id in enemy_attacks:
                if not isinstance(attack_id, str):
                    error(f"{where}.attacks: expected string id, got {type(attack_id).__name__}")
                elif attack_id not in attack_ids:
                    error(f"{where}.attacks: unknown attack id '{attack_id}'")
        object_count += 1

    # --- bosses --------------------------------------------------------
    if isinstance(bosses_doc, dict):
        field(bosses_doc, "version", "bosses", "int", enum=(1,))
        bosses = field(bosses_doc, "bosses", "bosses", "list") or []
        check_ids(bosses, "bosses.bosses")
    else:
        bosses = []
    for index, boss in enumerate(bosses):
        where = f"bosses.bosses[{index}]"
        if not isinstance(boss, dict):
            continue
        field(boss, "name", where, "str")
        field(
            boss,
            "location",
            where,
            "str",
            enum=("command_module", "laboratories", "rest_zone"),
        )
        field(boss, "base_template", where, "str")
        field(boss, "needs_review", where, "bool")
        phases = field(boss, "phases", where, "list") or []
        if isinstance(phases, list):
            if len(phases) != 2:
                error(f"{where}.phases: expected 2 phases, got {len(phases)}")
            seen_phases: set[int] = set()
            for phase_index, phase in enumerate(phases):
                phase_where = f"{where}.phases[{phase_index}]"
                if not isinstance(phase, dict):
                    error(f"{phase_where}: expected object")
                    continue
                phase_number = field(phase, "phase", phase_where, "int")
                if phase_number in seen_phases:
                    error(f"{phase_where}: duplicate phase {phase_number}")
                seen_phases.add(phase_number)
                field(phase, "hp", phase_where, "int", minimum=1)
                field(phase, "armor_class", phase_where, "int", enum=(0, 1, 2, 3))
                field(phase, "move", phase_where, "int", minimum=0)
                phase_attacks = field(phase, "attacks", phase_where, "list") or []
                if isinstance(phase_attacks, list):
                    if not phase_attacks:
                        error(f"{phase_where}.attacks: must not be empty")
                    for attack_id in phase_attacks:
                        if not isinstance(attack_id, str):
                            error(f"{phase_where}.attacks: expected string id")
                        elif attack_id not in attack_ids:
                            error(f"{phase_where}.attacks: unknown attack id '{attack_id}'")
        object_count += 1

    hive = None
    if isinstance(bosses_doc, dict):
        hive = field(bosses_doc, "hive", "bosses", "dict")
    if isinstance(hive, dict):
        field(hive, "name", "bosses.hive", "str")
        field(hive, "hp", "bosses.hive", "int", minimum=1)
        field(hive, "armor_class", "bosses.hive", "int", enum=(0, 1, 2, 3))
        field(hive, "move", "bosses.hive", "int", minimum=0)
        field(hive, "spawn_radius", "bosses.hive", "int", minimum=1)
        field(hive, "needs_review", "bosses.hive", "bool")
        hive_attacks = field(hive, "attacks", "bosses.hive", "list") or []
        if isinstance(hive_attacks, list):
            for attack_id in hive_attacks:
                if not isinstance(attack_id, str):
                    error("bosses.hive.attacks: expected string id")
                elif attack_id not in attack_ids:
                    error(f"bosses.hive.attacks: unknown attack id '{attack_id}'")
        object_count += 1

    # --- items ---------------------------------------------------------
    armor = []
    quest_items = []
    tokens = []
    npcs = []
    if isinstance(items_doc, dict):
        field(items_doc, "version", "items", "int", enum=(1,))
        armor = field(items_doc, "armor", "items", "list") or []
        quest_items = field(items_doc, "quest_items", "items", "list") or []
        tokens = field(items_doc, "tokens", "items", "list") or []
        npcs = field(items_doc, "npcs", "items", "list") or []
        armor_ids = check_ids(armor, "items.armor")
        item_ids = set(armor_ids)
        item_ids |= check_ids(quest_items, "items.quest_items")
        item_ids |= check_ids(tokens, "items.tokens")
        item_ids |= check_ids(npcs, "items.npcs")

    for index, entry in enumerate(armor):
        where = f"items.armor[{index}]"
        if not isinstance(entry, dict):
            continue
        field(entry, "name", where, "str")
        field(entry, "armor_class", where, "int", enum=(0, 1, 2, 3))
        field(entry, "needs_review", where, "bool")
        object_count += 1

    for index, entry in enumerate(quest_items):
        where = f"items.quest_items[{index}]"
        if not isinstance(entry, dict):
            continue
        field(entry, "name", where, "str")
        field(entry, "size", where, "str", nullable=True, enum=("small", "large", None))
        field(entry, "description", where, "str")
        field(entry, "needs_review", where, "bool")
        object_count += 1

    for index, entry in enumerate(tokens):
        where = f"items.tokens[{index}]"
        if not isinstance(entry, dict):
            continue
        field(entry, "name", where, "str")
        field(entry, "description", where, "str")
        object_count += 1

    for index, entry in enumerate(npcs):
        where = f"items.npcs[{index}]"
        if not isinstance(entry, dict):
            continue
        field(entry, "name", where, "str")
        field(entry, "kind", where, "str", enum=("scientist", "civilian"))
        field(entry, "description", where, "str")
        object_count += 1

    # --- tunables ------------------------------------------------------
    groups = []
    if isinstance(tunables_doc, dict):
        field(tunables_doc, "version", "tunables", "int", enum=(1,))
        groups = field(tunables_doc, "groups", "tunables", "list") or []
        check_unique_param_ids(groups)
    param_ids: set[str] = set()
    for group in groups:
        if isinstance(group, dict):
            params = group.get("params") or []
            for param in params:
                if isinstance(param, dict) and isinstance(param.get("id"), str):
                    param_ids.add(param["id"])
    param_types = ("float", "int", "bool", "enum", "dice", "color", "string")
    for group_index, group in enumerate(groups):
        if not isinstance(group, dict):
            continue
        group_where = f"tunables.groups[{group_index}]"
        field(group, "label", group_where, "str")
        params = group.get("params") or []
        if isinstance(params, list):
            for param_index, param in enumerate(params):
                where = f"{group_where}.params[{param_index}]"
                if not isinstance(param, dict):
                    continue
                field(param, "label", where, "str")
                param_type = field(param, "type", where, "str", enum=param_types)
                field(param, "value", where, "any")
                field(param, "min", where, "num", nullable=True, required=True)
                field(param, "max", where, "num", nullable=True, required=True)
                field(param, "step", where, "num", nullable=True, required=True)
                field(param, "scope", where, "str", enum=("live", "mission", "build"))
                field(param, "description", where, "str")
                value = param.get("value")
                if param_type in ("float", "int") and not is_number(value):
                    error(f"{where}.value: expected number for type {param_type}")
                elif param_type == "bool" and not isinstance(value, bool):
                    error(f"{where}.value: expected bool")
                elif param_type in ("enum", "dice", "color", "string") and not isinstance(value, str):
                    error(f"{where}.value: expected string for type {param_type}")
                if param_type == "dice":
                    check_dice(value, f"{where}.value")
                object_count += 1

    # --- maps ----------------------------------------------------------
    map_ids: set[str] = set()
    pending_next: list[tuple[str, str]] = []
    for path, document in maps:
        where = f"maps/{path.name}"
        if not isinstance(document, dict):
            error(f"{where}: root must be an object")
            continue
        map_id = field(document, "id", where, "str", pattern=ID_RE)
        if map_id:
            if map_id != path.stem:
                error(f"{where}: id '{map_id}' does not match file name")
            if map_id in map_ids:
                error(f"{where}: duplicate map id '{map_id}'")
            map_ids.add(map_id)
        field(document, "zone", where, "str")
        size = field(document, "size", where, "list")
        width = height = None
        if isinstance(size, list):
            if len(size) != 2 or not all(is_int(v) and v > 0 for v in size):
                error(f"{where}.size: expected [width, height] positive integers")
            else:
                width, height = size

        terrain = field(document, "terrain", where, "list") or []
        if isinstance(terrain, list):
            if height is not None and len(terrain) != height:
                error(f"{where}.terrain: {len(terrain)} rows, expected {height}")
            for row_index, row in enumerate(terrain):
                if not isinstance(row, str):
                    error(f"{where}.terrain[{row_index}]: expected string")
                    continue
                if width is not None and len(row) != width:
                    error(f"{where}.terrain[{row_index}]: {len(row)} chars, expected {width}")
                if re.search(r"[^.#DHLt=!TBOYCG ]", row):
                    error(f"{where}.terrain[{row_index}]: unknown terrain character")

        def in_bounds(cell, label: str) -> bool:
            if (
                not isinstance(cell, list)
                or len(cell) != 2
                or not all(is_int(v) for v in cell)
            ):
                error(f"{label}: expected [x, y] integers")
                return False
            x, y = cell
            if width is not None and not (0 <= x < width):
                error(f"{label}: x={x} out of bounds 0..{width - 1}")
                return False
            if height is not None and not (0 <= y < height):
                error(f"{label}: y={y} out of bounds 0..{height - 1}")
                return False
            return True

        def terrain_at(cell) -> str | None:
            x, y = cell
            if 0 <= y < len(terrain) and isinstance(terrain[y], str) and 0 <= x < len(terrain[y]):
                return terrain[y][x]
            return None

        props = field(document, "props", where, "list") or []
        prop_types = ("cover_low", "cover_high", "crate", "barrel", "table", "cabinet", "locker", "console", "generator", "door", "loot_weapon", "loot_armor", "chair", "tank", "crate_stack", "pipes")
        if isinstance(props, list):
            for prop_index, prop in enumerate(props):
                prop_where = f"{where}.props[{prop_index}]"
                if not isinstance(prop, dict):
                    error(f"{prop_where}: expected object")
                    continue
                cell = prop.get("cell")
                if isinstance(cell, list) and in_bounds(cell, f"{prop_where}.cell"):
                    tile = terrain_at(cell)
                    if tile == "#":
                        error(f"{prop_where}.cell: prop on wall at {cell}")
                field(prop, "type", prop_where, "str", enum=prop_types)

        markers = field(document, "markers", where, "dict")
        if isinstance(markers, dict):
            for marker_name in ("player_start", "enemy_spawns", "exit"):
                if marker_name not in markers:
                    error(f"{where}.markers: missing '{marker_name}'")
            for marker_name, cells in markers.items():
                marker_where = f"{where}.markers.{marker_name}"
                if marker_name == "enemy_kinds":
                    if not isinstance(cells, list) or not all(isinstance(k, str) for k in cells):
                        error(f"{marker_where}: expected array of enemy ids")
                    continue
                if not isinstance(cells, list):
                    error(f"{marker_where}: expected array of cells")
                    continue
                if marker_name in ("player_start", "enemy_spawns") and not cells:
                    error(f"{marker_where}: must not be empty")
                for cell_index, cell in enumerate(cells):
                    if in_bounds(cell, f"{marker_where}[{cell_index}]"):
                        tile = terrain_at(cell)
                        if tile == "#":
                            error(f"{marker_where}[{cell_index}]: marker on wall at {cell}")

        zones = field(document, "zones", where, "list", required=False) or []
        if isinstance(zones, list):
            zone_ids: set[str] = set()
            for zone_index, zone in enumerate(zones):
                zone_where = f"{where}.zones[{zone_index}]"
                if not isinstance(zone, dict):
                    error(f"{zone_where}: expected object")
                    continue
                zone_id = field(zone, "id", zone_where, "str", pattern=ID_RE)
                if zone_id:
                    if zone_id in zone_ids:
                        error(f"{zone_where}: duplicate zone id '{zone_id}'")
                    zone_ids.add(zone_id)
                cells = field(zone, "cells", zone_where, "list") or []
                if isinstance(cells, list):
                    if len(cells) != 2:
                        error(f"{zone_where}.cells: expected two corner cells")
                    else:
                        first, second = cells
                        if in_bounds(first, f"{zone_where}.cells[0]") and in_bounds(
                            second, f"{zone_where}.cells[1]"
                        ):
                            if first[0] > second[0] or first[1] > second[1]:
                                error(f"{zone_where}.cells: first corner must be top-left")

        links = document.get("links")
        if isinstance(links, dict):
            requires_item = links.get("requires_item")
            if requires_item is not None:
                if not isinstance(requires_item, str):
                    error(f"{where}.links.requires_item: expected string or null")
                elif requires_item not in item_ids:
                    error(f"{where}.links.requires_item: unknown item id '{requires_item}'")
            next_map = links.get("next")
            if next_map is not None:
                if not isinstance(next_map, str):
                    error(f"{where}.links.next: expected string or null")
                else:
                    pending_next.append((f"{where}.links.next", next_map))

        object_count += 1

    for where, next_map in pending_next:
        if next_map not in map_ids:
            error(f"{where}: unknown map id '{next_map}'")

    # --- cross references ---------------------------------------------
    for index, unit in enumerate(units):
        if not isinstance(unit, dict):
            continue
        where = f"units.units[{index}]"
        armor_id = unit.get("armor")
        if isinstance(armor_id, str) and armor_id not in armor_ids:
            error(f"{where}.armor: unknown item id '{armor_id}'")
        for slot in ("primary", "secondary"):
            weapon_id = unit.get(slot)
            if isinstance(weapon_id, str) and weapon_id not in weapon_ids:
                error(f"{where}.{slot}: unknown weapon id '{weapon_id}'")

    if errors:
        for message in errors:
            print(f"ERROR: {message}")
        print(f"FAIL: {len(errors)} error(s)")
        return 1

    print(f"OK: {object_count} objects")
    return 0


if __name__ == "__main__":
    sys.exit(main())
