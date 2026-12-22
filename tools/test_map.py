#!/usr/bin/env python3
"""按改动选测试("改完只跑受影响的测试"): git diff 出来改了哪些文件、哪些函数, 只跑依赖它们的测试。

怎么知道哪个测试依赖什么——执行过谁就依赖谁:
    1. 往 ~/.cache/sword_and_magic/test_map/copy 拷一份工程(rsync), 给每个 .gd 的每个函数(含属性的 get: / set)开头插一句
       `TestTrace.on[编号] = true`, 把 tests/test_trace.gd 注册成第一个自动加载。
    2. 在那一份里跑测试: run_tests.gd 的 _run_test 每跑完一个测试打一行 TRACE(它进过的函数的编号), 这里记成
       {测试名: 追踪那一刻的树是什么样, 它进过哪些函数}——test_map_<工程的代号>.json。
    3. 下一次改完: 改动 = 和"那一个测试上一次追踪时的树"比(入库的按提交比, 没提交 / 没入库的按内容比)。脚本的改动算到函数:
       改了函数 F → 跑进过 F 的测试; 改了类层面的一个声明(const / var / signal / enum)→ 跑进过"提到过这个名字的函数"的测试;
       extends / class_name 变了、解析不了 → 这个文件整个变过。数据 / 场景 / 着色器 / 图片按引用关系跟着走
       (脚本的字面量 → 数据表 → 图; 场景 → 它引用的场景 / 着色器 / 贴图)。project.godot、自动加载的脚本、没追踪成的脚本、
       测试文件(tests/ 下的 .gd)里没有哪个测试进过的函数(开头的预热那种架子)是所有测试都依赖的。
    4. 选出来的测试照旧跑(跑的时候还是在那一份拷贝里、带着记录), 跑完把这些测试的记录刷新——基准挪到现在, 进过的函数并进去。
       所以不用另外维护: 没追踪过的测试(新加的)头一回总会被选上。
每次 `run_tests.py --affected` 做 3、4 两步; `python3 tools/test_map.py --why _test_x` 看一个测试依赖什么。

靠得住的前提: 一个测试的行为只取决于它执行过的代码 + 读到的类层面的名字 + 加载过的文件, 执行不到的代码改了不影响它。
可能漏的: 偶尔才走到的分支(每跑一次记录并进去, 越跑越全; 整套重追一遍 `run_tests.py --remap` 从头来)。所以收尾的整套回归
(不带 --affected)照旧要跑——选测试是改代码的时候省时间用的。
"""
import bisect
import fcntl
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, ".."))
TESTS = "tests/run_tests.gd"
TEST_SCENE = "tests/run_tests.tscn"
TRACE_SCRIPT = "tests/test_trace.gd"


HARNESS = "tests/harness.gd"
TOPICS = "tests/topics/"


def is_test_script(path, runner_only=False):
    """跑测试的那几个脚本: 入口 run_tests.gd、底座 harness.gd、主题文件 tests/topics/*.gd(runner_only = 只这三个; 带上追踪器就是全部)。
    测试脚本里的字面量只算给进过那个函数的测试; 入口 / 底座 / 主题里没有哪个测试进过的函数是所有测试都依赖的架子。
    截图脚本(tests/capture*.gd、tests/shots/)不算: 它是被 load 起来查能不能编译的, 按一般的脚本算"""
    return path in (TESTS, HARNESS) or (not runner_only and path == TRACE_SCRIPT) or path.startswith(TOPICS)


TRACE = "TestTrace"
CACHE_DIR = os.path.join(os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache"), "sword_and_magic")
MAP_DIR = os.path.join(CACHE_DIR, "test_map")
COPY_DIR = os.path.join(MAP_DIR, "copy")       # 拷出来、插了记录的那一份工程
INSTR_DIR = os.path.join(MAP_DIR, "instr")     # 插好记录的文本, 按原文的 sha1 存(原文没变就不用重新插)
BLOB_DIR = os.path.join(MAP_DIR, "blobs")      # 追踪那一刻还没提交的脚本的原文(算"哪些函数变了"要和它比)
PROJECT = "project.godot"
PREFIX = "test_map: "

TEXT_EXT = {".tscn", ".tres", ".gdshader", ".gdshaderinc", ".json", ".csv", ".translation", ".godot", ".fnt", ".txt",
            ".atlas", ".spine-json"}
BIN_EXT = {".png", ".wav", ".ogg", ".svg", ".jpg", ".jpeg", ".webp", ".ttf", ".otf"}

## 字符串(单 / 双引号、三个引号的、r"..."——引号前的 r 不算进去)和注释。先开始的那种算: 字符串里的 # 不是注释、注释里的引号不是字符串
TOKEN = re.compile(r'""".*?"""|\'\'\'.*?\'\'\'|(?<![A-Za-z0-9_])r?"(?:[^"\\\n]|\\.)*"|(?<![A-Za-z0-9_])r?\'(?:[^\'\\\n]|\\.)*\'|#[^\n]*', re.S)
FUNC = re.compile(r"^([ \t]*)(?:static[ \t]+)?func[ \t]+([A-Za-z_]\w*)[ \t]*\(")
ACCESS = re.compile(r"^([ \t]*)(get|set)(\([^)]*\))?:")          # 属性的 get: / set(value):
CLASS = re.compile(r"^[ \t]*class[ \t]+([A-Za-z_]\w*)")
ANNOT = re.compile(r"^[ \t]*@\w+(\([^)]*\))?[ \t]*$")            # 只有一个注解的行(属于下面那一条声明)
LIT = re.compile(r"res://[A-Za-z0-9_\-./%<>]+")
ALIAS = re.compile(r'^[ \t]*const[ \t]+(\w+)[ \t]*:?=[ \t]*(?:preload\([ \t]*)?"(res://[^"]*)"', re.M)
PLACE = re.compile(r"%[-+ 0-9.]*[a-zA-Z]|<[^/]*>")                # 字面量里的占位: %s / %d / <id>
STMT = TRACE + ".on[%d] = true"
AUTOLOAD = 'TestTrace="*res://%s"\n' % TRACE_SCRIPT


def note(msg):
    print(PREFIX + msg, file=sys.stderr, flush=True)


def sha(data):
    return hashlib.sha1(data).hexdigest()


def read(path):
    with open(path, "rb") as f:
        return f.read().decode("utf-8", "replace")


def kind(path):
    """这个路径算哪一类: script / text / binary; 跟测试没关系的(tools/、文档、.uid、.import……)是 None"""
    if path.startswith("tools/") or path.startswith("."):
        return None
    ext = os.path.splitext(path)[1].lower()
    if ext == ".gd":
        return "script"
    if path == PROJECT or ext in TEXT_EXT:
        return "text"
    return "binary" if ext in BIN_EXT else None


def git(*args):
    """跑一条只读的 git, 返回 stdout; 失败 / 这不是 git 仓库返回 None"""
    try:
        p = subprocess.run(["git", "-C", ROOT] + list(args), capture_output=True, text=True, errors="replace")
    except OSError:
        return None
    return p.stdout if p.returncode == 0 else None


def git_paths(*args):
    """git ... -z 的输出按 NUL 切开(路径里有中文、空格也不加引号)"""
    out = git(*args)
    return [p for p in out.split("\0") if p] if out is not None else None


# ---------------------------------------------------------------- 读 GDScript
def _blank(m):
    s = m.group(0)
    if s.startswith("#"):
        return re.sub(r"[^\n]", " ", s)
    q = 3 if s[:3] in ('"""', "'''") else 1
    return s[:q] + re.sub(r"[^\n]", " ", s[q:-q]) + s[-q:]


def masked(src):
    """等长的一份: 字符串的内容和注释换成空格(引号留着), 换行留着——按它找函数 / 括号 / 关键字"""
    return TOKEN.sub(_blank, src)


def plain(src):
    """等长的一份: 只把注释去掉, 字符串留着——按它找 res:// 字面量和提到过的名字"""
    return TOKEN.sub(lambda m: re.sub(r"[^\n]", " ", m.group(0)) if m.group(0).startswith("#") else m.group(0), src)


def indent_of(line):
    return line[:len(line) - len(line.lstrip())]


def deeper(a, b):
    return len(a) > len(b) and a.startswith(b)


def tidy(lines):
    return "\n".join(line.rstrip() for line in lines if line.strip())


def _header_end(code, lp):
    """code[lp] 是函数参数表开头的 "(": 返回签名收尾那个冒号的位置(找不到 -1)。括号里的换行、参数默认值里的 lambda 都跳过去"""
    d, q = 0, lp
    while q < len(code):
        c = code[q]
        if c in "([{":
            d += 1
        elif c in ")]}":
            d -= 1
            if d == 0:
                break
        q += 1
    q += 1
    while q < len(code) and code[q] in " \t\n":
        q += 1
    if code.startswith("->", q):
        q += 2
        d = 0
        while q < len(code):
            c = code[q]
            if c in "([{":
                d += 1
            elif c in ")]}":
                d -= 1
            elif c == ":" and d == 0:
                break
            q += 1
    return q if q < len(code) and code[q] == ":" else -1


def _decl_name(text):
    """类层面的一条声明叫什么: const / var / signal / enum 是它声明的名字, 别的是关键字(extends、class_name、class X、@注解)"""
    m = re.match(r"(class_name|extends)\b", text)
    if m:
        return m.group(1)
    m = re.match(r"class\s+([A-Za-z_]\w*)", text)
    if m:
        return "class " + m.group(1)
    m = re.search(r"\b(?:const|var|signal|enum)\s+([A-Za-z_]\w*)", text)
    return m.group(1) if m else "@ " + text


class Script:
    """一份 .gd 读出来的结构: 函数(含属性的 get: / set, 记成"属性名.get")的起止和文本、类层面的声明、类名 / 父类 / 路径别名。
    读不动(签名收尾找不到之类)bad 不空——那就当整个文件都会变"""

    def __init__(self, path, src):
        self.path, self.src = path, src
        self.code, self.raw = masked(src), plain(src)
        self.M, self.R = self.code.split("\n"), self.raw.split("\n")
        self.funcs = {}      # 函数名 -> 文本
        self.spans = {}      # 函数名 -> (起始行, 收尾行)
        self.order = []      # [函数名, 起始行, 签名收尾那一行, 冒号在那一行的第几列, 函数体就在同一行, 函数体的缩进]
        self.decls = {}      # 类层面的声明: 名 -> 文本(内部类里的带 "类名.")
        self.bad = []
        self._lit, self._tok, self._dot, self._touch, self._call, self._alias_list = {}, {}, {}, {}, {}, None
        self.offs, self.depths, pos, depth = [], [], 0, 0
        for line in self.M:
            self.offs.append(pos)
            self.depths.append(depth)
            pos += len(line) + 1
            depth += line.count("(") + line.count("[") + line.count("{") - line.count(")") - line.count("]") - line.count("}")
        try:
            self._scan()
        except (ValueError, IndexError) as e:
            self.bad.append("%s: %s" % (path, e))

    def _span(self, hl, ind, single):
        """函数体到哪一行(含)、按什么缩进插记录。同一行就写完的是自己这一行; 不然到下一个不比它深的非空行之前"""
        if single:
            return hl, ind + "\t"
        n = len(self.M)
        lb = hl + 1
        while lb < n and not self.M[lb].strip():
            lb += 1
        if lb >= n or not deeper(indent_of(self.M[lb]), ind):
            raise ValueError("第 %d 行的函数没有函数体" % (hl + 1))
        end = lb
        while end + 1 < n and (not self.M[end + 1].strip() or self.depths[end + 1] > 0 or deeper(indent_of(self.M[end + 1]), ind)):
            end += 1
        return end, indent_of(self.M[lb])

    def _add(self, qual, start, hl, cp, single, ind, in_func):
        if qual in self.funcs:
            raise ValueError("函数名重复: " + qual)
        end, bindent = self._span(hl, ind, single)
        while start > 0 and self.depths[start - 1] == 0 and ANNOT.match(self.M[start - 1]) and indent_of(self.M[start - 1]) == ind:
            start -= 1   # 紧贴在上面的注解行(@rpc("any_peer") 那种)算这个函数的
        for i in range(start, end + 1):
            in_func[i] = True
        self.funcs[qual] = tidy(self.M[start:end + 1])
        self.spans[qual] = (start, end)
        self.order.append([qual, start, hl, cp, single, bindent])
        return end

    def _scan(self):
        M, n = self.M, len(self.M)
        in_func = [False] * n
        stack = []       # [(缩进, 内部类名)]
        i = 0
        while i < n:
            line = M[i]
            if not line.strip() or self.depths[i] > 0:
                i += 1
                continue
            ind = indent_of(line)
            while stack and not deeper(ind, stack[-1][0]):
                stack.pop()
            scope = "".join(name + "." for _i, name in stack)
            m = FUNC.match(line)
            if m:
                cp = _header_end(self.code, self.offs[i] + m.end() - 1)
                if cp < 0:
                    raise ValueError("第 %d 行的函数签名找不到收尾的冒号" % (i + 1))
                hl = bisect.bisect_right(self.offs, cp) - 1
                col = cp - self.offs[hl]
                rest = M[hl][col + 1:]
                i = self._add(scope + m.group(2), i, hl, col, bool(rest.strip()), ind, in_func) + 1
                continue
            m = ACCESS.match(line)
            if m:
                j = i - 1   # 它是哪个属性的: 往上找头一个比它浅的那一行(var hp: int:)
                while j >= 0 and (not M[j].strip() or self.depths[j] > 0 or len(indent_of(M[j])) >= len(ind)):
                    j -= 1
                var = re.search(r"\bvar\s+([A-Za-z_]\w*)", M[j]) if j >= 0 else None
                rest = line[m.end():]
                i = self._add("%s%s.%s" % (scope, var.group(1) if var else "?", m.group(2)), i, i, m.end() - 1, bool(rest.strip()), ind, in_func) + 1
                continue
            m = CLASS.match(line)
            if m:
                stack.append((ind, m.group(1)))
            i += 1
        # 类层面的声明: 不在函数里的那些行一条一条分开(只有注解的行属于下面那一条)
        stack, open_ = [], {}
        for i in range(n):
            line = M[i]
            if not line.strip() or self.depths[i] > 0 or in_func[i]:
                continue
            ind = indent_of(line)
            while stack and not deeper(ind, stack[-1][0]):
                stack.pop()
            scope = tuple(name for _i, name in stack)
            cur = open_.get(scope)
            attached = cur is not None and cur[3] == ind and ANNOT.match(M[cur[2]])   # 上一行只是一个注解: 这一行接着它
            if cur is None or cur[3] != ind or self.depths[i] == 0 and not attached:
                if cur is not None:
                    self.decls[".".join(scope + (cur[0],))] = tidy(M[cur[1]:cur[2] + 1])
                cur = [None, i, i, ind]
                open_[scope] = cur
            else:
                cur[2] = i
            if cur[0] is None and not ANNOT.match(line):
                cur[0] = _decl_name(line.strip())
            m = CLASS.match(line)
            if m:
                stack.append((ind, m.group(1)))
        for scope, cur in open_.items():
            if cur[0] is None:
                cur[0] = "@ " + M[cur[1]].strip()
            self.decls[".".join(scope + (cur[0],))] = tidy(M[cur[1]:cur[2] + 1])
        # 懒加载: 哪些函数里有 res:// 的字面量(加载器), 它把读进来的东西放进哪个类层面的变量
        inside = [False] * n
        for a, b in self.spans.values():
            inside[a:b + 1] = [True] * (b - a + 1)
        self.class_lits = LIT.findall(ALIAS.sub("", "\n".join(self.R[i] for i in range(n) if not inside[i])))   # 函数外面的(preload 的常量除外)
        self.var_names = {name.rsplit(".", 1)[-1] for name, text in self.decls.items()
                          if re.search(r"\bvar\s+%s\b" % re.escape(name.rsplit(".", 1)[-1]), text)}
        store = re.compile(r"\b(%s)\s*(?:\[[^\]]*\])?\s*=[^=]" % "|".join(sorted(map(re.escape, self.var_names)))) if self.var_names else None
        self.loaders = {}
        for qual in self.funcs:
            if self.literals(qual):   # 赋值给类层面变量的那些名字(读进来的东西放的地方)
                self.loaders[qual] = set(store.findall(self.funcs[qual])) if store else set()

    @property
    def vars(self):
        """类层面的变量名"""
        return self.var_names

    def touches(self, qual, loader):
        """进了 qual 这个函数的测试, 依不依赖 loader 读进来的东西: loader 自己、提到过它放进的那个变量的、调用了这些函数的(一路传上去)"""
        if loader not in self._touch:
            base = {loader} | {q for q in self.funcs if self.loaders[loader] & self.tokens(q)}
            grown = True
            while grown:   # 调用了(会读到的)函数的也算: 不带点的调用和 self.x(—别的对象上的同名方法分不清, 多算不要紧
                grown = False
                for q in self.funcs:
                    if q not in base and self.calls(q) & base:
                        base.add(q)
                        grown = True
            self._touch[loader] = base
        return qual in self._touch[loader]

    def calls(self, qual):
        """这个函数里不带点调用的名字和 self.x(里的 x)"""
        if qual not in self._call:
            code = self.funcs[qual]
            self._call[qual] = set(re.findall(r"(?<![\w.])(\w+)\(", code)) | set(re.findall(r"\bself\.(\w+)\(", code))
        return self._call[qual]

    @property
    def cls(self):
        m = re.match(r"class_name\s+(\w+)", self.decls.get("class_name", ""))
        return m.group(1) if m else None

    @property
    def parent(self):
        """父类: res:// 路径或者类名(认不认得看 Index); 没有是 None"""
        m = re.match(r'extends\s+(.+)', self.decls.get("extends", ""))
        if not m:
            return None
        name = m.group(1).strip()
        if name.startswith('"'):
            p = name.strip('"')
            return p if p.startswith("res://") else "res://" + os.path.normpath(os.path.join(os.path.dirname(self.path), p)).replace(os.sep, "/")
        return name

    @property
    def aliases(self):
        """const X := preload("res://...") / const X := "res://...": X 指到哪儿"""
        return dict(ALIAS.findall(self.raw))

    def literals(self, qual=None):
        """res:// 的字面量: 整个文件的, 或者某一个函数里的。函数里 const X := "res://..." 的路径常量, 不带点地用到 X 的地方也算它(带 X. 的看不出是谁的)"""
        key = qual if qual is not None else "all"
        if key not in self._lit:
            text = self.raw if qual is None else self._own(qual)
            out = LIT.findall(text)
            if qual is not None:
                if self._alias_list is None:
                    self._alias_list = ALIAS.findall(self.raw)
                for name, target in self._alias_list:
                    if target not in out and re.search(r"(?<![\w.])%s\b" % re.escape(name), self.funcs[qual]):
                        out.append(target)
            self._lit[key] = out
        return self._lit[key]

    def _own(self, qual):
        a, b = self.spans[qual]
        return "\n".join(self.R[a:b + 1])

    def tokens(self, qual):
        """这个函数里出现过的所有名字(字符串里的也算: 按名字 connect / get 的那种)"""
        if qual not in self._tok:
            self._tok[qual] = set(re.findall(r"\w+", self._own(qual)))
        return self._tok[qual]

    def dotted(self, qual):
        """这个函数里点号后面跟着的名字(别人的成员: x.hp、Player.MAX_HP)"""
        if qual not in self._dot:
            self._dot[qual] = set(re.findall(r"\.([A-Za-z_]\w*)", self._own(qual)))
        return self._dot[qual]


def func_id(path, qual):
    """一个"脚本:函数"一个固定的编号(按名字哈希出来的 52 位整数): 各个文件各编各的、不相撞, 原文没变插好的那份缓存就还能用"""
    return int(hashlib.sha1(("%s:%s" % (path, qual)).encode("utf-8")).hexdigest()[:13], 16)


def instrument(sc):
    """给每个函数的开头插一句记录。返回 (插好的文本, {编号: 函数名})。这份读不动就别插"""
    if sc.bad:
        raise ValueError(sc.bad[0])
    out, ids, prev = [], {}, 0
    lines = sc.src.split("\n")
    for qual, start, hl, cp, single, bindent in sc.order:
        out += lines[prev:hl]
        line = lines[hl]
        fid = func_id(sc.path, qual)
        if single:   # 函数体就在签名这一行: 挪到下一行去
            out.append(line[:cp + 1])
            out.append(bindent + STMT % fid)
            out.append(bindent + line[cp + 1:].lstrip())
        else:
            out.append(line)
            out.append(bindent + STMT % fid)
        ids[fid] = qual
        prev = hl + 1
    out += lines[prev:]
    return "\n".join(out), ids


def diff(old, new):
    """同一个脚本的两个版本差在哪: (整个文件都变过, 变了的函数, 变了的类层面的声明)。有一份读不动 / 没了 = 整个变过"""
    if old is None or new is None or old.bad or new.bad:
        return True, set(), set()
    funcs = {q for q in set(old.funcs) | set(new.funcs) if old.funcs.get(q) != new.funcs.get(q)}
    decls, whole = set(), False
    for name in set(old.decls) | set(new.decls):
        if old.decls.get(name) == new.decls.get(name):
            continue
        last = name.rsplit(".", 1)[-1]
        if last in ("extends", "class_name") or last.startswith("@ ") or last.startswith("class "):
            whole = True
        else:
            decls.add(last)
    return whole, funcs, decls


# ---------------------------------------------------------------- 现在的树
class Index:
    """现在这棵树: 哪些文件算数、每个脚本读出来的结构、类名 / 别名指到哪儿、自动加载有哪几个"""

    def __init__(self):
        listed = git_paths("ls-files", "-co", "--exclude-standard", "-z")
        self.files = sorted({p for p in listed or [] if kind(p) is not None})
        self._scripts = {p: None for p in self.files if kind(p) == "script"}
        self.classes, self.aliases, self.autoloads = {}, {}, []
        self._text = {}
        for path in self._scripts:
            sc = self.script(path)
            if sc is None:
                continue
            if sc.cls:
                self.classes[sc.cls] = path
            for name, target in sc.aliases.items():
                self.aliases.setdefault(name, []).append((path, target))
        proj = self.text(PROJECT) or ""
        self.autoloads = [m.group(1)[6:] for m in re.finditer(r'^\w+="\*(res://[^"]+)"', proj, re.M)]

    def script(self, path):
        """这个脚本的 Script(没有了这个文件是 None)"""
        if path not in self._scripts:
            if kind(path) != "script" or not os.path.isfile(os.path.join(ROOT, path)):
                return None
            self._scripts[path] = None
        if self._scripts[path] is None:
            self._scripts[path] = Script(path, read(os.path.join(ROOT, path)))
        return self._scripts[path]

    def text(self, path):
        if path not in self._text:
            full = os.path.join(ROOT, path)
            self._text[path] = read(full) if kind(path) == "text" and os.path.isfile(full) else ""
        return self._text[path]

    def literals(self, path):
        return LIT.findall(self.script(path).raw if kind(path) == "script" else self.text(path))

    def ancestors(self, path):
        """父类、父类的父类……的文件"""
        out, seen = [], set()
        while True:
            parent = self.script(path).parent if self.script(path) else None
            path = parent[6:] if parent and parent.startswith("res://") else self.classes.get(parent)
            if not path or path in seen or self.script(path) is None:
                return out
            seen.add(path)
            out.append(path)

    def mentioners(self, name, path):
        """能读到 path 这个脚本里叫 name 的类层面声明的函数: 本脚本和它的子类里的函数提到了它(不带点), 别处的提到了 .name。
        返回 {"脚本:函数"}"""
        own = {path} | {p for p in self._scripts if path in self.ancestors(p)}
        out = set()
        for p in self._scripts:
            sc = self.script(p)
            if sc is None:
                continue
            for qual in sc.funcs:
                if (p in own and name in sc.tokens(qual)) or name in sc.dotted(qual):
                    out.add(p + ":" + qual)
        return out


def lit_deps(lit):
    """一个 res:// 字面量依赖什么(路径不带前缀, 同 git diff 出来的): [(路径, None)] 是那一个文件,
    [(前缀, 后缀)] 是一个目录 / 带占位的(%s.tscn 是这个目录里所有 .tscn)"""
    lit = lit[6:]
    m = PLACE.search(lit)
    if m:
        return [(lit[:lit.rfind("/", 0, m.start()) + 1], lit[m.end():])]
    if lit.endswith("/") or os.path.isdir(os.path.join(ROOT, lit)):
        return [(lit.rstrip("/") + "/", "")]
    return [(lit, None)]


class Deps:
    """一个测试依赖的东西: files 是具体的文件(数据 / 场景 / 着色器 / 图……), dirs 是 (前缀, 后缀), whole 是整个都算的脚本,
    funcs 是 {脚本: 进过的函数}"""

    def __init__(self):
        self.files, self.dirs, self.whole, self.funcs = set(), [], set(), {}

    def has(self, path):
        return path in self.files or any(path.startswith(pre) and path.endswith(suf) for pre, suf in self.dirs)


def expand(hits, index):
    """一个测试进过的函数 -> 它依赖什么"""
    deps = Deps()
    todo_scripts, todo_files = [], []

    def add(lit, direct):
        for target, suffix in lit_deps(lit):
            if suffix is None:   # 那一个文件
                k = kind(target)
                if k == "script":
                    if direct:   # 测试 / 游戏代码里写着要加载的脚本: 整个都算。场景引用到的脚本不算(它的函数进过才算)
                        deps.whole.add(target)
                        todo_scripts.append(target)
                elif k:
                    deps.files.add(target)
                    todo_files.append(target)
            elif (target, suffix) not in deps.dirs:
                deps.dirs.append((target, suffix))

    for hit in set(hits):
        path, qual = hit.rsplit(":", 1)
        sc = index.script(path)
        if sc is None or qual not in sc.funcs:
            continue
        deps.funcs.setdefault(path, set()).add(qual)
        if is_test_script(path):   # 测试只算它进过的那些函数里的字面量(整个文件的话, 哪个测试都依赖所有被测过的图)
            lits = sc.literals(qual)
        else:
            # 别的脚本: 开头的预热替它们把数据表读进来了, 所以进了"会读到加载器放进来的东西"的函数也算依赖加载器的字面量;
            # 别的字面量只看进过的函数; 函数外面的(preload 的成员)是生成实例的时候加载的, 进过这个脚本就算
            lits = sc.literals(qual) + sc.class_lits + [lit for loader in sc.loaders if loader != qual and sc.touches(qual, loader) for lit in sc.literals(loader)]
        for lit in lits:
            add(lit, True)
        for name in sc.dotted(qual):   # X.PATH: 别的类的常量里写的路径(同名的都算: 看不出点号前面是谁)
            for other, lit in index.aliases.get(name, ()):
                if other != path:
                    add(lit, True)
    seen_s, seen_f = set(), set()
    while todo_scripts or todo_files:
        while todo_scripts:   # 整个都算的脚本: 它的字面量(数据表、场景……)也算
            path = todo_scripts.pop()
            if path not in seen_s:
                seen_s.add(path)
                if index.script(path) is not None:
                    for lit in index.literals(path):
                        add(lit, True)
        while todo_files:     # 数据表 / 场景 / 着色器: 它们引用到的图、场景、着色器跟着算(场景引用到的脚本不算)
            path = todo_files.pop()
            if path not in seen_f:
                seen_f.add(path)
                for lit in index.literals(path):
                    add(lit, False)
    return deps


# ---------------------------------------------------------------- 和上一次追踪时的树比
def capture_state():
    """现在的树: {"head": 提交, "dirty": {没提交 / 没入库的文件: 内容的 sha1}}。没提交的脚本的原文顺手存一份(算哪些函数变了要和它比)"""
    head = git("rev-parse", "HEAD")
    if head is None:
        return None
    dirty = {}
    listed = git_paths("diff", "--name-only", "-z", "--no-renames", "HEAD")
    untracked = git_paths("ls-files", "-o", "--exclude-standard", "-z")
    for path in set(listed or []) | set(untracked or []):
        if kind(path) is None:
            continue
        full = os.path.join(ROOT, path)
        if not os.path.isfile(full):
            continue   # 删了的
        data = open(full, "rb").read()
        dirty[path] = sha(data)
        if kind(path) == "script":
            os.makedirs(BLOB_DIR, exist_ok=True)
            blob = os.path.join(BLOB_DIR, dirty[path])
            if not os.path.exists(blob):
                with open(blob, "wb") as f:
                    f.write(data)
    return {"head": head.strip(), "dirty": dirty}


def changed_since(base):
    """上一次追踪之后哪些文件变了。当时和提交里一样、现在不一样了的(或者新加的)算; 当时就没提交 / 没入库的按内容比——和存下来的内容
    不一样了才算(后来又改回提交时候的样子的也算变了)。基准的提交没了返回 None"""
    if not base.get("head") or git("cat-file", "-e", base["head"] + "^{commit}") is None:
        return None
    listed = git_paths("diff", "--name-only", "-z", "--no-renames", base["head"])
    if listed is None:
        return None
    dirty = base.get("dirty", {})
    untracked = git_paths("ls-files", "-o", "--exclude-standard", "-z") or []
    out = set()
    for path in {p for p in listed + untracked if kind(p) is not None} | set(dirty):
        full = os.path.join(ROOT, path)
        if path not in dirty or not os.path.isfile(full) or sha(open(full, "rb").read()) != dirty[path]:
            out.add(path)
    return out


def base_text(path, base):
    """追踪那一刻这个脚本的原文: 当时没提交的读存下来的那一份, 别的读基准提交里的。找不到是 None"""
    blob = base.get("dirty", {}).get(path)
    if blob is not None:
        full = os.path.join(BLOB_DIR, blob)
        return read(full) if os.path.isfile(full) else None
    return git("show", "%s:%s" % (base["head"], path))


def script_change(path, base, index, cache):
    """这个脚本和追踪那一刻比差在哪: (整个变过, 变了的函数, 变了的声明)"""
    key = (json.dumps(base, sort_keys=True), path)
    if key not in cache:
        old = base_text(path, base)
        cache[key] = diff(Script(path, old) if old is not None else None, index.script(path))
    return cache[key]


class Mapping:
    """{测试名: 上一次追踪时的树 + 进过的函数}, 按工程各存一份"""

    def __init__(self, names=()):
        os.makedirs(MAP_DIR, exist_ok=True)
        self.key = sha(ROOT.encode("utf-8"))[:12]
        self.path = os.path.join(MAP_DIR, "map_%s.json" % self.key)
        self.bases, self.tests, self.untraced = [], {}, []
        self._head = None
        try:
            with open(self.path, encoding="utf-8") as f:
                data = json.load(f)
            if isinstance(data.get("tests"), dict) and isinstance(data.get("bases"), list):
                self.bases = [b for b in data["bases"] if isinstance(b, dict) and isinstance(b.get("dirty", {}), dict)]
                self.tests = {n: e for n, e in data["tests"].items() if isinstance(e, dict) and isinstance(e.get("hits"), list)
                              and isinstance(e.get("base"), int) and 0 <= e["base"] < len(self.bases)}
                self.untraced = [p for p in data.get("untraced", []) if isinstance(p, str)]
                self._head = data.get("git_head")
        except (OSError, ValueError):
            pass
        self.names = list(names)

    def complete(self):
        return bool(self.names) and all(n in self.tests for n in self.names)

    def record(self, name, hits, state, replace=False):
        if state not in self.bases:
            self.bases.append(state)
        old = [] if replace else self.tests.get(name, {}).get("hits", [])
        self.tests[name] = {"base": self.bases.index(state), "hits": sorted(set(old) | set(hits))}

    def save(self):
        used = {b["dirty"].get(p) for b in self.bases for p in b["dirty"] if kind(p) == "script"}
        if os.path.isdir(BLOB_DIR):
            for blob in os.listdir(BLOB_DIR):
                if len(blob) == 40 and blob not in used:
                    os.remove(os.path.join(BLOB_DIR, blob))
        data = {"updated": time.strftime("%Y-%m-%d %H:%M:%S"), "git_head": git("rev-parse", "HEAD"), "bases": self.bases,
                "untraced": self.untraced, "tests": self.tests}
        tmp = self.path + ".tmp"
        with open(tmp, "w", encoding="utf-8") as f:
            json.dump(data, f, sort_keys=True)
        os.replace(tmp, self.path)


def global_deps(index, mapping):
    """所有测试都依赖的文件, 和测试文件里没有哪个测试进过的函数(开头的预热那种架子): {"文件:函数"}"""
    files = {PROJECT, TEST_SCENE} | set(index.autoloads) | set(mapping.untraced)
    harness = set()
    if mapping.complete():
        hit = {h for e in mapping.tests.values() for h in e["hits"]}
        for path in sorted(index.files):
            sc = index.script(path) if is_test_script(path, True) else None
            if sc is not None:
                harness |= {path + ":" + q for q in sc.funcs if not q.startswith("_test_") and path + ":" + q not in hit}
    return files, harness


def select(names, mapping, index):
    """哪些测试要跑: [(测试名, 原因)], 照 names 的次序。没追踪过的全要跑"""
    out, cache, changes = [], {}, {}
    gfiles, harness = global_deps(index, mapping)
    for name in names:
        entry = mapping.tests.get(name)
        if entry is None:
            out.append((name, "还没追踪过"))
            continue
        bi = entry["base"]
        base = mapping.bases[bi]
        if bi not in cache:
            cache[bi] = changed_since(base)
        changed = cache[bi]
        if changed is None:
            out.append((name, "上一次追踪时的提交没了"))
            continue
        changed = sorted(p for p in changed if kind(p) is not None)
        if not changed:
            continue
        reason = _depends(entry["hits"], changed, base, index, gfiles, harness, changes)
        if reason:
            out.append((name, reason))
    return out


def _depends(hits, changed, base, index, gfiles, harness, changes):
    hit_set = set(hits)
    for path in changed:
        if path in gfiles:
            return path
    deps = expand(hits, index)
    for path in changed:
        if deps.has(path):
            return path
    for path in sorted({h.rsplit(":", 1)[0] for h in harness}):   # 某个测试文件里没有哪个测试进过的函数(架子): 改了它所有测试都重跑
        if path not in changed:
            continue
        whole, funcs, _decls = script_change(path, base, index, changes)
        both = sorted(q for q in funcs if path + ":" + q in harness)
        if both or whole and path in deps.funcs:
            return "%s: %s" % (path, both[0] if both else "(整个文件)")
    for path in changed:
        if kind(path) != "script":
            continue
        whole, funcs, decls = script_change(path, base, index, changes)
        if path in deps.whole:   # 写着要加载的脚本: 改哪儿都算
            return path
        if path in deps.funcs and whole:
            return path + "(整个文件)"
        both = sorted(deps.funcs.get(path, set()) & funcs)
        if both:
            return "%s: %s" % (path, both[0] + (" 等 %d 个" % len(both) if len(both) > 1 else ""))
        for name in sorted(decls):   # 类层面的声明: 进过"提到过这个名字的函数"的测试都算, 那个函数在哪个文件里都一样
            if hit_set & index.mentioners(name, path):
                return "%s: %s" % (path, name)
    return None


# ---------------------------------------------------------------- 拷一份、插记录
class Locked:
    """拷出来的那一份工程同时只能有一拨测试在用"""

    def __init__(self):
        os.makedirs(MAP_DIR, exist_ok=True)
        self.f = open(os.path.join(MAP_DIR, "lock"), "w")

    def __enter__(self):
        try:
            fcntl.flock(self.f, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except OSError:
            note("另一拨追踪测试还在跑, 等它")
            fcntl.flock(self.f, fcntl.LOCK_EX)
        return self

    def __exit__(self, *_):
        fcntl.flock(self.f, fcntl.LOCK_UN)
        self.f.close()


def sync_scratch(index, mapping):
    """把工程拷到 COPY_DIR, 脚本换成插了记录的那一份, 追踪器注册成第一个自动加载。返回编号表 {编号: "脚本:函数"};
    没追踪成的脚本(读不动 / 插不了)留在 mapping.untraced 里——所有测试都当依赖它"""
    if shutil.which("rsync") is None:
        sys.exit(PREFIX + "找不到 rsync(拷一份工程要用它)")
    os.makedirs(COPY_DIR, exist_ok=True)
    os.makedirs(INSTR_DIR, exist_ok=True)
    subprocess.run(["rsync", "-a", "--delete", "--exclude=.git/", ROOT + os.sep, COPY_DIR + os.sep], check=True)
    table, untraced = {}, []
    for path in sorted(index._scripts):
        if path == TRACE_SCRIPT:
            continue
        sc = index.script(path)
        if sc is None:
            continue
        if sc.bad:
            untraced.append(path)
            note("读不动, 不插记录(所有测试都当依赖它): %s" % sc.bad[0])
            continue
        key = sha(sc.src.encode("utf-8"))
        text_file, ids_file = (os.path.join(INSTR_DIR, key + ext) for ext in (".txt", ".ids"))
        try:
            ids = None
            if os.path.exists(ids_file):
                try:
                    with open(ids_file, encoding="utf-8") as f:
                        ids = json.load(f)
                except ValueError:
                    pass
            if not isinstance(ids, dict) or not os.path.exists(text_file):
                text, ids = instrument(sc)
                with open(text_file, "w", encoding="utf-8") as f:
                    f.write(text)
                with open(ids_file, "w", encoding="utf-8") as f:
                    json.dump(ids, f)
            shutil.copyfile(text_file, os.path.join(COPY_DIR, path))
        except (ValueError, KeyError, OSError) as e:
            untraced.append(path)
            note("插不了记录(所有测试都当依赖它): %s: %s" % (path, e))
            continue
        table.update({int(fid): path + ":" + qual for fid, qual in ids.items()})
    proj = os.path.join(COPY_DIR, PROJECT)
    with open(proj, encoding="utf-8") as f:
        lines = f.read().split("\n")
    if TRACE + "=" in lines:
        pass
    elif "[autoload]" in lines:   # 排在第一个(已经有的让到它后面): 别的自动加载初始化的时候进到的函数也要记得上
        at = len(lines) - 1 - lines[::-1].index("[autoload]")
        while at + 1 < len(lines) and not lines[at + 1].strip():
            at += 1
        lines.insert(at + 1, AUTOLOAD.rstrip("\n"))
    else:
        lines += ["", "[autoload]", "", AUTOLOAD.rstrip("\n")]
    with open(proj, "w", encoding="utf-8") as f:
        f.write("\n".join(lines))
    mapping.untraced = sorted(set(untraced))
    return table


def hit_names(table, ids):
    """一行 TRACE 里的编号 -> 脚本:函数(编号表里没有的不要)"""
    return [table[i] for i in ids if i in table]


# ---------------------------------------------------------------- 给人看的
def why(names, mapping, index):
    """打印这几个测试依赖什么"""
    for name in names:
        entry = mapping.tests.get(name)
        if entry is None:
            print("%s: 还没追踪过" % name)
            continue
        base = mapping.bases[entry["base"]]
        changed = changed_since(base)
        deps = expand(entry["hits"], index)
        by_file = {}
        for hit in entry["hits"]:
            by_file.setdefault(hit.rsplit(":", 1)[0], []).append(hit.rsplit(":", 1)[1])
        print("%s: 上一次追踪时 %s %s; 之后变过的文件 %s" % (name, base["head"][:10], "(当时有 %d 个没提交)" % len(base["dirty"]) if base["dirty"] else "",
                                                         "全都算(提交没了)" if changed is None else "%d 个" % len(changed)))
        for path in sorted(by_file):
            tag = "(整个都算) " if path in deps.whole else ""
            print("  进过的函数 %s%s: %s" % (tag, path, ", ".join(sorted(by_file[path]))[:200]))
        for path in sorted(deps.whole - set(by_file)):
            print("  整个都算 %s" % path)
        for path in sorted(deps.files):
            print("  文件 %s" % path)
        for pre, suf in sorted(deps.dirs):
            print("  目录 %s*%s" % (pre, suf))


def main():
    import argparse
    parser = argparse.ArgumentParser(description="按改动选测试(见文件头); 平时用 tools/run_tests.py --affected, 这里只是看")
    parser.add_argument("--why", nargs="+", metavar="TEST", help="这几个测试依赖什么")
    parser.add_argument("--select", action="store_true", help="现在改完之后要跑哪些测试、为什么")
    args = parser.parse_args()
    sys.path.insert(0, HERE)
    import run_tests
    with open(os.path.join(ROOT, TESTS), encoding="utf-8") as f:
        names = [n for _, ns in run_tests.read_suite(f.read(), run_tests.test_sources()) for n in ns]
    mapping = Mapping(names)
    index = Index()
    if args.select:
        for name, reason in select(names, mapping, index):
            print("%s\t%s" % (name, reason))
    for name in args.why or []:
        if name in mapping.tests:
            why([name], mapping, index)
        else:
            print("%s: 还没追踪过" % name)
    return 0


if __name__ == "__main__":
    sys.exit(main())
