# v0.4.20 — Fix double-speed remaining-time countdown

The DDJ-1000SRT appears to calculate remaining time as total duration minus elapsed. v0.4.19 incorrectly supplied live AX remaining time in HID bytes 8–11, causing the displayed remaining time to decrease approximately twice per elapsed second.

- On Deck 2 title change, retain existing needle reset to 12 o’clock.
- When AX elapsed and remaining are available, snapshot total duration = elapsed + remaining and send it as the *fixed* second HID time field (bytes 8–11).
- Continue updating elapsed from AX in bytes 4–7; do not update total duration until the next title change.
- Preserve the existing HID encoding, MIDI mapping, pitch and jog/backspin implementation.
- Physical validation pending. If the first AX snapshot is stale, the total duration may need a retry/stability check.
