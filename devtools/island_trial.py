"""Run the real game locally with a separate guest save, starting at the dock."""
import argparse
import json
from pathlib import Path
import shutil
import subprocess
import uuid

args = argparse.ArgumentParser()
args.add_argument("--voyage", action="store_true")
args.add_argument("--shot", default="")
args.add_argument("--width", type=int, default=390)
args.add_argument("--height", type=int, default=844)
args.add_argument("--frames", type=int, default=85)
args.add_argument("--archipelago", action="store_true")
args.add_argument("--galleries",action="store_true")
args.add_argument("--field",action="store_true")
args.add_argument("--arms",action="store_true")
opts = args.parse_args()
if opts.arms:
    print("武器试玩 · 独立访客存档    0 继续")
    print("1 熔岩战斧   2 冰霜长弓   3 雷霆重锤   4 霰弹枪   5 电击长鞭")
    print("6 武器工坊   7 锻造台     8 弹药台     9 武器陈列馆")
    print("WASD 移动  J 按住攻击  K 技能  L 翻滚  Q 切换  R 武库  空格 采集")
    selection=input("输入编号后回车，默认熔岩战斧 > ").strip()
    weapon=["resume","lava","frostbow","storm","shotgun","whip","armory","smithy","ammo_bench","arms_hall"][int(selection) if selection in list("0123456789") else 1]
if opts.field:
    print("远航奇遇 · 独立访客档   0 继续奇遇档")
    print("1 海豚引航   2 沉船抢险   3 幼鲸解网")
    print("4 追花授粉   5 回声石阵   6 幼兽归巢")
    print("7 海风酿酒坊 8 奇花暖房   9 珍酿酒窖")
    print("7 至 9 使用带六款样酒的独立展示档。")
    selected=input("选择 0 至 9 后回车 > ").strip()
    field=selected if selected in list("0123456789") else "0"
choice = None
if opts.archipelago:
    choices = ["near_1","calm_lighthouse","near_2","kelp_mangrove","mid_1","deep_bazaar","volcano_1","glacier_1","storm_1","wind","reef"]
    print("十二岛试玩 · 独立访客档   0 继续上次航程")
    for i, name in enumerate("椰林浅滩 渔民灯塔礁 珊瑚彩礁岛 迷雾红树沼泽 风车草药屿 苍蓝浮城集市 黑曜火山岛 极光冰川岛 风暴失落遗迹 风铃高地 双潮环礁".split(), 1):
        print(f" {i:2}  {name}")
    print("第十二座星盘密藏岛需要收集风铃高地和双潮环礁的残图。")
    answer = input("输入编号后回车，默认继续上次航程 > ").strip()
    if answer in {str(i) for i in range(1,len(choices)+1)}:
        choice = choices[int(answer)-1]
    opts.voyage = True
root = Path(__file__).resolve().parents[1]
runtime = json.loads((Path.home() / ".taptap-maker/runtime/installation.json").read_text(encoding="utf-8-sig"))["executable"]
dest = root / ".tmp" / (f"palm-qa-{opts.width}" if opts.shot else "palm-play")
for folder in (".project", "assets", "scripts"):
    shutil.copytree(root / folder, dest / folder, dirs_exist_ok=True)
save = dest / "scripts/Game/Save.lua"
prefix = f"palm_qa_{uuid.uuid4().hex}_" if opts.shot else ("voyage_trial_" if opts.voyage else "palm_trial_")
if opts.arms and not opts.shot:
    prefix = "combat_trial_"
if opts.field and not opts.shot:
    prefix = "wine_gallery_" if int(field)>=7 else "event_trial_"
if opts.galleries and not opts.shot:
    prefix = "gallery_trial_"
if opts.archipelago and not opts.shot:
    prefix = "archipelago_trial_"
save.write_text(save.read_text(encoding="utf-8").replace('"save.', '"' + prefix + "save."), encoding="utf-8")
prefs = dest / "scripts/Game/Prefs.lua"
prefs.write_text(prefs.read_text(encoding="utf-8").replace('"prefs.json"', '"' + prefix + 'prefs.json"'), encoding="utf-8")
with (dest / "scripts/main.lua").open("a",encoding="utf-8") as f:
    f.write("\n" + (root / "devtools/PalmTrial.lua").read_text(encoding="utf-8"))
params = [runtime, "main.lua", f"-tapcode_dir={dest}", "-skip_login", "-p=Res", "-w", f"-width={opts.width}", f"-height={opts.height}"]
if opts.arms:
    params.append(f"-arms={weapon}")
if opts.field:
    params.append(f"-field={field}")
if opts.galleries:
    params.append("-galleries")
if choice:
    params.append(f"-island={choice}")
if opts.voyage:
    params.append("-voyage")
if opts.shot:
    output = root / ".tmp/island" / f"{opts.shot}-{opts.width}"
    output.parent.mkdir(exist_ok=True, parents=True)
    params += ["-validate", "-nosound", f"-validate-frames={opts.frames}", "-validate-timeout=45",
               f"-validate-output={output}.json", f"-screenshot={output}.png",
               f"-screenshot-frame={opts.frames-5}", f"-palmshot={opts.shot}"]
raise SystemExit(subprocess.call(params, cwd=dest))
