#!/usr/bin/env bash
# Checks tools/fetch_twovoip.sh (#2309) against a small local archive: the right
# checksum unpacks the extension file and the Linux and Android libraries only,
# a wrong one fails and unpacks nothing. No network: the archive is served as a
# file:// URL.
# Usage: tools/test_fetch_twovoip.sh
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
script="$root/tools/fetch_twovoip.sh"
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
failures=0

fail() {
	echo "FAIL $1" >&2
	failures=$((failures + 1))
}

# Same nesting as the release archive; the script must not depend on it.
addon="$scratch/src/project/addons/twovoip"
mkdir -p "$addon/libs" "$addon/voiphelper"
echo '[configuration]' > "$addon/twovoip.gdextension"
echo 'helper' > "$addon/voiphelper/two_voip_mic.gd"
for platform in linux.template_debug.x86_64.so linux.template_release.x86_64.so \
	android.template_debug.arm64.so android.template_release.arm64.so \
	windows.template_debug.x86_64.dll; do
	echo 'stub' > "$addon/libs/libtwovoip.$platform"
done
(cd "$scratch/src" && zip -qr "$scratch/twovoip.zip" project)
good="$(sha256sum "$scratch/twovoip.zip" | cut -d ' ' -f 1)"
bad="$(printf '0%.0s' $(seq 64))"

run_fetch() {
	MELTDOWN_TWOVOIP_URL="file://$scratch/twovoip.zip" \
		MELTDOWN_TWOVOIP_SHA256="$1" \
		MELTDOWN_TWOVOIP_DEST="$2" \
		"$script"
}

dest="$scratch/game/addons/twovoip"
if run_fetch "$good" "$dest" > "$scratch/good.log" 2>&1 \
	&& [ -f "$dest/twovoip.gdextension" ] \
	&& [ -f "$dest/libs/libtwovoip.linux.template_debug.x86_64.so" ] \
	&& [ -f "$dest/libs/libtwovoip.android.template_release.arm64.so" ]; then
	echo "ok   matching checksum unpacks the extension and its libraries"
else
	fail "matching checksum: addon not unpacked"
	cat "$scratch/good.log" >&2
fi

if [ ! -e "$dest/voiphelper" ] && [ ! -e "$dest/libs/libtwovoip.windows.template_debug.x86_64.dll" ]; then
	echo "ok   only the Linux and Android libraries are unpacked"
else
	fail "unneeded files were unpacked"
fi

if run_fetch "$good" "$dest" > /dev/null 2>&1 && [ -f "$dest/twovoip.gdextension" ] \
	&& [ ! -e "$dest/twovoip" ]; then
	echo "ok   a second run replaces the addon in place"
else
	fail "second run: addon missing or nested"
fi

dest="$scratch/wrong/twovoip"
if run_fetch "$bad" "$dest" > "$scratch/bad.log" 2>&1; then
	fail "wrong checksum: the script succeeded"
elif [ -e "$dest" ]; then
	fail "wrong checksum: something was unpacked"
elif ! grep -q "Checksum mismatch" "$scratch/bad.log"; then
	fail "wrong checksum: no mismatch message"
	cat "$scratch/bad.log" >&2
else
	echo "ok   wrong checksum fails and unpacks nothing"
fi

if MELTDOWN_TWOVOIP_URL="file://$scratch/missing.zip" MELTDOWN_TWOVOIP_SHA256="$good" \
	MELTDOWN_TWOVOIP_DEST="$scratch/missing/twovoip" "$script" > /dev/null 2>&1; then
	fail "missing download: the script succeeded"
else
	echo "ok   failed download fails"
fi

if grep -q '^sha256="[0-9a-f]\{64\}"$' "$script"; then
	echo "ok   the script pins a full SHA-256"
else
	fail "the script does not pin a 64-digit SHA-256"
fi

if [ "$failures" -gt 0 ]; then
	echo "$failures TwoVoIP fetch check(s) failed" >&2
	exit 1
fi
echo "All TwoVoIP fetch checks passed"
