#!/usr/bin/env bash
# Checks the skin workbench window's Run, tools/skin_window_model.py (#2200, SKN-5,
# DEV-10), against the stand-in ComfyUI (fixtures/skin_workbench/standin.py), side
# by side with tools/skin_workbench.py run as a terminal runs it: one slot gives the
# same image, progress lines (seconds aside) and jobs; every slot saves every slot;
# with nothing answering, an unknown model or a failed job the run returns the
# command line's own Stopped line; a run with a recipe sends the same jobs as
# --recipe <id> --slot <slot>. Needs python3 (3.10 or later); no tkinter, no GPU.
# Usage: tools/test_skin_window_run.sh
set -euo pipefail

tools="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
helpers="$tools/fixtures/skin_window"
failures=0
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
export PYTHONDONTWRITEBYTECODE=1

pass() {
	echo "ok   $1"
}

fail() {
	echo "FAIL $1" >&2
	echo "$output" >&2
	failures=$((failures + 1))
}

# Runs the Python on stdin with argv [work, tools, helpers].
check() {
	local label="$1"
	status=0
	output="$(python3 - "$work" "$tools" "$helpers" 2>&1)" || status=$?
	if [ "$status" -eq 0 ]; then pass "$label"; else fail "$label"; fi
}

check "Run one slot: the same image, progress lines and jobs as the command line" <<'PY'
import os, sys
sys.path.insert(0, sys.argv[3])
import bench, skin_window_model as model
server, port, log = bench.start("one")
try:
	settings = bench.settings("one", port)
	code, cli = bench.terminal(["--settings", settings, "--slots", bench.SLOTS, "--slot", "cockpit", "--seed", "7", "rock1"])
	assert code == 0, cli
	cli_jobs = open(log).read().splitlines()
	picture = os.path.join(bench.WORK, "one", "rock1_images", "cockpit.albedo.png")
	cli_picture = open(picture, "rb").read()
	os.remove(picture)
	heard = []
	argv = model.run_argv("rock1", model.NO_RECIPE, "cockpit", 7, settings, bench.SLOTS)
	assert model.run_slots(argv, heard.append) == (0, ""), heard
	assert bench.timeless(heard) == bench.timeless(cli), (heard, cli)
	assert open(log).read().splitlines() == cli_jobs * 2, "the window sent other jobs than the command line"
	steps = [model.progress_status(line) for line in heard if model.progress_status(line)]
	assert steps == ["cockpit: 1/3 picture", "cockpit: 2/3 joining the edges", "cockpit: 3/3 finishing the joins", "cockpit: saved"], steps
	assert [model.saved_slot(line) for line in heard if model.saved_slot(line)] == ["cockpit"]
	images = model.slot_images("rock1", os.path.join(bench.WORK, "one"), model.slot_targets(bench.SLOTS))
	assert list(images) == ["cockpit"] and open(images["cockpit"], "rb").read() == cli_picture, images
	every = []
	assert model.run_slots(model.run_argv("rock2", model.NO_RECIPE, "", 3, settings, bench.SLOTS), every.append)[0] == 0
	assert sorted(model.saved_slot(line) for line in every if model.saved_slot(line)) == sorted(model.slot_targets(bench.SLOTS))
finally:
	server.kill()
PY

check "Run fails with the command line's own line: nothing answers, unknown model, failed job" <<'PY'
import sys
sys.path.insert(0, sys.argv[3])
import bench, skin_window_model as model

def both(name, server_options, expected, stop_first=False):
	"""Runs the command line, then the window, each against a fresh stand-in started the same way."""
	results = []
	for who in ("terminal", "window"):
		server, port, log = bench.start(name + who, *server_options)
		try:
			if stop_first:
				server.kill()
				server.wait()
			settings = bench.settings(name + who, port)
			if who == "terminal":
				code, cli = bench.terminal(["--settings", settings, "--slots", bench.SLOTS, "--slot", "cockpit", "rock1"])
				stopped = [line for line in cli if line.startswith("Stopped")]
				assert code == 1 and stopped, cli
				results.append(stopped[0].replace(settings, "<settings>").replace(str(port), "<port>"))
			else:
				code, problem = model.run_slots(model.run_argv("rock1", model.NO_RECIPE, "cockpit", None, settings, bench.SLOTS), lambda line: None)
				assert code == 1, problem
				results.append(problem.replace(settings, "<settings>").replace(str(port), "<port>"))
		finally:
			server.kill()
	assert results[0] == results[1] and expected in results[1], results
	assert "\n" not in results[1]

both("nothing", [], "Stopped: Nothing answers at", stop_first=True)
both("model", ["--models", "other.safetensors"], 'ComfyUI has no model "sd_xl_base_1.0.safetensors"')
both("failed", ["--fail-at", "1"], "Stopped at cockpit: The cockpit picture job failed")
assert model.run_slots(model.run_argv("bad name", model.NO_RECIPE, ""), lambda line: None) == (
	1, "Stopped: the pack name may hold only letters, digits, _ and -: bad name")
assert model.problem_line(["Pack p refused, nothing written:", "  a seam", "The images stay"]) == "Pack p refused, nothing written: a seam"
PY

check "Run with a recipe sends the same prompts as --recipe <id> --slot <slot>" <<'PY'
import json, sys
sys.path.insert(0, sys.argv[3])
import bench, skin_window_model as model
server, port, log = bench.start("recipe")
try:
	settings = bench.settings("recipe", port)
	code, cli = bench.terminal(["--settings", settings, "--slots", bench.SLOTS, "--recipe", "calm", "--slot", "ship_hull", "--seed", "5"])
	assert code == 0, cli
	cli_jobs = open(log).read().splitlines()
	assert model.run_slots(model.run_argv("", "calm", "ship_hull", 5, settings, bench.SLOTS), lambda line: None) == (0, "")
	jobs = open(log).read().splitlines()
	assert len(cli_jobs) == 3 and jobs == cli_jobs * 2, "the window sent other prompts than the command line"
	words = json.load(open(bench.TOOLS + "/skin_recipes/calm.json", encoding="utf-8"))["words"]
	assert words and words in json.loads(cli_jobs[0])["2"]["inputs"]["text"], "the recipe's words never reached the job"
finally:
	server.kill()
PY

if [ "$failures" -ne 0 ]; then
	echo "$failures skin window run check(s) failed" >&2
	exit 1
fi
echo "all skin window run checks passed"
