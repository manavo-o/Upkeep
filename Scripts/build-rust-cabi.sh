#!/usr/bin/env bash
set -euo pipefail

export PATH="$HOME/.cargo/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
CRATE_DIR="$ROOT_DIR/rust/upkeep_core"
OUT_DIR="$ROOT_DIR/Frameworks"

if ! command -v cargo >/dev/null 2>&1; then
  echo "cargo not found. Install Rust via https://rustup.rs/ then re-run this script."
  exit 1
fi

ARCH="$(uname -m)"
if [[ "$ARCH" == "arm64" ]]; then
  TARGET="aarch64-apple-darwin"
  # Every Apple Silicon Mac supports apple-m1 (ARMv8.4 LSE atomics, dotprod, NEON, M-series scheduling).
  export RUSTFLAGS="${RUSTFLAGS:+$RUSTFLAGS }-C target-cpu=apple-m1"
else
  TARGET="x86_64-apple-darwin"
fi

# Optional Profile-Guided Optimization (UPKEEP_PGO=generate|use, profile dir in UPKEEP_PGO_DIR).
PGO_DIR="${UPKEEP_PGO_DIR:-/tmp/upkeep-pgo}"
case "${UPKEEP_PGO:-}" in
  generate)
    rm -rf "$PGO_DIR"
    mkdir -p "$PGO_DIR"
    export RUSTFLAGS="$RUSTFLAGS -C profile-generate=$PGO_DIR"
    echo "Building upkeep_core with PGO instrumentation ($PGO_DIR)..."
    ;;
  use)
    MERGED_PROF="$PGO_DIR/merged.profdata"
    if [[ ! -f "$MERGED_PROF" ]]; then
      if command -v xcrun >/dev/null 2>&1 && xcrun llvm-profdata merge -o "$MERGED_PROF" "$PGO_DIR"/*.profraw 2>/dev/null; then
        echo "Merged PGO profile data into $MERGED_PROF"
      else
        echo "WARNING: No PGO profile data found in $PGO_DIR; building without PGO." >&2
        MERGED_PROF=""
      fi
    fi
    if [[ -n "$MERGED_PROF" && -f "$MERGED_PROF" ]]; then
      export RUSTFLAGS="$RUSTFLAGS -C profile-use=$MERGED_PROF -C llvm-args=-pgo-warn-missing-function"
      echo "Building upkeep_core with PGO profile ($MERGED_PROF)..."
    fi
    ;;
esac

cd "$CRATE_DIR"
cargo build --release --target "$TARGET"
mkdir -p "$OUT_DIR/lib" "$OUT_DIR/include"
cp "target/$TARGET/release/libupkeep_core.a" "$OUT_DIR/lib/"
cp include/upkeep_core.h "$OUT_DIR/include/"
cp include/module.modulemap "$OUT_DIR/include/"
touch "$ROOT_DIR/Package.swift"
echo "Built C-ABI Rust static library: $OUT_DIR/lib/libupkeep_core.a ($TARGET)"
