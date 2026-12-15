class_name LabelWarm
extends RefCounted

## The `Label3D` side of `MaterialWarm` (#2378, PRF-1, PRF-2). A label is not
## a mesh with a material: Godot builds its material from the label's own
## switches. The level's exit sign is one (`ExitMarker`'s EXIT text), and it
## is among the four draws the climb view adds when it turns to look down the
## steep shaft, so a warm-up that left labels out met its pipelines in a
## measured frame.
##
## A label's kind is its class and those switches; its text, colour, size and
## font only fill the glyph texture and uniforms, which compile nothing.
## Presentation only (ARC-3, MP-2).

## The `Label3D` properties that choose its material's shader.
const SWITCHES: Array[String] = ["billboard", "shaded", "double_sided", "transparent", "no_depth_test",
	"fixed_size", "alpha_cut", "alpha_antialiasing_mode", "texture_filter"]
## Text a piece draws when its source had none, so the piece still has a glyph.
const FALLBACK_TEXT: String = "W"
## Characters of the source's text a piece keeps: enough to draw glyphs.
const TEXT_CHARACTERS: int = 3


## The kind of `label`, in the same form as `MaterialWarm.kind_of`.
static func kind_of(label: Label3D) -> String:
	var parts: PackedStringArray = PackedStringArray(["Label3D"])
	for property: String in SWITCHES:
		parts.append("%s=%s" % [property, label.get(property)])
	parts.append("outline=%s" % (label.outline_size > 0))
	return " ".join(parts)


## What a piece needs of `label`: its switches, outline and some of its text.
## Kept as values, so the source can be freed before the pieces are built.
static func settings_of(label: Label3D) -> Dictionary:
	var settings: Dictionary = {}
	for property: String in SWITCHES:
		settings[property] = label.get(property)
	settings["outline_size"] = label.outline_size
	settings["font_size"] = label.font_size
	settings["text"] = label.text.left(TEXT_CHARACTERS) if label.text != "" else FALLBACK_TEXT
	return settings


## A label of the kind `settings` describe, about `piece_m` tall.
static func piece(settings: Dictionary, piece_m: float) -> Label3D:
	var label: Label3D = Label3D.new()
	for property: String in SWITCHES:
		label.set(property, settings[property])
	label.outline_size = int(settings["outline_size"])
	label.font_size = maxi(int(settings["font_size"]), 1)
	label.pixel_size = piece_m / label.font_size
	label.text = str(settings["text"])
	return label
