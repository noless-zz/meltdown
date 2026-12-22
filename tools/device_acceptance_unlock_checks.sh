# shellcheck shell=bash
# The variables run_headset sets ($status, $output, $out, $log) and $tools come from
# test_device_acceptance.sh.
# shellcheck disable=SC2154
# Sourced by test_device_acceptance.sh, whose run_headset, write_log, status_of, pass
# and fail it uses (#2858): -UnlockWaitSeconds waits for the owner to unlock the headset.

# Runs Wait-HeadsetUnlock on its own with a headset that answers from a list and a
# made-up clock that only Start-Sleep moves, so long waits take no time.
# $1: -UnlockWaitSeconds; $2: one answer per look (`open`, `keyguard`, `asleep` or
# `gone`), the last repeats. The wait is cut off after 100000 s ("stopped by the test").
# Prints what the script says, then "lock=... waited=... looks=... wakes=...".
unlock_wait() {
	# The single-quoted text is PowerShell, not bash.
	# shellcheck disable=SC2016
	UNLOCK_TOOLS="$tools" UNLOCK_WAIT="$1" UNLOCK_ANSWERS="$2" pwsh -NoProfile -NonInteractive -Command '
		$ErrorActionPreference = "Stop"
		. (Join-Path $env:UNLOCK_TOOLS "acceptance_unlock.ps1")
		$script:answers = $env:UNLOCK_ANSWERS -split " "
		$script:now = 0
		$script:looks = 0
		$script:wakes = 0
		$script:answer = ""
		function Read-Answer {
			$script:answer = $script:answers[[Math]::Min($script:looks, $script:answers.Count - 1)]
			$script:looks += 1
		}
		function Test-DeviceReachable { Read-Answer; return $script:answer -ne "gone" }
		function Wait-Reconnect { param($Seconds, $PollSeconds) return $false }
		function Get-HeadsetLockReason {
			if ([int]$env:UNLOCK_WAIT -eq 0) { Read-Answer }
			if ($script:answer -eq "keyguard") { return "the headset is locked" }
			if ($script:answer -eq "asleep") { return "the headset is asleep (asleep)" }
			return $null
		}
		function Send-HeadsetWake { $script:wakes += 1 }
		function Get-UnlockElapsed { param($Clock) return $script:now }
		function Start-Sleep {
			param($Seconds)
			$script:now += $Seconds
			if ($script:now -gt 100000) { throw "stopped by the test" }
		}
		try {
			$done = Wait-HeadsetUnlock -WaitSeconds ([int]$env:UNLOCK_WAIT) -PollSeconds 5 -WakeSeconds 3
			$reason = if ($done.Lock) { Format-UnlockSkip $done } else { "" }
			Write-Host "lock=$reason waited=$($done.Waited) looks=$script:looks wakes=$script:wakes"
		} catch {
			Write-Host "$($_.Exception.Message) at $script:now s"
		}
	' 2>&1
}

# $1: what the case is called, $2 and $3: as unlock_wait's, $4: the last line, $5: how
# often it asks the owner to unlock the headset.
expect_wait() {
	output="$(unlock_wait "$2" "$3")"
	if [ "$(tail -n 1 <<< "$output")" = "$4" ] \
		&& [ "$(grep -c "Put the headset on and unlock it" <<< "$output")" -eq "$5" ]; then
		pass "$1"
	else
		fail "$1"
	fi
}

expect_wait "unlock wait: unlocked at the start, no wait" 600 "open" \
	"lock= waited=0 looks=1 wakes=0" 0
expect_wait "unlock wait: unlocked after three polls, looked at once more, goes on" 600 "keyguard keyguard keyguard open" \
	"lock= waited=18 looks=5 wakes=1" 1
expect_wait "unlock wait: time runs out, the reason says how long it waited" 12 "keyguard" \
	"lock=the headset is locked, after waiting 12 s for it to be unlocked waited=12 looks=4 wakes=0" 1
expect_wait "unlock wait: 0 looks once and does not wait" 0 "keyguard open" \
	"lock=the headset is locked waited=0 looks=1 wakes=0" 0
expect_wait "unlock wait: a negative value has no limit" -1 "keyguard" "stopped by the test at 100005 s" 1
expect_wait "unlock wait: locked again at the second look, waits on" 600 "keyguard open keyguard open" \
	"lock= waited=16 looks=5 wakes=2" 1
expect_wait "unlock wait: locked again until the time runs out" 9 "keyguard open keyguard" \
	"lock=the headset is locked, after waiting 9 s for it to be unlocked waited=9 looks=4 wakes=1" 1
expect_wait "unlock wait: a sleeping headset is woken at each poll" 600 "asleep asleep asleep open" \
	"lock= waited=18 looks=5 wakes=3" 1
expect_wait "unlock wait: a headset gone from adb is not taken as unlocked" 600 "keyguard gone gone open" \
	"lock= waited=18 looks=5 wakes=1" 1

# The bell rings once, as the wait starts.
output="$(unlock_wait 600 "keyguard keyguard keyguard open")"
if [ "$(tr -cd '\a' <<< "$output" | wc -c)" -eq 1 ] && grep -q $'\aPut the headset on' <<< "$output" \
	&& ! grep -q $'\e' <<< "$output"; then
	pass "unlock wait: the bell rings once, no colour codes"
else
	fail "unlock wait: the bell rings once, no colour codes"
fi

# The whole script: locked, then unlocked at the second poll, and the suite runs.
LOCKED="keyguard keyguard open" EXTRA_ARGS="-UnlockWaitSeconds 60" \
	run_headset "SERIAL1\tdevice\n" "$(write_log pass 'Meltdown: acceptance: exit 0')"
if [ "$status" -eq 0 ] && [ "$(status_of "$out")" = "passed" ] \
	&& grep -q "Put the headset on and unlock it: the headset is locked. Waiting up to 60 s" <<< "$output" \
	&& grep -q "The headset is unlocked after" <<< "$output" \
	&& [ "$(grep -c "dumpsys power" <<< "$log")" -eq 4 ] && grep -q "am start -n" <<< "$log"; then
	pass "-UnlockWaitSeconds: waits for the unlock, then runs the suite"
else
	fail "-UnlockWaitSeconds: waits for the unlock, then runs the suite"
fi

# Never unlocked: skipped as without the flag, with the time in the reason.
LOCKED="keyguard" EXTRA_ARGS="-UnlockWaitSeconds 1" \
	run_headset "SERIAL1\tdevice\n" "$(write_log pass 'Meltdown: acceptance: exit 0')"
if [ "$status" -eq 0 ] && [ "$(status_of "$out")" = "skipped" ] \
	&& grep -qE "Nothing ran: the headset is locked, after waiting [0-9]+ s for it to be unlocked\. Put the headset on" <<< "$output" \
	&& ! grep -q "am start -n" <<< "$log" && grep -q -- "stay_on_while_plugged_in 2" <<< "$log"; then
	pass "-UnlockWaitSeconds runs out: skipped with exit 0, says how long, headset restored"
else
	fail "-UnlockWaitSeconds runs out: skipped with exit 0, says how long, headset restored"
fi

# The default, as the unattended runs use it: one look and the skip of before.
LOCKED="keyguard open" run_headset "SERIAL1\tdevice\n" "$(write_log pass 'Meltdown: acceptance: exit 0')"
if [ "$status" -eq 0 ] && [ "$(status_of "$out")" = "skipped" ] \
	&& grep -q "Nothing ran: the headset is locked\. Put the headset on" <<< "$output" \
	&& ! grep -q "Waiting up to .* s (-UnlockWaitSeconds)" <<< "$output" \
	&& [ "$(grep -c "dumpsys power" <<< "$log")" -eq 1 ]; then
	pass "without -UnlockWaitSeconds: a locked headset skips at once"
else
	fail "without -UnlockWaitSeconds: a locked headset skips at once"
fi
