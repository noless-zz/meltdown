class_name RoomColours
extends RefCounted

## A room code shown and typed as colours (#2702, MP-4): a sequence of
## `LENGTH` different colours out of the 16 in `data/coop/room_colours.json`
## (ARC-4), each with its name and a short symbol of three letters drawn on
## its tile, so a colour-blind player reads the symbol and anyone can read it
## out ("red, teal, navy..."). Colours never repeat in one code, so each is
## one press on the pad.
##
## It is only how a code looks: the room server, the relay and the network
## still use the five-letter `RoomCodes`, so nothing on the wire changes and
## the server needs no update. Every letter code has exactly one colour code
## and back: the letters are read as a number (base 17) and that number picks
## the colours as the number-th way to line up `LENGTH` of the 16 (a
## permutation ranking). Six colours are needed for that, since five give
## only 524,160 codes and there are 17^5 = 1,419,857 letter codes.

const FILE: String = "res://data/coop/room_colours.json"
const COUNT: int = 16
const LENGTH: int = 6

## {"name": String, "symbol": String, "color": Color, "dark_ink": bool} per colour, in the file's order.
var colours: Array[Dictionary] = []
## Why the file was refused; empty when read.
var error: String = ""


static func load_file(path: String = FILE) -> RoomColours:
	return parse(FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else "")


static func parse(text: String) -> RoomColours:
	var read: RoomColours = RoomColours.new()
	var data: Variant = JSON.parse_string(text)
	if not data is Dictionary or not (data as Dictionary).get("colours") is Array:
		read.error = "room colours: not an object with a colours list"
		return read
	var names: Dictionary = {}
	var symbols: Dictionary = {}
	for entry: Variant in data["colours"]:
		if not entry is Dictionary or not (entry as Dictionary).get("name") is String \
				or not (entry as Dictionary).get("symbol") is String \
				or not (entry as Dictionary).get("rgb") is Array or (entry["rgb"] as Array).size() != 3:
			read.error = "room colours: each colour needs a name, a symbol and an rgb of three numbers"
			return read
		var rgb: Array = entry["rgb"]
		read.colours.append({"name": str(entry["name"]), "symbol": str(entry["symbol"]),
			"color": Color(float(rgb[0]), float(rgb[1]), float(rgb[2])), "dark_ink": str(entry.get("ink", "dark")) == "dark"})
		names[str(entry["name"])] = true
		symbols[str(entry["symbol"]).strip_edges()] = true
	if read.colours.size() != COUNT or names.size() != COUNT or symbols.size() != COUNT or symbols.has(""):
		read.error = "room colours: %d different names and %d different symbols, need %d of each" % [
			names.size(), symbols.size(), COUNT]
		read.colours.clear()
	return read


## The colours (indices into `colours`) of letter code `code`; empty for a
## code that is not one (`RoomCodes.normalise`).
static func of_code(code: String) -> Array[int]:
	var picked: Array[int] = []
	var letters: String = RoomCodes.normalise(code)
	if letters == "":
		return picked
	var number: int = 0
	for letter: String in letters:
		number = number * RoomCodes.ALPHABET.length() + RoomCodes.ALPHABET.find(letter)
	var left: Array[int] = []
	for index: int in COUNT:
		left.append(index)
	var digits: Array[int] = []
	for place: int in LENGTH:  # Mixed radix 11, 12, ..., 16 from the last place.
		var radix: int = COUNT - LENGTH + 1 + place
		digits.push_front(number % radix)
		number /= radix
	for digit: int in digits:
		picked.append(left[digit])
		left.remove_at(digit)
	return picked


## The letter code of `picked`, or "" when it is not `LENGTH` different
## colours or is past the last letter code.
static func code_of(picked: Array[int]) -> String:
	if picked.size() != LENGTH:
		return ""
	var left: Array[int] = []
	for index: int in COUNT:
		left.append(index)
	var number: int = 0
	for place: int in LENGTH:
		var at: int = left.find(picked[place])
		if at < 0:
			return ""
		number = number * (COUNT - place) + at
		left.remove_at(at)
	var size: int = RoomCodes.ALPHABET.length()
	var last: int = 1
	for letter: int in RoomCodes.LENGTH:
		last *= size
	if number >= last:
		return ""
	var letters: String = ""
	for letter: int in RoomCodes.LENGTH:
		letters = RoomCodes.ALPHABET[number % size] + letters
		number /= size
	return letters


## The names of `picked`, joined by `between`.
func names_of(picked: Array[int], between: String = ", ") -> String:
	var said: Array[String] = []
	for index: int in picked:
		said.append(str(colours[index]["name"]) if index >= 0 and index < colours.size() else "?")
	return between.join(said)
