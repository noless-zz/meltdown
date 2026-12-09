# shellcheck shell=bash
# The variables run_headset sets ($status, $output, $out, $log, $tmp) and $work come
# from test_device_acceptance.sh.
# shellcheck disable=SC2154
# Sourced by test_device_acceptance.sh, whose run_headset, write_log, status_of, pass
# and fail it uses (moved out of it, #2028): a passing suite, screenshots, a locked
# headset, failures, install retries and the activity lookup (#1392).

# A passing suite, still running for two polls. Screenshots come while it runs
# and show the game; the log is cleared, enlarged and streamed before the start.
EARLY_LOG="$(write_running_log)" EARLY_POLLS=2 \
	run_headset "SERIAL1\tdevice\n" "$(write_log pass 'Meltdown: acceptance: exit 0')"
if [ "$status" -eq 0 ] && [ "$(status_of "$out")" = "passed" ] && [ -f "$out/m1.json" ] \
	&& compgen -G "$out/screenshots/01-*s.png" > /dev/null \
	&& ! compgen -G "$out/screenshots/*-background.png" > /dev/null \
	&& ! grep -q "no screenshot was taken" <<< "$output" \
	&& grep -q "stub stream" "$out/device.log" && grep -q "Godot Engine" "$out/device.log" \
	&& [ "$(line_of "wait-for-device")" -lt "$(line_of "install -r")" ] \
	&& [ "$(line_of "logcat -G 16M")" -lt "$(line_of "logcat -c")" ] \
	&& [ "$(line_of "logcat -c")" -lt "$(line_of "logcat -v threadtime")" ] \
	&& [ "$(line_of "logcat -v threadtime")" -lt "$(line_of "am start")" ] \
	&& grep -q -- "-s SERIAL1 install -r" <<< "$log" \
	&& grep -q -- "am start -n io.github.nolesszz.meltdown/com.godot.game.GodotAppLauncher --es meltdown_acceptance m1" <<< "$log" \
		&& [ "$(grep -c -- "resolve-activity" <<< "$log")" -eq 1 ] && ! grep -q "Fell back" <<< "$output" \
	&& grep -q -- "settings put global stay_on_while_plugged_in 7" <<< "$log" \
	&& grep -q -- "settings put global stay_on_while_plugged_in 2" <<< "$log" \
	&& grep -q -- "automation_disable" <<< "$log" \
	&& grep -q "| m1 | basic_flight | pass |" <<< "$output" \
	&& grep -q "| m1 | frame_budget | pass: 90.0 Hz, 2700 frames: p99 11.40 ms |" <<< "$output"; then
	pass "passing suite: report, streamed log, screenshot in game, table, headset restored"
else
	fail "passing suite: report, streamed log, screenshot in game, table, headset restored"
fi

# A suite that ends before the first screenshot: no picture of whatever the
# headset shows after the game exits, and the summary warns.
run_headset "SERIAL1\tdevice\n" "$(write_log pass 'Meltdown: acceptance: exit 0')"
if [ "$status" -eq 0 ] && [ "$(status_of "$out")" = "passed" ] \
	&& ! compgen -G "$out/screenshots/*.png" > /dev/null \
	&& grep -q "Warning: no screenshot was taken while the game was in the foreground" "$(dirname "$out")/summary.md" \
	&& grep -q "::warning" <<< "$output"; then
	pass "suite ends before the first screenshot: none taken after the exit, summary warns"
else
	fail "suite ends before the first screenshot: none taken after the exit, summary warns"
fi

# A locked or sleeping headset: a clean skip that says so, nothing started, the headset restored.
for lock in keyguard asleep; do
	LOCKED="$lock" run_headset "SERIAL1\tdevice\n" "$(write_log pass 'Meltdown: acceptance: exit 0')"
	if [ "$status" -eq 0 ] && [ "$(status_of "$out")" = "skipped" ] \
		&& grep -q "Put the headset on and unlock it" <<< "$output" \
		&& grep -q "unattended nightly run needs the headset left unlocked" <<< "$output" \
		&& ! grep -q "am start" <<< "$log" && grep -q -- "stay_on_while_plugged_in 2" <<< "$log"; then
		pass "headset $lock: skipped with exit 0, nothing started, headset restored"
	else
		fail "headset $lock: skipped with exit 0, nothing started, headset restored"
	fi
done

# A lock the dumpsys flags miss: the game never reaches the foreground and no
# step starts, so the run skips instead of waiting out the timeout.
BACKGROUND=1 EARLY_LOG="Godot Engine v4.7.2.stable.official" EARLY_POLLS=99 \
	run_headset "SERIAL1\tdevice\n" "$(write_log pass 'Meltdown: acceptance: exit 0')"
if [ "$status" -eq 0 ] && [ "$(status_of "$out")" = "skipped" ] \
	&& grep -q "never reached the foreground" <<< "$output" \
	&& grep -q -- "stay_on_while_plugged_in 2" <<< "$log"; then
	pass "game never in the foreground: skipped with exit 0, headset restored"
else
	fail "game never in the foreground: skipped with exit 0, headset restored"
fi

# A failing step fails the job and is named.
run_headset "SERIAL1\tdevice\n" "$(write_log fail 'Meltdown: acceptance: exit 1')"
if [ "$status" -eq 1 ] && [ "$(status_of "$out")" = "failed" ] && grep -q "failed steps: m1/basic_flight" <<< "$output"; then
	pass "failing step: exit 1 naming suite and step"
else
	fail "failing step: exit 1 naming suite and step"
fi

# The game stops without a report.
DEAD=1 run_headset "SERIAL1\tdevice\n" "Godot Engine v4.7.2.stable.official"
if [ "$status" -eq 1 ] && grep -q "stopped before it printed a report" <<< "$output" \
	&& grep -q -- "stay_on_while_plugged_in 2" <<< "$log"; then
	pass "no report: exit 1 and the headset is restored"
else
	fail "no report: exit 1 and the headset is restored"
fi

# An install that fails without a reason, then with the headset gone (#589,
# #590), waits for the headset each time and goes on to the suite. The first
# wait is before the build check (#1437), the next three around the installs.
INSTALLS="blank notfound ok" run_headset "SERIAL1\tdevice\n" "$(write_log pass 'Meltdown: acceptance: exit 0')"
if [ "$status" -eq 0 ] && [ "$(status_of "$out")" = "passed" ] \
	&& [ "$(grep -c -- "install -r --no-streaming" <<< "$log")" -eq 2 ] \
	&& [ "$(grep -c -- "wait-for-device" <<< "$log")" -eq 4 ] \
	&& grep -q "dropped off USB for a moment; waiting" <<< "$output" \
	&& grep -q "am start" <<< "$log"; then
	pass "blank, then not found, then installed: waits, retries and runs the suite"
else
	fail "blank, then not found, then installed: waits, retries and runs the suite"
fi

# A headset that stays gone fails the install with the plain message, not the suite.
INSTALLS="notfound" run_headset "SERIAL1\tdevice\n" "$(write_log pass 'Meltdown: acceptance: exit 0')"
if [ "$status" -eq 1 ] && [ "$(status_of "$out")" = "failed" ] \
	&& grep -q "Install failed on SERIAL1: the headset dropped off USB for a moment and was not back in time" <<< "$output" \
	&& [ "$(grep -c -- "install -r" <<< "$log")" -eq 3 ] && ! grep -q "am start" <<< "$log"; then
	pass "headset never back: install fails with the plain message after two retries"
else
	fail "headset never back: install fails with the plain message after two retries"
fi

# A headset that never reappears for wait-for-device is given up on in time.
WAIT=hang DEVICE_WAIT=1 run_headset "SERIAL1\tdevice\n" "$(write_log pass 'Meltdown: acceptance: exit 0')"
if [ "$status" -eq 1 ] && grep -q "Install failed on SERIAL1: the headset dropped off USB" <<< "$output" \
	&& ! grep -q "install -r" <<< "$log"; then
	pass "wait-for-device hangs: gives up after the wait, installs nothing"
else
	fail "wait-for-device hangs: gives up after the wait, installs nothing"
fi

launcher="am start -n io.github.nolesszz.meltdown/com.godot.game.GodotAppLauncher --es meltdown_acceptance m1"

# The activity lookup prints nothing usable right after an install (#1392): it
# is asked three times, then the exported launcher is started and the output
# says it fell back and why.
RESOLVES="empty" run_headset "SERIAL1\tdevice\n" "$(write_log pass 'Meltdown: acceptance: exit 0')"
if [ "$status" -eq 0 ] && [ "$(status_of "$out")" = "passed" ] \
	&& [ "$(grep -c -- "resolve-activity" <<< "$log")" -eq 3 ] \
	&& grep -q "Fell back to io.github.nolesszz.meltdown/com.godot.game.GodotAppLauncher because the activity lookup printed no activity on all 3 tries" <<< "$output" \
	&& [ "$(grep -c -- "am start" <<< "$log")" -eq 1 ] && grep -q -- "$launcher" <<< "$log"; then
	pass "empty activity lookup: asked three times, falls back to the launcher and says so"
else
	fail "empty activity lookup: asked three times, falls back to the launcher and says so"
fi

# An empty answer, then a usable one: the second try is used and nothing falls back.
RESOLVES="empty ok" run_headset "SERIAL1\tdevice\n" "$(write_log pass 'Meltdown: acceptance: exit 0')"
if [ "$status" -eq 0 ] && [ "$(grep -c -- "resolve-activity" <<< "$log")" -eq 2 ] \
	&& ! grep -q "Fell back" <<< "$output" && grep -q -- "$launcher" <<< "$log"; then
	pass "activity lookup empty once: retried, no fallback"
else
	fail "activity lookup empty once: retried, no fallback"
fi

# The lookup names an activity Android will not start from adb: the start is
# retried once with the launcher and the suite runs (#1392).
RESOLVED="com.godot.game.GodotApp" NOT_EXPORTED="com.godot.game.GodotApp" \
	run_headset "SERIAL1\tdevice\n" "$(write_log pass 'Meltdown: acceptance: exit 0')"
if [ "$status" -eq 0 ] && [ "$(status_of "$out")" = "passed" ] \
	&& grep -q "refused io.github.nolesszz.meltdown/com.godot.game.GodotApp as not exported; trying" <<< "$output" \
	&& [ "$(grep -c -- "am start" <<< "$log")" -eq 2 ] && grep -q -- "$launcher" <<< "$log"; then
	pass "activity not exported: retried once with the launcher, suite runs"
else
	fail "activity not exported: retried once with the launcher, suite runs"
fi

# The launcher itself refused: no second retry, the suite fails saying why.
RESOLVES="empty" NOT_EXPORTED="com.godot.game.GodotAppLauncher" \
	run_headset "SERIAL1\tdevice\n" "$(write_log pass 'Meltdown: acceptance: exit 0')"
if [ "$status" -eq 1 ] && [ "$(status_of "$out")" = "failed" ] \
	&& grep -q "The game did not start" <<< "$output" && [ "$(grep -c -- "am start" <<< "$log")" -eq 1 ]; then
	pass "launcher refused: fails once, no retry loop"
else
	fail "launcher refused: fails once, no retry loop"
fi
