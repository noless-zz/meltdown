#!/usr/bin/env bash
# Checks tools/skin_workbench.ps1 and its helpers (#1866, SKN-5, SKN-4, DEV-10)
# against a stand-in ComfyUI (fixtures/skin_workbench/standin.py), so no GPU,
# model or Windows is needed: every slot and one slot with own words, the
# graphs it posts (built-in boxes only), the files it saves and the pack it
# builds; a picture that fails make_skin's seam check passes after the two
# repaint jobs; a failed job, a server that dies mid-job, a missing model and an
# address where nothing answers each end with a plain message. The fixture slot
# list keeps the pack small; pictures are made at 64 pixels.
# Needs pwsh, python3 and jq, all on GitHub's Ubuntu runners.
# Usage: tools/test_skin_workbench.sh
set -euo pipefail

tools="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
fixtures="$tools/fixtures/skin_workbench"
slots="$tools/fixtures/make_skin/slots.json"
failures=0
server_pid=""

work="$(mktemp -d)"
trap '[ -n "$server_pid" ] && kill "$server_pid" 2> /dev/null; rm -rf "$work"' EXIT

pass() {
	echo "ok   $1"
}

fail() {
	echo "FAIL $1" >&2
	echo "$output" >&2
	failures=$((failures + 1))
}

# Starts a stand-in server for run `name` with extra options; sets $port and $log.
start_server() {
	local name="$1"
	shift
	stop_server
	log="$work/$name.log"
	: > "$log"
	rm -f "$work/port"
	python3 "$fixtures/standin.py" "$work/port" "$log" "$@" &
	server_pid=$!
	for _ in $(seq 1 100); do
		[ -s "$work/port" ] && break
		sleep 0.05
	done
	port="$(cat "$work/port")"
}

stop_server() {
	if [ -n "$server_pid" ]; then
		kill "$server_pid" 2> /dev/null || true
		wait "$server_pid" 2> /dev/null || true
		server_pid=""
	fi
}

# Runs the workbench for pack `pack` into $work/<name> against port $port.
run_bench() {
	local name="$1" pack="$2"
	shift 2
	out="$work/$name"
	mkdir -p "$out"
	jq --arg server "http://127.0.0.1:$port" --arg out "$out" \
		'.server = $server | .out_dir = $out | .size = 64 | .poll_s = 0.01 | .job_timeout_s = 20' \
		"$tools/skin_workbench.json" > "$work/$name.settings.json"
	status=0
	output="$(pwsh -NoProfile -NonInteractive -File "$tools/skin_workbench.ps1" -Pack "$pack" \
		-Settings "$work/$name.settings.json" -Slots "$slots" "$@" 2>&1)" || status=$?
}

builtin='["CheckpointLoaderSimple","CLIPTextEncode","EmptyLatentImage","KSampler","VAEDecode","SaveImage","LoadImage","LoadImageMask","VAEEncode","SetLatentNoiseMask"]'

# --- every slot of the fixture list (one per target, three jobs each) ---
targets="$(jq '.targets | length' "$slots")"
start_server all
run_bench all rock1
manifest="$out/rock1/skin.json"
run_output="$output"
if [ "$status" -eq 0 ] && [ "$(wc -l < "$log")" -eq $((targets * 3)) ] \
	&& [ "$(find "$out/rock1_images" -name '*.albedo.png' | wc -l)" -eq "$targets" ] \
	&& [ "$(jq '[.slots[] | select(type == "object")] | length' "$manifest")" -eq "$targets" ] \
	&& [ "$(jq -r .name "$manifest")" = rock1 ] \
	&& [ "$(jq '[.slots[] | select(type == "object") | select(.source | test("seed [0-9]+, 64 px, 28 steps"))] | length' "$manifest")" -eq "$targets" ] \
	&& [ "$(jq -r '.slots["cockpit.albedo"].generator' "$manifest")" = 'sd_xl_base_1.0.safetensors in ComfyUI (local HTTP API, built-in nodes), driven by tools/skin_workbench.py' ] \
	&& jq -e '.slots["cockpit.albedo"].licence | contains("RAIL++-M")' "$manifest" > /dev/null; then
	pass "every slot: three jobs a slot, one albedo image each, a pack shown by its id (no recipe, #2787) naming each image's seed, model and licence"
else
	fail "every slot: three jobs a slot, one albedo image each, a pack shown by its id (no recipe, #2787) naming each image's seed, model and licence"
fi

if jq -s -e --argjson builtin "$builtin" '[.[] | .[] | .class_type] | all(. as $type | $builtin | index($type) != null)' "$log" > /dev/null 2>&1 \
	&& [ "$(jq -s '[.[] | to_entries[] | .value | select(.class_type == "EmptyLatentImage") | .inputs.width] | unique' "$log" | jq -c .)" = '[64]' ] \
	&& jq -s -e '[.[] | to_entries[] | .value | select(.class_type == "KSampler") | .inputs.denoise] | unique == [0.9, 1]' "$log" > /dev/null \
	&& [ "$(jq -s '[.[] | to_entries[] | .value | select(.class_type == "CheckpointLoaderSimple") | .inputs.ckpt_name] | unique' "$log" | jq -c .)" = '["sd_xl_base_1.0.safetensors"]' ] \
	&& [ "$(jq -s '[.[] | to_entries[] | .value | select(.class_type == "LoadImageMask")] | length' "$log")" -eq $((targets * 2)) ] \
	&& head -n 1 "$log" | jq -e '.["2"].inputs.text | startswith("seamless tileable texture, rough dark grey-brown rock face")' > /dev/null \
	&& head -n 1 "$log" | jq -e '.["3"].inputs.text | startswith("text, letters, logo")' > /dev/null; then
	pass "graphs: built-in boxes only, the prompt file's prompt and negative, the size, model and repaint denoise from the settings"
else
	output="$(head -c 2000 "$log")"
	fail "graphs: built-in boxes only, the prompt file's prompt and negative, the size, model and repaint denoise from the settings"
fi

seams="$(grep -o 'seam [0-9.]*' <<< "$run_output" | cut -d' ' -f2 | sort -u | tr '\n' ' ' || true)"
if [ "$status" -eq 0 ] && [ "$seams" = '0.000 ' ]; then
	pass "every slot: make_skin measures no seam on any image"
else
	output="seams: $seams"$'\n'"$output"
	fail "every slot: make_skin measures no seam on any image"
fi

output="$(python3 - "$tools" "$fixtures" "$out/rock1_images/mine_wall_rock.albedo.png" "$slots" <<'PY' 2>&1
import json, sys
sys.dont_write_bytecode = True
sys.path[:0] = [sys.argv[1], sys.argv[2]]
import make_skin, skin_png, standin
limit = json.load(open(sys.argv[4]))["max_tile_seam_excess"]
before = make_skin.seam_excess(16, skin_png.resize(64, 64, standin.picture(64), 16))
w, h, rgba = skin_png.read(sys.argv[3])
after = make_skin.seam_excess(16, skin_png.resize(w, h, rgba, 16))
print("before %.3f after %.3f limit %.3f" % (before, after, limit))
sys.exit(0 if before > limit and after <= limit else 1)
PY
)" && status=0 || status=$?
if [ "$status" -eq 0 ]; then
	pass "seam: the stand-in's picture fails make_skin's seam check, the same picture after the two repaints passes"
else
	fail "seam: the stand-in's picture fails make_skin's seam check, the same picture after the two repaints passes"
fi

# --- one slot, own words, fixed seed, and an image added by hand ---
start_server one
mkdir -p "$work/one/stone_images"
python3 - "$tools" "$work/one/stone_images/cockpit.normal.png" <<'PY'
import sys
sys.dont_write_bytecode = True
sys.path.insert(0, sys.argv[1])
import skin_png
skin_png.write(sys.argv[2], 8, 8, bytearray([128, 128, 255, 255] * 64), False)
PY
run_bench one stone -Slot cockpit -Words 'rusty red veins' -Seed 7
manifest="$out/stone/skin.json"
if [ "$status" -eq 0 ] && [ "$(wc -l < "$log")" -eq 3 ] \
	&& [ "$(jq -s -c '[.[] | to_entries[] | .value | select(.class_type == "KSampler") | .inputs.seed]' "$log")" = '[7,8,9]' ] \
	&& [ "$(jq -s '[.[] | .["2"].inputs.text | endswith(", rusty red veins")] | all' "$log")" = true ] \
	&& head -n 1 "$log" | jq -e '.["2"].inputs.text | startswith("seamless tileable texture, matte dark graphite")' > /dev/null \
	&& [ "$(find "$out/stone_images" -name '*.png' -printf '%f\n' | sort | tr '\n' ' ')" = 'cockpit.albedo.png cockpit.normal.png ' ] \
	&& jq -e '.slots["cockpit.albedo"].source | contains("seed 7") and contains("own words: rusty red veins")' "$manifest" > /dev/null \
	&& jq -e '.slots["cockpit.normal"].source | contains("by hand")' "$manifest" > /dev/null \
	&& jq -e '.slots["cockpit.normal"].licence | startswith("not recorded")' "$manifest" > /dev/null \
	&& [ "$(jq -r '.slots["mine_wall_rock.albedo"]' "$manifest")" = '' ]; then
	pass "one slot: -Slot, -Words and -Seed reach the jobs; an image added by hand is packed and named as such"
else
	fail "one slot: -Slot, -Words and -Seed reach the jobs; an image added by hand is packed and named as such"
fi

# --- failures ---
start_server failed --fail-at 4
run_bench failed rock2
if [ "$status" -ne 0 ] && grep -q 'Stopped at cockpit: The cockpit picture job failed in ComfyUI: stand-in: out of video memory in KSampler' <<< "$output" \
	&& [ -f "$out/rock2_images/mine_wall_rock.albedo.png" ] && [ ! -e "$out/rock2_images/cockpit.albedo.png" ] \
	&& [ ! -e "$out/rock2" ] && grep -q 'run again with -Slot' <<< "$output"; then
	pass "failed job: a plain message, the images already made stay, no pack"
else
	fail "failed job: a plain message, the images already made stay, no pack"
fi

start_server dead --die-at 5
run_bench dead rock3
if [ "$status" -ne 0 ] && grep -q "ComfyUI at http://127.0.0.1:$port stopped answering" <<< "$output" \
	&& [ -f "$out/rock3_images/mine_wall_rock.albedo.png" ] && [ ! -e "$out/rock3" ]; then
	pass "dead server: a plain message, the images already made stay, no pack"
else
	fail "dead server: a plain message, the images already made stay, no pack"
fi
server_pid=""

start_server model --models 'other.safetensors'
run_bench model rock4
if [ "$status" -ne 0 ] && grep -q 'ComfyUI has no model "sd_xl_base_1.0.safetensors" ("model" in' <<< "$output" \
	&& grep -q 'It has: other.safetensors' <<< "$output" && [ ! -s "$log" ]; then
	pass "missing model: named with its setting before any job is sent"
else
	fail "missing model: named with its setting before any job is sent"
fi

stop_server
run_bench nothing rock5
if [ "$status" -ne 0 ] && [ "$(wc -l <<< "$output")" -eq 1 ] \
	&& grep -q "^Stopped: Nothing answers at http://127.0.0.1:$port (\"server\" in .*nothing.settings.json)" <<< "$output"; then
	pass "nothing answers: one line naming the address and the setting"
else
	fail "nothing answers: one line naming the address and the setting"
fi

# --- the shipped settings and graphs ---
settings="$tools/skin_workbench.json"
if [ "$(jq -r .server "$settings")" = 'http://127.0.0.1:8188' ] && [ "$(jq -r .model "$settings")" = 'sd_xl_base_1.0.safetensors' ] \
	&& [ "$(jq .size "$settings")" -eq 1024 ] \
	&& jq -s -e --argjson builtin "$builtin" '[.[] | .[] | .class_type] | all(. as $type | $builtin | index($type) != null)' "$tools"/comfy/*.json > /dev/null; then
	pass "shipped: the server defaults to 127.0.0.1:8188, the model to SDXL base, the size to 1024; the graphs use built-in boxes only"
else
	output="$(cat "$settings")"
	fail "shipped: the server defaults to 127.0.0.1:8188, the model to SDXL base, the size to 1024; the graphs use built-in boxes only"
fi

# DEV-10: no key, account or cloud, and the only address is this PC's.
output="$(grep -niE 'token|api[_-]?key|password|secret|cloud|https://|www\.' \
	"$tools/skin_workbench.ps1" "$tools/skin_workbench.py" "$tools/comfy_client.py" "$tools/skin_seams.py" \
	"$tools/skin_workbench.json" "$tools/skin_preview.ps1" "$tools"/comfy/*.json || true)"
output="$output$(grep -ohE 'https?://[^" )]*' "$tools/skin_workbench.json" "$tools/skin_workbench.py" "$tools/comfy_client.py" | grep -v '^http://127\.0\.0\.1:8188$' || true)"
if [ -z "$output" ]; then
	pass "DEV-10: no key, account or cloud in the workbench, and no address but 127.0.0.1"
else
	fail "DEV-10: no key, account or cloud in the workbench, and no address but 127.0.0.1"
fi

# --- the preview launcher ---
fake="$work/fake_godot"
printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$@"\n' > "$fake"
chmod +x "$fake"
mkdir -p "$work/packs/rock1"
# A copy beside an already imported game folder, so the real game/.godot is not touched
# and no import runs (the import itself is tools/test_skin_preview.sh's, #2280).
mkdir -p "$work/repo/tools" "$work/repo/game/.godot"
cp "$tools/skin_preview.ps1" "$work/repo/tools/"
echo 'config_version=5' > "$work/repo/game/project.godot"
touch -d '-2 minutes' "$work/repo/game/project.godot"
touch "$work/repo/game/.godot/global_script_class_cache.cfg" "$work/repo/game/.godot/skin_preview_imported"
status=0
output="$(pwsh -NoProfile -NonInteractive -File "$work/repo/tools/skin_preview.ps1" rock1 -Root "$work/packs" -Godot "$fake" 2>&1)" \
	|| status=$?
if [ "$status" -eq 0 ] && grep -qx 'res://view/skin_preview.tscn' <<< "$output" && grep -qx -- '--skin=rock1' <<< "$output" \
	&& grep -qx -- "--skin-root=$work/packs" <<< "$output" && grep -q '/game$' <<< "$output"; then
	pass "preview: skin_preview.ps1 opens the preview scene with the pack and its folder"
else
	fail "preview: skin_preview.ps1 opens the preview scene with the pack and its folder"
fi

if [ "$failures" -gt 0 ]; then
	echo "$failures check(s) failed" >&2
	exit 1
fi
echo "All skin workbench checks passed"
