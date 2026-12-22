#!/usr/bin/env python3
"""截图的启动器: 默认把 res://tests/capture.tscn 放进 gamescope 的无头后端里拍——真显卡照常渲染(拍出来的图和带窗口拍的逐字节一样), 桌面上没有窗口、
不抢键盘焦点, 有人在使用机器的时候照样能拍。gamescope 起不来、或者要亲眼看的时候, --shown 照老样子带窗口拍(工程的窗口是全屏的: 占住整个屏幕)。

为什么是 gamescope: 截图要真的渲染才有图(无头模式跑不到 _draw), 着色器错误也只在真渲染的时候报——Godot 的 --headless 只有 dummy 渲染驱动;
Xvfb 那一类只有软件渲染, 图和显卡拍出来的对不上。gamescope --backend headless 是一个不接显示器的嵌套合成器: 自己起一个 Xwayland, 里面的程序照常走显卡
(Godot 走的还是 X11 这条路), 合成好的画面丢掉。截图是 Godot 从自己的帧缓存里存的(get_viewport().get_texture().get_image()), 不经过合成器, 一个字节都不变。

用法:
    python3 tools/capture.py --out=目录                 整套(630 张上下, 5 分钟上下)
    python3 tools/capture.py --out=目录 --part=forge    只拍一组(--part 同 tests/capture.gd 文件头里的)
    python3 tools/capture.py --out=目录 --shown         带窗口拍: 就是原来那条 godot --path . --fixed-fps 60 --disable-vsync res://tests/capture.tscn -- …
    python3 tools/capture_test.py                       这个脚本自己的测试(不起 Godot、不起 gamescope)

截图一次只拍一份、机器空着的时候拍(同 AGENTS.md): 藏起来拍只是没有窗口, 里面照样一帧一帧真渲染——机器忙的时候时机不稳的镜头会变多;
两份同时拍会写同一组文件(截图脚本的存档 / 设置是固定的 user://capture_*)。

里面那块虚拟的屏幕默认 1920 x 1080 / 60 Hz(= 带窗口拍的时候全屏窗口的大小); 屏幕不是这个尺寸的机器要 --size=宽x高, 不然拍出来和以前的图对不上。
藏起来拍的时候 Godot 的 stdout / stderr 并成一路(同 2>&1, 次序不乱)从本脚本的 stdout 出来, 本脚本的说明都在 stderr; 带窗口拍的时候是 Godot 自己的两个流。
退出码都是 Godot 的。gamescope 自己的几十行日志(它的 stderr)不混进来, 落在缓存的目录里(和 run_tests.py 同一个: ~/.cache/sword_and_magic/capture_gamescope.log)。
它启动子进程的时候把 2 号以上的文件描述符全关了, 退出码也不传(恒退 0), 所以 Godot 外面套一层 sh: 并流、把退出码写进
一个临时文件。里面的 Xwayland 上没有输入法: 给 Godot 设 XMODIFIERS=@im=none, 不然它开头报一条 WARNING(建不出 XIM 的输入上下文)。
卡住了不能没人看见地一直挂着: 默认最多跑 20 分钟(--timeout 改), 到点按进程组杀掉、退出码 124(同 timeout 命令)。
gamescope 起不来(没装、显卡驱动不支持): 不偷偷退回带窗口的——退出码 2、一句说明 + 它日志的末尾几行; 要带窗口的自己加 --shown。
"""
import argparse
import os
import re
import shutil
import signal
import subprocess
import sys
import tempfile
import threading
import time

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, ".."))
SCENE = "res://tests/capture.tscn"
CACHE_DIR = os.path.join(os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache"), "sword_and_magic")
## gamescope 自己的日志(它的 stderr); 起不来的时候看它
GAMESCOPE_LOG = os.path.join(CACHE_DIR, "capture_gamescope.log")
## 里面那块虚拟的屏幕多大、多少赫兹。带窗口拍的时候窗口是全屏的, 多大看屏幕多大——1920 x 1080 是拍基线的那台机器的; 别的用 --size=
SIZE = (1920, 1080)
REFRESH = 60
## 整套 5 分钟上下; 到点杀(藏着的进程卡住了没人看得见)
DEFAULT_TIMEOUT = 20 * 60
## gamescope 没把 Godot 起起来的时候, 报它日志的末尾几行
TAIL = 12
PREFIX = "capture: "
ANSI = re.compile(r"\x1b\[[0-9;]*m")
## gamescope 里 Godot 外面那一层 sh: Godot 的 stderr 并进 stdout(fd 1, gamescope 原样传给本脚本), 退出码写进 CAPTURE_STATUS_FILE
## (路径 run_hidden 通过环境变量告诉它)
WRAP = '"$@" 2>&1; echo $? >"$CAPTURE_STATUS_FILE"'


def note(msg):
    print(PREFIX + msg, file=sys.stderr, flush=True)


# ---------------------------------------------------------------- 命令行
def godot_cmd(godot, out=None, part=None):
    """Godot 的命令行(= 带窗口拍的那一条; 藏起来拍的时候它整个是 gamescope 的子命令)。out / part 给了才带 --out= / --part= """
    cmd = [godot, "--path", ROOT, "--fixed-fps", "60", "--disable-vsync", SCENE]
    extra = (["--out=" + out] if out else []) + (["--part=" + part] if part else [])
    return cmd + (["--"] + extra if extra else [])


def hidden_cmd(gamescope, cmd, size=SIZE):
    """gamescope 的命令行: 无头后端、里面那块屏幕 size @ REFRESH; -- 后面是套了一层 sh 的 Godot 命令(WRAP)"""
    return [gamescope, "--backend", "headless",
            "-W", str(size[0]), "-H", str(size[1]), "-w", str(size[0]), "-h", str(size[1]), "-r", str(REFRESH),
            "--", "sh", "-c", WRAP, "capture"] + cmd


def parse_size(text):
    """--size 的写法 宽x高(两个都是正整数) -> (宽, 高); 不对的是 None"""
    m = re.fullmatch(r"(\d+)x(\d+)", text.strip())
    if not m or int(m.group(1)) <= 0 or int(m.group(2)) <= 0:
        return None
    return int(m.group(1)), int(m.group(2))


def count_pngs(out):
    """目录里有几张图(--out 没给 / 还没有这个目录: 0)"""
    if not out or not os.path.isdir(out):
        return 0
    return sum(1 for name in os.listdir(out) if name.endswith(".png"))


# ---------------------------------------------------------------- 跑
def kill_tree(proc):
    """按进程组杀(已经退了就算了)"""
    if proc is not None:
        try:
            os.killpg(proc.pid, signal.SIGKILL)
        except OSError:
            pass


def run_hidden(cmd, env, timeout, log_path):
    """起 gamescope、等它退, 中间把 Godot 的输出(它的 stdout; stderr 已经在那一层 sh 里并进去了)原样接到本脚本的 stdout。
    返回 (Godot 的退出码, 状态, 用了几秒, gamescope 日志的末尾几行)。
    状态: "EXIT" = gamescope 自己退了——退出码是 None 的时候是它没把 Godot 起起来(或者 Godot 连 sh 一起被杀了, 没来得及写退出码);
    "TIMEOUT" = 超时, 按进程组杀了; "NOT STARTED" = 起不来。
    gamescope 自己的日志(它的 stderr)写进 log_path; 那里写不进去就只在内存里留一份"""
    t0 = time.time()
    env = dict(env)
    env.pop("WAYLAND_DISPLAY", None)   # gamescope 自己会给子进程换掉 DISPLAY、去掉它; 这里再保险一次: 里面的 Godot 别连到桌面的合成器上
    env["XMODIFIERS"] = "@im=none"     # 里面的 Xwayland 上没有输入法, 不设 Godot 开头报一条 WARNING
    out_r, out_w = os.pipe()           # Godot 的输出从这里出来
    tmp = tempfile.mkdtemp(prefix="sam_capture_")
    status_file = os.path.join(tmp, "exit")
    env["CAPTURE_STATUS_FILE"] = status_file
    try:
        try:
            os.makedirs(os.path.dirname(log_path), exist_ok=True)
            log = open(log_path, "w+b")   # 读写: 退了之后回头读末尾几行
        except OSError:
            log = tempfile.TemporaryFile()
        with log:
            try:
                proc = subprocess.Popen(cmd, stdin=subprocess.DEVNULL, stdout=out_w, stderr=log, env=env, cwd=ROOT, start_new_session=True)
            except OSError as e:
                os.close(out_r)
                os.close(out_w)
                return None, "NOT STARTED", time.time() - t0, [str(e)]
            os.close(out_w)   # 这一头的写端关掉, Godot 那层退了管道才到 EOF(gamescope 和它的 Xwayland 也各拿一份, 它们退了才关)
            why = [None]

            def expire():
                why[0] = "TIMEOUT"
                kill_tree(proc)

            watch = threading.Timer(timeout, expire)
            watch.start()
            code = None
            try:
                while True:
                    data = os.read(out_r, 65536)
                    if not data:
                        break
                    sys.stdout.buffer.write(data)
                    sys.stdout.buffer.flush()
                proc.wait()
                try:
                    with open(status_file, "rb") as f:
                        text = f.read().decode("ascii", "replace").strip()
                except OSError:
                    text = ""   # 那一层 sh 没跑起来
                if re.fullmatch(r"\d{1,3}", text):
                    code = int(text)
            finally:
                watch.cancel()
                kill_tree(proc)   # 超时 / Ctrl-C: gamescope 和它里面的 Xwayland、Godot 一起走
                os.close(out_r)
            log.flush()
            log.seek(0)
            tail = ANSI.sub("", log.read().decode("utf-8", "replace")).splitlines()[-TAIL:]
            tail.append("(gamescope 退出码 %s)" % proc.returncode)
            return code, why[0] or "EXIT", time.time() - t0, tail
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


def main():
    parser = argparse.ArgumentParser(description="截图: 默认藏起来拍(gamescope 的无头后端, 桌面上没有窗口); --shown 带窗口拍(全屏)")
    parser.add_argument("--out", default=None, help="图片放到哪个目录(截图脚本的 --out=)")
    parser.add_argument("--part", default=None, metavar="组", help="只拍这一组(截图脚本的 --part=)")
    parser.add_argument("--shown", action="store_true", help="带窗口拍: 窗口是全屏的, 占住整个屏幕")
    parser.add_argument("--size", default="%dx%d" % SIZE, metavar="宽x高", help="里面那块虚拟的屏幕多大(默认 1920x1080 = 全屏窗口的大小)")
    parser.add_argument("--timeout", type=float, default=DEFAULT_TIMEOUT, help="最多跑几秒, 到点杀掉(默认 1200)")
    parser.add_argument("--godot", default=None, help="Godot 的可执行文件(默认 PATH 里的 godot)")
    parser.add_argument("--gamescope", default=None, help="gamescope 的可执行文件(默认 PATH 里的 gamescope)")
    args = parser.parse_args()
    if not args.timeout > 0:
        sys.exit("%s--timeout 要是正数" % PREFIX)
    size = parse_size(args.size)
    if size is None:
        sys.exit("%s--size 要写成 宽x高(两个都是正整数): %r" % (PREFIX, args.size))
    godot = shutil.which(args.godot or "godot")
    if godot is None:
        sys.exit("%s找不到 %s" % (PREFIX, args.godot or "godot"))
    if not os.path.exists(os.path.join(ROOT, "tests", "capture.tscn")):
        sys.exit("%s找不到 %s" % (PREFIX, os.path.join(ROOT, "tests", "capture.tscn")))
    cmd = godot_cmd(godot, args.out, args.part)
    if args.shown:
        note("带窗口拍: 窗口是全屏的, 占住整个屏幕")
        return subprocess.call(cmd, cwd=ROOT)
    gamescope = shutil.which(args.gamescope or "gamescope")
    if gamescope is None:
        sys.exit("%s找不到 %s(藏起来拍要它); 要带窗口拍加 --shown" % (PREFIX, args.gamescope or "gamescope"))
    note("藏起来拍: gamescope 的无头后端, 里面那块屏幕 %dx%d @ %d Hz" % (size[0], size[1], REFRESH))
    code, state, secs, tail = run_hidden(hidden_cmd(gamescope, cmd, size), os.environ, args.timeout, GAMESCOPE_LOG)
    shots = "%d 张, %.1f s" % (count_pngs(args.out), secs)
    if code is not None:   # Godot 自己退了(超时的那一刀要是落得比它晚, 也是这个准)
        note("%s, Godot 退出码 %d%s" % (shots, code, "" if code == 0 else "  <- 看日志里的 SCRIPT ERROR / SHADER ERROR"))
        return code
    note(shots)
    if state == "TIMEOUT":
        note("超过 %.0f 秒, 杀了(gamescope 的日志在 %s)" % (args.timeout, GAMESCOPE_LOG))
        return 124
    note("gamescope 没把 Godot 起起来(%s)。它日志的末尾(全文在 %s):" % (state, GAMESCOPE_LOG))
    for line in tail:
        note("  " + line)
    return 2


if __name__ == "__main__":
    try:
        sys.exit(main())
    except KeyboardInterrupt:
        sys.exit(130)
