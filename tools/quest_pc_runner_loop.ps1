<#
.SYNOPSIS
Keeps the quest-pc runner running in the signed-in session (#2279, DEV-6).

.DESCRIPTION
Started at log on by the scheduled task that tools\quest_pc_setup.ps1 registers,
from the copy it puts in the runner's folder. Runs the runner's own run.cmd and,
whenever it exits (a crash, a closed window, an update it could not finish), starts
it again after -WaitSeconds. Each start and exit is a line in
meltdown_runner_loop.log in the runner's folder. It reads and writes no token.

.PARAMETER RunnerDir
The runner's folder: the one holding run.cmd.

.PARAMETER WaitSeconds
Seconds to wait before starting run.cmd again.
#>
[CmdletBinding()]
param(
	[Parameter(Mandatory = $true)]
	[string]$RunnerDir,
	[int]$WaitSeconds = 30
)

$ErrorActionPreference = 'Stop'
$log = Join-Path $RunnerDir 'meltdown_runner_loop.log'
$runCmd = Join-Path $RunnerDir 'run.cmd'
$shell = if ($env:ComSpec) { $env:ComSpec } else { 'cmd.exe' }

function Write-LoopLine([string]$Line) {
	Add-Content -LiteralPath $log -Value ("{0:yyyy-MM-dd HH:mm:ss} {1}" -f (Get-Date), $Line)
}

while ($true) {
	if (-not (Test-Path -LiteralPath $runCmd -PathType Leaf)) {
		Write-LoopLine "No run.cmd in $RunnerDir; trying again in $WaitSeconds s."
	} else {
		Write-LoopLine 'Starting run.cmd.'
		$run = Start-Process -FilePath $shell -ArgumentList '/c', 'run.cmd' -WorkingDirectory $RunnerDir -Wait -PassThru -NoNewWindow
		Write-LoopLine "run.cmd exited with code $($run.ExitCode); starting it again in $WaitSeconds s."
	}
	Start-Sleep -Seconds $WaitSeconds
}
