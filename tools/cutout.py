#!/usr/bin/env python3
"""Takes the white background out of pictures Animagine drew on white (任务115-参考A §4): the figure stays on its
canvas, at its place, with a transparent background and a 2 px soft edge.

    python3 tools/cutout.py 原图/monster.png                      (writes monster.cut.png next to it)
    python3 tools/cutout.py 原图/*.png --into 透明底/             (every one, same name, into that folder)
    python3 tools/cutout.py 原图/*.png --check                    (only says whether each figure is whole; writes nothing)
    python3 tools/cutout.py 原图/*.png --json 透明底/cut.json     (what was said, for the batch's record)
    python3 tools/cutout.py 原图/m1_s7.png --into 透明底/ --guide m1_s7.png=底图/m1_guide.png   (a picture drawn from
                                                                      a transparent original laid on white)
    python3 tools/cutout.py 原图/*.png --into 透明底/ --pale-out                  (... and the near-white the canvas kept
                                                                       next to the figure's thin parts goes too)

Animagine is asked for things on white ("simple background, white background": "transparent background" makes it
draw a wooden frame), so the background is what is near-white and joined to the canvas border through near-white
pixels — a flood from the four edges. Whites inside the figure — a white blouse, a white dress — stay: its outline
shuts them off from the border. A soft shadow on the floor is near-white too and goes with the background; what is
left of it is dropped as small islands. The flood runs on a 1/4-scale copy and is grown back to full resolution over
near-white pixels only, so a thin outline still stops it.

The edge: the mask's outermost ring of pixels is dropped (that is where the white background leaves a pale fringe
in the anti-aliased edge) and a 2 px soft edge is built from it outward. An edge pixel is the figure's colour mixed
with white; the figure's colour there is taken as the mean colour of the figure pixels next to it (passed outward
in two 1 px steps), the mix is solved per channel — the channel furthest from white says how much of the pixel is
figure — and the white is taken back out of the colour, so the figure lays on a dark background without a pale
outline (and on a light one without a dark one). Where the figure itself is white at the edge there is no channel to
solve it with: there the pixel fades by how far it is from white.

A picture drawn from a transparent original laid on white (img2img, 参考A §3) has the same enclosed whites as the
original had holes — the gaps between a plant monster's loops, between the legs — and the flood from the border cannot
reach them. Such a picture gets --guide: the original on its transparent canvas, as it was laid on white (same size, or
any size: its alpha is fitted to the picture). Where that canvas was transparent at least 8 px away from the original
figure, the flood starts too, so those whites go out as well (a pocket of the old hole that a pale line of
the new drawing shuts off goes out with it). Ground nearer than that to the old figure is not opened
(a white part of the new figure drawn inside the old silhouette is not touched), and a white part of the new figure
sticking out more than 8 px beyond it is taken for background — at strength 0.5 the silhouette stays close, so that
rarely happens. That 8 px of ground next to the old figure is where white stays when the new drawing shuts it in —
between the toes of a beast, under a mushroom cap, along every tendril of a plant monster, wherever the old picture
had a faint halo (任务115 子任务 5: 31 monsters came out with white flakes, all of it shut in — what is joined to the
border goes out already). Such pictures get --pale-out on top: with --guide, near-white pixels (PALE, a wider net
than WHITE: streaks and splashes laid on the canvas with a touch of grey) lying where the original was not solidly
the figure go, shut in or not; within PALE_KEEP px of where it was, and anywhere it was, they stay — a blouse that
was white before is white now, and a white part shut in by an outline is never touched through that outline. The
price: a white part of the new figure that grew beyond the old silhouette is trimmed back to it. Without --guide
there is no such ground and only near-white joined to the clear ground goes. The same picture cut again comes out
the same.

Whole or cut (碰边检查): the transparent margin from the figure to each of the four canvas edges is measured; under
--min-margin px (8) on any side the figure runs into the frame (a hat brim, a boot cut off) and the picture is no
good — it is still cut out, said CUT, and the exit is 1. Nothing found at all is EMPTY. A picture that already has
transparency is laid on white first. Exit codes: 0 every picture whole, 1 some CUT or EMPTY, 2 refused before
anything was written (a file missing or not a picture). The tests are in cutout_test.py; tools/collage_cut.py uses
figure() for its sheets. The same picture cut again comes out the same.
"""
import argparse
import json
import sys
from array import array
from collections import deque
from pathlib import Path

from PIL import Image, ImageChops, ImageFilter

WHITE = 225            # min(R, G, B) 到了它算"近白"
BACKGROUND = 250       # 主体自己也是白的地方(解不出混了多少): 离白这么近的全是背景 ...
EDGE = 190             # ... 离白这么远全是主体; 当中各占一部分
NEAR_WHITE = 3         # 主体的边色离白不到这么多的通道, 拿它解不出混了多少, 不用
F = 4                  # 漫延在缩成 1/4 的拷贝上跑
MIN_MARGIN = 8         # 四边都要留出这么多透明的地方
KEEP = 40 * 16         # 比这么多像素还小的小岛是杂点(影子的残余), 不算主体
GUIDE_KEEP = 8        # 向导(底图铺白之前的那张透明画布)上离原来的主体至少这么多像素的地方, 画出来还是白的也算背景
PALE = 205            # --pale-out: min(R, G, B) 到了它也算近白(比 WHITE 宽: 白底上带一点灰的丝 / 水花)
PALE_KEEP = 1         # --pale-out 带向导: 原来的主体(透明度 >= 128)这么多像素以内, 近白也不动


def flatten(im):
    """The picture as RGB on white (one that already has transparency is laid on white first)."""
    if im.mode in ("RGBA", "LA") or (im.mode == "P" and "transparency" in im.info):
        im = im.convert("RGBA")
        white = Image.new("RGBA", im.size, (255, 255, 255, 255))
        return Image.alpha_composite(white, im).convert("RGB")
    return im.convert("RGB")


def flood(seed, extra=None):
    """seed: an L image, 255 where the flood may pass. extra: an L image the same size, 255 where the flood starts
    too besides the border (see open_ground). Returns an L image, 255 where reached."""
    width, height = seed.size
    pixels = seed.load()
    seen = bytearray(width * height)
    queue = deque()

    def visit(x, y):
        at = y * width + x
        if pixels[x, y] and not seen[at]:
            seen[at] = 1
            queue.append((x, y))

    for x in range(width):
        visit(x, 0)
        visit(x, height - 1)
    for y in range(height):
        visit(0, y)
        visit(width - 1, y)
    if extra is not None:
        other = extra.load()
        for y in range(height):
            for x in range(width):
                if other[x, y]:
                    visit(x, y)
    while queue:
        x, y = queue.popleft()
        if x:
            visit(x - 1, y)
        if x + 1 < width:
            visit(x + 1, y)
        if y:
            visit(x, y - 1)
        if y + 1 < height:
            visit(x, y + 1)
    return Image.frombytes("L", seed.size, bytes(255 if reached else 0 for reached in seen))


def components(mask, keep):
    """mask: an L image, 255 where something is. Returns the same image without its islands under `keep` pixels
    (an island is a connected region — through edges, not corners — of its own)."""
    width, height = mask.size
    solid = bytes(1 if value else 0 for value in mask.tobytes())
    labels = array("I", bytes(4 * len(solid)))
    sizes = []
    for start, on in enumerate(solid):
        if not on or labels[start]:
            continue
        stack, count = [start], 0
        labels[start] = len(sizes) + 1
        while stack:
            at = stack.pop()
            count += 1
            x, y = at % width, at // width
            for nx, ny in ((x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)):
                if 0 <= nx < width and 0 <= ny < height:
                    at = ny * width + nx
                    if solid[at] and not labels[at]:
                        labels[at] = labels[start]
                        stack.append(at)
        sizes.append(count)
    kept = [size >= keep for size in sizes]
    return Image.frombytes("L", mask.size, bytes(255 if on and kept[labels[at] - 1] else 0 for at, on in enumerate(solid)))


def open_ground(guide, size):
    """guide: the RGBA canvas a figure was laid on white from (the base before it was flattened). Returns an L image
    at 1/F scale (size), 255 where that canvas was transparent GUIDE_KEEP px or more away from the figure."""
    alpha = guide.convert("RGBA").getchannel("A").resize(size, Image.BOX)
    return alpha.filter(ImageFilter.MaxFilter(2 * (GUIDE_KEEP // F) + 1)).point(lambda v: 0 if v else 255)


def pale_out(im, mask, guide=None):
    """im: RGB on white. mask: 0 / 255 mask of the figure, before its edge is built. guide: the original on its
    transparent canvas (see open_ground), or None. Returns the mask without the near-white pixels the canvas kept
    (see the top of the file, --pale-out)."""
    red, green, blue = im.split()
    pale = ImageChops.darker(ImageChops.darker(red, green), blue).point(lambda v: 255 if v >= PALE else 0)
    kept = ImageChops.darker(pale, mask)                       # 主体里留下的近白
    if guide is not None:                                      # 原来不是主体的地方近白就是白底, 围没围住都一样
        layer = guide.convert("RGBA")
        if layer.size != im.size:
            layer = layer.resize(im.size, Image.BILINEAR)
        solid = layer.getchannel("A").point(lambda v: 255 if v >= 128 else 0).filter(ImageFilter.MaxFilter(2 * PALE_KEEP + 1))
        gone = ImageChops.darker(kept, ImageChops.invert(solid))
    else:                                                      # 没有向导: 只能看它连不连着透明的地方(被轮廓围着的白是衣服)
        seed = ImageChops.lighter(kept, ImageChops.darker(kept.filter(ImageFilter.MaxFilter(3)), ImageChops.invert(mask)))
        gone = ImageChops.darker(flood(seed), kept)
    return ImageChops.subtract(mask, gone)                     # 这儿不再丢小岛: 白去了以后单独剩下的小件(飘着的孢子 / 光球)是主体的


def figure(im, guide=None, pale=False):
    """im: RGB on white. guide: see open_ground — where it was clear, the flood starts too. pale: see pale_out.
    Returns an RGBA image, the same size, with everything reached from the border (and from the guide's clear
    ground) removed."""
    red, green, blue = im.split()
    near = ImageChops.darker(ImageChops.darker(red, green), blue).point(lambda v: 255 if v >= WHITE else 0)
    small = near.resize((im.width // F, im.height // F), Image.BOX).point(lambda v: 255 if v >= 240 else 0)
    small = small.filter(ImageFilter.MinFilter(3))            # 不让漫延吃进带着轮廓的小块
    seeds = None
    if guide is not None:                                       # 向导上原来是透明的地方, 漫延从那儿也起头
        seeds = ImageChops.darker(small, open_ground(guide, small.size))
    back = flood(small, seeds).resize(im.size, Image.NEAREST)
    for _ in range(2 * F):                                      # 长回到真正的边上, 只在近白的像素上长
        back = ImageChops.darker(back.filter(ImageFilter.MaxFilter(3)), near)
    if seeds is not None:
        # 细白线把原来的洞隔成的小格(缩图上被侵蚀没了、起不了头): 向导上透明的格子里画的近白也算背景
        back = ImageChops.lighter(back, ImageChops.darker(near, seeds.resize(im.size, Image.NEAREST)))
    mask = components(ImageChops.invert(back), KEEP)            # 小岛(影子的残余 / 杂点)不要
    if pale:
        mask = pale_out(im, mask, guide)
    return decontaminate(im, mask)


def edge_colours(im, hard, ring):
    """im: RGB on white. hard: an L mask of the figure (eroded). ring: the L mask of the soft edge around it. Returns
    {(x, y): (r, g, b)} for the ring's pixels — the figure's colour at its edge: the mean colour of the mask pixels
    next to it, passed outward a pixel at a time (three passes: the ring is three pixels wide where it follows an
    edge that runs diagonally)."""
    width, height = im.size
    source, maskpx, ringpx = im.load(), hard.load(), ring.load()
    box = ring.getbbox()
    if box is None:                       # 没有主体
        return {}
    left, top, right, bottom = box
    colours = {}
    for _ in range(3):
        for y in range(top, bottom):
            for x in range(left, right):
                if not ringpx[x, y] or (x, y) in colours:
                    continue
                red = green = blue = count = 0
                for nx, ny in ((x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1),
                               (x - 1, y - 1), (x + 1, y - 1), (x - 1, y + 1), (x + 1, y + 1)):
                    if not (0 <= nx < width and 0 <= ny < height):
                        continue
                    if maskpx[nx, ny]:
                        red += source[nx, ny][0]
                        green += source[nx, ny][1]
                        blue += source[nx, ny][2]
                        count += 1
                    elif (nx, ny) in colours:
                        red += colours[nx, ny][0]
                        green += colours[nx, ny][1]
                        blue += colours[nx, ny][2]
                        count += 1
                if count:
                    colours[x, y] = (red / float(count), green / float(count), blue / float(count))
    return colours


def unmix(pixel, edge):
    """pixel: what was drawn, the figure's colour mixed with white. edge: the figure's colour next to it. Returns
    (how much of the pixel is figure, 0 ~ 1, its colour without the white), or None for background."""
    shares = [(255.0 - c) / (255.0 - e) for c, e in zip(pixel, edge) if e < 255 - NEAR_WHITE]
    share = max(shares) if shares else None
    if share is None:                       # 主体自己在这儿也是白的: 没有通道解得出, 按离白多远淡出去
        share = (BACKGROUND - min(pixel)) / float(BACKGROUND - EDGE)
    share = min(1.0, max(0.0, share))
    if share <= 0.02:
        return None
    return share, tuple(int(max(0, min(255, (c - (1.0 - share) * 255) / share))) for c in pixel)


def decontaminate(im, mask):
    """im: RGB on white. mask: 0 / 255 mask of the figure. Drops the mask's outermost ring of pixels (that is where
    the white background leaves a pale fringe in the anti-aliased edge), then builds the soft edge from it outward
    (see the top of the file). The soft edge's alpha is written into the eroded mask itself."""
    hard = mask.filter(ImageFilter.MinFilter(3))
    ring = ImageChops.lighter(ImageChops.subtract(mask, hard),            # 被侵蚀掉的那一圈(斜边上它有两三像素宽) ...
                              ImageChops.darker(hard.filter(ImageFilter.MaxFilter(5)), ImageChops.invert(hard)))
    colours = edge_colours(im, hard, ring)                                 # ... 和主体外面 2 px: 并在一起是软边
    out = im.convert("RGBA")
    source, ringpx, alphapx = im.load(), ring.load(), hard.load()
    for x, y in colours:
        if ringpx[x, y]:
            solved = unmix(source[x, y], colours[x, y])
            if solved:
                alphapx[x, y] = int(255 * solved[0])
                out.putpixel((x, y), tuple(solved[1]))
    out.putalpha(hard.filter(ImageFilter.GaussianBlur(0.5)))
    return out


def margins_of(cut):
    """(left, top, right, bottom): transparent pixels from the figure to each edge of the canvas; None when empty."""
    box = cut.getchannel("A").point(lambda v: 255 if v > 24 else 0).getbbox()
    if box is None:
        return None
    return (box[0], box[1], cut.width - box[2], cut.height - box[3])


def verdict_of(margins, min_margin):
    """'ok', 'CUT' (the figure runs into the frame) or 'EMPTY' (nothing found)."""
    if margins is None:
        return "EMPTY"
    return "ok" if min(margins) >= min_margin else "CUT"


def cut_file(name, min_margin=MIN_MARGIN, guide=None, pale=False):
    """Cuts one picture (guide: the transparent original it was drawn from, see the top of the file, or None;
    pale: see pale_out). Returns (the RGBA picture, its margins, its verdict)."""
    with Image.open(name) as source:
        im = flatten(source)
    layer = None
    if guide is not None:
        with Image.open(guide) as source:
            layer = source.convert("RGBA")
    cut = figure(im, layer, pale)
    margins = margins_of(cut)
    return cut, margins, verdict_of(margins, min_margin)


def main(argv=None):
    parser = argparse.ArgumentParser(
        description="Takes the white background out of pictures drawn on white (任务115), and says whether each figure is whole.")
    parser.add_argument("pictures", nargs="+", help="pictures on white (PNG)")
    parser.add_argument("--into", help="a folder: every cut picture goes there under its own name (default: next to the picture, "
                                        "with .cut before .png)")
    parser.add_argument("--check", action="store_true", help="only say whether each figure is whole; write nothing")
    parser.add_argument("--min-margin", type=int, default=MIN_MARGIN,
                        help="px of clear canvas wanted on every side (default %d)" % MIN_MARGIN)
    parser.add_argument("--guide", action="append", default=[], metavar="PICTURE=GUIDE",
                        help="PICTURE was drawn from GUIDE, a transparent picture of what was asked for laid on white "
                             "(repeat for several): where GUIDE is clear of its figure, the canvas is background too")
    parser.add_argument("--pale-out", action="store_true",
                        help="near-white pixels joined to the figure's clear ground go out too (white the canvas kept "
                             "next to thin parts, pale streaks); with --guide, not within a few px of where the original "
                             "was solidly the figure")
    parser.add_argument("--json", help="write what was said about every picture to this file too")
    args = parser.parse_args(argv)
    guides = {}
    for pair in args.guide:
        name, _, guide = pair.partition("=")
        guides[Path(name).name] = Path(guide)
    for name in guides:
        if name not in [Path(picture).name for picture in args.pictures]:
            print("refused: --guide %s=...: no picture of that name among the arguments. Nothing was written." % name,
                  file=sys.stderr)
            return 2
    if args.json:
        args.json = Path(args.json)
        if args.json.suffix.lower() in (".png", ".jpg", ".jpeg", ".webp"):
            print("refused: --json takes the name of a report file, not a picture. Nothing was written.", file=sys.stderr)
            return 2
    said = []
    if args.into and not args.check:
        names = [Path(picture).name for picture in args.pictures]
        twice = sorted({name for name in names if names.count(name) > 1})
        if twice:
            print("refused: --into keeps every picture's own name, and two of them are called the same (%s): the later one would "
                  "write over the earlier one's cut picture. Nothing was written." % ", ".join(twice), file=sys.stderr)
            return 2
        for name in names:
            if Path(name).suffix.lower() not in (".png", ".webp"):
                print("refused: --into keeps every picture's own name, and a cut picture (it has an alpha channel) cannot be "
                      "written as %s. Nothing was written." % name, file=sys.stderr)
                return 2
    for name in args.pictures:
        path = Path(name)
        try:
            cut, margins, verdict = cut_file(path, args.min_margin, guides.get(path.name), args.pale_out)
        except (OSError, ValueError) as error:
            print("refused: %s: %s. Nothing was written for it." % (path.name, error), file=sys.stderr)
            said.append({"file": str(path), "verdict": "refused", "why": str(error)})
            continue
        record = {"file": str(path), "pixels": [cut.width, cut.height], "margins": margins, "verdict": verdict}
        if path.name in guides:
            record["guide"] = str(guides[path.name])
        if args.pale_out:
            record["pale out"] = True
        if margins is None:
            print("%-48s EMPTY (nothing found)" % path.name)
        else:
            print("%-48s margins left %4d top %4d right %4d bottom %4d  %s" % ((path.name,) + margins + (verdict,)))
        if not args.check:
            target = (Path(args.into) / path.name) if args.into else path.with_name(path.stem + ".cut.png")
            if args.into:
                target.parent.mkdir(parents=True, exist_ok=True)
            cut.save(target)
            record["written"] = str(target)
        said.append(record)
    if args.json:
        args.json.parent.mkdir(parents=True, exist_ok=True)
        args.json.write_text(json.dumps(said, ensure_ascii=False, indent=1), encoding="utf-8")
    refused = sum(1 for record in said if record["verdict"] == "refused")
    not_whole = sum(1 for record in said if record["verdict"] in ("CUT", "EMPTY"))
    if refused and refused == len(said):
        return 2
    return 1 if not_whole or refused else 0


if __name__ == "__main__":
    sys.exit(main())
