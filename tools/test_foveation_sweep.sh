#!/usr/bin/env bash
# Checks the foveation sweep (#1524): tools/foveation_sweep.ps1 and the
# -Foveation and -FoveationDynamic switches of tools/device_acceptance.ps1,
# against the stub adb of test_device_acceptance.sh and made-up game logs, one
# per setting. No headset, network or Windows needed; needs pwsh and jq.
# Usage: tools/test_foveation_sweep.sh
set -euo pipefail

tools="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
fixtures="$tools/fixtures/device_acceptance"
failures=0

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

pass() {
	echo "ok   $1"
}

fail() {
	echo "FAIL $1" >&2
	echo "$output" >&2
	failures=$((failures + 1))
}

# The game's log for one setting as `adb logcat` prints it: the foveation line
# FoveationSwitch prints, then the foveation suite's report and exit line.
# Arguments: level read back, dynamic (true/false), view_not_flat result,
# frame p95 in ms, dropped frames.
write_log() {
	local level="$1" dynamic="$2" view="$3" p95="$4" dropped="$5" passed="true" code=0
	if [ "$view" != "pass" ]; then
		passed="false"
		code=1
	fi
	cat <<-LOG
	Godot Engine v4.7.2.stable.official
	MELTDOWN_FOVEATION {"level":$level,"dynamic":$dynamic,"source":"switch"}
	Meltdown: acceptance: step view_not_flat
	Meltdown: acceptance: step view_not_flat $view
	Meltdown: acceptance: step frame_budget
	Meltdown: acceptance: step frame_budget pass
	MELTDOWN_ACCEPTANCE_BEGIN
	{
		"build_commit": "2c68c89",
		"device": "Quest 3 (Android)",
		"passed": $passed,
		"steps": [
			{
				"id": "view_not_flat",
				"measurements": {"samples": 60, "flat_samples": 0},
				"message": "view_not_flat: $view",
				"result": "$view"
			},
			{
				"id": "frame_budget",
				"measurements": {"p95_ms": $p95, "dropped": $dropped, "summary": "90.0 Hz"},
				"message": "frame_budget: 90.0 Hz",
				"result": "pass"
			}
		],
		"suite": "foveation"
	}
	MELTDOWN_ACCEPTANCE_END
	Meltdown: acceptance: exit $code
	LOG
}

# The checksum the fixture release holds, also on the stub headset, so no run installs.
fixture_text="Not a real APK: a fixture for tools/test_foveation_sweep.sh."
fixture_sha="$(printf '%s\n' "$fixture_text" | sha256sum | cut -d' ' -f1)"

# Fast waits for every device_acceptance.ps1 run, as test_device_acceptance.sh uses.
fast="@{ PollSeconds = 0; StartGraceSeconds = 0; TimeoutSeconds = 3; WakeSeconds = 0; ForegroundGraceSeconds = 0; ResolveRetrySeconds = 0; DeviceWaitSeconds = 5; ReconnectSeconds = 5; ReconnectPollSeconds = 0 }"

# Runs foveation_sweep.ps1 with the logs in $logs (one per "<level>-<dynamic>")
# and the headsets in $1; $LOCKED is the stub's lock states, $SWEEP_ARGS more
# parameters of the sweep and $DEVICE more of -DeviceParameters. Sets $output,
# $status, $log (the adb calls) and $out.
run_sweep() {
	local devices="$1"
	local dir="$work/sweep$RANDOM$RANDOM"
	mkdir -p "$dir/release" "$dir/tmp"
	printf '%s\n' "$fixture_text" > "$dir/release/meltdown-quest-debug.apk"
	(cd "$dir/release" && sha256sum meltdown-quest-debug.apk > meltdown-quest-debug.apk.sha256)
	: > "$dir/adb.log"
	out="$dir/out"
	status=0
	output="$(PATH="$fixtures/bin:$PATH" \
		MELTDOWN_APK_DIR="$dir/release" \
		STUB_ADB_LOG="$dir/adb.log" \
		STUB_ADB_DEVICES="$devices" \
		STUB_GODOT_LOG_BY_FOVEATION="$logs" \
		STUB_ADB_INSTALLED_SHA="$fixture_sha" \
		STUB_ADB_LOCKED="${LOCKED:-}" \
		ANDROID_SERIAL="" \
		GITHUB_EVENT_NAME="" \
		GITHUB_STEP_SUMMARY="$dir/summary.md" \
		TMPDIR="$dir/tmp" \
		pwsh -NoProfile -NonInteractive -Command \
		"& '$tools/foveation_sweep.ps1' -OutDir '$out' ${SWEEP_ARGS:-} -DeviceParameters (${fast%\}}${DEVICE:+; $DEVICE} }); exit \$LASTEXITCODE" 2>&1)" || status=$?
	log="$(cat "$dir/adb.log")"
}

# The `am start` calls, one per line, cut to their foveation extras.
started_with() {
	grep " am start " <<< "$log" | grep -o -- "--es meltdown_foveation .*" || true
}

# One row of summary.md, by its setting.
row() {
	grep -F "| $1 |" "$out/summary.md" || true
}

# Every setting passes: five runs, each with its own extras, in order, and
# one table with what each log said.
logs="$work/logs_pass"
mkdir -p "$logs"
write_log 0 false pass 11.1 0 > "$logs/0-off.log"
write_log 1 false pass 10.2 1 > "$logs/1-off.log"
write_log 2 false pass 9.3 2 > "$logs/2-off.log"
write_log 3 false pass 8.45 3 > "$logs/3-off.log"
write_log 1 true pass 9.9 4 > "$logs/1-on.log"
run_sweep "SERIAL1\tdevice\n"
expected="--es meltdown_foveation 0 --es meltdown_foveation_dynamic off
--es meltdown_foveation 1 --es meltdown_foveation_dynamic off
--es meltdown_foveation 2 --es meltdown_foveation_dynamic off
--es meltdown_foveation 3 --es meltdown_foveation_dynamic off
--es meltdown_foveation 1 --es meltdown_foveation_dynamic on"
if [ "$status" -eq 0 ] && [ "$(started_with)" = "$expected" ]; then
	pass "sweep: each setting's extras are passed, in order"
else
	output="$output"$'\n'"started: $(started_with)"
	fail "sweep: each setting's extras are passed, in order"
fi
if [ -f "$out/summary.md" ] \
	&& [ "$(row 'off (level 0)')" = "| off (level 0) | 0 | pass | 11.10 | 0 |  |" ] \
	&& [ "$(row 'level 1, dynamic off')" = "| level 1, dynamic off | 1 | pass | 10.20 | 1 |  |" ] \
	&& [ "$(row 'level 2, dynamic off')" = "| level 2, dynamic off | 2 | pass | 9.30 | 2 |  |" ] \
	&& [ "$(row 'level 3, dynamic off')" = "| level 3, dynamic off | 3 | pass | 8.45 | 3 |  |" ] \
	&& [ "$(row 'level 1, dynamic on')" = "| level 1, dynamic on | 1 | pass | 9.90 | 4 |  |" ] \
	&& grep -qF "| Setting | MELTDOWN_FOVEATION level read back | view_not_flat | Frame p95 (ms) | Dropped frames | Note |" "$out/summary.md" \
	&& grep -qF "| level 3, dynamic off | 3 | pass | 8.45 | 3 |  |" <<< "$output" \
	&& [ -f "$out/level-1-dynamic/result.json" ] && [ -f "$out/off/device.log" ]; then
	pass "sweep: the summary is built from each setting's log, printed and saved"
else
	output="$output"$'\n'"summary: $(cat "$out/summary.md" 2>/dev/null)"
	fail "sweep: the summary is built from each setting's log, printed and saved"
fi

# Level 2 fails view_not_flat: level 3 is not tried, the dynamic row still is,
# and a level read back that differs from the one asked for is shown as read.
logs="$work/logs_fail"
mkdir -p "$logs"
cp "$work/logs_pass/0-off.log" "$work/logs_pass/1-off.log" "$work/logs_pass/1-on.log" "$logs/"
write_log 0 false fail 9.3 2 > "$logs/2-off.log"
write_log 3 false pass 8.4 3 > "$logs/3-off.log"
run_sweep "SERIAL1\tdevice\n"
if [ "$status" -eq 0 ] && ! grep -q -- "meltdown_foveation 3 " <<< "$log" \
	&& grep -q -- "meltdown_foveation 1 --es meltdown_foveation_dynamic on" <<< "$log" \
	&& [ "$(row 'level 2, dynamic off')" = "| level 2, dynamic off | 0 | fail | 9.30 | 2 | view_not_flat: fail |" ] \
	&& [ "$(row 'level 3, dynamic off')" = "| level 3, dynamic off | - | not run | - | - | not tried: level 2, dynamic off failed view_not_flat |" ] \
	&& [ "$(row 'level 1, dynamic on')" = "| level 1, dynamic on | 1 | pass | 9.90 | 4 |  |" ] \
	&& [ ! -e "$out/level-3" ]; then
	pass "sweep: a level failing view_not_flat skips the higher fixed levels, not the dynamic row"
else
	output="$output"$'\n'"summary: $(cat "$out/summary.md" 2>/dev/null)"
	fail "sweep: a level failing view_not_flat skips the higher fixed levels, not the dynamic row"
fi

# No headset: every row says it could not start, and the table is still written.
run_sweep ""
if [ "$status" -eq 0 ] && [ "$(grep -c "could not start (skipped): No headset is connected" "$out/summary.md")" -eq 5 ] \
	&& ! grep -q "am start" <<< "$log"; then
	pass "sweep: a run that could not start says so in its row"
else
	output="$output"$'\n'"summary: $(cat "$out/summary.md" 2>/dev/null)"
	fail "sweep: a run that could not start says so in its row"
fi

# The headset locks again before every setting (#2858). Without the flag each run skips
# at once; with it, given to the sweep or through -DeviceParameters, each one asks,
# waits and runs.
logs="$work/logs_pass"
relock="keyguard open open keyguard open open keyguard open open keyguard open open keyguard open open"
LOCKED="keyguard" run_sweep "SERIAL1\tdevice\n"
if [ "$status" -eq 0 ] && ! grep -q "am start" <<< "$log" && ! grep -q "Waiting" <<< "$output" \
	&& [ "$(grep -c "could not start (skipped): Nothing ran: the headset is locked\." "$out/summary.md")" -eq 5 ]; then
	pass "sweep, headset locked: no wait unless asked for"
else
	fail "sweep, headset locked: no wait unless asked for"
fi
for how in switch DeviceParameters; do
	sweep_args="-UnlockWaitSeconds 60" device=""
	if [ "$how" = "DeviceParameters" ]; then
		sweep_args="" device="UnlockWaitSeconds = 60"
	fi
	LOCKED="$relock" SWEEP_ARGS="$sweep_args" DEVICE="$device" run_sweep "SERIAL1\tdevice\n"
	if [ "$status" -eq 0 ] && [ "$(started_with)" = "$expected" ] \
		&& [ "$(grep -c "Put the headset on and unlock it: the headset is locked. Waiting up to 60 s" <<< "$output")" -eq 5 ]; then
		pass "sweep: -UnlockWaitSeconds given by $how reaches every setting's run"
	else
		fail "sweep: -UnlockWaitSeconds given by $how reaches every setting's run"
	fi
done

# device_acceptance.ps1 on its own: without the switches no foveation extra
# is passed; with them, exactly the two asked for.
plain_log="$work/plain.log"
write_log 0 false pass 11.1 0 > "$plain_log"
for args in "" "-Foveation 2 -FoveationDynamic on"; do
	dir="$work/plain$RANDOM$RANDOM"
	mkdir -p "$dir/release" "$dir/tmp"
	printf '%s\n' "$fixture_text" > "$dir/release/meltdown-quest-debug.apk"
	(cd "$dir/release" && sha256sum meltdown-quest-debug.apk > meltdown-quest-debug.apk.sha256)
	: > "$dir/adb.log"
	extra=()
	read -r -a extra <<< "$args"
	status=0
	output="$(PATH="$fixtures/bin:$PATH" MELTDOWN_APK_DIR="$dir/release" STUB_ADB_LOG="$dir/adb.log" \
		STUB_ADB_DEVICES="SERIAL1\tdevice\n" STUB_GODOT_LOG="$plain_log" STUB_ADB_INSTALLED_SHA="$fixture_sha" \
		ANDROID_SERIAL="" GITHUB_EVENT_NAME="" GITHUB_STEP_SUMMARY="$dir/summary.md" TMPDIR="$dir/tmp" \
		pwsh -NoProfile -NonInteractive -File "$tools/device_acceptance.ps1" -Suite foveation -OutDir "$dir/out" \
		-PollSeconds 0 -StartGraceSeconds 0 -TimeoutSeconds 3 -WakeSeconds 0 -ForegroundGraceSeconds 0 \
		-ResolveRetrySeconds 0 ${extra[@]+"${extra[@]}"} 2>&1)" || status=$?
	log="$(cat "$dir/adb.log")"
	start="$(grep " am start " <<< "$log" || true)"
	if [ -z "$args" ]; then
		if [ "$status" -eq 0 ] && [ -n "$start" ] && ! grep -q "meltdown_foveation" <<< "$start"; then
			pass "device run: no foveation extra without the switches"
		else
			output="$output"$'\n'"start: $start"
			fail "device run: no foveation extra without the switches"
		fi
	elif [ "$status" -eq 0 ] && grep -q -- "--es meltdown_acceptance foveation --es meltdown_foveation 2 --es meltdown_foveation_dynamic on$" <<< "$start" \
		&& grep -qF "Foveation for this launch: --es meltdown_foveation 2 --es meltdown_foveation_dynamic on" <<< "$output"; then
		pass "device run: -Foveation and -FoveationDynamic become the intent extras"
	else
		output="$output"$'\n'"start: $start"
		fail "device run: -Foveation and -FoveationDynamic become the intent extras"
	fi
done

if [ "$failures" -gt 0 ]; then
	echo "$failures check(s) failed" >&2
	exit 1
fi
echo "All foveation sweep checks passed"
