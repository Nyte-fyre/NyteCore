# Changelog

## 0.10.0 (not released yet)
Color themes (build 10). The default look is unchanged.
- New **Themes** tab in the Nyte UI window: Purple (default), Orange, Red & Black, Blue, Teal, Green, Pink, Gold, Ice and Gray. One choice for every Nyte addon and all characters; it shows after a reload (there is a button for it on the tab).
- Text, gold and unit frame colors stay the same in every theme. The OK, warning and error colors only move in themes where they would look like the theme's own color.
- New calls: `NyteCore:GetThemes()`, `GetTheme()` (active id, chosen id) and `SetTheme(id)`.
- For addons: the theme is applied inside your first `NewDB` call, before you draw anything. Read `NyteCore.style.colors` or `NyteCore:Hex(name)` after that, and don't copy the purple values into your own code.

## 0.9.0 (2026-12-11)
Resizable windows (build 9). Everything is additive.
- The Nyte UI settings window has a resize grip in its bottom-right corner. Right-click the grip for the default size (600 x 480). The size is remembered along with the window's position and never goes past the screen. 600 is also the minimum width, because addon pages are laid out for it; pages scroll when the window is shorter.
- The copy/paste window (export, import, logs) has the same grip. It opens at its normal size each time.
- New `NyteCore:AddResizeGrip(frame, { minW, minH, maxW, maxH, defaultW, defaultH, onResize, onDone })` for any addon's own window, plus `frame:NyteSetSize(w, h)` to restore a saved size within the limits.
- Fixed: when the tabs needed a second row, that row overlapped the top of the page. Pages now start under the last row.

## 0.8.0 (2026-12-01)
What the Frames, Bags and Toolkit sessions asked for in the suite alignment check. Everything is additive (build 8); old saved positions and calls keep working.

**Movers.** `RegisterMover(frame, id, defaultPoint, label, owner, opts)` takes a new `opts` table:
- `anchor = "TOPLEFT"` (or any point): that corner is saved and stays put when the frame changes size. Positions saved by the center (older builds) are converted once, using the frame's current size.
- `scale = true`: saves the frame's scale per mover. Use the mouse wheel on the overlay, the Scale box, or `SetMoverScale`/`GetMoverScale`; `minScale`/`maxScale` default to 0.5 / 2.
- `sets = true` plus `NyteCore:SetMoverSet(owner, name)`: layouts per set (e.g. per spec), saved as `id@set`. A set with nothing saved yet uses the normal spot.
- `onMove(id, x, y, point, dragging)`: fires after every save, and live while dragging.
- `labelFn(id)`: a live overlay label.
- `noSnapTo`: `true`, or a set of mover ids.
- `resize = { minW, minH, maxW, maxH, onResize }`: a size grip on the overlay plus W/H boxes in the unlock panel; the anchor corner stays put.
- `get`/`set`: your own storage instead of `profile.nyteMovers`.
- New public calls: `NyteCore:SetMoverPosition(id, x, y[, point])`, `SaveMoverFromFrame(id)`, `GetMoverPosition(id)` and `SetMoverSize(id, w, h)`. Addons no longer need to write `profile.nyteMovers` themselves.
- The Movers tab shows each mover's anchor, scale and set.

**Settings (NewDB opts).**
- `validate(profile)` runs on every import.
- `legacyImport(str)` reads older string formats.
- `keepOnReset` and `exportOmit` take lists of keys or `a.b` paths.
- `repairTypes = true` replaces a saved value whose type no longer matches its default.

**Profiles.**
- `db:ExportProfile(name, { omit = {...} })`.
- `db:ImportProfile(str, name, { into = "current" })` fires the new `"import"` callback event.
- `db:PreviewImport(str)` and `NyteCore:DiffTables(a, b)` let you see what an import would change.
- The Profiles tab's import window has a **Check** button that shows the differences before you import.

**Other.**
- `NyteCore:ShowTextWindow` takes `width`/`height`, `readOnly`, and a `buttons` list (up to 3). Each `onClick(text, window)` returns `ok, msg, keepOpen`, and the window has `SetText`, `GetText`, `SetStatus` and `SetNote`. The old `button`/`onAccept` form still works.
- `NyteCore:Hex(name)` gives a hex code for every color token, and `NyteCore:Color` now works with every token.
- `NyteCore:Export` refuses inf, NaN, functions and userdata (LibSerialize turned 1/0 into 0), and names the path.
- From Nyte Frames' first tests on build 8:
  - imports run `validate` before `repairTypes`, so a wrong-typed value is refused instead of quietly reset;
  - a string from a newer schema is refused;
  - new `NyteCore:SetMoverOverlayAnchor(id, point, relId, relPoint, x, y)` pins an overlay to another one while unlocked (for dependent groups during a drag).
- From the Paladin Toolkit's review:
  - Default lists (`{ "a", "b" }`) are one value: once a profile has the list, entries the player removed aren't filled back in. Tables with named keys still fill as before.
  - A saved mover scale is clamped to `minScale`..`maxScale` (and NaN ignored) whenever it's applied.
  - New `NyteCore:AddMoverHandle(id, widget)`: clickable icons drawn above a mover's overlay pass drags, clicks, right-click reset and the mouse wheel to the mover while unlocked. `AddMoverHandle(id, widget, { rightClick = false })` leaves right-click to the widget.
  - `RegisterMover` opts `setDefaults = { [set] = { point, scale } }`: a different default spot and scale per set; reset goes back to it.
- Tests: 281 load checks.

## 0.7.0 (2026-12-01)
Style gaps found while retrofitting the Paladin Toolkit. Everything is additive; build 7.
- `colors.warning` (orange) and `hex.warning`: "there, but not as it should be". It sits between `ok` and `danger`, so gold stays a flavour color.
- `NyteCore:CreateIcon(parent, size, texturePath)`: a small holder frame with a styled icon inside (`holder.icon`), so a title icon no longer stretches over its whole parent. `StyleIcon(texture, { frame = f })` insets the icon into another frame instead of its parent.
- `NyteCore:AddBorder(frame, color, { size, offset, key })`: an extra pixel border on its own child frame, for a second edge such as a red "missing" outline. Calling it again with the same `key` reuses that border and recolors it.
- `NyteCore:ShowGlow(frame, { color, size, pulse })` / `NyteCore:HideGlow(frame)`: a pulsing edge glow built from plain textures (no Blizzard glow code), for "ready" or "max stacks".
- Tests for the new helpers.

## 0.6.0 (2026-11-30)
M6-EMBED: NyteCore can be embedded in any Nyte addon, and still runs standalone.
- `embed.xml` lists the files in load order. A consumer's `.toc` adds `Libs\NyteCore\embed.xml`; the standalone `NyteCore.toc` lists the same file.
- Version election (`Version.lua`, `Boot.lua`): `NYTECORE_API` = 1, `NYTECORE_BUILD` = 6. Every copy only registers in `_G.NyteCoreCandidates` at load. At PLAYER_LOGIN the highest build (first loaded wins a tie) builds `NyteCore`, `/nyte`, the window and all frames; other copies stay inert. If the newest copy fails to start, the next one runs. A copy loaded after login stays inert once there is a winner.
- `_G.NyteCoreReady(fn)`: runs `fn(NyteCore)` after the election (at once if it's over); this is the only way for consumers to get NyteCore.
- **No SavedVariables of its own** (`NyteCoreDB` is gone). Mover positions are saved in the registering addon's db (`profile.nyteMovers`). Snap/grid options and the settings window's spot and last tab are saved in every consumer db (`global.nyteCoreUI`). The `/nyte demo` values are session-only.
- Contract additions: `RegisterMover(frame, id, defaultPoint, label, owner)` and `RegisterModule(id, opts, owner)` take the owning db (or addon name); `SetProfileAll`, `ListAllProfiles`, `GetSuiteProfile`, `ForEachDB`; `NyteCore.API`, `.BUILD`, `.embedded`, `.path`.
- Profiles tab: one profile for the whole suite. Switch, create, rename, copy, reset and delete act on every Nyte addon's db; a warning shows when addons are on different profiles. Export/import stay per addon.
- No hard-coded media paths (only WHITE8X8 and the client font). `NyteCore.path` comes from the load stack.
- `/nyte copies` lists every loaded copy and which one runs.
- `.pkgmeta` (its ignore list also trims NyteCore when it's pulled in as an external), `docs/embedding.md`, and `tools/make-test-addons.ps1` (two throwaway consumers embedding builds N and N+1).
- Tests: the election scenarios run in fresh Lua states (`tests/election_spec.lua`, `tests/mock.lua`).
- In-game fixes (2026-11-30):
  - The character key no longer has a blank realm on Forever (`GetRealmName()` is empty there). It uses the realm name, else `GetRealmID()`, else the server number from the player GUID, e.g. `"Nyte Lyte - server 6924"`. An existing `"Name - "` entry is adopted once and left in place.
  - The Profiles tab's result line now sits under "Active profile" and is also printed to chat, so it's visible without scrolling.

## 0.5.0 (2026-11-30)
Milestone 5: export / import.
- `Export(tbl [, kind]) -> string` and `Import(str [, expectedKind]) -> tbl, kind | nil, message`. Format `NYTE1:<adler32>:<LibDeflate print-encoded, deflated LibSerialize payload>`; no pipes or spaces, so it survives chat and edit boxes. Pasted line breaks and spaces are ignored.
- Import never throws: empty, foreign (Nyte Frames, Paladin Toolkit), newer-format, cut off, checksum-mismatched, undecodable, over-long and wrong-addon strings each return a plain message. Tested with 300 randomly damaged strings.
- `db:ExportProfile([name])` and `db:ImportProfile(str, name)` (new profile; migrated and filled from defaults; refuses another addon's string or an existing name).
- Profiles tab: Share section with Export current (copy window, text selected) and Import as new profile (paste window; stays open with the message on failure). `ShowTextWindow{...}` for addons.
- Embeds LibStub, LibSerialize (MIT) and LibDeflate (zlib), the same libraries Nyte Frames uses.

## 0.4.0 (2026-11-30)
Milestone 4: one mover system for every Nyte frame.
- `RegisterMover(frame, id, defaultPoint, label)`, `SetMoversUnlocked(bool)`, `ResetMover(id)`; extras `ToggleMovers`, `ResetAllMovers`, `ApplyMover(id)`, `SetMoverEnabled(id, bool)`, `RegisterMoverCallback(fn)`. `defaultPoint` is a SetPoint list, or `{ point, x, y }`.
- Unlocking shows a labeled overlay on every registered frame plus a control panel: drag, arrow keys nudge (Shift = 10), right-click resets, x/y boxes, grid on/off and size, snap to grid, snap to other frames' edges and centers (6 px), reset one / reset all (second click confirms).
- Positions are saved per profile as center offsets (in NyteCoreDB), follow profile switches, and are converted to each frame's own scale. Frames are moved out of combat only; unlocking is refused in combat and combat start locks again.
- Movers tab in `/nyte`: unlock button, snapping options, every frame with its position and a Reset button. `/nyte unlock`, `/nyte lock`, `/nyte reset <id>`.
- The `/nytetest` frame is now a mover (its own drag removed).

## 0.3.0 (2026-11-29)
Milestone 3: saved settings and profiles.
- `NewDB(addonName, defaults [, opts])` on `<Addon>DB` (+ optional `<Addon>CharDB` backup), same layout as Nyte Frames: `{ schema, profiles, chars, global }`. Binds on the addon's ADDON_LOADED (or at once if it already loaded); `db.ready`, `db:OnReady(fn)`.
- `db:GetProfile()` (table, name), `GetProfileName`, `SetProfile` (creates from defaults), `ListProfiles`, `ResetProfile`, plus `NewProfile`, `CopyProfile`, `RenameProfile`, `DeleteProfile`, `RegisterCallback`, `Backup`. Copy and reset keep the same table.
- Defaults merge only fills missing keys; saved values and unknown keys are never removed. Schema migrations (`opts.schema`, `opts.migrations`); unstamped profiles count as the file's old schema.
- Forever bug guard: if the account file comes back empty, the active profile is restored from the character backup (written on logout) and the restore is announced.
- Built-in Profiles tab: pick the addon, switch, create (defaults or copy), rename, copy into current, reset, delete (second click confirms), and "Use in every Nyte addon".
- NyteCore now saves its own settings (`NyteCoreDB`, `NyteCoreCharDB`); the `/nyte demo` values live there, per profile.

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
