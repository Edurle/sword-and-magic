#!/usr/bin/env python3
"""Several pictures from tools/anim_image.py one after another — a batch of one subtask of 任务115 — each behind the
same safety line and watchdog, with the queue's own rules between them.

    python3 tools/anim_queue.py BATCH.json
    python3 tools/anim_queue.py BATCH.json --only monster_a.png scene.png          (just these, in this order)
    python3 tools/anim_queue.py BATCH.json --dry-run                               (what each would be asked)
    python3 tools/anim_queue.py BATCH.json --set cli=/path/to/sd-cli --set wait=0  (an option for every picture)

BATCH.json holds a "defaults" block that every picture starts from and the pictures, each a few of anim_image.py's
options by name (the flags without their --):

    {
      "defaults": {"size": "1024x1024", "steps": 28, "seed": 7},
      "pictures": [
        {"out": "monster_a.png", "prompt": "no humans, slime, full body, simple background, white background, masterpiece, high score, great score, absurdres"},
        {"out": "scene.png", "prompt": "...", "size": "1280x720", "hires": 2, "init": "base/scene_small.png", "strength": 0.55, "seed": 21},
        {"out": "probe.png", "prompt": "...", "extra": ["--offload-to-cpu"]}
      ]
    }

true / false stands for a flag ("circular": true), a list for --extra. Paths (out, init, prompt_file, ...) are taken
relative to the batch file's folder. A batch may also be just the list. --set name=value overrides an option for
every picture; --only picks pictures by the name of their out.

The queue's rules (任务115-参考A §5, 8 ~ 10). One picture at a time. A picture already at its OUT is skipped, so a
batch that stopped is run again as it is and goes on where it stopped. Before the next picture the queue waits for
the card to go back under the next picture's line (--settle seconds, 60 at most) — anim_image.py checks the whole
line again itself. What each exit of anim_image.py means here: 0 — on to the next. 4 (killed by the watchdog) —
wait --retry-wait seconds (30) for the card to settle and ask for it once more; killed twice running and the queue
stops. 3 (the safety line not met, or another run going) — stop and say so: the lines are not loosened to get on.
1 (sd-cli failed) — stop, unless --keep-going is given. 2 (refused: something is wrong with that picture's own
options) — stop. A queue that stops leaves what it made, no half picture among it; BATCH.result.json next to the
batch says of every picture how it went. Exit codes: 0 every picture of the batch is at its OUT (or --dry-run),
1 some are not (why is printed), 2 the batch file or an option is wrong. The tests are in anim_queue_test.py.
"""
import argparse
import importlib.util
import json
import os
import shlex
import sys
import time
from pathlib import Path

HERE = os.path.dirname(os.path.abspath(__file__))
RETRY_WAIT = 30      # 被看门狗杀掉的那一张: 等这么多秒再排一次
SETTLE = 60          # 一张出完, 等整卡回到线下最多这么多秒
PERIOD = 0.5         # 等的时候多久看一次
PATHS = ("init", "prompt_file", "sidecar_dir", "cli", "model", "lock", "stat")   # 相对批文件的文件夹


def load_tool(path):
    """tools/anim_image.py as a module: the queue asks its main() for one picture at a time."""
    spec = importlib.util.spec_from_file_location("anim_image", path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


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


def read_batch(path):
    """The batch file: a list of pictures, or an object with "defaults" and "pictures". Raises ValueError."""
    try:
        data = json.loads(Path(path).read_text(encoding="utf-8"))
    except OSError as error:
        raise ValueError(str(error))
    except json.JSONDecodeError as error:
        raise ValueError("%s is not JSON: %s" % (path, error))
    if isinstance(data, list):
        return {"defaults": {}, "pictures": data}
    if isinstance(data, dict) and isinstance(data.get("pictures"), list) and isinstance(data.get("defaults", {}), dict):
        return {"defaults": data.get("defaults", {}), "pictures": data["pictures"]}
    raise ValueError('%s is a list of pictures, or an object holding "defaults" and "pictures"' % path)


def option_table(parser):
    """{name: (the option, its argparse action)} of every option anim_image.py takes."""
    return {action.dest: (action.option_strings[0], action) for action in parser._actions if action.option_strings}


def to_argv(picture, table, base):
    """One picture of the batch → anim_image.py's arguments (a value that starts with - is passed as --option=value,
    the way argparse takes it). Raises ValueError on a name it does not know."""
    if "out" not in picture:
        raise ValueError("a picture has no out (where it goes)")
    argv = []
    for key in ["out"] + sorted(key for key in picture if key != "out"):
        if key != "out" and key not in table:
            raise ValueError("%r is not an option of anim_image.py (the flags without --: size, seed, init, ...)" % key)
        value = picture[key]
        if key == "out":
            argv.append(value if os.path.isabs(str(value)) else str((base / str(value)).resolve()))
        elif isinstance(value, (list, tuple)):
            for item in value:
                argv += ([table[key][0] + "=" + str(item)] if str(item).startswith("-") else [table[key][0], str(item)])
        elif isinstance(value, bool):
            option, action = table[key]
            if (not value) if isinstance(action, argparse._StoreFalseAction) else value:
                argv.append(option)
        elif value is None:
            continue
        else:
            if key in PATHS and not os.path.isabs(str(value)):
                value = str((base / str(value)).resolve())
            argv += [table[key][0], str(value)]
    return argv


def plan(tool, argv):
    """What anim_image.py would do with these arguments: (the paths the picture(s) go to, the line of the safety line
    it goes by, where its usage.json will be), or None when it refuses them (it says why itself)."""
    parser = tool.make_parser()
    args = parser.parse_args(argv)
    args.width = args.height = 0
    try:
        names, big = tool.prepare(args, allow_existing=True)[1:]
    except (ValueError, OSError):
        return None
    line = args.line_small_mb if not big else min(args.line_big_mb, tool.big_line(args.width, args.height, args.hires))
    out = Path(args.out).resolve()
    usage = Path(args.sidecar_dir).resolve() if args.sidecar_dir else out.parent
    return names, line, Path(str(usage / out.name) + ".usage.json")


def ask(tool, argv):
    """One picture through anim_image.py, in this process. Returns its exit code."""
    try:
        return tool.main(argv)
    except SystemExit as end:              # argparse refused the arguments and said why
        return end.code if isinstance(end.code, int) else 2


def settle(tool, line, seconds):
    """After a picture: wait for the card to go back under the next one's line, `seconds` at most."""
    end = time.time() + seconds
    while time.time() < end:
        used = tool.gpu()
        if used is None or used < line:
            return
        time.sleep(PERIOD)


def run(argv=None):
    parser = argparse.ArgumentParser(description="Several pictures from anim_image.py one after another (任务115).")
    parser.add_argument("batch", help="the batch file (JSON)")
    parser.add_argument("--only", action="append", default=[], metavar="NAME",
                        help="just the pictures whose out is this name (repeat for several)")
    parser.add_argument("--set", action="append", default=[], dest="sets", metavar="NAME=VALUE",
                        help="an option of anim_image.py for every picture, over what the batch says (repeat)")
    parser.add_argument("--retry-wait", type=int, default=RETRY_WAIT,
                        help="seconds before a picture the watchdog killed is asked for once more (default %d)" % RETRY_WAIT)
    parser.add_argument("--settle", type=int, default=SETTLE,
                        help="how long to wait for the card to settle after a picture, at most (default %d)" % SETTLE)
    parser.add_argument("--keep-going", action="store_true",
                        help="go on to the next picture when sd-cli fails on one (default: stop)")
    parser.add_argument("--dry-run", action="store_true", help="say what each picture would be asked; nothing is run")
    parser.add_argument("--image-tool", default=os.path.join(HERE, "anim_image.py"), help=argparse.SUPPRESS)
    args = parser.parse_args(argv)
    try:
        batch = read_batch(args.batch)
        base = Path(args.batch).resolve().parent
        overrides = {}
        for item in args.sets:
            name, _, value = item.partition("=")
            if "=" not in item or not value:
                raise ValueError('--set is NAME=VALUE, for example --set cli=/path/to/sd-cli: "%s"' % item)
            overrides[name] = value.split() if name == "extra" else read_value(value)
        for raw in batch["pictures"]:
            if not isinstance(raw, dict) or "out" not in raw:
                raise ValueError("every picture of the batch is an object with at least an out")
    except ValueError as error:
        print("refused: %s. Nothing was run." % error, file=sys.stderr)
        return 2
    tool = load_tool(args.image_tool)
    table = option_table(tool.make_parser())
    unknown = sorted(set(overrides) - set(table) - {"out"})
    if unknown:
        print("refused: --set %s: not an option of anim_image.py. Nothing was run." % unknown[0], file=sys.stderr)
        return 2
    pictures = []
    for raw in batch["pictures"]:
        picture = dict(batch["defaults"])
        picture.update(raw)
        picture.update(overrides)
        if not args.only or Path(str(picture["out"])).name in args.only:
            pictures.append(picture)
    if args.only and not pictures:
        print("refused: no picture of the batch is called %s. Nothing was run." % ", ".join(args.only), file=sys.stderr)
        return 2

    # 批里的每一张先过一遍: 有一张的选项写坏了, 整批都不跑
    plans = []
    for picture in pictures:
        name = Path(str(picture["out"])).name
        try:
            argv = to_argv(picture, table, base)
            what = plan(tool, argv)
        except ValueError as error:
            print("refused: %s (picture %s). Nothing was run." % (error, name), file=sys.stderr)
            return 2
        except SystemExit:                  # anim_image.py's own argparse said what is wrong
            return 2
        if what is None:
            print("refused: anim_image.py will not take the options of %s (said above). Nothing was run." % name, file=sys.stderr)
            return 2
        plans.append((name, argv, what))

    results, stopped, ran, made = [], None, False, 0
    for name, argv, what in plans:
        names, line, usage_path = what
        if all(Path(path).exists() for path in names):
            print("there already, skipped: %s" % name, flush=True)
            results.append({"out": name, "exit": 0, "skipped": True})
            continue
        if args.dry_run:
            print("would ask %s: %s" % (name, " ".join(shlex.quote(part) for part in argv[1:])), flush=True)
            continue
        if ran:
            settle(tool, line, args.settle)
        ran = True
        tries = 0
        while True:
            tries += 1
            print("=== %s, try %d ===" % (name, tries), flush=True)
            code = ask(tool, argv)
            try:
                usage = json.loads(usage_path.read_text(encoding="utf-8"))["summary"]
            except (OSError, ValueError, KeyError):
                usage = {}
            if code != 4 or tries >= 2 or tool.STOPPED:
                break
            print("killed by the watchdog (%s): %d s, then once more" % (usage.get("stopped"), args.retry_wait), flush=True)
            time.sleep(args.retry_wait)
            settle(tool, line, args.settle)
        why = usage.get("stopped") if code == 4 else usage.get("error")
        results.append({"out": name, "exit": code, "tries": tries, "seconds": usage.get("seconds"),
                        "killed": why if code == 4 else None})
        if code == 0:
            made += 1
            continue
        if tool.STOPPED:
            stopped = "stopped (SIGTERM / SIGINT) while %s was drawn" % name
        elif code == 4:
            stopped = "killed by the watchdog twice running at %s: %s" % (name, why)
        elif code == 3:
            stopped = "the safety line was not met before %s, or another run is going (said above)" % name
        elif code == 2:
            stopped = "%s refused: something is wrong with its options (said above)" % name
        elif not args.keep_going:
            stopped = "sd-cli failed on %s (said above; --keep-going goes on to the next)" % name
        else:
            print("sd-cli failed on %s: going on (--keep-going)" % name, flush=True)
            continue
        break

    result_path = Path(args.batch).with_suffix(".result.json")
    missing = 0
    if not args.dry_run:
        for picture in pictures:
            what = plan(tool, to_argv(picture, table, base))
            if what is None or not all(Path(path).exists() for path in what[0]):
                missing += 1
    record = {"batch": str(Path(args.batch).resolve()), "asked": time.strftime("%Y-%m-%d %H:%M:%S"), "pictures": results,
              "stopped": stopped, "made": made, "skipped": sum(1 for r in results if r.get("skipped")),
              "not there": 0 if args.dry_run else missing}
    if not args.dry_run:
        result_path.write_text(json.dumps(record, ensure_ascii=False, indent=1), encoding="utf-8")
    print("=== %d made, %d skipped, %d not there%s ===" % (record["made"], record["skipped"], record["not there"],
                                                            "" if stopped is None else " — stopped: " + stopped), flush=True)
    return 0 if args.dry_run or (stopped is None and missing == 0) else 1


if __name__ == "__main__":
    sys.exit(run())
