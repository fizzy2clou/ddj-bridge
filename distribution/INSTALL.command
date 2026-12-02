#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

fail() {
    printf '\nInstallation stopped: %s\n' "$*" >&2
    printf 'Press Return to close this window.\n'
    read -r _ || true
    exit 1
}

printf '\nDDJ Bridge OSC v1.1.2 — installer\n===================================\n\n'
[[ "$(uname -s)" == "Darwin" ]] || fail 'This installer requires macOS.'
[[ "$(uname -m)" == "arm64" ]] || fail 'This distribution is for Apple Silicon (arm64).'
SOURCE="$PWD/DDJ Bridge OSC.app"
[[ -d "$SOURCE" ]] || fail 'DDJ Bridge OSC.app is missing. Extract the entire release ZIP first.'
[[ -x "$SOURCE/Contents/Resources/BundledWorker/ddj-bridge-worker" ]] || fail 'Bundled Python worker is missing. Do not install a source-only build.'

DEST_DIR="$HOME/Applications"
DEST="$DEST_DIR/DDJ Bridge OSC.app"
mkdir -p "$DEST_DIR"

if [[ -d "$DEST" ]]; then
    BACKUP="$DEST_DIR/DDJ Bridge OSC.previous.$(date +%Y%m%d-%H%M%S).app"
    printf 'Backing up existing installation to:\n  %s\n' "$BACKUP"
    mv "$DEST" "$BACKUP" || fail 'Cannot move the previous application; quit it first.'
fi

printf 'Installing in:\n  %s\n' "$DEST"
if ! ditto "$SOURCE" "$DEST"; then
    rm -rf "$DEST"
    if [[ -n "${BACKUP:-}" && -d "$BACKUP" ]]; then
        mv "$BACKUP" "$DEST" || true
    fi
    fail 'App copy failed; previous version restored if available.'
fi

printf '\nInstalled successfully.\n'
printf 'djay Pro 6: enable OSC output to 127.0.0.1 port 10000.\n'
printf 'macOS: grant Accessibility permission when prompted.\n'
printf 'The menu-bar app starts the controller automatically.\n\n'
printf 'Opening DDJ Bridge OSC…\n'
open "$DEST" || fail 'macOS did not launch the app. Check Privacy & Security for Open Anyway.'
printf '\nYou can close this Terminal window.\n'
