#!/bin/bash
# Makes the language files that people download, in build/packs: packs.sh [name ...]   (no name: all). Run build.sh first.
set -euo pipefail
cd "$(dirname "$0")"
engine=build/tinyasr; mkdir -p build/packs
[ $# -gt 0 ] || set -- $(cut -f1 languages.tsv | grep -vx en-ru-uk)   # that one is in the app
git -C "$engine" sparse-checkout add $(for pack in "$@"; do echo "/models/$pack.tzf.gz"; done)
for pack in "$@"; do
    gunzip -c "$engine/models/$pack.tzf.gz" > "build/packs/$pack.offhand"
    [ "$(shasum -a 256 "build/packs/$pack.offhand" | cut -d' ' -f1)" = "$(awk -F'\t' -v p="$pack" '$1 == p {print $2}' languages.tsv)" ] || { echo "$pack is not the file in languages.tsv"; exit 1; }
done
echo "$# language files, $(du -sh build/packs | cut -f1 | tr -d ' ')"
