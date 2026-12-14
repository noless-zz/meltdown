class_name DevMenuRockSoften
extends DevMenuEntry

## The dev menu's Rock soften test row in the Display section (#2274, CMF-1,
## CMF-6, ARC-3): the owner's question whether rock grain that softens in fast
## flight, more at the edges of the view, with plain industrial surfaces kept
## clear, feels better. Off by default and in no comfort preset: it is kept,
## tied to a preset or removed only on his headset verdict. A choice sets
## `WallDetailFade.rock_soften_on` for this session, so the walls follow from
## the next frame; it is not saved and changes only what this player sees,
## never the ship. One of `DevMenuWiring`'s entry helpers (`DevMenuEntry`).

const LOG_PREFIX: String = "Meltdown: rock soften test"
const PREFIX: String = "rock_soften:"
const ON: String = "on"
const OFF: String = "off"


func _init() -> void:
	super([DevMenuSpec.KIND_ROCK_SOFTEN], [PREFIX])


## Shows the switch as it is now.
func show_on(model: DevMenuModel) -> void:
	model.values.rock_soften.on = WallDetailFade.rock_soften_on


## Applies `rock_soften:<on|off>` at once.
func choose(result: String) -> void:
	WallDetailFade.rock_soften_on = result == PREFIX + ON
	print("%s %s (menu)" % [LOG_PREFIX, "on" if WallDetailFade.rock_soften_on else "off"])
