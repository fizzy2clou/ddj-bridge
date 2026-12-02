# Testing and troubleshooting

Run from repository root:

```sh
python3 test_osc.py
python3 test_integration.py
```

Ten automated tests cover UDP bundles, forward/reverse movement, loop wrapping, stale data, cue and hotcue resets on all decks, PLAY takeover, title changes, display fallback/cache retention, negative position and boundary handover. Integration tests mock HID/MIDI modules; they do not prove actual hardware behavior. UDP port 10000 must be free. On macOS run `./build-app.sh` for a real compile.

## Hardware regression checklist

- Load a new track; verify 12 o'clock reset. Test CUE and all eight hotcues, both paused and playing.
- Hold CUE/hotcue then press PLAY; release without a second reset.
- Verify no BPM/time flicker when triggering cues.
- Scratch forward/backward at zero and across zero; verify seamless handover.
- Test normal playback, pitch changes, reverse scratching and backspin.
- Repeat on all decks; switch between two/four-deck layouts, check time and SYNC.
- Test all eight pad modes, controller stop/start and app quit.

The project owner reported all v1.1.2 checklist items working. Automated tests were rerun successfully when preparing this repository. No additional macOS or hardware test was performed during packaging.

## Troubleshooting

| Symptom | Check |
|---|---|
| Python environment missing | Source builds: set a compatible Python path. Release builds use a bundled executable; verify `Contents/Resources/BundledWorker` exists. |
| OSC waiting/stale or frozen angle | Enable djay OSC output to loopback:10000; close other listeners and restart controller. |
| Pitch/SYNC missing | Grant Accessibility permission; ensure djay is running and decks are visible. |
| No controller display | Check USB, correct MIDI ports, HID access, initialization logs and keepalive. |
| Pad modes incorrect | Keep pad-mode compatibility and keepalive enabled. |
| App not in Dock | Expected; use headphones menu. |
| Native controller mode needed | Quit Bridge; mode may persist until controller reconnect. |

`usb_diagnostic.py` and `dump_djay_accessibility.swift` are historical diagnostic tools. Inspect their behavior before running; AX dumps can include personal track metadata. Do not publish raw captures without review.
