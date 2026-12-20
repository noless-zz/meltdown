<#
.SYNOPSIS
Pulls a test checklist's results and spoken notes from the Quest and writes a
Markdown report beside them (#1325, #1563, DEV-6).

.DESCRIPTION
Copies `meltdown_checklist_<id>.json` and every file in
`meltdown_checklist_notes/` from the game's storage over adb into one results
folder, keeping the game's note names (`<checklist>_<step>_<time>.wav`), and
writes `<id>.md` there: each step with its mark, and under each step that has a
spoken note the note's file name and length. A note that matches no step of the
checklist is listed at the end, never dropped.

Each copy's size is checked against the file on the headset (#2647). A copy
that is short, or whose size cannot be read, is deleted and named in the output
and at the end of the report, and the script ends with exit code 1; run it
again to get a whole copy.

No notes folder on the headset means no note was spoken yet. When the notes
cannot be listed for any other reason (#2711), the results are kept, the report
says the notes were not listed, and the script ends with exit code 1.

If whisper.cpp is on this PC, each note's text is added under it. The program
is found as `whisper-cli` (or `whisper-cpp`) on PATH, or given with
-Transcriber; the model is -WhisperModel, else MELTDOWN_WHISPER_MODEL, else the
first `ggml-*.bin` beside the program or in its `models` folder. Without both,
the notes are only listed. Nothing is installed or downloaded, nothing is
uploaded, and the script holds no credentials (DEV-10); post the report to the
gate issue by hand.

Runs in Windows PowerShell 5.1 with nothing beyond adb. By hand:
  powershell -ExecutionPolicy Bypass -File tools\pull_checklist.ps1

.PARAMETER Checklist
The checklist id, `g6` by default.

.PARAMETER OutDir
The results folder. By default `checklist-results\<id>-<time>` under the
current folder, so an earlier pull is never overwritten.

.PARAMETER Serial
The headset's adb serial when more than one is connected.
#>
[CmdletBinding()]
param(
	[string]$Checklist = 'g6',
	[string]$OutDir = '',
	[string]$Serial = '',
	[string]$Transcriber = '',
	[string]$WhisperModel = ''
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'checklist_report.ps1')

$package = 'io.github.nolesszz.meltdown'
# Godot's `user://` on Android, reached with run-as on a debug build as
# device_acceptance.ps1 does; paths are relative to the app's data folder.
$resultsName = "meltdown_checklist_$Checklist.json"
$notesFolder = 'files/meltdown_checklist_notes'

if ($Checklist -notmatch '^[A-Za-z0-9_]+$') {
	Write-Host "Not a checklist id: $Checklist" -ForegroundColor Red
	exit 1
}
if (-not (Get-Command adb -ErrorAction SilentlyContinue)) {
	Write-Host 'Missing required tool: adb (install Android platform-tools and add it to PATH)' -ForegroundColor Red
	exit 1
}

# Runs adb and returns its output as text plus whether it succeeded; stderr is
# kept as text so 5.1 does not turn it into a terminating error.
function Invoke-Adb {
	param([string[]]$AdbArgs)
	$previous = $ErrorActionPreference
	$ErrorActionPreference = 'Continue'
	try {
		$lines = & adb @AdbArgs 2>&1 | ForEach-Object { "$_" }
		$ok = ($LASTEXITCODE -eq 0)
	} finally {
		$ErrorActionPreference = $previous
	}
	return [pscustomobject]@{ Ok = $ok; Text = ($lines -join "`n") }
}

# Copies the game's file `Relative` (under its data folder) to `Destination`
# byte for byte. PowerShell's pipeline would re-encode a WAV as text, so adb's
# output stream is copied straight to the file. Returns "" or what failed.
# `adb exec-out` exits 0 even when the link dropped or `cat` failed, so the copy
# counts only when it is as long as the file on the headset, as in
# pull_remarks.ps1.
function Copy-GameFile {
	param([string]$Relative, [string]$Destination)
	$info = New-Object System.Diagnostics.ProcessStartInfo
	$info.FileName = (Get-Command adb -CommandType Application | Select-Object -First 1).Source
	$info.Arguments = "-s $script:device exec-out run-as $package cat `"$Relative`""
	$info.UseShellExecute = $false
	$info.RedirectStandardOutput = $true
	$info.RedirectStandardError = $true
	$process = [System.Diagnostics.Process]::Start($info)
	$file = [IO.File]::Create($Destination)
	try {
		$process.StandardOutput.BaseStream.CopyTo($file)
	} finally {
		$file.Dispose()
	}
	$errorText = $process.StandardError.ReadToEnd()
	$process.WaitForExit()
	if ($process.ExitCode -ne 0) {
		Remove-Item -LiteralPath $Destination -ErrorAction SilentlyContinue
		return "adb could not read $Relative ($($errorText.Trim()))"
	}
	$size = Invoke-Adb @('-s', $script:device, 'shell', 'run-as', $package, 'stat', '-c', '%s', $Relative)
	$sizeText = $size.Text.Trim()
	$copied = (Get-Item -LiteralPath $Destination).Length
	$problem = ''
	if (-not $size.Ok -or $sizeText -notmatch '^[0-9]+$') {
		$problem = "could not check ${Relative}: its size on the headset was not readable ($sizeText)"
	} elseif ([long]$sizeText -ne $copied) {
		$problem = "bad copy of ${Relative}: $copied of $sizeText bytes arrived"
	}
	if ($problem) {
		Remove-Item -LiteralPath $Destination -ErrorAction SilentlyContinue
	}
	return $problem
}

# The headset: -Serial, else the only device adb lists.
$devices = @((Invoke-Adb @('devices')).Text -split "`n" | Where-Object { $_ -match '^\S+\s+device\s*$' } | ForEach-Object { ($_ -split '\s+')[0] })
if ($Serial) {
	$script:device = $Serial
} elseif ($devices.Count -eq 1) {
	$script:device = $devices[0]
} elseif ($devices.Count -eq 0) {
	Write-Host 'No headset on adb. Connect the Quest by USB or ADB over Wi-Fi and run this again.' -ForegroundColor Red
	exit 1
} else {
	Write-Host "More than one headset on adb ($($devices -join ', ')); name one with -Serial." -ForegroundColor Red
	exit 1
}

if (-not $OutDir) {
	$OutDir = Join-Path 'checklist-results' ('{0}-{1}' -f $Checklist, (Get-Date -Format 'yyyyMMdd-HHmmss'))
}
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
$OutDir = (Resolve-Path -LiteralPath $OutDir).Path

$failed = Copy-GameFile -Relative "files/$resultsName" -Destination (Join-Path $OutDir $resultsName)
if ($failed) {
	Write-Host "No results for checklist $Checklist from $script:device`: $failed" -ForegroundColor Red
	if ($failed -match 'No such file') {
		Write-Host 'Mark at least one step in the dev menu''s Test checklist first.'
	} else {
		Write-Host 'Check the connection to the headset and run this again.'
	}
	exit 1
}

# Every note file, whichever checklist or step it names; none yet is fine. Only
# `ls` itself missing the folder means none yet: a lost link or a refusal by
# run-as must not pass for a session without notes.
$listing = Invoke-Adb @('-s', $script:device, 'shell', 'run-as', $package, 'ls', $notesFolder)
$pulled = 0
$notCopied = [ordered]@{}
$notListed = ''
if ($listing.Ok) {
	foreach ($name in @($listing.Text -split "`n" | ForEach-Object { $_.Trim() } | Where-Object { $_ -like '*.wav' })) {
		# A name, never a path, so nothing lands outside the results folder.
		if ($name -ne (Split-Path -Leaf $name) -or $name -match '[\\/:*?"<>|]') {
			Write-Host "Skipped an odd note name: $name" -ForegroundColor Yellow
			continue
		}
		$failed = Copy-GameFile -Relative "$notesFolder/$name" -Destination (Join-Path $OutDir $name)
		if ($failed) {
			$notCopied[$name] = $failed
			continue
		}
		$pulled += 1
	}
} elseif ($listing.Text -notmatch '(?m)^ls: .*No such file or directory') {
	$notListed = (($listing.Text -split "`n" | ForEach-Object { $_.Trim() } | Where-Object { $_ }) -join '; ')
	if (-not $notListed) {
		$notListed = 'adb failed without a reason'
	}
}

$found = Find-Transcriber -Program $Transcriber -Model $WhisperModel
$report = Format-ChecklistReport -Folder $OutDir -ResultsName $resultsName -Transcriber $found -Source "headset $script:device"
if ($notCopied.Count -gt 0) {
	# The report only sees the folder, so it takes these notes for missing ones.
	foreach ($name in $notCopied.Keys) {
		$report = $report.Replace("``$name`` (not found on the headset)", "``$name`` (could not be copied)")
	}
	$report += (@('', '## Notes that did not copy', '', 'They are still on the headset; pull again to get them.', '') `
		+ @($notCopied.Values | ForEach-Object { "- $_" }) + '') -join "`n"
}
if ($notListed) {
	# An empty folder reads as "no notes"; here it is not known whether there are any.
	$report = $report.Replace("`nSpoken notes: none.`n", "`nSpoken notes: not listed, see the end of this report.`n")
	$report = $report.Replace('` (not found on the headset)', '` (the notes could not be listed)')
	$report += @('', '## Notes not listed', '', 'The spoken notes on the headset could not be listed, so none was pulled; pull again to get them.', '', "- $notListed", '') -join "`n"
}
$reportPath = Join-Path $OutDir "$Checklist.md"
[IO.File]::WriteAllText($reportPath, $report, $script:Utf8)

Write-Host "Pulled checklist $Checklist and $pulled spoken note(s) into $OutDir"
if ($pulled -gt 0 -and -not $found) {
	Write-Host 'No local transcriber found, so the notes are listed without their text.'
}
Write-Host "Report: $reportPath"
if ($notCopied.Count -gt 0) {
	Write-Host "$($notCopied.Count) spoken note(s) did not copy; run this again:" -ForegroundColor Red
	foreach ($problem in $notCopied.Values) {
		Write-Host "  $problem" -ForegroundColor Red
	}
	exit 1
}
if ($notListed) {
	Write-Host "Could not list the spoken notes on $($script:device): $notListed" -ForegroundColor Red
	Write-Host 'Check the connection to the headset and run this again.'
	exit 1
}
exit 0
