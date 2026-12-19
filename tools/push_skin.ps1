<#
.SYNOPSIS
Copies a skin pack folder onto the Quest, into the game's storage, so it can be
tried without a new build (#1725, SKN-4, decision record 0014).

.DESCRIPTION
The pack lands in `user://meltdown_skins/<id>`, where the game lists it beside the packs
in the build (`SkinRoots`). `<id>` is the folder's name, which must also be the
manifest's "id". The script checks that `skin.json` is there first, removes an
earlier copy of the same pack on the headset (so a texture dropped from the
pack does not linger), and copies every file of the folder byte for byte. Its
checks are only the ones that stop a copy going wrong: the game checks the pack
itself when it lists or applies it, and refuses a broken one with the reason.

A pack named after one in the build (such as `default`) is not pushed: the game
would refuse the copy anyway.

Needs a debuggable build (as `pull_checklist.ps1`): the game's storage is
reached with run-as. Runs in Windows PowerShell 5.1 with nothing beyond adb.
By hand:
  powershell -ExecutionPolicy Bypass -File tools\push_skin.ps1 my_packs\rust

.PARAMETER Pack
The pack's folder on this PC.

.PARAMETER Serial
The headset's adb serial when more than one is connected.
#>
[CmdletBinding()]
param(
	[Parameter(Mandatory = $true, Position = 0)]
	[string]$Pack,
	[string]$Serial = ''
)

$ErrorActionPreference = 'Stop'

$package = 'io.github.nolesszz.meltdown'
# Godot's `user://` on Android is the app's `files` folder; run-as paths are
# relative to the app's data folder, as in pull_checklist.ps1.
$storageFolder = 'files/meltdown_skins'
$manifestName = 'skin.json'
# The packs in the build, never shadowed from storage (SkinRoots).
$buildFolder = [IO.Path]::Combine($PSScriptRoot, '..', 'game', 'data', 'skins')

function Stop-Push {
	param([string]$Message)
	Write-Host $Message -ForegroundColor Red
	exit 1
}

if (-not (Test-Path -LiteralPath $Pack -PathType Container)) {
	Stop-Push "Not a folder: $Pack"
}
$packPath = (Resolve-Path -LiteralPath $Pack).Path.TrimEnd('\', '/')
$id = Split-Path -Leaf $packPath
if ($id -notmatch '^[A-Za-z0-9_-]+$') {
	Stop-Push "The pack's folder name is its id and may hold only letters, digits, _ and -: $id"
}
$manifest = Join-Path $packPath $manifestName
if (-not (Test-Path -LiteralPath $manifest -PathType Leaf)) {
	Stop-Push "No $manifestName in $packPath; a pack needs its manifest."
}
try {
	$data = [IO.File]::ReadAllText($manifest) | ConvertFrom-Json
} catch {
	Stop-Push "$manifestName in $packPath is not valid JSON: $($_.Exception.Message)"
}
if ($data.id -ne $id) {
	Stop-Push "$manifestName says id `"$($data.id)`" but the folder is `"$id`"; they must match."
}
if (Test-Path -LiteralPath (Join-Path $buildFolder $id) -PathType Container) {
	Stop-Push "The build already has a pack `"$id`"; the game would refuse a copy in storage. Rename the pack."
}

$files = @(Get-ChildItem -LiteralPath $packPath -File | Sort-Object Name)
foreach ($file in $files) {
	if ($file.Name -notmatch '^[A-Za-z0-9._-]+$') {
		Stop-Push "Odd file name in the pack (letters, digits, . _ - only): $($file.Name)"
	}
}
foreach ($folder in @(Get-ChildItem -LiteralPath $packPath -Directory)) {
	Write-Host "Skipped the subfolder $($folder.Name): a pack's files sit in its own folder." -ForegroundColor Yellow
}

if (-not (Get-Command adb -ErrorAction SilentlyContinue)) {
	Stop-Push 'Missing required tool: adb (install Android platform-tools and add it to PATH)'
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

# Copies `Source` to the game's file `Relative`: `adb push` to a folder of the
# shell user's, then run-as copies it into the game's storage. A pipe into
# `adb exec-in` is not used: Windows PowerShell 5.1 puts a byte order mark in
# front of what it writes to a process's input, which made every PNG
# unreadable on the headset (#2771). Returns "" or what failed.
function Send-GameFile {
	param([string]$Source, [string]$Relative)
	$staged = "$script:stage/$([IO.Path]::GetFileName($Source))"
	$pushed = Invoke-Adb @('-s', $script:device, 'push', $Source, $staged)
	if (-not $pushed.Ok) {
		return "adb could not push $Source ($($pushed.Text.Trim()))"
	}
	$copied = Invoke-Adb @('-s', $script:device, 'shell', 'run-as', $package, 'cp', $staged, $Relative)
	if (-not $copied.Ok) {
		return "adb could not copy $staged to $Relative ($($copied.Text.Trim()))"
	}
	return ''
}

# The headset: -Serial, else the only device adb lists (as pull_checklist.ps1).
$devices = @((Invoke-Adb @('devices')).Text -split "`n" | Where-Object { $_ -match '^\S+\s+device\s*$' } | ForEach-Object { ($_ -split '\s+')[0] })
if ($Serial) {
	$script:device = $Serial
} elseif ($devices.Count -eq 1) {
	$script:device = $devices[0]
} elseif ($devices.Count -eq 0) {
	Stop-Push 'No headset on adb. Connect the Quest by USB or ADB over Wi-Fi and run this again.'
} else {
	Stop-Push "More than one headset on adb ($($devices -join ', ')); name one with -Serial."
}

$target = "$storageFolder/$id"
$reset = Invoke-Adb @('-s', $script:device, 'shell', 'run-as', $package, 'rm', '-rf', $target)
if (-not $reset.Ok) {
	Stop-Push "Cannot reach the game's storage on $script:device (is a debug build installed?): $($reset.Text)"
}
$made = Invoke-Adb @('-s', $script:device, 'shell', 'run-as', $package, 'mkdir', '-p', $target)
if (-not $made.Ok) {
	Stop-Push "Cannot make $target on $script:device`: $($made.Text)"
}
$script:stage = "/data/local/tmp/meltdown_skin_push"
Invoke-Adb @('-s', $script:device, 'shell', 'rm', '-rf', $script:stage) | Out-Null
$staging = Invoke-Adb @('-s', $script:device, 'shell', 'mkdir', '-p', $script:stage)
if (-not $staging.Ok) {
	Stop-Push "Cannot make $script:stage on $script:device`: $($staging.Text)"
}
foreach ($file in $files) {
	$failed = Send-GameFile -Source $file.FullName -Relative "$target/$($file.Name)"
	if ($failed) {
		Stop-Push $failed
	}
	# A file changed on the way reads as "not a readable PNG" in the game (#2771),
	# so each one's size on the headset is checked against the PC's.
	$size = Invoke-Adb @('-s', $script:device, 'shell', 'run-as', $package, 'stat', '-c', '%s', "$target/$($file.Name)")
	$landed = $size.Text.Trim()
	if (-not $size.Ok -or $landed -ne "$($file.Length)") {
		Stop-Push "$($file.Name) arrived as $landed bytes of $($file.Length) on $script:device; the push did not copy it byte for byte."
	}
}

Invoke-Adb @('-s', $script:device, 'shell', 'rm', '-rf', $script:stage) | Out-Null

Write-Host "Pushed pack $id ($($files.Count) file(s)) to $script:device`: user://meltdown_skins/$id (/data/data/$package/$target)"
Write-Host 'The game now lists it beside the packs in the build; a broken pack is listed with the reason it is refused.'
exit 0
