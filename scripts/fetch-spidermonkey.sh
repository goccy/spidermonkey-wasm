#!/usr/bin/env bash
#
# fetch-spidermonkey.sh — install the SpiderMonkey wasm32-wasi static library
# and its public headers under deps/spidermonkey/.
#
# This is spidermonkey-wasm's `build_commands.configure`. The engine is built by
# scripts/build-engine-intl.sh (`make engine` locally, the `engine` job in CI)
# from the release engine.env pins; this script unpacks the archive that build
# produced. wasmify then links it into our wasm via wasmify.json's
# wasm_build.prebuilt_archives.
#
# SPIDERMONKEY_LOCAL_ARCHIVE names the archive; the default is where
# scripts/build-engine-intl.sh writes it.
#
# Outputs (git-ignored):
#   deps/spidermonkey/libspidermonkey.a   ThinLTO bitcode archive, wasm32-wasi
#   deps/spidermonkey/include/            public JSAPI headers + js-confdefs.h
#   deps/spidermonkey/.tag                the SM_TAG the tree was fetched for
set -euo pipefail

repo_root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
cd "$repo_root"

. ./engine.env
: "${SM_TAG:?engine.env must set SM_TAG}"

archive=${SPIDERMONKEY_LOCAL_ARCHIVE:-build/spidermonkey-static-intl-release.tar.gz}
dest=deps/spidermonkey
stamp=$dest/.tag

if [[ -f $stamp && $(cat "$stamp") == "$SM_TAG" && -f $dest/libspidermonkey.a && -f $dest/libjsrust.a ]]; then
    echo "[fetch-spidermonkey] up to date: $SM_TAG"
    exit 0
fi

echo "[fetch-spidermonkey] SM_TAG=$SM_TAG"
if [[ ! -f $archive ]]; then
    echo "error: no engine archive at $archive. Run: make engine (or set SPIDERMONKEY_LOCAL_ARCHIVE)" >&2
    exit 1
fi

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

echo "[fetch-spidermonkey] using $archive"
cp "$archive" "$tmp/sm.tar.gz"

# The tarball's single top-level directory is spidermonkey-dist-<type>/, holding
# libspidermonkey.a and include/. Strip it so paths are stable regardless of the
# build type baked into the artifact name.
mkdir -p "$tmp/x"
tar -xzf "$tmp/sm.tar.gz" -C "$tmp/x" --strip-components=1

# jsrust is the Rust side of the engine (encoding_rs, ICU4X, Temporal).
required_files=(libspidermonkey.a libjsrust.a include/jsapi.h include/js-confdefs.h)
for required in "${required_files[@]}"; do
    if [[ ! -e $tmp/x/$required ]]; then
        echo "error: $required missing from the engine archive" >&2
        exit 1
    fi
done

rm -rf "$dest"
mkdir -p "$(dirname "$dest")"
mv "$tmp/x" "$dest"
echo "$SM_TAG" >"$stamp"

echo "[fetch-spidermonkey] installed $dest ($(du -sh "$dest" | cut -f1))"
