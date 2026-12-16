class_name SkinPreviewPanel
extends RefCounted

## The pass / fail rows of the skin preview's panel (#1816, SKN-5, SKN-3,
## SKN-2, decision record 0014 point 5): whether a candidate pack is usable,
## judged by the pack loader itself (`Skins.check`, which runs `SkinPack`), not
## by a copy of its checks. Four rows:
##
## - `memory`: the textures' memory against the slot list's `max_pack_bytes`,
##   the same number `SkinPack` refuses an over-budget pack with (SKN-3).
## - `surfaces`: the pack names only surfaces of the slot list and gives the
##   robots no colours of its own, so hazards and pickups stay as the game
##   draws them and every robot type keeps its own lines, face and lights (SKN-2).
## - `warning`: no image paints a pickup, component heap, robot or hazard in the
##   hazards' reserved warning colour, so the outline still means "danger" and
##   still shows on the hazard (`SkinWarningColour`, #2452, SKN-2).
## - `loader`: the loader takes the pack as a whole, or its reason why not.
##
## A check the loader never reached, because an earlier one refused the pack,
## fails as "not checked" with that reason.

const MEMORY: String = "memory"
const SURFACES: String = "surfaces"
const LOADER: String = "loader"
const WARNING: String = "warning"
const LABELS: Dictionary[String, String] = {
	MEMORY: "Texture memory",
	SURFACES: "Hazards, pickups, robot colours untouched",
	WARNING: "Hazard warning colour kept for hazards",
	LOADER: "Pack loads",
}
const MIB: float = 1024.0 * 1024.0


## [{"check": MEMORY | SURFACES | WARNING | LOADER, "pass": bool, "value": String}] for
## pack `id`, read from `root` as `Skins.apply` would.
static func rows(id: String, root: String = "") -> Array[Dictionary]:
	return rows_for(Skins.check(id, root), int(Skins.slot_list()["max_pack_bytes"]))


## The rows for `pack`, a `Skins.check` result, against `budget` bytes.
static func rows_for(pack: Dictionary, budget: int) -> Array[Dictionary]:
	var reason: String = String(pack.get("error", ""))
	var failed: String = String(pack.get("check", SkinPack.CHECK_PACK)) if reason != "" else ""
	var list: Array[Dictionary] = []
	if pack.has("bytes"):
		var bytes: int = int(pack["bytes"])
		list.append(_row(MEMORY, bytes <= budget, "%.1f of %.1f MiB" % [bytes / MIB, budget / MIB]))
	else:
		list.append(_row(MEMORY, false, "not checked: %s" % reason))
	if failed == SkinPack.CHECK_SURFACES:
		list.append(_row(SURFACES, false, reason))
	elif failed == SkinPack.CHECK_PACK:
		list.append(_row(SURFACES, false, "not checked: %s" % reason))
	else:
		list.append(_row(SURFACES, true, "only slot list surfaces are named"))
	if failed == SkinPack.CHECK_WARNING:
		list.append(_row(WARNING, false, reason))
	elif failed == SkinPack.CHECK_PACK or failed == SkinPack.CHECK_SURFACES:
		list.append(_row(WARNING, false, "not checked: %s" % reason))
	else:
		list.append(_row(WARNING, true, "no pickup, robot or hazard image wears it"))
	list.append(_row(LOADER, reason == "", "taken" if reason == "" else reason))
	return list


## Whether every row passes.
static func all_pass(list: Array[Dictionary]) -> bool:
	return list.all(func(row: Dictionary) -> bool: return bool(row["pass"]))


## The panel's text: a heading naming `id`, then one line per row.
static func text(id: String, list: Array[Dictionary]) -> String:
	var lines: PackedStringArray = ["Pack %s: %s" % [id, "usable" if all_pass(list) else "NOT usable"]]
	for row: Dictionary in list:
		lines.append("%s  %s: %s" % ["PASS" if row["pass"] else "FAIL", LABELS[row["check"]], row["value"]])
	return "\n".join(lines)


static func _row(check: String, passed: bool, value: String) -> Dictionary:
	return {"check": check, "pass": passed, "value": value}
