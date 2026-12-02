# Architecture

`DDJBridge.swift` is the SwiftUI/AppKit menu-bar frontend, launches the Python worker and exchanges newline-delimited JSON over stdin/stdout. It reads djay's accessibility tree for pitch, SYNC, track title, layout and fallback display data. AX polling is scheduled every 50 ms, discovery every 5 s and layout detection every 1 s. Independent deck readers and coordinated invalidation handle two/four-deck switching.

`Resources/ddj_bridge_worker.py` manages MIDI observation and feedback, controller initialization, HID reports, transport reconciliation and display selection. `Resources/osc_needle.py` is a passive UDP receiver bound to loopback port 10000, with separate state for each deck. It parses OSC messages and nested bundles using the Python standard library. No SYSTEM ONE emulation is used.

## Telemetry

The implementation accepts `/djay/turntable{1..4}/` followed by `playback/time`, `playback/bpm`, `playback/playing`, `song/title`, `song/loaded`, `song/duration`, `loop/active`, `loop/inTime`, `loop/outTime`. These are the receiver's implemented keys; actual delivery of every optional key has not been independently verified. Position is measured in seconds. Velocity is derived from position delta divided by local receive-time delta, not a direct engine velocity field. The OSC receiver does not send control commands to djay.

Angle is in tenths of degrees: `(angle + 2000 * delta_seconds) % 3600` (33⅓ RPM at normal speed). No simulated backspin is applied to the OSC angle. Samples after a gap over 500 ms re-anchor; displacements over 350 ms are treated as seeks. Loop wrap correction is applied when valid loop bounds are known. The seek heuristic can reject extreme scratches.

Track-title changes and MIDI CUE/hotcue events reset the angle and re-anchor for 100 ms. Release after temporary cue playback resets unless PLAY has taken over or a hotcue was triggered during playback. Same-title reload detection is not guaranteed. MIDI transport/touch events protect transport reconciliation for 1.25 s.

At a confirmed zero position for 25 ms, reverse touched CC22 movement activates boundary fallback. It uses the legacy jog gain and measured event interval (capped at 20 ms); forward movement continues while clamped. Touch release ends fallback, and the first nonzero OSC sample re-anchors without adding a jump. Negative OSC positions are accepted directly. No simulated boundary coast. Actual negative-position delivery versus zero clamping has not been separately captured.

## Display source selection

OSC BPM and duration are cached independently of the rotation reference. Cue resets do not clear display metadata. OSC position is preferred for up to two seconds after the last sample, then AX fallback is used. Pitch and SYNC remain AX-derived. Playback state uses live OSC with MIDI guard and AX reconciliation. Two-deck mode uses elapsed and duration; four-deck mode mirrors the absolute time selected in djay and blanks the lower field using the HID sentinel. AX still determines layout and time sign. A stale OSC angle freezes until telemetry resumes.

## Maintenance

Keep the validated OSC angle algorithm and controller keepalive intact when optimizing AX. Legacy tuning controls and the old Needle class remain in the code; jog gain still affects boundary fallback. Do not remove the MIDI boundary path when removing unused coast controls. Preserve per-deck state and test cue/PLAY takeover on all decks. The app uses bundle identifier `com.ddjbridge.osc.experimental`, distinct from the original v1.0 app.
