-- load_spec.lua: loads NyteCore against a minimal WoW mock and checks the
-- milestone-1 API. Run with: python tests/run.py
local ROOT = (arg and arg[0] or ""):match("^(.*)/tests/[^/]*$") or "."
local failures, checks = 0, 0
local out = print
local function check(cond, msg)
  checks = checks + 1
  if not cond then
    failures = failures + 1
    out("FAIL: " .. msg)
  end
end

---------------------------------------------------------------------------
-- WoW mock
---------------------------------------------------------------------------
local inCombat = false
local printed = {}
_G.print = function(s) printed[#printed + 1] = tostring(s) end
_G.InCombatLockdown = function() return inCombat end
_G.STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"
_G.UISpecialFrames = {}
_G.tinsert = table.insert
_G.SlashCmdList = {}
_G.RAID_CLASS_COLORS = { PALADIN = { r = 0.96, g = 0.55, b = 0.73 } }
_G.UnitClass = function(u) if u == "player" then return "Paladin", "PALADIN" end end
_G.PixelUtil = { GetNearestPixelSize = function(size, scale) return size / scale end }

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
      elseif k == "SetTexCoord" then self.coord = a
      elseif k == "SetHeight" then self.h = a[1]
      elseif k == "SetWidth" then self.w = a[1]
      elseif k == "SetSize" then self.w, self.h = a[1], a[2]
      elseif k == "Show" then self.shown = true
      elseif k == "Hide" then self.shown = false
      elseif k == "SetShown" then self.shown = a[1] and true or false
      elseif k == "IsShown" then return self.shown
      elseif k == "SetText" then self.text = a[1]
      elseif k == "SetScript" then self.scripts[a[1]] = a[2]
      elseif k == "HookScript" then
        self.hooks[a[1]] = self.hooks[a[1]] or {}
        table.insert(self.hooks[a[1]], a[2])
      elseif k == "CreateTexture" then
        local t = region("Texture") t.parent = self return t
      elseif k == "CreateFontString" then
        local t = region("FontString") t.parent = self return t
      elseif k == "GetParent" then return self.parent
      elseif k == "GetEffectiveScale" then return self.scale or 1
      elseif k == "IsProtected" then return self.protected
      elseif k == "IsEnabled" then return not self.disabled
      elseif k == "Disable" then self.disabled = true
      elseif k == "Enable" then self.disabled = false
      elseif k == "RegisterEvent" then
        if a[1] == "BOGUS_EVENT" then error("unknown event") end
        self.events = self.events or {} self.events[a[1]] = true
      end
    end
  end
  return setmetatable(o, mt)
end
_G.CreateFrame = function(kind, name, parent)
  local f = region(kind)
  f.parent = parent
  if name then _G[name] = f end
  return f
end
_G.UIParent = CreateFrame("Frame")

local function fire(f, script, ...)
  if f.scripts[script] then f.scripts[script](f, ...) end
  for _, h in ipairs(f.hooks[script] or {}) do h(f, ...) end
end

---------------------------------------------------------------------------
-- Load the addon in .toc order with a shared private table
---------------------------------------------------------------------------
local ns = {}
for line in io.lines(ROOT .. "/NyteCore.toc") do
  local file = line:match("^([%w_\\/]+%.lua)%s*$")
  if file then
    local chunk = assert(loadfile(ROOT .. "/" .. file:gsub("\\", "/")))
    chunk("NyteCore", ns)
  end
end
local NC = _G.NyteCore
local ev = NC.eventFrame

check(NC == ns, "NyteCore global is the private table")
check(NC.version == 1, "version is 1")

-- style tokens from the contract
local s = NC.style
for _, k in ipairs({ "bg", "bgAlt", "border", "text", "textDim", "accent", "hover", "down", "danger" }) do
  check(type(s.colors[k]) == "table" and #s.colors[k] >= 3, "color token " .. k)
end
for _, k in ipairs({ "font", "fontSize", "fontOutline", "barTexture", "borderSize", "pad" }) do
  check(s[k] ~= nil, "style token " .. k)
end

-- StyleFrame: bg + 4 edges, idempotent, recolor
local f = CreateFrame("Frame")
check(NC:StyleFrame(f) == f, "StyleFrame returns the frame")
check(f.nyteStyle and f.nyteStyle.bg and #f.nyteStyle.edges == 4, "bg and four edges")
local edge1 = f.nyteStyle.edges[1]
NC:StyleFrame(f, { bg = "bgAlt", border = "accent" })
check(f.nyteStyle.edges[1] == edge1, "restyle reuses textures")
check(edge1.color[1] == s.colors.accent[1], "border recolored")
check(f.nyteStyle.bg.color[1] == s.colors.bgAlt[1], "bg recolored")
NC:SetBorderColor(f, 1, 0, 0)
check(edge1.color[1] == 1 and edge1.color[2] == 0, "SetBorderColor numbers")
NC:StyleFrame(f, { border = false })
check(edge1.shown == false, "border = false hides edges")

-- pixel snapping re-measures on scale change
local g = CreateFrame("Frame")
g.scale = 0.5
NC:StyleFrame(g)
check(g.nyteStyle.edges[1].h == 2, "edge thickness snaps to a real pixel (got " .. tostring(g.nyteStyle.edges[1].h) .. ")")
g.scale = 1
ev.scripts.OnEvent(ev, "UI_SCALE_CHANGED")
check(g.nyteStyle.edges[1].h == 1, "UI_SCALE_CHANGED re-measures")

-- protected frame in combat is deferred
local p = CreateFrame("Button")
p.protected = true
inCombat = true
NC:StyleFrame(p)
check(p.nyteStyle == nil, "protected frame not styled in combat")
inCombat = false
ev.scripts.OnEvent(ev, "PLAYER_REGEN_ENABLED")
check(p.nyteStyle ~= nil, "styled after combat")

-- AfterCombat: runs now, queues, keyed last-write-wins, errors caught
local ran = 0
check(NC:AfterCombat(function() ran = ran + 1 end) == true and ran == 1, "AfterCombat runs now out of combat")
inCombat = true
local which
NC:AfterCombat(function() which = "a" end, "k")
NC:AfterCombat(function() which = "b" end, "k")
NC:AfterCombat(function() ran = ran + 1 end)
NC:AfterCombat(function() error("boom") end)
check(ran == 1 and which == nil, "queued during combat")
inCombat = false
ev.scripts.OnEvent(ev, "PLAYER_REGEN_ENABLED")
check(which == "b" and ran == 2, "flushed after combat, last write wins")
check(#NC.errors >= 1 and NC.errors[#NC.errors]:find("boom"), "error caught, not thrown")

-- event bus
check(NC:On("BOGUS_EVENT", function() end) == false, "unknown event returns false")

-- buttons
local b = CreateFrame("Button")
NC:ApplyButtonStates(b)
local bg = b.nyteStyle.bg
check(bg.color[1] == s.colors.button[1], "button normal color")
fire(b, "OnEnter")
check(bg.color[1] == s.colors.hover[1], "button hover color")
fire(b, "OnMouseDown")
check(bg.color[1] == s.colors.down[1], "button pressed color")
fire(b, "OnMouseUp") fire(b, "OnLeave")
check(bg.color[1] == s.colors.button[1], "button back to normal")

-- icon
local holder = CreateFrame("Frame")
local icon = holder:CreateTexture()
NC:StyleIcon(icon)
check(icon.coord[1] == s.iconTrim and icon.coord[2] == 1 - s.iconTrim, "icon trimmed")
check(#icon.points == 2 and icon.points[1][4] == 1, "icon inset 1px")
check(holder.nyteIconBg ~= nil, "icon parent has border fill")

-- colors
local r = NC:ClassColor("player")
check(r == 0.96, "ClassColor(unit)")
r = NC:ClassColor("MAGE")
check(math.abs(r - 0.25) < 1e-9, "ClassColor fallback table")
r = NC:ClassColor("nobody")
check(r == s.colors.textDim[1], "ClassColor unknown -> dim")
local qr, qg = NC:QualityColor(2)
check(qr == 0.12 and qg == 1, "QualityColor fallback")
check(select("#", NC:QualityColor("junk")) == 3, "QualityColor bad input")

-- slash
SlashCmdList.NYTECORE("")
check(printed[#printed] and printed[#printed]:find("/nyte"), "/nyte prints help")
SlashCmdList.NYTECORETEST()
check(_G.NyteCoreTestFrame and _G.NyteCoreTestFrame.shown, "/nytetest shows the frame")
SlashCmdList.NYTECORETEST()
check(not _G.NyteCoreTestFrame.shown, "/nytetest toggles off")

out(string.format("load_spec: %d checks, %d failed", checks, failures))
return failures
