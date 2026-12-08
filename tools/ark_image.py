#!/usr/bin/env python3
"""One picture from Volcengine Ark's image generation (Seedream), one call at a time, saved as a file.

    python3 tools/ark_image.py OUT.png --size 2560x1440 --background opaque --prompt-file prompt.txt
    python3 tools/ark_image.py OUT.png --size 1024x1024 --background transparent --prompt-file prompt.txt \
        --ref style.png --ref neighbour.png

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

from PIL import Image

ARK_URL = "https://ark.cn-beijing.volces.com/api/v3/images/generations"
MODEL = "doubao-seedream-5-5-261028"
ARK_MIN_PIXELS = 1280 * 720
ARK_MAX_PIXELS = 2880 * 2880
MAX_REFS = 10
REF_LONG_SIDE = 1280
TIMEOUT = 600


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


def describe_body(body, ref_paths):
    """The body as it is kept on disk: the reference pictures by path and size instead of their data."""
    kept = {k: v for k, v in body.items() if k != "image"}
    if "image" in body:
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


def run(args):
    """Does the whole call. Returns the exit code; everything it has to say goes through print."""
    key = os.environ.get("ARK_API_KEY", "")
    if not key:
        print("ARK_API_KEY is not set in the environment (export it in the shell); nothing was asked for.", file=sys.stderr)
        return 2
    try:
        args.width, args.height = parse_size(args.size)
        check_size(args.width, args.height, args.max_side, args.max_pixels)
    except ValueError as error:
        print("refused: %s. Nothing was asked for." % error, file=sys.stderr)
        return 2
    if args.background not in ("opaque", "transparent"):
        print("refused: --background is opaque or transparent. Nothing was asked for.", file=sys.stderr)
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
    prompt = (Path(args.prompt_file).read_text(encoding="utf-8") if args.prompt_file else args.prompt).strip()
    if not prompt:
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
        ledger_add(ledger, {"asked": time.strftime("%Y-%m-%d %H:%M:%S"), "out": str(out), "size": [args.width, args.height],
                            "background": args.background, "refs": [str(r) for r in args.ref], "model": args.model})

        refs = []
        for ref in args.ref:
            refs.append(ref_data_url(ref))
        body = build_body(args, prompt, refs)
        sidecar = Path(args.sidecar_dir) if args.sidecar_dir else out.parent
        sidecar.mkdir(parents=True, exist_ok=True)
        stem = sidecar / out.name
        Path(str(stem) + ".request.json").write_text(
            json.dumps(describe_body(body, args.ref), ensure_ascii=False, indent=1), encoding="utf-8")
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
            if first.get("b64_json"):
                picture = base64.b64decode(first["b64_json"])
            elif first.get("url"):
                picture = fetch(first["url"])
            else:
                meta["error"] = "the answer holds neither url nor b64_json"
                print("failed: %s" % meta["error"], file=sys.stderr)
                return 1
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
            if len(items) > 1:
                print("note: the answer holds %d pictures; only the first one was kept." % len(items))
        ledger_add(ledger, dict(meta, out=str(out)))
        Path(str(stem) + ".meta.json").write_text(json.dumps(meta, ensure_ascii=False, indent=1), encoding="utf-8")
        return code


def main(argv=None):
    parser = argparse.ArgumentParser(description="One picture from Ark's image generation, one call, saved as a file.")
    parser.add_argument("out", help="where the picture goes (nothing already there is overwritten)")
    parser.add_argument("--size", required=True, help="宽x高, for example 2560x1440")
    parser.add_argument("--background", default="opaque", choices=["opaque", "transparent"])
    source = parser.add_mutually_exclusive_group(required=True)
    source.add_argument("--prompt-file", help="a text file holding the prompt")
    source.add_argument("--prompt", help="the prompt itself")
    parser.add_argument("--ref", action="append", default=[], help="a reference picture (repeat for several)")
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
