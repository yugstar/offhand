#!/bin/bash
# Makes the language files that people download, in build/packs: packs.sh [Hindi ...]   (no name: all). Run build.sh first.
set -euo pipefail
cd "$(dirname "$0")"
engine=build/tinyasr; mkdir -p build/packs
# one line for each language: its file's name (as in Languages.swift), its model, the model's SHA-256; those of en-ru-uk are in the app
all=$(awk -F'\t' '$1 != "en-ru-uk" {for (i = 3; i <= NF; i++) {name = $i; sub(/^[^=]*=/, "", name); sub(/ \(/, "-", name); sub(/\)/, "", name); gsub(/å/, "a", name); print name, $1, $2}}' languages.tsv)
[ $# -gt 0 ] || set -- $(cut -d' ' -f1 <<<"$all")
for name in "$@"; do
    read -r model hash < <(awk -v n="$name" '$1 == n {print $2, $3}' <<<"$all") || { echo "No language file for $name"; exit 1; }
    [ -f "$engine/models/$model.tzf.gz" ] || git -C "$engine" sparse-checkout add "/models/$model.tzf.gz"
    gunzip -c "$engine/models/$model.tzf.gz" > "build/packs/$name.offhand"
    [ "$(shasum -a 256 "build/packs/$name.offhand" | cut -d' ' -f1)" = "$hash" ] || { echo "$name is not the file in languages.tsv"; exit 1; }
done
echo "$# language files, $(du -sh build/packs | cut -f1 | tr -d ' ')"
