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
say -o "$t/en.wav" --data-format=LEI16@16000 "The meeting starts tomorrow morning, please send the report before lunch."
heard=$("$t/listen" "build/$NAME.app/Contents/Resources/models" "$t/en.wav" en); echo "   heard: $heard"
right=0; for word in meeting starts tomorrow morning please send report before lunch; do if grep -qi "$word" <<<"$heard"; then right=$((right + 1)); fi; done
[ "$right" -ge 8 ] || fail "only $right of 9 words"

if [ "${1:-}" = "--keys" ]; then   # takes the keyboard for 10 seconds; the terminal needs Accessibility
    echo "4. Holding the key and typing"
    compile Tests/press.swift -o "$t/press"
    compile -parse-as-library Sources/Shortcut.swift Sources/TalkKey.swift Sources/Typing.swift Tests/keys.swift -o "$t/keys"
    signed_app keys
    "$t/keys.app/Contents/MacOS/keys" > "$t/keys.txt" & sleep 2; "$t/press"; wait %1
    sed 's/^/   /' "$t/keys.txt"
    grep -qx "keys: down up down cancelled up | down up" "$t/keys.txt" || fail "the key"
    grep -qx "typed: exact" "$t/keys.txt" || fail "the typing"
fi
echo "All good."
