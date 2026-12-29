class_name CoopWatchHeld
extends RefCounted

## Whether the watched picture stands still between two drawings (#3199): with a slower
## rate the screen keeps the last picture, and is never black. A few frames of it are
## read back after the measuring, since reading one costs more than drawing it.

## Read this small, a picture still shows whether anything is in it.
const SMALL: Vector2i = Vector2i(64, 36)
## The brightest channel of a picture that is not black.
const LEAST_LIGHT: float = 0.02

## The pictures read back, and how many had been drawn by then.
var _images: Array[Image] = []
var _drawn: Array[int] = []


func add(image: Image, drawn: int) -> void:
	_images.append(image)
	_drawn.append(drawn)


func count() -> int:
	return _images.size()


## "" when no picture is black, those of one drawing are the same, and at least one
## drawing was seen twice where `every` is above 1.
func problem(every: int) -> String:
	var kept: int = 0
	for index: int in _images.size():
		if _images[index] == null or _images[index].is_empty():
			return "the picture could not be read back"
		if light_of(_images[index]) < LEAST_LIGHT:
			return "the picture is black %d frames in" % index
		if index > 0 and _drawn[index] == _drawn[index - 1]:
			kept += 1
			if _images[index].get_data() != _images[index - 1].get_data():
				return "the picture changed %d frames in, with none drawn" % index
	return "no picture was kept for a second frame" if every > 1 and kept == 0 else ""


## The brightest channel anywhere in `image` made small.
static func light_of(image: Image) -> float:
	var small: Image = image.duplicate() as Image
	small.convert(Image.FORMAT_RGB8)
	small.resize(SMALL.x, SMALL.y, Image.INTERPOLATE_BILINEAR)
	var most: int = 0
	for value: int in small.get_data():
		most = maxi(most, value)
	return most / 255.0
