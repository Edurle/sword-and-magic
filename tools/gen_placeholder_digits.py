#!/usr/bin/env python3
"""伤害数字 / 连击数的占位数字图(任务 59): 每一套(physical 物理·红 / magic 魔法·橙 / shield 被护盾吸收的·白 / combo 连击数)
一个文件夹, 里面 0.png ~ 9.png 和负号 minus.png; 连击数后面的单位 hit / 击 各一张。data/digits.json 指向这里生成的文件。

和 gen_placeholder_resources.py 一样只是临时资源, 不打磨: 用户画好了自己的数字图, 换文件 / 改配置里的路径就行。
给自己画的数字图的尺寸约定(和 DigitDB 的文件头一致): 一个文件夹里的十张图要一样高(宽度可以各不相同), 数字占满图的高
(图按"显示多高"等比缩放, 四周留白多的数字画出来就小); minus.png 是负号, 可以不画(没有的话游戏里画一个横杠)。
这里的每张数字图 128 px 高(显示 48 / 60 / 72 px 都够清楚), 先画 4 倍大的再缩回来(边缘平滑)。字用 Pillow 自带的字体,
"击"要中文字体(找系统里的 Noto / 文泉驿 / Droid Sans Fallback / 苹方 / 微软雅黑, 一台都没有就把英文那张复制过去, 换语言时单位跟着英文)。
用法: python3 tools/gen_placeholder_digits.py
"""
import glob
import os

from PIL import Image, ImageChops, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, ".."))
OUT = os.path.join(ROOT, "assets", "ui", "digits")

HEIGHT = 128   # 每张数字图的高
SS = 4         # 超采样的倍数: 先画 HEIGHT * SS 高的, 再缩回来
DIGITS = "0123456789"
## 一套 -> (上面的颜色, 下面的颜色): 数字从上到下的渐变
SETS = {
    "physical": ("#ff8f80", "#e3251b"),
    "magic": ("#ffd98a", "#ff8a1a"),
    "shield": ("#ffffff", "#c9d5e4"),
    "combo": ("#ffffff", "#ffe0a0"),
}
## 数字外面那一圈描边
OUTLINE = "#140d06"
## 连击数后面的单位: 文件名 -> 字(都是金色)
UNITS = {"unit_hit_en.png": "hit", "unit_hit_zh.png": "击"}
UNIT_COLORS = ("#ffefa8", "#f0b429")

CJK_PATTERNS = [
    "/usr/share/fonts/**/NotoSansCJK*Bold*.ttc", "/usr/share/fonts/**/NotoSansCJK*.ttc",
    "/usr/share/fonts/**/NotoSansSC*.otf", "/usr/share/fonts/**/SourceHanSans*.otf",
    "/usr/share/fonts/**/*wqy*.tt*", "/usr/share/fonts/**/DroidSansFallback*.ttf",
    "/System/Library/Fonts/PingFang.ttc", "/System/Library/Fonts/STHeiti*.ttc",
    "C:/Windows/Fonts/msyhbd.ttc", "C:/Windows/Fonts/msyh.ttc", "C:/Windows/Fonts/simhei.ttf",
]


def find_cjk_font():
    """系统里的一款中文字体(找不到返回 None)"""
    home = os.path.expanduser("~")
    roots = ["/usr/share/fonts", "/usr/local/share/fonts", home + "/.local/share/fonts", home + "/.fonts", home + "/Library/Fonts"]
    for pattern in CJK_PATTERNS:
        found = sorted(glob.glob(pattern, recursive=True))
        if found:
            return found[0]
    for base in roots:
        for pattern in ("**/*CJK*.ttc", "**/*wqy*.tt*", "**/*Hei*.tt*"):
            found = sorted(glob.glob(os.path.join(base, pattern), recursive=True))
            if found:
                return found[0]
    return None


def load_font(size, cjk=False):
    if not cjk:
        return ImageFont.load_default(size=size)   # Pillow 自带的字体, 不依赖系统装了什么(要装了 FreeType)
    path = find_cjk_font()
    if path is None:
        return None
    last = None
    for index in range(0, 8):   # .ttc 是一套字体: 简体那一款排在第 2 个(Noto 是 JP / KR / SC / TC ...), 没有那么多就用第一个
        try:
            f = ImageFont.truetype(path, size, index=index)
        except OSError:
            break
        last = f
        if index == 2:
            return f
    return last


def ink_box(font, text):
    """字画在基线原点上时墨迹占的那一块(左, 上, 右, 下; 相对基线原点, 上是负的; 不含描边)。
    font.getbbox 给的是排版用的框(横向往外扩到步进宽, 每个数字都一样), 不是墨迹, 所以画出来量"""
    ascent, descent = font.getmetrics()
    pad = int(font.size * 1.2)
    w = int(font.getlength(text)) + pad * 2
    h = ascent + descent + pad * 2
    mask = Image.new("L", (w, h), 0)
    ImageDraw.Draw(mask).text((pad, pad + ascent), text, font=font, fill=255, anchor="ls")
    x0, y0, x1, y1 = mask.getbbox()
    return (x0 - pad, y0 - pad - ascent, x1 - pad, y1 - pad - ascent)


def size_for_cap(font, want, sample="0"):
    """把字号调到数字的高(0 的高)正好是 want"""
    box = ink_box(font, sample)
    return max(1, int(round(font.size * want / max(1, box[3] - box[1]))))


def glyph_image(font, text, top_color, bottom_color, box, canvas_h, baseline_y, outline, inner, pad_x):
    """一个字: canvas_h 高的图(超采样的大小), 字的基线在 baseline_y、左右按 box 留出描边和 pad_x。
    先用描边色铺满整张(透明的地方也是这个颜色: 缩小的时候边缘不发黑), 再抠出描边那一圈和字心, 字心填上下渐变"""
    w = box[2] - box[0] + (outline + inner + pad_x) * 2
    img = Image.new("RGBA", (w, canvas_h), OUTLINE + "00")
    img.putalpha(Image.new("L", (w, canvas_h), 0))
    at = (outline + inner + pad_x - box[0], baseline_y)
    outer = Image.new("L", (w, canvas_h), 0)
    ImageDraw.Draw(outer).text(at, text, font=font, fill=255, stroke_width=outline + inner, stroke_fill=255, anchor="ls")
    heart = Image.new("L", (w, canvas_h), 0)
    ImageDraw.Draw(heart).text(at, text, font=font, fill=255, stroke_width=inner, stroke_fill=255, anchor="ls")
    ring = ImageChops.subtract(outer, heart)
    img.putalpha(ring)
    # 字心: 字的上沿到下沿是从上到下的渐变
    y0, y1 = baseline_y + box[1] - inner, baseline_y + box[3] + inner
    grad = Image.new("RGBA", (1, canvas_h))
    top, bottom = Image.new("RGB", (1, 1), top_color).getpixel((0, 0)), Image.new("RGB", (1, 1), bottom_color).getpixel((0, 0))
    for y in range(canvas_h):
        t = min(1.0, max(0.0, (y - y0) / max(1, y1 - y0)))
        grad.putpixel((0, y), tuple(int(top[i] + (bottom[i] - top[i]) * t) for i in range(3)) + (255,))
    grad = grad.resize((w, canvas_h))
    grad.putalpha(heart)
    img = Image.alpha_composite(img, grad)
    return img


def bar_image(width, thickness, center_y, canvas_h, top_color, bottom_color, outline, pad_x):
    """负号: 一根两头圆的短棒(描边、渐变和数字一个画法)"""
    w = width + (outline + pad_x) * 2
    img = Image.new("RGBA", (w, canvas_h), OUTLINE + "00")
    img.putalpha(Image.new("L", (w, canvas_h), 0))
    outer = Image.new("L", (w, canvas_h), 0)
    heart = Image.new("L", (w, canvas_h), 0)
    for mask, grow in ((outer, outline), (heart, 0)):
        d = ImageDraw.Draw(mask)
        x0, x1 = outline + pad_x - grow, outline + pad_x + width + grow
        d.rounded_rectangle([x0, center_y - thickness * 0.5 - grow, x1, center_y + thickness * 0.5 + grow], radius=(thickness + grow * 2) * 0.5, fill=255)
    img.putalpha(ImageChops.subtract(outer, heart))
    top = Image.new("RGB", (1, 1), top_color).getpixel((0, 0))
    bottom = Image.new("RGB", (1, 1), bottom_color).getpixel((0, 0))
    grad = Image.new("RGBA", (w, canvas_h))
    for y in range(canvas_h):
        t = min(1.0, max(0.0, (y - center_y + thickness * 0.5) / max(1, thickness)))
        grad.putpixel((0, y), tuple(int(top[i] + (bottom[i] - top[i]) * t) for i in range(3)) + (255,))
    grad = grad.resize((w, canvas_h))
    grad.putalpha(heart)
    return Image.alpha_composite(img, grad)


def finish(img, rel):
    small = img.resize((max(1, img.width // SS), max(1, img.height // SS)), Image.LANCZOS)
    path = os.path.join(OUT, rel)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    small.save(path)
    print("  ", os.path.relpath(path, ROOT), small.size)


def digit_set(name):
    top, bottom = SETS[name]
    canvas_h = HEIGHT * SS
    outline = int(canvas_h * 0.082)      # 描边
    inner = int(canvas_h * 0.046)        # 字心加粗(自带的字体偏细)
    pad = int(canvas_h * 0.012)
    cap = canvas_h - (outline + inner + pad) * 2
    font = load_font(100)
    font = load_font(size_for_cap(font, cap))
    boxes = {ch: ink_box(font, ch) for ch in DIGITS}
    top_row = min(b[1] for b in boxes.values())
    bottom_row = max(b[3] for b in boxes.values())
    slack = canvas_h - (outline + inner + pad) * 2 - (bottom_row - top_row)
    baseline = outline + inner + pad - top_row + slack // 2
    for ch in DIGITS:
        finish(glyph_image(font, ch, top, bottom, boxes[ch], canvas_h, baseline, outline, inner, pad), os.path.join(name, ch + ".png"))
    zero = boxes["0"]
    finish(bar_image(int((zero[2] - zero[0]) * 0.5), int(cap * 0.12), baseline - int(cap * 0.42), canvas_h, top, bottom, outline, pad + inner),
           os.path.join(name, "minus.png"))


def unit_images():
    top, bottom = UNIT_COLORS
    for name, text in UNITS.items():
        cjk = any(ord(c) > 0x2FFF for c in text)
        font = load_font(200, cjk)
        if font is None:
            # 找不到中文字体: 单位用英文的那一张顶替(游戏里当前语言没配图就跟英文的, 见 DigitDB.unit_image)
            src = os.path.join(OUT, "unit_hit_en.png")
            if os.path.exists(src):
                os.makedirs(OUT, exist_ok=True)
                Image.open(src).save(os.path.join(OUT, name))
                print("  ", os.path.relpath(os.path.join(OUT, name), ROOT), "(找不到中文字体, 复制了英文的那一张)")
            continue
        box = ink_box(font, text)
        canvas_h = int((box[3] - box[1]) * 1.26)   # 字的高 + 上下各一圈描边
        outline, inner, pad = int(canvas_h * 0.07), 0, int(canvas_h * 0.015)
        baseline = canvas_h - outline - pad - box[3]
        finish(glyph_image(font, text, top, bottom, box, canvas_h, baseline, outline, inner, pad), name)


def main():
    print("占位的数字图 ->", os.path.relpath(OUT, ROOT))
    for name in SETS:
        digit_set(name)
    unit_images()


if __name__ == "__main__":
    main()
