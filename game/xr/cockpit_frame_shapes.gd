class_name CockpitFrameShapes
extends Node3D

## The large shapes of `CockpitFrame` that make it read as a ship (#607): where
## the dashboard ledge, the canopy pillars and the rim sit, and the boxes each
## is built from. Placement only: the frame turns these into meshes. Apart from
## the frame's shell, glass and dash so `cockpit_frame.gd` stays under 260
## lines (#2080, DEV-1). `CockpitFrame` extends it, so `CockpitFrame.CELL_DEG`,
## `ledge_band` and the other names still work for every caller.
##
## Reads only its spec, never simulation state (ARC-3, MP-2).

## Largest angle one shell panel or shape segment spans, degrees. Smaller
## pieces follow the curve more closely and cost more instances.
const CELL_DEG: float = 10.0
## Opaque pieces are drawn this much larger than their cell so neighbours
## overlap and no gap shows between them.
const OVERLAP: float = 1.05
## Nearest the shapes go to the poles, degrees: past it a yaw cell is too
## thin to place a piece in.
const MAX_SHAPE_PITCH_DEG: float = 80.0

var spec: CockpitSpec = null


## The pitch band the ledge covers, as (top, bottom) degrees below straight
## ahead; (0, 0) when there is no ledge. Its top never rises into the window.
func ledge_band() -> Vector2:
	var top: float = maxf(spec.ledge_top_deg, spec.window_half_angle_v_deg)
	var bottom: float = minf(top + spec.ledge_height_deg, MAX_SHAPE_PITCH_DEG)
	return Vector2(top, bottom) if spec.ledge_height_deg > 0.0 and bottom > top else Vector2.ZERO


## The pitch band the rim covers, as (bottom, top) degrees above straight
## ahead; (0, 0) when there is no rim.
func rim_band() -> Vector2:
	var bottom: float = spec.window_half_angle_v_deg
	var top: float = minf(bottom + spec.rim_height_deg, MAX_SHAPE_PITCH_DEG)
	return Vector2(bottom, top) if spec.rim_height_deg > 0.0 and top > bottom else Vector2.ZERO


## The yaw band each pillar covers, as (inner, outer) degrees from straight
## ahead; (0, 0) when there are no pillars.
func pillar_band() -> Vector2:
	var inner: float = spec.window_half_angle_h_deg
	var outer: float = minf(inner + spec.pillar_width_deg, 90.0)
	return Vector2(inner, outer) if spec.pillar_width_deg > 0.0 and outer > inner else Vector2.ZERO


func _ledge() -> Array[Transform3D]:
	var band: Vector2 = ledge_band()
	if band == Vector2.ZERO:
		return []
	var half: float = spec.ledge_half_width_deg
	return _row(CockpitGeometry.breaks(-half, half, CELL_DEG), Vector2(-band.y, -band.x),
		spec.ledge_distance_m, -1.0, band.x)


func _rim() -> Array[Transform3D]:
	var band: Vector2 = rim_band()
	if band == Vector2.ZERO:
		return []
	var half: float = spec.window_half_angle_h_deg
	if pillar_band() != Vector2.ZERO:
		half = pillar_band().y
	return _row(CockpitGeometry.breaks(-half, half, CELL_DEG), band, spec.rim_distance_m, 1.0, band.x)


## Which ends of each piece meet the next piece of their rib (#2660), for
## `ribs` ribs of `pieces` pieces in all, each rib listed from its low end to
## its high one as `_row` and `_pillars` do: red 1 when the low end does, green
## 1 when the high end does. Those faces are seams, not edges of the frame, so
## the surface shader draws no bare edge on them. The two ends of a rib are real.
static func rib_joins(pieces: int, ribs: int) -> Array[Color]:
	var result: Array[Color] = []
	var per_rib: int = pieces / maxi(ribs, 1)
	for k: int in pieces:
		var at: int = k % per_rib
		result.append(Color(1.0 if at > 0 else 0.0, 1.0 if at < per_rib - 1 else 0.0, 0.0))
	return result


## One box across `pitch_span` (low, high) for each yaw cell, kept beyond
## pitch `edge` on side `side`.
func _row(yaw_breaks: PackedFloat32Array, pitch_span: Vector2, distance: float, side: float,
		edge: float) -> Array[Transform3D]:
	var pieces: Array[Transform3D] = []
	for i: int in yaw_breaks.size() - 1:
		var box: Transform3D = CockpitGeometry.cell_piece(Vector2(yaw_breaks[i], pitch_span.x),
			Vector2(yaw_breaks[i + 1], pitch_span.y), distance, spec.part_depth_m, OVERLAP)
		pieces.append(CockpitGeometry.keep_out(box, true, CockpitGeometry.Edge.PITCH, side, edge))
	return pieces


## Each pillar runs from the bottom of the ledge to the top of the rim, so the
## shapes join into one frame round the window.
func _pillars() -> Array[Transform3D]:
	var band: Vector2 = pillar_band()
	if band == Vector2.ZERO:
		return []
	var v: float = spec.window_half_angle_v_deg
	var low: float = -minf(maxf(v, ledge_band().y), MAX_SHAPE_PITCH_DEG)
	var high: float = minf(maxf(v, rim_band().y), MAX_SHAPE_PITCH_DEG)
	var pitch_breaks: PackedFloat32Array = CockpitGeometry.breaks(low, high, CELL_DEG)
	var pieces: Array[Transform3D] = []
	for side: float in [-1.0, 1.0]:
		for j: int in pitch_breaks.size() - 1:
			var a: Vector2 = Vector2(minf(side * band.x, side * band.y), pitch_breaks[j])
			var b: Vector2 = Vector2(maxf(side * band.x, side * band.y), pitch_breaks[j + 1])
			var box: Transform3D = CockpitGeometry.cell_piece(a, b, spec.pillar_distance_m, spec.part_depth_m, OVERLAP)
			pieces.append(CockpitGeometry.keep_out(box, true, CockpitGeometry.Edge.YAW, side, band.x))
	return pieces
