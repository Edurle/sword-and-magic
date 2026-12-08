#!/usr/bin/env python3
"""小物件的落盘(提示词文档里"出大的再缩"的那一类: 摆设 / 晶门 / 障碍物 / 可破坏物 / 陷阱 / 地牢的图片): 裁到内容的边框 ->
(Lanczos) 缩进一个给定大小的框 -> 摆到正好这么大的透明画布上。只缩不放; 整场景的背景图不走这里(那些生成多大存多大)。要 Pillow。

    python3 tools/fit_sprite.py 原图.png 落盘.png --box 192x160                透明底: 裁到内容, 缩进 192 x 160, 底边贴着画布的下沿、左右居中
    python3 tools/fit_sprite.py 原图.png 落盘.png --box 240x136 --fit cover    不透明的图(地牢的图片): 不裁, 填满 240 x 136, 多的从上下 / 左右裁掉

--box 宽x高        落盘的尺寸(游戏里的像素 x 2)
--fit contain      默认。内容等比缩到整个放得进框里为止(比例不变, 只缩不放), 再按 --anchor 摆进画布
--fit cover        等比缩到正好盖住框, 从中间裁掉多出来的(不裁内容, 也不留透明边)
--anchor bottom    默认。内容的底边贴着画布的下沿、左右居中: 游戏里画面的底边中点对在落脚点上, 所以立在地上的东西都这么摆
--anchor center    内容摆在画布的正中(碎的特效那种)
--threshold 8      alpha 大于多少算内容(默认 8 / 255: 更淡的一圈光晕不算, 不然边框会被它撑大)
--margin 0         内容四周留几像素透明边(默认 0; --fit cover 时没有)
--no-trim          不裁到内容, 整张原图当内容(默认透明底的图都裁; 不透明的图只能 --fit cover 或者 --no-trim)
--crop x0,y0,x1,y1 就把原图的这一块当内容, 不自己裁(可破坏物挨过打的那张要和待机的那张裁得一模一样, 两张才对得上位置)
--bleed            默认开着: 缩过之后把全透明像素的颜色改成挨着的内容的颜色(它们原来是黑的), 引擎双线性采样时边缘不会发黑

印出来的是: 内容在原图里的边框、缩了多少、落盘多大。原图不动。
"""
import argparse
import sys
from pathlib import Path

from PIL import Image, ImageChops, ImageFilter


def parse_box(text):
    """'192x160' -> (192, 160); anything else raises ValueError."""
    parts = str(text).lower().split("x")
    if len(parts) != 2 or not all(p.isdigit() for p in parts) or int(parts[0]) <= 0 or int(parts[1]) <= 0:
        raise ValueError("box is written 宽x高 with whole pixels, both over 0, for example 192x160: '%s'" % text)
    return int(parts[0]), int(parts[1])


def parse_crop(text, image):
    """'x0,y0,x1,y1' -> a box inside the picture, over 0 x 0; anything else raises ValueError."""
    parts = str(text).replace(" ", "").split(",")
    if len(parts) != 4 or not all(p.lstrip("-").isdigit() for p in parts):
        raise ValueError("crop is written x0,y0,x1,y1 with whole pixels, for example 12,0,400,300: '%s'" % text)
    box = tuple(int(p) for p in parts)
    if box[2] <= box[0] or box[3] <= box[1] or box[0] < 0 or box[1] < 0 or box[2] > image.width or box[3] > image.height:
        raise ValueError("crop must be a box over 0 x 0 inside the picture (%d x %d): '%s'" % (image.width, image.height, text))
    return box


def has_alpha(image):
    return image.mode in ("RGBA", "LA") or (image.mode == "P" and "transparency" in image.info)


def content_box(image, threshold):
    """Where the content is (alpha over the threshold); None when the picture is entirely transparent."""
    return image.getchannel("A").point(lambda v: 255 if v > threshold else 0).getbbox()


def bleed(canvas, passes=6):
    """Fully transparent pixels take the colour next to them, one pixel further out per pass: the minimum and the
    maximum of the known colours in the 3 x 3 neighbourhood, averaged. Pixels that have any alpha keep their colour."""
    known = canvas.getchannel("A").point(lambda v: 255 if v > 0 else 0)
    colours = canvas.convert("RGB")
    for _ in range(passes):
        low = Image.new("RGB", canvas.size, (255, 255, 255))    # not known yet = white: the minimum skips it
        low.paste(colours, mask=known)
        high = Image.new("RGB", canvas.size, (0, 0, 0))         # not known yet = black: the maximum skips it
        high.paste(colours, mask=known)
        average = Image.blend(low.filter(ImageFilter.MinFilter(3)), high.filter(ImageFilter.MaxFilter(3)), 0.5)
        grown = known.filter(ImageFilter.MaxFilter(3))
        colours.paste(average, mask=ImageChops.subtract(grown, known))   # only the ring that is new this pass
        known = grown
    return Image.merge("RGBA", (*colours.split(), canvas.getchannel("A")))


def fit(image, box, how, anchor, threshold, margin, trim, upscale, crop=None):
    """Returns (picture exactly box-sized in RGBA, a sentence saying what was done). crop = the box to take as the
    content instead of trimming (a picture edited from another one has to be cut exactly like it)."""
    width, height = box
    alpha = has_alpha(image)
    image = image.convert("RGBA" if alpha else "RGB")
    if crop is not None:
        trim = False
        image = image.crop(crop)
        picked = "the box %s" % (crop,)
    if how == "cover":
        if crop is None:
            picked = None
            if trim and alpha:
                picked = content_box(image, threshold)
                if picked is not None:
                    image = image.crop(picked)
        k = max(width / image.width, height / image.height)
        if k > 1.0 and not upscale:
            k = 1.0
        scaled = image.resize((max(1, round(image.width * k)), max(1, round(image.height * k))), Image.LANCZOS)
        left = (scaled.width - width) // 2
        top = (scaled.height - height) // 2
        out = scaled.crop((left, top, left + width, top + height))
        return out.convert("RGBA"), "cover, content %s, scale %.4f" % (picked if picked else "the whole picture", k)
    source = image
    if crop is None:
        picked = None
        if trim and alpha:
            picked = content_box(image, threshold)
            if picked is None:
                raise ValueError("the picture is entirely transparent (nothing over alpha %d): nothing to fit" % threshold)
            source = image.crop(picked)
    k = min((width - 2 * margin) / source.width, (height - 2 * margin) / source.height)
    if k > 1.0 and not upscale:
        k = 1.0
    scaled = source.resize((max(1, round(source.width * k)), max(1, round(source.height * k))), Image.LANCZOS)
    out = Image.new("RGBA", (width, height), (0, 0, 0, 0))
    left = (width - scaled.width) // 2
    top = height - margin - scaled.height if anchor == "bottom" else (height - scaled.height) // 2
    out.paste(scaled, (left, top))
    return out, "contain, content %s, scale %.4f, placed at (%d, %d)" % (picked if picked else "the whole picture", k, left, top)


def run(args):
    try:
        box = parse_box(args.box)
        if not Path(args.inp).is_file():
            raise ValueError("%s does not exist" % args.inp)
        image = Image.open(args.inp)
        image.load()
        if args.fit == "contain" and not has_alpha(image) and not args.no_trim:
            raise ValueError("a picture without alpha cannot be trimmed to its content: use --fit cover or --no-trim")
        if args.margin < 0 or (args.fit == "contain" and 2 * args.margin >= min(box)):
            raise ValueError("margin leaves no room in a %dx%d box: %d" % (box[0], box[1], args.margin))
        if args.margin and args.fit == "cover":
            raise ValueError("margin goes with --fit contain only")
        crop = parse_crop(args.crop, image) if args.crop else None
        if crop is not None and args.no_trim:
            raise ValueError("--crop already says what the content is: --no-trim goes without it")
        out, story = fit(image, box, args.fit, args.anchor, args.threshold, args.margin, not args.no_trim, args.upscale, crop)
        if args.bleed:
            out = bleed(out)
    except ValueError as error:
        print("refused: %s" % error, file=sys.stderr)
        return 2
    Path(args.out).parent.mkdir(parents=True, exist_ok=True)
    out.save(args.out)
    print("%s -> %s  %dx%d  %s" % (args.inp, args.out, out.width, out.height, story))
    return 0


def main(argv=None):
    parser = argparse.ArgumentParser(description="Trim, scale (Lanczos) and place a picture into an exact-size transparent canvas.")
    parser.add_argument("inp")
    parser.add_argument("out")
    parser.add_argument("--box", required=True, help="宽x高: the size the file ends up")
    parser.add_argument("--fit", default="contain", choices=["contain", "cover"])
    parser.add_argument("--anchor", default="bottom", choices=["bottom", "center"])
    parser.add_argument("--threshold", type=int, default=8)
    parser.add_argument("--margin", type=int, default=0)
    parser.add_argument("--no-trim", action="store_true")
    parser.add_argument("--crop", help="x0,y0,x1,y1: take this box of the picture as the content instead of trimming")
    parser.add_argument("--upscale", action="store_true")
    parser.add_argument("--bleed", dest="bleed", action="store_true")
    parser.add_argument("--no-bleed", dest="bleed", action="store_false")
    parser.set_defaults(bleed=True)
    args = parser.parse_args(argv)
    return run(args)


if __name__ == "__main__":
    sys.exit(main())
