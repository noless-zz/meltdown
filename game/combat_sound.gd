class_name CombatSound
extends RefCounted

## The sound side of `CombatWiring` (#1817): the positional cues (#1290), the
## room's reverb (#1291), the robots' looping voices (#1363) and the adaptive
## music (#1303). Split out so `combat_wiring.gd` stays under its size limit.
##
## Like `CombatWiring` it sits beside `main.gd`, because it reads the `net/`
## session, and it reads only `LocalSession`'s copies: it never writes
## simulation state (MP-2).
##
## While a pilot who is out watches a teammate, the mine is heard from that ship
## (#3200, AUD-1, record 0029): `WatchEye` says so, asked afresh each frame, so
## however the watching ends the ears are on the pilot's head on that same frame.

## The positional sound cues (#1290), under the world once `attach` has run.
var sound_cues: SoundCues = null
## The reverb of the room the ship is in (#1291), on the bus the cues play on.
var room_reverb: RoomReverb = null
## The robots' looping voices (#1363), beside the cues once `attach` has run.
var robot_voices: RobotVoices = null
## The adaptive music (#1303), beside the cues once `attach` has run.
var music: MusicWiring = MusicWiring.new()
## Every ship and the events to hear, taken once a frame (#2742).
var ships: ShipSoundFeed = ShipSoundFeed.new()
## True from `update_music` taking this frame's `ships` until `feed` hears them.
var _ships_taken: bool = false
var _sound_sim: Sim = null
## The ship the mine was heard from last frame, -1 for the pilot's own.
var _heard_ship: int = -1
var _camera: Node3D = null
## How much quieter the mine is while a teammate is watched, dB; read when first needed.
var _watched_quieter_db: float = -1.0
## The tick last heard, so a frame with no new tick does nothing (#2411).
var _heard_tick: int = -1
## Times the cues, reverb and voices were fed; read by tests.
var fed: int = 0


## Puts the reverb, the cues, the voices and the music under `world`, in that
## order, as `CombatWiring.attach` always did.
func attach(world: Node3D) -> void:
	_camera = world.get_node_or_null("XRRig/Camera") as Node3D
	room_reverb = RoomReverb.new()
	room_reverb.ensure_bus()
	world.add_child(room_reverb)
	sound_cues = SoundCues.new()
	world.add_child(sound_cues)
	robot_voices = RobotVoices.new()
	robot_voices.ensure_bus()
	world.add_child(robot_voices)
	music.attach(world)


## Takes this frame's ships and events (#2742), then moves the music, the
## engines and the room tones on (#1303). Call it once a frame, before `feed`.
func update_music(session: LocalSession, hub_open: bool, seconds: float) -> void:
	place_ears()
	if session != null:
		ships.take(session)
		_ships_taken = true
	music.update(session, hub_open, seconds, ships)


## Plays the cues of the session's last advance (#1290), each at the ship it
## happened to (#2742, `ShipSoundFeed`). A new simulation is a
## new level, so the old one's bolts are forgotten rather than heard ending,
## and its first room's reverb is heard at once (#1291). The robots' voices
## follow the robots after the advance (#1363), and stop with the old level.
func feed(session: LocalSession) -> void:
	if sound_cues == null:
		return
	if not _ships_taken:
		ships.take(session)  # Fed without `update_music` (a test, a check): take them here.
	_ships_taken = false
	if session.sim != _sound_sim:
		sound_cues.reset()
		room_reverb.reset()
		robot_voices.reset()
		_sound_sim = session.sim
		_heard_tick = -1
	# Between ticks (a 72 or 90 Hz frame on a 60 Hz tick) there is no event and
	# nothing moved: the cues, reverb and voices stay as the last tick left them.
	if session.sim.tick == _heard_tick and session.ticks_last_advance == 0:
		return
	_heard_tick = session.sim.tick
	fed += 1
	var ears: Vector3 = WatchEye.heard_at(session.current_ship().position)
	room_reverb.follow(session.sim.walls, ears, session.sim.tick)
	sound_cues.feed(ships.cue_events(), session.current_projectiles(), ships.fleet, ships.cue_claims())
	robot_voices.follow(session.current_robots(), ears, session.sim.walls)


## Puts the ears on the watched ship, or back on the pilot's head, and the mine as
## loud as it is heard there. In another ship its room's echo is heard at once.
func place_ears() -> void:
	var ship: int = WatchEye.heard_ship()
	var listener: HeadListener = HeadListener.on(_camera) if is_instance_valid(_camera) else null
	if listener != null:
		if ship >= 0:
			listener.hear_from(WatchEye.ears())
		else:
			listener.hear_from_head()
	if ship >= 0 and _watched_quieter_db < 0.0:
		_watched_quieter_db = WatchRules.load_file()["mine_quieter_db"]
	var quieter_db: float = _watched_quieter_db if ship >= 0 else 0.0
	RoomReverb.quieten_mine(quieter_db)
	if music.room_tones != null:
		music.room_tones.quieter_db = quieter_db
	if ship == _heard_ship:
		return
	_heard_ship = ship
	_heard_tick = -1  # Heard from there on this frame, also between two ticks.
	if room_reverb != null:
		room_reverb.reset()
