class_name LabelVisibility
extends RefCounted

## How opaque each hand's control labels are (#147, #1852, PLT-5, CMF-4): the
## pilot's `LabelSetting` decides, and under Auto each hand's own `LabelFade`.
## Split from the rig so it stays under about 300 lines and can be tested
## without a scene. View only: it reads the hand's angle off the view and
## answers an opacity; nothing here reads or writes input or ship state (ARC-3).

## The pilot's setting; in memory until the game hands over the saved one.
var setting: LabelSetting = LabelSetting.new()
## Returns true until the profile's first-launch flight test is done
## (`ComfortChoice.first_launch`); unset counts as done.
var first_launch: Callable = Callable()
## A mode an acceptance step holds for its own length (`LabelSetting.MODES`),
## never saved; "" leaves the pilot's setting in force.
var step_mode: String = ""

## Hand -> its `LabelFade`; each hand fades on its own.
var _fades: Dictionary = {}


## Takes the saved `p_setting`, and `p_first_launch`, which returns true
## until the profile's first-launch flight test is done. Only a start of the
## game does this; an acceptance run keeps the in-memory setting, so it never
## depends on the headset's history (`FlightTestWiring.Start.OFF`).
func use_saved(p_setting: LabelSetting, p_first_launch: Callable) -> void:
	setting = p_setting
	first_launch = p_first_launch


## The mode in force now: the step's, else the pilot's setting.
func mode() -> String:
	if LabelSetting.MODES.has(step_mode):
		return step_mode
	return setting.mode(first_launch.is_valid() and bool(first_launch.call()))


## Whether the labels are drawn at all: not under Hidden.
func drawn() -> bool:
	return mode() != LabelSetting.HIDDEN


## Advances `hand`'s fade by `delta` seconds with the hand `angle_deg` off the
## view axis and returns its labels' opacity for the frame. The fade keeps
## running under every mode, so Auto picks up where the hand is.
func advance(hand: String, delta: float, angle_deg: float) -> float:
	return _opacity(fade_for(hand).advance(delta, angle_deg))


## `hand`'s labels' opacity now, without advancing time.
func alpha(hand: String) -> float:
	return _opacity(fade_for(hand).alpha())


## Hidden hides the labels' nodes instead (`drawn`) and keeps the fade's
## opacity on them, so labels shown again come back as the fade has them.
func _opacity(fade_alpha: float) -> float:
	return LabelSetting.alpha(LabelSetting.AUTO if not drawn() else mode(), fade_alpha)


## Chooses `mode_name` and saves it; returns whether it was taken.
func choose(mode_name: String) -> bool:
	return setting.choose(mode_name)


## The quick switch: hides labels shown at `alpha_now`, shows any others.
func toggle(alpha_now: float) -> String:
	var chosen: String = LabelSetting.toggled(alpha_now)
	setting.choose(chosen)
	return chosen


func fade_for(hand: String) -> LabelFade:
	if not _fades.has(hand):
		var fade: LabelFade = LabelFade.load_file()
		if fade.error != "":
			push_warning("label fade uses defaults: %s" % fade.error)
		_fades[hand] = fade
	return _fades[hand]
