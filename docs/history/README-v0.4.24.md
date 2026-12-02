# v0.4.24 — Zeroed startup HID display

On Start Controller, immediately after the existing handshake and HID interface open, send one Deck 2 report with BPM 0.0, elapsed 0:00.0 and total-duration field 0:00.0 (displayed remaining 0:00.0). The encoder now permits zero BPM. Normal live AX updates subsequently replace these startup values. Deck 2 jog state, MIDI mapping, CUE/HOT CUE takeover and the fixed-duration remaining-time protocol are otherwise unchanged.
