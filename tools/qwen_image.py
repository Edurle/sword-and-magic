#!/usr/bin/env python3
"""Pictures from the Qwen Image 2.1 Turbo on this machine, through sd-cli (stable-diffusion.cpp), saved as files.

    python3 tools/qwen_image.py OUT.png --prompt "a blue slime"
    python3 tools/qwen_image.py OUT.png --size 1536x1024 --seed 7 --prompt-file prompt.txt
    python3 tools/qwen_image.py OUT.png --prompt-file prompt.txt --ref style.png --ref frames.png
    python3 tools/qwen_image.py OUT.png --prompt-file prompt.txt --init base.png --strength 0.8 [--mask mask.png]
    python3 tools/qwen_image.py NAME.png --count 4 --seed -1 --prompt-file prompt.txt    (NAME-1.png ... NAME-4.png)

Nothing goes online and no key is read: the graphics card, sd-cli and the model's files are this machine's, so a
picture costs no quota. (tools/ark_image.py is the online one: Volcengine Ark's Seedream.)

Where things are is not written in this file (the repository is public): sd-cli from --cli / SD_CLI (a path or a
name on the PATH), else sd-cli on the PATH; the model's four files (the diffusion model, the VAE, the text encoder
and its vision projector) under --model-dir / QWEN_MODEL_DIR, each one overridable (--diffusion, --vae, --llm,
--llm-vision) — the folder has to be said unless every file is, and without it nothing is drawn. Put them in the
shell's environment once (export SD_CLI=... QWEN_MODEL_DIR=...) and every tool finds them. What is asked by default
is what ran on this card before (sprite_qwen_split's run.sh and sprite_editor's own profile): 8 steps, cfg 1.0, euler, the sigmas of the preset qwen-image-2.1-turbo, 1.2 GiB of the
card's memory left to other programs (--reserve), the VAE decoding in tiles (--no-vae-tiling turns it off).

A transparent background is not a switch here: sd-cli has none for this model, so it is asked for in the prompt
("透明背景"), and whether it came out is said of each picture (its mode and its pixels with an alpha under 16: this
model leaves the background at alpha 1, not 0, with some colour of its own underneath, so a viewer that ignores
the alpha channel shows that colour).
--size is 宽x高 with each side a multiple of 32, 1024x1024 when not given; with --init and no --size it is the
picture started from. --max-side / --max-pixels cap the size asked for (a size over the cap is refused, not
shrunk): 1600 and 1600 x 1600 by default, and 2048 a side is the most that is taken at all. --seed -1 leaves the
seed to sd-cli.

One run at a time: a lock file stops a second run from starting while one is going (the card is one), a run is also
refused while an sd-cli is going whoever started it, and nothing
already at OUT is overwritten. Next to the picture(s) (or in --sidecar-dir) three small files are kept, named after
OUT's whole name as tools/ark_image.py names its own (slime.png.request.json, ...): OUT.request.json (what was
asked: the model's files, the prompt, size, seed, ... and the whole command line), OUT.meta.json (exit status,
seconds, each picture's real size, mode and transparent pixels, what went wrong) and OUT.sdcli.log (everything
sd-cli said). The pictures are written under a temporary name and renamed once sd-cli has ended well, so a run
that fails leaves no half picture behind. Exit codes: 0 the picture(s) came, 1 sd-cli failed or wrote too few, 2 refused
before anything ran, 3 another run is going (the lock is taken, or an sd-cli is going whoever started it), 4 stopped by
SIGTERM / SIGINT (sd-cli is ended with it; it is not left on the card).
"""
import argparse
import fcntl
import glob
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

FILES = {"diffusion": "qwen-image-2.1-turbo-Q4_K_M.gguf",        # --diffusion-model
         "vae": "qwen_image_2.1_vae_bf16.safetensors",            # --vae
         "llm": "Qwen3-VL-8B-Instruct-UD-Q4_K_XL.gguf",          # --llm
         "llm_vision": "mmproj-Qwen3VL-8B-Instruct-F16.gguf"}    # --llm_vision
DEFAULT_SIZE = (1024, 1024)
MULTIPLE = 32                  # Qwen Image 2.1 要每一边都是它的倍数(sprite_editor 的生成视图也是这么送的)
LARGEST = 2048                 # 每一边最多这么多
TIMEOUT = 1800
TAIL = 15                      # 失败时带出 sd-cli 日志的末尾这么多行
TEMP = ".qwen_image_tmp-%d"    # sd-cli 先写到这里(后面接 -000.png 这样的编号), 跑完了才改成 OUT


def parse_size(text):
    """'1536x1024' -> (1536, 1024); anything else raises ValueError with a sentence saying what is wrong."""
    parts = str(text).lower().split("x")
    if len(parts) != 2 or not all(p.isdigit() for p in parts):
        raise ValueError("size is written 宽x高 with whole pixels, for example 1536x1024: '%s'" % text)
    return int(parts[0]), int(parts[1])


def check_size(width, height, max_side, max_pixels):
    """Raises ValueError unless each side is a multiple of MULTIPLE and the size is inside the caps."""
    if width < MULTIPLE or height < MULTIPLE or width % MULTIPLE or height % MULTIPLE:
        raise ValueError("each side of the size is a multiple of %d px: %dx%d" % (MULTIPLE, width, height))
    if max(width, height) > LARGEST:
        raise ValueError("no side over %d px is asked of this model: %dx%d" % (LARGEST, width, height))
    if max(width, height) > max_side:
        raise ValueError("no side over %d px (--max-side): %dx%d" % (max_side, width, height))
    if width * height > max_pixels:
        raise ValueError("at most %d pixels in total (--max-pixels): %dx%d is %d"
                         % (max_pixels, width, height, width * height))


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


def model_files(args):
    """The model's four files by absolute path; each is said or looked for under the model folder, and must be there.
    The folder comes from --model-dir or QWEN_MODEL_DIR — no place is written in this file — so it has to be said
    unless every file is."""
    said = {"diffusion": args.diffusion, "vae": args.vae, "llm": args.llm, "llm_vision": args.llm_vision}
    folder = args.model_dir or os.environ.get("QWEN_MODEL_DIR") or ""
    if not folder and not all(said.values()):
        raise ValueError("the model's folder is not said: --model-dir DIR or QWEN_MODEL_DIR (the four files of Qwen Image "
                         "2.1 Turbo are looked for in it)")
    files = {}
    for name, default in FILES.items():
        path = Path(said[name]) if said[name] else Path(folder) / default
        if not path.is_file():
            raise ValueError("the model's %s is not there: %s (say --model-dir, or --%s)" % (name, path, name.replace("_", "-")))
        files[name] = str(path.resolve())
    return files


def build_command(args, files, prompt, output):
    """sd-cli's command line, in the order it reads it. output = where its pictures go (relative to the run's folder)."""
    command = [args.sd_cli, "--diffusion-model", files["diffusion"], "--vae", files["vae"],
               "--llm", files["llm"], "--llm_vision", files["llm_vision"]]
    for ref in args.ref:
        command += ["-r", ref]
    if args.init:
        command += ["-i", args.init, "--strength", "%g" % args.strength]
    if args.mask:
        command += ["--mask", args.mask]
    command += ["-W", str(args.width), "-H", str(args.height), "-s", str(args.seed),
                "--steps", str(args.steps), "--cfg-scale", "%g" % args.cfg, "--sampling-method", args.method]
    if args.scheduler:
        command += ["--scheduler", args.scheduler]
    if args.sigmas:
        command += ["--sigmas", args.sigmas]
    command += ["-b", str(args.count)]
    if args.offload_to_cpu:
        command.append("--offload-to-cpu")
    # A negative number is memory kept back for other programs, a positive one a limit.
    if args.reserve > 0:
        command += ["--max-vram", "-%g" % args.reserve]
    if args.vae_tiling:
        command.append("--vae-tiling")
    command += ["-p", prompt]
    if args.negative:
        command += ["-n", args.negative]
    command += ["-o", output]
    return command


CLEAR = 16                     # 透明度低于这个的像素算"透明的": 这个模型把背景留在 1 而不是 0


def picture_facts(path):
    """(width, height, mode, transparent pixels) of the picture at path; transparent = alpha under CLEAR."""
    with Image.open(path) as picture:
        picture.load()
        mode = picture.mode
        size = picture.size
    transparent = sum(picture.getchannel("A").histogram()[:CLEAR]) if "A" in picture.getbands() else 0
    return size[0], size[1], mode, transparent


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
    """How long sd-cli says the sampling took, or None when it does not say."""
    try:
        text = path.read_text(encoding="utf-8", errors="replace")
    except OSError:
        return None
    found = re.search(r"sampling completed, taking ([0-9.]+)s", text)
    return float(found.group(1)) if found else None


def write_json(path, record):
    path.write_text(json.dumps(record, ensure_ascii=False, indent=1), encoding="utf-8")


STOPPED = {"why": None}    # 收到了 SIGTERM / SIGINT: 杀掉 sd-cli 再退(不留下一个还占着显卡的 sd-cli: 锁已经跟着这个进程松了)
RUNNING = {"proc": None}   # 正在跑的 sd-cli


def on_signal(number, _frame):
    STOPPED["why"] = "stopped (%s)" % signal.Signals(number).name
    end(RUNNING["proc"], signal.SIGTERM)


def end(proc, number):
    """Signals sd-cli and everything it started (they are a process group of their own); already gone = nothing."""
    if proc is not None:
        try:
            os.killpg(proc.pid, number)
        except OSError:
            pass


def sdcli_running():
    """The pid of an sd-cli that is going now (whoever started it, lock or no lock), or None. The card is one: a second
    sd-cli on it is out of memory for one of them."""
    for name in os.listdir("/proc"):
        if name.isdigit():
            try:
                with open("/proc/%s/comm" % name) as handle:
                    if handle.read().strip() == "sd-cli":
                        return int(name)
            except OSError:
                continue
    return None


def run(args):
    """Does the whole run. Returns the exit code; everything it has to say goes through print."""
    try:
        args.sd_cli = find_cli(args)
        files = model_files(args)
        if args.mask and not args.init:
            raise ValueError("--mask says what is drawn again of the --init picture: give --init too")
        for what, said in (("--ref", args.ref), ("--init", [args.init] if args.init else []), ("--mask", [args.mask] if args.mask else [])):
            for path in said:
                if not Path(path).is_file():
                    raise ValueError("%s picture %s does not exist" % (what, path))
        if args.size:
            args.width, args.height = parse_size(args.size)
        elif args.init:
            with Image.open(args.init) as picture:
                args.width, args.height = picture.size
            if args.width % MULTIPLE or args.height % MULTIPLE:
                raise ValueError("the picture to start from is %dx%d: say --size with each side a multiple of %d"
                                 % (args.width, args.height, MULTIPLE))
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
        if args.init:
            args.init = str(Path(args.init).resolve())
        if args.mask:
            args.mask = str(Path(args.mask).resolve())
            with Image.open(args.mask) as picture:
                mask_size = picture.size
            if mask_size != (args.width, args.height):
                raise ValueError("the mask is %dx%d and the size asked for is %dx%d"
                                 % (mask_size[0], mask_size[1], args.width, args.height))
        args.ref = [str(Path(ref).resolve()) for ref in args.ref]
    except (ValueError, OSError) as error:
        print("refused: %s. Nothing was run." % error, file=sys.stderr)
        return 2
    try:
        prompt = (Path(args.prompt_file).read_text(encoding="utf-8") if args.prompt_file else args.prompt).strip()
    except OSError as error:
        print("refused: %s. Nothing was run." % error, file=sys.stderr)
        return 2
    if not prompt:
        print("refused: the prompt is empty. Nothing was run.", file=sys.stderr)
        return 2

    out = Path(args.out).resolve()
    names = [out] if args.count == 1 else [out.with_name("%s-%d%s" % (out.stem, at, out.suffix)) for at in range(1, args.count + 1)]
    for name in names:
        if name.exists():
            print("refused: %s already exists (nothing is overwritten; pick another name). Nothing was run." % name, file=sys.stderr)
            return 2
    sidecar = Path(args.sidecar_dir).resolve() if args.sidecar_dir else out.parent
    stem = sidecar / out.name
    log_path = Path(str(stem) + ".sdcli.log")
    out.parent.mkdir(parents=True, exist_ok=True)
    sidecar.mkdir(parents=True, exist_ok=True)
    temp = TEMP % os.getpid()
    command = build_command(args, files, prompt, temp + "-%03d.png")
    request = {
        "asked": time.strftime("%Y-%m-%d %H:%M:%S"), "out": [str(name) for name in names], "prompt": prompt,
        "size": [args.width, args.height], "seed": args.seed, "count": args.count, "steps": args.steps, "cfg": args.cfg,
        "sampling method": args.method, "scheduler": args.scheduler, "sigmas": args.sigmas, "negative": args.negative,
        "refs": args.ref, "init": args.init, "mask": args.mask, "strength": args.strength if args.init else None,
        "reserve": args.reserve, "vae tiling": args.vae_tiling, "offload to cpu": args.offload_to_cpu,
        "sd-cli": args.sd_cli, "model files": files, "command": command, "cwd": str(out.parent),
    }
    other = sdcli_running()
    if other is not None:
        print("refused: sd-cli %d is going already (whoever started it; the card is one). Nothing was run." % other,
              file=sys.stderr)
        return 3
    lock_path = Path(args.lock)
    lock_path.parent.mkdir(parents=True, exist_ok=True)
    with lock_path.open("w") as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except OSError:
            print("refused: another run is going (one at a time: the card is one). Nothing was run.", file=sys.stderr)
            return 3
        write_json(Path(str(stem) + ".request.json"), request)
        print("asking sd-cli for %dx%d, %d picture(s)%s%s ..."
              % (args.width, args.height, args.count, ", %d reference picture(s)" % len(args.ref) if args.ref else "",
                 ", from a picture" if args.init else ""), flush=True)
        if args.verbose:
            print(shlex.join(command), flush=True)
        started = time.time()
        error = None
        STOPPED["why"] = None
        old = {number: signal.signal(number, on_signal) for number in (signal.SIGTERM, signal.SIGINT)}
        try:
            with log_path.open("wb") as log:
                proc = subprocess.Popen(command, cwd=str(out.parent), stdout=log, stderr=subprocess.STDOUT,
                                        start_new_session=True)   # 自己一个进程组: 停它的时候连它起的一起
                RUNNING["proc"] = proc
                end(proc, signal.SIGTERM) if STOPPED["why"] else None   # 信号落在装上处理器和起进程之间
                try:
                    code = proc.wait(timeout=args.timeout)
                except subprocess.TimeoutExpired:
                    end(proc, signal.SIGKILL)
                    proc.wait()
                    code, error = None, "sd-cli did not end in %d s and was stopped" % args.timeout
                if STOPPED["why"]:
                    end(proc, signal.SIGKILL)   # sd-cli 起的别的还在的话
                    error = "%s: sd-cli was ended" % STOPPED["why"]
        except OSError as failure:
            code, error = None, "sd-cli could not be started (%s)" % failure
        finally:
            RUNNING["proc"] = None
            for number, handler in old.items():
                signal.signal(number, handler)
        seconds = round(time.time() - started, 1)
        came = sorted(glob.glob(str(out.parent / (temp + "-*.png"))))
        said = tail_of(log_path)
        meta = {"exit": code, "seconds": seconds, "size asked": [args.width, args.height], "pictures": [], "log": str(log_path)}
        sampling = sampling_seconds(log_path)
        if sampling is not None:
            meta["sampling seconds"] = sampling
        if error:
            meta["error"] = error
        if error or code != 0 or len(came) != len(names):
            for path in came:
                os.remove(path)
            meta["error"] = error or ("sd-cli exited with status %d" % code if code != 0
                                      else "sd-cli wrote %d picture(s), %d were asked for" % (len(came), len(names)))
            print("failed: %s after %.1f s. The log is in %s; its last lines:" % (meta["error"], seconds, log_path),
                  file=sys.stderr)
            for line in said:
                print("  " + line, file=sys.stderr)
            if "out of memory" in " ".join(said).lower() and not args.vae_tiling:
                print("note: the VAE decoded whole; in tiles (--vae-tiling, the default) it needs a third of the memory.",
                      file=sys.stderr)
            write_json(Path(str(stem) + ".meta.json"), meta)
            return 4 if STOPPED["why"] else 1   # 4: 被停掉的(同 anim_image.py 的看门狗那一档), 队列按"杀了"处理
        for path, name in zip(came, names):
            os.replace(path, name)
            width, height, mode, transparent = picture_facts(name)
            meta["pictures"].append({"file": str(name), "pixels": [width, height], "mode": mode,
                                     "transparent pixels": transparent, "bytes": name.stat().st_size})
            print("saved %s  %dx%d %s  %d bytes  %.1f s%s%s"
                  % (name, width, height, mode, name.stat().st_size, seconds, "  (sampling %g s)" % sampling if sampling is not None else "",
                     "  %d transparent px" % transparent if transparent else ""), flush=True)
            if (width, height) != (args.width, args.height):
                print("note: the picture is %dx%d, %dx%d was asked for." % (width, height, args.width, args.height))
            if "A" not in mode:
                print("note: the picture has no alpha channel. A transparent background is asked for in the prompt "
                      "(透明背景), or comes with a transparent picture to start from (--init).")
        write_json(Path(str(stem) + ".meta.json"), meta)
        return 0


def main(argv=None):
    parser = argparse.ArgumentParser(
        description="Pictures from the Qwen Image 2.1 Turbo on this machine through sd-cli, saved as files.")
    parser.add_argument("out",
                        help="where the picture goes (nothing already there is overwritten); with --count over 1: NAME-1.png, NAME-2.png, ...")
    source = parser.add_mutually_exclusive_group(required=True)
    source.add_argument("--prompt-file", help="a text file holding the prompt")
    source.add_argument("--prompt", help="the prompt itself")
    parser.add_argument("--size", help="宽x高, each side a multiple of %d (default %dx%d; with --init the picture started from)"
                        % (MULTIPLE, *DEFAULT_SIZE))
    parser.add_argument("--seed", type=int, default=7, help="the RNG seed; -1 leaves it to sd-cli (default 7)")
    parser.add_argument("--steps", type=int, default=8, help="--steps (default 8)")
    parser.add_argument("--cfg", type=float, default=1.0, help="--cfg-scale (default 1.0)")
    parser.add_argument("--method", default="euler", help="--sampling-method (default euler)")
    parser.add_argument("--scheduler", help="--scheduler; not sent unless given")
    parser.add_argument("--sigmas", default="qwen-image-2.1-turbo",
                        help="--sigmas: a preset's name or a list of numbers (default qwen-image-2.1-turbo); '' sends nothing")
    parser.add_argument("--negative", default="", help="the negative prompt (-n); not sent when empty")
    parser.add_argument("--count", type=int, default=1, help="-b: how many pictures in the one run (default 1)")
    parser.add_argument("--ref", action="append", default=[], help="a reference picture, -r (repeat for several)")
    parser.add_argument("--init", help="the picture to start from, -i")
    parser.add_argument("--strength", type=float, default=1.0, help="--strength with --init, from above 0 to 1 (default 1.0)")
    parser.add_argument("--mask", help="--mask: what is drawn again of the --init picture (the size asked for)")
    parser.add_argument("--cli", help="where sd-cli is (else SD_CLI, else sd-cli on the PATH)")
    parser.add_argument("--model-dir", help="the folder of the model's files (else QWEN_MODEL_DIR; one of the two has to be said unless every file is — no place is written in this file)")
    parser.add_argument("--diffusion", help="the diffusion model's file (else <model-dir>/%s)" % FILES["diffusion"])
    parser.add_argument("--vae", help="the VAE's file (else <model-dir>/%s)" % FILES["vae"])
    parser.add_argument("--llm", help="the text encoder's file (else <model-dir>/%s)" % FILES["llm"])
    parser.add_argument("--llm-vision", help="the vision projector's file (else <model-dir>/%s)" % FILES["llm_vision"])
    parser.add_argument("--reserve", type=float, default=1.2,
                        help="GiB of the card's memory left to other programs, --max-vram -N (default 1.2; 0 sends nothing)")
    parser.add_argument("--no-vae-tiling", dest="vae_tiling", action="store_false",
                        help="decode the VAE whole: more memory, a little faster")
    parser.add_argument("--offload-to-cpu", action="store_true", help="the weights sit in RAM and come onto the card as needed")
    parser.add_argument("--max-side", type=int, default=1600, help="no side of the asked size over this")
    parser.add_argument("--max-pixels", type=int, default=1600 * 1600, help="no more pixels in total than this")
    parser.add_argument("--timeout", type=int, default=TIMEOUT, help="seconds sd-cli may take (default %d)" % TIMEOUT)
    parser.add_argument("--lock", default="/tmp/qwen_image.lock", help="the file that keeps runs one at a time")
    parser.add_argument("--sidecar-dir", help="where the request / meta / log files go (default: next to the picture)")
    parser.add_argument("--verbose", action="store_true", help="print sd-cli's command line before it is run")
    args = parser.parse_args(argv)
    args.width = args.height = 0
    return run(args)


if __name__ == "__main__":
    sys.exit(main())
