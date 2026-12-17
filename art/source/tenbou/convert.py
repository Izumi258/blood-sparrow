"""把用户提供的 3mf 点棒转成 Godot 能吃的 OBJ。

3mf 里每根棒是一个整体网格，靠顶面的圆形凹坑表示点数（坑底在 y=2.0，
棒顶最高 3.0）。这里按坑底顶点聚类找出每个点，再把落在坑内的三角形
分到 dot_red / dot_black 两个材质组，棒身其余部分给 body。

坐标从打印用的 (x 宽 0..7, y 厚 0..3, z 长 0..69) 改成游戏用的
(长度沿 X、宽度沿 Z、原点在棒心、单位米)。
"""

from pathlib import Path
import json
import re
import zipfile

SRC = Path(__file__).resolve().parent
OUT = SRC.parents[2] / "assets" / "models" / "tenbou"
LENGTH_MM = 69.0
WIDTH_MM = 7.0
THICK_MM = 3.0
FLOOR_Y = 2.0


def parse(path):
    data = zipfile.ZipFile(path).read("3D/3dmodel.model").decode("utf-8", "ignore")
    verts = [(float(a), float(b), float(c)) for a, b, c in
             re.findall(r'<vertex x="([-\d.eE]+)" y="([-\d.eE]+)" z="([-\d.eE]+)"', data)]
    tris = [(int(a), int(b), int(c)) for a, b, c in
            re.findall(r'<triangle v1="(\d+)" v2="(\d+)" v3="(\d+)"', data)]
    return verts, tris


def find_dots(verts):
    floor = [v for v in verts if abs(v[1] - FLOOR_Y) < 0.03]
    dots = []
    for x, _, z in floor:
        for dot in dots:
            cx = sum(p[0] for p in dot["pts"]) / len(dot["pts"])
            cz = sum(p[1] for p in dot["pts"]) / len(dot["pts"])
            if (cx - x) ** 2 + (cz - z) ** 2 < 1.6 ** 2:
                dot["pts"].append((x, z))
                break
        else:
            dots.append({"pts": [(x, z)]})
    result = []
    for dot in dots:
        if len(dot["pts"]) < 5:
            continue
        xs = [p[0] for p in dot["pts"]]
        zs = [p[1] for p in dot["pts"]]
        result.append(((min(xs) + max(xs)) / 2, (min(zs) + max(zs)) / 2,
                       (max(xs) - min(xs)) / 2, (max(zs) - min(zs)) / 2))
    return sorted(result, key=lambda d: d[1])


def dots_of(verts, tris):
    """坑底顶点聚成一个个圆坑，返回 (x, z, 半径) 毫米坐标。"""
    floor = [v for v in verts if 1.9 < v[1] < 2.12]
    cells = {}
    step = 0.5
    for x, _, z in floor:
        cells.setdefault((int(x / step), int(z / step)), []).append((x, z))
    seen = set()
    dots = []
    for cell in list(cells):
        if cell in seen:
            continue
        stack = [cell]
        group = []
        seen.add(cell)
        while stack:
            cx, cz = stack.pop()
            group.extend(cells[(cx, cz)])
            for dx in (-1, 0, 1, 0):
                for dz in (0, 1, 0, -1):
                    nb = (cx + dx, cz + dz)
                    if nb in cells and nb not in seen:
                        seen.add(nb)
                        stack.append(nb)
        if len(group) < 3:
            continue
        xs = [p[0] for p in group]
        zs = [p[1] for p in group]
        dots.append(((min(xs) + max(xs)) / 2, (min(zs) + max(zs)) / 2,
                     (max(xs) - min(xs) + max(zs) - min(zs)) / 4))
    return sorted(dots, key=lambda d: d[1])


def convert(path, name):
    verts, tris = parse(path)
    floors = set()
    for tri in tris:
        a, b, c = (verts[i] for i in tri)
        ys = [a[1], b[1], c[1]]
        ux, uy, uz = (b[0] - a[0], b[1] - a[1], b[2] - a[2])
        vx, vy, vz = (c[0] - a[0], c[1] - a[1], c[2] - a[2])
        nx, ny, nz = (uy * vz - uz * vy, uz * vx - ux * vz, ux * vy - uy * vx)
        length = (nx * nx + ny * ny + nz * nz) ** 0.5 or 1.0
        # 点坑坑底：平、朝上、落在 2.0 毫米那一层
        if abs(ny / length) > 0.9 and 1.9 < min(ys) and max(ys) < 2.12:
            floors.add(tri)
    dots = dots_of(verts, tris)
    ends = set()

    def zc(tri):
        return sum(verts[i][2] for i in tri) / 3

    if name == "10k" and dots:
        ends = {dots[0][1], dots[-1][1]}
    groups = {"dot_red": [], "dot_black": [], "body": []}
    for tri in tris:
        if tri not in floors:
            groups["body"].append(tri)
        elif name == "100":
            groups["dot_black"].append(tri)
        elif name == "10k" and min(abs(zc(tri) - e) for e in ends) < 2.2:
            groups["dot_black"].append(tri)
        else:
            groups["dot_red"].append(tri)
    lines = ["# 由 art/source/tenbou/convert.py 从用户提供的 3mf 生成", "mtllib %s.mtl" % name]
    for x, y, z in verts:
        lines.append("v %.6f %.6f %.6f" % ((z - LENGTH_MM / 2) / 1000.0,
                                           (y - THICK_MM / 2) / 1000.0,
                                           (x - WIDTH_MM / 2) / 1000.0))
    for ink in ("body", "dot_red", "dot_black"):
        if not groups[ink]:
            continue
        lines.append("g %s" % ink)
        lines.append("usemtl %s" % ink)
        for a, b, c in groups[ink]:
            # 3mf 是逆时针朝外，Godot 的正面是顺时针；点坑坑底的朝向与棒身相反，单独处理
            if ink == "body":
                lines.append("f %d %d %d" % (c + 1, b + 1, a + 1))
            else:
                lines.append("f %d %d %d" % (a + 1, b + 1, c + 1))
    (OUT / (name + ".obj")).write_text("\n".join(lines) + "\n", encoding="utf-8")
    # 用点坑三角形自身的中心定墨水位置，跟模型严丝合缝
    marks = []
    for ink in ("dot_red", "dot_black"):
        for tri in groups[ink]:
            pts = [verts[i] for i in tri]
            cx = sum(p[0] for p in pts) / 3
            cz = sum(p[2] for p in pts) / 3
            for mark in marks:
                if (mark[0] - cx) ** 2 + (mark[1] - cz) ** 2 < 1.8 ** 2:
                    mark[2].extend(pts)
                    break
            else:
                marks.append([cx, cz, list(pts), ink])
    result = []
    for cx, cz, pts, ink in marks:
        xs = [p[0] for p in pts]
        zs = [p[1] for p in pts]
        result.append([round((cz - LENGTH_MM / 2) / 1000, 5), round((cx - WIDTH_MM / 2) / 1000, 5),
                       round((max(xs) - min(xs) + max(zs) - min(zs)) / 4 / 1000 * 1.1, 5), ink[4:]])
    print(name, {k: len(v) for k, v in groups.items()}, "marks", len(result))
    return result


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    marks = {}
    for name, file in (("100", "100_Tenbou.3mf"), ("1k", "1k_Tenbou.3mf"),
                       ("5k", "5k_Tenbou.3mf"), ("10k", "10k_Tenbou.3mf")):
        marks[name] = convert(SRC / file, name)
    (OUT / "dots.json").write_text(json.dumps(marks, indent=1), encoding="utf-8")
    mtl = ["newmtl body", "Kd 0.941 0.886 0.824", "Ks 0 0 0", "Ns 10", "",
           "newmtl dot_red", "Kd 0.706 0.153 0.227", "Ks 0 0 0", "Ns 10", "",
           "newmtl dot_black", "Kd 0.129 0.121 0.114", "Ks 0 0 0", "Ns 10", ""]
    for n in ("100", "1k", "5k", "10k"):
        (OUT / (n + ".mtl")).write_text("\n".join(mtl), encoding="utf-8")


main()
