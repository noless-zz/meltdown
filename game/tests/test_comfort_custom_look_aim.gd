extends RefCounted

## Custom comfort mode and look-aim (CMF-1, CMB-8, ARC-3, decision record 0010,
## #1608). The owner answered 0010's open question "no" on 30 Nov: a custom
## comfort file may not switch look-aim on, so on a preset 3 or 4 base it stays
## the crafted module's. These tests fail if `ComfortCustom.NOT_SETTABLE` loses
## look-aim.

const MODULE_IDS: Array[String] = [ShipLoadout.LOOK_AIM_MODULE]


static func _parse(data: Dictionary) -> ComfortCustom:
	return ComfortCustom.parse(JSON.stringify(data))


func test_look_aim_is_not_settable() -> String:
	if not ComfortCustom.NOT_SETTABLE.has("look_aim"):
		return "NOT_SETTABLE lost look_aim; the owner's answer on #1608 was no"
	if ComfortCustom.settable_fields().has("look_aim"):
		return "settable_fields offers look_aim to a custom file"
	return ""


func test_a_file_switching_look_aim_on_is_refused_with_the_field_named() -> String:
	for number: int in [1, 2, 3, 4]:
		var result: ComfortCustom = _parse({"base": number, "hit_shake": 0.1, "look_aim": true})
		if result.error.find("look_aim") < 0:
			return "base %d: look_aim = true was not refused by name (error \"%s\")" % [number, result.error]
		if result.rejected_field() != "look_aim":
			return "base %d: the status panel would name \"%s\", not look_aim" % [number, result.rejected_field()]
		if result.preset != ComfortPresetFiles.load_number(number):
			return "base %d: a refused file did not fall back to the base preset unchanged" % number
		if result.base != 0:
			return "base %d: a refused file was still saved as an accepted custom base" % number
	return ""


func test_custom_on_presets_three_and_four_keeps_look_aim_off_without_the_module() -> String:
	for number: int in [3, 4]:
		var result: ComfortCustom = _parse({"base": number, "swivel_enabled": true})
		if not result.error.is_empty():
			return "base %d: a plain custom file was rejected: %s" % [number, result.error]
		if result.preset.look_aim:
			return "base %d: custom mode switched look-aim on" % number
		var head: LookAimHead = LookAimHead.new()
		head.set_preset(result.preset)
		if head.enabled:
			return "base %d: custom mode aims with the head without the module" % number
		head.set_module(MODULE_IDS)
		if not head.enabled:
			return "base %d: the fitted module no longer turns look-aim on in custom mode" % number
	return ""
