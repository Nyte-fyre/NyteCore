# Changelog

## 0.1.0 (2026-11-29)
Milestone 1: style audit, tokens and style helpers.
- `NyteCore` global with `version = 1` (API contract v1).
- Core: event bus, `AfterCombat(fn [, key])` queue (last write wins per key, errors caught), `Print`, `/nyte` with `help`, `errors`, `test`.
- Style: tokens taken from Nyte Frames (flat dark chrome, purple accent, Friz 11, flat bar texture, 1 px black border, 14 px padding, 0.08 icon trim); Paladin Toolkit gold kept as `colors.gold`.
- `StyleFrame` (flat fill + pixel-snapped border, restyles in place, deferred for protected frames in combat), `SetBorderColor`, `SetBackgroundColor`, `StyleIcon`, `StyleFont`, `CreateText`, `ApplyButtonStates` (normal / hover / pressed / selected / disabled), `ClassColor`, `QualityColor`, `Font`, `BarTexture`, `Color`.
- `/nytetest` preview window.
- Offline load test: `python tests/run.py`.
