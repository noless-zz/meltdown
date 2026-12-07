# shellcheck shell=bash
# The variables run_headset sets ($status, $output, $log, $out) and $work and
# $tools come from test_device_acceptance.sh.
# shellcheck disable=SC2154
# Sourced by test_device_acceptance.sh, whose run_headset, pass and fail it
# uses (#1937): -Steps runs only the named steps, the wait counts only them,
# and a name in no suite asked for stops the run before anything starts.

# What Get-AcceptanceWait gives for a suite and steps: "<Seconds> <Sum> <Suites> <Unknown> | <problem line>".
steps_script="$work/steps_check.ps1"
cat > "$steps_script" <<'PS1'
param([string]$Tools, [string]$Suite, [string]$GameDir, [string[]]$Steps = @())
$ErrorActionPreference = 'Stop'
. (Join-Path $Tools 'acceptance_wait.ps1')
$wait = Get-AcceptanceWait -Suite $Suite -GameDir $GameDir -Steps $Steps
Write-Output ('{0} {1} {2} {3} | {4}' -f $wait.Seconds, [Math]::Round($wait.Sum, 3), ($wait.Suites -join ','), ($wait.Unknown -join ','), (Get-UnknownStepsProblem $wait))
PS1
steps_wait() {
	pwsh -NoProfile -NonInteractive -File "$steps_script" -Tools "$tools" -Suite "$1" -GameDir "$steps_game" -Steps "$2"
}

# Made-up suites: a (own 7 s, flies 10 + 2 + 144 ticks at 72 Hz = 14 s, and
# its part's loops 10 + 5 = 15 s), manual-only b (soaks, 120 s) and
# by-name-only c (sweeps, 4 s).
steps_game="$work/steps_game"
mkdir -p "$steps_game/acceptance/suites/a"
cat > "$steps_game/acceptance/suites/a.json" <<'JSON'
{"name": "a", "default_time_limit_seconds": 10, "include": ["a/p"], "steps": [
	{"id": "own", "time_limit_seconds": 7},
	{"id": "flies", "settle_seconds": 2, "replay": "res://r.replay"}]}
JSON
echo '{"steps": [{"id": "loops", "loop_replay": true, "measure_seconds": 5, "replay": "res://r.replay"}]}' \
	> "$steps_game/acceptance/suites/a/p.json"
echo '{"name": "b", "manual_only": true, "steps": [{"id": "soaks"}]}' > "$steps_game/acceptance/suites/b.json"
echo '{"name": "c", "by_name_only": true, "steps": [{"id": "sweeps", "time_limit_seconds": 4}]}' \
	> "$steps_game/acceptance/suites/c.json"
{
	printf 'meltdown-replay 1\nseed 1\nships 1\ninputs\n'
	for _ in $(seq 144); do echo '0 0 0 0 0 0'; done
} > "$steps_game/r.replay"

output="loops,own: $(steps_wait all 'loops, own') | soaks: $(steps_wait all soaks) | flies: $(steps_wait a flies,flies)"
expected="loops,own: 322 22 a  |  | soaks: 420 120 b  |  | flies: 314 14 a  | "
if [ "$output" = "$expected" ]; then
	pass "steps: the wait counts only the named steps, and names only the suites holding them"
else
	output="$output"$'\n'"expected: $expected"
	fail "steps: the wait counts only the named steps, and names only the suites holding them"
fi

output="$(steps_wait all 'own,nope,zz') || $(steps_wait a sweeps)"
expected="307 7 a nope,zz | no step named 'nope', 'zz' in a, b || 300 0  sweeps | no step named 'sweeps' in a"
if [ "$output" = "$expected" ]; then
	pass "steps: a name in no suite asked for is said, with the suites searched"
else
	output="$output"$'\n'"expected: $expected"
	fail "steps: a name in no suite asked for is said, with the suites searched"
fi

# On the headset: the names go to the game as an intent extra, the wait line
# names them, and the summary says which steps were asked for.
TIMEOUT=0 EXTRA_ARGS="-Steps frame_budget,basic_flight" run_headset "SERIAL1\tdevice\n" "$(write_log pass 'Meltdown: acceptance: exit 0')"
if [ "$status" -eq 0 ] \
	&& grep -q -- "--es meltdown_acceptance m1 --es meltdown_acceptance_steps frame_budget,basic_flight" <<< "$log" \
	&& grep -Eq '^Waiting up to [0-9]+ s for the exit line: the step time limits of frame_budget, basic_flight in m1 add up to' <<< "$output" \
	&& grep -qF "Suite \`m1\`, steps \`frame_budget,basic_flight\`: **passed**" "$(dirname "$out")/summary.md"; then
	pass "steps: -Steps passes the names to the game and says them in the wait line and the summary"
else
	output="$output"$'\n'"$log"
	fail "steps: -Steps passes the names to the game and says them in the wait line and the summary"
fi

# A name m1 does not hold: failed before adb is asked anything, even with -TimeoutSeconds given.
EXTRA_ARGS="-Steps basic_flight,steep_view_frames" run_headset "SERIAL1\tdevice\n" "$(write_log pass 'Meltdown: acceptance: exit 0')"
if [ "$status" -eq 1 ] && [ "$(status_of "$out")" = "failed" ] \
	&& grep -q "Nothing ran: no step named 'steep_view_frames' in m1" <<< "$output" && [ -z "$log" ]; then
	pass "steps: an unknown step fails the run before anything is installed or started"
else
	output="$output"$'\n'"$log"
	fail "steps: an unknown step fails the run before anything is installed or started"
fi
