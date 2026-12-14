class_name ExitSkin
extends RefCounted

## The exit's materials and how a skin pack's `exit` target dresses them
## (#1989, part 3f of #1945; SKN-1, SKN-2, proposed SKN-6, RUN-3, PRF-4): the
## pressure iris's blades (`ExitIris`) and the ring of the exit sign
## (`ExitMarker`) the iris stands in. Each is one material per iris or sign, as
## the plain material before it was, so a pack adds no material or draw.
##
## The blades are lit metal laid by `SkinObjectUV` (`skin_object.gdshader`) in
## each blade's own space: the mesh a blade is drawn from, in metres, so on the
## blade's broad faces the picture's top is the blade's own up (its width) and
## it reads unmirrored from either side. How far the iris stands open is the
## blades' turn, which no pack reaches, so open and shut read apart under any
## pack (SKN-2).
##
## The ring lays the picture round it as the ship's hull does round its body
## (`ring_uv`): left to right runs round the ring, clockwise as seen from
## inside the mine, and top to bottom runs over the tube from its outer edge,
## across its face, to its inner edge, so at the ring's top the picture stands
## upright and unmirrored to a pilot in the mine. The ring is the escape cue's
## light (`escape_cue_look.json`): unshaded, in the cue's colour. The pack's
## colour image only sets its brightness, from `RING_FLOOR` at black to full at
## white, never its hue, as on the salvage ring (`RingSkin`); the normal,
## roughness and emission images never reach it, and nor does the pack reach
## the sign's text. View only: nothing here reads or writes simulation state
## (ARC-3, MP-2).

const RING_SHADER: Shader = preload("res://view/skin_exit_ring.gdshader")
## How dark the pack's colour image may make the ring, black in the picture.
## Above the salvage ring's floor: the ring is the way out, the brightest cue
## of the escape.
const RING_FLOOR: float = 0.75
## The weights the shader reads a colour's brightness with (Rec. 709).
const LUMA: Vector3 = Vector3(0.2126, 0.7152, 0.0722)
## In the ring mesh's own space (a `TorusMesh` lies round its +Y), the way to
## the mine side of the ring (the sign's -Z, where the ship starts facing away
## from it) and to its top (the sign's +Y), given the sign's quarter turn of
## the torus about X (`ExitMarker`). Change with that turn.
const RING_FRONT: Vector3 = Vector3(0.0, -1.0, 0.0)
const RING_TOP: Vector3 = Vector3(0.0, 0.0, -1.0)
## The viewer's right at the ring's top, seen from the mine side.
const RING_RIGHT: Vector3 = Vector3(-1.0, 0.0, 0.0)


## The blades' material: lit metal of the look's colour, metallic and
## roughness (`exit_iris.json`), dressed by the pack in use and kept dressed
## when another is applied.
static func blade_material(look: Dictionary) -> ShaderMaterial:
	return WeaponSkin.make_material({"albedo": look["blade_color"], "metallic": float(look["metallic"]),
			"roughness": float(look["roughness"])}, Skins.EXIT_TARGET)


## The sign ring's material: unshaded in `color`, as the plain material before
## skins was, for a ring of centre radius `radius` and tube radius `tube`
## (metres), dressed by the pack in use and kept dressed.
static func ring_material(color: Color, radius: float, tube: float) -> ShaderMaterial:
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = RING_SHADER
	material.set_shader_parameter("exit_color", color)
	material.set_shader_parameter("ring_radius", radius)
	material.set_shader_parameter("tube_radius", tube)
	material.set_shader_parameter("skin_floor", RING_FLOOR)
	Skins.dress(material, Skins.EXIT_TARGET)
	return material


## The colour the ring draws: the cue's, never the pack's.
static func ring_color(material: ShaderMaterial) -> Color:
	var value: Variant = material.get_shader_parameter("exit_color")
	return value if value is Color else Color.BLACK


## How bright the ring draws where the pack's colour image shows `seen`:
## `RING_FLOOR` at black, full at white, the same on every channel.
static func ring_brightness(seen: Color) -> float:
	var luma: float = clampf(LUMA.dot(Vector3(seen.r, seen.g, seen.b)), 0.0, 1.0)
	return lerpf(RING_FLOOR, 1.0, luma)


## How many times the picture goes round a ring of centre radius `radius` at
## `tile` metres a repeat: a whole number, at least one, so it meets itself
## at the ring's bottom without a seam.
static func ring_repeats(radius: float, tile: float) -> float:
	return maxf(1.0, roundf(TAU * radius / tile))


## The picture's (u, v), in repeats, at point `p` of a ring of centre radius
## `radius` and tube radius `tube` (metres, in the ring mesh's own space), at
## `tile` metres a repeat: the rule of `skin_exit_ring.gdshader`; change both
## together. `u` grows round the ring from its top to the viewer's right, seen
## from the mine side; `v` grows over the tube from its face towards its
## inner edge, so the picture's top is towards the outer edge.
static func ring_uv(p: Vector3, radius: float, tube: float, tile: float) -> Vector2:
	var turn: float = atan2(p.dot(RING_RIGHT), p.dot(RING_TOP))
	var outward: Vector3 = RING_TOP * cos(turn) + RING_RIGHT * sin(turn)
	var off: Vector3 = p - outward * radius
	var over: float = atan2(off.dot(-outward), off.dot(RING_FRONT))
	return Vector2(turn / TAU * ring_repeats(radius, tile), over * tube / tile)
