<#
.SYNOPSIS
Opens a skin pack in the game's skin preview scene on this PC (#1866, SKN-5;
the scene is #1815 and #1816).

.DESCRIPTION
Runs `godot --path game res://view/skin_preview.tscn -- --skin=<Pack>
--skin-root=<Root>` from the repository. Right and Left step through the views,
E switches the lighting, T compares with `default`, P hides the pass / fail
panel; docs\skins.md has the rest. Needs Godot 4 on the PATH, or its program
given with -Godot. By hand:
  powershell -ExecutionPolicy Bypass -File tools\skin_preview.ps1 rock1 -Root $HOME\skins

.PARAMETER Pack
The pack's id (its folder name).

.PARAMETER Root
The folder that holds the pack's folder; left out, the pack is looked for in
the build and then in the game's storage, as on the headset.

.PARAMETER Godot
The Godot 4 program; `godot` on the PATH when left out.
#>
[CmdletBinding()]
param(
	[Parameter(Mandatory = $true, Position = 0)]
	[string]$Pack,
	[string]$Root = '',
	[string]$Godot = 'godot'
)

$ErrorActionPreference = 'Stop'

if (-not (Get-Command $Godot -ErrorAction SilentlyContinue)) {
	Write-Host "Missing required tool: Godot 4 ($Godot); put it on the PATH or name it with -Godot" -ForegroundColor Red
	exit 1
}
$project = [IO.Path]::Combine($PSScriptRoot, '..', 'game')
$arguments = @('--path', $project, 'res://view/skin_preview.tscn', '--', "--skin=$Pack")
if ($Root) {
	if (-not (Test-Path -LiteralPath (Join-Path $Root $Pack) -PathType Container)) {
		Write-Host "No pack folder $Pack in $Root" -ForegroundColor Red
		exit 1
	}
	$arguments += "--skin-root=$((Resolve-Path -LiteralPath $Root).Path)"
}
& $Godot @arguments
exit $LASTEXITCODE
