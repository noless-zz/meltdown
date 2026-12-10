# shellcheck shell=bash
# Sourced by test_update_quest.sh, whose run_scenario, count_lines, pass and fail
# it uses, and whose $one, $two, $script, $release_commit, $tmp and $failures it
# shares (moved out of it, #2064, so each file stays under 300 lines): a failed
# install, its retries and the wait for a headset (#210, #589).
# shellcheck disable=SC2154

# #210: adb fails with a blank reason on every attempt. Since #589 it is
# retried twice, not once.
BLANK=always run_scenario "$one"
kept="$(find "$tmp" -name meltdown-quest-debug.apk)"
if [ "$status" -ne 0 ] \
	&& [ "$(count_lines "^-s QUEST3A install -r /")" -eq 1 ] \
	&& [ "$(count_lines "^-s QUEST3A install -r --no-streaming /")" -eq 2 ] \
	&& grep -qxF "  adb gave no reason." <<< "$output" \
	&& ! grep -qxF "  Installed." <<< "$output"; then
	pass "a blank failure is retried twice without streaming, then says adb gave no reason"
else
	fail "a blank failure is retried twice without streaming, then says adb gave no reason (status $status)"
fi
if [ -n "$kept" ] && grep -qxF "  To try by hand: adb -s QUEST3A install -r \"$kept\"" <<< "$output"; then
	pass "a failed install prints the manual command and keeps the APK it names"
else
	fail "a failed install prints the manual command and keeps the APK it names"
fi

# #210: the streamed install fails blank, the unstreamed one works.
BLANK=streamed run_scenario "$one"
if [ "$status" -eq 0 ] \
	&& [ "$(count_lines " install -r ")" -eq 2 ] \
	&& [ "$(count_lines "install -r --no-streaming")" -eq 1 ] \
	&& grep -qxF "  Installed." <<< "$output" \
	&& ! grep -q "Install failed" <<< "$output" \
	&& [ "$(ls -A "$tmp")" = "meltdown-apk-cache" ]; then
	pass "a blank streamed failure that works without streaming reports Installed."
else
	fail "a blank streamed failure that works without streaming reports Installed. (status $status)"
fi

# #589: the connection is woken before the first install: wait, wake, install.
# (The build check before it, #1437, wakes it the same way.)
run_scenario "$one"
order="$(sed -n '/ shell pm path /,$p' <<< "$log" | grep -E "^-s QUEST3A (wait-for-device|shell true|install)" | cut -d' ' -f3- | cut -d' ' -f1-2)"
if [ "$status" -eq 0 ] && [ "$order" = $'wait-for-device\nshell true\ninstall -r' ]; then
	pass "waits for the headset and wakes it before the first install"
else
	fail "waits for the headset and wakes it before the first install (order: ${order//$'\n'/, })"
fi

# #589: blank, then `not found`, then success, as on the owner's headset.
SEQUENCE="blank notfound ok" run_scenario "$one"
order="$(sed -n '/ shell pm path /,$p' <<< "$log" | grep -E "^-s QUEST3A (wait-for-device|install)" | cut -d' ' -f3)"
if [ "$status" -eq 0 ] \
	&& [ "$(count_lines " install -r ")" -eq 3 ] \
	&& [ "$order" = $'wait-for-device\ninstall\nwait-for-device\ninstall\nwait-for-device\ninstall' ] \
	&& grep -qxF "  Installed." <<< "$output" \
	&& ! grep -q "Install failed" <<< "$output"; then
	pass "a headset that drops off and comes back is waited for and installed"
else
	fail "a headset that drops off and comes back is waited for and installed (status $status)"
fi

# #589: the headset stays `not found`: the plain reason, the manual command
# and the kept download; never more than two retries.
for gone in notfound offline; do
	SEQUENCE="$gone" run_scenario "$one"
	kept="$(find "$tmp" -name meltdown-quest-debug.apk)"
	if [ "$status" -ne 0 ] \
		&& [ "$(count_lines " install -r ")" -eq 3 ] \
		&& grep -q "the headset dropped off USB for a moment" <<< "$output" \
		&& ! grep -q "adb gave no reason" <<< "$output" \
		&& [ -n "$kept" ] \
		&& grep -qxF "  To try by hand: adb -s QUEST3A install -r \"$kept\"" <<< "$output"; then
		pass "a headset that stays $gone gets the plain reason and the manual command"
	else
		fail "a headset that stays $gone gets the plain reason and the manual command (status $status)"
	fi
done

# #589: the wait is bounded; a headset that never comes back does not hang.
started="$(date +%s)"
SEQUENCE="notfound" WAIT=hang run_scenario "$one"
took=$(($(date +%s) - started))
if [ "$status" -ne 0 ] && [ "$took" -lt 10 ] \
	&& [ "$(count_lines " install -r ")" -eq 1 ] \
	&& grep -q "did not come back within 1 s" <<< "$output" \
	&& grep -q "the headset dropped off USB for a moment" <<< "$output"; then
	pass "the wait for the headset gives up after the named time"
else
	fail "the wait for the headset gives up after the named time (status $status, ${took} s)"
fi
