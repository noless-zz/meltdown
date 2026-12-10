# shellcheck shell=bash
# How update_quest.sh waits for a headset and installs on it (#210, #589),
# moved out of it so the script stays under the 300-line limit (#2064).
# Sourced by update_quest.sh, never run on its own: it defines functions only.
# They read the script's $device_wait_seconds, $install_retries and $apk, and
# install_apk sets its $output.
# shellcheck disable=SC2154

# Waits up to $device_wait_seconds for adb to list the headset again, then
# runs a trivial shell command to wake the connection (#589). `adb
# wait-for-device` has no timeout of its own, and macOS has no `timeout`, so
# it runs in the background and is stopped when time is up.
wait_for_device() {
	local serial="$1"
	local ticks=$((device_wait_seconds * 5))
	local pid
	adb -s "$serial" wait-for-device > /dev/null 2>&1 &
	pid=$!
	while kill -0 "$pid" 2> /dev/null; do
		if [ "$ticks" -le 0 ]; then
			kill "$pid" 2> /dev/null || true
			wait "$pid" 2> /dev/null || true
			return 1
		fi
		sleep 0.2
		ticks=$((ticks - 1))
	done
	wait "$pid" || return 1
	adb -s "$serial" shell true > /dev/null 2>&1
}

# adb's text when the headset was not on adb at that moment (#589).
dropped_off() {
	grep -qE "device( '[^']*')? not found|device offline|did not come back" <<< "$1"
}

# A failure with no `Failure [...]` part (#210), or with the headset `not
# found` or `offline` (#589), is the headset dropping off adb for a moment
# after being plugged in or woken. So the script waits for the headset and
# retries without streaming, up to $install_retries times. A failure with a
# reason is not retried: the reason will not change. Sets $output to the last
# attempt's text.
install_apk() {
	local serial="$1"
	local attempt=0
	if output="$(adb -s "$serial" install -r "$apk" 2>&1)"; then
		return 0
	fi
	while [ "$attempt" -lt "$install_retries" ]; do
		if grep -q 'Failure \[' <<< "$output"; then
			return 1
		fi
		attempt=$((attempt + 1))
		if dropped_off "$output"; then
			echo "  The headset dropped off USB for a moment; waiting for it, then trying again with --no-streaming..."
		else
			echo "  adb gave no reason; waiting for the headset, then trying again with --no-streaming..."
		fi
		if ! wait_for_device "$serial"; then
			output="$output"$'\n'"The headset did not come back within $device_wait_seconds s."
			return 1
		fi
		if output="$(adb -s "$serial" install -r --no-streaming "$apk" 2>&1)"; then
			return 0
		fi
	done
	return 1
}

# Always ends with adb's reason, or a plain statement that it gave none, and
# the command to try by hand.
report_failure() {
	local serial="$1"
	local reason line
	echo "  Install failed on $serial:" >&2
	while IFS= read -r line; do
		echo "    $line" >&2
	done <<< "$output"
	reason="$(grep -o 'Failure \[.*\]' <<< "$output" | head -n 1 || true)"
	if [ -n "$reason" ]; then
		echo "  Reason: $reason" >&2
	elif dropped_off "$output"; then
		echo "  Reason: the headset dropped off USB for a moment and was not back in time." >&2
		echo "  Check the cable and that the headset is awake, then run this again." >&2
	else
		echo "  adb gave no reason." >&2
	fi
	echo "  To try by hand: adb -s $serial install -r \"$apk\"" >&2
}
