DDJ Bridge OSC v1.1.2 — Apple Silicon macOS distribution

1. Extract the entire release ZIP.
2. Double-click INSTALL.command, or open Terminal in this folder and run:
     bash INSTALL.command
3. The installer copies DDJ Bridge OSC.app into ~/Applications and launches it.
4. In djay Pro 6, enable OSC output to 127.0.0.1 on UDP port 10000.
5. Grant macOS Accessibility permission when prompted.
6. The app runs from the headphones icon in the menu bar.

A compatible Python runtime, hidapi and python-rtmidi are included inside the
app. No Python installation, virtual environment, Homebrew, compiler or
Terminal commands are needed to run the packaged app.

IMPORTANT: This community build is ad-hoc signed, not Developer ID notarized.
If macOS blocks the downloaded app, go to System Settings > Privacy & Security
and approve this particular app under Open Anyway. Do not disable Gatekeeper.

Quit older DDJ Bridge versions before running this app. The installer makes
a backup of an existing installation in ~/Applications.

Only Apple Silicon Macs are targeted by this distribution. macOS and djay Pro
version compatibility beyond the development setup is not yet verified.

Independent community project, not affiliated with Pioneer DJ or Algoriddim.
