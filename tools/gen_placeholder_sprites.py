#!/usr/bin/env python3
"""生成占位精灵图(PNG)以及对应的 SpriteFrames(.tres)。

这些只是用来验证碰撞方案的临时美术, 以后可以整体替换成自己的精灵图或 Spine。
用法: python3 tools/gen_placeholder_sprites.py

人物站着 288 像素高(画面高度 1280 x 720 的 40%; 1080p 的窗口里 432 像素)。下面的姿势还是按最早那一套坐标画的
(人物看得见的高 105), 出图的时候整体放大 SCALE 倍; 怪物跟着同一个倍数, 和人物的相对大小不变。
"""
import math
import os

from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, ".."))
OUT_DIR = os.path.join(ROOT, "assets", "sprites")
SCALE = 288.0 / 105.0  # 出图的放大倍数: 人物看得见的高度 105 -> 288(最上面两行是几乎透明的一圈边, 不算)
SS = 11  # 超采样倍数(画面上的一个像素采几个样), 最后缩放得到抗锯齿边缘。原来 4 x 1 = 4, 现在 4 x 2.74 = 11
OUT = (34, 30, 44, 255)  # 描边色


class Canvas:
    """以脚底为原点的角色局部坐标系: x 向右, y 向上。"""

    def __init__(self, w, h, ground_x):
        self.w, self.h, self.gx = w, h, ground_x
        self.ow, self.oh = round(w * SCALE), round(h * SCALE)   # 出图的大小
        self.img = Image.new("RGBA", (w * SS, h * SS), (0, 0, 0, 0))
        self.d = ImageDraw.Draw(self.img)

    def P(self, x, y):
        return ((self.gx + x) * SS, (self.h - 1 - y) * SS)

    def _stroke(self, p0, p1, width, color):
        a, b = self.P(*p0), self.P(*p1)
        w = width * SS
        if p0 != p1:
            self.d.line([a, b], fill=color, width=int(w))
        r = w / 2
        for p in (a, b):
            self.d.ellipse([p[0] - r, p[1] - r, p[0] + r, p[1] + r], fill=color)

    def line(self, p0, p1, width, color, outline=True, ow=1.5):
        if outline:
            self._stroke(p0, p1, width + ow * 2, OUT)
        self._stroke(p0, p1, width, color)

    def ellipse(self, c, rx, ry, fill, outline=True, ow=1.5):
        x, y = self.P(*c)
        rx, ry = rx * SS, ry * SS
        if outline:
            o = ow * SS
            self.d.ellipse([x - rx - o, y - ry - o, x + rx + o, y + ry + o], fill=OUT)
        self.d.ellipse([x - rx, y - ry, x + rx, y + ry], fill=fill)

    def circle(self, c, r, fill, outline=True, ow=1.5):
        self.ellipse(c, r, r, fill, outline, ow)

    def poly(self, pts, fill, outline=True, ow=1.5):
        pp = [self.P(*p) for p in pts]
        self.d.polygon(pp, fill=fill)
        if outline:
            self.d.line(pp + [pp[0]], fill=OUT, width=int(ow * 2 * SS), joint="curve")
            self.d.polygon(pp, fill=fill)

    def finish(self):
        # 预乘 alpha 后再缩放, 避免透明黑边缘产生的暗色描边
        return self.img.convert("RGBa").resize((self.ow, self.oh), Image.LANCZOS).convert("RGBA")


def fall_rotate(img_ss, c, angle):
    """把画好的姿势(还没缩小)绕脚底转 angle 度 = 往后倒 / 从地上起来。左右各垫一整张图的宽度再转, 转完裁回原来的大小:
    脚底落点还在原来的横向位置上; 身体伸出去太多(躺平了有 100 多像素, 画布两边各放不下)时整张图往右挪, 挪到身体刚好贴着左边。
    原来写死的转法(dead 帧)不管这些, 头顶会被画布裁掉一点"""
    w, h = img_ss.size
    pad = w
    big = Image.new("RGBA", (w + 2 * pad, h), (0, 0, 0, 0))
    big.paste(img_ss, (pad, 0))
    px, py = c.P(0, 0)[0] + pad, c.P(0, 0)[1]
    big = big.rotate(angle, center=(px, py), resample=Image.BICUBIC)
    solid = big.getchannel("A").point(lambda v: 255 if v > 8 else 0)
    box = solid.getbbox()
    left = max(0, min(min(px - c.gx * SS, box[0]), big.size[0] - w))
    assert box[2] <= left + w and box[3] <= h, "躺倒的身体超出了画布: angle %s, bbox %s, window %s" % (angle, box, left)
    out = big.crop((left, 0, left + w, h))
    return out.convert("RGBa").resize((c.ow, c.oh), Image.LANCZOS).convert("RGBA")


def extend(p0, angle_deg, length):
    a = math.radians(angle_deg)
    return (p0[0] + math.cos(a) * length, p0[1] + math.sin(a) * length)


# ---------------------------------------------------------------- 玩家(剑士)
P_ARMOR = (150, 168, 198, 255)
P_ARMOR_DK = (104, 120, 150, 255)
P_CLOTH = (58, 72, 128, 255)
P_SKIN = (240, 200, 165, 255)
P_CAPE = (176, 58, 62, 255)
P_STEEL = (226, 234, 245, 255)
P_GOLD = (222, 172, 64, 255)
P_BOOT = (70, 54, 44, 255)
P_LEATHER = (120, 86, 56, 255)
P_EYE = (40, 36, 50, 255)

PLAYER_W, PLAYER_H = 168, 112


def draw_player(pose, rotate=0.0, fit=False):
    c = Canvas(PLAYER_W, PLAYER_H, 84)
    dy = pose.get("dy", 0)
    feet = pose["feet"]
    hands = pose["hands"]
    sway = pose.get("sway", 0)
    hip_y, sh_y, head_y = 36 + dy, 64 + dy, 78 + dy
    hips = [(-5, hip_y), (5, hip_y)]
    shoulders = [(-9, sh_y), (9, sh_y)]

    # 披风
    c.poly([(-10 + sway, sh_y + 2), (10 + sway, sh_y + 2),
            (17 + sway * 1.5, 12), (-21 + sway * 2, 10)], P_CAPE)
    # 后腿 / 后臂
    c.line(hips[0], feet[0], 9, P_CLOTH)
    c.ellipse((feet[0][0] + 2, feet[0][1] + 2), 6, 3.5, P_BOOT)
    c.line(shoulders[0], hands[0], 8, P_ARMOR_DK)
    c.circle(hands[0], 4, P_SKIN)
    # 躯干
    c.poly([(-12, sh_y + 2), (12, sh_y + 2), (10, hip_y - 4), (-10, hip_y - 4)], P_ARMOR)
    c.poly([(-10, hip_y + 3), (10, hip_y + 3), (9, hip_y - 6), (-9, hip_y - 6)], P_CLOTH)
    c.line((-10, hip_y), (10, hip_y), 4, P_LEATHER)
    # 头 + 头盔
    c.circle((1, head_y), 10, P_SKIN)
    c.poly([(-11, head_y + 1), (11, head_y + 1), (9, head_y + 9), (-2, head_y + 13), (-10, head_y + 8)], P_ARMOR)
    c.poly([(-3, head_y + 12), (3, head_y + 13), (2, head_y + 21), (-7, head_y + 25)], P_CAPE, ow=1)
    c.circle((5, head_y - 1), 1.6, P_EYE, outline=False)
    # 前腿
    c.line(hips[1], feet[1], 9, P_CLOTH)
    c.ellipse((feet[1][0] + 2, feet[1][1] + 2), 6, 3.5, P_BOOT)
    # 剑
    hx, hy = hands[1]
    ang, length = pose["sword"]
    tip = extend((hx, hy), ang, length)
    base = extend((hx, hy), ang, 7)
    c.line(base, tip, 5, P_STEEL, ow=1.2)
    c.line(extend(base, ang, 3), extend(tip, ang, -6), 1.2, (255, 255, 255, 255), outline=False)
    nx, ny = -math.sin(math.radians(ang)), math.cos(math.radians(ang))
    c.line((base[0] - nx * 6, base[1] - ny * 6), (base[0] + nx * 6, base[1] + ny * 6), 3, P_GOLD, ow=1)
    c.line((hx, hy), base, 3.5, P_LEATHER, ow=1)
    # 前臂
    c.line(shoulders[1], hands[1], 8, P_ARMOR)
    c.circle(hands[1], 4.5, P_SKIN)

    img = c.img
    if rotate and fit:
        return fall_rotate(img, c, rotate)
    if rotate:
        img = img.rotate(rotate, center=c.P(0, 0), resample=Image.BICUBIC)
    return img.convert("RGBa").resize((c.ow, c.oh), Image.LANCZOS).convert("RGBA")


def player_frames():
    idle_feet = [(-8, 0), (8, 0)]
    idle_hands = [(-9, 40), (11, 42)]
    frames = {"idle": [], "move": [], "jump": [], "fall": [], "attack": [], "attack_2": [], "attack_3": [], "attack_air": [], "hurt": [], "dead": [],
              "down": [], "get_up": [], "dash": [], "attack_dash": []}
    for i, (dy, sway) in enumerate([(0, 0), (1, 1), (0, 2), (-1, 1)]):
        frames["idle"].append(draw_player({"dy": dy, "sway": sway, "feet": idle_feet, "hands": idle_hands, "sword": (62, 44)}))
    for i in range(6):
        t = i / 6 * 2 * math.pi
        fx, fy = 12 * math.cos(t), max(0.0, 7 * math.sin(t))
        bx, by = -12 * math.cos(t), max(0.0, -7 * math.sin(t))
        frames["move"].append(draw_player({
            "dy": -1 + abs(math.sin(t)) * 2, "sway": -3,
            "feet": [(bx, by), (fx, fy)],
            "hands": [(-9 - 4 * math.cos(t), 42), (12 + 4 * math.cos(t), 42)],
            "sword": (135, 44)}))
    frames["jump"].append(draw_player({"feet": [(-5, 10), (7, 6)], "hands": [(-10, 46), (10, 50)], "sword": (70, 44), "sway": 3}))
    frames["fall"].append(draw_player({"feet": [(-8, 4), (9, 2)], "hands": [(-12, 52), (12, 44)], "sword": (30, 44), "sway": 5}))
    attack = [
        ({"feet": [(-10, 0), (6, 0)], "hands": [(-6, 46), (2, 56)], "sword": (125, 46), "sway": -2}, 0),
        ({"feet": [(-10, 0), (7, 0)], "hands": [(-6, 46), (12, 62)], "sword": (85, 48), "dy": 1, "sway": 0}, 0),
        ({"feet": [(-12, 0), (10, 0)], "hands": [(-4, 44), (24, 54)], "sword": (5, 52), "sway": 4}, 0),
        ({"feet": [(-12, 0), (10, 0)], "hands": [(-2, 40), (22, 44)], "sword": (-25, 50), "sway": 4}, 0),
        ({"feet": [(-10, 0), (8, 0)], "hands": [(-8, 40), (14, 38)], "sword": (-55, 46), "sway": 2}, 0),
    ]
    for pose, rot in attack:
        frames["attack"].append(draw_player(pose, rot))
    # 连击第二段(attack_2): 反手斩, 剑从前往上、再收回到肩后, 和第一段的路线相反
    for pose in [
        {"feet": [(-10, 0), (8, 0)], "hands": [(-8, 44), (20, 40)], "sword": (-20, 50), "sway": 3},
        {"feet": [(-11, 0), (9, 0)], "hands": [(-6, 46), (24, 48)], "sword": (40, 50), "sway": 4},
        {"feet": [(-12, 0), (10, 0)], "hands": [(-4, 50), (20, 58)], "sword": (80, 48), "sway": 2},
        {"feet": [(-10, 0), (8, 0)], "hands": [(-8, 46), (10, 62)], "sword": (125, 46), "sway": -1},
    ]:
        frames["attack_2"].append(draw_player(pose))
    # 连击第三段(attack_3): 挑击, 压低身子从下往上把剑挑起来(击倒)
    for pose in [
        {"feet": [(-12, 0), (12, 0)], "hands": [(-10, 38), (16, 30)], "sword": (-35, 50), "dy": -5, "sway": 2},
        {"feet": [(-14, 0), (12, 0)], "hands": [(-8, 44), (20, 44)], "sword": (30, 52), "dy": -2, "sway": 4},
        {"feet": [(-12, 0), (10, 2)], "hands": [(-6, 52), (18, 56)], "sword": (80, 50), "dy": 3, "sway": 3},
        {"feet": [(-10, 0), (8, 0)], "hands": [(-8, 50), (12, 64)], "sword": (120, 48), "dy": 2, "sway": 0},
    ]:
        frames["attack_3"].append(draw_player(pose))
    for pose in [
        {"feet": [(-6, 8), (8, 10)], "hands": [(-10, 50), (14, 64)], "sword": (60, 48), "sway": 3},
        {"feet": [(-6, 8), (8, 10)], "hands": [(-8, 44), (22, 52)], "sword": (0, 52), "sway": 4},
        {"feet": [(-5, 9), (8, 8)], "hands": [(-6, 40), (20, 36)], "sword": (-50, 50), "sway": 4},
    ]:
        frames["attack_air"].append(draw_player(pose))
    frames["hurt"].append(draw_player({"feet": [(-10, 0), (8, 0)], "hands": [(-16, 56), (18, 60)], "sword": (100, 44), "dy": -4, "sway": -5}))
    frames["dead"].append(draw_player({"feet": idle_feet, "hands": idle_hands, "sword": (62, 44)}, rotate=74))
    # 倒地(down): 被打退、往后倒 -> 躺着。最后一帧是躺着的: 被挑飞落地的直接从它开始(Entity._enter_down)
    frames["down"].append(draw_player({"feet": [(-12, 0), (12, 2)], "hands": [(-18, 60), (20, 56)], "sword": (95, 44), "dy": -3, "sway": -3}, 45, fit=True))
    frames["down"].append(draw_player({"feet": [(-12, 0), (12, 4)], "hands": [(-20, 58), (18, 52)], "sword": (112, 44), "dy": -2, "sway": -4}, 82, fit=True))
    # 起身(get_up): 从躺着转回来, 最后一帧是站直前稍微弓着身子。这期间无敌(Entity._enter_get_up)
    for rot, dy in [(66, 0), (40, -2), (14, -5), (0, -8)]:
        frames["get_up"].append(draw_player({"feet": idle_feet, "hands": idle_hands, "sword": (62, 44), "dy": dy}, rot, fit=True))
    # 冲刺(dash): 跑步的循环(双击方向键之后)——比 move 步子更大、身子压低、披风向后飘, 剑拖在身后
    for i in range(6):
        t = i / 6 * 2 * math.pi
        fx, fy = 20 * math.cos(t), max(0.0, 11 * math.sin(t))
        bx, by = -20 * math.cos(t), max(0.0, -11 * math.sin(t))
        frames["dash"].append(draw_player({
            "dy": -3 + abs(math.sin(t)) * 3, "sway": -8,
            "feet": [(bx, by), (fx, fy)],
            "hands": [(-14 - 6 * math.cos(t), 46), (10 + 8 * math.cos(t), 48)],
            "sword": (150, 48)}))
    # 跑攻(attack_dash): 冲刺中按攻击键——跑动中往前的一记横斩: 先拖着剑, 抡到身前, 最后收在下面
    for pose in [
        {"feet": [(-18, 0), (12, 6)], "hands": [(-12, 44), (2, 50)], "sword": (150, 48), "dy": -2, "sway": -8},
        {"feet": [(-20, 2), (14, 0)], "hands": [(-8, 46), (26, 58)], "sword": (35, 52), "sway": 2},
        {"feet": [(-16, 4), (16, 0)], "hands": [(-6, 42), (28, 46)], "sword": (-5, 52), "dy": 1, "sway": 5},
        {"feet": [(-12, 2), (14, 0)], "hands": [(-8, 40), (20, 38)], "sword": (-40, 50), "sway": 3},
    ]:
        frames["attack_dash"].append(draw_player(pose))
    return frames


# ---------------------------------------------------------------- 史莱姆(矮, 低位攻击)
S_GREEN = (94, 196, 106, 255)
S_DARK = (40, 110, 52, 255)
S_WHITE = (245, 250, 245, 255)
SLIME_W, SLIME_H = 72, 48


def draw_slime(rx, ry, dx=0.0, mouth="closed", hurt=False, alpha=1.0):
    c = Canvas(SLIME_W, SLIME_H, 36)
    cy = ry  # 底部贴地
    c.ellipse((dx, cy), rx, ry, S_GREEN)
    c.ellipse((dx - rx * 0.35, cy + ry * 0.35), rx * 0.22, ry * 0.18, (180, 245, 180, 255), outline=False)
    ex, ey = dx + rx * 0.22, cy + ry * 0.15
    for sx in (-6, 5):
        c.circle((ex + sx, ey), 3.2, S_WHITE, ow=1)
        if hurt:
            c.line((ex + sx - 2, ey - 2), (ex + sx + 2, ey + 2), 1.2, P_EYE, outline=False)
            c.line((ex + sx - 2, ey + 2), (ex + sx + 2, ey - 2), 1.2, P_EYE, outline=False)
        else:
            c.circle((ex + sx + 0.6, ey + 0.3), 1.5, P_EYE, outline=False)
    if mouth == "open":
        c.ellipse((ex, ey - 8.5), 7, 5, (70, 22, 34, 255), ow=1)
        for tx in (-4, 0, 4):
            c.poly([(ex + tx - 1.5, ey - 4.5), (ex + tx, ey - 8), (ex + tx + 1.5, ey - 4.5)], S_WHITE, outline=False)
    else:
        c.line((ex - 3, ey - 6.5), (ex + 3, ey - 6.5), 1.4, P_EYE, outline=False)
    img = c.finish()
    if alpha < 1.0:
        a = img.getchannel("A").point(lambda v: int(v * alpha))
        img.putalpha(a)
    return img


def slime_frames():
    frames = {"idle": [], "move": [], "attack": [], "hurt": [], "dead": [], "down": [], "get_up": []}
    for rx, ry in [(19, 13), (21, 11), (19, 13), (17, 15)]:
        frames["idle"].append(draw_slime(rx, ry))
    for i, (rx, ry, dx) in enumerate([(21, 11, 0), (17, 15, 3), (21, 11, 6), (17, 15, 3)]):
        frames["move"].append(draw_slime(rx, ry, dx - 3))
    frames["attack"].append(draw_slime(23, 9, -3, "open"))
    frames["attack"].append(draw_slime(18, 15, 5, "open"))
    frames["attack"].append(draw_slime(20, 12, 2, "closed"))
    frames["hurt"].append(draw_slime(20, 12, -2, "closed", hurt=True))
    frames["dead"].append(draw_slime(26, 5, 0, "closed", hurt=True))
    # 倒地(down): 被拍扁了瘫在地上(晕的眼睛); 起身(get_up): 慢慢鼓回来
    frames["down"].append(draw_slime(23, 8, 0, "open", hurt=True))
    frames["down"].append(draw_slime(26, 6, 0, "closed", hurt=True))
    for rx, ry in [(25, 7), (22, 10), (20, 12), (19, 13)]:
        frames["get_up"].append(draw_slime(rx, ry, 0, "closed", hurt=True))
    return frames


# ---------------------------------------------------------------- 食人魔(高, 高位攻击)
O_SKIN = (160, 122, 74, 255)
O_SKIN_DK = (122, 90, 52, 255)
O_BELLY = (186, 146, 96, 255)
O_PANTS = (74, 52, 36, 255)
O_CLUB = (104, 72, 40, 255)
O_CLUB_DK = (70, 46, 26, 255)
O_BELT = (190, 150, 60, 255)
O_TEETH = (245, 240, 220, 255)
O_HAIR = (110, 80, 48, 255)
OGRE_W, OGRE_H = 192, 176


def draw_ogre(pose, rotate=0.0, fit=False):
    c = Canvas(OGRE_W, OGRE_H, 96)
    dy = pose.get("dy", 0)
    feet = pose["feet"]
    hands = pose["hands"]
    hip_y, sh_y, head_y = 34 + dy, 92 + dy, 112 + dy

    c.line((-24, sh_y), hands[0], 13, O_SKIN_DK)
    c.circle(hands[0], 8, O_SKIN_DK)
    c.line((-11, hip_y), feet[0], 15, O_PANTS)
    c.ellipse((feet[0][0] + 3, feet[0][1] + 3), 10, 5, (50, 36, 26, 255))
    c.poly([(-24, sh_y + 4), (24, sh_y + 4), (20, hip_y - 6), (-20, hip_y - 6)], O_SKIN)
    c.poly([(-20, hip_y + 6), (20, hip_y + 6), (20, hip_y - 8), (-20, hip_y - 8)], O_PANTS)
    c.line((-20, hip_y), (20, hip_y), 5, O_BELT, ow=1)
    c.ellipse((4, hip_y + 22), 14, 16, O_BELLY)
    c.circle((4, head_y), 16, O_SKIN)
    c.poly([(-12, head_y + 2), (20, head_y + 2), (14, head_y + 15), (-6, head_y + 16)], O_HAIR, ow=1)
    c.circle((9, head_y + 2), 2.2, P_EYE, outline=False)
    c.circle((17, head_y + 1), 2.2, P_EYE, outline=False)
    c.line((4, head_y - 7), (20, head_y - 7), 2, P_EYE, outline=False)
    c.poly([(6, head_y - 7), (9, head_y - 14), (11, head_y - 7)], O_TEETH, ow=1)
    c.poly([(14, head_y - 7), (17, head_y - 14), (19, head_y - 7)], O_TEETH, ow=1)
    c.line((11, hip_y), feet[1], 15, O_PANTS)
    c.ellipse((feet[1][0] + 3, feet[1][1] + 3), 10, 5, (50, 36, 26, 255))
    # 狼牙棒
    hx, hy = hands[1]
    ang, length = pose["club"]
    mid = extend((hx, hy), ang, length * 0.45)
    tip = extend((hx, hy), ang, length)
    c.line((hx, hy), mid, 7, O_CLUB_DK, ow=1.5)
    c.line(mid, tip, 20, O_CLUB, ow=1.5)
    for k in (-1, 1):
        sp = extend(mid, ang, 8)
        a = math.radians(ang)
        nx, ny = -math.sin(a) * k, math.cos(a) * k
        c.poly([(sp[0] + nx * 8, sp[1] + ny * 8), (sp[0] + nx * 17, sp[1] + ny * 17), (sp[0] + nx * 8 + math.cos(a) * 8, sp[1] + ny * 8 + math.sin(a) * 8)], O_TEETH, ow=1)
    c.line((24, sh_y), hands[1], 13, O_SKIN)
    c.circle(hands[1], 8.5, O_SKIN)

    img = c.img
    if rotate and fit:
        return fall_rotate(img, c, rotate)
    if rotate:
        img = img.rotate(rotate, center=c.P(0, 0), resample=Image.BICUBIC)
    return img.convert("RGBa").resize((c.ow, c.oh), Image.LANCZOS).convert("RGBA")


def ogre_frames():
    feet = [(-12, 0), (12, 0)]
    frames = {"idle": [], "move": [], "attack": [], "hurt": [], "dead": [], "down": [], "get_up": []}
    for dy in (0, 1, 1, 0):
        frames["idle"].append(draw_ogre({"dy": dy, "feet": feet, "hands": [(-16, 66), (20, 62)], "club": (-40, 58)}))
    for i in range(6):
        t = i / 6 * 2 * math.pi
        frames["move"].append(draw_ogre({
            "dy": -1 + abs(math.sin(t)) * 2,
            "feet": [(-12 - 10 * math.cos(t), max(0.0, -8 * math.sin(t))), (12 + 10 * math.cos(t), max(0.0, 8 * math.sin(t)))],
            "hands": [(-16 - 5 * math.cos(t), 66), (20 + 5 * math.cos(t), 62)],
            "club": (-40, 58)}))
    for pose in [
        {"feet": [(-14, 0), (10, 0)], "hands": [(-14, 70), (10, 96)], "club": (120, 58)},
        {"feet": [(-14, 0), (10, 0)], "hands": [(-14, 70), (14, 108)], "club": (88, 58), "dy": 1},
        {"feet": [(-14, 0), (14, 0)], "hands": [(-10, 66), (34, 56)], "club": (-40, 58)},
        {"feet": [(-14, 0), (14, 0)], "hands": [(-10, 62), (32, 44)], "club": (-50, 58)},
        {"feet": [(-14, 0), (12, 0)], "hands": [(-12, 62), (24, 50)], "club": (-25, 58)},
    ]:
        frames["attack"].append(draw_ogre(pose))
    frames["hurt"].append(draw_ogre({"feet": [(-16, 0), (10, 0)], "hands": [(-22, 78), (26, 74)], "club": (-60, 58), "dy": -5}))
    frames["dead"].append(draw_ogre({"feet": feet, "hands": [(-16, 66), (20, 62)], "club": (-40, 58)}, rotate=80))
    # 倒地(down): 被打退、往后倒 -> 躺着(狼牙棒举在胸前); 起身(get_up): 从躺着转回来
    frames["down"].append(draw_ogre({"feet": [(-16, 0), (14, 2)], "hands": [(-24, 84), (30, 78)], "club": (20, 58), "dy": -4}, 45, fit=True))
    frames["down"].append(draw_ogre({"feet": [(-16, 0), (14, 4)], "hands": [(-26, 80), (28, 72)], "club": (50, 58), "dy": -3}, 82, fit=True))
    for rot, dy in [(66, 0), (40, -3), (14, -6), (0, -10)]:
        frames["get_up"].append(draw_ogre({"feet": feet, "hands": [(-16, 66), (20, 62)], "club": (-40, 58), "dy": dy}, rot, fit=True))
    return frames


# ---------------------------------------------------------------- 输出
def write_frames(name, frames, anims):
    out_dir = os.path.join(OUT_DIR, name)
    os.makedirs(out_dir, exist_ok=True)
    for old in os.listdir(out_dir):
        if old.endswith(".png"):
            os.remove(os.path.join(out_dir, old))
    textures = []
    for anim_name, _files, _fps, _loop in anims:
        for i, img in enumerate(frames[anim_name]):
            path = f"assets/sprites/{name}/{anim_name}_{i}.png"
            img.save(os.path.join(ROOT, path))
            textures.append(path)

    ext, ids = [], {}
    for i, t in enumerate(textures):
        ids[t] = f"{i + 1}_{name}"
        ext.append(f'[ext_resource type="Texture2D" path="res://{t}" id="{ids[t]}"]')
    anim_strs = []
    for anim_name, files, fps, loop in anims:
        parts = ', '.join('{\n"duration": 1.0,\n"texture": ExtResource("%s")\n}' % ids[f"assets/sprites/{name}/{anim_name}_{i}.png"] for i in range(len(frames[anim_name])))
        anim_strs.append('{\n"frames": [%s],\n"loop": %s,\n"name": &"%s",\n"speed": %s\n}' % (parts, "true" if loop else "false", anim_name, float(fps)))
    tres = f'[gd_resource type="SpriteFrames" load_steps={len(textures) + 1} format=3]\n\n' + "\n".join(ext) + "\n\n[resource]\nanimations = [" + ", ".join(anim_strs) + "]\n"
    with open(os.path.join(out_dir, f"{name}_frames.tres"), "w") as f:
        f.write(tres)
    print(f"{name}: {len(textures)} frames -> {out_dir}")


def contact_sheet(all_frames, path):
    rows = []
    for frames in all_frames:
        h = max(img.height for imgs in frames.values() for img in imgs)
        sheet = Image.new("RGBA", (sum(i.width for imgs in frames.values() for i in imgs), h), (70, 74, 90, 255))
        x = 0
        for imgs in frames.values():
            for img in imgs:
                sheet.alpha_composite(img, (x, h - img.height))
                x += img.width
        rows.append(sheet)
    w = max(r.width for r in rows)
    sheet = Image.new("RGBA", (w, sum(r.height for r in rows)), (40, 44, 56, 255))
    y = 0
    for r in rows:
        sheet.alpha_composite(r, (0, y))
        y += r.height
    sheet.save(path)


def main():
    player = player_frames()
    slime = slime_frames()
    ogre = ogre_frames()
    write_frames("player", player, [
        ("idle", None, 6, True), ("move", None, 12, True), ("jump", None, 6, True), ("fall", None, 6, True),
        ("attack", None, 12, False), ("attack_2", None, 12, False), ("attack_3", None, 10, False),
        ("attack_air", None, 10, False), ("hurt", None, 6, False), ("dead", None, 6, False), ("down", None, 10, False), ("get_up", None, 10, False),
        ("dash", None, 16, True), ("attack_dash", None, 9, False)])
    write_frames("slime", slime, [
        ("idle", None, 6, True), ("move", None, 10, True), ("attack", None, 10, False), ("hurt", None, 6, False), ("dead", None, 6, False),
        ("down", None, 10, False), ("get_up", None, 10, False)])
    write_frames("ogre", ogre, [
        ("idle", None, 5, True), ("move", None, 9, True), ("attack", None, 8, False), ("hurt", None, 6, False), ("dead", None, 6, False),
        ("down", None, 10, False), ("get_up", None, 10, False)])
    sheet = os.path.join("/tmp", "sam_contact_sheet.png")
    contact_sheet([player, slime, ogre], sheet)
    print("contact sheet:", sheet)


if __name__ == "__main__":
    main()
