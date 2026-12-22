#!/usr/bin/env python3
"""collage_cut.py 的测试: 全用这里画的合成拼图(白底上按格子摆的带抗锯齿边的圆), 不读生成的图、不调用出图。
核对: 按格子切(每一格一张、名字 / 格子对得上 / 裁到内容 / 四角透明) / 空着的格子报出来 / 伸过格线的整个留下并说一声 /
挨得近的两件各归各(不把隔壁的像素带进来) / 不写 --grid 按留白数行列 / --pieces 按连通块、阅读顺序、大小卡着 / --gutters /
不覆盖已有的文件 / 拼图不在、格子写坏了、整张是白的 / 已经有透明通道的拼图 / --cells 带底色的方块照等分格子切开。要 Pillow。
用法: python3 tools/collage_cut_test.py [collage_cut.py 的路径]   (不给就是同目录的那一份; 临时文件放系统临时目录, 跑完删掉)"""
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
WHITE = (255, 255, 255)
RED, GREEN, BLUE, YELLOW = (200, 30, 30), (30, 160, 40), (30, 90, 200), (230, 200, 30)


def check(name, ok):
    PASSED.append((name, bool(ok)))
    print('%s %s' % ('PASS' if ok else 'FAIL', name))


def path(*parts):
    return os.path.join(WORK, *parts)


def sheet(name, canvas=(400, 400), discs=(), specks=()):
    """discs: (圆心, 半径, 颜色), 抗锯齿的边; specks: (x, y, 边长, 颜色) 硬边的小方块。写在 WORK 里, 返回路径。"""
    scale = 4
    big = Image.new('RGB', (canvas[0] * scale, canvas[1] * scale), WHITE)
    pen = ImageDraw.Draw(big)
    for (cx, cy), radius, colour in discs:
        pen.ellipse(((cx - radius) * scale, (cy - radius) * scale, (cx + radius) * scale, (cy + radius) * scale), fill=colour)
    for x, y, side, colour in specks:
        pen.rectangle((x * scale, y * scale, (x + side) * scale - 1, (y + side) * scale - 1), fill=colour)
    target = path(name)
    big.resize(canvas, Image.LANCZOS).save(target)
    return target


def run(target, *args):
    return subprocess.run([sys.executable, SCRIPT, target, *args], capture_output=True, text=True)


def facts(name, folder):
    """(尺寸, 中间的像素, 角上的 alpha)"""
    with Image.open(path(folder, name)) as piece:
        width, height = piece.size
        return (width, height), piece.getpixel((width // 2, height // 2)), piece.getpixel((0, 0))[3], piece.mode


def last_solid_column(name, folder):
    """最右边一列有实心像素的是第几列(从 0 数)。"""
    with Image.open(path(folder, name)) as piece:
        alpha = piece.getchannel('A')
        return max(x for x in range(piece.width) for y in range(piece.height) if alpha.getpixel((x, y)) > 24)


def report(folder, name='sheet.pieces.json'):
    with open(path(folder, name), encoding='utf-8') as handle:
        return json.load(handle)


def main():
    global WORK, SCRIPT
    if len(sys.argv) > 1 and not sys.argv[1].startswith('-'):
        SCRIPT = os.path.abspath(sys.argv[1])
    else:
        SCRIPT = os.path.join(HERE, 'collage_cut.py')
    started = time.time()
    WORK = tempfile.mkdtemp(prefix='collage_cut_test_')

    # ---------------------------------------------------------------- 按格子切
    four = sheet('four.png', discs=[((100, 100), 50, RED), ((300, 100), 50, GREEN), ((100, 300), 50, BLUE), ((300, 300), 50, YELLOW)])
    r = run(four, '--grid', '2x2', '--prefix', 'thing', '--into', path('out'))
    names = ['thing_r%dc%d.png' % (row, column) for row in (1, 2) for column in (1, 2)]
    got = [facts(name, 'out') for name in names]
    check('--grid 2x2: 四格四张, 叫 thing_r1c1 ~ thing_r2c2, 退出码 0, 末行说 4 张',
          r.returncode == 0 and all(os.path.isfile(path('out', name)) for name in names)
          and sorted(os.listdir(path('out'))) == sorted(names + ['four.pieces.json']) and '=== 4 picture(s) cut' in r.stdout)
    check('每一张裁到内容(直径 100 的圆: 100 ~ 106 见方)、RGBA、四角透明',
          all(100 <= size[0] <= 106 and 100 <= size[1] <= 106 and mode == 'RGBA' and corner == 0 for size, _, corner, mode in got))
    check('名字里的格子对得上东西(左上红 / 右上绿 / 左下蓝 / 右下黄)',
          [got[0][1], got[1][1], got[2][1], got[3][1]] == [RED + (255,), GREEN + (255,), BLUE + (255,), YELLOW + (255,)])
    record = report('out', 'four.pieces.json')
    check('sheet.pieces.json: 四张各自的格子 / 在拼图里的框 / 尺寸, 没有空格子',
          [p['cell'] for p in record['pictures']] == [[1, 1], [1, 2], [2, 1], [2, 2]] and record['empty cells'] == []
          and record['grid'] == [2, 2] and all(len(p['box in the sheet']) == 4 and len(p['pixels']) == 2 for p in record['pictures'])
          and record['pictures'][0]['box in the sheet'][0] <= 50 and record['pictures'][0]['box in the sheet'][2] >= 150)

    three = sheet('three.png', discs=[((100, 100), 50, RED), ((300, 100), 50, GREEN), ((100, 300), 50, BLUE)])
    r = run(three, '--grid', '2x2', '--into', path('out3'))
    check('右下那一格是空的: 切出来的三张照留, 退出码 1, 说 nothing in 1 cell(s): [[2, 2]]; 报告里记着空格子',
          r.returncode == 1 and len([n for n in os.listdir(path('out3')) if n.endswith('.png')]) == 3
          and "nothing in 1 cell(s): [[2, 2]]" in r.stdout and report('out3', 'three.pieces.json')['empty cells'] == [[2, 2]])

    spilling = sheet('spilling.png', discs=[((215, 100), 50, RED), ((100, 300), 50, BLUE), ((300, 300), 50, YELLOW)])
    r = run(spilling, '--grid', '2x2', '--into', path('outspill'))
    size, centre, _, _ = facts('spilling_r1c2.png', 'outspill')
    check('一件东西骑在竖着的格线上(圆心在右上的格子里): 整个留下、归圆心那一格, 宽度还是整个圆(100 ~ 106), 说一声 lies in two cells',
          r.returncode == 1 and os.path.isfile(path('outspill', 'spilling_r1c2.png'))
          and not os.path.exists(path('outspill', 'spilling_r1c1.png')) and 100 <= size[0] <= 106 and centre == RED + (255,)
          and 'lies in two cells' in r.stdout)

    close = sheet('close.png', discs=[((140, 100), 50, RED), ((260, 100), 50, GREEN)])
    r = run(close, '--grid', '2x2', '--into', path('outclose'))
    left, right = facts('close_r1c1.png', 'outclose')[0], facts('close_r1c2.png', 'outclose')[0]
    check('挨得近的两件(隔 20 px、各在一格): 各归各, 谁也不把隔壁的像素带进来',
          r.returncode == 1 and left[0] <= 103 and right[0] <= 103
          and last_solid_column('close_r1c1.png', 'outclose') <= 101 and facts('close_r1c1.png', 'outclose')[1] == RED + (255,))

    plain = sheet('plain.png', discs=[((100, 100), 50, RED), ((300, 300), 50, GREEN)])
    r = run(plain, '--into', path('outplain'))
    check('不写 --grid: 行列按留白数出来(还是 2 x 2), 图名用拼图自己的名字',
          r.returncode == 1 and os.path.isfile(path('outplain', 'plain_r1c1.png')) and os.path.isfile(path('outplain', 'plain_r2c2.png')))

    # ---------------------------------------------------------------- --pieces: 按连通块
    parts = sheet('parts.png', discs=[((100, 100), 50, RED), ((300, 140), 50, GREEN), ((180, 300), 50, BLUE)], specks=[(20, 360, 3, (0, 0, 0))])
    r = run(parts, '--pieces', '--prefix', 'spark', '--into', path('outp'))
    order = [facts('spark_%02d.png' % at, 'outp')[1] for at in (1, 2, 3)]
    check('--pieces: 每一块是一张, 按阅读顺序编 01 ~ 03(红 / 绿 / 蓝), 3 x 3 的杂点丢了, 退出码 0',
          r.returncode == 0 and order == [RED + (255,), GREEN + (255,), BLUE + (255,)]
          and sorted(n for n in os.listdir(path('outp')) if n.endswith('.png')) == ['spark_01.png', 'spark_02.png', 'spark_03.png']
          and report('outp', 'parts.pieces.json')['grid'] is None)
    mixed = sheet('mixed.png', discs=[((100, 100), 50, RED), ((300, 300), 12, GREEN)])
    r = run(mixed, '--pieces', '--min-size', '1000', '--into', path('outm'))
    check('--min-size 1000: 小块(半径 12, 约 450 像素)不要, 只有大的一张', r.returncode == 0
          and [n for n in os.listdir(path('outm')) if n.endswith('.png')] == ['mixed_01.png'])

    # ---------------------------------------------------------------- --gutters
    before = sorted(os.listdir(WORK))
    r = run(four, '--gutters')
    check('--gutters: 说哪些行 / 列是空的(中间一条), 不写任何东西',
          r.returncode == 0 and 'blank rows: 150 ~ 249 (100 px)' in r.stdout and 'blank columns: 150 ~ 249 (100 px)' in r.stdout
          and sorted(os.listdir(WORK)) == before)
    r = run(four, '--gutters', '--grid', '2x2')
    r2 = run(spilling, '--gutters', '--grid', '2x2')
    check('带 --grid 的 --gutters: 格线落在空白里说 blank; 有东西骑在格线上说 NOT blank',
          'the line between rows 1 and 2 is at 200: blank' in r.stdout and 'the line between columns 1 and 2 is at 200: blank' in r.stdout
          and 'the line between columns 1 and 2 is at 200: NOT blank' in r2.stdout
          and 'the line between rows 1 and 2 is at 200: blank' in r2.stdout)

    # ---------------------------------------------------------------- 拒绝的几种
    r = run(four, '--grid', '2x2', '--prefix', 'thing', '--into', path('out'))
    check('已经有了的不覆盖: 再跑一遍退出码 2, 说 already exists', r.returncode == 2 and 'already exists' in r.stderr)
    r = run(four, '--grid', '0x4', '--into', path('outx'))
    check('--grid 写坏了(0x4): 退出码 2, 文件夹都没建', r.returncode == 2 and 'refused' in r.stderr and not os.path.exists(path('outx')))
    r = run(path('no-such-sheet.png'), '--grid', '2x2')
    check('拼图不在: 退出码 2', r.returncode == 2 and 'refused' in r.stderr)
    blank = path('blank.png')
    Image.new('RGB', (64, 64), WHITE).save(blank)
    r = run(blank, '--grid', '2x2', '--into', path('outb'))
    check('整张是白的: 什么都没找到, 退出码 1, 不写', r.returncode == 1 and 'nothing found' in r.stderr and not os.path.exists(path('outb')))

    # ---------------------------------------------------------------- 已经有透明通道的拼图
    white = sheet('white.png', discs=[((100, 100), 50, RED), ((300, 100), 50, GREEN)])
    sys.path.insert(0, os.path.dirname(SCRIPT))
    import cutout
    with Image.open(white) as source:
        cutout.figure(cutout.flatten(source)).save(path('rgba.png'))      # 抠过的图当拼图: 真有透明通道的
    r = run(path('rgba.png'), '--grid', '2x2', '--into', path('outr'))
    run(white, '--grid', '2x2', '--into', path('outw'))
    a, b = facts('rgba_r1c1.png', 'outr'), facts('white_r1c1.png', 'outw')
    check('已经有透明通道的拼图(先垫在白上再抠): 切出来和白底的那张一样——名字 / 格子 / 尺寸(差不到 2 px) / 中间的颜色',
          r.returncode == 1 and os.path.isfile(path('outr', 'rgba_r1c2.png')) and a[1] == b[1] == RED + (255,) and a[3] == 'RGBA'
          and all(abs(x - y) <= 2 for x, y in zip(a[0], b[0])))

    # ---------------------------------------------------------------- --cells: 一格一块带底色的方块(技能图标), 不抠白
    tiles = Image.new('RGB', (302, 200))
    for row in range(2):
        for column in range(3):
            ImageDraw.Draw(tiles).rectangle((302 * column // 3, 200 * row // 2, 302 * (column + 1) // 3 - 1, 200 * (row + 1) // 2 - 1),
                                            fill=(40 * row + 20, 60 * column + 30, 120))
    tiles.save(path('tiles.png'))
    r = run(path('tiles.png'), '--cells', '2x3', '--into', path('cells'), '--prefix', 'skill')
    got = []
    for row in (1, 2):
        for column in (1, 2, 3):
            with Image.open(path('cells', 'skill_r%dc%d.png' % (row, column))) as piece:
                got.append((piece.size, piece.getpixel((piece.width // 2, piece.height // 2)), piece.mode))
    check('--cells 2x3: 六块方块各一格、照画的样子(不抠白、不裁边), 不整齐的像素归后面几块(302 / 3 = 100, 101, 101)',
          r.returncode == 0 and [g[0] for g in got] == [(100, 100), (101, 100), (101, 100)] * 2
          and [g[1] for g in got] == [(40 * row + 20, 60 * column + 30, 120) for row in range(2) for column in range(3)]
          and all(g[2] == 'RGB' for g in got))
    check('报告里记着每一格在拼图里的框', [p['box in the sheet'] for p in report('cells', 'tiles.pieces.json')['pictures']]
          == [[0, 0, 100, 100], [100, 0, 201, 100], [201, 0, 302, 100], [0, 100, 100, 200], [100, 100, 201, 200], [201, 100, 302, 200]])
    r = run(path('tiles.png'), '--cells', '2x3', '--into', path('cells'), '--prefix', 'skill')
    check('--cells 不覆盖已有的: 拒绝, 退出码 2', r.returncode == 2 and 'refused' in r.stderr)
    r = run(path('tiles.png'), '--cells', '2x', '--into', path('cells2'))
    check('--cells 写坏了: 拒绝, 退出码 2, 什么都不写', r.returncode == 2 and 'refused' in r.stderr and not os.path.exists(path('cells2')))
    r = run(path('tiles.png'), '--cells', '2x3', '--gutters')
    check('--cells 不和 --gutters 一起用: 拒绝', r.returncode == 2 and 'refused' in r.stderr)
    with open(path('notpic.png'), 'wb') as handle:
        handle.write(b'this is not a picture')
    r = run(path('notpic.png'), '--cells', '2x3', '--into', path('cells3'))
    check('--cells 的拼图不是一张图: 拒绝, 退出码 2, 没有 traceback, 什么都不写', r.returncode == 2 and 'refused' in r.stderr
          and 'Traceback' not in r.stderr and not os.path.exists(path('cells3')))

    # ---------------------------------------------------------------- 裁出来的图带着自己的软边(半透明的边像素都在)
    with Image.open(path('outclose', 'close_r1c1.png')) as piece:
        soft = sum(1 for p in piece.getdata() if 0 < p[3] < 255)
    check('裁出来的图带着自己的软边(半透明的边像素都在, 没有按实心与否切掉)', soft > 50)

    # ---------------------------------------------------------------- 报告文件也不覆盖
    r = run(close, '--grid', '2x2', '--into', path('outclose'), '--prefix', 'again')
    check('报告文件已经有了(图的名字不冲): 拒绝, 退出码 2, 什么都不写', r.returncode == 2 and 'pieces.json already exists' in r.stderr
          and not os.path.exists(path('outclose', 'again_r1c1.png')))
    r = run(close, '--grid', '2x2', '--into', path('outclose'), '--prefix', 'again', '--json', path('outclose', 'close.pieces.json'))
    check('--json 指的文件已经有了: 同上', r.returncode == 2 and 'pieces.json already exists' in r.stderr)
    r = run(close, '--grid', '2x2', '--into', path('outclose'), '--prefix', 'again', '--json', path('outclose', 'again.pieces.json'))
    check('--json 指另一个名字: 照切, 报告写在那儿', r.returncode == 1 and os.path.exists(path('outclose', 'again_r1c1.png'))
          and report('outclose', 'again.pieces.json')['pictures'][0]['file'].endswith('again_r1c1.png'))
    r = run(path('tiles.png'), '--cells', '2x3', '--into', path('cells'), '--prefix', 'other')
    check('--cells: 报告文件已经有了也拒绝', r.returncode == 2 and 'pieces.json already exists' in r.stderr and not os.path.exists(path('cells', 'other_r1c1.png')))

    shutil.rmtree(WORK)
    bad = [n for n, ok in PASSED if not ok]
    print('\n=== %d checks, %d failures === (%d 秒)' % (len(PASSED), len(bad), round(time.time() - started)))
    sys.exit(1 if bad else 0)


if __name__ == '__main__':
    main()
