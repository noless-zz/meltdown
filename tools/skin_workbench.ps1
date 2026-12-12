<#
.SYNOPSIS
Makes a skin pack from the prompt files with the ComfyUI on this PC (#1866,
SKN-5, decision record 0014).

.DESCRIPTION
Start Comfy Desktop first. For every prompt file in game\data\skin_prompts (or
the one slot named with -Slot) the script sends the prompt and negative prompt,
plus your own words, to ComfyUI, makes the picture repeat with no seam (three
jobs with ComfyUI's built-in boxes; no add-on), and saves `<slot>.albedo.png` in
`<out_dir>\<Pack>_images`. Then it builds the pack `<out_dir>\<Pack>` with the
pack script (tools\make_skin.py), each slot's seed and settings in its
skin.json. A failed job, a ComfyUI that stops or a missing model ends the run
with one plain line, and the images already made stay in place: run again with
-Slot for the ones left.

The server address, the model, the sampler settings and `out_dir` are in
tools\skin_workbench.json. Nothing here needs an account or a key; it talks
only to that address. The work is done by tools\skin_workbench.py (Python 3,
standard library only). Runs in Windows PowerShell 5.1. By hand:
  powershell -ExecutionPolicy Bypass -File tools\skin_workbench.ps1 -Pack rock1
  powershell -ExecutionPolicy Bypass -File tools\skin_workbench.ps1 -Pack rock1 -Slot mine_wall_rock -Words "rusty red veins"
  powershell -ExecutionPolicy Bypass -File tools\skin_workbench.ps1 -Recipe winter_holiday

With -Recipe (a file in tools\skin_recipes, #2196) each slot's prompt is the
prompt file's prompt, then the recipe's shared words, then that slot's words in
the recipe, then -Words; the pack is named after the recipe unless -Pack is given.

.PARAMETER Pack
The pack's id and folder name: letters, digits, _ and - only. The recipe's id when
left out with -Recipe.

.PARAMETER Recipe
A pack recipe's id, the name of a file in tools\skin_recipes without .json.

.PARAMETER Slot
Only this slot (a prompt file's name, such as mine_wall_rock); every slot when left out.

.PARAMETER Words
Your own words, added to the end of each prompt.

.PARAMETER Seed
The first seed, to make the same pictures again; a new random seed per slot when left out.

.PARAMETER Settings
The settings file; tools\skin_workbench.json when left out.

.PARAMETER OutDir
Where the images folder and the pack go; `out_dir` in the settings when left out.

.PARAMETER Slots
The slot list; the game's own when left out (tests pass their own).

.PARAMETER Prompts
The prompt files' folder; the game's own when left out.

.PARAMETER Recipes
The recipes' folder; tools\skin_recipes when left out (tests pass their own).
#>
[CmdletBinding()]
param(
	[string]$Pack = '',
	[string]$Recipe = '',
	[string]$Slot = '',
	[string]$Words = '',
	[string]$Seed = '',
	[string]$Settings = '',
	[string]$OutDir = '',
	[string]$Slots = '',
	[string]$Prompts = '',
	[string]$Recipes = ''
)

$ErrorActionPreference = 'Stop'

# The first Python 3 that answers: the Windows launcher, then python, then
# python3. Asking for the major version skips the Microsoft Store stub, which
# exists as `python` but only prints a hint.
function Find-Python {
	foreach ($candidate in @(@('py', '-3'), @('python'), @('python3'))) {
		if (-not (Get-Command $candidate[0] -CommandType Application -ErrorAction SilentlyContinue)) {
			continue
		}
		$launcher = $candidate[0]
		$extra = @($candidate | Select-Object -Skip 1)
		$previous = $ErrorActionPreference
		$ErrorActionPreference = 'Continue'
		try {
			$major = & $launcher @extra -c 'import sys; print(sys.version_info[0])' 2>$null
		} finally {
			$ErrorActionPreference = $previous
		}
		if ($LASTEXITCODE -eq 0 -and "$major".Trim() -eq '3') {
			return , (@($launcher) + $extra)
		}
	}
	return $null
}

$python = Find-Python
if (-not $python) {
	Write-Host 'Missing required tool: Python 3 (install it from python.org and tick "Add to PATH")' -ForegroundColor Red
	exit 1
}

$helper = Join-Path $PSScriptRoot 'skin_workbench.py'
$arguments = @($helper)
if ($Pack) { $arguments += $Pack }
if ($Recipe) { $arguments += @('--recipe', $Recipe) }
if ($Slot) { $arguments += @('--slot', $Slot) }
if ($Words) { $arguments += @('--words', $Words) }
if ($Seed) { $arguments += @('--seed', $Seed) }
if ($Settings) { $arguments += @('--settings', $Settings) }
if ($OutDir) { $arguments += @('--out-dir', $OutDir) }
if ($Slots) { $arguments += @('--slots', $Slots) }
if ($Prompts) { $arguments += @('--prompts', $Prompts) }
if ($Recipes) { $arguments += @('--recipes', $Recipes) }

$launcher = $python[0]
$extra = @($python | Select-Object -Skip 1)
& $launcher @extra @arguments
exit $LASTEXITCODE
