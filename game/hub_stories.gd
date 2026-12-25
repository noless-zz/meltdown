class_name HubStories
extends RefCounted

## Shows a rescued miner's short story at the home base when the pilot points
## at him or stands close to him (#2939, after #2938; CRW-5, CMF-3, CMF-8).
## Beside `hub_wiring.gd`, which hands it the profile when the base opens and
## calls `follow` each frame: the stories are `meta/`'s and the sign `view/`'s,
## and neither may know the other.
##
## Pointing wins over standing close. The aim or the pilot must rest a moment
## first (`HubStoryLook`), so a sweep over a crowd and a walk through it show
## nothing. No story shows while a station is in use or pointed at, or while the
## view is covered or paused. It works the same on every preset and never moves
## the view; it writes no profile or simulation state (ARC-3, MP-2).

var sign: HubStorySign = null
var finder: HubTavernFinder = null
## Each shown miner's story, in crew order; "" for one without.
var told: Array[String] = []
## The miner whose story shows, or `HubTavernFinder.NOBODY`.
var shown: int = HubTavernFinder.NOBODY

var _crowd: HubTavernCrowd = null
var _place: HubStoryPlace = null
var _look: HubStoryLook = null
## The miner asked for now, whether by pointing, and for how long.
var _asked: int = HubTavernFinder.NOBODY
var _pointing: bool = false
var _since: float = 0.0


## The stories of `room`'s tavern, with their sign hung in it; null without a crowd.
static func for_room(room: HubRoom, look: HubStoryLook = HubStoryLook.load_file()) -> HubStories:
	if room == null or room.crowd == null:
		return null
	var stories: HubStories = HubStories.new()
	for side: Dictionary in room.spec.side_rooms:
		if side["id"] == HubTavernCrowd.ROOM_ID:
			stories.finder = HubTavernFinder.new(room.crowd, HubTavernSight.new(room.spec, side))
	stories._crowd = room.crowd
	stories._place = HubStoryPlace.new(stories.finder.sight)
	stories._look = look
	stories.sign = HubStorySign.new(look, HubRoom.LAYER_BIT)
	room.add_child(stories.sign)
	return stories


## The base opens on `profile`'s crew: works out who tells what, once, since it
## takes some milliseconds for a full hall.
func open(profile: Profile, roles: CrewRoles) -> void:
	hide()
	var stories: CrewStories = CrewStories.shipped(roles)
	if stories.error != "":
		print("%s the miners tell no stories: %s" % [HubWiringBase.LOG_PREFIX, stories.error])
	told = stories.of_crew(profile)


func hide() -> void:
	shown = HubTavernFinder.NOBODY
	_asked = HubTavernFinder.NOBODY
	_since = 0.0
	sign.visible = false


## One frame of `seconds` with the pilot's eye and aim in the room's space.
## `aim` is null when the hand is not tracked or means a station.
func follow(eye: Transform3D, aim: Variant, seconds: float) -> void:
	var asked: int = HubTavernFinder.NOBODY
	var held: int = _asked
	if aim is Transform3D:
		var hand: Transform3D = aim
		asked = _with_story(finder.pointed(hand.origin, -hand.basis.z, eye.origin, _look.point_reach_m, held))
	var pointing: bool = asked != HubTavernFinder.NOBODY
	if not pointing:
		asked = _with_story(finder.near(eye.origin, -eye.basis.z, _look.near_m, _look.near_cone_deg, held))
	if asked == HubTavernFinder.NOBODY:
		hide()
		return
	_since = _since + seconds if asked == _asked and (pointing == _pointing or shown == asked) else 0.0
	_asked = asked
	_pointing = pointing
	if shown != asked:
		sign.visible = false
		shown = HubTavernFinder.NOBODY
		if _since < (_look.point_after_s if pointing else _look.near_after_s):
			return
		sign.say(told[asked])
		_place.start()
	shown = asked
	var placed: Variant = _place.find(eye.origin, _crowd.spots[asked], _look.height_m, _look.gap_m, sign.half_at_a_metre())
	if placed == null:
		sign.visible = false  # No place for it is seen from here; still asked for.
	else:
		sign.hang(placed, eye.origin, finder.chest(asked))


func _with_story(miner: int) -> int:
	return miner if miner >= 0 and miner < told.size() and told[miner] != "" else HubTavernFinder.NOBODY
