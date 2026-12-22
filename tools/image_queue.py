#!/usr/bin/env python3
"""The local models' picture queue — Qwen Image 2.1 Turbo and Animagine XL 4.0 on this machine. `add` only puts pictures
in line and says how long the wait is: nothing is drawn by the command that adds. A worker of the queue's own draws them
one after another with tools/qwen_image.py or tools/anim_image.py (one at a time — the card is one), and starts by
itself at the first picture added; it outlives the terminal.

    python3 tools/image_queue.py add --model qwen --size 1024x1024 --seed 7 --prompt-file 提示词.txt --out 原图/a.png
    python3 tools/image_queue.py add --model animagine --size 1024x1024 --seeds 7,21,33 --prompt-file p.txt --out 原图/b.png
    python3 tools/image_queue.py add --model qwen --ref 画风.png --prompt "……" --out 原图/c.png --set cfg=1.0
    python3 tools/image_queue.py status [--follow] [--all] [--json]     python3 tools/image_queue.py log [-n 40]
    python3 tools/image_queue.py pause [--now]  |  resume  |  remove 14 15-17  |  retry 12  |  serve

add — --model qwen / animagine (anim), the prompt itself (--prompt) or a file (--prompt-file: its text is kept with the
picture, so changing the file afterwards changes nothing in line), --out where the picture goes (relative to where the
command is run). --seeds a,b,c (or --count N from --seed) is several pictures of the one prompt, one job each, named
NAME_s<seed>.png; one seed keeps the name as it is given. The picture tools' other options go by --set NAME=VALUE (the
flags without --, lists by repeating: --set ref=a.png --set ref=b.png); a few have flags of their own here (--ref, --init,
--strength, --steps, --negative, --negative-file). A tool with a make_parser (anim_image.py) is asked whether the names
are its options before anything is added; qwen_image.py builds its parser inside main, so there it says so when it runs.
A picture already at its --out is skipped and said so (a batch stopped half-way is run again as it is and goes on
where it stopped).
What is printed: each picture's place in line, when it starts and when it is there. The wait is the picture being drawn's
estimated time left + every picture before it + GAP seconds between two; a picture's own time is the mean of its kind's
last runs (model, size, steps, with a reference / an init picture / --hires) once there are any, else the numbers
measured for the model (Animagine: 18 s a megapixel for 28 steps + 5; Qwen: 24 s a megapixel for 8 steps + 4, 52 with a
reference).
The time the worker spends waiting for the card is not known in advance and is said so.
status — the worker (drawing / waiting for the card and why / not running / paused), the card, the picture being drawn,
the line with each one's times, the last few finished. --follow redraws every second.
remove takes pictures out of line (not the one being drawn); retry puts failed ones back. pause lets the picture being
drawn finish and the worker go (--now drops that picture and puts it back in line); resume goes on and starts the worker.
serve is the worker itself, in the foreground (add starts it in the background on its own).

The safety line (任务115-参考A §5), looked at before every picture and again WAIT seconds later while it is not met — the
lines are never loosened to get on: no sd-cli is going and the lock /tmp/qwen_image.lock (the one qwen_image.py,
anim_image.py and 任务114's 出图.sh take) is free; another queue's or command's picture tool is not going — anim_image.py,
qwen_image.py, anim_queue.py, 出图.sh: drawing, or waiting for the card (they give up after 60 s and their whole batch
stops, so this queue lets them go first and fills the gaps between their batches; a batch of this queue's that is under
way when theirs starts ends its picture and waits too); the card holds under 2300 MB for a picture of at most 1.6 MP without
--hires (Animagine) / under 1500 MB (Qwen — 任务114's line), and under min(1500, 7600 − 350 − 4010 − 528 × MP of what
comes out) for a bigger one; 11000 MB of memory is available (Animagine) / 16000 (Qwen: sd-cli itself takes 12.5 GB and
the picture is killed under 6000, so 11000 would be a run killed half-way). After a picture the worker waits SETTLE
seconds at most for the card to go back under the next one's line. While a Qwen picture is drawn the worker reads the
card every 0.5 s itself (qwen_image.py has no watchdog of its own; anim_image.py has) and kills the picture at 7600 MB
on the whole card, 6000 MB available, or sd-cli holding more than 1500 MB swapped out.

What the picture tools' exits mean here. 0 and the picture is there — done, its seconds go to the estimate. 3 (the line
not met, or another run going) — the picture stays in line as "waiting" with the reason; looked again after WAIT. 4
(killed by a watchdog) — back in line, asked for once more RETRY_WAIT seconds later; killed twice running and the queue
pauses and says why (resume goes on). 1 (sd-cli failed) — failed, with the last lines of its log; the next picture is
drawn. 2 (refused: something wrong with its options) — failed the same way. FAIL_STREAK pictures running failed and the
queue pauses, so that the rest are not burnt one after another. A picture the worker was drawing when it was stopped or
died is in line again when a worker comes.

Where things are (--dir, written after the command; else ~/.cache/image_queue): queue.json (the line, the finished ones,
the numbers the estimates come from; every change under queue.lock), worker.log (what the worker did: `log`), worker.out
(whatever the worker itself prints), prompts/<id>.txt (each picture's prompt as it was added), logs/<id>.log (what the
picture tool said), worker.lock (held by the worker for as long as it lives: two workers never draw at once).

The tests are in image_queue_test.py (stand-ins for both picture tools and made-up readings of the card: nothing is
drawn, the card is not touched). Exit codes: 0 — the command was done; 1 — something was refused or went wrong (said);
2 — the arguments are wrong. Tests only: IMAGE_QUEUE_FAST=0.02 shortens every wait, IMAGE_QUEUE_IDLE_EXIT is how long
the worker goes after nothing is in line, IMAGE_QUEUE_FAKE_READINGS a JSON file {gpu_mb, avail_mb, sd_cli, sd_swap_mb}
instead of the card, IMAGE_QUEUE_SD_LOCK another lock file.
"""
import argparse
import contextlib
import fcntl
import importlib.util
import json
import os
import re
import shlex
import signal
import subprocess
import sys
import time
from pathlib import Path

HERE = os.path.dirname(os.path.abspath(__file__))
DEFAULT_DIR = os.path.join(os.path.expanduser("~"), ".cache", "image_queue")
SD_LOCK = os.environ.get("IMAGE_QUEUE_SD_LOCK", "/tmp/qwen_image.lock")     # 任务115 的队列锁: 全机一次只出一张
FAKE_READINGS = os.environ.get("IMAGE_QUEUE_FAKE_READINGS", "")             # the tests' made-up readings (a JSON file)


def scaled(seconds):
    """A waiting time, made short by IMAGE_QUEUE_FAST (the tests)."""
    return seconds * float(os.environ.get("IMAGE_QUEUE_FAST", "1"))


POLL = scaled(1.0)              # nothing in line: the worker looks this often
WATCH = max(0.05, scaled(0.5))  # while a Qwen picture is drawn: how often the card and the memory are read
WAIT = scaled(20.0)             # the safety line is not met: looked again after this
RETRY_WAIT = scaled(30.0)       # killed by a watchdog: wait, then ask for the picture once more
SETTLE = scaled(60.0)           # after a picture: wait for the card to go back under the next one's line, at most this
GAP = scaled(3.0)               # between two pictures in the estimate: the card settling, the tool starting
IDLE_EXIT = float(os.environ.get("IMAGE_QUEUE_IDLE_EXIT", scaled(900.0)))    # nothing in line this long: the worker goes
LOCK_WAIT = 10.0                # how long a command waits for queue.lock
HISTORY = 8                     # how many of the last runs of a kind count for the estimate
FAIL_STREAK = 3                 # so many pictures running failed: the queue pauses

KILL_GPU_MB = 7600              # while a picture is drawn: killed when the whole card reaches this (it holds 8150)
KILL_AVAIL_MB = 6000            # ... or the memory available falls under this
KILL_SWAP_MB = 1500             # ... or sd-cli holds more than this swapped out
SD_BASE_MB = 4010               # what sd-cli holds for Animagine: this ...
SD_PER_MP_MB = 528              # ... plus this a megapixel of what comes out (任务115-参考A §5)
BIG_MARGIN_MB = 350

LINE_STATES = ("queued", "waiting")
PATH_KEYS = {"ref", "init", "mask", "cli", "model", "model_dir", "diffusion", "vae", "llm", "llm_vision", "sidecar_dir"}
OWN_KEYS = {"out", "prompt", "prompt_file", "count"}      # the queue's own: not a picture tool's options


def _qwen_time(mp, steps, has_ref, has_init, strength, hires):
    # measured on this machine: 27 s at 1024x1024, 42 at 1536x1024, 85 with a reference picture (任务114-参考A, "资源")
    return 4.0 + (52.0 if has_ref else 24.0) * mp * steps / 8.0


def _anim_time(mp, steps, has_ref, has_init, strength, hires):
    # the first pass at the canvas (with an init picture: the strength's share of the steps), a second one at what --hires makes
    out_mp = mp * hires * hires
    return (5.0 + 18.0 * mp * (strength if has_init else 1.0) * steps / 28.0
            + (0.0 if hires == 1.0 else (22.0 + 3.0 * max(0.0, out_mp - 1.6)) * out_mp))


BACKENDS = {
    "qwen": {
        "script": "qwen_image.py", "aliases": ("qwen", "qwen-image", "qwen_image"), "steps": 8,
        "line_small_mb": 1500, "line_avail_mb": 16000, "watch": True, "time": _qwen_time},
    "animagine": {
        "script": "anim_image.py", "aliases": ("animagine", "anim", "animagine-xl", "animagine_xl"), "steps": 28,
        "line_small_mb": 2300, "line_avail_mb": 11000, "watch": False, "time": _anim_time},
}


# ---------------------------------------------------------------- reading the card and the memory

def reading(name, default):
    """One of the tests' made-up readings, else `default`."""
    if FAKE_READINGS and os.path.exists(FAKE_READINGS):
        try:
            with open(FAKE_READINGS, encoding="utf-8") as handle:
                value = json.load(handle).get(name, default)
        except (OSError, ValueError, AttributeError):
            return default
        return default if value is None else value
    return default


def gpu_mb():
    """MB the whole card holds (None when it cannot be read)."""
    if FAKE_READINGS:
        return reading("gpu_mb", 900)
    try:
        said = subprocess.run(["nvidia-smi", "--query-gpu=memory.used", "--format=csv,noheader,nounits"],
                              capture_output=True, text=True, timeout=10)
    except (OSError, subprocess.SubprocessError):
        return None
    try:
        return sum(int(line.strip()) for line in said.stdout.splitlines() if line.strip())
    except ValueError:
        return None


def avail_mb():
    """MB of memory the system has available (None when it cannot be read)."""
    if FAKE_READINGS:
        return reading("avail_mb", 25000)
    try:
        with open("/proc/meminfo", encoding="utf-8") as handle:
            for line in handle:
                if line.startswith("MemAvailable:"):
                    return int(line.split()[1]) // 1024
    except (OSError, ValueError, IndexError):
        pass
    return None


def sd_cli_pids():
    """The sd-cli processes going (anyone's: another queue's, a command's)."""
    if FAKE_READINGS:
        return list(range(100000, 100000 + int(reading("sd_cli", 0))))
    pids = []
    for name in os.listdir("/proc"):
        if name.isdigit():
            try:
                with open("/proc/%s/comm" % name, encoding="utf-8", errors="replace") as handle:
                    if handle.read().strip() == "sd-cli":
                        pids.append(int(name))
            except OSError:
                continue
    return pids


def sd_cli_swap_mb():
    """The most any sd-cli holds swapped out (None when there is none)."""
    pids = sd_cli_pids()
    if FAKE_READINGS:
        return int(reading("sd_swap_mb", 0)) if pids else None
    most = None
    for pid in pids:
        try:
            with open("/proc/%d/status" % pid, encoding="utf-8", errors="replace") as handle:
                for line in handle:
                    if line.startswith("VmSwap:"):
                        swapped = int(line.split()[1]) // 1024
                        most = swapped if most is None else max(most, swapped)
        except (OSError, ValueError, IndexError):
            continue
    return most


def lock_free():
    """Whether the picture tools' lock can be taken right now."""
    try:
        handle = open(SD_LOCK, "a+")
    except OSError:
        return False
    try:
        fcntl.flock(handle, fcntl.LOCK_EX | fcntl.LOCK_NB)
        fcntl.flock(handle, fcntl.LOCK_UN)
        return True
    except OSError:
        return False
    finally:
        handle.close()


TOOL_WORDS = ("anim_image.py", "qwen_image.py", "anim_queue.py", "出图.sh")


def tool_name(words):
    """这条命令行是不是出图工具 / 批队列的(anim_image.py 这些): 是的话返回它的名字, 不是 ""。只看每个词的文件名"""
    for word in words:
        base = os.path.basename(word)
        if base in TOOL_WORDS:
            return base
    return ""


def foreign_tools():
    """别的出图工具 / 批队列的进程(不是这个工作进程自己起的那个): 在出图的, 或在等显卡的。它们只等 60 秒就整批停下
    (anim_image.py 的 3 次 × 20 秒), 所以这里先让它们——谁的一批在跑, 另一边等它这批出完。"""
    if FAKE_READINGS:
        return [(200000 + number, "anim_queue.py") for number in range(int(reading("foreign_tools", 0)))]
    found = []
    for name in os.listdir("/proc"):
        if not name.isdigit() or int(name) == os.getpid():
            continue
        try:
            with open("/proc/%s/cmdline" % name, "rb") as handle:
                words = [part.decode("utf-8", "replace") for part in handle.read().split(b"\0") if part]
            with open("/proc/%s/status" % name, encoding="utf-8", errors="replace") as handle:
                parent = next((int(line.split()[1]) for line in handle if line.startswith("PPid:")), 0)
        except (OSError, ValueError, IndexError):
            continue
        tool = tool_name(words)
        if parent != os.getpid() and tool:
            found.append((int(name), tool))
    return found


# ---------------------------------------------------------------- one picture's numbers

def canonical(model):
    for name, backend in BACKENDS.items():
        if str(model).lower() in backend["aliases"]:
            return name
    raise ValueError("unknown model %r (qwen / animagine)" % model)


def size_of(opts):
    found = re.match(r"^\s*(\d+)\s*[xX×]\s*(\d+)\s*$", str(opts.get("size") or "1024x1024"))
    return (int(found.group(1)), int(found.group(2))) if found else (1024, 1024)


def size_text(opts):
    return "%dx%d" % size_of(opts)


def steps_of(model, opts):
    return int(opts.get("steps") or BACKENDS[model]["steps"])


def kind(model, opts):
    """Pictures whose runs take about the same time: model, size, steps, and what makes it slower."""
    tags = "".join(tag for tag, key in (("ref", "ref"), ("init", "init"), ("hires", "hires")) if key in opts)
    return ("%s %dx%d steps=%d %s" % ((model,) + size_of(opts) + (steps_of(model, opts), tags))).strip()


def estimate_for(model, opts, stats):
    """(seconds, where the number comes from) for a picture not drawn yet."""
    runs = stats.get(kind(model, opts), [])
    if runs:
        mean = sum(runs) / len(runs)
        return mean, "the mean of its kind's last %d run(s)" % len(runs)
    width, height = size_of(opts)
    seconds = float(BACKENDS[model]["time"](width * height / 1e6, steps_of(model, opts), "ref" in opts, "init" in opts,
                                             float(opts.get("strength", 1.0) or 1.0), float(opts.get("hires", 1.0) or 1.0)))
    return seconds, "the numbers measured for the model (none of this kind drawn yet)"


def spread_for(model, opts, stats, seconds):
    """How far off the estimate may be: half the spread of the kind's runs, else 15 %."""
    runs = stats.get(kind(model, opts), [])
    return max(3.0, (max(runs) - min(runs)) / 2.0) if len(runs) >= 2 else max(3.0, 0.15 * seconds)


def gpu_line(model, opts):
    """MB the card may hold before this picture is drawn (任务115-参考A §5; Qwen: 任务114's 1500, down with the pixels)."""
    hires = float(opts.get("hires", 1.0) or 1.0)
    out_mp = size_of(opts)[0] * size_of(opts)[1] / 1e6 * hires * hires
    if out_mp <= 1.6:
        return BACKENDS[model]["line_small_mb"]
    if model == "animagine":
        line = min(1500, KILL_GPU_MB - BIG_MARGIN_MB - SD_BASE_MB - SD_PER_MP_MB * out_mp)
    else:
        line = 1500 - SD_PER_MP_MB * (out_mp - 1.57)
    return int(line // 50 * 50)


# ---------------------------------------------------------------- the queue file

def fresh():
    return {"next_id": 1, "paused": None, "jobs": [], "stats": {}, "backends": {}, "worker": None}


class Queue:
    def __init__(self, folder):
        self.folder = Path(folder).expanduser().absolute()
        self.path = self.folder / "queue.json"
        self.lock_path = self.folder / "queue.lock"
        self.hold_path = self.folder / "worker.lock"
        self.log_path = self.folder / "worker.log"

    def read(self):
        state = fresh()
        try:
            with open(self.path, encoding="utf-8") as handle:
                loaded = json.load(handle)
            if isinstance(loaded, dict):
                state.update(loaded)
        except FileNotFoundError:
            pass
        except (OSError, ValueError) as error:
            broken = self.folder / ("queue.json.bad-%s" % time.strftime("%Y%m%d-%H%M%S"))
            with contextlib.suppress(OSError):
                os.replace(self.path, broken)
            print("the queue file could not be read (%s): it is put beside as %s and the queue starts empty"
                  % (error, broken.name), file=sys.stderr)
            state = fresh()
        for key, default in fresh().items():
            state.setdefault(key, default)
        for name, backend in BACKENDS.items():
            script = os.path.join(HERE, backend["script"])
            if name not in state["backends"] and os.path.exists(script):
                state["backends"][name] = script
        return state

    @contextlib.contextmanager
    def locked(self):
        """The queue, changed under its lock and written back when the block ends well."""
        self.folder.mkdir(parents=True, exist_ok=True)
        handle = open(self.lock_path, "a+")
        if not _flock(handle, LOCK_WAIT):
            handle.close()
            raise SystemExit("refused: another command holds %s" % self.lock_path)
        try:
            state = self.read()
            yield state
            self.write(state)
        finally:
            fcntl.flock(handle, fcntl.LOCK_UN)
            handle.close()

    def write(self, state):
        temp = self.folder / "queue.json.tmp"
        with open(temp, "w", encoding="utf-8") as handle:
            json.dump(state, handle, ensure_ascii=False, indent=1)
            handle.flush()
            os.fsync(handle.fileno())
        os.replace(temp, self.path)


def _flock(handle, wait):
    deadline = time.time() + wait
    while True:
        try:
            fcntl.flock(handle, fcntl.LOCK_EX | fcntl.LOCK_NB)
            return True
        except OSError:
            if time.time() >= deadline:
                return False
            time.sleep(0.05)


def pid_alive(pid):
    try:
        os.kill(int(pid), 0)
    except (OSError, ValueError, TypeError):
        return False
    return True


def is_worker(pid):
    """The process is this script's `serve` (a number can be another process's by now)."""
    if not pid_alive(pid):
        return False
    try:
        with open("/proc/%d/cmdline" % int(pid), "rb") as handle:
            words = [part.decode("utf-8", "replace") for part in handle.read().split(b"\0") if part]
    except OSError:
        return False
    return any(word.endswith(os.path.basename(__file__)) for word in words) and "serve" in words


def worker_alive(state):
    worker = state.get("worker")
    return bool(worker and is_worker(worker.get("pid")))


def find(state, job_id):
    for job in state["jobs"]:
        if job["id"] == job_id:
            return job
    return None


def next_in_line(state):
    for job in state["jobs"]:
        if job["state"] in LINE_STATES:
            return job
    return None


def start_worker(queue, state):
    """The worker started in the background and its pid noted — with the queue held. Says what it did."""
    if worker_alive(state):
        return "the worker is already running (pid %s)" % state["worker"]["pid"]
    if state.get("paused"):
        return "the queue is paused — nothing is drawn until `resume`"
    with open(queue.folder / "worker.out", "a") as out:
        proc = subprocess.Popen([sys.executable, os.path.abspath(__file__), "serve", "--dir", str(queue.folder)],
                                stdin=subprocess.DEVNULL, stdout=out, stderr=subprocess.STDOUT,
                                cwd=str(queue.folder), start_new_session=True, close_fds=True)
    state["worker"] = {"pid": proc.pid, "activity": "starting", "detail": "", "since": time.time()}
    return "the worker has been started (pid %d)" % proc.pid


# ---------------------------------------------------------------- the line and the wait

def timeline(state, now=None):
    """{id: row} of the picture being drawn and every one in line, in their order: place, when it starts, when it is there."""
    now = time.time() if now is None else now
    rows, clock_at = {}, 0.0
    for job in state["jobs"]:
        if job["state"] in ("running",) + LINE_STATES:
            seconds, basis = estimate_for(job["model"], job["opts"], state["stats"])
            spread = spread_for(job["model"], job["opts"], state["stats"], seconds)
            drawing = job["state"] == "running"
            gone = max(0.0, now - (job.get("started") or now)) if drawing else 0.0
            length = max(5.0, seconds - gone) if drawing else seconds
            rows[job["id"]] = {"id": job["id"], "drawing": drawing, "gone": gone, "eta_start": clock_at,
                               "eta_done": clock_at + length, "estimate": seconds, "spread": spread, "basis": basis}
            clock_at += length + GAP
    for number, row in enumerate(rows.values(), 1):
        row["position"], row["of"] = number, len(rows)
    return rows


def clock(seconds):
    seconds = max(0, int(round(seconds)))
    if seconds >= 3600:
        return "%d:%02d:%02d" % (seconds // 3600, seconds % 3600 // 60, seconds % 60)
    return "%d:%02d" % (seconds // 60, seconds % 60)


def wait_word(seconds):
    return "at once" if seconds < 1.0 else "in about " + clock(seconds)


def seconds_text(seconds):
    return "" if not seconds else ("%.1f s" % seconds if seconds < 10 else "%.0f s" % seconds)


def job_name(job):
    return Path(job["out"]).name


# ---------------------------------------------------------------- add

def read_value(text):
    """'true' / 'false' / a whole number / a number / the text itself."""
    if text.lower() in ("true", "false"):
        return text.lower() == "true"
    for cast in (int, float):
        try:
            return cast(text)
        except ValueError:
            pass
    return text


def parse_sets(items):
    """--set NAME=VALUE, repeated → {name: value | [values]}; paths absolute from here."""
    opts = {}
    for item in items:
        name, found, value = item.partition("=")
        name = name.strip().lstrip("-").replace("-", "_")
        if not found or not name:
            raise ValueError('--set is NAME=VALUE, for example --set cfg=1.0: "%s"' % item)
        if name in OWN_KEYS:
            raise ValueError("%s is the queue's own, not a picture tool's option" % name)
        value = read_value(value)
        if name in PATH_KEYS and isinstance(value, str):
            value = os.path.abspath(os.path.expanduser(value))
        if name in opts:
            opts[name] = opts[name] if isinstance(opts[name], list) else [opts[name]]
            opts[name].append(value)
        else:
            opts[name] = value
    return opts


def option_table(script):
    """{dest: [option strings]} of a picture tool that has a make_parser to ask, else None (qwen_image.py builds its
    parser inside main: nothing is checked there — the tool says itself when it runs)."""
    try:
        spec = importlib.util.spec_from_file_location("image_queue_backend", script)
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
        parser = module.make_parser()
    except (AttributeError, OSError, ImportError, ValueError, TypeError, SystemExit):
        return None
    return {action.dest: action.option_strings for action in parser._actions if action.option_strings}


def build_args(opts, table):
    """The options as the picture tool takes them on its command line."""
    args = []
    for name in sorted(opts):
        flag, off = "--" + name.replace("_", "-"), "--no-" + name.replace("_", "-")
        strings = table.get(name, [flag, off]) if table else [flag, off]
        for item in (opts[name] if isinstance(opts[name], list) else [opts[name]]):
            if item is True:
                if flag in strings or table is None:
                    args.append(flag)        # a --no-… option switched on is its default: nothing to send
            elif item is False:
                if off in strings:
                    args.append(off)         # a flag switched off is its default: nothing to send
            else:
                args += [flag, str(item)]
    return args


def output_names(out, seeds):
    """One seed: the name as given. Several: NAME_s<seed>.png each."""
    path = Path(out)
    if len(seeds) == 1:
        return [str(path.absolute())]
    return [str(path.with_name("%s_s%d%s" % (path.stem, seed, path.suffix or ".png")).absolute()) for seed in seeds]


def parse_seeds(args):
    if args.seeds:
        seeds = [int(word) for word in re.split(r"[,\s]+", args.seeds.strip()) if word]
        if not seeds:
            raise ValueError("--seeds wants whole numbers, for example --seeds 7,21,33")
        return seeds
    if args.count < 1:
        raise ValueError("--count is 1 or more")
    if args.seed < 0:
        raise ValueError("with --count the seed is where counting starts (0 or more); --seed -1 is for one picture")
    return list(range(args.seed, args.seed + args.count))


def cmd_add(args):
    try:
        model = canonical(args.model)
        prompt = args.prompt if args.prompt is not None else Path(args.prompt_file).read_text(encoding="utf-8")
        if not prompt.strip():
            raise ValueError("the prompt is empty")
        if args.size and not re.match(r"^\s*\d+\s*[xX×]\s*\d+\s*$", args.size):
            raise ValueError('--size is 宽x高, for example --size 1024x1024')
        seeds = parse_seeds(args)
        opts = parse_sets(args.sets)
        if args.size:
            opts["size"] = re.sub(r"\s*[xX×]\s*", "x", args.size.strip())
        if args.ref:
            opts["ref"] = [os.path.abspath(os.path.expanduser(item)) for item in args.ref]
        if args.init:
            opts["init"] = os.path.abspath(os.path.expanduser(args.init))
        if args.strength is not None:
            opts["strength"] = args.strength
        if args.steps is not None:
            opts["steps"] = args.steps
        if args.negative is not None:
            opts["negative"] = args.negative
        if args.negative_file:
            opts["negative"] = Path(args.negative_file).read_text(encoding="utf-8").strip()
    except (ValueError, OSError) as error:
        print("refused: %s. Nothing was added." % error, file=sys.stderr)
        return 2

    queue = Queue(args.dir)
    with queue.locked() as state:
        for item in args.backend:
            name, _, script = item.partition("=")
            try:
                backend_model = canonical(name)
            except ValueError as error:
                print("refused: --backend %s. Nothing was added." % error, file=sys.stderr)
                return 2
            state["backends"][backend_model] = os.path.abspath(os.path.expanduser(script))
        script = state["backends"].get(model) or os.path.join(HERE, BACKENDS[model]["script"])
        table = option_table(script)
        unknown = sorted(name for name in opts if table is not None and name not in table)
        if unknown:
            print("refused: --set %s: not an option of %s (%s). Nothing was added."
                  % (unknown[0].replace("_", "-"), Path(script).name, ", ".join(sorted(table))), file=sys.stderr)
            return 2
        if gpu_line(model, opts) <= 0:   # 出出来的像素太多: 这张永远过不了线(以前排进队里一直等)
            print("refused: %s %s%s leaves no room under the kill line (the line for it would be %d MB): a smaller --size "
                  "or no --hires. Nothing was added." % (model, size_text(opts), " with --hires %g" % float(opts["hires"]) if opts.get("hires") else "",
                                                        gpu_line(model, opts)), file=sys.stderr)
            return 2
        pairs = [(seed, out) for seed, out in zip(seeds, output_names(args.out, seeds))]
        for seed, out in pairs:
            if os.path.exists(out):
                print("skipped, there already: %s" % out)
        pairs = [(seed, out) for seed, out in pairs if not os.path.exists(out)]
        made = []
        for seed, out in pairs:
            job_opts = dict(opts, seed=seed)
            state["jobs"].append({
                "id": state["next_id"], "created": time.time(), "model": model, "out": out, "prompt": prompt,
                "prompt_file": os.path.abspath(args.prompt_file) if args.prompt_file else None, "note": args.note or "",
                "opts": job_opts, "args": build_args(job_opts, table), "state": "queued", "tries": 0, "kills": 0,
                "waits": 0, "reason": None, "started": None, "finished": None, "seconds": None})
            made.append(state["next_id"])
            state["next_id"] += 1
        started = "not started (--no-start)" if args.no_start else (start_worker(queue, state) if made else "")
        rows = timeline(state)
        jobs = [find(state, job_id) for job_id in made]
        bases = sorted({rows[job["id"]]["basis"] for job in jobs})
        waiting = [job["id"] for job in state["jobs"] if job["state"] == "waiting"]
        paused = state.get("paused")
        worker_pid = (state.get("worker") or {}).get("pid")
    if not made:
        print("nothing added: every picture is there already")
        return 0
    if args.json:
        print(json.dumps({
            "added": [dict(rows[job["id"]], out=job["out"], model=job["model"], seed=job["opts"]["seed"],
                           size=size_text(job["opts"])) for job in jobs],
            "worker": started, "worker_pid": worker_pid, "paused": paused, "waiting": waiting,
        }, ensure_ascii=False, indent=1))
        return 0
    for job in jobs:
        row = rows[job["id"]]
        print("#%d %s %s seed %d  →  %s" % (job["id"], job["model"], size_text(job["opts"]), job["opts"]["seed"], job["out"]))
        if row["drawing"]:
            print("    %d of %d in line: being drawn (%s gone), there %s (±%s)"
                  % (row["position"], row["of"], clock(row["gone"]), wait_word(row["eta_done"]), clock(row["spread"])))
        else:
            print("    %d of %d in line: starts %s, there %s (±%s)"
                  % (row["position"], row["of"], wait_word(row["eta_start"]), wait_word(row["eta_done"]),
                     clock(row["spread"])))
    print("   (estimated from %s)" % "; ".join(bases))
    if waiting:
        print("   note: the worker is waiting for the card at #%s — that wait is not in these numbers"
              % ", ".join("#%d" % job_id for job_id in waiting))
    if paused:
        print("   the queue is paused (%s): nothing is drawn until `resume`" % paused)
    elif not args.no_start:
        print("   %s" % started)
    print("   status: python3 tools/image_queue.py status")
    return 0


# ---------------------------------------------------------------- status

def ended_jobs(state, everything):
    ended = [job for job in state["jobs"] if job["state"] in ("done", "failed")]
    return ended if everything else ended[-6:]


def render_status(queue, state, card, everything):
    now = time.time()
    out = ["picture queue  %s                    %s" % (queue.folder, time.strftime("%Y-%m-%d %H:%M:%S"))]
    worker = state.get("worker")
    if worker and is_worker(worker.get("pid")):
        detail = ": " + worker["detail"] if worker.get("detail") else ""
        out.append("worker: running (pid %s) — %s%s, %s"
                   % (worker["pid"], worker.get("activity", ""), detail, clock(now - worker.get("since", now))))
    elif state.get("paused"):
        out.append("worker: not running — PAUSED: %s" % state["paused"])
    else:
        out.append("worker: not running (it starts at the next add)")
    used, avail = card
    upcoming = [job for job in state["jobs"] if job["state"] in ("running",) + LINE_STATES]
    line = "; the line for the next picture: %d MB" % gpu_line(upcoming[0]["model"], upcoming[0]["opts"]) if upcoming else ""
    out.append("card: %s MB used, %s GB memory available%s"
               % (used if used is not None else "?", "%.1f" % (avail / 1024.0) if avail is not None else "?", line))
    rows = timeline(state, now)
    for job in state["jobs"]:
        if job["state"] == "running":
            row = rows[job["id"]]
            out.append("drawing  #%d %s %s  %s   %s gone, about %s left"
                       % (job["id"], job["model"], size_text(job["opts"]), job_name(job), clock(row["gone"]),
                          clock(row["eta_done"])))
    lined = [job for job in state["jobs"] if job["state"] in LINE_STATES]
    if lined:
        out.append("in line (%d picture%s, the last there %s):"
                   % (len(lined), "" if len(lined) == 1 else "s", wait_word(rows[lined[-1]["id"]]["eta_done"])))
        for job in lined:
            row = rows[job["id"]]
            out.append("   %d.  #%d %-9s %-10s seed %-4d %s%s"
                       % (row["position"], job["id"], job["model"], size_text(job["opts"]), job["opts"].get("seed", 7),
                          job_name(job), ("   " + job["note"]) if job.get("note") else ""))
            out.append("        starts %s, there %s (±%s)%s"
                       % (wait_word(row["eta_start"]), wait_word(row["eta_done"]), clock(row["spread"]),
                          "  — waiting: " + job["reason"] if job["state"] == "waiting" and job.get("reason") else ""))
            if (job["state"] == "waiting" and job.get("waits", 0) >= 4
                    and ("the card holds" in (job.get("reason") or "") or "another queue's" in (job.get("reason") or ""))):
                out.append("        (the desktop itself holds the card above this picture's line: close what is not"
                           " needed, or remove this picture)" if "the card holds" in (job.get("reason") or "") else
                           "        (that queue's whole batch goes first; this one fills its gaps — to have this one first,"
                           " pause that one)")
    ended = ended_jobs(state, everything)
    if ended:
        out.append("finished (%d):" % len(ended))
        for job in ended[-(len(ended) if everything else 6):]:
            if job["state"] == "done":
                out.append("   #%d done  %s  %s" % (job["id"], seconds_text(job.get("seconds")), job_name(job)))
            else:
                out.append("   #%d failed  %s — %s" % (job["id"], job_name(job), job.get("reason")))
    if state.get("paused"):
        out.append("go on: python3 tools/image_queue.py resume")
    return "\n".join(out)


def cmd_status(args):
    queue = Queue(args.dir)
    first = True
    while True:
        with queue.locked() as state:
            snapshot = json.loads(json.dumps(state))       # as it is now; said without holding the lock
        card = (gpu_mb(), avail_mb())
        if args.json:
            rows = timeline(snapshot)
            print(json.dumps({
                "folder": str(queue.folder), "time": time.strftime("%Y-%m-%d %H:%M:%S"), "paused": snapshot.get("paused"),
                "worker": dict(snapshot["worker"], alive=True) if worker_alive(snapshot) else None,
                "card_mb": card[0], "avail_mb": card[1],
                "drawing": [dict(rows[job["id"]], out=job["out"]) for job in snapshot["jobs"] if job["state"] == "running"],
                "line": [dict(rows[job["id"]], out=job["out"], state=job["state"], reason=job.get("reason"))
                         for job in snapshot["jobs"] if job["state"] in LINE_STATES],
                "finished": [{"id": job["id"], "state": job["state"], "seconds": job.get("seconds"), "out": job["out"],
                              "reason": job.get("reason")} for job in ended_jobs(snapshot, True)[-20:]],
            }, ensure_ascii=False, indent=1))
            return 0
        if args.follow:
            if sys.stdout.isatty():
                sys.stdout.write("\x1b[H\x1b[2J")
            elif not first:
                print("-" * 72)
            first = False
        print(render_status(queue, snapshot, card, args.all), flush=True)
        if not args.follow:
            return 0
        try:
            time.sleep(1.0)
        except KeyboardInterrupt:
            return 0


# ---------------------------------------------------------------- remove, retry, pause, resume, log

def parse_ids(words):
    ids = set()
    for word in words:
        found = re.match(r"^(\d+)(?:-(\d+))?$", word.strip())
        if not found:
            raise ValueError("pictures are named by number: 14, or 15-17 (not %r)" % word)
        first, last = int(found.group(1)), int(found.group(2) or found.group(1))
        ids.update(range(min(first, last), max(first, last) + 1))
    return sorted(ids)


def cmd_remove(args):
    queue = Queue(args.dir)
    try:
        ids = parse_ids(args.ids)
    except ValueError as error:
        print("refused: %s. Nothing was changed." % error, file=sys.stderr)
        return 2
    with queue.locked() as state:
        said, wrong = [], 0
        for job_id in ids:
            job = find(state, job_id)
            if job is None:
                said.append("#%d: there is no such picture" % job_id)
                wrong += 1
            elif job["state"] == "running":
                said.append("#%d: it is being drawn (pause --now drops it and puts it back in line)" % job_id)
                wrong += 1
            elif job["state"] in LINE_STATES or job["state"] == "failed":
                said.append("#%d: taken out (%s)" % (job_id, "had failed" if job["state"] == "failed" else "was in line"))
                job["state"] = "removed"
            else:
                said.append("#%d: %s already" % (job_id, job["state"]))
        rows = [row for row in timeline(state).values() if not row["drawing"]]
    for line in said:
        print(line)
    if rows:
        print("the last one in line is there %s" % wait_word(max(row["eta_done"] for row in rows)))
    return 1 if wrong else 0


def cmd_retry(args):
    queue = Queue(args.dir)
    try:
        ids = parse_ids(args.ids)
    except ValueError as error:
        print("refused: %s. Nothing was changed." % error, file=sys.stderr)
        return 2
    with queue.locked() as state:
        said = []
        for job_id in ids:
            job = find(state, job_id)
            if job is None:
                said.append("#%d: there is no such picture" % job_id)
            elif job["state"] in ("failed", "removed"):
                job.update(state="queued", tries=0, kills=0, reason=None)
                said.append("#%d: back in line" % job_id)
            else:
                said.append("#%d: %s already" % (job_id, job["state"]))
        started = "not started (--no-start)" if args.no_start else start_worker(queue, state)
        rows = timeline(state)
    for line in said:
        print(line)
    for job_id in ids:
        if job_id in rows and not rows[job_id]["drawing"]:
            print("#%d: %d of %d in line, there %s" % (job_id, rows[job_id]["position"], rows[job_id]["of"],
                                                      wait_word(rows[job_id]["eta_done"])))
    if not args.no_start:
        print(started)
    return 0


def cmd_pause(args):
    queue = Queue(args.dir)
    with queue.locked() as state:
        state["paused"] = "paused by hand at %s" % time.strftime("%Y-%m-%d %H:%M:%S")
        worker = dict(state.get("worker") or {})
        drawing = [job["id"] for job in state["jobs"] if job["state"] == "running"]
    alive = bool(worker) and is_worker(worker.get("pid"))
    if alive and args.now:
        with contextlib.suppress(OSError):
            os.kill(worker["pid"], signal.SIGTERM)
    if not alive:
        print("the queue is paused; no worker is running. Go on with: python3 tools/image_queue.py resume")
    elif args.now:
        print("the queue is paused: the worker drops #%s (it is put back in line) and goes." % drawing[0] if drawing
              else "the queue is paused: the worker goes.")
    elif drawing:
        print("the queue is paused: #%d is finished first, then the worker goes." % drawing[0])
    else:
        print("the queue is paused: the worker goes.")
    return 0


def cmd_resume(args):
    queue = Queue(args.dir)
    with queue.locked() as state:
        state["paused"] = None
        for job in state["jobs"]:
            job["kills"] = 0          # a picture a watchdog killed twice starts over when the queue goes on
        started = start_worker(queue, state)
        rows = [row for row in timeline(state).values() if not row["drawing"]]
    print("the queue goes on: %s" % started)
    if rows:
        print("%d in line, the last there %s" % (len(rows), wait_word(max(row["eta_done"] for row in rows))))
    return 0


def cmd_log(args):
    path = Queue(args.dir).log_path
    try:
        with open(path, encoding="utf-8", errors="replace") as handle:
            lines = [line.rstrip("\n") for line in handle if line.strip()]
    except OSError:
        print("nothing in %s yet" % path)
        return 0
    for line in lines[len(lines) - max(0, args.number):]:   # -n 0 要的是零行(以前 [-0:] 是全部)
        print(line)
    return 0


# ---------------------------------------------------------------- the worker

def tail(path, lines=3, width=400):
    """The last few non-empty lines of what the picture tool said (not the command line on top), on one line."""
    try:
        with open(path, encoding="utf-8", errors="replace") as handle:
            said = [line.strip() for line in handle if line.strip() and not line.startswith("$ ")]
    except OSError:
        return ""
    return " | ".join(said[-lines:])[-width:]


def _kill_group(proc):
    with contextlib.suppress(OSError):
        os.killpg(proc.pid, signal.SIGKILL)


def line_unmet(job):
    """Why this picture is not drawn now (None: the line is met). 任务115-参考A §5."""
    pids = sd_cli_pids()
    if pids:
        return "another run is going (sd-cli, pid %s)" % ", ".join(str(pid) for pid in pids)
    if not lock_free():
        return "another run is going (the lock %s is taken)" % SD_LOCK
    tools = foreign_tools()
    if tools:
        return "another queue's %s (pid %s) is drawing or waiting for the card: this queue lets it go first" % (
            Path(tools[0][1]).name, ", ".join(str(pid) for pid, _ in tools))
    line = gpu_line(job["model"], job["opts"])
    used = gpu_mb()
    if used is None:
        return "the card cannot be read (nvidia-smi says nothing)"
    if used >= line:
        return "the card holds %d MB, the line for this picture is %d MB" % (used, line)
    avail = avail_mb()
    wanted = BACKENDS[job["model"]]["line_avail_mb"]
    if avail is not None and avail < wanted:
        return "only %d MB of memory available, %d are wanted" % (avail, wanted)
    return None


def over_the_line():
    """Why the picture being drawn is killed now (None: it goes on)."""
    used = gpu_mb()
    if used is not None and used >= KILL_GPU_MB:
        return "the card reached %d MB" % used
    avail = avail_mb()
    if avail is not None and avail < KILL_AVAIL_MB:
        return "the memory available fell to %d MB" % avail
    swapped = sd_cli_swap_mb()
    if swapped is not None and swapped > KILL_SWAP_MB:
        return "sd-cli holds %d MB swapped out" % swapped
    return None


def _settle(job):
    """After a picture: wait for the card to go back under the next one's line, SETTLE seconds at most."""
    line = gpu_line(job["model"], job["opts"])
    end = time.time() + SETTLE
    while time.time() < end:
        used = gpu_mb()
        if used is None or used < line:
            return
        time.sleep(WATCH)


def draw(queue, job, backends, log, stopping, current):
    """One picture through its tool → (outcome, what was said, seconds). Outcome: done / there / busy / killed /
    interrupted / refused / failed."""
    job_id = job["id"]
    if os.path.exists(job["out"]):
        return "there", "found there already", 0.0
    if stopping["why"]:   # 停下来的信号落在工作进程查完线、还没走到这儿的那一小段里: 不起工具, 这张回队里
        return "interrupted", stopping["why"], 0.0
    with queue.locked() as state:
        me = find(state, job_id)
        me.update(state="running", started=time.time(), tries=me.get("tries", 0) + 1, reason=None)
        tries = me["tries"]
        state["worker"].update(activity="drawing #%d" % job_id, detail=job_name(job), since=me["started"])
    started = time.time()
    os.makedirs(os.path.dirname(job["out"]) or ".", exist_ok=True)
    prompt_path = queue.folder / "prompts" / ("%04d.txt" % job_id)
    prompt_path.write_text(job["prompt"], encoding="utf-8")
    backend = backends.get(job["model"]) or os.path.join(HERE, BACKENDS[job["model"]]["script"])
    argv = [sys.executable, backend, job["out"]] + list(job["args"]) + ["--prompt-file", str(prompt_path)]
    job_log_path = queue.folder / "logs" / ("%04d.log" % job_id)
    killed = None
    with open(job_log_path, "a", encoding="utf-8") as job_log:
        job_log.write("$ %s\n" % shlex.join(argv))
        job_log.flush()
        log("=== #%d %s, try %d ===" % (job_id, job_name(job), tries))
        proc = subprocess.Popen(argv, stdin=subprocess.DEVNULL, stdout=job_log, stderr=subprocess.STDOUT,
                                cwd=str(queue.folder), start_new_session=True)
        current["proc"] = proc
        if stopping["why"]:   # 信号落在上面那一眼和起进程之间: 现在补上(工具收到 SIGTERM 退, 不会自己把这张出完)
            _kill_group(proc)
        if BACKENDS[job["model"]]["watch"]:
            while proc.poll() is None and stopping["why"] is None:
                time.sleep(WATCH)
                killed = over_the_line()
                if killed:
                    _kill_group(proc)
                    break
        code = proc.wait()
    current["proc"] = None
    seconds = time.time() - started
    said = tail(job_log_path)
    if killed:
        return "killed", killed, seconds
    if code == 4:
        return "killed", said or "the tool's watchdog", seconds
    if stopping["why"] and code != 0:
        return "interrupted", stopping["why"], seconds
    if code == 0 and os.path.exists(job["out"]):
        return "done", "", seconds
    if code == 3:
        return "busy", said, seconds
    if code == 2:
        return "refused", said, seconds
    return "failed", said or "the tool ended with %s and no picture" % code, seconds


def work(queue, log, hold):
    """The worker: pictures one after another until the line is empty (it goes after IDLE_EXIT), it is paused, or stopped."""

    def say(text):
        log.write("%s  %s\n" % (time.strftime("%Y-%m-%d %H:%M:%S"), text))
        log.flush()

    stopping = {"why": None}
    current = {"proc": None}

    def stopped_by(number, frame):
        stopping["why"] = "stopped (signal %d)" % number
        proc = current["proc"]
        if proc is not None and proc.poll() is None:
            _kill_group(proc)

    signal.signal(signal.SIGTERM, stopped_by)
    signal.signal(signal.SIGINT, stopped_by)
    with queue.locked() as state:
        state["worker"] = {"pid": os.getpid(), "activity": "starting", "detail": "", "since": time.time()}
        for job in state["jobs"]:        # the worker that drew it is gone (the hold says no other is drawing)
            if job["state"] == "running":
                if os.path.exists(job["out"]):
                    job.update(state="done", finished=time.time(), reason="found there: the worker that drew it is gone")
                else:
                    job.update(state="queued", reason="the worker that was drawing it is gone")
                say("#%d %s" % (job["id"], job["reason"]))
    say("worker started (pid %d)" % os.getpid())
    idle_since, drawn, streak = time.time(), 0, 0
    while True:
        with queue.locked() as state:
            if state.get("paused"):
                say("paused: %s" % state["paused"])
                break
            job = next_in_line(state)
            backends = dict(state["backends"])
        if job is None:
            if stopping["why"]:
                break
            if time.time() - idle_since > IDLE_EXIT:
                say("nothing in line for %d s: the worker goes (the next add starts one)" % IDLE_EXIT)
                break
            time.sleep(POLL)
            continue
        idle_since = time.time()
        if drawn:
            _settle(job)
        why = None if stopping["why"] else line_unmet(job)
        if why is not None:
            with queue.locked() as state:
                me = find(state, job["id"])
                me.update(state="waiting", waits=me.get("waits", 0) + 1, reason=why)
                state["worker"].update(activity="waiting for the card at #%d" % job["id"], detail=why,
                                       since=time.time() if me["waits"] == 1 else state["worker"].get("since", time.time()))
            say("waiting: #%d %s" % (job["id"], why))
            time.sleep(WAIT)
            continue
        outcome, detail, seconds = draw(queue, job, backends, say, stopping, current)
        with queue.locked() as state:
            me = find(state, job["id"])
            me["finished"] = time.time()
            if outcome in ("done", "there"):
                if outcome == "done":
                    runs = state["stats"].setdefault(kind(me["model"], me["opts"]), [])
                    runs.append(round(seconds, 1))
                    del runs[:-HISTORY]
                    me["seconds"] = round(seconds, 1)
                me.update(state="done", reason=None if outcome == "done" else detail)
                streak = 0
            elif outcome == "busy":
                me.update(state="queued", reason="another run is going, or the line was not met: %s" % detail)
            elif outcome == "killed":
                me["kills"] = me.get("kills", 0) + 1
                streak += 1
                me.update(state="queued", reason="killed by a watchdog: %s" % detail)
                if me["kills"] >= 2:
                    state["paused"] = "killed by a watchdog twice running at #%d: %s" % (me["id"], detail)
            elif outcome == "interrupted":
                me.update(state="queued", reason=detail)
            else:
                streak += 1
                me.update(state="failed", reason="%s: %s" % (outcome, detail))
                if streak >= FAIL_STREAK:
                    state["paused"] = "%d pictures running failed, #%d the last: %s" % (streak, me["id"], detail)
            state["worker"].update(activity="idle", detail="", since=time.time())
            paused = state.get("paused")
        say("#%d %s (%.0f s)%s" % (job["id"], outcome, seconds, ": " + detail if detail else ""))
        drawn += outcome in ("done", "there")
        if paused:
            say("paused: %s" % paused)
            break
        if stopping["why"]:
            break
        if outcome in ("busy", "killed"):
            time.sleep(WAIT if outcome == "busy" else RETRY_WAIT)
    with queue.locked() as state:
        state["worker"] = None
    say("worker goes%s, %d drawn this time" % (" (%s)" % stopping["why"] if stopping["why"] else "", drawn))
    hold.close()
    return 1 if stopping["why"] else 0


def cmd_serve(args):
    queue = Queue(args.dir)
    for folder in (queue.folder, queue.folder / "logs", queue.folder / "prompts"):
        folder.mkdir(parents=True, exist_ok=True)
    hold = open(queue.hold_path, "a+")
    if not _flock(hold, 0.0):
        # the hold is taken: a worker is going, or one is on its way out (it lets go of the hold last)
        with queue.locked() as state:
            alive, pid = worker_alive(state), (state.get("worker") or {}).get("pid")
        if alive or not _flock(hold, 5.0):
            print("a worker is already running (pid %s): this one goes" % pid)
            hold.close()
            return 0
    with open(queue.log_path, "a", encoding="utf-8") as log:
        return work(queue, log, hold)


# ---------------------------------------------------------------- the command line

def make_parser():
    parser = argparse.ArgumentParser(
        description="The local models' picture queue: add puts pictures in line and says how long the wait is; a worker "
                    "of the queue's own draws them one after another.")
    common = argparse.ArgumentParser(add_help=False)
    common.add_argument("--dir", default=DEFAULT_DIR, help="where the queue is kept (default %s)" % DEFAULT_DIR)
    common.add_argument("--backend", action="append", default=[], metavar="MODEL=SCRIPT",
                        help="the script that draws for a model (default: tools/qwen_image.py, tools/anim_image.py)")
    commands = parser.add_subparsers(dest="command", required=True)

    add = commands.add_parser("add", parents=[common], help="put picture(s) in line; nothing is drawn by this command")
    add.add_argument("--model", "-m", required=True, help="qwen / animagine (anim)")
    source = add.add_mutually_exclusive_group(required=True)
    source.add_argument("--prompt", help="the prompt itself")
    source.add_argument("--prompt-file", help="a text file holding the prompt")
    add.add_argument("--out", required=True, help="where the picture goes (several seeds: NAME_s<seed>.png each)")
    add.add_argument("--size", help="宽x高 of the picture (default: the tool's own, 1024x1024)")
    add.add_argument("--seed", type=int, default=7, help="the one picture's seed, or where --count starts (default 7)")
    add.add_argument("--count", type=int, default=1, help="how many pictures of the one prompt, seeds one after another")
    add.add_argument("--seeds", help="the seeds of several pictures, for example 7,21,33")
    add.add_argument("--ref", action="append", default=[], metavar="FILE", help="a reference picture (Qwen; repeat)")
    add.add_argument("--init", help="the picture to start from (img2img)")
    add.add_argument("--strength", type=float, help="with --init")
    add.add_argument("--steps", type=int)
    add.add_argument("--negative", help="the negative prompt")
    add.add_argument("--negative-file", help="a text file holding the negative prompt")
    add.add_argument("--set", action="append", default=[], dest="sets", metavar="NAME=VALUE",
                     help="another option of the picture tool, its flag without -- (repeat; a list by repeating the name)")
    add.add_argument("--note", help="a few words shown in status")
    add.add_argument("--no-start", action="store_true", help="do not start the worker")
    add.add_argument("--json", action="store_true", help="the same as one JSON object")

    status = commands.add_parser("status", parents=[common], help="the line, the worker, the wait")
    status.add_argument("--follow", action="store_true", help="redraw every second")
    status.add_argument("--all", action="store_true", help="every finished picture, not only the last six")
    status.add_argument("--json", action="store_true", help="the same as one JSON object")

    remove = commands.add_parser("remove", parents=[common], help="take pictures out of line")
    remove.add_argument("ids", nargs="+", help="14 15-17")
    retry = commands.add_parser("retry", parents=[common], help="put failed pictures back in line")
    retry.add_argument("ids", nargs="+", help="14 15-17")
    retry.add_argument("--no-start", action="store_true", help="do not start the worker")
    pause = commands.add_parser("pause", parents=[common], help="the picture being drawn is finished, then the worker goes")
    pause.add_argument("--now", action="store_true", help="drop the picture being drawn (it is put back in line)")
    commands.add_parser("resume", parents=[common], help="go on, and start the worker")
    log = commands.add_parser("log", parents=[common], help="what the worker did")
    log.add_argument("-n", "--number", type=int, default=40, help="the last so many lines (default 40)")
    commands.add_parser("serve", parents=[common], help="the worker itself, in the foreground")
    return parser


def main(argv=None):
    args = make_parser().parse_args(argv)
    commands = {"add": cmd_add, "status": cmd_status, "remove": cmd_remove, "retry": cmd_retry, "pause": cmd_pause,
                "resume": cmd_resume, "log": cmd_log, "serve": cmd_serve}
    return commands[args.command](args)


if __name__ == "__main__":
    sys.exit(main())
