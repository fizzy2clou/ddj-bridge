# v0.4.23 — HOT CUE / PLAY takeover

Extends the v0.4.22 CUE/PLAY latch to all eight HOT CUE pads (MIDI pad notes 0–7). If a paused deck begins temporary playback from a held HOT CUE, pressing PLAY while any HOT CUE remains held latches the internal needle playback state. Releasing the final HOT CUE no longer resets or pauses the needle. Without PLAY takeover, releasing the final HOT CUE restores the prior paused state. Multiple held pads share the same latch, cleared when the final pad is released. PLAY while a HOT CUE is held does not toggle the internal needle.

Deck 2 remains the only physical HID output. Timing and pitch code are unchanged. As before, MIDI observation does not intercept messages reaching djay Pro.
