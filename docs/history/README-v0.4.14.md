# v0.4.14 — diagnostic / bounded Accessibility scan

Changes: Limit each Accessibility discovery pass to a small bounded number of elements (initial 180, up to 600), run discovery at most every 2 seconds, retain healthy cached BPM references, and recognize additional Deck 2 time labels. This mitigates long stalls but does NOT guarantee the correct time fields are found.

The USB inventory diagnostic now creates its report immediately, prints the absolute output path, and creates missing output directories. This diagnostic **does not capture USB packets**.

Run: `python3 usb_diagnostic.py --output "$HOME/Desktop/ddj-usb-diagnostic.txt"`

If the report is still missing, run `python3 usb_diagnostic.py --output "$HOME/ddj-usb-diagnostic.txt"` and share the terminal output.

Build: `./build-app.sh` (requires macOS Swift toolchain).
