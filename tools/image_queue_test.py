#!/usr/bin/env python3
"""image_queue.py 的测试: 两个出图工具都是替身(同一个假脚本)、显卡和内存的读数是假的(IMAGE_QUEUE_FAKE_READINGS)——不出真图、
碰不到真的显卡, 也不碰真的 /tmp/qwen_image.lock(IMAGE_QUEUE_SD_LOCK 指到临时文件夹)。核对: add 只入队并回显排位 / 预计等待
(模型自己的数、排在前面的怎么累加、出过之后改用最近几张的平均) / 多个种子的起名 / 已经有的图不收 / 写坏了的不收(对
anim_image.py 问它的参数表) / 工作进程 add 的时候自己起来、按先后出、出完记秒数 / 空一阵自己退、再 add 再起 / 同时只开一个 /
被别的出图占着(exit 3)是"等"不是失败 / 失败了记原因、后面照出、retry 放回队里 / 被看门狗连杀两次就暂停 / Qwen 出图途中显卡越线
由队列自己杀、重排一次 / 安全线不满足就等(status 写原因) / remove / pause(出完手上这张才停、--now 丢下手上这张) / resume /
连着失败三张就暂停 / 工作进程死了留在 running 的那张 / 被 SIGKILL 之后 add 重新起一个 / log。
用法: python3 tools/image_queue_test.py [image_queue.py 的路径]   (不给就是同目录的那一份; 临时文件放系统临时目录, 跑完删掉)"""
import contextlib
import importlib.util
import json
import os
import shutil
import signal
import subprocess
import sys
import tempfile
import time
from pathlib import Path

PASSED = []
WORK = ''
SCRIPT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "image_queue.py")
FAKE = QUEUE = ''
ENV = {}
TOOL = None

# 出图工具的替身: 看提示词的头一个词行事; 每收到一次命令行就记一行
FAKE_SOURCE = r'''#!/usr/bin/env python3
import json, os, sys, time
out = sys.argv[1]
prompt = open(sys.argv[sys.argv.index("--prompt-file") + 1], encoding="utf-8").read()
calls = os.environ["FAKE_CALLS"]
word = prompt.split()[0]
with open(calls, "a", encoding="utf-8") as handle:
    handle.write(json.dumps({"argv": sys.argv[2:], "word": word}) + "\n")


def once(name):
    mark = calls + "." + name
    if os.path.exists(mark):
        return False
    open(mark, "w").close()
    return True


if word == "FAKE_SLEEP":
    time.sleep(float(prompt.split()[1]))
elif word == "FAKE_FAIL":
    print("sd-cli failed: fake\n  a second line")
    sys.exit(1)
elif word == "FAKE_FAIL_ONCE" and once("fail"):
    print("sd-cli failed: fake")
    sys.exit(1)
elif word == "FAKE_BUSY_ONCE" and once("busy"):
    print("the safety line is not met: fake")
    sys.exit(3)
elif word == "FAKE_REFUSE":
    print("refused: --no-such-option")
    sys.exit(2)
elif word == "FAKE_KILL":
    print("killed: the card reached 7600 MB (fake)")
    sys.exit(4)
elif word == "FAKE_OVERFLOW_ONCE" and once("overflow"):
    with open(os.environ["IMAGE_QUEUE_FAKE_READINGS"], "w") as handle:
        json.dump({"gpu_mb": 7700, "avail_mb": 25000, "sd_cli": 0}, handle)
    time.sleep(3)
else:
    time.sleep(float(os.environ.get("FAKE_SLEEP", "0.25")))
os.makedirs(os.path.dirname(out), exist_ok=True)
with open(out, "wb") as handle:
    handle.write(b"\x89PNG\r\n\x1a\n" + prompt.encode("utf-8"))
'''


def check(name, ok):
    PASSED.append((name, bool(ok)))
    print('%s %s' % ('PASS' if ok else 'FAIL', name))


def path(*parts):
    return os.path.join(WORK, *parts)


def load(script):
    """The tool as a module, for its numbers (the waits it was given, its estimates)."""
    spec = importlib.util.spec_from_file_location("image_queue_under_test", script)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def run(*argv):
    proc = subprocess.run([sys.executable, SCRIPT, argv[0], "--dir", QUEUE, *argv[1:]],
                          capture_output=True, text=True, env=ENV, cwd=WORK)
    return proc.returncode, proc.stdout, proc.stderr


def add(*argv):
    return run("add", "--backend", "qwen=" + FAKE, "--backend", "animagine=" + FAKE, *argv)


def add_json(*argv):
    code, out, err = add(*argv, "--json")
    return code, (json.loads(out) if code == 0 and out.strip() else None), out + err


def readings(**values):
    with open(path("readings.json"), "w") as handle:
        json.dump(dict({"gpu_mb": 900, "avail_mb": 25000, "sd_cli": 0}, **values), handle)


def state():
    with open(os.path.join(QUEUE, "queue.json"), encoding="utf-8") as handle:
        return json.load(handle)


def job(job_id):
    return next(item for item in state()["jobs"] if item["id"] == job_id)


def calls():
    if not os.path.exists(path("calls.jsonl")):
        return []
    with open(path("calls.jsonl"), encoding="utf-8") as handle:
        return [json.loads(line)["word"] for line in handle if line.strip()]


def worker():
    """The worker's record if it is alive, else None."""
    said = state().get("worker")
    if not said:
        return None
    try:
        os.kill(said["pid"], 0)
    except OSError:
        return None
    return said


def wait_for(test, seconds=15):
    end = time.time() + seconds
    while time.time() < end:
        if test():
            return True
        time.sleep(0.05)
    return False


def states():
    return [item["state"] for item in state()["jobs"]]


def reset():
    """The worker stopped, the queue and what the stand-ins wrote gone, the readings good."""
    if os.path.exists(os.path.join(QUEUE, "queue.json")):
        run("pause")
        alive = worker()
        if alive and not wait_for(lambda: worker() is None, 8):
            with contextlib.suppress(OSError):
                os.kill(alive["pid"], signal.SIGKILL)
            wait_for(lambda: worker() is None, 8)
    for name in ("queue", "calls.jsonl", "readings.json", "原图"):
        target = path(name)
        if os.path.isdir(target):
            shutil.rmtree(target)
        elif os.path.exists(target):
            os.remove(target)
    for name in list(os.listdir(WORK)):
        if name.startswith("calls.jsonl.") or name.startswith("sd.lock"):
            os.remove(path(name))
    readings()


def written(job_id, word, out, **more):
    """A job of the queue file as the tool writes it (for a queue a dead worker left behind)."""
    return dict({"id": job_id, "created": time.time(), "model": "animagine", "out": out, "prompt": word,
                 "prompt_file": None, "note": "", "opts": {"seed": 7}, "args": [], "state": "queued", "tries": 0,
                 "kills": 0, "waits": 0, "reason": None, "started": None, "finished": None, "seconds": None}, **more)


def main():
    global WORK, FAKE, QUEUE, ENV, TOOL
    started = time.time()
    if len(sys.argv) > 1:
        globals()["SCRIPT"] = os.path.abspath(sys.argv[1])
    WORK = tempfile.mkdtemp(prefix="image_queue_test_")
    FAKE = path("fake_backend.py")
    with open(FAKE, "w", encoding="utf-8") as handle:
        handle.write(FAKE_SOURCE)
    with open(path("p.txt"), "w", encoding="utf-8") as handle:
        handle.write("a flame\n")
    QUEUE = path("queue")
    ENV = {key: value for key, value in os.environ.items() if not key.startswith("IMAGE_QUEUE_") and key != "FAKE_CALLS"}
    ENV.update({"IMAGE_QUEUE_FAST": "0.02", "IMAGE_QUEUE_IDLE_EXIT": "1.5", "IMAGE_QUEUE_FAKE_READINGS": path("readings.json"),
                "IMAGE_QUEUE_SD_LOCK": path("sd.lock"), "FAKE_CALLS": path("calls.jsonl"), "FAKE_SLEEP": "0.25"})
    os.environ.update({key: ENV[key] for key in ("IMAGE_QUEUE_FAST", "IMAGE_QUEUE_FAKE_READINGS", "IMAGE_QUEUE_SD_LOCK")})
    TOOL = load(SCRIPT)
    readings()
    try:
        main_tests()
    finally:
        reset()
        shutil.rmtree(WORK, ignore_errors=True)
    bad = [name for name, ok in PASSED if not ok]
    print('\n=== %d checks, %d failures === (%d 秒)' % (len(PASSED), len(bad), round(time.time() - started)))
    sys.exit(1 if bad else 0)


def main_tests():
    anim_default = TOOL._anim_time(1024 * 1024 / 1e6, 28, False, False, 1.0, 1.0)
    qwen_ref = TOOL._qwen_time(1024 * 1024 / 1e6, 8, True, False, 1.0, 1.0)
    gap = TOOL.GAP

    # ---------------------------------------------------------------- add: 只入队, 回显排位和预计等待
    code, out, err = add("--no-start", "--model", "animagine", "--size", "1024x1024", "--seed", "7", "--prompt-file", "p.txt",
                         "--out", "原图/a.png")
    only = state()["jobs"]
    check('add 只入队: 排第 1 位(只有它)、马上开始、约 0:%02d 出图(Animagine 1024x1024 按量过的数是 %.1f 秒); 不起工作进程; 提示词的正文记在队里、路径是绝对路径'
          % (round(anim_default), anim_default),
          code == 0 and "#1 animagine 1024x1024 seed 7" in out
          and "1 of 1 in line: starts at once, there in about 0:%02d" % round(anim_default) in out
          and state()["worker"] is None and len(only) == 1 and only[0]["prompt"] == "a flame\n"
          and only[0]["out"] == path("原图/a.png") and only[0]["state"] == "queued" and "numbers measured for the model" in out)
    code, said, err = add_json("--no-start", "--model", "animagine", "--count", "3", "--seed", "21", "--prompt", "three", "--out", "原图/b.png")
    rows = said["added"] if said else []
    check("--count 3: 三张各是一个任务(种子 21 / 22 / 23 各自传给工具, 名字 b_s21.png ~ b_s23.png); 排位 2 ~ 4; 后一张的开始 = 前一张的出图 + 间隔",
          code == 0 and [row["seed"] for row in rows] == [21, 22, 23]
          and [Path(row["out"]).name for row in rows] == ["b_s21.png", "b_s22.png", "b_s23.png"]
          and [row["position"] for row in rows] == [2, 3, 4]
          and abs(rows[1]["eta_start"] - rows[0]["eta_done"] - gap) < 0.01 and abs(rows[2]["eta_start"] - rows[1]["eta_done"] - gap) < 0.01
          and [item["args"] for item in state()["jobs"][1:4]] == [["--seed", "21"], ["--seed", "22"], ["--seed", "23"]])
    code, said, err = add_json("--no-start", "--model", "anim", "--seeds", "7, 21", "--prompt", "two", "--out", "原图/c.png")
    check("--seeds 7,21: 种子照写的、不排大小; anim 是 animagine 的别名",
          code == 0 and [row["seed"] for row in said["added"]] == [7, 21] and state()["jobs"][-1]["model"] == "animagine")
    code, said, err = add_json("--no-start", "--model", "qwen", "--prompt", "with ref", "--out", "原图/r.png", "--ref", "p.txt")
    code2, said2, err2 = add_json("--no-start", "--model", "qwen", "--prompt", "no ref", "--out", "原图/n.png")
    check("Qwen 一张带参考图、一张不带: 默认的数各是 %.1f / %.1f 秒; 参考图的路径记成绝对的" % (qwen_ref, TOOL._qwen_time(1.048576, 8, False, False, 1.0, 1.0)),
          code == 0 and code2 == 0 and abs(said["added"][0]["estimate"] - qwen_ref) < 0.6
          and abs(said2["added"][0]["estimate"] - TOOL._qwen_time(1.048576, 8, False, False, 1.0, 1.0)) < 0.6
          and state()["jobs"][-2]["args"] == ["--ref", path("p.txt"), "--seed", "7"])
    os.makedirs(path("原图"), exist_ok=True)
    with open(path("原图/a.png"), "wb") as handle:
        handle.write(b"there")
    before = len(state()["jobs"])
    code, out, err = add("--no-start", "--model", "animagine", "--prompt", "x", "--out", "原图/a.png")
    unchanged = len(state()["jobs"]) == before
    code2, out2, err2 = add("--no-start", "--model", "animagine", "--prompt", "y", "--out", "原图/again.png", "--count", "3", "--seed", "5")
    with open(path("原图/again_s6.png"), "wb"):
        pass
    code3, out3, err3 = add("--no-start", "--model", "animagine", "--prompt", "y", "--out", "原图/again.png", "--count", "3", "--seed", "5")
    check("图已经在那里: 跳过并说在哪(exit 0, 脚本原样重跑能接着出), 队里没多; 几个种子里只有出了的跳过、其余的入队",
          code == 0 and "nothing added" in out and "skipped, there already" in out and path("原图/a.png") in out
          and unchanged and code2 == 0 and code3 == 0
          and [Path(item["out"]).name for item in state()["jobs"][-2:]] == ["again_s5.png", "again_s7.png"]
          and "skipped, there already" in out3 and "2 of %d in line" % len(state()["jobs"]) in out3)
    before = len(state()["jobs"])
    bad = [("--model", "foo"), ("--set", "prompt=x"), ("--size", "big"), ("--seeds", "a,b"), ("--count", "0"), ("--set", "count=2"),
           ("--set", "cfg")]
    refused = all(add("--no-start", "--model", "animagine", "--prompt", "x", "--out", "原图/zz.png", *item)[0] == 2 for item in bad)
    check("写坏了的不收(不认识的模型 / --set prompt / --size / --seeds / --count 0 / --set count / 没给值的 --set): 都是 exit 2、队里没多",
          refused and len(state()["jobs"]) == before and not os.path.exists(path("原图/zz.png")))
    real = os.path.join(os.path.dirname(os.path.abspath(__file__)), "anim_image.py")
    if os.path.exists(real):
        code, out, err = add("--no-start", "--backend", "animagine=" + real, "--model", "animagine", "--prompt", "x",
                             "--out", "原图/zz.png", "--set", "siz=1024x1024")
        code2, out2, err2 = add("--no-start", "--model", "animagine", "--prompt", "x", "--out", "原图/ok.png", "--set", "circular=true",
                                "--set", "vae-tiling=false", "--set", "offload-to-cpu=false", "--set", "line-small-mb=2000")
        last = state()["jobs"][-1]
        check("对 anim_image.py 问它的参数表: 不认识的 --set 不收并列出它的选项; 认识的按工具自己的写法拼命令行(--no-vae-tiling、它本来就有的 --no-offload-to-cpu)",
              code == 2 and "not an option of anim_image.py" in err and "circular" in err and code2 == 0
              and last["args"] == ["--circular", "--line-small-mb", "2000", "--no-offload-to-cpu", "--seed", "7", "--no-vae-tiling"])
        said = state()
        said["backends"]["animagine"] = FAKE          # back to the stand-in: the real one must never run in this test
        with open(os.path.join(QUEUE, "queue.json"), "w", encoding="utf-8") as handle:
            json.dump(said, handle)

    # ---------------------------------------------------------------- 工作进程
    reset()
    began = time.time()
    code, out, err = add("--model", "animagine", "--prompt", "FAKE_SLEEP 1.5 one", "--out", "原图/1.png")
    took = time.time() - began
    code2, out2, err2 = add("--model", "animagine", "--prompt", "two", "--out", "原图/2.png", "--note", "second")
    code3, out3, err3 = add("--model", "qwen", "--prompt", "three", "--out", "原图/3.png")
    check("add 只入队: 头一张要出 1.5 秒, add 自己不到 1 秒就回来了; 说工作进程起没起",
          code == 0 and took < 1.2 and "1 of 1 in line: starts at once" in out and "the worker has been started" in out)
    code_s, out_s, err_s = run("status")            # the first is being drawn, two are in line
    ok = wait_for(lambda: states() == ["done", "done", "done"], 25)
    first = state()
    alive = worker()
    check("工作进程 add 的时候自己起来、按先后一张一张出: 替身按 one / two / three 的次序收到; 每张记了秒数; Animagine 那一种的秒数记进估计用的表(Qwen 另一种)",
          ok and calls()[:3] == ["FAKE_SLEEP", "two", "three"] and all(item["seconds"] > 0.2 for item in first["jobs"])
          and len(first["stats"]["animagine 1024x1024 steps=28"]) == 2 and len(first["stats"]["qwen 1024x1024 steps=8"]) == 1
          and all(item["tries"] == 1 and item["reason"] is None for item in first["jobs"]))
    mean = sum(first["stats"]["animagine 1024x1024 steps=28"]) / 2
    code, said, err = add_json("--no-start", "--model", "animagine", "--prompt", "four", "--out", "原图/4.png")
    row = said["added"][0] if said else {}
    check("出过之后预计等待改用这一种最近几张的平均(estimate), ± 是它们相差的一半的一半以上至少 3 秒; 排在第 1 位、马上开始",
          code == 0 and abs(row["estimate"] - mean) < 0.05 and "mean of its kind's last 2 run(s)" in row["basis"]
          and row["position"] == 1 and row["eta_start"] == 0)
    code, out, err = run("status")
    code_j, out_j, err_j = run("status", "--json")
    said = json.loads(out_j)
    check("status: 出图时写着正在出哪张、排着的两张(带着备注 second)、它们什么时候出; 出完之后写着工作进程在跑(--no-start 加的那张被还活着的工作进程当场接走)、出完的记着秒数; --json 有 worker / line / finished / card_mb / paused",
          code_s == 0 and "drawing  #1 animagine" in out_s and "in line (2 pictures" in out_s and "#2 animagine" in out_s
          and "second" in out_s and "#3 qwen" in out_s
          and code == 0 and code_j == 0 and "worker: running (pid %s)" % alive["pid"] in out
          and "#4 animagine" in out and "#1 done" in out and "#1 done  1.5 s" in out
          and set(said) >= {"worker", "line", "drawing", "finished", "card_mb", "paused"} and said["card_mb"] == 900
          and said["worker"]["alive"] is True and len(said["finished"]) == 3)
    began = time.time()
    code, out, err = run("serve")
    took = time.time() - began
    check("工作进程在跑的时候再 serve: 说已经有一个在跑、马上退出(exit 0), 不会两个一起出",
          code == 0 and "already running" in out and took < 6)
    run("remove", "4")
    gone = wait_for(lambda: state().get("worker") is None, 8)
    check("队里空了一阵(IDLE_EXIT): 工作进程自己退, 记录清掉", gone)
    code, out, err = add("--model", "animagine", "--prompt", "five", "--out", "原图/5.png")
    ok = wait_for(lambda: worker() is None and states()[-1] == "done", 20)
    check("再 add 再起一个工作进程, 照样出; 这次它也是空一阵自己退", ok and calls()[-1] == "five" and "has been started" in out)

    # ---------------------------------------------------------------- 等资源 / 失败 / 被杀
    reset()
    readings(foreign_tools=1)
    add("--model", "animagine", "--prompt", "polite", "--out", "原图/y1.png")
    ok = wait_for(lambda: "another queue's anim_queue.py" in (job(1)["reason"] or ""), 10)
    time.sleep(0.6)                     # WAIT (shortened) long: it keeps waiting while that one is there
    held = states() == ["waiting"] and not calls()
    readings()
    ok2 = wait_for(lambda: states() == ["done"], 20)
    check("别的出图工具 / 批队列的进程在(在出、或在等显卡): 先让它——这张标成 waiting 并说原因, 一直等着不出; 它走了再出",
          ok and held and ok2 and calls() == ["polite"])
    reset()
    readings(gpu_mb=3000)
    add("--model", "animagine", "--prompt", "waits", "--out", "原图/w1.png")
    ok = wait_for(lambda: states() == ["waiting"], 10)
    code, out, err = run("status")
    check("出图前显卡底价高于线(3000 > 2300): 这张标成 waiting、原因写进 status; 不出、不算失败、工作进程还活着",
          ok and "the card holds 3000 MB, the line for this picture is 2300 MB" in out and "waiting:" in out
          and "that wait is not in these numbers" in add("--no-start", "--model", "animagine", "--prompt", "w", "--out", "原图/w.png")[1]
          and worker() is not None and not calls())
    readings(gpu_mb=900, sd_cli=1)
    ok = wait_for(lambda: "another run is going (sd-cli" in (job(1)["reason"] or ""), 10)
    readings(gpu_mb=900)
    ok2 = wait_for(lambda: states() == ["done", "done"], 25)
    check("别的出图在跑(sd-cli)也说原因并等; 它结束了就接着出、排位顺下去", ok and ok2 and calls() == ["waits", "w"])
    reset()
    readings(gpu_mb=900, avail_mb=12000)
    add("--model", "qwen", "--prompt", "needs memory", "--out", "原图/m1.png")
    ok = wait_for(lambda: "only 12000 MB of memory available, 16000 are wanted" in (job(1)["reason"] or ""), 10)
    readings()
    ok2 = wait_for(lambda: states() == ["done"], 20)
    check("Qwen 要 16000 MB 可用内存(它自己吃 12.5 GB): 不够就等, 够了再出", ok and ok2)

    reset()
    add("--model", "animagine", "--prompt", "FAKE_BUSY_ONCE busy", "--out", "原图/b1.png")
    add("--model", "animagine", "--prompt", "after", "--out", "原图/b2.png")
    ok = wait_for(lambda: states() == ["done", "done"], 25)
    me = job(1)
    check("工具说被占着 / 线不满足(exit 3): 是'等'不是失败——回队里, WAIT 之后重排, 第二次出了(tries 2、kills 0); 后面那张照出",
          ok and me["tries"] == 2 and me["kills"] == 0 and calls()[:3] == ["FAKE_BUSY_ONCE", "FAKE_BUSY_ONCE", "after"])
    add("--model", "animagine", "--prompt", "FAKE_FAIL_ONCE flaky", "--out", "原图/f1.png")
    ok = wait_for(lambda: states()[-1] == "failed", 20)
    me = job(3)
    add("--model", "animagine", "--prompt", "next", "--out", "原图/f2.png")
    ok2 = wait_for(lambda: states()[-1] == "done", 20)
    code, out, err = run("retry", "3")
    ok3 = wait_for(lambda: states()[2] == "done", 20)
    check("出图失败(exit 1): 记成 failed、原因带着工具说的最后几行; 队不停, 后面那张照出; retry 放回队里(tries 归零)再出一次, 这一次出了",
          ok and me["reason"].startswith("failed:") and "sd-cli failed: fake" in me["reason"] and ok2
          and code == 0 and "back in line" in out and ok3 and job(3)["tries"] == 1 and job(3)["reason"] is None)
    add("--model", "animagine", "--prompt", "FAKE_REFUSE bad", "--out", "原图/r.png")
    ok = wait_for(lambda: states()[-1] == "failed", 20)
    check("选项被工具拒了(exit 2): failed, 原因以 refused: 开头", ok and job(5)["reason"].startswith("refused:")
          and "no-such-option" in job(5)["reason"])

    reset()
    add("--model", "animagine", "--prompt", "FAKE_KILL doomed", "--out", "原图/k.png")
    add("--model", "animagine", "--prompt", "later", "--out", "原图/k2.png")
    ok = wait_for(lambda: "watchdog twice" in (state().get("paused") or ""), 25)
    me = job(1)
    check("被看门狗杀掉(exit 4): 回队里隔 RETRY_WAIT 重排一次; 连杀两次队列就暂停并说原因, 这张还在队里(tries 2 / kills 2), 后面那张没动, 工作进程退了",
          ok and me["state"] == "queued" and me["tries"] == 2 and me["kills"] == 2 and states()[1] == "queued"
          and wait_for(lambda: worker() is None, 6) and calls() == ["FAKE_KILL", "FAKE_KILL"])
    code, out, err = add("--model", "animagine", "--prompt", "third", "--out", "原图/k3.png")
    code2, out2, err2 = run("status")
    check("暂停着的队列 add: 照样入队(排位照算), 但不起工作进程、提醒先 resume; status 顶上写着暂停的原因",
          code == 0 and "the queue is paused" in out and worker() is None and "PAUSED" in out2 and "go on: python3 tools/image_queue.py resume" in out2)
    run("resume")
    ok = wait_for(lambda: "watchdog twice" in (state().get("paused") or "") and job(1)["kills"] >= 2, 25)
    check("resume: 接着出——还是被杀两次, 又暂停", ok and job(1)["tries"] == 4 and worker() is None)
    run("remove", "1")
    run("resume")
    ok = wait_for(lambda: states()[1:] == ["done", "done"], 25)
    check("把被杀的那张 remove 掉再 resume: 后面两张出了", ok)

    reset()
    add("--model", "qwen", "--prompt", "FAKE_OVERFLOW_ONCE hot", "--out", "原图/q1.png")
    ok = wait_for(lambda: job(1)["kills"] >= 1, 20)
    readings()                       # the card comes down again (the stand-in had put it at 7700)
    ok2 = wait_for(lambda: states() == ["done"], 20)
    with open(os.path.join(QUEUE, "worker.log"), encoding="utf-8") as handle:
        said = handle.read()
    check("Qwen 出图途中显卡越线(7700 >= 7600): 队列自己每一拍读显卡、杀掉这一张、回队里重排一次; 读数回到线下之后出了(tries 2), 流水里记着 the card reached 7700 MB",
          ok and ok2 and job(1)["tries"] == 2 and "the card reached 7700 MB" in said and job(1)["reason"] is None)

    # ---------------------------------------------------------------- remove / 暂停 / 失败太多
    reset()
    for name in ("r1", "r2", "r3"):
        add("--no-start", "--model", "animagine", "--prompt", name, "--out", "原图/%s.png" % name)
    code, out, err = run("remove", "2", "99")
    code2, out2, err2 = run("status")
    check("remove: 把队里的拿掉(第三张成了第 1 位), 没这个号的报出来、exit 1", code == 1 and "#2: taken out" in out
          and "#99: there is no such picture" in out and "in line (2 pictures" in out2 and "#3 animagine" in out2)
    add("--model", "animagine", "--prompt", "FAKE_SLEEP 2.0 slow", "--out", "原图/slow.png")
    ok = wait_for(lambda: job(4)["state"] == "running", 15)
    code, out, err = run("remove", "4")
    check("正在出的那张 remove 不掉(说用 pause --now), 它照出", ok and code == 1 and "it is being drawn" in out
          and wait_for(lambda: job(4)["state"] == "done", 10))

    reset()
    add("--model", "animagine", "--prompt", "FAKE_SLEEP 2.0 slow", "--out", "原图/p1.png")
    add("--model", "animagine", "--prompt", "p2", "--out", "原图/p2.png")
    wait_for(lambda: job(1)["state"] == "running", 10)
    code, out, err = run("pause")
    ok = wait_for(lambda: worker() is None, 12)
    check("pause: 手上那张出完才停(出了), 后面那张留在队里, 工作进程退了, 记着暂停",
          code == 0 and "finished first" in out and ok and states() == ["done", "queued"] and state()["paused"])
    code, out, err = run("resume")
    ok = wait_for(lambda: states() == ["done", "done"], 20)
    check("resume: 清掉暂停、起工作进程, 留着的那张出了", code == 0 and ok and state()["paused"] is None)
    reset()
    add("--model", "animagine", "--prompt", "FAKE_SLEEP 2.0 slow", "--out", "原图/n1.png")
    wait_for(lambda: job(1)["state"] == "running", 10)
    code, out, err = run("pause", "--now")
    ok = wait_for(lambda: worker() is None, 12)
    me = job(1)
    check("pause --now: 丢下手上那张(替身被杀、图没写出来)、放回队里, 工作进程退了",
          code == 0 and "drops #1" in out and ok and me["state"] == "queued" and not os.path.exists(me["out"])
          and "signal" in (me["reason"] or ""))
    run("resume")
    ok = wait_for(lambda: states() == ["done"], 20)
    check("再 resume: 这张重新出了", ok)

    reset()
    for number in range(3):
        add("--model", "animagine", "--prompt", "FAKE_FAIL nope", "--out", "原图/x%d.png" % number)
    add("--model", "animagine", "--prompt", "untouched", "--out", "原图/x9.png")
    ok = wait_for(lambda: "3 pictures running failed" in (state().get("paused") or ""), 25)
    check("连着三张失败: 队列暂停(免得后面的白白烧掉), 第四张没动, 工作进程退了",
          ok and states()[3] == "queued" and calls() == ["FAKE_FAIL"] * 3 and wait_for(lambda: worker() is None, 6))
    run("resume")
    ok = wait_for(lambda: states()[3] == "done", 20)
    check("resume 之后不再碰失败的那三张, 第四张出了", ok and states()[:3] == ["failed"] * 3)

    # ---------------------------------------------------------------- 工作进程死了
    reset()
    add("--no-start", "--model", "animagine", "--prompt", "q", "--out", "原图/q.png")
    said = state()
    os.makedirs(path("原图"), exist_ok=True)
    with open(path("原图/found.png"), "wb") as handle:
        handle.write(b"there")
    said["jobs"] += [written(2, "stale", path("原图/stale.png"), state="running", started=time.time(), tries=1),
                     written(3, "found", path("原图/found.png"))]
    said["next_id"] = 4
    with open(os.path.join(QUEUE, "queue.json"), "w", encoding="utf-8") as handle:
        json.dump(said, handle)
    run("resume")
    ok = wait_for(lambda: states() == ["done", "done", "done"], 25)
    check("工作进程死了、留在 running 的那张: 新的工作进程来了把它放回队里重出; 图其实已经在那里的直接记成 done(不重出)",
          ok and calls() == ["q", "stale"] and "found there" in job(3)["reason"] and job(3)["seconds"] is None)
    reset()
    add("--model", "animagine", "--prompt", "FAKE_SLEEP 1.5 long", "--out", "原图/k1.png")
    add("--model", "animagine", "--prompt", "k2", "--out", "原图/k2.png")
    wait_for(lambda: job(1)["state"] == "running", 10)
    alive = worker()
    os.kill(alive["pid"], signal.SIGKILL)
    gone = wait_for(lambda: worker() is None, 6)
    code, out, err = add("--model", "animagine", "--prompt", "k3", "--out", "原图/k3.png")
    ok = wait_for(lambda: states() == ["done", "done", "done"], 25)
    check("工作进程被 SIGKILL: add 看出它没了、重新起一个——手上那张回到队里(替身自己出完了就认账, 没出完就重出), 三张都出了",
          gone and code == 0 and "has been started" in out and ok and worker()["pid"] != alive["pid"])
    code, out, err = run("log", "-n", "5")
    code2, out2, err2 = run("log", "-n", "500")
    check("log: 工作进程的流水(要几行给几行)", code == 0 and len([line for line in out.splitlines() if line.strip()]) == 5
          and code2 == 0 and "worker started" in out2 and "#3 done" in out2)
    code3, out3, err3 = run("log", "-n", "0")
    check("log -n 0: 零行(以前 [-0:] 把整个流水都打出来)", code3 == 0 and out3.strip() == "")
    # 别的出图工具认不认得出: 只看命令行里每个词的文件名
    tool = load(SCRIPT)
    check("foreign_tools: 认得出路径里的 / bash 起的出图工具, 名字像的不算(not_anim_image.py、--out=anim_image.py)",
          tool.tool_name(["python", "/somewhere/tools/anim_image.py", "a.png"]) == "anim_image.py" and tool.tool_name(["bash", "出图.sh"]) == "出图.sh"
          and tool.tool_name(["/usr/bin/python3", "qwen_image.py", "--prompt", "x"]) == "qwen_image.py"
          and tool.tool_name(["python", "not_anim_image.py"]) == "" and tool.tool_name(["python", "x.py", "--out=anim_image.py"]) == "")
    # 显存线算出来 <= 0 的(出出来的像素太多): 这张永远过不了线, add 的时候就拒
    huge = tool.gpu_line("animagine", {"size": "4096x4096"})
    code, out, err = add("--model", "animagine", "--size", "4096x4096", "--prompt", "x", "--out", path("原图", "huge.png"), "--no-start")
    check("add: 出出来的像素太多、显存线算出来 <= 0 的拒绝(以前排进队里一直等)", huge <= 0 and code == 2 and "leaves no room" in err
          and "4096x4096" in err and states() == ["done", "done", "done"])


if __name__ == "__main__":
    main()
