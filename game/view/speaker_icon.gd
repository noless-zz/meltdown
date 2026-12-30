class_name SpeakerIcon
extends RefCounted

## A small loudspeaker as a flat mesh (#3272, MP-9): the sign that a pilot talks, beside
## their name in the view and over their ship. Two waves in front of it say that the
## voice is heard; without them it is too far away, so colour alone never tells the two apart.

## Shares of the icon's height: the box behind, the cone's wide end, and the waves.
const BOX_LEFT: float = -0.5
const BOX_RIGHT: float = -0.26
const BOX_HALF: float = 0.17
const CONE_RIGHT: float = 0.02
const CONE_HALF: float = 0.45
const WAVE_FROM: Vector2 = Vector2(-0.08, 0.0)
const WAVE_RADII: Array[float] = [0.3, 0.52]
const WAVE_WIDTH: float = 0.1
const WAVE_HALF_ANGLE: float = PI / 4.0
const WAVE_STEPS: int = 6


## The icon `tall` metres high with its middle at `at`, facing +Z.
static func mesh(tall: float, heard: bool, at: Vector2 = Vector2.ZERO) -> ArrayMesh:
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var place: Transform2D = Transform2D(0.0, Vector2.ONE * tall, 0.0, at)
	_quad(tool, place, Vector2(BOX_LEFT, -BOX_HALF), Vector2(BOX_RIGHT, -BOX_HALF), Vector2(BOX_RIGHT, BOX_HALF),
		Vector2(BOX_LEFT, BOX_HALF))
	_quad(tool, place, Vector2(BOX_RIGHT, -BOX_HALF), Vector2(CONE_RIGHT, -CONE_HALF), Vector2(CONE_RIGHT, CONE_HALF),
		Vector2(BOX_RIGHT, BOX_HALF))
	if heard:
		for radius: float in WAVE_RADII:
			for step: int in WAVE_STEPS:
				var from: Vector2 = _on_wave(step)
				var to: Vector2 = _on_wave(step + 1)
				_quad(tool, place, WAVE_FROM + from * (radius - WAVE_WIDTH), WAVE_FROM + from * radius,
					WAVE_FROM + to * radius, WAVE_FROM + to * (radius - WAVE_WIDTH))
	return tool.commit()


static func _on_wave(step: int) -> Vector2:
	return Vector2.from_angle(lerpf(-WAVE_HALF_ANGLE, WAVE_HALF_ANGLE, float(step) / WAVE_STEPS))


static func _quad(tool: SurfaceTool, place: Transform2D, a: Vector2, b: Vector2, c: Vector2, d: Vector2) -> void:
	for corner: Vector2 in [a, b, c, a, c, d]:
		var point: Vector2 = place * corner
		tool.add_vertex(Vector3(point.x, point.y, 0.0))
