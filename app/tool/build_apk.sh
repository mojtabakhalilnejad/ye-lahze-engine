#!/usr/bin/env bash
# Builds release APKs from the files of one commit, marks them with its SHA and
# records their SHA-256. The result is the directory OUT_DIR/yelahze-<sha12>,
# holding both APKs and BUILD_INFO.txt. One rename creates it, so it is either
# complete or not there. Once the inputs are accepted, an earlier build of the
# same commit is removed; nothing else in OUT_DIR is touched.
#
#   tool/build_apk.sh OUT_DIR [APP_DIR]
#
# APP_DIR is a Flutter app inside the repository; the default is app/ itself.
# The build runs in a fresh export of HEAD, so untracked and ignored files can
# not get into an APK. Two optional variables serve an app with its own pack:
#   PREPARE  script, relative to the repository root, run at the root of the
#            export to assemble generated inputs from committed files
#   TARGET   entry point relative to APP_DIR (default lib/main.dart)
# Both must be relative paths that stay inside the export.
set -euo pipefail

[ $# -ge 1 ] || { echo "usage: $0 OUT_DIR [APP_DIR]" >&2; exit 2; }
mkdir -p "$1"
out=$(cd "$1" && pwd)
refuse() {
  echo "refusing to build: $1" >&2
  exit 1
}
for path in "${PREPARE:-}" "${TARGET:-}"; do
  case "/$path/" in
    //) ;;
    //* | */../*) refuse "PREPARE and TARGET must be relative, without '..'" ;;
  esac
done

app=$(cd "${2:-$(dirname "$0")/..}" && pwd)
repo=$(git -C "$app" rev-parse --show-toplevel)
dir=$(git -C "$app" rev-parse --show-prefix)
if [ -n "$(git -C "$repo" status --porcelain)" ]; then
  # They would not be in the APK, which is easy to mistake for a tested change.
  refuse "the working tree has uncommitted changes"
fi
sha=$(git -C "$repo" rev-parse HEAD)

work=$(realpath "$(mktemp -d)")
# Staged inside OUT_DIR so that publishing is a rename on one file system.
stage=$(mktemp -d "$out/.staging.XXXXXX")
trap 'rm -rf "$work" "$stage"' EXIT
mkdir "$work/src"
git -C "$repo" archive "$sha" | tar -x -C "$work/src"

if [ -n "${PREPARE:-}" ]; then
  # A regular file of the commit, so that no link can lead to another script.
  case "$(git -C "$repo" ls-tree "$sha" -- "$PREPARE")" in
    100*) ;;
    *) refuse "PREPARE is not a file of this commit" ;;
  esac
  (cd "$work/src" && bash "./$PREPARE")
fi
# PREPARE may have written the entry point, so it is checked in the export.
case "$(realpath -e -- "$work/src/$dir${TARGET:-lib/main.dart}" 2>/dev/null)" in
  "$work/src"/*) ;;
  *) refuse "TARGET is not a file inside the export" ;;
esac
# This run's own result, and only that: a failure must not leave an earlier
# build of this commit looking like the new one.
result="$out/yelahze-${sha:0:12}"
rm -rf -- "$result"

(cd "$work/src/$dir" &&
  flutter pub get --enforce-lockfile &&
  flutter build apk --release --split-per-abi --no-pub \
    --target-platform android-arm64,android-arm \
    --target "${TARGET:-lib/main.dart}" --dart-define=SOURCE_SHA="$sha")

info="source_sha $sha"
for abi in arm64-v8a armeabi-v7a; do
  apk="$work/src/${dir}build/app/outputs/flutter-apk/app-$abi-release.apk"
  # Two entries of one name would make what is hashed below ambiguous.
  repeated=$(unzip -Z1 "$apk" | LC_ALL=C sort | uniq -d)
  [ -z "$repeated" ] || { echo "repeated entry names in $apk" >&2; exit 1; }
  # The marker must be inside the compiled code of this very file.
  marked=$(unzip -p "$apk" "lib/$abi/libapp.so" | grep -a -c -- "$sha" || true)
  [ "$marked" != 0 ] || { echo "no source marker in $apk" >&2; exit 1; }
  name="yelahze-${sha:0:12}-$abi.apk"
  cp "$apk" "$stage/$name"
  info+=$'\n'"apk $(cd "$stage" && sha256sum "$name")"
done

# What the app's own assets are inside each file, to check which pack shipped.
prefix=assets/flutter_assets/assets/
assets() {
  local entry digest
  unzip -Z1 "$1" "$prefix*" | LC_ALL=C sort | while IFS= read -r entry; do
    digest=$(unzip -p "$1" "$entry" | sha256sum)
    echo "asset ${digest%% *}  ${entry#"$prefix"}"
  done
}
arm64=$(assets "$stage/yelahze-${sha:0:12}-arm64-v8a.apk")
arm32=$(assets "$stage/yelahze-${sha:0:12}-armeabi-v7a.apk")
[ "$arm64" = "$arm32" ] || { echo "the two APKs hold different assets" >&2; exit 1; }
info+=$'\n'"$arm64"

echo "$info" >"$stage/BUILD_INFO.txt"
chmod 755 "$stage"
sync
mv -T "$stage" "$result"
cat "$result/BUILD_INFO.txt"
