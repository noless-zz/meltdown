class_name ComponentSource
extends RefCounted

## One place a component kind comes from in a run (#1540, CRF-1, CRF-7): a
## robot type's drop-table line, or the reactor's grant. Built and listed by
## `ComponentSources`.

## A robot type drops it when destroyed.
const ROBOT: String = "robot"
## The reactor grants it when destroyed.
const REACTOR: String = "reactor"

## `ROBOT` or `REACTOR`.
var kind: String = ROBOT
## The robot type id; "" for the reactor.
var robot_id: String = ""
## The robot's shown name (`RobotDef.display_name`); "" for the reactor or a
## robot file without one.
var robot_name: String = ""
## First run depth this source can be met at; 1 is a run's first level.
var first_level: int = 1
## The drop line's chance before shaft weights; 1.0 for the reactor.
var chance: float = 1.0
## Fewest and most given at `first_level`.
var count_min: int = 1
var count_max: int = 1
## More for each level below `first_level`; 0 for a robot.
var per_level: int = 0
