"""Replace the 29 tile faces in tile28.png with the vendor set in vendor/.

Source: https://github.com/lietxia/mahjong_graphic (M+ font licence, see vendor/LICENSE.txt).
Run from the project root: python -B art/source/tiles28/vendor_build.py
Mesh, UV layout and slots 29-31 stay untouched, so tile28.glb needs no rebuild.
"""
from pathlib import Path
import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[3]
VENDOR = Path(__file__).resolve().parent / "vendor"
ATLAS = ROOT / "assets/models/mahjong/tile28.png"
W, H, PAD = 120, 160, 4
SLOTS = 29
# Order matches rules/tiles.gd FACES. None leaves 白板 blank.
FACES = ["1m", "9m"] + [f"{n}p" for n in range(1, 10)] + [f"{n}s" for n in range(1, 10)] + \
	["1z", "2z", "3z", "4z", None, "6z", "7z", "0p", "0s"]


def material(seed: int) -> Image.Image:
	y, x = np.mgrid[:H, :W]
	edge = np.minimum.reduce([x, y, W - 1 - x, H - 1 - y])
	v = np.random.default_rng(seed).normal(0, 1.05, x.shape) - 11 * np.exp(-edge / 5)
	return Image.fromarray(np.clip(np.array([250, 248, 240]) + v[:, :, None], 0, 255).astype("uint8"))


def face(index: int) -> Image.Image:
	im = material(1000 + index)
	name = FACES[index]
	if name:
		card = Image.open(VENDOR / f"{name}.png").convert("RGBA")
		card.thumbnail((W, H), Image.Resampling.LANCZOS)
		im.paste(card, ((W - card.width) // 2, (H - card.height) // 2), card)
	return im


assert len(FACES) == SLOTS and (ATLAS).exists()
missing = [n for n in FACES if n and not (VENDOR / f"{n}.png").exists()]
assert not missing, missing
atlas = Image.open(ATLAS).convert("RGB")
for i in range(SLOTS):
	cell = Image.fromarray(np.pad(np.array(face(i)), ((PAD, PAD), (PAD, PAD), (0, 0)), mode="edge"))
	atlas.paste(cell, (i % 8 * 128, i // 8 * 168))
atlas.save(ATLAS)
print(f"PASS {SLOTS} vendor faces into {ATLAS.relative_to(ROOT)}, 3 body slots kept")
