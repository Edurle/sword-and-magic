#!/usr/bin/env python3
"""ark_image.py 的测试: 不调用真的生图模型——本机起一个假的方舟(收下请求、记下它长什么样、回一张这里画的小图),
核对发出去的请求、存下来的文件、和"一次一张 / 总数不超上限 / 单张不超 2K"这几条硬规矩是在发请求之前拦住的。要 Pillow。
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


def check(name, ok):
    PASSED.append((name, bool(ok)))
    print('%s %s' % ('PASS' if ok else 'FAIL', name))


class FakeArk(http.server.BaseHTTPRequestHandler):
    """只认两样: POST 生成(按 prompt 里有没有 FAIL400 决定回图还是报错), GET 取图。请求头里的 key 和请求体原样记进 SEEN"""

    def log_message(self, *args):
        pass

    def do_POST(self):
        raw = self.rfile.read(int(self.headers.get('Content-Length', 0)))
        SEEN.append({'path': self.path, 'auth': self.headers.get('Authorization'), 'body': json.loads(raw.decode('utf-8'))})
        prompt = SEEN[-1]['body'].get('prompt', '')
        if 'FAIL400' in prompt:
            answer, status = {'error': {'code': 'InvalidParameter', 'message': 'The size you asked for is rejected'}}, 400
        else:
            answer, status = {'model': 'fake', 'created': 1, 'data': [{'url': 'http://127.0.0.1:%d/picture.png' % SERVER.server_port,
                                                                      'size': '64x48'}], 'usage': {'generated_images': 1}}, 200
        out = json.dumps(answer).encode('utf-8')
        self.send_response(status)
        self.send_header('Content-Type', 'application/json')
        self.send_header('Content-Length', str(len(out)))
        self.end_headers()
        self.wfile.write(out)

    def do_GET(self):
        self.send_response(200)
        self.send_header('Content-Type', 'image/png')
        self.send_header('Content-Length', str(len(PICTURE)))
        self.end_headers()
        self.wfile.write(PICTURE)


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
    global SCRIPT, WORK, SERVER, PICTURE
    SCRIPT = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, 'ark_image.py')
    started = time.time()
    WORK = tempfile.mkdtemp(prefix='ark_image_test_')

    buffer = io.BytesIO()
    Image.new('RGBA', (64, 48), (30, 90, 200, 128)).save(buffer, format='PNG')
    PICTURE = buffer.getvalue()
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
