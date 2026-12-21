class_name MeltdownDebrisEntries
extends RefCounted

## The constants, the per-entry fields and the reading of one JSON list into
## them, for `MeltdownDebris`, moved here unchanged (#2127) so that
## `meltdown_debris.gd` keeps the clock, the shape tests and the hash and stays
## under the line limit as new mine themes (GEN-4) add debris kinds. The fields
## keep their old order. `MeltdownDebris` extends this, so every name still
## reads as `MeltdownDebris.X`.

const KEYS: Array[String] = ["position", "radius", "size", "after_seconds", "kind",
	"damage_per_second"]
## Each side of a box entry is at least this many millimetres.
const MIN_SIZE_MM: int = 100
const TICKS_PER_SECOND: int = 60

## Per entry, in file order: centre in millimetres, radius in millimetres (0
## for a box) and ticks after the reactor's death until it is solid (at least 1).
var positions_mm: Array[Vector3i] = []
var radii_mm: Array[int] = []
## Per entry: a box's full size in millimetres, or zero for a sphere. Code that
## builds spheres may leave it short; a missing entry is a sphere.
var sizes_mm: Array[Vector3i] = []
var after_ticks: Array[int] = []
## Per entry: a fire's damage in thousandths of a point per second, or 0 for a
## solid entry. Code that builds solid entries may leave it short.
var fire_milli_dps: Array[int] = []
## Per entry: the box came from a generated cave-in (`DebrisCaveins`) rather
## than a blast door (#2714), so the view draws it as fallen rock. Only the
## generator sets it and only the view reads it: it never changes what blocks,
## when or the hash, and neither `to_json` nor the replay carries it, so every
## pinned level hash stands. A missing entry, as in every file, is a door.
var caveins: Array[bool] = []
## Per entry: held back by `DebrisRouteGuard` when it fell due, so never solid.
## Part of the hash only once one is set, so runs with nothing held keep theirs.
var skipped: Array[bool] = []
## Ticks since the reactor died: 0 while it is intact, 1 on the tick after the
## one it died on. Kept no higher than the latest entry needs. Part of the hash.
var elapsed_ticks: int = 0
## Set by `parse` when the data was rejected; empty otherwise.
var error: String = ""


## Returns "" or the problem, starting with ": " or " <index>: " so `parse`
## can put "debris" in front.
func _read(value: Variant) -> String:
	if typeof(value) != TYPE_ARRAY:
		return ": must be a list"
	var entries: Array = value
	for index: int in entries.size():
		var problem: String = _read_entry(entries[index])
		if problem != "":
			return " %d: %s" % [index, problem]
	return ""


func _read_entry(value: Variant) -> String:
	if typeof(value) != TYPE_DICTIONARY:
		return "must be a JSON object"
	var data: Dictionary = value
	for key: Variant in data:
		if not KEYS.has(key):
			return "unknown key \"%s\"" % str(key)
	for key: String in ["position", "after_seconds"]:
		if not data.has(key):
			return "missing key \"%s\"" % key
	if data.has("radius") == data.has("size"):
		return "needs exactly one of \"radius\" and \"size\""
	var read: Array[Vector3i] = []
	var problem: String = RobotSpawn.read_mm(data["position"], "position", read)
	if problem != "":
		return problem
	var radius_read: Array[int] = []
	if data.has("radius"):
		problem = ReactorState.read_radius_mm(data["radius"], "radius", radius_read)
	else:
		radius_read.append(0)
		problem = _read_size(data["size"], read)
	if problem != "":
		return problem
	var seconds: Variant = data["after_seconds"]
	if typeof(seconds) != TYPE_FLOAT and typeof(seconds) != TYPE_INT \
			or not is_finite(float(seconds)) or float(seconds) < 0.0:
		return "after_seconds must be a number of at least zero"
	var ticks: int = roundi(float(seconds) * TICKS_PER_SECOND)
	if ticks < 1:
		return "after_seconds must be at least one tick"
	var fire: Array[int] = []
	problem = MeltdownFire.read(data, fire)
	if problem != "":
		return problem
	positions_mm.append(read[0])
	radii_mm.append(radius_read[0])
	sizes_mm.append(read[1] if read.size() > 1 else Vector3i.ZERO)
	after_ticks.append(ticks)
	fire_milli_dps.append(fire[0])
	skipped.append(false)
	return ""


## Appends the size to `read` after the position.
func _read_size(value: Variant, read: Array[Vector3i]) -> String:
	var problem: String = RobotSpawn.read_mm(value, "size", read)
	if problem != "":
		return problem
	var extent: Vector3i = read[1]
	if mini(extent.x, mini(extent.y, extent.z)) < MIN_SIZE_MM:
		return "size must be at least 0.1 m on every axis"
	return ""
