#!/usr/bin/env python3
"""One picture from Animagine XL 4.0 (the GGUF on this machine) through sd-cli (stable-diffusion.cpp), saved as a
file, behind the safety line of 任务115.

    python3 tools/anim_image.py OUT.png --prompt "1girl, solo, full body, standing, simple background, white background, masterpiece, high score, great score, absurdres"
    python3 tools/anim_image.py OUT.png --size 1344x768 --seed 21 --prompt-file prompt.txt
    python3 tools/anim_image.py OUT.png --init base.png --strength 0.5 --prompt-file prompt.txt     (the same thing drawn another way)
    python3 tools/anim_image.py OUT.png --size 1280x768 --hires 2 --prompt-file prompt.txt          (2560 x 1536 through the highres fix)
    python3 tools/anim_image.py TILE.png --size 1024x1024 --circular --prompt-file prompt.txt       (a seamless tile)
    python3 tools/anim_queue.py BATCH.json                                                             (several, one after another)

Nothing goes online and no key is read: the card, sd-cli and the model's file are this machine's (tools/ark_image.py
is the online one). Where things are is not written in this file (the repository is public): sd-cli comes from --cli /
SD_CLI (a path or a name on the PATH), else sd-cli on the PATH; the model (one GGUF holding the UNet, both text
encoders and the VAE) from --model / ANIM_MODEL — one of the two has to be said, and without it nothing is drawn. Put
them in the shell's environment once (export SD_CLI=... ANIM_MODEL=...) and every tool finds them. What is asked by
default is what ran on this card before: 28 steps, cfg 5, euler_a, the VAE decoding in tiles (--vae-tiling: without it
a 1024 x 1024 picture holds a gigabyte more of the card, and big ones come out with grey blocks — --no-vae-tiling
turns it off) and the negative prompt the model's own guide recommends (--negative '' sends none).

--size is 宽x高 with each side a multiple of 8 (whole latents); 1024x1024 when not given, with --init the picture
started from. A canvas is asked for in the model's own range, 0.9 ~ 1.6 MP, best on its grid of 64 px (1024x1024,
896x1152, 1152x896, 832x1216, 1216x832, 1024x1280, 1344x768, 1536x1024); off that grid — 1456x960, the continent
map's own size, and 1280x720, a screen's — sd-cli itself rounds each side to the nearer multiple of 64 px (measured:
1280x720 comes out 1280x704, 1456x960 1472x960): it draws, with a note saying the size that comes, and that size is
in the request file ("size sd-cli makes"); a size that has to be exact is grown into with --hires or cropped, not
asked for off the grid. A bigger one is not drawn straight (the picture repeats and goes off):
it is grown with --hires SCALE (the highres fix, 2.0 unless said) or made in tiles and stitched (tools/stitch_tiles.py).
What comes out of the highres fix is on the grid too (each side of it a multiple of 64 px), so a 2560 x 1440
background is not a size to ask for: 1280x768 with --hires 2 comes out 2560 x 1536 and is cropped to 2560 x 1440
in the middle — cropped, not scaled (--hires-width / --hires-height round as well: 2560 x 1472 came out).
--max-side / --max-pixels cap the size asked for (over the cap it is refused, not shrunk): 1536 and 1600000 by
default. --seed -1 leaves the seed to sd-cli; the same command run again writes the same bytes. A transparent
background is not asked for ("transparent background" makes this model draw a wooden frame): pictures come on white
and tools/cutout.py takes the white out.

The safety line (任务115-参考A §5). Before anything runs — and again every --wait seconds (20), up to --tries times
(3), else nothing is drawn and the exit is 3: no sd-cli is going; the lock file is free; with nothing generating, the card holds under 2300 MB for a picture of at most 1.6 MP
without --hires; for a bigger one (the highres fix, or a canvas over 1.6 MP) under 1500 MB, and lower the more pixels
come out of the highres fix — sd-cli's own peak there is about 4.0 GB + 0.53 GB per megapixel of what comes out
(measured 2026-12-18: 5.26 GB at 2.4 MP, 5.91 GB at 3.6 MP, 6.15 GB for an img2img grown to 3.9 MP) and has to
stay 350 MB under the kill line of 7600 MB on
an 8150 MB card, so a 2560 x 1440 background wants the card under 1150 MB (big_line); the system has 11000 MB of
memory available. While sd-cli runs a sample is taken every 0.5 s and it is killed — exit 4 — when the whole card
reaches 7600 MB, the memory available falls under 6000 MB, sd-cli's own swapped-out memory passes 1500 MB, or the
one picture has run for --max-seconds (300). None of these lines is to be loosened to get on faster; the flags that
move them are for the tests and for making them stricter.

One run at a time: the lock file (/tmp/qwen_image.lock, the one tools/qwen_image.py and 任务114's 出图.sh take)
stops a second run from starting while one is going, and nothing already at OUT is overwritten. Next to the
picture(s) three small files are kept, named after OUT's whole name as tools/qwen_image.py names its own:
OUT.request.json (what was asked: the prompt, size, seed, ..., the whole command line, which line of the safety line
applied), OUT.sdcli.log (everything sd-cli said) and OUT.usage.json (every sample and its peaks: the card before and
at its peak, sd-cli's own share of it, its memory, the memory available, the seconds; and what killed it, if
something did). The pictures are written under a temporary name and renamed once sd-cli has ended well, so a run
that fails leaves no half picture behind. Exit codes: 0 the picture(s) came, 1 sd-cli failed or wrote too few, 2
refused before anything ran, 3 the safety line was not met or another run is going, 4 killed while it ran (the line
it crossed is said).
"""
import argparse
import fcntl
import importlib.util
import json
import os
import re
import shlex
import shutil
import signal
import subprocess
import sys
import time
from pathlib import Path

from PIL import Image

DEFAULT_SIZE = (1024, 1024)
MULTIPLE = 8                  # 每一边都是它的倍数(整数个 latent)
GRID = 64                     # 模型自己的画布都在它的格子上; 不在的照出, 提醒一句
NEGATIVE = ("lowres, bad anatomy, bad hands, text, error, missing finger, extra digits, fewer digits, cropped, "
            "worst quality, low quality, low score, bad score, average score, signature, watermark, username, blurry")
LOCK = "/tmp/qwen_image.lock"
TEMP = ".anim_image_tmp-%d.png"   # sd-cli 先写到这里(一次多张时是去掉 .png 接 _0, _1 ...), 跑完了才改成 OUT

SMALL_PIXELS = 1600000        # 总像素不超过它、又没开 --hires 的是"小图"
LINE_SMALL_MB = 2300          # 小图: 出图前整卡已用要低于它
LINE_BIG_MB = 1500            # 大图(hires / 超过 1.6 MP 的画布): 低于它; 放大出来的像素再多还往下压(big_line)
SD_BASE_MB = 4010             # sd-cli 自己的峰值 ≈ 这么多 + 每百万像素 SD_PER_MP_MB(2026-12-18 的探针量的:
SD_PER_MP_MB = 528            # 1.05 MP 是 4564, 2.36 MP 是 5256, 3.60 MP 是 5910; 峰值在放大后那一遍采样上)
BIG_MARGIN_MB = 350           # 大图的峰值离杀线至少留这么多(图生图再放大比纯文字高 50 ~ 70 MB, 300 不够)
LINE_AVAIL_MB = 11000         # 系统可用内存至少这么多
TRIES = 3                     # 不满足: 每 WAIT 秒再查一次, 连续这么多次都不满足就停下
WAIT = 20
KILL_GPU_MB = 7600            # 出图中途: 整卡已用到它就杀(卡是 8150 MB)
KILL_AVAIL_MB = 6000          # 可用内存低于它
KILL_SWAP_MB = 1500           # sd-cli 自己被换出去的内存超过它
MAX_SECONDS = 300             # 一张出这么久还没完
PERIOD = 0.5                  # 多久采一样
READ_LIMIT = 65536            # 每次只读日志里新写的这么多字节
TAIL = 15                     # 失败时带出 sd-cli 日志的末尾这么多行

HOOK = None                   # 替它读机器读数的模块(测试用): gpu() / gpu_process() / meminfo() / sdcli_running() / proc_status()
STOPPED = False               # 收到了 SIGTERM / SIGINT: 杀掉 sd-cli 再退


# ------------------------------------------------------------------ 机器的读数


def load_hook(name):
    """--stat / ANIM_STAT: a Python file whose gpu(), gpu_process(), meminfo(), sdcli_running() and proc_status() stand
    in for the machine's own readings. Only the tests set it."""
    global HOOK
    if name:
        spec = importlib.util.spec_from_file_location("anim_image_stat", name)
        HOOK = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(HOOK)


def nvidia(query):
    try:
        said = subprocess.run(["nvidia-smi", "--query-%s" % query, "--format=csv,noheader,nounits"],
                              capture_output=True, text=True, timeout=5).stdout
        return [[float(x) for x in line.split(",")] for line in said.strip().splitlines() if line.strip()]
    except (OSError, ValueError, subprocess.SubprocessError):
        return []


def gpu():
    """MiB the whole card holds just now, or None when nvidia-smi says nothing."""
    if HOOK:
        return HOOK.gpu()
    rows = nvidia("gpu=memory.used")
    return rows[0][0] if rows else None


def gpu_process():
    """{pid: MiB} of the processes nvidia-smi lists on the card."""
    if HOOK:
        return HOOK.gpu_process()
    return {int(row[0]): row[1] for row in nvidia("compute-apps=pid,used_memory") if len(row) >= 2}


def meminfo():
    """MemAvailable, SwapTotal and SwapFree of the system in MiB."""
    if HOOK:
        return HOOK.meminfo()
    values = {}
    with open("/proc/meminfo") as handle:
        for line in handle:
            key, value = line.split(":", 1)
            if key in ("MemAvailable", "SwapTotal", "SwapFree"):
                values[key] = int(value.split()[0]) / 1024.0
    return values


def sdcli_running():
    """The pid of an sd-cli that is going now (whoever started it, lock or no lock), or None."""
    if HOOK:
        return HOOK.sdcli_running()
    for name in os.listdir("/proc"):
        if name.isdigit():
            try:
                with open("/proc/%s/comm" % name) as handle:
                    if handle.read().strip() == "sd-cli":
                        return int(name)
            except OSError:
                continue
    return None


def proc_status(pid):
    """VmRSS, VmHWM and VmSwap of a process in MiB; {} once it is gone."""
    if HOOK:
        return HOOK.proc_status(pid)
    values = {}
    try:
        with open("/proc/%d/status" % pid) as handle:
            for line in handle:
                if line.startswith(("VmRSS", "VmHWM", "VmSwap")):
                    values[line.split(":")[0]] = int(line.split()[1]) / 1024.0      # kB in the file
    except OSError:
        return {}
    return values


# ------------------------------------------------------------------ 出图之前


def parse_size(text):
    """'1344x768' -> (1344, 768); anything else raises ValueError with a sentence saying what is wrong."""
    parts = str(text).lower().split("x")
    if len(parts) != 2 or not all(p.isdigit() for p in parts):
        raise ValueError("size is written 宽x高 with whole pixels, for example 1344x768: '%s'" % text)
    return int(parts[0]), int(parts[1])


def check_size(width, height, max_side, max_pixels):
    """Raises ValueError unless each side is a multiple of MULTIPLE and the size is inside the caps."""
    if width < MULTIPLE or height < MULTIPLE or width % MULTIPLE or height % MULTIPLE:
        raise ValueError("each side of the size is a multiple of %d px: %dx%d" % (MULTIPLE, width, height))
    if max(width, height) > max_side:
        raise ValueError("no side over %d px is asked straight (grow it with --hires, or make it in tiles): %dx%d"
                         % (max_side, width, height))
    if width * height > max_pixels:
        raise ValueError("at most %d pixels in total are asked straight (--max-pixels; grow it with --hires): "
                         "%dx%d is %d" % (max_pixels, width, height, width * height))


def find_cli(args):
    """Where sd-cli is: the one said (--cli, else SD_CLI; a path or a name on the PATH), else sd-cli on the PATH.
    No place is written in this file (the repository is public)."""
    said = args.cli or os.environ.get("SD_CLI") or ""
    if said:
        if Path(said).is_file():
            return str(Path(said).resolve())
        found = shutil.which(said)
        if found:
            return found
        raise ValueError("sd-cli is not at %s (say --cli FILE: stable-diffusion.cpp's command line tool)" % said)
    found = shutil.which("sd-cli")
    if found:
        return found
    raise ValueError("sd-cli is nowhere: say --cli FILE or SD_CLI (stable-diffusion.cpp's command line tool)")


def find_model(args):
    """The model's GGUF by absolute path: said with --model or ANIM_MODEL (no place is written in this file), and must be there."""
    said = args.model or os.environ.get("ANIM_MODEL") or ""
    if not said:
        raise ValueError("the model is not said: --model FILE or ANIM_MODEL (Animagine XL 4.0 as one GGUF)")
    path = Path(said)
    if not path.is_file():
        raise ValueError("the model is not there: %s (say --model FILE)" % path)
    return str(path.resolve())


def sd_size(width, height):
    """The size sd-cli makes of what was asked: it rounds each side to the nearer multiple of GRID px (measured
    2026-12-18: 1280x720 comes out 1280x704, 1456x960 1472x960)."""
    return [round(side / float(GRID)) * GRID for side in (width, height)]


def is_big(args):
    """A picture the bigger line of the safety line is for: the highres fix, or a canvas over SMALL_PIXELS."""
    return bool(args.hires) or args.width * args.height > args.small_pixels


def big_line(width, height, hires):
    """The line before a big picture, in MB: under LINE_BIG_MB, and the more pixels come out the lower — sd-cli's
    own peak at the highres fix is about SD_BASE_MB + SD_PER_MP_MB per megapixel of what comes out, and that peak
    is to stay BIG_MARGIN_MB under the kill line (the card as a whole). Rounded down to 50 MB: 1300 for 2560 x 1408,
    1150 for 2560 x 1536, 1000 for 2048 x 2048; under 2.4 MP it stays LINE_BIG_MB."""
    made = sd_size(width, height)             # what comes out is counted, so a size off the grid counts rounded
    megapixels = made[0] * made[1] * (hires or 1) ** 2 / 1000000.0
    room = KILL_GPU_MB - BIG_MARGIN_MB - SD_BASE_MB - SD_PER_MP_MB * megapixels
    return min(LINE_BIG_MB, int(room / 50.0) * 50)


def build_command(args, prompt, output):
    """sd-cli's command line, in the order it reads it. output = where its pictures go (relative to the run's folder)."""
    command = [args.sd_cli, "-M", "img_gen", "-m", args.model_file]
    if args.init:
        command += ["-i", args.init, "--strength", "%g" % args.strength]
    command += ["-W", str(args.width), "-H", str(args.height), "-s", str(args.seed),
                "--steps", str(args.steps), "--cfg-scale", "%g" % args.cfg, "--sampling-method", args.method]
    if args.hires:
        command += ["--hires", "--hires-scale", "%g" % args.hires]
        if args.hires_denoising_strength is not None:
            command += ["--hires-denoising-strength", "%g" % args.hires_denoising_strength]
    if args.mask:
        command += ["--mask", args.mask]
    if args.circular:
        command.append("--circular")
    if args.count > 1:
        command += ["-b", str(args.count)]
    if args.offload_to_cpu:
        command.append("--offload-to-cpu")
    if args.reserve > 0:            # a negative number is memory kept back for other programs, a positive one a limit
        command += ["--max-vram", "-%g" % args.reserve]
    if args.vae_tiling:
        command.append("--vae-tiling")
    command += list(args.extra)
    command += ["-p", prompt]
    if args.negative:
        command += ["-n", args.negative]
    command += ["-o", output]
    return command


def wait_for_line(args, line):
    """The safety line before a picture, up to args.tries times args.wait seconds apart. Returns the lock file, held,
    when everything is met on some try; None when the tries ran out (what was wrong is printed each time)."""
    for attempt in range(1, args.tries + 1):
        other, used = sdcli_running(), gpu()
        available = meminfo().get("MemAvailable")
        wrong = []
        if other:
            wrong.append("sd-cli %d is going" % other)
        if used is None:
            wrong.append("nvidia-smi says nothing about the card")
        elif used >= line:
            wrong.append("with nothing generating the card holds %d MB, the line is under %d" % (used, line))
        if available is None:
            wrong.append("MemAvailable is not to be read")
        elif available < args.line_avail_mb:
            wrong.append("only %d MB of memory available, %d wanted" % (available, args.line_avail_mb))
        if not wrong:
            lock = open(args.lock, "w")
            try:
                fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
                return lock
            except OSError:
                lock.close()
                wrong.append("another run is going (the lock %s is taken)" % args.lock)
        print("[%s] try %d of %d: not met — %s" % (time.strftime("%H:%M:%S"), attempt, args.tries, "; ".join(wrong)),
              flush=True)
        if attempt < args.tries:
            time.sleep(args.wait)
    return None


# ------------------------------------------------------------------ 出图中途


def read_new(path, offset):
    """What was written to the log since `offset` (READ_LIMIT bytes a time at most), and the new offset."""
    try:
        with open(path, "rb") as handle:
            handle.seek(offset)
            data = handle.read(READ_LIMIT)
    except OSError:
        return offset, ""
    return offset + len(data), data.decode("utf-8", "replace")


def phase_of(started, done, passes):
    """Where sd-cli is, from how many times its log said sampling started / completed so far."""
    if started == 0:
        return "1 load + text encoding"
    if done < started:
        return "2 sampling %d" % started
    return "4 decode + save" if done >= passes else "3 upscale"


def crossed(row, elapsed, args):
    """Why sd-cli is to be killed after this sample, or None while everything is under the lines."""
    used = row.get("gpu used")
    if used is not None and used >= args.kill_gpu_mb:
        return "the whole card reached %d MB (the line is %d)" % (used, args.kill_gpu_mb)
    available = row.get("MemAvailable")
    if available is not None and available < args.kill_avail_mb:
        return "the memory available fell to %d MB (the line is %d)" % (available, args.kill_avail_mb)
    swapped = row.get("VmSwap")
    if swapped is not None and swapped > args.kill_swap_mb:
        return "sd-cli's swapped-out memory reached %d MB (the line is %d)" % (swapped, args.kill_swap_mb)
    if elapsed >= args.max_seconds:
        return "%d s is over --max-seconds %d" % (elapsed, args.max_seconds)
    return None


def kill(child):
    """Ends sd-cli and everything it started; returns once it is gone."""
    for number in (signal.SIGTERM, signal.SIGKILL):
        try:
            os.killpg(child.pid, number)
        except OSError:
            pass
        try:
            child.wait(timeout=5)
            return
        except subprocess.TimeoutExpired:
            continue
    child.wait()


def watch(child, log_path, args):
    """Runs sd-cli with the watchdog on it. Returns (samples, why it was killed or None)."""
    global STOPPED
    samples, marks = [], {"sampling started": 0, "sampling completed": 0}
    started, offset, why = time.time(), 0, None
    passes = 2 if args.hires else 1
    while child.poll() is None:
        now = time.time()
        offset, said = read_new(log_path, offset)
        for mark in marks:
            marks[mark] += said.count(mark)
        row = {"t": round(now - started, 2), "gpu used": gpu(),
               "phase": phase_of(marks["sampling started"], marks["sampling completed"], passes)}
        memory = meminfo()
        row["MemAvailable"] = memory.get("MemAvailable")
        used_swap = memory.get("SwapTotal", 0) - memory.get("SwapFree", 0)
        row["swap used"] = used_swap if used_swap > 0 else None
        row.update(proc_status(child.pid))
        row["sd-cli vram"] = gpu_process().get(child.pid)
        samples.append(row)
        why = crossed(row, now - started, args)
        if why:
            break
        if STOPPED:
            why = "stopped (SIGTERM / SIGINT)"
            break
        time.sleep(max(0.0, PERIOD - (time.time() - now)))
    if why:
        kill(child)
    return samples, why


def on_signal(number, frame):
    global STOPPED
    STOPPED = True


# ------------------------------------------------------------------ 收尾


def collect(folder, temp):
    """The pictures sd-cli wrote under the temporary name: the one picture itself, or its stem with _0, _1, ... (-b N)."""
    came = [temp] if temp.exists() else []
    numbered = folder.glob(temp.stem + "_[0-9]*" + temp.suffix)
    return came + sorted(numbered, key=lambda path: int(path.stem.rsplit("_", 1)[1]))


def picture_facts(path):
    """(width, height, mode) of the picture at path."""
    with Image.open(path) as picture:
        return picture.size[0], picture.size[1], picture.mode


def tail_of(path):
    """The last lines sd-cli said: its errors ([E] ...) when it said any, else the last TAIL lines. A progress bar is one line."""
    try:
        text = path.read_text(encoding="utf-8", errors="replace")
    except OSError:
        return []
    lines = [line.strip() for line in re.split(r"[\r\n]+", text) if line.strip()]
    errors = [line for line in lines if line.startswith("[E]")]
    return errors[-TAIL:] if errors else lines[-TAIL:]


def sampling_seconds(path):
    """How long sd-cli says the sampling took (every pass added up), or None when it does not say."""
    try:
        text = path.read_text(encoding="utf-8", errors="replace")
    except OSError:
        return None
    found = re.findall(r"sampling completed, taking ([0-9.]+)s", text)
    return round(sum(float(x) for x in found), 1) if found else None


def write_json(path, record):
    path.write_text(json.dumps(record, ensure_ascii=False, indent=1), encoding="utf-8")


def peak(rows, key):
    values = [row[key] for row in rows if row.get(key) is not None]
    return max(values) if values else None


def floor(rows, key):
    values = [row[key] for row in rows if row.get(key) is not None]
    return min(values) if values else None


PHASES = ("1 load + text encoding", "2 sampling 1", "3 upscale", "2 sampling 2", "4 decode + save")


def usage_of(samples, args, code, seconds, why):
    """usage.json: the summary of a run over its samples (by phase too) and the samples themselves."""
    lived = [row for row in samples if row.get("VmRSS") is not None]
    phases = []
    for name in PHASES:
        part = [row for row in lived if row["phase"] == name]
        if part:
            phases.append({"phase": name, "seconds": round(part[-1]["t"] - part[0]["t"] + PERIOD, 1),
                           "gpu used peak MiB": peak(part, "gpu used"), "sd-cli vram peak MiB": peak(part, "sd-cli vram"),
                           "RSS peak MiB": peak(part, "VmRSS"), "MemAvailable min MiB": floor(part, "MemAvailable")})
    summary = {
        "command": " ".join(args.command), "exit": code, "seconds": seconds, "size asked": [args.width, args.height],
        "hires": args.hires, "line applied": args.line,
        "gpu used before MiB": samples[0].get("gpu used") if samples else None,
        "gpu used peak MiB (whole card)": peak(samples, "gpu used"), "sd-cli vram peak MiB": peak(lived, "sd-cli vram"),
        "sd-cli RSS peak MiB (VmHWM)": peak(lived, "VmHWM"), "sd-cli VmSwap peak MiB": peak(lived, "VmSwap"),
        "MemAvailable before MiB": samples[0].get("MemAvailable") if samples else None,
        "MemAvailable min MiB": floor(samples, "MemAvailable"), "swap used peak MiB": peak(samples, "swap used"),
        "stopped": why, "phases": phases,
    }
    return {"summary": summary, "samples": samples}


def prepare(args, allow_existing=False):
    """Everything that can be checked before the safety line is looked at. Returns (the prompt, the paths the picture(s)
    go to, whether it is a big picture); raises ValueError with a sentence saying what is wrong. A picture already at
    its OUT is wrong too, unless allow_existing is set (the queue asks this way to learn where a picture would go)."""
    args.sd_cli = find_cli(args)
    args.model_file = find_model(args)
    if args.init and not Path(args.init).is_file():
        raise ValueError("--init picture %s does not exist" % args.init)
    if args.mask:                       # 2026-12-19：以前只能走 --extra，队列的 --set 传不了以 -- 开头的值
        if not args.init:
            raise ValueError("--mask goes with --init: it says what of the --init picture is drawn again")
        args.mask = str(Path(args.mask).resolve())
        if not Path(args.mask).is_file():
            raise ValueError("--mask picture %s does not exist" % args.mask)
        with Image.open(args.mask) as picture, Image.open(args.init) as started:    # sd-cli 要两张一样大
            if picture.size != started.size:
                raise ValueError("--mask is %dx%d, the --init picture %dx%d: they must be the same size"
                                 % (picture.size + started.size))
    if args.size:
        args.width, args.height = parse_size(args.size)
    elif args.init:
        with Image.open(args.init) as picture:
            args.width, args.height = picture.size
    else:
        args.width, args.height = DEFAULT_SIZE
    check_size(args.width, args.height, args.max_side, args.max_pixels)
    if not 0 < args.strength <= 1:
        raise ValueError("--strength lies from above 0 to 1: %g" % args.strength)
    if args.count < 1:
        raise ValueError("--count is at least 1: %d" % args.count)
    if args.steps < 1:
        raise ValueError("--steps is at least 1: %d" % args.steps)
    if args.reserve < 0:
        raise ValueError("--reserve is 0 or more GiB: %g" % args.reserve)
    if args.hires is not None and args.hires <= 1:
        raise ValueError("--hires is a scale over 1 (2 doubles each side): %g" % args.hires)
    if args.init:
        args.init = str(Path(args.init).resolve())
    args.extra = [str(part) for part in args.extra]
    try:
        prompt = (Path(args.prompt_file).read_text(encoding="utf-8") if args.prompt_file else args.prompt).strip()
    except OSError as error:
        raise ValueError(str(error))
    if not prompt:
        raise ValueError("the prompt is empty")
    out = Path(args.out).resolve()
    names = [out] if args.count == 1 else [out.with_name("%s-%d%s" % (out.stem, at, out.suffix)) for at in range(1, args.count + 1)]
    if not allow_existing:
        for name in names:
            if name.exists():
                raise ValueError("%s already exists (nothing is overwritten; pick another name)" % name)
    return prompt, names, is_big(args)


def run(args):
    """Does the whole run. Returns the exit code; everything it has to say goes through print."""
    global STOPPED
    STOPPED = False
    load_hook(args.stat or os.environ.get("ANIM_STAT"))
    try:
        prompt, names, big = prepare(args)
    except (ValueError, OSError) as error:
        print("refused: %s. Nothing was run." % error, file=sys.stderr)
        return 2
    if args.width % GRID or args.height % GRID:
        made = sd_size(args.width, args.height)
        print("note: %dx%d is off the model's own grid of %d px (its canvases: 1024x1024, 1344x768, 1024x1280, "
              "1536x1024, ...): sd-cli rounds each side to the nearer multiple of it, the picture comes out %dx%d."
              % (args.width, args.height, GRID, made[0], made[1]))
    out = Path(args.out).resolve()
    big = is_big(args)
    args.line = args.line_small_mb if not big else min(args.line_big_mb, big_line(args.width, args.height, args.hires))
    lock = wait_for_line(args, args.line)
    if lock is None:
        print("not drawn: the safety line was not met in %d tries, %d s apart — this is %s, the card has to be under "
              "%d MB with nothing generating and %d MB of memory available. Nothing was run."
              % (args.tries, args.wait, "a big picture (--hires, or a canvas over %d px)" % args.small_pixels if big
                 else "a small picture", args.line, args.line_avail_mb), file=sys.stderr)
        return 3
    with lock:
        sidecar = Path(args.sidecar_dir).resolve() if args.sidecar_dir else out.parent
        stem = sidecar / out.name
        log_path = Path(str(stem) + ".sdcli.log")
        out.parent.mkdir(parents=True, exist_ok=True)
        sidecar.mkdir(parents=True, exist_ok=True)
        temp = out.parent / (TEMP % os.getpid())
        args.command = build_command(args, prompt, temp.name)
        request = {
            "asked": time.strftime("%Y-%m-%d %H:%M:%S"), "out": [str(name) for name in names], "prompt": prompt,
            "negative": args.negative, "size": [args.width, args.height], "size sd-cli makes": sd_size(args.width, args.height),
            "seed": args.seed, "count": args.count,
            "steps": args.steps, "cfg": args.cfg, "sampling method": args.method, "init": args.init,
            "strength": args.strength if args.init else None, "hires": args.hires, "circular": args.circular,
            "reserve": args.reserve, "offload to cpu": args.offload_to_cpu, "vae tiling": args.vae_tiling,
            "extra": args.extra, "mask": args.mask,
            "hires denoising strength": args.hires_denoising_strength if args.hires else None, "line applied": args.line, "sd-cli": args.sd_cli, "model file": args.model_file,
            "command": args.command, "cwd": str(out.parent),
        }
        write_json(Path(str(stem) + ".request.json"), request)
        print("asking sd-cli for %dx%d, %d picture(s)%s%s ..."
              % (args.width, args.height, args.count, ", grown %g x by the highres fix" % args.hires if args.hires else "",
                 ", from a picture at strength %g" % args.strength if args.init else ""), flush=True)
        if args.verbose:
            print(shlex.join(args.command), flush=True)
        old = {number: signal.signal(number, on_signal) for number in (signal.SIGTERM, signal.SIGINT)}
        try:
            started = time.time()
            with log_path.open("wb") as log:
                child = subprocess.Popen(args.command, cwd=str(out.parent), stdout=log, stderr=subprocess.STDOUT,
                                         start_new_session=True)
            samples, why = watch(child, log_path, args)
            code = child.returncode
            seconds = round(time.time() - started, 1)
        finally:
            for number, handler in old.items():
                signal.signal(number, handler)
        came = collect(out.parent, temp)
        usage = usage_of(samples, args, code, seconds, why)
        usage_path = Path(str(stem) + ".usage.json")
        if why or code != 0 or len(came) != len(names):
            for path in came:
                os.remove(path)
            error = why or ("sd-cli exited with status %d" % code if code != 0
                            else "sd-cli wrote %d picture(s), %d were asked for" % (len(came), len(names)))
            usage["summary"]["error"] = error
            write_json(usage_path, usage)
            said = tail_of(log_path)
            print("%s after %.1f s: %s. The log is in %s; its last lines:" % ("killed" if why else "failed", seconds, error, log_path),
                  file=sys.stderr)
            for line in said:
                print("  " + line, file=sys.stderr)
            if "out of memory" in " ".join(said).lower() and not args.vae_tiling:
                print("note: the VAE decoded whole; in tiles (--vae-tiling, the default) it needs a third of the memory.",
                      file=sys.stderr)
            return 4 if why else 1
        facts = []
        for path, name in zip(came, names):
            os.replace(path, name)
            width, height, mode = picture_facts(name)
            facts.append({"file": str(name), "pixels": [width, height], "mode": mode, "bytes": name.stat().st_size})
        sampling = sampling_seconds(log_path)
        usage["summary"]["sampling seconds"] = sampling
        usage["summary"]["pictures"] = facts
        write_json(usage_path, usage)
        for fact in facts:
            print("saved %s  %dx%d %s  %d bytes  %.1f s%s"
                  % (fact["file"], fact["pixels"][0], fact["pixels"][1], fact["mode"], fact["bytes"], seconds,
                     "  (sampling %g s)" % sampling if sampling is not None else ""), flush=True)
        top = usage["summary"]
        made = sd_size(args.width, args.height)
        came = [round(side * args.hires) for side in made] if args.hires else made
        if any(fact["pixels"] != came for fact in facts):
            print("note: asked %dx%d, sd-cli made it %dx%d%s — the picture(s) came out %s. Ask a size on its grid of %d px, or crop."
                  % (args.width, args.height, made[0], made[1], " grown %g x" % args.hires if args.hires else "",
                     ", ".join("%dx%d" % tuple(fact["pixels"]) for fact in facts), GRID), flush=True)
        print("  card %s -> %s MB (sd-cli %s MB at its peak); sd-cli memory %s MB, swapped %s MB; memory available "
              "at least %s MB" % (top["gpu used before MiB"], top["gpu used peak MiB (whole card)"], top["sd-cli vram peak MiB"],
                                  top["sd-cli RSS peak MiB (VmHWM)"], top["sd-cli VmSwap peak MiB"], top["MemAvailable min MiB"]),
              flush=True)
        return 0


def make_parser():
    parser = argparse.ArgumentParser(
        description="One picture from Animagine XL 4.0 on this machine through sd-cli, behind the safety line of 任务115.")
    parser.add_argument("out",
                        help="where the picture goes (nothing already there is overwritten); with --count over 1: NAME-1.png, NAME-2.png, ...")
    source = parser.add_mutually_exclusive_group(required=True)
    source.add_argument("--prompt-file", help="a text file holding the prompt (English tags, comma separated)")
    source.add_argument("--prompt", help="the prompt itself")
    parser.add_argument("--size", help="宽x高, each side a multiple of %d (default %dx%d; with --init the picture started from)"
                        % (MULTIPLE, *DEFAULT_SIZE))
    parser.add_argument("--seed", type=int, default=7, help="the RNG seed; -1 leaves it to sd-cli (default 7)")
    parser.add_argument("--steps", type=int, default=28, help="--steps (default 28)")
    parser.add_argument("--cfg", type=float, default=5.0, help="--cfg-scale (default 5.0)")
    parser.add_argument("--method", default="euler_a", help="--sampling-method (default euler_a)")
    parser.add_argument("--negative", default=NEGATIVE,
                        help="the negative prompt (-n): the tags the model's own guide recommends by default; '' sends none")
    parser.add_argument("--count", type=int, default=1, help="-b: how many pictures in the one run (default 1)")
    parser.add_argument("--init", help="the picture to start from, -i (img2img)")
    parser.add_argument("--strength", type=float, default=0.5,
                        help="--strength with --init, from above 0 to 1 (default 0.5: the same thing drawn another way)")
    parser.add_argument("--hires", nargs="?", type=float, const=2.0, default=None,
                        help="the highres fix: grow the picture SCALE x on each side (2 when only --hires is written) and sample it again")
    parser.add_argument("--circular", action="store_true", help="tileable output on both axes")
    parser.add_argument("--reserve", type=float, default=0.0,
                        help="GiB of the card's memory left to other programs, --max-vram -N (default 0: nothing is sent)")
    parser.add_argument("--offload-to-cpu", action="store_true",
                        help="the weights sit in RAM and come onto the card as needed (less of the card, more memory, slower)")
    parser.add_argument("--no-vae-tiling", dest="vae_tiling", action="store_false",
                        help="decode the VAE whole: a gigabyte more of the card")
    parser.add_argument("--extra", action="append", default=[],
                        help="a raw sd-cli argument, passed as it is (repeat for several; for probes)")
    parser.add_argument("--mask", help="with --init: what of the --init picture is drawn again (sd-cli --mask), a picture of the same size")
    parser.add_argument("--hires-denoising-strength", dest="hires_denoising_strength", type=float,
                        help="sd-cli --hires-denoising-strength for the --hires pass (default: sd-cli's own); 0.5 keeps the design")
    parser.add_argument("--cli", help="where sd-cli is (else SD_CLI, else sd-cli on the PATH)")
    parser.add_argument("--model", help="the model's GGUF (else ANIM_MODEL; one of the two has to be said — no place is written in this file)")
    parser.add_argument("--max-side", type=int, default=1536, help="no side of the asked size over this")
    parser.add_argument("--max-pixels", type=int, default=SMALL_PIXELS, help="no more pixels in total than this, asked straight")
    parser.add_argument("--max-seconds", type=int, default=MAX_SECONDS,
                        help="a picture running this long is killed (default %d)" % MAX_SECONDS)
    parser.add_argument("--tries", type=int, default=TRIES,
                        help="how many times the safety line is checked before a picture (default %d)" % TRIES)
    parser.add_argument("--wait", type=int, default=WAIT,
                        help="seconds between those checks (default %d)" % WAIT)
    parser.add_argument("--small-pixels", type=int, default=SMALL_PIXELS,
                        help="pictures up to this many pixels (without --hires) go by the small line (default %d)" % SMALL_PIXELS)
    parser.add_argument("--line-small-mb", type=int, default=LINE_SMALL_MB,
                        help="before a small picture the card has to be under this (default %d)" % LINE_SMALL_MB)
    parser.add_argument("--line-big-mb", type=int, default=LINE_BIG_MB,
                        help="before a big picture the card has to be under this (default %d)" % LINE_BIG_MB)
    parser.add_argument("--line-avail-mb", type=int, default=LINE_AVAIL_MB,
                        help="memory that has to be available before a picture (default %d)" % LINE_AVAIL_MB)
    parser.add_argument("--kill-gpu-mb", type=int, default=KILL_GPU_MB,
                        help="while it runs the whole card is killed at this (default %d)" % KILL_GPU_MB)
    parser.add_argument("--kill-avail-mb", type=int, default=KILL_AVAIL_MB,
                        help="while it runs it is killed when the memory available falls under this (default %d)" % KILL_AVAIL_MB)
    parser.add_argument("--kill-swap-mb", type=int, default=KILL_SWAP_MB,
                        help="while it runs it is killed when sd-cli's swapped-out memory passes this (default %d)" % KILL_SWAP_MB)
    parser.add_argument("--lock", default=LOCK, help="the file that keeps runs one at a time")
    parser.add_argument("--sidecar-dir", help="where the request / log / usage files go (default: next to the picture)")
    parser.add_argument("--stat", default=os.environ.get("ANIM_STAT", ""),
                        help="a Python file that reads the machine's numbers in place of the real ones (tests only)")
    parser.add_argument("--verbose", action="store_true", help="print sd-cli's command line before it is run")
    return parser


def main(argv=None):
    parser = make_parser()
    args = parser.parse_args(argv)
    args.width = args.height = 0
    return run(args)


if __name__ == "__main__":
    sys.exit(main())
