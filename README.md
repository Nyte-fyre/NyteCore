# Nyte Core

Shared look and utilities for the Nyte UI addons on WoW: Forever (Interface 16001):
one style, one settings window, one unlock/drag system and one import/export format.

- `/nyte` lists commands
- `/nytetest` shows the style preview

Every Nyte addon embeds NyteCore (`Libs\NyteCore\embed.xml`), so you only need this standalone copy
if you want it on its own. When several copies are installed, the newest one runs (`/nyte copies`).
Addon authors: `NyteCoreReady(function(NyteCore) ... end)`; see `docs/embedding.md`.

License: MIT. Embedded libraries: LibStub (public domain), LibSerialize (MIT, see Libs/LibSerialize/LICENSE), LibDeflate (zlib, notice in its file).
