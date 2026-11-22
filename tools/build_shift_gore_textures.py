#!/usr/bin/env python3
"""Deterministic generator for 0.5.9 shift metamorphosis gore erosion textures.

Outputs:
  common/media/textures/Body/WTAGarou_ShiftGore_01.png .. 12.png      (256x256 RGBA, human/Crinos body & legs)
  common/media/textures/Body/WTAGarou_ShiftGoreWolf_01.png .. 12.png  (512x512 RGBA, wolf body, wolf head & tail)

Uses heavily domain-warped multi-octave tileable FBM + high-frequency ragged
erosion detail so blotch edges look irregular, organic, and visceral rather
than circular, advancing smoothly from ~8% blotches (01) to 100% coverage (12).
"""
from __future__ import annotations

import os
from pathlib import Path
import numpy as np
from PIL import Image

STEPS = 12
SEED = 42059


def _smoothstep(t: np.ndarray) -> np.ndarray:
    t = np.clip(t, 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def _quintic(t: np.ndarray) -> np.ndarray:
    t = np.clip(t, 0.0, 1.0)
    return t * t * t * (t * (t * 6.0 - 15.0) + 10.0)


def _tileable_grad_noise(u: np.ndarray, v: np.ndarray, freq: int, rng: np.random.Generator) -> np.ndarray:
    """Tileable 2D Perlin gradient noise mapped to [0, 1] with period `freq`."""
    angles = rng.uniform(0.0, 2.0 * np.pi, size=(freq, freq)).astype(np.float32)
    gx = np.cos(angles)
    gy = np.sin(angles)

    x = (u % 1.0) * freq
    y = (v % 1.0) * freq
    x0 = np.floor(x).astype(np.int32) % freq
    y0 = np.floor(y).astype(np.int32) % freq
    x1 = (x0 + 1) % freq
    y1 = (y0 + 1) % freq
    dx = x - np.floor(x)
    dy = y - np.floor(y)

    n00 = gx[y0, x0] * dx + gy[y0, x0] * dy
    n10 = gx[y0, x1] * (dx - 1.0) + gy[y0, x1] * dy
    n01 = gx[y1, x0] * dx + gy[y1, x0] * (dy - 1.0)
    n11 = gx[y1, x1] * (dx - 1.0) + gy[y1, x1] * (dy - 1.0)

    wx = _quintic(dx)
    wy = _quintic(dy)
    nx0 = n00 + (n10 - n00) * wx
    nx1 = n01 + (n11 - n01) * wx
    val = nx0 + (nx1 - nx0) * wy
    return np.clip(val * 0.72 + 0.5, 0.0, 1.0)


def _fbm(u: np.ndarray, v: np.ndarray, octaves: list[tuple[int, float]], rng: np.random.Generator) -> np.ndarray:
    acc = np.zeros_like(u, dtype=np.float32)
    wsum = 0.0
    for freq, weight in octaves:
        acc += weight * _tileable_grad_noise(u, v, freq, rng)
        wsum += weight
    return acc / max(1e-6, wsum)


def _build_fields(size: int) -> tuple[np.ndarray, np.ndarray]:
    """Return (erosion_field, color_mottle_field) at `size x size` from identical UV seed."""
    rng = np.random.default_rng(SEED)
    coords = (np.arange(size, dtype=np.float32) + 0.5) / float(size)
    u, v = np.meshgrid(coords, coords)

    # Two-stage organic domain warp so blotches twist and branch irregularly
    q1 = _fbm(u, v, [(4, 0.55), (9, 0.30), (19, 0.15)], rng) - 0.5
    q2 = _fbm(u + 0.37, v + 0.61, [(4, 0.55), (9, 0.30), (19, 0.15)], rng) - 0.5
    u1 = u + q1 * 0.22
    v1 = v + q2 * 0.22

    r1 = _fbm(u1 + 0.19, v1 + 0.83, [(7, 0.55), (15, 0.30), (31, 0.15)], rng) - 0.5
    r2 = _fbm(u1 + 0.73, v1 + 0.29, [(7, 0.55), (15, 0.30), (31, 0.15)], rng) - 0.5
    uw = u1 + r1 * 0.14
    vw = v1 + r2 * 0.14

    # Multi-scale blotch field + strong mid/high-frequency ragged edge breakup
    macro = _fbm(uw, vw, [(4, 0.42), (8, 0.32), (16, 0.26)], rng)
    ragged = _fbm(u1, v1, [(14, 0.40), (28, 0.35), (52, 0.25)], rng)
    veins = 1.0 - np.abs(_tileable_grad_noise(uw, vw, 9, rng) * 2.0 - 1.0)
    raw = 0.52 * macro + 0.33 * ragged + 0.15 * (veins * veins)

    # Quantile-normalize to [0.02, 0.98] so steps 1..11 sweep coverage ~8% -> ~92% evenly
    order = np.argsort(raw.ravel())
    ranks = np.empty_like(order, dtype=np.float32)
    ranks[order] = np.linspace(0.02, 0.98, raw.size, dtype=np.float32)
    erosion = ranks.reshape(raw.shape)

    # Rich dark-red visceral mottling (clotted dark maroon crevices + arterial crimson blotches)
    mottle_body = _fbm(uw + 0.41, vw + 0.17, [(5, 0.38), (11, 0.30), (23, 0.20), (45, 0.12)], rng)
    mottle_ridge = 1.0 - np.abs(_tileable_grad_noise(uw + 0.11, vw + 0.53, 12, rng) * 2.0 - 1.0)
    mottle = 0.72 * mottle_body + 0.28 * (mottle_ridge * mottle_ridge)
    m_min, m_max = float(mottle.min()), float(mottle.max())
    mottle = (mottle - m_min) / max(1e-6, m_max - m_min)
    return erosion, mottle


def _render_set(out_dir: Path, prefix: str, size: int) -> list[Path]:
    erosion, mottle = _build_fields(size)
    written: list[Path] = []

    # Dark arterial crimson palette:
    #   crevice / clotted dark maroon: (36, 3, 5)
    #   mid visceral dark red:         (84, 8, 11)
    #   wet arterial crimson blotch:   (126, 15, 18)
    m1 = _smoothstep(mottle * 1.35)
    m2 = _smoothstep((mottle - 0.45) / 0.55)
    base_r = 36.0 + (84.0 - 36.0) * m1 + (126.0 - 84.0) * m2
    base_g = 3.0 + (8.0 - 3.0) * m1 + (15.0 - 8.0) * m2
    base_b = 5.0 + (11.0 - 5.0) * m1 + (18.0 - 11.0) * m2

    softness = 0.042
    for step in range(1, STEPS + 1):
        if step == STEPS:
            alpha_f = np.ones_like(erosion, dtype=np.float32)
            rim = np.zeros_like(erosion, dtype=np.float32)
        else:
            # Uniformly spaced coverage targets from ~8.3% (step 1) to ~91.7% (step 11)
            target_cov = step / float(STEPS)
            cutoff = 1.0 - target_cov
            alpha_f = _smoothstep((erosion - (cutoff - softness)) / (2.0 * softness))
            # Darker coagulated rim along the active erosion edge
            rim = np.clip(1.0 - np.abs(alpha_f - 0.55) / 0.45, 0.0, 1.0) * 0.38

        r = np.clip(np.round(base_r * (1.0 - rim)), 0, 255).astype(np.uint8)
        g = np.clip(np.round(base_g * (1.0 - rim)), 0, 255).astype(np.uint8)
        b = np.clip(np.round(base_b * (1.0 - rim)), 0, 255).astype(np.uint8)
        a = np.clip(np.round(alpha_f * 255.0), 0, 255).astype(np.uint8)

        zero = a == 0
        r = np.where(zero, 36, r)
        g = np.where(zero, 3, g)
        b = np.where(zero, 5, b)

        rgba = np.stack([r, g, b, a], axis=-1)
        path = out_dir / f"{prefix}_{step:02d}.png"
        Image.fromarray(rgba, mode="RGBA").save(path, format="PNG", optimize=True, compress_level=9)
        written.append(path)
    return written


def main() -> None:
    repo_mod = Path(__file__).resolve().parents[1]
    out_dir = repo_mod / "common" / "media" / "textures" / "Body"
    out_dir.mkdir(parents=True, exist_ok=True)
    body_paths = _render_set(out_dir, "WTAGarou_ShiftGore", 256)
    wolf_paths = _render_set(out_dir, "WTAGarou_ShiftGoreWolf", 512)
    total_kb = sum(p.stat().st_size for p in body_paths + wolf_paths) / 1024.0
    print(f"Generated {len(body_paths)} body (256x256) + {len(wolf_paths)} wolf (512x512) shift gore PNGs ({total_kb:.1f} KB total)")


if __name__ == "__main__":
    os.environ.setdefault("PYTHONDONTWRITEBYTECODE", "1")
    main()
