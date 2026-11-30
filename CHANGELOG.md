# Changelog

## 0.2.0 (2026-11-29)
Milestone 2: widgets and the shared settings window. Suite accent confirmed purple.
- Widgets (plain frames, no Blizzard option templates or UIDropDownMenu): `CreatePanel`, `CreateButton`, `CreateCheck`, `CreateSlider` (Shift + wheel steps, plain wheel scrolls the page), `CreateDropdown` (styled list, 12 rows, wheel scrolls), `CreateEditBox` (Enter / leaving saves, Escape reverts), `CreateColorSwatch` (Blizzard color picker, live preview, cancel restores, optional alpha). Extras: `CreateHeader`, `StackWidgets`. Every value widget has `:Refresh()`.
- Settings window (`/nyte`): one tab per `RegisterModule(id, { title, build, refresh?, order? })`, pages built on first open, scroll when tall, a page that errors shows the error instead of breaking the window, modules registered later get a tab right away, refuses to open in combat and closes when combat starts. `OpenSettings(id)`, `CloseSettings`, `ToggleSettings`, `RefreshSettings`.
- `/nyte demo` adds a widget demo tab (nothing saved).

## 0.1.0 (2026-11-29)
Milestone 1: style audit, tokens and style helpers.
- `NyteCore` global with `version = 1` (API contract v1).
- Core: event bus, `AfterCombat(fn [, key])` queue (last write wins per key, errors caught), `Print`, `/nyte` with `help`, `errors`, `test`.
- Style: tokens taken from Nyte Frames (flat dark chrome, purple accent, Friz 11, flat bar texture, 1 px black border, 14 px padding, 0.08 icon trim); Paladin Toolkit gold kept as `colors.gold`.
- `StyleFrame` (flat fill + pixel-snapped border, restyles in place, deferred for protected frames in combat), `SetBorderColor`, `SetBackgroundColor`, `StyleIcon`, `StyleFont`, `CreateText`, `ApplyButtonStates` (normal / hover / pressed / selected / disabled), `ClassColor`, `QualityColor`, `Font`, `BarTexture`, `Color`.
- `/nytetest` preview window.
- Offline load test: `python tests/run.py`.
