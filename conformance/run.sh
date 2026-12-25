#!/bin/bash
# Copyright 2026 The strike contributors
# SPDX-License-Identifier: Apache-2.0

# Checks that src/tables.rt is what table/ makes from Unicode's files, that strike agrees with those files on every code point, that
# it answers Test262's patterns as they say, and that no hard pattern or text takes long. README.md says more of each.
#
#   conformance/run.sh           fails if one of these does not hold
#   conformance/run.sh --table   writes src/tables.rt anew
#
# DATA names a folder for what fetch.sh fetches. By default that is conformance/data, which git leaves alone.

set -euo pipefail
cd "$(dirname "$(realpath "$0")")"
[ $# = 0 ] || [ "$*" = --table ] || { echo "usage: $0 [--table]" >&2; exit 2; }
data=${DATA:-$PWD/data}
./fetch.sh "$data"
data=$(realpath "$data")
diamondback=--override_module=can.diamondback=$data/diamondback
made=$(mktemp -d)
trap 'rm -r "$made"' EXIT
../tools/bazel.sh build "$diamondback" //table
bazel-bin/table/table "$data" "$made"
if [ "$*" = --table ]; then
  cp "$made/tables.rt" ../src/tables.rt
  exit 0
fi
cmp "$made/tables.rt" ../src/tables.rt || { echo "error: src/tables.rt is not what table/ makes from Unicode's files" >&2; exit 1; }
../tools/bazel.sh build "$diamondback" //:conformance
bazel-bin/conformance "$data" record/matches.txt
