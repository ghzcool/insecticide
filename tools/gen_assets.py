"""Генерирует плоские текстуры и простые звуки для прототипа.

    python tools/gen_assets.py

Всё детерминировано, без внешних зависимостей кроме numpy/Pillow.
"""

from __future__ import annotations

import math
import wave
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
TEX = ROOT / "game" / "assets" / "textures"
SFX = ROOT / "game" / "assets" / "audio"
SIZE = 512


def noise(seed: int, amount: float = 6.0) -> np.ndarray:
    rng = np.random.default_rng(seed)
    return rng.normal(0, amount, (SIZE, SIZE, 1))


def base(color: tuple[int, int, int], seed: int, amount: float = 5.0, vertical: float = 0.0) -> np.ndarray:
    arr = np.zeros((SIZE, SIZE, 3), np.float32)
    arr[:] = color
    arr += noise(seed, amount)
    if vertical:
        grad = np.linspace(-vertical, vertical, SIZE).reshape(SIZE, 1, 1)
        arr += grad
    return np.clip(arr, 0, 255)


def save(arr: np.ndarray, name: str) -> None:
    TEX.mkdir(parents=True, exist_ok=True)
    Image.fromarray(arr.astype(np.uint8)).save(TEX / name, optimize=True)
    print("tex", name)


def floor_deck() -> None:
    a = base((74, 86, 81), 1, 4.5, 6)
    # панельные швы по краям — тайл остаётся бесшовным
    a[0:3, :, :] *= 0.72
    a[-3:, :, :] *= 0.86
    a[:, 0:3, :] *= 0.72
    a[:, -3:, :] *= 0.86
    # редкие царапины
    rng = np.random.default_rng(11)
    for _ in range(40):
        x, y = rng.integers(10, SIZE - 30, 2)
        ln = int(rng.integers(8, 42))
        a[y : y + 1, x : x + ln, :] *= 0.93
    save(a, "floor_deck.png")


def floor_grate() -> None:
    a = base((44, 53, 50), 2, 3.0)
    for y in range(SIZE):
        band = y % 32
        if band < 7:
            a[y, :, :] *= 0.55
        elif band < 11:
            a[y, :, :] *= 1.22
    save(np.clip(a, 0, 255), "floor_grate.png")


def floor_hazard() -> None:
    a = base((138, 106, 42), 3, 3.0)
    yy, xx = np.mgrid[0:SIZE, 0:SIZE]
    stripes = ((xx + yy) // 48) % 2 == 0
    a[stripes] = np.array([22, 24, 24], np.float32)
    a += np.random.default_rng(12).normal(0, 4, (SIZE, SIZE, 1))
    save(np.clip(a, 0, 255), "floor_hazard.png")


def wall_panel() -> None:
    a = base((93, 104, 98), 4, 4.0, 8)
    a[0:4, :, :] *= 0.8
    a[:, 0:4, :] *= 0.78
    a[:, -4:, :] *= 0.9
    # заклёпки по углам
    for cx, cy in [(14, 14), (SIZE - 18, 14), (14, SIZE - 18), (SIZE - 18, SIZE - 18)]:
        a[cy - 4 : cy + 4, cx - 4 : cx + 4, :] *= 1.25
        a[cy - 3 : cy + 3, cx - 3 : cx + 3, :] *= 0.85
    save(np.clip(a, 0, 255), "wall_panel.png")


def write_wav(name: str, data: np.ndarray, rate: int = 44100) -> None:
    SFX.mkdir(parents=True, exist_ok=True)
    data = np.clip(data, -1, 1)
    pcm = (data * 32767).astype(np.int16)
    with wave.open(str(SFX / name), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(rate)
        w.writeframes(pcm.tobytes())
    print("sfx", name)


def env(n: int, attack: float = 0.002, decay: float = 0.15, rate: int = 44100) -> np.ndarray:
    t = np.arange(n) / rate
    a = np.clip(t / max(attack, 1e-4), 0, 1)
    d = np.exp(-t / max(decay, 1e-4))
    return a * d


def click() -> None:
    rate = 44100
    n = int(0.06 * rate)
    rng = np.random.default_rng(5)
    sig = rng.normal(0, 0.35, n) * env(n, 0.001, 0.012)
    sig += 0.25 * np.sin(2 * math.pi * 900 * np.arange(n) / rate) * env(n, 0.001, 0.02)
    write_wav("ui_click.wav", sig * 0.7)


def shot(name: str, decay: float, tone: float, vol: float) -> None:
    rate = 44100
    n = int(0.45 * rate)
    rng = np.random.default_rng(6)
    sig = rng.normal(0, 0.6, n) * env(n, 0.001, decay)
    sig += 0.5 * np.sin(2 * math.pi * tone * np.arange(n) / rate) * env(n, 0.001, decay * 0.6)
    write_wav(name, sig * vol)


def hit() -> None:
    rate = 44100
    n = int(0.25 * rate)
    rng = np.random.default_rng(7)
    sig = rng.normal(0, 0.4, n) * env(n, 0.001, 0.05)
    sig += 0.4 * np.sin(2 * math.pi * 90 * np.arange(n) / rate) * env(n, 0.001, 0.08)
    write_wav("hit.wav", sig * 0.8)


def death() -> None:
    rate = 44100
    n = int(0.7 * rate)
    t = np.arange(n) / rate
    freq = 320 * np.exp(-t * 4)
    phase = 2 * math.pi * np.cumsum(freq) / rate
    sig = 0.4 * np.sin(phase) * np.exp(-t / 0.25)
    write_wav("death.wav", sig)


def heal() -> None:
    rate = 44100
    n = int(0.5 * rate)
    t = np.arange(n) / rate
    sig = 0.0
    for i, f in enumerate([523, 659, 784]):
        sig = sig + 0.22 * np.sin(2 * math.pi * f * t) * np.exp(-t / (0.18 - i * 0.03))
    write_wav("heal.wav", sig)


def step() -> None:
    rate = 44100
    n = int(0.08 * rate)
    rng = np.random.default_rng(8)
    sig = rng.normal(0, 0.18, n) * env(n, 0.001, 0.015)
    write_wav("step.wav", sig)


def ambient() -> None:
    rate = 22050
    seconds = 24
    n = rate * seconds
    t = np.arange(n) / rate
    # низкий гул + медленная пульсация, петля по периоду
    drone = 0.12 * np.sin(2 * math.pi * 55 * t)
    drone += 0.07 * np.sin(2 * math.pi * 82.5 * t + 0.4)
    drone += 0.05 * np.sin(2 * math.pi * 110 * t + 1.1)
    breathe = 0.5 + 0.5 * np.sin(2 * math.pi * t / seconds)
    air = np.random.default_rng(9).normal(0, 0.012, n)
    air *= 0.6 + 0.4 * np.sin(2 * math.pi * t / (seconds / 3))
    sig = (drone * (0.55 + 0.45 * breathe) + air) * 0.8
    fade = int(0.5 * rate)
    sig[:fade] *= np.linspace(0, 1, fade)
    sig[-fade:] *= np.linspace(1, 0, fade)
    write_wav("ambient.wav", sig, rate)


def floor_tile() -> None:
    a = base((150, 148, 138), 21, 3.0)
    size = 128
    for y in range(SIZE):
        for x in range(SIZE):
            if x % size < 3 or y % size < 3:
                a[y, x, :] *= 0.72
    save(np.clip(a, 0, 255), "floor_tile.png")


def floor_blood() -> None:
    a = base((74, 86, 81), 22, 4.0, 5)
    rng = np.random.default_rng(23)
    for _ in range(26):
        cx, cy = rng.integers(0, SIZE, 2)
        r = int(rng.integers(6, 34))
        yy, xx = np.ogrid[-r:r, -r:r]
        mask = xx * xx + yy * yy <= r * r
        y0, y1 = max(0, cy - r), min(SIZE, cy + r)
        x0, x1 = max(0, cx - r), min(SIZE, cx + r)
        if y0 >= y1 or x0 >= x1:
            continue
        sub = mask[(y0 - (cy - r)):(y1 - (cy - r)), (x0 - (cx - r)):(x1 - (cx - r))]
        region = a[y0:y1, x0:x1, :]
        region[sub] = region[sub] * 0.35 + np.array([96, 24, 20], np.float32) * 0.65
    save(np.clip(a, 0, 255), "floor_blood.png")


def wall_hazard() -> None:
    a = base((93, 104, 98), 24, 4.0)
    yy, xx = np.mgrid[0:SIZE, 0:SIZE]
    stripes = ((xx + yy) // 56) % 2 == 0
    a[stripes] = np.array([120, 96, 40], np.float32)
    a += np.random.default_rng(25).normal(0, 3, (SIZE, SIZE, 1))
    save(np.clip(a, 0, 255), "wall_hazard.png")


def crate_metal() -> None:
    a = base((96, 104, 96), 26, 4.0)
    for x in range(SIZE):
        if x % 64 < 3:
            a[:, x, :] *= 0.7
    for y in range(0, SIZE, 64):
        a[y:y + 3, :, :] *= 0.7
    for cx, cy in [(20, 20), (SIZE - 24, 20), (20, SIZE - 24), (SIZE - 24, SIZE - 24)]:
        a[cy - 5:cy + 5, cx - 5:cx + 5, :] *= 1.35
    save(np.clip(a, 0, 255), "prop_crate.png")


def barrel_metal() -> None:
    a = base((86, 96, 100), 27, 4.0)
    for y in range(SIZE):
        if y % 128 < 10:
            a[y, :, :] *= 0.68
        if y % 128 in (60, 61, 62):
            a[y, :, :] *= 0.8
    save(np.clip(a, 0, 255), "prop_barrel.png")


def console_screen() -> None:
    a = base((46, 54, 52), 28, 3.0)
    a[70:200, 60:452, :] = np.array([24, 38, 36], np.float32)
    rng = np.random.default_rng(29)
    for i in range(70):
        x = int(rng.integers(70, 440))
        y = int(rng.integers(80, 190))
        ln = int(rng.integers(6, 40))
        a[y:y + 2, x:x + ln, :] = np.array([110, 200, 170], np.float32)
    a[220:250, 60:452, :] = np.array([120, 96, 40], np.float32)
    save(np.clip(a, 0, 255), "prop_console.png")


def door_panel() -> None:
    a = base((88, 98, 94), 30, 3.5)
    a[:, SIZE // 2 - 3:SIZE // 2 + 3, :] *= 0.6
    a[80:120, 60:452, :] = np.array([120, 96, 40], np.float32)
    save(np.clip(a, 0, 255), "wall_door.png")


def floor_office() -> None:
    a = base((96, 100, 104), 31, 3.0)
    for y in range(SIZE):
        for x in range(SIZE):
            if (x // 64 + y // 64) % 2 == 0:
                a[y, x, :] *= 1.04
    a[0:2, :, :] *= 0.85
    a[:, 0:2, :] *= 0.85
    save(np.clip(a, 0, 255), "floor_office.png")


def floor_lab() -> None:
    a = base((176, 180, 176), 32, 2.5)
    for y in range(SIZE):
        for x in range(SIZE):
            if x % 64 < 2 or y % 64 < 2:
                a[y, x, :] *= 0.78
    save(np.clip(a, 0, 255), "floor_lab.png")


def floor_dock() -> None:
    a = base((58, 64, 70), 33, 4.0)
    for y in range(SIZE):
        if y % 48 < 3:
            a[y, :, :] *= 0.7
    for x in range(0, SIZE, 128):
        a[:, x:x + 4, :] *= 0.75
    save(np.clip(a, 0, 255), "floor_dock.png")


def floor_cargo() -> None:
    a = base((104, 100, 92), 34, 5.0)
    rng = np.random.default_rng(35)
    for _ in range(120):
        x, y = rng.integers(0, SIZE - 10, 2)
        a[y:y + 2, x:x + 6, :] *= 0.92
    save(np.clip(a, 0, 255), "floor_cargo.png")


def main() -> None:
    floor_deck()
    floor_grate()
    floor_hazard()
    floor_tile()
    floor_blood()
    floor_office()
    floor_lab()
    floor_dock()
    floor_cargo()
    wall_panel()
    wall_hazard()
    door_panel()
    crate_metal()
    barrel_metal()
    console_screen()
    click()
    shot("shot_rifle.wav", 0.06, 180, 1.0)
    shot("shot_shotgun.wav", 0.1, 110, 1.1)
    hit()
    death()
    heal()
    step()
    ambient()
    print("done")


if __name__ == "__main__":
    main()
