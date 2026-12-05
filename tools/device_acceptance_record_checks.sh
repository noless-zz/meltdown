# shellcheck shell=bash
# The variables run_headset sets ($status, $output, $out, $scrcpy_log,
# $ffmpeg_log, $log) and $tools come from test_device_acceptance.sh.
# shellcheck disable=SC2154
# Sourced by test_device_acceptance.sh, whose run_headset, write_log, pass and
# fail it uses (#1848): device_acceptance.ps1 -Record records the headset with
# scrcpy and cuts a clip per failed step with ffmpeg (both stubbed in
# fixtures/device_acceptance/bin).

record_fixture="$tools/fixtures/device_acceptance/record_steps.log"

# The clips Get-RecordClips makes from the sample step log, one per line as
# "<name> <start> <length>", read through the progress lines poll by poll.
# Offset 3 s (scrcpy started 3 s before the suite's clock), the video 300 s
# long, the padding from acceptance_record.json. $1 is -KeepPassing or empty.
sample_clips() {
	pwsh -NoProfile -NonInteractive -Command "
		\$ErrorActionPreference = 'Stop'
		. '$tools/acceptance_common.ps1'
		. '$tools/acceptance_progress.ps1'
		. '$tools/acceptance_record.ps1'
		\$state = New-ProgressState -Suite 'm1'
		\$seen = @()
		\$entries = @(Get-Content -LiteralPath '$record_fixture' | Where-Object { \$_ -match '^\d' })
		for (\$i = 0; \$i -lt \$entries.Count; \$i++) {
			\$time, \$line = \$entries[\$i] -split ' ', 2
			\$seen += \$line
			if (\$i -eq \$entries.Count - 1 -or (\$entries[\$i + 1] -split ' ', 2)[0] -ne \$time) {
				Get-ProgressLines -State \$state -Lines \$seen -Elapsed ([double]\$time) | Out-Null
			}
		}
		\$pad = [double](Get-RecordSettings).pad_seconds
		foreach (\$clip in (Get-RecordClips -Steps \$state.Steps -Offset 3 -VideoEnd 300 -Pad \$pad $1)) {
			'{0} {1} {2}' -f \$clip.Name, (Format-RecordSeconds \$clip.Start), (Format-RecordSeconds \$clip.Length)
		}"
}

# Default: the failed, timed-out and still-running steps, 5 s padding each side,
# clamped to the video's end; the passing and skipped steps left out.
expected="m1-02-view_not_flat-FAIL.mkv 38 70
m1-03-frame_budget-TIMEOUT.mkv 98 160
m1-05-soak-RUNNING.mkv 253 47"
output="$(sample_clips "" 2>&1)" || true
if [ "$output" = "$expected" ]; then
	pass "record: cut points and names from a sample step log, failed, timed-out and running steps only"
else
	output="expected:
$expected
got:
$output"
	fail "record: cut points and names from a sample step log, failed, timed-out and running steps only"
fi

expected="m1-01-basic_flight-PASS.mkv 8 40
m1-02-view_not_flat-FAIL.mkv 38 70
m1-03-frame_budget-TIMEOUT.mkv 98 160
m1-04-controllers_bound-SKIPPED.mkv 248 10
m1-05-soak-RUNNING.mkv 253 47"
output="$(sample_clips -KeepPassing 2>&1)" || true
if [ "$output" = "$expected" ]; then
	pass "record: -KeepPassing cuts every step"
else
	output="expected:
$expected
got:
$output"
	fail "record: -KeepPassing cuts every step"
fi

# A failing run: scrcpy at the settings' bitrate and size, one clip for the
# failed step named in the table, the whole file deleted, the run marked recorded.
EXTRA_ARGS="-Record" run_headset "SERIAL1\tdevice\n" "$(write_log fail 'Meltdown: acceptance: exit 1')"
recorded="$(pwsh -NoProfile -NonInteractive -Command "\$r = Get-Content -Raw '$out/result.json' | ConvertFrom-Json; '{0} {1}' -f \$r.recorded, (@(\$r.clips) -join ',')" 2>&1)"
if [ "$status" -eq 1 ] && grep -q -- '-s SERIAL1 --record=.*/recording.mkv -b 4M -m 1920' <<< "$scrcpy_log" \
	&& [ -f "$out/clips/m1-01-basic_flight-FAIL.mkv" ] && [ ! -e "$out/recording.mkv" ] \
	&& [ "$(wc -l <<< "$ffmpeg_log")" -eq 1 ] && grep -q -- '-ss 0 -i .*recording.mkv -t [0-9.]* -c copy' <<< "$ffmpeg_log" \
	&& grep -qF '| m1 | basic_flight | fail: final_hash: final hash 861662111 clip: clips/m1-01-basic_flight-FAIL.mkv |' <<< "$output" \
	&& grep -qF '| m1 | frame_budget | pass: 90.0 Hz, 2700 frames: p99 11.40 ms (recorded) |' <<< "$output" \
	&& grep -q '^Recorded: scrcpy captured the headset' <<< "$output" \
	&& [ "$recorded" = "True clips/m1-01-basic_flight-FAIL.mkv" ] \
	&& grep -q '^m1,1,basic_flight,FAIL,' "$out/recording-steps.csv"; then
	pass "record: a failed step's clip named in the summary and result.json, frame times marked recorded"
else
	output="$output
scrcpy: $scrcpy_log
ffmpeg: $ffmpeg_log
result: $recorded"
	fail "record: a failed step's clip named in the summary and result.json, frame times marked recorded"
fi

# A passing run: no clip and no whole file unless asked; -KeepPassing -KeepFull keep both.
EXTRA_ARGS="-Record" run_headset "SERIAL1\tdevice\n" "$(write_log pass 'Meltdown: acceptance: exit 0')"
plain_ok=0
if [ "$status" -eq 0 ] && [ ! -e "$out/clips" ] && [ ! -e "$out/recording.mkv" ] && [ -z "$ffmpeg_log" ]; then
	plain_ok=1
fi
EXTRA_ARGS="-Record -KeepPassing -KeepFull" run_headset "SERIAL1\tdevice\n" "$(write_log pass 'Meltdown: acceptance: exit 0')"
if [ "$plain_ok" -eq 1 ] && [ "$status" -eq 0 ] && [ -f "$out/clips/m1-01-basic_flight-PASS.mkv" ] \
	&& [ -f "$out/recording.mkv" ] && grep -q 'Video kept (-KeepFull): recording.mkv' <<< "$output"; then
	pass "record: a passing run leaves nothing but the step list; -KeepPassing and -KeepFull keep the clip and the video"
else
	fail "record: a passing run leaves nothing but the step list; -KeepPassing and -KeepFull keep the clip and the video"
fi

# A cut that fails keeps the whole video and says so.
FFMPEG_FAIL=1 EXTRA_ARGS="-Record" run_headset "SERIAL1\tdevice\n" "$(write_log fail 'Meltdown: acceptance: exit 1')"
if [ "$status" -eq 1 ] && [ -f "$out/recording.mkv" ] && [ ! -e "$out/clips/m1-01-basic_flight-FAIL.mkv" ] \
	&& grep -q 'ffmpeg could not cut every clip, so the whole video is kept' <<< "$output"; then
	pass "record: a failed cut keeps the whole video"
else
	fail "record: a failed cut keeps the whole video"
fi

# Without ffmpeg: said, the video and the step list kept, the run's verdict unchanged.
FFMPEG="meltdown-no-such-ffmpeg" EXTRA_ARGS="-Record" run_headset "SERIAL1\tdevice\n" "$(write_log fail 'Meltdown: acceptance: exit 1')"
if [ "$status" -eq 1 ] && [ -f "$out/recording.mkv" ] && [ -f "$out/recording-steps.csv" ] && [ ! -e "$out/clips" ] \
	&& grep -q 'ffmpeg is not on the PATH (nor named by MELTDOWN_FFMPEG)' <<< "$output" \
	&& grep -q 'Nothing was installed' <<< "$output"; then
	pass "record: without ffmpeg the video and step list are kept and the missing program named"
else
	fail "record: without ffmpeg the video and step list are kept and the missing program named"
fi

# Without scrcpy: the run stops before anything is installed or started, naming it.
SCRCPY="meltdown-no-such-scrcpy" EXTRA_ARGS="-Record" run_headset "SERIAL1\tdevice\n" "$(write_log pass 'Meltdown: acceptance: exit 0')"
if [ "$status" -eq 1 ] && grep -q -- '-Record needs scrcpy, which is not on the PATH' <<< "$output" \
	&& ! grep -q 'install\|am start' <<< "$log" && [ -z "$scrcpy_log" ]; then
	pass "record: without scrcpy the run stops before installing, naming the program"
else
	fail "record: without scrcpy the run stops before installing, naming the program"
fi

# Without -Record nothing is recorded or marked.
run_headset "SERIAL1\tdevice\n" "$(write_log fail 'Meltdown: acceptance: exit 1')"
if [ -z "$scrcpy_log" ] && ! grep -q 'recorded\|Recorded' <<< "$output" && [ ! -e "$out/recording-steps.csv" ]; then
	pass "record: nothing recorded or marked without -Record"
else
	fail "record: nothing recorded or marked without -Record"
fi
