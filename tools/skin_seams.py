"""The image side of the workbench's seam route (#1866, SKN-5).

ComfyUI 0.47 on the owner's PC crashes with the tiling add-ons, so the workbench
makes a picture repeat with built-in boxes only (the owner's run on 5 Dec):

1. The picture is made as usual; its edges do not meet.
2. It is shifted by half its size both ways, wrapping, so the old edges form a
   cross through the middle. A soft mask over that cross is repainted.
3. Step 2's bands still touch the border in two spots. Shifted by a quarter,
   those spots sit inside the picture and are repainted the same way.

After each repaint the result is blended in under the mask, so pixels outside it
are kept exactly. Every edge of the final image is then two pixels that were
neighbours inside one picture, so it repeats with no seam whatever the model
draws. Images are RGBA8 bytearrays as in skin_png.
"""


def shift(size, rgba, dx, dy):
	"""`rgba` moved right by dx and down by dy, wrapping round the edges."""
	out = bytearray(len(rgba))
	row = size * 4
	for y in range(size):
		target = ((y + dy) % size) * row
		source = y * row
		cut = (size - dx % size) * 4
		line = rgba[source:source + row]
		out[target:target + row] = line[cut:] + line[:cut]
	return out


def _ramp(distance, full, zero):
	"""1 within `full`, 0 beyond `zero`, a straight fall between: the soft edge."""
	if distance <= full:
		return 1.0
	if distance >= zero:
		return 0.0
	return (zero - distance) / (zero - full)


def cross_mask(size, band):
	"""Weights 0..1: a cross of bands `band` of the size wide through the middle."""
	half = band * size / 2.0
	full = half * 0.6
	centre = size / 2.0 - 0.5
	line = [_ramp(abs(i - centre), full, half) for i in range(size)]
	return [max(line[x], line[y]) for y in range(size) for x in range(size)]


def spots_mask(size, band):
	"""Weights 0..1: two soft discs over where step 2's bands met the border.

	After the quarter shift those places are (3/4, 1/4) and (1/4, 3/4) of the
	size. Each disc is wider than the band, so it covers the whole join.
	"""
	full = band * size * 0.6
	zero = band * size * 0.8
	centres = ((size * 0.75 - 0.5, size * 0.25 - 0.5), (size * 0.25 - 0.5, size * 0.75 - 0.5))
	weights = []
	for y in range(size):
		for x in range(size):
			near = min(((x - cx) ** 2 + (y - cy) ** 2) ** 0.5 for cx, cy in centres)
			weights.append(_ramp(near, full, zero))
	return weights


def mask_image(size, weights):
	"""The mask as an opaque grey RGBA image, white where ComfyUI repaints."""
	out = bytearray(size * size * 4)
	for i, weight in enumerate(weights):
		value = int(weight * 255 + 0.5)
		out[i * 4:i * 4 + 4] = bytes((value, value, value, 255))
	return out


def blend(size, original, repainted, weights):
	"""`repainted` under the mask, `original` elsewhere; outside the mask exactly."""
	out = bytearray(original)
	for i, weight in enumerate(weights):
		if weight <= 0.0:
			continue
		o = i * 4
		for c in range(3):
			out[o + c] = int(original[o + c] * (1.0 - weight) + repainted[o + c] * weight + 0.5)
		out[o + 3] = 255
	return out
