"""Run the real game locally with a separate guest save, starting at the dock."""
import argparse
import json
from pathlib import Path
import shutil
import subprocess
import uuid

args = argparse.ArgumentParser()
args.add_argument("--shot", default="")
args.add_argument("--width", type=int, default=390)
args.add_argument("--height", type=int, default=844)
args.add_argument("--frames", type=int, default=85)
opts = args.parse_args()
root = Path(__file__).resolve().parents[1]
runtime = json.loads((Path.home() / ".taptap-maker/runtime/installation.json").read_text(encoding="utf-8-sig"))["executable"]
dest = root / ".tmp" / (f"palm-qa-{opts.width}" if opts.shot else "palm-play")
for folder in (".project", "assets", "scripts"):
    shutil.copytree(root / folder, dest / folder, dirs_exist_ok=True)
save = dest / "scripts/Game/Save.lua"
prefix = f"palm_qa_{uuid.uuid4().hex}_" if opts.shot else "palm_trial_"
save.write_text(save.read_text(encoding="utf-8").replace('"save.', '"' + prefix + "save."), encoding="utf-8")
prefs = dest / "scripts/Game/Prefs.lua"
prefs.write_text(prefs.read_text(encoding="utf-8").replace('"prefs.json"', '"' + prefix + 'prefs.json"'), encoding="utf-8")
with (dest / "scripts/main.lua").open("a",encoding="utf-8") as f:
    f.write("\n" + (root / "devtools/PalmTrial.lua").read_text(encoding="utf-8"))
params = [runtime, "main.lua", f"-tapcode_dir={dest}", "-skip_login", "-p=Res", "-w", f"-width={opts.width}", f"-height={opts.height}"]
if opts.shot:
    output = root / ".tmp/island" / f"{opts.shot}-{opts.width}"
    output.parent.mkdir(exist_ok=True, parents=True)
    params += ["-validate", "-nosound", f"-validate-frames={opts.frames}", "-validate-timeout=45",
               f"-validate-output={output}.json", f"-screenshot={output}.png",
               f"-screenshot-frame={opts.frames-5}", f"-palmshot={opts.shot}"]
raise SystemExit(subprocess.call(params, cwd=dest))
