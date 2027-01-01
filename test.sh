#!/bin/bash
# Checks the built app's parts for real: the Mac speaks and the engine writes, macOS refuses the internet, keys are held and text is typed.
set -euo pipefail
cd "$(dirname "$0")"
t=build/tests; engine=build/tinyasr; rm -rf "$t"; mkdir -p "$t"
NAME=$(plutil -extract CFBundleName raw Info.plist)
compile() { xcrun swiftc -O -swift-version 5 -target arm64-apple-macos14.0 "$@"; }
fail() { echo "FAILED: $1"; exit 1; }
signed_app() {   # $1 = program: wrapped and signed with the app's own entitlements
    mkdir -p "$t/$1.app/Contents/MacOS"; mv "$t/$1" "$t/$1.app/Contents/MacOS/"
    sed "s/>$NAME</>$1</g; s/\(io.github[^<]*\)</\1.test.$1</" Info.plist > "$t/$1.app/Contents/Info.plist"
    codesign --force --options runtime --entitlements App.entitlements --sign - "$t/$1.app" 2>/dev/null
}

echo "1. The app asks macOS for the microphone and nothing else"
rights=$(codesign -d --entitlements - --xml "build/$NAME.app" 2>/dev/null | plutil -convert json -o - - )
echo "   $rights"
[ "$rights" = '{"com.apple.security.app-sandbox":true,"com.apple.security.device.audio-input":true}' ] || fail "other entitlements"

echo "2. The internet"
compile Tests/sandbox.swift -o "$t/sandbox"
echo "   not sandboxed: $("$t/sandbox")"
signed_app sandbox
answer=$("$t/sandbox.app/Contents/MacOS/sandbox"); echo "   signed like the app: $answer"
[ "$answer" = "refused: Operation not permitted" ] || fail "not refused by macOS"

echo "3. Speech"
compile -parse-as-library -import-objc-header "$engine/include/tinyasr.h" Sources/Speech.swift Tests/listen.swift "$engine/target/release/libtinyasr.a" -o "$t/listen"
say -o "$t/en.wav" --data-format=LEI16@16000 "The login page crashes when the password is empty. Find the bug, fix it, and add a test."
models="build/$NAME.app/Contents/Resources/models"
heard=$("$t/listen" "$models/silero_vad.onnx" "$models/en-ru-uk.tzf" "$t/en.wav" en); echo "   heard: $heard"
right=0; for word in login page crashes password empty find bug fix test; do if grep -qi "$word" <<<"$heard"; then right=$((right + 1)); fi; done
[ "$right" -ge 8 ] || fail "only $right of 9 words"
say -v Samantha -o "$t/pause.wav" --data-format=LEI16@16000 "[[slnc 300]] If the test fails [[slnc 1200]] run it again and send me the log. [[slnc 300]]"
heard=$("$t/listen" "$models/silero_vad.onnx" "$models/en-ru-uk.tzf" "$t/pause.wav" en); echo "   with a pause: $heard"
grep -qi "test fails,\? run it again" <<<"$heard" || fail "a pause ended the sentence"
say -v Samantha -o "$t/words.wav" --data-format=LEI16@16000 "[[slnc 300]] MeghLayer stores the state in Postgres and Redis. [[slnc 300]]"
heard=$("$t/listen" "$models/silero_vad.onnx" "$models/en-ru-uk.tzf" "$t/words.wav" en MeghLayer Redis); echo "   with own words: $heard"
for word in MeghLayer Redis; do grep -q "$word" <<<"$heard" || fail "$word"; done

echo "4. Adding a language to the app itself (a copy with its own settings)"
./packs.sh Hindi Urdu
cp -R "build/$NAME.app" "$t/$NAME.app"; copy="$PWD/$t/$NAME.app"; id=io.github.yugstar.offhand.test.app
plutil -replace CFBundleIdentifier -string $id "$copy/Contents/Info.plist"
codesign --force --options runtime --entitlements App.entitlements --sign - "$copy" 2>/dev/null
data="$HOME/Library/Containers/$id/Data/Library"; added="$data/Application Support/Languages/hi-mr-ur.tzf"
rm -f "$HOME/Library/Containers/io.github.yugstar.offhand.test.app/Data/Library/Application Support/Languages/hi-mr-ur.tzf"
head -c 1000000 build/packs/Hindi.offhand > "$t/broken.offhand"
open -a "$copy" "$t/broken.offhand"; sleep 6
[ ! -e "$data/Application Support/Languages" ] || [ -z "$(ls "$data/Application Support/Languages")" ] || fail "a broken file was added"
chosen() { defaults read "$data/Preferences/$id" language; }
open -a "$copy" build/packs/Hindi.offhand; sleep 6
cmp "$added" build/packs/Hindi.offhand || fail "the language was not added"
[ "$(chosen)" = hi ] || fail "Hindi was not chosen"
open -a "$copy" build/packs/Urdu.offhand; sleep 6   # the same model under another name
[ "$(chosen)" = ur ] || fail "Urdu was not chosen"
pkill -f "$copy" || fail "the app is not running"
echo "   a broken file is refused, a good one is added and chosen"

if [ "${1:-}" = "--keys" ]; then   # takes the keyboard for 12 seconds; the terminal needs Accessibility
    echo "5. Holding the key and typing"
    compile Tests/press.swift -o "$t/press"
    compile -parse-as-library Sources/Shortcut.swift Sources/TalkKey.swift Sources/Typing.swift Tests/keys.swift -o "$t/keys"
    signed_app keys
    "$t/keys.app/Contents/MacOS/keys" > "$t/keys.txt" & sleep 2; "$t/press"; wait %1
    sed 's/^/   /' "$t/keys.txt"
    grep -qx "keys: down up down cancelled up down cancelled | down up escape" "$t/keys.txt" || fail "the key"
    grep -qx "typed: exact" "$t/keys.txt" || fail "the typing"
fi
echo "All good."
