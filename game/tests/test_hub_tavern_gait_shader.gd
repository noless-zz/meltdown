extends RefCounted

## The walkers' gait is written twice, in `hub_tavern_figure.gdshader`, which
## draws it, and in `HubTavernGait`, which the tests measure (#2836, CRW-2,
## DEV-6). Nothing headless runs a shader, so here the shader's own gait functions
## are read out of its file, put into GDScript line by line, and compared with
## `HubTavernGait`'s round the whole stride. A number or a sign changed in only one
## of the two fails, and so does a shader line this file cannot read.

const FIGURE_SHADER: String = "res://view/hub_tavern_figure.gdshader"
const FUNCTIONS: Array[String] = ["gait_leg", "gait_dip", "gait_foot", "gait_knee"]
const STEPS: int = 400
const PACES: Array[float] = [1.0, 3.0 / 7.0]
const CLOSE_M: float = 0.00001
const TYPES: Dictionary[String, String] = {"float": "float", "vec2": "Vector2"}
## What the shading language has and GDScript lacks.
const PRELUDE: String = """extends RefCounted
func fract(x: float) -> float: return x - floorf(x)
func mix(a: float, b: float, share: float) -> float: return lerpf(a, b, share)
func distance(a: Vector2, b: Vector2) -> float: return a.distance_to(b)
"""


func test_the_shader_and_the_gait_are_the_same_all_round_the_stride() -> String:
	return _difference(FileAccess.get_file_as_string(FIGURE_SHADER))


## Each fault is put in the shader's text alone.
func test_a_number_changed_in_the_shader_alone_is_caught() -> String:
	var shader: String = FileAccess.get_file_as_string(FIGURE_SHADER)
	var faults: Dictionary[String, String] = {
		"* stride_m * pace, 0.0)": "* stride_m * 1.05 * pace, 0.0)",
		"* stride_m, sin(": "* stride_m * 1.05, sin(",
		"* foot_lift_m)": "* foot_lift_m * 1.1)",
		"stride_down * 0.5": "stride_down * 0.45",
		"0.0 : 0.5)": "0.0 : 0.45)",
		"return step_dip_m *": "return 0.9 * step_dip_m *",
		"vec2(-along.y, along.x)": "vec2(along.y, -along.x)",
	}
	for right: String in faults:
		if shader.count(right) != 1:
			return "the shader holds \"%s\" %d times, not once: put this fault in anew" % [right, shader.count(right)]
		if _difference(shader.replace(right, faults[right])) == "":
			return "\"%s\" in the shader alone is not noticed" % faults[right]
	return ""


## The functions compared are the ones that move the legs.
func test_the_drawn_legs_use_the_compared_functions() -> String:
	var shader: String = FileAccess.get_file_as_string(FIGURE_SHADER)
	var drawing: String = shader.substr(shader.find("void vertex()"))
	for line: String in ["gait_leg(phase, VERTEX.x)", "hip_m - gait_dip(phase, pace)", "gait_foot(leg, pace)",
			"gait_knee(hip, foot, thigh_m, shin_m)"]:
		if not drawing.contains(line):
			return "the figure is drawn without \"%s\"" % line
	return ""


## Where `shader`'s gait first differs from `HubTavernGait`'s with the shipped numbers, or "".
static func _difference(shader: String) -> String:
	var spec: HubTavernCrowdSpec = HubTavernCrowdSpec.load_shipped()
	var motion: HubTavernMotionSpec = spec.motion
	var made: Variant = _as_script(shader, motion.uniforms)
	if made is String:
		return made
	var drawn: RefCounted = made
	var shin: float = spec.hip - spec.thigh
	for pace: float in PACES:
		for i: int in STEPS:
			var phase: float = float(i) / float(STEPS)
			var dip: float = HubTavernGait.dip(phase, pace, motion)
			if absf(float(drawn.call("gait_dip", phase, pace)) - dip) > CLOSE_M:
				return "at %.3f the shader sinks him %s m, not %s" % [phase, drawn.call("gait_dip", phase, pace), dip]
			for side: int in [-1, 1]:
				var leg: float = HubTavernGait.leg(phase, side)
				if absf(float(drawn.call("gait_leg", phase, float(side))) - leg) > CLOSE_M:
					return "at %.3f the shader's leg %d is at %s, not %s" % [phase, side,
						drawn.call("gait_leg", phase, float(side)), leg]
				var foot: Vector2 = HubTavernGait.foot(leg, pace, motion)
				var drawn_foot: Vector2 = drawn.call("gait_foot", leg, pace)
				if drawn_foot.distance_to(foot) > CLOSE_M:
					return "at %.3f the shader's foot %d is at %s, not %s" % [phase, side, drawn_foot, foot]
				var hip: Vector2 = Vector2(0.0, spec.hip - dip)
				var knee: Vector2 = HubTavernGait.knee(hip, foot, spec.thigh, shin)
				var drawn_knee: Vector2 = drawn.call("gait_knee", hip, foot, spec.thigh, shin)
				if drawn_knee.distance_to(knee) > CLOSE_M:
					return "at %.3f the shader's knee %d is at %s, not %s" % [phase, side, drawn_knee, knee]
	return ""


## An object with `shader`'s `FUNCTIONS` as methods and `uniforms` as its
## variables, or what could not be read.
static func _as_script(shader: String, uniforms: Dictionary[String, float]) -> Variant:
	var source: String = PRELUDE
	for uniform_name: String in uniforms:
		source += "var %s: float = %s\n" % [uniform_name, var_to_str(uniforms[uniform_name])]
	for function: String in FUNCTIONS:
		var body: Variant = _function(shader, function)
		if body == null:
			return "the shader has no readable function %s" % function
		source += body
	var script: GDScript = GDScript.new()
	script.source_code = source
	if script.reload() != OK:
		return "the shader's gait does not read as GDScript:\n%s" % source
	return script.new()


## `function` of `shader` in GDScript, or null when it is not there.
static func _function(shader: String, function: String) -> Variant:
	var head: RegExMatch = RegEx.create_from_string("(?m)^(float|vec2) %s\\((.*)\\) \\{$" % function).search(shader)
	if head == null:
		return null
	var arguments: PackedStringArray = PackedStringArray()
	for argument: String in head.get_string(2).split(", "):
		arguments.append("%s: %s" % [argument.get_slice(" ", 1), TYPES[argument.get_slice(" ", 0)]])
	var lines: String = "func %s(%s) -> %s:\n" % [function, ", ".join(arguments), TYPES[head.get_string(1)]]
	for line: String in shader.substr(head.get_end() + 1).split("\n"):
		if line == "}":
			return lines
		if line.strip_edges() != "}":
			lines += _line(line) + "\n"
	return null


static func _line(line: String) -> String:
	var made: String = RegEx.create_from_string("^(\\t+)if \\((.*)\\) \\{$").sub(line, "$1if $2:")
	made = RegEx.create_from_string("^(\\t+)float (\\w+) = ").sub(made, "$1var $2: float = ")
	made = RegEx.create_from_string("^(\\t+)vec2 (\\w+) = ").sub(made, "$1var $2: Vector2 = ")
	made = RegEx.create_from_string("\\(([^()?]+) \\? ([^():]+) : ([^()]+)\\)").sub(made, "($2 if $1 else $3)", true)
	return made.replace("vec2(", "Vector2(").trim_suffix(";")
