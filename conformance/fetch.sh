#!/bin/bash
# Copyright 2026 The strike contributors
# SPDX-License-Identifier: Apache-2.0

# Puts the files of the Unicode Character Database that strike is made from, Test262 and diamondback, which reads Test262's files, in
# FOLDER, each checked against its SHA-256 or its commit:
#
#   conformance/fetch.sh FOLDER

set -euo pipefail
[ $# = 1 ] || { echo "usage: $0 FOLDER" >&2; exit 2; }
mkdir -p "$1"
cd "$1"

# fetch SHA256 PATH: a file that is there already is checked and kept.
fetch() {
  local file=${2##*/}
  if [ ! -f "$file" ]; then
    curl --fail --silent --show-error --location --output "$file.part" "https://www.unicode.org/Public/17.0.0/$2"
    echo "$1  $file.part" | sha256sum --check --quiet
    mv "$file.part" "$file"
  fi
  echo "$1  $file" | sha256sum --check --quiet
}

# clone FOLDER COMMIT ADDRESS: a commit names every byte of what it holds.
clone() {
  if [ "$(git -C "$1" rev-parse --verify --quiet HEAD 2> /dev/null)" != "$2" ]; then
    rm -rf "$1"
    git init --quiet "$1"
    git -C "$1" fetch --quiet --depth 1 "$3" "$2"
    git -C "$1" -c advice.detachedHead=false checkout --quiet FETCH_HEAD
  fi
  [ -z "$(git -C "$1" status --porcelain)" ] || { echo "error: $PWD/$1 has been changed" >&2; exit 1; }
}

fetch 4441f573caf952ffece1d7c892e7715bd7136dfc26f96eb6f268bf1e474715fb ucd/PropertyAliases.txt
fetch 64e9a5f76f7a1e8b5a47d6a1f9a26522a251208f5276bdfa1559dac7cf2e827a ucd/PropertyValueAliases.txt
fetch 2e1efc1dcb59c575eedf5ccae60f95229f706ee6d031835247d843c11d96470c ucd/UnicodeData.txt
fetch 9f5e50d3abaee7d6ce09480f325c706f485ae3240912527e651954d2d6b035bf ucd/Scripts.txt
fetch ec2107e58825a1586acee8e0911ce18260394ac8b87e535ca325f1ccbeb06bc6 ucd/ScriptExtensions.txt
fetch 130dcddcaadaf071008bdfce1e7743e04fdfbc910886f017d9f9ac931d8c64dd ucd/PropList.txt
fetch 24c7fed1195c482faaefd5c1e7eb821c5ee1fb6de07ecdbaa64b56a99da22c08 ucd/DerivedCoreProperties.txt
fetch 71fd6a206a2c0cdd41feb6b7f656aa31091db45e9cedc926985d718397f9e488 ucd/DerivedNormalizationProps.txt
fetch ff8d8fefbf123574205085d6714c36149eb946d717a0c585c27f0f4ef58c4183 ucd/CaseFolding.txt
fetch efc25faf19de21b92c1194c111c932e03d2a5eaf18194e33f1156e96de4c9588 ucd/SpecialCasing.txt
fetch 13dd09d35a9377e33eb388a01e6581d4bfec6b2685316078c341982fa444071a ucd/extracted/DerivedBinaryProperties.txt
fetch 2cb2bb9455cda83e8481541ecf5b6dfda66a3bb89efa3fa7c5297eccf607b72b ucd/emoji/emoji-data.txt
fetch 12cc8267dc33cbd11ed32bcf6fc5dc2ad9c7a77bae1bdfba2f41b1b9b3ead8dd emoji/emoji-sequences.txt
fetch 5b25441daed2322b068c5e70cda522946a4f0274df864445a1965a92e5fc5cad emoji/emoji-zwj-sequences.txt

clone test262 2d7b22ad527737bf5017469aacffb5fa7ba19c60 https://github.com/tc39/test262.git
clone diamondback a70e84f18ad77179c06059966a6fb0e4085f27ba https://github.com/jowharshamshiri/diamondback.git
