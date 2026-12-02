# DDJ Bridge v0.4.27 — BPM recovery

Based on the working v0.4.25 Swift UI and unchanged v0.4.25 Python worker.

- Reverts the v0.4.26 BPM cache invalidation on title change (suspected regression).
- While Deck 2 BPM has not been successfully read, schedules discovery retries every 0.5 seconds, skipping retries while discovery is already busy.
- After the first valid BPM, returns to the regular 5-second discovery timer and 50 ms cached AX polling.
- Leaves HID, elapsed/remaining time, pitch, jog, CUE and HOT CUE logic unchanged.

Not compiled or tested on macOS/hardware in this environment.
