#!/usr/bin/env python3
"""stitch_tiles.py 的测试: 用一张已知的大图造瓦片(每种拼法照文档里写的格子 / 重叠 / 先后), 拼回来必须和原图逐像素一样。
不调用任何生图模型, 瓦片都是这里画的(到处都不一样, 挪错一个像素都看得出来)。要 Pillow。
用法: python3 tools/stitch_tiles_test.py [stitch_tiles.py 的路径]   (不给就是同目录的那一份; 临时文件放系统临时目录, 跑完删掉)"""
import os
import subprocess
import sys
import tempfile
import time

from PIL import Image, ImageChops, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
W, H, O = 2560, 1440, 256          # 一屏的 2 倍 / 重叠带
PASSED = []
WORK = ''


def run(*args):
    return subprocess.run([sys.executable, SCRIPT, *args], capture_output=True, text=True)


def path(name):
    return os.path.join(WORK, name)


def truth(w, h):
    """到处都不一样的图: 竖条纹 + 横格 + 斜线 + 每一屏的两个记号"""
    im = Image.new('RGB', (w, h), (20, 24, 40))
    d = ImageDraw.Draw(im)
    cols = [(210, 60, 40), (60, 200, 90), (50, 80, 220), (230, 210, 40), (220, 60, 210), (40, 220, 220)]
    for x in range(0, w, 32):
        d.rectangle([x, 0, x + 31, h - 1], fill=cols[((x // 32) * 3) % 6])
    for y in range(0, h, 32):
        d.rectangle([0, y, w - 1, y + 31], outline=cols[((y // 32) * 5 + 2) % 6], width=3)
    for k in range(-h // 300, w // 300 + 1):
        d.line([(k * 300, 0), (k * 300 + 2 * h, h)], fill=(255, 255, 255), width=3)
    for x in range(0, w, W):
        for y in range(0, h, H):
            d.rectangle([x + 4, y + 4, x + 60, y + 60], fill=(255, 0, 255))
            d.rectangle([x + W - 61, y + H - 61, x + W - 5, y + H - 5], fill=(0, 255, 0))
    return im


def same(a, b):
    return a.size == b.size and ImageChops.difference(a, b).getbbox() is None


def check(name, ok):
    PASSED.append((name, bool(ok)))
    print('%s %s' % ('PASS' if ok else 'FAIL', name))


def make_tiles(tag, cw, ch, tiles):
    """tiles: [(名字, 行, 列, 重叠的边)] 按给出的先后。造一张大图, 照格子切出每一块瓦片, 返回 (大图, 命令的参数)"""
    rows = max(t[1] for t in tiles) + 1
    cols = max(t[2] for t in tiles) + 1
    g = truth(cols * cw, rows * ch)
    args = []
    for name, r, c, e in tiles:
        x0, y0 = c * cw - (O if 'L' in e else 0), r * ch - (O if 'T' in e else 0)
        f = path('%s_%s.png' % (tag, name))
        g.crop((x0, y0, x0 + cw + (O if 'L' in e else 0) + (O if 'R' in e else 0), y0 + ch + (O if 'T' in e else 0) + (O if 'B' in e else 0))).save(f)
        args += ['--tile', '%d,%d,%s' % (r, c, e or '-'), f]
    return g, args


def case(tag, cw, ch, tiles, cut=None):
    g, args = make_tiles(tag, cw, ch, tiles)
    out = path(tag + '_map.png')
    extra = []
    if cut:
        cut_dir = path(tag + '_cut')
        assert not os.path.exists(cut_dir), '切开的目录不该事先存在(脚本要自己建)'
        extra = ['--cut-dir', cut_dir, '--names', ','.join(cut)]
    r = run('stitch', out, '--cell', '%dx%d' % (cw, ch), '--overlap', str(O), *extra, *args)
    check('%s: 拼出来的 %dx%d 和原图逐像素一样' % (tag, g.size[0], g.size[1]), r.returncode == 0 and same(Image.open(out).convert('RGB'), g))
    if r.returncode != 0:
        print('   ', r.stderr.strip())
    if cut:
        got = sorted(os.listdir(cut_dir))
        cells = sorted({(t[1], t[2]) for t in tiles})          # 名字是按行、列的顺序给的
        check('%s: 切开的九块名字对、每一块和原图的那一格一样' % tag, len(got) == len(cut) and got == sorted(n + '.png' for n in cut) and all(
            same(Image.open(os.path.join(cut_dir, cut[i] + '.png')).convert('RGB'), g.crop((c * cw, r_ * ch, (c + 1) * cw, (r_ + 1) * ch)))
            for i, (r_, c) in enumerate(cells)))
    return g


def main():
    global WORK, SCRIPT
    SCRIPT = os.path.abspath(sys.argv[1]) if len(sys.argv) > 1 else os.path.join(HERE, 'stitch_tiles.py')
    started = time.time()
    with tempfile.TemporaryDirectory(prefix='sam_stitch_') as WORK:
        # 地牢 3 × 1: 三块, 后两块带左重叠
        case('three', W, H, [('a', 0, 0, ''), ('b', 0, 1, 'L'), ('c', 0, 2, 'L')])
        # Boss 房: 左、中、右三块, 一屏宽 × 两屏深
        case('boss', W, 2 * H, [('L', 0, 0, ''), ('M', 0, 1, 'L'), ('R', 0, 2, 'L')])
        # 榆渡城: 九块 3 × 3, 只有同一行里接着的重叠, 广场最先出, 切开的目录事先不存在
        case('town', W, H, [('market', 1, 1, ''), ('west', 1, 0, 'R'), ('east', 1, 2, 'L'), ('north', 0, 1, ''), ('frost', 0, 0, 'R'),
                            ('sky', 0, 2, 'L'), ('south', 2, 1, ''), ('ember', 2, 0, 'R'), ('barren', 2, 2, 'L')],
             cut=['frost_gate', 'sky_gate', 'north_quarter', 'west_lane', 'market_square', 'east_gate', 'ember_gate', 'south_street', 'barren_gate'])
        # 深三屏、宽两屏(2 × 3): 四块各一屏半深, 右下那块带 LT
        case('deep', W, 2160, [('tl', 0, 0, ''), ('tr', 0, 1, 'L'), ('bl', 1, 0, 'T'), ('br', 1, 1, 'LT')])
        # 一列深三屏(1 × 3): 上下两块
        case('col', W, 2160, [('top', 0, 0, ''), ('bottom', 1, 0, 'T')])

        # 续歪了: 重叠带里每个深度都是两边按比例混的
        g, args = make_tiles('blend', W, H, [('a', 0, 0, ''), ('b', 0, 1, 'L')])
        t1 = truth(3 * W, H).crop((W - O + 40, 0, 2 * W + 40, H))        # 和左边那块错开 40 像素的"续画"
        t1.save(path('blend_b.png'))
        r = run('stitch', path('blend_map.png'), '--cell', '%dx%d' % (W, H), '--overlap', str(O), *args)
        s = Image.open(path('blend_map.png')).convert('RGB')
        t0 = Image.open(path('blend_a.png')).convert('RGB')
        p0, p1, ps = t0.load(), t1.load(), s.load()
        worst = 0.0
        for depth in (32, 64, 128, 192, 224):
            a = (depth + 1) / O
            x = W - O + depth
            for y in range(0, H, 97):
                for i in range(3):
                    worst = max(worst, abs(ps[x, y][i] - (p0[x, y][i] * (1 - a) + p1[depth, y][i] * a)))
        check('续歪的: 重叠带里实际像素 = 左边那块 x (1 - a) + 右边那块 x a, 最多差 %.2f(255 级, 只是取整)' % worst,
              r.returncode == 0 and worst < 1.0)
        check('续歪的: 重叠带外面左右各是各的', ps[2000, 500] == p0[2000, 500] and ps[3000, 500] == p1[3000 - (W - O), 500])

        # 修接缝: 从原图裁一条贴回去, 中间(四边各去掉羽化)完全等于原图, 条外面没动
        g = truth(3 * W, H)
        g.crop((2048, 0, 3072, H)).save(path('band.png'))
        before = s.copy()
        r = run('paste', path('blend_map.png'), path('band.png'), '2048', '0', '--feather', '96', '--out', path('healed.png'))
        e = Image.open(path('healed.png')).convert('RGB')
        check('修接缝: 贴回去那一条的中间等于原图', r.returncode == 0 and same(e.crop((2144, 96, 2976, H - 96)), g.crop((2144, 96, 2976, H - 96))))
        check('修接缝: 那一条左右两头的外面一点没动', same(e.crop((0, 0, 2048, H)), before.crop((0, 0, 2048, H)))
              and same(e.crop((3072, 0, 3 * W - 256, H)), before.crop((3072, 0, 3 * W - 256, H))))

        # 写错的四种: 都是一句干净的报错, 不是 traceback
        a0 = path('three_a.png')
        errs = [
            (('stitch', 'x.png', '--cell', '%dx%d' % (W, H), '--overlap', str(O), '--tile', '0,0,-', a0, '--tile', '0,1,L', a0), '应该是'),
            (('stitch', 'x.png', '--cell', '%dx%d' % (W, H), '--overlap', str(O), '--tile', '0,0,-', a0, '--tile', '1,1,-', a0), '还没有瓦片'),
            (('stitch', 'x.png', '--cell', '%dx%d' % (W, H), '--overlap', str(O), '--tile', '0,0,X', a0), '只能是 L R T B'),
            (('paste', path('three_map.png'), path('band.png'), '7000', '0'), '超出了大图的范围'),
            (('stitch', 'x.png', '--cell', '2048', '--overlap', str(O), '--tile', '0,0,-', a0), '宽x高'),
            (('stitch', 'x.png', '--cell', 'axb', '--overlap', str(O), '--tile', '0,0,-', a0), '宽x高'),
            (('stitch', 'x.png', '--cell', '%dx%d' % (W, H), '--overlap', str(O), '--tile', '0,0', a0), '行,列,重叠的边'),
            (('stitch', 'x.png', '--cell', '%dx%d' % (W, H), '--overlap', str(O), '--tile', '0,0,-', path('no-such-tile.png')), 'no-such-tile.png'),
        ]
        for cmd, needle in errs:
            r = run(*cmd)
            check('写错的「%s」: 退出码 1、一句报错' % needle,
                  r.returncode == 1 and needle in (r.stderr + r.stdout) and 'Traceback' not in r.stderr)

    bad = [n for n, ok in PASSED if not ok]
    print('\n=== %d checks, %d failures === (%d 秒)' % (len(PASSED), len(bad), round(time.time() - started)))
    sys.exit(1 if bad else 0)


if __name__ == '__main__':
    main()
