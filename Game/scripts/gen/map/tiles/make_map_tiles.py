"""Procedural top-down ground tile textures for the Crossy-Road escort board.

v2 (2026-07-19): HD PIXEL-ART pass to match the new target mockup (chunky
quantized pixels, warm saturated palette). Art is authored on a 32x32 grid and
upscaled x8 with NEAREST to 256x256 — in-engine the material uses nearest
filtering so texels stay crisp. Every texture remains SEAMLESS (periodic value
noise / per-texel hash) so adjacent board tiles read as one continuous surface.

Outputs 256x256 RGB PNGs: grass / water / path / plank (+ _contact.png sheet).
"""
import numpy as np
from PIL import Image
import sys
from pathlib import Path

SIZE = 256          # shipped texture size
ART = 32            # pixel-art logical grid (upscaled x8, nearest)
SCALE = SIZE // ART


def _smooth(t):
    return t * t * (3.0 - 2.0 * t)


def periodic_noise(size, period, seed):
    """Seamless value noise: random lattice tiled periodically + bilinear smooth."""
    rng = np.random.default_rng(seed)
    lattice = rng.random((period, period)).astype(np.float64)
    coords = np.linspace(0.0, period, size, endpoint=False)
    i0 = np.floor(coords).astype(int) % period
    i1 = (i0 + 1) % period
    f = _smooth(coords - np.floor(coords))
    gy0 = lattice[i0][:, :]
    gy1 = lattice[i1][:, :]
    rows = gy0 * (1 - f)[:, None] + gy1 * f[:, None]
    c0 = rows[:, i0]
    c1 = rows[:, i1]
    out = c0 * (1 - f)[None, :] + c1 * f[None, :]
    return out


def fbm(size, seed, octaves=(4, 8), amps=(0.65, 0.35)):
    acc = np.zeros((size, size))
    for o, a in zip(octaves, amps):
        acc += a * periodic_noise(size, o, seed + o)
    acc -= acc.min()
    acc /= max(acc.max(), 1e-6)
    return acc


def _palette_pick(n, palette, skew=1.0):
    """Quantize noise 0..1 into len(palette) bands -> (ART,ART,3) uint-ish float."""
    q = np.clip((np.power(n, skew) * len(palette)).astype(int), 0, len(palette) - 1)
    pal = np.array(palette, float)
    return pal[q]


def _speckle(rng, art, prob):
    return rng.random((art, art)) < prob


def _upscale(img32):
    img = Image.fromarray(np.clip(img32, 0, 255).astype(np.uint8), "RGB")
    return img.resize((SIZE, SIZE), Image.NEAREST)


def save32(arr32, path):
    _upscale(arr32).save(path)
    print("wrote", path)


def grass(path):
    # Warm yellow-green, 4 quantized tones + bright blade px + dark holes.
    n = fbm(ART, 11)
    base = _palette_pick(n, [(86, 130, 44), (104, 156, 52), (118, 176, 60), (136, 196, 74)], skew=1.05)
    # subtle horizontal mow band (every 8 rows) — reads as groomed turf strips.
    band = (np.arange(ART) // 8 % 2 == 0).astype(float) * 0.05 + 0.975
    base = base * band[:, None, None]
    rng = np.random.default_rng(77)
    bright = _speckle(rng, ART, 0.045)
    base[bright] = (170, 218, 96)
    dark = _speckle(rng, ART, 0.035)
    base[dark] = (72, 108, 38)
    save32(base, path)


def water(path):
    # Flat saturated cyan with big quantized darker patches + rare sparkle px.
    # (Fallback only — the live river uses water.gdshader; keep both in the same key.)
    n = fbm(ART, 5, octaves=(3, 6), amps=(0.7, 0.3))
    base = _palette_pick(n, [(24, 100, 170), (33, 126, 198), (47, 160, 224), (47, 160, 224)])
    rng = np.random.default_rng(41)
    spark = _speckle(rng, ART, 0.02) & (n > 0.55)
    base[spark] = (214, 240, 255)
    save32(base, path)


def path(path_out):
    # Warm ochre dirt, 4 tones + chunky pebble blobs + along-road (x) streaks.
    n = fbm(ART, 13)
    base = _palette_pick(n, [(140, 100, 52), (166, 122, 64), (186, 142, 78), (204, 162, 94)], skew=1.1)
    # per-row multiplier -> streaks running along the road (u axis).
    rowmul = 0.96 + 0.08 * periodic_noise(ART, 6, 19)[:, 0]
    base = base * rowmul[:, None, None]
    # pebbles: threshold mid-freq noise -> sparse chunky blobs, warm sand-grey.
    peb = periodic_noise(ART, 10, 29)
    base[peb > 0.91] = (182, 158, 122)
    base[peb < 0.04] = (126, 88, 46)
    rng = np.random.default_rng(23)
    base[_speckle(rng, ART, 0.02)] = (216, 178, 112)
    save32(base, path_out)


def plank(path_out):
    # 4 warm planks (vertical seams), per-plank tint + quantized grain + notch px.
    yy, xx = np.mgrid[0:ART, 0:ART].astype(float)
    n = fbm(ART, 21, octaves=(4, 8), amps=(0.6, 0.4))
    plank_w = ART // 4
    idx = (xx // plank_w).astype(int)
    rng = np.random.default_rng(5)
    tint = rng.uniform(0.88, 1.10, size=8)[idx]
    grain = 0.5 + 0.5 * np.sin(yy / 2.3 + n * 5.0 + idx * 1.7)
    base = _palette_pick(_smooth(grain * 0.55 + n * 0.45),
                         [(126, 84, 46), (150, 104, 58), (172, 126, 74), (196, 148, 92)])
    base = base * tint[..., None]
    seam = (xx % plank_w) < 1.0
    base[seam] = (86, 56, 30)
    notch = _speckle(rng, ART, 0.02)
    base[notch] = (108, 72, 40)
    save32(base, path_out)


def main(out_dir):
    out = Path(out_dir)
    out.mkdir(parents=True, exist_ok=True)
    grass(out / "grass.png")
    water(out / "water.png")
    path(out / "path.png")
    plank(out / "plank.png")
    sheet = Image.new("RGB", (SIZE * 2, SIZE * 2))
    for i, name in enumerate(["grass", "water", "path", "plank"]):
        im = Image.open(out / f"{name}.png")
        sheet.paste(im, ((i % 2) * SIZE, (i // 2) * SIZE))
    sheet.save(out / "_contact.png")
    print("wrote", out / "_contact.png")


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "tiles")
