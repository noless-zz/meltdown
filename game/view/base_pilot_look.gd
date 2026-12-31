class_name BasePilotLook
extends RefCounted

## How a teammate is drawn in a home base (#3298; MP-10, CRW-2, ARC-4), read from
## `res://data/coop/base_pilots.json`: a colour for each number, the paints, the
## times and distances of coming and going, the body's measures and its pieces.
##
## A piece is a `box`, `sphere`, `cylinder` or `capsule` in metres in the space of
## its `bone`: `head` has its origin between the eyes, `torso` at the neck, `legs`
## on the floor, `glove` at the hand, all facing -z. `upper_arm` and `forearm` hang
## from their joint and are one long, as each is stretched to its joints. A piece
## with `both` stands on both sides, and the arms and gloves are built for both.

const FILE: String = "res://data/coop/base_pilots.json"
const BONES: Array[String] = ["head", "torso", "legs", "upper_arm", "forearm", "glove"]
const SHAPES: Array[String] = ["box", "sphere", "cylinder", "capsule"]
## The two paints made from the pilot's colour, before the file's own in the shader.
const SUIT_PAINTS: Array[String] = ["suit", "suit_dark"]
const PAINTS: Array[String] = ["shell", "visor", "boots", "number"]
## Inclusive range of each number of "times" and "frame".
const TIMES: Dictionary[String, Array] = {
	"blend_s": [0.02, 0.5], "fade_s": [0.05, 1.0], "hop_m": [0.2, 3.0], "near_gone_m": [0.5, 1.0],
	"near_full_m": [0.55, 2.0], "body_turn_deg": [0.0, 90.0],
}
const LENGTHS: Dictionary[String, Array] = {
	"torso_m": [0.3, 0.7], "hip_rest_m": [0.3, 1.0], "upper_arm_m": [0.1, 0.4], "forearm_m": [0.1, 0.4],
}
const POINTS: Array[String] = ["neck_m", "shoulder_m", "wrist_m", "rest_hand_m"]

## Why the file was rejected, naming the field; "" when it was read.
var error: String = ""
## By number, the first is pilot 1's.
var colours: Array[Color] = []
var suit_dark_share: float = 0.5
var visor_glow: float = 0.0
## In `PAINTS`' order.
var paints: Array[Color] = []
var times: Dictionary[String, float] = {}
var lengths: Dictionary[String, float] = {}
var points: Dictionary[String, Vector3] = {}
var pieces: Array[Dictionary] = []
var numbers: Array[Dictionary] = []


func _init(text: String = FileAccess.get_file_as_string(FILE)) -> void:
	var raw: Variant = JSON.parse_string(text)
	error = "the file must be an object" if typeof(raw) != TYPE_DICTIONARY else _read(raw)
	if error != "":
		print("[meltdown view] teammates are not drawn at the base: %s" % error)


## The colour of the pilot with `number`, from 1; past the last it starts again.
func colour(number: int) -> Color:
	return colours[posmod(number - 1, colours.size())]


func _read(data: Dictionary) -> String:
	if typeof(data.get("colours")) != TYPE_ARRAY or (data["colours"] as Array).size() < 4:
		return "\"colours\" must have a colour for each of 4 pilots"
	for value: Variant in data["colours"]:
		if not HubRoomValues.is_vector(value, 3, 0.0, 1.0):
			return "\"colours\" must be [red, green, blue], each 0..1"
		colours.append(HubRoomValues.color(value))
	for key: String in ["paints", "times", "frame"]:
		if typeof(data.get(key)) != TYPE_DICTIONARY:
			return "\"%s\" must be an object" % key
	for key: String in PAINTS:
		if not HubRoomValues.is_vector(data["paints"].get(key), 3, 0.0, 1.0):
			return "paints.%s must be [red, green, blue], each 0..1" % key
		paints.append(HubRoomValues.color(data["paints"][key]))
	if not HubRoomValues.is_number(data.get("suit_dark_share"), 0.0, 1.0):
		return "\"suit_dark_share\" must be 0..1"
	suit_dark_share = float(data["suit_dark_share"])
	if not HubRoomValues.is_number(data.get("visor_glow"), 0.0, 4.0):
		return "\"visor_glow\" must be 0..4"
	visor_glow = float(data["visor_glow"])
	var fault: String = _numbers(data["times"], "times", TIMES, times)
	if fault == "":
		fault = _numbers(data["frame"], "frame", LENGTHS, lengths)
	if fault != "":
		return fault
	if times["near_full_m"] <= times["near_gone_m"]:
		return "times.near_full_m must be over near_gone_m"
	for key: String in POINTS:
		if not HubRoomValues.is_vector(data["frame"].get(key), 3, -1.0, 1.0):
			return "frame.%s must be [x, y, z]" % key
		points[key] = HubRoomValues.vector3(data["frame"][key])
	fault = _read_pieces(data.get("pieces"))
	return fault if fault != "" else _read_numbers(data.get("numbers"))


static func _numbers(data: Dictionary, group: String, ranges: Dictionary[String, Array], into: Dictionary[String, float]) -> String:
	for key: String in ranges:
		if not HubRoomValues.is_number(data.get(key), ranges[key][0], ranges[key][1]):
			return "%s.%s must be %s..%s" % [group, key, ranges[key][0], ranges[key][1]]
		into[key] = float(data[key])
	return ""


func _read_pieces(raw: Variant) -> String:
	if typeof(raw) != TYPE_ARRAY or (raw as Array).is_empty():
		return "\"pieces\" must be a list"
	for i: int in (raw as Array).size():
		var piece: Variant = raw[i]
		if typeof(piece) != TYPE_DICTIONARY or not BONES.has(piece.get("bone")) or not SHAPES.has(piece.get("shape")) \
				or not (SUIT_PAINTS + PAINTS).has(piece.get("paint")):
			return "pieces[%d] must have a known bone, shape and paint" % i
		if not HubRoomValues.is_vector(piece.get("size_m"), 3, 0.005, 2.0) or not HubRoomValues.is_vector(piece.get("centre_m"), 3, -1.5, 1.5):
			return "pieces[%d] must have a size_m and a centre_m" % i
		pieces.append({"bone": piece["bone"], "shape": piece["shape"], "paint": (SUIT_PAINTS + PAINTS).find(piece["paint"]),
			"size": HubRoomValues.vector3(piece["size_m"]), "centre": HubRoomValues.vector3(piece["centre_m"]),
			"both": bool(piece.get("both", false))})
	return ""


func _read_numbers(raw: Variant) -> String:
	if typeof(raw) != TYPE_ARRAY:
		return "\"numbers\" must be a list"
	for i: int in (raw as Array).size():
		var number: Variant = raw[i]
		if typeof(number) != TYPE_DICTIONARY or not number.get("side") in ["front", "back"] \
				or not HubRoomValues.is_vector(number.get("centre_m"), 3, -1.0, 1.0) \
				or not HubRoomValues.is_vector(number.get("size_m"), 2, 0.01, 1.0) \
				or not HubRoomValues.is_number(number.get("thick_m"), 0.002, 0.2):
			return "numbers[%d] must have side, centre_m, size_m and thick_m" % i
		numbers.append({"back": number["side"] == "back", "centre": HubRoomValues.vector3(number["centre_m"]),
			"size": Vector2(float(number["size_m"][0]), float(number["size_m"][1])), "thick": float(number["thick_m"])})
	return ""
