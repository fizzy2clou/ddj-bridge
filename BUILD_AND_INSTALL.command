#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

fail() {
  printf '\nBuild stopped: %s\n' "$*" >&2
  printf 'Press Return to close.\n'
  read -r _ || true
  exit 1
}

printf '\nDDJ Bridge OSC v1.1.2 — build and install on this Mac\n====================================================\n'
[[ "$(uname -s)" == "Darwin" ]] || fail 'Run this script on an Apple Silicon Mac.'
[[ "$(uname -m)" == "arm64" ]] || fail 'This build targets Apple Silicon only.'
command -v swiftc >/dev/null || fail 'Swift compiler missing. Install Xcode Command Line Tools using: xcode-select --install'

# Prefer the system interpreter; users may already have Python installed without Homebrew.
PYTHON=""
for candidate in "${HOME}/Downloads/ddj_mac_operational_probe/.venv/bin/python3" /opt/homebrew/bin/python3 /usr/local/bin/python3 /usr/bin/python3; do
  if [[ -x "$candidate" ]] && "$candidate" -c 'import sys; assert (3,9) <= sys.version_info[:2] <= (3,13)' >/dev/null 2>&1; then
    PYTHON="$candidate"
    break
  fi
done
[[ -n "$PYTHON" ]] || fail 'Python 3.9–3.13 is required to build. Download Python from python.org or use the working operational-probe environment.'

printf 'Using Python build interpreter: %s\n' "$PYTHON"
mkdir -p build
if [[ ! -x build/package-venv/bin/python ]]; then
  "$PYTHON" -m venv build/package-venv || fail 'Cannot create Python build environment.'
fi
build/package-venv/bin/python -m pip install --upgrade pip || fail 'Cannot install pip updates (internet connection required).'
build/package-venv/bin/python -m pip install 'pyinstaller==6.16.0' -r requirements.txt || fail 'Cannot install build dependencies (internet connection required).'

build/package-venv/bin/python -m PyInstaller --noconfirm --clean --onedir \
  --name ddj-bridge-worker --paths Resources --hidden-import osc_needle \
  --collect-all hid --collect-all rtmidi --distpath build --workpath build/pyinstaller-work \
  Resources/ddj_bridge_worker.py || fail 'Worker freezing failed.'
rm -rf build/frozen-worker
mkdir -p build/frozen-worker
ditto build/ddj-bridge-worker build/frozen-worker
build/frozen-worker/ddj-bridge-worker --self-test || fail 'Frozen worker self-test failed.'
./build-app.sh || fail 'Swift app compilation failed.'
codesign --force --deep --sign - 'dist/DDJ Bridge OSC.app' || fail 'Ad-hoc signing failed.'

mkdir -p 'build/local-distribution'
ditto 'dist/DDJ Bridge OSC.app' 'build/local-distribution/DDJ Bridge OSC.app'
cp distribution/INSTALL.command distribution/README-FIRST.txt 'build/local-distribution/'
bash 'build/local-distribution/INSTALL.command' || fail 'Installation failed.'
