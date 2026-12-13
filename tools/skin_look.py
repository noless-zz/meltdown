#!/usr/bin/env python3
"""Measures whether a recipe's picture looks like its recipe (#2277, SKN-2, SKN-5).

Compares the albedo a recipe made for one slot with the albedo made for the same
slot with no recipe and the same seed, and checks the recipe's `look` for that
slot (tools/skin_recipes.py): the share of near-white pixels (snow and frost)
must lie in `white_share` [least, most], so the recipe shows and the surface
still stays mid-dark enough for robots and pickups to read against it, and the
mean colour difference from the plain picture must be at least `differs_by`.

Make the two on the PC, then measure (the seed must be the same):

	powershell -ExecutionPolicy Bypass -File tools\\skin_workbench.ps1 -Pack plain_rock -Slot mine_wall_rock -Seed 7
	powershell -ExecutionPolicy Bypass -File tools\\skin_workbench.ps1 -Pack winter_rock -Recipe winter_holiday -Slot mine_wall_rock -Seed 7
	python tools\\skin_look.py winter_holiday mine_wall_rock $HOME\\skins\\winter_rock_images\\mine_wall_rock.albedo.png $HOME\\skins\\plain_rock_images\\mine_wall_rock.albedo.png

Prints one line per measure and exits 1 when one is outside the recipe's look.
Standard library only.
"""

import argparse
import json
import sys

import skin_png
import skin_recipes

## A pixel counts as snow or frost when it is this light and this little coloured (0 to 1).
WHITE_LIGHTNESS = 0.7
WHITE_CHROMA = 0.15


def white_share(width, height, rgba):
	"""The share (0 to 1) of pixels light and nearly grey enough to read as snow or frost."""
	white = 0
	count = width * height
	for index in range(0, count * 4, 4):
		red, green, blue = rgba[index] / 255.0, rgba[index + 1] / 255.0, rgba[index + 2] / 255.0
		lightness = 0.2126 * red + 0.7152 * green + 0.0722 * blue
		if lightness >= WHITE_LIGHTNESS and max(red, green, blue) - min(red, green, blue) <= WHITE_CHROMA:
			white += 1
	return white / count if count else 0.0


def difference(first, second):
	"""The mean absolute colour difference (0 to 1) of two (width, height, rgba) pictures,
	the second scaled to the first's size."""
	width, height, rgba = first
	other = second[2] if second[:2] == (width, height) else skin_png.resize(second[0], second[1], second[2], width)
	total = 0
	for index in range(0, width * height * 4, 4):
		total += abs(rgba[index] - other[index]) + abs(rgba[index + 1] - other[index + 1]) \
			+ abs(rgba[index + 2] - other[index + 2])
	return total / (width * height * 3 * 255.0) if width * height else 0.0


def measure(look, made, plain):
	"""(lines, ok) for the recipe slot's `look` against the two pictures."""
	least, most = look["white_share"]
	share = white_share(*made)
	plain_share = white_share(*plain)
	differs = difference(made, plain)
	share_ok = least <= share <= most
	differs_ok = differs >= look["differs_by"]
	lines = [
		"%s white share %.2f (wanted %.2f to %.2f; the plain picture has %.2f)"
		% ("ok  " if share_ok else "FAIL", share, least, most, plain_share),
		"%s colour difference from the plain picture %.2f (wanted at least %.2f)"
		% ("ok  " if differs_ok else "FAIL", differs, look["differs_by"]),
	]
	return lines, share_ok and differs_ok


def main(argv):
	parser = argparse.ArgumentParser(description="Measures a recipe's picture against the plain one.")
	parser.add_argument("recipe")
	parser.add_argument("slot")
	parser.add_argument("made", help="the albedo made with the recipe")
	parser.add_argument("plain", help="the albedo made with no recipe and the same seed")
	parser.add_argument("--recipes", default=skin_recipes.RECIPES)
	parser.add_argument("--slots", default=skin_recipes.SLOTS)
	args = parser.parse_args(argv)
	try:
		with open(args.slots, encoding="utf-8") as handle:
			targets = list(json.load(handle)["targets"].keys())
		recipe = skin_recipes.load(args.recipe, targets, args.recipes)
		look = recipe.get("look", {}).get(args.slot)
		if look is None:
			print("Stopped: recipe %s has no look for %s to measure" % (args.recipe, args.slot))
			return 1
		made = skin_png.read(args.made)
		plain = skin_png.read(args.plain)
	except (skin_recipes.RecipeError, skin_png.PngError, OSError) as error:
		print("Stopped: %s" % error)
		return 1
	lines, ok = measure(look, made, plain)
	print("\n".join(lines))
	return 0 if ok else 1


if __name__ == "__main__":
	sys.exit(main(sys.argv[1:]))
