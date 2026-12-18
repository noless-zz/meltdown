class_name LightBudgetDraw
extends RefCounted

## Keeps a light the `LightBudget` holds at zero energy out of the renderer
## (#2634, GFX-4, PRF-1, PRF-2, PRF-8). The renderer pairs every shown light
## with each mesh its range box touches and works it out on every pixel, so a
## light faded to nothing costs as much as a lit one.
##
## A node's `visible` is its owner's wish, which the budget reads to choose its
## candidates. Hiding the node would lose that wish, and a dark light could
## never join again. So only the renderer's own instance of the light is hidden
## here. The engine shows that instance again whenever the node, or a parent,
## is shown or enters a tree; `visibility_changed` and the budget's
## `node_added` hide it once more before a frame is drawn.

## True on a light whose instance is hidden because its energy is zero.
const META_DARK: StringName = &"light_budget_dark"


## Hides `light`'s instance when `dark`, or shows it as its node asks. Cheap
## when nothing changed.
static func set_dark(light: Light3D, dark: bool) -> void:
	if is_dark(light) == dark:
		return
	light.set_meta(META_DARK, dark)
	if dark:
		var again: Callable = keep.bind(light)
		if not light.visibility_changed.is_connected(again):
			light.visibility_changed.connect(again)
		keep(light)
	else:
		RenderingServer.instance_set_visible(light.get_instance(), LightBudget.shown(light))


## Hides a dark light's instance again after the engine has shown it.
static func keep(light: Light3D) -> void:
	if is_dark(light):
		RenderingServer.instance_set_visible(light.get_instance(), false)


static func is_dark(light: Light3D) -> bool:
	return bool(light.get_meta(META_DARK, false))


## Whether the renderer works `light` out: shown, and not held dark.
static func drawn(light: Light3D) -> bool:
	return not is_dark(light) and LightBudget.shown(light)
