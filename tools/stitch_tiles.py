#!/usr/bin/env python3
"""把一块一块生成的瓦片拼成一张大图(任务 47 的美术提示词用: 榆渡城的九个街区 3 × 3、地牢的大房间 / Boss 房)。
只挪位置、只在重叠带里混一下, 不缩放。要 Pillow: pip install pillow。
哪种场景切几块、每一块的提示词在 Obsidian 的「美术提示词」1 (0.5 节) 和 3 (0.2 节); 这里只是工具。
测试: python3 tools/stitch_tiles_test.py   (用合成的瓦片拼回来和原图逐像素比, 14 项, 几秒)

拼: python3 tools/stitch_tiles.py stitch 大图.png --cell 2560x1440 --overlap 256 \
         [--cut-dir 切开存放的目录 --names a,b,c,…] --tile 行,列,重叠的边 瓦片.png …
    行、列是这一块在最终大图里的格子(从 0 数); 重叠的边是 L R T B 里的几个(没有写 -):
    L = 这一块最左边那「重叠」宽的一段是左边那块的延续, T 同理是上边那块。带 L 的要比一格宽出「重叠」那么多,
    带 T 的高出那么多, 带几个边就多几边。
    按给出的先后贴上去: 后贴的在自己带的重叠带里渐渐淡出去, 露出先贴的那一块——所以被当参考图的那一块要写在前面。

贴: python3 tools/stitch_tiles.py paste 大图.png 修过接缝的那一条.png X Y [--feather 96] [--out 另存为.png]
    把那一长条贴回大图的 (X, Y) 处(裁它的时候记下的左上角), 四边各羽化这么多像素。不写 --out 就地覆盖。"""
import argparse
import os
import sys

from PIL import Image, ImageChops


def ramp(size: tuple, edges: str, overlap: int) -> Image.Image:
    """一张和图一样大的灰度蒙版: 带的边上从最外一列的 0 线性涨到「重叠」那么深处的 255, 其余都是 255"""
    w, h = size
    step = [255 * (i + 1) // overlap for i in range(overlap)] if overlap > 0 else []
    ax, ay = [255] * w, [255] * h
    if "L" in edges:
        ax[:overlap] = step
    if "R" in edges:
        ax[w - overlap:] = step[::-1]
    if "T" in edges:
        ay[:overlap] = step
    if "B" in edges:
        ay[h - overlap:] = step[::-1]
    row = Image.new("L", (w, 1))
    row.putdata(ax)
    col = Image.new("L", (1, h))
    col.putdata(ay)
    return ImageChops.darker(row.resize(size, Image.NEAREST), col.resize(size, Image.NEAREST))


def blend(canvas: Image.Image, piece: Image.Image, mask: Image.Image, x: int, y: int) -> None:
    """把 piece 连着蒙版贴到 canvas 的 (x, y): 蒙版是多少就显示多少(0 = 底下的一点也不变)。x / y 可以是负的"""
    w, h = piece.size
    x0, y0, x1, y1 = max(x, 0), max(y, 0), min(x + w, canvas.size[0]), min(y + h, canvas.size[1])
    if x1 <= x0 or y1 <= y0:
        return
    box = (x0 - x, y0 - y, x1 - x, y1 - y)
    canvas.paste(piece.crop(box), (x0, y0), mask.crop(box))


def cmd_stitch(a: argparse.Namespace) -> None:
    parts = a.cell.lower().split("x")
    if len(parts) != 2 or not all(p.strip().isdigit() and int(p) > 0 for p in parts):
        sys.exit("--cell 要写成 宽x高(两个都是正整数): %r" % a.cell)
    cw, ch = int(parts[0]), int(parts[1])
    tiles = []
    for where, path in a.tile:
        bits = [bit.strip() for bit in where.split(",")]
        if len(bits) != 3 or not all(bit.lstrip("-").isdigit() for bit in bits[:2]):
            sys.exit("%s: 一块瓦片的位置写成 行,列,重叠的边(没有重叠的边写 -)" % where)
        row, col, edges = bits
        edges = "" if edges == "-" else edges.upper()
        if set(edges) - set("LRTB"):
            sys.exit("%s: 重叠的边只能是 L R T B 里的几个, 没有写 -" % where)
        try:
            im = Image.open(path).convert("RGB")
        except OSError as error:    # 没有这个文件 / 不是一张图
            sys.exit("%s: %s" % (path, error))
        need = (cw + a.overlap * (("L" in edges) + ("R" in edges)), ch + a.overlap * (("T" in edges) + ("B" in edges)))
        if im.size != need:
            sys.exit("%s: %s一块应该是 %dx%d, 这张是 %dx%d" % (path, ("带 %s 的" % edges) if edges else "不重叠的", need[0], need[1], im.size[0], im.size[1]))
        tiles.append((int(row), int(col), edges, im, path))
    rows = max(t[0] for t in tiles) + 1
    cols = max(t[1] for t in tiles) + 1
    have = {(t[0], t[1]) for t in tiles}
    missing = ["%d,%d" % (r, c) for r in range(rows) for c in range(cols) if (r, c) not in have]
    if missing:
        sys.exit("这些格子还没有瓦片: %s" % " ".join(missing))
    canvas = Image.new("RGB", (cols * cw, rows * ch))
    for row, col, edges, im, path in tiles:   # 按给出的先后贴
        blend(canvas, im, ramp(im.size, edges, a.overlap), col * cw - (a.overlap if "L" in edges else 0), row * ch - (a.overlap if "T" in edges else 0))
    canvas.save(a.out)
    print("%s: %dx%d, %d 块; 竖接缝在 x = %s, 横接缝在 y = %s" % (
        a.out, canvas.size[0], canvas.size[1], len(tiles),
        ", ".join(str(c * cw) for c in range(1, cols)) or "没有", ", ".join(str(r * ch) for r in range(1, rows)) or "没有"))
    if a.cut_dir:
        os.makedirs(a.cut_dir, exist_ok=True)
        names = a.names.split(",") if a.names else []
        for i, (r, c) in enumerate(sorted(have)):
            canvas.crop((c * cw, r * ch, (c + 1) * cw, (r + 1) * ch)).save("%s/%s.png" % (a.cut_dir, names[i] if i < len(names) else "tile_r%dc%d" % (r, c)))
        print("切开的存在 %s/ (按行、列的顺序起名)" % a.cut_dir)


def cmd_paste(a: argparse.Namespace) -> None:
    canvas = Image.open(a.map).convert("RGB")
    band = Image.open(a.band).convert("RGB")
    if not (0 <= a.x and 0 <= a.y and a.x + band.size[0] <= canvas.size[0] and a.y + band.size[1] <= canvas.size[1]):
        sys.exit("那一条超出了大图的范围")
    blend(canvas, band, ramp(band.size, "LRTB", min(a.feather, band.size[0] // 2, band.size[1] // 2)), a.x, a.y)
    canvas.save(a.out or a.map)
    print("贴回 %s 的 (%d, %d) -> %s" % (a.map, a.x, a.y, a.out or a.map))


def main() -> None:
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = p.add_subparsers(dest="cmd", required=True)
    s = sub.add_parser("stitch", help="拼")
    s.add_argument("out")
    s.add_argument("--cell", required=True, help="一块瓦片在最终大图里占多大: 宽x高")
    s.add_argument("--overlap", type=int, required=True, help="重叠带多宽(像素)")
    s.add_argument("--tile", action="append", nargs=2, metavar=("行,列,重叠的边", "瓦片.png"), required=True)
    s.add_argument("--cut-dir", help="拼完再按格子切开存到这个目录")
    s.add_argument("--names", help="切开的名字, 逗号隔开, 按行、列的顺序")
    s.set_defaults(func=cmd_stitch)
    q = sub.add_parser("paste", help="把修过接缝的一长条贴回去")
    q.add_argument("map")
    q.add_argument("band")
    q.add_argument("x", type=int)
    q.add_argument("y", type=int)
    q.add_argument("--feather", type=int, default=96)
    q.add_argument("--out")
    q.set_defaults(func=cmd_paste)
    a = p.parse_args()
    a.func(a)


if __name__ == "__main__":
    main()
