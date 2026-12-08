#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SRC="$ROOT/ai-patterns/data/practices.json"
if [[ ! -f "$SRC" ]]; then
  echo "Missing $SRC — run: git submodule update --init" >&2
  exit 1
fi
mkdir -p "$ROOT/docs/data" "$ROOT/data"
cp "$SRC" "$ROOT/docs/data/practices.json"
cp "$SRC" "$ROOT/data/practices.json"
echo "Synced practices.json → docs/data/ and data/"
