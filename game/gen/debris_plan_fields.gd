class_name DebrisPlanFields
extends RefCounted

## The constants and fields of `DebrisPlan`, moved here unchanged (#2127) so
## that `debris_plan.gd` keeps the placing and stays under the line limit as
## new mine themes (GEN-4) add debris kinds. `DebrisPlanFile` fills these
## fields; `DebrisPlan` extends this, so every name still reads as
## `DebrisPlan.X`.

const KEYS: Array[String] = ["count", "radius", "after_seconds", "min_start_distance",
		"min_reactor_distance", "min_robot_distance", "latest_fall_fraction"]
## The optional `doors` section (#462), read by `DebrisDoors`; without it no doors.
const DOORS_KEY: String = "doors"
## The optional `fires` section (#497), read by `DebrisFires`; without it no fire.
const FIRES_KEY: String = "fires"
## The optional `caveins` section (#514), read by `DebrisCaveins`; without it none.
const CAVEINS_KEY: String = "caveins"
## Largest radius an entry may have, metres: a cave-in, not a wall of rock.
const MAX_RADIUS_M: float = 20.0
## Latest an entry may fall, seconds after the reactor dies.
const MAX_AFTER_SECONDS: float = 3600.0
## Furthest a distance key may be, metres: far beyond any level.
const MAX_DISTANCE_M: float = 10000.0
## Bounds of `latest_fall_fraction`: below a tenth every rock falls at once.
const MIN_FALL_FRACTION: float = 0.1
const MAX_FALL_FRACTION: float = 1.0
## Draws of a spot for one entry before the placing gives up.
const TRIES: int = 64

var min_count: int = 0
var max_count: int = 0
var min_radius_mm: int = 1
var max_radius_mm: int = 1
var min_after_ticks: int = 1
var max_after_ticks: int = 1
var min_start_distance_mm: int = 0
var min_reactor_distance_mm: int = 0
var min_robot_distance_mm: int = 0
var latest_fall_fraction: float = 1.0
## Blast doors to place after the spheres (#462), or null without a section.
var doors: DebrisDoors = null
## Fires to place after the trimming (#497), or null without a section.
var fires: DebrisFires = null
## Cave-ins to place after the doors' trimming (#514), or null without a section.
var caveins: DebrisCaveins = null
## Whose `escape_speed_mps` and `escape_margin` the escape with debris fallen
## must keep (#493). The defaults are `validator.json`'s; `SeedLevel` hands over
## the file it read, so the placing and the check that follows agree. Null
## leaves the entries as drawn, for tests that compare.
var escape_validator: LevelValidator = LevelValidator.new()
## Set by `parse_json` when the text was rejected; empty otherwise.
var error: String = ""
