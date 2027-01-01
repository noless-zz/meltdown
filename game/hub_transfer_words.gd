class_name HubTransferWords
extends RefCounted

## The transfer terminal's words and sizes (#3337, COOP-8, ARC-4), read from
## `data/hub/transfer.json`:
##
##     {"approve_wait_seconds": how long after the other pilot's change an approval waits,
##      "tiles": {"columns", "rows": the kinds one side has room for, and the sizes
##       `HubTransferTiles` lays them out with, metres on the screen's face},
##      "words": {<WORDS>}}
##
## `error` names the field at fault, and every word then reads as its own name.

const WORDS: Array[String] = ["title", "sign_closed", "sign_open", "sign_waits", "sign_news", "no_lobby", "nobody_here",
	"deal_with", "one_moment", "elsewhere", "read", "opening", "components", "miners", "approve", "waiting", "both_approve",
	"close", "no_miners", "component_row", "miner_row", "set_aside", "more", "ten_more", "all", "less", "none", "back",
	"you_give", "they_give", "approved", "not_approved", "you_changed", "they_changed", "nothing_here", "aside_title",
	"empty_list", "just_changed", "too_many_kinds", "too_many_miners", "closing_now", "ended_closed", "ended_went",
	"ended_gone", "ended_leaving", "ended_busy", "ended_apart"]
## Each size's smallest and largest value.
const TILES: Dictionary[String, Vector2] = {"columns": Vector2(1, 6), "rows": Vector2(1, 4), "bottom_m": Vector2(-0.348, 0.0),
	"gap_m": Vector2(0.0, 0.02), "header_height_m": Vector2(0.01, 0.06), "header_font_size": Vector2(12, 48),
	"cell_height_m": Vector2(0.01, 0.08), "icon_m": Vector2(0.01, 0.06), "count_font_size": Vector2(12, 48),
	"rank_height_m": Vector2(0.005, 0.03)}
## The word for each way a list ends before it is agreed; how an agreed one ended is
## `CoopStationDeals`' to say.
const ENDED: Dictionary[int, String] = {CoopLobbyDeal.CLOSED: "ended_closed", CoopLobbyDeal.WENT: "ended_went",
	CoopLobbyDeal.GONE: "ended_gone", CoopLobbyDeal.LEAVING: "ended_leaving", CoopLobbyDeal.BUSY: "ended_busy",
	CoopLobbyDeal.APART: "ended_apart"}
const COLOR: String = "approved_color"
const WAIT_MAX: float = 5.0

var wait_seconds: float = 0.0
var tiles: Dictionary = {}
var approved_color: Color = Color.WHITE
var error: String = ""

var _words: Dictionary = {}


func _init(text: String) -> void:
	error = _read(text)


## The word `key` with `values` put in.
func say(key: String, values: Dictionary = {}) -> String:
	return str(_words.get(key, key)).format(values)


## How a list with the pilot called `name` ended; "" for one that was agreed.
func ended(state: int, name: String) -> String:
	return say(ENDED[state], {"name": name}) if ENDED.has(state) else ""


## How many kinds of goods one side shows, and so may have.
func most_kinds() -> int:
	return int(tiles.get("columns", 1)) * int(tiles.get("rows", 1))


func _read(text: String) -> String:
	var json: JSON = JSON.new()
	if json.parse(text) != OK or typeof(json.data) != TYPE_DICTIONARY:
		return "the file must be an object"
	var data: Dictionary = json.data
	var wait: Variant = data.get("approve_wait_seconds")
	if not _is_number(wait, Vector2(0.0, WAIT_MAX)):
		return "\"approve_wait_seconds\" must be a number from 0 to %s" % WAIT_MAX
	var sizes: Variant = data.get("tiles")
	if typeof(sizes) != TYPE_DICTIONARY:
		return "\"tiles\" must be an object"
	for key: String in TILES:
		if not _is_number(sizes.get(key), TILES[key]):
			return "tiles.%s must be a number from %s to %s" % [key, TILES[key].x, TILES[key].y]
	var color: Variant = sizes.get(COLOR)
	if typeof(color) != TYPE_ARRAY or (color as Array).size() != 3 \
			or not (color as Array).all(func(part: Variant) -> bool: return _is_number(part, Vector2(0.0, 1.0))):
		return "tiles.%s must be [r, g, b] of 0 to 1" % COLOR
	var said: Variant = data.get("words")
	if typeof(said) != TYPE_DICTIONARY:
		return "\"words\" must be an object"
	for key: String in WORDS:
		if typeof(said.get(key)) != TYPE_STRING or str(said[key]) == "":
			return "words.%s is missing" % key
	wait_seconds = float(wait)
	tiles = sizes
	approved_color = Color(float(color[0]), float(color[1]), float(color[2]))
	_words = said
	return ""


static func _is_number(value: Variant, limits: Vector2) -> bool:
	return typeof(value) in [TYPE_FLOAT, TYPE_INT] and float(value) >= limits.x and float(value) <= limits.y
