#!/bin/sh
set -eu
cd "$(dirname "$0")"
dest=mozc
base="https://raw.githubusercontent.com/google/mozc/${MOZC_REF:-83e3c2bc7dd937cdfaeefc12dffce68a1e4a58bb}"
mkdir -p "$dest"
tmp=$(mktemp -d "$dest/.download.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
for file in dictionary00.txt dictionary01.txt dictionary02.txt dictionary03.txt dictionary04.txt dictionary05.txt dictionary06.txt dictionary07.txt dictionary08.txt dictionary09.txt connection_single_column.txt reading_correction.tsv id.def README.txt; do
    curl --fail --location --retry 3 "$base/src/data/dictionary_oss/$file" -o "$tmp/$file"
done
curl --fail --location --retry 3 "$base/src/data/preedit/romanji-hiragana.tsv" -o "$tmp/romanji-hiragana.tsv"
curl --fail --location --retry 3 "$base/LICENSE" -o "$tmp/LICENSE"
mv "$tmp"/* "$dest/"
