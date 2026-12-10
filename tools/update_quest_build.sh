# shellcheck shell=bash
# The build check and the APK cache of update_quest.sh (#1437), moved out of it
# so the script stays under the 300-line limit (#2064); the bash twin of
# apk_cache.ps1. Sourced by update_quest.sh, never run on its own: it defines
# functions only. They read the script's $package, $expected, $apk_name,
# $release_url and $cache_root, and fetch_apk sets its $apk (hence SC2034).
# shellcheck disable=SC2154,SC2034

sha256_of() {
	if command -v sha256sum > /dev/null; then
		sha256sum "$1" | cut -d' ' -f1
	elif command -v shasum > /dev/null; then
		shasum -a 256 "$1" | cut -d' ' -f1
	else
		echo "Missing required tool: sha256sum or shasum" >&2
		exit 1
	fi
}

# The digest from the first non-empty line of `sha256sum` output on stdin,
# lowercase, or nothing when that line does not start with one.
sha_from_text() {
	local line field
	while IFS= read -r line || [ -n "$line" ]; do
		line="${line//$'\r'/}"
		read -r field _ <<< "$line" || true
		if [ -z "$field" ]; then
			continue
		fi
		# sha256sum prefixes the line with a backslash when it escapes the file name.
		field="$(tr 'A-F' 'a-f' <<< "${field#\\}")"
		if [[ "$field" =~ ^[0-9a-f]{64}$ ]]; then
			echo "$field"
		fi
		return 0
	done
}

# The checksum of the build installed on the headset, or nothing when the
# package is missing or anything about the answer is unclear.
headset_sha() {
	local serial="$1" paths base sum
	paths="$(adb -s "$serial" shell pm path "$package" 2> /dev/null)" || return 0
	base="$(tr -d '\r' <<< "$paths" | grep -E '^package:/[^[:space:]]*/base\.apk$' | head -n 1 || true)"
	base="${base#package:}"
	if [ -z "$base" ]; then
		return 0
	fi
	sum="$(adb -s "$serial" shell sha256sum "$base" 2> /dev/null)" || return 0
	sha_from_text <<< "$sum"
}

# Whether the headset holds exactly the release's build. Never true on doubt.
has_build() {
	local installed
	[ -n "$expected" ] || return 1
	installed="$(headset_sha "$1")"
	[ -n "$installed" ] && [ "$installed" = "$expected" ]
}

# Sets $apk to the release APK, verified, at <cache>/<checksum>/. A cached copy
# with the release's checksum is used without downloading. Older builds are
# deleted, and so are downloads left over from a run over an hour ago.
fetch_apk() {
	local partial actual entry name
	if [ -n "$expected" ] && [ -f "$cache_root/$expected/$apk_name" ] \
		&& [ "$(sha256_of "$cache_root/$expected/$apk_name")" = "$expected" ]; then
		echo "Using the copy already downloaded (${expected:0:12})."
		actual="$expected"
	else
		mkdir -p "$cache_root"
		partial="$(mktemp -d "$cache_root/partial-XXXXXX")"
		echo "Downloading $apk_name from the main-latest release..."
		if ! curl -fsSL -o "$partial/$apk_name" "$release_url/$apk_name" \
			|| ! curl -fsSL -o "$partial/$apk_name.sha256" "$release_url/$apk_name.sha256"; then
			rm -rf "$partial"
			echo "Could not download the build. Nothing was installed." >&2
			exit 1
		fi
		local release_sha
		release_sha="$(cut -d' ' -f1 < "$partial/$apk_name.sha256" | tr 'A-F' 'a-f')"
		actual="$(sha256_of "$partial/$apk_name")"
		if [ "$release_sha" != "$actual" ]; then
			rm -rf "$partial"
			echo "Checksum mismatch: the release says $release_sha but the download is $actual." >&2
			echo "Nothing was installed. Try again in a few minutes; the release may be mid-upload." >&2
			exit 1
		fi
		echo "Checksum verified: $actual"
		# Named by what was downloaded: the release may have moved on since
		# $expected was read.
		rm -rf "${cache_root:?}/$actual"
		mv "$partial" "$cache_root/$actual"
	fi
	apk="$cache_root/$actual/$apk_name"
	for entry in "$cache_root"/*/; do
		[ -d "$entry" ] || continue
		name="$(basename "$entry")"
		if [ "$name" = "$actual" ]; then
			continue
		fi
		if [[ "$name" == partial-* ]] && [ -n "$(find "$entry" -maxdepth 0 -mmin -60)" ]; then
			continue
		fi
		rm -rf "$entry"
	done
}
