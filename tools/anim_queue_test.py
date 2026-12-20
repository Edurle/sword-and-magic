#!/usr/bin/env python3
"""anim_queue.py 的测试: 批里的图一张一张经 anim_image.py 出——还是替身 sd-cli 和假读数(从 anim_image_test.py 借), 不调用真的出图、
碰不到真的显卡。核对: defaults 和每张自己的选项怎么拼成命令行 / 相对批文件的路径 / 出过的跳过(停了再跑接着出) / 一张出完等显卡回到线下
(小图 / 大图两条线) / 被看门狗杀了的重排一次、连杀两次就停 / 安全线不满足就停 / sd-cli 失败默认停、--keep-going 接着出 /
选项写坏了的整批不跑 / --only / --dry-run / --set / 结果文件 BATCH.result.json / 中途收到 SIGTERM。要 Pillow。
用法: python3 tools/anim_queue_test.py [anim_queue.py 的路径]   (不给就是同目录的那一份; 临时文件放系统临时目录, 跑完删掉)"""
import json
import os
import shutil
import signal
import subprocess
import sys
import tempfile
import time
from pathlib import Path

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import anim_image_test as base      # 替身 sd-cli(base.FAKE)和假读数(base.HOOK_SOURCE)从它那儿借

PASSED = []
WORK = ''
SCRIPT = ''
ENV = {}
CLI = MODEL = STAT = HOOK = ''
COMMON = []


def check(name, ok):
    PASSED.append((name, bool(ok)))
    print('%s %s' % ('PASS' if ok else 'FAIL', name))


def path(*parts):
    return os.path.join(WORK, *parts)


def seen():
    """替身收到的每一次命令行(按先后)。"""
    if not os.path.exists(path('argv.jsonl')):
        return []
    with open(path('argv.jsonl'), encoding='utf-8') as handle:
        return [json.loads(line)['argv'] for line in handle if line.strip()]


def after(argv, flag):
    return argv[argv.index(flag) + 1] if flag in argv else None


def calls_with(word):
    return sum(1 for argv in seen() if word in (after(argv, '-p') or ''))


def reset():
    """读数都回到默认(被杀的替身推进去的 / 出完停在 high 处的), KILL_ONCE 的记号也清掉。"""
    for name in os.listdir(STAT):
        os.remove(os.path.join(STAT, name))


def settle_rest():
    time.sleep(2.1)        # 替身分出去的那个子进程 2 秒后才把读数写回去: 等它写完再清
    reset()


def batch(data, name='batch.json', folder=''):
    """写一份批文件(相对路径的都相对它所在的文件夹): data 是一个列表, 或者 {defaults, pictures}。"""
    target = path(folder, name)
    os.makedirs(os.path.dirname(target), exist_ok=True)
    with open(target, 'w', encoding='utf-8') as handle:
        handle.write(json.dumps(data, ensure_ascii=False))
    return target


def run(target, *args):
    return subprocess.run([sys.executable, SCRIPT, target, *COMMON, *args], capture_output=True, text=True, env=ENV)


def result(name='batch.json', folder=''):
    with open(path(folder, name.replace('.json', '.result.json')), encoding='utf-8') as handle:
        return json.load(handle)


def there(name):
    return os.path.isfile(path(name))


def fake_alive():
    try:
        pid = int(open(os.path.join(STAT, 'sdcli_pid')).read())
    except (OSError, ValueError):
        return False
    return os.path.exists('/proc/%d' % pid)


def main():
    global WORK, SCRIPT, ENV, CLI, MODEL, STAT, HOOK, COMMON
    if len(sys.argv) > 1 and not sys.argv[1].startswith('-'):
        SCRIPT = os.path.abspath(sys.argv[1])
    else:
        SCRIPT = os.path.join(HERE, 'anim_queue.py')
    started = time.time()
    WORK = tempfile.mkdtemp(prefix='anim_queue_test_')
    CLI = path('fake', 'sd-cli')
    os.makedirs(os.path.dirname(CLI))
    with open(CLI, 'w', encoding='utf-8') as handle:
        handle.write(base.FAKE)
    os.chmod(CLI, 0o755)
    MODEL = path('models', 'x.gguf')
    os.makedirs(os.path.dirname(MODEL))
    open(MODEL, 'wb').close()
    STAT = path('stat')
    os.mkdir(STAT)
    HOOK = path('fake', 'stat_hook.py')
    with open(HOOK, 'w', encoding='utf-8') as handle:
        handle.write(base.HOOK_SOURCE)
    # 环境变量也指向替身: 批里就算漏了 cli / model / stat, 也碰不到真的 sd-cli、真的模型和真的显卡
    ENV = dict(os.environ, SD_CLI=CLI, ANIM_MODEL=MODEL, ANIM_STAT=HOOK, FAKE_ARGV=path('argv.jsonl'), FAKE_STAT=STAT)
    COMMON = ['--set', 'cli=' + CLI, '--set', 'model=' + MODEL, '--set', 'stat=' + HOOK, '--set', 'lock=' + path('run.lock'),
              '--set', 'wait=0', '--retry-wait', '0', '--settle', '10']
    size = {'size': '64x64'}

    # ---------------------------------------------------------------- 一批三张: 按顺序出, defaults 和每张自己的选项
    target = batch({'defaults': dict(size, seed=7, steps=28), 'pictures': [
        {'out': 'a.png', 'prompt': 'no humans, slime'},
        {'out': 'b.png', 'prompt': 'no humans, ogre', 'seed': 21},
        {'out': 'c.png', 'prompt': 'no humans, bat', 'steps': 4}]})
    r = run(target)
    check('一批三张: 退出码 0, 三张都在, 按批里的顺序一张一张出的',
          r.returncode == 0 and all(there(n) for n in ('a.png', 'b.png', 'c.png'))
          and [after(a, '-p') for a in seen()] == ['no humans, slime', 'no humans, ogre', 'no humans, bat'])
    check('defaults 落到每张上(64x64 / 种子 7 / 28 步), 每张自己写的盖过它(b 的种子 21、c 的 4 步)',
          after(seen()[0], '-s') == '7' and after(seen()[0], '--steps') == '28' and after(seen()[1], '-s') == '21'
          and after(seen()[2], '--steps') == '4' and (after(seen()[2], '-W'), after(seen()[2], '-H')) == ('64', '64'))
    check('输出里一张一行, 末行是汇总', r.stdout.count(', try 1 ===') == 3 and '=== 3 made, 0 skipped, 0 not there ===' in r.stdout)
    record = result()
    check('batch.result.json: 三张都是退出码 0, made 3 / 没停 / 都在',
          [p['exit'] for p in record['pictures']] == [0, 0, 0] and record['made'] == 3 and record['skipped'] == 0
          and record['not there'] == 0 and record['stopped'] is None and record['pictures'][0]['seconds'] >= 0)
    check('每张旁边有 anim_image.py 的三个记录文件', all(os.path.isfile(path(n + end)) for n in ('a.png',) for end in ('.request.json', '.sdcli.log', '.usage.json')))

    # ---------------------------------------------------------------- 路径相对批文件; 开关的写法
    os.mkdir(path('sub'))
    Image.new('RGB', (128, 64), (255, 255, 255)).save(path('sub', 'base.png'))
    with open(path('sub', 'prompt.txt'), 'w', encoding='utf-8') as handle:
        handle.write('no humans, goblin')
    target = batch([{'out': 'pics/d.png', 'prompt': 'no humans, goblin', 'circular': True, 'vae_tiling': False, 'extra': ['-v']},
                    {'out': 'pics/e.png', 'prompt_file': 'prompt.txt', 'init': 'base.png', 'strength': 0.4, 'hires': True, 'negative': ''}],
                   name='sub/second.json')
    r = run(target)
    argv = seen()[-2:]
    check('批文件就是一个列表也行; out / init / prompt_file 相对批文件所在的文件夹',
          r.returncode == 0 and there('sub/pics/d.png') and there('sub/pics/e.png')
          and after(argv[1], '-i') == path('sub', 'base.png') and after(argv[1], '-p') == 'no humans, goblin'
          and (after(argv[1], '-W'), after(argv[1], '-H')) == ('128', '64'))
    check('true / false 是开关: circular → --circular, vae_tiling false → --no-vae-tiling, hires true → --hires(不带数), extra 的原样发, negative 空 → 不发 -n',
          '--circular' in argv[0] and '--vae-tiling' not in argv[0] and '-v' in argv[0]
          and '--hires' in argv[1] and after(argv[1], '--hires-scale') == '2' and '-n' not in argv[1])
    check('结果文件写在批文件旁边(second.result.json)', os.path.isfile(path('sub', 'second.result.json')))

    # ---------------------------------------------------------------- 出过的跳过: 停了再跑接着出
    calls = len(seen())
    target = batch({'defaults': size, 'pictures': [{'out': n, 'prompt': 'x'} for n in ('a.png', 'b.png', 'c.png')]}, name='again.json')
    r = run(target)
    check('都在了的批再跑一遍: 全跳过(不叫 sd-cli), 退出码 0, 汇总 0 made, 3 skipped',
          r.returncode == 0 and len(seen()) == calls and '=== 0 made, 3 skipped, 0 not there ===' in r.stdout
          and result('again.json')['skipped'] == 3)
    reset()
    target = batch({'defaults': size, 'pictures': [{'out': 'a.png', 'prompt': 'no humans, slime'}, {'out': 'f.png', 'prompt': 'no humans, fox'}]}, name='resume.json')
    r = run(target)
    check('头一张出过了: 跳过它, 接着出后面的', r.returncode == 0 and there('f.png') and len(seen()) == calls + 1
          and after(seen()[-1], '-p') == 'no humans, fox' and result('resume.json')['made'] == 1)
    reset()

    # ---------------------------------------------------------------- 被看门狗杀了: 重排一次; 连杀两次就停
    target = batch({'defaults': size, 'pictures': [{'out': 'once.png', 'prompt': 'KILL_ONCE_token no humans, wolf'}]}, name='once.json')
    r = run(target)
    record = result('once.json')
    check('头一回被杀: 等显卡回到线下, 再排一次就好——图在了, 退出码 0, 记录里 tries 2',
          r.returncode == 0 and there('once.png') and record['pictures'][0]['tries'] == 2
          and 'killed by the watchdog' in r.stdout and 'then once more' in r.stdout)
    settle_rest()
    target = batch({'defaults': size, 'pictures': [{'out': 'always.png', 'prompt': 'ALWAYS_RISE no humans, bear'}, {'out': 'never.png', 'prompt': 'no humans, deer'}]}, name='twice.json')
    r = run(target)
    record = result('twice.json')
    check('连杀两次: 队列停下——退出码 1, 这张图不在, 后面的那一张没被叫; 汇总里说 stopped: killed by the watchdog twice running',
          r.returncode == 1 and not there('always.png') and not there('never.png') and calls_with('no humans, deer') == 0
          and record['pictures'][0]['tries'] == 2 and str(record['stopped']).startswith('killed by the watchdog twice running')
          and record['not there'] == 2 and 'stopped: killed by the watchdog twice running' in r.stdout)
    settle_rest()

    # ---------------------------------------------------------------- 安全线不满足: 停下报告
    with open(os.path.join(STAT, 'gpu_used'), 'w') as handle:
        handle.write('3000')
    calls = len(seen())
    target = batch({'defaults': size, 'pictures': [{'out': 'short.png', 'prompt': 'x'}, {'out': 'later.png', 'prompt': 'x'}]}, name='short.json')
    r = run(target)
    reset()
    check('出图之前资源不够: 队列停下——退出码 1, 一张都没被叫(替身收到的命令行一条没多), 后面的也没被叫, 说 safety line was not met',
          r.returncode == 1 and len(seen()) == calls and not there('short.png') and not there('later.png')
          and 'the safety line was not met before short.png' in r.stdout)

    # ---------------------------------------------------------------- sd-cli 失败: 默认停, --keep-going 接着出
    target = batch({'defaults': size, 'pictures': [{'out': 'boom.png', 'prompt': 'FAILOOM'}, {'out': 'after.png', 'prompt': 'x'}]}, name='boom.json')
    r = run(target)
    check('sd-cli 在一张上失败了: 默认停下——退出码 1, 后面的没被叫, 说 sd-cli failed on boom.png',
          r.returncode == 1 and not there('boom.png') and not there('after.png') and 'sd-cli failed on boom.png' in r.stdout)
    target = batch({'defaults': size, 'pictures': [{'out': 'boom2.png', 'prompt': 'FAILOOM'}, {'out': 'after2.png', 'prompt': 'x'}]}, name='keep.json')
    r = run(target, '--keep-going')
    record = result('keep.json')
    check('--keep-going: 这张失败, 后面的照出——退出码 1(有一张不在), 汇总 1 made, 1 not there, 没停',
          r.returncode == 1 and there('after2.png') and not there('boom2.png') and record['made'] == 1
          and record['not there'] == 1 and record['stopped'] is None and 'going on (--keep-going)' in r.stdout)

    # ---------------------------------------------------------------- 选项写坏了的: 整批不跑
    calls = len(seen())
    target = batch({'defaults': size, 'pictures': [{'out': 'good.png', 'prompt': 'x'}, {'out': 'oddsize.png', 'prompt': 'x', 'size': '1024x1004'}]}, name='oddsize.json')
    r = run(target)
    check('有一张的尺寸不是 8 的倍数: 跑之前就拦住, 整批不跑——退出码 2, sd-cli 没被叫, 连好的那张也没出',
          r.returncode == 2 and 'refused' in r.stderr and len(seen()) == calls and not there('good.png'))
    target = batch([{'out': 'good.png', 'prompt': 'x'}, {'out': 'what.png', 'prompt': 'x', 'colour': 'red'}], name='unknown.json')
    r = run(target)
    check('批里写了一个 anim_image.py 没有的名字(colour): 退出码 2, 说不是它的选项, sd-cli 没被叫',
          r.returncode == 2 and "'colour' is not an option of anim_image.py" in r.stderr and len(seen()) == calls)
    target = batch([{'out': 'good.png', 'prompt': 'x'}, {'prompt': 'no out'}], name='noout.json')
    r = run(target)
    check('有一张没写 out: 退出码 2, sd-cli 没被叫', r.returncode == 2 and 'at least an out' in r.stderr and len(seen()) == calls)
    reset()
    for text, why in (('{not json', 'is not JSON'), ('{"defaults": {}}', '"defaults" and "pictures"'), ('{"pictures": "a"}', '"defaults" and "pictures"')):
        with open(path('broken.json'), 'w', encoding='utf-8') as handle:
            handle.write(text)
        r = run(path('broken.json'))
        check('批文件写坏了(%s): 退出码 2, 说%s' % (text, why), r.returncode == 2 and why in r.stderr and len(seen()) == calls)
    r = run(path('no-such-batch.json'))
    check('批文件不在: 退出码 2', r.returncode == 2 and len(seen()) == calls)
    target = batch([{'out': 'good.png', 'prompt': 'x'}], name='tiny.json')
    r = run(target, '--set', 'colour=red')
    check('--set 的名字不是 anim_image.py 的选项: 退出码 2, sd-cli 没被叫', r.returncode == 2 and 'not an option of anim_image.py' in r.stderr and len(seen()) == calls)
    r = run(target, '--set', 'wait')
    check('--set 没写 =VALUE: 退出码 2, 说怎么写, sd-cli 没被叫', r.returncode == 2 and 'NAME=VALUE' in r.stderr and len(seen()) == calls)
    reset()

    # ---------------------------------------------------------------- --only / --dry-run / --set
    target = batch({'defaults': size, 'pictures': [{'out': n, 'prompt': 'no humans, ' + n} for n in ('one.png', 'two.png', 'three.png')]}, name='pick.json')
    r = run(target, '--dry-run')
    check('--dry-run: 每张说 would ask 和给 sd-cli 的参数, 一张不出, 不写结果文件',
          r.returncode == 0 and r.stdout.count('would ask') == 3 and "--prompt 'no humans, one.png'" in r.stdout
          and not there('one.png') and not os.path.exists(path('pick.result.json')))
    r = run(target, '--only', 'three.png', '--only', 'one.png')
    check('--only: 只出点名的两张', r.returncode == 0 and there('one.png') and there('three.png') and not there('two.png'))
    reset()
    r = run(target, '--only', 'nope.png')
    check('--only 点的批里没有: 退出码 2', r.returncode == 2 and 'no picture of the batch is called' in r.stderr)
    target = batch({'defaults': dict(size, seed=7), 'pictures': [{'out': n, 'prompt': 'no humans, ' + n, 'seed': 21} for n in ('s1.png', 's2.png')]}, name='setseed.json')
    r = run(target, '--set', 'seed=99')
    check('--set seed=99: 盖过 defaults 和每张自己的种子', r.returncode == 0 and [after(a, '-s') for a in seen()[-2:]] == ['99', '99'])
    reset()

    # ---------------------------------------------------------------- 一张出完等显卡回到线下(小图 2300 / 大图 1500 两条线)
    target = batch({'defaults': size, 'pictures': [{'out': 'high.png', 'prompt': 'HIGH_AFTER'}, {'out': 'next.png', 'prompt': 'x'}]}, name='high.json')
    r = run(target)
    check('出完之后显卡还高一阵: 队列等它回到线下(最多 --settle 秒)再出下一张——两张都出了',
          r.returncode == 0 and there('high.png') and there('next.png'))
    settle_rest()
    target = batch({'defaults': size, 'pictures': [{'out': 'high0.png', 'prompt': 'HIGH_AFTER'}, {'out': 'next0.png', 'prompt': 'x'}]}, name='high0.json')
    r = run(target, '--settle', '0')
    reset()
    check('不等(--settle 0): 下一张出图之前撞上还没回去的读数——停下, 退出码 1, 下一张不在, 说 safety line',
          r.returncode == 1 and there('high0.png') and not there('next0.png') and 'safety line was not met before next0.png' in r.stdout)
    settle_rest()
    target = batch({'defaults': size, 'pictures': [{'out': 'stay.png', 'prompt': 'STAY_2000'}, {'out': 'small.png', 'prompt': 'x'}]}, name='stay.json')
    r = run(target, '--settle', '1')
    check('显卡停在 2000 MB: 下一张是小图(线是 2300), 等不到也照出', r.returncode == 0 and there('stay.png') and there('small.png'))
    target = batch({'defaults': size, 'pictures': [{'out': 'stay.png', 'prompt': 'STAY_2000'}, {'out': 'big.png', 'prompt': 'x', 'hires': True}]}, name='staybig.json')
    r = run(target, '--settle', '1')
    reset()
    check('显卡停在 2000 MB: 下一张是大图(线是 1500), 不出——停下, 退出码 1, 大图不在',
          r.returncode == 1 and not there('big.png') and 'safety line was not met before big.png' in r.stdout)
    reset()

    # ---------------------------------------------------------------- 中途收到 SIGTERM
    target = batch({'defaults': size, 'pictures': [{'out': 'hang.png', 'prompt': 'FAKE_HANG'}, {'out': 'unreached.png', 'prompt': 'x'}]}, name='term.json')
    proc = subprocess.Popen([sys.executable, SCRIPT, target, *COMMON], stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, env=ENV)
    for _ in range(80):
        time.sleep(0.1)
        if calls_with('FAKE_HANG') == 1:      # 替身 0.6 秒后才记下它收到的命令行: 等它记下了再发信号(之后它挂着不收尾)
            break
    proc.send_signal(signal.SIGTERM)
    said = proc.communicate(timeout=15)
    record = result('term.json')
    check('出图中途队列收到 SIGTERM: 杀掉 sd-cli、不重排、退出码 1; 没有图, sd-cli 已经不在了, 结果里记着 stopped (SIGTERM',
          proc.returncode == 1 and calls_with('FAKE_HANG') == 1 and not fake_alive() and not there('hang.png')
          and not there('unreached.png') and str(record['stopped']).startswith('stopped (SIGTERM / SIGINT)'))

    shutil.rmtree(WORK)
    bad = [n for n, ok in PASSED if not ok]
    print('\n=== %d checks, %d failures === (%d 秒)' % (len(PASSED), len(bad), round(time.time() - started)))
    sys.exit(1 if bad else 0)


if __name__ == '__main__':
    main()
