class_name CombatSound
extends RefCounted

## The sound side of `CombatWiring` (#1817): the positional cues (#1290), the
## room's reverb (#1291), the robots' looping voices (#1363) and the adaptive
## music (#1303). Split out so `combat_wiring.gd` stays under its size limit.
##
## Like `CombatWiring` it sits beside `main.gd`, because it reads the `net/`
## session, and it reads only `LocalSession`'s copies: it never writes
## simulation state (MP-2).

## The positional sound cues (#1290), under the world once `attach` has run.
var sound_cues: SoundCues = null
## The reverb of the room the ship is in (#1291), on the bus the cues play on.
var room_reverb: RoomReverb = null
## The robots' looping voices (#1363), beside the cues once `attach` has run.
var robot_voices: RobotVoices = null
## The adaptive music (#1303), beside the cues once `attach` has run.
var music: MusicWiring = MusicWiring.new()
var _sound_sim: Sim = null
## The tick last heard, so a frame with no new tick does nothing (#2411).
var _heard_tick: int = -1
## Times the cues, reverb and voices were fed; read by tests.
var fed: int = 0


## Puts the reverb, the cues, the voices and the music under `world`, in that
## order, as `CombatWiring.attach` always did.
func attach(world: Node3D) -> void:
	room_reverb = RoomReverb.new()
	room_reverb.ensure_bus()
	world.add_child(room_reverb)
	sound_cues = SoundCues.new()
	world.add_child(sound_cues)
	robot_voices = RobotVoices.new()
	robot_voices.ensure_bus()
	world.add_child(robot_voices)
	music.attach(world)


## Plays the cues of the session's last advance (#1290). A new simulation is a
## new level, so the old one's bolts are forgotten rather than heard ending,
## and its first room's reverb is heard at once (#1291). The robots' voices
## follow the robots after the advance (#1363), and stop with the old level.
func feed(session: LocalSession) -> void:
	if sound_cues == null:
		return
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
	room_reverb.follow(session.sim.walls, session.current_ship().position, session.sim.tick)
	sound_cues.feed(session.frame_events(), session.current_projectiles(),
		[session.current_ship()] as Array[ShipState])
	robot_voices.follow(session.current_robots(), session.current_ship().position, session.sim.walls)
