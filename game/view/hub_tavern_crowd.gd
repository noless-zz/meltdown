class_name HubTavernCrowd
extends MultiMeshInstance3D

## The rescued miners in the home base's tavern (#1769, part 2 of #1757;
## CRW-1, CRW-2, GFX-2, PRF-1, ARC-4): one figure per miner in the pilot's
## crew, at the tables and the bar first and then standing on the free floor,
## in `HubTavernPlaces`' order. Every figure is an instance of one mesh with one
## material (`HubTavernFigureMesh`), so the near crowd is one draw call.
##
## A full hall (#2536) holds up to the spec's `hall.max_miners`. Miners far
## from the viewer are drawn by the child `FarCrowd`, one instance each of the
## hall's low-detail stand-in with the same material, so the whole crowd is two
## draw calls at any size (`HubTavernHallSpec`). Which miner is near is decided
## again when the viewer has moved a step (`HubTavernCrowdSplit`).
##
## The places and the instances are made once, with the room (`HubTavernCrowdBuild`); `seat` only
## works out each shown miner's custom data (its role colour, seat height, badge
## and rank, `HubTavernCrowdSpec.custom`) and which are near, so opening the
## base makes no node, mesh or material (`HubCensus`). The instances are
## written over the next frames, at most the hall's `instances_per_frame` a
## frame (`HubTavernCrowdWrites`, #2584): written in one go, a full hall's
## opening and every walk back from a station wrote up to 1000 of them in one
## frame. It is handed the crew's roles and ranks as
## plain strings and numbers by the hub wiring, which reads them from the profile through
## `meta/`; nothing here reads or writes the profile or the simulation (MP-2,
## ARC-3).
##
## Some of the standing miners walk from group to group (`HubTavernWalkers`,
## #2789): `advance` runs their clock and moves their transforms and spots, so a
## split and a reader find each miner where he is. He strides by the ground he
## covers; the others shift their weight and look about, each at his own moment,
## by one clock the material is told and no instance write (#2790).

const NODE_NAME: String = "TavernCrowd"
## The side room the crowd belongs in; a room without one has no crowd.
const ROOM_ID: String = "tavern"

var spec: HubTavernCrowdSpec = null
var places: Array[Dictionary] = []
## The roles shown, in crew order; one figure each.
var shown_roles: Array[String] = []
## Each shown miner's rank, 0 for none.
var shown_ranks: Array[int] = []
## What each instance was last given as custom data: the role colour, and the
## seat height with the badge's number and the rank (`HubTavernBadges.pack`). Kept here because a headless renderer keeps no instance data.
var customs: PackedColorArray = PackedColorArray()
## The far miners' stand-ins, a child sharing this node's material.
var far: MultiMeshInstance3D = null
## Where the viewer stood, in this node's space, at the last split.
var split_from: Vector3 = Vector3.ZERO
## How many of the shown miners are drawn as full figures and as stand-ins.
var near_count: int = 0
var far_count: int = 0
## The places the last split gave the full figures and the stand-ins, lowest
## first. Which slot draws each is `writes`' own (`near_drawn`, `far_drawn`).
var near_places: PackedInt32Array = PackedInt32Array()
var far_places: PackedInt32Array = PackedInt32Array()
## Where each place's miner is drawn, made once so a split only copies them; only a walker's changes.
var transforms: Array[Transform3D] = []
## Each place's miner in plan as (x, z), for the split's distance test.
var spots: PackedVector2Array = PackedVector2Array()
## The instance writes still to do, spread over frames (#2584).
var writes: HubTavernCrowdWrites = null
## The miners who walk from group to group (#2789).
var walkers: HubTavernWalkers = null
## Each place's own moment (`HubTavernBadges.MOMENTS`): no two in a group share one.
var moments: PackedInt32Array = PackedInt32Array()
## The figures' clock, 0 to 1 over `HubTavernMotionSpec.LOOP_S`.
var clock: float = 0.0


## The crowd for `room`, or null when the room has no tavern or the files do
## not fit it (said once in the log, and the base shows no figures).
static func build(room: HubRoomSpec, layer_bit: int, crowd: HubTavernCrowdSpec = HubTavernCrowdSpec.load_shipped()) -> HubTavernCrowd:
	return HubTavernCrowdBuild.build(room, layer_bit, crowd)


## Shows one figure for each of `roles` (the crew's, in crew order), each in
## its role's uniform and badge with the bars of its rank in `ranks` (none for a
## miner past that list's end), in the places' order. A crew larger than the places or
## the hall's cap is shown up to them; returns how many figures stand in the
## tavern. They are drawn over the next frames (`work`). A crew of another size
## starts with every miner at his own place; the same size walks on.
func seat(roles: Array[String], ranks: Array[int] = []) -> int:
	var count: int = mini(mini(roles.size(), places.size()), spec.hall.max_miners)
	shown_roles = roles.slice(0, count)
	shown_ranks = ranks.slice(0, count)
	shown_ranks.resize(count)
	for i: int in count:
		customs[i] = _look(i)
	_seat_walkers(count)
	for walker: HubTavernWalker in walkers.list:
		customs[walker.home] = _look(walker.home, walker.drawn_gait(walkers.share()))
	split(split_from)
	return count


## Puts every walker back at his own place when the crew is another size.
func _seat_walkers(count: int) -> void:
	var walked: Array[HubTavernWalker] = walkers.list.duplicate()
	if not walkers.start(count):
		return
	for walker: HubTavernWalker in walked:
		_put(walker.home, placed(walker.home), customs[walker.home])


## Runs the walkers' clock on by `delta` seconds with the pilot at `viewer` (in
## this node's space) and draws them where they are; how many instances it wrote.
## The others' movement takes one number for the whole crowd.
func advance(delta: float, viewer: Vector3) -> int:
	if spec.motion.idles():
		clock = fposmod(clock + delta / HubTavernMotionSpec.LOOP_S, 1.0)
		(material_override as ShaderMaterial).set_shader_parameter("clock", clock)
	var set_off: bool = walkers.advance(delta, Vector2(viewer.x, viewer.z))
	var before: int = writes.moved_total
	var share: float = walkers.share()
	for walker: HubTavernWalker in walkers.list:
		var at: Vector2 = walker.drawn_at(share)
		_put(walker.home, _standing_at(walker.home, Vector3(at.x, places[walker.home]["position"].y, at.y), walker.drawn_yaw(share)),
			_look(walker.home, walker.drawn_gait(share)))
	if set_off and far_count > 0:
		split(split_from)  # He may come close now, so he is drawn as a full figure.
	return writes.moved_total - before


## What miner `i`'s instance carries, striding by `gait` (`HubTavernGait.code`).
func _look(i: int, gait: int = 0) -> Color:
	return spec.custom(shown_roles[i], float(places[i]["seat"]), shown_ranks[i], moments[i], gait)


## Draws place `i`'s miner at `to` and looking as `custom` when he does not already.
func _put(i: int, to: Transform3D, custom: Color) -> void:
	if transforms[i] != to or customs[i] != custom:
		transforms[i] = to
		customs[i] = custom
		spots[i] = Vector2(to.origin.x, to.origin.z)
		writes.move(self, i)


## One frame's instance writes (`HubTavernCrowdWrites.step`); how many were written.
func work() -> int:
	return writes.step(self, spec.hall.instances_per_frame)


## Whether every shown miner is drawn where the last split put it.
func settled() -> bool:
	return not writes.pending()


## Writes everything still to write now, for a picture taken at once.
func settle() -> void:
	writes.step(self, (places.size() + 1) * HubTavernCrowdWrites.WRITES_PER_MOVE)


## Decides again which shown miners are full figures and which stand-ins, seen
## from `viewer` in this node's space (`HubTavernCrowdSplit`); `work` draws it.
func split(viewer: Vector3) -> void:
	HubTavernCrowdSplit.split(self, viewer)


func _process(delta: float) -> void:
	ViewPartTimes.begin()
	follow_viewer(delta)
	ViewPartTimes.lap(&"tavern_crowd")


## Builds what is left of the crowd, walks the walkers, then keeps the near figures round the pilot.
func follow_viewer(delta: float) -> void:
	if not settled():
		work()  # Hidden or not: the base opens under a cover (#2584).
	var camera: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	if camera == null or not is_visible_in_tree() or shown_roles.is_empty():
		return
	var viewer: Vector3 = to_local(camera.global_position)
	advance(delta, viewer)
	if Vector2(viewer.x - split_from.x, viewer.z - split_from.z).length() >= spec.hall.reload_step:
		split(viewer)


## The draw calls the crowd costs at any size: the near figures and the stand-ins.
func draw_calls() -> int:
	var count: int = 1
	for child: Node in get_children():
		if child is MultiMeshInstance3D or child is MeshInstance3D:
			count += 1
	return count


func shown() -> int:
	return shown_roles.size()


## Figure `i` at his own place, turned and scaled.
func placed(i: int) -> Transform3D:
	return _standing_at(i, places[i]["position"], float(places[i]["yaw"]))


func _standing_at(i: int, at: Vector3, yaw: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * float(places[i]["scale"])), at)
