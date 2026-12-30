class_name ShaftPanel
extends Node3D

## The shaft panel between a run's levels (#990, RUN-1, CMF-8): a title, the
## offered shafts, the highlighted one marked and coloured, and the prompt.
## Hung under the rig origin at the head point like `EscapeScreen`, so the
## head turns while the panel stays put, and drawn over the fade quad the same
## way.
##
## When the model gives shafts a look (#1320, RUN-2, GFX-2), the shafts stand
## side by side as `ShaftPanelCard`s, each a small object with gauges drawn on
## one scale, and the rows that are not shafts ("Suspend run") sit apart below
## them, `suspend_gap_m` under the key line. With no looks it shows today's text
## rows, one under the other.
##
## Right under the cards a one-line key says what the finds are for (#2566,
## `lines.key_text`): "Rare finds craft the higher upgrades."
##
## It only shows the `ShaftPanelModel` it is handed and never reads the run or
## the session. Nothing moves but the pointed card's object, slowly and within
## its plate, on the presets the shapes file says (`play`, #2656, CMF-3, CMF-8).
## Words, colours, sizes
## and placement come from `ShaftPanelLook` and `ShaftPanelShapes` (ARC-4).
##
## Under the prompt a `ShaftPanelProgress` shows which level comes next, of
## how many, and how deep (#2371): the model's `place`. Its `position_m` is
## its place with the prompt on the title's line; it moves down with the
## prompt, so a "Suspend run" row never runs into it, and it stays clear of the
## dig scene's own marks and readout above the title.
##
## In a co-op team `ShaftPanelVotes` shows on each card who voted for it, and the
## seconds left beside the title (#3155); a `ShaftPanelPicks` strip on top of a
## card says that it is this pilot's vote, or how it was taken (#2921): the
## model's `note`. A text row carries both after its label. A joiner reads the model's
## `aside` where the host's row stands (#3210).

const NODE_NAME: String = "ShaftPanel"
## Gap between the cards' plates and the key line under them, metres.
const KEY_GAP_M: float = 0.03
## How much of a row the model's `aside` takes: it has no detail line under it.
const ASIDE_ROWS: float = 0.6

var _look: Dictionary
var _shapes: ShaftPanelShapes
var _title: Label3D
var _prompt: Label3D
var _key: Label3D
## Null until a model has an `aside`, so that other panels draw what they did.
var _aside: Label3D = null
var _labels: Array[Label3D] = []
var _details: Array[Label3D] = []
var _cards: Array[ShaftPanelCard] = []
## Null for a look without a `progress` block.
var _progress: ShaftPanelProgress = null
## Null without the shapes file, whose cards it stands on.
var _picks: ShaftPanelPicks = null
var _votes: ShaftPanelVotes = null
## Where each shown entry can be pointed at, by kind, in the panel's space.
var _points: Dictionary[String, Vector3] = {}


func _init(look: Dictionary = ShaftPanelLook.FALLBACK, shapes: ShaftPanelShapes = null) -> void:
	name = NODE_NAME
	_look = look
	_shapes = shapes if shapes != null and shapes.error == "" else null
	_title = _label("Title", look["title_text"], look["title_position_m"], look["title_font_size"],
		look["title_color"])
	_prompt = _label("Prompt", "", look["title_position_m"], look["detail_font_size"], look["title_color"])
	_key = _label("Key", look["lines"]["key_text"], look["title_position_m"], look["detail_font_size"],
		look["text_color"])
	_key.visible = false
	if look.get("progress") is Dictionary and not (look["progress"] as Dictionary).has("error"):
		_progress = ShaftPanelProgress.new(look["progress"])
		add_child(_progress)
	if _shapes != null:
		_picks = ShaftPanelPicks.new(look["picks"], _shapes.plate_size_m.x, look["pixel_size"])
		add_child(_picks)
	_votes = ShaftPanelVotes.new(look["picks"], look["pixel_size"])
	add_child(_votes)
	visible = false


## Shows `model`, or hides the panel for null; `xr_running` picks the prompt.
func show_model(model: ShaftPanelModel, xr_running: bool) -> void:
	visible = model != null
	if model == null:
		for card: ShaftPanelCard in _cards:
			card.rest()
		return
	_points.clear()
	var as_cards: bool = _shapes != null and model.shown_as_things() > 0
	var first_row: int = model.shaft_count if as_cards else 0
	var below: float = _show_cards(model) if as_cards else 0.0
	if _picks != null:
		_picks.show_note(model.note if as_cards else "", _card_top(model.noted))
	var tops: Array[Vector3] = []
	for card: int in first_row:
		tops.append(_card_top(card))
	_votes.show_votes(model, tops)
	_key.visible = as_cards
	for card: int in range(first_row, _cards.size()):
		_cards[card].visible = false
	var step: Vector3 = Vector3(0.0, -float(_look["entry_step_m"]), 0.0)
	var row_top: Vector3 = _look["title_position_m"] + Vector3(0.0, -below, 0.0)
	while _labels.size() < model.kinds.size():
		var index: int = _labels.size()
		_labels.append(_label("Shaft%d" % index, "", Vector3.ZERO, _look["label_font_size"], _look["text_color"]))
		_details.append(_label("Detail%d" % index, "", Vector3.ZERO, _look["detail_font_size"], _look["text_color"]))
	for i: int in _labels.size():
		var shown: bool = i >= first_row and i < model.kinds.size()
		_labels[i].visible = shown
		_details[i].visible = shown
		if not shown:
			continue
		var lit: bool = i == model.highlight
		var color: Color = _look["highlight_color"] if lit else _look["text_color"]
		var row: int = i - first_row
		var after: String = ShaftPanelVotes.row_words(_look["picks"], model, i)
		_put_line(_labels[i], (_look["mark_text"] if lit else "") + model.labels[i] + after, row_top + step * (row + 1), color)
		_put_line(_details[i], model.details[i], row_top + step * (row + 1.45), color)
		_points[model.kinds[i]] = _labels[i].position
	# The rig it hangs under holds the hand mode: A, or X left-handed (#1573).
	var prompt: String = ConfirmPrompt.fill_for_rig(_look["prompt_xr"], get_parent()) if xr_running \
		else _look["prompt_flat"]
	if model.settled:
		prompt = ""
	var rows: float = model.kinds.size() - first_row
	_show_aside(model.aside, row_top + step * (rows + 1.0))
	if model.aside != "":
		rows += ASIDE_ROWS
	_put_line(_prompt, prompt, row_top + step * (rows + 1.2), _look["title_color"])
	if _progress != null:
		_progress.position = _prompt.position - _look["title_position_m"]
		_progress.show_place(model.place)


## Moves the pointed card's object on by `seconds`, if the shapes file lets
## objects move on comfort preset `preset_number`; the other cards rest.
func play(seconds: float, preset_number: int) -> void:
	if not visible or _shapes == null or not _shapes.moves_on(preset_number):
		return
	for card: ShaftPanelCard in cards():
		card.play(seconds)


## Each shown entry's point to aim at, by kind, in the panel's space.
func entry_points() -> Dictionary[String, Vector3]:
	return _points


## The run's level marks, or null for a look without them.
func progress() -> ShaftPanelProgress:
	return _progress


## What the strip on top of a card says, or "", for tests and checks.
func pick_text() -> String:
	return _picks.text() if _picks != null and visible else ""


## The strip on top of a card, or null without the shapes file, for tests.
func picks() -> ShaftPanelPicks:
	return _picks


## The co-op team's votes and the seconds left, for tests and checks.
func votes() -> ShaftPanelVotes:
	return _votes


## The shown cards, left to right, for tests.
func cards() -> Array[ShaftPanelCard]:
	var shown: Array[ShaftPanelCard] = []
	for card: ShaftPanelCard in _cards:
		if card.visible:
			shown.append(card)
	return shown


## The text of each shown text row, highlighted one marked, for tests.
func shaft_texts() -> PackedStringArray:
	var texts: PackedStringArray = PackedStringArray()
	for label: Label3D in _labels:
		if label.visible:
			texts.append(label.text)
	return texts


func detail_texts() -> PackedStringArray:
	var texts: PackedStringArray = PackedStringArray()
	for label: Label3D in _details:
		if label.visible:
			texts.append(label.text)
	return texts


func prompt_text() -> String:
	return _prompt.text


## The key line under the cards, "" while it is hidden.
func key_text() -> String:
	return _key.text if _key.visible else ""


## The words that stand where a row could, "" while there are none.
func aside_text() -> String:
	return _aside.text if _aside != null and _aside.visible else ""


func _show_aside(text: String, at: Vector3) -> void:
	if _aside == null and text != "":
		_aside = _label("Aside", "", at, _look["label_font_size"], _look["text_color"])
	if _aside != null:
		_aside.visible = text != ""
		_put_line(_aside, text, at, _look["text_color"])


## Lays the shafts out side by side, centred under the title; returns how far
## below the title the rows after them start, so they sit apart.
func _show_cards(model: ShaftPanelModel) -> float:
	var count: int = model.shaft_count
	while _cards.size() < count:
		var card: ShaftPanelCard = ShaftPanelCard.new(_shapes, _look)
		card.name = "Card%d" % _cards.size()
		_cards.append(card)
		add_child(card)
	var entry_step: float = float(_look["entry_step_m"])
	var top: Vector3 = _look["title_position_m"] + Vector3(0.0, -entry_step, 0.0)
	var step: float = _shapes.lengths["card_step_m"]
	for i: int in count:
		_cards[i].visible = true
		_cards[i].position = top + Vector3(step * (i - (count - 1) * 0.5), 0.0, 0.0)
		_cards[i].show_entry(model, i, i == model.highlight)
		_points[model.kinds[i]] = _cards[i].position + Vector3(0.0, -_shapes.lengths["plate_drop_m"], 0.0)
	var plate_bottom: float = entry_step + _shapes.lengths["plate_drop_m"] + _shapes.plate_size_m.y * 0.5
	var key_h: float = _key.font_size * _key.pixel_size
	_key.position = _look["title_position_m"] + Vector3(0.0, -plate_bottom - KEY_GAP_M - key_h * 0.5, 0.0)
	# The text rows step down one `entry_step_m` before their first line.
	return plate_bottom + KEY_GAP_M + key_h + _shapes.lengths["suspend_gap_m"] - entry_step


## The middle of card `index`'s top edge, in the panel's space.
func _card_top(index: int) -> Vector3:
	if index < 0 or index >= _cards.size():
		return Vector3.ZERO
	return _cards[index].position + Vector3(0.0, _shapes.plate_size_m.y * 0.5 - _shapes.lengths["plate_drop_m"], 0.0)


## Label3D rebuilds its glyphs on every text assignment; most frames change nothing.
static func _put_line(label: Label3D, text: String, at: Vector3, color: Color) -> void:
	if label.text != text:
		label.text = text
	label.position = at
	label.modulate = color


func _label(label_name: String, text: String, at: Vector3, font_size: float, color: Color) -> Label3D:
	var label: Label3D = Label3D.new()
	label.name = label_name
	label.text = text
	label.position = at
	label.pixel_size = _look["pixel_size"]
	label.font_size = roundi(font_size)
	label.outline_size = 0
	label.shaded = false
	label.double_sided = false
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.modulate = color
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	label.no_depth_test = true
	label.render_priority = DestroyedScreen.RENDER_PRIORITY
	add_child(label)
	return label
