<#
.SYNOPSIS
Checks that the quest-pc PC has what an unattended device run needs (#2279, DEV-6).

.DESCRIPTION
Prints one line per need, "OK" or "TODO" with what to do, and exits 1 when any
line is TODO:

- runner: the GitHub Actions runner (Runner.Listener) is running, in a signed-in
  session rather than as a service (session 0 has no desktop for the simulator);
- start at log on: the task tools\quest_pc_setup.ps1 registers is there;
- OpenXR runtime: Meta XR Simulator is the active runtime (or XR_RUNTIME_JSON names it);
- Godot: found (-Godot, else GODOT_PATH, else godot on the PATH) and the version CI uses;
- adb: found, and a headset answers as "device";
- git lfs: installed (the workflow fetches the media with it);
- sleep: the PC does not sleep while plugged in.

It only reads; it changes no setting and reads no token. By hand:
  powershell -ExecutionPolicy Bypass -File tools\quest_pc_check.ps1

.PARAMETER Godot
The Godot program to check; GODOT_PATH or `godot` on the PATH when left out.

.PARAMETER GodotVersion
The Godot version the device runs need (tools\simulator_acceptance.ps1's).

.PARAMETER TaskName
The scheduled task tools\quest_pc_setup.ps1 registers.

.PARAMETER RunnerProcess
The runner's process name; the checks give a stand-in, because a GitHub-hosted
CI machine runs a Runner.Listener of its own.
#>
[CmdletBinding()]
param(
	[string]$Godot = '',
	[string]$GodotVersion = '4.7.2',
	[string]$TaskName = 'Meltdown quest-pc runner',
	[string]$RunnerProcess = 'Runner.Listener'
)

$ErrorActionPreference = 'Continue'
$onWindows = $env:OS -eq 'Windows_NT'
$script:todo = 0

function Write-Need([string]$Name, [bool]$Ok, [string]$Text) {
	if ($Ok) {
		Write-Host ("OK    {0}: {1}" -f $Name, $Text)
	} else {
		$script:todo += 1
		Write-Host ("TODO  {0}: {1}" -f $Name, $Text)
	}
}

# Everything a program prints, as one string, or $null when it cannot be started.
function Get-Output([string]$Program, [string[]]$Arguments) {
	if (-not (Get-Command $Program -ErrorAction SilentlyContinue)) {
		return $null
	}
	return ((& $Program @Arguments 2>&1 | ForEach-Object { "$_" }) -join "`n")
}

# 1. The runner, and the session it runs in.
$listeners = @(Get-Process -Name $RunnerProcess -ErrorAction SilentlyContinue)
if ($listeners.Count -eq 0) {
	Write-Need 'runner' $false "not running; sign in to Windows (the task starts it), or run Start-ScheduledTask -TaskName '$TaskName'"
} elseif (@($listeners | Where-Object { $_.SessionId -ne 0 }).Count -eq 0) {
	Write-Need 'runner' $false 'runs as a Windows service (session 0), where the simulator job skips; uninstall the service with svc.cmd uninstall and run tools\quest_pc_setup.ps1'
} else {
	Write-Need 'runner' $true "running in session $($listeners[0].SessionId), a signed-in desktop"
}

# 2. The task that starts it at log on.
if (-not $onWindows) {
	Write-Need 'start at log on' $false 'cannot check off Windows; run this on the quest-pc PC'
} elseif (Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue) {
	Write-Need 'start at log on' $true "the task '$TaskName' is registered"
} else {
	Write-Need 'start at log on' $false 'no task; run tools\quest_pc_setup.ps1 -RunnerDir <the runner folder> once'
}

# 3. The OpenXR runtime the simulator job needs.
$runtime = $env:XR_RUNTIME_JSON
if (-not $runtime -and $onWindows) {
	$runtime = [string](Get-ItemProperty -Path 'HKLM:\SOFTWARE\Khronos\OpenXR\1' -Name 'ActiveRuntime' -ErrorAction SilentlyContinue).ActiveRuntime
}
if ($runtime -match 'simulator') {
	Write-Need 'OpenXR runtime' $true "Meta XR Simulator ($runtime)"
} else {
	Write-Need 'OpenXR runtime' $false "the active runtime is '$runtime'; make Meta XR Simulator the active OpenXR runtime in the simulator, or set XR_RUNTIME_JSON for the runner"
}

# 4. Godot, at the version CI uses.
if (-not $Godot) {
	$Godot = if ($env:GODOT_PATH) { $env:GODOT_PATH } else { 'godot' }
}
$version = Get-Output $Godot @('--headless', '--version')
if ($null -eq $version) {
	Write-Need 'Godot' $false "'$Godot' not found; put Godot $GodotVersion on the PATH or set the repository variable GODOT_PATH"
} elseif ($version -match [regex]::Escape($GodotVersion)) {
	Write-Need 'Godot' $true "$Godot reports $($version.Trim())"
} else {
	Write-Need 'Godot' $false "$Godot reports '$($version.Trim())', not $GodotVersion"
}

# 5. adb, and a headset on it.
$devices = Get-Output 'adb' @('devices')
if ($null -eq $devices) {
	Write-Need 'adb' $false 'not found; install the Android platform tools and put adb on the PATH'
} elseif ($devices -match '(?m)^\S+\s+device\s*$') {
	Write-Need 'adb' $true 'a headset answers'
} else {
	Write-Need 'adb' $false 'no headset answers; plug the Quest in, allow USB debugging for this PC, and leave it unlocked'
}

# 6. Git LFS.
$lfs = Get-Output 'git' @('lfs', 'version')
if ($null -ne $lfs -and $lfs -match 'git-lfs/') {
	Write-Need 'git lfs' $true $lfs.Trim()
} else {
	Write-Need 'git lfs' $false 'not installed; install Git LFS and run git lfs install once'
}

# 7. Sleep while plugged in: the last two values powercfg prints are the AC and DC timeouts.
$sleep = Get-Output 'powercfg' @('/query', 'SCHEME_CURRENT', 'SUB_SLEEP', 'STANDBYIDLE')
$values = @()
if ($null -ne $sleep) {
	$values = @([regex]::Matches($sleep, '0x[0-9a-fA-F]+') | ForEach-Object { $_.Value })
}
if ($values.Count -lt 2) {
	Write-Need 'sleep' $false 'could not read the sleep setting; set Settings, System, Power, "When plugged in, put my device to sleep after" to Never'
} elseif ([Convert]::ToInt64($values[$values.Count - 2], 16) -eq 0) {
	Write-Need 'sleep' $true 'never sleeps while plugged in'
} else {
	$minutes = [Convert]::ToInt64($values[$values.Count - 2], 16) / 60
	Write-Need 'sleep' $false "sleeps after $minutes min plugged in; set it to Never so the nightly run finds the PC awake"
}

if ($script:todo -gt 0) {
	Write-Host "$($script:todo) thing(s) to do before device runs can start unattended (docs\quest-pc-runner.md)."
	exit 1
}
Write-Host 'Everything an unattended device run needs is in place.'
exit 0
