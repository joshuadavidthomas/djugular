#!/usr/bin/env bash
set -euo pipefail

export PATH="$HOME/.blood/bin:$HOME/.blood:$PATH"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
DIR="$ROOT/examples/camp_worker"

if [[ -z "${BLOOD_WASM_LD:-}" ]] && ! command -v wasm-ld >/dev/null 2>&1; then
    for cand in \
        /opt/homebrew/opt/lld/bin/wasm-ld \
        /usr/local/opt/lld/bin/wasm-ld \
        /nix/store/*-rust-minimal-*/lib/rustlib/*/bin/gcc-ld/wasm-ld; do
        if [[ -x "$cand" ]]; then
            export BLOOD_WASM_LD="$cand"
            break
        fi
    done
fi

mkdir -p "$DIR/worker" "$DIR/.cloudflare/output/v0/workers/default/bundle"
(cd "$ROOT" && blood build examples/camp_worker --target wasm32-unknown-unknown --emit cdylib --release -o "$DIR/worker/app.wasm")
printf '%s\n' '{"buildContext":{"isPreview":false}}' > "$DIR/.cloudflare/output/v0/config.json"
cp "$DIR/worker/worker.config.json" "$DIR/.cloudflare/output/v0/workers/default/worker.config.json"
cp "$DIR/worker/index.mjs" "$DIR/.cloudflare/output/v0/workers/default/bundle/index.mjs"
cp "$DIR/worker/app.wasm" "$DIR/.cloudflare/output/v0/workers/default/bundle/app.wasm"
ls -lh "$DIR/worker/app.wasm"
