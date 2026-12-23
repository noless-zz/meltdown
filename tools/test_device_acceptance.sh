#!/usr/bin/env bash
# Checks the device acceptance scripts (#154) against a stub adb and made-up
# game logs, so no headset, network or Windows is needed. Needs pwsh, which
# GitHub's Ubuntu runners have.
# Usage: tools/test_device_acceptance.sh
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

# A game log as `adb logcat -v raw` prints it: the runner's lines and one
# report between the markers (acceptance_runner.gd, acceptance_report.gd).
write_log() {
	local result="$1" exit_line="$2" passed="false"
	if [ "$result" = "pass" ]; then
		passed="true"
	fi
	cat <<-LOG
	Godot Engine v4.7.2.stable.official
	Meltdown: acceptance: step basic_flight
	Meltdown: acceptance: step basic_flight $result
	MELTDOWN_ACCEPTANCE_BEGIN
	{
		"build_commit": "2c68c89",
		"device": "Quest 3 (Android)",
		"passed": $passed,
		"steps": [
			{
				"id": "basic_flight",
				"measurements": {
					"expected_hash": 861662111,
					"final_hash": 861662111,
					"ticks": 600
				},
				"message": "final_hash: final hash 861662111",
				"result": "$result"
			},
			{
				"id": "frame_budget",
				"measurements": {
					"p99_ms": 11.4,
					"summary": "90.0 Hz, 2700 frames: p99 11.40 ms"
				},
				"message": "frame_budget: 90.0 Hz, 2700 frames: p99 11.40 ms",
				"result": "pass"
			}
		],
		"suite": "m1"
	}
	MELTDOWN_ACCEPTANCE_END
	LOG
	if [ -n "$exit_line" ]; then
		echo "$exit_line"
	fi
}

# The same game's log while the suite is still running: no report, no exit line.
write_running_log() {
	echo "Godot Engine v4.7.2.stable.official"
	echo "Meltdown: refresh rate 90 Hz"
	echo "Meltdown: acceptance: step basic_flight"
}

# Runs device_acceptance.ps1 in a fresh scenario. Sets $output, $status, $log
# (the adb calls, one per line) and $out (the output folder).
run_headset() {
	local devices="$1" game_log="$2"
	local dir="$work/scenario$RANDOM$RANDOM"
	mkdir -p "$dir/release"
	echo "Not a real APK: a fixture for tools/test_device_acceptance.sh." > "$dir/release/meltdown-quest-debug.apk"
	(cd "$dir/release" && sha256sum meltdown-quest-debug.apk > meltdown-quest-debug.apk.sha256)
	if [ "${BAD_CHECKSUM:-0}" = "1" ]; then
		echo "0000000000000000000000000000000000000000000000000000000000000000  meltdown-quest-debug.apk" \
			> "$dir/release/meltdown-quest-debug.apk.sha256"
	fi
	printf '%s\n' "$game_log" > "$dir/godot.log"
	if [ -n "${EARLY_LOG:-}" ]; then
		printf '%s\n' "$EARLY_LOG" > "$dir/early.log"
	fi
	: > "$dir/adb.log"
	# Its own temp folder, so the APK cache (#1437) starts empty unless the
	# test hands one over in $CACHE_FROM.
	mkdir -p "$dir/tmp"
	if [ -n "${CACHE_FROM:-}" ]; then
		cp -R "$CACHE_FROM/." "$dir/tmp/"
	fi
	tmp="$dir/tmp"
	local extra=()
	read -r -a extra <<< "${EXTRA_ARGS:-}"
	out="$dir/out"
	status=0
	output="$(PATH="$fixtures/bin:$PATH" \
		MELTDOWN_APK_DIR="$dir/release" \
		STUB_ADB_LOG="$dir/adb.log" \
		STUB_ADB_DEVICES="$devices" \
		STUB_GODOT_LOG="$dir/godot.log" \
		STUB_ADB_DEAD="${DEAD:-0}" \
		STUB_ADB_INSTALL_SEQUENCE="${INSTALLS:-ok}" \
		STUB_ADB_WAIT="${WAIT:-}" \
		STUB_ADB_LOCKED="${LOCKED:-}" \
		STUB_ADB_BACKGROUND="${BACKGROUND:-0}" \
		STUB_GODOT_EARLY_LOG="${EARLY_LOG:+$dir/early.log}" \
		STUB_GODOT_EARLY_POLLS="${EARLY_POLLS:-0}" \
		STUB_ADB_RESOLVE_SEQUENCE="${RESOLVES:-ok}" \
		STUB_ADB_RESOLVE_ACTIVITY="${RESOLVED:-}" \
		STUB_ADB_NOT_EXPORTED="${NOT_EXPORTED:-}" \
		STUB_ADB_DROP_AT="${DROP_AT:-}" \
		STUB_ADB_DROP_FOR="${DROP_FOR:-never}" \
		STUB_ADB_HARDWARE="${HARDWARE:-}" \
		STUB_GAME_FILES="${GAME_FILES:-}" \
		STUB_SCRCPY_LOG="$dir/scrcpy.log" \
		STUB_FFMPEG_LOG="$dir/ffmpeg.log" \
		STUB_FFMPEG_FAIL="${FFMPEG_FAIL:-0}" \
		MELTDOWN_SCRCPY="${SCRCPY:-}" \
		MELTDOWN_FFMPEG="${FFMPEG:-}" \
		ANDROID_SERIAL="${SERIAL_ENV:-}" \
		GITHUB_EVENT_NAME="${EVENT:-}" \
		GITHUB_STEP_SUMMARY="$dir/summary.md" \
		STUB_ADB_INSTALLED_SHA="${HEADSET_SHA:-}" \
		STUB_ADB_PM="${PM:-}" \
		MELTDOWN_FORCE_INSTALL="${FORCE_ENV:-}" \
		TMPDIR="$dir/tmp" \
		pwsh -NoProfile -NonInteractive -File "$tools/device_acceptance.ps1" \
		-Suite m1 -OutDir "$out" -PollSeconds 0 -StartGraceSeconds 0 -TimeoutSeconds "${TIMEOUT:-3}" \
		-WakeSeconds 0 -ForegroundGraceSeconds 0 -ResolveRetrySeconds 0 -DeviceWaitSeconds "${DEVICE_WAIT:-5}" \
		-ReconnectSeconds "${RECONNECT:-5}" -ReconnectPollSeconds 0 ${extra[@]+"${extra[@]}"} 2>&1)" || status=$?
	log="$(cat "$dir/adb.log")"
	scrcpy_log="$(cat "$dir/scrcpy.log" 2>/dev/null || true)"
	ffmpeg_log="$(cat "$dir/ffmpeg.log" 2>/dev/null || true)"
}

status_of() {
	pwsh -NoProfile -NonInteractive -Command "(Get-Content -Raw '$1/result.json' | ConvertFrom-Json).status"
}

# Line number of the first adb call matching $1, or 999999 when there is none.
line_of() {
	local found
	found="$(grep -n -m 1 -- "$1" <<< "$log" | cut -d: -f1)"
	echo "${found:-999999}"
}

# No headset, a bad checksum, and the build check and APK cache (#1437).
# shellcheck source=tools/device_acceptance_install_checks.sh
source "$tools/device_acceptance_install_checks.sh"
# A passing suite, screenshots, a locked headset, failures, install retries and
# the activity lookup (#1392).
# shellcheck source=tools/device_acceptance_launch_checks.sh
source "$tools/device_acceptance_launch_checks.sh"

# Waiting for the owner to unlock the headset (#2858).
# shellcheck source=tools/device_acceptance_unlock_checks.sh
source "$tools/device_acceptance_unlock_checks.sh"

# Adb drops, reports from the game's storage, the serial and unattended runs (#1436).
# shellcheck source=tools/device_acceptance_drop_checks.sh
source "$tools/device_acceptance_drop_checks.sh"
# Live progress lines while a suite runs (#1438).
# shellcheck source=tools/device_acceptance_progress_checks.sh
source "$tools/device_acceptance_progress_checks.sh"
# The wait for the exit line, from the suites asked for (#1504).
# shellcheck source=tools/device_acceptance_wait_checks.sh
source "$tools/device_acceptance_wait_checks.sh"
# Only the named steps (#1937).
# shellcheck source=tools/device_acceptance_steps_checks.sh
source "$tools/device_acceptance_steps_checks.sh"

# shellcheck source=tools/device_acceptance_record_checks.sh
source "$tools/device_acceptance_record_checks.sh"
# Long reports from the headset's file and from a log that splits them (#1856).
# shellcheck source=tools/device_acceptance_report_checks.sh
source "$tools/device_acceptance_report_checks.sh"
# Steps that passed with a check skipped (#2650); uses reason_of from the report checks.
# shellcheck source=tools/device_acceptance_skipped_checks.sh
source "$tools/device_acceptance_skipped_checks.sh"
# The pictures the steps saved on the headset, copied beside the reports (#2533).
# shellcheck source=tools/device_acceptance_pictures_checks.sh
source "$tools/device_acceptance_pictures_checks.sh"

# The simulator job off Windows and the report job (post_acceptance.ps1); after the
# wait checks, whose headset wait line it compares.
# shellcheck source=tools/device_acceptance_simulator_checks.sh
source "$tools/device_acceptance_simulator_checks.sh"

if [ "$failures" -gt 0 ]; then
	echo "$failures check(s) failed" >&2
	exit 1
fi
echo "All device acceptance checks passed"
