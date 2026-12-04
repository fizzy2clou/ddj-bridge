# Self-contained macOS distribution

This repository follows the downloadable release ZIP + `INSTALL.command` workflow
used by the X1 × djay Bridge project.

## What an end user downloads

The published **[v1.1.2 distribution ZIP](https://github.com/fizzy2clou/ddj-bridge/releases/download/v1.1.2/DDJ_Bridge_v1.1.2_Distribution.zip)** contains:

- `DDJ Bridge OSC.app` (compiled Apple Silicon Swift menu-bar app)
- a bundled, frozen Python worker including the Python runtime, `hidapi` and `python-rtmidi`
- `INSTALL.command` (copies the app to `~/Applications` and launches it)
- `README-FIRST.txt` with the essential setup instructions

Unlike `Source code (zip)`, this release archive requires **no source compilation,
Homebrew, Python installation or virtual environment**. djay Pro 6 and the DDJ-1000SRT
are still required. Enable OSC output to 127.0.0.1:10000 and grant Accessibility.

## Installation

Extract the entire ZIP, quit any running bridge, and open `INSTALL.command` (or run `bash INSTALL.command` from the extracted directory). The installer backs up an existing app, copies the bundled app to `~/Applications`, and launches it. Grant Accessibility permission and configure djay OSC output to `127.0.0.1`, UDP port `10000`.

## How the release is built

A macOS Apple Silicon GitHub Actions runner uses PyInstaller `--onedir` to freeze
`Resources/ddj_bridge_worker.py` with `osc_needle.py`, and Swift to build the GUI.
The frozen worker is placed inside the app at
`Contents/Resources/BundledWorker/ddj-bridge-worker`. The Swift GUI prefers this
executable over any previously saved external Python path. The worker protocol,
OSC logic and controller data paths are not otherwise changed.

The workflow creates an ad-hoc signed app and ZIP. **It is not notarized**.
Use app-specific approval in System Settings > Privacy & Security if macOS blocks it.

## Creating a release with GitHub Actions (optional)

1. Push this source tree, including `.github/workflows/macos-distribution.yml`,
   to the `main` branch on GitHub.
2. Open **Actions > Build macOS distribution > Run workflow**.
3. Enter `v1.1.2` in the optional **release_tag** input to publish the ZIP as
   a GitHub Release; leave blank to generate only a downloadable Actions artifact.
4. Inspect the build logs and verify the packaged download on an actual Mac.

Tags pushed as `v*` also trigger the build and release automatically.

## Manual release packaging (used for v1.1.2)

If the hosted runner is unavailable, build locally using the script below. Quit the app, verify its signature with `codesign --verify --deep --strict`, and check that `Contents/Resources/BundledWorker/ddj-bridge-worker` is executable. Copy the app and both files from `distribution/` into a clean staging folder, ensure `INSTALL.command` is executable, and create the ZIP with macOS `ditto -c -k --sequesterRsrc --keepParent`. Check it with `unzip -tq`, then attach the ZIP to a GitHub release. Test the downloaded archive before marking clean-system QA complete.

## One-command build on the development Mac (optional)

For development or local release builds, `bash BUILD_AND_INSTALL.command` compiles
and installs an app locally using Xcode Command Line Tools and a compatible Python
interpreter. The script installs build dependencies from PyPI, so an internet
connection is necessary. Unlike the release ZIP, **this is not a prebuilt install**.

## Source development

`./build-app.sh` still compiles the Swift app from source on macOS. Without a
previously frozen worker at `build/frozen-worker/`, it retains the existing
external-Python fallback path, so source developers can use a virtual environment.

## Release QA

- For automated builds, verify the GitHub Action succeeds on `macos-15-arm64`.
- Extract the ZIP on an Apple Silicon Mac, run `bash INSTALL.command`.
- Confirm the worker starts without Python configuration or Homebrew.
- Verify two-/four-deck HID, BPM/time, pitch/SYNC, hotcues, CUE + PLAY takeover,
  OSC scratching/backspins, and pre-zero MIDI fallback.
- Verify the menu-bar app quits cleanly, the installer keeps the old app as a backup,
  and no duplicate bridge instance controls the same hardware.
- Verify user-level Gatekeeper approval and Accessibility on a clean account.

On 2026-12-02 the project owner confirmed the local bundled build and installation succeeded and reported the app working on the development Mac. The v1.1.2 release was subsequently published using a locally packaged app after the hosted workflow did not complete. Downloaded-archive and clean-Mac installation verification remain pending. The previously validated v1.1.2 source behavior remains the reference for this release.
