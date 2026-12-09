class_name DevMenuSpecDisplay
extends RefCounted

## The dev menu's Display section in `res://xr/dev_menu.json` (#1301, #2034,
## split from `DevMenuSpec`): each entry kind's built-in label and each text's
## built-in value. A new display entry adds them here. Each text is optional.
##
## The `map_place` and `map_turn` entries (#1321) show `map_hand_text` /
## `map_cockpit_text` and `map_fixed_text` / `map_follows_text`.
## The `render_scale` entry shows the render scale; read-only (#1417).
## The `skin` entry (#1726, SKN-4) lists the skin packs: a refused one shows
## `skin_refused_text` after its id, the pack in use `skin_in_use_text`.

const LABELS: Dictionary[String, String] = {
	"map_place": "Map place",
	"map_turn": "Map turn",
	"render_scale": "Render scale",
	"skin": "Skin",
}
const TEXTS: Dictionary[String, String] = {
	"map_hand_text": "hand",
	"map_cockpit_text": "cockpit",
	"map_fixed_text": "fixed",
	"map_follows_text": "follows ship",
	"skin_refused_text": "(refused)",
	"skin_in_use_text": "(in use)",
}
