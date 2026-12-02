# DDJ Bridge 1.0
Based on the hardware-confirmed v0.4.38. The Python worker is unchanged.
Launch the app and it immediately attempts to start the controller with pad compatibility enabled. It lives in the macOS menu bar (headphones icon), not the Dock. Open Settings shows the existing diagnostics and calibration. Hide Settings keeps the controller running; the red close button or Quit DDJ Bridge terminates the app and worker. Start/Stop are available in the menu. If startup fails, open Settings to inspect diagnostics and the Python path, then retry Start Controller. The Python path is remembered. This does not install a macOS login item.
Build using ./build-app.sh, then open "dist/DDJ Bridge.app". Requires the existing Python virtual environment with hidapi and python-rtmidi and macOS Accessibility permission. Reauthorize if macOS requests it after rebuilding.
Swift parse and shell/Python syntax checks performed; macOS compilation and physical testing pending.


The final 1.0 package includes the custom DDJ Bridge application icon (Resources/AppIcon.icns), installed by build-app.sh. The menu bar symbol is unchanged.
