#!/usr/bin/env bash
# Draws the release's fixed pictures (issue #2590) by running their acceptance
# steps on a software renderer, and copies what each step saved to
# <results>/<suite>/ for tools/release_pictures.sh pick.
#
# Each step runs in a game of its own: wall_centres names no level, so after
# another step it would show that step's level instead of the test tunnel.
# Whether a step's checks pass is not judged here, only printed: the suites do
# that on the headset and the simulator, and a build whose look fails a check
# is one whose picture is worth keeping.
#
# On a software renderer Godot sometimes hangs while it quits, after the step has
# ended and its pictures are saved. A game still there 10 s after it said it is
# done is ended, instead of holding CI for the whole time limit.
#
# Usage: tools/draw_release_pictures.sh <results>
# RELEASE_PICTURES_TIMEOUT: seconds one step may take (default 300).
# Needs an imported project, godot, xvfb-run, python3 and a Vulkan driver.
set -euo pipefail

if [ "$#" -ne 1 ]; then
	echo "Usage: $0 <results>" >&2
	exit 2
fi

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
results="$1"
limit="${RELEASE_PICTURES_TIMEOUT:-300}"
mkdir -p "$results"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

# Read whole first, so nothing the game does with stdin can eat the list.
rows="$("$root/tools/release_pictures.sh" list)"
while IFS=$'\t' read -r name suite step _; do
	started="$SECONDS"
	status=0
	log="$results/$step.log"
	# Its own user folder, so no step sees another's pictures or profile. The
	# renderer is named for the reason given in tools/xr_smoke.sh.
	XDG_DATA_HOME="$work/$step" timeout -k 10 "$limit" xvfb-run -a godot --path "$root/game" \
		--xr-mode off --audio-driver Dummy --rendering-driver vulkan --rendering-method mobile \
		-- "--acceptance=$suite" "--acceptance-steps=$step" --acceptance-pictures-only \
		> "$log" 2>&1 < /dev/null &
	game="$!"
	while kill -0 "$game" 2> /dev/null; do
		sleep 1
		if grep -q -a "^Meltdown: acceptance: exit" "$log"; then
			for _ in {1..10}; do
				kill -0 "$game" 2> /dev/null || break
				sleep 1
			done
			# timeout passes this on to everything it started.
			kill "$game" 2> /dev/null && echo "$name: the game hung while quitting and was ended"
			break
		fi
	done
	wait "$game" || status=$?
	mkdir -p "$results/$suite"
	find "$work/$step" -path "*/acceptance/$suite/*.png" -exec cp {} "$results/$suite/" \; 2> /dev/null || true
	echo "$name: step $suite/$step ended with $status after $((SECONDS - started)) s"
	grep -a -E "^Meltdown: acceptance: step $step (pass|fail|skipped)" "$log" || tail -n 20 "$log"
done <<< "$rows"
