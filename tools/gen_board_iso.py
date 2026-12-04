"""Генератор борда 03 (изометрия) для произвольного угла камеры.

    python tools/gen_board_iso.py            # 55° по умолчанию
    python tools/gen_board_iso.py 60
"""

from __future__ import annotations

import math
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "docs" / "03-art" / "boards" / "03-isometric.svg"

W, H = 1600, 1000
TW = 64                      # ширина клетки на экране
PITCH = int(sys.argv[1]) if len(sys.argv) > 1 else 55
TH = round(TW * math.sin(math.radians(PITCH)))   # высота ромба

X0, Y0 = 420, 215
COLS, ROWS = 10, 8

C = {
    "bg": "#14181A",
    "metal": "#4A5450",
    "dark": "#161B1A",
    "floor": "#1C2321",
    "grid": "#3A443F",
    "light": "#D6E4E0",
    "amber": "#F2A03D",
    "red": "#D64533",
    "blue": "#5FA8D3",
    "muted": "#8C8578",
    "chitin": "#2E2320",
}


def iso(cx: float, cy: float, z: float = 0.0) -> tuple[float, float]:
    return (X0 + (cx - cy) * TW / 2, Y0 + (cx + cy) * TH / 2 - z)


def pts(seq) -> str:
    return " ".join(f"{x:.1f},{y:.1f}" for x, y in seq)


def box(cx: float, cy: float, w: float, d: float, h: float, top: str, left: str, right: str, stroke: str = C["dark"]) -> str:
    p00, p10 = iso(cx, cy), iso(cx + w, cy)
    p11, p01 = iso(cx + w, cy + d), iso(cx, cy + d)
    lift = lambda p: (p[0], p[1] - h)
    return (
        f'<polygon points="{pts([p01, p11, lift(p11), lift(p01)])}" fill="{left}" stroke="{stroke}" stroke-width="1"/>'
        f'<polygon points="{pts([p10, p11, lift(p11), lift(p10)])}" fill="{right}" stroke="{stroke}" stroke-width="1"/>'
        f'<polygon points="{pts([lift(p00), lift(p10), lift(p11), lift(p01)])}" fill="{top}" stroke="{stroke}" stroke-width="1"/>'
    )


def unit(cx: float, cy: float, color: str) -> str:
    x, y = iso(cx + 0.5, cy + 0.5)
    return (
        f'<ellipse cx="{x:.1f}" cy="{y:.1f}" rx="25" ry="12.5" fill="{color}" opacity="0.18"/>'
        f'<ellipse cx="{x:.1f}" cy="{y:.1f}" rx="25" ry="12.5" fill="none" stroke="{color}" stroke-width="2"/>'
        f'<rect x="{x-7:.1f}" y="{y-34:.1f}" width="14" height="26" rx="6" fill="{color}"/>'
        f'<circle cx="{x:.1f}" cy="{y-38:.1f}" r="7" fill="{color}"/>'
    )


def build() -> str:
    s: list[str] = []
    add = s.append

    add(f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {W} {H}" width="{W}" height="{H}" font-family="Segoe UI, Arial, sans-serif">')
    add("<title>Борд 03 — как читается тактика</title>")
    add(f"<desc>Изометрия при угле камеры {PITCH} градусов: сетка, стены, укрытия, линия видимости.</desc>")
    add(f'<rect width="{W}" height="{H}" fill="{C["bg"]}"/>')

    # --- header ---
    add(f'<text x="96" y="48" font-size="12" letter-spacing="2" fill="{C["muted"]}">03 · ART DIRECTION · BOARD 03</text>')
    add(f'<text x="96" y="110" font-size="44" font-weight="700" letter-spacing="1" fill="{C["light"]}">КАК ЧИТАЕТСЯ ТАКТИКА</text>')
    add(f'<text x="96" y="146" font-size="16" fill="{C["muted"]}">Изометрия без сюрпризов: клетка, стена, укрытие и линия видимости читаются с одного взгляда.</text>')
    add(f'<text x="1520" y="52" font-size="12" letter-spacing="2" fill="{C["muted"]}" text-anchor="end">СЕТКА {COLS} × {ROWS} · КЛЕТКА {TW} × {TH}</text>')
    add(f'<text x="1520" y="76" font-size="12" letter-spacing="2" fill="{C["amber"]}" text-anchor="end">ОРТОГРАФИЯ · {PITCH}°</text>')

    # --- angle diagram ---
    ax, ay = 1000, 170
    a = math.radians(PITCH)
    ex, ey = ax + 150 * math.cos(a), ay - 150 * math.sin(a)
    add(f'<line x1="{ax}" y1="{ay}" x2="{ax+155}" y2="{ay}" stroke="{C["metal"]}" stroke-width="1.5"/>')
    add(f'<line x1="{ax}" y1="{ay}" x2="{ex:.1f}" y2="{ey:.1f}" stroke="{C["amber"]}" stroke-width="2.5"/>')
    add(f'<path d="M {ax+52} {ay} A 52 52 0 0 0 {ax + 52*math.cos(a):.1f} {ay - 52*math.sin(a):.1f}" fill="none" stroke="{C["amber"]}" stroke-width="1.5" opacity="0.7"/>')
    add(f'<text x="{ax+62}" y="{ay-26}" font-size="14" font-weight="700" fill="{C["amber"]}">{PITCH}°</text>')
    add(f'<text x="{ax+155}" y="{ay+16}" font-size="9" letter-spacing="2" fill="{C["muted"]}" text-anchor="end">ВЫСОТА КАМЕРЫ</text>')

    # --- floor ---
    c00, c10 = iso(0, 0), iso(COLS, 0)
    c11, c01 = iso(COLS, ROWS), iso(0, ROWS)
    add(f'<defs><pattern id="isoTile" width="{TW}" height="{TH}" patternUnits="userSpaceOnUse" patternTransform="translate({X0},{Y0 - TH/2})">'
        f'<path d="M0 {TH/2} L{TW/2} 0 L{TW} {TH/2} L{TW/2} {TH} Z" fill="none" stroke="{C["grid"]}" stroke-width="1" opacity="0.55"/></pattern></defs>')
    add(f'<polygon points="{pts([c00, c10, c11, c01])}" fill="{C["floor"]}"/>')
    add(f'<polygon points="{pts([c00, c10, c11, c01])}" fill="url(#isoTile)"/>')
    add(f'<polygon points="{pts([c00, c10, c11, c01])}" fill="none" stroke="{C["metal"]}" stroke-width="2" opacity="0.8"/>')

    # --- walls: far edges (y=0) and (x=COLS) ---
    add(box(0, -0.35, COLS, 0.35, 46, C["metal"], "#3A443F", "#2A322E"))
    add(box(COLS, 0, 0.35, ROWS, 46, C["metal"], "#2A322E", C["chitin"]))

    # --- crates / cover ---
    add(box(6, 6, 1, 1, 26, C["metal"], "#3A443F", C["chitin"]))
    add(box(6, 2, 1, 1, 22, C["metal"], "#3A443F", C["chitin"]))

    # --- LOS ---
    b = iso(4.5, 5.5)
    e = iso(8.5, 3.5)
    add(f'<line x1="{b[0]:.1f}" y1="{b[1]-20:.1f}" x2="{e[0]:.1f}" y2="{e[1]-20:.1f}" stroke="{C["amber"]}" stroke-width="2" stroke-dasharray="7 5" opacity="0.9"/>')
    add(f'<text x="{(b[0]+e[0])/2-30:.1f}" y="{(b[1]+e[1])/2-30:.1f}" font-size="10" letter-spacing="1.6" fill="{C["amber"]}">ВИДИТ</text>')

    w = iso(COLS, 6.5)
    add(f'<line x1="{b[0]:.1f}" y1="{b[1]-20:.1f}" x2="{w[0]-14:.1f}" y2="{w[1]-20:.1f}" stroke="{C["red"]}" stroke-width="2" stroke-dasharray="6 5"/>')
    add(f'<path d="M {w[0]-22} {w[1]-28} l 10 10 M {w[0]-12} {w[1]-28} l -10 10" stroke="{C["red"]}" stroke-width="2.5"/>')
    add(f'<text x="{w[0]-70:.1f}" y="{w[1]-44:.1f}" font-size="10" letter-spacing="1.4" fill="{C["red"]}" text-anchor="end">НЕ ВИДИТ</text>')

    # --- units ---
    add(unit(2, 6, C["blue"]))
    add(unit(4, 5, C["blue"]))
    add(unit(8, 3, C["red"]))

    # --- legend ---
    lx, ly = 1010, 215
    add(f'<rect x="{lx}" y="{ly}" width="510" height="300" fill="{C["dark"]}" stroke="{C["metal"]}" stroke-width="1"/>')
    add(f'<text x="{lx+24}" y="{ly+36}" font-size="12" letter-spacing="2" fill="{C["muted"]}">ЛЕГЕНДА</text>')
    rows = [
        ("circle", C["blue"], "Свой", "синий маркер"),
        ("circle", C["red"], "Враг", "красный маркер"),
        ("box", C["metal"], "Укрытие", "помеха атакующему"),
        ("thin", "#2E2320", "Стена", "режет LOS"),
    ]
    for i, (kind, color, name, note) in enumerate(rows):
        y = ly + 80 + i * 54
        if kind == "circle":
            add(f'<circle cx="{lx+34}" cy="{y}" r="8" fill="{color}"/>')
        elif kind == "box":
            add(f'<polygon points="{lx+22},{y+6} {lx+34},{y} {lx+46},{y+6} {lx+34},{y+12}" fill="{color}"/>'
                f'<polygon points="{lx+22},{y+6} {lx+34},{y+12} {lx+34},{y+22} {lx+22},{y+16}" fill="{color}" opacity="0.7"/>'
                f'<polygon points="{lx+34},{y+12} {lx+46},{y+6} {lx+46},{y+16} {lx+34},{y+22}" fill="{color}" opacity="0.5"/>')
        else:
            add(f'<rect x="{lx+22}" y="{y-6}" width="26" height="12" fill="{color}" stroke="{C["metal"]}"/>')
        add(f'<text x="{lx+70}" y="{y+5}" font-size="15" fill="{C["light"]}">{name}</text>')
        add(f'<text x="{lx+490}" y="{y+5}" font-size="10" fill="{C["metal"]}" text-anchor="end">{note}</text>')

    # --- what matters ---
    add(f'<rect x="{lx}" y="{ly+326}" width="510" height="180" fill="none" stroke="{C["metal"]}" stroke-width="1" stroke-dasharray="4 4" opacity="0.8"/>')
    add(f'<text x="{lx+24}" y="{ly+360}" font-size="12" letter-spacing="2" fill="{C["amber"]}">ЧТО ВАЖНО</text>')
    bullets = [
        "Юнит крупнее клетки на 15–20%.",
        "Толстый контур, без мелких деталей.",
        "Цвет — только маркер и оружие.",
        "Стены режут LOS, укрытия — нет.",
        "Свет = информация о состоянии.",
    ]
    for i, btxt in enumerate(bullets):
        add(f'<text x="{lx+24}" y="{ly+392+i*24}" font-size="12" fill="{C["muted"]}">· {btxt}</text>')

    # --- cards ---
    cards = [
        ("1", "1 клетка = 1 шаг", "Шаг по ортогонали, 4 направления. Движение дробится до и после действий."),
        ("2", "Присед: движение ÷2", "Стоя 6 шагов, в приседе 3. Зато стрельба с преимуществом и по тебе — помеха."),
        ("3", "Укрытие: помеха", "Присед за ящиком даёт помеху атакующему. LOS не блокирует, только стены."),
        ("4", f"Камера {PITCH}°, ортография", "Выше, ближе к плану: больше обзора, клетки читаются. Поворот 90°, один экран 12–16 клеток."),
    ]
    for i, (num, title, body) in enumerate(cards):
        x = 100 + i * 360
        y = 760
        add(f'<rect x="{x}" y="{y}" width="320" height="150" fill="{C["dark"]}" stroke="{C["metal"]}" stroke-width="1"/>')
        add(f'<circle cx="{x+34}" cy="{y+42}" r="14" fill="none" stroke="{C["amber"]}" stroke-width="1.5"/>')
        add(f'<text x="{x+34}" y="{y+47}" font-size="13" fill="{C["amber"]}" text-anchor="middle">{num}</text>')
        add(f'<text x="{x+58}" y="{y+48}" font-size="16" font-weight="600" fill="{C["light"]}">{title}</text>')
        for k, line in enumerate(body.split(". ")):
            add(f'<text x="{x+24}" y="{y+80+k*20}" font-size="11" fill="{C["muted"]}">{line.strip(".")}.</text>')

    add(f'<text x="96" y="958" font-size="11" fill="{C["metal"]}">Схема, не финальный арт. Числа клеток и LOS — те же, что в GDD.</text>')
    add(f'<text x="1520" y="958" font-size="11" fill="{C["metal"]}" text-anchor="end">03 / 05</text>')
    add("</svg>")
    return "\n".join(s)


if __name__ == "__main__":
    OUT.write_text(build(), encoding="utf-8")
    print(f"ok -> {OUT} (pitch {PITCH}, tile {TW}x{TH})")
