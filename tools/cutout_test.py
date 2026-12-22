#!/usr/bin/env python3
"""cutout.py 的测试: 全用这里画的合成图(白底上带抗锯齿边的图形), 不读生成的图、不调用出图。
核对: 背景怎么找(四边漫延的近白 / 被轮廓围着的白留着 / 影子跟背景走 / 远处的小杂点丢掉、大块留着) / 软边(深色底上没有浅边、
浅色底上和原图对得上) / 碰边检查(ok / CUT / EMPTY) / 已经有透明通道的 / 再抠一遍一样 / 向导(图生图的底图是透明图铺白的: 原来透明的
地方也抠掉, 原来的主体在的地方不动 / --pale-out: 主体旁边留下的近白也抠掉、原来的主体 3 像素以内的不动); 命令行: 默认写到哪儿、--into、--check、
--min-margin、--json、切了的图也照写、拒绝的时候什么都不写。要 Pillow。
用法: python3 tools/cutout_test.py [cutout.py 的路径]   (不给就是同目录的那一份; 临时文件放系统临时目录, 跑完删掉)"""
import json
import os
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
PASSED = []
WORK = ''
SCRIPT = ''

BLUE = (30, 90, 200)
WHITE = (255, 255, 255)


def check(name, ok):
    PASSED.append((name, bool(ok)))
    print('%s %s' % ('PASS' if ok else 'FAIL', name))


def path(*parts):
    return os.path.join(WORK, *parts)


def shape(canvas, draw, scale=4):
    """在放大 scale 倍的画布上画(抗锯齿的边就是这么来的), 再缩回 canvas 这么大。"""
    big = Image.new('RGB', (canvas[0] * scale, canvas[1] * scale), WHITE)
    draw(ImageDraw.Draw(big), scale)
    return big.resize(canvas, Image.LANCZOS)


def disc_picture(canvas=(200, 200), centre=(100, 100), radius=60, colour=BLUE):
    return shape(canvas, lambda pen, s: pen.ellipse(((centre[0] - radius) * s, (centre[1] - radius) * s,
                                                     (centre[0] + radius) * s, (centre[1] + radius) * s), fill=colour))


def over(cut, background):
    """抠好的图压在一种颜色上。"""
    return Image.alpha_composite(Image.new('RGBA', cut.size, background + (255,)), cut).convert('RGB')


def main():
    global WORK, SCRIPT
    if len(sys.argv) > 1 and not sys.argv[1].startswith('-'):
        SCRIPT = os.path.abspath(sys.argv[1])
    else:
        SCRIPT = os.path.join(HERE, 'cutout.py')
    sys.path.insert(0, os.path.dirname(SCRIPT))
    import cutout
    started = time.time()
    WORK = tempfile.mkdtemp(prefix='cutout_test_')
    os.mkdir(path('src'))

    # ---------------------------------------------------------------- 背景: 从四边漫延的近白
    disc = disc_picture()
    cut = cutout.figure(disc)
    check('白底中间一个圆: 抠出来的画布一样大, RGBA', cut.size == (200, 200) and cut.mode == 'RGBA')
    centre, corner = cut.getpixel((100, 100)), cut.getpixel((2, 2))
    check('中间还是原来的颜色、不透明; 角上全透明', centre == BLUE + (255,) and corner[3] == 0)
    margins = cutout.margins_of(cut)
    check('四边的余量都量得出来(半径 60 的圆在 200 的画布正中: 40 上下), 算 ok', all(abs(value - 40) <= 3 for value in margins)
          and cutout.verdict_of(margins, 8) == 'ok')
    ring = shape((200, 200), lambda pen, s: (pen.ellipse((40 * s, 40 * s, 160 * s, 160 * s), fill=(200, 30, 30)),
                 pen.ellipse((80 * s, 80 * s, 120 * s, 120 * s), fill=WHITE)))
    cut = cutout.figure(ring)
    check('被轮廓围在里面的白(红环当中的白)留着: 不透明的白', cut.getpixel((100, 100)) == WHITE + (255,)
          and cut.getpixel((100, 55))[:3] == (200, 30, 30) and cut.getpixel((100, 30))[3] == 0)
    shadow = shape((200, 200), lambda pen, s: (pen.ellipse((40 * s, 150 * s, 160 * s, 190 * s), fill=(243, 243, 243)),
                                               pen.ellipse((40 * s, 40 * s, 160 * s, 160 * s), fill=BLUE)))
    cut = cutout.figure(shadow)
    check('脚下的浅影(近白, 连着画布的边)跟着背景走: 影子里全透明, 人物还在', cut.getpixel((100, 170))[3] == 0
          and cut.getpixel((100, 100))[3] == 255)
    specks = shape((200, 200), lambda pen, s: (pen.rectangle((10 * s, 10 * s, 15 * s, 15 * s), fill=(40, 40, 40)),
                                               pen.rectangle((150 * s, 150 * s, 190 * s, 190 * s), fill=(40, 160, 40)),
                                               pen.ellipse((60 * s, 20 * s, 140 * s, 100 * s), fill=BLUE)))
    cut = cutout.figure(specks)
    check('远处的小杂点丢掉(6 x 6 的深色点没了), 远处的大块留着(40 x 40 的绿块还在)', cut.getpixel((12, 12))[3] == 0
          and cut.getpixel((170, 170))[:3] == (40, 160, 40) and cut.getpixel((170, 170))[3] == 255)

    # ---------------------------------------------------------------- 软边
    cut = cutout.figure(disc)
    dark, light = over(cut, (0, 0, 0)), over(cut, WHITE)
    core = shape((200, 200), lambda pen, s: pen.ellipse((50 * s, 50 * s, 150 * s, 150 * s), fill=(0, 0, 0)))   # 半径 50 以内是实心的
    edge = shape((200, 200), lambda pen, s: (pen.ellipse((40 * s, 40 * s, 160 * s, 160 * s), fill=WHITE),
                                             pen.ellipse((50 * s, 50 * s, 150 * s, 150 * s), fill=(0, 0, 0)),))  # 半径 50 ~ 60: 边
    halo = max(min(dark.getpixel((x, y))) for y in range(200) for x in range(200) if edge.getpixel((x, y)) == WHITE)
    check('深色底上没有浅边: 半径 50 ~ 60 那一圈里压在黑色上最亮的像素不超过 40(混进去的白扣出来了)',
          halo <= 40)
    difference = ImageChops.difference(light, disc).convert('L')
    worst_core = max(difference.getpixel((x, y)) for y in range(200) for x in range(200) if core.getpixel((x, y)) == (0, 0, 0))
    worst_all = max(difference.tobytes())
    check('压回白底上和原图对得上: 半径 50 以内一个像素都不差, 连斜边上抗锯齿的像素都留着(整张最多差 30 以内)',
          worst_core == 0 and worst_all <= 30)
    check('边上的像素是半透明的(从 255 渐到 0, 中间有不上不下的值)', 0 < cut.getpixel((100, 159))[3] < 255
          and cut.getpixel((100, 100))[3] == 255 and cut.getpixel((100, 165))[3] == 0)
    check('再抠一遍出来的一模一样', cut.tobytes() == cutout.figure(disc).tobytes())

    # ---------------------------------------------------------------- 碰边检查: ok / CUT / EMPTY
    touching = disc_picture(centre=(185, 100))
    margins = cutout.margins_of(cutout.figure(touching))
    check('圆伸到了画布的右边(离边不到 8 px): CUT', margins[2] < 8 and cutout.verdict_of(margins, 8) == 'CUT')
    check('--min-margin 50: 余量 40 的那张也算 CUT; 默认的 8 是 ok', cutout.verdict_of((40, 40, 40, 40), 50) == 'CUT'
          and cutout.verdict_of((40, 40, 40, 40), 8) == 'ok')
    check('整张都是白的: EMPTY', cutout.verdict_of(cutout.margins_of(cutout.figure(Image.new('RGB', (64, 64), WHITE))), 8) == 'EMPTY')
    framed = shape((100, 100), lambda pen, s: pen.rectangle((0, 0, 100 * s - 1, 100 * s - 1), outline=(200, 30, 30), width=4 * s))
    check('画框(四边都是线): 主体贴着四条边, CUT', cutout.verdict_of(cutout.margins_of(cutout.figure(framed)), 8) == 'CUT')
    rgba = disc.copy().convert('RGBA')
    rgba.putalpha(rgba.getchannel('R').point(lambda v: 255 if v else 0))
    check('已经有透明通道的图先垫在白上再抠: 和不透明的那一张抠出来一样', cutout.figure(cutout.flatten(rgba)).tobytes() == cut.tobytes())

    # ---------------------------------------------------------------- 向导(--guide): 图生图的底图是透明图铺白的
    old_ring = shape((200, 200), lambda pen, s: (pen.ellipse((40 * s, 40 * s, 160 * s, 160 * s), fill=WHITE),
                                                 pen.ellipse((80 * s, 80 * s, 120 * s, 120 * s), fill=(0, 0, 0))))
    guide = Image.new('RGBA', (200, 200), (200, 30, 30, 0))
    guide.putalpha(old_ring.getchannel('R'))                     # 原来的图: 外径 60、内径 40 的环, 当中是透明的
    thick = shape((200, 200), lambda pen, s: (pen.ellipse((40 * s, 40 * s, 160 * s, 160 * s), fill=(200, 30, 30)),
                                              pen.ellipse((75 * s, 75 * s, 125 * s, 125 * s), fill=WHITE),
                                              (pen.ellipse((94 * s, 144 * s, 106 * s, 156 * s), fill=WHITE))))  # 重画: 环变厚了(内径 25), 身上多一块白
    check('重画的环变厚了, 当中的洞比原来小: 不给向导, 洞里的白当主体留着(够不着画布的边)', cutout.figure(thick).getpixel((100, 100)) == WHITE + (255,))
    cut = cutout.figure(thick, guide)
    check('给了向导: 洞在原来的图上是透明的, 抠掉了; 环身上的白块(原来的主体在的地方)留着, 环还是不透明的红',
          cut.getpixel((100, 100))[3] == 0 and cut.getpixel((100, 150)) == WHITE + (255,) and cut.getpixel((100, 52)) == (200, 30, 30, 255))
    big = guide.resize((400, 400), Image.BILINEAR)
    check('向导和图不一样大: 它的透明通道缩过去对上, 抠出来的一样', cutout.figure(thick, big).tobytes() == cut.tobytes())
    check('原来的那张图(环当中的洞本来就是透明的)配自己的向导: 洞抠掉了, 不配的时候留着',
          cutout.figure(cutout.flatten(guide), guide).getpixel((100, 100))[3] == 0
          and cutout.figure(cutout.flatten(guide)).getpixel((100, 100))[3] == 255)

    # ---------------------------------------------------------------- --pale-out: 主体旁边留下的近白也抠掉
    # 原来的图: 左右两条竖着的胳膊(x 84 ~ 91 / 109 ~ 116, y 40 ~ 160), 当中空 17 像素; 重画: 胳膊照旧, 上头 / 下头各多一道横梁, 当中的白被围住了
    def arms(pen, s, bars):
        pen.rectangle((84 * s, 40 * s, 91 * s, 160 * s), fill=BLUE)
        pen.rectangle((109 * s, 40 * s, 116 * s, 160 * s), fill=BLUE)
        if bars:
            pen.rectangle((84 * s, 40 * s, 116 * s, 46 * s), fill=BLUE)
            pen.rectangle((84 * s, 154 * s, 116 * s, 160 * s), fill=BLUE)
    old = shape((200, 200), lambda pen, s: arms(pen, s, False))
    shut = shape((200, 200), lambda pen, s: arms(pen, s, True))
    guide = old.convert('RGBA')
    guide.putalpha(old.getchannel('R').point(lambda v: 255 if v < 128 else 0))
    check('不给 --pale-out: 当中的白离原来的主体都不到 8 像素, 又被横梁围住了(够不着画布的边), 留成不透明的白; 两臂是不透明的蓝',
          cutout.figure(shut, guide).getpixel((96, 100)) == WHITE + (255,) and cutout.figure(shut, guide).getpixel((87, 100)) == BLUE + (255,))
    gone = cutout.figure(shut, guide, True)
    check('--pale-out: 当中被围住的白原来不是主体, 全抠掉了(两臂之间上 / 中 / 下); 两臂还是不透明的蓝',
          all(gone.getpixel(at)[3] <= 8 for at in ((96, 100), (100, 100), (105, 120), (93, 60), (107, 140)))
          and gone.getpixel((87, 100)) == BLUE + (255,) and gone.getpixel((112, 100)) == BLUE + (255,))
    check('--pale-out 抠完两臂还是整的: 四边的余量和不给的时候一样, 算 ok', cutout.margins_of(gone) == cutout.margins_of(cutout.figure(shut, guide))
          and cutout.verdict_of(cutout.margins_of(gone), 8) == 'ok')
    check('不给 --pale-out 的时候一个像素都不变', cutout.figure(shut, guide).tobytes() == cutout.figure(shut, guide, False).tobytes())
    ring_white = shape((200, 200), lambda pen, s: (pen.ellipse((40 * s, 40 * s, 160 * s, 160 * s), fill=(200, 30, 30)),
                                                   pen.ellipse((50 * s, 50 * s, 150 * s, 150 * s), fill=WHITE)))
    check('--pale-out 不给向导: 被轮廓围在当中的白(衣服本来就是白的)留着, 近白够不着它; 外面的照旧透明',
          cutout.figure(ring_white, None, True).getpixel((100, 100)) == WHITE + (255,) and cutout.figure(ring_white, None, True).getpixel((100, 30))[3] == 0)
    turned = shape((200, 200), lambda pen, s: (pen.ellipse((40 * s, 40 * s, 160 * s, 160 * s), fill=(200, 30, 30)),
                                               pen.ellipse((56 * s, 56 * s, 144 * s, 144 * s), fill=WHITE)))   # 重画: 红盘当中变成了白的
    disc_old = Image.new('RGBA', (200, 200), (200, 30, 30, 0))
    disc_old.putalpha(disc.getchannel('R').point(lambda v: 255 if v < 128 else 0))           # 原来的图: 实心的蓝盘
    check('--pale-out 带向导: 原来是实心的地方重画成了白, 留着(原来的主体在的地方不动)',
          cutout.figure(turned, disc_old, True).getpixel((100, 100)) == WHITE + (255,))
    # 原来的图四周有一圈淡淡的光晕(透明度 60): 不算主体, 挡不住近白
    haloed = disc_picture(colour=(200, 30, 30))
    halo_old = Image.new('RGBA', (200, 200), (200, 30, 30, 0))
    halo_old.putalpha(shape((200, 200), lambda pen, s: (pen.ellipse((50 * s, 50 * s, 150 * s, 150 * s), fill=(60, 60, 60)),
                                                        pen.ellipse((90 * s, 90 * s, 110 * s, 110 * s), fill=WHITE))).getchannel('R'))
    shut_halo = shape((200, 200), lambda pen, s: (pen.ellipse((94 * s, 94 * s, 106 * s, 106 * s), fill=(200, 30, 30)),
                                                  pen.ellipse((46 * s, 46 * s, 154 * s, 154 * s), outline=(200, 30, 30), width=4 * s)))
    check('原来的主体外头有一圈淡淡的光晕(透明度 60), 新画把光晕那一圈用红线围住了: 不给 --pale-out 当中的白留着(光晕算原来的主体)',
          cutout.figure(shut_halo, halo_old).getpixel((100, 70)) == WHITE + (255,))
    check('--pale-out: 光晕不算主体, 围住的白抠掉了; 当中的方块和那圈红线还在',
          cutout.figure(shut_halo, halo_old, True).getpixel((100, 70))[3] == 0 and cutout.figure(shut_halo, halo_old, True).getpixel((100, 100))[3] == 255
          and all(abs(a - b) <= 4 for a, b in zip(cutout.figure(shut_halo, halo_old, True).getpixel((100, 48))[:3], (200, 30, 30))))
    streak = shape((200, 200), lambda pen, s: (pen.ellipse((60 * s, 20 * s, 140 * s, 100 * s), fill=BLUE),
                                               pen.polygon(((100 * s, 90 * s), (112 * s, 90 * s), (150 * s, 200 * s), (120 * s, 200 * s)),
                                                           fill=(215, 215, 215))))
    check('--pale-out 不给向导: 白底上带一点灰的丝(215, 不到 WHITE 的 225)连着画布的边——不给它留着, 给了抠掉, 蓝圆还在',
          cutout.figure(streak).getpixel((124, 160))[3] == 255 and cutout.figure(streak, None, True).getpixel((124, 160))[3] == 0
          and cutout.figure(streak, None, True).getpixel((100, 60))[:3] == BLUE)

    # ---------------------------------------------------------------- 命令行
    disc.save(path('src', 'disc.png'))
    touching.save(path('src', 'touching.png'))
    Image.new('RGB', (64, 64), WHITE).save(path('src', 'blank.png'))
    disc.save(path('src', 'again.png'))
    r = subprocess.run([sys.executable, SCRIPT, path('src', 'disc.png')], capture_output=True, text=True)
    check('不给 --into: 在原图旁边写 disc.cut.png, 退出码 0, 说四边的余量和 ok',
          r.returncode == 0 and os.path.isfile(path('src', 'disc.cut.png')) and 'margins left' in r.stdout and r.stdout.rstrip().endswith('ok')
          and Image.open(path('src', 'disc.cut.png')).mode == 'RGBA')
    r = subprocess.run([sys.executable, SCRIPT, path('src', 'disc.png'), path('src', 'touching.png'), '--into', path('out')], capture_output=True, text=True)
    check('--into 文件夹: 按原来的名字写进那里面(两张都写了), 有一张 CUT 退出码就是 1, 那张也照写',
          r.returncode == 1 and os.path.isfile(path('out', 'disc.png')) and os.path.isfile(path('out', 'touching.png'))
          and r.stdout.count('  ok') == 1 and 'CUT' in r.stdout)
    os.makedirs(path('again_dir'))
    shutil.copy(path('src', 'disc.png'), path('again_dir', 'disc.png'))
    r = subprocess.run([sys.executable, SCRIPT, path('src', 'disc.png'), path('again_dir', 'disc.png'), '--into', path('out_twice')],
                       capture_output=True, text=True)
    check('--into: 两张图同一个名字(在不同的文件夹里): 拒绝, 退出码 2, 什么都不写(以前后一张把前一张的盖掉)',
          r.returncode == 2 and 'called the same (disc.png)' in r.stderr and not os.path.exists(path('out_twice')))
    Image.new('RGB', (60, 60), (200, 30, 30)).save(path('src', 'photo.jpg'))
    r = subprocess.run([sys.executable, SCRIPT, path('src', 'photo.jpg'), '--into', path('out_jpg')], capture_output=True, text=True)
    check('--into: 图是 jpg(抠出来的带透明通道, 写不回它自己的名字): 拒绝, 退出码 2, 没有 traceback',
          r.returncode == 2 and 'cannot be written as photo.jpg' in r.stderr and 'Traceback' not in r.stderr and not os.path.exists(path('out_jpg')))
    r = subprocess.run([sys.executable, SCRIPT, path('src', 'again.png'), path('src', 'blank.png'), '--check', '--json', path('check.json')],
                       capture_output=True, text=True)
    report = json.load(open(path('check.json'), encoding='utf-8'))
    check('--check: 只说不写(没有 .cut.png), --json 把说的记下来(余量 / ok / EMPTY); EMPTY 也算不完整, 退出码 1',
          r.returncode == 1 and not os.path.exists(path('src', 'again.cut.png')) and 'EMPTY' in r.stdout
          and report[0]['margins'] == list(cutout.margins_of(cut)) and report[0]['verdict'] == 'ok' and report[1]['verdict'] == 'EMPTY'
          and 'written' not in report[0])
    r = subprocess.run([sys.executable, SCRIPT, path('src', 'disc.png'), '--check', '--min-margin', '50'], capture_output=True, text=True)
    check('--min-margin 50: 余量 40 的那张说 CUT, 退出码 1', r.returncode == 1 and 'CUT' in r.stdout)
    r = subprocess.run([sys.executable, SCRIPT, path('src', 'again.png'), '--json', path('again.png')], capture_output=True, text=True)
    check('--json 写成了图片的名字: 拒绝, 退出码 2, 什么都不写', r.returncode == 2 and not os.path.exists(path('src', 'again.cut.png'))
          and 'refused' in r.stderr)
    r = subprocess.run([sys.executable, SCRIPT, path('src', 'nope.png')], capture_output=True, text=True)
    check('图不在: 拒绝, 退出码 2', r.returncode == 2 and 'refused' in r.stderr)
    open(path('src', 'junk.png'), 'wb').write(b'not a picture at all')
    r = subprocess.run([sys.executable, SCRIPT, path('src', 'junk.png'), '--into', path('out2')], capture_output=True, text=True)
    check('文件不是图: 拒绝, 退出码 2, 那个文件夹都没建', r.returncode == 2 and 'refused' in r.stderr and not os.path.exists(path('out2')))

    thick.save(path('src', 'thick.png'))
    guide.save(path('src', 'guide.png'))
    thick.resize((100, 100), Image.LANCZOS).save(path('src', 'small.png'))
    r = subprocess.run([sys.executable, SCRIPT, path('src', 'thick.png'), path('src', 'small.png'), '--into', path('out3'),
                        '--guide', 'thick.png=' + path('src', 'guide.png'), '--json', path('guide.json')], capture_output=True, text=True)
    report = json.load(open(path('guide.json'), encoding='utf-8'))
    check('--guide 图=向导: 那一张的洞抠掉了, 别的图照旧; 报告里记下它用的向导, 没用的不记',
          r.returncode == 0 and Image.open(path('out3', 'thick.png')).getpixel((50, 50))[3] == 0
          and report[0]['guide'] == path('src', 'guide.png') and 'guide' not in report[1])
    r = subprocess.run([sys.executable, SCRIPT, path('src', 'thick.png'), '--into', path('out4'), '--guide', 'nope.png=' + path('src', 'guide.png')],
                       capture_output=True, text=True)
    check('--guide 点的图不在参数里: 拒绝, 退出码 2, 什么都不写', r.returncode == 2 and 'refused' in r.stderr and not os.path.exists(path('out4')))
    shut.save(path('src', 'shut.png'))
    guide.save(path('src', 'arms_guide.png'))
    r = subprocess.run([sys.executable, SCRIPT, path('src', 'shut.png'), '--into', path('out5'), '--guide',
                        'shut.png=' + path('src', 'arms_guide.png'), '--pale-out', '--json', path('pale.json')], capture_output=True, text=True)
    report = json.load(open(path('pale.json'), encoding='utf-8'))
    earlier = json.load(open(path('guide.json'), encoding='utf-8'))[0]
    check('--pale-out 命令行: 围住的白抠掉了(写出来的图那儿透明), 报告里记下 pale out; 不给这个开关的那一份报告里不记',
          r.returncode == 0 and Image.open(path('out5', 'shut.png')).getpixel((96, 100))[3] == 0
          and report[0].get('pale out') is True and 'pale out' not in earlier)

    shutil.rmtree(WORK)
    bad = [n for n, ok in PASSED if not ok]
    print('\n=== %d checks, %d failures === (%d 秒)' % (len(PASSED), len(bad), round(time.time() - started)))
    sys.exit(1 if bad else 0)


if __name__ == '__main__':
    main()
