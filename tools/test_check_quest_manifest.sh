#!/usr/bin/env bash
# Checks tools/check_quest_manifest.sh (#10) with a stub aapt2 that prints
# manifests in aapt2's `dump xmltree` format, so no Android SDK is needed.
# Usage: tools/test_check_quest_manifest.sh
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
script="$root/tools/check_quest_manifest.sh"
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
failures=0

fail() {
	echo "FAIL $1" >&2
	failures=$((failures + 1))
}

cat > "$scratch/aapt2" << 'EOF'
#!/usr/bin/env bash
cat "$STUB_MANIFEST"
EOF
chmod +x "$scratch/aapt2"
touch "$scratch/app.apk"

ns="http://schemas.android.com/apk/res/android"

# manifest_with <supportedDevices value, or empty for no entry> [permission, default RECORD_AUDIO, "" for none]
manifest_with() {
	local permission="${2-android.permission.RECORD_AUDIO}"
	echo "N: android=$ns (line=2)"
	echo "  E: manifest (line=2)"
	echo "    A: $ns:versionCode(0x0101021b)=1"
	echo "    E: uses-permission (line=10)"
	echo "      A: $ns:name(0x01010003)=\"android.permission.INTERNET\" (Raw: \"android.permission.INTERNET\")"
	if [ -n "$permission" ]; then
		echo "    E: uses-permission (line=11)"
		echo "      A: $ns:name(0x01010003)=\"$permission\" (Raw: \"$permission\")"
	fi
	echo "      E: application (line=20)"
	echo "        E: meta-data (line=30)"
	echo "          A: $ns:name(0x01010003)=\"org.godotengine.editor.version\" (Raw: \"org.godotengine.editor.version\")"
	echo "          A: $ns:value(0x01010024)=\"4.7.2.stable\" (Raw: \"4.7.2.stable\")"
	if [ -n "$1" ]; then
		echo "        E: meta-data (line=31)"
		echo "          A: $ns:name(0x01010003)=\"com.oculus.supportedDevices\" (Raw: \"com.oculus.supportedDevices\")"
		echo "          A: $ns:value(0x01010024)=\"$1\" (Raw: \"$1\")"
	fi
	echo "        E: activity (line=40)"
	echo "          A: $ns:name(0x01010003)=\"com.godot.game.GodotApp\" (Raw: \"com.godot.game.GodotApp\")"
}

# check_manifest <name> <pass or fail> [text the log must have]: runs the script on $scratch/manifest.txt
check_manifest() {
	local name="$1" want="$2" message="${3-}" got
	if STUB_MANIFEST="$scratch/manifest.txt" AAPT2="$scratch/aapt2" "$script" "$scratch/app.apk" \
		> "$scratch/out.log" 2>&1; then
		got=pass
	else
		got=fail
	fi
	if [ "$got" != "$want" ]; then
		fail "$name: expected $want, got $got"
		tail -n 40 "$scratch/out.log" >&2
	elif ! grep -q 'E: manifest' "$scratch/out.log"; then
		fail "$name: the manifest was not printed to the log"
	elif [ -n "$message" ] && ! grep -qF "$message" "$scratch/out.log"; then
		fail "$name: the log does not say \"$message\""
	else
		echo "ok   $name"
	fi
}

check() {
	local name="$1" devices="$2" want="$3"
	if [ "$#" -ge 4 ]; then
		manifest_with "$devices" "$4" > "$scratch/manifest.txt"
	else
		manifest_with "$devices" > "$scratch/manifest.txt"
	fi
	check_manifest "$name" "$want"
}

# check_long <name> <supportedDevices value> <pass or fail> <text the log must have>
# The same manifest followed by enough activities to pass 350 KB. What the script
# looks for comes first, so a reader that stops there leaves far more unread than
# a pipe holds (#2936).
check_long() {
	local name="$1" devices="$2" want="$3" message="$4" size
	{
		manifest_with "$devices"
		awk -v ns="$ns" 'BEGIN {
			for (i = 1; i <= 3000; i++) {
				printf "        E: activity (line=%d)\n", 40 + i
				printf "          A: %s:name(0x01010003)=\"com.example.Filler%d\" (Raw: \"com.example.Filler%d\")\n", ns, i, i
			}
		}'
	} > "$scratch/manifest.txt"
	size="$(wc -c < "$scratch/manifest.txt")"
	if [ "$size" -le 358400 ]; then
		fail "$name: the manifest is only $size bytes, wanted over 350 KB"
		return
	fi
	check_manifest "$name" "$want" "$message"
}

check "Quest 2, Pro, 3 and 3S pass" "quest2|quest3|quest3s|questpro" pass
check "quest3 alone passes" "quest3" pass
check "no supportedDevices entry fails" "" fail
check "only quest3s fails" "quest2|quest3s" fail
check "no RECORD_AUDIO fails (#1541)" "quest3" fail ""
check "another permission is not RECORD_AUDIO" "quest3" fail "android.permission.RECORD_VIDEO"
check_long "a manifest over 350 KB passes (#2936)" "quest2|quest3" pass \
	"Manifest uses RECORD_AUDIO for the checklist's spoken notes"
check_long "a manifest over 350 KB without quest3 fails with its message (#2936)" "quest2|quest3s" fail \
	"::error::com.oculus.supportedDevices does not list quest3"

if "$script" "$scratch/none.apk" > /dev/null 2>&1; then
	fail "missing APK: the script succeeded"
else
	echo "ok   missing APK fails"
fi

if [ "$failures" -gt 0 ]; then
	echo "$failures Quest manifest check(s) failed" >&2
	exit 1
fi
echo "All Quest manifest checks passed"
