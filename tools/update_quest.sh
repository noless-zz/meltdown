#!/usr/bin/env bash
# Updates every connected Quest headset to the newest `main` build in one step
# (DEV-8, playtest #104). Reads only the checksum from the rolling
# `main-latest` release first and skips each headset whose installed APK
# already has it (#1437). If any headset needs the build, downloads the APK
# once (kept per checksum under the temp folder, so a rerun does not download
# it again), refuses to install on a checksum mismatch, and runs
# `adb install -r` on each headset that needs it among those adb lists as
# `device` (USB or ADB over Wi-Fi). The builds are signed with a stable debug
# key, so `install -r` updates in place and keeps saved data.
#
# Usage: tools/update_quest.sh [--launch] [--uninstall-first] [--force]
#   --launch           start the game on each headset after updating
#   --uninstall-first  if a headset holds a copy signed with another key,
#                      uninstall it and install again (its saved data is lost)
#   --force            install even where the headset already has the build
#                      (also MELTDOWN_FORCE_INSTALL=1)
#
# Needs bash, curl, adb and sha256sum (or shasum on macOS).
set -euo pipefail

# Overridable so tools/test_update_quest.sh can run without the network.
release_url="${MELTDOWN_RELEASE_URL:-https://github.com/noless-zz/meltdown/releases/download/main-latest}"
release_api="${MELTDOWN_RELEASE_API:-https://api.github.com/repos/noless-zz/meltdown/releases/tags/main-latest}"
# How long to wait for a headset to (re)appear on adb before an install
# attempt (#589). A headset just plugged in or woken drops off adb for a few
# seconds; 20 s covers that without hanging on one that is really gone.
device_wait_seconds="${MELTDOWN_DEVICE_WAIT_SECONDS:-20}"
# Retries after a failure with no reason, `not found` or `offline` (#589).
install_retries=2

apk_name="meltdown-quest-debug.apk"
package="io.github.nolesszz.meltdown"
launch=0
uninstall_first=0
force="${MELTDOWN_FORCE_INSTALL:-0}"
[ "$force" = "1" ] || force=0

usage() {
	echo "Usage: $0 [--launch] [--uninstall-first] [--force]"
}

for arg in "$@"; do
	case "$arg" in
		--launch) launch=1 ;;
		--uninstall-first) uninstall_first=1 ;;
		--force) force=1 ;;
		-h|--help) usage; exit 0 ;;
		*) usage >&2; exit 2 ;;
	esac
done

for tool in curl adb; do
	if ! command -v "$tool" > /dev/null; then
		echo "Missing required tool: $tool" >&2
		exit 1
	fi
done

# The functions live beside this script, split by subject (#2064).
tools="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=tools/update_quest_build.sh
source "$tools/update_quest_build.sh"
# shellcheck source=tools/update_quest_adb.sh
source "$tools/update_quest_adb.sh"

# Checked before downloading so a forgotten cable fails in a second, not
# after a large download.
serials=()
while read -r serial state _; do
	if [ "$state" = "device" ]; then
		serials+=("$serial")
	fi
done < <(adb devices | tail -n +2)

if [ "${#serials[@]}" -eq 0 ]; then
	echo "No headset found. Connect one by USB (and allow USB debugging in the headset)," >&2
	echo "or over Wi-Fi with 'adb connect <headset-ip>:5555', then check 'adb devices'." >&2
	exit 1
fi

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
# One verified APK per checksum, kept between runs (#1437).
tmp_base="${TMPDIR:-/tmp}"
cache_root="${tmp_base%/}/meltdown-apk-cache"

# Only the checksum first: a few bytes, not the APK. Unreadable means every
# headset is installed, as before.
expected=""
if curl -fsSL -o "$work/release.sha256" "$release_url/$apk_name.sha256" 2> /dev/null; then
	expected="$(sha_from_text < "$work/release.sha256")"
fi

# The release body (tools/release_notes.sh) names the commit and build time.
# The API is only for these lines, so a failure there does not stop the
# update.
commit="unknown"
built="Built: unknown"
if curl -fsSL -o "$work/release.json" "$release_api" 2> /dev/null; then
	commit="$(grep -oE 'commit [0-9a-f]{40}' "$work/release.json" | head -n 1 | cut -d' ' -f2 || true)"
	built="$(grep -oE 'Built: [^"\\]*' "$work/release.json" | head -n 1 || true)"
	commit="${commit:-unknown}"
	built="${built:-Built: unknown}"
fi

skip_line() {
	local build="this build"
	if [[ "$commit" =~ ^[0-9a-f]{7,}$ ]]; then
		build="build ${commit:0:7}"
	fi
	echo "Headset $1 already has $build (checksum ${expected:0:12} matches); skipping download and install."
}

failed=0
ready=()
needed=()
# Decided per headset; the APK is fetched once, and only if one needs it.
for serial in "${serials[@]}"; do
	# Wakes the connection first: the first adb call after plugging in or
	# waking the headset used to land in its drop-off gap (#589).
	wait_for_device "$serial" || true
	if [ "$force" -eq 0 ] && has_build "$serial"; then
		skip_line "$serial"
		ready+=("$serial")
	else
		needed+=("$serial")
	fi
done

apk=""
if [ "${#needed[@]}" -gt 0 ]; then
	if [ "$force" -eq 1 ]; then
		echo "Installing whatever the headsets hold (--force or MELTDOWN_FORCE_INSTALL=1)."
	fi
	fetch_apk
fi

for serial in ${needed[@]+"${needed[@]}"}; do
	echo "Installing on $serial..."
	# Woken again: the download may have taken long enough for it to doze. A
	# headset that does not answer still gets the install attempt and its
	# retries.
	wait_for_device "$serial" || true
	if install_apk "$serial"; then
		ready+=("$serial")
		echo "  Installed."
		continue
	fi
	if grep -q "INSTALL_FAILED_UPDATE_INCOMPATIBLE" <<< "$output"; then
		echo "  The copy on $serial has a different signature, so it cannot be updated in place."
		if [ "$uninstall_first" -eq 1 ]; then
			echo "  Uninstalling it first; its saved data is lost."
			adb -s "$serial" uninstall "$package" > /dev/null 2>&1 || true
			if install_apk "$serial"; then
				ready+=("$serial")
				echo "  Installed."
				continue
			fi
		else
			echo "  Run again with --uninstall-first to remove it and install (saved data is lost)."
			failed=1
			continue
		fi
	fi
	report_failure "$serial"
	failed=1
done

if [ "$failed" -eq 1 ] && [ -n "$apk" ]; then
	echo "The download is kept at $apk; the next run uses it without downloading again." >&2
fi

echo
echo "Build: commit $commit"
echo "$built"

if [ "$launch" -eq 1 ]; then
	# The expansion guards an empty list under `set -u` in macOS's bash 3.2.
	for serial in ${ready[@]+"${ready[@]}"}; do
		echo "Starting the game on $serial..."
		adb -s "$serial" shell monkey -p "$package" -c android.intent.category.LAUNCHER 1 > /dev/null
	done
fi

exit "$failed"
