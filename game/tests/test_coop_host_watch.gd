extends RefCounted

## The results a co-op client keeps while it watches its host (#2304): the
## newest of this run only, and nothing once the run has ended here.

const RUN_SEED: int = 4032


func test_only_newer_results_of_the_same_run_are_kept() -> String:
	var watch: CoopHostWatch = CoopHostWatch.new()
	var one: CoopResults = _results(RUN_SEED, 1)
	var two: CoopResults = _results(RUN_SEED, 2)
	if watch.take_results(two.message()) != "":
		return "the first results were refused"
	if watch.take_results(one.message()) == "":
		return "older results replaced newer ones"
	if watch.take_results(_results(RUN_SEED + 1, 3).message()) == "":
		return "results of another run were taken"
	if watch.take_results(PackedByteArray([CoopLobbyMessages.RESULTS, 1])) == "":
		return "a cut message was taken"
	return "" if watch.results.escapes.size() == 2 else "holds %d escapes, not 2" % watch.results.escapes.size()


func test_the_escapes_are_handed_out_once() -> String:
	var watch: CoopHostWatch = CoopHostWatch.new()
	watch.take_results(_results(RUN_SEED, 2).message())
	var first: Dictionary = watch.end(2)
	if first.get("run_seed", 0) != RUN_SEED or (first.get("escapes", []) as Array).size() != 2:
		return "the first end gave %s" % first
	if not watch.end(2).is_empty():
		return "a second end gave escapes again"
	return "" if watch.take_results(_results(RUN_SEED, 3).message()) != "" else "results were taken after the end"


func test_an_end_without_results_banks_nothing() -> String:
	var out: Dictionary = CoopHostWatch.new().end(2)
	return "" if (out.get("escapes", [1]) as Array).is_empty() else "an end with no results gave %s" % out


func _results(run_seed: int, escapes: int) -> CoopResults:
	var results: CoopResults = CoopResults.new(run_seed)
	for level: int in escapes:
		results.record_escape(level, {"scrap_plate": 1}, 0, [1, 2])
	return results
