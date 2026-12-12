class_name ConsoleGaugeFace
extends Node3D

## The stateless layout and colour maths of a console instrument's face: where
## its shape goes, how big its caption looks, how a flat piece is placed and
## lit, and how two colours contrast. Separate from `ConsoleGauges` (#2152) so
## the console has room to grow as the hold count and loot read-outs join it
## without the file passing 300 lines (GFX-2, CMF-8, PLT-5, DEV-1);
## `ConsoleGauges` extends it, so `ConsoleGauges.shape_area`,
## `ConsoleGauges.label_angle_deg` and `ConsoleGauges.contrast` keep working
## for callers. View only: nothing here reads or writes the simulation (ARC-3).

## Gap round the shape inside the bezel, metres.
const MARGIN_M: float = 0.006
## The shape's area: its height and centre as shares of the face's height. Its
## top stays where the old bar's was, so the caption's line clears it on the
## nearest cockpit, whose captions look largest (#1684).
const SHAPE_HEIGHT_SHARE: float = 0.34
const SHAPE_Y_SHARE: float = -0.29
## Caption text in the status panel's own size (`StatusPanel.SMALL_FONT`).
const LABEL_FONT: int = 32
## Pieces and icons sit this far in front of the face, metres, so neither
## fights the bezel for depth.
const FILL_LIFT_M: float = 0.002


## The box an instrument's shape is drawn in, in its face, metres, from its
## lower left corner.
static func shape_area(instrument: CockpitInstrument) -> Rect2:
	var size: Vector2 = Vector2(maxf(instrument.size_m.x - 2.0 * MARGIN_M, 0.001),
		instrument.size_m.y * SHAPE_HEIGHT_SHARE)
	return Rect2(Vector2(-size.x * 0.5, instrument.size_m.y * SHAPE_Y_SHARE - size.y * 0.5), size)


## Angular height, degrees, of a caption's text on `instrument` seen from the eye.
static func label_angle_deg(instrument: CockpitInstrument) -> float:
	var height: float = float(LABEL_FONT) * StatusPanel.PIXEL_SIZE
	return rad_to_deg(2.0 * atan(height * 0.5 / instrument.distance_m))


## WCAG contrast ratio of two colours, 1..21, from their relative luminance.
static func contrast(a: Color, b: Color) -> float:
	var la: float = _luminance(a)
	var lb: float = _luminance(b)
	return (maxf(la, lb) + 0.05) / (minf(la, lb) + 0.05)


## A unit quad scaled to `size`, turned `turn` radians anticlockwise and set
## at `at` in the face, lifted off it.
static func _flat(at: Vector2, size: Vector2, turn: float) -> Transform3D:
	var stretch: Vector3 = Vector3(maxf(size.x, 0.0001), maxf(size.y, 0.0001), 1.0)
	return Transform3D(Basis(Vector3.BACK, turn) * Basis.from_scale(stretch), Vector3(at.x, at.y, FILL_LIFT_M))


static func _material(albedo: Color, vertex_colors: bool) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = albedo
	material.vertex_color_use_as_albedo = vertex_colors
	material.vertex_color_is_srgb = vertex_colors  # Instance colours are given like albedo.
	return material


static func _luminance(color: Color) -> float:
	var linear: Color = color.srgb_to_linear()
	return 0.2126 * linear.r + 0.7152 * linear.g + 0.0722 * linear.b
