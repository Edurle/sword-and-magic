#!/usr/bin/env python3
"""生成技能的占位图标(PNG)。data/skills.json 里的技能默认用 assets/icons/skills/<id>.png。

和 gen_item_icons.py 一样只是临时美术, 以后可以整体换成自己的图标(改配置里的 icon)。
用法: python3 tools/gen_skill_icons.py
"""
import math
import os
import sys

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.dont_write_bytecode = True   # 不在 tools/ 里留 __pycache__
sys.path.insert(0, HERE)

from gen_item_icons import (  # noqa: E402
    Canvas, boot, shield, star, sword, DARK_IRON, GOLD, IRON, IVORY, STEEL, WHITE, YELLOW,
)

ROOT = os.path.normpath(os.path.join(HERE, ".."))
OUT_DIR = os.path.join(ROOT, "assets", "icons", "skills")

# 调色板
ORANGE = (255, 179, 71, 255)
CYAN = (142, 230, 255, 255)
GREEN = (124, 242, 154, 255)
DARK_GREEN = (40, 130, 62, 255)
BLUE = (142, 203, 255, 255)
DEEP_BLUE = (62, 108, 190, 255)
PURPLE = (192, 124, 240, 255)
RED = (255, 107, 107, 255)
DARK_RED = (170, 40, 48, 255)
CORAL = (255, 138, 92, 255)
TEAL = (72, 196, 176, 255)


def arc(c, center, r, a0, a1, width, color, ry=None, ow=1.0):
    """从 a0 度到 a1 度的弧线(角度: 0 向右, 90 向下)"""
    pts = []
    n = max(6, int(abs(a1 - a0) / 8))
    for i in range(n + 1):
        a = math.radians(a0 + (a1 - a0) * i / n)
        pts.append((center[0] + r * math.cos(a), center[1] + (ry or r) * math.sin(a)))
    c.path(pts, width, color, ow=ow)


def curve(c, p0, p1, p2, width, color, ow=1.0):
    """二次贝塞尔曲线"""
    pts = []
    for i in range(17):
        t = i / 16
        x = (1 - t) ** 2 * p0[0] + 2 * (1 - t) * t * p1[0] + t * t * p2[0]
        y = (1 - t) ** 2 * p0[1] + 2 * (1 - t) * t * p1[1] + t * t * p2[1]
        pts.append((x, y))
    c.path(pts, width, color, ow=ow)


def arrow_head(c, tip, direction, size, color):
    """direction 方向上的箭头, 尖在 tip"""
    length = math.hypot(*direction)
    dx, dy = direction[0] / length, direction[1] / length
    bx, by = tip[0] - dx * size, tip[1] - dy * size
    px, py = -dy * size * 0.5, dx * size * 0.5
    c.poly([tip, (bx + px, by + py), (bx - px, by - py)], color)


# ---------------------------------------------------------------- 第一行: 1 级的根技能
def basic_mastery(c):
    # 一把斜着的剑, 护手上有一颗星(基础精通)
    sword(STEEL, GOLD, length=23.0)(c)
    c.poly(star(c, 6.0, 2.6, (9.5, 9.5)), YELLOW)


def swift_step(c):
    # 带翅膀的靴子
    boot(TEAL, wing=True)(c)


def rising_slash(c):
    # 从下往上挑的一道弧光, 顶上一个箭头
    curve(c, (8.0, 34.0), (22.0, 33.0), (30.0, 9.0), 4.0, ORANGE)
    arrow_head(c, (33.0, 4.0), (8.0, -24.0), 10.0, ORANGE)
    curve(c, (15.0, 35.5), (26.0, 33.0), (33.5, 17.0), 1.6, YELLOW, ow=0.6)


def war_cry(c):
    # 声波: 左下一个点, 往右上三道弧
    c.circle((10.0, 30.0), 4.2, GOLD)
    for i, r in enumerate((9.0, 15.0, 21.0)):
        arc(c, (10.0, 30.0), r, 235, 325, 3.4 - i * 0.4, GOLD if i % 2 == 0 else YELLOW, ow=0.8)


def iron_body(c):
    # 盾牌(铁的)
    shield((150, 158, 176, 255), (96, 106, 126, 255), DARK_IRON)(c)
    c.circle((20, 20), 3.0, IRON, outline=False)


# ---------------------------------------------------------------- 第二行
def focus(c):
    # 准星: 圆环 + 十字 + 中心一点
    c.ring((20, 20), 12.5, 3.2, BLUE)
    for (x0, y0, x1, y1) in ((20, 4, 20, 12), (20, 28, 20, 36), (4, 20, 12, 20), (28, 20, 36, 20)):
        c.line((x0, y0), (x1, y1), 3.0, BLUE)
    c.circle((20, 20), 3.6, WHITE)


def clear_mind(c):
    # 一颗法力宝珠
    c.circle((20, 20), 13.0, DEEP_BLUE)
    c.pieslice((20, 20), 11.0, 90, 270, BLUE)
    c.ellipse((14.5, 12.5), 4.0, 2.6, WHITE, outline=False)
    c.poly(star(c, 3.4, 1.4, (29.0, 10.0)), YELLOW, outline=False)


def triple_slash(c):
    # 三道平行的斜斩
    for i, x in enumerate((8.0, 18.0, 28.0)):
        w = 3.2 if i < 2 else 4.2
        col = CYAN if i < 2 else WHITE
        c.line((x, 34.0), (x + 8.0, 6.0), w, col)
    arc(c, (22.0, 20.0), 15.0, 200, 250, 1.4, CYAN, ow=0.6)


def frenzy(c):
    # 一团火
    c.poly([(20, 4), (25, 13), (24, 15), (30, 11), (31, 22), (28, 31), (20, 36), (12, 31), (9, 22), (13, 15), (15, 18)], RED)
    c.poly([(20, 15), (23, 22), (26, 20), (26, 28), (20, 33), (14, 28), (15, 21)], ORANGE)
    c.poly([(20, 24), (22, 28), (20, 31.5), (18, 28)], YELLOW, outline=False)


def second_wind(c):
    # 一颗心(回血), 后面两道风
    c.poly([(20, 34), (7, 21), (7, 13), (12, 8), (17, 9), (20, 13), (23, 9), (28, 8), (33, 13), (33, 21)], GREEN)
    c.ellipse((13.5, 15.0), 3.0, 2.0, WHITE, outline=False)
    c.line((24.0, 22.0), (33.0, 22.0), 1.4, DARK_GREEN, outline=False)
    c.line((22.0, 27.0), (31.0, 27.0), 1.4, DARK_GREEN, outline=False)


# ---------------------------------------------------------------- 第三行
def blade_master(c):
    # 一顶王冠
    c.poly([(6, 30), (7, 12), (14, 20), (20, 8), (26, 20), (33, 12), (34, 30)], GOLD)
    c.line((7.0, 27.0), (33.0, 27.0), 2.2, ORANGE, outline=False)
    for x in (11.0, 20.0, 29.0):
        c.circle((x, 14.0 if x != 20.0 else 9.5), 1.8, RED, outline=False)


def blade_storm(c):
    # 一股旋风: 三道绕着转的弧
    for i, (cy, r, a0, a1, w) in enumerate(((11.0, 9.0, 150, 420, 3.6), (20.0, 13.0, 160, 400, 3.4), (30.0, 16.5, 170, 380, 3.2))):
        arc(c, (20.0, cy), r, a0, a1, w, PURPLE if i % 2 == 0 else (216, 170, 250, 255), ry=r * 0.42, ow=0.7)


def shockwave(c):
    # 地面上一圈冲击, 四散的裂纹
    c.ellipse((20, 27), 15.0, 5.0, (120, 96, 70, 255))
    c.ellipse((20, 26.5), 11.5, 3.4, GOLD, outline=False)
    for (x0, y0, x1, y1) in ((6, 24, 4, 14), (13, 21, 10, 8), (20, 20, 20, 5), (27, 21, 30, 8), (34, 24, 36, 14)):
        c.line((x0, y0), (x1, y1), 2.8, YELLOW)


def charge_strike(c):
    # 一颗往前冲的流星
    c.circle((28.0, 14.0), 6.0, CORAL)
    c.circle((26.3, 12.3), 1.8, WHITE, outline=False)
    for (x0, y0, x1, y1) in ((4, 34, 22, 19), (9, 36, 25, 23), (3, 27, 20, 15)):
        c.line((x0, y0), (x1, y1), 2.6, ORANGE)
    arrow_head(c, (37.0, 6.0), (1.0, -1.0), 9.0, CORAL)


def wave_slash(c):
    # 一道竖着的月牙形波动(魔力顺着剑刃飞出去), 右边是飞出去的方向
    arc(c, (2.0, 20.0), 22.0, -64, 64, 5.0, (106, 208, 255, 255))
    arc(c, (-1.0, 20.0), 15.0, -60, 60, 2.6, WHITE, ow=0.6)
    c.line((7.0, 20.0), (14.0, 20.0), 2.2, DEEP_BLUE, outline=False)
    c.circle((31.0, 20.0), 2.0, BLUE, outline=False)


def execution(c):
    # 一个骷髅
    c.circle((20, 17.0), 13.0, IVORY)
    c.poly([(13, 25), (27, 25), (26, 34), (14, 34)], IVORY)
    c.ellipse((14.5, 17.5), 4.2, 4.8, DARK_RED, outline=False)
    c.ellipse((25.5, 17.5), 4.2, 4.8, DARK_RED, outline=False)
    c.poly([(20, 22), (18, 26), (22, 26)], DARK_RED, outline=False)
    for x in (16.0, 20.0, 24.0):
        c.line((x, 27.5), (x, 33.0), 1.0, (170, 160, 135, 255), outline=False)
    c.line((7.0, 6.0), (33.0, 9.0), 1.6, RED, outline=False)


def aura_burst(c):
    # 一把竖着的剑, 剑身周围炸开几圈光环(斗气爆发)
    for r, w in ((17.0, 1.6), (13.0, 2.0), (8.5, 2.4)):
        c.ring((20.0, 19.0), r, w, TEAL)
    c.poly([(18.2, 8.0), (21.8, 8.0), (21.8, 28.0), (20.0, 31.0), (18.2, 28.0)], STEEL)
    c.line((14.0, 28.0), (26.0, 28.0), 2.2, GOLD, outline=False)
    c.line((20.0, 28.0), (20.0, 35.0), 2.2, IRON, outline=False)


# ---------------------------------------------------------------- 强制技能
def force_shockwave(c):
    # 震地波的图标, 左上角压着一枚金色的三角小徽章, 里面一个白色的 "F"(强制): 学了它, 震地波就能取消普攻
    shockwave(c)
    c.poly([(1.0, 1.0), (18.0, 1.0), (1.0, 18.0)], GOLD)
    for x0, y0, x1, y1 in ((5.5, 5.5, 5.5, 13.5), (5.5, 5.5, 13.0, 5.5), (5.5, 9.5, 11.5, 9.5)):
        c.line((x0, y0), (x1, y1), 2.2, WHITE, outline=False)


# ---------------------------------------------------------------- 技能放出去的东西: 飞行物 / 持续区域 / 召唤物
def flying_blade(c):
    # 一枚横着飞的剑形光点, 左边拖着尾迹(飞行物), 下面一道弧线表示悬在空中
    c.poly([(34.0, 15.0), (24.0, 11.5), (13.0, 13.5), (9.0, 15.0), (13.0, 16.5), (24.0, 18.5)], CYAN)
    c.poly([(34.0, 15.0), (20.0, 14.2), (20.0, 15.8)], WHITE)
    for (x0, y0, x1, y1, w) in ((3.0, 20.0, 12.0, 16.5, 1.6), (5.0, 24.0, 13.0, 18.0, 1.2), (8.0, 11.0, 13.0, 13.8, 1.2)):
        c.line((x0, y0), (x1, y1), w, (106, 208, 255, 255))
    arc(c, (20.0, 30.0), 11.0, 200, 340, 2.4, DEEP_BLUE, ry=3.5, ow=0.6)


def searing_ground(c):
    # 地上一块烧着的椭圆, 上面三簇火苗(持续区域)
    c.ellipse((20.0, 27.0), 16.0, 6.5, (120, 96, 70, 255))
    c.ellipse((20.0, 26.5), 12.0, 4.2, ORANGE, outline=False)
    for cx, cy, s in ((12.0, 21.0, 0.9), (20.0, 17.0, 1.15), (28.0, 21.0, 0.9)):
        c.poly([(cx, cy - 10.0 * s), (cx + 4.5 * s, cy - 1.0 * s), (cx, cy + 2.0), (cx - 4.5 * s, cy - 1.0 * s)], RED)
        c.poly([(cx, cy - 5.0 * s), (cx + 2.0 * s, cy), (cx, cy + 1.5), (cx - 2.0 * s, cy)], YELLOW, outline=False)


def phantom_double(c):
    # 两个一大一小的半透明人影(分身)
    for cx, cy, h, col in ((25.0, 23.0, 12.0, (159, 216, 255, 255)), (13.0, 25.0, 10.0, (106, 160, 220, 255))):
        c.circle((cx, cy - h), 4.6, col)
        c.poly([(cx - 6.0, cy + 9.0), (cx - 5.0, cy - h + 6.0), (cx + 5.0, cy - h + 6.0), (cx + 6.0, cy + 9.0)], col)
        c.line((cx - 5.0, cy - 1.0), (cx - 10.0, cy - 9.0), 2.0, col)
    c.circle((25.0, 11.0), 1.4, WHITE, outline=False)


# ---------------------------------------------------------------- 属性攻击 / 异常状态
def flame_slash(c):
    # 一道斜着的斩击, 刃上卷着三簇火苗(火属性, 打中了会灼烧)
    c.line((6.0, 34.0), (34.0, 6.0), 4.2, STEEL)
    c.line((9.0, 34.5), (34.5, 9.0), 1.6, WHITE, ow=0.6)
    for cx, base, h, s in ((13.0, 27.0, 10.0, 0.8), (21.0, 19.0, 13.0, 1.0), (28.0, 12.0, 9.0, 0.7)):
        c.poly([(cx - 4.5 * s, base), (cx - 5.5 * s, base - h * 0.45), (cx - 2.0 * s, base - h * 0.35), (cx, base - h),
                (cx + 2.5 * s, base - h * 0.4), (cx + 5.0 * s, base - h * 0.5), (cx + 4.5 * s, base)], RED)
        c.poly([(cx - 2.0 * s, base), (cx - 1.5 * s, base - h * 0.35), (cx + 0.5 * s, base - h * 0.65),
                (cx + 2.0 * s, base - h * 0.3), (cx + 2.5 * s, base)], YELLOW, outline=False)


def frost_sting(c):
    # 一枚斜着的冰锥, 尖朝右上, 旁边两颗小冰晶(冰属性, 打中了会冰冻)
    c.poly([(36.0, 4.0), (26.0, 8.0), (10.0, 22.0), (18.0, 30.0), (32.0, 14.0)], CYAN)
    c.poly([(36.0, 4.0), (22.0, 13.0), (20.0, 20.0)], WHITE)
    c.line((13.0, 25.0), (7.0, 31.0), 2.6, DEEP_BLUE)
    for cx, cy in ((8.0, 12.0), (31.0, 29.0)):
        c.poly(star(c, 3.6, 1.5, (cx, cy), n=6), WHITE)


# 图标名 -> 画法(和 data/skills.json 里的技能 id 一致)
ICONS = {
	# 第一行: 1 级的根技能
    "basic_mastery": basic_mastery,
    "swift_step": swift_step,
    "rising_slash": rising_slash,
    "war_cry": war_cry,
    "iron_body": iron_body,
	# 第二行
    "focus": focus,
    "clear_mind": clear_mind,
    "triple_slash": triple_slash,
    "frenzy": frenzy,
    "second_wind": second_wind,
	# 第三行 / 第四行
    "blade_master": blade_master,
    "blade_storm": blade_storm,
    "shockwave": shockwave,
    "charge_strike": charge_strike,
    "wave_slash": wave_slash,
    "execution": execution,
    "aura_burst": aura_burst,
	# 强制技能
    "force_shockwave": force_shockwave,
	# 放出去的东西: 飞行物 / 持续区域 / 召唤物
    "flying_blade": flying_blade,
    "searing_ground": searing_ground,
    "phantom_double": phantom_double,
	# 属性攻击 / 异常状态
    "flame_slash": flame_slash,
    "frost_sting": frost_sting,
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
    cols = 5
    rows = (len(names) + cols - 1) // cols
    sheet = Image.new("RGBA", (cols * 128, rows * 128), (26, 28, 40, 255))
    for i, name in enumerate(names):
    	icon = Image.open(os.path.join(OUT_DIR, name + ".png")).resize((120, 120), Image.NEAREST)
    	sheet.alpha_composite(icon, ((i % cols) * 128 + 4, (i // cols) * 128 + 4))
    path = os.path.join("/tmp", "sam_skill_icon_sheet.png")
    sheet.save(path)
    print("contact sheet:", path)
    print("order:", ", ".join(names))


if __name__ == "__main__":
    main()
