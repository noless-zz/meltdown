class_name SkinStandard
extends RefCounted

## Puts a skin pack's textures on a plain `StandardMaterial3D` (SKN-1, #1648):
## the own ship's hull and a home base wall or floor drawn without the worn
## shader. A texture stands in for the value it replaces, as on the walls and
## the cockpit: the albedo texture is the colour (the colour goes white under
## it), the roughness texture's green channel is the roughness. Each kind left
## empty puts back the material's own value, kept in `plain`, so a return to
## `default` draws exactly as before (SKN-3).
##
## Textures are laid out triplanar in the mesh's own space, `tile_m` metres of
## it per repeat, so they move with the ship and do not need UVs.


## The values of `material` that a texture replaces, read before it is dressed.
static func plain(material: StandardMaterial3D) -> Dictionary:
	return {
		"albedo_color": material.albedo_color,
		"roughness": material.roughness,
		"emission_enabled": material.emission_enabled,
		"uv1_triplanar": material.uv1_triplanar,
		"uv1_scale": material.uv1_scale,
	}


## Dresses `material` in `textures` ({kind: Texture2D or null}) tiled every
## `tile_m` metres; `own` is `plain(material)` from before any dressing.
static func dress(material: StandardMaterial3D, textures: Dictionary, tile_m: float, own: Dictionary) -> void:
	var albedo: Texture2D = textures.get("albedo") as Texture2D
	var normal: Texture2D = textures.get("normal") as Texture2D
	var rough: Texture2D = textures.get("roughness") as Texture2D
	var emission: Texture2D = textures.get("emission") as Texture2D
	material.albedo_texture = albedo
	material.albedo_color = Color.WHITE if albedo != null else own["albedo_color"]
	material.normal_enabled = normal != null
	material.normal_texture = normal
	material.roughness_texture = rough
	if rough != null:
		material.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	material.roughness = 1.0 if rough != null else own["roughness"]
	material.emission_texture = emission
	material.emission_enabled = emission != null or bool(own["emission_enabled"])
	var any: bool = albedo != null or normal != null or rough != null or emission != null
	material.uv1_triplanar = true if any else bool(own["uv1_triplanar"])
	material.uv1_scale = Vector3.ONE / maxf(tile_m, 0.01) if any else own["uv1_scale"]
