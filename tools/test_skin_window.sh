#!/usr/bin/env bash
# Checks the skin workbench window's model, tools/skin_window_model.py (#2199, SKN-4,
# SKN-5, DEV-10): saving a prompt rewrites only the text inside the "## Prompt" block,
# byte for byte (LF and CRLF files), and skin_workbench.read_prompt reads the new text
# back; saving words changes only the shared words and that one slot in the recipe,
# and the recipe still passes skin_recipes.py; a recipe the workbench would refuse is
# not written; a bad pack name is refused with the workbench's own line; the model and
# the window import with tkinter missing, and tkinter is imported only inside the
# window code; both files use the standard library only. Works on copies, never on
# the repository's prompt or recipe files. Needs python3 (3.10 or later).
# Usage: tools/test_skin_window.sh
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

# Runs the Python on stdin with the tools folder importable and $work as argv[1].
check() {
	local label="$1"
	status=0
	output="$(python3 - "$work" "$tools" 2>&1)" || status=$?
	if [ "$status" -eq 0 ]; then pass "$label"; else fail "$label"; fi
}

cp -r "$tools/../game/data/skin_prompts" "$work/prompts"
cp -r "$tools/skin_recipes" "$work/recipes"

check "saving a prompt changes only the ## Prompt block, LF and CRLF, and read_prompt reads it back" <<'PY'
import os, sys
work, tools = sys.argv[1], sys.argv[2]
sys.path.insert(0, tools)
import skin_window_model as model, skin_workbench
prompts = os.path.join(work, "prompts")
for slot, newline in (("exit", "\n"), ("mine_wall_rock", "\r\n")):
	path = os.path.join(prompts, slot + ".md")
	original = open(path, encoding="utf-8").read().replace("\n", newline)
	open(path, "w", encoding="utf-8", newline="").write(original)
	old_prompt, old_negative = skin_workbench.read_prompt(path)
	line = model.save_prompt(slot, "  rusty red plates,\n  heavy rivets  \n", prompts)
	assert line == "saved the prompt in %s.md" % slot, line
	after = open(path, encoding="utf-8", newline="").read()
	start = original.index(old_prompt)
	expected = original[:start] + "rusty red plates," + newline + "heavy rivets" + original[start + len(old_prompt):]
	assert after == expected, "other bytes changed in %s" % slot
	prompt, negative = skin_workbench.read_prompt(path)
	assert prompt == "rusty red plates,\nheavy rivets", repr(prompt)
	assert negative == old_negative
	assert model.save_prompt(slot, "rusty red plates,\nheavy rivets", prompts) == "%s.md unchanged" % slot
	before = after
	for bad in ("", "  \n ", "a ``` b"):
		try:
			model.save_prompt(slot, bad, prompts)
			raise AssertionError("saved a bad prompt %r" % bad)
		except model.WindowError:
			pass
	assert open(path, encoding="utf-8", newline="").read() == before
PY

check "saving words changes only the shared words and that slot; the recipe still checks" <<'PY'
import json, os, subprocess, sys
work, tools = sys.argv[1], sys.argv[2]
sys.path.insert(0, tools)
import skin_window_model as model
recipes = os.path.join(work, "recipes")
path = os.path.join(recipes, "winter_holiday.json")
before = json.load(open(path, encoding="utf-8"))
shared, words = model.recipe_words("winter_holiday", "exit", recipes)
assert (shared, words) == (before["words"], before["slots"]["exit"])
assert model.recipe_words(model.NO_RECIPE, "exit", recipes) == ("", "")
line = model.save_recipe_words("winter_holiday", "exit", shared, "frosted grey ring\n with ice ", recipes)
assert line == "saved exit's words in recipe winter_holiday", line
text = open(path, encoding="utf-8").read()
after = json.loads(text)
assert after["slots"]["exit"] == "frosted grey ring with ice"
after["slots"]["exit"] = before["slots"]["exit"]
assert after == before, "more than the slot changed"
assert list(json.loads(text).keys()) == list(before.keys())
assert text == json.dumps(json.loads(text), indent="\t", ensure_ascii=False) + "\n", "layout changed"
model.save_recipe_words("winter_holiday", "exit", "snowy, calm", "frosted grey ring with ice", recipes)
assert json.load(open(path, encoding="utf-8"))["words"] == "snowy, calm"
result = subprocess.run([sys.executable, os.path.join(tools, "skin_recipes.py"), "--recipes", recipes, "winter_holiday"],
	capture_output=True, text=True)
assert result.returncode == 0 and result.stdout.strip() == "ok   winter_holiday", result.stdout + result.stderr
lines = model.save_slot("exit", "plain steel", "winter_holiday", "snowy, calm", "ice", os.path.join(work, "prompts"), recipes)
assert lines == ["saved the prompt in exit.md", "saved exit's words in recipe winter_holiday"], lines
assert model.save_slot("exit", "plain steel", model.NO_RECIPE, "x", "y", os.path.join(work, "prompts"), recipes) == ["exit.md unchanged"]
PY

check "a recipe the workbench would refuse is not written" <<'PY'
import os, re, sys
work, tools = sys.argv[1], sys.argv[2]
sys.path.insert(0, tools)
import skin_window_model as model, skin_recipes
recipes = os.path.join(work, "recipes")
path = os.path.join(recipes, "calm.json")
before = open(path, encoding="utf-8").read()
banned = skin_recipes.banned_words()[0]
for slot, words in (("exit", "a %s door" % banned), ("no_such_slot", "x")):
	try:
		model.save_recipe_words("calm", slot, "soft", words, recipes)
		raise AssertionError("saved %s" % words)
	except model.WindowError as error:
		assert "\n" not in str(error)
try:
	model.recipe_words("missing", "exit", recipes)
	raise AssertionError("read a missing recipe")
except model.WindowError:
	pass
assert open(path, encoding="utf-8").read() == before
assert model.recipe_choices(recipes)[0] == model.NO_RECIPE
assert model.recipe_choices(recipes)[1:] == skin_recipes.available(recipes)
PY

check "a bad pack name is refused with the workbench's own line" <<'PY'
import os, subprocess, sys
work, tools = sys.argv[1], sys.argv[2]
sys.path.insert(0, tools)
import skin_window_model as model
assert model.pack_name_problem("my_pack-2") == ""
for name in ("my pack", "a/b", "café", "x.y", ""):
	line = model.pack_name_problem(name)
	args = [name] if name else []
	result = subprocess.run([sys.executable, os.path.join(tools, "skin_workbench.py")] + args, capture_output=True, text=True)
	assert result.returncode == 1 and result.stdout.strip() == line, (name, line, result.stdout)
	assert line and "\n" not in line
	assert model.slot_images(name, work, ["exit"]) == {}
PY

check "slot pictures are found in <out_dir>/<pack>_images" <<'PY'
import os, sys
work, tools = sys.argv[1], sys.argv[2]
sys.path.insert(0, tools)
import skin_window_model as model
images = os.path.join(work, "out", "rock1_images")
os.makedirs(images)
open(os.path.join(images, "exit.albedo.png"), "wb").write(b"x")
open(os.path.join(images, "exit.normal.png"), "wb").write(b"x")
targets = model.slot_targets()
assert "exit" in targets and "mine_wall_rock" in targets
assert model.slot_images("rock1", os.path.join(work, "out"), targets) == {"exit": os.path.join(images, "exit.albedo.png")}
assert model.slot_images("other", os.path.join(work, "out"), targets) == {}
assert model.out_dir() == os.path.abspath(os.path.expanduser("~/skins"))
PY

check "the model and the window import without tkinter; standard library only" <<'PY'
import ast, os, sys
work, tools = sys.argv[1], sys.argv[2]
sys.modules["tkinter"] = None
sys.path.insert(0, tools)
import skin_window_model, skin_window
assert skin_window.main() == 1
local = {name[:-3] for name in os.listdir(tools) if name.endswith(".py")}
for name in ("skin_window_model.py", "skin_window.py"):
	tree = ast.parse(open(os.path.join(tools, name), encoding="utf-8").read())
	for node in ast.walk(tree):
		if isinstance(node, (ast.Import, ast.ImportFrom)):
			modules = [alias.name for alias in node.names] if isinstance(node, ast.Import) else [node.module]
			for module in modules:
				top = module.split(".")[0]
				assert top in sys.stdlib_module_names or top in local, "%s imports %s" % (name, module)
				if top == "tkinter":
					assert name == "skin_window.py", "the model imports tkinter"
					assert node not in tree.body, "skin_window.py imports tkinter at the top"
PY

if [ "$failures" -ne 0 ]; then
	echo "$failures skin window check(s) failed" >&2
	exit 1
fi
echo "all skin window checks passed"
