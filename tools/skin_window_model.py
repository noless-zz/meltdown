#!/usr/bin/env python3
"""Everything the skin workbench window does that is not drawing (#2199, #2200, SKN-4, SKN-5, DEV-10).

Kept apart from tools/skin_window.py, and free of any tkinter import, so CI can test it
on Linux, where tkinter may be missing, and so the window holds no logic that could drift
from the command line: prompts are read with skin_workbench.read_prompt, recipes are
checked with skin_recipes.problems, and a pack name is refused with the workbench's own line.

A prompt save rewrites only the text inside the "## Prompt" block of
game/data/skin_prompts/<slot>.md; every other byte of the file stays as it was. A recipe
save rewrites tools/skin_recipes/<id>.json in the layout the recipes are kept in, changing
only the shared words and the one slot's words.

A Run (#2200) builds the same command line skin_workbench.py takes and calls its
main() with a line sink, so the window and the terminal share one path to ComfyUI.
Preview and Push (#2201) start tools/skin_preview.ps1 and tools/push_skin.ps1 with the
arguments docs/skins.md tells the owner to type (display_command), so they cannot drift.

Standard library only; no service, account or key.
"""

import json
import os
import re
import sys

sys.dont_write_bytecode = True
TOOLS = os.path.dirname(os.path.abspath(__file__))
if TOOLS not in sys.path:
	sys.path.insert(0, TOOLS)
import make_skin  # noqa: E402
import skin_recipes  # noqa: E402
import skin_workbench  # noqa: E402

SLOTS = make_skin.SLOTS_FILE
PROMPTS = skin_workbench.PROMPTS
RECIPES = skin_recipes.RECIPES
SETTINGS = skin_workbench.SETTINGS
NO_RECIPE = "(none)"
FENCE = "```"


class WindowError(Exception):
	"""One plain line for the window's status bar."""


def slot_targets(slots_path=SLOTS):
	"""The slot targets of slots.json, in its order."""
	data, _ = make_skin.load_slots(slots_path)
	return list(data["targets"].keys())


def recipe_choices(recipes_dir=RECIPES):
	"""What the recipe chooser offers: no recipe, then every recipe id."""
	return [NO_RECIPE] + skin_recipes.available(recipes_dir)


def pack_name_problem(name):
	"""The workbench's own line for a pack name it would refuse; "" when the name is fine."""
	if not name:
		return "Stopped: name a pack, or a recipe with --recipe"
	if not make_skin.ID_PATTERN.match(name):
		return "Stopped: the pack name may hold only letters, digits, _ and -: %s" % name
	return ""


def prompt_file(slot, prompts_dir=PROMPTS):
	return os.path.join(prompts_dir, "%s.md" % slot)


def read_slot_prompt(slot, prompts_dir=PROMPTS):
	"""(prompt, negative) exactly as the workbench reads them."""
	try:
		return skin_workbench.read_prompt(prompt_file(slot, prompts_dir))
	except (OSError, skin_workbench.comfy_client.WorkbenchError) as error:
		raise WindowError(str(error)) from None


def _prompt_span(text, name):
	"""(start, end) of the text inside the "## Prompt" block, as read_prompt finds it."""
	newline = "\r\n" if "\r\n" in text else "\n"
	heading = text.find("## Prompt%s%s```text%s" % (newline, newline, newline))
	if heading < 0:
		raise WindowError("%s has no \"## Prompt\" block" % name)
	start = text.find("\n", text.find("```text", heading)) + 1
	end = text.find(FENCE, start)
	if end < 0:
		raise WindowError("%s has an unclosed \"## Prompt\" block" % name)
	return start, end, newline


def clean_words(text):
	"""Words from an edit box: one line each, outer spaces gone."""
	lines = [line.strip() for line in text.replace("\r\n", "\n").split("\n")]
	return "\n".join(line for line in lines if line)


def save_prompt(slot, prompt, prompts_dir=PROMPTS):
	"""Writes `prompt` into the slot's "## Prompt" block and nothing else; returns the line to show."""
	path = prompt_file(slot, prompts_dir)
	name = os.path.basename(path)
	prompt = clean_words(prompt)
	if not prompt:
		raise WindowError("the prompt for %s is empty; nothing saved" % slot)
	if FENCE in prompt:
		raise WindowError("the prompt may not hold ```; nothing saved")
	try:
		with open(path, encoding="utf-8", newline="") as handle:
			text = handle.read()
	except OSError as error:
		raise WindowError(str(error)) from None
	start, end, newline = _prompt_span(text, name)
	new_text = text[:start] + prompt.replace("\n", newline) + newline + text[end:]
	if new_text == text:
		return "%s unchanged" % name
	with open(path, "w", encoding="utf-8", newline="") as handle:
		handle.write(new_text)
	return "saved the prompt in %s" % name


def _recipe_path(recipe_id, recipes_dir):
	if recipe_id not in skin_recipes.available(recipes_dir):
		raise WindowError("no recipe \"%s\"" % recipe_id)
	return os.path.join(recipes_dir, "%s.json" % recipe_id)


def _read_recipe(path):
	try:
		with open(path, encoding="utf-8") as handle:
			return json.load(handle)
	except (OSError, ValueError) as error:
		raise WindowError("recipe %s does not read: %s" % (os.path.basename(path), error)) from None


def recipe_words(recipe_id, slot, recipes_dir=RECIPES):
	"""(shared words, the slot's words) of a recipe; ("", "") for no recipe."""
	if not recipe_id or recipe_id == NO_RECIPE:
		return "", ""
	recipe = _read_recipe(_recipe_path(recipe_id, recipes_dir))
	slots = recipe.get("slots") if isinstance(recipe.get("slots"), dict) else {}
	return str(recipe.get("words", "")), str(slots.get(slot, ""))


def save_recipe_words(recipe_id, slot, shared, words, recipes_dir=RECIPES, slots_path=SLOTS):
	"""Writes the shared words and the slot's words; refuses a recipe the workbench would refuse."""
	path = _recipe_path(recipe_id, recipes_dir)
	recipe = _read_recipe(path)
	if not isinstance(recipe.get("slots"), dict) or slot not in recipe["slots"]:
		raise WindowError("recipe %s has no slot \"%s\"" % (recipe_id, slot))
	shared = " ".join(clean_words(shared).split("\n"))
	words = " ".join(clean_words(words).split("\n"))
	if recipe.get("words") == shared and recipe["slots"][slot] == words:
		return "recipe %s unchanged" % recipe_id
	recipe["words"] = shared
	recipe["slots"][slot] = words
	found = skin_recipes.problems(recipe, recipe_id, slot_targets(slots_path), skin_recipes.banned_words())
	if found:
		raise WindowError("not saved: %s" % found[0])
	with open(path, "w", encoding="utf-8", newline="\n") as handle:
		handle.write(json.dumps(recipe, indent="\t", ensure_ascii=False) + "\n")
	return "saved %s's words in recipe %s" % (slot, recipe_id)


def save_slot(slot, prompt, recipe_id, shared, words, prompts_dir=PROMPTS, recipes_dir=RECIPES, slots_path=SLOTS):
	"""Save: the prompt, then the recipe's words when a recipe is chosen; the lines to show."""
	lines = [save_prompt(slot, prompt, prompts_dir)]
	if recipe_id and recipe_id != NO_RECIPE:
		lines.append(save_recipe_words(recipe_id, slot, shared, words, recipes_dir, slots_path))
	return lines


def out_dir(settings_path=SETTINGS):
	"""Where the workbench puts images and packs, as it works it out."""
	try:
		settings = skin_workbench.load_settings(settings_path)
	except (OSError, ValueError, skin_workbench.comfy_client.WorkbenchError) as error:
		raise WindowError(str(error)) from None
	return os.path.abspath(os.path.expanduser(settings["out_dir"]))


def images_folder(pack, folder):
	return os.path.join(folder, "%s_images" % pack)


def run_argv(pack, recipe_id, slot, seed=None, settings_path=SETTINGS, slots_path=SLOTS, prompts_dir=PROMPTS,
		recipes_dir=RECIPES):
	"""The skin_workbench.py command line for a Run: one slot, or every slot when `slot` is ""."""
	argv = ["--settings", settings_path, "--slots", slots_path, "--prompts", prompts_dir, "--recipes", recipes_dir]
	if recipe_id and recipe_id != NO_RECIPE:
		argv += ["--recipe", recipe_id]
	if slot:
		argv += ["--slot", slot]
	if seed is not None:
		argv += ["--seed", str(seed)]
	# "--" so a pack name that starts with "-" is still read as the pack.
	return argv + ["--", pack]


def run_slots(argv, say):
	"""Runs skin_workbench.main with `argv`, passing each line it says to `say`, in order.

	Returns (exit code, the one line to show when it failed, else ""). Called off the
	window's thread; anything unexpected still ends as one line rather than a trace.
	"""
	lines = []

	def hear(line):
		lines.append(line)
		say(line)

	try:
		code = skin_workbench.main(argv, hear)
	except Exception as error:  # noqa: BLE001 - the window must always get its line back
		hear("Stopped: %s" % error)
		code = 1
	return code, problem_line(lines) if code else ""


def problem_line(lines):
	"""The one line a failed run is shown by: its "Stopped" line, or the pack refusal with its first reason."""
	for index, line in enumerate(lines):
		if line.startswith("Stopped"):
			return line
		if line.startswith("Pack ") and " refused" in line:
			reason = lines[index + 1].strip() if index + 1 < len(lines) else ""
			return ("%s %s" % (line, reason)).strip()
	return lines[-1] if lines else "Stopped: the run said nothing"


_STEP = re.compile(r"^\[([^\]]+)\] (\d/3 [a-z ]+?)(?: \(seed \d+\))? \.\.\.$")
_SAVED = re.compile(r"^\[([^\]]+)\] saved ")


def progress_status(line):
	"""The progress line for a line the run said ("<slot>: 1/3 picture"), or "" when it is not a step."""
	match = _STEP.match(line)
	if match:
		return "%s: %s" % (match.group(1), match.group(2))
	match = _SAVED.match(line)
	if match:
		return "%s: saved" % match.group(1)
	return ""


def saved_slot(line):
	"""The slot whose new picture was just written, or "" for any other line."""
	match = _SAVED.match(line)
	return match.group(1) if match else ""


def slot_images(pack, folder, targets):
	"""{slot: path} of each slot's latest picture in the pack's images folder; {} for a bad name."""
	if pack_name_problem(pack):
		return {}
	images = images_folder(pack, folder)
	found = {}
	for slot in targets:
		path = os.path.join(images, "%s.albedo.png" % slot)
		if os.path.isfile(path):
			found[slot] = path
	return found


POWERSHELL = ["powershell", "-ExecutionPolicy", "Bypass", "-File"]
REPO = os.path.dirname(TOOLS)


def ship_pack(pack, recipe_id):
	"""The pack Preview and Push mean: the pack name, else the recipe's id, as the workbench names it."""
	return pack or ("" if recipe_id == NO_RECIPE else recipe_id)


def preview_argv(pack, folder):
	return POWERSHELL + ["tools\\skin_preview.ps1", pack, "-Root", folder]


def push_argv(pack, folder):
	return POWERSHELL + ["tools\\push_skin.ps1", os.path.join(folder, pack)]


def display_command(argv, home=None):
	"""`argv` as typed in PowerShell: the home folder as $HOME, Windows separators, spaces quoted."""
	home, parts = os.path.expanduser("~") if home is None else home, []
	for part in argv:
		if home and (part == home or part.startswith(home + os.sep)):
			part = "$HOME" + part[len(home):]
		part = part.replace("/", "\\")
		parts.append('"%s"' % part if " " in part else part)
	return " ".join(parts)


def run_command(argv, cwd=REPO, ok_prefix=""):
	"""Runs a script to its end; (exit code, one line): its own last line when it failed, never a trace."""
	import subprocess  # only a Preview or Push needs it
	try:
		done = subprocess.run(argv, cwd=cwd, capture_output=True, text=True, errors="replace",
			creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))
	except OSError as error:
		return 1, "Stopped: cannot start %s: %s" % (argv[0], error.strerror or error)
	# The scripts say their reason on stdout; stderr holds PowerShell's error records.
	said = [line.strip() for line in done.stdout.splitlines() if line.strip()]
	if done.returncode == 0:
		return 0, next((line for line in said if ok_prefix and line.startswith(ok_prefix)), "Done.")
	return done.returncode, said[-1] if said else "Stopped: %s ended with code %d" % (argv[0], done.returncode)
