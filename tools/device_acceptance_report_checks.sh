# shellcheck shell=bash
# The variables run_headset sets ($status, $output, $out) and $work come from
# test_device_acceptance.sh.
# shellcheck disable=SC2154
# Sourced by test_device_acceptance.sh, whose run_headset, pass and fail it
# uses (#1856): a 95-step report with long messages, as the runner writes it
# (game/tests/acceptance_long_report.gd), is read back whole from the file on
# the headset and from a log that splits it, and a report that cannot be read
# from either still gives its steps' rows and says why.

long="$fixtures/long_report"
long_json="m6-cdfc30454c48.json"
long_fails="failed steps: m6/step_10, m6/step_20, m6/step_30, m6/step_40, m6/step_50, m6/step_60, m6/step_70, m6/step_80, m6/step_90"

# The suite file the run wrote is the fixture report, every field and step.
same_report() {
	# The single-quoted text is PowerShell, not bash.
	# shellcheck disable=SC2016
	A="$1" B="$2" pwsh -NoProfile -NonInteractive -Command '
		$a = Get-Content -Raw -Encoding UTF8 $env:A | ConvertFrom-Json | ConvertTo-Json -Depth 10 -Compress
		$b = Get-Content -Raw -Encoding UTF8 $env:B | ConvertFrom-Json | ConvertTo-Json -Depth 10 -Compress
		if ($a -ne $b) { exit 1 }'
}

reason_of() {
	pwsh -NoProfile -NonInteractive -Command "(Get-Content -Raw '$1/result.json' | ConvertFrom-Json).reason"
}

# The file on the headset is the report, even when the log lost one of its parts.
long_files="$work/long-files"
mkdir -p "$long_files"
cp "$long/$long_json" "$long_files/"
GAME_FILES="$long_files" TIMEOUT=30 \
	run_headset "SERIAL1\tdevice\n" "$(sed '/MELTDOWN_ACCEPTANCE_PART 40\/167 /d' "$long/long_report.log")"
if [ "$status" -eq 1 ] && [ "$(reason_of "$out")" = "$long_fails" ] \
	&& grep -q "The m6 report in the log could not be read (part 40 of 167 is missing from the log); the file from the headset is used." <<< "$output" \
	&& same_report "$out/m6.json" "$long/$long_json"; then
	pass "95-step report: read whole from the headset's file when the log lost a part"
else
	fail "95-step report: read whole from the headset's file when the log lost a part"
fi

# No file: the parts are joined from a log with logcat prefixes and other lines between them.
prefixed="$(awk '{ print "12-04 17:55:01.123  4321  4350 I godot   : " $0; if (NR % 40 == 0) print "12-04 17:55:01.124  4321  4351 I godot   : Meltdown: refresh rate 90 Hz" }' "$long/long_report.log")"
TIMEOUT=30 run_headset "SERIAL1\tdevice\n" "$prefixed"
if [ "$status" -eq 1 ] && [ "$(reason_of "$out")" = "$long_fails" ] \
	&& same_report "$out/m6.json" "$long/$long_json"; then
	pass "95-step report: read whole from a log that splits it, with prefixes and other lines between the parts"
else
	fail "95-step report: read whole from a log that splits it, with prefixes and other lines between the parts"
fi

# No file and a part lost: every step's row from its step line, and the reason says why.
TIMEOUT=30 run_headset "SERIAL1\tdevice\n" "$(sed '/MELTDOWN_ACCEPTANCE_PART 1[23]\/167 /d' "$long/long_report.log")"
if [ "$status" -eq 1 ] \
	&& [ "$(reason_of "$out")" = "the m6 report could not be read: in the log parts 12-13 of 167 are missing from the log; no file for it was read from the headset; its 95 rows come from the step lines in the log" ] \
	&& grep -q "| m6 | step_10 | fail: from the log line only |" <<< "$output" \
	&& grep -q "| m6 | step_95 | pass |" <<< "$output" \
	&& [ "$(grep -c '^| m6 | step_' <<< "$output")" -eq 95 ] \
	&& grep -q "== m6: its report could not be read from the log (parts 12-13 of 167 are missing from the log); its step lines show 86 passed, 9 failed" <<< "$output"; then
	pass "unreadable report: every step line's row, and why the report failed"
else
	fail "unreadable report: every step line's row, and why the report failed"
fi
