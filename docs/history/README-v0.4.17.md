# v0.4.17 — Deck 2 tempo discovery + complete Accessibility inventory

- Retains 50 ms cached BPM/time polling.
- Expands background discovery budget and tempo candidate cache; Deck 2 tempo candidates are prioritized in the status display rather than hidden by the first 12 Deck 1 candidates.
- Adds `dump_djay_accessibility.swift`, an independent, read-only, breadth-first Accessibility inventory of all accessible djay Pro UI elements (not just sliders). Exports TSV columns: index, depth, role, subrole, title, description, value, min, max, identifier, parent index.
- Run with djay Pro open: `swift dump_djay_accessibility.swift "$HOME/Desktop/djay-accessibility-elements.tsv"`
- If Terminal lacks Accessibility permission, grant it in macOS System Settings > Privacy & Security > Accessibility, then rerun.
- Search the TSV for `Tempo, Deck 2`, `position`, `jog`, `needle`, etc. The dump captures current values at one instant, not live updates.
- The app still uses Deck 2 AX tempo only when the experimental toggle is enabled and the discovered value is a percent string.
- Remaining-time/duration HID protocol is not changed in this version.
- Swift code not compiled on macOS in this environment; hardware verification needed.
