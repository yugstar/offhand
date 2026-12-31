#!/bin/bash
# Speaks one English sentence with the Mac's own voice and checks that the app writes most of it down.
set -euo pipefail
cd "$(dirname "$0")"
say -o build/test.wav --data-format=LEI16@16000 "The meeting starts tomorrow morning, please send the report before lunch."
heard=$(build/Earshot.app/Contents/MacOS/Earshot --file "$PWD/build/test.wav" en)
echo "heard: $heard"
right=0
for word in meeting starts tomorrow morning please send report before lunch; do
    if grep -qi "$word" <<<"$heard"; then right=$((right + 1)); fi
done
[ "$right" -ge 8 ] || { echo "only $right of 9 words"; exit 1; }
echo "ok: $right of 9 words"
