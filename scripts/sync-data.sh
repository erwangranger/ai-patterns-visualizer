#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SRC="$ROOT/ai-patterns/data/practices.json"
if [[ ! -f "$SRC" ]]; then
  echo "Missing $SRC — run: git submodule update --init" >&2
  exit 1
fi
mkdir -p "$ROOT/docs/data" "$ROOT/data" "$ROOT/docs/ai-patterns"
cp "$SRC" "$ROOT/docs/data/practices.json"
cp "$SRC" "$ROOT/data/practices.json"
cp -r "$ROOT/ai-patterns/details" "$ROOT/docs/ai-patterns/details"
cp -r "$ROOT/ai-patterns/assets" "$ROOT/docs/ai-patterns/assets"
# .nojekyll required for underscored paths, though not strictly needed here
touch "$ROOT/docs/.nojekyll"
echo "Synced practices.json + details/assets → docs/"
