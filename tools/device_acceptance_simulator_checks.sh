# shellcheck shell=bash
# The variables run_headset sets ($status, $output, $out, $log, $tmp) and $work come
# from test_device_acceptance.sh.
# shellcheck disable=SC2154
# Sourced by test_device_acceptance.sh, whose run_headset, write_log, status_of, pass
# and fail it uses (moved out of it, #2028): the simulator job off Windows (#1517)
# with its Git LFS media and its log (#3158), and the report job
# (post_acceptance.ps1). $derived comes from device_acceptance_wait_checks.sh.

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

# #3158: the whole script off Windows. It takes $OS and $XR_RUNTIME_JSON for the PC and
# a stub for Godot. git, git-lfs and the repositories are real: a clone with pointers in
# its working tree, as the headset job leaves the folder both jobs share.
sim_origin="$work/sim_origin"
mkdir -p "$sim_origin/game/sounds" "$sim_origin/pictures"
(
	cd "$sim_origin" || exit
	git init -q -b main
	git lfs install --local > /dev/null
	echo '*.wav filter=lfs diff=lfs merge=lfs -text' > .gitattributes
	head -c 5000 /dev/zero > game/sounds/hit.wav
	head -c 6000 /dev/zero > game/sounds/music.wav
	head -c 7000 /dev/zero > pictures/beside_the_game.wav
	git add .
	git -c user.name=test -c user.email=test@example.com commit -q -m media
)

# A clone of it named $1 whose media are pointers.
clone_pointers() {
	sim_clone="$work/$1"
	GIT_LFS_SKIP_SMUDGE=1 git clone -q "file://$sim_origin" "$sim_clone"
	git -C "$sim_clone" lfs install --local > /dev/null
}

# Runs the simulator script on $sim_clone with the log $1 and no screenshots, which need
# Windows. Sets $status, $output, $sim_out, $sim_reason, $calls (the stub's, each with
# the size music.wav had), $sim_seconds and $sim_peak (the largest process, in MB).
run_simulator() {
	local game_log="$1" begun=$SECONDS
	sim_out="$sim_clone.out"
	: > "$sim_clone.calls"
	status=0
	output="$(OS=Windows_NT XR_RUNTIME_JSON=/meta/simulator.json \
		STUB_SIM_CALLS="$sim_clone.calls" STUB_SIM_LOG="$game_log" \
		STUB_SIM_MEDIA="$sim_clone/game/sounds/music.wav" GITHUB_STEP_SUMMARY='' \
		python3 -c '
import resource, subprocess, sys
code = subprocess.call(sys.argv[2:], start_new_session=True)
with open(sys.argv[1], "w") as peak:
    peak.write(str(resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss // 1024))
sys.exit(code)
' "$sim_clone.peak" timeout 300 pwsh -NoProfile -NonInteractive -File "$tools/simulator_acceptance.ps1" -Suite m1 \
		-ProjectDir "$sim_clone/game" -OutDir "$sim_out" -Godot "$fixtures/sim_godot" -TimeoutSeconds 60 -MaxScreenshots 0 2>&1)" || status=$?
	sim_seconds=$((SECONDS - begun))
	sim_peak="$(cat "$sim_clone.peak")"
	calls="$(cat "$sim_clone.calls")"
	sim_reason="$(jq -r .reason "$sim_out/result.json" 2>/dev/null || true)"
	output="$output"$'\n'"calls: $calls"$'\n'"$sim_seconds s, $sim_peak MB"
}

write_log pass 'Meltdown: acceptance: exit 0' > "$work/sim_pass.log"

# The objects are fetched, but the files are pointers: the fault of 26 December.
clone_pointers sim_fetched
git -C "$sim_clone" lfs fetch > /dev/null 2>&1
mv "$sim_origin/.git/lfs" "$sim_origin/.git/lfs_away"
run_simulator "$work/sim_pass.log"
if [ "$status" -eq 0 ] && [ "$(status_of "$sim_out")" = "passed" ] \
	&& grep -q '^6000 .*--import' <<< "$calls" && grep -q '^6000 .*--acceptance=m1' <<< "$calls" \
	&& [ "$sim_reason" = "every step passed or was skipped" ]; then
	pass "simulator media: pointers whose objects are here are checked out before the import"
else
	fail "simulator media: pointers whose objects are here are checked out before the import"
fi

# No object here and none to fetch: the run fails before Godot starts.
clone_pointers sim_missing
run_simulator "$work/sim_pass.log"
if [ "$status" -eq 1 ] && [ "$(status_of "$sim_out")" = "failed" ] && [ -z "$calls" ] && [ "$sim_seconds" -lt 60 ] \
	&& grep -q '2 of 2 media files are still Git LFS pointers, the first is sounds/hit.wav' <<< "$sim_reason"; then
	pass "simulator media: a file that stays a pointer fails the run and is named, and the game is not started"
else
	fail "simulator media: a file that stays a pointer fails the run and is named, and the game is not started"
fi

# The same clone once the objects can be fetched.
# The failed fetch made an empty folder in its place.
rm -rf "$sim_origin/.git/lfs"
mv "$sim_origin/.git/lfs_away" "$sim_origin/.git/lfs"
run_simulator "$work/sim_pass.log"
if [ "$status" -eq 0 ] && grep -q '^6000 .*--import' <<< "$calls"; then
	pass "simulator media: missing objects are fetched"
else
	fail "simulator media: missing objects are fetched"
fi

# A log of over 200 MB: one error every frame, others that never repeat, and the report
# at the end with errors between its parts. It is read in time and in little memory.
python3 - "$work/sim_large.log" <<'PY'
import json, sys
report = json.dumps({"suite": "m1", "passed": True, "steps": [{"id": "basic_flight", "result": "pass", "message": "ok"}]})
often = "ERROR: Not a WAV file. File should start with 'RIFF', but found 'vers'.\n"
frame = often + "   at: load_from_buffer (scene/resources/audio_stream_wav.cpp:750)\n" * 9
with open(sys.argv[1], "w") as log:
    log.writelines("SCRIPT ERROR: number %d\n" % i for i in range(20000))
    for i in range(330000):
        log.write(frame)
    log.write("MELTDOWN_ACCEPTANCE_BEGIN suite=m1 parts=2\n")
    log.write("MELTDOWN_ACCEPTANCE_PART 1/2 " + report[:40] + "\n" + frame)
    log.write("MELTDOWN_ACCEPTANCE_PART 2/2 " + report[40:] + "\n")
    log.write("MELTDOWN_ACCEPTANCE_END\nMeltdown: acceptance: exit 0\n")
PY
run_simulator "$work/sim_large.log"
if [ "$(wc -c < "$work/sim_large.log")" -ge 209715200 ] && [ "$status" -eq 0 ] && [ "$(status_of "$sim_out")" = "passed" ] \
	&& [ "$sim_seconds" -lt 120 ] && [ "$sim_peak" -lt 500 ]; then
	pass "simulator log: over 200 MB gives its verdict in under two minutes and 500 MB"
else
	fail "simulator log: over 200 MB gives its verdict in under two minutes and 500 MB"
fi
if grep -qE "very large \([0-9]+ MB, 3,320,0[0-9]+ lines\), its most frequent error line, 330,001 times: ERROR: Not a WAV file" <<< "$sim_reason"; then
	pass "simulator log: a large one is named in the reason with its most frequent error line"
else
	output="$sim_reason"
	fail "simulator log: a large one is named in the reason with its most frequent error line"
fi
rm -f "$work/sim_large.log" "$sim_out/godot.log"

# The report job (post_acceptance.ps1): one failing and one passing set of
# results, checked by post_acceptance_checks.sh so this file stays short.
results="$work/results"
mkdir -p "$results/simulator"
run_headset "SERIAL1\tdevice\n" "$(write_log fail 'Meltdown: acceptance: exit 1')"
cp -R "$out" "$results/headset"
cp "$work/simulator/result.json" "$results/simulator/"
passing="$work/passing"
mkdir -p "$passing/simulator"
run_headset "SERIAL1\tdevice\n" "$(write_log pass 'Meltdown: acceptance: exit 0')"
cp -R "$out" "$passing/headset"
cp "$work/simulator/result.json" "$passing/simulator/"
if ! "$tools/post_acceptance_checks.sh" "$results" "$passing"; then
	failures=$((failures + 1))
fi
