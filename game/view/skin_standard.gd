class_name SkinStandard
extends RefCounted

## Puts a skin pack's textures and values (`SkinValues`) on a plain
## `StandardMaterial3D` (SKN-1, #1648):
## the own ship's hull and a home base wall or floor drawn without the worn
## shader. A texture stands in for the value it replaces, as on the walls and
## the cockpit: the albedo texture is the colour (the colour goes white under
## it), the roughness texture's green channel is the roughness. Each kind left
## empty puts back the value in `own`: the material's own, kept by `plain`, with
## the pack's value overrides set on it. So a return to `default` draws exactly
## as before (SKN-3).
##
## Textures are laid out triplanar in the mesh's own space, `tile_m` metres of
## it per repeat, so they move with the mesh and do not need UVs. A surface
## whose mesh carries UVs in metres (`laid`: the ship's hull, `ShipHullUV`,
## #1905) takes them instead, scaled so one repeat covers `tile_m` metres.


## The values of `material` that a texture replaces, read before it is dressed.
static func plain(material: StandardMaterial3D) -> Dictionary:
	return {
		"albedo_color": material.albedo_color,
		"albedo_texture": material.albedo_texture,
		"normal_texture": material.normal_texture,
		"roughness_texture": material.roughness_texture,
		"emission_texture": material.emission_texture,
		"roughness": material.roughness,
		"metallic": material.metallic,
		"normal_enabled": material.normal_enabled,
		"roughness_texture_channel": material.roughness_texture_channel,
		"emission_enabled": material.emission_enabled,
		"uv1_triplanar": material.uv1_triplanar,
		"uv1_scale": material.uv1_scale,
	}


## Dresses `material` in `textures` ({kind: Texture2D or null}) tiled every
## `tile_m` metres; `own` is `plain(material)` from before any dressing, with
## any value overrides of the pack set on it. With `laid` the mesh's own UVs
## (in metres) place the textures rather than the triplanar projection.
static func dress(material: StandardMaterial3D, textures: Dictionary, tile_m: float, own: Dictionary,
		laid: bool = false) -> void:
	var albedo: Texture2D = textures.get("albedo") as Texture2D
	var normal: Texture2D = textures.get("normal") as Texture2D
	var rough: Texture2D = textures.get("roughness") as Texture2D
	var emission: Texture2D = textures.get("emission") as Texture2D
	material.albedo_texture = albedo if albedo != null else own["albedo_texture"]
	material.albedo_color = Color.WHITE if albedo != null else own["albedo_color"]
	material.normal_enabled = true if normal != null else bool(own["normal_enabled"])
	material.normal_texture = normal if normal != null else own["normal_texture"]
	material.roughness_texture = rough if rough != null else own["roughness_texture"]
	material.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN if rough != null \
			else own["roughness_texture_channel"]
	material.roughness = 1.0 if rough != null else own["roughness"]
	material.metallic = own["metallic"]
	material.emission_texture = emission if emission != null else own["emission_texture"]
	material.emission_enabled = emission != null or bool(own["emission_enabled"])
	var any: bool = albedo != null or normal != null or rough != null or emission != null
	material.uv1_triplanar = not laid if any else bool(own["uv1_triplanar"])
	material.uv1_scale = Vector3.ONE / maxf(tile_m, 0.01) if any else own["uv1_scale"]
