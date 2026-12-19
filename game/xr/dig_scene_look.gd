class_name DigSceneLook
extends RefCounted

## The dig scene's look file and its materials (#1959, RUN-3, CMF-3), moved out
## of `DigScene` (#2453) so the scene keeps to building and moving its pieces and
## stays well under the file length limit. Reading and checking
## `res://xr/dig_scene.json`, the fallback when it is rejected, and the one
## material every piece is drawn with need no node, so they sit here as
## static functions; `DigScene.load_file` forwards to `load_file`.
##
## `res://xr/dig_scene.json` holds the times (`DigMotion`), the sizes in
## metres, the readout's and the "Arriving" sign's words and the colours; `still_presets` are the
## comfort presets on which the hangar holds still.

## The shaft panel's priority (`DestroyedScreen.RENDER_PRIORITY`), above the fade quad.
const RENDER_PRIORITY: int = Material.RENDER_PRIORITY_MAX
const COLOR_KEYS: Array[String] = ["wall_color", "frame_color", "rock_color", "seam_color", "readout_color",
	"gauge_color"]
const RANGES: Dictionary[String, Array] = {
	"min_seconds": [0.5, 8.0],
	"arrive_seconds": [0.2, 8.0],
	## Long enough to read as easing, short enough that the dig still ends promptly.
	"stop_seconds": [0.1, 2.0],
	## Faster than about 3 m/s the strips read as flicker through the port.
	"rock_speed_mps": [0.1, 3.0],
	"rock_spacing_m": [0.3, 3.0],
	"rock_strip_count": [2.0, 24.0],
	"judder_m": [0.0, 0.03],
	"judder_hz": [0.0, 6.0],
	"hangar_half_width_m": [1.5, 6.0],
	"floor_y_m": [-3.0, -0.5],
	"roof_y_m": [0.5, 4.0],
	## Beyond the shaft panel (1.5 m), so the panel is drawn over the scene.
	"port_distance_m": [2.5, 12.0],
	"port_half_width_m": [0.4, 4.0],
	"port_half_height_m": [0.3, 3.0],
	"rock_behind_m": [0.3, 4.0],
	"readout_y_m": [0.0, 3.0],
	"readout_font_size": [16.0, 256.0],
	"arriving_y_m": [-1.0, 1.0],
	"arriving_font_size": [16.0, 256.0],
	"readout_pixel_size": [0.0002, 0.01],
	"gauge_width_m": [0.2, 3.0],
	## How bright a white skin pack picture is on the walls (#2659): low, so the signs still read.
	"skin_light": [0.0, 1.0],
}


## The look in `path`, colours as Colors; a rejected or missing file gives the
## fallback with `"error"` naming why.
static func load_file(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	if not parsed is Dictionary:
		return _fallback("%s is missing or not JSON" % path)
	var values: Dictionary = parsed
	for key: String in RANGES:
		if not values.has(key) or not (values[key] is float or values[key] is int):
			return _fallback("%s: %s is missing" % [path, key])
		var limits: Array = RANGES[key]
		if float(values[key]) < float(limits[0]) or float(values[key]) > float(limits[1]):
			return _fallback("%s: %s is %s, outside %s..%s" % [path, key, values[key], limits[0], limits[1]])
	for key: String in COLOR_KEYS:
		var channels: Variant = values.get(key)
		if not channels is Array or (channels as Array).size() != 3:
			return _fallback("%s: %s is not three channels" % [path, key])
		values[key] = Color(float(channels[0]), float(channels[1]), float(channels[2]))
	if not values.get("still_presets") is Array or not (values["still_presets"] as Array).has(1.0):
		return _fallback("%s: still_presets must hold preset 1 (CMF-3)" % path)
	if not values.get("readout_format") is String or not str(values["readout_format"]).contains("%d"):
		return _fallback("%s: readout_format must hold %%d for the depth" % path)
	if not values.get("arriving_text") is String or str(values["arriving_text"]).strip_edges() == "":
		return _fallback("%s: arriving_text is missing" % path)
	# The panel shows once the dig is done; the rock must have stopped by then (#2542).
	if float(values["arrive_seconds"]) + float(values["stop_seconds"]) > float(values["min_seconds"]) + 0.0001:
		return _fallback("%s: arrive_seconds and stop_seconds run past min_seconds" % path)
	if float(values["port_half_width_m"]) >= float(values["hangar_half_width_m"]):
		return _fallback("%s: the port is wider than the hangar" % path)
	# The front wall's panels over and under the port fill what is left (#2723).
	if float(values["port_half_height_m"]) >= minf(-float(values["floor_y_m"]), float(values["roof_y_m"])):
		return _fallback("%s: the port is taller than the hangar" % path)
	var progress: Dictionary = ShaftPanelProgress.parse(values.get("progress"))
	if progress.has("error"):
		return _fallback("%s: %s" % [path, progress["error"]])
	if (progress["position_m"] as Vector3).length() < float((RANGES["port_distance_m"] as Array)[0]):
		return _fallback("%s: progress.position_m is nearer than the shaft panel" % path)
	values["progress"] = progress
	return values


static func _fallback(why: String) -> Dictionary:
	return {"error": why, "still_presets": [1.0], "readout_format": "DEPTH %d", "min_seconds": 2.5,
		"arrive_seconds": 2.0, "stop_seconds": 0.5, "arriving_text": "ARRIVING", "arriving_y_m": 0.0,
		"arriving_font_size": 48, "rock_speed_mps": 1.5, "rock_spacing_m": 1.2, "rock_strip_count": 8,
		"judder_m": 0.01, "judder_hz": 3.0, "hangar_half_width_m": 2.5, "floor_y_m": -1.2, "roof_y_m": 2.2,
		"port_distance_m": 4.0, "port_half_width_m": 1.4, "port_half_height_m": 0.8, "rock_behind_m": 0.8,
		"readout_y_m": 1.2, "readout_font_size": 96, "readout_pixel_size": 0.002, "gauge_width_m": 1.2, "skin_light": 0.15,
		"wall_color": Color(0.1, 0.11, 0.13), "frame_color": Color(0.55, 0.42, 0.18),
		"rock_color": Color(0.32, 0.24, 0.18), "seam_color": Color(0.12, 0.08, 0.06),
		"readout_color": Color(0.95, 0.75, 0.3), "gauge_color": Color(0.95, 0.75, 0.3),
		"progress": ShaftPanelProgress.parse({"text": "LEVEL {level} OF {count}", "position_m": [0.0, 1.55, -3.55],
			"pip_size_m": 0.1, "pip_step_m": 0.22, "row_width_m": 2.2, "next_scale": 1.5, "text_drop_m": 0.15,
			"font_size": 48, "pixel_size": 0.002, "done_color": [0.95, 0.75, 0.3], "next_color": [1.0, 0.95, 0.7],
			"ahead_color": [0.3, 0.26, 0.2], "rail_color": [0.2, 0.17, 0.12], "text_color": [0.95, 0.75, 0.3]})}


## Unshaded and over the depth already drawn, so the escape's fade cannot hide it.
static func piece_material(color: Color) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.no_depth_test = true
	material.render_priority = RENDER_PRIORITY
	material.albedo_color = color
	return material
