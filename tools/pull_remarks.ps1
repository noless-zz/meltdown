<#
.SYNOPSIS
Pulls the remarks made during runs (clips, pictures and records) from the
Quest into one dated folder on the PC, with a `remarks.md` beside them (#2549,
DEV-6, DEV-7).

.DESCRIPTION
The game keeps each remark (#2548) in `user://meltdown_remarks/`: a WAV clip, a
PNG of what the pilot saw, and an entry in `remarks.json` with the time, place,
level, seed, position, run time and build. This copies every remark not pulled
before into `<Root>\<yyyyMMdd-HHmmss>\`, byte for byte, with a copy of
`remarks.json` and `remarks.md`: each new remark with its place, run time,
build, clip (and length) and picture. A clip or picture on the headset that no
record names is copied too and listed at the end, never dropped.

`<Root>\pulled.txt` remembers what earlier pulls took, so a remark is pulled
once. Each copy's size is checked against the file on the headset; a remark
with a file that is short, or whose size cannot be read, is not remembered, so
the next pull tries it again.

With -Clear, after a pull in which every file copied, the remark files and
`remarks.json` are removed from the headset. Close the game first: a game left
running still holds its list and writes it back with the next remark.

Nothing is installed, downloaded or uploaded, and the script holds no
credentials (DEV-10). Runs in Windows PowerShell 5.1 with nothing beyond adb:
  powershell -ExecutionPolicy Bypass -File tools\pull_remarks.ps1 [-Clear]

.PARAMETER Root
The folder that holds each pull's dated folder and `pulled.txt`; `remarks`
under the current folder by default.

.PARAMETER Clear
Remove the pulled remarks from the headset after a good pull.

.PARAMETER Serial
The headset's adb serial when more than one is connected.
#>
[CmdletBinding()]
param(
	[string]$Root = 'remarks',
	[switch]$Clear,
	[string]$Serial = ''
)

$ErrorActionPreference = 'Stop'
# Get-WavSeconds and Format-NoteLength read a clip's length the same way the
# checklist report does.
. (Join-Path $PSScriptRoot 'checklist_report.ps1')

$package = 'io.github.nolesszz.meltdown'
# `user://meltdown_remarks` (game/xr/remark_rules.json) on Android, relative to
# the app's data folder, reached with run-as on a debug build.
$remarkFolder = 'files/meltdown_remarks'
$listName = 'remarks.json'
$invariant = [Globalization.CultureInfo]::InvariantCulture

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

# Copies the game's file `Relative` to `Destination` byte for byte: the
# pipeline would re-encode a WAV or PNG as text in 5.1, so adb's output stream
# goes straight to the file. Returns "" or what failed. `adb exec-out` exits 0
# even when the link dropped or `cat` failed, so the copy counts only when it
# is as long as the file on the headset.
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
	$failed = ''
	if (-not $size.Ok -or $sizeText -notmatch '^[0-9]+$') {
		$failed = "could not check ${Relative}: its size on the headset was not readable ($sizeText)"
	} elseif ([long]$sizeText -ne $copied) {
		$failed = "bad copy of ${Relative}: $copied of $sizeText bytes arrived"
	}
	if ($failed) {
		Remove-Item -LiteralPath $Destination -ErrorAction SilentlyContinue
	}
	return $failed
}

# A plain file name the game makes; anything else could write outside the folder.
function Test-PlainName {
	param([string]$Name)
	return $Name -match '^[A-Za-z0-9_.-]+$' -and $Name -notmatch '^\.+$'
}

# A remark's ISO time as the game wrote it. PowerShell 7's ConvertFrom-Json
# turns such text into a date; 5.1 leaves it as text.
function Format-RemarkTime {
	param($Value)
	if ($Value -is [datetime]) {
		return $Value.ToUniversalTime().ToString("yyyy-MM-dd'T'HH:mm:ss'Z'", $invariant)
	}
	return [string]$Value
}

# "2:05.3" for a run time in seconds.
function Format-RunTime {
	param([double]$Seconds)
	$minutes = [Math]::Floor($Seconds / 60.0)
	return [string]::Format($invariant, '{0}:{1:00.0}', $minutes, $Seconds - 60.0 * $minutes)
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

$listing = Invoke-Adb @('-s', $script:device, 'shell', 'run-as', $package, 'ls', $remarkFolder)
if (-not $listing.Ok -and $listing.Text -notmatch '(?m)^ls: .*No such file or directory') {
	Write-Host "Could not read the remarks on $($script:device): $($listing.Text)" -ForegroundColor Red
	exit 1
}
if (-not $listing.Ok) {
	Write-Host "No remarks on $script:device yet: hold both stick clicks during a run and speak to make one."
	exit 0
}
$onHeadset = @($listing.Text -split "`n" | ForEach-Object { $_.Trim() } | Where-Object { $_ -ne '' })

New-Item -ItemType Directory -Force -Path $Root | Out-Null
$Root = (Resolve-Path -LiteralPath $Root).Path
$ledgerPath = Join-Path $Root 'pulled.txt'
$pulledBefore = @{}
if (Test-Path -LiteralPath $ledgerPath) {
	foreach ($line in [IO.File]::ReadAllLines($ledgerPath)) {
		if ($line) { $pulledBefore[$line] = $true }
	}
}
$stamp = Get-Date
$outDir = Join-Path $Root ($stamp.ToString('yyyyMMdd-HHmmss', $invariant))
New-Item -ItemType Directory -Force -Path $outDir | Out-Null

$failures = @()
$records = @()
if ($onHeadset -contains $listName) {
	$failed = Copy-GameFile -Relative "$remarkFolder/$listName" -Destination (Join-Path $outDir $listName)
	if ($failed) {
		$failures += $failed
	} else {
		try {
			$parsed = [IO.File]::ReadAllText((Join-Path $outDir $listName), $script:Utf8) | ConvertFrom-Json
			$records = @($parsed.remarks)
		} catch {
			$failures += "$listName on the headset is not a remark list"
		}
	}
}

# Copies one named file of a remark. Returns the Markdown text for it.
function Get-RemarkFile {
	param([string]$Name, [string]$Note, [string]$Kind)
	if (-not $Name) {
		return "none ($Note)"
	}
	if (-not (Test-PlainName $Name)) {
		$script:failures += "odd $Kind name skipped: $Name"
		return "not copied: odd name"
	}
	if ($onHeadset -notcontains $Name) {
		return "``$Name`` (not found on the headset)"
	}
	$destination = Join-Path $outDir $Name
	$failed = Copy-GameFile -Relative "$remarkFolder/$Name" -Destination $destination
	if ($failed) {
		$script:failures += $failed
		$script:remarkFailed = $true
		return "``$Name`` (could not be copied)"
	}
	$script:named[$Name] = $true
	if ($Kind -eq 'clip') {
		return "``$Name`` ($(Format-NoteLength -Path $destination))"
	}
	return "``$Name``"
}

$script:named = @{}
$newKeys = @()
$sections = @()
$skipped = 0
for ($index = 0; $index -lt $records.Count; $index++) {
	$record = $records[$index]
	$made = Format-RemarkTime $record.time
	$key = '{0}|{1}|{2}' -f $made, $record.clip, $record.picture
	if ($pulledBefore.ContainsKey($key)) {
		$skipped += 1
		foreach ($name in @($record.clip, $record.picture)) {
			if ($name) { $script:named[$name] = $true }
		}
		continue
	}
	$script:remarkFailed = $false
	$clipText = Get-RemarkFile -Name $record.clip -Note $record.clip_note -Kind 'clip'
	$pictureText = Get-RemarkFile -Name $record.picture -Note $record.picture_note -Kind 'picture'
	if (-not $script:remarkFailed) {
		$newKeys += $key
	}
	$at = @($record.position | ForEach-Object { [string]::Format($invariant, '{0:0.0}', [double]$_) }) -join ', '
	$title = if ($record.clip) { [IO.Path]::GetFileNameWithoutExtension($record.clip) } else { "remark $($index + 1)" }
	$lines = @(
		"## $($index + 1). $title",
		'',
		"- Made: $made",
		"- Place: $($record.place); $($record.level); at ($at) m",
		"- Run time: $(Format-RunTime -Seconds ([double]$record.run_seconds)) (tick $($record.tick))",
		"- Seed: $($record.seed)$(if ($record.coop) { '; co-op' })",
		"- Build: $(if ($record.build) { $record.build } else { 'unknown' })",
		"- Clip: $clipText",
		"- Picture: $pictureText"
	)
	if ($script:named.ContainsKey([string]$record.picture)) {
		$lines += @('', "![What he saw at remark $($index + 1)]($($record.picture))")
	}
	$sections += ($lines -join "`n")
}

# Clips and pictures no record names: a remark whose list was not written.
$loose = @()
foreach ($name in $onHeadset) {
	if ($name -eq $listName -or $script:named.ContainsKey($name) -or $name -notmatch '\.(wav|png)$') {
		continue
	}
	$key = "file|$name"
	if ($pulledBefore.ContainsKey($key)) {
		continue
	}
	if (-not (Test-PlainName $name)) {
		$failures += "odd file name skipped: $name"
		continue
	}
	$failed = Copy-GameFile -Relative "$remarkFolder/$name" -Destination (Join-Path $outDir $name)
	if ($failed) {
		$failures += $failed
		continue
	}
	$newKeys += $key
	$loose += "- ``$name``$(if ($name -like '*.wav') { " ($(Format-NoteLength -Path (Join-Path $outDir $name)))" })"
}

if ($sections.Count -eq 0 -and $loose.Count -eq 0 -and $failures.Count -eq 0) {
	# Nothing new: no folder that only repeats an earlier pull.
	Remove-Item -LiteralPath $outDir -Recurse -Force
	Write-Host "No new remarks on $script:device ($skipped pulled before)."
} else {
	$header = @(
		"# Remarks pulled $($stamp.ToString('yyyy-MM-dd HH:mm', $invariant))",
		'',
		"From headset $script:device`: $($sections.Count) new remark(s); $skipped pulled before and left out."
	)
	if ($failures.Count -gt 0) {
		$header += @('', 'Not everything copied; the next pull tries these again:')
		$header += @($failures | ForEach-Object { "- $_" })
	}
	$parts = @($header -join "`n") + $sections
	if ($loose.Count -gt 0) {
		$parts += (@('## Files without a remark', '') + $loose) -join "`n"
	}
	$reportPath = Join-Path $outDir 'remarks.md'
	[IO.File]::WriteAllText($reportPath, (($parts -join "`n`n") + "`n"), $script:Utf8)

	if ($newKeys.Count -gt 0) {
		[IO.File]::AppendAllText($ledgerPath, (($newKeys -join "`n") + "`n"), $script:Utf8)
	}
	Write-Host "Pulled $($sections.Count) new remark(s) into $outDir ($skipped pulled before)"
	Write-Host "Report: $reportPath"
	foreach ($failure in $failures) {
		Write-Host $failure -ForegroundColor Yellow
	}
}

if ($Clear) {
	if ($failures.Count -gt 0) {
		Write-Host 'Not cleared: not everything copied. Run it again.' -ForegroundColor Yellow
		exit 1
	}
	$targets = @($onHeadset | Where-Object { ($_ -eq $listName -or $_ -match '\.(wav|png)$') -and (Test-PlainName $_) } | ForEach-Object { "$remarkFolder/$_" })
	if ($targets.Count -gt 0) {
		$removed = Invoke-Adb (@('-s', $script:device, 'shell', 'run-as', $package, 'rm', '-f') + $targets)
		if (-not $removed.Ok) {
			Write-Host "Could not clear the headset: $($removed.Text)" -ForegroundColor Yellow
			exit 1
		}
	}
	Write-Host "Cleared $($targets.Count) file(s) from the headset."
}
if ($failures.Count -gt 0) {
	exit 1
}
exit 0
