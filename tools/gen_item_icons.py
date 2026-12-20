#!/usr/bin/env python3
"""生成道具的占位图标(PNG)。data/items.json 里每个物品的 icon 指向这里生成的文件。

和 gen_placeholder_sprites.py 一样只是临时美术, 以后可以整体换成自己的图标(只改配置里的路径)。
用法: python3 tools/gen_item_icons.py
"""
import math
import os

from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, ".."))
OUT_DIR = os.path.join(ROOT, "assets", "icons")
SIZE = 40  # 图标边长(像素)
SS = 4  # 超采样倍数, 最后缩小得到抗锯齿边缘
OUT = (34, 30, 44, 255)  # 描边色(和精灵图一致)

# 调色板
STEEL = (214, 224, 238, 255)
IRON = (168, 182, 204, 255)
DARK_IRON = (96, 106, 126, 255)
LEATHER = (150, 104, 62, 255)
DARK_LEATHER = (98, 66, 40, 255)
GOLD = (232, 184, 68, 255)
COPPER = (206, 122, 62, 255)
SILVER = (204, 212, 226, 255)
CLOTH_BLUE = (86, 104, 160, 255)
WHITE = (250, 250, 250, 255)
RED = (214, 58, 58, 255)
DARK_RED = (150, 30, 36, 255)
GLASS = (176, 204, 228, 255)
GREEN = (94, 196, 106, 255)
DARK_GREEN = (40, 110, 52, 255)
IVORY = (245, 240, 220, 255)
PURPLE = (192, 124, 240, 255)
AMBER = (240, 170, 50, 255)
TEAL = (72, 196, 176, 255)
NAVY = (62, 84, 148, 255)
ORANGE = (250, 140, 48, 255)
YELLOW = (255, 222, 96, 255)
WOOD = (130, 90, 52, 255)


class Canvas:
    """图标坐标系: 40 x 40, 原点在左上角, x 向右, y 向下。"""

    def __init__(self):
        self.img = Image.new("RGBA", (SIZE * SS, SIZE * SS), (0, 0, 0, 0))
        self.d = ImageDraw.Draw(self.img)

    def P(self, p):
        return (p[0] * SS, p[1] * SS)

    def _stroke(self, p0, p1, width, color):
        a, b = self.P(p0), self.P(p1)
        w = width * SS
        if p0 != p1:
            self.d.line([a, b], fill=color, width=int(w))
        r = w / 2
        for p in (a, b):
            self.d.ellipse([p[0] - r, p[1] - r, p[0] + r, p[1] + r], fill=color)

    def line(self, p0, p1, width, color, outline=True, ow=1.0):
        if outline:
            self._stroke(p0, p1, width + ow * 2, OUT)
        self._stroke(p0, p1, width, color)

    def path(self, pts, width, color, outline=True, ow=1.0):
        if outline:
            for a, b in zip(pts, pts[1:]):
                self._stroke(a, b, width + ow * 2, OUT)
        for a, b in zip(pts, pts[1:]):
            self._stroke(a, b, width, color)

    def ellipse(self, c, rx, ry, fill, outline=True, ow=1.0):
        x, y = self.P(c)
        rx, ry = rx * SS, ry * SS
        if outline:
            o = ow * SS
            self.d.ellipse([x - rx - o, y - ry - o, x + rx + o, y + ry + o], fill=OUT)
        self.d.ellipse([x - rx, y - ry, x + rx, y + ry], fill=fill)

    def circle(self, c, r, fill, outline=True, ow=1.0):
        self.ellipse(c, r, r, fill, outline, ow)

    def poly(self, pts, fill, outline=True, ow=1.0):
        pp = [self.P(p) for p in pts]
        if outline:
            self.d.line(pp + [pp[0]], fill=OUT, width=int(ow * 2 * SS), joint="curve")
        self.d.polygon(pp, fill=fill)

    def ring(self, c, r, width, color, ow=1.0):
        x, y = self.P(c)
        r, w = r * SS, width * SS
        o = ow * SS
        self.d.ellipse([x - r - w / 2 - o, y - r - w / 2 - o, x + r + w / 2 + o, y + r + w / 2 + o], outline=OUT, width=int(w + o * 2))
        self.d.ellipse([x - r - w / 2, y - r - w / 2, x + r + w / 2, y + r + w / 2], outline=color, width=int(w))

    def pieslice(self, c, r, start, end, fill):
        x, y = self.P(c)
        r *= SS
        self.d.pieslice([x - r, y - r, x + r, y + r], start, end, fill=fill)

    def finish(self):
        # 预乘 alpha 后再缩放, 避免透明黑边缘产生的暗色描边
        return self.img.convert("RGBa").resize((SIZE, SIZE), Image.LANCZOS).convert("RGBA")


def rrect(x0, y0, x1, y1, r):
    """圆角矩形的轮廓点"""
    pts = []
    for cx, cy, a0 in ((x1 - r, y0 + r, 270), (x1 - r, y1 - r, 0), (x0 + r, y1 - r, 90), (x0 + r, y0 + r, 180)):
        for i in range(7):
            a = math.radians(a0 + 90.0 * i / 6)
            pts.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    return pts


def star(c, r_out, r_in, center, n=5, phase=-90.0):
    pts = []
    for i in range(n * 2):
        a = math.radians(phase + 180.0 * i / n)
        r = r_out if i % 2 == 0 else r_in
        pts.append((center[0] + r * math.cos(a), center[1] + r * math.sin(a)))
    return pts


# ---------------------------------------------------------------- 武器
def sword(blade, guard, length=24.0, half=2.2, gem=None):
    def draw(c):
        u = (math.sqrt(0.5), -math.sqrt(0.5))  # 刀刃方向: 朝右上
        n = (math.sqrt(0.5), math.sqrt(0.5))   # 法线

        def at(base, a, b):
            return (base[0] + u[0] * a + n[0] * b, base[1] + u[1] * a + n[1] * b)

        b0 = (11.0, 29.0)  # 刀刃根部
        c.poly([at(b0, 0, -half), at(b0, length - 3.5, -half), at(b0, length, 0), at(b0, length - 3.5, half), at(b0, 0, half)], blade)
        # 刃口高光
        c.line(at(b0, 2.0, -half * 0.3), at(b0, length - 4.5, -half * 0.3), 0.9, (255, 255, 255, 220), outline=False)
        # 护手
        c.line(at(b0, 0.8, -5.5), at(b0, 0.8, 5.5), 2.6, guard)
        # 柄 + 尾
        c.line(at(b0, -0.6, 0), at(b0, -7.0, 0), 3.0, DARK_LEATHER)
        c.circle(at(b0, -8.2, 0), 2.0, guard)
        if gem is not None:
            c.circle(at(b0, 0.8, 0), 1.8, gem, ow=0.6)
    return draw


# ---------------------------------------------------------------- 防具
def tunic(cloth, trim, rings=False):
    def draw(c):
        # 带袖子的上衣
        c.poly([(13, 8), (17, 6), (20, 10), (23, 6), (27, 8), (35, 16), (31, 20), (29, 17), (29, 34), (11, 34), (11, 17), (9, 20), (5, 16)], cloth)
        c.poly([(16, 7), (20, 12), (24, 7)], trim, ow=0.7)   # 领口
        c.line((20, 13), (20, 33), 1.0, trim, outline=False)  # 门襟
        c.line((11, 30), (29, 30), 1.0, trim, outline=False)  # 下摆
        if rings:
            for y in range(12, 30, 4):
                for x in range(14, 29, 4):
                    c.circle((x, y), 0.9, trim, outline=False)
    return draw


def trousers(cloth, trim):
    def draw(c):
        c.poly([(12, 7), (28, 7), (30, 20), (28, 34), (22, 34), (20, 20), (18, 34), (12, 34), (10, 20)], cloth)
        c.line((12.5, 10.5), (27.5, 10.5), 1.3, trim, outline=False)  # 腰带
        c.line((14, 14), (14.5, 31), 0.9, trim, outline=False)         # 褶
    return draw


def boot(leather, wing=False):
    def draw(c):
        c.poly([(14, 7), (24, 7), (24, 24), (33, 28), (34, 33), (13, 33), (13, 16)], leather)
        c.line((13.5, 30.5), (33.0, 30.5), 2.4, DARK_LEATHER, outline=False)  # 鞋底
        c.line((14.5, 11), (22.5, 11), 1.0, DARK_LEATHER, outline=False)       # 鞋口
        if wing:
            # 鞋帮后面的翅膀
            for i, (dx, dy) in enumerate([(-6.0, -3.0), (-7.0, 0.0), (-6.5, 3.0)]):
                c.line((13.5, 15.0 + i * 3.0), (13.5 + dx, 15.0 + i * 3.0 + dy), 2.2 - i * 0.3, WHITE, ow=0.7)
    return draw


def pauldron(leather, metal):
    def draw(c):
        # 半圆的肩甲, 平的一边朝下
        pts = [(6.0, 25.0)] + [(20 + 14 * math.cos(math.radians(a)), 25 - 14 * math.sin(math.radians(a))) for a in range(0, 181, 15)] + [(34.0, 25.0)]
        c.poly(pts, leather)
        c.line((7, 19.5), (33, 19.5), 2.0, metal, outline=False)   # 边上的一道金属条
        c.line((20, 25), (20, 34), 2.6, DARK_LEATHER)              # 皮带
        for x in (11.5, 28.5):
            c.circle((x, 16.0), 1.3, metal, outline=False)
    return draw


def belt(leather, metal):
    def draw(c):
        c.line((6, 20), (34, 20), 7.0, leather)   # 带子(两端圆头)
        c.poly([(16, 13), (24, 13), (24, 27), (16, 27)], metal)   # 带扣
        c.poly([(18, 16), (22, 16), (22, 24), (18, 24)], (60, 40, 28, 255), outline=False)
    return draw


# ---------------------------------------------------------------- 首饰 / 特殊装备
def pendant(chain, gem, shine):
    def draw(c):
        pts = [(6 + 28 * i / 16, 5 + 17 * math.sin(math.pi * i / 16)) for i in range(17)]
        c.path(pts, 1.4, chain)          # 挂链
        c.circle((20, 27), 5.5, gem)
        c.circle((18, 25), 1.6, shine, outline=False)
    return draw


def bracer(steel, strap):
    def draw(c):
        c.poly(rrect(10, 7, 30, 33, 6.0), steel)
        for y in (14, 26):
            c.line((10.5, y), (29.5, y), 2.4, strap, outline=False)
        c.circle((20, 20), 1.6, WHITE, outline=False)
    return draw


def ring(band, gem=None):
    def draw(c):
        if gem is None:
            c.ring((20, 20), 10.5, 4.2, band)
        else:
            c.ring((20, 24), 8.5, 3.6, band)
            c.poly([(16.0, 15.0), (24.0, 15.0), (21.5, 18.0), (18.5, 18.0)], band)  # 底座
            c.circle((20, 10.5), 4.8, gem)
            c.poly([(18.0, 8.5), (22.0, 8.5), (20, 11.5)], WHITE, outline=False)
    return draw


def shield(face, rim, emblem):
    def draw(c):
        pts = [(20, 5), (33, 9), (32, 21), (27, 30), (20, 36), (13, 30), (8, 21), (7, 9)]
        c.poly(pts, face)
        c.path([(20 + (x - 20) * 0.78, 20 + (y - 20) * 0.78) for x, y in pts] + [(20, 5 + (20 - 5) * 0.78)], 1.0, rim, outline=False)
        c.poly(star(c, 7.0, 3.0, (20, 20)), emblem)
    return draw


def gemstone(stone, facet, flame):
    def draw(c):
        c.poly([(20, 5), (32, 12), (32, 27), (20, 35), (8, 27), (8, 12)], stone)
        c.poly([(20, 5), (32, 12), (20, 20), (8, 12)], facet)   # 上面的切面
        c.poly([(20, 14), (24.5, 21), (23, 26), (20, 28.5), (17, 25), (17.5, 20)], flame)  # 里面的火
        c.poly([(20, 18), (22, 22), (20, 25.5), (18.5, 22)], YELLOW, outline=False)
    return draw


def earring(metal, gem, shine):
    def draw(c):
        c.ring((16, 14), 7.0, 2.4, metal)                       # 耳环
        c.line((16, 6.5), (19, 3.5), 1.6, metal)                 # 挂钩
        c.line((21.5, 19.5), (24.5, 24.0), 1.4, metal)           # 坠子
        c.circle((25, 28.5), 5.0, gem)
        c.circle((23.3, 26.8), 1.5, shine, outline=False)
    return draw


def medal(ribbon_a, ribbon_b, metal, face):
    def draw(c):
        c.poly([(12, 4), (18, 4), (20, 18), (16, 20)], ribbon_a)   # 绶带
        c.poly([(28, 4), (22, 4), (20, 18), (24, 20)], ribbon_b)
        c.circle((20, 26), 9.0, metal)
        c.circle((20, 26), 6.2, face, outline=False)
        c.poly(star(c, 5.0, 2.2, (20, 26)), metal, outline=False)
    return draw


# ---------------------------------------------------------------- 消耗品 / 材料
def potion(liquid, big=False):
    def draw(c):
        r = 11.0 if big else 9.5
        cy = 25.0
        nw = 4.5 if big else 3.8
        top = 4.0
        # 瓶身 + 瓶颈的轮廓(先画放大的描边形, 再画填充)
        c.circle((20, cy), r + 1.0, OUT, outline=False)
        c.poly([(20 - nw - 1, top - 1), (20 + nw + 1, top - 1), (20 + nw + 1, cy), (20 - nw - 1, cy)], OUT, outline=False)
        c.poly([(20 - nw, top), (20 + nw, top), (20 + nw, cy), (20 - nw, cy)], GLASS, outline=False)
        c.circle((20, cy), r, GLASS, outline=False)
        # 液体: 液面在 cy - 2
        level = cy - 2.0
        lr = r - 1.8
        c.pieslice((20, cy), lr, 0, 180, liquid)
        chord = math.sqrt(lr * lr - 4.0)
        c.poly([(20 - chord, level), (20 + chord, level), (20 + chord, cy + 1), (20 - chord, cy + 1)], liquid, outline=False)
        c.circle((17, cy + 3), 1.2, (255, 255, 255, 170), outline=False)  # 气泡
        c.circle((23, cy + 5), 0.9, (255, 255, 255, 170), outline=False)
        # 瓶身的高光
        c.path([(13.5, cy - 5.0), (12.8, cy - 1.0), (13.5, cy + 3.0)], 1.2, (255, 255, 255, 190), outline=False)
        # 软木塞
        c.poly([(20 - nw - 0.6, top - 2.2), (20 + nw + 0.6, top - 2.2), (20 + nw + 0.6, top + 1.8), (20 - nw - 0.6, top + 1.8)], WOOD)
        if big:
            c.line((20 - nw + 0.3, cy - 7.5), (20 + nw - 0.3, cy - 7.5), 1.4, GOLD, outline=False)  # 颈上的一道金环
    return draw


def jelly(c):
    # 一摊: 底下宽, 上面一个鼓包
    c.poly([(7, 29), (6, 22), (10, 15), (17, 11), (25, 12), (31, 17), (34, 24), (33, 30), (28, 33), (14, 33)], GREEN)
    c.ellipse((15, 20), 3.5, 2.2, (200, 245, 200, 255), outline=False)  # 高光
    c.circle((26, 22), 1.4, DARK_GREEN, outline=False)                 # 气泡
    c.circle((29, 27), 1.0, DARK_GREEN, outline=False)


def tusk(c):
    # 弧形的獠牙: 根粗尖细, 从左下弯到右上
    p0, p1, p2 = (9.0, 33.0), (12.0, 8.0), (32.0, 9.0)
    left, right = [], []
    n = 14
    for i in range(n + 1):
        t = i / n
        x = (1 - t) ** 2 * p0[0] + 2 * (1 - t) * t * p1[0] + t * t * p2[0]
        y = (1 - t) ** 2 * p0[1] + 2 * (1 - t) * t * p1[1] + t * t * p2[1]
        dx = 2 * (1 - t) * (p1[0] - p0[0]) + 2 * t * (p2[0] - p1[0])
        dy = 2 * (1 - t) * (p1[1] - p0[1]) + 2 * t * (p2[1] - p1[1])
        length = math.hypot(dx, dy)
        nx, ny = -dy / length, dx / length
        w = 4.2 * (1 - t) ** 0.8 + 0.3
        left.append((x + nx * w, y + ny * w))
        right.append((x - nx * w, y - ny * w))
    c.poly(left + right[::-1], IVORY)
    c.circle(p0, 3.0, (214, 196, 160, 255))  # 根部


def hammer(head, glow):
    def draw(c):
        # 朝右上举的锤子: 斜的木柄, 顶端一块沿着法线方向的长方头
        u = (math.sqrt(0.5), -math.sqrt(0.5))  # 柄的方向: 朝右上
        n = (math.sqrt(0.5), math.sqrt(0.5))   # 法线

        def at(base, a, b):
            return (base[0] + u[0] * a + n[0] * b, base[1] + u[1] * a + n[1] * b)

        b0 = (10.0, 30.0)
        c.line(at(b0, 0.0, 0.0), at(b0, 20.0, 0.0), 3.0, WOOD)
        c.poly([at(b0, 17.5, -10.0), at(b0, 24.5, -10.0), at(b0, 24.5, 10.0), at(b0, 17.5, 10.0)], head)
        # 两头的面上各一道光
        c.line(at(b0, 18.6, -7.5), at(b0, 23.4, -7.5), 1.6, glow, outline=False)
        c.line(at(b0, 18.6, 7.5), at(b0, 23.4, 7.5), 1.6, glow, outline=False)
    return draw


def staff(wood, gem):
    def draw(c):
        # 斜的法杖: 从左下到右上的木杆, 顶端一颗宝石
        c.line((9.0, 35.0), (27.0, 15.0), 3.0, wood)
        c.path([(24.5, 18.5), (21.0, 12.0), (24.0, 13.0)], 1.5, wood)   # 顶端的爪子
        c.path([(29.5, 21.0), (33.5, 15.0), (29.5, 13.0)], 1.5, wood)
        c.circle((26.5, 10.0), 5.0, gem)
        c.circle((24.8, 8.2), 1.4, WHITE, outline=False)
    return draw


def lantern(metal, glow):
    def draw(c):
        # 提灯: 顶上的提环 + 铁的笼子 + 里面一团光
        c.ring((20, 6.5), 3.2, 1.5, metal)
        c.poly(rrect(13, 9.5, 27, 13.5, 1.5), metal)       # 顶盖
        c.circle((20, 21.5), 7.5, glow)                    # 里面的光
        c.poly(rrect(13.5, 29.0, 26.5, 34.0, 1.5), metal)  # 底
        for x in (14.0, 20.0, 26.0):                       # 笼子的竖条
            c.line((x, 13.0), (x, 29.5), 1.5, metal, outline=True, ow=0.6)
    return draw


def scrap(c):
    # 一块带铆钉的碎铁板
    c.poly([(7, 15), (18, 6), (33, 12), (31, 28), (16, 34), (6, 25)], (120, 128, 145, 255))
    c.poly([(18, 6), (33, 12), (20, 17), (12, 14)], (164, 172, 190, 255))
    c.line((20, 17), (22, 30), 1.0, DARK_IRON, outline=False)  # 裂纹
    for p in [(11, 22), (27, 21), (17, 28)]:
        c.circle(p, 1.3, DARK_IRON, outline=False)  # 铆钉


def flask(liquid, small=False):
    """解药的锥形瓶: 下面宽、颈细, 和圆瓶的药水不是同一个样子"""
    def draw(c):
        neck = 2.8 if small else 3.4
        top = 5.0
        base_y = 33.0 if small else 35.0
        half = 8.5 if small else 10.5
        body_top = 15.0
        c.poly([(20 - neck - 1, top - 1), (20 + neck + 1, top - 1), (20 + neck + 1, body_top), (20 + half + 1, base_y + 1), (20 - half - 1, base_y + 1), (20 - neck - 1, body_top)], OUT, outline=False)
        c.poly([(20 - neck, top), (20 + neck, top), (20 + neck, body_top), (20 + half, base_y), (20 - half, base_y), (20 - neck, body_top)], GLASS, outline=False)
        # 液体: 从锥形的一半往下; 两条斜边是直的, 取两个高度上的宽度拼成一个梯形
        y1, y2 = body_top + 4.0, base_y - 1.2
        def width(y):
            return neck + (half - neck) * (y - body_top) / (base_y - body_top) - 1.5
        w1, w2 = width(y1), width(y2)
        c.poly([(20 - w2, y2), (20 + w2, y2), (20 + w1, y1), (20 - w1, y1)], liquid, outline=False)
        c.circle((17.5, base_y - 6.0), 1.1, (255, 255, 255, 170), outline=False)   # 气泡
        c.path([(20 - neck + 0.6, body_top + 2.0), (20 - half + 2.6, base_y - 4.0)], 1.0, (255, 255, 255, 180), outline=False)  # 高光
        c.poly([(20 - neck - 0.6, top - 2.2), (20 + neck + 0.6, top - 2.2), (20 + neck + 0.6, top + 1.8), (20 - neck - 0.6, top + 1.8)], WOOD)  # 软木塞
    return draw


def tonic(liquid, label):
    """增益药水: 矮胖的方瓶, 方肩, 中间贴着一张标签"""
    def draw(c):
        x0, x1, y0, y1 = 9.0, 31.0, 13.0, 35.0
        c.poly(rrect(x0 - 1, y0 - 1, x1 + 1, y1 + 1, 3.5), OUT, outline=False)
        c.poly(rrect(x0, y0, x1, y1, 3.0), GLASS, outline=False)
        c.poly(rrect(x0 + 1.3, y0 + 6.0, x1 - 1.3, y1 - 1.3, 2.2), liquid, outline=False)   # 液面在肩的下面
        c.poly([(16.4, 6.0), (23.6, 6.0), (23.6, y0 + 1), (16.4, y0 + 1)], GLASS)            # 颈
        c.poly([(15.6, 3.6), (24.4, 3.6), (24.4, 7.6), (15.6, 7.6)], WOOD)                   # 塞
        c.poly(rrect(12.2, 20.0, 27.8, 29.0, 1.5), label)                                    # 标签
        c.line((14.6, 23.2), (25.4, 23.2), 1.0, IVORY, outline=False)
        c.line((14.6, 26.0), (22.0, 26.0), 1.0, IVORY, outline=False)
    return draw


def prism(core, facet, shade):
    """免疫的棱镜: 竖着的一块多面晶体, 顶上尖、底下宽"""
    def draw(c):
        c.poly([(20, 3), (31, 14), (28, 32), (20, 37), (12, 32), (9, 14)], core)
        c.poly([(20, 3), (31, 14), (20, 18)], facet, outline=False)               # 迎光的那个面
        c.poly([(31, 14), (28, 32), (20, 37), (20, 18)], shade, outline=False)    # 背光的那面
        c.path([(14, 13.5), (15.5, 9.0)], 1.0, (255, 255, 255, 220), outline=False)
    return draw


def book(cover, spine, emblem):
    """书: 合着的, 书脊在左, 封面中间一个徽记"""
    def draw(c):
        c.poly([(33, 5), (36.5, 8.0), (37.0, 35.5), (34, 34)], IVORY)             # 书页的侧边
        c.poly([(7, 7), (33, 5), (34, 34), (8, 36)], cover)                        # 封面
        c.poly([(7, 7), (11.5, 6.7), (12.5, 35.7), (8, 36)], spine, outline=False)  # 书脊
        c.poly(star((20.5, 21.0), 6.0, 2.6, (20.5, 21.0)), emblem)                  # 徽记
    return draw


def ticket(paper, band, ink):
    def draw(c):
        # 扩充券: 一张横着的票, 左边一道色带、中间一条虚线的撕口, 右边一个背包
        c.poly(rrect(3, 12, 37, 30, 2.5), paper)
        c.poly([(5.6, 14.2), (12.5, 14.2), (12.5, 27.8), (5.6, 27.8)], band, outline=False)
        for y in (15.0, 19.0, 23.0):                       # 撕口
            c.line((15.5, y), (15.5, y + 2.0), 0.9, OUT, outline=False)
        c.path([(26 + 3.6 * math.cos(math.radians(a)), 16.5 + 3.6 * math.sin(math.radians(a))) for a in range(180, 361, 20)], 1.6, ink)  # 背包的提手
        c.poly(rrect(20, 16, 32, 27, 2.5), ink)
        c.line((20, 21), (32, 21), 0.9, paper, outline=False)  # 口袋
    return draw


def shard(stone, facet, shade):
    def draw(c):
        # 元素碎片: 一块斜着立着的碎晶, 三个面
        c.poly([(9, 31), (14, 9), (27, 5), (33, 24), (22, 35)], stone)
        c.poly([(14, 9), (27, 5), (24, 20)], facet, outline=False)              # 亮的那个面
        c.poly([(24, 20), (33, 24), (22, 35)], shade, outline=False)            # 背光的那面
        c.path([(12.5, 28), (16, 12.5)], 1.0, (235, 250, 255, 220), outline=False)  # 高光
    return draw


def essence(core, glow):
    def draw(c):
        # 灵魂精华: 一团往上飘的火苗(尖朝上), 外面一圈光晕
        c.ellipse((20, 23), 10.0, 11.0, glow)
        c.poly([(20, 4), (26, 12), (28.5, 21), (26.5, 30), (20, 35), (13.5, 30), (11.5, 21), (14, 12)], core)
        c.poly([(20, 12), (24, 20), (23, 29), (20, 32), (17, 28), (16.5, 20)], (242, 228, 255, 255), outline=False)  # 心
    return draw


# ---------------------------------------------------------------- 输出
# 图标名 -> 画法(和 data/items.json 里的物品 id 一致)
ICONS = {
    # 武器
    "training_sword": sword((190, 196, 206, 255), (120, 90, 56, 255), length=20.0),
    "iron_sword": sword(IRON, GOLD, length=24.0),
    "knight_blade": sword(STEEL, GOLD, length=27.0, half=3.0, gem=PURPLE),
    "wolf_fang_dagger": sword(IVORY, IRON, length=19.0, half=1.8),
    "ember_blade": sword((246, 120, 62, 255), DARK_IRON, length=25.0, gem=RED),
    "moonlit_sabre": sword((196, 214, 255, 255), SILVER, length=27.0, half=2.6, gem=(150, 176, 255, 255)),
    "hunting_sword": sword((176, 196, 168, 255), WOOD, length=22.0),
    "tower_guard_sword": sword(IRON, STEEL, length=24.0),
    "zephyr_blade": sword((190, 236, 232, 255), SILVER, length=28.0, half=2.4, gem=TEAL),
    "summit_blade": sword(STEEL, SILVER, length=25.0),
    "thunder_hammer": hammer(STEEL, (255, 236, 120, 255)),
    "skybreaker": sword((228, 236, 255, 255), GOLD, length=28.0, half=3.2, gem=YELLOW),
    "crypt_blade": sword((150, 170, 150, 255), DARK_IRON, length=24.0),
    "witchking_staff": staff(WOOD, PURPLE),
    "ancient_blade": sword((214, 190, 128, 255), GOLD, length=26.0),
    "obsidian_claymore": sword((74, 68, 88, 255), DARK_RED, length=29.0, half=3.6, gem=RED),
    "worldbreaker": hammer(GOLD, ORANGE),
    # 防具
    "leather_coat": tunic(LEATHER, DARK_LEATHER),
    "chain_mail": tunic((150, 160, 185, 255), (98, 106, 126, 255), rings=True),
    "cloth_trousers": trousers(CLOTH_BLUE, (56, 70, 116, 255)),
    "leather_boots": boot(LEATHER),
    "swift_boots": boot((58, 132, 122, 255), wing=True),
    "leather_pauldron": pauldron(LEATHER, IRON),
    "cloth_belt": belt((110, 128, 184, 255), COPPER),
    "hunter_vest": tunic((74, 112, 70, 255), DARK_LEATHER),
    "scout_jacket": tunic((62, 92, 74, 255), (50, 66, 54, 255)),
    "barkskin_belt": belt((104, 76, 44, 255), GOLD),
    "stone_pauldron": pauldron((146, 150, 166, 255), STEEL),
    "sky_cloak": tunic((168, 196, 236, 255), WHITE),
    "cloudstep_boots": boot((206, 220, 246, 255), wing=True),
    "summit_greaves": boot(DARK_IRON),
    "tempered_chain": tunic((172, 184, 210, 255), (84, 92, 116, 255), rings=True),
    "raptor_pauldron": pauldron((118, 142, 196, 255), GOLD),
    "horizon_boots": boot((76, 116, 206, 255), wing=True),
    "bone_belt": belt(IVORY, SILVER),
    "grave_trousers": trousers((70, 76, 96, 255), (40, 44, 60, 255)),
    "mire_boots": boot((70, 96, 70, 255)),
    "wraith_coat": tunic((60, 64, 92, 255), (150, 120, 220, 255)),
    "ruin_raiment": tunic((154, 124, 74, 255), GOLD),
    "champion_greaves": boot((204, 164, 74, 255), wing=True),
    "void_pauldron": pauldron((62, 58, 84, 255), PURPLE),
    # 首饰 / 特殊装备
    "amber_pendant": pendant(SILVER, AMBER, WHITE),
    "iron_bracer": bracer(IRON, DARK_LEATHER),
    "copper_ring": ring(COPPER),
    "ruby_ring": ring(GOLD, RED),
    "scout_badge": shield(NAVY, (150, 168, 224, 255), GOLD),
    "flame_stone": gemstone(DARK_RED, (226, 86, 86, 255), ORANGE),
    "silver_earring": earring(SILVER, (96, 160, 236, 255), WHITE),
    "novice_medal": medal(RED, (62, 96, 190, 255), GOLD, (120, 52, 52, 255)),
    "thorn_ring": ring((52, 110, 60, 255), (150, 230, 130, 255)),
    "steel_bracer": bracer(STEEL, NAVY),
    "windfire_earring": earring(GOLD, ORANGE, WHITE),
    "gale_pendant": pendant(SILVER, TEAL, WHITE),
    "stormcaller_ring": ring(SILVER, (124, 156, 255, 255)),
    "witch_pendant": pendant(SILVER, PURPLE, WHITE),
    "spectre_ring": ring(SILVER, TEAL),
    "falcon_ring": ring(SILVER, YELLOW),
    "soul_lantern": lantern(DARK_IRON, (120, 255, 170, 255)),
    "relic_band": bracer(GOLD, DARK_RED),
    "star_sapphire": gemstone(NAVY, (130, 162, 246, 255), WHITE),
    "eternal_earring": earring(GOLD, (124, 232, 192, 255), WHITE),
    # 消耗品
    "potion_hp_small": potion((232, 62, 62, 255)),
    "potion_hp_large": potion((198, 36, 48, 255), big=True),
    "bag_ticket": ticket((236, 228, 200, 255), (212, 62, 62, 255), (62, 92, 150, 255)),
    "potion_mp_small": potion((62, 124, 236, 255)),
    "potion_mp_large": potion((40, 92, 214, 255), big=True),
    "potion_cure": flask((132, 228, 150, 255)),
    "potion_antidote": flask((76, 170, 92, 255), small=True),
    "tonic_strength": tonic((226, 118, 44, 255), (120, 60, 24, 255)),
    "tonic_keen": tonic((250, 206, 70, 255), (150, 100, 20, 255)),
    "tonic_ironhide": tonic((170, 184, 204, 255), (70, 80, 100, 255)),
    "prism_immunity": prism((190, 232, 255, 255), (240, 252, 255, 255), (110, 170, 226, 255)),
    "book_sp": book((70, 110, 200, 255), (44, 70, 140, 255), GOLD),
    "book_rising": book((190, 60, 60, 255), (130, 36, 40, 255), GOLD),
    # 任务 84: 增幅书(红字的书)
    "amp_book": book((214, 62, 62, 255), (150, 30, 36, 255), (255, 120, 120, 255)),
    # 材料
    "slime_jelly": jelly,
    "ogre_tusk": tusk,
    "iron_scrap": scrap,
    "element_shard": shard((150, 196, 74, 255), (214, 244, 150, 255), (92, 140, 44, 255)),
    "soul_essence": essence((150, 96, 230, 255), (150, 96, 230, 60)),
    # 任务 84: 强化保护券(铁灰的票 + 钢色的盾印)/ 增幅保护券(暗红的票 + 金印)
    "forge_ticket": ticket((214, 224, 238, 255), (96, 106, 126, 255), (62, 92, 150, 255)),
    "amp_ticket": ticket((240, 170, 150, 255), (150, 30, 36, 255), (232, 184, 68, 255)),
}


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    for name, draw in ICONS.items():
        c = Canvas()
        draw(c)
        c.finish().save(os.path.join(OUT_DIR, name + ".png"))
    print("%d icons -> %s" % (len(ICONS), OUT_DIR))

    # 一览表(3 倍放大), 用来人工检查
    names = list(ICONS)
    cols = 6
    rows = (len(names) + cols - 1) // cols
    sheet = Image.new("RGBA", (cols * 128, rows * 128), (26, 28, 40, 255))
    for i, name in enumerate(names):
        icon = Image.open(os.path.join(OUT_DIR, name + ".png")).resize((120, 120), Image.NEAREST)
        sheet.alpha_composite(icon, ((i % cols) * 128 + 4, (i // cols) * 128 + 4))
    path = os.path.join("/tmp", "sam_icon_sheet.png")
    sheet.save(path)
    print("contact sheet:", path)
    print("order:", ", ".join(names))


if __name__ == "__main__":
    main()
