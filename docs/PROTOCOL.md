# Controller protocol notes

Empirical DDJ-1000SRT protocol, not an official specification. See worker source for initialization messages and complete report template. USB VID/PID `2B73:0036`, HID usage page `FFA0`, usage `1`. Reports are 64 bytes, sent at a default 16 ms interval; keepalive is sent every 200 ms (`F0 00 20 7F 50 01 F7`). Disabling keepalive can return the controller to native mode and change display/pad behavior.

## HID report fields (zero-based offsets)

| Offset | Meaning |
|---|---|
| 0–1 | Deck header: `10/20/30/40 27` |
| 2 | SYNC/REL bit `0x02` |
| 4–7 | Upper time: minutes, seconds, milliseconds little-endian |
| 8–11 | Total duration; hardware subtracts elapsed for lower remaining time |
| 12–13 | BPM integer and fractional tenth in high nibble |
| 14–15 | Signed pitch percentage ×100, little-endian |
| 18 | Deck 1 `0F`, other decks template `0E` |
| 19–20 | Vinyl angle in tenths of degrees, little-endian |

Four-deck layout sends unsigned absolute mirrored time and `FF FF FF FF` in the duration field to blank the lower display. Negative upper time interacts with hardware subtraction and was intentionally avoided. Other bytes are preserved from the observed template; not all bits are understood.

## MIDI

Zero-based main channels 0–3, pad channels 7–10. Main notes `0B` PLAY, `0C` CUE, `36` jog touch; CC `22` relative jog centered at 64. Pad notes `00–07` trigger hotcue handling. Mode confirmation on main channel uses note/value pairs:

| Mode slot | Note | Value |
|---|---|---|
| 1 | 1B | 40 |
| 2 | 1E | 15 |
| 3 | 20 | 2A |
| 4 | 22 | 3A |
| Shift 1 | 69 | 01 |
| Shift 2 | 6B | 25 |
| Shift 3 | 6D | 0A |
| Shift 4 | 6F | 15 |

All values hexadecimal. First mode selection clears other mode indicators; subsequent selections clear the previous mode on that deck. Bridge does not send pad-color commands. Earlier intermittent white pads were not conclusively diagnosed. MIDI observation does not suppress djay's original input; initialization, keepalive and mode feedback are intentional MIDI outputs.
