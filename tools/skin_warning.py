#!/usr/bin/env python3
"""The hazard warning colour check on the PC side (#2452, SKN-2, SKN-3, SKN-5).

Hazards are outlined in one reserved colour (game/view/hazard_look.json, #2442).
The game refuses a skin pack whose pickup, robot or hazard colour images wear
that colour (game/view/skin_warning_colour.gd); this is the same check, so the
workbench and tools/make_skin.py say pass or fail before a pack reaches the
headset. Both read the same two files and sample the same grid, so they agree:

- game/data/skins/warning_check.json: which targets and texture kinds are
  checked, the largest share of pixels allowed in the colour, the brightness
  floor and the sampling grid;
- game/view/hazard_look.json: the colour, and the hue distance and saturation
  that make a pixel read as it.

A recipe may also not ask for the colour by name for those targets, in its
shared words or their slot words (`recipe_problems`), since the model would
paint what it is asked for.

Standard library only.
"""

import colorsys
import json
import os
import re

TOOLS = os.path.dirname(os.path.abspath(__file__))
RULE_FILE = os.path.join(TOOLS, "..", "game", "data", "skins", "warning_check.json")
LOOK_FILE = os.path.join(TOOLS, "..", "game", "view", "hazard_look.json")
# Colour words in the warning colour's hue band (pink, about 320 degrees, give or
# take 40). Red and purple sit at its edges and are left to the image check.
COLOUR_WORDS = ("pink", "magenta", "fuchsia", "cerise", "rose", "hot-pink", "hotpink", "raspberry", "orchid")


def load_rule(rule_file=RULE_FILE, look_file=LOOK_FILE):
	"""The check's rule: warning_check.json joined with the hazard look's colour and band."""
	with open(rule_file, encoding="utf-8") as handle:
		rule = json.load(handle)
	with open(look_file, encoding="utf-8") as handle:
		look = json.load(handle)
	rule["hue"], _, _ = colorsys.rgb_to_hsv(*look["outline_color"])
	rule["min_hue_degrees"] = float(look["min_hue_degrees"])
	rule["min_saturation"] = float(look["min_saturation"])
	return rule


def in_band(r, g, b, rule):
	"""Whether a colour, each channel 0 to 1, reads as the warning colour."""
	hue, saturation, value = colorsys.rgb_to_hsv(r, g, b)
	if saturation < rule["min_saturation"] or value < rule["min_value"]:
		return False
	apart = abs(hue - rule["hue"]) * 360.0
	return min(apart, 360.0 - apart) < rule["min_hue_degrees"]


def share(size, rgba, rule):
	"""The share of a square RGBA image's sampled opaque pixels in the colour, as the game samples."""
	step = max(1, size // int(rule["sample_px"]))
	seen = hits = 0
	for y in range(0, size, step):
		for x in range(0, size, step):
			i = (y * size + x) * 4
			if rgba[i + 3] < 128:
				continue
			seen += 1
			if in_band(rgba[i] / 255.0, rgba[i + 1] / 255.0, rgba[i + 2] / 255.0, rule):
				hits += 1
	return hits / seen if seen else 0.0


def checked(slot, rule):
	"""Whether slot "<target>.<texture>" is one the check looks at."""
	target, _, kind = slot.partition(".")
	return target in rule["targets"] and kind in rule["textures"]


def image_problem(slot, size, rgba, rule):
	"""(report line, problem or "") for one slot's image as it goes into the pack."""
	found = share(size, rgba, rule)
	limit = rule["max_share"]
	line = "%s: %.0f%% in the hazard warning colour (most %.0f%%) %s" % (
		slot, found * 100, limit * 100, "FAIL" if found > limit else "ok")
	if found <= limit:
		return line, ""
	why = "it would hide the hazards' outline" if slot.startswith("hazards.") else "it would read as a hazard"
	return line, ("%s is %.0f%% in the reserved hazard warning colour (most %.0f%%): %s; keep pinks out of it (SKN-2)"
		% (slot, found * 100, limit * 100, why))


def recipe_problems(recipe, recipe_id, rule):
	"""Lines for a recipe that asks for the warning colour where the check looks; [] when it does not."""
	found = []
	places = [("words", recipe.get("words"))]
	slots = recipe.get("slots")
	if isinstance(slots, dict):
		places += [("slots.%s" % target, slots.get(target)) for target in rule["targets"]]
	for place, text in places:
		if not isinstance(text, str):
			continue
		words = re.findall(r"[a-z]+(?:-[a-z]+)?", text.lower())
		for word in words:
			if word in COLOUR_WORDS:
				found.append("%s: \"%s\" asks for \"%s\", the hazards' reserved warning colour (SKN-2)"
					% (recipe_id, place, word))
	return found
