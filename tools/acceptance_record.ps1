<#
Recording the headset while a suite runs, cut into one clip per step (#1848,
DEV-6, DEV-8): device_acceptance.ps1 -Record.

A two-hour nightly run made one 7.1 GB file, which the owner's chat session
could not open (it reads at most 400 MB per file). So scrcpy records at the
bitrate and size in acceptance_record.json, and after the run ffmpeg cuts the
steps that need looking at (failed, timed out, or still running when the run
ended) into `clips/<suite>-<nn>-<step>-<RESULT>.mkv` beside the report, without
re-encoding. The step times come from the progress lines' state
(acceptance_progress.ps1), measured from when scrcpy started.

Nothing is installed: a missing scrcpy stops the run before it starts, a missing
ffmpeg keeps the whole video and its step list. MELTDOWN_SCRCPY and
MELTDOWN_FFMPEG name the programs when they are not on the PATH.

Dot-sourced by device_acceptance.ps1. Runs in Windows PowerShell 5.1 and
PowerShell 7, so nothing here uses 7-only syntax.
#>

$script:RecordKeptResults = @('FAIL', 'TIMEOUT', 'RUNNING')
$script:RecordVideoName = 'recording.mkv'
$script:RecordStepsName = 'recording-steps.csv'
$script:RecordClipDir = 'clips'
$script:Invariant = [Globalization.CultureInfo]::InvariantCulture

function Get-RecordSettings {
	param([string]$Path = (Join-Path $PSScriptRoot 'acceptance_record.json'))
	return (Get-Content -Raw -Encoding UTF8 -LiteralPath $Path | ConvertFrom-Json)
}

# The program's full path, from $Override (a name or a path) or $Name on the PATH; $null when missing.
function Find-RecordTool {
	param([string]$Name, [string]$Override)
	$wanted = $Name
	if ($Override) {
		$wanted = $Override
	}
	$found = Get-Command $wanted -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
	if ($found) {
		return $found.Source
	}
	return $null
}

# Which programs -Record can use. Problem: why the run cannot record at all.
# Warning: what is lost without ffmpeg.
function Get-RecordTools {
	$scrcpy = Find-RecordTool 'scrcpy' $env:MELTDOWN_SCRCPY
	$ffmpeg = Find-RecordTool 'ffmpeg' $env:MELTDOWN_FFMPEG
	$problem = ''
	$warning = ''
	if (-not $scrcpy) {
		$problem = '-Record needs scrcpy, which is not on the PATH (nor named by MELTDOWN_SCRCPY). Nothing was installed. Get it from https://github.com/Genymobile/scrcpy and put its folder on the PATH, or run without -Record.'
	}
	if (-not $ffmpeg) {
		$warning = 'ffmpeg is not on the PATH (nor named by MELTDOWN_FFMPEG), so the recording is not cut into clips: the whole video and its step list are kept. Nothing was installed. Get ffmpeg from https://ffmpeg.org and put its bin folder on the PATH to get clips.'
	}
	return @{ Scrcpy = $scrcpy; Ffmpeg = $ffmpeg; Problem = $problem; Warning = $warning }
}

# scrcpy's arguments. Start-Process joins them with spaces, so the path is quoted.
function Get-ScrcpyArguments {
	param([string]$Serial, [string]$Path, $Settings)
	$list = @('-s', $Serial, "--record=`"$Path`"", '-b', [string]$Settings.bitrate, '-m', [string]$Settings.max_size)
	foreach ($extra in @($Settings.extra_args)) {
		if ($extra) {
			$list += [string]$extra
		}
	}
	return , $list
}

# Starts scrcpy; returns the recording's state, or $null (said) when it could not start.
function Start-Recording {
	param([hashtable]$Tools, [string]$Serial, [string]$OutDir, $Settings)
	$path = Join-Path $OutDir $script:RecordVideoName
	$log = Join-Path $OutDir 'recording.log'
	Remove-Item -LiteralPath $path -ErrorAction SilentlyContinue
	$arguments = Get-ScrcpyArguments -Serial $Serial -Path $path -Settings $Settings
	try {
		$process = Start-Process -FilePath $Tools.Scrcpy -ArgumentList $arguments -NoNewWindow -PassThru `
			-RedirectStandardOutput $log -RedirectStandardError "$log.err"
	} catch {
		Write-Host "Could not start scrcpy: $($_.Exception.Message)"
		return $null
	}
	Write-Host "Recording the headset to $path (scrcpy $($arguments -join ' '))"
	return @{
		Process = $process
		Path = $path
		Clock = [Diagnostics.Stopwatch]::StartNew()
		# Seconds into the video when the suite's clock started; set by the caller.
		Offset = 0.0
		End = 0.0
		Tools = $Tools
		Settings = $Settings
	}
}

# Closing scrcpy's window lets it finish the file; it is stopped only if it does not close.
function Stop-Recording {
	param([hashtable]$Recording)
	if ($null -eq $Recording) {
		return
	}
	$Recording.End = $Recording.Clock.Elapsed.TotalSeconds
	$process = $Recording.Process
	$Recording.EndedEarly = $false
	try {
		if ($process.HasExited) {
			$Recording.EndedEarly = $true
			return
		}
		$closed = $false
		try {
			$closed = $process.CloseMainWindow()
		} catch { }
		if (-not ($closed -and $process.WaitForExit([int]$Recording.Settings.stop_wait_seconds * 1000))) {
			$process.Kill()
			$process.WaitForExit(5000) | Out-Null
		}
	} catch { }
}

# FAIL, TIMEOUT, RUNNING (no end seen), PASS or SKIPPED for a step the progress lines recorded.
function Get-ClipResult {
	param($Step)
	if (-not $Step.Result) {
		return 'RUNNING'
	}
	if ($Step.Result -eq 'fail' -and $Step.Message -match 'timed out|ran out of') {
		return 'TIMEOUT'
	}
	return ([string]$Step.Result).ToUpper()
}

# The clips to cut: one per kept step, its cut points in video seconds with
# $Pad on each side, inside 0..$VideoEnd. $Steps are the progress state's
# steps, timed in the suite clock's seconds, $Offset seconds into the video.
function Get-RecordClips {
	param($Steps, [double]$Offset, [double]$VideoEnd, [double]$Pad, [switch]$KeepPassing)
	$clips = New-Object System.Collections.Generic.List[object]
	foreach ($step in $Steps) {
		$result = Get-ClipResult $step
		if (-not $KeepPassing -and $result -notin $script:RecordKeptResults) {
			continue
		}
		$end = $VideoEnd
		if ($null -ne $step.End) {
			$end = [double]$step.End + $Offset
		}
		$from = [Math]::Max(0.0, [double]$step.Start + $Offset - $Pad)
		$to = [Math]::Min($VideoEnd, $end + $Pad)
		$id = ([string]$step.Id) -replace '[^A-Za-z0-9_.-]', '_'
		$suite = ([string]$step.Suite) -replace '[^A-Za-z0-9_.-]', '_'
		$clips.Add([pscustomobject]@{
			Suite = [string]$step.Suite
			Id = [string]$step.Id
			Result = $result
			Start = [Math]::Round($from, 3)
			Length = [Math]::Round([Math]::Max(0.0, $to - $from), 3)
			Name = ('{0}-{1:D2}-{2}-{3}.mkv' -f $suite, [int]$step.Index, $id, $result)
		})
	}
	return , $clips.ToArray()
}

function Format-RecordSeconds {
	param([double]$Seconds)
	return $Seconds.ToString('0.###', $script:Invariant)
}

# Every step with its times in the video, so the video can be searched without ffmpeg.
function Write-RecordSteps {
	param($Steps, [double]$Offset, [double]$VideoEnd, [string]$Path)
	$lines = @('suite,number,step,result,start_s,end_s')
	foreach ($step in $Steps) {
		$end = $VideoEnd
		if ($null -ne $step.End) {
			$end = [double]$step.End + $Offset
		}
		$lines += '{0},{1},{2},{3},{4},{5}' -f $step.Suite, $step.Index, $step.Id, (Get-ClipResult $step),
			(Format-RecordSeconds ([double]$step.Start + $Offset)), (Format-RecordSeconds $end)
	}
	Write-Utf8File -Path $Path -Text (($lines -join "`n") + "`n")
}

# One clip cut without re-encoding; whether it was written.
function Invoke-ClipCut {
	param([string]$Ffmpeg, [string]$Video, $Clip, [string]$Path)
	$cutArgs = @('-hide_banner', '-loglevel', 'error', '-y', '-ss', (Format-RecordSeconds $Clip.Start), '-i', $Video,
		'-t', (Format-RecordSeconds $Clip.Length), '-c', 'copy', $Path)
	$previous = $ErrorActionPreference
	$ErrorActionPreference = 'Continue'
	try {
		$text = & $Ffmpeg @cutArgs 2>&1 | ForEach-Object { "$_" }
		$ok = ($LASTEXITCODE -eq 0)
	} finally {
		$ErrorActionPreference = $previous
	}
	if ($ok -and (Test-Path -LiteralPath $Path) -and (Get-Item -LiteralPath $Path).Length -gt 0) {
		return $true
	}
	Write-Host "ffmpeg could not cut $Path`: $(@($text) -join ' ')"
	return $false
}

# After the run: the step list, the clips, the whole file deleted unless
# -KeepFull or a clip failed. Returns @{ Clips (cut, with Path relative to
# $OutDir); Lines (for the summary); Warnings }.
function Complete-Recording {
	param([hashtable]$Recording, $Steps, [string]$OutDir, [switch]$KeepPassing, [switch]$KeepFull)
	$lines = New-Object System.Collections.Generic.List[string]
	$warnings = New-Object System.Collections.Generic.List[string]
	$cut = New-Object System.Collections.Generic.List[object]
	$lines.Add('Recorded: scrcpy captured the headset during this run, so frame times may be higher than without it (#1847, #1855); frame-time results are marked "recorded".')
	$video = $Recording.Path
	if (-not (Test-Path -LiteralPath $video)) {
		$warnings.Add("scrcpy left no video at $video (see recording.log beside the report).")
		return @{ Clips = $cut.ToArray(); Lines = $lines.ToArray(); Warnings = $warnings.ToArray() }
	}
	if ($Recording.EndedEarly) {
		$warnings.Add('scrcpy stopped before the run ended (an adb drop ends it), so steps after that are not in the video; see recording.log.')
	}
	Write-RecordSteps -Steps $Steps -Offset $Recording.Offset -VideoEnd $Recording.End -Path (Join-Path $OutDir $script:RecordStepsName)
	if (-not $Recording.Tools.Ffmpeg) {
		$warnings.Add($Recording.Tools.Warning)
		$lines.Add("Video: $script:RecordVideoName, step times in $script:RecordStepsName (not cut: no ffmpeg).")
		return @{ Clips = $cut.ToArray(); Lines = $lines.ToArray(); Warnings = $warnings.ToArray() }
	}
	$clips = Get-RecordClips -Steps $Steps -Offset $Recording.Offset -VideoEnd $Recording.End `
		-Pad ([double]$Recording.Settings.pad_seconds) -KeepPassing:$KeepPassing
	$clipDir = Join-Path $OutDir $script:RecordClipDir
	$allCut = $true
	if ($clips.Count -gt 0) {
		New-Item -ItemType Directory -Force -Path $clipDir | Out-Null
	}
	foreach ($clip in $clips) {
		if (Invoke-ClipCut -Ffmpeg $Recording.Tools.Ffmpeg -Video $video -Clip $clip -Path (Join-Path $clipDir $clip.Name)) {
			$clip | Add-Member -NotePropertyName Path -NotePropertyValue "$script:RecordClipDir/$($clip.Name)"
			$cut.Add($clip)
		} else {
			$allCut = $false
		}
	}
	$lines.Add("Clips: $($cut.Count) of $($clips.Count) cut into $script:RecordClipDir/, step times in $script:RecordStepsName.")
	if (-not $allCut) {
		$warnings.Add("ffmpeg could not cut every clip, so the whole video is kept: $script:RecordVideoName.")
	} elseif ($KeepFull) {
		$lines.Add("Video kept (-KeepFull): $script:RecordVideoName.")
	} else {
		Remove-Item -LiteralPath $video -ErrorAction SilentlyContinue
	}
	return @{ Clips = $cut.ToArray(); Lines = $lines.ToArray(); Warnings = $warnings.ToArray() }
}

# Marks the reports for a recorded run: each step with frame times gets
# `recorded`, and each step with a clip gets `clip`, its path beside the report.
function Set-RecordedReports {
	param($Reports, $Clips)
	foreach ($report in @($Reports)) {
		foreach ($step in @($report.steps)) {
			if (Test-FrameTimeStep $step) {
				$step | Add-Member -Force -NotePropertyName recorded -NotePropertyValue $true
			}
			$clip = @($Clips | Where-Object { $_.Suite -eq $report.suite -and $_.Id -eq $step.id }) | Select-Object -Last 1
			if ($clip) {
				$step | Add-Member -Force -NotePropertyName clip -NotePropertyValue $clip.Path
			}
		}
	}
}

# A step whose measurements hold frame times (frame_budget's p99_ms, the CPU and GPU times' *_p99_ms).
function Test-FrameTimeStep {
	param($Step)
	if ($null -eq $Step.measurements) {
		return $false
	}
	foreach ($property in $Step.measurements.PSObject.Properties) {
		if ($property.Name -match '(^|_)p9[59]_ms$|^budget_ms$') {
			return $true
		}
	}
	return $false
}
