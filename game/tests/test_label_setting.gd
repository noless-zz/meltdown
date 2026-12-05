extends RefCounted

## The controller labels setting (#1852, PLT-5, CMF-4, ARC-3): Auto, Always
## shown and Hidden against the fade, the first-launch rule, the quick switch
## in every mode, the saved choice, the hint under the left controller and the
## menu row.

const RIG_SCENE: String = "res://xr/xr_rig.tscn"
const SCRATCH: String = "user://test_label_setting.json"
const FRAME_S: float = 1.0 / 72.0
## Hands low and to the sides, about 45 degrees off the view axis.
const AWAY: Dictionary = {"left": Vector3(-0.3, -0.3, -0.4), "right": Vector3(0.3, -0.3, -0.4)}
const NEAR: Dictionary = {"left": Vector3(-0.05, 0.0, -0.4), "right": Vector3(0.05, 0.0, -0.4)}


static func _rig() -> Node:
	var rig: Node = (load(RIG_SCENE) as PackedScene).instantiate()
	rig.call("build")
	return rig


## Flies `seconds` of frames with the hands at `hands`.
static func _fly(rig: Node, seconds: float, hands: Dictionary) -> void:
	for i: int in roundi(seconds / FRAME_S):
		rig.call("fade_labels", FRAME_S, Transform3D.IDENTITY, hands)


## "<hand>: drawn/alpha" for both hands, as the labels show now.
static func _seen(rig: Node) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for hand: String in ["left", "right"]:
		var model: ControllerModel = rig.call("model_for", hand) as ControllerModel
		parts.append("%s %s %.2f" % [hand, model.labels_visible(), model.label_alpha()])
	return ", ".join(parts)


static func _shown(rig: Node) -> bool:
	return AcceptanceLabelsShown.hidden_problem(rig) == ""


static func _hidden(rig: Node) -> bool:
	for hand: String in ["left", "right"]:
		var model: ControllerModel = rig.call("model_for", hand) as ControllerModel
		if model.labels_visible() and model.label_alpha() > 0.0:
			return false
	return true


func test_each_setting_against_the_fade() -> String:
	var cases: Array = [
		# mode, hands, seconds, labels shown afterwards
		[LabelSetting.AUTO, NEAR, 6.0, true],
		[LabelSetting.AUTO, AWAY, 6.0, false],
		[LabelSetting.SHOWN, NEAR, 6.0, true],
		[LabelSetting.SHOWN, AWAY, 6.0, true],
		[LabelSetting.HIDDEN, NEAR, 6.0, false],
		[LabelSetting.HIDDEN, AWAY, 6.0, false],
	]
	for each: Array in cases:
		var rig: Node = _rig()
		rig.call("choose_labels", each[0])
		_fly(rig, each[2], each[1])
		var shown: bool = _shown(rig)
		var hidden: bool = _hidden(rig)
		var seen: String = _seen(rig)
		rig.free()
		if shown != bool(each[3]) or hidden == bool(each[3]):
			return "%s with the hands %s: %s" % [each[0], "away" if each[1] == AWAY else "near", seen]
	return ""


func test_auto_picks_up_the_fade_where_the_hand_is() -> String:
	var rig: Node = _rig()
	rig.call("choose_labels", LabelSetting.SHOWN)
	_fly(rig, 6.0, AWAY)
	rig.call("choose_labels", LabelSetting.AUTO)
	var hidden_at_once: bool = _hidden(rig)
	var seen: String = _seen(rig)
	rig.free()
	if not hidden_at_once:
		return "Auto after 6 s away under Always shown should hide them at once: %s" % seen
	return ""


func test_a_new_profile_starts_always_shown_until_its_flight_test() -> String:
	var first: Array[bool] = [true]
	var visibility: LabelVisibility = LabelVisibility.new()
	visibility.use_saved(LabelSetting.new(), func() -> bool: return first[0])
	if visibility.mode() != LabelSetting.SHOWN:
		return "a first launch shows %s" % visibility.mode()
	first[0] = false
	if visibility.mode() != LabelSetting.AUTO:
		return "after the flight test the labels are %s" % visibility.mode()
	first[0] = true
	visibility.choose(LabelSetting.HIDDEN)
	if visibility.mode() != LabelSetting.HIDDEN:
		return "a choice made during the first launch gave way to %s" % visibility.mode()
	if LabelSetting.effective("", false) != LabelSetting.AUTO or LabelSetting.effective("", true) != LabelSetting.SHOWN \
			or LabelSetting.effective("bogus", true) != LabelSetting.SHOWN:
		return "the rule without a choice is wrong"
	return ""


func test_a_rig_without_the_saved_setting_is_auto() -> String:
	var rig: Node = _rig()
	var mode: String = (rig.get("labels") as LabelVisibility).mode()
	rig.free()
	return "" if mode == LabelSetting.AUTO else "a bare rig is %s" % mode


func test_the_quick_switch_works_in_every_setting() -> String:
	for mode: String in LabelSetting.MODES:
		for hands: Dictionary in [NEAR, AWAY]:
			var rig: Node = _rig()
			rig.call("choose_labels", mode)
			_fly(rig, 6.0, hands)
			var before: bool = _shown(rig)
			rig.call("toggle_labels")
			var after: bool = _shown(rig)
			var after_hidden: bool = _hidden(rig)
			rig.call("toggle_labels")
			var back: bool = _shown(rig)
			var seen: String = _seen(rig)
			rig.free()
			if after == before or after_hidden == after or back != (not after):
				return "%s, hands %s: shown %s, after a hold %s, after a second %s (%s)" % [
					mode, "away" if hands == AWAY else "near", before, after, back, seen]
	return ""


func test_the_choice_is_saved_and_read_back() -> String:
	if FileAccess.file_exists(SCRATCH):
		DirAccess.remove_absolute(SCRATCH)
	var problem: String = ""
	if LabelSetting.from_launch(SCRATCH).chosen() != "":
		problem = "no file should mean no choice"
	var setting: LabelSetting = LabelSetting.new(SCRATCH)
	if problem == "" and (not setting.choose(LabelSetting.HIDDEN) or LabelSetting.from_launch(SCRATCH).chosen() != LabelSetting.HIDDEN):
		problem = "Hidden was not read back"
	if problem == "" and (setting.choose("sometimes") or setting.warnings.size() != 1 or setting.chosen() != LabelSetting.HIDDEN):
		problem = "an unknown mode should be refused with one warning"
	if problem == "":
		var file: FileAccess = FileAccess.open(SCRATCH, FileAccess.WRITE)
		file.store_string("{\"mode\": \"shown\", \"speed\": 2}")
		file.close()
		var odd: LabelSetting = LabelSetting.from_launch(SCRATCH)
		if odd.chosen() != "" or odd.warnings.size() != 1:
			problem = "a file with another key should be no choice with one warning: %s" % odd.chosen()
	DirAccess.remove_absolute(SCRATCH)
	return problem


func test_the_hint_shows_only_while_the_labels_are_hidden() -> String:
	var rig: Node = _rig()
	var hint: LabelHint = rig.call("label_hint") as LabelHint
	var problem: String = ""
	if hint == null or hint.get_parent() != rig.get_node("LeftHand"):
		problem = "no hint under the left hand"
	elif hint.visible:
		problem = "the hint shows beside shown labels"
	if problem == "":
		_fly(rig, 6.0, AWAY)
		if not hint.visible or not is_equal_approx(hint.modulate.a, 1.0):
			problem = "faded labels show no hint"
	if problem == "":
		rig.call("choose_labels", LabelSetting.HIDDEN)
		_fly(rig, 1.0, NEAR)
		if not hint.visible:
			problem = "Hidden labels show no hint"
	if problem == "":
		rig.call("choose_labels", LabelSetting.AUTO)
		for i: int in 40:
			rig.call("fade_labels", FRAME_S, Transform3D.IDENTITY, NEAR)
			var left: ControllerModel = rig.call("model_for", "left") as ControllerModel
			if left.label_alpha() + hint.modulate.a > 1.0 + 1e-4:
				problem = "hint %.2f and labels %.2f both drawn" % [hint.modulate.a, left.label_alpha()]
				break
	if problem == "" and hint.visible:
		problem = "labels back near the centre left the hint"
	rig.free()
	return problem


func test_the_hint_hangs_clear_of_the_controller_and_the_labels() -> String:
	var layout: Dictionary = ControlLabelLayout.load_file()
	var centre: Vector3 = layout["controller_centre_m"]
	var radius: float = float(layout["controller_radius_m"])
	if LabelHint.OFFSET.distance_to(centre) <= radius:
		return "the hint is inside the controller's sphere"
	var rig: Node = _rig()
	var left: ControllerModel = rig.call("model_for", "left") as ControllerModel
	var pixel: float = LabelHint.PIXEL_SIZE
	var hint_size: Vector2 = ControlLabelSet.text_size(LabelHint.TEXT, pixel)
	var problem: String = ""
	for child: Node in left.label_set().get_children():
		var label: Label3D = child as Label3D
		if label == null:
			continue
		var size: Vector2 = ControlLabelSet.text_size(label.text, label.pixel_size)
		var bottom: float = (left.transform * label.position).y - size.y * 0.5
		if bottom < LabelHint.OFFSET.y + hint_size.y * 0.5:
			problem = "the %s label reaches down to the hint" % label.name
	rig.free()
	return problem


func test_the_menu_row_shows_and_sets_the_rigs_labels() -> String:
	var rig: Node = _rig()
	(rig.get("labels") as LabelVisibility).use_saved(LabelSetting.new(), func() -> bool: return true)
	var entry: DevMenuLabels = DevMenuLabels.new()
	entry.rig = rig
	var model: DevMenuModel = DevMenuModel.new(DevMenuSpec.load_file(), [] as Array[String])
	entry.show_on(model)
	var problem: String = ""
	if model.values.labels.current() != LabelSetting.SHOWN:
		problem = "a first launch's row shows %s" % model.values.labels.current()
	model.values.labels.step(1)
	var confirmed: String = model.values.labels.confirmed()
	if problem == "" and (confirmed != LabelSetting.PREFIX + LabelSetting.HIDDEN or not entry.takes(confirmed)):
		problem = "stepping right from Always shown confirms %s" % confirmed
	entry.choose(confirmed)
	if problem == "" and not _hidden(rig):
		problem = "choosing Hidden left %s" % _seen(rig)
	if problem == "" and model.value_text(DevMenuSpec.KIND_LABELS) != model.spec.labels_hidden_text:
		problem = "the row reads %s" % model.value_text(DevMenuSpec.KIND_LABELS)
	rig.free()
	return problem


func test_a_label_check_holds_them_shown_and_puts_the_setting_back() -> String:
	var rig: Node = _rig()
	rig.call("choose_labels", LabelSetting.HIDDEN)
	var problem: String = ""
	if not AcceptanceLabelsShown.hidden_problem(rig).begins_with("labels hidden"):
		problem = "hidden labels are not reported as \"labels hidden\""
	var held: AcceptanceLabelsShown = AcceptanceLabelsShown.hold(rig)
	if problem == "" and (held == null or not _shown(rig)):
		problem = "holding did not show them: %s" % _seen(rig)
	if held != null:
		held.release()
	if problem == "" and (not _hidden(rig) or (rig.get("labels") as LabelVisibility).step_mode != ""):
		problem = "release did not put Hidden back: %s" % _seen(rig)
	rig.free()
	return problem


func test_the_label_setting_files_stay_view_only() -> String:
	for path: String in ["res://xr/label_setting.gd", "res://xr/label_visibility.gd", "res://xr/label_hint.gd",
			"res://dev_menu_labels.gd", "res://acceptance/acceptance_labels_shown.gd"]:
		var source: String = FileAccess.get_file_as_string(path)
		for word: String in ["ShipState", "ShipInput", "session", "MatchState"]:
			if source.contains(word):
				return "%s mentions %s" % [path, word]
		if source.split("\n").size() - 1 >= 300:
			return "%s is over the size guide" % path
	return ""
