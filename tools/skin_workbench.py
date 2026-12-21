#!/usr/bin/env python3
"""Makes a skin pack from the prompt files with the ComfyUI on this PC (#1866, SKN-5).

For each prompt file in game/data/skin_prompts/ (or one slot), it sends the
prompt and negative prompt, plus the developer's own words, to ComfyUI as three
jobs built from built-in boxes only (tools/comfy/*.json; the seam route is in
tools/skin_seams.py), saves `<target>.albedo.png` in one images folder, and then
builds the pack from that folder with tools/make_skin.py. Images are made at
`size` (1024) and the pack script scales the 512 slots down.

Everything that varies lives in tools/skin_workbench.json: the server address,
the model, the sampler settings and where the images go. Each image's seed and
settings are kept in `workbench.json` in the images folder and written into the
pack's skin.json. A failed job, a server that stops and a missing model each end
the run with one plain message; the images already made stay where they are.

Standard library only; it calls only the local ComfyUI, with no account or key
(DEV-10). Normally run through tools/skin_workbench.ps1; docs/skins.md has the
steps. With --recipe <id> (tools/skin_recipes/, #2196) each slot's prompt is the
prompt file's prompt, the recipe's shared words, the slot's own words, then
--words; the pack id defaults to the recipe id, and a pack made under the recipe's own
id is shown by the recipe's name (#2787). Any other pack is shown by its id.
Usage: python3 tools/skin_workbench.py [<pack>] [--recipe R] [--slot S] [--words W]
	[--seed N] [--settings F] [--out-dir D] [--slots F] [--prompts D] [--recipes D]
"""

import argparse
import json
import os
import random
import sys
import tempfile
import time

sys.dont_write_bytecode = True
import comfy_client  # noqa: E402
import make_skin  # noqa: E402
import skin_png  # noqa: E402
import skin_recipes  # noqa: E402
import skin_seams  # noqa: E402

TOOLS = os.path.dirname(os.path.abspath(__file__))
SETTINGS = os.path.join(TOOLS, "skin_workbench.json")
GRAPHS = os.path.join(TOOLS, "comfy")
PROMPTS = os.path.join(TOOLS, "..", "game", "data", "skin_prompts")
RECORD = "workbench.json"
STEPS = (("picture", "1/3 picture"), ("join_edges", "2/3 joining the edges"), ("finish_joins", "3/3 finishing the joins"))
NEEDED = ("server", "model", "model_licence", "size", "steps", "cfg", "sampler", "scheduler",
	"repaint_denoise", "repaint_band", "out_dir", "job_timeout_s", "poll_s")


def read_prompt(path):
	"""(prompt, negative) from the fenced blocks under "## Prompt" and "## Negative prompt"."""
	with open(path, encoding="utf-8") as handle:
		text = handle.read().replace("\r\n", "\n")
	found = {}
	for heading in ("Prompt", "Negative prompt"):
		start = text.find("## %s\n\n```text\n" % heading)
		if start < 0:
			raise comfy_client.WorkbenchError("%s has no \"## %s\" block" % (os.path.basename(path), heading))
		start = text.find("\n", text.find("```text", start)) + 1
		found[heading] = text[start:text.find("```", start)].strip()
	return found["Prompt"], found["Negative prompt"]


def fill(graph, values):
	"""The graph with every "$name" value replaced by values[name], keeping its type."""
	if isinstance(graph, dict):
		return {key: fill(value, values) for key, value in graph.items()}
	if isinstance(graph, list):
		return [fill(value, values) for value in graph]
	if isinstance(graph, str) and graph.startswith("$"):
		return values[graph[1:]]
	return graph


def load_settings(path):
	with open(path, encoding="utf-8") as handle:
		settings = json.load(handle)
	missing = [key for key in NEEDED if key not in settings]
	if missing:
		raise comfy_client.WorkbenchError("%s lacks %s" % (path, ", ".join(missing)))
	return settings


def _png_bytes(size, rgba):
	handle, path = tempfile.mkstemp(suffix=".png")
	os.close(handle)
	try:
		skin_png.write(path, size, size, rgba, False)
		with open(path, "rb") as source:
			return source.read()
	finally:
		os.remove(path)


def _decode(data, size, label):
	handle, path = tempfile.mkstemp(suffix=".png")
	try:
		with os.fdopen(handle, "wb") as target:
			target.write(data)
		width, height, rgba = skin_png.read(path)
	except skin_png.PngError as error:
		raise comfy_client.WorkbenchError("the %s image from ComfyUI is unreadable: %s" % (label, error)) from None
	finally:
		os.remove(path)
	if width != size or height != size:
		rgba = skin_png.resize(width, height, rgba, size)
	return rgba


def make_slot(comfy, settings, graphs, pack, slot, prompt, negative, seed, say):
	"""Runs the three jobs for one slot and returns its repeating RGBA image."""
	size = int(settings["size"])
	band = float(settings["repaint_band"])
	base = {"model": settings["model"], "prompt": prompt, "negative": negative, "size": size,
		"steps": int(settings["steps"]), "cfg": float(settings["cfg"]), "sampler": settings["sampler"],
		"scheduler": settings["scheduler"], "denoise": float(settings["repaint_denoise"])}
	image = None
	for index, (step, label) in enumerate(STEPS):
		started = time.monotonic()
		values = dict(base, seed=seed + index, prefix="meltdown/%s_%s_%s" % (pack, slot, step))
		if step == "picture":
			say("[%s] %s (seed %d) ..." % (slot, label, seed))
			image = _decode(comfy.run(fill(graphs[step], values), "%s %s" % (slot, step)), size, step)
			say("[%s] %s done (%.0f s)" % (slot, label, time.monotonic() - started))
			continue
		say("[%s] %s ..." % (slot, label))
		if step == "join_edges":
			image = skin_seams.shift(size, image, size // 2, size // 2)
			weights = skin_seams.cross_mask(size, band)
		else:
			image = skin_seams.shift(size, image, size // 4, size // 4)
			weights = skin_seams.spots_mask(size, band)
		values["image"] = comfy.upload("meltdown_%s_%s.png" % (slot, step), _png_bytes(size, image))
		values["mask"] = comfy.upload("meltdown_%s_%s_mask.png" % (slot, step), _png_bytes(size, skin_seams.mask_image(size, weights)))
		repainted = _decode(comfy.run(fill(graphs[step], values), "%s %s" % (slot, step)), size, step)
		image = skin_seams.blend(size, image, repainted, weights)
		say("[%s] %s done (%.0f s)" % (slot, label, time.monotonic() - started))
	return image


def describe(settings, slot, seed, words, recipe_id=""):
	text = "made with tools/skin_workbench.py from game/data/skin_prompts/%s.md, seed %d, %d px, %d steps, cfg %s, %s / %s, repaint denoise %s, band %s" % (
		slot, seed, int(settings["size"]), int(settings["steps"]), settings["cfg"], settings["sampler"],
		settings["scheduler"], settings["repaint_denoise"], settings["repaint_band"])
	text += ", recipe %s" % recipe_id if recipe_id else ""
	return text + (", own words: %s" % words if words else "")


def run(args, say=print):
	"""0 when the pack was written; otherwise prints why and returns 1."""
	settings_path = os.path.abspath(args.settings)
	try:
		settings = load_settings(settings_path)
		slots_data, slot_list = make_skin.load_slots(args.slots)
		targets = list(slots_data["targets"].keys())
		if args.slot and args.slot not in targets:
			raise comfy_client.WorkbenchError("no slot \"%s\"; the slots are %s" % (args.slot, ", ".join(targets)))
		chosen = [args.slot] if args.slot else targets
		recipe = skin_recipes.load(args.recipe, targets, args.recipes) if args.recipe else None
		prompts = {slot: read_prompt(os.path.join(args.prompts, "%s.md" % slot)) for slot in chosen}
		graphs = {}
		for step, _ in STEPS:
			with open(os.path.join(GRAPHS, "%s.json" % step), encoding="utf-8") as handle:
				graphs[step] = json.load(handle)
		comfy = comfy_client.Comfy(settings["server"], settings_path, settings["job_timeout_s"], settings["poll_s"])
		comfy.check_alive()
		models = comfy.models()
		if models is not None and settings["model"] not in models:
			raise comfy_client.WorkbenchError(
				"ComfyUI has no model \"%s\" (\"model\" in %s). It has: %s. Put the file in Comfy Desktop's models\\checkpoints folder or change the setting."
				% (settings["model"], settings_path, ", ".join(models) or "none"))
	except (comfy_client.WorkbenchError, skin_recipes.RecipeError, OSError, ValueError) as error:
		say("Stopped: %s" % error)
		return 1
	out_dir = os.path.abspath(os.path.expanduser(args.out_dir or settings["out_dir"]))
	images = os.path.join(out_dir, "%s_images" % args.pack)
	os.makedirs(images, exist_ok=True)
	record_path = os.path.join(images, RECORD)
	record = {}
	if os.path.isfile(record_path):
		with open(record_path, encoding="utf-8") as handle:
			record = json.load(handle)
	rng = random.Random()
	for count, slot in enumerate(chosen):
		seed = args.seed + count * 10 if args.seed is not None else rng.randrange(1, 2 ** 31)
		try:
			prompt, negative = skin_recipes.compose(prompts[slot][0], prompts[slot][1], recipe, slot, args.words)
		except skin_recipes.RecipeError as error:
			say("Stopped: %s" % error)
			return 1
		started = time.monotonic()
		try:
			image = make_slot(comfy, settings, graphs, args.pack, slot, prompt, negative, seed, say)
		except comfy_client.WorkbenchError as error:
			say("Stopped at %s: %s" % (slot, error))
			say("Images already made stay in %s; run again with -Slot for the rest." % images)
			return 1
		file = "%s.albedo.png" % slot
		size = int(settings["size"])
		skin_png.write(os.path.join(images, file), size, size, image, False)
		record[file] = describe(settings, slot, seed, args.words, args.recipe)
		with open(record_path, "w", encoding="utf-8", newline="\n") as handle:
			handle.write(json.dumps(record, indent="\t", ensure_ascii=False) + "\n")
		say("[%s] saved %s (%.0f s)" % (slot, os.path.join(images, file), time.monotonic() - started))
	return pack_images(images, args.pack, out_dir, args.slots, settings, record, say, shown_name(args.pack, recipe))


def shown_name(pack, recipe):
	"""The name the menu shows (#2787): the recipe's when the pack has the recipe's id, else the id.
	A pack given its own id with -Pack is the developer's variant, so it keeps that id as its name."""
	if recipe is not None and pack == recipe["id"]:
		return recipe["name"].strip()
	return pack


def pack_images(images, pack, out_dir, slots_path, settings, record, say, name=""):
	"""Builds the pack with make_skin, then names each generated image's own seed and settings."""
	generator = "%s in ComfyUI (local HTTP API, built-in nodes), driven by tools/skin_workbench.py" % settings["model"]
	problems, report = make_skin.make(images, pack, name or pack, "images folder %s" % images, generator,
		settings["model_licence"], out_dir, slots_path)
	for line in report:
		say(line)
	if problems:
		say("Pack %s refused, nothing written:" % pack)
		for problem in problems:
			say("  " + problem)
		say("The images stay in %s." % images)
		return 1
	manifest_path = os.path.join(out_dir, pack, make_skin.MANIFEST)
	with open(manifest_path, encoding="utf-8") as handle:
		manifest = json.load(handle)
	for slot, entry in manifest["slots"].items():
		image = "%s.png" % slot
		if isinstance(entry, dict) and image in record:
			entry["source"] = record[image]
		elif isinstance(entry, dict):
			# Added to the folder by hand: say so rather than claim the model made it.
			entry["source"] = "image %s added to the workbench's images folder by hand" % image
			entry["generator"] = "not recorded; name it in docs/licences.md"
			entry["licence"] = "not recorded; name it in docs/licences.md"
	with open(manifest_path, "w", encoding="utf-8", newline="\n") as handle:
		handle.write(json.dumps(manifest, indent="\t", ensure_ascii=False) + "\n")
	say("Next: preview with tools\\skin_preview.ps1 %s -Root %s, then send it with tools\\push_skin.ps1 %s"
		% (pack, out_dir, os.path.join(out_dir, pack)))
	return 0


def main(argv, say=None):
	"""The command line; the skin window (#2200) calls this too, with its own `say`, so both share one path."""
	say = say or (lambda line: print(line, flush=True))
	parser = argparse.ArgumentParser(description="Makes a skin pack with the local ComfyUI.")
	parser.add_argument("pack", nargs="?", default="")
	parser.add_argument("--recipe", default="")
	parser.add_argument("--recipes", default=skin_recipes.RECIPES)
	parser.add_argument("--slot", default="")
	parser.add_argument("--words", default="")
	parser.add_argument("--seed", type=int, default=None)
	parser.add_argument("--settings", default=SETTINGS)
	parser.add_argument("--out-dir", default="")
	parser.add_argument("--slots", default=make_skin.SLOTS_FILE)
	parser.add_argument("--prompts", default=PROMPTS)
	args = parser.parse_args(argv)
	args.pack = args.pack or args.recipe
	if not args.pack:
		say("Stopped: name a pack, or a recipe with --recipe")
		return 1
	if not make_skin.ID_PATTERN.match(args.pack):
		say("Stopped: the pack name may hold only letters, digits, _ and -: %s" % args.pack)
		return 1
	return run(args, say)


if __name__ == "__main__":
	sys.exit(main(sys.argv[1:]))
