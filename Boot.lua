-- Boot.lua: last file of every NyteCore copy. Marks this copy complete. A
-- copy that loads after PLAYER_LOGIN (load-on-demand) triggers the
-- election itself if none ran yet; once a winner exists it stays inert.
local copy = select(2, ...).NyteCoreCopy
copy.loaded = true

local C = _G.NyteCoreCandidates
if C and not C.winner and IsLoggedIn and IsLoggedIn() then
  C.elect()
end
