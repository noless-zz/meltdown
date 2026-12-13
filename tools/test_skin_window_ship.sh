#!/usr/bin/env bash
# Checks the skin workbench window's Preview and Push, tools/skin_window_model.py (#2201,
# SKN-4, SKN-5): the commands it builds for a pack and an out_dir (with ~ in it) are the
# ones docs/skins.md tells the owner to type, and name scripts and parameters that exist;
# a script that fails gives its own last line, never a trace, and a push that works gives
# its "Pushed" line; a program that cannot start gives one line; docs/skins.md names the
# launcher and the window's steps. Stand-in commands only: no PowerShell, Godot, adb or
# tkinter. Needs python3 (3.10 or later).
# Usage: tools/test_skin_window_ship.sh
set -euo pipefail

tools="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
failures=0
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
export PYTHONDONTWRITEBYTECODE=1

pass() {
	echo "ok   $1"
}

fail() {
	echo "FAIL $1" >&2
	echo "$output" >&2
	failures=$((failures + 1))
}

# Runs the Python on stdin with argv [work, tools], the tools folder importable.
check() {
	local label="$1"
	status=0
	output="$(python3 - "$work" "$tools" 2>&1)" || status=$?
	if [ "$status" -eq 0 ]; then pass "$label"; else fail "$label"; fi
}

check "Preview and Push build the commands docs/skins.md tells the owner to type" <<'PY'
import json, os, re, sys
work, tools = sys.argv[1], sys.argv[2]
home = os.path.join(work, "home")
os.makedirs(home)
os.environ["HOME"] = home
sys.path.insert(0, tools)
import skin_window_model as model
settings = os.path.join(work, "settings.json")
data = json.load(open(os.path.join(tools, "skin_workbench.json"), encoding="utf-8"))
assert data["out_dir"] == "~/skins", "the shipped out_dir is no longer ~/skins; the docs' $HOME\\skins needs a look"
json.dump(data, open(settings, "w", encoding="utf-8"))
folder = model.out_dir(settings)
assert folder == os.path.join(home, "skins"), folder
preview = model.preview_argv("rock1", folder)
push = model.push_argv("rock1", folder)
assert preview == model.POWERSHELL + ["tools\\skin_preview.ps1", "rock1", "-Root", folder], preview
assert push == model.POWERSHELL + ["tools\\push_skin.ps1", os.path.join(folder, "rock1")], push
doc = open(os.path.join(tools, "..", "docs", "skins.md"), encoding="utf-8").read()
section = doc[doc.index("## Make a pack on your PC"):doc.index("### Make a pack from a recipe")]
typed = [line.strip() for line in section.splitlines() if line.strip().startswith("powershell ")]
assert model.display_command(preview) in typed, (model.display_command(preview), typed)
assert model.display_command(push) in typed, (model.display_command(push), typed)
for recipe in ("winter_holiday", "calm"):
	assert model.display_command(model.preview_argv(model.ship_pack("", recipe), folder)) in doc
	assert model.display_command(model.push_argv(model.ship_pack("", recipe), folder)) in doc
assert model.ship_pack("rock1", "calm") == "rock1" and model.ship_pack("", model.NO_RECIPE) == ""
assert model.display_command(model.preview_argv("rock1", "/data/my skins"), home) == (
	'powershell -ExecutionPolicy Bypass -File tools\\skin_preview.ps1 rock1 -Root "\\data\\my skins"')
# The scripts and the parameter the window passes exist, read from the repository root.
for argv in (preview, push):
	script = os.path.join(model.REPO, *argv[len(model.POWERSHELL)].split("\\"))
	assert os.path.isfile(script), script
assert re.search(r"\[string\]\$Root\b", open(os.path.join(tools, "skin_preview.ps1"), encoding="utf-8").read())
PY

check "a failed script shows its own last line, a push that works its Pushed line" <<'PY'
import os, sys
work, tools = sys.argv[1], sys.argv[2]
sys.path.insert(0, tools)
import skin_window_model as model
standin = os.path.join(work, "standin.py")
open(standin, "w", encoding="utf-8").write(
	"import sys\n"
	"lines, code = sys.argv[1:-1], int(sys.argv[-1])\n"
	"for line in lines:\n"
	"\tprint(line)\n"
	"if code:\n"
	"\tsys.stderr.write('Stop-Push : at line 47\\n    + CategoryInfo : NotSpecified\\n    + FullyQualifiedErrorId : x\\n')\n"
	"sys.exit(code)\n")
def run(lines, code, ok_prefix=""):
	return model.run_command([sys.executable, standin] + lines + [str(code)], work, ok_prefix)
for reason in ("No headset on adb. Connect the Quest by USB or ADB over Wi-Fi and run this again.",
		"Missing required tool: adb (install Android platform-tools and add it to PATH)",
		"The build already has a pack \"default\"; the game would refuse a copy in storage. Rename the pack."):
	assert run(["Skipped the subfolder x: a pack's files sit in its own folder.", reason], 1, "Pushed") == (1, reason)
pushed = "Pushed pack rock1 (3 file(s)) to 1WMHH: user://meltdown_skins/rock1 (/data/data/io.github.nolesszz.meltdown/files/meltdown_skins/rock1)"
assert run([pushed, "The game now lists it beside the packs in the build."], 0, "Pushed") == (0, pushed)
assert run(["godot says a lot", "and more"], 0) == (0, "Done.")
code, line = run([], 2)
assert code == 2 and line.startswith("Stopped: ") and "ended with code 2" in line, line
code, line = model.run_command([os.path.join(work, "no_such_program")], work)
assert code == 1 and line.startswith("Stopped: cannot start ") and "\n" not in line, line
PY

check "docs/skins.md names the launcher and the window's four steps" <<'PY'
import os, sys
tools = sys.argv[2]
doc = open(os.path.join(tools, "..", "docs", "skins.md"), encoding="utf-8").read()
section = doc[doc.index("## Make a pack on your PC"):doc.index("### Make a pack from a recipe")]
window = section[section.index("### The workbench window"):]
window = window[:window.index("\n#", 1)] if "\n#" in window[1:] else window
assert section.index("### The workbench window") < section.index("powershell "), "the window section is not at the top"
assert "tools\\skin_window.cmd" in window
for step in ("Run", "Preview", "Push"):
	assert "**%s**" % step in window, step
assert "edit" in window.lower() and "surface" in window.lower()
PY

if [ "$failures" -ne 0 ]; then
	echo "$failures skin window ship check(s) failed" >&2
	exit 1
fi
echo "all skin window ship checks passed"
