-- election_spec.lua: several copies of NyteCore in one session. run.py runs
-- this file once per scenario, each in a fresh Lua state (SCENARIO global).
local ROOT = (arg and arg[0] or ""):match("^(.*)/tests/[^/]*$") or "."
local M = dofile(ROOT .. "/tests/mock.lua")
local out = io.write
local failures, checks = 0, 0
local function check(cond, msg)
  checks = checks + 1
  if not cond then
    failures = failures + 1
    out("FAIL [" .. tostring(SCENARIO) .. "]: " .. msg .. "\n")
  end
end

-- one NyteCore window, one slash command, one mover system
local function onlyOne(NC)
  check(_G.NyteCore == NC, "global NyteCore is the winner")
  check(SlashCmdList.NYTECORE ~= nil and SLASH_NYTECORE1 == "/nyte", "/nyte registered")
  SlashCmdList.NYTECORE("")
  local windows = 0
  for _, f in ipairs(M.frames) do if f == _G.NyteCoreSettings then windows = windows + 1 end end
  check(windows == 1 and _G.NyteCoreSettings.shown, "exactly one settings window")
  local panels = 0
  NC:SetMoversUnlocked(true)
  for _, f in ipairs(M.frames) do if f == _G.NyteCoreMoverPanel then panels = panels + 1 end end
  check(panels == 1 and NC.moversUnlocked, "exactly one mover panel")
  NC:SetMoversUnlocked(false)
end

local function inits(nsList)
  local n = 0
  for _, ns in ipairs(nsList) do n = n + (ns.NyteCoreCopy.inited or 0) end
  return n
end
local function countInit(ns)
  local copy = ns.NyteCoreCopy
  local real = copy.init
  copy.init = function() copy.inited = (copy.inited or 0) + 1 return real() end
end

local S = {}

-- Two consumers with different builds; the newer wins in either load order.
local function twoConsumers(firstBuild, secondBuild, winnerIndex)
  local A, B = {}, {}
  M.loadCopy(ROOT, "AAA_NyteBags", firstBuild, A, true) countInit(A)
  M.consumer("AAA_NyteBags", A)
  local before = M.globals()
  local framesBefore = M.framesCreated
  M.loadCopy(ROOT, "ZZZ_NyteBars", secondBuild, B, true) countInit(B)
  M.consumer("ZZZ_NyteBars", B)
  local added = M.newGlobals(before)
  check(#added == 0, "second copy adds no globals before login (" .. table.concat(added, ",") .. ")")
  check(M.framesCreated == framesBefore, "second copy creates no frames before login")
  check(M.framesCreated == 1, "only the election frame exists before login (" .. M.framesCreated .. ")")
  check(_G.NyteCore == nil and A.NC == nil, "nothing elected before login")
  M.fire("PLAYER_LOGIN")
  local NC = _G.NyteCore
  local win = (winnerIndex == 1) and A or B
  check(NC and NC.BUILD == (winnerIndex == 1 and firstBuild or secondBuild), "highest build wins (got " .. tostring(NC and NC.BUILD) .. ")")
  check(_G.NyteCoreCandidates.winnerCopy == win.NyteCoreCopy, "winning copy is the right folder")
  check(inits({ A, B }) == 1, "exactly one copy ran init")
  check(A.NC == NC and B.NC == NC, "both consumers got the same NyteCore")
  check(NC.embedded and NC.path == "Interface\\AddOns\\" .. (winnerIndex == 1 and "AAA_NyteBags" or "ZZZ_NyteBars") .. "\\Libs\\NyteCore\\", "embedded path from the load stack (" .. tostring(NC.path) .. ")")
  check(NC.modules.AAA_NyteBags and NC.modules.ZZZ_NyteBars and NC.modules.profiles, "both tabs + Profiles in one window")
  check(NC.movers["AAA_NyteBags:main"] and NC.movers["ZZZ_NyteBars:main"], "both movers in one system")
  onlyOne(NC)
  -- state goes to each consumer's own db
  local ov = NC.movers["AAA_NyteBags:main"]
  NC:SetMoversUnlocked(true)
  ov.overlay.cx, ov.overlay.cy = 960 + 40, 540 - 20
  ov.overlay.scripts.OnDragStop(ov.overlay)
  NC:SetMoversUnlocked(false)
  check(A.db.profile.nyteMovers["AAA_NyteBags:main"].x == 40 and B.db.profile.nyteMovers == nil, "mover saved in its owner's db only")
  check(_G.AAA_NyteBagsDB.global.nyteCoreUI == NC.ui and _G.ZZZ_NyteBarsDB.global.nyteCoreUI == NC.ui, "UI state in both dbs")
  check(_G.NyteCoreDB == nil, "no NyteCore SavedVariables")
  check(NC:SetProfileAll("Raid") and A.db.profileName == "Raid" and B.db.profileName == "Raid", "switch profile switches both")
  check(NC.movers["AAA_NyteBags:main"].frame.points[1][1] == "CENTER" and NC.movers["AAA_NyteBags:main"].frame.points[1][4] == 0,
    "new profile: frame back at its default")
  NC:SetProfileAll("Default")
  check(NC.movers["AAA_NyteBags:main"].frame.points[1][4] == 40, "old profile: frame back at its saved spot")
  -- NyteCoreReady after the election gets the same table, at once
  local late
  NyteCoreReady(function(nc) late = nc end)
  check(late == NC, "NyteCoreReady after election runs now with the same table")
end

S.consumers_newer_second = function() twoConsumers(6, 9, 2) end
S.consumers_newer_first = function() twoConsumers(9, 6, 1) end
S.consumers_tie_first_wins = function() twoConsumers(7, 7, 1) end

S.single_consumer = function()
  local A = M.loadCopy(ROOT, "NyteBags", 6, {}, true)
  M.consumer("NyteBags", A)
  M.fire("PLAYER_LOGIN")
  local NC = _G.NyteCore
  check(NC and A.NC == NC and NC.embedded, "one embedded consumer works alone")
  check(A.db and A.db.ready and NC.modules.NyteBags, "its db and tab exist")
  onlyOne(NC)
end

S.standalone_only = function()
  local ns = M.loadCopy(ROOT, "NyteCore", 6, {}, false)
  M.fire("PLAYER_LOGIN")
  local NC = _G.NyteCore
  check(NC and not NC.embedded and NC.path == "Interface\\AddOns\\NyteCore\\", "standalone works alone")
  check(#NC.dbOrder == 0 and NC.modules.movers and not NC.modules.profiles, "no db of its own; Profiles tab waits for a consumer")
  onlyOne(NC)
end

local function standalonePlusEmbedded(standaloneBuild, embeddedBuild)
  local core = M.loadCopy(ROOT, "NyteCore", standaloneBuild, {}, false) countInit(core)
  local bags = M.loadCopy(ROOT, "NyteBags", embeddedBuild, {}, true) countInit(bags)
  M.consumer("NyteBags", bags)
  M.fire("PLAYER_LOGIN")
  local NC = _G.NyteCore
  local wantEmbedded = embeddedBuild > standaloneBuild
  check(NC.embedded == wantEmbedded, "highest build wins between standalone and embedded")
  check(inits({ core, bags }) == 1, "exactly one copy ran init")
  check(bags.NC == NC, "consumer gets the winner")
  onlyOne(NC)
end
S.standalone_older = function() standalonePlusEmbedded(6, 7) end
S.standalone_newer = function() standalonePlusEmbedded(8, 7) end

-- A load-on-demand copy after login stays inert, even if newer.
S.late_copy_inert = function()
  local A = M.loadCopy(ROOT, "NyteBags", 6, {}, true)
  M.fire("PLAYER_LOGIN")
  local NC = _G.NyteCore
  local framesAfter = M.framesCreated
  local L = M.loadCopy(ROOT, "NyteLate", 99, {}, true) countInit(L)
  local got
  NyteCoreReady(function(nc) got = nc end)
  check(_G.NyteCore == NC and NC.BUILD == 6 and (L.NyteCoreCopy.inited or 0) == 0, "late copy doesn't take over")
  check(M.framesCreated == framesAfter, "late copy creates no frames")
  check(got == NC, "late NyteCoreReady gets the winner")
end

-- A copy that loads after login with no winner yet (nothing else loaded) elects itself.
S.late_copy_elects = function()
  M.loggedIn = true
  local L = M.loadCopy(ROOT, "NyteLate", 6, {}, true)
  check(_G.NyteCore and _G.NyteCore.BUILD == 6, "first copy after login elects at once")
end

-- If the newest copy fails to start, the next one does.
S.broken_newest_falls_back = function()
  local good = M.loadCopy(ROOT, "NyteBags", 6, {}, true)
  local bad = M.loadCopy(ROOT, "NyteBars", 9, {}, true)
  table.insert(bad.NyteCoreCopy.files, 1, function() error("broken build") end)
  M.fire("PLAYER_LOGIN")
  check(_G.NyteCore and _G.NyteCore.BUILD == 6, "falls back to the next build")
  check(#M.errors >= 1 and M.errors[1]:find("broken build"), "failure reported")
end

-- Ready callbacks queued before the election all get the same table.
S.ready_before_and_after = function()
  local A = M.loadCopy(ROOT, "NyteBags", 6, {}, true)
  local early1, early2, late
  NyteCoreReady(function(nc) early1 = nc end)
  NyteCoreReady(function(nc) early2 = nc end)
  NyteCoreReady(function() error("consumer bug") end)
  check(early1 == nil, "queued until the election")
  M.fire("PLAYER_LOGIN")
  NyteCoreReady(function(nc) late = nc end)
  check(early1 and early1 == early2 and early2 == late and late == _G.NyteCore, "before and after get the same table")
  check(#M.errors == 1 and M.errors[1]:find("consumer bug"), "a failing callback is reported, others still run")
end

-- Forever: GetRealmName() is "", so the key uses the GUID's server number,
-- and an old "Name - " entry is adopted without being removed.
S.realm_key_forever = function()
  _G.GetRealmName = function() return "" end
  _G.UnitGUID = function() return "Player-6924-0002B137" end
  _G.NyteBagsDB = { schema = 1, chars = { ["Nyte - "] = "Raid" },
    profiles = { Default = { _schema = 1 }, Raid = { _schema = 1, size = 5 } } }
  local A = M.loadCopy(ROOT, "NyteBags", 6, {}, true)
  M.consumer("NyteBags", A)
  M.fire("PLAYER_LOGIN")
  check(_G.NyteCore.CharKey() == "Nyte - server 6924", "key uses the GUID server (" .. _G.NyteCore.CharKey() .. ")")
  check(A.db.profileName == "Raid" and A.db.profile.size == 5, "old blank-realm entry adopted")
  check(_G.NyteBagsDB.chars["Nyte - server 6924"] == "Raid", "new key saved")
  check(_G.NyteBagsDB.chars["Nyte - "] == "Raid", "old entry left in place")
end

S.realm_key_id = function()
  _G.GetRealmName = function() return "" end
  _G.GetRealmID = function() return 91 end
  local A = M.loadCopy(ROOT, "NyteBags", 6, {}, true)
  M.consumer("NyteBags", A)
  M.fire("PLAYER_LOGIN")
  check(_G.NyteCore.CharKey() == "Nyte - realm 91", "key uses GetRealmID (" .. _G.NyteCore.CharKey() .. ")")
end

-- A saved theme is on before the consumer's own code draws anything.
S.saved_theme = function()
  _G.NyteBagsDB = { schema = 1, chars = {}, profiles = { Default = { _schema = 1 } },
    global = { nyteCoreUI = { theme = "redblack", settings = { w = 700, h = 500 } } } }
  local A = M.loadCopy(ROOT, "NyteBags", 10, {}, true)
  local seen
  NyteCoreReady(function(NC)
    NC:NewDB("NyteBags", {})
    seen = { NC:GetTheme(), NC.style.colors.accent[1], NC:Hex("accent") }
  end)
  M.fire("PLAYER_LOGIN")
  local NC = _G.NyteCore
  check(seen and seen[1] == "redblack" and seen[2] == 0.92 and seen[3] == NC.style.hex.accent, "theme on right after NewDB")
  check(NC.ui.settings.w == 700 and _G.NyteBagsDB.global.nyteCoreUI.theme == "redblack", "rest of the UI state kept")
end

local fn = S[SCENARIO]
if not fn then
  out("unknown scenario " .. tostring(SCENARIO) .. "\n")
  return 1
end
fn()
out(string.format("election_spec[%s]: %d checks, %d failed\n", SCENARIO, checks, failures))
return failures
