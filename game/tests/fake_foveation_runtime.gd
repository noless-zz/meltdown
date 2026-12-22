extends RefCounted

## Stands in for `OpenXRInterface` in the foveation switch tests (#738): the
## members `FoveationSwitch` uses, with every write recorded. It can stand in
## for the headset's viewport as well (#2758), so one list holds the order.
## With `mode_stuck` its mode never changes, as on a viewport that refuses it
## (#2792). Not a test file, so the runner does not load it.

var writes: Array[String] = []
var mode_stuck: bool = false
var foveation_level: int = 0:
	set(value):
		writes.append("level=%d" % value)
		foveation_level = value
var foveation_dynamic: bool = false:
	set(value):
		writes.append("dynamic=%s" % value)
		foveation_dynamic = value
var foveation_with_subsampled_images: bool = false:
	set(value):
		writes.append("subsampled=%s" % value)
		foveation_with_subsampled_images = value
var render_target_size_multiplier: float = 1.0:
	set(value):
		writes.append("size=%s" % value)
		render_target_size_multiplier = value
var vrs_mode: int = Viewport.VRS_DISABLED:
	set(value):
		writes.append("vrs=%d" % value)
		if not mode_stuck:
			vrs_mode = value


func _init(p_level: int = 0, p_dynamic: bool = false) -> void:
	foveation_level = p_level
	foveation_dynamic = p_dynamic
	writes.clear()
