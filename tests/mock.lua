-- mock.lua: a minimal WoW client for the election tests. dofile() it in a
-- fresh Lua state; it returns a helper table.
local M = { printed = {}, framesCreated = 0, inCombat = false, loggedIn = false }

_G.print = function(s) M.printed[#M.printed + 1] = tostring(s) end
_G.InCombatLockdown = function() return M.inCombat end
_G.IsLoggedIn = function() return M.loggedIn end
_G.STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"
_G.UISpecialFrames = {}
_G.tinsert = table.insert
_G.SlashCmdList = {}
_G.RAID_CLASS_COLORS = { PALADIN = { r = 0.96, g = 0.55, b = 0.73 } }
_G.UnitClass = function(u) if u == "player" then return "Paladin", "PALADIN" end end
_G.PixelUtil = { GetNearestPixelSize = function(size, scale) return size / scale end }
_G.GetUnitName = function() return "Nyte" end
_G.GetRealmName = function() return "Forever" end
_G.time = function() return 1000 end
_G.C_Timer = { After = function() end }
_G.C_AddOns = { IsAddOnLoaded = function() return true, true end }
M.errors = {}
_G.geterrorhandler = function() return function(e) M.errors[#M.errors + 1] = tostring(e) end end

local function region(kind)
  local o = { kind = kind, points = {}, shown = true, scripts = {}, hooks = {} }
  local mt = {}
  mt.__index = function(_, k)
    if type(k) ~= "string" or not k:match("^%u") then return nil end
    return function(self, ...)
      local a = { ... }
      if k == "SetPoint" then self.points[#self.points + 1] = a
      elseif k == "ClearAllPoints" then self.points = {}
      elseif k == "SetVertexColor" or k == "SetTextColor" then self.color = a
      elseif k == "SetHeight" then self.h = a[1]
      elseif k == "SetWidth" then self.w = a[1]
      elseif k == "SetSize" then self.w, self.h = a[1], a[2]
      elseif k == "Show" then self.shown = true
      elseif k == "Hide" then self.shown = false
      elseif k == "SetShown" then self.shown = a[1] and true or false
      elseif k == "IsShown" then return self.shown
      elseif k == "SetText" then self.text = a[1]
      elseif k == "GetText" then return self.text
      elseif k == "SetScript" then self.scripts[a[1]] = a[2]
      elseif k == "HookScript" then
        self.hooks[a[1]] = self.hooks[a[1]] or {}
        table.insert(self.hooks[a[1]], a[2])
      elseif k == "CreateTexture" or k == "CreateFontString" then
        local t = region(k == "CreateTexture" and "Texture" or "FontString") t.parent = self
        self.regions = self.regions or {} table.insert(self.regions, t) return t
      elseif k == "GetParent" then return self.parent
      elseif k == "GetEffectiveScale" then return 1
      elseif k == "IsProtected" then return self.protected
      elseif k == "GetCenter" then return self.cx, self.cy
      elseif k == "GetWidth" then return self.w
      elseif k == "GetHeight" then return self.h
      elseif k == "SetValue" then self.value = a[1]
      elseif k == "GetValue" then return self.value
      elseif k == "SetThumbTexture" then self.thumb = region("Texture")
      elseif k == "GetThumbTexture" then return self.thumb
      elseif k == "GetChildren" then return unpack(self.children or {})
      elseif k == "GetRegions" then return unpack(self.regions or {})
      elseif k == "IsEnabled" then return not self.disabled
      elseif k == "Disable" then self.disabled = true
      elseif k == "RegisterEvent" then self.events = self.events or {} self.events[a[1]] = true
      elseif k == "UnregisterEvent" then if self.events then self.events[a[1]] = nil end
      end
    end
  end
  return setmetatable(o, mt)
end

M.frames = {}
_G.CreateFrame = function(kind, name, parent)
  M.framesCreated = M.framesCreated + 1
  local f = region(kind)
  f.parent = parent
  if parent then parent.children = parent.children or {} table.insert(parent.children, f) end
  if name then _G[name] = f end
  M.frames[#M.frames + 1] = f
  return f
end
_G.UIParent = CreateFrame("Frame")
UIParent.cx, UIParent.cy, UIParent.w, UIParent.h = 960, 540, 1920, 1080
M.framesCreated = 0

-- every frame listening for an event gets it
function M.fire(event, ...)
  if event == "PLAYER_LOGIN" then M.loggedIn = true end
  for _, f in ipairs(M.frames) do
    if f.events and f.events[event] and f.scripts.OnEvent then f.scripts.OnEvent(f, event, ...) end
  end
end

-- Loads one copy of NyteCore from root's embed.xml as addon `addon`
-- with the given build number. ns is that addon's private table.
function M.loadCopy(root, addon, build, ns, embedded)
  ns = ns or {}
  local xml = io.open(root .. "/embed.xml"):read("*a")
  for file in xml:gmatch('<Script file="([^"]+)"') do
    local path = root .. "/" .. file:gsub("\\", "/")
    local src = io.open(path):read("*a")
    if file == "Version.lua" then
      src = src:gsub("local NYTECORE_BUILD = %d+", "local NYTECORE_BUILD = " .. build)
      local where = embedded and ("Interface/AddOns/" .. addon .. "/Libs/NyteCore") or ("Interface/AddOns/" .. addon)
      _G.debugstack = function() return where .. "/Version.lua:40: in main chunk" end
    end
    assert(loadstring(src, "@" .. path))(addon, ns)
    _G.debugstack = nil
  end
  return ns
end

-- A consumer addon's own code: waits for NyteCore, then makes a db, a
-- settings tab and one mover.
function M.consumer(addon, ns)
  NyteCoreReady(function(NC)
    ns.NC = NC
    ns.db = NC:NewDB(addon, { size = 1 })
    NC:RegisterModule(addon, { title = addon, build = function() end }, ns.db)
    ns.frame = CreateFrame("Frame", nil, UIParent)
    ns.frame:SetSize(50, 50)
    NC:RegisterMover(ns.frame, addon .. ":main", { "CENTER", 0, 0 }, addon, ns.db)
  end)
end

function M.globals()
  local t = {}
  for k in pairs(_G) do t[k] = true end
  return t
end

function M.newGlobals(before)
  local out = {}
  for k in pairs(_G) do if not before[k] then out[#out + 1] = tostring(k) end end
  table.sort(out)
  return out
end

return M
