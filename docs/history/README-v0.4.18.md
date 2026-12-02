# DDJ Bridge v0.4.18 — Deck 2 tempo and time safety

Changes: defaults automatic AX tempo pitch on; caches exact AXSlider description `Tempo, Deck 2`, parses signed percentage from AXValue, and polls the cached element on the existing 50 ms loop. Removes bridge AX candidate diagnostics (the standalone inspector remains separate). Keeps basic AX connection/tempo status and ordinary worker logs. HID bytes 8–11 are zeroed instead of carrying unverified duration; this **does not guarantee a blank display** and requires hardware verification.

Unchanged: Deck 2 MIDI transport/jog/backspin, HID template and other fields, 16 ms HID loop, handshake, keepalive, 50 ms AX polling and 5 s discovery, four-deck MIDI scaffolding. No HID support added for Decks 1/3/4 without packet evidence.

Build on macOS: `chmod +x build-app.sh && ./build-app.sh && open 'dist/DDJ Bridge.app'`. Requires `hid` and `rtmidi` in configured Python environment and macOS Accessibility permission. Test pitch at negative/zero/positive fader positions; inspect second clock, elapsed clock, BPM and Deck 2 CUE/HOT CUE/backspin. No macOS compile or hardware test was possible here.
