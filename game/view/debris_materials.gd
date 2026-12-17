class_name DebrisMaterials
extends RefCounted

## The materials `DebrisView` draws debris with, painted from a `DebrisLook`
## dictionary (ARC-4). Every material glows by itself because the mine is dark
## (LGT-1); none adds a light (GFX-4). The see-through ones show both faces, so
## the glow still shows with the ship inside it.
##
## The fallen rock, the fallen slab and the burning fire are `HazardSkin`s,
## which a skin pack's `hazards` target dresses (#1988); the warnings and the
## held shell stay plain materials no pack reaches, so a coming danger and a
## cave-in that did not come down look the same under every pack (SKN-2).
##
## The fallen rock and the slab, which also draws a shut blast door, are
## outlined in the one warning colour of `res://view/hazard_look.json`
## (`HazardLook`, #2442): the rock at its silhouette, the slab along its box
## edges. The burning fire is not (#2564): only what blocks the ship is
## outlined. Still one material per state, so the outline adds no material,
## draw call or light however many pieces fall (GFX-4); it is steady (CMF-3).

var solid: HazardSkin
var warn: StandardMaterial3D
var held: StandardMaterial3D
var slab: HazardSkin
var slab_warn: StandardMaterial3D
var fire: HazardSkin


func _init() -> void:
	solid = HazardSkin.new()
	warn = _new_material(true)
	held = _new_material(true)
	slab = HazardSkin.new()
	slab_warn = _new_material(true)
	fire = HazardSkin.new(true)
	outline(HazardLook.load_or_fallback())


## Outlines the rock and the slab with `hazard_look` (`HazardLook`). The fire
## gets the colour but no glow (#2564): outlined means it blocks you, a glow
## without a rim means you can fly through and it burns. One rule to learn.
func outline(hazard_look: Dictionary) -> void:
	for material: HazardSkin in hazard_materials():
		material.outline_color = hazard_look["outline_color"]
		material.outline_energy = 0.0 if material == fire else float(hazard_look["outline_energy"])
		material.outline_rim = float(hazard_look["rim_width"])
		material.outline_edge_m = float(hazard_look["edge_width_m"])
		material.outline_box = material == slab


## The materials hazards are drawn with once they are there: the fallen rock,
## the fallen slab or shut door, and the burning fire.
func hazard_materials() -> Array[HazardSkin]:
	return [solid, slab, fire]


## Paints every material from `look`, with the fire glow as at `fire_tick`.
func paint(look: Dictionary, fire_tick: int) -> void:
	_paint(solid, look["solid_color"], float(look["solid_energy"]), 1.0)
	_paint(warn, look["warn_color"], float(look["warn_energy"]), float(look["warn_alpha"]))
	_paint(held, look["held_color"], float(look["held_energy"]), float(look["held_alpha"]))
	_paint(slab, look["slab_color"], float(look["slab_energy"]), 1.0)
	_paint(slab_warn, look["slab_warn_color"], float(look["slab_warn_energy"]),
		float(look["slab_warn_alpha"]))
	_paint(fire, look["fire_color"], DebrisLook.fire_energy_at(look, fire_tick),
		float(look["fire_alpha"]))
	fire.energy_floor = DebrisLook.fire_energy_floor(look)
	fire.flame_rise = DebrisLook.fire_rise_at(look, fire_tick)


## Sets the fire glow for `tick` only; the flicker follows the simulation tick,
## never the clock (CMF-8).
func flicker_fire(look: Dictionary, tick: int) -> void:
	fire.emission_energy_multiplier = DebrisLook.fire_energy_at(look, tick)
	fire.flame_rise = DebrisLook.fire_rise_at(look, tick)


func _new_material(see_through: bool) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.emission_enabled = true
	material.roughness = 1.0
	if see_through:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material


## `material` is a `StandardMaterial3D` or a `HazardSkin`, which share these names.
func _paint(material: Material, color: Color, energy: float, alpha: float) -> void:
	material.set("albedo_color", Color(color.r, color.g, color.b, alpha))
	material.set("emission", color)
	material.set("emission_energy_multiplier", energy)
