#!/usr/bin/env python3
"""生成占位的 Spine 骨架: Spine 4.3 的 JSON 导出(.spine-json)+ 图集(.atlas)+ 图(.png), 任务 53 用来验证 Spine 的接入。

这些是测试数据, 不是正式美术: 不打磨; 以后换成自己用 Spine 做的骨架 = 换文件、改配置里的路径。
用法: python3 tools/gen_placeholder_spine.py        输出到 assets/spine/<名字>/
再跑一次 godot --headless --path . --import(装了 Spine 运行库时它会导入 .atlas / .spine-json)。

两份骨架:
  hero   人物用的替身(288 高的方块小人): 站 / 跑 / 跳 / 落 / 三段连击 / 空中攻击 / 跑攻 / 冲刺 / 受击 / 倒地 / 起身 / 死亡,
         武器画在 weapon 槽位里(默认皮肤里挂着 sword / axe / spear 三张图, 运行时按装备换), 另有两套皮肤 axe / spear(只写武器那一块,
         Spine 4.3 的默认皮肤垫在所有皮肤下面)换整套武器, 攻击的动作里打了 sfx:swing 的事件;
         攻击的动作多长对上 skills.json 里基本攻击的基准时长(attack 0.42 / attack_2 0.4 / attack_3 0.5 / attack_air 0.36 / attack_dash 0.45 秒);
         第三段挥到一半给 weapon 槽位打了换图的帧(换成矛再换回来)——装备钉了图的话改不走, 见 SpineAnim.pin
  slime  史莱姆用的替身(压扁 / 弹起的软块): 站 / 蹦 / 撞 / 喷(技能的招)/ 受击 / 压平(倒地)/ 弹回来(起身)/ 瘪掉(死亡)

自己的骨架也照这几条做(不照做的要在配置里用 anims / loop 另写, 见 MonsterDB / JobDB 的文件头):
  - 原点 = 脚底(两只脚中间的落地点), 朝右; y 向上是 Spine 自己的坐标
  - 骨架里的像素和游戏里的一样大(人物看得见的高 288), 要缩小 / 放大在配置里写 scale
  - 动画的名字就是游戏里的动作名: 人物要有 idle / move / jump / fall / attack / attack_2 / attack_3 / attack_air / attack_dash / dash /
    hurt / down / get_up / dead 和每个技能的 cast.anim; 怪物要有 idle / move / hurt / down / get_up / dead 和每一招的 anim
  - 循环的只有 idle / move / jump / fall / dash, 别的播一遍停在最后一帧(状态多久由规则定, 动画比它短就停在末尾、比它长就被下一个动作切掉;
    攻击的动作按攻速快放, 长度 = 那一招的基准时长(skills.json 里的 duration)正好演完)
  - 时间轴上的事件 sfx:<音效名> = 播到那一刻放 audio.json 里叫这个名的一段音效(名字表里要有, 读配置时查)
"""
import json
import os

from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, ".."))
OUT_DIR = os.path.join(ROOT, "assets", "spine")
SS = 3  # 超采样倍数(画面上的一个像素采几个样), 最后缩小得到抗锯齿边缘
PAD = 2  # 图集里每块图四周的留白
SPINE_VERSION = "4.3.00"  # 运行库只认同一个大版本.小版本的导出(见 调研-Spine骨骼动画接入)

OUT = (34, 30, 44, 255)  # 描边色(同占位精灵图)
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
S_GREEN = (94, 196, 106, 255)
S_WHITE = (245, 250, 245, 255)
SLATE = (110, 118, 132, 255)


class Pic:
    """一块图(图集里的一块): 以图的中心为原点、y 向上画, 单位是骨架里的像素"""

    def __init__(self, w, h):
        self.w, self.h = int(w), int(h)
        self.img = Image.new("RGBA", (self.w * SS, self.h * SS), (0, 0, 0, 0))
        self.d = ImageDraw.Draw(self.img)

    def p(self, x, y):
        return ((x + self.w * 0.5) * SS, (self.h * 0.5 - y) * SS)

    def _rr(self, x0, y0, x1, y1, radius, fill):
        a, b = self.p(x0, y1), self.p(x1, y0)
        self.d.rounded_rectangle([a[0], a[1], b[0], b[1]], radius=radius * SS, fill=fill)

    def rect(self, x0, y0, x1, y1, fill, radius=0.0, outline=1.0):
        if outline:
            self._rr(x0 - outline, y0 - outline, x1 + outline, y1 + outline, radius + outline, OUT)
        self._rr(x0, y0, x1, y1, radius, fill)

    def ellipse(self, c, rx, ry, fill, outline=1.0):
        x, y = self.p(*c)
        if outline:
            o = outline * SS
            self.d.ellipse([x - rx * SS - o, y - ry * SS - o, x + rx * SS + o, y + ry * SS + o], fill=OUT)
        self.d.ellipse([x - rx * SS, y - ry * SS, x + rx * SS, y + ry * SS], fill=fill)

    def poly(self, pts, fill, outline=1.0):
        pp = [self.p(*p) for p in pts]
        if outline:
            self.d.line(pp + [pp[0]], fill=OUT, width=int(outline * 2 * SS), joint="curve")
        self.d.polygon(pp, fill=fill)

    def line(self, p0, p1, width, fill):
        a, b = self.p(*p0), self.p(*p1)
        self.d.line([a, b], fill=fill, width=int(width * SS))

    def finish(self):
        # 预乘 alpha 后再缩小, 避免透明黑边缘带来的暗边
        return self.img.convert("RGBa").resize((self.w, self.h), Image.LANCZOS).convert("RGBA")


def n(v):
    """写进 JSON 的数: 保留三位小数, 整数就写成整数"""
    r = round(float(v), 3)
    return int(r) if r == int(r) else r


def _frame(t, values, defaults):
    f = {} if t == 0 else {"time": n(t)}
    for key, v in values.items():
        if v != defaults[key]:
            f[key] = n(v)
    return f


def rot(*keys):
    """骨骼的旋转时间轴(度, 相对摆好的姿势; 逆时针为正——垂着的胳膊 / 腿往前抡是正的)。每一帧 (时间, 角度)"""
    return [_frame(k[0], {"value": k[1]}, {"value": 0}) for k in keys]


def tr(*keys):
    """骨骼的位移时间轴(像素, 相对摆好的位置)。每一帧 (时间, x, y)"""
    return [_frame(k[0], {"x": k[1], "y": k[2]}, {"x": 0, "y": 0}) for k in keys]


def sc(*keys):
    """骨骼的缩放时间轴(倍数)。每一帧 (时间, x, y)"""
    return [_frame(k[0], {"x": k[1], "y": k[2]}, {"x": 1, "y": 1}) for k in keys]


def att(*keys):
    """槽位换图的时间轴(这一帧挂哪张图; 名字空 = 不挂)。每一帧 (时间, 名字)"""
    return [{"time": n(t), "name": name} for t, name in keys]


def ev(*keys):
    """事件时间轴。每一帧 (时间, 名字)"""
    return [{"time": n(k[0]), "name": k[1]} for k in keys]


class Rig:
    """一份骨架: 骨骼 / 槽位(按画的先后排, 先画的在后面)/ 皮肤 / 事件 / 动画, 外加图集里的图"""

    def __init__(self, name, box):
        self.name = name
        self.box = box  # 摆好的姿势的外包矩形 [x, y, 宽, 高](骨架的坐标, y 向上)
        self.bones = []
        self.slots = []
        self.skins = {}  # 皮肤名 -> {槽位: {图的名字: {x, y, rotation, width, height}}}
        self.events = []
        self.anims = {}  # 动画名 -> {"bones": {...}, "slots": {...}, "events": [...]}
        self.pieces = {}  # 图的名字 -> (宽, 高, 图)

    def bone(self, name, parent=None, x=0, y=0, rotation=0, length=0):
        b = {"name": name}
        if parent:
            b["parent"] = parent
        if x:
            b["x"] = n(x)
        if y:
            b["y"] = n(y)
        if rotation:
            b["rotation"] = n(rotation)
        if length:
            b["length"] = n(length)
        self.bones.append(b)
        return name

    def slot(self, name, bone, attachment=None):
        s = {"name": name, "bone": bone}
        if attachment:
            s["attachment"] = attachment
        self.slots.append(s)
        return name

    def piece(self, name, pic):
        """往图集里放一块图(名字 = 用它的那张图 / 附件的名字, 见 region)"""
        self.pieces[name] = (pic.w, pic.h, pic.finish())
        return pic

    def region(self, slot, name, piece, x, y, w, h, rotation=0, skin="default"):
        """皮肤 skin 里, 槽位 slot 能挂的一张图(名字是 name): 图集里叫 piece 的那块, 摆在 (x, y)(骨骼的局部坐标), 缩放到 w x h"""
        a = {"x": n(x), "y": n(y), "rotation": n(rotation), "width": n(w), "height": n(h)}
        if piece != name:
            a["path"] = piece   # 名字和图集里的那一块不一样时要用 path 指过去: 不写 = 拿名字去图集里找, 找不到的这一张一画运行库就崩
        self.skins.setdefault(skin, {}).setdefault(slot, {})[name] = a

    def event(self, name):
        if name not in self.events:
            self.events.append(name)

    def anim(self, name, bones=None, slots=None, events=None):
        a = {}
        if bones:
            a["bones"] = bones
        if slots:
            a["slots"] = slots
        if events:
            a["events"] = ev(*events)
        self.anims[name] = a

    def json(self):
        skins = []
        for skin, attachments in self.skins.items():
            skins.append({"name": skin, "attachments": attachments})
        return {
            "skeleton": {"hash": "", "spine": SPINE_VERSION, "x": n(self.box[0]), "y": n(self.box[1]), "width": n(self.box[2]), "height": n(self.box[3]),
                         "images": "./images/", "audio": "./audio/", "fps": 30},
            "bones": self.bones,
            "slots": self.slots,
            "skins": skins,
            "events": {name: {} for name in self.events},
            "animations": self.anims,
        }

    def atlas(self):
        """图集: 按高度从大到小一行一行地摆(最简单的一层货架), 每块图四周留 PAD"""
        order = sorted(self.pieces.items(), key=lambda kv: (-kv[1][1], kv[0]))
        side, x, y, row_h = 64, PAD, PAD, 0
        placed = {}
        for name, (w, h, _) in order:
            if x + w + PAD > side:
                x, y, row_h = PAD, y + row_h + PAD, 0
            while x + w + PAD > side:
                side *= 2
            placed[name] = (x, y, w, h)
            x += w + PAD
            row_h = max(row_h, h)
        while y + row_h + PAD > side:
            side *= 2
        img = Image.new("RGBA", (side, side), (0, 0, 0, 0))
        lines = ["%s.png" % self.name, "size: %d,%d" % (side, side), "format: RGBA8888", "filter: Linear,Linear", "repeat: none"]
        for name, (w, h, piece) in self.pieces.items():
            px, py, _, _ = placed[name]
            img.paste(piece, (px, py), piece)
            lines += [name, "  bounds: %d,%d,%d,%d" % (px, py, w, h)]
        return img, "\n".join(lines) + "\n"


# ---------------------------------------------------------------- 人物的替身: 288 高的方块小人
HIP_Y = 140.0     # 胯离脚底多高
TORSO_H = 92.0
LEG_H = 140.0
ARM_H = 56.0


def hero():
    r = Rig("hero", [-60, 0, 130, 288])

    # 图集里的图
    def rounded(name, w, h, fill, radius):
        p = Pic(w, h)
        p.rect(-w * 0.5 + 1, -h * 0.5 + 1, w * 0.5 - 1, h * 0.5 - 1, fill, radius)
        return r.piece(name, p)

    rounded("leg", 26, LEG_H, P_CLOTH, 7)
    rounded("foot", 44, 14, P_BOOT, 5)
    rounded("arm_f", 20, ARM_H, P_ARMOR, 8)
    rounded("arm_b", 20, ARM_H, P_ARMOR_DK, 8)
    rounded("fist_f", 26, 24, P_SKIN, 11)
    rounded("fist_b", 26, 24, P_SKIN, 11)
    t = Pic(64, 100)
    t.poly([(-30, 46), (30, 46), (27, -8), (-27, -8)], P_ARMOR)
    t.poly([(-27, -6), (27, -6), (24, -46), (-24, -46)], P_CLOTH)
    t.rect(-27, 2, 27, 8, P_LEATHER, radius=2, outline=0.6)
    r.piece("torso", t)
    h = Pic(60, 58)
    h.ellipse((0, -3), 24, 23, P_SKIN)
    h.poly([(-26, -1), (26, -1), (21, 13), (0, 18), (-22, 12)], P_ARMOR)
    h.poly([(-4, 16), (8, 17), (4, 27), (-12, 28)], P_CAPE, outline=0.6)
    h.ellipse((12, -6), 2.2, 2.2, P_EYE, outline=0)
    r.piece("head", h)
    s = Pic(140, 18)
    s.rect(-62, -3, 68, 3, P_STEEL, radius=2, outline=0.6)
    s.poly([(68, -3), (70, 0), (68, 3)], P_STEEL, outline=0)
    s.rect(-34, -9, -30, 9, P_GOLD, radius=1, outline=0.6)
    s.rect(-66, -3.5, -34, 3.5, P_LEATHER, radius=3, outline=0.6)
    r.piece("sword", s)
    a = Pic(116, 60)
    a.rect(-54, -3.5, 54, 3.5, P_LEATHER, radius=3, outline=0.6)
    a.poly([(24, -26), (56, -22), (56, 22), (24, 26), (14, 0)], SLATE)
    r.piece("axe", a)
    sp = Pic(180, 16)
    sp.rect(-86, -3, 74, 3, P_LEATHER, radius=3, outline=0.6)
    sp.poly([(70, -7), (88, 0), (70, 7)], P_STEEL)
    r.piece("spear", sp)

    # 骨骼: 原点 = 脚底, 朝右。四肢的骨头都是竖着垂下来的, 动画里把它们往前 / 往后抡
    r.bone("root", length=30)
    r.bone("hip", "root", 0, HIP_Y, length=40)
    r.bone("torso", "hip", 0, 0, 0, TORSO_H)
    r.bone("head", "torso", 0, TORSO_H, length=40)
    r.bone("arm_b", "torso", -6, 84, length=ARM_H)
    r.bone("hand_b", "arm_b", 0, -ARM_H, length=24)
    r.bone("arm_f", "torso", 6, 84, length=ARM_H)
    r.bone("hand_f", "arm_f", 0, -ARM_H, length=24)
    r.bone("weapon", "hand_f", 0, -12, 100, 120)   # 摆好的姿势: 剑举在身前、剑尖朝上略往后仰
    r.bone("leg_b", "hip", -13, 0, length=LEG_H)
    r.bone("leg_f", "hip", 13, 0, length=LEG_H)

    # 槽位: 先画的在后面。挂的图 = 图集里同名的那一块, 摆在骨骼的局部坐标上
    for slot, piece, bone, x, y in [
        ("leg_b", "leg", "leg_b", 0, -LEG_H * 0.5), ("foot_b", "foot", "leg_b", 8, -(LEG_H - 7)),
        ("arm_b", "arm_b", "arm_b", 0, -ARM_H * 0.5), ("hand_b", "fist_b", "hand_b", 0, -10),
        ("torso", "torso", "torso", 0, 44),
        ("head", "head", "head", 3, 27),
        ("leg_f", "leg", "leg_f", 0, -LEG_H * 0.5), ("foot_f", "foot", "leg_f", 8, -(LEG_H - 7)),
        ("arm_f", "arm_f", "arm_f", 0, -ARM_H * 0.5), ("hand_f", "fist_f", "hand_f", 0, -10),
    ]:
        w, h, _ = r.pieces[piece]
        r.slot(slot, bone, piece)
        r.region(slot, piece, piece, x, y, w, h)

    # 武器: 槽位 weapon 摆好的姿势挂的是 weapon 这张图 = 剑。Spine 4.3 里默认皮肤垫在所有皮肤的下面(别的皮肤里没写的挂图用默认皮肤的),
    # 所以整身换武器不用把每一块图再抄一遍: 默认皮肤里 weapon 槽位挂着四张图(weapon = 剑, 另有 sword / axe / spear 三张, 运行时换图用),
    # 皮肤 axe / spear 只写和默认皮肤不一样的那一块——weapon 这张图换成斧 / 矛(换皮肤 = 整身一起换)
    WEAPONS = {"sword": 66, "axe": 52, "spear": 86}   # 图的中心离握把多远
    r.slot("weapon", "weapon", "weapon")
    for weapon, x in WEAPONS.items():
        w, h, _ = r.pieces[weapon]
        r.region("weapon", weapon, weapon, x, 0, w, h)
        if weapon != "sword":
            r.region("weapon", "weapon", weapon, x, 0, w, h, 0, weapon)
    w, h, _ = r.pieces["sword"]
    r.region("weapon", "weapon", "sword", WEAPONS["sword"], 0, w, h)
    r.event("footstep")   # 跑步里落脚的事件(什么前缀都不带: 只报给界面, 不放声音)
    r.event("sfx:swing")

    B = lambda **kw: kw
    swing = lambda t: [(t, "sfx:swing")]

    r.anim("idle", B(hip={"translate": tr((0, 0, 0), (0.6, 0, 5), (1.2, 0, 0))},
                     arm_f={"rotate": rot((0, 0), (0.6, 4), (1.2, 0))}, arm_b={"rotate": rot((0, 0), (0.6, -4), (1.2, 0))},
                     head={"rotate": rot((0, 0), (0.6, -2), (1.2, 0))}))
    r.anim("move", B(leg_f={"rotate": rot((0, 35), (0.3, -35), (0.6, 35))}, leg_b={"rotate": rot((0, -35), (0.3, 35), (0.6, -35))},
                     arm_b={"rotate": rot((0, 30), (0.3, -30), (0.6, 30))}, arm_f={"rotate": rot((0, -22), (0.3, 22), (0.6, -22))},
                     hip={"translate": tr((0, 0, 0), (0.15, 0, 6), (0.3, 0, 0), (0.45, 0, 6), (0.6, 0, 0))},
                     torso={"rotate": rot((0, 8))}), events=[(0.0, "footstep"), (0.3, "footstep")])
    r.anim("jump", B(leg_f={"rotate": rot((0, 40))}, leg_b={"rotate": rot((0, -22))}, arm_f={"rotate": rot((0, 150))}, arm_b={"rotate": rot((0, -150))},
                     torso={"rotate": rot((0, -6))}, hip={"translate": tr((0, 0, 0), (0.15, 0, 3), (0.3, 0, 0))}))
    r.anim("fall", B(leg_f={"rotate": rot((0, 24))}, leg_b={"rotate": rot((0, -32))}, arm_f={"rotate": rot((0, 168))}, arm_b={"rotate": rot((0, -168))},
                     torso={"rotate": rot((0, 4))}, hip={"translate": tr((0, 0, 0), (0.15, 0, -3), (0.3, 0, 0))}))
    r.anim("attack", B(arm_f={"rotate": rot((0, -70), (0.12, -95), (0.2, 110), (0.42, 0))},
                       weapon={"rotate": rot((0, -10), (0.12, 20), (0.2, -145), (0.42, 0))},
                       torso={"rotate": rot((0, 0), (0.12, -8), (0.2, 14), (0.42, 0))},
                       arm_b={"rotate": rot((0, 0), (0.12, 30), (0.2, -40), (0.42, 0))}), events=swing(0.14))
    r.anim("attack_2", B(arm_f={"rotate": rot((0, 100), (0.1, 130), (0.18, -40), (0.4, 0))},
                         weapon={"rotate": rot((0, -120), (0.1, -150), (0.18, -40), (0.4, 0))},
                         torso={"rotate": rot((0, 10), (0.1, 12), (0.18, -10), (0.4, 0))}), events=swing(0.12))
    # 第三段: 挥到一半把武器槽位的图换成矛(动画里给槽位打关键帧的例子——穿在身上的装备钉了图的话改不走), 挥完换回皮肤自己的那张
    r.anim("attack_3", B(arm_f={"rotate": rot((0, -160), (0.14, -175), (0.24, 70), (0.5, 0))},
                         weapon={"rotate": rot((0, 20), (0.14, 30), (0.24, -165), (0.5, 0))},
                         torso={"rotate": rot((0, -10), (0.14, -14), (0.24, 18), (0.5, 0))},
                         hip={"translate": tr((0, -10, 0), (0.14, -10, 0), (0.24, 25, 0), (0.5, 0, 0))}),
          slots={"weapon": {"attachment": att((0.14, "weapon"), (0.2, "spear"), (0.3, "weapon"))}}, events=swing(0.2))
    r.anim("attack_air", B(arm_f={"rotate": rot((0, -120), (0.1, -140), (0.18, 60), (0.36, 20))},
                           weapon={"rotate": rot((0, 10), (0.1, 15), (0.18, -150), (0.36, -120))},
                           leg_f={"rotate": rot((0, 40))}, leg_b={"rotate": rot((0, -22))}), events=swing(0.14))
    r.anim("attack_dash", B(arm_f={"rotate": rot((0, 60), (0.08, 95), (0.16, 95), (0.45, 0))},
                            weapon={"rotate": rot((0, -100), (0.45, -100), (0.45, 0))},
                            torso={"rotate": rot((0, 0), (0.08, 18), (0.3, 18), (0.45, 0))},
                            hip={"translate": tr((0, 0, 0), (0.08, 10, 0), (0.16, 40, 0), (0.45, 0, 0))}), events=swing(0.1))
    r.anim("dash", B(torso={"rotate": rot((0, 22))}, arm_f={"rotate": rot((0, -120))}, arm_b={"rotate": rot((0, -110))}, weapon={"rotate": rot((0, -20))},
                     leg_f={"rotate": rot((0, -12), (0.2, 12), (0.4, -12))}, leg_b={"rotate": rot((0, 12), (0.2, -12), (0.4, 12))}))
    r.anim("hurt", B(torso={"rotate": rot((0, -18), (0.35, 0))}, head={"rotate": rot((0, -15), (0.35, 0))},
                     hip={"translate": tr((0, -12, 0), (0.35, 0, 0))}, arm_f={"rotate": rot((0, -30), (0.35, 0))}, arm_b={"rotate": rot((0, 20), (0.35, 0))}))
    # 倒地: 整个人绕着胯往后倒(逆时针为负 = 往后), 躺平了头在后、脚在前; 起身是它的倒放
    def lying(name, time, t2=None):
        """倒下(name = down)/ 躺着起来(name = get_up): down 从站姿到 time 时刻躺平; get_up 从躺平到 time 时刻站直、t2 再站一会儿"""
        stood = {"hip": [0, 0, 0], "leg_f": [0, 0], "leg_b": [0, 0], "arm_f": [0, 0], "arm_b": [0, 0], "weapon": [0, 0]}
        flat = {"hip": [-88, -100, 16], "leg_f": [0, -6], "leg_b": [0, 8], "arm_f": [0, -24], "arm_b": [0, 24], "weapon": [0, -30]}
        bones = {}
        for bone in flat:
            first, last = (stood[bone], flat[bone]) if name == "down" else (flat[bone], stood[bone])
            if bone == "hip":
                tl = {"rotate": rot((0, first[0]), (time, last[0])), "translate": tr((0, first[1], first[2]), (time, last[1], last[2]))}
            else:
                tl = {"rotate": rot((0, first[0]), (time, last[0]))}
            if t2 is not None:
                tl["rotate"].append(dict(tl["rotate"][-1], time=n(t2)))
                if bone == "hip":
                    tl["translate"].append(dict(tl["translate"][-1], time=n(t2)))
            bones[bone] = tl
        r.anim(name, bones)

    lying("down", 0.25)
    lying("get_up", 0.35, 0.4)
    r.anim("dead", B(hip={"rotate": rot((0, 0), (0.5, -90)), "translate": tr((0, 0, 0), (0.5, -110, 16))},
                     arm_f={"rotate": rot((0, 0), (0.5, 40))}, arm_b={"rotate": rot((0, 0), (0.5, -30))}, head={"rotate": rot((0, 0), (0.5, 14))}))
    return r


# ---------------------------------------------------------------- 史莱姆的替身: 会压扁 / 弹起的软块
def slime():
    r = Rig("slime", [-66, 0, 132, 104])
    b = Pic(132, 104)
    b.ellipse((0, 0), 64, 50, S_GREEN)
    b.ellipse((-20, -12), 12, 7, (180, 245, 180, 255), outline=0)
    r.piece("body", b)
    f = Pic(44, 22)
    for sx in (-11, 11):
        f.ellipse((sx, 0), 8, 8, S_WHITE, outline=0.6)
        f.ellipse((sx + 2, -1), 3.2, 3.2, P_EYE, outline=0)
    r.piece("face", f)

    r.bone("root", length=30)
    r.bone("body", "root", 0, 50, length=40)   # 骨头在软块的正中: 缩放压扁它
    r.bone("face", "body", 8, 12, length=20)
    r.slot("body", "body", "body")
    r.slot("face", "face", "face")
    r.region("body", "body", "body", 0, 0, 132, 104)
    r.region("face", "face", "face", 0, 0, 44, 22)
    r.event("sfx:hit")   # 喷的那一招: audio.json 里要有这个音效(名字表里没有的读配置时报错)

    B = lambda **kw: kw
    r.anim("idle", B(body={"scale": sc((0, 1, 1), (0.5, 1.05, 0.93), (1.0, 1, 1)), "translate": tr((0, 0, 0), (0.5, 0, -3.5), (1.0, 0, 0))},
                     face={"translate": tr((0, 0, 0), (0.5, 0, -4), (1.0, 0, 0))}))
    # 蹦: 原地一跳一起一落(往前走是实体自己在走), 起跳和落地的时候压扁
    r.anim("move", B(body={"translate": tr((0, 0, 0), (0.25, 0, 40), (0.5, 0, 0)), "rotate": rot((0, 0), (0.25, -10), (0.5, 0)),
                           "scale": sc((0, 1.15, 0.85), (0.1, 0.9, 1.15), (0.25, 1, 1), (0.4, 0.9, 1.15), (0.5, 1.15, 0.85))}))
    r.anim("attack", B(body={"rotate": rot((0, 0), (0.1, -22), (0.18, 26), (0.36, 0)),
                             "scale": sc((0, 1, 1), (0.1, 0.85, 1.15), (0.18, 1.2, 0.85), (0.36, 1, 1))}))
    r.anim("cast", B(body={"scale": sc((0, 1, 1), (0.2, 1.2, 0.8), (0.3, 0.8, 1.25), (0.5, 1, 1))}), events=[(0.3, "sfx:hit")])
    r.anim("hurt", B(body={"scale": sc((0, 1.25, 0.75), (0.3, 1, 1)), "rotate": rot((0, 12), (0.3, 0))}))
    r.anim("down", B(body={"scale": sc((0, 1, 1), (0.25, 1.5, 0.35)), "translate": tr((0, 0, 0), (0.25, 0, -32.5))}))
    r.anim("get_up", B(body={"scale": sc((0, 1.5, 0.35), (0.35, 1, 1)), "translate": tr((0, 0, -32.5), (0.35, 0, 0))}))
    r.anim("dead", B(body={"scale": sc((0, 1, 1), (0.6, 1.6, 0.12)), "translate": tr((0, 0, 0), (0.6, 0, -44))}))
    return r


def main():
    for rig in (hero(), slime()):
        out = os.path.join(OUT_DIR, rig.name)
        os.makedirs(out, exist_ok=True)
        img, atlas = rig.atlas()
        img.save(os.path.join(out, "%s.png" % rig.name))
        with open(os.path.join(out, "%s.atlas" % rig.name), "w", encoding="utf-8") as f:
            f.write(atlas)
        with open(os.path.join(out, "%s.spine-json" % rig.name), "w", encoding="utf-8") as f:
            f.write(json.dumps(rig.json(), indent=1, ensure_ascii=False) + "\n")
        print("%s: %d 块图(%dx%d 的图集), %d 根骨骼, %d 个动画 -> %s" % (rig.name, len(rig.pieces), img.size[0], img.size[1], len(rig.bones),
                                                              len(rig.anims), os.path.relpath(out, ROOT)))


if __name__ == "__main__":
    main()
