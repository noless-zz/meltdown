class_name CanopyWeaponFace
extends RefCounted

## What one canopy weapon panel shows this frame (#2450, CMB-1): worked out
## from a `ConsoleReadoutValues` snapshot without any node, so a test reads it
## as the pilot would see it. `CanopyWeapons` draws it.
##
## Each trigger fires every filled slot of its kind (decision record 0011),
## so there is no selected slot to show. The panel shows the trigger's lead
## weapon: the lowest slot that can fire now (filled, and with rounds left
## if it uses them), else the lowest filled slot, which then reads 0. So a
## slotted-in weapon shows as soon as it leads, and a secondary fired empty
## hands the panel to the next one that still fires.
##
## The picture is the console's icon for the weapon (`ConsoleReadoutLook`),
## drawn in the weapon's bolt colour from `view/projectile_look.json`
## (`emission_color` of its row, else the file's own). The rounds, for a
## weapon that uses them, are in the same colour; at 0 both are dimmed. An
## empty trigger shows the look's empty icon, dim and grey.

## Brightness of the colour when the weapon cannot fire.
const DIM_SHARE: float = 0.4
const EMPTY_COLOR: Color = Color(0.45, 0.5, 0.55)
## The most rounds the panel's three digits can show.
const MOST_ROUNDS: int = 999

## The slot shown, 1 or 2; 0 when the trigger has no weapon.
var slot: int = 0
## The weapon's id, "" when none.
var weapon: String = ""
## The icon key for `ConsoleReadoutLook.icon`.
var icon: String = ConsoleReadoutLook.EMPTY_SLOT
## Rounds left, -1 when the weapon uses none or there is no weapon.
var rounds: int = -1
## The weapon's colour as drawn, dimmed when it cannot fire.
var color: Color = EMPTY_COLOR
## The weapon's colour from its look row, undimmed; `EMPTY_COLOR` for none.
var look_color: Color = EMPTY_COLOR
var dim: bool = true

static var _look: Dictionary = {}


## The face for `trigger` (`CockpitCanopyWeapon.PRIMARY` or `SECONDARY`) from `values`.
static func of(trigger: String, values: ConsoleReadoutValues) -> CanopyWeaponFace:
	var face: CanopyWeaponFace = CanopyWeaponFace.new()
	if values == null:
		return face
	var secondary: bool = trigger == CockpitCanopyWeapon.SECONDARY
	var names: Array[String] = values.secondary if secondary else values.primary
	var ids: Array[String] = values.secondary_ids if secondary else values.primary_ids
	var rounds: Array[int] = []
	if secondary:
		rounds = values.rounds
	var index: int = lead_slot(names, rounds)
	if index < 0:
		return face
	face.slot = index + 1
	face.weapon = ids[index] if index < ids.size() and ids[index] != "" else names[index].to_snake_case()
	face.icon = "weapon/" + face.weapon
	face.rounds = mini(rounds[index], MOST_ROUNDS) if index < rounds.size() else -1
	face.dim = face.rounds == 0
	face.look_color = weapon_color(face.weapon)
	face.color = face.look_color
	if face.dim:
		face.color = Color(face.look_color * DIM_SHARE, 1.0)
	return face


## Index of the slot that leads in `names` (one per slot, "" for empty) with
## `rounds` left (-1 for a weapon using none; missing for primaries): the
## first that can fire, else the first filled, else -1.
static func lead_slot(names: Array[String], rounds: Array[int]) -> int:
	var filled: int = -1
	for index: int in names.size():
		if names[index] == "":
			continue
		if filled < 0:
			filled = index
		var left: int = rounds[index] if index < rounds.size() else -1
		if left != 0:
			return index
	return filled


## The bolt colour of weapon `id` in the shipped projectile look; the file's
## own colour for a weapon without a row, or the defaults' when the file is
## refused (as `ProjectileView` falls back).
static func weapon_color(id: String) -> Color:
	if _look.is_empty():
		var values: Dictionary = {"error": "file not found"}
		if FileAccess.file_exists(ProjectileLook.DEFAULT_FILE):
			values = ProjectileLook.parse_shipped(FileAccess.get_file_as_string(ProjectileLook.DEFAULT_FILE))
		if values.has("error"):
			values = ProjectileLook.DEFAULTS.duplicate()
			values[ProjectileLook.WEAPONS_KEY] = {}
		_look = values
	return ProjectileWeaponLooks.look_for(_look, id)["emission_color"]


## Everything the panel draws, so an unchanged face is not drawn again.
func key() -> String:
	return "%d|%s|%s|%d|%s" % [slot, weapon, icon, rounds, color.to_html()]
