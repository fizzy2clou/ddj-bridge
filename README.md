# DDJ Bridge OSC

Unofficial macOS menu-bar utility for the Pioneer DJ DDJ-1000SRT and Algoriddim djay Pro 6. It drives the controller's jog displays using djay OSC telemetry, accessibility (AX) and MIDI, while leaving djay responsible for audio and normal controller mapping.

**Current version: 1.1.2 — hardware validated by the project owner.** Other hardware, OS versions and djay versions have not been independently validated.

## Download

**[Download DDJ Bridge OSC v1.1.2 for Apple Silicon macOS](https://github.com/fizzy2clou/ddj-bridge/releases/download/v1.1.2/DDJ_Bridge_v1.1.2_Distribution.zip)**

[Release notes](https://github.com/fizzy2clou/ddj-bridge/releases/tag/v1.1.2)

## Features

- Four independent vinyl indicators driven by actual playhead displacement, including scratching and backspins.
- Track-load, CUE and eight hotcue resets to 12 o'clock; continuous CUE/hotcue + PLAY takeover.
- MIDI jog fallback at the start of a track when OSC is clamped at zero.
- BPM, elapsed/remaining time, pitch and SYNC/REL indication; two- and four-deck layout support.
- Eight pad-mode confirmations per deck; djay retains pad-color control.
- Automatic controller start on app launch, menu-bar controls and no Dock icon.

## Easy installation (Apple Silicon macOS)

1. Download the [distribution ZIP](https://github.com/fizzy2clou/ddj-bridge/releases/download/v1.1.2/DDJ_Bridge_v1.1.2_Distribution.zip), not the source code ZIP.
2. Extract the entire archive and quit any running DDJ Bridge instance.
3. Open `INSTALL.command` to install and launch the app in `~/Applications`.
4. Grant Accessibility permission in System Settings > Privacy & Security > Accessibility.
5. Enable djay Pro 6 OSC output to `127.0.0.1`, UDP port `10000`.
6. Connect the DDJ-1000SRT. The headphones menu-bar utility starts the controller automatically.

No Homebrew, separate Python installation, pip, virtual environment or Swift developer tools are required. Apple Silicon only.

The published release was packaged locally from the owner's working bundled app. The app is ad-hoc signed, not notarized; use app-specific Open Anyway approval in Privacy & Security if needed. Downloaded-archive and clean-Mac installation testing remain pending. See [distribution guide](docs/DISTRIBUTION.md).

## Install from source (developers only)

Requirements: macOS with Swift compiler (Xcode Command Line Tools), Python 3 with `hidapi` and `python-rtmidi`, djay Pro 6 with OSC output, and a USB-connected DDJ-1000SRT. Minimum OS/Python versions have not been established. Quit other Bridge instances first.

From the repository root:

```sh
xcode-select --install # only if developer tools are missing
python3 -m venv .venv
.venv/bin/python -m pip install -r requirements.txt
chmod +x build-app.sh
./build-app.sh
open 'dist/DDJ Bridge OSC.app'
```

Wait for developer tools installation before building. An existing compatible Python environment can be reused instead. In the headphones menu, open Settings and set the Python environment field to the absolute interpreter path (`echo "$PWD/.venv/bin/python"` from the repository root). The original default points to the development probe environment in Downloads; new installations should change it. Stop/start the controller if necessary. Grant the app Accessibility permission in System Settings > Privacy & Security > Accessibility; restart if prompted.

In djay's OSC settings, enable output to **127.0.0.1**, UDP port **10000**. See [Algoriddim's OSC manual](https://help.algoriddim.com/user-manual/djay-pro-mac/settings/osc). Keep VirtualDJ-mode keepalive and pad-mode compatibility enabled. Closing Settings with the red close button quits the app; use Hide Settings to keep it running.

## Documentation

- [Self-contained installer and release workflow](docs/DISTRIBUTION.md)
- [Architecture and telemetry](docs/ARCHITECTURE.md)
- [Controller protocol notes](docs/PROTOCOL.md)
- [Testing and troubleshooting](docs/TESTING.md)
- [Changelog](CHANGELOG.md) and [historical development notes](docs/history/)

## Scope and licensing

This is an independent project, not affiliated with Pioneer DJ, Algoriddim, Serato or VirtualDJ. The controller protocol is based on observed behavior, not an official hardware SDK. No third-party application binaries, USB captures or personal track metadata are included. The owner has not selected a distribution license; do not assume permission to redistribute. The app icon is retained from the validated build and should be reviewed before public distribution.
