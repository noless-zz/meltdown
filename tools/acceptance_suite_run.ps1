# Steps 4 to 7 of device_acceptance.ps1 (#154): keep the headset awake, start the
# game, wait for the exit line taking screenshots, then restore the headset. Dot-sourced
# by it so the entry point stays short (#2028). It reads the entry point's parameters
# and variables from its scope and leaves what the verdict needs in script scope:
# $godotLines, $exitCode, $shots, $foregroundShots, $blocked, $dropped, $crashed,
# $progress and $recording.
function Invoke-HeadsetSuite {
	# 4. Keep the headset awake for the run; the finally block below restores it.
	$stayOn = (Invoke-Device @('shell', 'settings', 'get', 'global', 'stay_on_while_plugged_in')).Text.Trim()
	if ($stayOn -notmatch '^\d+$') {
		$stayOn = '0'
	}
	$deviceLogPath = Join-Path $OutDir 'device.log'

	try {
		Invoke-Device @('shell', 'settings', 'put', 'global', 'stay_on_while_plugged_in', '7') | Out-Null
		Invoke-Device @('shell', 'input', 'keyevent', 'KEYCODE_WAKEUP') | Out-Null
		# The proximity sensor would blank the display with nobody wearing the headset.
		Invoke-Device @('shell', 'am', 'broadcast', '-a', 'com.oculus.vrpowermanager.prox_close') | Out-Null
		Start-Sleep -Seconds $WakeSeconds

		# A locked or sleeping headset never lets the game run (#599): skip, do not hang.
		$lock = Get-HeadsetLockReason
		if ($lock) {
			Stop-Run 'skipped' "Nothing ran: $lock. $lockAdvice"
		}

		# 5. Start the game with the acceptance extra, the log cleared and streamed
		# from before the start so the engine banner and start-up lines are kept.
		$lookup = Resolve-GameActivity -Package $package -Fallback $fallbackActivity -RetrySeconds $ResolveRetrySeconds
		$activity = $lookup.Activity
		if ($lookup.Reason) {
			Write-Host "Fell back to $activity because $($lookup.Reason)."
		}
		Invoke-Device @('shell', 'am', 'force-stop', $package) | Out-Null
		if (-not (Invoke-Device @('logcat', '-G', $LogBufferSize)).Ok) {
			Write-Host "The headset refused a $LogBufferSize log buffer; keeping its own size."
		}
		Invoke-Device @('logcat', '-c') | Out-Null
		Clear-HeadsetReports -Package $package | Out-Null
		$stream = Start-LogStream -Path $deviceLogPath
		if ($Record) {
			$script:recording = Start-Recording -Tools $recordTools -Serial $script:serial -OutDir $OutDir -Settings (Get-RecordSettings)
		}
		Write-Host "Starting $activity with $intentExtra=$Suite"
		$started = Invoke-Device (@('shell', 'am', 'start', '-n', $activity) + $startExtras)
		if ((Test-NotExported $started.Text) -and $activity -ne $fallbackActivity) {
			Write-Host "Android refused $activity as not exported; trying $fallbackActivity once."
			$activity = $fallbackActivity
			$started = Invoke-Device (@('shell', 'am', 'start', '-n', $activity) + $startExtras)
		}
		if (-not $started.Ok -or $started.Text -match 'Error|Exception') {
			Write-Host $started.Text
			Stop-Run 'failed' "The game did not start: $(Format-Cell $started.Text)"
		}

		# 6. Wait for the exit line. Screenshots are taken while the suite runs:
		# on each new step line and every $ScreenshotEverySeconds, never before the
		# first poll or after the exit line (the owner's first run only caught the
		# room after the game had exited, #599).
		New-Item -ItemType Directory -Force -Path $shotDir | Out-Null
		$clock = [Diagnostics.Stopwatch]::StartNew()
		if ($script:recording) {
			$script:recording.Offset = $script:recording.Clock.Elapsed.TotalSeconds
		}
		# A line as each step starts and ends, for whoever watches the headset picture (#1438).
		$script:progress = New-ProgressState -Suite $Suite
		$nextShot = $ScreenshotEverySeconds
		$stepLines = 0
		$seenForeground = $false
		$script:crashed = $false
		while ($true) {
			$poll = Invoke-Device @('logcat', '-d', '-v', 'raw', 'godot:V', '*:S')
			if ($poll.Ok) {
				$script:godotLines = $poll.Text -split "`n"
				Write-ProgressLines (Get-ProgressLines -State $script:progress -Lines $script:godotLines -Elapsed $clock.Elapsed.TotalSeconds)
			} elseif (-not (Test-DeviceReachable)) {
				# An adb that cannot reach the headset is not a crash (#1436): wait for it.
				if ($script:dropped = Resume-AfterDrop $ReconnectSeconds $ReconnectPollSeconds $clock) { break }
				continue
			}
			$script:exitCode = Get-AcceptanceExitCode $script:godotLines
			if ($null -ne $script:exitCode) {
				break
			}
			$elapsed = $clock.Elapsed.TotalSeconds
			$stepCount = @($script:godotLines | Where-Object { $_ -match 'Meltdown: acceptance: step ' }).Count
			$foreground = Test-GameForeground -Package $package
			if ($foreground) {
				$seenForeground = $true
			}
			if ($script:shots -lt $MaxScreenshots -and ($stepCount -gt $stepLines -or $elapsed -ge $nextShot)) {
				$suffix = if ($foreground) { '' } else { '-background' }
				if (Save-Screenshot (Join-Path $shotDir ('{0:D2}-{1:D4}s{2}.png' -f ($script:shots + 1), [int]$elapsed, $suffix))) {
					$script:shots += 1
					$script:foregroundShots += [int]$foreground
				}
				$nextShot = $elapsed + $ScreenshotEverySeconds
			}
			$stepLines = $stepCount
			if ($elapsed -ge $TimeoutSeconds) {
				break
			}
			if ($elapsed -ge $StartGraceSeconds -and -not (Invoke-Device @('shell', 'pidof', $package)).Ok) {
				if (Test-DeviceReachable) {
					$script:crashed = $true
					break
				}
				if ($script:dropped = Resume-AfterDrop $ReconnectSeconds $ReconnectPollSeconds $clock) { break }
				continue
			}
			if ($elapsed -ge $ForegroundGraceSeconds -and -not $seenForeground -and $stepCount -eq 0) {
				$script:blocked = Get-HeadsetLockReason
				if (-not $script:blocked) {
					$script:blocked = 'the headset is probably locked or showing a system dialog'
				}
				$script:blocked = "the game never reached the foreground within $ForegroundGraceSeconds s ($script:blocked)"
				break
			}
			Start-Sleep -Seconds $PollSeconds
		}
	} finally {
		# 7. Whatever happened: the full log, the game stopped, the headset as it was.
		Stop-Recording $script:recording
		Stop-LogStream -Process $stream -Path $deviceLogPath
		if (-not (Test-Path -LiteralPath $deviceLogPath) -or (Get-Item -LiteralPath $deviceLogPath).Length -eq 0) {
			# No stream (it could not start, or the run stopped before the game did):
			# what the headset's buffer still holds.
			$deviceLog = Invoke-Device @('logcat', '-d', '-v', 'threadtime')
			Write-Utf8File -Path $deviceLogPath -Text $deviceLog.Text
		} elseif ($script:drops -gt 0 -and -not $script:dropped) {
			# The stream ended at the drop; the headset's buffer still holds the rest.
			$rest = Invoke-Device @('logcat', '-d', '-v', 'threadtime')
			Add-Utf8File -Path $deviceLogPath -Text ("`n--- the stream ended at an adb drop; the headset's log buffer at the end ---`n" + $rest.Text)
		}
		Invoke-Device @('shell', 'am', 'force-stop', $package) | Out-Null
		Invoke-Device @('shell', 'am', 'broadcast', '-a', 'com.oculus.vrpowermanager.automation_disable') | Out-Null
		Invoke-Device @('shell', 'settings', 'put', 'global', 'stay_on_while_plugged_in', $stayOn) | Out-Null
	}
}
