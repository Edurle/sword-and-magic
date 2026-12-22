#!/usr/bin/env python3
"""整套测试并行跑: 把 run_tests.gd 的 SUITE(整套的次序)按上一次量到的用时分给几个 Godot 进程——估得最久的先分、给现在最闲的那个——
每个进程 --only=自己那一份、user:// 换成它自己的临时目录(各进程的测试存档 / 设置文件互不相干), 跑完按整套的次序把输出接起来。
stdout 是接好的整套日志(同串行: 每组一行 === 标题 ===、下面是 PASS / FAIL, 末行 "=== N checks, M failures ==="), 进度打在 stderr;
退出码同串行, 只看失败数(--strict 的时候这一次写的日志不干净也算)。SUITE 登记了两遍 / 登记了却没有定义、测试文件里有定义了却没登记
也没人调的 _test_ 函数: 不跑, 一句说明退出(这几种都会让测试悄悄少跑)。

为什么拆得开: 每个测试都能离开前后的测试单独跑(run_tests.gd 开头的 _warm_up 先把各张表读进来, 单独跑的 / 排头的和排在后面的一样)。
--alone 把每个测试单独起一个进程跑一遍, 报出不是这样的。

用法:
    python3 tools/run_tests.py --affected      改完只跑受影响的测试(见下); 不跑整套
    python3 tools/run_tests.py                 整套并行跑; 进程数默认是核数的一半、至多 4 个(这台机器 4 个, 约 33 秒; 串行是 105 秒上下)
    python3 tools/run_tests.py --workers 4     指定进程数(1 = 一个进程按次序跑, 输出同老的 godot 命令)
    python3 tools/run_tests.py --only=a,b      只跑这几个(一个进程, 同 godot ... -- --only=a,b; 名字不在整套里的退出码不是 0)
    python3 tools/run_tests.py --list          列出整套的次序(测试名 + 它那一组的标题)
    python3 tools/run_tests.py --alone         每个测试单独起一个进程跑一遍, 报出单独跑会红 / 日志不干净 / 项数和上一次不一样的
    python3 tools/run_tests.py --shuffle 7     次序打乱了分(种子 7; 不给是 1): 每一副里测试前后的搭配都不一样, 查有没有测试靠着前面测试留下的状态
    python3 tools/run_tests_test.py            这个脚本自己的测试(不起 Godot)

--affected(按改动选测试): 哪个测试依赖什么是 tools/test_map.py 记的——每个测试跑的时候进过哪些函数(在那一份插了记录的拷贝里跑出来的)。
改了函数 F 就跑进过 F 的测试, 改了数据 / 场景 / 图就跑引用到它们的测试, 没追踪过的测试(新加的)头一回总会跑; 选出来的这些还是在拷贝里跑
(结果一样), 跑完把它们的记录刷新。--affected --dry-run 只列出会跑哪些、各因为什么; --remap 整套重追一遍(记录从头来)。
资源(这台机器量的): 1 个进程 108 秒、占 1 个核、内存 2.1 GB; 4 个 33 秒、3.7 个核、4.6 GB; 10 个 23 秒、8.3 个核、9.4 GB——
并行不多省 CPU 时间, 只是拿机器换墙上时间, 所以默认 4 个; --affected 选出来的通常只有几个到几十个测试, 多半一个进程就够。

量到的用时会记在 ~/.cache/sword_and_magic/test_timing.json, 下一次按它分; 上一次各个进程的日志在同目录的 last/ 里。
杀进程按进程组(PID), 别用 pkill -f: 模式会连自己那条命令行一起匹配上。
"""
import argparse
import glob
import json
import os
import random
import re
import shutil
import signal
import statistics
import subprocess
import sys
import tempfile
import threading
import time
from concurrent.futures import ThreadPoolExecutor

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, ".."))
sys.path.insert(0, HERE)
import test_map  # noqa: E402  (按改动选测试; 它的常量 CACHE_DIR 和这里的同一个目录)
TESTS = os.path.join(ROOT, "tests", "run_tests.gd")
## 测试按主题分在这里(一个文件一个主题); 入口 run_tests.gd 里只有次序表。登记了的测试在哪个文件里定义都算
TOPICS_DIR = os.path.join(ROOT, "tests", "topics")
SCENE = "res://tests/run_tests.tscn"
## 入口 / 底座编译不过了(那种进程不会自己退, 当场杀)。主题文件编译不过的, 入口自己报一项失败接着跑别的
ENTRY_FAILED = re.compile(r'^ERROR: Failed to load script "res://tests/(run_tests|harness)\.gd"')
CACHE_DIR = os.path.join(os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache"), "sword_and_magic")
TIMING_FILE = os.path.join(CACHE_DIR, "test_timing.json")
LOG_FILE = os.path.join(CACHE_DIR, "last_run.log")
## 上一次跑的各个进程的日志(各进程自己的 user:// 是临时目录, 跑完就删)
LAST_DIR = os.path.join(CACHE_DIR, "last")
TIMINGS_TITLE = "=== timings (s) ==="
NAME = re.compile(r"^_test_[a-z0-9_]+$")
HEADER = re.compile(r"^=== only (\S+) ===$")
SUMMARY = re.compile(r"^=== (\d+) checks, (\d+) failures ===$")
TIMING_ROW = re.compile(r"^(_test_[a-z0-9_]+)\t(\d+(?:\.\d+)?)$")
## 带记录的跑法里每个测试跑完打的一行: TRACE 测试名 编号 编号 ...(它进过的函数; tools/test_map.py 按它记)
TRACE_ROW = re.compile(r"^TRACE\t(_test_[a-z0-9_]+)\t([\d ]*)$")
## 日志里不算干净的行(脚本报错 / 引擎的报错和警告)的开头
DIRTY = ("SCRIPT ERROR", "ERROR", "USER ERROR", "WARNING", "USER WARNING")
PREFIX = "run_tests: "
## 还活着的那几个测试进程: 中途打断(Ctrl-C)的时候按进程组全杀掉, 不留占着 CPU 的
LIVE = []
LIVE_LOCK = threading.Lock()


class SuiteError(Exception):
    """run_tests.gd 的 SUITE 读不出来。fatal = True 的是内容上的错(一个名字登记了两遍 / 登记了却没有定义): 这种不退回去让 Godot 自己列——
    Godot 列出来的会悄悄少一个; False 的只是原文读不懂(格式变了), Godot 自己列的能用"""

    def __init__(self, msg, fatal=False):
        super().__init__(msg)
        self.fatal = fatal


def note(msg):
    print(PREFIX + msg, file=sys.stderr, flush=True)


# ---------------------------------------------------------------- 整套的次序
def test_sources():
    """所有测试文件的原文接在一起(run_tests.gd + tests/topics/*.gd): 核对 SUITE 里登记的测试都有定义用"""
    parts = []
    for path in [TESTS] + sorted(glob.glob(os.path.join(TOPICS_DIR, "*.gd"))):
        with open(path, encoding="utf-8") as f:
            parts.append(f.read())
    return "\n".join(parts)


def read_suite(text, defs=None):
    """从 run_tests.gd 的原文里读出 const SUITE(整套的次序): 一组一行 ["标题", "测试名", ...](收尾多一个逗号也行, 里外都认), # 开头的是注释。
    defs = 到哪儿找测试的定义(test_sources()); 不给 = 就在 text 里找。返回 [(标题, [测试名, ...]), ...]。
    读不动(格式变了 / 一个名字登记了两遍 / 登记了却没有定义的测试)抛 SuiteError"""
    lines = text.split("\n")
    head = "const SUITE: Array = ["
    if head not in lines:
        raise SuiteError("run_tests.gd 里找不到 %r" % head)
    groups = []
    closed = False
    for i in range(lines.index(head) + 1, len(lines)):
        line = lines[i].strip()
        if line == "]":
            closed = True
            break
        if line == "" or line.startswith("#"):
            continue
        # GDScript 的数组里收尾可以多一个逗号(里外都可以): 去掉再按 JSON 读
        row_line = re.sub(r",\s*\]$", "]", line.rstrip(",")).strip()
        try:
            row = json.loads(row_line)
        except ValueError:
            row = None
        if not (isinstance(row, list) and len(row) >= 2 and all(isinstance(x, str) for x in row) and all(NAME.match(x) for x in row[1:])):
            raise SuiteError("run_tests.gd 第 %d 行读不懂: 一组要写成一行 [\"标题\", \"_test_x\", ...]  %s" % (i + 1, line[:70]))
        groups.append((row[0], list(row[1:])))
    if not closed or not groups:
        raise SuiteError("run_tests.gd 的 SUITE 没有收尾的 ] 或者是空的")
    names = [n for _, ns in groups for n in ns]
    twice = sorted({n for n in names if names.count(n) > 1})
    if twice:
        raise SuiteError("SUITE 里登记了两遍: %s" % ", ".join(twice), fatal=True)
    defs = defs if defs is not None else text
    missing = [n for n in names if ("\nfunc %s(" % n) not in defs]
    if missing:
        raise SuiteError("SUITE 里登记了、测试文件里没有定义的测试: %s" % ", ".join(missing), fatal=True)
    return groups


def orphan_tests(defs, names):
    """定义了、没登记进 SUITE、也没有别的函数调它的 _test_ 函数(登记漏了: 这个测试从来不会跑)。返回排好序的名字列表。
    tests/topics/ 里叫 _test_xxx 的辅助函数(别的测试调它)不算"""
    code = "\n".join(line.split("#", 1)[0] for line in defs.split("\n"))   # 注释里的不算(说明文字里写着 --only=_test_xxx 这种)
    return sorted(n for n in set(re.findall(r"^func (_test_[a-z0-9_]+)\(", code, re.M))
                  if n not in set(names) and len(re.findall(r"\b%s\(" % re.escape(n), code)) <= 1)


def registered_names(godot):
    """整套的次序(read_suite)和测试文件的原文; SUITE 的原文读不懂(格式变了)的时候让 Godot 自己列、原文给 None。
    内容上的错(登记了两遍 / 没有定义)在这里就退出"""
    try:
        with open(TESTS, encoding="utf-8") as f:
            defs = test_sources()
            return read_suite(f.read(), defs), defs
    except SuiteError as e:
        if e.fatal:
            sys.exit("%sSUITE 有错: %s" % (PREFIX, e))
        note("SUITE 读不出来(%s), 让 Godot 自己列" % e)
    except OSError as e:
        note("SUITE 读不出来(%s), 让 Godot 自己列" % e)
    return godot_list(godot), None


def godot_list(godot):
    """让 Godot 自己列(run_tests.gd 的 -- --list): 读不懂 SUITE 的原文时用, 慢两秒。返回同 read_suite。
    user:// 换到一个用完就删的临时目录里(--list 本来什么都不动, 这样双保险)"""
    env_dir = tempfile.mkdtemp(prefix="sam_tests_")
    try:
        result = subprocess.run([godot, "--headless", "--path", ROOT, "--fixed-fps", "60", SCENE, "--", "--list"],
                                capture_output=True, text=True, errors="replace", timeout=120, env=user_env(env_dir))
    except (OSError, subprocess.SubprocessError) as e:
        raise SuiteError("godot -- --list 没跑起来: %s" % e)
    finally:
        shutil.rmtree(env_dir, ignore_errors=True)
    groups = []
    for line in result.stdout.split("\n"):
        parts = line.split("\t")
        if len(parts) == 2 and NAME.match(parts[0]):
            if not groups or groups[-1][0] != parts[1]:
                groups.append((parts[1], []))
            groups[-1][1].append(parts[0])
    if not groups or result.returncode != 0:
        raise SuiteError("godot -- --list 没有列出次序(退出码 %s)" % result.returncode)
    return groups


def user_env(env_dir):
    """user:// 换到 env_dir 下(环境变量 XDG_DATA_HOME): 这个进程的测试存档 / 设置文件不和别的进程、不和串行跑的那一套相干"""
    env = dict(os.environ)
    env["XDG_DATA_HOME"] = env_dir
    return env


def godot_cmd(godot, names=None, timing=False, root=None):
    """跑测试的命令行。names 是 None = 整套按次序(不带 --only); 给了就只跑这几个。root 是哪一份工程(默认真的那一份)"""
    cmd = [godot, "--headless", "--path", root or ROOT, "--fixed-fps", "60", SCENE]
    extra = []
    if names is not None:
        extra.append("--only=" + ",".join(names))
    if timing:
        extra.append("--timing")
    return cmd + (["--"] + extra if extra else [])


# ---------------------------------------------------------------- 分给各个进程
def shuffle_deal(names, workers, seed):
    """--shuffle: 次序打乱(种子定死, 能重跑同一副)再轮流发给各个进程, 不看用时。查"哪个测试靠着前面测试留下的状态"用:
    每跑一副, 每个进程里测试前后的搭配都不一样, 有靠的就红了"""
    order = list(names)
    random.Random(seed).shuffle(order)
    return [order[k::workers] for k in range(min(workers, len(order)))]


def assign(names, known, workers):
    """按耗时装箱: 估得最久的先分、给现在合计最闲的那个进程(一样闲的给编号小的); 每个进程里照整套的次序排。
    known = {测试名: 上一次的秒数}; 没量过的按量过的那一些的中位数估(一个都没量过算 1 秒)。返回 [[测试名, ...], ...](空的进程不留)"""
    measured = [known[n] for n in names if known.get(n, 0.0) > 0.0]
    guess = statistics.median(measured) if measured else 1.0
    rank = {n: i for i, n in enumerate(names)}
    est = {n: known.get(n, 0.0) or guess for n in names}
    loads = [0.0] * workers
    buckets = [[] for _ in range(workers)]
    for n in sorted(names, key=lambda n: (-est[n], rank[n])):
        k = min(range(workers), key=lambda j: (loads[j], j))
        buckets[k].append(n)
        loads[k] += est[n]
    return [sorted(b, key=rank.get) for b in buckets if b]


# ---------------------------------------------------------------- 一个进程的日志
def is_boilerplate(line):
    """每个进程开头都有的行: Godot 的版本横幅、空行、开头那一项 DEV MODE 的检查(过了的那一种; 没过的要留着算失败)"""
    return line == "" or line.startswith("Godot Engine v") or line.startswith("  PASS  DEV MODE")


class WorkerLog:
    """一个 Godot 进程的输出, 一行一行喂进来(feed): 按测试切开(并行的时候每个测试前面有一行 === only 名字 ===),
    记下每个测试用了多久(--timing)、哪些行不干净、末行的汇总。整份喂完之后调 finish(): 没见到汇总行的, 最后那一个测试就是没跑完的"""

    def __init__(self):
        self.pre = []              # 第一个测试之前的行(横幅、DEV MODE 那一项); 不带 --only 的时候整份日志都在这里
        self.blocks = {}           # 测试名 -> 它那一段(不含 === only 那一行)
        self.order = []            # 按出现的次序
        self.timings = {}          # 测试名 -> 秒
        self.traces = {}           # 测试名 -> 它进过的函数的编号(带记录的跑法才有)
        self.dirty = []            # (所在的测试名 / None, 那一行)
        self.summary = None        # (项数, 失败数)
        self.load_failed = False   # 脚本解析错了(进程不会自己退出)
        self.unfinished = None     # 喂到最后没收尾的那个测试
        self._current = None
        self._mode = "pre"         # pre | test | timings | done

    def feed(self, line):
        m = TRACE_ROW.match(line)
        if m:   # 记录行不进日志(它是给 tools/test_map.py 看的)
            self.traces[m.group(1)] = [int(x) for x in m.group(2).split()]
            return
        m = SUMMARY.match(line)
        if m:
            self._close()
            self._mode = "done"
            self.summary = (int(m.group(1)), int(m.group(2)))
            return
        if line == TIMINGS_TITLE:
            self._close()
            self._mode = "timings"
            return
        m = HEADER.match(line)
        if m:
            self._close()
            self._current = m.group(1)
            self.blocks[self._current] = []
            self.order.append(self._current)
            self._mode = "test"
            return
        if ENTRY_FAILED.match(line):
            self.load_failed = True
        if line.startswith(DIRTY):
            self.dirty.append((self._current, line))
        if self._mode == "timings":
            m = TIMING_ROW.match(line)
            if m:
                self.timings[m.group(1)] = float(m.group(2))
        elif self._mode == "pre":
            self.pre.append(line)
        elif self._mode == "test":
            self.blocks[self._current].append(line)

    def _close(self):
        """现在的这一段到此为止"""
        self._current = None
        self._mode = "done"

    def finish(self):
        if self.summary is None and self._current is not None:
            self.unfinished = self._current
            self._current = None

    def done(self, name):
        """这个测试是不是跑完了(有它那一段、而且收了尾)"""
        return name in self.blocks and name != self.unfinished


def count_checks(lines):
    """一段输出里的(项数, 失败数)"""
    passed = sum(1 for line in lines if line.startswith("  PASS  "))
    failed = sum(1 for line in lines if line.startswith("  FAIL  "))
    return passed + failed, failed


def kill_tree(proc):
    """按进程组杀(已经退了就算了)"""
    if proc is None:
        return
    try:
        os.killpg(proc.pid, signal.SIGKILL)
    except OSError:
        pass


def kill_all():
    """把还活着的测试进程全杀掉"""
    with LIVE_LOCK:
        for proc in LIVE:
            kill_tree(proc)


def run_process(cmd, env, log_path, timeout, root=None):
    """起一个进程: 输出一行一行喂给 WorkerLog、原样抄一份到 log_path。入口的脚本解析错了("Failed to load script … run_tests.gd / harness.gd")当场杀——那种进程不会自己退出;
    超过 timeout 秒也杀。返回 (WorkerLog, 退出码或 "KILLED" / "TIMEOUT" / "NOT STARTED", 用了几秒)"""
    log = WorkerLog()
    t0 = time.time()
    try:
        proc = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, env=env, start_new_session=True, cwd=root or ROOT)
    except OSError as e:
        note("起不来 %s: %s" % (cmd[0], e))
        return log, "NOT STARTED", time.time() - t0
    with LIVE_LOCK:
        LIVE.append(proc)
    why = [None]

    def expire():
        why[0] = why[0] or "TIMEOUT"
        kill_tree(proc)

    watch = threading.Timer(timeout, expire)
    watch.start()
    try:
        with open(log_path, "wb") as f:
            for raw in proc.stdout:
                f.write(raw)
                line = raw.decode("utf-8", "replace").rstrip("\r\n")
                log.feed(line)
                if log.load_failed:
                    why[0] = "KILLED"
                    kill_tree(proc)
                    break
        code = proc.wait()
    finally:
        watch.cancel()
        kill_tree(proc)
        with LIVE_LOCK:
            LIVE.remove(proc)
    log.finish()
    return log, why[0] or code, time.time() - t0


# ---------------------------------------------------------------- 整套并行跑
def merge(groups, results):
    """按整套的次序把各个进程的输出接起来: 开头那一段(横幅 + DEV MODE 那一项)只算第一个进程的, 别的进程开头多出来的行接在它后面;
    每组一行 === 标题 ===, 下面是各个测试自己的那一段。没跑完的补一行 FAIL。返回 (接好的行, 没跑完的 {测试名: 原因})"""
    out, blocks, missing = [], {}, {}
    for k, (log, code, _secs, plan) in enumerate(results):
        out += log.pre if k == 0 else [line for line in log.pre if not is_boilerplate(line)]
        for name in plan:
            if log.done(name):
                blocks[name] = log.blocks[name]
            else:
                missing[name] = "process %d ended with %s" % (k, code)
    for title, names in groups:
        out.append("=== %s ===" % title)
        for name in names:
            out += blocks[name] if name in blocks else ["  FAIL  %s: not run (%s)" % (name, missing.get(name, "not scheduled"))]
    return out, missing


def load_timing():
    """test_timing.json: {"tests": {测试名: {"secs": 秒, "checks": 项数}}, "total_checks": 上一次整套的项数}; 没有是 {}"""
    try:
        with open(TIMING_FILE, encoding="utf-8") as f:
            data = json.load(f)
    except (OSError, ValueError):
        return {}
    return data if isinstance(data, dict) and isinstance(data.get("tests", {}), dict) else {}


def all_done(log, plan):
    """这个进程名单上的测试是不是都跑完了(并行的按测试切开了一个个看; 不带 --only 的那一个见到汇总行就是都跑完了)"""
    return bool(log.summary) and (not log.order and not log.load_failed or all(log.done(name) for name in plan))


def save_timing(before, results):
    """把这一次量到的并进 test_timing.json(没量到的留原来的)。整套的项数只在每个测试都跑完了、没有失败的时候记"""
    tests = dict(before.get("tests", {}))
    for log, _code, _secs, plan in results:
        for name in plan:
            if name in log.timings and (log.done(name) or not log.order and bool(log.summary)):
                row = {"secs": round(log.timings[name], 3)}
                if name in log.blocks:
                    row["checks"] = count_checks(log.blocks[name])[0]
                elif name in tests and "checks" in tests[name]:
                    row["checks"] = tests[name]["checks"]
                tests[name] = row
    total = before.get("total_checks")   # 这一遍没跑完 / 有失败的, 整套的项数留着上一次的
    if all(all_done(log, plan) and log.summary[1] == 0 for log, _c, _s, plan in results):
        # DEV MODE 那一项每个进程各查了一遍, 整套只算一次
        total = sum(log.summary[0] for log, _c, _s, _p in results) - (len(results) - 1)
    data = {"updated": time.strftime("%Y-%m-%d %H:%M:%S"), "total_checks": total, "tests": tests}
    os.makedirs(CACHE_DIR, exist_ok=True)
    with open(TIMING_FILE, "w", encoding="utf-8") as f:
        json.dump(data, f, indent=1, sort_keys=True)
    return total


def dirty_kinds(dirty):
    """不干净的行按种类数: {"SCRIPT ERROR": 2, "WARNING": 52}"""
    kinds = {}
    for _name, line in dirty:
        kind = line.split(":", 1)[0]
        kinds[kind] = kinds.get(kind, 0) + 1
    return kinds


def run_parallel(groups, workers, timing, godot, timeout, use_cache, shuffle=None, root=None, trace=None):
    """按耗时装箱分给几个进程跑, 输出按 groups 的次序接起来。root 是哪一份工程(默认真的那一份)。
    trace = (Mapping, 追踪那一刻的树, 编号表, 是不是整套重追): 带记录的跑法——在插了记录的那一份拷贝里跑, 跑完把记录并进 Mapping;
    groups 不是整套的时候(--affected 选出来的那一些)只有一个进程也带 --only。返回退出码"""
    names = [n for _, ns in groups for n in ns]
    known = {n: t.get("secs", 0.0) for n, t in timing.get("tests", {}).items() if isinstance(t, dict)}
    plan = shuffle_deal(names, workers, shuffle) if shuffle is not None else assign(names, known, workers)
    single = len(plan) == 1 and trace is None   # 整套、一个进程: 不带 --only, 日志原样就是整套的次序
    note("%d tests, %d process%s%s" % (len(names), len(plan), "" if single else "es",
                                       " (shuffle %d)" % shuffle if shuffle is not None else "" if known else " (nothing timed yet: spread evenly)"))
    os.makedirs(LAST_DIR, exist_ok=True)
    # 各进程的 user:// 放在这一次自己的临时目录里(两套同时跑也不相干), 跑完删掉; 日志留在 last/ 里
    ud_root = tempfile.mkdtemp(prefix="sam_tests_")
    t0 = time.time()

    def one(k):
        names_k = plan[k]
        est = sum(known.get(n, 0.0) or 0.0 for n in names_k)
        log, code, secs = run_process(godot_cmd(godot, None if single else names_k, True, root), user_env(os.path.join(ud_root, "ud%d" % k)),
                                      os.path.join(LAST_DIR, "worker%d.log" % k), timeout or max(180.0, 8.0 * est + 60.0), root)
        shown = "%4s checks, %3s failures" % (log.summary[0] if log.summary else "-", log.summary[1] if log.summary else "-")
        note("process %2d done in %5.1f s: %2d tests, %s%s" % (k, secs, len(names_k), shown, "" if code == 0 else "  exit %s" % code))
        return log, code, secs, names_k

    pool = ThreadPoolExecutor(len(plan))
    try:
        results = list(pool.map(one, range(len(plan))))
    except KeyboardInterrupt:
        kill_all()   # 先把测试进程杀掉再等线程收尾(不然要等它们自己跑完)
        pool.shutdown(wait=True)
        shutil.rmtree(ud_root, ignore_errors=True)
        raise
    pool.shutdown(wait=True)
    shutil.rmtree(ud_root, ignore_errors=True)
    wall = time.time() - t0
    if single:   # 不带 --only 的那一个进程: 日志原样就是整套的次序(开头那一段 + 各组), 只少了 --timing 的那一块
        lines = results[0][0].pre + (["=== %d checks, %d failures ===" % results[0][0].summary] if results[0][0].summary else [])
        missing = {}
    else:
        lines, missing = merge(groups, results)
        checks, failures = count_checks(lines)
        lines.append("=== %d checks, %d failures ===" % (checks, failures))
    if single and not results[0][0].summary:
        lines.append("  FAIL  the test process ended without a summary line (%s)" % results[0][1])
    with open(LOG_FILE, "w", encoding="utf-8") as f:
        f.write("\n".join(lines) + "\n")
    print("\n".join(lines))
    sys.stdout.flush()
    checks, failures = count_checks(lines)
    # 不干净的行: 在某个测试里的(所在的测试名不是 None)才是测试 / 规则的事; 都在开头那一段的是引擎起进程时报的
    # (没装 Spine 运行库的时候每个进程开头各 3 条 "Error loading extension" 那种), 不用重放哪个进程
    dirty = [(k, name, line) for k, (log, _c, _s, _p) in enumerate(results) for name, line in log.dirty]
    if dirty:
        kinds = ", ".join("%d %s" % (v, kind) for kind, v in sorted(dirty_kinds([(n, l) for _k, n, l in dirty]).items()))
        note("log not clean: " + kinds + ("" if any(name for _k, name, _l in dirty) else "  (all of it before the first test of each process: engine start-up lines)"))
    for k, (log, code, _secs, names_k) in enumerate(results):
        if code not in (0, 1) or (log.summary and log.summary[1]) or any(name for name, _l in log.dirty) or log.unfinished:
            note("replay process %d: %s" % (k, " ".join(godot_cmd(godot, None if single else names_k))))
    if trace is not None:
        mapping, state, table, replace = trace
        fresh = 0
        for log, _code, _secs, plan_k in results:
            for name in plan_k:   # 跑完了的才刷新(超时 / 被杀的那种记录不全, 留着上一次的基准, 下回还会被选上)
                if name in log.traces and log.done(name):
                    mapping.record(name, test_map.hit_names(table, log.traces[name]), state, replace)
                    fresh += 1
        if fresh:
            mapping.save()
        if fresh < len(names):
            note("trace: %d of the %d tests that ran left a complete record; the others keep their old one" % (fresh, len(names)))
        note("replay lines above run in the real tree, without tracing")
    if failures or dirty:
        note("log: %s  (each process: %s)" % (LOG_FILE, LAST_DIR))
    total = save_timing(timing, results) if use_cache and shuffle is None else None   # 打乱了分的不记(估用时不靠它); 带记录的跑得慢一点, 也不记
    if total is not None and timing.get("total_checks") and total != timing["total_checks"]:
        note("checks: %d (last time %s)" % (total, timing["total_checks"]))
    note("%d process%s, wall %.1f s, %d checks, %d failures" % (len(results), "" if single else "es", wall, checks, failures))
    return 1 if failures or any(code not in (0, 1) for _l, code, _s, _n in results) else 0


def run_affected(groups, godot, timing, workers, timeout, remap=False, dry_run=False):
    """--affected: 只跑依赖"上一次追踪之后改过的东西"的测试(tools/test_map.py)。选出来的在插了记录的那一份拷贝里跑、跑完刷新记录。
    --dry-run 只列出来。返回退出码"""
    names = [n for _, ns in groups for n in ns]
    mapping = test_map.Mapping(names)
    index = test_map.Index()
    with test_map.Locked():
        state = test_map.capture_state()
        if state is None:
            sys.exit(PREFIX + "--affected 要在 git 仓库里用(改动是和上一次追踪时的提交比出来的)")
        if not mapping.complete() and not remap:
            note("no complete record yet (%d of %d tests traced): tracing the whole suite this once" % (len(mapping.tests), len(names)))
        chosen = [(n, "traced again from scratch") for n in names] if remap else test_map.select(names, mapping, index)
        if dry_run:
            for name, reason in chosen:
                print("%s\t%s" % (name, reason))
        picked = [n for n, _r in chosen]
        why = {}
        for _n, reason in chosen:
            key = reason.split(":")[0].strip() if ":" in reason else reason
            why[key] = why.get(key, 0) + 1
        top = sorted(why.items(), key=lambda kv: -kv[1])
        note("affected: %d of %d tests%s" % (len(picked), len(names), "" if top else " (nothing they depend on has changed since they were last traced)"))
        if len(top) > 1 or top and top[0][1] != len(picked):
            note("  because of: " + ", ".join("%s (%d)" % kv for kv in top[:10]) + (", …" if len(top) > 10 else ""))
        if dry_run or not picked:
            return 0
        table = test_map.sync_scratch(index, mapping)
        sub = [(title, [n for n in ns if n in set(picked)]) for title, ns in groups]
        sub = [(title, ns) for title, ns in sub if ns]
        known = {n: t.get("secs", 0.0) for n, t in timing.get("tests", {}).items() if isinstance(t, dict)}
        est = sum(known.get(n, 0.0) for n in picked)
        # 选出来的活 20 秒开一个进程: 几个测试的时候一个进程就够(起一个进程要 2 秒多)
        procs = max(1, min(workers, int(-(-est // 20.0)) if est else 1))
        return run_parallel(sub, procs, timing, godot, timeout, False, root=test_map.COPY_DIR, trace=(mapping, state, table, remap))


def run_alone(groups, workers, timing, godot, timeout):
    """每个测试单独起一个进程跑一遍(--alone): 报出单独跑会红的、日志不干净的、项数和上一次整套不一样的。返回退出码"""
    names = [n for _, ns in groups for n in ns]
    known = timing.get("tests", {})
    tmp = tempfile.mkdtemp(prefix="sam_alone_")
    logs = os.path.join(LAST_DIR, "alone")
    shutil.rmtree(logs, ignore_errors=True)
    os.makedirs(logs, exist_ok=True)

    def one(name):
        log, code, secs = run_process(godot_cmd(godot, [name]), user_env(os.path.join(tmp, name)), os.path.join(logs, name + ".log"), timeout or 240.0)
        return name, log, code

    t0 = time.time()
    pool = ThreadPoolExecutor(workers)
    try:
        results = list(pool.map(one, names))
    except KeyboardInterrupt:
        kill_all()
        pool.shutdown(wait=True)
        shutil.rmtree(tmp, ignore_errors=True)
        raise
    pool.shutdown(wait=True)
    shutil.rmtree(tmp, ignore_errors=True)
    red, dirty, other = [], [], []
    for name, log, code in results:
        n, failed = count_checks(log.blocks.get(name, []))
        if code != 0 or failed or not log.done(name):
            red.append("%s (exit %s, %d of %d checks failed)" % (name, code, failed, n))
        if log.dirty:
            dirty.append("%s (%d lines: %s)" % (name, len(log.dirty), ", ".join("%d %s" % (v, k) for k, v in sorted(dirty_kinds(log.dirty).items()))))
        row = known.get(name)
        want = row.get("checks") if isinstance(row, dict) else None
        if want is not None and want != n:
            other.append("%s (%d checks, last full run %d)" % (name, n, want))
    for label, items in (("red when run alone", red), ("log not clean when run alone", dirty), ("another number of checks than in the last full run", other)):
        note("%s: %d" % (label, len(items)))
        for item in items:
            note("  " + item)
    note("%d tests, one process each, %d at a time, %.1f s; logs in %s" % (len(names), workers, time.time() - t0, logs))
    return 1 if red or dirty else 0


def default_workers():
    """核数的一半, 至多 4 个。这台机器上量过: 1 个进程 108 秒 / 占 1 个核 / 2.1 GB, 4 个 33 秒 / 3.7 个核 / 4.6 GB,
    10 个 23 秒 / 8.3 个核 / 9.4 GB——再多只是把机器占满, 换不来几秒"""
    return max(1, min((os.cpu_count() or 4) // 2, 4))


def main():
    parser = argparse.ArgumentParser(description="整套测试并行跑; --affected 只跑受影响的测试(见文件头)")
    parser.add_argument("--workers", type=int, default=None, help="进程数(默认核数的一半, 至多 4); 1 = 一个进程按次序跑")
    parser.add_argument("--affected", action="store_true", help="只跑受影响的测试: 依赖上一次追踪之后改过的函数 / 文件的那些(见文件头)")
    parser.add_argument("--remap", action="store_true", help="整套重追一遍(哪个测试依赖什么从头记); 跑的是整套")
    parser.add_argument("--dry-run", action="store_true", help="和 --affected 一起: 只列出会跑哪些、各因为什么, 不跑")
    parser.add_argument("--only", default=None, help="只跑这几个测试(逗号隔开), 一个进程")
    parser.add_argument("--list", action="store_true", help="列出整套的次序")
    parser.add_argument("--alone", action="store_true", help="每个测试单独起一个进程跑一遍")
    parser.add_argument("--shuffle", type=int, nargs="?", const=1, default=None, metavar="SEED",
                        help="次序打乱了分(不看用时): 查有没有测试靠着前面测试留下的状态; 不给种子是 1")
    parser.add_argument("--no-cache", action="store_true", help="这一次不按、也不记量到的时间")
    parser.add_argument("--timeout", type=float, default=None, help="每个进程最多跑几秒(默认按估的用时算)")
    parser.add_argument("--strict", action="store_true", help="日志不干净也算失败")
    parser.add_argument("--godot", default=None, help="Godot 的可执行文件(默认 PATH 里的 godot)")
    args = parser.parse_args()
    godot = args.godot or "godot"
    if shutil.which(godot) is None:
        sys.exit("%s找不到 %s" % (PREFIX, godot))
    if not os.path.exists(TESTS):
        sys.exit("%s找不到 %s" % (PREFIX, TESTS))
    if args.timeout is not None and not args.timeout > 0:
        sys.exit("%s--timeout 要是正数" % PREFIX)
    if args.only is not None:
        names = [n for n in args.only.split(",") if n]
        if not names or not all(NAME.match(n) for n in names):
            sys.exit("%s--only 里不是测试名: %s" % (PREFIX, args.only))
        # 名字不在整套里的不起进程(Godot 那边只报一条、不记失败, 退出码会是 0)
        unknown = [n for n in names if n not in {m for _, ns in registered_names(godot)[0] for m in ns}]
        if unknown:
            sys.exit("%s--only 里的测试不在整套里(次序看 --list): %s" % (PREFIX, ", ".join(unknown)))
        return subprocess.call(godot_cmd(godot, names), cwd=ROOT)
    groups, defs = registered_names(godot)
    orphans = orphan_tests(defs, [n for _, ns in groups for n in ns]) if defs is not None else []
    if orphans:
        sys.exit("%s测试定义了却没登记进 SUITE(它们不会跑): %s" % (PREFIX, ", ".join(orphans)))
    if args.list:
        for _title, names in groups:
            for name in names:
                print("%s\t%s" % (name, _title))
        return 0
    workers = max(1, min(args.workers or default_workers(), sum(len(ns) for _, ns in groups)))
    timing = {} if args.no_cache else load_timing()
    log_before = os.path.getmtime(LOG_FILE) if os.path.exists(LOG_FILE) else None   # --strict 只看这一次写的日志
    if args.affected or args.remap:
        code = run_affected(groups, godot, timing, workers, args.timeout, args.remap, args.dry_run)
    elif args.dry_run:
        sys.exit(PREFIX + "--dry-run 要和 --affected 一起给")
    elif args.alone:
        code = run_alone(groups, workers, timing, godot, args.timeout)
    else:
        code = run_parallel(groups, workers, timing, godot, args.timeout, not args.no_cache, args.shuffle)
    if args.strict and os.path.exists(LOG_FILE) and os.path.getmtime(LOG_FILE) != log_before:
        with open(LOG_FILE, encoding="utf-8") as f:
            if any(line.startswith(DIRTY) for line in f):
                note("--strict: log not clean")
                code = 1
    return code


if __name__ == "__main__":
    try:
        sys.exit(main())
    except KeyboardInterrupt:
        kill_all()
        sys.exit(130)
