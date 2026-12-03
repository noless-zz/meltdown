#!/usr/bin/env python3
"""Draws the input images for tools/test_make_skin.sh (#1727) into a folder.

PNGs in the repository go through Git LFS, and the tool test job checks out
pointers only, so the inputs are drawn when the test runs. Same pixels on every
run. Usage: python3 draw.py <folder>; writes <folder>/good and <folder>/seam.
"""

import math
import os
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
import skin_png  # noqa: E402


def draw(width, height, colour):
	pixels = bytearray()
	for y in range(height):
		for x in range(width):
			pixels += bytes(colour(x, y))
	return pixels


def waves(width, height, phase):
	"""Two waves across and three down, whole cycles, so the image repeats seamlessly."""
	def colour(x, y):
		value = int(128 + 60 * (math.sin(2 * math.pi * (x / width * 2 + phase)) + math.cos(2 * math.pi * y / height * 3)))
		return (value, min(255, value + 30), max(0, value - 40), 255)
	return colour


def ramp(x, y):
	"""Dark at the left edge, light at the right, so the repeat shows a jump."""
	value = int(255 * x / 23)
	return (value, value, value, 255)


def main(out):
	good = os.path.join(out, "good")
	seam = os.path.join(out, "seam")
	os.makedirs(good, exist_ok=True)
	os.makedirs(seam, exist_ok=True)
	skin_png.write(os.path.join(good, "mine_wall_rock.albedo.png"), 24, 24, draw(24, 24, waves(24, 24, 0.0)), False)
	skin_png.write(os.path.join(good, "mine_wall_rock.roughness.png"), 24, 24, draw(24, 24, waves(24, 24, 0.3)), False)
	skin_png.write(os.path.join(good, "cockpit.albedo.png"), 32, 24, draw(32, 24, waves(32, 24, 0.1)), False)
	skin_png.write(os.path.join(seam, "mine_wall_rock.albedo.png"), 24, 24, draw(24, 24, ramp), False)
	skin_png.write(os.path.join(seam, "cockpit.albedo.png"), 24, 24, draw(24, 24, waves(24, 24, 0.0)), False)


if __name__ == "__main__":
	main(sys.argv[1])
