#!/usr/bin/env python3
"""anim_image.py 的测试: 不调用真的生图模型——替身 sd-cli 是这里写的一个小脚本(记下它收到的命令行、按 -W -H -b 画几张小图、
说几句 sd-cli 会说的话; 提示词里的词让它捣乱), 机器的读数(显存 / 可用内存 / 有没有别的 sd-cli / sd-cli 自己的内存)也换成
从一个临时文件夹读的假读数——所以"资源不够的时候确实拒绝"和"出图中途越线就杀"都是在这儿试的, 碰不到真的显卡和内存。
核对发给 sd-cli 的命令行、存下来的图和它旁边的三个记录文件、安全线(小图 / 大图两条线、再查三次)、看门狗的四条线、
失败时说什么、一次只跑一个 / 已有的图不覆盖 / 尺寸的规矩。要 Pillow。
用法: python3 tools/anim_image_test.py [anim_image.py 的路径]   (不给就是同目录的那一份; 临时文件放系统临时目录, 跑完删掉)"""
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
MODEL = ''        # 模型的文件(一个空文件, 名字照真的那一个)
STAT = ''         # 假读数的文件夹
HOOK = ''         # 读假读数的模块
ENV = {}

MODEL_NAME = 'animagine-xl-4.0-Q8_0.gguf'
NEGATIVE = ("lowres, bad anatomy, bad hands, text, error, missing finger, extra digits, fewer digits, cropped, "
            "worst quality, low quality, low score, bad score, average score, signature, watermark, username, blurry")

# 假读数: 每个读数是 STAT 文件夹里的一个文本文件(gpu_used / avail / swap_total / swap_free / swap_proc / other_sdcli / sdcli_pid / sdcli_vram)。
# 写着逗号隔开的几个数 = 第 n 次读拿到第 n 个(最后一个一直有效): "3000,1200" 是头一回读到 3000、之后都是 1200。写着 none = 读不到。
HOOK_SOURCE = r'''import os
FAKE = os.environ['FAKE_STAT']
CALLS = {}


def number(name, default=None):
    try:
        with open(os.path.join(FAKE, name)) as handle:
            text = handle.read().strip()
    except OSError:
        return default
    if not text or text == 'none':
        return None
    parts = [part for part in text.replace('\n', ',').split(',') if part.strip()]
    try:
        numbers = [float(part) for part in parts]
    except ValueError:                       # 替身正写着一半
        return default
    if len(numbers) > 1:
        at = CALLS.get(name, 0)
        CALLS[name] = at + 1
        return numbers[min(at, len(numbers) - 1)]
    return numbers[0]


def gpu():
    return number('gpu_used', 1200.0)


def gpu_process():
    pid = number('sdcli_pid')
    return {int(pid): number('sdcli_vram', 4500.0)} if pid else {}


def meminfo():
    return {'MemAvailable': number('avail', 24000.0), 'SwapTotal': number('swap_total', 0.0),
            'SwapFree': number('swap_free', 0.0)}


def sdcli_running():
    pid = number('other_sdcli')
    return int(pid) if pid else None


def proc_status(pid):
    return {'VmRSS': number('rss', 1200.0), 'VmHWM': number('rss', 1300.0), 'VmSwap': number('swap_proc', 0.0)}
'''

# 替身 sd-cli。提示词里的词决定它怎么捣乱: FAILOOM 说显存不够(退出码 1, 不写图); FAILNOFILE 退出码 0 但没写图;
# FAILEXIT 写了半张(空文件)之后退出码 3; FAKE_HANG 不收尾; RISE_GPU / DROP_AVAIL / SWAP 出到一半把一项读数推过线
# (整卡显存 / 可用内存 / sd-cli 被换出去的内存), 然后不收尾——等看门狗来杀; ALWAYS_RISE 每回都这样, KILL_ONCE_某词 只头一回这样(anim_queue_test.py 用);
# HIGH_AFTER / STAY_2000 是出完之后显卡的读数停在高处。一次多张(-b N)时写 名字_0.png 起。
FAKE = r'''#!/usr/bin/env python3
import json, os, sys, time
from PIL import Image, ImageDraw
argv = sys.argv[1:]
def value(flag):
    return argv[argv.index(flag) + 1] if flag in argv else None
stat = os.environ['FAKE_STAT']
def say(name, text):
    with open(os.path.join(stat, name), 'w') as handle:
        handle.write(str(text))
say('sdcli_pid', os.getpid())
say('sdcli_vram', 4500)
print('sampling started: method=euler_a, steps=%s' % value('--steps'), flush=True)
time.sleep(0.6)      # 模型加载 + 采样: 让看门狗采到带 pid 的样
with open(os.environ['FAKE_ARGV'], 'a', encoding='utf-8') as handle:
    handle.write(json.dumps({'argv': argv, 'cwd': os.getcwd()}) + '\n')
prompt, out = value('-p') or '', value('-o')
print('loading diffusion model... ', end='', flush=True)
print('done')
print('prompt: %s' % prompt)
if 'FAILOOM' in prompt:
    print('[E] CUDA error: out of memory (allocate)')
    sys.exit(1)
# 推过线之前先分出一个子进程, 2 秒后把读数写回去(真显卡上被杀之后驱动会收回显存)
def release(name, good):
    if os.fork() == 0:
        os.setsid()                    # 离开进程组: 不然看门狗 killpg 的时候连它一起杀了, 读数就回不去
        time.sleep(2.0)
        say(name, good)
        os._exit(0)
hang = 'FAKE_HANG' in prompt
for word, name, bad, good in (('RISE_GPU', 'gpu_used', 7900, 1200), ('ALWAYS_RISE', 'gpu_used', 7900, 1200),
                              ('DROP_AVAIL', 'avail', 5500, 24000), ('SWAP', 'swap_proc', 2000, 0)):
    if word in prompt:
        release(name, good)
        time.sleep(1.2)
        say(name, bad)
        hang = True
for token in [w for w in prompt.split() if w.startswith('KILL_ONCE_')]:    # 头一回被杀, 再排一次就好好出
    marker = os.path.join(stat, 'killed_' + token)
    if not os.path.exists(marker):
        open(marker, 'w').close()
        release('gpu_used', 1200)
        time.sleep(1.2)
        say('gpu_used', 7900)
        hang = True
if 'HIGH_AFTER' in prompt:                                                   # 出完之后显卡还高一阵(队列要等它回去)
    release('gpu_used', 1200)
if hang:
    time.sleep(30)
w, h = int(value('-W')), int(value('-H'))
batch = int(value('-b') or 1)
if 'FAILEXIT' in prompt:
    open(out, 'wb').close()
    print('[E] generate failed: stopped on purpose')
    sys.exit(3)
mode = 'RGBA' if 'FAKE_RGBA' in prompt else 'RGB'
if 'FAILNOFILE' not in prompt:
    scale = float(value('--hires-scale') or 1) if '--hires' in argv else 1
    stem, suffix = os.path.splitext(out)
    names = [out] if '-b' not in argv else ['%s_%d%s' % (stem, at, suffix) for at in range(batch)]
    for name in names:
        image = Image.new(mode, (int(w * scale), int(h * scale)), (0, 0, 0, 0) if mode == 'RGBA' else (250, 250, 250))
        ImageDraw.Draw(image).ellipse((w // 4, h // 4, w * 3 // 4, h * 3 // 4), fill=(90, 160, 255, 255) if mode == 'RGBA' else (90, 160, 255))
        image.save(name)
for step in range(1, int(value('--steps')) + 1):
    print('\rstep %d/%s' % (step, value('--steps')), end='', flush=True)
print()
print('sampling completed, taking 1.2s')
if '--hires' in argv:
    print('sampling started: method=euler_a, steps=10')
    print('sampling completed, taking 0.4s')
print('saving image to %s' % out)
if 'HIGH_AFTER' in prompt:
    say('gpu_used', 5000)
if 'STAY_2000' in prompt:                                                    # 出完之后显卡停在 2000(小图能出、大图不能)
    say('gpu_used', 2000)
'''


def check(name, ok):
    PASSED.append((name, bool(ok)))
    print('%s %s' % ('PASS' if ok else 'FAIL', name))


def path(*parts):
    return os.path.join(WORK, *parts)


def read(name):
    with open(path(name), encoding='utf-8') as handle:
        return handle.read()


def load(name):
    return json.loads(read(name))


def stat(name, text=None):
    """写一项假读数(不给文字 = 删掉它, 回到默认)。"""
    target = os.path.join(STAT, name)
    if text is None:
        if os.path.exists(target):
            os.remove(target)
    else:
        with open(target, 'w') as handle:
            handle.write(str(text))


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
    return [name for name in os.listdir(path('out')) if name.startswith('.anim_image_tmp')]


def facts(name):
    with Image.open(path(name)) as picture:
        return picture.size, picture.mode


def fake_alive():
    """替身 sd-cli 还在不在(按它自己写下的 pid)。"""
    try:
        pid = int(open(os.path.join(STAT, 'sdcli_pid')).read())
    except (OSError, ValueError):
        return False
    return os.path.exists('/proc/%d' % pid)


def main():
    global WORK, SCRIPT, CLI, MODEL, STAT, HOOK, ENV
    if len(sys.argv) > 1 and not sys.argv[1].startswith('-'):
        SCRIPT = os.path.abspath(sys.argv[1])
    else:
        SCRIPT = os.path.join(HERE, 'anim_image.py')
    started = time.time()
    WORK = tempfile.mkdtemp(prefix='anim_image_test_')
    os.mkdir(path('out'))
    CLI = path('fake', 'sd-cli')
    os.mkdir(os.path.dirname(CLI))
    with open(CLI, 'w', encoding='utf-8') as handle:
        handle.write(FAKE)
    os.chmod(CLI, 0o755)
    MODELS = path('models')
    os.mkdir(MODELS)
    MODEL = os.path.join(MODELS, MODEL_NAME)
    open(MODEL, 'wb').close()
    STAT = path('stat')
    os.mkdir(STAT)
    HOOK = path('fake', 'stat_hook.py')
    with open(HOOK, 'w', encoding='utf-8') as handle:
        handle.write(HOOK_SOURCE)
    # 环境变量也指向替身: 测试里就算漏了 --cli / --model / --stat, 也碰不到真的 sd-cli、真的模型和真的显卡
    ENV = dict(os.environ, SD_CLI=CLI, ANIM_MODEL=MODEL, ANIM_STAT=HOOK, FAKE_ARGV=path('argv.jsonl'), FAKE_STAT=STAT)
    common = ['--lock', path('run.lock'), '--wait', '0']
    sidecars = ('request.json', 'sdcli.log', 'usage.json')

    # ---------------------------------------------------------------- 默认的一次调用: 发给 sd-cli 的命令行
    out = path('out', 'slime.png')
    r = run(out, '--prompt', 'no humans, slime', *common)
    argv = seen()[-1]['argv'] if seen() else []
    check('退出码 0', r.returncode == 0 and 'Traceback' not in r.stderr)
    check('最前面是 -M img_gen -m 模型(一个 GGUF, 绝对路径)',
          argv[:4] == ['-M', 'img_gen', '-m', MODEL] and seen()[-1]['cwd'] == path('out'))
    check('不写 --size 时是 1024x1024; 种子 7; 28 步; cfg 5; euler_a; VAE 分块解码; 一次一张',
          (after(argv, '-W'), after(argv, '-H')) == ('1024', '1024') and after(argv, '-s') == '7' and after(argv, '--steps') == '28'
          and float(after(argv, '--cfg-scale')) == 5.0 and after(argv, '--sampling-method') == 'euler_a'
          and '--vae-tiling' in argv and '-b' not in argv)
    check('负面词默认是模型自己推荐的那一串, 跟在 -n 后面', after(argv, '-n') == NEGATIVE)
    check('提示词原样跟在 -p 后面; 最后是 -o, 一个临时名(不是 OUT), 只带文件名',
          after(argv, '-p') == 'no humans, slime' and argv[-2] == '-o' and '.anim_image_tmp-' in argv[-1]
          and 'slime' not in argv[-1] and '/' not in argv[-1])
    check('没说的就不发: -i / --strength / --hires / --circular / --max-vram / --offload-to-cpu / --extra 的东西',
          not any(flag in argv for flag in ('-i', '--strength', '--hires', '--circular', '--max-vram', '--offload-to-cpu')))
    check('图落在 OUT.png: 要的尺寸、RGB(这个模型出的图没有透明通道), 没留临时文件',
          os.path.isfile(out) and facts('out/slime.png') == ((1024, 1024), 'RGB') and leftovers() == [])
    request = load('out/slime.png.request.json')
    check('slime.png.request.json: 提示词 / 负面词 / 尺寸 / 种子 / 模型 / 整条命令行 / 用的是小图那条线',
          request['prompt'] == 'no humans, slime' and request['negative'] == NEGATIVE and request['size'] == [1024, 1024]
          and request['seed'] == 7 and request['model file'] == MODEL and request['command'] == [CLI] + argv
          and request['line applied'] == 2300 and request['out'] == [out])
    usage = load('out/slime.png.usage.json')
    top = usage['summary']
    check('slime.png.usage.json: 退出码 0 / 秒数 / 出图前整卡 1200 / 峰值 / sd-cli 自己 4500 / 可用内存最低 / 没被杀 / 图的尺寸',
          top['exit'] == 0 and top['seconds'] >= 0 and top['gpu used before MiB'] == 1200.0 and top['gpu used peak MiB (whole card)'] == 1200.0
          and top['sd-cli vram peak MiB'] == 4500.0 and top['sd-cli RSS peak MiB (VmHWM)'] == 1300.0
          and top['MemAvailable min MiB'] == 24000.0 and top['stopped'] is None and top['pictures'][0]['pixels'] == [1024, 1024]
          and top['sampling seconds'] == 1.2)
    check('usage.json 里每 0.5 秒的采样都在(时刻 / 显卡 / 可用内存 / sd-cli 的内存 / 阶段)',
          usage['samples'] and all(key in usage['samples'][0] for key in ('t', 'gpu used', 'MemAvailable', 'VmRSS', 'sd-cli vram', 'phase'))
          and top['phases'] and top['phases'][0]['phase'] == '1 load + text encoding'
          and top['phases'][-1]['phase'] == '2 sampling 1' and top['phases'][-1]['sd-cli vram peak MiB'] == 4500.0)
    check('slime.png.sdcli.log 是 sd-cli 说的话', 'sampling completed, taking 1.2s' in read('out/slime.png.sdcli.log'))
    check('输出里说了存到了哪儿、多大、sampling 用时、显卡从多少到多少',
          'saved %s' % out in r.stdout and '1024x1024 RGB' in r.stdout and '(sampling 1.2 s)' in r.stdout
          and 'card 1200.0 -> 1200.0 MB (sd-cli 4500.0 MB at its peak)' in r.stdout)

    # ---------------------------------------------------------------- 每个开关都到了命令行上
    run(path('out', 'flags.png'), '--size', '1344x768', '--seed', '42', '--steps', '4', '--cfg', '2.5', '--method', 'euler',
        '--negative', 'blurry', '--circular', '--extra=-v', '--prompt', 'x', *common)
    argv = seen()[-1]['argv']
    check('--size / --seed / --steps / --cfg / --method / -n / --circular 都照给的发',
          (after(argv, '-W'), after(argv, '-H')) == ('1344', '768') and after(argv, '-s') == '42' and after(argv, '--steps') == '4'
          and float(after(argv, '--cfg-scale')) == 2.5 and after(argv, '--sampling-method') == 'euler'
          and argv[argv.index('-p') + 1:argv.index('-p') + 4] == ['x', '-n', 'blurry'] and '--circular' in argv)
    check('--extra 的东西原样发(探针用), 排在 -p 前面', '-v' in argv and argv.index('-v') < argv.index('-p'))
    check('1344x768 的图是这个尺寸', facts('out/flags.png') == ((1344, 768), 'RGB'))
    run(path('out', 'hires.png'), '--size', '64x64', '--hires', '--reserve', '1', '--offload-to-cpu', '--negative', '', '--prompt', 'x', *common)
    argv = seen()[-1]['argv']
    check('--hires 不带数 → --hires --hires-scale 2; --reserve 1 → --max-vram -1; --offload-to-cpu; --negative 空 → 不发 -n',
          after(argv, '--hires-scale') == '2' and argv[argv.index('--hires') + 1] == '--hires-scale'
          and after(argv, '--max-vram') == '-1' and '--offload-to-cpu' in argv and '-n' not in argv)
    check('开了 --hires 的图是 2 倍大; 记录里 hires 是 2、用的是大图那条线', facts('out/hires.png') == ((128, 128), 'RGB')
          and load('out/hires.png.request.json')['hires'] == 2.0 and load('out/hires.png.request.json')['line applied'] == 1500)
    run(path('out', 'onehalf.png'), '--size', '64x64', '--hires', '1.5', '--prompt', 'x', *common)
    check('--hires 1.5 → --hires-scale 1.5', after(seen()[-1]['argv'], '--hires-scale') == '1.5')
    check('--hires-denoising-strength 没写就不发', '--hires-denoising-strength' not in seen()[-1]['argv'])
    run(path('out', 'hires05.png'), '--size', '64x64', '--hires', '--hires-denoising-strength', '0.5', '--prompt', 'x', *common)
    argv = seen()[-1]['argv']
    check('--hires-denoising-strength 0.5 → 发给 sd-cli(排在 --hires-scale 后面); 记录里是 0.5',
          after(argv, '--hires-denoising-strength') == '0.5' and argv.index('--hires-denoising-strength') > argv.index('--hires-scale')
          and load('out/hires05.png.request.json')['hires denoising strength'] == 0.5)
    run(path('out', 'plain.png'), '--size', '64x64', '--seed', '-1', '--no-vae-tiling', '--prompt', 'x', *common)
    argv = seen()[-1]['argv']
    check('--seed -1 照发(-1 = 让 sd-cli 自己挑); --no-vae-tiling 不发 --vae-tiling',
          after(argv, '-s') == '-1' and '--vae-tiling' not in argv)
    r = run(path('out', 'loud.png'), '--prompt', 'x', '--verbose', *common)
    check('--verbose: 跑之前把命令行打出来', r.returncode == 0 and CLI in r.stdout and 'img_gen' in r.stdout)

    # ---------------------------------------------------------------- 尺寸的规矩: 跑之前拦住
    for size, why in (('1024x1004', 'each side of the size is a multiple of 8 px'),
                      ('2560x1440', 'no side over 1536 px is asked straight'),
                      ('1344x1216', 'at most 1600000 pixels in total'),
                      ('abc', 'size is written 宽x高')):
        r = run(path('out', 'bad.png'), '--size', size, '--prompt', 'x', *common)
        check('尺寸 %s: 拒绝(退出码 2), 说"%s", sd-cli 没被叫' % (size, why),
              r.returncode == 2 and why in r.stderr and r.fake_calls == 0 and not os.path.exists(path('out', 'bad.png')))
    for flag, value, why in (('--hires', '1', '--hires is a scale over 1'), ('--hires', '0.5', '--hires is a scale over 1'),
                             ('--count', '0', '--count is at least 1'), ('--steps', '0', '--steps is at least 1'),
                             ('--reserve', '-1', '--reserve is 0 or more GiB')):
        r = run(path('out', 'bad.png'), '--size', '64x64', flag, value, '--prompt', 'x', *common)
        check('%s %s: 拒绝, sd-cli 没被叫' % (flag, value), r.returncode == 2 and why in r.stderr and r.fake_calls == 0)
    r = run(path('out', 'native.png'), '--size', '1456x960', '--prompt', 'x', *common)
    check('1456x960(大陆地图的原尺寸, 1.40 MP)是上限之内的; 1456 不在 64 的格子上, 提醒: sd-cli 把每一边改成最近的 64 的倍数、出来是 1472x960, 记录里也写着',
          r.returncode == 0 and facts('out/native.png') == ((1456, 960), 'RGB') and '1456x960 is off the model' in r.stdout
          and 'the picture comes out 1472x960' in r.stdout and load('out/native.png.request.json')['size sd-cli makes'] == [1472, 960])
    r = run(path('out', 'grid.png'), '--size', '1344x768', '--prompt', 'x', *common)
    check('1344x768 在模型的格子上: 不提醒', r.returncode == 0 and 'off the model' not in r.stdout and 'came out' not in r.stdout)
    r = run(path('out', 'screen.png'), '--size', '1280x720', '--prompt', 'x', *common)
    check('1280x720(一屏缩小的底图; 720 不是 64 的倍数)照出, 提醒出来是 1280x704; 出来的尺寸和它对不上时(替身照着要的尺寸写)再说一声',
          r.returncode == 0 and 'the picture comes out 1280x704' in r.stdout and 'the picture(s) came out 1280x720' in r.stdout
          and load('out/screen.png.request.json')['size sd-cli makes'] == [1280, 704])
    r = run(path('out', 'grown.png'), '--size', '1280x720', '--hires', '--prompt', 'x', *common)
    check('1280x720 + --hires: 提醒的是放大之后的(1280x704 放大 2 倍是 2560x1408)', r.returncode == 0
          and 'the picture comes out 1280x704' in r.stdout and 'sd-cli made it 1280x704 grown 2 x' in r.stdout)

    # ---------------------------------------------------------------- 提示词
    with open(path('prompt.txt'), 'w', encoding='utf-8') as handle:
        handle.write('  no humans, monster\n\n')
    r = run(path('out', 'file.png'), '--size', '64x64', '--prompt-file', path('prompt.txt'), *common)
    check('--prompt-file: 读文件, 首尾的空白去掉', r.returncode == 0 and after(seen()[-1]['argv'], '-p') == 'no humans, monster')
    r = run(path('out', 'both.png'), '--size', '64x64', '--prompt', 'a', '--prompt-file', path('prompt.txt'), *common)
    check('--prompt 和 --prompt-file 一起给: 退出码 2, sd-cli 没被叫', r.returncode == 2 and 'not allowed with argument' in r.stderr and r.fake_calls == 0)
    r = run(path('out', 'none.png'), *common)
    check('不给提示词: 退出码 2, sd-cli 没被叫', r.returncode == 2 and r.fake_calls == 0)
    open(path('empty.txt'), 'w').close()
    r = run(path('out', 'empty.png'), '--size', '64x64', '--prompt-file', path('empty.txt'), *common)
    check('空的提示词: 拒绝, sd-cli 没被叫', r.returncode == 2 and 'the prompt is empty' in r.stderr and r.fake_calls == 0)
    r = run(path('out', 'gone.png'), '--size', '64x64', '--prompt-file', path('no-such-file.txt'), *common)
    check('提示词文件不在: 拒绝, sd-cli 没被叫', r.returncode == 2 and 'refused' in r.stderr and r.fake_calls == 0)

    # ---------------------------------------------------------------- 从一张图开始改
    Image.new('RGB', (128, 64), (255, 255, 255)).save(path('base.png'))
    Image.new('RGB', (100, 100), (255, 255, 255)).save(path('base_odd.png'))
    r = run(path('out', 'edit.png'), '--init', path('base.png'), '--strength', '0.35', '--prompt', 'x', *common)
    argv = seen()[-1]['argv']
    check('--init 不给 --size: 尺寸取那张图的(128x64); -i 绝对路径 + --strength 0.35, 排在 -W 前面',
          r.returncode == 0 and (after(argv, '-W'), after(argv, '-H')) == ('128', '64') and after(argv, '-i') == path('base.png')
          and after(argv, '--strength') == '0.35' and argv.index('-i') < argv.index('-W') and facts('out/edit.png') == ((128, 64), 'RGB'))
    r = run(path('out', 'edit1.png'), '--init', path('base.png'), '--prompt', 'x', *common)
    check('--init 不给 --strength: 0.5(同一个东西换一种画法)', r.returncode == 0 and after(seen()[-1]['argv'], '--strength') == '0.5')
    r = run(path('out', 'odd.png'), '--init', path('base_odd.png'), '--prompt', 'x', *common)
    check('开始改的图不是 8 的倍数(100x100): 拒绝, 让说 --size', r.returncode == 2 and 'multiple of 8 px: 100x100' in r.stderr and r.fake_calls == 0)
    r = run(path('out', 'odd2.png'), '--init', path('base_odd.png'), '--size', '64x64', '--prompt', 'x', *common)
    check('同上, 说了 --size 就行', r.returncode == 0 and (after(seen()[-1]['argv'], '-W'), after(seen()[-1]['argv'], '-H')) == ('64', '64'))
    r = run(path('out', 'gone.png'), '--init', path('no-such.png'), '--prompt', 'x', *common)
    check('--init 的图不在: 拒绝', r.returncode == 2 and 'does not exist' in r.stderr and r.fake_calls == 0)
    Image.new('L', (128, 64), 255).save(path('mask.png'))
    r = run(path('out', 'editmask.png'), '--init', path('base.png'), '--mask', path('mask.png'), '--prompt', 'x', *common)
    check('--mask 和 --init 一起: sd-cli 收到 --mask(绝对路径, 排在 -i 后面); 记录里有 mask',
          r.returncode == 0 and after(seen()[-1]['argv'], '--mask') == path('mask.png')
          and seen()[-1]['argv'].index('--mask') > seen()[-1]['argv'].index('-i')
          and load('out/editmask.png.request.json')['mask'] == path('mask.png'))
    check('--mask 没写: 不发 --mask, 记录里是 None', '--mask' not in seen()[-2]['argv'] and load('out/edit.png.request.json')['mask'] is None)
    r = run(path('out', 'nomask.png'), '--mask', path('mask.png'), '--prompt', 'x', *common)
    check('--mask 不带 --init: 拒绝, sd-cli 没被叫', r.returncode == 2 and '--mask goes with --init' in r.stderr and r.fake_calls == 0)
    r = run(path('out', 'maskgone.png'), '--init', path('base.png'), '--mask', path('no-such-mask.png'), '--prompt', 'x', *common)
    check('--mask 的图不在: 拒绝', r.returncode == 2 and '--mask picture' in r.stderr and 'does not exist' in r.stderr and r.fake_calls == 0)
    Image.new('L', (64, 64), 255).save(path('mask_small.png'))
    r = run(path('out', 'maskodd.png'), '--init', path('base.png'), '--mask', path('mask_small.png'), '--prompt', 'x', *common)
    check('--mask 和 --init 不一样大: 拒绝', r.returncode == 2 and 'must be the same size' in r.stderr and r.fake_calls == 0)
    for strength in ('0', '1.5'):
        r = run(path('out', 'strength.png'), '--size', '64x64', '--strength', strength, '--prompt', 'x', *common)
        check('--strength %s: 拒绝' % strength, r.returncode == 2 and '--strength lies' in r.stderr and r.fake_calls == 0)

    # ---------------------------------------------------------------- 一次出几张
    r = run(path('out', 'many.png'), '--count', '3', '--size', '64x64', '--prompt', 'x', *common)
    names = ['many-%d.png' % at for at in (1, 2, 3)]
    check('--count 3: -b 3; 出 NAME-1.png ~ NAME-3.png, 没有 NAME.png',
          r.returncode == 0 and after(seen()[-1]['argv'], '-b') == '3' and all(os.path.isfile(path('out', n)) for n in names)
          and not os.path.exists(path('out', 'many.png')) and r.stdout.count('saved') == 3 and leftovers() == [])
    check('多张的: 记录文件写全三张', [p['file'] for p in load('out/many.png.usage.json')['summary']['pictures']] == [path('out', n) for n in names])
    r = run(path('out', 'many.png'), '--count', '3', '--prompt', 'x', *common)
    check('多张的已经有同名的: 拒绝, 一张都不覆盖', r.returncode == 2 and 'already exists' in r.stderr and r.fake_calls == 0)

    # ---------------------------------------------------------------- 已有的图不覆盖; 一次只跑一个
    calls = len(seen())
    r = run(path('out', 'slime.png'), '--prompt', 'no humans, slime', *common)
    check('OUT 已经有了: 拒绝(退出码 2), sd-cli 没被叫, 图还是原来那张',
          r.returncode == 2 and 'already exists' in r.stderr and r.fake_calls == 0 and facts('out/slime.png') == ((1024, 1024), 'RGB'))
    lock = open(path('run.lock'), 'w')
    fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    r = run(path('out', 'locked.png'), '--size', '64x64', '--prompt', 'x', *common)
    check('另一个调用正跑着(锁没松): 退出码 3, 说 another run is going, sd-cli 没被叫',
          r.returncode == 3 and 'another run is going' in r.stdout and 'not drawn' in r.stderr and r.fake_calls == 0)
    fcntl.flock(lock, fcntl.LOCK_UN)
    lock.close()
    r = run(path('out', 'unlocked.png'), '--size', '64x64', '--prompt', 'x', *common)
    check('锁松了就能跑; 跑完锁是松开的', r.returncode == 0 and len(seen()) == calls + 1)

    # ---------------------------------------------------------------- 安全线: 出图之前(拿假环境试)
    for name, text, why in (('gpu_used', '3000', 'the card holds 3000 MB, the line is under 2300'),
                            ('gpu_used', '2300', 'the card holds 2300 MB'),          # 正好在线上也算超
                            ('avail', '10000', 'only 10000 MB of memory available, 11000 wanted'),
                            ('gpu_used', 'none', 'nvidia-smi says nothing'),
                            ('other_sdcli', '4242', 'sd-cli 4242 is going')):
        stat(name, text)
        r = run(path('out', 'short.png'), '--size', '64x64', '--prompt', 'x', *common)
        stat(name)
        check('资源不够(%s=%s): 退出码 3, 查了 3 次都说"%s", sd-cli 没被叫, 没有图, 没有记录文件',
              r.returncode == 3 and r.stdout.count('not met') == 3 and why in r.stdout and 'not drawn' in r.stderr
              and r.fake_calls == 0 and not os.path.exists(path('out', 'short.png'))
              and not os.path.exists(path('out', 'short.png.request.json')))
    stat('gpu_used', '2299')
    r = run(path('out', 'edge.png'), '--size', '64x64', '--prompt', 'x', *common)
    stat('gpu_used')
    check('整卡 2299 MB(线是 2300): 小图照出', r.returncode == 0 and os.path.isfile(path('out', 'edge.png')))
    stat('avail', '11000')
    r = run(path('out', 'edge2.png'), '--size', '64x64', '--prompt', 'x', *common)
    stat('avail')
    check('可用内存正好 11000 MB: 照出', r.returncode == 0 and os.path.isfile(path('out', 'edge2.png')))
    stat('gpu_used', '2000')
    r = run(path('out', 'small.png'), '--size', '64x64', '--prompt', 'x', *common)
    check('整卡 2000 MB: 小图照出(线是 2300)', r.returncode == 0 and os.path.isfile(path('out', 'small.png')))
    r = run(path('out', 'big.png'), '--size', '64x64', '--hires', '--prompt', 'x', *common)
    check('整卡 2000 MB: 开了 --hires 的大图不出(线是 1500)——退出码 3, 说是 big picture, sd-cli 没被叫',
          r.returncode == 3 and 'big picture' in r.stderr and 'under 1500 MB' in r.stderr and r.fake_calls == 0)
    stat('gpu_used', '1499')
    r = run(path('out', 'big.png'), '--size', '64x64', '--hires', '--prompt', 'x', *common)
    stat('gpu_used')
    check('整卡 1499 MB: 大图照出', r.returncode == 0 and os.path.isfile(path('out', 'big.png')))
    stat('gpu_used', '1350')
    r = run(path('out', 'huge.png'), '--size', '1280x720', '--hires', '--prompt', 'x', *common)
    check('放大 ×2 的大图(出来 2560 x 1408)线更低: 整卡 1350 MB 不出——线是 1300(峰值离杀线留 350 MB), sd-cli 没被叫',
          r.returncode == 3 and 'under 1300 MB' in r.stderr and r.fake_calls == 0)
    stat('gpu_used', '1299')
    r = run(path('out', 'huge.png'), '--size', '1280x720', '--hires', '--prompt', 'x', *common)
    stat('gpu_used')
    check('整卡 1299 MB: 放大 ×2 的大图照出, 记录里 line applied 是 1300', r.returncode == 0 and os.path.isfile(path('out', 'huge.png'))
          and load('out/huge.png.usage.json')['summary']['line applied'] == 1300)
    import importlib.util
    spec = importlib.util.spec_from_file_location("anim_image_under_test", SCRIPT)
    tool = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(tool)
    check('线是按出来的像素算的: 1024 x 1024 ×2(4.2 MP)是 1000, 1344 x 768 ×1.5(2.3 MP)还是 1500, 不放大的 1536 x 1024 也是 1500, 1280 x 768 ×2 是 1150',
          (tool.big_line(1024, 1024, 2), tool.big_line(1344, 768, 1.5), tool.big_line(1536, 1024, None), tool.big_line(1280, 768, 2))
          == (1000, 1500, 1500, 1150))
    stat('gpu_used', '1200')
    r = run(path('out', 'stricter.png'), '--size', '64x64', '--hires', '--prompt', 'x', '--line-big-mb', '1000', *common)
    stat('gpu_used', '1600')
    r2 = run(path('out', 'looser.png'), '--size', '64x64', '--hires', '--prompt', 'x', '--line-big-mb', '2000', *common)
    stat('gpu_used')
    check('--line-big-mb 只能收紧不能放松: 写 1000 时整卡 1200 不出(说 under 1000 MB); 写 2000 时整卡 1600 照样不出(还是 1500)',
          r.returncode == 3 and 'under 1000 MB' in r.stderr and r.fake_calls == 0 and r2.returncode == 3 and 'under 1500 MB' in r2.stderr
          and r2.fake_calls == 0)
    stat('gpu_used', '3000,1200,1200')
    r = run(path('out', 'later.png'), '--size', '64x64', '--prompt', 'x', '--wait', '0', *common[:2])
    stat('gpu_used')
    check('头一回查不够、第二回够了: 等一下再查, 第二回就出(退出码 0, 查了 2 次)', r.returncode == 0 and r.stdout.count('not met') == 1
          and os.path.isfile(path('out', 'later.png')))

    # ---------------------------------------------------------------- 看门狗: 出图中途越线就杀
    for word, reading, why in (('RISE_GPU', 'gpu_used', 'the whole card reached 7900 MB (the line is 7600)'),
                               ('DROP_AVAIL', 'avail', 'the memory available fell to 5500 MB (the line is 6000)'),
                               ('SWAP', 'swap_proc', "sd-cli's swapped-out memory reached 2000 MB (the line is 1500)")):
        for left in ('gpu_used', 'avail', 'swap_proc'):      # 上一张被杀时替身推过线的读数要归位
            stat(left)
        r = run(path('out', 'killed.png'), '--size', '64x64', '--prompt', word, *common)
        stat(reading)
        usage = load('out/killed.png.usage.json') if os.path.exists(path('out/killed.png.usage.json')) else {}
        alive = fake_alive()
        for name in ('out/killed.png.usage.json', 'out/killed.png.request.json', 'out/killed.png.sdcli.log'):
            if os.path.exists(path(name)):
                os.remove(path(name))
        for left in ('gpu_used', 'avail', 'swap_proc'):
            stat(left)
        check('%s: 中途越线——退出码 4, 说是 killed 和"%s", 没有 OUT, 没留临时文件, sd-cli 已经不在了, usage.json 记着为什么' % (word, why),
              r.returncode == 4 and 'killed after' in r.stderr and why in r.stderr and not os.path.exists(path('out', 'killed.png'))
              and leftovers() == [] and not alive and usage.get('summary', {}).get('stopped') == why
              and usage['summary']['exit'] != 0)
    r = run(path('out', 'slow.png'), '--size', '64x64', '--prompt', 'FAKE_HANG', '--max-seconds', '1', *common)
    check('出超过 --max-seconds 还没完: 杀掉, 退出码 4, 说 is over --max-seconds, 没有 OUT, sd-cli 已经不在了',
          r.returncode == 4 and 'is over --max-seconds 1' in r.stderr and not os.path.exists(path('out', 'slow.png'))
          and leftovers() == [] and not fake_alive())
    proc = subprocess.Popen([sys.executable, SCRIPT, path('out', 'term.png'), '--size', '64x64', '--prompt', 'FAKE_HANG', *common],
                            stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, env=ENV)
    for _ in range(50):
        time.sleep(0.1)
        if fake_alive():
            break
    proc.send_signal(signal.SIGTERM)
    said = proc.communicate(timeout=15)
    check('出图中途收到 SIGTERM: 杀掉 sd-cli 再退(退出码 4), 没有 OUT, 没留临时文件, sd-cli 已经不在了',
          proc.returncode == 4 and 'stopped (SIGTERM / SIGINT)' in said[1] and not os.path.exists(path('out', 'term.png'))
          and leftovers() == [] and not fake_alive())

    # ---------------------------------------------------------------- sd-cli 出事的时候
    r = run(path('out', 'oom.png'), '--size', '64x64', '--prompt', 'FAILOOM', *common)
    check('显存不够(退出码 1, 没写图): 退出码 1, 说 failed 和退出码几, 带出 [E] 那一行, 没有 OUT, usage.json 里记着',
          r.returncode == 1 and 'failed after' in r.stderr and 'sd-cli exited with status 1' in r.stderr
          and '[E] CUDA error: out of memory' in r.stderr and not os.path.exists(path('out', 'oom.png'))
          and load('out/oom.png.usage.json')['summary']['exit'] == 1)
    r = run(path('out', 'nothing.png'), '--size', '64x64', '--prompt', 'FAILNOFILE', *common)
    check('退出码 0 但没写图: 退出码 1, 说写了几张', r.returncode == 1 and 'wrote 0 picture(s), 1 were asked for' in r.stderr
          and not os.path.exists(path('out', 'nothing.png')))
    r = run(path('out', 'half.png'), '--size', '64x64', '--prompt', 'FAILEXIT', *common)
    check('写到一半退了(退出码 3): 退出码 1, 半张的临时文件也清掉', r.returncode == 1 and 'status 3' in r.stderr and leftovers() == []
          and not os.path.exists(path('out', 'half.png')))

    # ---------------------------------------------------------------- 模型和 sd-cli 在哪儿
    os.mkdir(path('empty'))
    r = run(path('out', 'nomodel.png'), '--size', '64x64', '--model', path('empty', 'nope.gguf'), '--prompt', 'x', *common)
    check('模型不在: 拒绝, sd-cli 没被叫', r.returncode == 2 and 'the model is not there' in r.stderr and r.fake_calls == 0)
    open(path('other.gguf'), 'wb').close()
    r = run(path('out', 'other.png'), '--size', '64x64', '--model', path('other.gguf'), '--prompt', 'x', *common)
    check('--model 换一个文件: 命令行上是它', r.returncode == 0 and after(seen()[-1]['argv'], '-m') == path('other.gguf'))
    r = run(path('out', 'nocli.png'), '--size', '64x64', '--cli', path('no', 'sd-cli'), '--prompt', 'x', *common)
    check('说了 --cli 可那儿没有: 拒绝', r.returncode == 2 and 'sd-cli is not at' in r.stderr and r.fake_calls == 0)

    # ---------------------------------------------------------------- 这台机器上的路径不写在仓库里(仓库是公开的): 没说就拒绝
    bare = {name: value for name, value in ENV.items() if name not in ('ANIM_MODEL', 'SD_CLI')}   # 那两个环境变量都拿掉
    only_python = os.path.dirname(sys.executable)   # PATH 上只有 python(替身的 #! 要用), 没有 sd-cli

    def bare_run(*args, env=None):
        """不带那两个环境变量跑一回(env 再换掉别的)。"""
        before = len(seen())
        r = subprocess.run([sys.executable, SCRIPT, *args], capture_output=True, text=True, env=env or bare)
        r.fake_calls = len(seen()) - before
        return r

    r = bare_run(path('out', 'unsaid.png'), '--size', '64x64', '--cli', CLI, '--prompt', 'x', *common)
    check('模型没说(--model / ANIM_MODEL 都没有): 拒绝, 退出码 2, 说这两个办法, sd-cli 没被叫',
          r.returncode == 2 and 'the model is not said' in r.stderr and '--model' in r.stderr and 'ANIM_MODEL' in r.stderr and r.fake_calls == 0)
    r = bare_run(path('out', 'onpath.png'), '--size', '64x64', '--model', MODEL, '--prompt', 'x', *common,
                 env=dict(bare, PATH=os.path.dirname(CLI) + os.pathsep + only_python))   # PATH 上有替身
    check('sd-cli 没说(--cli / SD_CLI 都没有): 在 PATH 上找, 找到的是它', r.returncode == 0 and load('out/onpath.png.request.json')['command'][0] == CLI)
    r = bare_run(path('out', 'nowhere.png'), '--size', '64x64', '--model', MODEL, '--prompt', 'x', *common, env=dict(bare, PATH=only_python))
    check('PATH 上也没有 sd-cli: 拒绝, 退出码 2, 说 --cli 或 SD_CLI, sd-cli 没被叫',
          r.returncode == 2 and 'sd-cli is nowhere' in r.stderr and 'SD_CLI' in r.stderr and r.fake_calls == 0)

    # ---------------------------------------------------------------- 记录文件放到别处
    r = run(path('out', 'away.png'), '--size', '64x64', '--sidecar-dir', path('side'), '--prompt', 'x', *common)
    check('--sidecar-dir: 图在 OUT 那儿, 三个记录文件在那个文件夹里',
          r.returncode == 0 and os.path.isfile(path('out', 'away.png'))
          and all(os.path.isfile(path('side', 'away.png.' + end)) for end in sidecars)
          and not any(n.startswith('away.png.') for n in os.listdir(path('out'))))

    shutil.rmtree(WORK)
    bad = [n for n, ok in PASSED if not ok]
    print('\n=== %d checks, %d failures === (%d 秒)' % (len(PASSED), len(bad), round(time.time() - started)))
    sys.exit(1 if bad else 0)


if __name__ == '__main__':
    main()
