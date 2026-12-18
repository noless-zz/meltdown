class_name RemarkRecord
extends RefCounted

## One spoken remark made during a run (#2548, DEV-7): the clip and picture
## file names (in the folder of `RemarkStore`) and where he was: the mine
## seed, the level, the place, the run time and the build. A clip or picture
## that could not be kept has "" and says why in its note, so a remark is
## never lost because the microphone or the eye image was missing.
##
## Plain data written by the view side; nothing here reads or writes the
## simulation (ARC-3).

## Keys in the saved JSON, in the order they are written.
const KEYS: Array[String] = ["time", "clip", "clip_note", "picture", "picture_note", "seed",
	"level", "place", "position", "tick", "run_seconds", "build", "coop"]

## When it was made, UTC, ISO 8601 with a `Z`.
var time: String = ""
## The WAV file name, or "" with `clip_note` saying why there is none.
var clip: String = ""
var clip_note: String = ""
## The PNG file name, or "" with `picture_note` saying why there is none.
var picture: String = ""
var picture_note: String = ""
## The mine's seed (`Sim.run_seed`), saved as text so no digit is lost in JSON.
var mine_seed: int = 0
## The level flown: the run's level number and source, or the launch's source.
var level: String = ""
## Where the pilot sat (`DevMenuPlaces`: mine, base, shaft or end).
var place: String = ""
## The ship's position in the mine, metres, rounded to a decimetre.
var position: Vector3 = Vector3.ZERO
## The simulation tick, and the same as seconds of the level flown so far (to the ms).
var tick: int = 0
var run_seconds: float = 0.0
## The build's commit (`BuildInfo.commit`).
var build: String = ""
## True when the remark was made in a co-op game.
var coop: bool = false


func to_dict() -> Dictionary:
	return {
		"time": time, "clip": clip, "clip_note": clip_note, "picture": picture,
		"picture_note": picture_note, "seed": str(mine_seed), "level": level, "place": place,
		"position": [position.x, position.y, position.z], "tick": tick,
		"run_seconds": run_seconds, "build": build, "coop": coop,
	}


## A record from saved `data`, or null when a key is missing or of the wrong kind.
static func from_dict(data: Dictionary) -> RemarkRecord:
	for key: String in KEYS:
		if not data.has(key):
			return null
	var at: Variant = data["position"]
	if not at is Array or (at as Array).size() != 3:
		return null
	for text_key: String in ["time", "clip", "clip_note", "picture", "picture_note", "level", "place", "build"]:
		if not data[text_key] is String:
			return null
	if not data["coop"] is bool:
		return null
	if not data["seed"] is String or not str(data["seed"]).is_valid_int():
		return null
	for number_key: String in ["tick", "run_seconds"]:
		if not (data[number_key] is int or data[number_key] is float):
			return null
	var record: RemarkRecord = RemarkRecord.new()
	record.time = data["time"]
	record.clip = data["clip"]
	record.clip_note = data["clip_note"]
	record.picture = data["picture"]
	record.picture_note = data["picture_note"]
	record.mine_seed = str(data["seed"]).to_int()
	record.level = data["level"]
	record.place = data["place"]
	record.position = Vector3(float(at[0]), float(at[1]), float(at[2]))
	record.tick = int(data["tick"])
	record.run_seconds = float(data["run_seconds"])
	record.build = data["build"]
	record.coop = data["coop"]
	return record
