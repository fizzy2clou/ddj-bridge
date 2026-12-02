# v0.4.16 – Tempo Accessibility probe

- Preserves 50 ms cached BPM/time polling and the existing MIDI/HID needle engine.
- Scans for AXSlider/Tempo elements on the separate 5-second discovery queue.
- Shows candidate labels, raw AXValue and AXMinValue/AXMaxValue in the app.
- Optional automatic pitch only when the Tempo candidate is explicitly marked Deck 2 and AXValue contains a percent sign. Otherwise pitch remains manual.
- Stops inferring duration from remaining time. Duration stays manual, since the existing HID report uses it for the second clock field.
- Diagnostic is exploratory: djay Pro may expose slider values differently.

Build: `chmod +x build-app.sh && ./build-app.sh`

Test: enable Accessibility, move Deck 2 pitch fader at different pitch ranges, and copy the 'Candidates' line.
