# shellcheck shell=bash
# The variables run_headset sets ($status, $output, $out, $log, $tmp) and $work come
# from test_device_acceptance.sh.
# shellcheck disable=SC2154
# Sourced by test_device_acceptance.sh, whose run_headset, write_log, status_of, pass
# and fail it uses (moved out of it, #2028): the simulator job off Windows (#1517)
# and the report job (post_acceptance.ps1). $derived comes from device_acceptance_wait_checks.sh.

# The simulator job skips cleanly away from Windows.
sim_out="$work/simulator"
status=0
output="$(pwsh -NoProfile -NonInteractive -File "$tools/simulator_acceptance.ps1" -Suite m1 \
	-ProjectDir "$tools/../game" -OutDir "$sim_out" 2>&1)" || status=$?
if [ "$status" -eq 0 ] && [ "$(status_of "$sim_out")" = "skipped" ] && grep -q "Not on Windows" <<< "$output"; then
	pass "simulator off Windows: skipped with exit 0"
else
	fail "simulator off Windows: skipped with exit 0"
fi

# #1517: the simulator run works its wait out as the headset run does, from
# the suites under -ProjectDir, and a -TimeoutSeconds still overrides it.
sim_wait="$(grep -E '^Waiting up to [0-9]+ s for the exit line: the step time limits of m1 add up to [0-9]+ s, plus 300 s margin' <<< "$output" || true)"
headset_wait="$(grep -E '^Waiting up to ' <<< "$derived" || true)"
status=0
fixed="$(pwsh -NoProfile -NonInteractive -File "$tools/simulator_acceptance.ps1" -Suite m1 -TimeoutSeconds 900 \
	-ProjectDir "$tools/../game" -OutDir "$work/simulator_fixed" 2>&1)" || status=$?
if [ -n "$sim_wait" ] && [ "$sim_wait" = "$headset_wait" ] && [ "$status" -eq 0 ] && ! grep -q 'Waiting up to' <<< "$fixed"; then
	pass "simulator wait: the same wait as the headset run, and -TimeoutSeconds overrides it"
else
	output="simulator: $output"$'\n'"headset: $headset_wait"$'\n'"fixed: $fixed"
	fail "simulator wait: the same wait as the headset run, and -TimeoutSeconds overrides it"
fi

# The report job (post_acceptance.ps1): one failing and one passing set of
# results, checked by post_acceptance_checks.sh so this file stays short.
results="$work/results"
mkdir -p "$results/simulator"
run_headset "SERIAL1\tdevice\n" "$(write_log fail 'Meltdown: acceptance: exit 1')"
cp -r "$out" "$results/headset"
cp "$sim_out/result.json" "$results/simulator/"
passing="$work/passing"
mkdir -p "$passing/simulator"
run_headset "SERIAL1\tdevice\n" "$(write_log pass 'Meltdown: acceptance: exit 0')"
cp -r "$out" "$passing/headset"
cp "$sim_out/result.json" "$passing/simulator/"
if ! "$tools/post_acceptance_checks.sh" "$results" "$passing"; then
	failures=$((failures + 1))
fi
