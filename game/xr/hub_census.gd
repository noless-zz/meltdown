class_name HubCensus
extends RefCounted

## Counts what the home base has made (#1537, PRF-1): every node under a root
## (the room, with its stations' screens and drawings), the meshes and
## materials those nodes draw with, and the textures behind them, the font's
## pages of drawn letters among them. Two counts taken apart show what was
## made in between: anything in the later one that the earlier one lacks.
## The unit tests and the `base_station_frames` step hold that number at
## nothing across opening, stepping through and closing every station.
##
## It tells objects apart by instance id, so a piece freed and made again
## counts as made. What a `Label3D` rebuilds inside itself when its words
## change is the engine's and is not seen here.

const PIECES: String = "pieces"
const MESHES: String = "meshes"
const MATERIALS: String = "materials"
const TEXTURES: String = "textures"
const KINDS: Array[String] = [PIECES, MESHES, MATERIALS, TEXTURES]


## Everything under `root` now: {kind: {instance id: true}}, and the font's
## texture pages under "font_pages".
static func take(root: Node) -> Dictionary:
	var found: Dictionary = {"font_pages": font_pages()}
	for kind: String in KINDS:
		found[kind] = {}
	if root != null:
		_count(root, found)
	return found


## How many of each kind `after` holds that `before` did not.
static func made(before: Dictionary, after: Dictionary) -> Dictionary[String, int]:
	var out: Dictionary[String, int] = {}
	for kind: String in KINDS:
		var new: int = 0
		for id: int in (after[kind] as Dictionary):
			if not (before[kind] as Dictionary).has(id):
				new += 1
		out[kind] = new
	out[TEXTURES] += maxi(0, int(after["font_pages"]) - int(before["font_pages"]))
	return out


static func total(counts: Dictionary[String, int]) -> int:
	var sum: int = 0
	for kind: String in counts:
		sum += counts[kind]
	return sum


## The texture pages the stations' font has filled with drawn letters, over every size.
static func font_pages() -> int:
	var server: TextServer = TextServerManager.get_primary_interface()
	var pages: int = 0
	for font: RID in ThemeDB.fallback_font.get_rids():
		for size: Vector2i in server.font_get_size_cache_list(font):
			pages += server.font_get_texture_count(font, size)
	return pages


static func _count(node: Node, found: Dictionary) -> void:
	found[PIECES][node.get_instance_id()] = true
	# A node that swaps materials it holds (`HubShipMounts`' chosen mark) made them
	# when it was made, not in the frame one is first put on a mesh (#1863).
	if node.has_method("kept_materials"):
		for kept: Material in node.call("kept_materials"):
			_material(kept, found)
	# Likewise the meshes a node swaps between (`HubTreeFrame`'s two shapes, #2470).
	if node.has_method("kept_meshes"):
		for kept: Mesh in node.call("kept_meshes"):
			found[MESHES][kept.get_instance_id()] = true
	var instance: MeshInstance3D = node as MeshInstance3D
	if instance != null:
		_material(instance.material_override, found)
		if instance.mesh != null:
			found[MESHES][instance.mesh.get_instance_id()] = true
			for surface: int in instance.mesh.get_surface_count():
				_material(instance.mesh.surface_get_material(surface), found)
	for child: Node in node.get_children():
		_count(child, found)


static func _material(material: Material, found: Dictionary) -> void:
	if material == null:
		return
	found[MATERIALS][material.get_instance_id()] = true
	var standard: BaseMaterial3D = material as BaseMaterial3D
	if standard != null and standard.albedo_texture != null:
		found[TEXTURES][standard.albedo_texture.get_instance_id()] = true
