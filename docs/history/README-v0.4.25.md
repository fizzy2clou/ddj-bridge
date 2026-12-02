# v0.4.25 — simplified UI and automatic AX startup

- Start Controller sends the worker’s zero BPM/elapsed/duration initialization, then automatically starts 50 ms djay Pro AX polling after successful worker initialization.
- No manual Read BPM checkbox. BPM and time values remain zero until a Deck 2 title and valid timing snapshot have been detected.
- Removed manual fallback and AX BPM/track clocks UI sections.
- Moved advanced vinyl indicator controls to the Vinyl settings tab.
- Deck 2 HID, MIDI, CUE/PLAY and HOT CUE/PLAY takeover worker unchanged from v0.4.24.

macOS Swift compilation and controller testing required.
