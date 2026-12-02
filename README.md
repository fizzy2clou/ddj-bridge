# DDJ Bridge OSC

Unofficial macOS menu-bar utility for the Pioneer DJ DDJ-1000SRT and Algoriddim djay Pro 6. It drives the controller's jog displays using djay OSC telemetry, accessibility (AX) and MIDI, while leaving djay responsible for audio and normal controller mapping.

**Current version: 1.1.2 — hardware validated by the project owner.** Other hardware, OS versions and djay versions have not been independently validated.

## Features

- Four independent vinyl indicators driven by actual playhead displacement, including scratching and backspins.
- Track-load, CUE and eight hotcue resets to 12 o'clock; continuous CUE/hotcue + PLAY takeover.
- MIDI jog fallback at the start of a track when OSC is clamped at zero.
- BPM, elapsed/remaining time, pitch and SYNC/REL indication; two- and four-deck layout support.
- Eight pad-mode confirmations per deck; djay retains pad-color control.
- Automatic controller start on app launch, menu-bar controls and no Dock icon.

## Install from source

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

- [Architecture and telemetry](docs/ARCHITECTURE.md)
- [Controller protocol notes](docs/PROTOCOL.md)
- [Testing and troubleshooting](docs/TESTING.md)
- [Changelog](CHANGELOG.md) and [historical development notes](docs/history/)

## Scope and licensing

This is an independent project, not affiliated with Pioneer DJ, Algoriddim, Serato or VirtualDJ. The controller protocol is based on observed behavior, not an official hardware SDK. No third-party application binaries, USB captures or personal track metadata are included. The owner has not selected a distribution license; do not assume permission to redistribute. The app icon is retained from the validated build and should be reviewed before public distribution.
