class_name SlotPopupSides
extends RefCounted

## What each side of the slot popup is called (#1799, decision record 0011,
## SLV-1, PLT-5): the side the stick is pushed names the console read-out of
## the slot that side replaces, with that read-out's own label, so the popup
## and the console never disagree. The owner saw "Replace left gun" while the
## console said PRI 1 and PRI 2, and stick left changed the read-out on the
## right. The labels are read from the cockpit's read-outs (ARC-4), never typed
## a second time in the popup's file.
##
## The mapping itself stays decision record 0011's: left replaces slot 2,
## right slot 1 (`SlotPopupInput`). The cockpit files draw slot 2's read-out
## left of slot 1's to match. View only (ARC-3).

const LEFT: String = "left"
const RIGHT: String = "right"
## Where the read-out's label goes in the popup file's texts.
const LABEL_TOKEN: String = "{label}"
## Names a slot whose read-out the cockpit lacks, so the popup still says which.
const MISSING_LABEL: String = "slot %d"

## Read-outs of the cockpit a run starts with, for a popup that has not yet
## found the frame it is shown under.
static var _start_readouts: Array[CockpitReadout] = []
static var _start_loaded: bool = false


## The 1-based slot a stick push to `side` replaces, from `SlotPopupInput`.
static func slot_for(side: String) -> int:
	var choice: int = SlotPopupInput.CHOICE_LEFT if side == LEFT else SlotPopupInput.CHOICE_RIGHT
	return choice - ShipInput.SLOT_CHOICE_SLOT_1 + 1


## The read-out in `readouts` of the slot `side` replaces, for a secondary
## part when `secondary`; null when the cockpit has none.
static func readout_for(readouts: Array[CockpitReadout], side: String, secondary: bool) -> CockpitReadout:
	var shows: String = CockpitReadout.SECONDARY if secondary else CockpitReadout.PRIMARY
	var slot: int = slot_for(side)
	for readout: CockpitReadout in readouts:
		if readout.shows == shows and readout.slot == slot:
			return readout
	return null


## The label the popup gives `side`: its read-out's label, or `MISSING_LABEL`.
static func label_for(readouts: Array[CockpitReadout], side: String, secondary: bool) -> String:
	var readout: CockpitReadout = readout_for(readouts, side, secondary)
	if readout != null and readout.label != "":
		return readout.label
	return MISSING_LABEL % slot_for(side)


## The words for `side` with `look`'s text (`SlotPopupLook`) and the label filled in.
static func text_for(look: Dictionary, readouts: Array[CockpitReadout], side: String, secondary: bool) -> String:
	var template: String = str(look[LEFT + "_text" if side == LEFT else RIGHT + "_text"])
	return template.replace(LABEL_TOKEN, label_for(readouts, side, secondary))


## Empty when, in `readouts`, the read-out each side replaces sits on that
## side of the other one (smaller yaw is further left), for both kinds; else
## what is crossed. A cockpit without both read-outs of a kind is not judged.
static func crossed_problem(readouts: Array[CockpitReadout]) -> String:
	for secondary: bool in [false, true]:
		var left: CockpitReadout = readout_for(readouts, LEFT, secondary)
		var right: CockpitReadout = readout_for(readouts, RIGHT, secondary)
		if left == null or right == null:
			continue
		if left.yaw_deg >= right.yaw_deg:
			return "stick left replaces %s at yaw %s, not left of %s at yaw %s" % [left.label, left.yaw_deg,
				right.label, right.yaw_deg]
	return ""


## The read-outs of the cockpit a run starts with (`ComfortPresetFiles.START_NUMBER`),
## loaded once; empty if that cockpit was rejected.
static func start_readouts() -> Array[CockpitReadout]:
	if not _start_loaded:
		_start_loaded = true
		var preset: ComfortPreset = ComfortPresetFiles.load_number(ComfortPresetFiles.START_NUMBER)
		if preset != null:
			var spec: CockpitSpec = CockpitSpec.for_preset(preset)
			if spec.error == "":
				_start_readouts = spec.readouts
	return _start_readouts
