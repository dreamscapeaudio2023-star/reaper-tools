# Changelog

## 1.5.0

- Generate creates one independent Automation Item for the selected range.
- Generated items support native Amplitude, Baseline, Start offset, Play rate and looping.
- Initializes neutral transforms and selects the new item for editing.
- Protects overlapping items while allowing adjacent boundaries.
- Keeps previews available when generation is blocked by an existing item.
- Restores the original envelope on a failed transaction and keeps one-step Undo.
- Handles the reversed source-point deletion flag in REAPER versions before 7.46.
- Automated and native REAPER tests were not run for this version, at the user's request.

## 1.4.0

- Renamed the tool to Randomize and matched the background to the logo.
- Improved validation, error recovery, playback protection and settings handling.
