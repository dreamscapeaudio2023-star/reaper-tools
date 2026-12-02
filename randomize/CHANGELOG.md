# Changelog

## 1.6.0

- Generate now works on a range that already holds automation items: overlapping items (from Randomize or not) are deleted and replaced by the new item in the same Undo step. Items extending outside the range are removed completely and announced beforehand; items that only touch the boundary are kept.
- Item deletion edits the envelope chunk (ReaScript has no delete call) and checks every item's position and length first; a mismatch aborts without changes.
- Numeric fields can be changed by dragging up/down and with the mouse wheel. Cmd (macOS) / Ctrl (Windows) lowers the sensitivity to one tenth. A click without movement still opens the text editor.
- Tests: 52 unit tests and the GUI test pass on the mock host (Lua 5.4 / Wasmoon). Not yet run in REAPER.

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
