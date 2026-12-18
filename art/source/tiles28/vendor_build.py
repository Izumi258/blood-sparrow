"""Pixelate all 29 tile faces and the three body cells without aging.

Source: https://github.com/lietxia/mahjong_graphic (M+ font licence, see vendor/LICENSE.txt).
Run from the project root: python -B art/source/tiles28/vendor_build.py.
Mesh, UV layout and tile28.glb stay unchanged. body.png preserves the original
bamboo back, ivory side and bamboo side, so repeated builds never compound loss.
"""
from pathlib import Path
import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[3]
VENDOR = Path(__file__).resolve().parent / "vendor"
BODY = Path(__file__).resolve().parent / "body.png"
ATLAS = ROOT / "assets/models/mahjong/tile28.png"
W, H, PAD = 120, 160, 4
LOW_W, LOW_H, COLORS = 80, 108, 24
BODY_COLORS = (16, 12, 16)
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


def stylize(im: Image.Image) -> Image.Image:
	"""仅保留 80×108 像素网格和有限色板，不添加泛黄、颗粒、积灰或磨损。"""
	low = im.resize((LOW_W, LOW_H), Image.Resampling.LANCZOS)
	a = np.asarray(low).astype(np.float32)
	luma = a.mean(axis=2)
	red_mask = (a[:, :, 0] - a[:, :, 1] > 18) & (a[:, :, 0] - a[:, :, 2] > 18) & (a[:, :, 0] > 65)
	# 20 色给干净底色与蓝黑/绿油墨，另固定 4 色保护红色点和赤五。
	quantized = low.quantize(colors=COLORS - 4, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE).convert("RGB")
	q = np.asarray(quantized).copy()
	red_levels = np.digitize(luma, [55, 85, 140])
	red_colors = np.array([[77, 31, 34], [125, 37, 39], [166, 51, 47], [201, 105, 82]], dtype=np.uint8)
	q[red_mask] = red_colors[red_levels[red_mask]]
	quantized = Image.fromarray(q, "RGB")
	assert len(quantized.getcolors(LOW_W * LOW_H) or []) <= COLORS
	return quantized.resize((W, H), Image.Resampling.NEAREST)


assert len(FACES) == SLOTS and (ATLAS).exists()
missing = [n for n in FACES if n and not (VENDOR / f"{n}.png").exists()]
assert not missing, missing
atlas = Image.open(ATLAS).convert("RGB")
for i in range(SLOTS):
	styled = stylize(face(i))
	cell = Image.fromarray(np.pad(np.array(styled), ((PAD, PAD), (PAD, PAD), (0, 0)), mode="edge"))
	atlas.paste(cell, (i % 8 * 128, i // 8 * 168))
body_source = Image.open(BODY).convert("RGB")
assert body_source.size == (3 * 128, 168)
for i, colors in enumerate(BODY_COLORS):
	cell = body_source.crop((i * 128, 0, (i + 1) * 128, 168))
	low = cell.resize((LOW_W, LOW_H), Image.Resampling.LANCZOS)
	styled = low.quantize(colors=colors, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE)
	assert len(styled.getcolors(LOW_W * LOW_H) or []) <= colors
	atlas.paste(styled.convert("RGB").resize((128, 168), Image.Resampling.NEAREST), ((i + SLOTS) % 8 * 128, 3 * 168))
atlas.save(ATLAS)
print(f"PASS {SLOTS} clean faces + 3 body cells, {LOW_W}x{LOW_H}, nearest; no aging")
