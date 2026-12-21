#!/usr/bin/env python3
"""Skin pack recipes: one data file says how a whole pack looks (#2196, SKN-1, SKN-5, ARC-4).

A recipe is `tools/skin_recipes/<id>.json`:

	{"id": "<file name>", "name": "<shown name>", "purpose": "<one line>",
	 "words": "<style words added to every slot's prompt>",
	 "negative": "<added to every negative prompt>",
	 "slots": {"<every target in slots.json>": "<that slot's words, or \"\">"},
	 "readability": {"<slot group>": "<one line: how it stays readable (SKN-2)>"},
	 "replace": {"<slot>": {"<words in that slot's prompt file prompt>": "<words instead>"}},
	 "look": {"<slot>": {"white_share": [<least>, <most>], "differs_by": <least>}}}

`readability` must cover at least hazards, pickups and robots, the three things
SKN-2 names, and neither `words` nor those three slots' words may ask for the
hazards' reserved warning colour by name (tools/skin_warning.py, #2452). The
workbench (tools/skin_workbench.py) builds each slot's prompt as
the prompt file's prompt, then `words`, then the slot's words, then any -Words.

`replace` and `look` are optional (#2277). `replace` swaps words of the prompt
file's own prompt for that slot, so a recipe can change the colours the prompt
starts with (the model weighs early words most) instead of only adding words
after them that pull the other way. `look` is what tools/skin_look.py checks on
the made picture against one made with no recipe and the same seed: the share of
near-white (snowy) pixels and how far the colours differ.

Recipes stay outside the game and the build: nothing under game/ reads them.
The banned names are read from game/tests/name_check.gd, the list the prompt-file
test uses (NAM-3), so there is one list.

Standard library only. Usage: python3 tools/skin_recipes.py [--slots F] [--recipes D] [id ...]
checks the named recipes (all when none) and prints one line per problem.
"""

import argparse
import json
import os
import re
import sys

sys.dont_write_bytecode = True
import skin_warning  # noqa: E402

TOOLS = os.path.dirname(os.path.abspath(__file__))
RECIPES = os.path.join(TOOLS, "skin_recipes")
NAME_CHECK = os.path.join(TOOLS, "..", "game", "tests", "name_check.gd")
SLOTS = os.path.join(TOOLS, "..", "game", "data", "skins", "slots.json")
FIELDS = ("id", "name", "purpose", "words", "negative", "slots", "readability")
OPTIONAL = ("replace", "look")
READABLE = ("hazards", "pickups", "robots")
ID_PATTERN = re.compile(r"^[A-Za-z0-9_-]+$")


class RecipeError(Exception):
	pass


def banned_words(path=NAME_CHECK):
	"""The BANNED list of name_check.gd."""
	with open(path, encoding="utf-8") as handle:
		match = re.search(r"const BANNED[^=]*=\s*\[([^\]]*)\]", handle.read())
	if not match:
		raise RecipeError("%s has no BANNED list" % path)
	return re.findall(r'"([^"]+)"', match.group(1))


def words_in(text):
	"""Lower-case words, split as name_check.gd splits them: at non-letters and where lower meets upper."""
	found = []
	word = ""
	previous_lower = False
	for character in text:
		is_letter = character.lower() != character.upper()
		is_upper = is_letter and character == character.upper()
		if not is_letter or (is_upper and previous_lower):
			if word:
				found.append(word)
			word = ""
		if is_letter:
			word += character.lower()
		previous_lower = is_letter and not is_upper
	if word:
		found.append(word)
	return found


def _strings(value, path, into):
	if isinstance(value, str):
		into.append((path, value))
	elif isinstance(value, dict):
		for key, child in value.items():
			_strings(child, "%s.%s" % (path, key) if path else key, into)
	elif isinstance(value, list):
		for index, child in enumerate(value):
			_strings(child, "%s[%d]" % (path, index), into)


def problems(recipe, recipe_id, targets, banned):
	"""Every problem with a parsed recipe, as plain lines; [] when it is fine."""
	found = []
	if not isinstance(recipe, dict):
		return ["%s: must be a JSON object" % recipe_id]
	for field in FIELDS:
		if field not in recipe:
			found.append("%s: lacks \"%s\"" % (recipe_id, field))
	for field in recipe:
		if field not in FIELDS and field not in OPTIONAL:
			found.append("%s: unknown field \"%s\"" % (recipe_id, field))
	for field in ("id", "name", "purpose", "words", "negative"):
		if field in recipe and not isinstance(recipe[field], str):
			found.append("%s: \"%s\" must be a string" % (recipe_id, field))
	for field in ("id", "name", "purpose"):
		if isinstance(recipe.get(field), str) and not recipe[field].strip():
			found.append("%s: \"%s\" must not be empty" % (recipe_id, field))
	if isinstance(recipe.get("purpose"), str) and "\n" in recipe["purpose"]:
		found.append("%s: \"purpose\" is one line" % recipe_id)
	if isinstance(recipe.get("id"), str) and recipe["id"] != recipe_id:
		found.append("%s: \"id\" must be the file's name, \"%s\"" % (recipe_id, recipe_id))
	slots = recipe.get("slots")
	if "slots" in recipe:
		if not isinstance(slots, dict):
			found.append("%s: \"slots\" must be an object" % recipe_id)
		else:
			for target in targets:
				if target not in slots:
					found.append("%s: misses slot \"%s\"" % (recipe_id, target))
			for slot, words in slots.items():
				if slot not in targets:
					found.append("%s: names slot \"%s\", which slots.json does not have" % (recipe_id, slot))
				elif not isinstance(words, str):
					found.append("%s: slot \"%s\" must be a string" % (recipe_id, slot))
	readability = recipe.get("readability")
	if "readability" in recipe:
		if not isinstance(readability, dict):
			found.append("%s: \"readability\" must be an object" % recipe_id)
		else:
			for group in READABLE:
				line = readability.get(group)
				if not isinstance(line, str) or not line.strip():
					found.append("%s: \"readability\" needs a line for %s (SKN-2)" % (recipe_id, group))
	found.extend(skin_warning.recipe_problems(recipe, recipe_id, skin_warning.load_rule()))
	found.extend(_replace_problems(recipe.get("replace", {}), recipe_id, targets))
	found.extend(_look_problems(recipe.get("look", {}), recipe_id, targets))
	strings = []
	_strings(recipe, "", strings)
	for path, text in strings:
		for word in words_in(text):
			if word in banned:
				found.append("%s: \"%s\" has the banned name \"%s\" (NAM-3)" % (recipe_id, path, word))
	return found


def _replace_problems(replace, recipe_id, targets):
	if not isinstance(replace, dict):
		return ["%s: \"replace\" must be an object" % recipe_id]
	found = []
	for slot, swaps in replace.items():
		if slot not in targets:
			found.append("%s: \"replace\" names slot \"%s\", which slots.json does not have" % (recipe_id, slot))
		elif not isinstance(swaps, dict) or not all(isinstance(k, str) and k.strip() and isinstance(v, str)
				for k, v in swaps.items()):
			found.append("%s: \"replace\" for %s must map words to words" % (recipe_id, slot))
	return found


def _look_problems(look, recipe_id, targets):
	if not isinstance(look, dict):
		return ["%s: \"look\" must be an object" % recipe_id]
	found = []
	for slot, wanted in look.items():
		share = wanted.get("white_share") if isinstance(wanted, dict) else None
		differs = wanted.get("differs_by") if isinstance(wanted, dict) else None
		if slot not in targets:
			found.append("%s: \"look\" names slot \"%s\", which slots.json does not have" % (recipe_id, slot))
		elif not (isinstance(share, list) and len(share) == 2 and all(isinstance(x, (int, float)) for x in share)
				and 0 <= share[0] <= share[1] <= 1 and isinstance(differs, (int, float)) and 0 <= differs <= 1):
			found.append("%s: \"look\" for %s needs white_share [least, most] and differs_by, each 0 to 1"
				% (recipe_id, slot))
	return found


def available(folder=RECIPES):
	"""The recipe ids in `folder`, sorted."""
	if not os.path.isdir(folder):
		return []
	return sorted(name[:-5] for name in os.listdir(folder) if name.endswith(".json"))


def shown_name(pack_id, folder=RECIPES):
	"""The menu name of pack `pack_id` (#2787): the `name` of the recipe of the same id, or the id
	itself when no recipe has that id or its name is unreadable. Read without the full recipe check,
	so a pack can be made again from pictures while a recipe is being edited."""
	if ID_PATTERN.match(pack_id) and pack_id in available(folder):
		try:
			with open(os.path.join(folder, "%s.json" % pack_id), encoding="utf-8") as handle:
				name = json.load(handle).get("name")
		except (OSError, ValueError, AttributeError):
			name = None
		if isinstance(name, str) and name.strip():
			return name.strip()
	return pack_id


def load(recipe_id, targets, folder=RECIPES, name_check=NAME_CHECK):
	"""The checked recipe `recipe_id`; RecipeError with one plain line otherwise."""
	ids = available(folder)
	if not ID_PATTERN.match(recipe_id) or recipe_id not in ids:
		raise RecipeError("no recipe \"%s\"; the recipes are %s" % (recipe_id, ", ".join(ids) or "none"))
	path = os.path.join(folder, "%s.json" % recipe_id)
	try:
		with open(path, encoding="utf-8") as handle:
			recipe = json.load(handle)
	except ValueError as error:
		raise RecipeError("recipe %s does not parse: %s" % (path, error)) from None
	found = problems(recipe, recipe_id, targets, banned_words(name_check))
	if found:
		raise RecipeError("recipe %s is not usable: %s" % (recipe_id, "; ".join(found)))
	return recipe


def join(*parts):
	"""The non-empty parts, stripped, joined with ", "."""
	return ", ".join(part.strip() for part in parts if part and part.strip())


def compose(prompt, negative, recipe, slot, words):
	"""(prompt, negative) for one slot: the file's (with the recipe's replacements), then the
	recipe's shared words, the slot's, own words. RecipeError when a replacement's words are
	not in the prompt, so a changed prompt file cannot quietly undo the recipe."""
	if recipe is None:
		return join(prompt, words), negative
	for old, new in recipe.get("replace", {}).get(slot, {}).items():
		if old not in prompt:
			raise RecipeError("recipe %s: the %s prompt has no \"%s\" to replace" % (recipe["id"], slot, old))
		prompt = prompt.replace(old, new)
	return (join(prompt, recipe["words"], recipe["slots"].get(slot, ""), words),
		join(negative, recipe["negative"]))


def main(argv):
	parser = argparse.ArgumentParser(description="Checks skin pack recipes.")
	parser.add_argument("ids", nargs="*")
	parser.add_argument("--slots", default=SLOTS)
	parser.add_argument("--recipes", default=RECIPES)
	parser.add_argument("--name-check", default=NAME_CHECK)
	args = parser.parse_args(argv)
	with open(args.slots, encoding="utf-8") as handle:
		targets = list(json.load(handle)["targets"].keys())
	ids = args.ids or available(args.recipes)
	if not ids:
		print("no recipes in %s" % args.recipes)
		return 1
	failed = 0
	for recipe_id in ids:
		try:
			load(recipe_id, targets, args.recipes, args.name_check)
			print("ok   %s" % recipe_id)
		except (RecipeError, OSError) as error:
			print("FAIL %s" % error)
			failed += 1
	return 1 if failed else 0


if __name__ == "__main__":
	sys.exit(main(sys.argv[1:]))
