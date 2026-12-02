# v0.4.28 — Deck 2 SYNC
Based on v0.4.27. Exact AX description Sync, Deck 2; Active enables REL, empty disables it; failed reads retain the last valid state. Separate sync command works even before track timing is initialized. Worker preserves the flag across periodic report rebuilds and resets it on Start Controller. No changes to deck routing or transport. Hardware testing required.
