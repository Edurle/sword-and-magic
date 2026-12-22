#!/usr/bin/env python3
"""qwen_image.py 的测试: 不调用真的生图模型——替身 sd-cli 是这里写的一个小脚本(记下它收到的命令行、按 -W -H -b 画几张带透明通道的小图、
说几句 sd-cli 会说的话; 提示词里的词让它捣乱), 核对发给 sd-cli 的命令行、存下来的图和它旁边的记录文件、失败时说什么,
和"一次只跑一个 / 已有的图不覆盖 / 尺寸的规矩"这几条是在跑之前拦住的。要 Pillow。
用法: python3 tools/qwen_image_test.py [qwen_image.py 的路径]   (不给就是同目录的那一份; 临时文件放系统临时目录, 跑完删掉)"""
import fcntl
import json
import os
import shutil
import signal
import subprocess
import sys
import tempfile
import time

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
PASSED = []
WORK = ''
SCRIPT = ''
CLI = ''          # 替身 sd-cli
MODELS = ''       # 放模型文件的文件夹(四个空文件, 名字照真的那四个)
ENV = {}

FILES = ('qwen-image-2.1-turbo-Q4_K_M.gguf', 'qwen_image_2.1_vae_bf16.safetensors',
         'Qwen3-VL-8B-Instruct-UD-Q4_K_XL.gguf', 'mmproj-Qwen3VL-8B-Instruct-F16.gguf')

# 替身 sd-cli。提示词里的词决定它怎么捣乱: FAILOOM 说显存不够(退出码 1, 不写图); FAILNOFILE 退出码 0 但没写图;
# FAILEXIT 写了半张(空文件)之后退出码 3; FAKE_RGB 写没有透明通道的图; FAKE_HANG 不收尾。
FAKE = r'''#!/usr/bin/env python3
import json, os, sys, time
from PIL import Image, ImageDraw
argv = sys.argv[1:]
def value(flag):
    return argv[argv.index(flag) + 1] if flag in argv else None
with open(os.environ['FAKE_ARGV'], 'a', encoding='utf-8') as handle:
    handle.write(json.dumps({'argv': argv, 'cwd': os.getcwd()}) + '\n')
prompt, out = value('-p') or '', value('-o')
print('loading diffusion model... ', end='', flush=True)
print('done')
print('prompt: %s' % prompt)
if 'FAILOOM' in prompt:
    print('[E] CUDA error: out of memory (allocate)')
    sys.exit(1)
if 'FAKE_HANG' in prompt:
    open(os.environ['FAKE_ARGV'] + '.pid', 'w').write(str(os.getpid()))
    time.sleep(30)
w, h, b = int(value('-W')), int(value('-H')), int(value('-b'))
if 'FAILEXIT' in prompt:
    open(out % 0, 'wb').close()
    print('[E] generate failed: stopped on purpose')
    sys.exit(3)
mode = 'RGB' if 'FAKE_RGB' in prompt else 'RGBA'
if 'FAILNOFILE' not in prompt:
    for at in range(b):
        fill = (90, 160, 255, 255) if mode == 'RGBA' else (90, 160, 255)
        image = Image.new(mode, (w, h), (0, 0, 0, 0) if mode == 'RGBA' else (20, 30, 40))
        ImageDraw.Draw(image).ellipse((w // 4, h // 4, w * 3 // 4, h * 3 // 4), fill=fill)
        image.save(out % at)
steps = int(value('--steps'))
for step in range(1, steps + 1):
    print('\rstep %d/%d' % (step, steps), end='', flush=True)
print()
print('sampling completed, taking 1.2s')
print('saving image to %s' % (out % 0))
'''


def check(name, ok):
    PASSED.append((name, bool(ok)))
    print('%s %s' % ('PASS' if ok else 'FAIL', name))


def path(*parts):
    return os.path.join(WORK, *parts)


def read(name):
    with open(path(name), encoding='utf-8') as handle:
        return handle.read()


def seen():
    """替身收到的每一次命令行。"""
    if not os.path.exists(path('argv.jsonl')):
        return []
    with open(path('argv.jsonl'), encoding='utf-8') as handle:
        return [json.loads(line) for line in handle if line.strip()]


def after(argv, flag):
    return argv[argv.index(flag) + 1] if flag in argv else None


def run(*args):
    before = len(seen())
    r = subprocess.run([sys.executable, SCRIPT, *args], capture_output=True, text=True, env=ENV)
    r.fake_calls = len(seen()) - before
    return r


def leftovers():
    return [name for name in os.listdir(path('out')) if name.startswith('.qwen_image_tmp')]


def facts(name):
    with Image.open(path(name)) as picture:
        return picture.size, picture.mode


def main():
    global WORK, SCRIPT, CLI, MODELS, ENV
    if len(sys.argv) > 1 and not sys.argv[1].startswith('-'):
        SCRIPT = os.path.abspath(sys.argv[1])
    else:
        SCRIPT = os.path.join(HERE, 'qwen_image.py')
    started = time.time()
    WORK = tempfile.mkdtemp(prefix='qwen_image_test_')
    os.mkdir(path('out'))
    CLI = path('fake', 'sd-cli')
    os.mkdir(os.path.dirname(CLI))
    with open(CLI, 'w', encoding='utf-8') as handle:
        handle.write(FAKE)
    os.chmod(CLI, 0o755)
    MODELS = path('models')
    os.mkdir(MODELS)
    for name in FILES:
        open(os.path.join(MODELS, name), 'wb').close()
    # 环境变量也指向替身: 测试里就算漏了 --cli / --model-dir, 也碰不到真的 sd-cli 和真的模型
    ENV = dict(os.environ, SD_CLI=CLI, QWEN_MODEL_DIR=MODELS, FAKE_ARGV=path('argv.jsonl'))
    common = ['--lock', path('run.lock')]
    model = dict(zip(('diffusion', 'vae', 'llm', 'vision'), [os.path.join(MODELS, name) for name in FILES]))

    # ---------------------------------------------------------------- 默认的一次调用: 发给 sd-cli 的命令行
    out = path('out', 'slime.png')
    r = run(out, '--prompt', 'a blue slime', *common)
    argv = seen()[-1]['argv'] if seen() else []
    check('退出码 0', r.returncode == 0 and 'Traceback' not in r.stderr)
    check('模型四个文件在最前面: --diffusion-model / --vae / --llm / --llm_vision, 都是绝对路径',
          argv[:8] == ['--diffusion-model', model['diffusion'], '--vae', model['vae'], '--llm', model['llm'], '--llm_vision', model['vision']])
    check('不写 --size 时是 1024x1024; 种子 7; 8 步; cfg 1; euler; 预设 qwen-image-2.1-turbo 的 sigmas; 一次一张',
          after(argv, '-W') == '1024' and after(argv, '-H') == '1024' and after(argv, '-s') == '7' and after(argv, '--steps') == '8'
          and float(after(argv, '--cfg-scale')) == 1.0 and after(argv, '--sampling-method') == 'euler'
          and after(argv, '--sigmas') == 'qwen-image-2.1-turbo' and after(argv, '-b') == '1')
    check('给别的程序留 1.2 GiB(--max-vram -1.2); VAE 分块解码', after(argv, '--max-vram') == '-1.2' and '--vae-tiling' in argv)
    check('提示词原样跟在 -p 后面; 最后是 -o, 一个带 %03d 的临时名(不是 OUT)', after(argv, '-p') == 'a blue slime' and argv[-2] == '-o'
          and '%03d' in argv[-1] and 'slime' not in argv[-1])
    check('没说的就不发: -n / -r / -i / --mask / --strength / --scheduler / --offload-to-cpu',
          not any(flag in argv for flag in ('-n', '-r', '-i', '--mask', '--strength', '--scheduler', '--offload-to-cpu')))
    check('sd-cli 在 OUT 的文件夹里跑, -o 只带文件名', seen()[-1]['cwd'] == path('out') and '/' not in argv[-1])
    check('图落在 OUT.png: 要的尺寸、带透明通道', os.path.isfile(out) and facts('out/slime.png') == ((1024, 1024), 'RGBA'))
    check('没留临时文件', leftovers() == [])
    request = json.loads(read('out/slime.png.request.json'))
    check('slime.request.json: 提示词 / 尺寸 / 种子 / 模型的文件 / 整条命令行',
          request['prompt'] == 'a blue slime' and request['size'] == [1024, 1024] and request['seed'] == 7
          and request['model files'] == {'diffusion': model['diffusion'], 'vae': model['vae'], 'llm': model['llm'], 'llm_vision': model['vision']}
          and request['command'] == [CLI] + argv and request['out'] == [out])
    meta = json.loads(read('out/slime.png.meta.json'))
    picture = meta['pictures'][0] if meta['pictures'] else {}
    check('slime.meta.json: 退出码 0 / 秒数 / 图的尺寸和模式 / 全透明的像素数 / sampling 的用时 / 日志在哪儿',
          meta['exit'] == 0 and meta['seconds'] >= 0 and picture.get('pixels') == [1024, 1024] and picture.get('mode') == 'RGBA'
          and picture.get('transparent pixels', 0) > 0 and meta.get('sampling seconds') == 1.2 and meta['log'].endswith('slime.png.sdcli.log'))
    check('slime.sdcli.log 是 sd-cli 说的话', 'sampling completed, taking 1.2s' in read('out/slime.png.sdcli.log'))
    check('输出里说了存到了哪儿、多大、什么模式、sampling 用时、透明像素多少',
          'saved %s' % out in r.stdout and '1024x1024 RGBA' in r.stdout and '(sampling 1.2 s)' in r.stdout and 'transparent px' in r.stdout)

    # ---------------------------------------------------------------- 每个开关都到了命令行上
    run(path('out', 'flags.png'), '--size', '1536x1024', '--seed', '42', '--steps', '4', '--cfg', '2.5', '--method', 'euler_a',
        '--scheduler', 'discrete', '--sigmas', '14.6,7.8', '--negative', 'blurry', '--reserve', '2.5', '--offload-to-cpu',
        '--prompt', 'x', *common)
    argv = seen()[-1]['argv']
    check('--size / --seed / --steps / --cfg / --method / --scheduler / --sigmas / -n 都照给的发',
          (after(argv, '-W'), after(argv, '-H')) == ('1536', '1024') and after(argv, '-s') == '42' and after(argv, '--steps') == '4'
          and after(argv, '--cfg-scale') == '2.5' and after(argv, '--sampling-method') == 'euler_a' and after(argv, '--scheduler') == 'discrete'
          and after(argv, '--sigmas') == '14.6,7.8' and argv[argv.index('-p') + 1:argv.index('-p') + 4] == ['x', '-n', 'blurry'])
    check('--reserve 2.5 → --max-vram -2.5; --offload-to-cpu', after(argv, '--max-vram') == '-2.5' and '--offload-to-cpu' in argv)
    check('1536x1024 的图是这个尺寸', facts('out/flags.png') == ((1536, 1024), 'RGBA'))
    run(path('out', 'plain.png'), '--seed', '-1', '--reserve', '0', '--no-vae-tiling', '--sigmas', '', '--prompt', 'x', *common)
    argv = seen()[-1]['argv']
    check('--seed -1 照发(-1 = 让 sd-cli 自己挑)', after(argv, '-s') == '-1')
    check('--reserve 0 / --no-vae-tiling / --sigmas 空: --max-vram / --vae-tiling / --sigmas 都不发',
          not any(flag in argv for flag in ('--max-vram', '--vae-tiling', '--sigmas')))
    r = run(path('out', 'loud.png'), '--verbose', '--prompt', 'x', *common)
    check('--verbose: 跑之前把命令行打出来', r.returncode == 0 and CLI in r.stdout and '--diffusion-model' in r.stdout)

    # ---------------------------------------------------------------- 尺寸的规矩: 跑之前拦住
    for size, extra, why in (('1024x1000', [], 'each side of the size is a multiple of 32'),
                             ('2048x1024', [], 'no side over 1600 px'),
                             ('1600x1632', ['--max-side', '2048'], 'at most 2560000 pixels in total'),
                             ('4096x64', ['--max-side', '4096', '--max-pixels', '268435456'], 'no side over 2048 px is asked'),
                             ('abc', [], "size is written 宽x高")):
        r = run(path('out', 'bad.png'), '--size', size, '--prompt', 'x', *extra, *common)
        check('尺寸 %s%s: 拒绝(退出码 2), 说"%s", sd-cli 没被叫' % (size, ' (放宽上限之后)' if extra else '', why),
              r.returncode == 2 and why in r.stderr and r.fake_calls == 0 and not os.path.exists(path('out', 'bad.png')))
    r = run(path('out', 'big.png'), '--size', '2048x1024', '--max-side', '2048', '--max-pixels', '4194304', '--prompt', 'x', *common)
    check('2048x1024 放宽 --max-side / --max-pixels 之后可以', r.returncode == 0 and facts('out/big.png') == ((2048, 1024), 'RGBA'))
    r = run(path('out', 'square.png'), '--size', '1600x1600', '--prompt', 'x', *common)
    check('1600x1600 是默认上限之内的', r.returncode == 0 and facts('out/square.png') == ((1600, 1600), 'RGBA'))

    # ---------------------------------------------------------------- 提示词
    with open(path('prompt.txt'), 'w', encoding='utf-8') as handle:
        handle.write('  一团火\n\n')
    r = run(path('out', 'file.png'), '--prompt-file', path('prompt.txt'), *common)
    check('--prompt-file: 读文件, 首尾的空白去掉', r.returncode == 0 and after(seen()[-1]['argv'], '-p') == '一团火')
    r = run(path('out', 'both.png'), '--prompt', 'a', '--prompt-file', path('prompt.txt'), *common)
    check('--prompt 和 --prompt-file 一起给: 退出码 2, sd-cli 没被叫', r.returncode == 2 and 'not allowed with argument' in r.stderr and r.fake_calls == 0)
    r = run(path('out', 'none.png'), *common)
    check('不给提示词: 退出码 2, sd-cli 没被叫', r.returncode == 2 and r.fake_calls == 0)
    open(path('empty.txt'), 'w').close()
    r = run(path('out', 'empty.png'), '--prompt-file', path('empty.txt'), *common)
    check('空的提示词: 拒绝, sd-cli 没被叫', r.returncode == 2 and 'the prompt is empty' in r.stderr and r.fake_calls == 0)
    r = run(path('out', 'gone.png'), '--prompt-file', path('no-such-file.txt'), *common)
    check('提示词文件不在: 拒绝, sd-cli 没被叫', r.returncode == 2 and 'refused' in r.stderr and r.fake_calls == 0)

    # ---------------------------------------------------------------- 参考图
    for name in ('ref_a.png', 'ref_b.png', 'base.png', 'mask.png'):
        Image.new('RGBA', (64, 64), (10, 200, 10, 255)).save(path(name))
    Image.new('RGBA', (128, 64), (255, 255, 255, 255)).save(path('mask_wide.png'))
    Image.new('RGBA', (100, 100), (255, 255, 255, 255)).save(path('base_odd.png'))
    r = run(path('out', 'refs.png'), '--size', '64x64', '--ref', path('ref_a.png'), '--ref', path('ref_b.png'), '--prompt', 'x', *common)
    argv = seen()[-1]['argv']
    check('两张参考图: -r 两次, 绝对路径, 按给的次序, 排在 -W 前面',
          r.returncode == 0 and [argv[i + 1] for i, a in enumerate(argv) if a == '-r'] == [path('ref_a.png'), path('ref_b.png')]
          and argv.index('-r') < argv.index('-W') and '2 reference picture(s)' in r.stdout)
    r = run(path('out', 'norefs.png'), '--size', '64x64', '--ref', path('no-such.png'), '--prompt', 'x', *common)
    check('参考图不在: 拒绝, sd-cli 没被叫', r.returncode == 2 and 'does not exist' in r.stderr and r.fake_calls == 0)

    # ---------------------------------------------------------------- 从一张图开始改 / 蒙版
    r = run(path('out', 'edit.png'), '--init', path('base.png'), '--strength', '0.8', '--prompt', 'x', *common)
    argv = seen()[-1]['argv']
    check('--init 不给 --size: 尺寸取那张图的(64x64); -i 绝对路径 + --strength 0.8, 排在 -W 前面',
          r.returncode == 0 and (after(argv, '-W'), after(argv, '-H')) == ('64', '64') and after(argv, '-i') == path('base.png')
          and after(argv, '--strength') == '0.8' and argv.index('-i') < argv.index('-W') and 'from a picture' in r.stdout
          and facts('out/edit.png') == ((64, 64), 'RGBA'))
    r = run(path('out', 'edit1.png'), '--init', path('base.png'), '--prompt', 'x', *common)
    check('--init 不给 --strength: 1', r.returncode == 0 and after(seen()[-1]['argv'], '--strength') == '1')
    r = run(path('out', 'paint.png'), '--init', path('base.png'), '--mask', path('mask.png'), '--prompt', 'x', *common)
    argv = seen()[-1]['argv']
    check('--mask 和 --init 一样大: --mask 绝对路径, 排在 -W 前面',
          r.returncode == 0 and after(argv, '--mask') == path('mask.png') and argv.index('--mask') < argv.index('-W'))
    r = run(path('out', 'paint2.png'), '--init', path('base.png'), '--mask', path('mask_wide.png'), '--prompt', 'x', *common)
    check('蒙版和要的尺寸不一样大: 拒绝, sd-cli 没被叫', r.returncode == 2 and 'the mask is 128x64' in r.stderr and r.fake_calls == 0)
    r = run(path('out', 'paint3.png'), '--mask', path('mask.png'), '--prompt', 'x', *common)
    check('只给 --mask 不给 --init: 拒绝', r.returncode == 2 and 'give --init too' in r.stderr and r.fake_calls == 0)
    r = run(path('out', 'odd.png'), '--init', path('base_odd.png'), '--prompt', 'x', *common)
    check('开始改的图不是 32 的倍数(100x100): 拒绝, 让说 --size', r.returncode == 2 and 'say --size' in r.stderr and r.fake_calls == 0)
    r = run(path('out', 'odd2.png'), '--init', path('base_odd.png'), '--size', '64x64', '--prompt', 'x', *common)
    check('同上, 说了 --size 就行', r.returncode == 0 and (after(seen()[-1]['argv'], '-W'), after(seen()[-1]['argv'], '-H')) == ('64', '64'))
    r = run(path('out', 'gone.png'), '--init', path('no-such.png'), '--prompt', 'x', *common)
    check('--init 的图不在: 拒绝', r.returncode == 2 and 'does not exist' in r.stderr and r.fake_calls == 0)
    for strength in ('0', '1.5'):
        r = run(path('out', 'strength.png'), '--init', path('base.png'), '--strength', strength, '--prompt', 'x', *common)
        check('--strength %s: 拒绝' % strength, r.returncode == 2 and '--strength lies' in r.stderr and r.fake_calls == 0)
    r = run(path('out', 'zero.png'), '--count', '0', '--prompt', 'x', *common)
    check('--count 0: 拒绝', r.returncode == 2 and '--count is at least 1' in r.stderr and r.fake_calls == 0)
    r = run(path('out', 'zero.png'), '--steps', '0', '--prompt', 'x', *common)
    check('--steps 0: 拒绝', r.returncode == 2 and '--steps is at least 1' in r.stderr and r.fake_calls == 0)

    # ---------------------------------------------------------------- 一次出几张
    r = run(path('out', 'many.png'), '--count', '3', '--size', '64x64', '--prompt', 'x', *common)
    names = ['many-%d.png' % at for at in (1, 2, 3)]
    check('--count 3: -b 3; 出 NAME-1.png ~ NAME-3.png, 没有 NAME.png',
          r.returncode == 0 and after(seen()[-1]['argv'], '-b') == '3' and all(os.path.isfile(path('out', n)) for n in names)
          and not os.path.exists(path('out', 'many.png')) and r.stdout.count('saved') == 3)
    check('多张的: 记录文件写全三张, 没留临时文件',
          [p['file'] for p in json.loads(read('out/many.png.meta.json'))['pictures']] == [path('out', n) for n in names] and leftovers() == [])
    r = run(path('out', 'many.png'), '--count', '3', '--prompt', 'x', *common)
    check('多张的已经有同名 的: 拒绝, 一张都不覆盖', r.returncode == 2 and 'already exists' in r.stderr and r.fake_calls == 0)

    # ---------------------------------------------------------------- 已有的图不覆盖; 一次只跑一个
    calls = len(seen())
    r = run(path('out', 'slime.png'), '--prompt', 'a blue slime', *common)
    check('OUT 已经有了: 拒绝(退出码 2), sd-cli 没被叫, 图还是原来那张',
          r.returncode == 2 and 'already exists' in r.stderr and r.fake_calls == 0 and facts('out/slime.png') == ((1024, 1024), 'RGBA'))
    lock = open(path('run.lock'), 'w')
    fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    r = run(path('out', 'locked.png'), '--prompt', 'x', *common)
    check('另一个调用正跑着(锁没松): 拒绝(退出码 3), sd-cli 没被叫', r.returncode == 3 and 'another run is going' in r.stderr and r.fake_calls == 0)
    fcntl.flock(lock, fcntl.LOCK_UN)
    lock.close()
    r = run(path('out', 'unlocked.png'), '--size', '64x64', '--prompt', 'x', *common)
    check('锁松了就能跑', r.returncode == 0 and len(seen()) == calls + 1)

    # ---------------------------------------------------------------- sd-cli 出事的时候
    r = run(path('out', 'oom.png'), '--prompt', 'FAILOOM', *common)
    meta_path = path('out/oom.png.meta.json')
    check('显存不够(退出码 1, 没写图): 退出码 1, 说是退出码几, 带出 [E] 那一行, 没有 OUT, 记录里写着错在哪',
          r.returncode == 1 and 'failed: sd-cli exited with status 1' in r.stderr and '[E] CUDA error: out of memory' in r.stderr
          and not os.path.exists(path('out', 'oom.png')) and leftovers() == []
          and os.path.isfile(meta_path) and json.loads(read('out/oom.png.meta.json'))['error'] == 'sd-cli exited with status 1')
    r = run(path('out', 'oom2.png'), '--no-vae-tiling', '--prompt', 'FAILOOM', *common)
    check('显存不够、又没分块解码: 多说一句 --vae-tiling', r.returncode == 1 and '--vae-tiling' in r.stderr)
    r = run(path('out', 'nothing.png'), '--prompt', 'FAILNOFILE', *common)
    check('退出码 0 但没写图: 退出码 1, 说写了几张', r.returncode == 1 and 'wrote 0 picture(s), 1 were asked for' in r.stderr
          and not os.path.exists(path('out', 'nothing.png')))
    r = run(path('out', 'half.png'), '--prompt', 'FAILEXIT', *common)
    check('写到一半退了(退出码 3): 退出码 1, 半张的临时文件也清掉', r.returncode == 1 and 'status 3' in r.stderr and leftovers() == []
          and not os.path.exists(path('out', 'half.png')))
    r = run(path('out', 'hang.png'), '--timeout', '2', '--prompt', 'FAKE_HANG', *common)
    check('跑了 --timeout 秒还不收尾: 停掉它, 退出码 1, 没有 OUT', r.returncode == 1 and 'did not end in 2 s and was stopped' in r.stderr
          and not os.path.exists(path('out', 'hang.png')) and leftovers() == [])
    # 被 SIGTERM / SIGINT 停掉: sd-cli 跟着结束(不留在显卡上), 退出码 4, 没有 OUT
    os.remove(path('argv.jsonl.pid'))   # 上面 --timeout 那一回替身也留下了自己的 pid: 等的是这一回的
    proc = subprocess.Popen([sys.executable, SCRIPT, path('out', 'stopped.png'), '--prompt', 'FAKE_HANG', '--timeout', '60', *common],
                            stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, env=ENV)
    waited = 0.0
    while not os.path.exists(path('argv.jsonl.pid')) and proc.poll() is None and waited < 20:
        time.sleep(0.1)
        waited += 0.1
    fake_pid = int(read('argv.jsonl.pid')) if os.path.exists(path('argv.jsonl.pid')) else 0
    proc.send_signal(signal.SIGTERM)
    ended = True
    try:
        out, err = proc.communicate(timeout=20)
    except subprocess.TimeoutExpired:
        # 工具 20 秒还没退 = sd-cli 没被它结束掉、它自己还在等(替身要睡 30 秒): 把两个都收掉, 下面那一条按不成立报
        # (不带着异常退: 汇总行照出、临时目录照清)
        ended = False
        proc.kill()
        proc.communicate()
        out, err = '', ''
        try:
            os.kill(fake_pid, signal.SIGKILL)
        except OSError:
            pass
    gone = False
    for _ in range(50):
        try:
            os.kill(fake_pid, 0)
        except OSError:
            gone = True
            break
        time.sleep(0.1)
    check('被 SIGTERM 停掉: 退出码 4、sd-cli 跟着结束(不留在显卡上)、没有 OUT、没有 traceback',
          ended and proc.returncode == 4 and fake_pid > 0 and gone and not os.path.exists(path('out', 'stopped.png')) and 'Traceback' not in err
          and 'stopped (SIGTERM)' in err)
    # 已经有一个 sd-cli 在跑(谁起的都一样): 拒绝, 不起第二个
    os.mkdir(path('fake2'))
    sleeper = path('fake2', 'sd-cli')
    shutil.copy('/bin/sleep', sleeper)   # 可执行文件叫 sd-cli, /proc/<pid>/comm 也就是 sd-cli
    other = subprocess.Popen([sleeper, '30'])
    time.sleep(0.3)
    try:
        r = run(path('out', 'second.png'), '--prompt', 'x', *common)
        check('已经有一个 sd-cli 在跑(不管是谁起的): 拒绝(退出码 3), 不起第二个', r.returncode == 3 and 'is going already' in r.stderr and r.fake_calls == 0)
    finally:
        other.kill()
        other.wait()
    r = run(path('out', 'nocli.png'), '--cli', path('no', 'sd-cli'), '--prompt', 'x', *common)
    check('说了 --cli 可那儿没有: 拒绝', r.returncode == 2 and 'sd-cli is not at' in r.stderr and r.fake_calls == 0)

    # ---------------------------------------------------------------- 这台机器上的路径不写在仓库里(仓库是公开的): 没说就拒绝
    bare = {name: value for name, value in ENV.items() if name not in ('QWEN_MODEL_DIR', 'SD_CLI')}   # 那两个环境变量都拿掉
    only_python = os.path.dirname(sys.executable)   # PATH 上只有 python(替身的 #! 要用), 没有 sd-cli

    def bare_run(*args, env=None):
        """不带那两个环境变量跑一回(env 再换掉别的)。"""
        before = len(seen())
        r = subprocess.run([sys.executable, SCRIPT, *args], capture_output=True, text=True, env=env or bare)
        r.fake_calls = len(seen()) - before
        return r

    r = bare_run(path('out', 'unsaid.png'), '--size', '64x64', '--cli', CLI, '--prompt', 'x', *common)
    check('模型的文件夹没说(--model-dir / QWEN_MODEL_DIR 都没有): 拒绝, 退出码 2, 说这两个办法, sd-cli 没被叫',
          r.returncode == 2 and "the model's folder is not said" in r.stderr and '--model-dir' in r.stderr and 'QWEN_MODEL_DIR' in r.stderr
          and r.fake_calls == 0)
    r = bare_run(path('out', 'allsaid.png'), '--size', '64x64', '--cli', CLI, '--diffusion', model['diffusion'], '--vae', model['vae'],
                 '--llm', model['llm'], '--llm-vision', model['vision'], '--prompt', 'x', *common)
    check('四个文件都自己说了: 不用文件夹, 照样出', r.returncode == 0 and os.path.isfile(path('out', 'allsaid.png')) and r.fake_calls == 1)
    r = bare_run(path('out', 'nowhere.png'), '--size', '64x64', '--model-dir', MODELS, '--prompt', 'x', *common, env=dict(bare, PATH=only_python))
    check('sd-cli 没说、PATH 上也没有: 拒绝, 退出码 2, 说 --cli 或 SD_CLI, sd-cli 没被叫',
          r.returncode == 2 and 'sd-cli is nowhere' in r.stderr and 'SD_CLI' in r.stderr and r.fake_calls == 0)

    # ---------------------------------------------------------------- 没有透明通道的图
    r = run(path('out', 'flat.png'), '--size', '64x64', '--prompt', 'FAKE_RGB', *common)
    meta = json.loads(read('out/flat.png.meta.json'))
    check('出来的图没有透明通道: 照样存, 输出里提醒一句(透明要在提示词里要), 记录里模式是 RGB、透明像素 0',
          r.returncode == 0 and facts('out/flat.png') == ((64, 64), 'RGB') and 'no alpha channel' in r.stdout
          and meta['pictures'][0]['mode'] == 'RGB' and meta['pictures'][0]['transparent pixels'] == 0
          and 'transparent px' not in r.stdout)

    # ---------------------------------------------------------------- 模型的文件: 换地方、换一个、少了
    os.mkdir(path('empty'))
    r = run(path('out', 'nomodel.png'), '--model-dir', path('empty'), '--prompt', 'x', *common)
    check('模型的文件夹里没有文件: 拒绝, 说少的是哪一个', r.returncode == 2 and "the model's diffusion is not there" in r.stderr and r.fake_calls == 0)
    shutil.copy(model['vae'], path('other_vae.safetensors'))
    r = run(path('out', 'othervae.png'), '--size', '64x64', '--vae', path('other_vae.safetensors'), '--prompt', 'x', *common)
    check('--vae 换一个文件: 命令行上是它', r.returncode == 0 and after(seen()[-1]['argv'], '--vae') == path('other_vae.safetensors'))
    r = run(path('out', 'badcount.png'), '--count', 'abc', '--prompt', 'x', *common)
    check('--count 不是一个数: 退出码 2', r.returncode == 2 and r.fake_calls == 0)

    # ---------------------------------------------------------------- 记录文件放到别处
    r = run(path('out', 'away.png'), '--size', '64x64', '--sidecar-dir', path('side'), '--prompt', 'x', *common)
    check('--sidecar-dir: 图在 OUT 那儿, 三个记录文件在那个文件夹里',
          r.returncode == 0 and os.path.isfile(path('out', 'away.png'))
          and all(os.path.isfile(path('side', n)) for n in ('away.png.request.json', 'away.png.meta.json', 'away.png.sdcli.log'))
          and not any(n.startswith('away.png.') and n.endswith('.json') for n in os.listdir(path('out'))))

    shutil.rmtree(WORK)
    bad = [n for n, ok in PASSED if not ok]
    print('\n=== %d checks, %d failures === (%d 秒)' % (len(PASSED), len(bad), round(time.time() - started)))
    sys.exit(1 if bad else 0)


if __name__ == '__main__':
    main()
