# v0.4.33 experimental time sentinel
Four-deck mode sends FF FF FF FF in the first time field and the selected AX time in the second. Hardware interpretation is unknown; revert to v0.4.31 if necessary. Discovery stops when required controls are found and avoids redundant BPM and time reads. Two-deck time encoding is unchanged.
