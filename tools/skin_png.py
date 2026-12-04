"""PNG reading, writing and resizing for tools/make_skin.py (#1727, SKN-5).

Standard library only, so the pack script runs on the owner's PC and on CI with
nothing installed beyond Python 3. Images are held as RGBA8: a bytearray of
width * height * 4 values, rows top to bottom.
"""

import struct
import zlib

SIGNATURE = b"\x89PNG\r\n\x1a\n"
CHANNELS = {0: 1, 2: 3, 3: 1, 4: 2, 6: 4}


class PngError(Exception):
	"""A file that cannot be read as a PNG, with the reason."""


def read(path):
	"""(width, height, rgba bytearray) of the PNG at `path`."""
	with open(path, "rb") as handle:
		data = handle.read()
	if data[:8] != SIGNATURE:
		raise PngError("not a PNG file")
	header = None
	palette = b""
	alpha = b""
	chunks = []
	pos = 8
	while pos + 8 <= len(data):
		length, kind = struct.unpack(">I4s", data[pos:pos + 8])
		body = data[pos + 8:pos + 8 + length]
		pos += 12 + length
		if kind == b"IHDR":
			header = struct.unpack(">IIBBBBB", body)
		elif kind == b"PLTE":
			palette = body
		elif kind == b"tRNS":
			alpha = body
		elif kind == b"IDAT":
			chunks.append(body)
		elif kind == b"IEND":
			break
	if header is None or not chunks:
		raise PngError("PNG has no header or no image data")
	width, height, depth, color, _, _, interlace = header
	if interlace:
		raise PngError("interlaced PNG; save it again without interlacing")
	if color not in CHANNELS or depth not in (8, 16) or (color == 3 and depth != 8):
		raise PngError("PNG colour type %d at %d bits is not supported; save it as 8-bit RGB or RGBA" % (color, depth))
	try:
		raw = zlib.decompress(b"".join(chunks))
	except zlib.error as error:
		raise PngError("PNG data is damaged (%s)" % error) from error
	pixel = CHANNELS[color] * depth // 8
	rows = _unfilter(raw, width * pixel, height, pixel)
	return width, height, _to_rgba(rows, width, height, color, depth, palette, alpha)


def write(path, width, height, rgba, keep_alpha):
	"""Writes `rgba` as an 8-bit PNG, RGBA when `keep_alpha`, else RGB.

	Rows are unfiltered and compressed at level 9, so the same pixels always
	give the same bytes: the tool test compares a made pack byte for byte.
	"""
	channels = 4 if keep_alpha else 3
	lines = bytearray()
	for y in range(height):
		lines.append(0)
		row = rgba[y * width * 4:(y + 1) * width * 4]
		if keep_alpha:
			lines += row
		else:
			for x in range(width):
				lines += row[x * 4:x * 4 + 3]
	header = struct.pack(">IIBBBBB", width, height, 8, 6 if keep_alpha else 2, 0, 0, 0)
	with open(path, "wb") as handle:
		handle.write(SIGNATURE)
		handle.write(_chunk(b"IHDR", header))
		handle.write(_chunk(b"IDAT", zlib.compress(bytes(lines), 9)))
		handle.write(_chunk(b"IEND", b""))
	return channels


def has_alpha(rgba):
	"""Whether any pixel is less than fully opaque."""
	return any(value != 255 for value in rgba[3::4])


def resize(width, height, rgba, size):
	"""`rgba` resized to `size` x `size`, sampled as a repeating tile.

	Shrinking averages the source pixels each new pixel covers; growing blends
	the two nearest. Both wrap around the edges, so a texture that tiled before
	still tiles after, and a non-square image is stretched rather than cropped
	(a crop would cut the repeat).
	"""
	columns = _weights(width, size)
	wide = []
	for y in range(height):
		base = y * width * 4
		row = []
		for taps in columns:
			for channel in range(4):
				row.append(sum(rgba[base + x * 4 + channel] * weight for x, weight in taps))
		wide.append(row)
	out = bytearray(size * size * 4)
	for y, taps in enumerate(_weights(height, size)):
		for i in range(size * 4):
			value = sum(wide[source][i] * weight for source, weight in taps)
			out[y * size * 4 + i] = min(255, max(0, int(value + 0.5)))
	return out


def _weights(source, target):
	"""For each target pixel, [(source pixel, weight)], wrapping at the edges."""
	scale = source / target
	result = []
	for i in range(target):
		if scale >= 1.0:
			start = i * scale
			end = start + scale
			taps = []
			x = int(start)
			while x < end:
				cover = min(end, x + 1) - max(start, x)
				if cover > 1e-9:
					taps.append((x % source, cover / scale))
				x += 1
		else:
			centre = (i + 0.5) * scale - 0.5
			left = int(centre // 1)
			blend = centre - left
			taps = [(left % source, 1.0 - blend), ((left + 1) % source, blend)]
		result.append(taps)
	return result


def _chunk(kind, body):
	return struct.pack(">I", len(body)) + kind + body + struct.pack(">I", zlib.crc32(kind + body) & 0xFFFFFFFF)


def _unfilter(raw, stride, height, pixel):
	if len(raw) < (stride + 1) * height:
		raise PngError("PNG data is cut short")
	rows = []
	previous = bytearray(stride)
	for y in range(height):
		kind = raw[y * (stride + 1)]
		line = bytearray(raw[y * (stride + 1) + 1:(y + 1) * (stride + 1)])
		if kind == 1:
			for i in range(pixel, stride):
				line[i] = (line[i] + line[i - pixel]) & 255
		elif kind == 2:
			for i in range(stride):
				line[i] = (line[i] + previous[i]) & 255
		elif kind == 3:
			for i in range(stride):
				left = line[i - pixel] if i >= pixel else 0
				line[i] = (line[i] + ((left + previous[i]) >> 1)) & 255
		elif kind == 4:
			for i in range(stride):
				a = line[i - pixel] if i >= pixel else 0
				b = previous[i]
				c = previous[i - pixel] if i >= pixel else 0
				p = a + b - c
				pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
				line[i] = (line[i] + (a if pa <= pb and pa <= pc else b if pb <= pc else c)) & 255
		elif kind != 0:
			raise PngError("PNG row filter %d is not valid" % kind)
		rows.append(line)
		previous = line
	return rows


def _to_rgba(rows, width, height, color, depth, palette, alpha):
	step = depth // 8
	out = bytearray(width * height * 4)
	for y, line in enumerate(rows):
		samples = line[::step] if step == 2 else line
		for x in range(width):
			o = (y * width + x) * 4
			if color == 0:
				g = samples[x]
				out[o:o + 4] = bytes((g, g, g, 255))
			elif color == 4:
				g = samples[x * 2]
				out[o:o + 4] = bytes((g, g, g, samples[x * 2 + 1]))
			elif color == 2:
				out[o:o + 4] = bytes((samples[x * 3], samples[x * 3 + 1], samples[x * 3 + 2], 255))
			elif color == 6:
				out[o:o + 4] = samples[x * 4:x * 4 + 4]
			else:
				index = samples[x]
				if index * 3 + 2 >= len(palette):
					raise PngError("PNG palette index %d is missing" % index)
				opacity = alpha[index] if index < len(alpha) else 255
				out[o:o + 4] = bytes((palette[index * 3], palette[index * 3 + 1], palette[index * 3 + 2], opacity))
	return out
