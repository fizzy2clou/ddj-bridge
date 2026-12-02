# v0.4.22 — CUE hold / PLAY ignore

When CUE is held, a PLAY press does not toggle or reset the internal needle. It only latches the running state so releasing CUE will not reset the needle. Further PLAY presses while CUE remains held are ignored. Normal PLAY toggling when CUE is not held is unchanged.

## Outstanding: double-speed remaining time

The supplied v0.4.21 code already sends fixed total duration in HID bytes 8–11 and live AX elapsed in bytes 4–7. Therefore this version does not introduce an unverified time correction. Check whether the physical elapsed field advances at 1x or 2x, and compare AX elapsed against the physical remaining countdown to isolate the fault.

Note: MIDI observation does not block the actual PLAY message from reaching djay Pro. This fix changes the bridge's internal needle behavior, not djay's transport mapping.
