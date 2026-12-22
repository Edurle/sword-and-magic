#!/usr/bin/env python3
"""Cuts a collage apart: one picture in which Animagine drew several small things in rows and columns on white —
icons, the frames of a sequence, the small pieces of an effect — into pictures of their own with transparent
backgrounds (任务115-参考A §3: 很小的东西拼图出).

    python3 tools/collage_cut.py SHEET.png --grid 4x4 --prefix icon --into 透明底/     icon_r1c1.png ... icon_r4c4.png
    python3 tools/collage_cut.py SHEET.png --grid 1x6 --prefix slash --into 透明底/    (a sequence in one row)
    python3 tools/collage_cut.py SHEET.png --pieces --min-size 200 --prefix spark --into 透明底/
    python3 tools/collage_cut.py SHEET.png --gutters                                      (only: where the blank rows and columns are)
    python3 tools/collage_cut.py SHEET.png --cells 6x6 --prefix skill --into 透明底/      (square tiles edge to
                                                                        edge, each on a ground of its own: skill_r1c1.png ...)

How a picture is found. The sheet goes through cutout.py first (the white out, the soft edge). What is left is
grouped into connected pieces, 8 neighbours (a thing drawn in several parts is several pieces) and specks under
--min-size px (16) are dropped. With --grid 行x列 every piece belongs to the cell of the even grid its centre lies
in — a thing spilling a little over the line is still whole — and a cell's picture is the box around everything in
it, plus 3 px for the soft edge. A cell with nothing in it is said (and the exit is 1); a piece reaching over a
line into another cell is said too — two things grown together can not be told apart here, look at the sheet.
Without --grid the rows and columns are counted off the blank runs (see --gutters).

With --pieces every connected piece is a picture of its own, in reading order (NAME_01.png, ...), only those from
--min-size up to --max-size px: the way 任务113 cut the particles out of their sheet. --gutters writes nothing: it
says which rows and which columns of the sheet are blank (the gutters between the rows and columns of things —
measure them before trusting the even grid, the model does not always put them where its lines are: 任务57), and
with --grid whether each of its lines is blank.

With --cells 行x列 the sheet is tiles drawn edge to edge, each with a background of its own (a sheet of skill icons
on coloured grounds — there is no white to take out): the sheet is simply cut along the even grid, every cell a
picture as drawn, not trimmed, not made transparent. The model does not always divide evenly: look at the sheet and
count its rows and columns first, and if its lines are not even cut by hand (uneven pixels go to the last cells).

Every picture is the box cut out of the sheet, nothing of the canvas around it; tools/fit_sprite.py then scales it
into the box the game wants (the landed picture is 2 x that, "scale": 0.5 in the config). Two things closer
than about 12 px are joined by cutout.py's flood (the white between them is too narrow to be reached): the note
about a piece in two cells says so. The report — --json FILE, else
the sheet's own name with .pieces.json, where the pictures go — says of every picture its cell, its box in the sheet
and its size. Nothing
already there is overwritten. Exit codes: 0 every cell got its picture (or --pieces, --gutters), 1 some cell is
empty (what was cut is kept), 2 refused before anything was written. The tests are in collage_cut_test.py.
"""
import argparse
import json
import os
import sys
from array import array
from pathlib import Path

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import cutout                    # noqa: E402  (拼图和单张的图走同一个抠白)

MIN_SIZE = 16          # 比这么多像素还小的碎点不要(拼图上的杂点)
SOLID = 128            # alpha 到了它算实心的
SOFT = 3               # 软边最多伸出去这么多像素: 裁的时候带上


def solid_bytes(alpha):
    """1 where the sheet's alpha is at SOLID, else 0."""
    return bytes(1 if value >= SOLID else 0 for value in alpha.tobytes())


def blobs(alpha, min_size=1):
    """alpha: the sheet's alpha channel. Returns (the connected pieces, a label for every pixel). A piece is
    {size, box, centre}, in reading order; the pixels of piece i hold i + 1 in the label array (0: nothing). A speck
    under min_size is no piece (its pixels stay 0)."""
    width, height = alpha.size
    solid = solid_bytes(alpha)
    labels = array("I", bytes(4 * len(solid)))
    seen = bytearray(len(solid))     # 淹过的像素(成了块的、碎点都是): 不再从它起淹
    found = []
    for start, on in enumerate(solid):
        if not on or seen[start]:
            continue
        seen[start] = 1
        stack, marks = [start], []
        left, top, right, bottom = width, height, -1, -1
        sum_x = sum_y = 0
        while stack:
            at = stack.pop()
            marks.append(at)
            x, y = at % width, at // width
            sum_x += x
            sum_y += y
            left, top, right, bottom = min(left, x), min(top, y), max(right, x), max(bottom, y)
            for nx in (x - 1, x, x + 1):
                for ny in (y - 1, y, y + 1):
                    if 0 <= nx < width and 0 <= ny < height:
                        at = ny * width + nx
                        if solid[at] and not seen[at]:
                            seen[at] = 1            # 先记上, 不然同一个像素进两次栈
                            stack.append(at)
        if len(marks) >= min_size:
            found.append({"size": len(marks), "box": (left, top, right + 1, bottom + 1),
                          "centre": (sum_x / float(len(marks)), sum_y / float(len(marks)))})
            for at in marks:
                labels[at] = len(found)
        else:
            for at in marks:
                labels[at] = 0
    return found, labels


def line_counts(alpha):
    """(how many solid pixels each row has, how many each column has)."""
    width, height = alpha.size
    solid = solid_bytes(alpha)
    rows = [sum(solid[y * width:(y + 1) * width]) for y in range(height)]
    columns = [0] * width
    for y in range(height):
        for x, on in enumerate(solid[y * width:(y + 1) * width]):
            columns[x] += on
    return rows, columns


def blank_runs(counts):
    """[(first, last)] inclusive: runs of lines with nothing solid on them."""
    runs, start = [], None
    for at, count in enumerate(list(counts) + [1]):
        if count < 1:
            start = at if start is None else start
        elif start is not None:
            runs.append((start, at - 1))
            start = None
    return runs


def inner_runs(counts, side):
    """The blank runs inside the sheet (a blank margin along its border is no gutter)."""
    return [run for run in blank_runs(counts) if run[0] > 0 and run[1] < side - 1]


def gutters(alpha, rows=0, cols=0):
    """Lines to say: the blank rows and columns of the sheet, and — with a grid — whether each line of the even
    grid falls in a blank run (a blank margin along the border counts there too, only the count of rows and columns
    leaves it out)."""
    said, runs = [], []
    row_counts, column_counts = line_counts(alpha)
    for name, counts, length in (("rows", row_counts, alpha.height), ("columns", column_counts, alpha.width)):
        runs.append(blank_runs(counts))
        inside = inner_runs(counts, length)
        said.append("blank %s: %s" % (name, ", ".join("%d ~ %d (%d px)" % (first, last, last - first + 1) for first, last in inside)
                                      if inside else "none inside the sheet"))
    for name, count, length, blank in (("rows", rows, alpha.height, runs[0]), ("columns", cols, alpha.width, runs[1])):
        for step in range(1, count):
            at = length * step // count
            clear = any(first <= at <= last or first <= at - 1 <= last for first, last in blank)
            said.append("the line between %s %d and %d is at %d: %s"
                        % (name, step, step + 1, at, "blank" if clear else "NOT blank (something is drawn across it)"))
    return said


def cell_of(point, rows, cols, size):
    """(row, column) of the even grid a point of a picture of `size` lies in, from 1."""
    return (min(rows - 1, int(point[1] * rows // size[1])) + 1, min(cols - 1, int(point[0] * cols // size[0])) + 1)


def group_pieces(found, rows, cols, size, max_size=None):
    """Sorts the pieces into cells (by the cell of each one's centre; with rows 0 every piece is its own group, in
    reading order). Returns ({cell: [label, ...]}, the empty cells, the boxes of pieces reaching over a line)."""
    width, height = size
    groups = {}
    for label, piece in enumerate(found, 1):
        if max_size and piece["size"] > max_size:
            continue
        key = cell_of(piece["centre"], rows, cols, size) if rows else label
        groups.setdefault(key, []).append(label)
    empty = [[row, column] for row in range(1, rows + 1) for column in range(1, cols + 1) if (row, column) not in groups]
    over = []
    for piece in found:
        x0, y0, x1, y1 = piece["box"]
        corners = {cell_of((x, y), rows, cols, size) for x in (x0, max(x0, x1 - 1)) for y in (y0, max(y0, y1 - 1))}
        if len(corners) > 1:
            over.append(piece["box"])
    return groups, empty, over


def cut_piece(sheet, labels, members, found, width):
    """The sheet cut down to the box around the pieces `members` (their labels) plus SOFT px, then to where its alpha
    shows. Returns (the picture, its box in the sheet).
    Nothing of another piece can be in that box (it reaches SOFT px past the solid pixels, and cutout.py's flood only
    parts things some 12 px apart), so nothing is masked out by label here — masking would also take the pieces' own
    soft edge, whose pixels have label 0 (alpha under SOLID)."""
    left = max(0, min(found[label - 1]["box"][0] for label in members) - SOFT)
    top = max(0, min(found[label - 1]["box"][1] for label in members) - SOFT)
    right = min(sheet.width, max(found[label - 1]["box"][2] for label in members) + SOFT)
    bottom = min(sheet.height, max(found[label - 1]["box"][3] for label in members) + SOFT)
    piece = sheet.crop((left, top, right, bottom))
    box = piece.getchannel("A").point(lambda v: 255 if v > 24 else 0).getbbox() or (0, 0, piece.width, piece.height)
    return piece.crop(box), (left + box[0], top + box[1], left + box[2], top + box[3])


def cells(size, rows, cols):
    """[((row, column), box)] of an even 行x列 grid over the whole sheet, in reading order, from 1."""
    return [((row, column), (size[0] * (column - 1) // cols, size[1] * (row - 1) // rows,
                             size[0] * column // cols, size[1] * row // rows))
            for row in range(1, rows + 1) for column in range(1, cols + 1)]


def read_grid(text):
    """'4x4' -> (4, 4); anything else raises ValueError."""
    parts = str(text).lower().split("x")
    if len(parts) != 2 or not all(p.isdigit() and int(p) >= 1 for p in parts):
        raise ValueError("--grid is written 行x列 with whole numbers from 1 up, for example 4x4: '%s'" % text)
    return int(parts[0]), int(parts[1])


def main(argv=None):
    parser = argparse.ArgumentParser(description="Cuts a collage apart into pictures with transparent backgrounds (任务115).")
    parser.add_argument("sheet", help="the collage: things on white in rows and columns")
    grid = parser.add_mutually_exclusive_group()
    grid.add_argument("--grid", help="行x列: the things are in this many rows and columns (default: counted off the blank runs)")
    grid.add_argument("--pieces", action="store_true", help="every separate thing is a picture, in reading order (no grid)")
    grid.add_argument("--cells", help="行x列 of tiles drawn edge to edge, each on a ground of its own: cut along the even grid, as drawn")
    parser.add_argument("--into", help="where the pictures go (default: next to the sheet)")
    parser.add_argument("--prefix", help="their names start with this (default: the sheet's own name)")
    parser.add_argument("--min-size", type=int, default=MIN_SIZE, help="specks under this many px are dropped (default %d)" % MIN_SIZE)
    parser.add_argument("--max-size", type=int, help="with --pieces: pieces over this many px are dropped too")
    parser.add_argument("--gutters", action="store_true", help="only say where the blank rows and columns are; write nothing")
    parser.add_argument("--json", help="the report file (default: the sheet's name with .pieces.json, where the pictures go)")
    args = parser.parse_args(argv)
    sheet_path = Path(args.sheet)
    if args.cells:
        return cut_cells(sheet_path, args)
    try:
        if not sheet_path.is_file():
            raise ValueError("the sheet %s is not there" % sheet_path)
        with Image.open(sheet_path) as source:
            sheet = cutout.figure(cutout.flatten(source))
    except (OSError, ValueError) as error:
        print("refused: %s. Nothing was written." % error, file=sys.stderr)
        return 2
    alpha = sheet.getchannel("A")
    if args.gutters:
        for line in gutters(alpha, *(read_grid(args.grid) if args.grid else (0, 0))):
            print(line)
        return 0
    try:
        if args.grid:
            rows, cols = read_grid(args.grid)
        elif args.pieces:
            rows = cols = 0
        else:
            rows, cols = (len(inner_runs(part, length)) + 1
                          for part, length in zip(line_counts(alpha), (sheet.height, sheet.width)))
        if args.min_size < 1 or (args.max_size is not None and args.max_size < args.min_size):
            raise ValueError("--min-size is at least 1 and --max-size is not under it")
    except ValueError as error:
        print("refused: %s. Nothing was written." % error, file=sys.stderr)
        return 2
    found, labels = blobs(alpha, args.min_size)
    groups, empty, over = group_pieces(found, rows, cols, sheet.size, args.max_size if args.pieces else None)
    if not groups:
        print("nothing found in %s (everything is under --min-size %d px). Nothing was written." % (sheet_path.name, args.min_size),
              file=sys.stderr)
        return 1
    folder = Path(args.into) if args.into else sheet_path.parent
    prefix = args.prefix if args.prefix is not None else sheet_path.stem
    pictures = []                 # (名字, 格子, 标号们)
    for key in sorted(groups):
        cell = list(key) if rows else None
        name = "%s_r%dc%d.png" % (prefix, key[0], key[1]) if rows else "%s_%02d.png" % (prefix, key)
        pictures.append((name, cell, groups[key]))
    taken = [name for name, _, _ in pictures if (folder / name).exists()]
    if taken:
        print("refused: %s already exists (nothing is overwritten; say --into or --prefix). Nothing was written." % (folder / taken[0]),
              file=sys.stderr)
        return 2
    report_path = Path(args.json) if args.json else folder / (sheet_path.stem + ".pieces.json")
    if report_path.exists():
        print("refused: %s already exists (nothing is overwritten; say --json). Nothing was written." % report_path, file=sys.stderr)
        return 2
    if rows:
        for line in gutters(alpha, rows, cols)[2:]:
            if "NOT blank" in line:
                print("note: %s" % line)
    for box in over:
        print("note: a piece at %s lies in two cells — two things grown together? It is kept whole, in the cell of its centre." % (box,))
    folder.mkdir(parents=True, exist_ok=True)
    report = {"sheet": str(sheet_path.resolve()), "grid": [rows, cols] if rows else None, "pictures": [], "empty cells": empty,
              "pieces in two cells": over}
    for name, cell, members in pictures:
        piece, box = cut_piece(sheet, labels, members, found, sheet.width)
        piece.save(folder / name)
        report["pictures"].append({"file": str(folder / name), "cell": cell, "box in the sheet": list(box), "pixels": list(piece.size)})
        print("%-24s %-12s box (%d, %d, %d, %d)  %dx%d" % ((name, "cell %d,%d" % tuple(cell) if cell else "piece") + box + piece.size))
    report_path.parent.mkdir(parents=True, exist_ok=True)
    report_path.write_text(json.dumps(report, ensure_ascii=False, indent=1), encoding="utf-8")
    print("=== %d picture(s) cut from %s%s ===" % (len(pictures), sheet_path.name,
                                                  "" if not empty else " — nothing in %d cell(s): %s" % (len(empty), empty)))
    return 1 if empty else 0


def cut_cells(sheet_path, args):
    """--cells: the even grid cut out as drawn (see the top of the file)."""
    try:
        rows, cols = read_grid(args.cells)
        if args.gutters:
            raise ValueError("--gutters goes with --grid (its lines against the blank runs), not with --cells")
        if not sheet_path.is_file():
            raise ValueError("the sheet %s is not there" % sheet_path)
    except ValueError as error:
        print("refused: %s. Nothing was written." % error, file=sys.stderr)
        return 2
    folder = Path(args.into) if args.into else sheet_path.parent
    prefix = args.prefix if args.prefix is not None else sheet_path.stem
    names = ["%s_r%dc%d.png" % (prefix, row, column) for (row, column), _box in cells((cols, rows), rows, cols)]
    taken = [name for name in names if (folder / name).exists()]
    if taken:
        print("refused: %s already exists (nothing is overwritten; say --into or --prefix). Nothing was written." % (folder / taken[0]),
              file=sys.stderr)
        return 2
    report_path = Path(args.json) if args.json else folder / (sheet_path.stem + ".pieces.json")
    if report_path.exists():
        print("refused: %s already exists (nothing is overwritten; say --json). Nothing was written." % report_path, file=sys.stderr)
        return 2
    try:
        with Image.open(sheet_path) as source:
            sheet = cutout.flatten(source)
    except OSError as error:    # 不是一张图
        print("refused: %s. Nothing was written." % error, file=sys.stderr)
        return 2
    folder.mkdir(parents=True, exist_ok=True)
    report = {"sheet": str(sheet_path.resolve()), "grid": [rows, cols], "pictures": []}
    for (row, column), box in cells(sheet.size, rows, cols):
        name = "%s_r%dc%d.png" % (prefix, row, column)
        sheet.crop(box).save(folder / name)
        report["pictures"].append({"file": str(folder / name), "cell": [row, column], "box in the sheet": list(box),
                                   "pixels": [box[2] - box[0], box[3] - box[1]]})
        print("%-24s cell %d,%d    box %s" % (name, row, column, list(box)))
    report_path.parent.mkdir(parents=True, exist_ok=True)
    report_path.write_text(json.dumps(report, ensure_ascii=False, indent=1), encoding="utf-8")
    print("=== %d cell(s) cut from %s ===" % (rows * cols, sheet_path.name))
    return 0


if __name__ == "__main__":
    sys.exit(main())
