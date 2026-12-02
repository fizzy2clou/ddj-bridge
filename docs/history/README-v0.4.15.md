# DDJ Bridge v0.4.15 — 50 ms AX polling

- Cached BPM, elapsed and remaining AX elements are read every 50 ms (20 Hz).
- Missing-field discovery runs on a separate serial queue every five seconds; it does not block cached reads.
- Cached elements are shared using a short lock; AX calls never run under the lock.
- Time values remain limited by djay Pro’s approximately one-second Accessibility resolution.
- Pitch is calculated from current BPM / original BPM when enabled.
- Existing MIDI transport, needle and HID worker remain unchanged.
- USB diagnostic is included separately as `usb_diagnostic.py`. It inventories devices and capture interfaces, not raw USB payloads.

Build on macOS: `./build-app.sh` then `open "dist/DDJ Bridge.app"`.
Run diagnostic: `python3 usb_diagnostic.py --output "$HOME/ddj-usb-diagnostic.txt"`.

**Not compiled or hardware tested in this environment.**
