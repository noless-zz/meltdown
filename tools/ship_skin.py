#!/usr/bin/env python3
"""Puts a made skin pack into the build, in game/data/skins/<id> (#2759, SKN-1, SKN-3).

The game reads a pack's PNGs as raw bytes (game/view/skin_pack.gd). Godot would
import a PNG under res:// as a texture and leave the raw file out of the APK,
so beside each PNG this writes `<name>.png.import` holding only
`importer="keep"`: the file then goes into the build exactly as it is. The test
game/tests/test_skin_build_packs.gd fails on a built-in PNG without it.

Only `skin.json` and the PNGs it names are copied. The pack must already have
passed the pack script (tools/make_skin.py); the game's own loader checks it
again in the unit tests. Its licence row in docs/licences.md is still needed
before the pull request merges.

Standard library only. Usage: python3 tools/ship_skin.py <pack folder> [--root <folder>] [--replace]
"""

import argparse
import json
import os
import re
import shutil
import sys

TOOLS = os.path.dirname(os.path.abspath(__file__))
BUILD_PACKS = os.path.join(TOOLS, "..", "game", "data", "skins")
ID_PATTERN = re.compile(r"^[A-Za-z0-9_-]+$")
MANIFEST = "skin.json"
KEEP_IMPORT = '[remap]\n\nimporter="keep"\n'
RESERVED = ("default",)


class ShipError(Exception):
	pass


def pack_files(pack_dir):
	"""The pack's id and the PNG file names its skin.json names."""
	pack_id = os.path.basename(os.path.normpath(pack_dir))
	if not ID_PATTERN.match(pack_id):
		raise ShipError("%s: a pack id may hold only letters, digits, _ and -" % pack_id)
	if pack_id in RESERVED:
		raise ShipError("%s is the game's own pack and is not replaced" % pack_id)
	path = os.path.join(pack_dir, MANIFEST)
	if not os.path.isfile(path):
		raise ShipError("%s has no %s" % (pack_dir, MANIFEST))
	with open(path, encoding="utf-8") as handle:
		try:
			data = json.load(handle)
		except ValueError as error:
			raise ShipError("%s: invalid JSON (%s)" % (MANIFEST, error))
	if data.get("id") != pack_id:
		raise ShipError("%s names the id %r, not the folder's %r" % (MANIFEST, data.get("id"), pack_id))
	files = []
	for slot, entry in sorted(data.get("slots", {}).items()):
		if not isinstance(entry, dict):
			continue
		name = entry.get("file", "")
		if os.path.basename(name) != name or not name.lower().endswith(".png"):
			raise ShipError("%s: %r is not a PNG in the pack's folder" % (slot, name))
		if not os.path.isfile(os.path.join(pack_dir, name)):
			raise ShipError("%s: %s is missing" % (slot, name))
		if not entry.get("licence") or not entry.get("generator"):
			raise ShipError("%s: names no generator or licence" % slot)
		files.append(name)
	if not files:
		raise ShipError("%s fills no slot with a picture" % pack_id)
	return pack_id, sorted(set(files))


def ship(pack_dir, root=BUILD_PACKS, replace=False):
	"""Copies the pack into root/<id> with a keep import beside each PNG; returns that folder."""
	pack_id, files = pack_files(pack_dir)
	dest = os.path.join(root, pack_id)
	if os.path.exists(dest):
		if not replace:
			raise ShipError("%s is already in the build; add --replace to put this one in its place" % pack_id)
		shutil.rmtree(dest)
	os.makedirs(dest)
	shutil.copyfile(os.path.join(pack_dir, MANIFEST), os.path.join(dest, MANIFEST))
	for name in files:
		shutil.copyfile(os.path.join(pack_dir, name), os.path.join(dest, name))
		with open(os.path.join(dest, name + ".import"), "w", encoding="utf-8", newline="\n") as handle:
			handle.write(KEEP_IMPORT)
	return dest


def main(argv):
	parser = argparse.ArgumentParser(description="Puts a made skin pack into the build.")
	parser.add_argument("pack", help="the pack's folder, named after its id")
	parser.add_argument("--root", default=BUILD_PACKS, help="where the build's packs are")
	parser.add_argument("--replace", action="store_true", help="replace a pack of the same id")
	args = parser.parse_args(argv)
	try:
		dest = ship(args.pack, args.root, args.replace)
	except ShipError as error:
		print("Pack not shipped: %s" % error)
		return 1
	print("Shipped %s; add its rows to docs/licences.md" % os.path.relpath(dest))
	return 0


if __name__ == "__main__":
	sys.exit(main(sys.argv[1:]))
