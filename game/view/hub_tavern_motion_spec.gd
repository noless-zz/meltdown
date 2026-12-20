class_name HubTavernMotionSpec
extends RefCounted

## The `motion` block of `res://view/hub_tavern_crowd.json` (#2790, part of
## #2521 and #2520; CRW-1, CRW-2, ARC-4): how the tavern's figures move in place,
## made by `hub_tavern_figure.gdshader` alone. With `stride_m`, `sway_m` and
## `look_deg` 0 the figures draw as still ones.
##
## - `stride_m`: the ground a walker covers in two steps (`HubTavernGait`), 0 for legs
##   that do not move. `stride_down`: the share of it each foot is on the floor.
##   `foot_lift_m`: how high a foot passes. `step_dip_m`: how far he sinks between steps.
##   `stride_ease_s`: how long he takes into a stride and out of it.
## - `arm_swing_deg`: how far an arm swings each way. The arms are the upper body
##   past `arm_from_m` to either side, hung at `shoulder_m`.
## - `sway_m`: how far a miner who does not walk shifts his weight to either side,
##   once there and back in `sway_s`.
## - `look_deg`: the farthest he turns his head, what is above `neck_m`, once in `look_s`.
##
## The times are of the crowd's own clock, which wraps every `LOOP_S`: each is
## taken as the nearest that goes into it a whole number of times, so the wrap does not show.

const LOOP_S: float = 600.0
const RANGES: Dictionary = {
	"stride_m": [0.0, 2.5], "stride_down": [0.5, 0.8], "foot_lift_m": [0.0, 0.3], "step_dip_m": [0.0, 0.1],
	"stride_ease_s": [0.05, 1.0], "arm_swing_deg": [0.0, 60.0], "arm_from_m": [0.1, 1.0], "shoulder_m": [0.5, 2.0],
	"sway_m": [0.0, 0.1], "sway_s": [2.0, 120.0], "look_deg": [0.0, 80.0], "look_s": [4.0, 300.0], "neck_m": [0.5, 2.0],
}

var stride: float = 0.0
var stride_down: float = 0.6
var foot_lift: float = 0.0
var step_dip: float = 0.0
var stride_ease: float = 0.2
## What the shader is told, by uniform; a figure not given them stands still.
var uniforms: Dictionary[String, float] = {}


## Reads `raw`; returns why it was refused, or "".
func read(raw: Variant) -> String:
	var keys: Array[String] = []
	keys.assign(RANGES.keys())
	var problem: String = HubTavernCrowdSpec._unknown_or_missing(raw, keys, "motion.")
	for key: String in keys:
		problem = problem if problem != "" else MinerLook.check_number("motion." + key, raw[key], RANGES[key])
	if problem != "":
		return problem
	stride = float(raw["stride_m"])
	stride_down = float(raw["stride_down"])
	foot_lift = float(raw["foot_lift_m"])
	step_dip = float(raw["step_dip_m"])
	stride_ease = float(raw["stride_ease_s"])
	for key: String in ["stride_m", "stride_down", "foot_lift_m", "step_dip_m", "arm_from_m", "shoulder_m", "sway_m", "neck_m"]:
		uniforms[key] = float(raw[key])
	uniforms["arm_swing"] = deg_to_rad(float(raw["arm_swing_deg"]))
	uniforms["look_turn"] = deg_to_rad(float(raw["look_deg"]))
	uniforms["sway_cycles"] = roundf(LOOP_S / float(raw["sway_s"]))
	uniforms["look_cycles"] = roundf(LOOP_S / float(raw["look_s"]))
	return ""


func dress(material: ShaderMaterial) -> void:
	for uniform_name: String in uniforms:
		material.set_shader_parameter(uniform_name, uniforms[uniform_name])


## Whether a miner who only stands or sits moves at all.
func idles() -> bool:
	return uniforms["sway_m"] > 0.0 or uniforms["look_turn"] > 0.0
