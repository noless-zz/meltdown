<#
.SYNOPSIS
Makes the quest-pc runner start by itself when the owner signs in (#2279, DEV-6).

.DESCRIPTION
Run once on the owner's Windows PC, in his own signed-in session (not as
administrator). It copies quest_pc_runner_loop.ps1 into the runner's folder and
registers a Task Scheduler task that, at each log on of this user, starts that
loop in this user's interactive session. The loop runs the runner's run.cmd and
starts it again whenever it exits.

The runner is not installed as a Windows service: a service runs in session 0,
which has no desktop, so the simulator job would skip (tools\simulator_acceptance.ps1).
The script installs nothing else, does not configure the runner and stores no
token; the runner must already be configured (config.cmd) in -RunnerDir.

  powershell -ExecutionPolicy Bypass -File tools\quest_pc_setup.ps1 -RunnerDir C:\actions-runner

docs\quest-pc-runner.md has the rest.

.PARAMETER RunnerDir
The runner's folder: the one holding run.cmd and the .runner file config.cmd wrote.

.PARAMETER TaskName
The scheduled task's name.

.PARAMETER Remove
Unregisters the task (the copied loop script stays).

.PARAMETER DryRun
Prints what would be registered and changes nothing; works off Windows, for the checks.
#>
[CmdletBinding()]
param(
	[Parameter(Mandatory = $true)]
	[string]$RunnerDir,
	[string]$TaskName = 'Meltdown quest-pc runner',
	[switch]$Remove,
	[switch]$DryRun
)

$ErrorActionPreference = 'Stop'
$onWindows = $env:OS -eq 'Windows_NT'

if ($Remove) {
	if ($DryRun) {
		Write-Host "Would unregister the scheduled task '$TaskName'."
		exit 0
	}
	Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false
	Write-Host "Unregistered '$TaskName'. The runner no longer starts at log on."
	exit 0
}

if (-not (Test-Path -LiteralPath (Join-Path $RunnerDir 'run.cmd') -PathType Leaf)) {
	Write-Host "No run.cmd in $RunnerDir; give the runner's folder with -RunnerDir" -ForegroundColor Red
	exit 1
}
if (-not (Test-Path -LiteralPath (Join-Path $RunnerDir '.runner') -PathType Leaf)) {
	Write-Host "The runner in $RunnerDir is not configured yet; run its config.cmd first (docs\quest-pc-runner.md)" -ForegroundColor Red
	exit 1
}
$RunnerDir = (Resolve-Path -LiteralPath $RunnerDir).Path
$user = if ($onWindows) { "$env:USERDOMAIN\$env:USERNAME" } else { [Environment]::UserName }
$loop = Join-Path $RunnerDir 'meltdown_runner_loop.ps1'
$command = 'powershell.exe'
$arguments = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Minimized -File `"$loop`" -RunnerDir `"$RunnerDir`""

Write-Host "Task: $TaskName"
Write-Host "Trigger: at log on of $user"
Write-Host "Runs as: $user, only while signed in, in that interactive session (not a service, not session 0)"
Write-Host "Action: $command $arguments"
Write-Host 'Restarts: run.cmd is started again 30 s after it exits; the task itself again after 1 min if it stops'

if ($DryRun) {
	Write-Host 'Dry run: nothing registered.'
	exit 0
}
if (-not $onWindows) {
	Write-Host 'Run this on the Windows PC that hosts the quest-pc runner.' -ForegroundColor Red
	exit 1
}

$services = @(Get-Service -Name 'actions.runner.*' -ErrorAction SilentlyContinue)
if ($services.Count -gt 0) {
	Write-Host "A runner is also installed as the service $($services[0].Name), which runs in session 0 where the simulator job skips; remove it with svc.cmd uninstall in its folder (as administrator) so only this task runs it." -ForegroundColor Yellow
}

Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'quest_pc_runner_loop.ps1') -Destination $loop -Force
$action = New-ScheduledTaskAction -Execute $command -Argument $arguments -WorkingDirectory $RunnerDir
$trigger = New-ScheduledTaskTrigger -AtLogOn -User $user
$principal = New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Limited
$settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable `
	-ExecutionTimeLimit ([TimeSpan]::Zero) -MultipleInstances IgnoreNew -RestartCount 999 -RestartInterval (New-TimeSpan -Minutes 1)
Register-ScheduledTask -TaskName $TaskName -Action $action -Trigger $trigger -Principal $principal -Settings $settings `
	-Description 'Starts the GitHub Actions quest-pc runner for Meltdown device runs (tools\quest_pc_setup.ps1).' -Force | Out-Null
Write-Host "Registered '$TaskName'."

if (Get-Process -Name 'Runner.Listener' -ErrorAction SilentlyContinue) {
	Write-Host "A runner is already running. Close its window, then start the task: Start-ScheduledTask -TaskName '$TaskName'"
} else {
	Start-ScheduledTask -TaskName $TaskName
	Write-Host 'Started the task now; the runner should show as online on GitHub within a minute.'
}
Write-Host 'Check everything an unattended run needs: powershell -ExecutionPolicy Bypass -File tools\quest_pc_check.ps1'
