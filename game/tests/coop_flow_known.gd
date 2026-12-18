class_name CoopFlowKnown
extends RefCounted

## Checks of the co-op flow checker (#2697) that fail today because of an
## open bug, each with the issue that fixes it. A marked check that fails is
## printed as KNOWN and passes, so CI stays green while the bug is open; a
## marked check that passes fails, so the fix also takes its mark out here.

const MARKS: Dictionary[String, int] = {
	# View and xr code feels ship 0, the host, on every headset.
	"feel.joiner.own_missed": 2698,
	"feel.joiner.other_felt": 2698,
}


## "" when check `name` came out as its mark says, or why not. `problem` is
## why the check failed, or "" when it passed.
static func verdict(name: String, problem: String) -> String:
	var issue: int = MARKS.get(name, 0)
	if problem == "":
		if issue != 0:
			return "%s passes now: take its #%d mark out of coop_flow_known.gd" % [name, issue]
		return ""
	if issue != 0:
		print("KNOWN #%d %s: %s" % [issue, name, problem])
		return ""
	return "%s: %s" % [name, problem]


## Every `verdict` that is not "", joined.
static func verdicts(results: Dictionary) -> String:
	var wrong: Array[String] = []
	for name: String in results:
		var why: String = verdict(name, results[name])
		if why != "":
			wrong.append(why)
	return "; ".join(wrong)
