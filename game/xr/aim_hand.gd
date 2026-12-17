class_name AimHand
extends RefCounted

## The controller that points where pointing selects, and its aim pose (#1470,
## CRW-2, PLT-5, ARC-3). It is the right controller, or the left one in
## left-handed mode, read from the rig's `mapping`. The home base's stations
## (`HubWiring`), the shaft choice (`ShaftChoiceWiring`) and the aim ray
## (`XRRig.point_ray`) all ask this one place, so the highlight, the ray and the
## hand it hangs from always agree.
##
## The stick that steps and the button that confirms sit on that same hand
## (#1496, the owner's answer of 2026-11-28: a left-handed pilot should not have
## to switch hands at the base): the right stick and A, or the left stick and X.
## `DevMenuWiring.actions` reads both through `stick_in` and `confirm_held`, so
## the base, the shaft choice, the open menu and the checklist page agree, and
## another way to confirm is added in `confirm_held` alone. The end screens ask
## it too. The same hand's trigger confirms beside the button (#1538): the
## frame's values carry its pull as `trigger_button`, set by `PointingTrigger`
## only on a screen, never in flight. The flat build's Enter confirms too, in
## both hand modes (`KEYBOARD_CONFIRM`, #1569): it belongs to no hand, so the
## confirm key does not move when a layout rebinds A or X. The menu button is
## not part of this: the tap and the reset hold stay on the left controller
## (decision records 0004, 0009).
##
## Leaving a base station is the mirror of entering it (#2528, the owner's
## headset notes of 17 Dec): the same hand's upper button (B, or Y left-handed)
## or the other hand's trigger (the left one, or the right one left-handed),
## read through `leave_held`. In flight B moves up and the other trigger fires
## secondaries; neither reaches the base's stations from there.
##
## In the flat simulator the controllers report untracked, so tests and
## acceptance checks can script a pose per hand (`script_pose`, DEV-6). A
## scripted pose is ignored while a headset session runs, so a headset never
## reads it, unless it was scripted `on_headset`: the base steps of the device
## suite point at stations and Workbench nodes that way (#1854), since the
## Workbench selects by the aim alone (#1771) and presets 2 to 4 choose a
## station by pointing (#1774). `clear_scripted` drops that leave too. It
## only reads nodes and the mapping; it writes nothing but the scripted
## pose's metadata on the rig (MP-2).

const LEFT: String = "left"
const RIGHT: String = "right"
const NODE_NAMES: Dictionary[String, String] = {LEFT: "LeftHand", RIGHT: "RightHand"}
## The aiming hand's controls, named without the hand as `ControlLabelSet` does.
const STICK: String = "stick"
const CONFIRM_BUTTON: String = "button_lower"
## The aiming hand's button that leaves a base station (#2528).
const LEAVE_BUTTON: String = "button_upper"
## The button a pulled trigger becomes on a screen (`PointingTrigger`).
const TRIGGER_PRESS: String = "trigger_press"
## The button the flat build's confirm key sets (`KeyboardSampler.CONFIRM_KEY`).
## No mapping binds it, so it never reaches the ship (#1569).
const KEYBOARD_CONFIRM: String = "confirm_key"
## Metadata on the rig holding scripted poses: {hand: Transform3D in the rig's space}.
const SCRIPTED_META: StringName = &"meltdown_scripted_aim"
## Metadata on the rig, true while the scripted poses may be read in a headset
## session too (an acceptance step on the device, #1854).
const ON_HEADSET_META: StringName = &"meltdown_scripted_aim_on_headset"

## The rig whose controllers aim (the XR origin); null before the wiring attaches.
var rig: Node = null


func _init(p_rig: Node = null) -> void:
	rig = p_rig


## `LEFT` in left-handed mode, `RIGHT` otherwise.
func hand() -> String:
	return hand_on(rig)


## {"tracked": true while the aiming hand has a pose, "aim": that pose in the
## rig's space (identity when not tracked)}.
func pose() -> Dictionary:
	return pose_on(rig)


static func hand_on(p_rig: Node) -> String:
	if p_rig == null:
		return RIGHT
	return hand_for(p_rig.get("mapping") as ThumbstickMapping)


## The hand that points under `mapping`: `LEFT` in left-handed mode, `RIGHT`
## otherwise and without a mapping.
static func hand_for(mapping: ThumbstickMapping) -> String:
	return LEFT if mapping != null and mapping.left_handed else RIGHT


## The hand that does not point when `p_hand` does.
static func other(p_hand: String) -> String:
	return LEFT if p_hand == RIGHT else RIGHT


## The sampled value that is `p_hand`'s stick: `right_stick` or `left_stick`.
static func stick_name(p_hand: String) -> String:
	return "%s_%s" % [p_hand, STICK]


## The button that confirms on `p_hand`: A (`right_button_lower`) or X.
static func confirm_button(p_hand: String) -> String:
	return "%s_%s" % [p_hand, CONFIRM_BUTTON]


## The button that leaves a base station on `p_hand`: B (`right_button_upper`) or Y.
static func leave_button(p_hand: String) -> String:
	return "%s_%s" % [p_hand, LEAVE_BUTTON]


## The button `p_hand`'s pulled trigger becomes on a screen: `right_trigger_press` or the left one.
static func trigger_button(p_hand: String) -> String:
	return "%s_%s" % [p_hand, TRIGGER_PRESS]


## `p_hand`'s stick in a frame's sampled `values`.
static func stick_in(values: Dictionary, p_hand: String) -> Vector2:
	return values.get(stick_name(p_hand), Vector2.ZERO)


## True while `p_hand` confirms in a frame's sampled `values`: its lower
## button, its pulled trigger, or the flat build's confirm key.
static func confirm_held(values: Dictionary, p_hand: String) -> bool:
	var buttons: Dictionary = values.get("buttons", {})
	return bool(buttons.get(confirm_button(p_hand), false)) or bool(buttons.get(trigger_button(p_hand), false)) \
		or bool(buttons.get(KEYBOARD_CONFIRM, false))


## True while the pilot pointing with `p_hand` asks to leave a base station in
## a frame's sampled `values`: that hand's upper button, or the other hand's
## trigger pulled as a button (`PointingTrigger`, so a pull held across a
## change of screen does not count until let go).
static func leave_held(values: Dictionary, p_hand: String) -> bool:
	var buttons: Dictionary = values.get("buttons", {})
	return bool(buttons.get(leave_button(p_hand), false)) or bool(buttons.get(trigger_button(other(p_hand)), false))


## The aiming hand's controller node under `p_rig`, or null.
static func controller_on(p_rig: Node) -> XRController3D:
	if p_rig == null:
		return null
	return p_rig.get_node_or_null(NODE_NAMES[hand_on(p_rig)]) as XRController3D


static func pose_on(p_rig: Node) -> Dictionary:
	var untracked: Dictionary = {"tracked": false, "aim": Transform3D.IDENTITY}
	if p_rig == null:
		return untracked
	var scripted: Variant = scripted_pose(p_rig, hand_on(p_rig))
	if scripted is Transform3D:
		return {"tracked": true, "aim": scripted}
	var controller: XRController3D = controller_on(p_rig)
	if controller == null or not controller.get_is_active():
		return untracked
	return {"tracked": true, "aim": controller.transform}


## Scripts `p_hand`'s aim pose `aim` (in `p_rig`'s space) for tests and
## acceptance checks in the flat simulator; `on_headset` lets a headset
## session read it as well, until `clear_scripted`.
static func script_pose(p_rig: Node, p_hand: String, aim: Transform3D, on_headset: bool = false) -> void:
	var poses: Dictionary = p_rig.get_meta(SCRIPTED_META, {}) as Dictionary
	poses[p_hand] = aim
	p_rig.set_meta(SCRIPTED_META, poses)
	if on_headset:
		p_rig.set_meta(ON_HEADSET_META, true)


## Drops every scripted pose, so the controllers aim again.
static func clear_scripted(p_rig: Node) -> void:
	if p_rig == null:
		return
	for key: StringName in [SCRIPTED_META, ON_HEADSET_META]:
		if p_rig.has_meta(key):
			p_rig.remove_meta(key)


## `p_hand`'s scripted pose on `p_rig`, or null: none scripted, or a headset
## session is running and the pose was not scripted for it.
static func scripted_pose(p_rig: Node, p_hand: String) -> Variant:
	return scripted_pose_when(p_rig, p_hand, headset_running())


## `scripted_pose` with whether a headset session runs given as `headset`.
static func scripted_pose_when(p_rig: Node, p_hand: String, headset: bool) -> Variant:
	if p_rig == null or not p_rig.has_meta(SCRIPTED_META):
		return null
	if headset and not bool(p_rig.get_meta(ON_HEADSET_META, false)):
		return null
	return (p_rig.get_meta(SCRIPTED_META) as Dictionary).get(p_hand, null)


## True while an XR interface is initialised, which is a headset session (or
## the XR smoke test's runtime): scripted poses are not read then.
static func headset_running() -> bool:
	var xr: XRInterface = XRServer.primary_interface
	return xr != null and xr.is_initialized()
