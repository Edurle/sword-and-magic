#!/usr/bin/env python3
"""fit_sprite.py 的测试: 用这里画的图核对裁到内容、只缩不放、底边 / 居中两种摆法、cover 的裁法、缩过之后边缘不发黑、
透明像素洇色, 和几种写错都是一句干净的报错。不调用任何生图模型。要 Pillow。
用法: python3 tools/fit_sprite_test.py [fit_sprite.py 的路径]   (不给就是同目录的那一份; 临时文件放系统临时目录, 跑完删掉)"""
import os
import shutil
import subprocess
import sys
import tempfile
import time

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
PASSED = []
WORK = ''
COUNT = [0]


def check(name, ok):
    PASSED.append((name, bool(ok)))
    print('%s %s' % ('PASS' if ok else 'FAIL', name))


def run(*args):
    return subprocess.run([sys.executable, SCRIPT, *args], capture_output=True, text=True)


def path(name):
    return os.path.join(WORK, name)


def refused(result, needle):
    return result.returncode == 2 and needle in result.stderr and 'Traceback' not in result.stderr


def sprite(w, h, block, colour=(220, 30, 40, 255), haze=None):
    """透明底的图, 中间一块不透明的 block=(x0, y0, x1, y1); haze=(x, y) 处放一个 alpha 4 的像素(比阈值淡)"""
    im = Image.new('RGBA', (w, h), (0, 0, 0, 0))
    im.paste(colour, block)
    if haze:
        im.putpixel(haze, (255, 255, 255, 4))
    return im


def box_of(name, threshold=0):
    """落盘的图里 alpha > threshold 的那块的边框"""
    return Image.open(path(name)).convert('RGBA').getchannel('A').point(lambda v: 255 if v > threshold else 0).getbbox()


def out(name):
    return Image.open(path(name)).convert('RGBA')


def main():
    global SCRIPT, WORK
    SCRIPT = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, 'fit_sprite.py')
    started = time.time()
    WORK = tempfile.mkdtemp(prefix='fit_sprite_test_')

    # ---------------------------------------------------------------- 裁到内容 + 只缩不放 + 底边 / 居中
    sprite(400, 300, (120, 40, 320, 140)).save(path('off_centre.png'))          # 内容 200 x 100, 不在正中
    r = run(path('off_centre.png'), path('a.png'), '--box', '100x100')
    check('裁到内容、缩进框里、底边贴着画布下沿左右居中: 100 x 100, 内容占 (0, 50, 100, 100)',
          r.returncode == 0 and out('a.png').size == (100, 100) and box_of('a.png') == (0, 50, 100, 100)
          and '(120, 40, 320, 140)' in r.stdout and 'scale 0.5000' in r.stdout)
    check('缩过之后还是原来的颜色', out('a.png').getpixel((50, 75))[:3] == (220, 30, 40) and out('a.png').getpixel((50, 75))[3] == 255)
    r = run(path('off_centre.png'), path('b.png'), '--box', '100x100', '--anchor', 'center')
    check('居中: 内容占 (0, 25, 100, 75)', r.returncode == 0 and box_of('b.png') == (0, 25, 100, 75))
    r = run(path('off_centre.png'), path('c.png'), '--box', '100x100', '--margin', '4')
    check('四周留 4 像素: 内容 92 x 46, 占 (4, 50, 96, 96)',
          r.returncode == 0 and box_of('c.png', 200) == (4, 50, 96, 96))
    sprite(300, 200, (100, 60, 140, 80)).save(path('small.png'))                # 内容 40 x 20, 比框小
    r = run(path('small.png'), path('d.png'), '--box', '200x200')
    check('只缩不放: 比框小的内容原样大, 占 (80, 180, 120, 200)', r.returncode == 0 and box_of('d.png') == (80, 180, 120, 200))
    r = run(path('small.png'), path('e.png'), '--box', '200x200', '--upscale')
    check('写了 --upscale 才放: 占满 200 x 100', r.returncode == 0 and box_of('e.png') == (0, 100, 200, 200))
    sprite(400, 300, (120, 40, 320, 140), haze=(380, 280)).save(path('haze.png'))
    r = run(path('haze.png'), path('f.png'), '--box', '100x100')
    check('比阈值淡的光晕(alpha 4)不算内容: 边框同没有它一样', r.returncode == 0 and box_of('f.png') == (0, 50, 100, 100)
          and '(120, 40, 320, 140)' in r.stdout)
    sprite(400, 300, (120, 40, 320, 140), haze=(380, 280)).save(path('haze.png'))
    im = Image.open(path('haze.png'))
    im.putpixel((380, 280), (255, 255, 255, 9))                                  # 9 > 8: 算
    im.save(path('haze9.png'))
    r = run(path('haze9.png'), path('g.png'), '--box', '100x100')
    check('alpha 9 的那一个像素算内容: 边框被它撑到 (120, 40, 381, 281)', r.returncode == 0 and '(120, 40, 381, 281)' in r.stdout)
    sprite(500, 200, (100, 50, 401, 149)).save(path('odd.png'))                 # 内容 301 x 99
    r = run(path('odd.png'), path('h.png'), '--box', '100x100')
    check('除不尽的尺寸: 301 x 99 缩成 100 x 33, 占 (0, 67, 100, 100)', r.returncode == 0 and box_of('h.png') == (0, 67, 100, 100))

    # ---------------------------------------------------------------- 边缘不发黑、透明像素洇色
    # 两块红的中间隔着透明(内容边框里有透明的黑), 缩小之后块的边缘会不会被拉黑
    two = Image.new('RGBA', (400, 400), (0, 0, 0, 0))                          # 内容边框 (50, 50, 350, 150) = 300 x 100
    two.paste((255, 0, 0, 255), (50, 50, 150, 150))
    two.paste((255, 0, 0, 255), (250, 50, 350, 150))
    two.save(path('two.png'))
    r = run(path('two.png'), path('i.png'), '--box', '150x150', '--margin', '10')   # 缩 0.4333 -> 130 x 43, 摆在 (10, 97)
    red = out('i.png')
    px = red.load()
    check('裁到两块的边框、缩 0.4333、留边 10: 内容占 (10, 97, 140, 140)',
          r.returncode == 0 and box_of('i.png', 200) == (10, 97, 140, 140) and '(50, 50, 350, 150)' in r.stdout and 'scale 0.4333' in r.stdout)
    solid = [(x, y) for y in range(150) for x in range(150) if px[x, y][3] >= 128]
    check('Lanczos 缩过之后, 半透明以上的像素没有被旁边的透明黑拉黑(都还是红的)',
          len(solid) > 3000 and all(p[0] >= 240 and p[1] <= 25 and p[2] <= 25 for x, y in solid for p in [px[x, y]]))
    above = [px[30, y] for y in range(91, 97)]          # 左边那块(落在 x 10 ~ 53)的正上方
    check('洇色: 紧挨着内容的全透明像素拿到了内容的红色(alpha 还是 0)',
          all(p[3] == 0 for p in above) and all(p[0] > 150 and p[1] < 60 for p in above))
    check('洇色只往外洇几像素(6 步): 离内容 5 像素的有颜色、10 像素的还是黑的', px[30, 87] == (0, 0, 0, 0) and px[30, 92][:3] != (0, 0, 0))
    run(path('two.png'), path('j.png'), '--box', '150x150', '--margin', '10', '--no-bleed')
    check('关掉洇色(--no-bleed): 紧挨着的全透明像素还是黑的', out('j.png').load()[30, 96][:3] == (0, 0, 0))
    glass = Image.new('RGBA', (200, 200), (0, 0, 0, 0))
    glass.paste((10, 200, 30, 100), (60, 60, 140, 140))                           # 半透明的像素有自己的颜色
    glass.save(path('glass.png'))
    run(path('glass.png'), path('k.png'), '--box', '80x80', '--no-trim')          # 整张缩 0.4: 绿块落在 (24, 24, 56, 56)
    green = out('k.png').load()
    g = green[40, 40]
    check('洇色不改有 alpha 的像素: 半透明的绿还是绿、alpha 还是 100 上下',
          abs(g[3] - 100) <= 3 and abs(g[1] - 200) <= 6 and g[0] <= 15 and 25 <= g[2] <= 35 and green[20, 20][3] == 0
          and green[20, 20][:3] != (0, 0, 0))

    # ---------------------------------------------------------------- --crop: 挨过打的那张照待机的那张裁
    idle = Image.new('RGBA', (400, 300), (0, 0, 0, 0))
    idle.paste((200, 50, 60, 255), (120, 40, 320, 140))                     # 内容 (120, 40, 320, 140)
    idle.save(path('idle.png'))
    hit = Image.new('RGBA', (400, 300), (0, 0, 0, 0))
    hit.paste((90, 60, 40, 255), (150, 80, 300, 140))                      # 缺了一块的同一个物件: 自己的内容边框不一样
    hit.paste((90, 60, 40, 255), (380, 290, 400, 300))                     # 还飞出去一小片
    hit.save(path('hit.png'))
    r = run(path('hit.png'), path('hit_fit.png'), '--box', '100x100', '--crop', '120,40,320,140')
    check('--crop 照给的那一块裁(不按它自己的内容): 内容占 (15, 70, 90, 100)',
          r.returncode == 0 and box_of('hit_fit.png', 200) == (15, 70, 90, 100) and '(120, 40, 320, 140)' in r.stdout
          and out('hit_fit.png').getpixel((80, 99))[:3] == (90, 60, 40) and out('hit_fit.png').getpixel((99, 0))[3] == 0)
    r = run(path('hit.png'), path('hit_own.png'), '--box', '100x100')
    check('同样的图不给 --crop 就按自己的内容裁: 飞出去的那一片把边框撑到 (150, 80, 400, 300)',
          r.returncode == 0 and '(150, 80, 400, 300)' in r.stdout and box_of('hit_own.png', 200) == (0, 12, 100, 100))
    r = run(path('off_centre.png'), path('hit_nz.png'), '--box', '100x100', '--crop', '120,40,320,140', '--no-trim')
    check('--crop 和 --no-trim 一起写: 拒绝', refused(r, '--crop already says'))

    # ---------------------------------------------------------------- cover
    bands = Image.new('RGB', (400, 200))
    bands.paste((255, 0, 0), (0, 0, 133, 200))
    bands.paste((0, 255, 0), (133, 0, 266, 200))
    bands.paste((0, 0, 255), (266, 0, 400, 200))
    bands.save(path('bands.png'))
    r = run(path('bands.png'), path('l.png'), '--box', '100x100', '--fit', 'cover')
    check('cover: 400 x 200 盖满 100 x 100 = 缩 0.5、从中间裁掉左右各 50: 左边一点红、正中绿、右边一点蓝',
          r.returncode == 0 and out('l.png').size == (100, 100) and out('l.png').getpixel((50, 50))[:3] == (0, 255, 0)
          and out('l.png').getpixel((2, 2))[:3] == (255, 0, 0) and out('l.png').getpixel((97, 97))[:3] == (0, 0, 255)
          and 'scale 0.5000' in r.stdout)
    scene = Image.new('RGB', (1920, 1080), (90, 120, 60))
    scene.save(path('scene.png'))
    r = run(path('scene.png'), path('m.png'), '--box', '240x136', '--fit', 'cover')
    check('cover: 1920 x 1080 的地牢图片落成正好 240 x 136', r.returncode == 0 and out('m.png').size == (240, 136)
          and out('m.png').getpixel((239, 135))[:3] == (90, 120, 60))
    sprite(400, 300, (100, 100, 300, 200), colour=(0, 0, 255, 255)).save(path('wide.png'))     # 内容 200 x 100
    r = run(path('wide.png'), path('n.png'), '--box', '100x100', '--fit', 'cover')
    check('cover 透明底的图先裁到内容: 200 x 100 盖 100 x 100 不放大, 裁中间的 100 x 100, 没有透明边',
          r.returncode == 0 and box_of('n.png') == (0, 0, 100, 100) and out('n.png').getpixel((50, 50))[:3] == (0, 0, 255)
          and 'scale 1.0000' in r.stdout)

    # ---------------------------------------------------------------- 写错的
    Image.new('RGBA', (50, 50), (0, 0, 0, 0)).save(path('empty.png'))
    before = open(path('empty.png'), 'rb').read()
    cases = [
        ((path('empty.png'), path('x1.png'), '--box', '100x100'), 'entirely transparent'),
        ((path('bands.png'), path('x2.png'), '--box', '100x100'), 'cannot be trimmed'),
        ((path('bands.png'), path('x3.png'), '--box', '100'), '宽x高'),
        ((path('bands.png'), path('x4.png'), '--box', '0x100', '--fit', 'cover'), '宽x高'),
        ((path('bands.png'), path('x5.png'), '--box', 'axb', '--fit', 'cover'), '宽x高'),
        ((path('bands.png'), path('x6.png'), '--box', '100x100', '--fit', 'cover', '--margin', '4'), 'contain only'),
        ((path('off_centre.png'), path('x7.png'), '--box', '100x100', '--margin', '50'), 'leaves no room'),
        ((path('off_centre.png'), path('x8.png'), '--box', '100x100', '--margin', '-1'), 'leaves no room'),
        ((path('nope.png'), path('x9.png'), '--box', '100x100'), 'does not exist'),
        ((path('off_centre.png'), path('x10.png'), '--box', '100x100', '--crop', '120,40,320'), 'x0,y0,x1,y1'),
        ((path('off_centre.png'), path('x11.png'), '--box', '100x100', '--crop', '320,40,120,140'), 'inside the picture'),
        ((path('off_centre.png'), path('x12.png'), '--box', '100x100', '--crop', '0,0,401,300'), 'inside the picture'),
        ((path('off_centre.png'), path('x13.png'), '--box', '100x100', '--crop', '-1,0,100,100'), 'inside the picture'),
    ]
    for cmd, needle in cases:
        r = run(*cmd)
        check('「%s」: 拒绝、一句报错、没有落下文件' % needle, refused(r, needle) and not os.path.exists(cmd[1]))
    check('原图一个字节没动', open(path('empty.png'), 'rb').read() == before)

    # ---------------------------------------------------------------- 两遍一样
    run(path('off_centre.png'), path('p1.png'), '--box', '150x150')
    run(path('off_centre.png'), path('p2.png'), '--box', '150x150')
    check('同一张图跑两遍, 落盘的文件逐字节一样', open(path('p1.png'), 'rb').read() == open(path('p2.png'), 'rb').read())

    shutil.rmtree(WORK)
    bad = [n for n, ok in PASSED if not ok]
    print('\n=== %d checks, %d failures === (%d 秒)' % (len(PASSED), len(bad), round(time.time() - started)))
    sys.exit(1 if bad else 0)


if __name__ == '__main__':
    main()
