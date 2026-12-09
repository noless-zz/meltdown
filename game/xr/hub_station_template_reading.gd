class_name HubStationTemplateReading
extends RefCounted

## Whether the station template's card and cues read from the seat (#1359,
## #1647, #1663, CRW-2, CRF-3): its letters against `hub_screen.json`'s
## `min_text_deg` and `min_text_px`, its icons against `min_card_icon_deg`.
## Split from `HubStationTemplate` to keep that file short (#2031);
## `HubStationTemplate.problem` still answers. Presentation only (ARC-3, MP-2).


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
	var box: Rect2 = HubStationTemplate.cue_rect(template)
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
