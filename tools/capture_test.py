#!/usr/bin/env python3
"""capture.py 的测试: 不起 Godot、不起 gamescope。命令行怎么拼(godot_cmd / hidden_cmd)、--size 怎么读(parse_size)直接调;
再拿假的 gamescope / godot(两个 sh 脚本)真的跑几次命令行: 藏起来拍的时候 Godot 的输出原样从 stdout 出来、gamescope 自己的日志不混进来而是落到缓存里、
退出码是 Godot 的(gamescope 自己恒退 0)、里面 Godot 看到的环境变量换了、超时按进程组杀、gamescope 起不来 / Godot 起不来是退出码 2 加一句说明、
--shown 照老样子直接起 Godot。写错的命令行都是一句说明、没有 traceback。
用法: python3 tools/capture_test.py [capture.py 的路径]   (不给就是同目录的那一份; 临时文件放系统临时目录, 跑完删掉)"""
import glob
import importlib.util
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time

HERE = os.path.dirname(os.path.abspath(__file__))
PASSED = []

## 假的 gamescope: 像 really 一样——自己往 stderr 刷日志(带颜色码)、启动子进程前把 2 号以上的描述符全关掉、给子进程换一个 DISPLAY、跑 -- 后面的、恒退 0。
## WAYLAND_DISPLAY 故意不删(真的 gamescope 自己会删): 这里考的是启动器自己那一道保险——里面的 Godot 不该看到桌面的合成器。FAKE_GAMESCOPE_FAIL 设了 = 显卡驱动不行, 没起子进程就退 1。它的参数一行一个记到 FAKE_GAMESCOPE_ARGS
FAKE_GAMESCOPE = r'''#!/bin/sh
printf '%s\n' "$@" > "${FAKE_GAMESCOPE_ARGS:-/dev/null}"
echo "[gamescope] [Info]  console: gamescope version fake" >&2
printf '\033[0;34m[gamescope]\033[0m [Info]  vulkan: selecting physical device fake\n' >&2
if [ -n "$FAKE_GAMESCOPE_FAIL" ]; then
	echo "[gamescope] [Error] vulkan: vkCreateDevice failed (fake)" >&2
	exit 1
fi
while [ "$1" != "--" ]; do shift; done
shift
exec 3>&- 4>&- 5>&- 6>&- 7>&- 8>&- 9>&-
DISPLAY=":fake"
export DISPLAY
"$@"
echo "(EE) failed to read Wayland events: Broken pipe" >&2
exit 0
'''

## 假的 Godot: 参数一行一个打到 stdout、一条报错打到 stderr、看到的三个环境变量记到 FAKE_GODOT_ENV、往 --out= 的目录里放两张假的 png(和一个不是图的文件)、
## 按 FAKE_GODOT_EXIT 退(不给是 0); FAKE_GODOT_SLEEP = 睡几秒(试超时); FAKE_GODOT_PIDFILE = 把自己的 pid 记到这个文件(查杀干净了没)
FAKE_GODOT = r'''#!/bin/sh
printf '%s\n' "$@"
echo "ERROR: fake godot error line" >&2
{
	echo "DISPLAY=$DISPLAY"
	echo "WAYLAND_DISPLAY=${WAYLAND_DISPLAY-unset}"
	echo "XMODIFIERS=$XMODIFIERS"
} > "$FAKE_GODOT_ENV"
out=""
for a in "$@"; do
	case "$a" in
		--out=*) out="${a#--out=}" ;;
	esac
done
if [ -n "$out" ]; then
	mkdir -p "$out"
	: > "$out/97_a.png"
	: > "$out/97b_b.png"
	: > "$out/notes.txt"
fi
[ -z "$FAKE_GODOT_PIDFILE" ] || echo "$$" > "$FAKE_GODOT_PIDFILE"
[ -z "$FAKE_GODOT_SLEEP" ] || sleep "$FAKE_GODOT_SLEEP"
exit "${FAKE_GODOT_EXIT:-0}"
'''

## 解释器不存在的脚本: which 认得(是个能执行的文件)、起的时候报错——试 NOT STARTED
FAKE_BROKEN = "#!/no/such/interpreter\n"


def check(name, ok):
    PASSED.append((name, bool(ok)))
    print("%s %s" % ("PASS" if ok else "FAIL", name))


def load(path):
    spec = importlib.util.spec_from_file_location("capture_under_test", path)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def script(path, text):
    """写一个能执行的 sh 脚本"""
    with open(path, "w", encoding="utf-8") as f:
        f.write(text)
    os.chmod(path, 0o755)
    return path


def read(path):
    """读一个文本文件; 没有这个文件 = 空串(让查它的那一项报红, 别让测试自己崩)"""
    if not os.path.exists(path):
        return ""
    with open(path, encoding="utf-8", errors="replace") as f:
        return f.read()


def main():
    started = time.time()
    path = os.path.abspath(sys.argv[1]) if len(sys.argv) > 1 else os.path.join(HERE, "capture.py")
    cap = load(path)
    leftovers = set(glob.glob(os.path.join(tempfile.gettempdir(), "sam_capture_*")))
    work = tempfile.mkdtemp(prefix="sam_capture_test_")
    try:
        bin_dir = os.path.join(work, "bin")
        os.makedirs(bin_dir)
        gs = script(os.path.join(bin_dir, "gamescope"), FAKE_GAMESCOPE)
        gd = script(os.path.join(bin_dir, "godot"), FAKE_GODOT)
        broken = script(os.path.join(bin_dir, "broken-gamescope"), FAKE_BROKEN)
        cache = os.path.join(work, "cache")
        gs_log = os.path.join(cache, "sword_and_magic", "capture_gamescope.log")
        env_file = os.path.join(work, "godot_env.txt")
        gs_args = os.path.join(work, "gamescope_args.txt")
        pid_file = os.path.join(work, "godot_pid.txt")

        # ---------------------------------------------------------------- 命令行
        plain = [gd, "--path", cap.ROOT, "--fixed-fps", "60", "--disable-vsync", "res://tests/capture.tscn"]
        check("Godot 的命令行: 同带窗口拍的那一条(--path 指向工程、--fixed-fps 60、--disable-vsync、截图场景); --out= / --part= 给了才带、放在 -- 的后面",
              cap.godot_cmd(gd) == plain and cap.godot_cmd(gd, "目录") == plain + ["--", "--out=目录"]
              and cap.godot_cmd(gd, "目录", "forge") == plain + ["--", "--out=目录", "--part=forge"])
        check("gamescope 的命令行: 无头后端、屏幕 1920x1080 @ 60 Hz, -- 后面是套了一层 sh 的 Godot 命令",
              cap.SIZE == (1920, 1080) and cap.REFRESH == 60
              and cap.hidden_cmd(gs, plain) == [gs, "--backend", "headless", "-W", "1920", "-H", "1080", "-w", "1920", "-h", "1080", "-r", "60",
                                                "--", "sh", "-c", cap.WRAP, "capture"] + plain
              and cap.hidden_cmd(gs, plain, (1280, 720))[3:9] == ["-W", "1280", "-H", "720", "-w", "1280"])
        check("那一层 sh: Godot 的 stderr 并进 stdout、退出码写进 CAPTURE_STATUS_FILE",
              cap.WRAP == '"$@" 2>&1; echo $? >"$CAPTURE_STATUS_FILE"')
        check("--size: 宽x高(两个都是正整数, 两头的空格不要紧)", cap.parse_size("1920x1080") == (1920, 1080) and cap.parse_size(" 1280x720 ") == (1280, 720))
        check("--size 写错的都是 None: 只有一个数 / 有一个是 0 / 不是数字 / 大写的 X / 空的",
              all(cap.parse_size(text) is None for text in ["1080", "0x10", "10x0", "axb", "1920X1080", "", "1920 x 1080"]))
        pngs = os.path.join(work, "pngs")
        os.makedirs(pngs)
        for name in ("a.png", "b.png", "c.txt"):
            script(os.path.join(pngs, name), "")
        check("数图: 只数 .png; 目录还没有 / 没给目录都是 0",
              cap.count_pngs(pngs) == 2 and cap.count_pngs(os.path.join(work, "nope")) == 0 and cap.count_pngs(None) == 0)

        # ---------------------------------------------------------------- 真的跑命令行(假的 gamescope / godot)
        def run(*args, more=None):
            """跑一次 capture.py, 永远用假的 gamescope / godot(args 里再给 --godot / --gamescope 的, 后给的算); PATH 里也只找得到假的这两个。
            桌面上的环境照这个样子给: 桌面的 DISPLAY / WAYLAND_DISPLAY / 输入法——藏起来拍的时候里面的 Godot 不该看到它们"""
            env = dict(os.environ, XDG_CACHE_HOME=cache, FAKE_GODOT_ENV=env_file, FAKE_GAMESCOPE_ARGS=gs_args, FAKE_GODOT_PIDFILE=pid_file,
                       DISPLAY=":0-test", WAYLAND_DISPLAY="wayland-0", XMODIFIERS="@im=fcitx", PATH=bin_dir + ":/usr/bin:/bin")
            env.update(more or {})
            return subprocess.run([sys.executable, path, "--godot", gd, "--gamescope", gs, *args], capture_output=True, text=True, timeout=60, env=env)

        def gone():
            """假 Godot 的进程没了(最多等 2 秒)"""
            try:
                pid = int(read(pid_file).strip())
            except (OSError, ValueError):
                return True
            until = time.time() + 2.0
            while time.time() < until:
                try:
                    os.kill(pid, 0)
                except OSError:
                    return True
                time.sleep(0.05)
            return False

        def forget(*paths):
            for p in paths:
                if os.path.isdir(p):
                    shutil.rmtree(p)
                elif os.path.exists(p):
                    os.remove(p)

        out = os.path.join(work, "shots")
        want = cap.godot_cmd(gd, out, "forge")

        r = run("--out=" + out, "--part=forge", more={"FAKE_GODOT_EXIT": "7"})
        check("藏起来拍: 退出码是 Godot 的(gamescope 自己恒退 0)", r.returncode == 7)
        check("藏起来拍: stdout 就是 Godot 的输出——参数一行一个、它的 stderr 并在后面(同 2>&1), gamescope 的日志一行没混进来",
              r.stdout == "".join(a + "\n" for a in want[1:]) + "ERROR: fake godot error line\n")
        check("藏起来拍: stderr 只有本脚本的两句: 开头说是藏起来拍、多大多少赫兹; 末尾几张图、几秒、退出码(不是 0 的提醒看日志)",
              re.fullmatch(r"capture: 藏起来拍: gamescope 的无头后端, 里面那块屏幕 1920x1080 @ 60 Hz\n"
                           r"capture: 2 张, \d+\.\d s, Godot 退出码 7  <- 看日志里的 SCRIPT ERROR / SHADER ERROR\n", r.stderr) is not None)
        text = read(gs_log)
        check("藏起来拍: gamescope 自己的日志落到缓存的目录里(原样, 带颜色码), 里面没有 Godot 的行",
              "[gamescope] [Info]  console: gamescope version fake" in text and "\033[0;34m[gamescope]\033[0m" in text
              and "(EE) failed to read Wayland events: Broken pipe" in text and "ERROR: fake godot" not in text)
        check("藏起来拍: gamescope 拿到的就是 hidden_cmd 拼的那一条(它关掉了 2 号以上的描述符, Godot 照样跑完、退出码照样递出来)",
              read(gs_args).split("\n")[:-1] == cap.hidden_cmd(gs, want)[1:])
        check("藏起来拍: 里面 Godot 看到的是 gamescope 给的 DISPLAY、WAYLAND_DISPLAY 没了、XMODIFIERS=@im=none——桌面的合成器和输入法都进不去",
              read(env_file) == "DISPLAY=:fake\nWAYLAND_DISPLAY=unset\nXMODIFIERS=@im=none\n")
        check("藏起来拍: 图落在 --out= 的目录里, 数图只数 .png", sorted(os.listdir(out)) == ["97_a.png", "97b_b.png", "notes.txt"] and "2 张" in r.stderr)

        forget(env_file, out, gs_args)
        r = run("--out=" + out, "--part=forge")
        check("藏起来拍: Godot 退出码 0 原样是 0, 末尾那句不带提醒", r.returncode == 0 and r.stderr.endswith("Godot 退出码 0\n"))
        forget(env_file, out, gs_args)
        r = run("--out=" + out, "--part=forge", more={"FAKE_GODOT_EXIT": "1"})
        check("藏起来拍: Godot 退出码 1 原样是 1(截图脚本的某一组文件写坏了的时候它就退 1)", r.returncode == 1 and "Godot 退出码 1" in r.stderr)

        forget(env_file, out, gs_args)
        r = run("--out=" + out, "--part=forge", "--size", "1280x720", more={"FAKE_GODOT_EXIT": "0"})
        check("--size 1280x720: 给 gamescope 的屏幕是这个尺寸, 开头那句也这么说",
              read(gs_args).split("\n")[:-1] == cap.hidden_cmd(gs, want, (1280, 720))[1:] and "里面那块屏幕 1280x720 @ 60 Hz" in r.stderr)

        forget(env_file, out, gs_args)
        t0 = time.time()
        r = run("--out=" + out, "--part=forge", "--timeout", "1", more={"FAKE_GODOT_SLEEP": "30"})
        check("超时: 到点杀了, 退出码 124(同 timeout 命令)、说了几秒、日志在哪儿; 拍到那儿的图留着",
              r.returncode == 124 and "超过 1 秒, 杀了" in r.stderr and "capture_gamescope.log" in r.stderr and os.path.isdir(out) and 1.0 <= time.time() - t0 < 20.0)
        check("超时: 是按进程组杀的——睡着的那个假 Godot 一起没了, 不留着占 CPU", gone())

        forget(env_file, out, gs_args)
        r = run("--out=" + out, "--part=forge", more={"FAKE_GAMESCOPE_FAIL": "1"})
        check("gamescope 起不来(显卡驱动不支持那种): 不偷偷退回带窗口的——退出码 2、说没把 Godot 起起来、带它日志的末尾几行",
              r.returncode == 2 and "gamescope 没把 Godot 起起来(EXIT)" in r.stderr and "vkCreateDevice failed (fake)" in r.stderr
              and "(gamescope 退出码 1)" in r.stderr and r.stdout == "")
        check("gamescope 起不来: Godot 没跑(没留环境、没拍图)", not os.path.exists(env_file) and not os.path.exists(out))

        forget(env_file, out, gs_args)
        r = run("--out=" + out, "--part=forge", "--gamescope", broken)
        check("gamescope 起不来(文件在、跑不起来): 退出码 2、NOT STARTED、一句系统报错, 没有 traceback",
              r.returncode == 2 and "没把 Godot 起起来(NOT STARTED)" in r.stderr and "Traceback" not in r.stderr and not os.path.exists(env_file))

        forget(env_file, out, gs_args, gs_log)
        r = run("--out=" + out, "--part=forge", "--shown", more={"FAKE_GODOT_EXIT": "3"})
        check("--shown: 照老样子直接起 Godot(不经过 gamescope): 退出码、stdout / stderr 是它自己的两个流, 开头说了是带窗口拍",
              r.returncode == 3 and r.stdout == "".join(a + "\n" for a in want[1:]) and r.stderr.startswith("capture: 带窗口拍")
              and r.stderr.endswith("ERROR: fake godot error line\n"))
        check("--shown: 环境变量原样给它(桌面的 DISPLAY / WAYLAND_DISPLAY / 输入法), 不写 gamescope 的日志、不起 gamescope",
              read(env_file) == "DISPLAY=:0-test\nWAYLAND_DISPLAY=wayland-0\nXMODIFIERS=@im=fcitx\n" and not os.path.exists(gs_args) and not os.path.exists(gs_log))

        for label, args, what in (("--size 写错", ("--size", "1080"), "宽x高"), ("--timeout 不是正数", ("--timeout", "0"), "正数"),
                                  ("找不到 gamescope", ("--gamescope", "no_such_gamescope_xyz"), "找不到"), ("找不到 godot", ("--godot", "no_such_godot_xyz"), "找不到")):
            forget(env_file, out, gs_args)
            r = run("--out=" + out, "--part=forge", *args)
            check("%s: 退出码不是 0、一句说明(…%s…)、没有 traceback、什么都不起" % (label, what),
                  r.returncode != 0 and what in r.stderr and "Traceback" not in r.stderr and r.stdout == "" and not os.path.exists(env_file) and not os.path.exists(gs_args))
        r = run("--gamescope", "no_such_gamescope_xyz")
        check("找不到 gamescope: 说明里带 --shown 那条路", "--shown" in r.stderr)

        new = sorted(set(glob.glob(os.path.join(tempfile.gettempdir(), "sam_capture_*"))) - leftovers - {work})   # 测试自己的临时目录名字也像是 sam_capture_*
        check("收尾: 临时目录(放退出码的那个)一次都没留下", not new)
    finally:
        shutil.rmtree(work, ignore_errors=True)
    bad = [n for n, ok in PASSED if not ok]
    print("\n=== %d checks, %d failures === (%d 秒)" % (len(PASSED), len(bad), round(time.time() - started)))
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
