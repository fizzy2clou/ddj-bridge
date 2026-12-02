# v0.4.19 — Deck 2 title-triggered timing and jog reset

- Watch cached AX `Title, Deck 2` value for changes. A new title resets the worker's internal jog/needle state to 12 o’clock using the existing `needle_reset` action.
- Cache AX `Elapsed time, Deck 2` and `Remaining time, Deck 2`; accept the negative remaining-time format (e.g. `-03:21` → 201 seconds).
- Snapshot both values after title change, then follow live AX values at the existing 50 ms polling cadence. The existing `duration` UI/worker field now carries **remaining** seconds when AX timing is initialized.
- Encode remaining time in HID bytes 8–11 with the same established time encoder used for elapsed bytes 4–7.
- Preserve Deck 2 MIDI, calibrated jog/backspin and existing HID template/handshake. No HID activation for Decks 1, 3, 4.

**Validation:** Source changes only; build and physical HID behavior must be tested on macOS. The second field's remaining-time semantics are a working hypothesis based on VirtualDJ observations. Reloading the same title is intentionally not detected.
