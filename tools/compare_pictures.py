#!/usr/bin/env python3
"""Says whether two PNG pictures show the same thing (issue #2793).

A pull request's picture is compared with the newest main build's picture of the
same place. The two are drawn by different builds on a software renderer, so a
byte comparison would call almost every pair different: PNG encoders may choose
other filters, and a few pixels at an edge can move by one step of colour. So the
pixels are compared, and a pair only differs when more than LIMIT of them moved
by more than STEP in any channel.

Plain Python with zlib only: the job that runs this installs nothing, and the
pictures are a few hundred kilobytes each.

Usage: tools/compare_pictures.py <old.png> <new.png>
Prints "same" (exit 0) or "differs: <why>" (exit 1). A file that is not a PNG
this can read exits 2 with the reason.
"""

import struct
import sys
import zlib

SIGNATURE = b"\x89PNG\r\n\x1a\n"
# Channels per pixel for the 8-bit colour types: grey, RGB, grey+alpha, RGBA.
CHANNELS = {0: 1, 2: 3, 4: 2, 6: 4}
# A channel may move this far and still count as the same pixel.
STEP = 8
# This share of pixels may move further before the pictures differ.
LIMIT = 0.001


class NotReadable(Exception):
	pass


def read(path):
	"""Returns (width, height, channels, raw filtered rows) of an 8-bit PNG."""
	with open(path, "rb") as handle:
		data = handle.read()
	if not data.startswith(SIGNATURE):
		raise NotReadable("%s is not a PNG" % path)
	pos = len(SIGNATURE)
	header = None
	compressed = []
	while pos + 8 <= len(data):
		length, kind = struct.unpack(">I4s", data[pos:pos + 8])
		body = data[pos + 8:pos + 8 + length]
		if len(body) != length:
			raise NotReadable("%s ends inside a chunk" % path)
		if kind == b"IHDR":
			header = struct.unpack(">IIBBBBB", body)
		elif kind == b"IDAT":
			compressed.append(body)
		elif kind == b"IEND":
			break
		pos += 12 + length
	if header is None or not compressed:
		raise NotReadable("%s has no header or no image data" % path)
	width, height, depth, colour, _, _, interlace = header
	if depth != 8 or colour not in CHANNELS or interlace != 0:
		raise NotReadable(
			"%s is depth %d, colour type %d, interlace %d; only plain 8-bit pictures are compared"
			% (path, depth, colour, interlace))
	try:
		raw = zlib.decompress(b"".join(compressed))
	except zlib.error as error:
		raise NotReadable("%s: %s" % (path, error))
	channels = CHANNELS[colour]
	if len(raw) != height * (1 + width * channels):
		raise NotReadable("%s holds %d bytes, not %dx%d pixels" % (path, len(raw), width, height))
	return width, height, channels, raw


def unfilter(width, height, channels, raw):
	"""Undoes the PNG row filters and returns the plain pixel bytes."""
	stride = width * channels
	out = bytearray(height * stride)
	previous = bytearray(stride)
	for y in range(height):
		start = y * (stride + 1)
		kind = raw[start]
		row = bytearray(raw[start + 1:start + 1 + stride])
		if kind == 1:
			for i in range(channels, stride):
				row[i] = (row[i] + row[i - channels]) & 255
		elif kind == 2:
			for i in range(stride):
				row[i] = (row[i] + previous[i]) & 255
		elif kind == 3:
			for i in range(stride):
				left = row[i - channels] if i >= channels else 0
				row[i] = (row[i] + ((left + previous[i]) >> 1)) & 255
		elif kind == 4:
			for i in range(stride):
				a = row[i - channels] if i >= channels else 0
				b = previous[i]
				c = previous[i - channels] if i >= channels else 0
				p = a + b - c
				pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
				if pa <= pb and pa <= pc:
					guess = a
				elif pb <= pc:
					guess = b
				else:
					guess = c
				row[i] = (row[i] + guess) & 255
		elif kind != 0:
			raise NotReadable("row %d has filter %d" % (y, kind))
		out[y * stride:(y + 1) * stride] = row
		previous = row
	return out


def compare(old_path, new_path):
	"""Returns None when the pictures are the same, else why they differ."""
	old = read(old_path)
	new = read(new_path)
	if old[:3] != new[:3]:
		return "the size or colour type changed (%dx%d to %dx%d)" % (old[0], old[1], new[0], new[1])
	# The same encoder on the same pixels gives the same rows: no need to look further.
	if old[3] == new[3]:
		return None
	width, height, channels = new[:3]
	before = unfilter(*old)
	after = unfilter(*new)
	moved = 0
	for start in range(0, len(after), channels):
		for i in range(start, start + channels):
			if abs(before[i] - after[i]) > STEP:
				moved += 1
				break
	pixels = width * height
	if moved > pixels * LIMIT:
		return "%d of %d pixels changed" % (moved, pixels)
	return None


def main(argv):
	if len(argv) != 3:
		print("Usage: %s <old.png> <new.png>" % argv[0], file=sys.stderr)
		return 2
	try:
		why = compare(argv[1], argv[2])
	except (OSError, NotReadable) as error:
		print("compare_pictures: %s" % error, file=sys.stderr)
		return 2
	if why is None:
		print("same")
		return 0
	print("differs: %s" % why)
	return 1


if __name__ == "__main__":
	sys.exit(main(sys.argv))
