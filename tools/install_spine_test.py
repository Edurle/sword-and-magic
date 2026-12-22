#!/usr/bin/env python3
"""install_spine.py 的测试: 不联网、不碰真的 addons/——把它读到内存里, 目录都指到临时文件夹, 拿一个假包试:
挑成员(只要 bin/ 下面的)、认本机的 Godot 版本、按包名认版本、核对 SHA-256、解压、重复装不重装、--force、协议文本跟过去,
和几种写错都是一句干净的报错(退出码 2)、什么都不落下。
用法: python3 tools/install_spine_test.py [install_spine.py 的路径]   (不给就是同目录的那一份; 临时文件放系统临时目录, 跑完删掉)"""
import contextlib
import hashlib
import importlib.util
import io
import os
import shutil
import subprocess
import sys
import tempfile
import time
import zipfile

HERE = os.path.dirname(os.path.abspath(__file__))
PASSED = []
COUNT = [0]


def check(name, ok):
    PASSED.append((name, bool(ok)))
    print("%s %s" % ("PASS" if ok else "FAIL", name))


def load(path):
    spec = importlib.util.spec_from_file_location("install_spine_under_test", path)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def fake_godot(version):
    """替掉 subprocess.run: 问 --version 回 version; version 是 None = 本机没有 godot"""
    def run(args, **kwargs):
        if version is None:
            raise OSError("godot: not found")
        return subprocess.CompletedProcess(args, 0, version, "")
    return run


def make_zip(path, files):
    """files: {包里的路径: 内容}; 目录项(entries 以 / 结尾的)写不进去, zipfile 不收, 用一个真文件夹也不影响"""
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with zipfile.ZipFile(path, "w") as z:
        for name, data in files.items():
            z.writestr(name, data)


def sha256_of(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        h.update(f.read())
    return h.hexdigest()


GOOD = {
    "LICENSE.txt": "Spine Runtimes License",
    "bin/spine_godot_extension.gdextension": "[configuration]\nentry_symbol = \"spine_godot_init\"",
    "bin/x86_64/libspine_godot.so": "fake library",
    "bin/sub/a.txt": "nested",
    "../evil.txt": "escaped",
    "/abs/evil.txt": "absolute",
}


def main():
    script = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, "install_spine.py")
    started = time.time()
    work = tempfile.mkdtemp(prefix="install_spine_test_")


    def at(*parts):
        return os.path.join(work, *parts)


    real = load(script)                                                   # 没动过的那一份: 只看常量
    mod = load(script)                                                    # 改过的那一份: 跑的都是它
    root = at("repo")
    os.makedirs(root)
    mod.ROOT = root
    mod.DEST = os.path.join(root, "addons", "spine_godot")
    mod.LICENSE = os.path.join(root, "licenses", "SpineRuntimesLicense.txt")
    mod.CACHE = at("cache")
    mod.DEFAULT_GODOT = "4.7.2-stable"


    def write_license(text="Spine Runtimes License\n"):
        os.makedirs(os.path.dirname(mod.LICENSE), exist_ok=True)
        with open(mod.LICENSE, "w", encoding="utf-8") as f:
            f.write(text)


    def run_main(*args):
        """跑 main(argv), 返回 (退出码, stdout, stderr); 它的 print 和报错都收进来"""
        out, err = io.StringIO(), io.StringIO()
        code = 0
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            try:
                mod.main(list(args))
            except SystemExit as e:
                code = e.code if isinstance(e.code, int) else 1
                err.write(str(e.code) if not isinstance(e.code, int) else "")
        return code, out.getvalue(), err.getvalue()


    def refused(result, needle):
        return result[0] == 2 and needle in result[2] and "Traceback" not in result[2]


    def installed(*parts):
        return os.path.isfile(os.path.join(mod.DEST, *parts))


    def no_dest():
        return not os.path.exists(mod.DEST)


    name = mod.package_name("4.7.2-stable")
    good_zip = at("pkg", name)
    make_zip(good_zip, GOOD)
    good_sha = sha256_of(good_zip)
    mod.KNOWN = {"4.7.2-stable": good_sha, "4.6.3-stable": "1" * 64}

    # ---------------------------------------------------------------- 只认 4.7.2、装到 addons/spine_godot(不入库)
    check("核对过的包只有 Godot 4.7.2 的那一个, SHA-256 是 64 位十六进制", list(real.KNOWN) == ["4.7.2-stable"] and len(real.KNOWN["4.7.2-stable"]) == 64
          and all(c in "0123456789abcdef" for c in real.KNOWN["4.7.2-stable"]))
    check("装到 addons/spine_godot, 这个目录在 .gitignore 里(仓库是公开的, 运行库不入库)",
          os.path.basename(real.DEST) == "spine_godot" and os.path.basename(os.path.dirname(real.DEST)) == "addons"
          and "/addons/spine_godot/" in open(os.path.join(real.ROOT, ".gitignore"), encoding="utf-8").read())
    check("协议文本在仓库里 licenses/SpineRuntimesLicense.txt, 内容是 Spine Runtimes License",
          os.path.isfile(real.LICENSE) and "Spine Runtimes License" in open(real.LICENSE, encoding="utf-8").read())

    # ---------------------------------------------------------------- 挑成员: 只要 bin/ 下面的
    members = mod.members_of(good_zip)
    check("包里只解压 bin/ 下面的: 原样留在 bin/ 里(.gdextension 里各平台的库写的是相对它自己的路径)",
          sorted(rel for _, rel in members) == ["bin/spine_godot_extension.gdextension", "bin/sub/a.txt", "bin/x86_64/libspine_godot.so"]
          and all(name == rel for name, rel in members))
    check("夹着 .. 的 / 绝对路径的 / 不在 bin/ 下面的成员不要", all("evil" not in rel and "LICENSE" not in rel for _, rel in members))

    # ---------------------------------------------------------------- 认本机的 Godot 版本
    mod.subprocess.run = fake_godot("4.7.2.stable.official.9dc99e4a3\n")
    check("godot --version 是 4.7.2.stable.official.xxxx -> 4.7.2-stable", mod.detect_godot() == "4.7.2-stable")
    mod.subprocess.run = fake_godot("4.8.dev.custom")
    check("不是 stable 的不认", mod.detect_godot() == "")
    mod.subprocess.run = fake_godot("4.7")
    check("写得不像版本号的不认", mod.detect_godot() == "")
    mod.subprocess.run = fake_godot(None)
    check("本机没有 godot 是空串", mod.detect_godot() == "")
    check("包名 / 地址按 Spine 4.3 + Godot 版本拼", mod.package_name("4.7.2-stable") == "spine-godot-extension-4.3-4.7.2-stable.zip"
          and mod.package_url("4.7.2-stable") == "https://spine-godot.s3.eu-central-1.amazonaws.com/4.3/4.7.2-stable/spine-godot-extension-4.3-4.7.2-stable.zip")

    # ---------------------------------------------------------------- 装一个核对过的包
    write_license()
    r = run_main("--zip", good_zip)
    check("--zip 装一个核对过的包: 退出码 0, 说装好了、提醒跑两次 --import",
          r[0] == 0 and "装好了" in r[1] and "--import" in r[1] and "Traceback" not in r[2])
    check("文件解压到 addons/spine_godot/bin/ 下", installed("bin", "spine_godot_extension.gdextension") and installed("bin", "x86_64", "libspine_godot.so")
          and installed("bin", "sub", "a.txt"))
    check("不在 bin/ 下面的 / 想跑出去的成员没落下", not installed("LICENSE.txt") and not installed("evil.txt")
          and not os.path.exists(os.path.join(root, "addons", "evil.txt")) and not os.path.exists(at("repo", "..", "evil.txt")))
    check("协议文本复制成 addons/spine_godot/LICENSE", installed("LICENSE") and open(os.path.join(mod.DEST, "LICENSE"), encoding="utf-8").read() == "Spine Runtimes License\n")
    check("旁边记下包的 SHA-256", open(os.path.join(mod.DEST, ".package-sha256"), encoding="utf-8").read().strip() == good_sha
          and mod.installed_digest() == good_sha)

    # ---------------------------------------------------------------- 重复装 / --force
    lib = os.path.join(mod.DEST, "bin", "x86_64", "libspine_godot.so")
    with open(lib, "w", encoding="utf-8") as f:
        f.write("touched")
    r = run_main("--zip", good_zip)
    print("      (再装一遍: 退出码 %d, 输出 %s)" % (r[0], r[1].strip()))
    check("同一份已经装着、没让重装: 什么都不动(改坏的文件也还是改坏的)", r[0] == 0 and "已经装着" in r[1] and open(lib, encoding="utf-8").read() == "touched")
    r = run_main("--zip", good_zip, "--force")
    check("--force: 重装一遍, 文件回到包里的样子", r[0] == 0 and "装好了" in r[1] and open(lib, encoding="utf-8").read() == "fake library")
    with open(os.path.join(mod.DEST, "stale.txt"), "w", encoding="utf-8") as f:
        f.write("old build")
    r = run_main("--zip", good_zip, "--force")
    check("重装是先删后解: 旧构建里多出来的文件不留下", r[0] == 0 and not installed("stale.txt") and installed("bin", "spine_godot_extension.gdextension"))

    # ---------------------------------------------------------------- 写错的: 一句报错、什么都不落下
    not_spine = at("pkg", name)
    make_zip(not_spine, {"bin/a.txt": "x"})
    with open(os.path.join(mod.DEST, "before.txt"), "w", encoding="utf-8") as f:
        f.write("still here")
    code = 0
    with contextlib.redirect_stderr(io.StringIO()) as err:
        try:
            mod.install(not_spine, "0" * 64, True)
        except SystemExit as e:
            code = e.code if isinstance(e.code, int) else 1
    check("「包里没有 .gdextension」: 拒绝(退出码 2), 已经装着的那份不动",
          code == 2 and "spine_godot_extension.gdextension" in err.getvalue() and installed("before.txt") and installed("bin", "x86_64", "libspine_godot.so"))
    shutil.rmtree(mod.DEST)

    tampered = at("pkg", "tampered-" + name)
    make_zip(tampered, {**GOOD, "bin/x86_64/libspine_godot.so": "something else"})
    r = run_main("--zip", tampered)
    check("「SHA-256 对不上」: 拒绝、不装", refused(r, "SHA-256") and no_dest())

    unknown = at("pkg", mod.package_name("4.9.0-stable"))
    make_zip(unknown, GOOD)
    mod.subprocess.run = fake_godot(None)
    r = run_main("--zip", unknown)
    check("「Godot 4.9.0 的包还没有核对过」: 拒绝、不装", refused(r, "4.9.0-stable") and "KNOWN" in r[2] and no_dest())

    other = at("pkg", mod.package_name("4.6.3-stable"))
    make_zip(other, GOOD)
    r = run_main("--zip", other)
    check("包名里写着别的核对过的版本: 按包名认版本(本机问不到 godot 也一样), 对不上就拒绝", refused(r, "SHA-256") and no_dest())

    for args, needle in [(("--zip",), "不认识的参数"), (("--nope",), "不认识的参数"), (("--zip", good_zip, "--nope"), "不认识的参数")]:
        r = run_main(*args)
        check("「%s」: 拒绝" % needle, refused(r, needle) and no_dest())

    # ---------------------------------------------------------------- 不给 --zip: 按本机的版本找缓存 / 下载
    downloads = []


    def fake_download(url, to):
        downloads.append(url)
        make_zip(to, GOOD)


    mod.download = fake_download
    mod.subprocess.run = fake_godot("4.7.2.stable.official.9dc99e4a3")
    r = run_main()
    cached = os.path.join(mod.CACHE, name)
    check("没给 --zip: 本机是 4.7.2 -> 缓存里没有就从官方的地址下载, 核对后装上",
          r[0] == 0 and downloads == [mod.package_url("4.7.2-stable")] and os.path.isfile(cached) and installed("bin", "spine_godot_extension.gdextension"))
    r = run_main()
    check("缓存里有了: 不再下载, 已经装着的也不重装", r[0] == 0 and len(downloads) == 1 and "已经装着" in r[1])
    shutil.rmtree(mod.DEST)
    r = run_main()
    check("装过的目录没了、缓存还在: 不下载, 从缓存装", r[0] == 0 and len(downloads) == 1 and installed("bin", "spine_godot_extension.gdextension"))

    mod.subprocess.run = fake_godot(None)
    shutil.rmtree(mod.DEST)
    r = run_main()
    check("问不到本机的 godot: 先按默认的 4.7.2 算(说一句), 照常装", r[0] == 0 and "问不到" in r[1] and installed("bin", "spine_godot_extension.gdextension"))

    # 缓存里的包坏了: 不重新下载, 核对不过就拒绝
    shutil.rmtree(mod.DEST)
    with open(cached, "wb") as f:
        f.write(b"broken")
    r = run_main()
    check("缓存里的包坏了: SHA-256 对不上, 拒绝、不装(要重下先删掉它)", refused(r, "SHA-256") and no_dest() and len(downloads) == 1)

    # ---------------------------------------------------------------- 下载本身: 带超时; 下不了的不留半截的 .part, 一句干净的报错
    dl = load(script)
    target = at("dl", "pkg.zip")
    seen = []
    real_urlopen = dl.urllib.request.urlopen


    def spy(url, *args, **kwargs):
        seen.append(kwargs.get("timeout"))
        return real_urlopen(url, *args, **kwargs)


    dl.urllib.request.urlopen = spy
    try:
        dl.download("file://" + good_zip, target, timeout=5)
    finally:
        dl.urllib.request.urlopen = real_urlopen
    check("下载: 带超时下完(先写 .part, 下完了改名), 内容和源文件一样", seen == [5] and os.path.isfile(target) and sha256_of(target) == sha256_of(good_zip) and not os.path.exists(target + ".part"))
    target2 = at("dl", "nope.zip")
    dl.urllib.request.urlopen = spy
    code, err = 0, io.StringIO()
    with contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(err):
        try:
            dl.download("file://" + at("no", "such.zip"), target2, timeout=5)
        except SystemExit as e:
            code = e.code if isinstance(e.code, int) else 1
    dl.urllib.request.urlopen = real_urlopen
    check("下载: 打不开地址是退出码 2 + 一句说明(没有 traceback), 不留 .part", code == 2 and "下载不了" in err.getvalue() and "Traceback" not in err.getvalue()
          and not os.path.exists(target2 + ".part") and not os.path.exists(target2))


    def hang(url, *args, **kwargs):
        raise TimeoutError("timed out")


    dl.urllib.request.urlopen = hang
    code, err = 0, io.StringIO()
    with contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(err):
        try:
            dl.download("http://127.0.0.1:9/x.zip", target2, timeout=1)
        except SystemExit as e:
            code = e.code if isinstance(e.code, int) else 1
    dl.urllib.request.urlopen = real_urlopen
    check("下载: 等不到数据(超时)也是退出码 2 + 一句说明, 不留 .part", code == 2 and "timed out" in err.getvalue() and not os.path.exists(target2 + ".part"))
    class Reset:   # 连上了、收了一点就断了的连接
        def __enter__(self):
            return self

        def __exit__(self, *args):
            return False

        def read(self, size=-1):
            raise OSError("connection reset")

    dl.urllib.request.urlopen = lambda url, *args, **kwargs: Reset()
    target3 = at("dl", "reset.zip")
    code, err = 0, io.StringIO()
    with contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(err):
        try:
            dl.download("http://127.0.0.1:9/x.zip", target3, timeout=1)
        except SystemExit as e:
            code = e.code if isinstance(e.code, int) else 1
    dl.urllib.request.urlopen = real_urlopen
    check("下载: 收到一半断了是退出码 2 + 一句说明, 半截的 .part 也删掉", code == 2 and "connection reset" in err.getvalue()
          and not os.path.exists(target3 + ".part") and not os.path.exists(target3))
    was = os.environ.get("XDG_CACHE_HOME")
    os.environ["XDG_CACHE_HOME"] = at("xdg")
    try:
        alt = load(script)
    finally:
        if was is None:
            os.environ.pop("XDG_CACHE_HOME", None)
        else:
            os.environ["XDG_CACHE_HOME"] = was
    check("缓存的包放在 $XDG_CACHE_HOME/sam_spine(没设就是 ~/.cache/sam_spine), 同别的脚本的缓存目录", alt.CACHE == os.path.join(at("xdg"), "sam_spine") and real.CACHE.endswith(os.path.join(".cache", "sam_spine")))

    # ---------------------------------------------------------------- 仓库里没有协议文本时照常装
    os.remove(mod.LICENSE)
    os.remove(cached)
    make_zip(cached, GOOD)
    r = run_main()
    check("仓库里没有协议文本: 照常装, 只是不复制 LICENSE", r[0] == 0 and installed("bin", "spine_godot_extension.gdextension") and not installed("LICENSE"))

    shutil.rmtree(work)
    bad = [n for n, ok in PASSED if not ok]
    print("\n=== %d checks, %d failures === (%d 秒)" % (len(PASSED), len(bad), round(time.time() - started)))
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
