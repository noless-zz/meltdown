#!/usr/bin/env bash
# Checks that tools/skin_preview.ps1 imports the game project itself when that
# is needed (#2280, SKN-5, DEV-10): on a clone with no game/.godot folder, and
# again after a file under game changed (a pull), but not otherwise; that a
# failed import or preview ends with one plain line instead of a grey window;
# and that the skin workbench window's Preview starts the same script. A
# stand-in Godot (tools/fixtures/skin_preview/bin/godot) and a copy of the
# script beside a throwaway game folder stand in for the PC, so the real
# game/.godot is never touched. Needs pwsh, which GitHub's Ubuntu runners have.
# Usage: tools/test_skin_preview.sh
set -euo pipefail

tools="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
fixtures="$tools/fixtures/skin_preview"
failures=0

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

pass() {
	echo "ok   $1"
}

fail() {
	echo "FAIL $1" >&2
	echo "$output" >&2
	failures=$((failures + 1))
}

# A repository copy with the script, a small game folder and a pack under "my skins".
repo="$work/repo"
mkdir -p "$repo/tools" "$repo/game/view" "$work/my skins/rock1"
cp "$tools/skin_preview.ps1" "$repo/tools/"
echo 'config_version=5' > "$repo/game/project.godot"
echo 'extends Node' > "$repo/game/view/skin_preview.gd"
# As in a clone made a while ago: older than any import the checks below make.
find "$repo/game" -exec touch -d '-2 minutes' {} +
log="$work/godot.log"

# Runs the script on `rock1` in "my skins".
run_preview() {
	: > "$log"
	status=0
	output="$(PATH="$fixtures/bin:$PATH" STUB_GODOT_LOG="$log" \
		pwsh -NoProfile -NonInteractive -File "$repo/tools/skin_preview.ps1" rock1 -Root "$work/my skins" 2>&1)" \
		|| status=$?
}

imports() {
	grep -cx -- '--import' "$log" || true
}

previews() {
	grep -cx -- 'res://view/skin_preview.tscn' "$log" || true
}

# Moves the stamp a minute back, so a file touched now counts as changed since the import.
age_stamp() {
	touch -d '-1 minute' "$repo/game/.godot/skin_preview_imported"
}

run_preview
if [ "$status" -eq 0 ] && [ "$(imports)" -eq 1 ] && [ "$(previews)" -eq 1 ] \
	&& [ "$(head -n 4 "$log" | tr '\n' ' ')" = "--headless --path $(cd "$repo/game" && pwd) --import " ] \
	&& [ -f "$repo/game/.godot/skin_preview_imported" ]; then
	pass "fresh clone: no game/.godot, so the import runs first, then the preview"
else
	fail "fresh clone: no game/.godot, so the import runs first, then the preview"
fi

if [ "$(grep -c 'Importing the game project first' <<< "$output")" -eq 1 ]; then
	pass "fresh clone: the script says in one line that it imports"
else
	fail "fresh clone: the script says in one line that it imports"
fi

if grep -qx -- '--skin=rock1' "$log" && grep -qx -- "--skin-root=$work/my skins" "$log"; then
	pass "preview: the pack and a folder with a space reach Godot as one argument each"
else
	output="$output"$'\n'"$(cat "$log")"
	fail "preview: the pack and a folder with a space reach Godot as one argument each"
fi

age_stamp
run_preview
if [ "$status" -eq 0 ] && [ "$(imports)" -eq 0 ] && [ "$(previews)" -eq 1 ] \
	&& ! grep -q 'Importing' <<< "$output"; then
	pass "imported and unchanged: no import, the preview starts at once"
else
	fail "imported and unchanged: no import, the preview starts at once"
fi

age_stamp
touch "$repo/game/view/skin_preview.gd"
run_preview
if [ "$status" -eq 0 ] && [ "$(imports)" -eq 1 ] && [ "$(previews)" -eq 1 ]; then
	pass "after a pull: a file under game changed, so the import runs again"
else
	fail "after a pull: a file under game changed, so the import runs again"
fi

rm "$repo/game/.godot/global_script_class_cache.cfg"
run_preview
if [ "$status" -eq 0 ] && [ "$(imports)" -eq 1 ]; then
	pass "game/.godot without its list of script classes: the import runs"
else
	fail "game/.godot without its list of script classes: the import runs"
fi

rm -rf "$repo/game/.godot"
STUB_IMPORT_FAILS=1 run_preview
last="$(tail -n 1 <<< "$output")"
if [ "$status" -ne 0 ] && [ "$(previews)" -eq 0 ] && grep -q 'cannot start' <<< "$last" \
	&& [ ! -f "$repo/game/.godot/skin_preview_imported" ]; then
	pass "failed import: no grey window; the last line says the preview cannot start and why"
else
	fail "failed import: no grey window; the last line says the preview cannot start and why"
fi

run_preview
STUB_PREVIEW_EXIT=2 run_preview
last="$(tail -n 1 <<< "$output")"
if [ "$status" -eq 2 ] && grep -q 'exit code 2' <<< "$last"; then
	pass "preview fails: its exit code comes back with one line saying so"
else
	fail "preview fails: its exit code comes back with one line saying so"
fi

: > "$log"
status=0
output="$(PATH="$fixtures/bin:$PATH" STUB_GODOT_LOG="$log" \
	pwsh -NoProfile -NonInteractive -File "$repo/tools/skin_preview.ps1" nosuch -Root "$work/my skins" 2>&1)" \
	|| status=$?
if [ "$status" -ne 0 ] && [ ! -s "$log" ] && grep -q 'No pack folder nosuch' <<< "$output"; then
	pass "a missing pack is named before any import starts"
else
	fail "a missing pack is named before any import starts"
fi

# The window's Preview button starts this same script, so it imports the same way (#2201).
output="$(cd "$tools" && python3 -c 'import skin_window_model as m; print(" ".join(m.preview_argv("rock1", "C:/s")))')"
if grep -qF 'tools\skin_preview.ps1 rock1 -Root C:/s' <<< "$output"; then
	pass "workbench window: Preview runs tools/skin_preview.ps1, so it imports too"
else
	fail "workbench window: Preview runs tools/skin_preview.ps1, so it imports too"
fi

if [ "$failures" -gt 0 ]; then
	echo "$failures check(s) failed" >&2
	exit 1
fi
echo "All skin_preview checks passed"
