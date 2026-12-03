class_name HubStationTemplate
extends RefCounted

## One layout for every home base station screen (#1647, playtest #1641,
## CRW-2, CRF-3, ARC-4), from `xr/hub_station_template.json`. The owner asked
## for "consistance on all screen in home base": the list or picture on one
## side of the face, the selected item's card (`HubItemCardView`) always in
## the same place, with every size in this file. The Workbench is the first
## station on it; Fitting and the Parts Locker follow (#1649), then Crew and
## Logbook. Presentation only (ARC-3, MP-2): nothing here reaches the
## simulation, the profile or crafting.
##
## Lengths are metres on the station screen's face (`HubStationScreen.face_size`),
## centred on its middle, +y up:
##
## - `picture_left_m`, `picture_right_m`: the side the list or picture fills;
##   its share of paint (#1556) is measured over this part of the face.
## - `card_left_m`, `card_right_m`, `card_top_m`, `card_bottom_m`: the card's
##   box, which may lie off the face. Since #1709 it sits on an add-on panel
##   under the screen, so the picture has the face's whole width and the card
##   is wide enough that nothing is squeezed (the owner: "the text is very
##   awkwardly on the right, taking one-third of the screen"). Its rows, top first, are what it does, what it needs, what is held,
##   where a short one comes from, and whether it can be made now
##   (`HubItemCardView.ROWS`).
## - `panel_margin_m`: the add-on panel (`HubCardPanel`) is the card's and
##   the cues' boxes together, this much larger on every side; it must keep
##   off the screen box, which the picture fills (`picture_rect`).
## - `card_font_size`: the card's letters, in the screen's `pixel_size`; no
##   card line may be taller than `card_icon_m`, so the icons lead (#1539).
## - `card_icon_m`: a needed component's icon on the card.
## - `row_gap_m`: the room between two of the card's rows; `item_gap_m`
##   between two items on one row.
## - `short_ring`: the ring round a component the pilot is short of, in icon sizes.
## - `source_font_size`, `source_icon_m`: the letters and icon of a line
##   saying where a short component comes from (#1559); `most_sources`: how
##   many such lines one component gets at most, shallowest first.
## - `need_word`, `have_word`: the words that start the needs and have rows,
##   so the two amounts under a component's icon say which is which (#1709);
##   `short_text` is what the have row says of a component the pilot is short
##   of, with `{have}` the amount held and `{more}` how many more are needed.
## - `max_numbers`: how many of the item's numbers the first row gives;
##   `number_join` stands between two of them.
## - `give_up`: the order the card gives up `sources`, `numbers`, `compare` when short of room (#1744).
## - `min_target_deg`: the least angle anything selectable on the picture must
##   subtend from the seat with the station in use, so the aim ray finds it.
## - `min_card_icon_deg`: the least angle a card icon (a need's or a source's)
##   must subtend from the seat.
## - `repeat_delay_s`, `repeat_interval_s`: a held stick steps once on the push,
##   again after the delay, then once per interval (`HubStickRepeat`, #1654).
## - `stick_press`, `stick_release`: how far the analog stick must go to push a
##   direction, and how far back it must come before it counts as let go.
## - `point_smooth_s`: the time constant over which the aim's direction is
##   smoothed for picking a slot or node on the picture (`HubPointHold`,
##   #1710); the drawn ray is not smoothed. `point_margin_deg`: how much nearer
##   the aim another slot or node must be before it takes the selection, or
##   it must stay the nearest for `point_dwell_s`. `point_follow_deg`: a hand
##   move wider than this is deliberate and is followed at once, unsmoothed.
##   `point_wobble_deg`: the hand's wobble round a node that must never change
##   the selection (the tests hold the stations to it); below `point_follow_deg`.
## - `cue_left_m`, `cue_right_m`, `cue_top_m`, `cue_bottom_m`: the one place
##   every station shows its confirm and back cues (#1663): on the add-on
##   panel beside the card's top (#1709), off the picture;
##   `cue_font_size` their letters. `cue_confirm_text` is the confirm cue, with
##   `ConfirmPrompt.TAG` where the hand mode's button goes (A, or X
##   left-handed, #1573); `cue_back_text` the back cue (stick left), on the
##   line under it (`HubStationCues`).
##
## `problem` holds the card's letters to the measured limits of #1359
## (`hub_screen.json`'s `min_text_deg` and `min_text_px`) at the distance the
## station in use stands from the seat.

const DEFAULT_FILE: String = "res://xr/hub_station_template.json"
const RANGES: Dictionary[String, Array] = {
	"picture_left_m": [-0.2, 0.2],
	"picture_right_m": [-0.2, 0.2],
	"card_left_m": [-0.2, 0.2],
	"card_right_m": [-0.2, 0.2],
	"card_top_m": [-0.4, 0.12],
	"card_bottom_m": [-0.4, 0.12],
	"panel_margin_m": [0.0, 0.03],
	"card_font_size": [16.0, 128.0],
	"card_icon_m": [0.01, 0.1],
	"row_gap_m": [0.0, 0.05],
	"item_gap_m": [0.0, 0.05],
	"short_ring": [1.0, 2.0],
	"source_font_size": [16.0, 128.0],
	"source_icon_m": [0.005, 0.1],
	"most_sources": [1.0, 4.0],
	"max_numbers": [0.0, 4.0],
	"min_target_deg": [0.5, 20.0],
	"min_card_icon_deg": [0.5, 20.0],
	"repeat_delay_s": [0.1, 2.0],
	"repeat_interval_s": [0.05, 2.0],
	"stick_press": [0.2, 1.0],
	"stick_release": [0.05, 1.0],
	"point_smooth_s": [0.0, 0.5],
	"point_margin_deg": [0.0, 5.0],
	"point_dwell_s": [0.0, 2.0],
	"point_wobble_deg": [0.0, 5.0],
	"point_follow_deg": [0.5, 20.0],
	"cue_left_m": [-0.2, 0.2],
	"cue_right_m": [-0.2, 0.2],
	"cue_top_m": [-0.4, 0.12],
	"cue_bottom_m": [-0.4, 0.12],
	"cue_font_size": [16.0, 128.0],
}
const WHOLE_KEYS: Array[String] = ["card_font_size", "max_numbers", "cue_font_size", "source_font_size", "most_sources"]
const TEXT_KEYS: Array[String] = ["number_join", "cue_confirm_text", "cue_back_text", "need_word", "have_word",
	"short_text"]
const GIVE_UP: Array[String] = ["sources", "numbers", "compare"]


## The template in `path`, or the built-in one with a warning naming the key.
static func load_file(path: String = DEFAULT_FILE) -> Dictionary:
	var template: Dictionary = parse(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) \
		else {"error": "file not found"}
	if template.has("error"):
		push_warning("The home base stations use their built-in template; %s: %s" % [path, template["error"]])
		return fallback()
	return template


## The template this file ships, should the file be missing or refused.
static func fallback() -> Dictionary:
	return {"picture_left_m": -0.168, "picture_right_m": 0.168, "card_left_m": -0.168, "card_right_m": 0.086,
		"card_top_m": -0.148, "card_bottom_m": -0.348, "panel_margin_m": 0.008, "card_font_size": 32.0, "card_icon_m": 0.024,
		"row_gap_m": 0.004, "item_gap_m": 0.004, "short_ring": 1.35, "source_font_size": 26.0,
		"source_icon_m": 0.018, "most_sources": 2.0, "max_numbers": 2.0, "number_join": "  ", "give_up": GIVE_UP.duplicate(),
		"need_word": "Need", "have_word": "Have", "short_text": "%s, %s more" % [HubCardCosts.HAVE_TAG, HubCardCosts.MORE_TAG],
		"min_target_deg": 2.5, "min_card_icon_deg": 1.8, "repeat_delay_s": 0.45, "repeat_interval_s": 0.2,
		"stick_press": 0.6, "stick_release": 0.45, "point_smooth_s": 0.08, "point_margin_deg": 1.0,
		"point_dwell_s": 0.3, "point_wobble_deg": 1.5, "point_follow_deg": 3.0,
		"cue_left_m": 0.096, "cue_right_m": 0.168,
		"cue_top_m": -0.148, "cue_bottom_m": -0.188, "cue_font_size": 28.0,
		"cue_confirm_text": "%s: select" % ConfirmPrompt.TAG, "cue_back_text": "< back"}


## The template with numbers as floats, or a dictionary holding only
## `"error"`, naming the key.
static func parse(text: String) -> Dictionary:
	var json: JSON = JSON.new()
	if json.parse(text) != OK:
		return {"error": "invalid JSON at line %d: %s" % [json.get_error_line(), json.get_error_message()]}
	if typeof(json.data) != TYPE_DICTIONARY:
		return {"error": "top level must be a JSON object"}
	var data: Dictionary = json.data
	var known: Dictionary = fallback()
	for key: Variant in data:
		if typeof(key) != TYPE_STRING or not known.has(key):
			return {"error": "unknown key \"%s\"" % str(key)}
	for key: String in known:
		if not data.has(key):
			return {"error": "missing key \"%s\"" % key}
	var template: Dictionary = {}
	for key: String in TEXT_KEYS:
		if typeof(data[key]) != TYPE_STRING:
			return {"error": "\"%s\" must be a text" % key}
		template[key] = data[key]
	var order: Array = data["give_up"] if typeof(data["give_up"]) == TYPE_ARRAY else []
	if order.size() != GIVE_UP.size() or not GIVE_UP.all(func(each: String) -> bool: return order.count(each) == 1):
		return {"error": "\"give_up\" must name each of %s once" % [GIVE_UP]}
	template["give_up"] = Array(order, TYPE_STRING, &"", null)
	for key: String in RANGES:
		var value: Variant = data[key]
		if typeof(value) != TYPE_FLOAT and typeof(value) != TYPE_INT:  # A bool must not pass as 0 or 1.
			return {"error": "\"%s\" must be a number" % key}
		var bounds: Array = RANGES[key]
		if float(value) < float(bounds[0]) or float(value) > float(bounds[1]):
			return {"error": "\"%s\" is %s, must be within %s..%s" % [key, value, bounds[0], bounds[1]]}
		if WHOLE_KEYS.has(key) and float(value) != floorf(float(value)):
			return {"error": "\"%s\" must be a whole number" % key}
		template[key] = float(value)
	return _check_places(template)


## The template, or an error naming the key whose place is wrong: the picture
## and the card each a box with room in it, the card off the picture.
static func _check_places(template: Dictionary) -> Dictionary:
	if template["picture_right_m"] <= template["picture_left_m"]:
		return {"error": "\"picture_right_m\" must be right of \"picture_left_m\""}
	if template["card_right_m"] - template["card_left_m"] < template["card_icon_m"] * 2.0:
		return {"error": "\"card_right_m\" leaves the card narrower than two icons"}
	if template["card_top_m"] - template["card_bottom_m"] < template["card_icon_m"] * 2.0:
		return {"error": "\"card_bottom_m\" leaves the card lower than two icons"}
	if card_rect(template).intersects(picture_rect(template)):
		return {"error": "\"card_top_m\" or \"card_left_m\" puts the card over the picture"}
	if panel_rect(template).intersects(picture_rect(template)):
		return {"error": "\"panel_margin_m\" puts the card's panel over the picture"}
	if not str(template["short_text"]).contains(HubCardCosts.MORE_TAG):
		return {"error": "\"short_text\" must say %s, how many more are needed" % HubCardCosts.MORE_TAG}
	if str(template["need_word"]).strip_edges() == "" or str(template["have_word"]).strip_edges() == "":
		return {"error": "\"need_word\" and \"have_word\" must say something"}
	if template["stick_release"] >= template["stick_press"]:
		return {"error": "\"stick_release\" must be below \"stick_press\", or a resting stick steps again"}
	if template["point_wobble_deg"] >= template["point_follow_deg"]:
		return {"error": "\"point_wobble_deg\" must be below \"point_follow_deg\", or a wobble is followed unsmoothed"}
	return _check_cues(template)


## The template, or an error naming the cue key that is wrong: the cues a box
## of their own, off the card and the picture, the confirm cue naming the button.
static func _check_cues(template: Dictionary) -> Dictionary:
	if not str(template["cue_confirm_text"]).contains(ConfirmPrompt.TAG):
		return {"error": "\"cue_confirm_text\" must say %s where the confirm button goes" % ConfirmPrompt.TAG}
	if template["cue_right_m"] <= template["cue_left_m"]:
		return {"error": "\"cue_right_m\" must be right of \"cue_left_m\""}
	if template["cue_top_m"] <= template["cue_bottom_m"]:
		return {"error": "\"cue_bottom_m\" must be below \"cue_top_m\""}
	if cue_rect(template).intersects(card_rect(template)):
		return {"error": "\"cue_left_m\" or \"cue_bottom_m\" puts the cues over the card"}
	if cue_rect(template).intersects(picture_rect(template)):
		return {"error": "\"cue_left_m\" or \"cue_top_m\" puts the cues over the picture"}
	return template


## The card's box on the face.
static func card_rect(template: Dictionary) -> Rect2:
	return Rect2(Vector2(template["card_left_m"], template["card_bottom_m"]),
		Vector2(template["card_right_m"] - template["card_left_m"], template["card_top_m"] - template["card_bottom_m"]))


## The cues' box on the face (#1663).
static func cue_rect(template: Dictionary) -> Rect2:
	return Rect2(Vector2(template["cue_left_m"], template["cue_bottom_m"]),
		Vector2(template["cue_right_m"] - template["cue_left_m"], template["cue_top_m"] - template["cue_bottom_m"]))


## The picture's box: its side of the face across, the whole screen box up
## and down (#1709: the card and the cues keep off it).
static func picture_rect(template: Dictionary) -> Rect2:
	var half: float = HubRoomParts.SCREEN_SIZE_M.y * 0.5
	return Rect2(Vector2(template["picture_left_m"], -half),
		Vector2(template["picture_right_m"] - template["picture_left_m"], half * 2.0))


## The add-on panel's box (#1709): the card and the cues, `panel_margin_m` round.
static func panel_rect(template: Dictionary) -> Rect2:
	return card_rect(template).merge(cue_rect(template)).grow(float(template["panel_margin_m"]))


## Where the picture's middle sits across the face.
static func picture_middle(template: Dictionary) -> float:
	return (float(template["picture_left_m"]) + float(template["picture_right_m"])) * 0.5


## The picture's part of a face of `face` metres: its width and the face's height.
static func picture_size(template: Dictionary, face: Vector2) -> Vector2:
	return Vector2(float(template["picture_right_m"]) - float(template["picture_left_m"]), face.y)


## What is wrong with `template` read on a screen of look `screen`
## (`HubScreenLook`) standing `distance_m` from the seat at `scale` times its
## size, or "": the card's letters under #1359's `min_text_deg` or
## `min_text_px`, or its icons under `min_card_icon_deg`; the cues' letters
## likewise, or their two lines not fitting their box. Names the key.
static func problem(template: Dictionary, screen: Dictionary, distance_m: float, scale: float) -> String:
	var cue: String = _cue_problem(template, screen, distance_m, scale)
	if cue != "":
		return cue
	for key: String in ["card_font_size", "source_font_size"]:
		var letters: String = _font_problem(template, key, screen, distance_m, scale)
		if letters != "":
			return letters
	for key: String in ["card_icon_m", "source_icon_m"]:
		var icon: float = HubScreenMeasure.angle_deg(float(template[key]) * scale, distance_m)
		if icon < float(template["min_card_icon_deg"]):
			return "\"%s\" reads %.2f° from the seat, under \"min_card_icon_deg\" %.2f°" % [
				key, icon, template["min_card_icon_deg"]]
	return ""


## What is wrong with the cues' letters, as `problem`, or "".
static func _cue_problem(template: Dictionary, screen: Dictionary, distance_m: float, scale: float) -> String:
	var size: int = int(template["cue_font_size"])
	var letters: String = _font_problem(template, "cue_font_size", screen, distance_m, scale)
	if letters != "":
		return letters
	var box: Rect2 = cue_rect(template)
	if HubCardWords.line_m(screen, size) * 2.0 > box.size.y + 0.0001:
		return "\"cue_font_size\" %d needs two lines, more than the cue box from \"cue_top_m\" to \"cue_bottom_m\"" % size
	for key: String in ["cue_confirm_text", "cue_back_text"]:
		for hand: String in [AimHand.RIGHT, AimHand.LEFT]:
			var words: String = ConfirmPrompt.fill(str(template[key]), hand)
			if HubCardWords.width(words, screen, size) > box.size.x:
				return "\"%s\" \"%s\" is wider than the cue box at \"cue_font_size\" %d" % [key, words, size]
	return ""


## The letters of font key `key` under #1359's `min_text_deg` or
## `min_text_px` from the seat, named; or "".
static func _font_problem(template: Dictionary, key: String, screen: Dictionary, distance_m: float, scale: float) -> String:
	var size: int = int(template[key])
	var cap: float = HubScreenMeasure.cap_height_m(size, screen["pixel_size"], screen["cap_height_ratio"], scale)
	var deg: float = HubScreenMeasure.angle_deg(cap, distance_m)
	var px: float = HubScreenMeasure.pixels(cap, distance_m, screen["vertical_fov_deg"], screen["eye_height_px"])
	if deg < float(screen["min_text_deg"]) or px < float(screen["min_text_px"]):
		return "\"%s\" %d reads %.2f° and %.1f px from the seat; #1359 asks %.2f° and %d px" % [
			key, size, deg, px, screen["min_text_deg"], int(screen["min_text_px"])]
	return ""
