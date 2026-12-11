#!/usr/bin/env python3
"""用 lupa 自带的 Lua 5.4 运行时执行 Lua 脚本（机器上没有 lua5.4 可执行文件时使用）。

用法（在项目根目录）：
    pip install lupa
    python3 devtools/run_lua.py tests/test_smoke.lua
    python3 devtools/run_lua.py --check scripts      # 只做语法检查（编译所有 .lua）
"""
import pathlib
import sys

import lupa.lua54 as lua54


def check_syntax(root: str) -> int:
    rt = lua54.LuaRuntime(unpack_returned_tuples=True)
    load = rt.eval("function(src, name) local f, err = load(src, '@' .. name) return f ~= nil, err end")
    bad = 0
    files = sorted(pathlib.Path(root).rglob("*.lua"))
    for p in files:
        ok, err = load(p.read_text(encoding="utf-8"), str(p))
        if not ok:
            bad += 1
            print("SYNTAX ERROR:", err)
    print(f"syntax check: {len(files)} files, {bad} errors")
    return 1 if bad else 0


def run(path: str) -> int:
    rt = lua54.LuaRuntime(unpack_returned_tuples=True)
    runner = rt.eval(
        "function(path) local ok, err = xpcall(dofile, debug.traceback, path) return ok, err end"
    )
    ok, err = runner(path)
    if not ok:
        print(err)
        return 1
    return 0


if __name__ == "__main__":
    if len(sys.argv) >= 3 and sys.argv[1] == "--check":
        sys.exit(check_syntax(sys.argv[2]))
    if len(sys.argv) < 2:
        print(__doc__)
        sys.exit(2)
    sys.exit(run(sys.argv[1]))
