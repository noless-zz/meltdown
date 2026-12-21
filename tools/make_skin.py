#!/usr/bin/env python3
"""Turns a folder of generated images into a skin pack (#1727, SKN-5, SKN-3, decision record 0014).

Each image is named after the slot it fills, `<target>.<texture>.png`, for
example `cockpit.albedo.png` (the slots are listed in game/data/skins/slots.json).
Every image is resized to its target's `texture_px` as a repeating tile, checked
for a visible seam where it repeats (`max_tile_seam_excess`), and the whole pack's
texture memory is checked against `max_pack_bytes`, counted as the game counts it
(SkinPack.texture_bytes), and the pickup, robot and hazard colour images are checked
for the hazards' reserved warning colour as the game checks them (tools/skin_warning.py,
#2452). Only when every check passes is the pack written: the
PNGs and a `skin.json` naming the source, generator and licence of each texture.
A refused pack writes nothing and lists every problem. Slots without an image are
left empty and keep the game's own pattern.

Standard library only; nothing is downloaded and no service is called (DEV-10).
Normally run through tools/make_skin.ps1; docs/skins.md has the whole method.
Usage: python3 tools/make_skin.py <images folder> <id> --source S --generator G --licence L
	[--name N] [--out <folder>] [--slots <slots.json>] [--recipes <folder>]
Without --name the pack is shown by the name of the recipe of the same id
(tools/skin_recipes/, #2787), so a shipped pack made again keeps its menu name;
an id with no recipe is shown by the id.
"""

import argparse
import json
import os
import re
import shutil
import sys

# No __pycache__ folder left beside the tools in the owner's clone.
sys.dont_write_bytecode = True
import skin_png  # noqa: E402
import skin_recipes  # noqa: E402
import skin_warning  # noqa: E402

TOOLS = os.path.dirname(os.path.abspath(__file__))
BUILD_PACKS = os.path.join(TOOLS, "..", "game", "data", "skins")
SLOTS_FILE = os.path.join(BUILD_PACKS, "slots.json")
ID_PATTERN = re.compile(r"^[A-Za-z0-9_-]+$")
MANIFEST = "skin.json"
DEFAULT_ID = "default"


def texture_bytes(px):
	"""Memory of one square texture as RGBA8 with a full mip chain, as SkinPack counts it."""
	return px * px * 16 // 3


def seam_excess(size, rgba):
	"""How much more the image changes across its repeat than anywhere inside it, 0 to 1.

	For every pair of neighbouring columns (and rows) it takes the mean colour
	step between them; the pair where the tile meets its next copy (last and
	first column) is the seam. In a seamless texture the seam is just one more
	pair, no bigger than the biggest inside step, so the result is 0.
	"""
	worst = 0.0
	for across in (True, False):
		steps = []
		for j in range(size):
			k = (j + 1) % size
			total = 0
			for i in range(size):
				a = ((i * size + j) if across else (j * size + i)) * 4
				b = ((i * size + k) if across else (k * size + i)) * 4
				total += abs(rgba[a] - rgba[b]) + abs(rgba[a + 1] - rgba[b + 1]) + abs(rgba[a + 2] - rgba[b + 2])
			steps.append(total / (size * 3 * 255.0))
		worst = max(worst, steps[-1] - max(steps[:-1]))
	return worst


def load_slots(path):
	with open(path, encoding="utf-8") as handle:
		data = json.load(handle)
	slots = []
	for target, spec in data["targets"].items():
		for kind in spec["textures"]:
			slots.append(("%s.%s" % (target, kind), int(spec["texture_px"])))
	return data, slots


def make(images, pack_id, name, source, generator, licence, out, slots_path):
	"""(problems, report lines); the pack is written to out/<id> only without problems."""
	problems = []
	report = []
	if not ID_PATTERN.match(pack_id):
		problems.append("the id may hold only letters, digits, _ and -: %s" % pack_id)
	elif pack_id == DEFAULT_ID:
		# Only the game's own look is off limits. A recipe pack already in the build
		# (#2771) can be made again, then put back with tools/ship_skin.py --replace;
		# tools/push_skin.ps1 still refuses to push a copy under a built-in id.
		problems.append("the build already has a pack \"%s\"; pick another id" % pack_id)
	for label, value in (("source", source), ("generator", generator), ("licence", licence), ("name", name)):
		if not value.strip():
			problems.append("the %s must not be empty" % label)
	if not os.path.isdir(images):
		return problems + ["not a folder: %s" % images], report
	target_dir = os.path.abspath(os.path.join(out, pack_id))
	if target_dir == os.path.abspath(images):
		problems.append("the pack would overwrite the images folder; use --out or another id")
	data, slots = load_slots(slots_path)
	sizes = dict(slots)
	limit = float(data["max_tile_seam_excess"])
	warning_rule = skin_warning.load_rule()
	found = {}
	for entry in sorted(os.listdir(images)):
		stem, extension = os.path.splitext(entry)
		if os.path.isdir(os.path.join(images, entry)):
			continue
		if stem.lower() in sizes:
			if extension.lower() != ".png":
				problems.append("%s: save it as PNG; only PNG images are read" % entry)
			else:
				found[stem.lower()] = entry
		elif extension.lower() == ".png":
			problems.append("%s: not a slot name; name images <target>.<texture>.png, as in %s" % (entry, os.path.basename(slots_path)))
	if not found and not problems:
		problems.append("no slot images in %s" % images)
	made = {}
	total = 0
	for slot, size in slots:
		if slot not in found:
			continue
		try:
			width, height, rgba = skin_png.read(os.path.join(images, found[slot]))
		except (OSError, skin_png.PngError) as error:
			problems.append("%s: %s" % (found[slot], error))
			continue
		pixels = skin_png.resize(width, height, rgba, size)
		excess = seam_excess(size, pixels)
		report.append("%s: %dx%d -> %dx%d, seam %.3f (limit %.3f)" % (found[slot], width, height, size, size, excess, limit))
		if excess > limit:
			problems.append("%s does not tile: it changes %.3f more across its repeat than anywhere inside (limit %.3f)" % (found[slot], excess, limit))
		if skin_warning.checked(slot, warning_rule):
			line, warning = skin_warning.image_problem(slot, size, pixels, warning_rule)
			report.append(line)
			if warning:
				problems.append(warning)
		made[slot] = (pixels, size, skin_png.has_alpha(rgba))
		total += texture_bytes(size)
	budget = int(data["max_pack_bytes"])
	report.append("texture memory: %d of %d bytes" % (total, budget))
	if total > budget:
		problems.append("the textures need %d bytes, over the budget of %d; leave some slots out or lower texture_px" % (total, budget))
	if problems:
		return problems, report
	_write(target_dir, pack_id, name, slots, made, found, source, generator, licence)
	report.append("wrote pack %s to %s" % (pack_id, target_dir))
	return problems, report


def _write(target_dir, pack_id, name, slots, made, found, source, generator, licence):
	"""Writes the pack beside its final place, then swaps it in, so a stopped run leaves no half pack."""
	staging = target_dir + ".partial"
	shutil.rmtree(staging, ignore_errors=True)
	os.makedirs(staging)
	entries = {}
	for slot, _ in slots:
		if slot not in made:
			entries[slot] = ""
			continue
		pixels, size, alpha = made[slot]
		file = "%s.png" % slot
		skin_png.write(os.path.join(staging, file), size, size, pixels, alpha)
		entries[slot] = {
			"file": file,
			"source": "%s (image %s)" % (source.strip(), found[slot]),
			"generator": generator.strip(),
			"licence": licence.strip(),
		}
	manifest = {"id": pack_id, "name": name.strip(), "slots": entries}
	with open(os.path.join(staging, MANIFEST), "w", encoding="utf-8", newline="\n") as handle:
		handle.write(json.dumps(manifest, indent="\t", ensure_ascii=False) + "\n")
	shutil.rmtree(target_dir, ignore_errors=True)
	os.replace(staging, target_dir)


def main(argv):
	parser = argparse.ArgumentParser(description="Turns a folder of slot images into a skin pack.")
	parser.add_argument("images")
	parser.add_argument("id")
	parser.add_argument("--name", default="")
	parser.add_argument("--source", required=True)
	parser.add_argument("--generator", required=True)
	parser.add_argument("--licence", required=True)
	parser.add_argument("--out", default="")
	parser.add_argument("--slots", default=SLOTS_FILE)
	parser.add_argument("--recipes", default=skin_recipes.RECIPES)
	args = parser.parse_args(argv)
	out = args.out or os.path.dirname(os.path.abspath(args.images))
	name = args.name or skin_recipes.shown_name(args.id, args.recipes)
	problems, report = make(args.images, args.id, name, args.source, args.generator,
		args.licence, out, args.slots)
	for line in report:
		print(line)
	if problems:
		print("Pack %s refused, nothing written:" % args.id, file=sys.stderr)
		for problem in problems:
			print("  " + problem, file=sys.stderr)
		return 1
	print("Next: record the source, generator and licence in docs/licences.md, then send it with tools/push_skin.ps1.")
	return 0


if __name__ == "__main__":
	sys.exit(main(sys.argv[1:]))
