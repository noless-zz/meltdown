#!/usr/bin/env bash
# Downloads the pinned TwoVoIP GDExtension (Opus voice codec, issue #2309,
# MP-9) and unpacks its extension file and the Linux x86_64 and Android arm64
# libraries into the git-ignored game/addons/twovoip/. Native libraries are
# fetched rather than committed, as for the OpenXR Vendors plugin (owner's
# choice on #10). The release also ships web, iOS, macOS and Windows builds and
# a GDScript helper; none is unpacked, since no build of ours uses them.
# The download is refused unless its SHA-256 matches the value pinned here.
# Usage: tools/fetch_twovoip.sh
# The MELTDOWN_TWOVOIP_* variables exist for tools/test_fetch_twovoip.sh;
# CI and local builds leave them unset.
set -euo pipefail

version="v4.0"
url="https://github.com/goatchurchprime/two-voip-godot-4/releases/download/${version}/TwoVoIP.zip"
sha256="119311867299ac81fbdda6be5e19465b3267e546a19dc61b5b0495c03e37bf01"

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
url="${MELTDOWN_TWOVOIP_URL:-$url}"
sha256="${MELTDOWN_TWOVOIP_SHA256:-$sha256}"
dest="${MELTDOWN_TWOVOIP_DEST:-$root/game/addons/twovoip}"

# The platforms our builds export to: desktop client, dedicated server and CI
# run on Linux x86_64; the Quest is Android arm64.
libraries=(
	libtwovoip.linux.template_debug.x86_64.so
	libtwovoip.linux.template_release.x86_64.so
	libtwovoip.android.template_debug.arm64.so
	libtwovoip.android.template_release.arm64.so
)

scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT

echo "Fetching TwoVoIP ${version}"
curl -fsSL --retry 3 -o "$scratch/twovoip.zip" "$url"

actual="$(sha256sum "$scratch/twovoip.zip" | cut -d ' ' -f 1)"
echo "SHA-256 of the download: $actual"
if [ "$actual" != "$sha256" ]; then
	echo "Checksum mismatch: expected $sha256. Nothing was unpacked." >&2
	exit 1
fi

unzip -q "$scratch/twovoip.zip" -d "$scratch/unpacked"
# Find the addon by its extension file instead of assuming the archive layout.
manifest="$(find "$scratch/unpacked" -path '*/twovoip/twovoip.gdextension' -print -quit)"
if [ -z "$manifest" ]; then
	echo "The archive has no twovoip/twovoip.gdextension" >&2
	exit 1
fi
source_dir="$(dirname "$manifest")"

mkdir -p "$scratch/addon/libs"
cp "$manifest" "$scratch/addon/"
for library in "${libraries[@]}"; do
	if [ ! -f "$source_dir/libs/$library" ]; then
		echo "The archive has no libs/$library" >&2
		exit 1
	fi
	cp "$source_dir/libs/$library" "$scratch/addon/libs/"
done

rm -rf "$dest"
mkdir -p "$(dirname "$dest")"
mv "$scratch/addon" "$dest"
echo "Unpacked to $dest"
