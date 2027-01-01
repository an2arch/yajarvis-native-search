#!/bin/sh
set -eu
version=${1:?usage: scripts/release.sh VERSION}
case "$version" in
  v*) tag=$version; version=${version#v} ;;
  *) tag=v$version ;;
esac
repo=${GITHUB_REPOSITORY:-an2arch/yajarvis-native-search}
actual=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["version"])' plugin.json)
[ "$actual" = "$version" ] || { echo "plugin.json is $actual, requested $version" >&2; exit 1; }
asset=jarvis-plugin-arm64.zip
android_asset=jarvis-plugin-android-arm64.zip
output=$(mktemp -d)
trap 'rm -rf "$output"' EXIT
if gh release view "$tag" --repo "$repo" >/dev/null 2>&1; then
  gh release download "$tag" --repo "$repo" --pattern 'jarvis-plugin-*.zip' --dir "$output"
  [ -f "$output/$asset" ] || { echo "Release $tag is missing $asset" >&2; exit 1; }
  (cd "$output" && sha256sum jarvis-plugin-*.zip > SHA256SUMS)
  gh release upload "$tag" "$output/SHA256SUMS" --repo "$repo" --clobber
else
  ./build-release.sh
  cp "dist/$asset" "$output/"
  if [ "${BUILD_ANDROID:-0}" = 1 ]; then
    if ! { ./scripts/android.sh "$output/$asset" "$output/$android_asset" &&
      unzip -tq "$output/$android_asset"; }; then
      rm -f "$output/$android_asset"
      echo "::warning::Android build failed. Publishing the Linux package."
    fi
  fi
  (cd "$output" && sha256sum jarvis-plugin-*.zip > SHA256SUMS)
  gh release create "$tag" "$output"/jarvis-plugin-*.zip "$output/SHA256SUMS" --repo "$repo" --verify-tag --title "$tag" --generate-notes
fi
