#!/usr/bin/env python3
"""test_map.py 的测试: 不起 Godot。读 GDScript(字符串 / 注释 / 函数 / 属性 / 类层面的声明)、插记录、两个版本的 diff、字面量依赖,
都拿现成的文本喂; 依赖怎么传、和上一次追踪时的树怎么比、选测试、拷一份插记录, 在一个临时建的小 git 仓库上考; 最后真跑一次 --why。
用法: python3 tools/test_map_test.py   (临时文件放系统临时目录, 跑完删掉)"""
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import test_map as tm  # noqa: E402

PASSED = []
START = time.time()
HOME = {name: getattr(tm, name) for name in ("ROOT", "MAP_DIR", "BLOB_DIR", "COPY_DIR", "INSTR_DIR")}


def check(name, ok):
    PASSED.append((name, bool(ok)))
    print("%s %s" % ("PASS" if ok else "FAIL", name))


# ---------------------------------------------------------------- 读 GDScript
SRC = '''extends Node
class_name Demo
## 文档: 这里的 func fake(): 和 "res://not/a/file.png" 不算
const PATH := "res://data/x.json"
const PIC := preload("res://assets/pic.png")
signal died
enum Kind { A, B }
@export var speed := 1.0
@onready var label = $Label

@export_range(0, 10)
var level := 1

var hp: int:
	get:
		return hp
	set(value):
		hp = value

var quiet := true:
	get: return quiet

@rpc("any_peer")
func hit(damage := 1, cb := func(x): return x) -> void:
	hp -= damage   # res://in/a/comment.png

static func make(
		a: int,
		b := [1, 2]) -> Dictionary:
	return {"a": a, "b": b}

func one_line() -> int: return 1 + 1

class Inner extends RefCounted:
	const N := 3
	func twice(n: int) -> int:
		return n * N

func after_inner() -> void:
	var s := "it's a # not a comment"
	var r := r"a # b"
	print(s)
'''
sc = tm.Script("scripts/demo.gd", SRC)
check("读: 没有读不动的", not sc.bad)
check("读: 函数认全了(多行签名 / static / 内部类里的 / 同一行写完的), 属性的 get / set 记成 属性名.get / .set",
      sorted(sc.funcs) == sorted(["hit", "make", "one_line", "Inner.twice", "after_inner", "hp.get", "hp.set", "quiet.get"]))
check("读: 函数的文本是掩码后的(注释和空行去掉), 紧贴在上面的注解行算这个函数的",
      sc.funcs["hit"].split("\n")[-1] == "\thp -= damage" and sc.funcs["hit"].startswith("@rpc(") and "not/a/file" not in sc.funcs["hit"])
colon = len("func one_line() -> int:") - 1
check("读: 同一行写完的函数——冒号在哪一列、函数体就在这一行、按什么缩进插", [o for o in sc.order if o[0] == "one_line"][0][3:] == [colon, True, "\t"])
L = tm.masked(SRC).split("\n")


def want(*rows):
    return tm.tidy([L[i] for i in rows])


check("读: 类层面的声明一条一条分开(只有注解的行属于下面那条), 内部类里的带类名",
      {k: v for k, v in sc.decls.items() if k not in ("extends", "class_name")} == {
          "PATH": want(3), "PIC": want(4), "died": want(5), "Kind": want(6), "speed": want(7), "label": want(8), "level": want(10, 11),
          "hp": want(13), "quiet": want(19), "class Inner": want(33), "Inner.N": want(34)})
check("读: 类名 / 父类 / 路径常量", sc.cls == "Demo" and sc.parent == "Node" and sc.aliases == {"PATH": "res://data/x.json", "PIC": "res://assets/pic.png"})
check("读: 字面量只认字符串里的(文档里的不算); 函数里的只算它自己的(hit 里只有注释里那一处 = 没有)", sc.literals() == ["res://data/x.json", "res://assets/pic.png"] and sc.literals("hit") == [])
loader = tm.Script("scripts/d.gd", 'const PATH := "res://data/x.json"\nvar _rows := {}\nfunc load_all() -> void:\n\t_rows = read_file(PATH)\n'
                                 'func rows() -> Dictionary:\n\treturn _rows\nfunc other() -> void:\n\trows()\nfunc far() -> int:\n\treturn 0\n')
check("读: 加载器 = 用到路径常量的那个函数, 记下它把东西放进哪个类层面的变量; 读到那个变量的、调用了它们的函数都算碰过它, 不相干的不算",
      loader.loaders == {"load_all": {"_rows"}} and loader.literals("load_all") == ["res://data/x.json"]
      and [q for q in loader.funcs if loader.touches(q, "load_all")] == ["load_all", "rows", "other"])
m = tm.masked(SRC)
SAY = '"it' + "'" + 's a # not a comment"'
check("掩码 / 去注释: 等长、换行不变; 字符串里的 # 不是注释、注释里的引号不算字符串、r 开头的字符串也认",
      len(m) == len(SRC) and m.count("\n") == SRC.count("\n") and "res://not/a/file" not in tm.plain(SRC) and "res://not/a/file" not in m
      and SAY in tm.plain(SRC) and SAY not in m and "a # b" not in m and '"res://data/x.json"' in tm.plain(SRC) and "return 1 + 1" in m)
m = tm.masked('a = """x # "y"\nfunc fake():\nz"""\n# func also_fake():\n')
check("掩码: 三个引号的字符串里的换行留着, 里面的都抹掉", "func" not in m and m.split("\n")[1] == " " * 12 and m.split("\n")[2] == " " + '"""' and m.split("\n")[3] == " " * len("# func also_fake():"))
bad = tm.Script("scripts/bad.gd", "extends Node\nfunc broken(a: int) -> void\n\treturn\n")
check("读: 签名收尾找不到的记成读不动(说第几行)", bool(bad.bad) and "第 2 行" in bad.bad[0])

# ---------------------------------------------------------------- 插记录
text, ids = tm.instrument(sc)
check("插记录: 每个函数(含 get / set)开头一句, 编号表对着函数名", text.count(tm.TRACE + ".on[") == len(sc.funcs) and sorted(ids.values()) == sorted(sc.funcs)
      and all((tm.STMT % fid) in text for fid in ids))
check("插记录: 同一行写完的函数挪成了三行", "func one_line() -> int:\n\t%s\n\treturn 1 + 1" % (tm.STMT % tm.func_id("scripts/demo.gd", "one_line")) in text)
check("插记录: 多行签名的插在签名之后、函数体的缩进上", re.search(r"-> Dictionary:\n\tTestTrace\.on\[\d+\] = true\n\treturn \{", text) and
      re.search(r"\tget:\n\t\tTestTrace\.on\[\d+\] = true\n\t\treturn hp", text))
check("插记录: 编号按\"文件:函数\"定死, 各编各的、不撞", len({tm.func_id(p, q) for p in ("a.gd", "b.gd") for q in ("f", "g")}) == 4
      and tm.func_id("a.gd", "f") == tm.func_id("a.gd", "f") and tm.func_id("a.gd", "f") < 2 ** 52)
check("插记录: 插好的那份再读一遍, 函数还是那些", sorted(tm.Script("scripts/demo.gd", text).funcs) == sorted(sc.funcs))
ok = False
try:
    tm.instrument(bad)
except ValueError:
    ok = True
check("插记录: 读不动的别插(报出来)", ok)

# ---------------------------------------------------------------- 两个版本的 diff
old = tm.Script("scripts/d.gd", "extends Node\nconst A := 1\nvar v := 2\nfunc f() -> void:\n\tprint(1)\nfunc g() -> void:\n\tprint(2)\n")


def version(**swap):
    src = old.src
    for a, b in swap.items():
        assert a in src, a
        src = src.replace(a, b)
    return tm.Script("scripts/d.gd", src)


check("diff: 注释 / 文档不算改; 函数改名两头都算变了; 常量按名字",
      tm.diff(old, version(**{"print(1)": "print(1)  # 改了注释", "func g": "func h", "const A := 1": "const A := 2\n## 新的文档"})) == (False, {"g", "h"}, {"A"}))
check("diff: extends 变了 = 整个文件变过", tm.diff(old, version(**{"extends Node": "extends Node2D", "print(2)": "print(3)"})) == (True, {"g"}, set()))
check("diff: 只动了一个函数就是这一个", tm.diff(old, version(**{"\tprint(1)": "\tif true:\n\t\tprint(1)"})) == (False, {"f"}, set()))
check("diff: 一样 = 什么都没变; 一边没了 / 读不动 = 整个变过", tm.diff(old, old) == (False, set(), set()) and tm.diff(None, old)[0] and tm.diff(old, None)[0] and tm.diff(old, bad)[0])
check("字面量依赖: 文件 / 目录 / 带占位的(这个目录里所有这个后缀的)",
      tm.lit_deps("res://data/x.json") == [("data/x.json", None)] and tm.lit_deps("res://scenes/%s.tscn") == [("scenes/", ".tscn")]
      and tm.lit_deps("res://data/i18n/%s.zh_CN.translation") == [("data/i18n/", ".zh_CN.translation")] and tm.lit_deps("res://data/i18n/") == [("data/i18n/", "")]
      and tm.lit_deps("res://data/i18n") == [("data/i18n/", "")])
check("哪一类: 脚本 / 文本 / 二进制; tools、文档、.uid、.import 不算",
      [tm.kind(p) for p in ("scripts/a.gd", "data/x.json", "scenes/a.tscn", "assets/a.png", "project.godot", "tools/a.py", "README.md", "scripts/a.gd.uid",
                            "assets/a.png.import")] == ["script", "text", "text", "binary", "text", None, None, None, None])

# ---------------------------------------------------------------- 一个临时建的小 git 仓库
work = tempfile.mkdtemp(prefix="test_map_test_")
cache = tempfile.mkdtemp(prefix="test_map_cache_")
for name, value in HOME.items():
    setattr(tm, name, work if name == "ROOT" else os.path.join(cache, name.lower()))


def put(path, text):
    if os.path.dirname(path):
        os.makedirs(os.path.dirname(os.path.join(work, path)), exist_ok=True)
    with open(os.path.join(work, path), "w", encoding="utf-8") as f:
        f.write(text)


def git(*args):
    return subprocess.run(["git", "-C", work] + list(args), capture_output=True, text=True).stdout.strip()


FILES = {
    "project.godot": '[application]\nconfig/name="x"\n\n[autoload]\n\nSound="*res://scripts/sound.gd"\n',
    "scripts/base.gd": 'class_name Base\nextends Node\nconst LIMIT := 5\nvar hp := 10\nfunc hurt(amount: int) -> void:\n\thp -= amount\n',
    "scripts/db.gd": 'class_name Db\nextends RefCounted\nconst PATH := "res://data/x.json"\nvar _rows := {}\nvar _loaded := false\n'
                     'func ensure_loaded() -> void:\n\tif _loaded:\n\t\treturn\n\t_loaded = true\n\t_rows = read_file(PATH)\n'
                     'func row(id: String) -> Dictionary:\n\tensure_loaded()\n\treturn _rows.get(id, {})\n'
                     'func limit() -> int:\n\treturn Base.LIMIT\n'
                     'func idle() -> int:\n\treturn 1\n',
    "scripts/thing.gd": 'class_name Thing\nextends Base\n@export var speed := 1.0\nconst SCENE := preload("res://scenes/thing.tscn")\n'
                        'static func make() -> Thing:\n\treturn SCENE.instantiate()\n'
                        'func step() -> void:\n\tif hp < Base.LIMIT:\n\t\tmove(speed)\n',
    "scripts/spawner.gd": 'class_name Spawner\nextends Node\nfunc spawn(id: String) -> Node:\n\treturn load("res://scenes/%s.tscn" % id).instantiate()\n'
                          'func make_thing() -> Node:\n\treturn load("res://scripts/thing.gd").new()\n',
    "scripts/sound.gd": "extends Node\nfunc play(_name: String) -> void:\n\tpass\n",
    "scripts/bad.gd": "extends Node\nfunc broken(a: int) -> void\n\treturn\n",
    "data/x.json": '{"a": {"image": "res://assets/a.png"}}\n',
    "scenes/thing.tscn": '[gd_scene format=3]\n[ext_resource type="Script" path="res://scripts/thing.gd" id="1"]\n[ext_resource type="Shader" path="res://assets/shaders/s.gdshader" id="2"]\n',
    "assets/shaders/s.gdshader": "shader_type canvas_item;\nuniform float t = 0.0;\n",
    "tests/run_tests.gd": 'extends Node\nconst PIC := "res://assets/pic.png"\nfunc _ready() -> void:\n\tpass\n'
                          'func _test_one() -> void:\n\tvar d := Db.new()\n\td.row("a")\n\td.limit()\n'
                          'func _test_two() -> void:\n\tvar t := Thing.make()\n\tt.hurt(1)\n\tprint(t.hp)\n\tload(PIC)\n',
}
for path, body in FILES.items():
    put(path, body)
git("init", "-q")
git("config", "user.email", "t@t")
git("config", "user.name", "t")
git("add", "-A")
git("commit", "-q", "-m", "init")
index = tm.Index()
check("索引: 认得的文件、类名指到哪儿、自动加载、路径常量按文件各记各的、父类链",
      "scripts/db.gd" in index.files and "assets/a.png" not in index.files and ".cache" not in " ".join(index.files)
      and index.classes == {"Base": "scripts/base.gd", "Db": "scripts/db.gd", "Thing": "scripts/thing.gd", "Spawner": "scripts/spawner.gd"}
      and index.autoloads == ["scripts/sound.gd"] and index.aliases["PATH"] == [("scripts/db.gd", "res://data/x.json")]
      and index.ancestors("scripts/thing.gd") == ["scripts/base.gd"] and index.ancestors("scripts/base.gd") == [])
# 依赖怎么传
d = tm.expand({"scripts/db.gd:row", "tests/run_tests.gd:_test_one"}, index)
check("依赖: 进过的函数记到函数; 进了会读到加载器放进来的东西的函数(row 调了 ensure_loaded)才依赖它读的表; 表引用到的图跟着算",
      d.funcs == {"scripts/db.gd": {"row"}, "tests/run_tests.gd": {"_test_one"}} and d.files == {"data/x.json", "assets/a.png"} and not d.whole and not d.dirs)
check("依赖: 进了和加载器不相干的函数(idle / limit)不依赖那张表", tm.expand({"scripts/db.gd:idle", "scripts/db.gd:limit"}, index).files == set())
d = tm.expand({"tests/run_tests.gd:_test_two"}, index)
check("依赖: 测试只算它进过的函数里的字面量和用到的路径常量(别的测试的 / 别的函数里的不算)", d.files == {"assets/pic.png"} and d.funcs == {"tests/run_tests.gd": {"_test_two"}})
d = tm.expand({"tests/run_tests.gd:_test_two", "scripts/thing.gd:make", "scripts/thing.gd:step"}, index)
check("依赖: 游戏代码里 preload 的场景 + 用到路径常量的函数算它的路径; 场景引用到的着色器跟着算, 场景引用到的脚本不整个都算(进过的函数才算)",
      {"scenes/thing.tscn", "assets/shaders/s.gdshader", "assets/pic.png"} <= d.files and d.funcs["scripts/thing.gd"] == {"make", "step"} and not d.whole)
d = tm.expand({"scripts/spawner.gd:spawn"}, index)
check("依赖: 带占位的字面量 = 那个目录里所有这个后缀的", d.dirs == [("scenes/", ".tscn")] and d.has("scenes/other.tscn") and not d.has("scenes/other.png") and not d.files)
d = tm.expand({"scripts/spawner.gd:make_thing"}, index)
check("依赖: 写着要加载的脚本整个都算, 它 preload 的场景跟着来", d.whole == {"scripts/thing.gd"} and "scenes/thing.tscn" in d.files)
check("提到过某个名字的函数: 本脚本和它的子类里不带点的, 别处的 .名字",
      index.mentioners("LIMIT", "scripts/base.gd") == {"scripts/db.gd:limit", "scripts/thing.gd:step"}
      and index.mentioners("hp", "scripts/base.gd") == {"scripts/base.gd:hurt", "scripts/thing.gd:step", "tests/run_tests.gd:_test_two"}
      and index.mentioners("speed", "scripts/thing.gd") == {"scripts/thing.gd:step"} and index.mentioners("no_such", "scripts/base.gd") == set())
check("所有测试都依赖的: project.godot、自动加载、跑测试的场景; 记录不全的时候架子函数先不算", tm.global_deps(index, tm.Mapping()) == ({"project.godot", "tests/run_tests.tscn", "scripts/sound.gd"}, set()))

# 和上一次追踪时的树比
state = tm.capture_state()
check("现在的树: 提交 + 没提交 / 没入库的文件(干净的时候是空)", state["head"] == git("rev-parse", "HEAD") and state["dirty"] == {})
put("scripts/db.gd", FILES["scripts/db.gd"].replace("\treturn 1\n", "\treturn 2\n"))
put("scripts/new.gd", "extends Node\n")
check("追踪之后变了的: 改过的 + 新加的; 没变的(别的脚本、入库的东西)不算", tm.changed_since(state) == {"scripts/db.gd", "scripts/new.gd"})
check("改到函数: 改了 idle 就是 idle", tm.script_change("scripts/db.gd", state, tm.Index(), {}) == (False, {"idle"}, set()))
put("scripts/db.gd", FILES["scripts/db.gd"] + "## 只多了一条文档\n")
check("改到函数: 只动注释 / 文档 = 什么都没变", tm.script_change("scripts/db.gd", state, tm.Index(), {}) == (False, set(), set()))
put("scripts/base.gd", FILES["scripts/base.gd"].replace("const LIMIT := 5", "const LIMIT := 6"))
check("改到声明: 常量按名字, 整个文件不算变", tm.script_change("scripts/base.gd", state, tm.Index(), {}) == (False, set(), {"LIMIT"}))
check("改到声明: 新加的文件 = 整个变过", tm.script_change("scripts/new.gd", state, tm.Index(), {})[0])
check("基准的提交没了: 当全都变过", tm.changed_since({"head": "0" * 40, "dirty": {}}) is None)
state2 = tm.capture_state()   # db.gd / base.gd 没提交、new.gd 没入库: 它们的原文存了一份
check("没提交的脚本的原文存下来了", sorted(state2["dirty"]) == ["scripts/base.gd", "scripts/db.gd", "scripts/new.gd"]
      and os.path.isfile(os.path.join(tm.BLOB_DIR, state2["dirty"]["scripts/db.gd"])))
put("scripts/db.gd", FILES["scripts/db.gd"].replace("\treturn 1\n", "\treturn 3\n"))
check("当时就没提交的按内容比: 又改了才算, 没再动的不算", tm.changed_since(state2) == {"scripts/db.gd"})
put("scripts/db.gd", FILES["scripts/db.gd"])
check("…改回提交时候的样子: 对记着改过的那份基准来说也是变了, 对最早的基准来说没变",
      tm.changed_since(state2) == {"scripts/db.gd"} and tm.changed_since(state) == {"scripts/base.gd", "scripts/new.gd"})
put("scripts/db.gd", FILES["scripts/db.gd"].replace("\treturn 1\n", "\treturn 3\n"))
check("和没提交的原文比也算得到函数: return 2 -> 3 是 idle 变了", tm.script_change("scripts/db.gd", state2, tm.Index(), {}) == (False, {"idle"}, set()))
os.remove(os.path.join(work, "scripts/new.gd"))
check("删了的文件算变过", "scripts/new.gd" in tm.changed_since(state2))
put("scripts/base.gd", FILES["scripts/base.gd"])
put("scripts/db.gd", FILES["scripts/db.gd"])

# 选测试
mapping = tm.Mapping(["_test_one", "_test_two"])
mapping.record("_test_one", ["tests/run_tests.gd:_test_one", "scripts/db.gd:row"], state)
mapping.record("_test_two", ["scripts/thing.gd:step", "tests/run_tests.gd:_test_two"], state)
check("记录: 同一个基准存一份; 两个都记了就是全的", mapping.bases == [state] and len(mapping.tests) == 2 and mapping.complete())
mapping.record("_test_two", ["scripts/thing.gd:make"], state)
check("记录: 再追踪一遍, 进过的函数是并集", mapping.tests["_test_two"]["hits"] == ["scripts/thing.gd:make", "scripts/thing.gd:step", "tests/run_tests.gd:_test_two"])
mapping.record("_test_two", ["scripts/thing.gd:make"], state, replace=True)
check("记录: 整套重追的时候从头来", mapping.tests["_test_two"]["hits"] == ["scripts/thing.gd:make"])
real = tm.changed_since


def choose(entries, changed, untraced=()):
    """记几个测试进过的函数({测试名: [脚本:函数]}), 当"追踪之后只改了 changed"(基准的原文 = 提交里的), 选出谁"""
    m = tm.Mapping(list(entries))
    m.untraced = list(untraced)
    for name, hits in entries.items():
        if hits is not None:
            m.record(name, hits, state)
    tm.changed_since = lambda base: set(changed) if changed is not None else None
    try:
        return tm.select(list(entries), m, tm.Index())
    finally:
        tm.changed_since = real


one, two = ["tests/run_tests.gd:_test_one"], ["tests/run_tests.gd:_test_two"]
check("选: 什么都没改不选; 没追踪过的总选", choose({"a": one}, []) == [] and choose({"a": one, "b": None}, ["scripts/db.gd"]) == [("b", "还没追踪过")])
put("scripts/db.gd", FILES["scripts/db.gd"].replace("\treturn 1\n", "\treturn 3\n"))
check("选: 改了进过的函数就选它, 别的测试不选(原因写到函数)",
      choose({"a": one + ["scripts/db.gd:row"], "b": two + ["scripts/db.gd:idle"]}, ["scripts/db.gd"]) == [("b", "scripts/db.gd: idle")])
check("选: 两个测试都进了改了的函数就都选, 照次序", [n for n, _r in choose({"a": one + ["scripts/db.gd:idle"], "b": two + ["scripts/db.gd:idle"]}, ["scripts/db.gd"])] == ["a", "b"])
check("选: 改的是它们没进过的函数、也不是加载器读的东西 = 都不选", choose({"a": one + ["scripts/db.gd:row"], "b": two + ["scripts/db.gd:limit"]}, ["scripts/db.gd"]) == [])
check("选: 表变了 -> 读了它的测试选(row), 不读的不选(idle)",
      [n for n, _r in choose({"a": one + ["scripts/db.gd:row"], "b": two + ["scripts/db.gd:idle"]}, ["data/x.json"])] == ["a"])
check("选: 表引用到的图变了, 同上", [n for n, _r in choose({"a": one + ["scripts/db.gd:row"], "b": two + ["scripts/db.gd:idle"]}, ["assets/a.png"])] == ["a"])
check("选: 场景变了 -> 字面量对得上的测试选(spawn 的 %s.tscn), 后缀不对的不选",
      [n for n, _r in choose({"a": one + ["scripts/spawner.gd:spawn"]}, ["scenes/other.tscn"])] == ["a"] and choose({"a": one + ["scripts/spawner.gd:spawn"]}, ["scenes/other.png"]) == [])
check("选: 写着要加载的脚本(make_thing 里 load 的 thing.gd)整个都算, 改它哪个函数都选",
      [n for n, _r in choose({"a": one + ["scripts/spawner.gd:make_thing"]}, ["scripts/thing.gd"])] == ["a"])
put("scripts/db.gd", FILES["scripts/db.gd"])
put("scripts/base.gd", FILES["scripts/base.gd"].replace("const LIMIT := 5", "const LIMIT := 6"))
check("选: 改了类层面的常量 -> 选进过\"提到过它名字的函数\"的测试: 别处的 Base.LIMIT、子类里不带点的都算, 没提到的不选",
      choose({"a": one + ["scripts/db.gd:limit"], "b": two + ["scripts/db.gd:idle"], "c": two + ["scripts/thing.gd:step"]}, ["scripts/base.gd"])
      == [("a", "scripts/base.gd: LIMIT"), ("c", "scripts/base.gd: LIMIT")])
put("scripts/base.gd", FILES["scripts/base.gd"])
check("选: project.godot / 没追踪成的脚本变了, 所有测试都选",
      [n for n, _r in choose({"a": one, "b": two}, ["project.godot"])] == ["a", "b"] and [n for n, _r in choose({"a": one, "b": two}, ["scripts/bad.gd"], ["scripts/bad.gd"])] == ["a", "b"])
check("选: 基准的提交没了, 都要跑", [r for _n, r in choose({"a": one, "b": two}, None)] == ["上一次追踪时的提交没了"] * 2)
put("tests/run_tests.gd", FILES["tests/run_tests.gd"].replace("func _ready() -> void:\n\tpass", "func _ready() -> void:\n\tprint(1)"))
check("选: run_tests.gd 里没有哪个测试进过的函数(架子)改了, 所有测试都选——没进过测试文件里任何函数的也算",
      [n for n, _r in choose({"a": one, "b": two + ["scripts/db.gd:idle"]}, ["tests/run_tests.gd"])] == ["a", "b"])
put("tests/run_tests.gd", FILES["tests/run_tests.gd"].replace("\tload(PIC)\n", "\tload(PIC)\n\tprint(2)\n"))
check("选: 改了测试文件里的一个测试, 只有进过它的那个测试选", [n for n, _r in choose({"a": one, "b": two}, ["tests/run_tests.gd"])] == ["b"])
put("tests/run_tests.gd", FILES["tests/run_tests.gd"].replace('const PIC := "res://assets/pic.png"', 'const PIC := "res://assets/q.png"'))
check("选: 测试文件里的路径常量改了 -> 提到过它的测试选(原因写到名字); 它现在指的文件成了那个测试的依赖, 原来指的不再是",
      choose({"a": one, "b": two}, ["tests/run_tests.gd"]) == [("b", "tests/run_tests.gd: PIC")]
      and [n for n, _r in choose({"a": one, "b": two}, ["assets/q.png"])] == ["b"] and choose({"a": one, "b": two}, ["assets/pic.png"]) == [])
put("tests/run_tests.gd", FILES["tests/run_tests.gd"])
mapping.save()
again = tm.Mapping(["_test_one", "_test_two"])
check("记录存得回来", again.tests == mapping.tests and again.bases == mapping.bases and os.path.isfile(again.path))

# 拷一份、插记录
index = tm.Index()
fresh = tm.Mapping(["_test_one", "_test_two"])
table = tm.sync_scratch(index, fresh)
proj = open(os.path.join(tm.COPY_DIR, "project.godot"), encoding="utf-8").read()
check("拷贝: 工程拷过去了、脚本换成了插记录的、追踪器排在自动加载的第一个",
      os.path.isfile(os.path.join(tm.COPY_DIR, "data/x.json")) and (tm.STMT % tm.func_id("scripts/db.gd", "row")) in open(os.path.join(tm.COPY_DIR, "scripts/db.gd"), encoding="utf-8").read()
      and proj.split("[autoload]\n\n")[1].startswith(tm.AUTOLOAD) and proj.count('TestTrace="') == 1 and 'Sound="*res://scripts/sound.gd"' in proj)
check("拷贝: 编号表对着 文件:函数; 读不动的那个没插、记成所有测试都依赖它",
      table[tm.func_id("scripts/db.gd", "row")] == "scripts/db.gd:row" and len(table) == sum(len(index.script(p).funcs) for p in index._scripts if p != "scripts/bad.gd")
      and fresh.untraced == ["scripts/bad.gd"] and "TestTrace" not in open(os.path.join(tm.COPY_DIR, "scripts/bad.gd"), encoding="utf-8").read()
      and tm.hit_names(table, [tm.func_id("scripts/db.gd", "row"), 12345]) == ["scripts/db.gd:row"])
n_instr = len(os.listdir(tm.INSTR_DIR))
tm.sync_scratch(index, fresh)
check("拷贝: 原文没变的脚本, 插好的那份用缓存里的(不重新插)", len(os.listdir(tm.INSTR_DIR)) == n_instr == 2 * (len(index._scripts) - 1))

shutil.rmtree(work, ignore_errors=True)
shutil.rmtree(cache, ignore_errors=True)
for name, value in HOME.items():
    setattr(tm, name, value)

# ---------------------------------------------------------------- 真的跑一条命令行
r = subprocess.run([sys.executable, os.path.join(HERE, "test_map.py"), "--why", "_test_no_such_test"], capture_output=True, text=True, timeout=120)
check("--why 一个没追踪过的测试: 说一声, 不报错", r.returncode == 0 and "还没追踪过" in r.stdout and "Traceback" not in r.stderr)

bad = [n for n, ok in PASSED if not ok]
print("\n=== %d checks, %d failures === (%d 秒)" % (len(PASSED), len(bad), round(time.time() - START)))
sys.exit(1 if bad else 0)
