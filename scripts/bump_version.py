#!/usr/bin/env python3
"""步迹 StepMark 版本号工具。

三段式语义化版本：大改第一位，中改第二位，小改第三位。
- 大更改（major）：1.2.3 -> 2.0.0
- 中更改（minor）：1.2.3 -> 1.3.0
- 小更改（patch）：1.2.3 -> 1.2.4

用法：
    python scripts/bump_version.py patch
    python scripts/bump_version.py minor
    python scripts/bump_version.py major
    python scripts/bump_version.py set 2.0.0
    python scripts/bump_version.py show
    python scripts/bump_version.py level --message "feat: 新功能"   # 只打印级别
    python scripts/bump_version.py auto --message "feat: 新功能"    # 按提交信息递增

提交信息约定（auto / CI）：
    [major] 或 BREAKING CHANGE      -> major
    [minor] 或 feat:                -> minor
    [patch] 或其他                  -> patch
    [skip version]                  -> 不递增

会同步更新 VERSION 与 project.yml 的 MARKETING_VERSION，并把 CURRENT_PROJECT_VERSION +1。
界面版本号从 Bundle 读取，不需要改 Swift 代码。
"""
import argparse
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
VERSION_FILE = ROOT / "VERSION"
PROJECT_YML = ROOT / "project.yml"

VER_RE = re.compile(r"^(\d+)\.(\d+)\.(\d+)$")


def read_version(yml):
    if VERSION_FILE.exists():
        m = VER_RE.match(VERSION_FILE.read_text(encoding="utf-8").strip())
        if m:
            return tuple(int(x) for x in m.groups())
    m = re.search(r'MARKETING_VERSION:\s*"(\d+)\.(\d+)\.(\d+)"', yml)
    if not m:
        raise SystemExit("找不到版本号：VERSION 与 project.yml 均未提供")
    return tuple(int(x) for x in m.groups())


def classify(message):
    msg = (message or "").lower()
    if "[skip version]" in msg or "skip-version" in msg:
        return "none"
    if "[major]" in msg or "breaking change" in msg or "[大改]" in msg:
        return "major"
    if "[minor]" in msg or "[中改]" in msg or re.search(r"^feat(\([^)]*\))?!?:", msg):
        return "minor"
    return "patch"


def _apply(level, version):
    major, minor, patch = version
    if level == "major":
        return (major + 1, 0, 0)
    if level == "minor":
        return (major, minor + 1, 0)
    return (major, minor, patch + 1)


def write_version(version, yml):
    major, minor, patch = version
    new = f"{major}.{minor}.{patch}"
    VERSION_FILE.write_text(new + "\n", encoding="utf-8")
    yml = re.sub(
        r'(?m)^(\s*MARKETING_VERSION:\s*).*$',
        lambda m: f'{m.group(1)}"{new}"',
        yml,
    )
    yml = re.sub(
        r'(?m)^(\s*CURRENT_PROJECT_VERSION:\s*)"?(\d+)"?\s*$',
        lambda m: f'{m.group(1)}"{int(m.group(2)) + 1}"',
        yml,
    )
    PROJECT_YML.write_text(yml, encoding="utf-8", newline="\n")
    return new


def main():
    parser = argparse.ArgumentParser(description="步迹版本号工具")
    parser.add_argument("action", choices=["major", "minor", "patch", "set", "show", "level", "auto"])
    parser.add_argument("value", nargs="?", help="set 时的新版本号，例如 2.0.0")
    parser.add_argument("--message", "-m", default="", help="提交信息（auto / level 使用）")
    args = parser.parse_args()

    yml = PROJECT_YML.read_text(encoding="utf-8")
    version = read_version(yml)
    current = ".".join(map(str, version))

    if args.action == "show":
        print(current)
        return

    if args.action == "level":
        print(classify(args.message))
        return

    if args.action == "auto":
        level = classify(args.message)
        if level == "none":
            print(f"{current} (版本号保持不变)")
            return
    elif args.action == "set":
        if not args.value or not VER_RE.match(args.value):
            raise SystemExit("用法：python scripts/bump_version.py set X.Y.Z")
        version = tuple(int(x) for x in args.value.split("."))
    else:
        level = args.action
        version = _apply(level, version)

    new = write_version(version, yml)
    print(f"{current} -> {new}")


if __name__ == "__main__":
    main()
