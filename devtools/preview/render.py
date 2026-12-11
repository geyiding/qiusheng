#!/usr/bin/env python3
"""开发用：把 WorldRender 的一帧画成 PNG（纯 Lua 桩记录 NanoVG 调用 → Chromium Canvas 回放）。

用法（项目根目录）：
    python3 devtools/preview/render.py sea  out.png
    python3 devtools/preview/render.py island out.png --size 390x844 --scale 2
    python3 devtools/preview/render.py sea out.png --pixel --scale 4     # 真机像素画布（390×844@3x → 293×633，k=4）
    python3 devtools/preview/render.py sprites out.png --pixel --scale 8 # 精灵表放大检查

依赖：pip install lupa；Node + playwright（Chromium）。
注意：这是近似预览，只看世界层（HUD 由 UI 库绘制，不在其中），不能替代真机/引擎验收。
"""
import argparse
import os
import pathlib
import subprocess
import sys
import tempfile

import lupa.lua54 as lua54

HERE = pathlib.Path(__file__).resolve().parent
ROOT = HERE.parent.parent


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("scene", choices=["sea", "island", "salvage", "avatar", "sprites"])
    ap.add_argument("out")
    ap.add_argument("--size", default="390x844")
    ap.add_argument("--scale", default="2")
    ap.add_argument("--pixel", action="store_true", help="按真机像素画布尺寸记录 + 无抗锯齿 + 最近邻放大 scale 倍")
    ap.add_argument("--dpr", default="3", help="--pixel 时模拟的设备像素比（默认 3）")
    a = ap.parse_args()
    w, h = (int(v) for v in a.size.split("x"))
    os.chdir(ROOT)
    tmp = os.path.join(tempfile.mkdtemp(), "calls.json")
    rt = lua54.LuaRuntime(unpack_returned_tuples=True)
    g = rt.globals()
    g.PREVIEW_W, g.PREVIEW_H, g.PREVIEW_SCENE, g.PREVIEW_OUT = w, h, a.scene, tmp
    if a.pixel:
        g.PREVIEW_PIXEL, g.PREVIEW_DPR = True, int(a.dpr)
    runner = rt.eval("function(p) local ok, err = xpcall(dofile, debug.traceback, p) return ok, tostring(err) end")
    ok, err = runner(str(HERE / "scene.lua"))
    if not ok:
        print(err)
        return 1
    out = os.path.abspath(a.out)
    return subprocess.call(["node", str(HERE / "replay.js"), tmp, out, a.scale] + (["pixel"] if a.pixel else []))


if __name__ == "__main__":
    sys.exit(main())
