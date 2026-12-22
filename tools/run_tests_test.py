#!/usr/bin/env python3
"""run_tests.py 的测试: 不起 Godot。读次序(read_suite)、按耗时装箱(assign)、打乱分(shuffle_deal)、一个进程的日志怎么切(WorkerLog)、
把各个进程接起来(merge)、量到的时间怎么记(save_timing)、命令行怎么拼(godot_cmd), 都拿现成的文本喂;
最后真的跑一次 --list 和几次写错的命令行(也不起 Godot: 名字写错的在起进程之前就退了); 内容上的错分不分得清(fatal)、没登记的测试认不认得出(orphan_tests)。
用法: python3 tools/run_tests_test.py [run_tests.py 的路径]   (不给就是同目录的那一份; 临时文件放系统临时目录, 跑完删掉)"""
import contextlib
import importlib.util
import io
import json
import os
import shutil
import subprocess
import sys
import tempfile
import time

HERE = os.path.dirname(os.path.abspath(__file__))
PASSED = []


def check(name, ok):
    PASSED.append((name, bool(ok)))
    print("%s %s" % ("PASS" if ok else "FAIL", name))


def load(path):
    spec = importlib.util.spec_from_file_location("run_tests_under_test", path)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def suite_error(rt, text, defs=None):
    """read_suite(text, defs) 抛的 SuiteError 说了什么; 没抛是 None"""
    try:
        rt.read_suite(text, defs)
    except rt.SuiteError as e:
        return str(e)
    return None


def suite_fatal(rt, text, defs=None):
    """read_suite(text, defs) 抛的 SuiteError 是不是内容上的错(fatal: 不能退回去让 Godot 自己列); 没抛是 None"""
    try:
        rt.read_suite(text, defs)
    except rt.SuiteError as e:
        return e.fatal
    return None


def feed(rt, lines):
    """把一整个进程的日志喂进去, 收尾"""
    log = rt.WorkerLog()
    for line in lines:
        log.feed(line)
    log.finish()
    return log


SRC = '''extends Node
func _test_a() -> void:
	pass
func _test_b() -> void:
	pass
func _test_c() -> void:
	pass
func _test_d() -> void:
	pass
func _test_e() -> void:
	pass
const SUITE: Array = [
	# 注释行不算
	["one: a", "_test_a"],
	["two: c, b", "_test_c", "_test_b",],
	["three", "_test_e", "_test_d"],
]
'''
PRE = ["Godot Engine v4.7.2.stable.official.ed1daf0bf", "", "  PASS  DEV MODE: off unless -- --dev is on the command line"]
LOG = PRE + [
    "=== only _test_a ===",
    "  PASS  A1",
    "WARNING: MonsterDB: 怪物 'slime': 没有掉落表 'slime'",
    "     at: push_warning (core/variant/variant_utility.cpp:1033)",
    "  FAIL  A2",
    "=== only _test_b ===",
    "dungeon layout (seed 1):",
    ".S111",
    "  PASS  B1",
    "=== timings (s) ===",
    "_test_a\t1.234",
    "_test_b\t0.500",
    "=== 5 checks, 1 failures ===",
]


def main():
    started = time.time()
    path = os.path.abspath(sys.argv[1]) if len(sys.argv) > 1 else os.path.join(HERE, "run_tests.py")
    rt = load(path)
    work = tempfile.mkdtemp(prefix="run_tests_test_")

    # ---------------------------------------------------------------- 读次序
    groups = rt.read_suite(SRC)
    check("读次序: 一组一行, 注释 / 收尾的逗号都认, 按原次序",
          groups == [("one: a", ["_test_a"]), ("two: c, b", ["_test_c", "_test_b"]), ("three", ["_test_e", "_test_d"])])
    check("读次序: 找不到 const SUITE 报出来", "找不到" in (suite_error(rt, "extends Node\n") or "x"))
    check("读次序: 没有收尾的 ] 报出来", "收尾" in (suite_error(rt, SRC.replace("]\n", "")) or "x"))
    check("读次序: 一组写得不合规(测试名不对)报出是第几行",
          "第 15 行" in (suite_error(rt, SRC.replace('"_test_c", "_test_b",', '"_test_c", "test_b",')) or "x"))
    check("读次序: 一个名字登记了两遍报出来", "登记了两遍" in (suite_error(rt, SRC.replace('"_test_e", "_test_d"', '"_test_e", "_test_d", "_test_a"')) or "x"))
    check("读次序: 登记了没有定义的测试报出来", "没有定义的测试: _test_zzz" in (suite_error(rt, SRC.replace('"_test_e", "_test_d"', '"_test_e", "_test_zzz"')) or "x"))
    check("读次序: 定义可以不在 SUITE 所在的那份原文里(测试分在几个文件里): defs 里有就算, 那里也没有才报",
          suite_error(rt, SRC.replace("func _test_e(", "func _test_gone("), SRC) is None
          and "没有定义的测试: _test_e" in (suite_error(rt, SRC.replace("func _test_e(", "func _test_gone("), SRC.replace("func _test_e(", "func _test_gone(")) or "x"))
    check("读次序: 登记了两遍 / 登记了却没有定义是内容上的错(fatal: 不退回去让 Godot 自己列, 它列出来的会悄悄少一个); 原文读不懂的不是(让 Godot 列)",
          suite_fatal(rt, SRC.replace('"_test_e", "_test_d"', '"_test_e", "_test_d", "_test_a"')) is True
          and suite_fatal(rt, SRC.replace('"_test_e", "_test_d"', '"_test_e", "_test_zzz"')) is True
          and suite_fatal(rt, "extends Node\n") is False and suite_fatal(rt, SRC.replace("]\n", "")) is False)
    five = ["_test_a", "_test_b", "_test_c", "_test_d", "_test_e"]
    helpers = SRC + "func _test_sub() -> void:\n\tpass\nfunc _test_caller() -> void:\n\t_test_sub()\n"
    check("没登记的测试: 定义了、没进 SUITE、也没人调的报出来; 进了 SUITE 的 / 别的函数调的(tests/topics/ 里叫 _test_xxx 的辅助函数)不算",
          rt.orphan_tests(SRC, five) == [] and rt.orphan_tests(helpers, five) == ["_test_caller"]
          and rt.orphan_tests(helpers, five + ["_test_caller"]) == [] and rt.orphan_tests(SRC, five[:3]) == ["_test_d", "_test_e"])
    real = os.path.join(rt.ROOT, "tests", "run_tests.gd")
    real_defs = rt.test_sources()
    with open(real, encoding="utf-8") as f:
        real_groups = rt.read_suite(f.read(), real_defs)
    real_names = [n for _, ns in real_groups for n in ns]
    check("真的 run_tests.gd 读得出来: 一百多个测试、名字不重、每个都在测试文件里有定义", len(real_names) > 150 and len(set(real_names)) == len(real_names)
          and all(("\nfunc %s(" % n) in real_defs for n in real_names))
    check("真的测试文件里没有定义了却没登记、也没人调的测试(登记漏了的从来不会跑)", rt.orphan_tests(real_defs, real_names) == [])

    # ---------------------------------------------------------------- 分给各个进程
    names = ["_test_a", "_test_b", "_test_c", "_test_d", "_test_e"]
    known = {"_test_a": 5.0, "_test_b": 4.0, "_test_c": 3.0, "_test_d": 2.0, "_test_e": 1.0}
    plan = rt.assign(names, known, 2)
    # 5 -> 0 号, 4 -> 1 号, 3 -> 1 号(4 < 5), 2 -> 0 号(5 < 7), 1 -> 两边一样闲(7 / 7)给编号小的: 8 和 7
    check("装箱: 长的先分、给最闲的(一样闲的给编号小的), 每个进程里照次序排", plan == [["_test_a", "_test_d", "_test_e"], ["_test_b", "_test_c"]])
    plan3 = rt.assign(names, known, 3)
    check("装箱: 每个测试只分一次、进程里照次序、三个进程一样长(5 / 5 / 5)",
          sorted(n for b in plan3 for n in b) == sorted(names) and plan3 == [sorted(b, key=names.index) for b in plan3]
          and sorted(sum(known[n] for n in b) for b in plan3) == [5.0, 5.0, 5.0])
    check("装箱: 同样的输入分出来一样", plan3 == rt.assign(names, known, 3))
    even = rt.assign(names, {}, 2)
    check("装箱: 一个都没量过按一样长估, 轮流分", even == [["_test_a", "_test_c", "_test_e"], ["_test_b", "_test_d"]])
    half = rt.assign(names, {"_test_a": 8.0, "_test_b": 2.0}, 2)
    check("装箱: 没量过的按量过的中位数估(5): a + e 一边、b + c + d 一边",
          half == [["_test_a", "_test_e"], ["_test_b", "_test_c", "_test_d"]])
    check("装箱: 进程比测试多的时候空的不留", rt.assign(names[:2], known, 5) == [["_test_a"], ["_test_b"]])
    check("打乱分: 种子定了分法就定了, 每个测试只出现一次", rt.shuffle_deal(names, 2, 7) == rt.shuffle_deal(names, 2, 7)
          and sorted(n for b in rt.shuffle_deal(names, 2, 7) for n in b) == sorted(names))
    check("打乱分: 种子不同分法不同", rt.shuffle_deal(names, 2, 7) != rt.shuffle_deal(names, 2, 8))
    check("打乱分: 轮流发(第 k 个进程拿第 k, k+n, k+2n 个)", rt.shuffle_deal(names, 2, 7) == [rt.shuffle_deal(names, 1, 7)[0][0::2], rt.shuffle_deal(names, 1, 7)[0][1::2]])

    # ---------------------------------------------------------------- 一个进程的日志
    log = feed(rt, LOG)
    check("日志: 开头那一段、按测试切开、次序", log.pre == PRE and log.blocks["_test_a"] == LOG[4:8] and log.blocks["_test_b"] == LOG[9:12] and log.order == ["_test_a", "_test_b"])
    check("日志: 不干净的行记下是哪个测试的", log.dirty == [("_test_a", "WARNING: MonsterDB: 怪物 'slime': 没有掉落表 'slime'")])
    check("日志: 量到的时间", log.timings == {"_test_a": 1.234, "_test_b": 0.5})
    check("日志: 末行的汇总", log.summary == (5, 1))
    check("日志: 见了汇总行就没有没跑完的", log.unfinished is None and log.done("_test_a") and log.done("_test_b"))
    cut = feed(rt, LOG[:12])
    check("日志: 没有汇总行的, 最后那一个测试是没跑完的(前面的算跑完)", cut.unfinished == "_test_b" and cut.done("_test_a") and not cut.done("_test_b"))
    broken = feed(rt, PRE + ['ERROR: Failed to load script "res://tests/run_tests.gd" with error "Compilation failed".'])
    check("日志: 脚本解析错了认得出来(run_process 一见就杀)", broken.load_failed and broken.dirty[0][1].startswith("ERROR: Failed to load script"))
    topic = feed(rt, PRE + ['ERROR: Failed to load script "res://tests/topics/items.gd" with error "Parse error".', "  FAIL  _test_x: res://tests/topics/items.gd 编译不过"])
    base = feed(rt, PRE + ['ERROR: Failed to load script "res://tests/harness.gd" with error "Compilation failed".'])
    check("日志: 主题文件编译不过的不算(入口自己报一项失败接着跑别的); 底座 harness.gd 编译不过才算",
          not topic.load_failed and topic.dirty[0][1].startswith("ERROR: Failed to load script") and base.load_failed)
    seq = feed(rt, PRE + ["=== dungeon layout generation ===", "  PASS  X", "=== timings (s) ===", "_test_x\t0.100", "=== 4 checks, 0 failures ==="])
    check("日志: 不带 --only 的那一个进程整份都在开头那一段里, 时间照样读到",
          seq.order == [] and seq.pre == PRE + ["=== dungeon layout generation ===", "  PASS  X"] and seq.timings == {"_test_x": 0.1})
    check("all_done: 并行的按测试一个个看; 串行的见了汇总行就算", rt.all_done(log, ["_test_a", "_test_b"]) and not rt.all_done(cut, ["_test_a", "_test_b"])
          and rt.all_done(seq, ["_test_x"]) and not rt.all_done(broken, []))
    check("数项: PASS / FAIL 各几条", rt.count_checks(["  PASS  a", "  FAIL  b", "  PASSX c", "  FAIL  d"]) == (3, 2))
    check("不干净的行按种类数", rt.dirty_kinds([("a", "WARNING: x"), ("a", "SCRIPT ERROR: y"), ("b", "WARNING: z"), (None, "ERROR: q")]) == {"WARNING": 2, "SCRIPT ERROR": 1, "ERROR": 1})
    check("开头那些每遍都有的行: 横幅 / 空行 / 过了的 DEV MODE; 没过的 DEV MODE 不算",
          rt.is_boilerplate("") and rt.is_boilerplate("Godot Engine v4.7.2") and rt.is_boilerplate("  PASS  DEV MODE: x") and not rt.is_boilerplate("  FAIL  DEV MODE: x")
          and not rt.is_boilerplate("WARNING: startup"))

    # ---------------------------------------------------------------- 把各个进程接起来
    w0 = feed(rt, PRE + ["=== only _test_a ===", "  PASS  A1", "=== only _test_b ===", "  PASS  B1", "=== timings (s) ===",
                         "_test_a\t1.000", "_test_b\t2.000", "=== 4 checks, 0 failures ==="])
    w1 = feed(rt, PRE + ["WARNING: only in process 1", "=== only _test_c ===", "  FAIL  C1", "=== timings (s) ===", "_test_c\t3.000",
                         "=== 3 checks, 1 failures ==="])
    w2 = feed(rt, PRE + ["=== only _test_e ===", "  PASS  E1"])   # 没跑完就被杀了: _test_d 连开头都没有
    groups = [("g one", ["_test_a", "_test_b"]), ("g two", ["_test_c", "_test_d", "_test_e"])]
    results = [(w0, 0, 1.5, ["_test_a", "_test_b"]), (w1, 1, 2.5, ["_test_c"]), (w2, "KILLED", 9.0, ["_test_e", "_test_d"])]
    lines, missing = rt.merge(groups, results)
    want = PRE + ["WARNING: only in process 1", "=== g one ===", "  PASS  A1", "  PASS  B1", "=== g two ===", "  FAIL  C1",
                  "  FAIL  _test_d: not run (process 2 ended with KILLED)", "  FAIL  _test_e: not run (process 2 ended with KILLED)"]
    check("接起来: 开头那一段只算第一个进程的(别的进程开头多出来的行接在后面), 每组一行标题, 测试按整套的次序, 没跑的补 FAIL",
          lines == want)
    check("接起来: 没跑完的记下原因(没收尾的 _test_e、连开头都没有的 _test_d)",
          missing == {"_test_e": "process 2 ended with KILLED", "_test_d": "process 2 ended with KILLED"})
    check("接起来: 接好的数得出项数和失败数(补的 FAIL 也算)", rt.count_checks(lines) == (6, 3))

    # ---------------------------------------------------------------- 量到的时间怎么记
    home = rt.CACHE_DIR
    rt.CACHE_DIR = work
    rt.TIMING_FILE = os.path.join(work, "test_timing.json")
    before = {"tests": {"_test_a": {"secs": 9.0, "checks": 99}, "_test_gone": {"secs": 7.0}}, "total_checks": 100}
    total = rt.save_timing(before, results)
    saved = json.load(open(rt.TIMING_FILE, encoding="utf-8"))
    check("记时间: 跑完的记秒数和项数, 没跑完的不动(留原来的), 别的测试留着", total == 100 and saved["total_checks"] == 100
          and saved["tests"]["_test_a"] == {"secs": 1.0, "checks": 1} and saved["tests"]["_test_b"] == {"secs": 2.0, "checks": 1}
          and saved["tests"]["_test_c"] == {"secs": 3.0, "checks": 1} and "_test_e" not in saved["tests"] and saved["tests"]["_test_gone"] == {"secs": 7.0})
    green = [(w0, 0, 1.0, ["_test_a", "_test_b"]), (feed(rt, PRE + ["=== only _test_e ===", "  PASS  E1", "=== timings (s) ===", "_test_e\t0.250", "=== 2 checks, 0 failures ==="]), 0, 1.0, ["_test_e"])]
    check("记时间: 都跑完了、没有失败的才记整套的项数(DEV MODE 每个进程查了一遍, 只算一次)", rt.save_timing(before, green) == 2 + 2 + 2 - 1)
    single = [(seq, 0, 1.0, ["_test_x"])]
    check("记时间: 串行的那一个进程没有按测试切开, 时间照样记(项数留原来那一行的)", rt.save_timing(before, single) == 4
          and json.load(open(rt.TIMING_FILE, encoding="utf-8"))["tests"]["_test_x"] == {"secs": 0.1})
    whole = rt.load_timing()
    with open(rt.TIMING_FILE, "w", encoding="utf-8") as f:
        f.write("{oops")
    check("记时间: 文件读得回来; 坏了的 / 没有的当空的", whole.get("tests", {}).get("_test_x") == {"secs": 0.1} and rt.load_timing() == {})
    rt.CACHE_DIR, rt.TIMING_FILE = home, os.path.join(home, "test_timing.json")

    # ---------------------------------------------------------------- 命令行
    check("命令行: 整套(不带 --only)、只跑几个、带 --timing", rt.godot_cmd("godot") == ["godot", "--headless", "--path", rt.ROOT, "--fixed-fps", "60", rt.SCENE]
          and rt.godot_cmd("godot", ["_test_a", "_test_b"], True)[-2:] == ["--only=_test_a,_test_b", "--timing"]
          and rt.godot_cmd("godot", ["_test_a"])[-1] == "--only=_test_a")
    env = rt.user_env(os.path.join(work, "ud7"))
    check("命令行: user:// 换到这一个进程自己的目录下(XDG_DATA_HOME), 别的环境变量照旧",
          env["XDG_DATA_HOME"] == os.path.join(work, "ud7") and all(env[k] == v for k, v in os.environ.items() if k != "XDG_DATA_HOME"))
    check("默认进程数: 核数的一半, 至多 4, 至少 1", 1 <= rt.default_workers() <= 4)

    # ---------------------------------------------------------------- 真的跑几条命令行(都不起 Godot)
    def run(*args):
        return subprocess.run([sys.executable, path, *args], capture_output=True, text=True, timeout=60)

    r = run("--list")
    rows = [line for line in r.stdout.split("\n") if line.startswith("_test_")]
    check("--list: 一行一个(测试名 + Tab + 标题), 和读出来的次序一样, 不起 Godot", r.returncode == 0 and [row.split("\t")[0] for row in rows] == real_names
          and all("\t" in row for row in rows) and r.stderr == "")
    r = run("--only=zzz")
    check("--only 里不是测试名: 退出码不是 0、一句说明、没有 traceback", r.returncode != 0 and "不是测试名" in r.stderr and "Traceback" not in r.stderr)
    r = run("--only=")
    check("--only 是空的: 同上", r.returncode != 0 and "不是测试名" in r.stderr)
    r = run("--only=_test_a,_test_nobody")
    check("--only 里有整套里没有的测试名: 退出码不是 0、说出是哪个、不起 Godot(以前起进程、那边只报一条、退出码 0)",
          r.returncode != 0 and "_test_nobody" in r.stderr and "_test_a," not in r.stderr.split("整")[0] and "Traceback" not in r.stderr)
    r = run("--only=_test_a", "--timeout", "nan")
    check("--timeout 不是正数(NaN 也算): 退出码不是 0、一句说明", r.returncode != 0 and "正数" in r.stderr and "Traceback" not in r.stderr)
    # 测试文件里有一个定义了却没登记、也没人调的 _test_ 函数: 不跑, 一句说明退出(在进程里调 main: 换一份 SUITE 和测试原文)
    with tempfile.NamedTemporaryFile("w", suffix=".gd", delete=False, encoding="utf-8") as handle:
        handle.write(SRC)
        spare_suite = handle.name
    saved = (rt.TESTS, rt.test_sources, sys.argv)
    rt.TESTS = spare_suite
    rt.test_sources = lambda: SRC + "func _test_orphan() -> void:\n\tpass\n"
    sys.argv = ["run_tests.py", "--list"]
    code, err = 0, io.StringIO()
    try:
        with contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(err):
            try:
                code = rt.main()
            except SystemExit as e:   # sys.exit(一句话): 那一句话就是退出码参数, 进程里调的时候要自己接出来
                code = e.code if isinstance(e.code, int) else 1
                if not isinstance(e.code, int):
                    err.write(str(e.code))
    finally:
        rt.TESTS, rt.test_sources, sys.argv = saved
        os.remove(spare_suite)
    check("定义了却没登记、也没人调的测试: 不跑, 退出码不是 0、说出是哪个(以前悄悄从来不跑)",
          code != 0 and "没登记进 SUITE" in err.getvalue() and "_test_orphan" in err.getvalue() and "Traceback" not in err.getvalue())
    r = run("--godot", "no_such_godot_binary")
    check("找不到 godot: 退出码不是 0、一句说明", r.returncode != 0 and "找不到" in r.stderr and "Traceback" not in r.stderr)

    shutil.rmtree(work, ignore_errors=True)
    bad = [n for n, ok in PASSED if not ok]
    print("\n=== %d checks, %d failures === (%d 秒)" % (len(PASSED), len(bad), round(time.time() - started)))
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
