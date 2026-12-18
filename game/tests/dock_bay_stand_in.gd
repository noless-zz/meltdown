extends RefCounted

## Breaks a docking scene's bay the ways a bad build might (#2653), for
## `test_acceptance_dock_pieces.gd` and `test_m6_dock_scene_step.gd`.


static func node(dock: DockScene, piece_name: String) -> MeshInstance3D:
	for each: MeshInstance3D in dock.bay_pieces():
		if each.name == piece_name:
			return each
	return null


## Takes the piece out of the scene altogether.
static func remove(dock: DockScene, piece_name: String) -> void:
	var gone: MeshInstance3D = node(dock, piece_name)
	dock.bay_pieces().erase(gone)
	for i: int in range(dock._moving.size() - 1, -1, -1):
		if dock._moving[i][0] == gone:
			dock._moving.remove_at(i)
	gone.get_parent().remove_child(gone)
	gone.free()


## Makes the piece start as ever and end half way to its place.
static func stop_half_way(dock: DockScene, piece_name: String) -> void:
	for each: Array in dock._moving:
		if (each[0] as Node).name == piece_name:
			var piece: Dictionary = (each[1] as Dictionary).duplicate()
			piece["from_m"] = (piece["from_m"] as Vector3) * 0.5
			piece["at_m"] = (piece["at_m"] as Vector3) + (piece["from_m"] as Vector3)
			each[1] = piece
