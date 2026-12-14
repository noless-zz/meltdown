extends RefCounted

## Stands in for OpenXRInterface in `test_xr_perf_levels.gd`: the two level
## setters and the two notice signals XrPerfLevels uses, and nothing else.

signal cpu_level_changed(sub_domain: int, from_level: int, to_level: int)
signal gpu_level_changed(sub_domain: int, from_level: int, to_level: int)

var cpu_level: int = -1
var gpu_level: int = -1


func set_cpu_level(level: int) -> void:
	cpu_level = level


func set_gpu_level(level: int) -> void:
	gpu_level = level
