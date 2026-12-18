"""Replace and stylize the 29 tile faces in tile28.png from vendor/.

Source: https://github.com/lietxia/mahjong_graphic (M+ font licence, see vendor/LICENSE.txt).
Run from the project root: python -B art/source/tiles28/vendor_build.py
Mesh, UV layout and slots 29-31 stay untouched, so tile28.glb needs no rebuild.
Always rebuilds from the vendor originals, so repeated runs do not compound aging.
"""
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[3]
VENDOR = Path(__file__).resolve().parent / "vendor"
ATLAS = ROOT / "assets/models/mahjong/tile28.png"
W, H, PAD = 120, 160, 4
LOW_W, LOW_H, COLORS = 80, 108, 24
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


def stylize(im: Image.Image, index: int) -> Image.Image:
	"""已确认的五筒试点参数：80×108、每面最多 24 色、轻度 PS1 颗粒与可见边角磨耗。"""
	low = im.resize((LOW_W, LOW_H), Image.Resampling.LANCZOS)
	a = np.asarray(low).astype(np.float32)
	luma = a.mean(axis=2)
	red_mask = (a[:, :, 0] - a[:, :, 1] > 18) & (a[:, :, 0] - a[:, :, 2] > 18) & (a[:, :, 0] > 65)

	# 加强但仍克制的象牙泛黄；暗色油墨保留原有红/蓝关系。
	a *= np.array([0.955, 0.925, 0.845], dtype=np.float32)
	y, x = np.mgrid[:LOW_H, :LOW_W]
	edge = np.minimum.reduce([x, y, LOW_W - 1 - x, LOW_H - 1 - y])
	# 保留已确认五筒的随机序列，其余牌面使用独立但可复现的序列。
	rng = np.random.default_rng(2506 if index == 6 else 7103 + index * 37)
	noise = rng.normal(0.0, 1.05, (LOW_H, LOW_W))
	bayer = (np.array([
		[0, 8, 2, 10],
		[12, 4, 14, 6],
		[3, 11, 1, 9],
		[15, 7, 13, 5],
	], dtype=np.float32) / 16.0 - 0.5)[y % 4, x % 4] * 3.0
	mottle = np.asarray(Image.fromarray(rng.normal(0, 1, (14, 10)).astype(np.float32), "F").resize(
		(LOW_W, LOW_H), Image.Resampling.BILINEAR))
	light_mask = np.clip((luma - 145.0) / 75.0, 0.0, 1.0)
	variation = (noise + bayer + mottle * 2.4 - 5.2 * np.exp(-edge / 2.8)) * light_mask
	a += variation[:, :, None]
	a[:, :, 2] -= 2.8 * np.exp(-edge / 6.0) * light_mask
	# 少量灰尘停在蓝黑油墨与象牙底交界的浅槽，不覆盖红色油墨。
	dark = luma < 105
	ink_edge = np.zeros_like(dark)
	for dy, dx in [(0, 1), (0, -1), (1, 0), (-1, 0)]:
		ink_edge |= dark & (np.roll(luma, (dy, dx), axis=(0, 1)) > 155)
	dust = ink_edge & ~red_mask & (rng.random((LOW_H, LOW_W)) < 0.055)
	a[dust] = a[dust] * 0.55 + np.array([139, 123, 94], dtype=np.float32) * 0.45
	low = Image.fromarray(np.clip(a, 0, 255).astype(np.uint8), "RGB")

	# 边角掉漆和短磨痕；不做大裂纹、血迹或厚污渍。
	draw = ImageDraw.Draw(low)
	chips = [
		([(0, 0), (5, 0), (4, 1), (2, 1), (2, 3), (1, 3), (1, 5), (0, 5)], (128, 113, 88)),
		([(79, 7), (79, 12), (77, 11), (77, 9), (78, 8)], (139, 122, 93)),
		([(0, 102), (2, 102), (2, 104), (4, 105), (3, 107), (0, 107)], (133, 116, 87)),
		([(74, 107), (79, 107), (79, 103), (77, 103), (77, 105), (75, 105)], (126, 109, 82)),
		([(0, 54), (1, 53), (2, 54), (1, 57), (0, 58)], (155, 137, 105)),
		([(78, 35), (79, 34), (79, 38), (78, 37)], (149, 131, 99)),
	]
	for polygon, color in chips:
		draw.polygon(polygon, fill=color)
	draw.point([(5, 1), (3, 4), (76, 8), (4, 102), (73, 106), (2, 53), (77, 34)], fill=(237, 224, 192))
	for points, color in [
		([(5, 90), (5, 95), (7, 99)], (164, 145, 111)),
		([(68, 102), (72, 101), (74, 102)], (174, 153, 116)),
		([(74, 62), (73, 66), (74, 70)], (167, 146, 109)),
		([(31, 104), (36, 103), (40, 104)], (183, 163, 125)),
	]:
		draw.line(points, fill=color, width=1)
	draw.point([(6, 90), (8, 98), (69, 101), (75, 63), (32, 103)], fill=(239, 226, 194))

	# 20 色给底、蓝黑/绿油墨与磨损，另固定 4 色保护红色点和赤五。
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
	styled = stylize(face(i), i)
	cell = Image.fromarray(np.pad(np.array(styled), ((PAD, PAD), (PAD, PAD), (0, 0)), mode="edge"))
	atlas.paste(cell, (i % 8 * 128, i // 8 * 168))
atlas.save(ATLAS)
print(f"PASS {SLOTS} faces, {LOW_W}x{LOW_H}, <= {COLORS} colors, 4 px bleed; 3 body slots kept")
