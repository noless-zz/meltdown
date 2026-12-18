# shellcheck shell=bash
# The variables run_headset sets ($status, $output, $out) come from test_device_acceptance.sh.
# shellcheck disable=SC2154
# Sourced by test_device_acceptance.sh, whose run_headset, reason_of, write_log, pass and
# fail it uses (#2650): a step that passed with a check skipped says so in its row, in the
# table and in the totals, and a report without the new field reads as before.

# Two steps that pass, the first with two checks skipped. With $1 = cut, the report has no end.
write_skipped_log() {
	cat <<-LOG
	Meltdown: acceptance: step soften suite=m6 index=1 count=2
	Meltdown: acceptance: step soften pass (skipped: rock_soften, wall_centres) suite=m6 index=1 count=2
	Meltdown: acceptance: step plain suite=m6 index=2 count=2
	Meltdown: acceptance: step plain pass suite=m6 index=2 count=2
	Meltdown: acceptance: suite m6: 2 passed, 1 of them with a check skipped, 0 failed
	LOG
	if [ "${1:-}" = "cut" ]; then
		echo "MELTDOWN_ACCEPTANCE_BEGIN suite=m6 parts=2"
		echo "MELTDOWN_ACCEPTANCE_PART 1/2 {"
	else
		echo "MELTDOWN_ACCEPTANCE_BEGIN suite=m6 parts=1"
		echo 'MELTDOWN_ACCEPTANCE_PART 1/1 {"passed":true,"steps":[{"id":"soften","measurements":{"summary":"600 ticks"},"message":"final_hash: ok; rock_soften: nothing drawn","result":"pass","skipped_checks":["rock_soften","wall_centres"]},{"id":"plain","measurements":{},"message":"final_hash: ok","result":"pass"}],"suite":"m6"}'
	fi
	echo "MELTDOWN_ACCEPTANCE_END"
	echo "Meltdown: acceptance: exit 0"
}

run_headset "SERIAL1\tdevice\n" "$(write_skipped_log)"
if [ "$status" -eq 0 ] \
	&& grep -Eq '^\[00:0[0-9]\] m6  1/2  soften     PASS \(skipped: rock_soften, wall_centres\)  \([0-9]+ s\)$' <<< "$output" \
	&& grep -Eq '^\[00:0[0-9]\] m6  2/2  plain     PASS  \([0-9]+ s\)$' <<< "$output" \
	&& grep -qxF '== m6: 2 passed, 1 of them with a check skipped, 0 failed ==' <<< "$output" \
	&& grep -qF '| m6 | soften | pass (skipped: rock_soften, wall_centres): 600 ticks |' <<< "$output" \
	&& grep -qF '| m6 | plain | pass |' <<< "$output" \
	&& [ "$(reason_of "$out")" = "every step passed or was skipped: 2 passed, 1 of them with a check skipped" ]; then
	pass "skipped checks: named in the step's row and the table, counted apart in the totals, exit 0"
else
	fail "skipped checks: named in the step's row and the table, counted apart in the totals, exit 0"
fi

# The report cannot be read, so its rows and totals come from the step lines.
run_headset "SERIAL1\tdevice\n" "$(write_skipped_log cut)"
if [ "$status" -eq 1 ] \
	&& grep -qF '| m6 | soften | pass (skipped: rock_soften, wall_centres) |' <<< "$output" \
	&& grep -qF 'its step lines show 2 passed, 1 of them with a check skipped, 0 failed;' <<< "$output"; then
	pass "skipped checks: read from the step lines when the report is lost"
else
	fail "skipped checks: read from the step lines when the report is lost"
fi

# An older game's report has no skipped_checks field.
run_headset "SERIAL1\tdevice\n" "$(write_log pass 'Meltdown: acceptance: exit 0')"
if [ "$status" -eq 0 ] && grep -qxF '== m1: 2 passed, 0 failed ==' <<< "$output" \
	&& grep -qF '| m1 | basic_flight | pass |' <<< "$output" \
	&& ! grep -q 'check skipped\|(skipped:' <<< "$output" \
	&& [ "$(reason_of "$out")" = "every step passed or was skipped" ]; then
	pass "skipped checks: a report without the field reads as before"
else
	fail "skipped checks: a report without the field reads as before"
fi
