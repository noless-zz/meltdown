class_name ConfirmPrompt
extends RefCounted

## Names the confirm button in the end screens' and the shaft choice's headset
## prompts (#1573, PLT-5, RUN-7). Since #1496 the press that confirms is on the
## pointing hand: A right-handed, X in left-handed mode (`AimHand`). The words
## stay in the data files (ARC-4) with `TAG` where the button goes, and this
## one helper fills it in, so a prompt can never name a button that does
## nothing in the pilot's hand mode.
##
## Presentation only: it reads the rig's hand mode and returns words (ARC-3,
## MP-2).

## Where a prompt names the confirm button.
const TAG: String = "{confirm}"
## The name printed on each confirm button, by `AimHand.confirm_button` id.
const BUTTON_NAMES: Dictionary[String, String] = {
	"right_button_lower": "A",
	"left_button_lower": "X",
}


## `text` with every `TAG` replaced by the name of `hand`'s confirm button.
static func fill(text: String, hand: String) -> String:
	if not text.contains(TAG):
		return text
	return text.replace(TAG, button_name(hand))


## `text` filled in for the pointing hand of `rig` (right without a rig).
static func fill_for_rig(text: String, rig: Node) -> String:
	return fill(text, AimHand.hand_on(rig))


## The printed name of `hand`'s confirm button: "A" or "X".
static func button_name(hand: String) -> String:
	return BUTTON_NAMES.get(AimHand.confirm_button(hand), BUTTON_NAMES[AimHand.confirm_button(AimHand.RIGHT)])
