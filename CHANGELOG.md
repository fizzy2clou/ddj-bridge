# Changelog

## 1.1.2 — Self-contained distribution packaging
Release workflow for Apple Silicon: frozen worker inside app, automatic installation through `INSTALL.command`; no controller logic changes. Owner confirmed local bundled build and installation succeeded and reports the app working (2026-12-02). Published v1.1.2 distribution ZIP manually from the locally built app after the hosted workflow did not complete. Downloaded-archive and clean-Mac installation verification remain pending.

## 1.1.2 — OSC Stability
Independent display and angle caches; two-second display fallback grace period; negative OSC position support and zero-boundary MIDI fallback. Owner confirmed hardware checklist passed.

## 1.1.1 — OSC Integration
OSC BPM, time and playback state with AX fallback; track and cue resets with 100 ms re-anchor; preserved PLAY takeover. Cue flicker and pre-zero movement issues identified in hardware testing.

## 1.1.0 — OSC Experimental
OSC displacement-based rotation on four decks; owner confirmed indicator tests passed. Reset behavior not yet integrated.

## 1.0 — Menu-bar release
Automatic start, menu-bar utility, pad compatibility enabled by default; legacy MIDI/AX rotation engine.

## 0.4.x — Development
Incremental Deck 2 tempo/time and transport fixes, cue/hotcue takeover, SYNC, dual/four-deck support, AX layout optimization and eight pad modes. See [historical notes](docs/history/) for individual versions; their testing statements reflect the time of writing.
