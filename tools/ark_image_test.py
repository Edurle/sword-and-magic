#!/usr/bin/env python3
"""ark_image.py 的测试: 不调用真的生图模型——本机起一个假的方舟(收下请求、记下它长什么样、回一张这里画的小图),
核对发出去的请求、存下来的文件、图层拆分(底图 + 图层 + 清单 + 叠回去的那张)、和"一次一张 / 总数不超上限 / 单张不超 2K"这几条硬规矩是在发请求之前拦住的。要 Pillow。
用法: python3 tools/ark_image_test.py [ark_image.py 的路径]   (不给就是同目录的那一份; 临时文件放系统临时目录, 跑完删掉)"""
import base64
import fcntl
import http.server
import io
import json
import os
import shutil
import subprocess
import sys
import tempfile
import threading
import time

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
KEY = 'TEST-KEY-not-a-real-one-0123456789'
PASSED = []
WORK = ''
SEEN = []          # 假方舟收到的每一个请求: {"path", "auth", "body"}
PICTURE = None     # 假方舟回的那张图的字节
PICTURES = {}      # 假方舟按路径给的图: '/picture.png' 普通的那张; '/base.png' '/layer_1.png' '/layer_2.png' 图层拆分用的


def check(name, ok):
    PASSED.append((name, bool(ok)))
    print('%s %s' % ('PASS' if ok else 'FAIL', name))


class FakeArk(http.server.BaseHTTPRequestHandler):
    """只认两样: POST 生成, GET 取图。请求头里的 key 和请求体原样记进 SEEN。
    POST: prompt 里有 FAIL400 的报 400; 图层拆分的请求(请求体里 layer_decomposition 为真)回一张底图 + 两个图层
    (图层按 z_index 从大到小给, 看工具排不排序; prompt 里有 FAILPART 的, 第二个图层既没有 url 也没有 b64_json); 其余回一张图"""

    def log_message(self, *args):
        pass

    def do_POST(self):
        raw = self.rfile.read(int(self.headers.get('Content-Length', 0)))
        SEEN.append({'path': self.path, 'auth': self.headers.get('Authorization'), 'body': json.loads(raw.decode('utf-8'))})
        prompt = SEEN[-1]['body'].get('prompt', '')
        root = 'http://127.0.0.1:%d' % SERVER.server_port
        if 'FAIL400' in prompt:
            answer, status = {'error': {'code': 'InvalidParameter', 'message': 'The size you asked for is rejected'}}, 400
        elif 'FAILNOPIC' in prompt:
            answer, status = {'model': 'fake', 'created': 1, 'data': [{'size': '64x48'}]}, 200          # 回执里没有图(既没 url 也没 b64)
        elif 'FAILDL' in prompt:
            answer, status = {'model': 'fake', 'created': 1, 'data': [{'url': root + '/missing.png', 'size': '64x48'}]}, 200   # 图的链接取不下来
        elif SEEN[-1]['body'].get('layer_decomposition'):
            flame = {'url': root + '/layer_2.png', 'size': '640x480', 'output_format': 'png', 'z_index': 2,
                     'bounding_box': {'absolute': [1600, 0, 2240, 480], 'normalized': [625, 0, 875, 333]},
                     'name': '火苗', 'description': '绿色的一小块'}
            if 'FAILPART' in prompt:
                flame = {'size': '640x480', 'output_format': 'png', 'z_index': 2}
            answer, status = {'model': 'fake', 'created': 1, 'data': [
                {'url': root + '/base.png', 'size': '2560x1440', 'output_format': 'png', 'background': 'opaque', 'z_index': 0},
                flame,
                {'url': root + '/layer_1.png', 'size': '1280x960', 'output_format': 'png', 'background': 'transparent', 'z_index': 1,
                 'bounding_box': {'absolute': [320, 480, 1600, 1440], 'normalized': [125, 333, 625, 1000]},
                 'name': '人物', 'description': '红色的一块'}], 'usage': {'generated_images': 3}}, 200
        else:
            answer, status = {'model': 'fake', 'created': 1, 'data': [{'url': root + '/picture.png', 'size': '64x48'}],
                              'usage': {'generated_images': 1}}, 200
        out = json.dumps(answer).encode('utf-8')
        self.send_response(status)
        self.send_header('Content-Type', 'application/json')
        self.send_header('Content-Length', str(len(out)))
        self.end_headers()
        self.wfile.write(out)

    def do_GET(self):
        data = PICTURES.get(self.path)
        if data is None:
            self.send_response(404)
            self.end_headers()
            return
        self.send_response(200)
        self.send_header('Content-Type', 'image/png')
        self.send_header('Content-Length', str(len(data)))
        self.end_headers()
        self.wfile.write(data)


def run(*args, with_key=True):
    env = dict(os.environ)
    env.pop('ARK_API_KEY', None)
    if with_key:
        env['ARK_API_KEY'] = KEY
    return subprocess.run([sys.executable, SCRIPT, *args], capture_output=True, text=True, env=env)


def path(name):
    return os.path.join(WORK, name)


def refused(result, needle):
    """发请求之前就拦住了: 退出码 2、一句说得出原因的话(在 stderr)、没有 traceback、方舟什么都没收到"""
    return result.returncode == 2 and needle in result.stderr and 'Traceback' not in result.stderr


def data_url_image(url):
    """'data:image/png;base64,...' -> (mime, Image)"""
    head, _, tail = url.partition(',')
    return head[5:].split(';')[0], Image.open(io.BytesIO(base64.b64decode(tail)))


def main():
    global SCRIPT, WORK, SERVER, PICTURE, PICTURES
    SCRIPT = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, 'ark_image.py')
    started = time.time()
    WORK = tempfile.mkdtemp(prefix='ark_image_test_')

    def png(image):
        buffer = io.BytesIO()
        image.save(buffer, format='PNG')
        return buffer.getvalue()

    PICTURE = png(Image.new('RGBA', (64, 48), (30, 90, 200, 128)))
    PICTURES.update({'/picture.png': PICTURE,                 # 普通的那张: 64x48, 半透明的蓝
                     '/base.png': png(Image.new('RGB', (2560, 1440), (40, 40, 40))),          # 图层拆分的底图: 深灰, 和输入图一样大
                     '/layer_1.png': png(Image.new('RGBA', (1280, 960), (200, 30, 30, 255))),   # 图层 1: 红, 和它的边框一样大
                     '/layer_2.png': png(Image.new('RGBA', (320, 240), (30, 200, 30, 255)))})   # 图层 2: 绿, 只有边框的一半大(要放大了贴回去)
    SERVER = http.server.HTTPServer(('127.0.0.1', 0), FakeArk)
    threading.Thread(target=SERVER.serve_forever, daemon=True).start()
    url = 'http://127.0.0.1:%d/images/generations' % SERVER.server_port
    ledger = path('ledger.jsonl')
    cards = path('cards')
    common = ['--url', url, '--ledger', ledger, '--sidecar-dir', cards]

    with open(path('prompt.txt'), 'w', encoding='utf-8') as handle:
        handle.write('  一张测试用的图：集市广场。\n\n')
    with open(path('fail.txt'), 'w', encoding='utf-8') as handle:
        handle.write('FAIL400 这一句让假方舟报错')

    # ---------------------------------------------------------------- 一张正常的图
    out = path('square.png')
    r = run(out, '--size', '2560x1440', '--background', 'opaque', '--prompt-file', path('prompt.txt'), *common)
    check('2560x1440: 退出码 0', r.returncode == 0)
    check('存下来的图和方舟回的那张逐字节一样', os.path.isfile(out) and open(out, 'rb').read() == PICTURE)
    check('日志里没有 traceback', 'Traceback' not in (r.stderr + r.stdout))
    body = SEEN[-1]['body'] if SEEN else {}
    check('请求: 路径对、Authorization 是 Bearer <环境变量里的 key>', SEEN and SEEN[-1]['path'] == '/images/generations' and SEEN[-1]['auth'] == 'Bearer ' + KEY)
    check('请求: model 是 Seedream 5.5 的 Model ID', body.get('model') == 'doubao-seedream-5-5-261028')
    check('请求: size / background / output_format / response_format / watermark 照写的发',
          body.get('size') == '2560x1440' and body.get('background') == 'opaque' and body.get('output_format') == 'png'
          and body.get('response_format') == 'url' and body.get('watermark') is False)
    check('请求: prompt 是文件里的正文(去掉了头尾的空白), 没带参考图', body.get('prompt') == '一张测试用的图：集市广场。' and 'image' not in body)
    check('三份小文件都在请求 / 回执 / 结果那一边',
          all(os.path.isfile(os.path.join(cards, 'square.png' + end)) for end in ('.request.json', '.response.json', '.meta.json')))
    request = json.load(open(os.path.join(cards, 'square.png.request.json'), encoding='utf-8'))
    check('request.json 记着 prompt 和 size', request.get('prompt') == '一张测试用的图：集市广场。' and request.get('size') == '2560x1440')
    meta = json.load(open(os.path.join(cards, 'square.png.meta.json'), encoding='utf-8'))
    check('meta.json 记着 HTTP / 用时 / 图的真实尺寸', meta.get('http') == 200 and isinstance(meta.get('seconds'), float) and meta.get('pixels') == [64, 48])
    check('图和要的尺寸不一样时说了一声', 'note: the picture is 64x48, 2560x1440 was asked for' in r.stdout)
    written = ''.join(open(os.path.join(cards, name), encoding='utf-8', errors='replace').read() for name in os.listdir(cards))
    check('key 没有落盘(三份小文件和台账里都没有)、也没有打印', KEY not in written and KEY not in open(ledger, encoding='utf-8').read()
          and KEY not in (r.stdout + r.stderr))

    # ---------------------------------------------------------------- 参考图
    Image.new('RGB', (2560, 1440), (200, 120, 60)).save(path('big.png'))
    small = Image.new('RGBA', (1024, 1024), (0, 0, 0, 0))
    small.paste((40, 160, 90, 255), (300, 200, 700, 900))
    small.save(path('small.png'))
    before = (open(path('big.png'), 'rb').read(), open(path('small.png'), 'rb').read())
    r = run(path('with_refs.png'), '--size', '1024x1024', '--background', 'transparent', '--prompt-file', path('prompt.txt'),
            '--ref', path('big.png'), '--ref', path('small.png'), *common)
    images = SEEN[-1]['body'].get('image')
    ok = r.returncode == 0 and isinstance(images, list) and len(images) == 2
    if ok:
        mime0, first = data_url_image(images[0])
        mime1, second = data_url_image(images[1])
    check('参考图: 按给的顺序都发过去了(一个数组, 两张)', ok)
    check('参考图: 大的不透明图缩到长边 1280、走 JPEG', ok and mime0 == 'image/jpeg' and first.size == (1280, 720))
    alpha = second.getchannel('A').histogram() if ok else [1]
    check('参考图: 带透明像素的图走 PNG、不缩、透明还在', ok and mime1 == 'image/png' and second.size == (1024, 1024)
          and second.convert('RGBA').getpixel((10, 10))[3] == 0 and alpha[0] > 700000)
    check('参考图: 磁盘上的原文件一个字节没动',
          (open(path('big.png'), 'rb').read(), open(path('small.png'), 'rb').read()) == before)
    kept = json.load(open(os.path.join(cards, 'with_refs.png.request.json'), encoding='utf-8'))
    check('request.json 里参考图只记路径, 不记 base64', [i.get('file') for i in kept.get('image', [])] == [path('big.png'), path('small.png')]
          and 'base64' not in json.dumps(kept))

    # ---------------------------------------------------------------- 发请求之前就拦住的
    Image.new('RGB', (1300, 730)).save(path('exists.png'))
    calls = len(SEEN)
    # 方舟的规矩是总像素(不是每一边): 2000x600 这种又宽又扁的合法; 一头超 2K 的先报边、两边都不超 2K 而总像素超了才报像素
    cases = [
        (('2816x1440',), 'no side over 2560'),
        (('2560x2880',), 'no side over 2560'),
        (('4000x400',), 'no side over 2560'),
        (('2304x1728',), 'at most 3686400 pixels'),
        (('640x360',), 'at least 1280x720'),
        (('1024x800',), 'at least 1280x720'),
        (('abc',), '宽x高'),
        (('2560',), '宽x高'),
    ]
    # 每一种用自己的输出名: 哪一种其实没被拦住(图真出了)也只坏它自己那一条, 不连累后面的
    never = [path('never_%d.png' % i) for i in range(len(cases) + 5)]
    for i, ((size,), needle) in enumerate(cases):
        r = run(never[i], '--size', size, '--prompt-file', path('prompt.txt'), *common)
        check('尺寸 %s: 拒绝(%s), 方舟什么都没收到' % (size, needle), refused(r, needle) and not os.path.exists(never[i]))
    r = run(path('exists.png'), '--size', '2560x1440', '--prompt-file', path('prompt.txt'), *common)
    check('输出文件已经有了: 拒绝, 不覆盖', refused(r, 'already exists') and Image.open(path('exists.png')).size == (1300, 730))
    r = run(never[-5], '--size', '2560x1440', '--prompt-file', path('prompt.txt'), '--ref', path('nope.png'), *common)
    check('参考图不存在: 拒绝', refused(r, 'does not exist'))
    r = run(never[-4], '--size', '2560x1440', '--prompt', '   ', *common)
    check('prompt 是空的: 拒绝', refused(r, 'prompt is empty'))
    r = run(never[-3], '--size', '2560x1440', '--prompt-file', path('prompt.txt'),
            *sum([['--ref', path('small.png')] for _ in range(11)], []), *common)
    check('参考图超过 10 张: 拒绝', refused(r, 'at most 10 reference'))
    check('上面每一种都没往方舟发请求、也没落下图', len(SEEN) == calls and not any(os.path.exists(p) for p in never))
    r = run(path('lifted.png'), '--size', '2560x2880', '--prompt-file', path('prompt.txt'), '--max-side', '2880', '--max-pixels', '8294400', *common)
    check('2K 的上限是显式放宽的才过得去(2560x2880 放宽之后退出码 0)', r.returncode == 0 and SEEN[-1]['body']['size'] == '2560x2880')
    r = run(never[-2], '--size', '2880x2880', '--prompt-file', path('prompt.txt'), *common)
    check('2880x2880 不放宽: 拒绝', refused(r, 'no side over 2560') and len(SEEN) == calls + 1)

    # ---------------------------------------------------------------- 台账: 总数不超上限
    limited = path('limited.jsonl')
    r = run(path('one.png'), '--size', '2560x1440', '--prompt-file', path('prompt.txt'), '--url', url, '--ledger', limited, '--max', '1')
    calls = len(SEEN)
    r2 = run(path('two.png'), '--size', '2560x1440', '--prompt-file', path('prompt.txt'), '--url', url, '--ledger', limited, '--max', '1')
    check('上限 1: 第一张出得来', r.returncode == 0 and os.path.isfile(path('one.png')))
    check('上限 1: 第二张拦住(退出码 4), 方舟没收到', r2.returncode == 4 and 'limit is 1' in r2.stderr and len(SEEN) == calls and not os.path.exists(path('two.png')))
    lines = [json.loads(line) for line in open(limited, encoding='utf-8')]
    check('台账一次调用记两行: 先"asked"后结果; 数的是 asked 那一行', len(lines) == 2 and 'asked' in lines[0] and 'answered' in lines[1]
          and len(SEEN) == calls)
    r3 = run(path('three.png'), '--size', '2560x1440', '--prompt-file', path('fail.txt'), '--url', url, '--ledger', limited, '--max', '2')
    r4 = run(path('four.png'), '--size', '2560x1440', '--prompt-file', path('prompt.txt'), '--url', url, '--ledger', limited, '--max', '2')
    check('报错的那一次也算一张: 上限 2 之下第三次调用拦住', r3.returncode == 1 and r4.returncode == 4 and 'already holds 2 calls' in r4.stderr)

    # ---------------------------------------------------------------- 方舟报错
    r = run(path('error.png'), '--size', '2560x1440', '--prompt-file', path('fail.txt'), *common)
    check('方舟回 400: 退出码 1、没有图、原话报出来', r.returncode == 1 and not os.path.exists(path('error.png'))
          and 'HTTP 400' in r.stderr and 'The size you asked for is rejected' in r.stderr and 'Traceback' not in r.stderr)
    error = json.load(open(os.path.join(cards, 'error.png.meta.json'), encoding='utf-8'))
    check('meta.json 记着方舟的报错', error.get('http') == 400 and (error.get('error') or {}).get('code') == 'InvalidParameter')
    r = run(path('nopic.png'), '--size', '1024x1024', '--prompt', 'FAILNOPIC', *common)
    nopic = json.load(open(os.path.join(cards, 'nopic.png.meta.json'), encoding='utf-8')) if os.path.exists(os.path.join(cards, 'nopic.png.meta.json')) else {}
    check('回执里没有图(既没 url 也没 b64): 退出码 1、没有图、没有 traceback; meta.json 和台账照记(这一回花了钱)',
          r.returncode == 1 and not os.path.exists(path('nopic.png')) and 'Traceback' not in (r.stderr + r.stdout)
          and nopic.get('http') == 200 and 'neither url nor b64_json' in str(nopic.get('error')) and 'neither url nor b64_json' in r.stderr)
    r = run(path('nodl.png'), '--size', '1024x1024', '--prompt', 'FAILDL', *common)
    nodl = json.load(open(os.path.join(cards, 'nodl.png.meta.json'), encoding='utf-8')) if os.path.exists(os.path.join(cards, 'nodl.png.meta.json')) else {}
    check('图的链接取不下来(三遍都不行): 退出码 1、没有图、没有 traceback; 说回执留着(里面有图的链接), meta.json 和台账照记',
          r.returncode == 1 and not os.path.exists(path('nodl.png')) and 'Traceback' not in (r.stderr + r.stdout)
          and 'could not download' in r.stderr and "with the picture's link" in r.stderr and os.path.exists(os.path.join(cards, 'nodl.png.response.json'))
          and nodl.get('http') == 200 and 'could not download' in str(nodl.get('error')))
    calls_dl = len(SEEN)
    r = run(path('noprompt.png'), '--size', '1024x1024', '--prompt-file', path('no-such-file.txt'), *common)
    check('--prompt-file 指的文件没有: 拒绝(以前带着 traceback 退)', refused(r, 'No such file') and len(SEEN) == calls_dl)
    with open(path('corrupt.png'), 'wb') as handle:
        handle.write(b'this is not a picture')
    r = run(path('nocorrupt.png'), '--split-layers', '--ref', path('corrupt.png'), '--ledger', ledger, '--sidecar-dir', cards, '--url', url)
    check('要拆的图不是一张图: 拒绝(以前带着 traceback 退)', refused(r, 'identify image') and len(SEEN) == calls_dl)

    # ---------------------------------------------------------------- 图层拆分(--split-layers: 一张输入图 -> 底图 + 带透明通道的图层)
    # 输入图 2560x1440: 深灰的底, 红块在 (320, 480) ~ (1600, 1440), 绿块在 (1600, 0) ~ (2240, 480) —— 正好是假方舟回的底图和两个图层的边框(同尺寸, 不走缩放)
    scene = Image.new('RGB', (2560, 1440), (40, 40, 40))
    scene.paste((200, 30, 30), (320, 480, 1600, 1440))
    scene.paste((30, 200, 30), (1600, 0, 2240, 480))
    scene.save(path('scene.png'))
    before = open(path('scene.png'), 'rb').read()
    out = path('split.png')
    r = run(out, '--split-layers', '--ref', path('scene.png'), '--max-images', '3', '--prompt-file', path('prompt.txt'), *common)
    body = SEEN[-1]['body'] if SEEN else {}
    check('图层拆分: 退出码 0、没有 traceback', r.returncode == 0 and 'Traceback' not in (r.stderr + r.stdout))
    check('图层拆分: 底图存到 OUT.png(方舟回的第一张), 逐字节一样',
          os.path.isfile(out) and open(out, 'rb').read() == PICTURES['/base.png'])
    image = body.get('image')
    ok = isinstance(image, str) and image.startswith('data:image/png;base64,')
    if ok:
        sent = Image.open(io.BytesIO(base64.b64decode(image.partition(',')[2])))
    check('图层拆分: 要拆的图整个发过去(一个字符串, 不是数组; PNG; 不缩小: 还是 2560x1440)', ok and sent.size == (2560, 1440))
    check('图层拆分: layer_decomposition / max_images / size auto / 没有 background',
          body.get('layer_decomposition') is True and body.get('layer_decomposition_options') == {'max_images': 3}
          and body.get('size') == 'auto' and 'background' not in body)
    check('图层拆分: output_format / response_format / watermark 照常', body.get('output_format') == 'png'
          and body.get('response_format') == 'url' and body.get('watermark') is False)
    check('图层拆分: prompt 照发的', body.get('prompt') == '一张测试用的图：集市广场。')
    check('图层拆分: 每个图层一个文件(按 z_index 起名), 字节和方舟回的一样',
          os.path.isfile(path('split_layer_1.png')) and open(path('split_layer_1.png'), 'rb').read() == PICTURES['/layer_1.png']
          and os.path.isfile(path('split_layer_2.png')) and open(path('split_layer_2.png'), 'rb').read() == PICTURES['/layer_2.png'])
    manifest = json.load(open(path('split.layers.json'), encoding='utf-8')) if os.path.isfile(path('split.layers.json')) else {}
    layers = manifest.get('layers') or []
    check('layers.json: 图层按 z_index 从小到大(方舟是倒着给的), 记着文件 / 名字 / 描述 / 两个边框 / 底图 / 输入图 / 叠回去的那张',
          [layer.get('z_index') for layer in layers] == [1, 2] and [layer.get('file') for layer in layers] == ['split_layer_1.png', 'split_layer_2.png']
          and [layer.get('name') for layer in layers] == ['人物', '火苗'] and layers[0].get('description') == '红色的一块'
          and layers[0].get('absolute') == [320, 480, 1600, 1440] and layers[0].get('normalized') == [125, 333, 625, 1000]
          and layers[1].get('absolute') == [1600, 0, 2240, 480] and layers[1].get('pixels') == [320, 240]
          and manifest.get('base', {}).get('file') == 'split.png' and manifest.get('base', {}).get('pixels') == [2560, 1440]
          and manifest.get('input', {}).get('file') == path('scene.png') and manifest.get('stacked') == 'split.stacked.png')
    stacked = Image.open(path('split.stacked.png')).convert('RGB') if os.path.isfile(path('split.stacked.png')) else None
    check('stacked.png: 和底图一样大, 图层按边框贴回底图上(红的一块在它的边框里)',
          stacked is not None and stacked.size == (2560, 1440) and stacked.getpixel((960, 960)) == (200, 30, 30)
          and stacked.getpixel((329, 493)) == (200, 30, 30) and stacked.getpixel((1599, 1439)) == (200, 30, 30)
          and stacked.getpixel((319, 479)) == (40, 40, 40))
    check('stacked.png: 比边框小的图层放大到边框那么大再贴, 边框外面还是底图',
          stacked is not None and stacked.getpixel((1920, 240)) == (30, 200, 30) and stacked.getpixel((2239, 479)) == (30, 200, 30)
          and stacked.getpixel((1601, 1)) == (30, 200, 30) and stacked.getpixel((1599, 1)) == (40, 40, 40)
          and stacked.getpixel((0, 1439)) == (40, 40, 40))
    meta = json.load(open(os.path.join(cards, 'split.png.meta.json'), encoding='utf-8'))
    gap = meta.get('stacked vs input') or {}
    check('meta.json: 图层数 / 回了几张 / 叠回去和输入图比(这张假图叠回去应该和输入图一模一样)',
          meta.get('layers') == 2 and meta.get('pictures in the answer') == 3 and meta.get('pixels') == [2560, 1440]
          and gap.get('mean difference', 99) < 1 and gap.get('pixels over 24', 1) < 0.01)
    kept = json.load(open(os.path.join(cards, 'split.png.request.json'), encoding='utf-8'))
    check('request.json 里要拆的图只记路径, 不记 base64; 没有 background',
          kept.get('image') == {'file': path('scene.png')} and 'base64' not in json.dumps(kept)
          and 'background' not in kept and kept.get('layer_decomposition') is True)
    asked = json.loads(open(ledger, encoding='utf-8').read().splitlines()[-2])
    check('台账: 图层拆分算一次调用, asked 那一行记着 max_images', asked.get('asked') and asked.get('split') == {'max_images': 3}
          and asked.get('refs') == [path('scene.png')] and asked.get('size') == [2560, 1440])
    check('图层拆分: 磁盘上的输入图一个字节没动', open(path('scene.png'), 'rb').read() == before)
    written = ''.join(open(os.path.join(folder, name), encoding='utf-8', errors='replace').read()
                      for folder, _, names in os.walk(WORK) for name in names)
    check('图层拆分: key 没有落盘、也没有打印', KEY not in written and KEY not in (r.stdout + r.stderr))
    r = run(path('split_auto.png'), '--split-layers', '--ref', path('scene.png'), *common)
    check('图层拆分: 不给 prompt 也行(模型自己拆), max_images 不写就是 30', r.returncode == 0 and 'prompt' not in SEEN[-1]['body']
          and SEEN[-1]['body'].get('layer_decomposition_options') == {'max_images': 30} and 'Traceback' not in (r.stderr + r.stdout))

    # 图层拆分在发请求之前就拦住的
    calls = len(SEEN)
    Image.new('RGB', (2816, 1440), (40, 40, 40)).save(path('too_wide.png'))
    Image.new('RGB', (1024, 800), (40, 40, 40)).save(path('too_small.png'))
    Image.new('RGB', (2560, 1440), (40, 40, 40)).save(path('scene.bmp'))
    never_split = [path('never_split_%d.png' % i) for i in range(11)]
    cases = [
        (['--ref', path('scene.png'), '--ref', path('small.png')], 'exactly one'),
        ([], 'exactly one'),
        (['--ref', path('scene.png'), '--background', 'opaque'], '--background is not taken'),
        (['--ref', path('scene.png'), '--size', '2K'], 'auto only'),
        (['--ref', path('scene.png'), '--max-images', '1'], '2 to 100'),
        (['--ref', path('scene.png'), '--max-images', '101'], '2 to 100'),
        (['--ref', path('too_wide.png')], 'no side over 2560'),
        (['--ref', path('too_small.png')], 'at least 1280x720'),
        (['--ref', path('scene.bmp')], 'PNG or a JPEG'),
    ]
    for i, (extra, needle) in enumerate(cases):
        r = run(never_split[i], '--split-layers', '--prompt-file', path('prompt.txt'), *extra, *common)
        check('图层拆分 %s: 拒绝(%s), 方舟什么都没收到' % (' '.join(extra) or '没有 --ref', needle),
              refused(r, needle) and not os.path.exists(never_split[i]))
    r = run(never_split[9], '--size', '2560x1440', '--prompt-file', path('prompt.txt'), '--max-images', '3', *common)
    check('--max-images 不配 --split-layers: 拒绝', refused(r, '--max-images goes with --split-layers'))
    r = run(never_split[10], '--prompt-file', path('prompt.txt'), *common)
    check('普通出图不给 --size: 拒绝', refused(r, '--size is needed'))
    r = run(path('never_prompt.png'), '--size', '2560x1440', *common)
    check('普通出图不给 prompt: 拒绝', refused(r, 'prompt is empty') and not os.path.exists(path('never_prompt.png')))
    check('上面每一种都没往方舟发请求、也没落下图', len(SEEN) == calls
          and not any(os.path.exists(p) for p in never_split + [path('never_prompt.png')]))

    # 有一个图层拿不回来
    with open(path('failpart.txt'), 'w', encoding='utf-8') as handle:
        handle.write('FAILPART 图层拆分: 第二个图层拿不回来')
    r = run(path('half.png'), '--split-layers', '--ref', path('scene.png'), '--prompt-file', path('failpart.txt'), *common)
    meta_path = os.path.join(cards, 'half.png.meta.json')
    meta = json.load(open(meta_path, encoding='utf-8')) if os.path.isfile(meta_path) else {}
    check('图层拆分: 有一个图层拿不回来 -> 退出码 1、说得出是哪一个, 底图和拿回来的图层照存, 没有 traceback',
          r.returncode == 1 and 'layer 2 of the answer holds neither' in r.stderr and os.path.isfile(path('half.png'))
          and os.path.isfile(path('half_layer_1.png')) and not os.path.exists(path('half_layer_2.png'))
          and meta.get('layers') == 1 and 'layer 2 of the answer holds neither' in ' '.join(meta.get('errors', []))
          and 'Traceback' not in (r.stderr + r.stdout))

    # ---------------------------------------------------------------- 一次一张
    lock = open(os.path.splitext(ledger)[0] + '.lock', 'w')
    fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    calls = len(SEEN)
    r = run(never[-1], '--size', '2560x1440', '--prompt-file', path('prompt.txt'), *common)
    check('另一个调用正跑着(锁没松): 拒绝(退出码 3), 方舟没收到', r.returncode == 3 and 'another call is running' in r.stderr and len(SEEN) == calls)
    fcntl.flock(lock, fcntl.LOCK_UN)
    lock.close()

    # ---------------------------------------------------------------- 没有 key
    calls = len(SEEN)
    r = run(never[0], '--size', '2560x1440', '--prompt-file', path('prompt.txt'), *common, with_key=False)
    check('环境变量里没有 ARK_API_KEY: 说一句、退出码 2、什么都没发', r.returncode == 2 and 'ARK_API_KEY is not set' in r.stderr
          and len(SEEN) == calls and 'Traceback' not in r.stderr)

    SERVER.shutdown()
    shutil.rmtree(WORK)
    bad = [n for n, ok in PASSED if not ok]
    print('\n=== %d checks, %d failures === (%d 秒)' % (len(PASSED), len(bad), round(time.time() - started)))
    sys.exit(1 if bad else 0)


if __name__ == '__main__':
    main()
