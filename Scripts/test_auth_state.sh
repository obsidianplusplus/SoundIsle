#!/bin/bash
set -euo pipefail

# Compiles the real AppStore with offline adapters; no simulator, network or
# system Keychain is accessed. Requires the active Xcode's Swift 6 toolchain.
script_dir="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
project_dir="$(CDPATH= cd -- "$script_dir/.." && pwd)"
auth_probe_dir="$(mktemp -d "${TMPDIR:-/tmp}/soundisle-auth-state.XXXXXX")"
cleanup() { rm -rf -- "$auth_probe_dir"; }
trap cleanup EXIT
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM

xcrun swiftc \
    -swift-version 6 \
    -enable-upcoming-feature NonisolatedNonsendingByDefault \
    -parse-as-library \
    "$project_dir/App/Core/Models.swift" \
    "$project_dir/App/Core/DemoCatalog.swift" \
    "$project_dir/App/Core/PlaybackBookmark.swift" \
    "$project_dir/App/Core/AppStore.swift" \
    "$project_dir/Tests/AuthStateProbe.swift" \
    -o "$auth_probe_dir/AuthStateProbe"

"$auth_probe_dir/AuthStateProbe"
"$auth_probe_dir/AuthStateProbe" --ui-testing-demo
