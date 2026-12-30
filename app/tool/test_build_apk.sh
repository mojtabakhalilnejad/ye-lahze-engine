#!/usr/bin/env bash
# Tests build_apk.sh in a throwaway repository with a fake flutter, so it needs
# no Android SDK: bash tool/test_build_apk.sh
set -euo pipefail
script=$(cd "$(dirname "$0")" && pwd)/build_apk.sh
root=$(realpath "$(mktemp -d)")
trap 'rm -rf "$root"' EXIT

mkdir -p "$root/bin" "$root/repo/app/lib" "$root/repo/tools"
cat >"$root/bin/flutter" <<'FAKE'
#!/usr/bin/env bash
[ "$1" = build ] || exit 0
for a in "$@"; do
  case $a in --dart-define=SOURCE_SHA=*) sha=${a##*=} ;; esac
done
out=$PWD/build/app/outputs/flutter-apk
for abi in arm64-v8a armeabi-v7a; do
  [ "${FAIL_ABI:-}" != "$abi" ] || sha=wrong
  d=$(mktemp -d)
  mkdir -p "$d/lib/$abi" "$d/assets/flutter_assets/assets" "$out"
  echo "code $sha" >"$d/lib/$abi/libapp.so"
  cp lib/*.dart "$d/assets/flutter_assets/assets/"
  [ "${DIFFER_ABI:-}" != "$abi" ] || echo more >>"$d/assets/flutter_assets/assets/main.dart"
  (cd "$d" && python3 -m zipfile -c "$out/app-$abi-release.apk" lib assets)
  if [ "${REPEAT_ABI:-}" = "$abi" ]; then
    python3 -W ignore -c 'import sys, zipfile
zipfile.ZipFile(sys.argv[1], "a").writestr(sys.argv[2], "other")' \
      "$out/app-$abi-release.apk" "lib/$abi/libapp.so"
  fi
  rm -rf "$d"
done
FAKE
chmod +x "$root/bin/flutter"
export PATH="$root/bin:$PATH"

cd "$root/repo"
echo 'void main() {}' >app/lib/main.dart
echo 'echo prepared >app/lib/generated.dart' >tools/prepare.sh
echo 'ignored.dart' >.gitignore
echo "touch '$root/ran'" >"$root/outside.sh"
ln -s "$root/outside.sh" tools/link.sh
git init -q
git add -A
git -c user.name=t -c user.email=t@example.invalid commit -qm one
sha=$(git rev-parse HEAD)
result="$root/out/yelahze-${sha:0:12}"

failures=0
check() {
  if eval "$2"; then echo "ok   $1"; else
    echo "FAIL $1"
    failures=$((failures + 1))
  fi
}
build() { "$script" "$root/out" "$root/repo/app" >"$root/log" 2>&1; }

echo stray >app/lib/ignored.dart
check "a good build publishes one complete directory" \
  'build && [ "$(ls -A "$root/out")" = "yelahze-${sha:0:12}" ] && [ "$(ls "$result" | wc -l)" = 3 ]'
check "ignored files stay out" '! grep -q ignored "$result/BUILD_INFO.txt"'
check "PREPARE runs inside the export" \
  'PREPARE=tools/prepare.sh build && grep -q generated.dart "$result/BUILD_INFO.txt" && [ ! -e app/lib/generated.dart ]'
check "a bad second ABI publishes nothing and removes the old build" \
  '! FAIL_ABI=armeabi-v7a build && [ -z "$(ls -A "$root/out")" ]'
for abi in arm64-v8a armeabi-v7a; do
  check "a repeated entry name in $abi is rejected" \
    '! REPEAT_ABI=$abi build && grep -q "repeated entry" "$root/log" && [ -z "$(ls -A "$root/out")" ]'
done
check "ABIs with different assets are rejected" \
  '! DIFFER_ABI=armeabi-v7a build && grep -q "different assets" "$root/log" && [ -z "$(ls -A "$root/out")" ]'
mkdir -p "$root/out/yelahze-000000000000" "$root/out/.staging.other"
echo keep >"$root/out/yelahze-notes.txt"
echo keep >"$root/out/BUILD_INFO.txt"
others() { [ -d "$root/out/yelahze-000000000000" ] && [ -d "$root/out/.staging.other" ] && [ -f "$root/out/yelahze-notes.txt" ] && [ -f "$root/out/BUILD_INFO.txt" ]; }
check "other outputs survive a build" 'build && others'
check "refused inputs delete nothing" \
  '! TARGET=lib/none.dart build && ! PREPARE=missing.sh build && others && [ -d "$result" ]'
check "a failed build removes only its own result" \
  '! FAIL_ABI=armeabi-v7a build && others && [ ! -e "$result" ]'
rm -rf "$root/out" && mkdir "$root/out"
for bad in "$root/outside.sh" ../outside.sh tools/../../outside.sh tools/link.sh missing.sh; do
  check "PREPARE=$bad is refused" \
    '! PREPARE="$bad" build && grep -q "refusing to build" "$root/log" && [ ! -e "$root/ran" ]'
done
check "an absolute TARGET is refused" '! TARGET="$root/outside.sh" build'
check "a TARGET with .. is refused" '! TARGET=../tools/prepare.sh build'
check "a missing TARGET is refused" '! TARGET=lib/none.dart build'
check "a TARGET written by PREPARE is accepted" \
  'echo "cp app/lib/main.dart app/lib/own.dart" >tools/own.sh && git add tools/own.sh && git -c user.name=t -c user.email=t@example.invalid commit -qm two && PREPARE=tools/own.sh TARGET=lib/own.dart build'
rm app/lib/ignored.dart
echo change >>app/lib/main.dart
rm -rf "$root/out" && mkdir "$root/out"
check "a dirty tree is refused" '! build && [ -z "$(ls -A "$root/out")" ]'

[ "$failures" = 0 ]
