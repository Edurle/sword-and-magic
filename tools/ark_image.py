#!/usr/bin/env python3
"""One picture from Volcengine Ark's image generation (Seedream), one call at a time, saved as a file.

    python3 tools/ark_image.py OUT.png --size 2560x1440 --background opaque --prompt-file prompt.txt
    python3 tools/ark_image.py OUT.png --size 1024x1024 --background transparent --prompt-file prompt.txt \
        --ref style.png --ref neighbour.png
    python3 tools/ark_image.py OUT.png --split-layers --ref scene.png --max-images 3 --prompt-file what_to_split.txt

The key is read from the environment variable ARK_API_KEY and goes straight into the request: it is never
printed and never written to a file (export it in the shell first).

One call = one picture. A lock file stops a second call from starting while one is running, and a ledger
(a JSON-lines file, one line per call) counts what was asked for so far: a call that would take the count
past --max is refused before anything is sent. --max-side / --max-pixels cap the size asked for (a size over
the cap is refused, not shrunk); the defaults are 2560 and 2560 x 1440, i.e. "nothing over 2K".
Ark's own limits apply as well: 1280x720 to 2880x2880 pixels in total (pixels, not each side: 2000x600 is
allowed there); a side over 2560 is said before pixels over the cap.

Reference pictures (--ref, at most 10) are sent as data URLs. One larger than 1280 px on its long side is
scaled down to 1280 for the trip only (the file on disk is not touched): PNG when it has transparent pixels,
JPEG otherwise.

Next to the picture (or in --sidecar-dir) three small files are kept: NAME.request.json (what was asked:
model, prompt, size, the reference pictures by path), NAME.response.json (what came back) and
NAME.meta.json (HTTP status, seconds, the picture's real size). --url points the call somewhere else
(the tests use a local server; the default is Ark).

Layer splitting (--split-layers, Seedream 5.5's 图层拆分) turns the one --ref picture into a base image and
layers. The picture goes whole (a PNG or a JPEG, nothing shrunk: the size is "auto", so the base image comes back
at its size) and is held to the same caps as a size asked for. The prompt may be left out (the model then splits
every main element by itself) or say what to split. --background is not taken here (Ark rejects it) and --size is
"auto" only. --max-images (2 to 100, 30 when not given) is the most pictures that may come back, base image
included; Ark sets aside that much of the per-minute quota for the call, so keep it small. It takes half a minute
to a minute. The base image goes to OUT.png and every layer (a PNG with an alpha channel, cut to its box) to
NAME_layer_<z_index>.png next to it (NAME = OUT without its extension). NAME.layers.json lists the layers in the
order they stack (z_index, lowest first) with their name, description and bounding_box.absolute
[left, top, right, bottom] in base-image pixels;
NAME.stacked.png is the layers pasted back on the base image at their boxes, which should look like the input
again (NAME.meta.json says how close it comes: "stacked vs input").
"""
import argparse
import base64
import fcntl
import io
import json
import os
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path

from PIL import Image, ImageChops, ImageStat

ARK_URL = "https://ark.cn-beijing.volces.com/api/v3/images/generations"
MODEL = "doubao-seedream-5-5-261028"
ARK_MIN_PIXELS = 1280 * 720
ARK_MAX_PIXELS = 2880 * 2880
MAX_REFS = 10
REF_LONG_SIDE = 1280
TIMEOUT = 600
SPLIT_SIZE = "auto"             # 图层拆分只认分辨率档位; auto = 底图按输入图的尺寸出(输入图在 2K 以内的时候)
SPLIT_MAX_IMAGES = 30           # 方舟自己的默认值
SPLIT_IMAGES = (2, 100)         # max_images 的范围, 含底图
STACK_OVER = 24                 # 叠回去和输入图比: 有一个通道的值差过这么多, 这个像素就算"不一样"


def parse_size(text):
    """'2560x1440' -> (2560, 1440); anything else raises ValueError with a sentence saying what is wrong."""
    parts = str(text).lower().split("x")
    if len(parts) != 2 or not all(p.isdigit() for p in parts):
        raise ValueError("size is written 宽x高 with whole pixels, for example 2560x1440: '%s'" % text)
    return int(parts[0]), int(parts[1])


def check_size(width, height, max_side, max_pixels):
    """Raises ValueError unless the size is inside Ark's limits and the cap. Returns nothing."""
    if width < 16 or height < 16:
        raise ValueError("each side is at least 16 px: %dx%d" % (width, height))
    if width * height < ARK_MIN_PIXELS:
        raise ValueError("at least 1280x720 pixels in total (%d): %dx%d is %d" % (ARK_MIN_PIXELS, width, height, width * height))
    if width * height > ARK_MAX_PIXELS:
        raise ValueError("at most 2880x2880 pixels in total (%d): %dx%d is %d" % (ARK_MAX_PIXELS, width, height, width * height))
    if max(width, height) > max_side:
        raise ValueError("no side over %d px: %dx%d" % (max_side, width, height))
    if width * height > max_pixels:
        raise ValueError("at most %d pixels in total (%s): %dx%d is %d"
                         % (max_pixels, "2560x1440, 2K" if max_pixels == 2560 * 1440 else "the cap", width, height, width * height))


def ledger_count(path):
    """How many calls the ledger holds: one line per call is written before it is made (the one with "asked")."""
    path = Path(path)
    if not path.exists():
        return 0
    count = 0
    for line in path.read_text(encoding="utf-8").splitlines():
        try:
            count += 1 if "asked" in json.loads(line) else 0
        except ValueError:
            count += 1   # a line that cannot be read still stands for a call
    return count


def ledger_add(path, record):
    """Appends one record as a line."""
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("a", encoding="utf-8") as handle:
        handle.write(json.dumps(record, ensure_ascii=False) + "\n")


def ref_data_url(path):
    """The picture as a data URL for the request, shrunk to REF_LONG_SIDE on its long side when it is bigger."""
    image = Image.open(path)
    image.load()
    has_alpha = image.mode in ("RGBA", "LA") or (image.mode == "P" and "transparency" in image.info)
    if has_alpha:
        image = image.convert("RGBA")
        alpha = image.getchannel("A")
        transparent = sum(alpha.histogram()[:16])
        has_alpha = transparent > 0
    long_side = max(image.size)
    if long_side > REF_LONG_SIDE:
        k = REF_LONG_SIDE / long_side
        image = image.resize((max(1, round(image.width * k)), max(1, round(image.height * k))), Image.LANCZOS)
    buffer = io.BytesIO()
    if has_alpha:
        image.save(buffer, format="PNG")
        mime = "image/png"
    else:
        image.convert("RGB").save(buffer, format="JPEG", quality=92)
        mime = "image/jpeg"
    return "data:%s;base64,%s" % (mime, base64.b64encode(buffer.getvalue()).decode("ascii")), image.size, mime


def file_data_url(path):
    """The picture as it is on disk, as a data URL: a PNG or a JPEG only (what layer splitting takes), nothing shrunk."""
    image = Image.open(path)
    fmt = (image.format or "").upper()
    if fmt not in ("PNG", "JPEG"):
        raise ValueError("%s is a %s picture: layer splitting takes a PNG or a JPEG" % (path, fmt or "plain"))
    return "data:image/%s;base64,%s" % (fmt.lower(), base64.b64encode(Path(path).read_bytes()).decode("ascii"))


def build_body(args, prompt, refs):
    """The request body. refs = [(data URL, size, mime)] in the order given."""
    body = {
        "model": args.model,
        "prompt": prompt,
        "size": "%dx%d" % (args.width, args.height),
        "output_format": "png",
        "response_format": "url",
        "watermark": False,
        "background": args.background,
    }
    if refs:
        body["image"] = [r[0] for r in refs]
    return body


def build_split_body(args, prompt, image_url):
    """The request body of layer splitting: the one picture to split, the base image at its size, no background."""
    body = {
        "model": args.model,
        "image": image_url,
        "layer_decomposition": True,
        "layer_decomposition_options": {"max_images": args.max_images if args.max_images is not None else SPLIT_MAX_IMAGES},
        "size": SPLIT_SIZE,
        "output_format": "png",
        "response_format": "url",
        "watermark": False,
    }
    if prompt:
        body["prompt"] = prompt
    return body


def describe_body(body, ref_paths):
    """The body as it is kept on disk: the reference pictures by path and size instead of their data."""
    kept = {k: v for k, v in body.items() if k != "image"}
    if isinstance(body.get("image"), str):          # layer splitting: the one picture that is split
        kept["image"] = {"file": str(ref_paths[0])}
    elif "image" in body:
        kept["image"] = [{"file": str(p)} for p in ref_paths]
    return kept


def post(url, body, key, timeout):
    """Returns (HTTP status, response bytes, seconds). An answer that is not 2xx comes back as its status and body."""
    data = json.dumps(body, ensure_ascii=False).encode("utf-8")
    request = urllib.request.Request(url, data=data, method="POST", headers={
        "Content-Type": "application/json",
        "Authorization": "Bearer " + key,
    })
    started = time.time()
    try:
        with urllib.request.urlopen(request, timeout=timeout) as answer:
            return answer.status, answer.read(), time.time() - started
    except urllib.error.HTTPError as error:
        return error.code, error.read(), time.time() - started


def fetch(url, tries=3):
    """Downloads the picture (the link Ark gives does not need the key; it is sent nowhere but to Ark's own host)."""
    last = None
    for attempt in range(tries):
        try:
            with urllib.request.urlopen(urllib.request.Request(url), timeout=TIMEOUT) as answer:
                return answer.read()
        except OSError as error:   # a dropped connection is worth another try
            last = error
            time.sleep(2.0 * (attempt + 1))
    raise RuntimeError("could not download the picture: %s" % last)


def picture_facts(data):
    """(width, height, mode, transparent pixels) of an image file's bytes."""
    image = Image.open(io.BytesIO(data))
    image.load()
    transparent = 0
    if image.mode == "RGBA":
        histogram = image.getchannel("A").histogram()
        transparent = sum(histogram[:16])
    return image.width, image.height, image.mode, transparent


def picture_bytes(item):
    """The picture one item of the answer holds: from b64_json, else downloaded from its url; None when it has neither."""
    if item.get("b64_json"):
        return base64.b64decode(item["b64_json"])
    if item.get("url"):
        return fetch(item["url"])
    return None


def stack_layers(base, pieces):
    """The layers pasted back on the base image: each one scaled to its box and put at the box's corner, in the order given.
    pieces = [(layer record of NAME.layers.json, RGBA picture)]."""
    stacked = base.convert("RGBA")
    for layer, piece in pieces:
        box = layer["absolute"]
        if not (isinstance(box, list) and len(box) == 4 and box[2] > box[0] and box[3] > box[1]):
            continue
        if piece.size != (box[2] - box[0], box[3] - box[1]):
            piece = piece.resize((box[2] - box[0], box[3] - box[1]), Image.LANCZOS)
        sheet = Image.new("RGBA", stacked.size, (0, 0, 0, 0))
        sheet.paste(piece, (box[0], box[1]))
        stacked = Image.alpha_composite(stacked, sheet)
    return stacked


def difference(first, second):
    """How much two pictures differ: (mean difference over the three channels, 0 to 255; share of the pixels that differ
    by more than STACK_OVER in a channel, 0 to 1). The first one is brought to the second one's size first."""
    if first.size != second.size:
        first = first.resize(second.size, Image.BILINEAR)
    gap = ImageChops.difference(first.convert("RGB"), second.convert("RGB"))
    over = [band.point(lambda value: 255 if value > STACK_OVER else 0) for band in gap.split()]
    marked = ImageChops.lighter(ImageChops.lighter(over[0], over[1]), over[2])
    return sum(ImageStat.Stat(gap).mean) / 3.0, marked.histogram()[255] / float(second.width * second.height)


def save_layers(out, items, source, meta):
    """Layer splitting's answer once the base image is saved: every layer written next to it, the list of them, the
    picture with them pasted back on the base image and how close that comes to the input picture. Returns the exit code."""
    records, pieces, code = [], [], 0
    for place, item in enumerate(items[1:], start=1):
        z_index = item.get("z_index", place)
        try:
            picture = picture_bytes(item)
        except RuntimeError as error:
            meta.setdefault("errors", []).append(str(error))
            picture = None
        if picture is None:
            meta.setdefault("errors", []).append("layer %s of the answer holds neither a usable url nor b64_json" % z_index)
            print("failed: %s" % meta["errors"][-1], file=sys.stderr)
            code = 1
            continue
        path = out.with_name("%s_layer_%s.png" % (out.stem, z_index))
        path.write_bytes(picture)
        width, height, mode, transparent = picture_facts(picture)
        box = item.get("bounding_box") or {}
        records.append({"z_index": z_index, "file": path.name, "name": item.get("name"), "description": item.get("description"),
                        "absolute": box.get("absolute"), "normalized": box.get("normalized"), "pixels": [width, height],
                        "mode": mode, "transparent pixels": transparent, "bytes": len(picture), "reported": item.get("size")})
        pieces.append(Image.open(io.BytesIO(picture)).convert("RGBA"))
        print("layer %s: saved %s  %dx%d %s  at %s  %s"
              % (z_index, path, width, height, mode, box.get("absolute"), json.dumps(item.get("name"), ensure_ascii=False)))
    order = sorted(range(len(records)), key=lambda i: records[i]["z_index"] if isinstance(records[i]["z_index"], int) else 1 << 30)
    records, pieces = [records[i] for i in order], [pieces[i] for i in order]
    stacked = stack_layers(Image.open(out), list(zip(records, pieces)))
    stacked_path = out.with_name(out.stem + ".stacked.png")
    stacked.save(stacked_path)
    manifest = {"base": {"file": out.name, "pixels": list(Image.open(out).size)},
                "input": {"file": str(source), "pixels": list(Image.open(source).size)},
                "layers": records, "stacked": stacked_path.name}
    out.with_name(out.stem + ".layers.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=1), encoding="utf-8")
    meta["layers"] = len(records)
    meta["stacked vs input"] = dict(zip(("mean difference", "pixels over %d" % STACK_OVER), difference(Image.open(source), stacked)))
    print("stacked: %s  (against the input picture: mean difference %.1f, %.1f%% of the pixels differ by more than %d)"
          % (stacked_path, meta["stacked vs input"]["mean difference"], 100 * meta["stacked vs input"]["pixels over %d" % STACK_OVER], STACK_OVER))
    return code


def run(args):
    """Does the whole call. Returns the exit code; everything it has to say goes through print."""
    key = os.environ.get("ARK_API_KEY", "")
    if not key:
        print("ARK_API_KEY is not set in the environment (export it in the shell); nothing was asked for.", file=sys.stderr)
        return 2
    split = bool(args.split_layers)
    if not split:
        args.background = args.background or "opaque"
    try:
        if split and args.background is not None:
            raise ValueError("--background is not taken with --split-layers (Ark rejects it there)")
        if not split and args.max_images is not None:
            raise ValueError("--max-images goes with --split-layers")
        if args.max_images is not None and not SPLIT_IMAGES[0] <= args.max_images <= SPLIT_IMAGES[1]:
            raise ValueError("--max-images is %d to %d, the base image included" % SPLIT_IMAGES)
        if split and (args.size or SPLIT_SIZE) != SPLIT_SIZE:
            raise ValueError("the size with --split-layers is %s only (the base image comes back at the input picture's size)" % SPLIT_SIZE)
        if not split:
            if args.size is None:
                raise ValueError("--size is needed: 宽x高, for example 2560x1440")
            args.width, args.height = parse_size(args.size)
            check_size(args.width, args.height, args.max_side, args.max_pixels)
    except ValueError as error:
        print("refused: %s. Nothing was asked for." % error, file=sys.stderr)
        return 2
    if args.background is not None and args.background not in ("opaque", "transparent"):
        print("refused: --background is opaque or transparent. Nothing was asked for.", file=sys.stderr)
        return 2
    if split and len(args.ref) != 1:
        print("refused: --split-layers takes exactly one picture to split (--ref, once). Nothing was asked for.", file=sys.stderr)
        return 2
    if len(args.ref) > MAX_REFS:
        print("refused: at most %d reference pictures. Nothing was asked for." % MAX_REFS, file=sys.stderr)
        return 2
    out = Path(args.out)
    if out.exists():
        print("refused: %s already exists (nothing is overwritten; pick another name)." % out, file=sys.stderr)
        return 2
    for ref in args.ref:
        if not Path(ref).is_file():
            print("refused: reference picture %s does not exist. Nothing was asked for." % ref, file=sys.stderr)
            return 2
    image_url = None
    if split:
        try:
            with Image.open(args.ref[0]) as picture:
                args.width, args.height = picture.size
            check_size(args.width, args.height, args.max_side, args.max_pixels)
            image_url = file_data_url(args.ref[0])
        except (ValueError, OSError) as error:   # OSError: 那个文件不是一张图(PIL 认不出来)
            print("refused: %s. Nothing was asked for." % error, file=sys.stderr)
            return 2
    try:
        prompt = (Path(args.prompt_file).read_text(encoding="utf-8") if args.prompt_file else (args.prompt or "")).strip()
    except OSError as error:
        print("refused: %s. Nothing was asked for." % error, file=sys.stderr)
        return 2
    if not prompt and not split:
        print("refused: the prompt is empty. Nothing was asked for.", file=sys.stderr)
        return 2

    ledger = Path(args.ledger)
    lock_path = ledger.with_suffix(".lock")
    lock_path.parent.mkdir(parents=True, exist_ok=True)
    with lock_path.open("w") as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except OSError:
            print("refused: another call is running (one picture at a time). Nothing was asked for.", file=sys.stderr)
            return 3
        count = ledger_count(ledger)
        if count >= args.max:
            print("refused: the ledger already holds %d calls and the limit is %d. Nothing was asked for." % (count, args.max),
                  file=sys.stderr)
            return 4
        # written before the call: a call cut off half-way may still have made a picture, and that counts
        asked = {"asked": time.strftime("%Y-%m-%d %H:%M:%S"), "out": str(out), "size": [args.width, args.height],
                 "background": "layers" if split else args.background, "refs": [str(r) for r in args.ref], "model": args.model}
        if split:
            asked["split"] = {"max_images": args.max_images if args.max_images is not None else SPLIT_MAX_IMAGES}
        ledger_add(ledger, asked)

        refs = []
        if not split:
            for ref in args.ref:
                refs.append(ref_data_url(ref))
        body = build_split_body(args, prompt, image_url) if split else build_body(args, prompt, refs)
        sidecar = Path(args.sidecar_dir) if args.sidecar_dir else out.parent
        sidecar.mkdir(parents=True, exist_ok=True)
        stem = sidecar / out.name
        Path(str(stem) + ".request.json").write_text(
            json.dumps(describe_body(body, args.ref), ensure_ascii=False, indent=1), encoding="utf-8")
        if split:
            print("asking %s to split %s (%dx%d) into at most %d pictures%s ..."
                  % (args.model, args.ref[0], args.width, args.height, asked["split"]["max_images"], ", with a prompt" if prompt else ""),
                  flush=True)
        else:
            print("asking %s for %dx%d (%s)%s ..." % (args.model, args.width, args.height, args.background,
                                                     ", %d reference picture(s)" % len(refs) if refs else ""), flush=True)
        try:
            status, raw, seconds = post(args.url, body, key, TIMEOUT)
        except OSError as error:
            print("failed: no answer (%s). The ledger keeps this call." % error, file=sys.stderr)
            return 1
        Path(str(stem) + ".response.json").write_bytes(raw)
        answer = {}
        try:
            answer = json.loads(raw.decode("utf-8"))
        except ValueError:
            pass
        meta = {"http": status, "seconds": round(seconds, 1), "size asked": [args.width, args.height], "model": args.model,
                "answered": time.strftime("%Y-%m-%d %H:%M:%S")}
        code = 0
        items = answer.get("data") if isinstance(answer, dict) else None
        if status != 200 or not isinstance(items, list) or not items or not isinstance(items[0], dict):
            meta["error"] = answer.get("error") if isinstance(answer, dict) else raw[:300].decode("utf-8", "replace")
            print("failed: HTTP %d in %.1f s: %s" % (status, seconds, json.dumps(meta["error"], ensure_ascii=False)), file=sys.stderr)
            code = 1
        else:
            first = items[0]
            picture = None
            try:
                picture = picture_bytes(first)   # 链接取不下来 / b64 是坏的: 这一回已经花了钱, 照下面记进 meta 和台账, 不带着 traceback 退
            except (RuntimeError, OSError, ValueError) as error:
                meta["error"] = "the picture could not be got from the answer: %s" % error
                print("failed: %s The answer%s is kept in %s" % (meta["error"], " (with the picture's link)" if first.get("url") else "",
                                                                 str(stem) + ".response.json"), file=sys.stderr)
                code = 1
            if picture is None and code == 0:
                meta["error"] = "the answer holds neither url nor b64_json"
                print("failed: %s" % meta["error"], file=sys.stderr)
                code = 1
            if picture is not None:
                out.parent.mkdir(parents=True, exist_ok=True)
                temporary = out.with_name(out.name + ".part")
                temporary.write_bytes(picture)
                os.replace(temporary, out)
                width, height, mode, transparent = picture_facts(picture)
                meta.update({"file": str(out), "pixels": [width, height], "mode": mode, "transparent pixels": transparent,
                             "bytes": len(picture), "reported": first.get("size"),
                             "usage": answer.get("usage"), "pictures in the answer": len(items)})
                print("saved %s  %dx%d %s  %d bytes  HTTP %d in %.1f s%s"
                      % (out, width, height, mode, len(picture), status, seconds,
                         "  (%d fully transparent px)" % transparent if transparent else ""))
                if (width, height) != (args.width, args.height):
                    print("note: the picture is %dx%d, %dx%d was asked for." % (width, height, args.width, args.height))
                if max(width, height) > args.max_side or width * height > args.max_pixels:
                    print("note: the picture is over the cap (%d px a side, %d pixels)." % (args.max_side, args.max_pixels))
                if split:
                    code = save_layers(out, items, args.ref[0], meta)
                elif len(items) > 1:
                    print("note: the answer holds %d pictures; only the first one was kept." % len(items))
        ledger_add(ledger, dict(meta, out=str(out)))
        Path(str(stem) + ".meta.json").write_text(json.dumps(meta, ensure_ascii=False, indent=1), encoding="utf-8")
        return code


def main(argv=None):
    parser = argparse.ArgumentParser(description="One picture from Ark's image generation, one call, saved as a file.")
    parser.add_argument("out", help="where the picture goes (nothing already there is overwritten)")
    parser.add_argument("--size", help="宽x高, for example 2560x1440 (not with --split-layers: it is auto there)")
    parser.add_argument("--background", default=None, choices=["opaque", "transparent"],
                        help="transparent or not (opaque when not given; not taken with --split-layers)")
    source = parser.add_mutually_exclusive_group()
    source.add_argument("--prompt-file", help="a text file holding the prompt")
    source.add_argument("--prompt", help="the prompt itself")
    parser.add_argument("--ref", action="append", default=[], help="a reference picture (repeat for several; with --split-layers: the one picture to split)")
    parser.add_argument("--split-layers", action="store_true",
                        help="layer splitting: the one --ref picture comes back as a base image and layers with alpha (see the top of this file)")
    parser.add_argument("--max-images", type=int,
                        help="with --split-layers: the most pictures in the answer, the base image included (%d to %d; %d when not given)"
                             % (SPLIT_IMAGES + (SPLIT_MAX_IMAGES,)))
    parser.add_argument("--model", default=MODEL)
    parser.add_argument("--url", default=ARK_URL, help="where the call goes (the tests point it at a local server)")
    parser.add_argument("--ledger", default="/tmp/ark_image_ledger.jsonl", help="the count of calls so far (JSON lines)")
    parser.add_argument("--max", type=int, default=29, help="the call that would take the ledger past this is refused")
    parser.add_argument("--max-side", type=int, default=2560, help="no side of the asked size over this")
    parser.add_argument("--max-pixels", type=int, default=2560 * 1440, help="no more pixels in total than this")
    parser.add_argument("--sidecar-dir", help="where the request / response / meta files go (default: next to the picture)")
    args = parser.parse_args(argv)
    args.width = args.height = 0
    return run(args)


if __name__ == "__main__":
    sys.exit(main())
