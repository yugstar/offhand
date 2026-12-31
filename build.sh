#!/bin/bash
# Builds the app into build/. Needs a Mac with Apple silicon, Xcode Command Line Tools, Rust, and internet for the first run.
set -euo pipefail
cd "$(dirname "$0")"
NAME=$(plutil -extract CFBundleName raw Info.plist)
TINYASR=c2e03f26442ab2e4b9e14c3919a85eede2f86d84   # the version this app was tested with
MODELS="en-ru-uk.tzf silero_vad.onnx"   # the other languages: packs.sh

[ "$(uname -sm)" = "Darwin arm64" ] || { echo "$NAME builds only on a Mac with Apple silicon."; exit 1; }
xcrun --find swiftc >/dev/null 2>&1 || { echo "Install Apple's tools first: xcode-select --install"; exit 1; }
[ -f "$HOME/.cargo/env" ] && . "$HOME/.cargo/env"
command -v cargo >/dev/null || { echo "Install Rust first: https://rustup.rs"; exit 1; }

engine=build/tinyasr
if [ "$(git -C "$engine" rev-parse HEAD 2>/dev/null || true)" != "$TINYASR" ]; then
    rm -rf "$engine"
    # only the code and the two model files: the whole project is over 1 GB
    git clone -q --filter=blob:none --no-checkout https://github.com/dkaraush/tinyasr "$engine"
    git -C "$engine" sparse-checkout set --no-cone /src/ /include/ /Cargo.toml /README.md /LICENSE $(for m in $MODELS; do echo "/models/$m.gz"; done)
    git -C "$engine" checkout -q "$TINYASR"
fi
export MACOSX_DEPLOYMENT_TARGET=14.0
cargo build -q --release --features c-api --manifest-path "$engine/Cargo.toml"

app=build/$NAME.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources/models"
cp Info.plist "$app/Contents/"
cp App.icns LICENSE NOTICE languages.tsv "$app/Contents/Resources/"
for m in $MODELS; do gunzip -c "$engine/models/$m.gz" > "$app/Contents/Resources/models/$m"; done
xcrun swiftc -O -swift-version 5 -target arm64-apple-macos14.0 -import-objc-header "$engine/include/tinyasr.h" \
    Sources/*.swift "$engine/target/release/libtinyasr.a" -o "$app/Contents/MacOS/$NAME"
# SIGN_AS: the certificate that releases are signed with, so that macOS knows an update as the same app and keeps its permissions
codesign --force --options runtime --entitlements App.entitlements --sign "${SIGN_AS:--}" "$app"
echo "Built $app ($(du -sh "$app" | cut -f1 | tr -d ' '))"
