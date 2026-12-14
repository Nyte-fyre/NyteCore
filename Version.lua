-- Version.lua: version election between copies of NyteCore.
--
-- NyteCore ships standalone (Interface\AddOns\NyteCore) AND embedded inside
-- Nyte addons (Interface\AddOns\<Addon>\Libs\NyteCore). Several copies of
-- different ages can load in one session. Each copy's files only queue
-- their code into this copy's private table (stored under NyteCoreCopy in
-- the loading addon's namespace) and register one candidate:
--
--   _G.NyteCoreCandidates[i] = { build, api, release, addon, path, init, loaded }
--
-- At PLAYER_LOGIN exactly one copy, the highest BUILD (first loaded wins a
-- tie), runs init: that creates the NyteCore table, the global NyteCore,
-- /nyte, the settings window and every frame. The other copies stay inert.
-- Folder names and load order never decide anything.
--
-- Consumers get the winner through _G.NyteCoreReady(fn): fn(NyteCore) runs
-- once the election is over (right away if it already is).
--
-- Election protocol 1. Keep the shared parts below (the candidates table,
-- NyteCoreReady and the election function) backward compatible: whichever
-- copy loads first runs the election for everyone.
local NYTECORE_API = 1        -- contract version; consumers require a minimum
local NYTECORE_BUILD = 10     -- +1 for every release (0.10.0 = 10)
local NYTECORE_RELEASE = "0.10.0"
local PROTOCOL = 1

local addonName, ns = ...
ns = ns or {}

-- Where this copy's files live, for any bundled media (NyteCore currently
-- ships none: it uses WHITE8X8 and the client font). Taken from the load
-- stack when the client gives one, else from the folder convention.
local function findPath()
  if debugstack then
    local ok, stack = pcall(debugstack, 1, 1, 0)
    local dir = ok and type(stack) == "string" and stack:match("(Interface[/\\][Aa]dd[Oo]ns[/\\].-)[/\\]Version%.lua")
    if dir then return (dir:gsub("/", "\\")) .. "\\" end
  end
  if addonName == "NyteCore" then return "Interface\\AddOns\\NyteCore\\" end
  return "Interface\\AddOns\\" .. tostring(addonName) .. "\\Libs\\NyteCore\\"
end

local copy = {
  build = NYTECORE_BUILD, api = NYTECORE_API, release = NYTECORE_RELEASE,
  addon = addonName, path = findPath(), files = {}, loaded = false,
}
ns.NyteCoreCopy = copy

-- Builds this copy. Only ever called for the election winner.
function copy.init()
  local NC = {
    version = NYTECORE_API, API = NYTECORE_API, BUILD = NYTECORE_BUILD,
    release = NYTECORE_RELEASE, ADDON = addonName, path = copy.path,
    embedded = addonName ~= "NyteCore",
  }
  for _, build in ipairs(copy.files) do build(NC) end
  return NC
end

---------------------------------------------------------------------------
-- Shared election state (created by the first copy that loads)
---------------------------------------------------------------------------
local C = _G.NyteCoreCandidates
if type(C) ~= "table" then
  C = { protocol = PROTOCOL, queue = {} }
  _G.NyteCoreCandidates = C
end
C.queue = C.queue or {}
C[#C + 1] = copy

local function report(err)
  local handler = geterrorhandler and geterrorhandler()
  if handler then handler(err) else print("NyteCore: " .. tostring(err)) end
end

local function flush()
  local q = C.queue
  C.queue = {}
  for _, fn in ipairs(q) do
    local ok, err = pcall(fn, C.winner)
    if not ok then report(err) end
  end
end

-- Runs the election once. Highest build of the fully loaded copies wins;
-- a tie keeps the earlier one. If a winner's init fails, the next one tries.
if type(C.elect) ~= "function" then
  function C.elect()
    if C.winner then return C.winner end
    local order = {}
    for i, c in ipairs(C) do
      if c.loaded then order[#order + 1] = { c = c, i = i } end
    end
    table.sort(order, function(a, b)
      if a.c.build ~= b.c.build then return a.c.build > b.c.build end
      return a.i < b.i
    end)
    for _, o in ipairs(order) do
      local ok, NC = pcall(o.c.init)
      if ok and type(NC) == "table" then
        C.winner, C.winnerCopy = NC, o.c
        _G.NyteCore = NC
        flush()
        return NC
      end
      report("NyteCore build " .. tostring(o.c.build) .. " from " .. tostring(o.c.addon)
        .. " failed to start: " .. tostring(NC))
    end
  end
end

if type(_G.NyteCoreReady) ~= "function" then
  -- NyteCoreReady(fn): fn(NyteCore) after the election (now if it's over).
  function _G.NyteCoreReady(fn)
    if type(fn) ~= "function" then return end
    if C.winner then
      local ok, err = pcall(fn, C.winner)
      if not ok then report(err) end
    else
      C.queue[#C.queue + 1] = fn
    end
  end
end

-- One hidden frame for the whole session listens for PLAYER_LOGIN.
if not C.driver and CreateFrame then
  local f = CreateFrame("Frame")
  f:RegisterEvent("PLAYER_LOGIN")
  f:SetScript("OnEvent", function(self)
    self:UnregisterEvent("PLAYER_LOGIN")
    C.elect()
  end)
  C.driver = f
end
