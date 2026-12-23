<#
Waiting for the owner to unlock the headset before a run (#2858), for
device_acceptance.ps1 -UnlockWaitSeconds. Dot-sourced after acceptance_headset.ps1,
whose Get-HeadsetLockReason, Test-DeviceReachable, Wait-Reconnect and Invoke-Device it
uses. It holds only functions. Runs in Windows PowerShell 5.1 and PowerShell 7.
#>

# Turns the display on and covers the proximity sensor, which would blank it with
# nobody wearing the headset.
function Send-HeadsetWake {
	Invoke-Device @('shell', 'input', 'keyevent', 'KEYCODE_WAKEUP') | Out-Null
	Invoke-Device @('shell', 'am', 'broadcast', '-a', 'com.oculus.vrpowermanager.prox_close') | Out-Null
}

# Why the headset is not ready, or $null. A headset that sleeps can drop off Wi-Fi, and
# then dumpsys gives no text, which Get-HeadsetLockReason reads as unlocked: so ask
# whether it answers first.
function Get-UnlockBlocker {
	if (-not (Test-DeviceReachable) -and -not (Wait-Reconnect -Seconds 0 -PollSeconds 0)) {
		return 'the headset does not answer on adb'
	}
	return Get-HeadsetLockReason
}

# Seconds since the wait began; a function so the tests can use a made-up clock.
function Get-UnlockElapsed {
	param($Clock)
	return $Clock.Elapsed.TotalSeconds
}

# The lock check before the start. $WaitSeconds: 0 looks once, a positive number waits
# that long for the owner, a negative one waits with no limit. Returns Lock, the reason
# the headset still cannot show the game ($null: go on), and Waited, in seconds.
function Wait-HeadsetUnlock {
	param([int]$WaitSeconds, [int]$PollSeconds, [int]$WakeSeconds)
	if ($WaitSeconds -eq 0) {
		return [pscustomobject]@{ Lock = (Get-HeadsetLockReason); Waited = 0 }
	}
	$lock = Get-UnlockBlocker
	if (-not $lock) {
		return [pscustomobject]@{ Lock = $null; Waited = 0 }
	}
	$limit = if ($WaitSeconds -gt 0) { "up to $WaitSeconds s" } else { 'with no limit' }
	$clock = [Diagnostics.Stopwatch]::StartNew()
	# `a rings the console's bell: a sweep asks again before each setting.
	Write-Host "`aPut the headset on and unlock it: $lock. Waiting $limit (-UnlockWaitSeconds)."
	while ($true) {
		$elapsed = Get-UnlockElapsed $clock
		if ($WaitSeconds -gt 0 -and $elapsed -ge $WaitSeconds) {
			return [pscustomobject]@{ Lock = $lock; Waited = [int]$elapsed }
		}
		$pause = $PollSeconds
		if ($WaitSeconds -gt 0) {
			$pause = [int][Math]::Min($PollSeconds, [Math]::Ceiling($WaitSeconds - $elapsed))
		}
		Start-Sleep -Seconds $pause
		$lock = Get-UnlockBlocker
		if ($lock) {
			# With the sensor covered, putting the headset on does not wake it.
			if ($lock -match 'asleep') {
				Send-HeadsetWake
			}
			continue
		}
		# It can lock again at once, so look a second time just before going on.
		Send-HeadsetWake
		Start-Sleep -Seconds $WakeSeconds
		$lock = Get-UnlockBlocker
		if (-not $lock) {
			$waited = [int](Get-UnlockElapsed $clock)
			Write-Host "The headset is unlocked after $waited s; going on with the run."
			return [pscustomobject]@{ Lock = $null; Waited = $waited }
		}
		Write-Host "Not ready again: $lock. Still waiting for you to unlock it."
	}
}

# The reason of a run skipped at the lock check, with the time it waited, if it did.
function Format-UnlockSkip {
	param($Unlock)
	if ($Unlock.Waited -le 0) {
		return $Unlock.Lock
	}
	return "$($Unlock.Lock), after waiting $($Unlock.Waited) s for it to be unlocked"
}
