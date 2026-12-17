class_name AcceptanceWallStats
extends RefCounted

## Picture measurements for the `wall_centres` check (#1645,
## `checks/wall_centres_check.gd`): how much fine detail and light a part of a
## picture holds. Where that part lies is `AcceptanceWallView`'s (#2238).

## The judged area is scaled to at most this width first.
const SAMPLE_WIDTH: int = 160
## Half the side of the square, in sample pixels, a pixel is compared with:
## about a plate at the judged distance, wider than a seam, a vein or a band.
const BLUR_RADIUS: int = 6


## Mean luminance and the local contrast `spread`, 0..1, of `area`: each
## pixel's luminance less the mean around it (`BLUR_RADIUS`), so a light's broad
## falloff across the wall does not count as detail, then the 10th to 90th
## percentile spread of that.
static func stats(image: Image, area: Rect2i) -> Dictionary:
	var copy: Image = image.get_region(area.intersection(Rect2i(Vector2i.ZERO, image.get_size())))
	if copy.is_compressed():
		copy.decompress()
	copy.convert(Image.FORMAT_RGB8)
	if copy.get_width() > SAMPLE_WIDTH:
		copy.resize(SAMPLE_WIDTH, maxi(1, copy.get_height() * SAMPLE_WIDTH / copy.get_width()), Image.INTERPOLATE_BILINEAR)
	var width: int = copy.get_width()
	var height: int = copy.get_height()
	var lit: PackedFloat32Array = []
	var total: float = 0.0
	for y: int in height:
		for x: int in width:
			var colour: Color = copy.get_pixel(x, y)
			var luminance: float = 0.2126 * colour.r + 0.7152 * colour.g + 0.0722 * colour.b
			lit.append(luminance)
			total += luminance
	var detail: PackedFloat32Array = local_detail(lit, width, height, BLUR_RADIUS)
	detail.sort()
	var last: int = detail.size() - 1
	var spread: float = detail[roundi(last * 0.9)] - detail[roundi(last * 0.1)]
	return {"mean": snappedf(total / float(lit.size()), 0.0001), "spread": snappedf(spread, 0.0001),
		"area": [area.position.x, area.position.y, area.size.x, area.size.y]}


## Each value of the `width` x `height` grid less the mean of the square
## `radius` around it (clipped at the edges), by a summed-area table.
static func local_detail(values: PackedFloat32Array, width: int, height: int, radius: int) -> PackedFloat32Array:
	var sums: PackedFloat64Array = []
	sums.resize((width + 1) * (height + 1))
	for y: int in height:
		var row: float = 0.0
		for x: int in width:
			row += values[y * width + x]
			sums[(y + 1) * (width + 1) + x + 1] = sums[y * (width + 1) + x + 1] + row
	var out: PackedFloat32Array = []
	out.resize(values.size())
	for y: int in height:
		var top: int = maxi(0, y - radius)
		var bottom: int = mini(height, y + radius + 1)
		for x: int in width:
			var left: int = maxi(0, x - radius)
			var right: int = mini(width, x + radius + 1)
			var box: float = sums[bottom * (width + 1) + right] - sums[top * (width + 1) + right] \
					- sums[bottom * (width + 1) + left] + sums[top * (width + 1) + left]
			out[y * width + x] = values[y * width + x] - box / float((bottom - top) * (right - left))
	return out
