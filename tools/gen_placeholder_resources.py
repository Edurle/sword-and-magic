#!/usr/bin/env python3
"""生成资源接入用的占位资源(任务 44): 背景图、摆设 / 障碍 / 可破坏物 / 特效的图和序列帧、掉落图、UI 的图、
一套位图字体, 以及音频(BGM / 音效 / 配音)。data/*.json 里验证资源接入用的条目指向这里生成的文件。

和 gen_item_icons.py 一样只是临时资源, 不打磨: 以后整体换成自己的, 只改配置里的路径。
用法: python3 tools/gen_placeholder_resources.py        (BGM 转成 ogg 要装了 ffmpeg; 没有就留成 wav, 认 .wav / .ogg 都行)
"""
import math
import os
import shutil
import struct
import subprocess
import sys
import tempfile
import wave

from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, ".."))
ASSETS = os.path.join(ROOT, "assets")

# 一屏 1280 x 720: 地面前沿在 y = 592; 纵深 256 的地牢房间里后墙到 336、地面到 592、前立面到底
WALL_BOTTOM = 336
GROUND_BOTTOM = 592
WIDTH, HEIGHT = 1280, 720


def save(img, rel):
    path = os.path.join(ASSETS, rel)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    img.save(path)
    print("  ", rel, img.size)


def background(rel, wall, stripe, ground, front, emblem=None):
    """一张背景: 后墙(竖条纹)+ 地面 + 前立面。条纹按 64 像素一根、两头对齐, 横着拼起来接得上"""
    img = Image.new("RGBA", (WIDTH, HEIGHT), wall)
    d = ImageDraw.Draw(img)
    for x in range(0, WIDTH, 64):
        d.rectangle([x, 0, x + 8, WALL_BOTTOM], fill=stripe)
    d.rectangle([0, WALL_BOTTOM, WIDTH, GROUND_BOTTOM], fill=ground)
    for row in range(0, 4):
        for col in range(16):
            x, y = col * 80 + (40 if row % 2 else 0), WALL_BOTTOM + 36 + row * 60
            d.rectangle([x, y, x + 28, y + 10], fill=stripe)
    if emblem is not None:
        d.ellipse([WIDTH // 2 - 110, WALL_BOTTOM // 2 - 110, WIDTH // 2 + 110, WALL_BOTTOM // 2 + 110], fill=emblem)
    d.rectangle([0, GROUND_BOTTOM, WIDTH, HEIGHT], fill=front)
    save(img, rel)


def box(rel, w, h, body, edge, extras=None):
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rectangle([1, 1, w - 2, h - 1], fill=body, outline=edge)
    if extras:
        extras(d)
    save(img, rel)


def sheet(rel, frame_w, frame_h, paint):
    """序列帧: 横着排的一行, paint(第几帧, 画笔, 这一帧左上的 x) 负责每一帧; 帧数记在 paint.frames 上(见 frames)"""
    img = Image.new("RGBA", (frame_w * paint.frames, frame_h), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    for i in range(paint.frames):
        paint(i, d, i * frame_w)
    save(img, rel)


def frames(n):
    def deco(fn):
        fn.frames = n
        return fn
    return deco


def font_files():
    """一套位图字体(BMFont 的文本格式 + 一张图): ASCII 32 ~ 126, 每个字 16 x 20 的格"""
    cell_w, cell_h, cols = 16, 20, 16
    rows = math.ceil(95 / cols)
    img = Image.new("RGBA", (cell_w * cols, cell_h * rows), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    f = ImageFont.load_default()
    lines = [
        'info face="Placeholder" size=16 bold=0 italic=0 charset="" unicode=1 stretchH=100 smooth=0 aa=0 padding=0,0,0,0 spacing=1,1',
        f"common lineHeight={cell_h} base=15 scaleW={img.width} scaleH={img.height} pages=1 packed=0 alphaChnl=0 redChnl=4 greenChnl=4 blueChnl=4",
        'page id=0 file="placeholder_0.png"',
        "chars count=95",
    ]
    for i in range(95):
        ch = 32 + i
        x, y = (i % cols) * cell_w, (i // cols) * cell_h
        if ch != 32:
            d.text((x + 2, y + 2), chr(ch), fill=(255, 246, 200, 255), font=f)
        lines.append(
            f"char id={ch} x={x} y={y} width={cell_w} height={cell_h} xoffset=0 yoffset=0 xadvance={cell_w - 2} page=0 chnl=15"
        )
    save(img, "fonts/placeholder_0.png")
    path = os.path.join(ASSETS, "fonts", "placeholder.fnt")
    with open(path, "w", encoding="utf-8") as fp:
        fp.write("\n".join(lines) + "\n")
    print("   fonts/placeholder.fnt")


# ---------------------------------------------------------------- 音频
RATE = 22050


def tone(rel, seconds, notes, volume=0.25, decay=True, to_ogg=False):
    """一段简单的和弦 / 音: notes 是一串频率(同时响), decay = 声音往下衰"""
    n = int(RATE * seconds)
    samples = []
    for i in range(n):
        t = i / RATE
        k = (1.0 - t / seconds) if decay else 1.0
        v = sum(math.sin(2.0 * math.pi * hz * t) for hz in notes) / max(len(notes), 1)
        # 首尾各 5 毫秒淡入淡出, 循环放的时候不爆音
        edge = min(1.0, t / 0.005, (seconds - t) / 0.005)
        samples.append(int(32767 * volume * k * edge * v))
    path = os.path.join(ASSETS, rel)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    wav_path = path if not to_ogg else path[:-4] + ".wav"
    with wave.open(wav_path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(struct.pack("<%dh" % n, *samples))
    if to_ogg:
        try:
            subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", wav_path, "-c:a", "libvorbis", "-q:a", "2", path], check=True)
        except FileNotFoundError:
            sys.exit("找不到 ffmpeg: 转 ogg 要它(这一段的 wav 留在 %s)" % wav_path)
        except subprocess.CalledProcessError as error:
            sys.exit("ffmpeg 转 %s 没成(退出码 %s): 看上面它说的话; 这一段的 wav 留在 %s" % (rel, error.returncode, wav_path))
        os.remove(wav_path)
    print("  ", rel, f"{seconds:.2f}s")


def images():
    print("图片")
    background("backgrounds/marsh_hall.png", (36, 52, 48, 255), (30, 43, 40, 255), (77, 90, 60, 255), (20, 26, 18, 255))
    background("backgrounds/marsh_boss.png", (58, 38, 66, 255), (48, 30, 56, 255), (86, 66, 92, 255), (24, 16, 28, 255),
               emblem=(150, 110, 190, 255))
    background("backgrounds/town_test.png", (226, 210, 170, 255), (205, 186, 146, 255), (178, 160, 128, 255), (70, 56, 44, 255))

    # 摆设: 木牌(立在脚底上)
    box("props/signboard.png", 44, 52, (150, 104, 62, 255), (96, 66, 40, 255),
        lambda d: (d.rectangle([20, 30, 24, 51], fill=(96, 66, 40, 255)), d.rectangle([6, 8, 38, 14], fill=(240, 222, 150, 255))))
    # 障碍: 断柱(下面 72 x 40 是占地, 往上 92 是身量)
    box("obstacles/ruin_pillar.png", 72, 132, (150, 156, 170, 255), (70, 74, 88, 255),
        lambda d: (d.polygon([(6, 20), (36, 4), (66, 18), (66, 131), (6, 131)], fill=(112, 118, 134, 255)),
                   [d.line([x, 30, x, 128], fill=(70, 74, 88, 255), width=2) for x in (22, 38, 54)]))

    # 可破坏物: 补给箱(一帧 34 x 42)
    def crate(d, x, lid=(196, 150, 88, 255), split=0):
        d.rectangle([x + 3 + split, 8, x + 30 - split, 41], fill=(130, 90, 52, 255), outline=(70, 48, 28, 255))
        d.rectangle([x + 3 + split, 8, x + 30 - split, 16], fill=lid, outline=(70, 48, 28, 255))
        d.line([x + 6, 20, x + 27, 38], fill=(96, 66, 40, 255), width=2)
    sheet("breakables/supply_crate.png", 34, 42, frames(2)(lambda i, d, x: crate(d, x, lid=(214, 172, 104, 255) if i else (196, 150, 88, 255))))
    img = Image.new("RGBA", (34, 42), (0, 0, 0, 0))
    crate(ImageDraw.Draw(img), 0)
    ImageDraw.Draw(img).line([12, 10, 18, 24, 10, 40], fill=(30, 20, 12, 255), width=2)
    save(img, "breakables/supply_crate_hit.png")
    sheet("breakables/supply_crate_break.png", 34, 42, frames(4)(lambda i, d, x: crate(d, x, split=i * 4)))

    # 特效: 火花(6 帧)+ 光晕
    def spark(i, d, x):
        r = 6 + i * 3
        col = (255, 236 - i * 18, 150 - i * 20, 255 - i * 40)
        d.ellipse([x + 24 - r, 24 - r, x + 24 + r, 24 + r], outline=col, width=3)
        for a in range(0, 360, 60):
            d.line([x + 24 + math.cos(math.radians(a)) * (r - 3), 24 + math.sin(math.radians(a)) * (r - 3),
                    x + 24 + math.cos(math.radians(a)) * (r + 4), 24 + math.sin(math.radians(a)) * (r + 4)], fill=col, width=2)
    sheet("fx/spark.png", 48, 48, frames(6)(spark))
    img = Image.new("RGBA", (48, 48), (0, 0, 0, 0))
    px = img.load()
    for y in range(48):
        for x in range(48):
            k = max(0.0, 1.0 - math.hypot(x - 23.5, y - 23.5) / 24.0)
            px[x, y] = (255, 250, 220, int(255 * k * k))
    save(img, "fx/glow.png")

    # 掉落图: 一把大剑(比图标大, 中间裁一块缩出图标)
    img = Image.new("RGBA", (96, 64), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.polygon([(12, 52), (60, 8), (70, 16), (22, 60)], fill=(236, 120, 60, 255), outline=(120, 48, 20, 255))
    d.line([18, 56, 84, 56], fill=(110, 80, 50, 255), width=5)
    save(img, "drops/ember_blade.png")
    # 金币堆(地上的): 底下一排两枚、上面一枚
    img = Image.new("RGBA", (28, 18), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    for cx, cy in ((8, 13), (20, 13), (14, 8)):
        d.ellipse([cx - 8, cy - 4, cx + 8, cy + 4], fill=(138, 106, 28, 255))
        d.ellipse([cx - 7, cy - 4, cx + 7, cy + 2], fill=(255, 217, 106, 255))
    save(img, "drops/gold.png")

    # 陷阱: 地刺的三个状态横着排(72 x 40 一格: 待机 / 要弹了 / 弹着), 板子在格子底下、尖刺往上长
    def spikes(i, d, x):
        d.rectangle([x + 2, 26, x + 69, 39], fill=(43, 47, 59, 255), outline=(89, 96, 115, 255))
        for k in range(4):
            sx = x + 10 + k * 16
            d.rectangle([sx, 31, sx + 7, 35], fill=(20, 22, 29, 255))
            if i == 1:
                d.rectangle([sx - 2, 29, sx + 9, 37], outline=(255, 158, 51, 255))
            if i == 2:
                d.polygon([(sx - 1, 33), (sx + 8, 33), (sx + 3.5, 4)], fill=(204, 209, 224, 255), outline=(120, 126, 140, 255))
    spikes.frames = 3
    sheet("traps/spikes.png", 72, 40, spikes)

    # UI: 九宫格的面板 / 按钮 / 格子, 状态条的填充, 指针, 世界地图底图, 选人界面的背景和立绘
    box("ui/skin/panel.png", 24, 24, (24, 28, 44, 255), (200, 160, 60, 255), lambda d: d.rectangle([5, 5, 18, 18], outline=(120, 96, 40, 255)))
    box("ui/skin/button.png", 24, 24, (58, 72, 110, 255), (214, 224, 246, 255))
    box("ui/skin/slot.png", 48, 48, (36, 32, 50, 255), (150, 112, 200, 255))
    for name, top, body in (("hp_fill", (255, 120, 110), (214, 48, 58)), ("mp_fill", (150, 200, 255), (62, 142, 247)),
                            ("exp_fill", (255, 241, 184), (255, 217, 106))):
        img = Image.new("RGBA", (4, 14))
        px = img.load()
        for y in range(14):
            c = top if y < 3 else body
            for x in range(4):
                px[x, y] = c + (255,)
        save(img, f"ui/skin/{name}.png")
    img = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.polygon([(2, 1), (2, 13), (6, 9), (9, 15), (11, 14), (8, 8), (13, 8)], fill=(255, 240, 180, 255), outline=(30, 20, 10, 255))
    save(img, "ui/skin/cursor.png")
    # 世界地图的底图(探针用: 真的配置里没写): 只画海面。陆地 / 路 / 名字是游戏画在它上面的, 大陆在哪儿由 world.json 定, 图里不画陆地
    img = Image.new("RGBA", (560, 360), (40, 78, 120, 255))
    d = ImageDraw.Draw(img)
    for row in range(6):
        for col in range(7):
            x = 16 + col * 80 + (40 if row % 2 else 0)
            y = 20 + row * 60
            d.arc([x, y, x + 44, y + 18], 180, 360, fill=(96, 150, 190, 255), width=3)
    save(img, "ui/world_map_test.png")
    img = Image.new("RGBA", (WIDTH, HEIGHT))
    px = img.load()
    for y in range(HEIGHT):
        for x in range(WIDTH):
            k = y / HEIGHT
            px[x, y] = (int(26 + 30 * k), int(30 + 22 * k), int(60 + 40 * k), 255)
    save(img, "ui/title_bg.png")
    for name, robe in (("swordsman", (170, 60, 60)), ("archer", (70, 140, 90)), ("steamwright", (184, 118, 60)), ("sorceress", (150, 96, 200)),
                       ("warrioress", (225, 70, 120))):
        img = Image.new("RGBA", (96, 120), (0, 0, 0, 0))
        d = ImageDraw.Draw(img)
        d.rectangle([26, 50, 70, 119], fill=robe + (255,))
        d.ellipse([34, 12, 62, 44], fill=(240, 207, 174, 255))
        save(img, f"ui/portrait_{name}.png")
    font_files()


def audio():
    print("音频")
    ogg = shutil.which("ffmpeg") is not None
    A, C, E, G, D, F, HIGH = 220.0, 261.6, 329.6, 392.0, 293.7, 349.2, 440.0
    tone("audio/bgm/title.ogg" if ogg else "audio/bgm/title.wav", 2.4, [C, E, G], 0.12, decay=False, to_ogg=ogg)
    tone("audio/bgm/town.ogg" if ogg else "audio/bgm/town.wav", 2.4, [D, F, A], 0.12, decay=False, to_ogg=ogg)
    tone("audio/bgm/dungeon.ogg" if ogg else "audio/bgm/dungeon.wav", 2.4, [A / 2, C, E], 0.12, decay=False, to_ogg=ogg)
    for name, seconds, notes, vol in (
        ("hit", 0.12, [180.0, 240.0], 0.35), ("crit", 0.18, [240.0, 360.0, 480.0], 0.35), ("hurt", 0.16, [140.0], 0.35),
        ("swing", 0.09, [600.0], 0.2), ("click", 0.05, [880.0], 0.3), ("coin", 0.1, [1046.0, 1318.0], 0.3),
        ("level_up", 0.5, [C, E, G, HIGH], 0.3), ("jump", 0.08, [500.0], 0.2), ("break", 0.2, [90.0, 130.0], 0.35),
        ("spike", 0.12, [320.0, 210.0], 0.35), ("fail", 0.2, [200.0, 190.0], 0.3), ("potion", 0.15, [700.0, 900.0], 0.25),
        ("door", 0.25, [110.0, 160.0], 0.3), ("die", 0.4, [220.0, 165.0], 0.3),
    ):
        tone(f"audio/sfx/{name}.wav", seconds, notes, vol)
    for locale, base in (("en", 330.0), ("zh_CN", 392.0)):
        tone(f"voice/{locale}/level_up.wav", 0.4, [base, base * 1.25, base * 1.5], 0.3)
        tone(f"voice/{locale}/cast.wav", 0.3, [base * 1.5, base], 0.3)


if __name__ == "__main__":
    sys.dont_write_bytecode = True   # 不在 tools/ 里留 __pycache__
    os.makedirs(ASSETS, exist_ok=True)
    images()
    audio()
