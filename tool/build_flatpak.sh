#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

VERSION="$(sed -n 's/^version:[[:space:]]*\([^+[:space:]]*\).*/\1/p' pubspec.yaml | head -n 1)"
ARCH="$(uname -m)"
FLATPAK_DIR="$ROOT_DIR/build/flatpak"
OUT_FILE="$FLATPAK_DIR/Suhama-${VERSION}-linux-${ARCH}.flatpak"

flutter build linux --release

mkdir -p "$FLATPAK_DIR"
flatpak-builder \
  --state-dir="$FLATPAK_DIR/state" \
  --force-clean \
  --repo="$FLATPAK_DIR/repo" \
  "$FLATPAK_DIR/build-dir" \
  "$ROOT_DIR/linux/flatpak/com.vzpyr.suhama.yml"

flatpak build-bundle \
  "$FLATPAK_DIR/repo" \
  "$OUT_FILE" \
  com.vzpyr.suhama

echo "$OUT_FILE"
