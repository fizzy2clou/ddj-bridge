# DDJ Bridge v0.4.21 — CUE/PLAY takeover

When CUE is held, PLAY press latches playback; releasing CUE no longer resets the needle or stops playback. Releasing PLAY has no effect (the MIDI handler already acts only on PLAY press). Without PLAY takeover, releasing CUE still resets and pauses. State is tracked separately for each deck; HID remains Deck 2 only.

The existing MIDI mapping, track-load timing, pitch and HID encoding are unchanged. Test on macOS hardware before relying on this behavior.
