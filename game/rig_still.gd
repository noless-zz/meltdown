class_name RigStill
extends RefCounted

## What `RigViews.place_rig` last placed from, so a frame where none of it
## changed does nothing (#2445, PRF-2, PRF-8). A rig transform write tells
## every node under the rig, the whole cockpit included, that its place
## changed; the frame and panel hand-offs after it read the same values again.
##
## Everything that placement reads is held here: the rig transform it wrote,
## the head camera's pose, the ship copy (a new one comes with each tick), the
## comfort preset and its custom file, the frame, the panel and the rig's
## children. A pending recentre, a guard timing a lost head, and the view log
## always place: each of those moves with time, not with these values. Plain
## fields, not an array, so the check allocates nothing. View only: it reads
## copies and node state, never `ShipState` or `Sim` writes (MP-2, ARC-3).

## Placements skipped since this was made, for tests and reports.
var skipped: int = 0

var _has: bool = false
var _rig_at: Transform3D = Transform3D.IDENTITY
var _head: Transform3D = Transform3D.IDENTITY
var _ship: ShipState = null
var _xr_running: bool = false
var _tracked: bool = true
var _preset: ComfortPreset = null
var _number: int = 0
var _custom: ComfortCustom = null
var _reports: int = 0
var _frame: CockpitFrame = null
var _spec: CockpitSpec = null
var _panel: StatusPanel = null
var _children: int = 0


## True when placing `rig` at `rig_at` with this head and ship would change
## nothing since the last `remember`; counts the skip.
func still(rig: Node3D, rig_at: Transform3D, head: Transform3D, ship: ShipState, recentre: HeadRecentre,
		comfort: ComfortWiring, panel: StatusPanel, xr_running: bool, tracked: bool) -> bool:
	if not _has or recentre.pending or comfort.view_guard.timing() or comfort.view_log.enabled:
		return false
	var frame: CockpitFrame = comfort.cockpit_frame
	var same: bool = rig_at == _rig_at and rig.transform == _rig_at and head == _head \
		and is_same(ship, _ship) and xr_running == _xr_running and tracked == _tracked \
		and is_same(comfort.preset, _preset) and comfort.number == _number \
		and is_same(comfort.custom(), _custom) and comfort.custom_notice.reports == _reports \
		and is_same(frame, _frame) and is_same(frame.spec if frame != null else null, _spec) \
		and is_same(panel, _panel) and rig.get_child_count() == _children
	if same:
		skipped += 1
	return same


## Holds what this frame's placement read, for the next frame's `still`.
func remember(rig: Node3D, rig_at: Transform3D, head: Transform3D, ship: ShipState, comfort: ComfortWiring,
		panel: StatusPanel, xr_running: bool, tracked: bool) -> void:
	_has = true
	_rig_at = rig_at
	_head = head
	_ship = ship
	_xr_running = xr_running
	_tracked = tracked
	_preset = comfort.preset
	_number = comfort.number
	_custom = comfort.custom()
	_reports = comfort.custom_notice.reports
	_frame = comfort.cockpit_frame
	_spec = _frame.spec if _frame != null else null
	_panel = panel
	_children = rig.get_child_count()


## Forgets the last placement, so the next frame places in full.
func forget() -> void:
	_has = false
