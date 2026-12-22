#!/usr/bin/env python3
"""装 Spine 的运行库(spine-godot 的官方预编译包, 是一个 GDExtension): 下载 -> 核对 SHA-256 -> 解压到 addons/spine_godot/ ->
把协议文本放在它旁边。

运行库不入库(仓库是公开的, 见 .gitignore): 克隆下来之后跑一次这个, 再跑两次 godot --headless --path . --import
(第一次让扩展登记上; 之后新放进来的 Spine 文件第一次导入时图集排在它的图前面, 要第二次才干净)。
没装的时候游戏照跑: 配置里写了 Spine 的报一条、当没写, 退回占位精灵图; 需要运行库的那些测试会跳过。

用法:
    python3 tools/install_spine.py                 按本机的 Godot 版本挑包(下面 KNOWN 里有核对过的 SHA-256 才装)
    python3 tools/install_spine.py --zip 包.zip     用已经下载好的包(同一个规矩核对 SHA-256)
    python3 tools/install_spine.py --force          已经装过也重装一遍
    python3 tools/install_spine_test.py             这个脚本自己的测试(不联网: 拿一个假包试)

包的地址是 spine-godot 官方下载页给的那一种: https://spine-godot.s3.eu-central-1.amazonaws.com/<Spine 版本>/<Godot 版本>-stable/
    spine-godot-extension-<Spine 版本>-<Godot 版本>-stable.zip
版本对应(见 Obsidian 的「调研-Spine骨骼动画接入」): Spine 编辑器 / 导出的数据 / 运行库都锁在同一个大版本.小版本(现在是 4.3);
Godot 只认官方给了构建的那几个版本(现在是 4.6.3 / 4.7.2), 本项目锁定 4.7.2。
"""
import hashlib
import os
import shutil
import subprocess
import sys
import urllib.request
import zipfile

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, ".."))
ADDONS = os.path.join(ROOT, "addons")
DEST = os.path.join(ADDONS, "spine_godot")
LICENSE = os.path.join(ROOT, "licenses", "SpineRuntimesLicense.txt")
CACHE = os.path.join(os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache"), "sam_spine")
DOWNLOAD_TIMEOUT = 60   # 下载等数据的超时秒数(不是整个下载的上限: 一直在来数据就一直下)

SPINE_VERSION = "4.3"
BASE_URL = "https://spine-godot.s3.eu-central-1.amazonaws.com/%s/%%s/spine-godot-extension-%s-%%s.zip" % (SPINE_VERSION, SPINE_VERSION)
## 核对过的包: Godot 版本 -> SHA-256。别的版本的包还没核对过, 不装(下载地址按同样的规律拼, 自己核对之后往这里加一行)
KNOWN = {
    "4.7.2-stable": "4cb9bc6d7bb58e8387cc2b94b0f9ebef0dd03191573b4175fcece62dcdd5920b",  # 2026-11-26 的构建
}
DEFAULT_GODOT = "4.7.2-stable"


def fail(message):
    """一句干净的报错(退出码 2; 不带 traceback)"""
    print(message, file=sys.stderr)
    sys.exit(2)


def package_name(godot):
    return "spine-godot-extension-%s-%s.zip" % (SPINE_VERSION, godot)


def package_url(godot):
    return BASE_URL % (godot, godot)


def version_from_name(file_name):
    """包的文件名 spine-godot-extension-4.3-<Godot 版本>.zip 里写的 Godot 版本; 不是这个名字是空串"""
    base = os.path.basename(file_name)
    head = "spine-godot-extension-%s-" % SPINE_VERSION
    if base.startswith(head) and base.endswith(".zip"):
        return base[len(head):-len(".zip")]
    return ""


def detect_godot():
    """本机的 godot 是哪一版(4.7.2.stable.official.xxxx -> 4.7.2-stable); 问不到是空串"""
    try:
        out = subprocess.run(["godot", "--version"], capture_output=True, text=True, timeout=30).stdout.strip()
    except (OSError, subprocess.SubprocessError):
        return ""
    parts = out.split(".")
    if len(parts) < 4 or parts[3] != "stable":
        return ""
    return "%s.%s.%s-stable" % (parts[0], parts[1], parts[2])


def sha256_of(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for block in iter(lambda: f.read(1 << 20), b""):
            h.update(block)
    return h.hexdigest()


def download(url, to, timeout=DOWNLOAD_TIMEOUT):
    """下载到 to: 先写 .part, 下完了改名。timeout 是等数据的超时秒数; 下不了(打不开 / 断了 / 超时)不留半截的 .part, 一句干净的报错(退出码 2)"""
    os.makedirs(os.path.dirname(to), exist_ok=True)
    print("下载 %s" % url)
    tmp = to + ".part"
    try:
        with urllib.request.urlopen(url, timeout=timeout) as r, open(tmp, "wb") as f:  # noqa: S310 - 地址是自己拼的官方地址
            shutil.copyfileobj(r, f, 1 << 20)
    except (OSError, ValueError) as e:
        try:
            os.remove(tmp)
        except OSError:
            pass
        fail("下载不了 %s: %s" % (url, e))
    os.replace(tmp, to)


def members_of(zip_path):
    """包里要解压的成员 -> 解压到 addons/spine_godot/ 下的相对路径(包里在 bin/ 下面的原样留在 bin/ 下面, 和官方说的一样)。
    夹着 .. 的 / 绝对路径的 / 不在 bin/ 下面的(协议文本、说明)不要"""
    out = []
    with zipfile.ZipFile(zip_path) as z:
        for info in z.infolist():
            name = info.filename
            if name.endswith("/") or ".." in name.split("/") or os.path.isabs(name):
                continue
            parts = name.split("/")
            if parts[0] != "bin" or len(parts) < 2:
                continue
            out.append((name, os.path.join(*parts)))
    return out


def installed_digest():
    """已经装着的是哪一份(旁边的小文件里记着包的 SHA-256); 没装 / 认不出是空串"""
    try:
        with open(os.path.join(DEST, ".package-sha256"), encoding="utf-8") as f:
            return f.read().strip()
    except OSError:
        return ""


def install(zip_path, digest, force=False):
    """把核对过的包解压到 addons/spine_godot/(已经装着同一份、又没让重装就什么都不做)。返回装没装"""
    if installed_digest() == digest and os.path.isdir(os.path.join(DEST, "bin")) and not force:
        print("已经装着这一份了: %s(要重装加 --force)" % os.path.relpath(DEST, ROOT))
        return False
    members = members_of(zip_path)
    if not any(rel.endswith(".gdextension") for _, rel in members):
        fail("%s 里没有 spine_godot_extension.gdextension: 不是 spine-godot 的包" % zip_path)
    if os.path.isdir(DEST):
        shutil.rmtree(DEST)
    os.makedirs(DEST)
    with zipfile.ZipFile(zip_path) as z:
        for name, rel in members:
            target = os.path.join(DEST, rel)
            os.makedirs(os.path.dirname(target), exist_ok=True)
            with z.open(name) as src, open(target, "wb") as dst:
                shutil.copyfileobj(src, dst)
    with open(os.path.join(DEST, ".package-sha256"), "w", encoding="utf-8") as f:
        f.write(digest + "\n")
    # Spine Runtimes License 的 (c): 分发带着运行库的东西要带上协议文本和版权声明
    if os.path.isfile(LICENSE):
        shutil.copyfile(LICENSE, os.path.join(DEST, "LICENSE"))
    print("装好了: %s(%d 个文件)。接着跑两次  godot --headless --path . --import" % (os.path.relpath(DEST, ROOT), len(members)))
    return True


def main(argv):
    godot = ""
    zip_path = ""
    force = False
    i = 0
    while i < len(argv):
        if argv[i] == "--force":
            force = True
        elif argv[i] == "--zip" and i + 1 < len(argv):
            i += 1
            zip_path = argv[i]
        else:
            fail("不认识的参数: %s\n%s" % (argv[i], __doc__))
        i += 1
    if zip_path:
        # 拿到的包是给哪一版 Godot 的: 包的文件名里写着; 名字对不上的按本机那一版算
        godot = version_from_name(zip_path) or detect_godot()
    else:
        godot = detect_godot()
        if godot == "":
            godot = DEFAULT_GODOT
            print("问不到本机的 godot 是哪一版, 先按 %s 算" % godot)
        zip_path = os.path.join(CACHE, package_name(godot))
    if godot not in KNOWN:
        fail("Godot %s 的包还没有核对过 SHA-256(KNOWN 里只有 %s): 自己从 https://esotericsoftware.com/spine-godot 下载、"
             "核对之后往 tools/install_spine.py 的 KNOWN 里加一行" % (godot or "(认不出是哪一版)", " / ".join(KNOWN)))
    if not os.path.isfile(zip_path):
        download(package_url(godot), zip_path)
    digest = sha256_of(zip_path)
    if digest != KNOWN[godot]:
        fail("%s 的 SHA-256 对不上:\n    包里是 %s\n    应该是 %s\n不装。" % (zip_path, digest, KNOWN[godot]))
    install(zip_path, digest, force)


if __name__ == "__main__":
    main(sys.argv[1:])
