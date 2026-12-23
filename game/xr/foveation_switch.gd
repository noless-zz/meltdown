class_name FoveationSwitch
extends RefCounted

## Launch switches for foveated rendering (#738, part 2 of #734; PRF-1, PRF-2,
## GFX-1, DEV-6). Foveation is off since #731 because level 3 with dynamic
## foveation collapsed the picture on the Quest 3; finding the failing setting
## takes one device run per setting, and these switches avoid a build for each.
##
## `--foveation=<0..3>` and `--foveation-dynamic=on|off` on the command line,
## or the intent extras `meltdown_foveation` and `meltdown_foveation_dynamic` on
## the headset, read the way `LevelSwitch` reads `--level`: an argument wins
## over the extra, and the last argument given counts. Without them the project
## settings stay as they are. A bad value is ignored with a warning naming it.
##
## A level is only drawn when the headset viewport's VRS mode is `VRS_XR`
## (#2758): without it the engine draws a plain picture, while the headset is
## told that the density map was used. So the mode goes with the level on every
## path, set before it, and a step between Off and a level has the eye pictures
## made anew (`FoveationSwapchain`). Off writes neither. A level whose mode
## cannot be set (no viewport, or the mode did not take) is refused (#2792):
## the level in use is then 0 and the log line says why in `refused`.
##
## `--foveation-subsampled=on|off` (`meltdown_foveation_subsampled`) is for a
## later test: subsampled images are off in the project since #2758.
##
## The chosen values go to the OpenXR interface once, when the session begins,
## through any object with `foveation_level` and `foveation_dynamic`, so tests
## need no headset. One `MELTDOWN_FOVEATION` line is printed then, and another
## whenever the level read back differs from the last one printed (checked at
## most once a second), so a device log shows what was in use when a fault
## appears. View side only: nothing here touches simulation state (ARC-3).
##
## The dev menu's Foveation entry (#871) steps through `MENU_STEPS` and hands
## the chosen one to `choose`, which applies it through the same path as the
## start-up switches and prints a line with source `menu`. The choice is never
## saved: a setting that collapses the picture must not outlive the launch.
## `FoveationKeep` (#1523) puts an unconfirmed choice back through the same
## `choose`, with source `revert`.

const LEVEL_ARG_PREFIX: String = "--foveation="
const DYNAMIC_ARG_PREFIX: String = "--foveation-dynamic="
const SUBSAMPLED_ARG_PREFIX: String = "--foveation-subsampled="
const LEVEL_INTENT_EXTRA: String = "meltdown_foveation"
const DYNAMIC_INTENT_EXTRA: String = "meltdown_foveation_dynamic"
const SUBSAMPLED_INTENT_EXTRA: String = "meltdown_foveation_subsampled"
const LOG_PREFIX: String = "MELTDOWN_FOVEATION "
const MAX_LEVEL: int = 3
## Seconds between two read-backs of the level in use.
const CHECK_PERIOD_S: float = 1.0
const SOURCE_DEFAULT: String = "default"
const SOURCE_SWITCH: String = "switch"
const SOURCE_MENU: String = "menu"
const SOURCE_REVERT: String = "revert"
## The settings the dev menu steps through, in order: x is the level, y is 1
## for dynamic. Off is level 0, which has no dynamic form on the menu.
const MENU_STEPS: Array[Vector2i] = [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0),
	Vector2i(3, 0), Vector2i(1, 1), Vector2i(2, 1), Vector2i(3, 1)]
## How the log line names the viewport's VRS mode.
const VRS_NAMES: Dictionary = {Viewport.VRS_DISABLED: "off", Viewport.VRS_TEXTURE: "texture", Viewport.VRS_XR: "xr"}
const NOT_LOGGED: int = -1

## The level asked for, valid only when `has_level`.
var level: int = 0
var has_level: bool = false
## Whether dynamic foveation was asked for, valid only when `has_dynamic`.
var dynamic: bool = false
var has_dynamic: bool = false
## Whether subsampled images were asked for, valid only when `has_subsampled`.
var subsampled: bool = false
var has_subsampled: bool = false
## Every warning and log line printed, so tests can read them.
var warnings: PackedStringArray = PackedStringArray()
var lines: PackedStringArray = PackedStringArray()
## Why the last level asked for was refused, naming it, or "" (#2792).
var refused: String = ""

## The OpenXR interface, or a test's stand-in; null until the session begins.
var _runtime: Object = null
## The viewport drawn to the headset, or a test's stand-in with `vrs_mode`.
var _viewport: Object = null
## Has the eye pictures made anew when foveation goes on or off mid-session.
var swapchain: FoveationSwapchain = FoveationSwapchain.new()
var _logged_level: int = NOT_LOGGED
var _menu_chosen: bool = false
var _choice_source: String = SOURCE_MENU
var _since_check_s: float = 0.0


## The switches this launch was given: user arguments and, on Android, the intent extras.
static func from_launch() -> FoveationSwitch:
	return parse(OS.get_cmdline_user_args(), intent_value(LEVEL_INTENT_EXTRA),
		intent_value(DYNAMIC_INTENT_EXTRA), intent_value(SUBSAMPLED_INTENT_EXTRA))


## The switches in `user_args`, falling back to the intent extras' values.
static func parse(user_args: PackedStringArray, level_intent: String,
		dynamic_intent: String, subsampled_intent: String = "") -> FoveationSwitch:
	var chosen: FoveationSwitch = FoveationSwitch.new()
	var level_text: String = _requested(user_args, LEVEL_ARG_PREFIX, level_intent)
	if level_text != "":
		var asked: int = level_from(level_text)
		if asked < 0:
			chosen._warn("foveation level \"%s\" is not 0 to %d" % [level_text, MAX_LEVEL])
		else:
			chosen.level = asked
			chosen.has_level = true
	var dynamic_text: String = _requested(user_args, DYNAMIC_ARG_PREFIX, dynamic_intent)
	chosen.has_dynamic = chosen._is_on_or_off("dynamic", dynamic_text)
	chosen.dynamic = chosen.has_dynamic and dynamic_text == "on"
	var subsampled_text: String = _requested(user_args, SUBSAMPLED_ARG_PREFIX, subsampled_intent)
	chosen.has_subsampled = chosen._is_on_or_off("subsampled", subsampled_text)
	chosen.subsampled = chosen.has_subsampled and subsampled_text == "on"
	return chosen


## `text` as a level, or -1 unless it is a single digit from 0 to `MAX_LEVEL`.
static func level_from(text: String) -> int:
	if text.length() != 1 or not "0123456789".contains(text):
		return -1
	var value: int = text.to_int()
	return value if value <= MAX_LEVEL else -1


## The intent extra `extra_name` of the intent that started the game, or ""
## off Android or when it is absent. The same reading as
## `InstallerProbe.intent_extra`, repeated because `xr/` may not depend on `meta/`.
static func intent_value(extra_name: String) -> String:
	if OS.get_name() != "Android" or not Engine.has_singleton("AndroidRuntime"):
		return ""
	var activity: Object = Engine.get_singleton("AndroidRuntime").call("getActivity")
	var intent: Object = activity.call("getIntent") if activity != null else null
	var value: Variant = intent.call("getStringExtra", extra_name) if intent != null else null
	return value if value is String else ""


## Whether any switch was given and accepted.
func is_switched() -> bool:
	return has_level or has_dynamic or has_subsampled


## Called when the XR session begins, before the first frame is drawn: applies
## the chosen values to `runtime` and prints the start line. `viewport` is the
## one drawn to the headset. The eye pictures are made with the first frame, so
## they follow what is set here.
func begin(runtime: Object, viewport: Object = null) -> void:
	_runtime = runtime
	_viewport = viewport
	if has_subsampled:
		runtime.set("foveation_with_subsampled_images", subsampled)
	_apply_level(level if has_level else int(runtime.get("foveation_level")), has_level)
	if has_dynamic and refused == "":
		runtime.set("foveation_dynamic", dynamic)
	_since_check_s = 0.0
	_log_in_use()


## The XR session ends: the viewport is drawn without a density map again, and
## a picture size still changed for `swapchain` is put back.
func end() -> void:
	swapchain.finish()
	_set_vrs(0)


## The dev menu's choice (#871): applies `p_level` and `p_dynamic` to the
## interface at once and prints a line with `source` (`menu`, or `revert`
## from `FoveationKeep`). Without an interface (the flat build, tests) it only
## remembers them; nothing is saved. A refused level leaves foveation at Off.
func choose(p_level: int, p_dynamic: bool, source: String = SOURCE_MENU) -> void:
	level = clampi(p_level, 0, MAX_LEVEL)
	has_level = true
	dynamic = p_dynamic
	has_dynamic = true
	_menu_chosen = true
	_choice_source = source
	if _runtime == null:
		return
	var was_on: bool = int(_runtime.get("foveation_level")) > 0
	_apply_level(level, true)
	if refused == "":
		_runtime.set("foveation_dynamic", dynamic)
	if was_on != (int(_runtime.get("foveation_level")) > 0):
		swapchain.remake(_runtime, _frame_start())
	_since_check_s = 0.0
	_log_in_use()


## The setting in use as a `MENU_STEPS` value: read back from the interface,
## or the chosen one (Off when nothing was chosen) before the session begins.
func in_use() -> Vector2i:
	if _runtime != null:
		return Vector2i(int(_runtime.get("foveation_level")), int(bool(_runtime.get("foveation_dynamic"))))
	return Vector2i(level if has_level else 0, int(dynamic) if has_dynamic else 0)


## The `MENU_STEPS` value `direction` steps on from `from`, wrapping. A
## setting not on the list (Off with dynamic on) steps as Off does.
static func menu_step(from: Vector2i, direction: int) -> Vector2i:
	var index: int = maxi(MENU_STEPS.find(from), 0)
	return MENU_STEPS[posmod(index + direction, MENU_STEPS.size())]


## One rendered frame of `delta_s` seconds; reads the level back once a second
## and prints a line when it changed since the last line.
func advance(delta_s: float) -> void:
	if _runtime == null:
		return
	_since_check_s += delta_s
	if _since_check_s < CHECK_PERIOD_S:
		return
	_since_check_s = 0.0
	if int(_runtime.get("foveation_level")) != _logged_level:
		_log_in_use()


static func format_line(in_use_level: int, in_use_dynamic: bool, source: String,
		vrs: String = "off", in_use_subsampled: bool = false, why_refused: String = "") -> String:
	return '%s{"level":%d,"dynamic":%s,"source":"%s","vrs":"%s","subsampled":%s%s}' % [
		LOG_PREFIX, in_use_level, in_use_dynamic, source, vrs, in_use_subsampled,
		',"refused":"%s"' % why_refused if why_refused != "" else ""]


static func _requested(user_args: PackedStringArray, prefix: String, intent: String) -> String:
	var asked: String = ""
	for arg: String in user_args:
		if arg.begins_with(prefix):
			asked = arg.substr(prefix.length()).strip_edges()
	return asked if asked != "" else intent.strip_edges()


## Sets the mode for `wanted`, then the level itself when `write` (not when it
## is the project's own). Without the mode the runtime would be told of a density
## map the picture was not drawn with, one flat colour (#2758), so it gets 0.
func _apply_level(wanted: int, write: bool) -> void:
	_set_vrs(wanted)
	refused = ""
	if wanted > 0 and not is_instance_valid(_viewport):
		refused = "level %d: no headset viewport" % wanted
	elif wanted > 0 and int(_viewport.get("vrs_mode")) != Viewport.VRS_XR:
		refused = "level %d: the viewport's VRS mode stayed %s" % [wanted, vrs_name()]
	if refused == "":
		if write:
			_runtime.set("foveation_level", wanted)
	elif int(_runtime.get("foveation_level")) != 0:
		_runtime.set("foveation_level", 0)


## Draws with the headset's density map while `for_level` is above 0. At 0 it
## writes only to undo that, so a launch at Off leaves the viewport untouched.
func _set_vrs(for_level: int) -> void:
	if not is_instance_valid(_viewport):
		return
	var wanted: int = Viewport.VRS_XR if for_level > 0 else Viewport.VRS_DISABLED
	if int(_viewport.get("vrs_mode")) != wanted:
		_viewport.set("vrs_mode", wanted)


func _frame_start() -> Signal:
	var node: Node = _viewport as Node if is_instance_valid(_viewport) else null
	return node.get_tree().process_frame if node != null and node.is_inside_tree() else Signal()


## The headset viewport's VRS mode as the log line names it; "off" without a viewport.
func vrs_name() -> String:
	var mode: int = int(_viewport.get("vrs_mode")) if is_instance_valid(_viewport) else Viewport.VRS_DISABLED
	return str(VRS_NAMES.get(mode, mode))


## Whether `text` is a value for the switch `what`; warns when it is neither that nor absent.
func _is_on_or_off(what: String, text: String) -> bool:
	if text == "on" or text == "off":
		return true
	if text != "":
		_warn("foveation %s \"%s\" is not on or off" % [what, text])
	return false


func _log_in_use() -> void:
	_logged_level = int(_runtime.get("foveation_level"))
	var line: String = format_line(_logged_level, bool(_runtime.get("foveation_dynamic")),
		_source(), vrs_name(), bool(_runtime.get("foveation_with_subsampled_images")), refused)
	lines.append(line)
	print(line)


func _source() -> String:
	if _menu_chosen:
		return _choice_source
	return SOURCE_SWITCH if is_switched() else SOURCE_DEFAULT


func _warn(text: String) -> void:
	var line: String = "Meltdown: %s; keeping the default" % text
	warnings.append(line)
	push_warning(line)
