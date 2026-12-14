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
        local t = region("Texture") t.parent = self
        self.regions = self.regions or {} table.insert(self.regions, t) return t
      elseif k == "CreateFontString" then
        local t = region("FontString") t.parent = self
        self.regions = self.regions or {} table.insert(self.regions, t) return t
      elseif k == "GetParent" then return self.parent
      elseif k == "GetEffectiveScale" then return self.scale or 1
      elseif k == "SetScale" then self.scale = a[1]
      elseif k == "GetLeft" then return self.left
      elseif k == "GetTop" then return self.top
      elseif k == "StartSizing" then self.sizing = a[1]
      elseif k == "StopMovingOrSizing" then self.sizing = nil
      elseif k == "SetResizeBounds" then self.bounds = a
      elseif k == "GetScript" then return self.scripts[a[1]]
      elseif k == "EnableMouseWheel" then self.wheel = a[1]
      elseif k == "GetScale" then return self.scale or 1
      elseif k == "IsProtected" then return self.protected
      elseif k == "GetCenter" then return self.cx, self.cy
      elseif k == "GetWidth" then return self.w
      elseif k == "GetHeight" then return self.h
      elseif k == "GetText" then return self.text
      elseif k == "SetValue" then self.value = a[1]
      elseif k == "GetValue" then return self.value
      elseif k == "SetThumbTexture" then self.thumb = region("Texture")
      elseif k == "GetThumbTexture" then return self.thumb
      elseif k == "SetVerticalScroll" then self.vscroll = a[1]
      elseif k == "ClearFocus" then if self.scripts.OnEditFocusLost then self.scripts.OnEditFocusLost(self) end
      elseif k == "GetChildren" then return unpack(self.children or {})
      elseif k == "GetRegions" then return unpack(self.regions or {})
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
  if parent then parent.children = parent.children or {} table.insert(parent.children, f) end
  if name then _G[name] = f end
  return f
end
_G.UIParent = CreateFrame("Frame")

local function fire(f, script, ...)
  if f.scripts[script] then f.scripts[script](f, ...) end
  for _, h in ipairs(f.hooks[script] or {}) do h(f, ...) end
end

---------------------------------------------------------------------------
-- Load standalone NyteCore through embed.xml, then log in (the election)
---------------------------------------------------------------------------
local ns = {}
for file in io.open(ROOT .. "/embed.xml"):read("*a"):gmatch('<Script file="([^"]+)"') do
  local chunk = assert(loadfile(ROOT .. "/" .. file:gsub("\\", "/")))
  chunk("NyteCore", ns)
end
check(_G.NyteCore == nil, "nothing exists before PLAYER_LOGIN")
local driver = _G.NyteCoreCandidates.driver
driver.scripts.OnEvent(driver, "PLAYER_LOGIN")
local NC = _G.NyteCore
local ev = NC.eventFrame

check(NC == _G.NyteCoreCandidates.winner and ns.NyteCoreCopy, "standalone copy elected")
check(NC.version == 1 and NC.BUILD == 10 and NC.release == "0.10.0", "version is 1, build 10")
check(NC.path == "Interface\\AddOns\\NyteCore\\" and NC.embedded == false, "standalone path")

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

-- 0.7.0 additions
check(s.colors.warning and NC:Color("warning", "x"):find("ffff9919"), "warning color token")
local big = CreateFrame("Frame")
local ic = NC:CreateIcon(big, 18, "x")
check(ic.icon and ic.w == 18 and ic.nyteIconBg ~= nil and big.nyteIconBg == nil, "CreateIcon fills its own holder, not the parent")
local other = CreateFrame("Frame")
local t2 = big:CreateTexture()
NC:StyleIcon(t2, { frame = other })
check(other.nyteIconBg ~= nil and t2.points[1][2] == other, "StyleIcon opts.frame")
local boxed = CreateFrame("Frame")
NC:StyleFrame(boxed)
local red = NC:AddBorder(boxed, "danger", { key = "missing" })
check(red and red.nyteStyle.edges and boxed.nyteStyle.edges ~= red.nyteStyle.edges, "AddBorder: second border on a child frame")
check(red.nyteStyle.edges[1].color[1] == s.colors.danger[1], "AddBorder color")
check(NC:AddBorder(boxed, "warning", { key = "missing" }) == red and red.nyteStyle.edges[1].color[1] == s.colors.warning[1], "AddBorder same key reuses + recolors")
local g = NC:ShowGlow(boxed, { color = "gold", size = 4 })
check(g and g.shown and #g.outer == 4 and g.inner[1].color[1] == s.colors.gold[1], "ShowGlow")
check(NC:ShowGlow(boxed) == g, "ShowGlow reuses its frame")
NC:HideGlow(boxed)
check(not g.shown, "HideGlow")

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
SlashCmdList.NYTECORE("help")
check(printed[#printed] and printed[#printed]:find("/nyte"), "/nyte help prints help")
SlashCmdList.NYTECORETEST()
check(_G.NyteCoreTestFrame and _G.NyteCoreTestFrame.shown, "/nytetest shows the frame")
SlashCmdList.NYTECORETEST()
check(not _G.NyteCoreTestFrame.shown, "/nytetest toggles off")

---------------------------------------------------------------------------
-- Milestone 2: widgets
---------------------------------------------------------------------------
local P = CreateFrame("Frame")
local state = { on = false, v = 5, mode = "a", name = "x", r = 1, g = 0, b = 0, a = nil }

local chk = NC:CreateCheck(P, "On", function() return state.on end, function(v) state.on = v end)
check(chk.mark.shown == false, "check starts unchecked")
chk.scripts.OnClick(chk)
check(state.on == true and chk.mark.shown == true, "check toggles and refreshes")

local sl = NC:CreateSlider(P, "V", 0, 10, 0.5, function() return state.v end, function(v) state.v = v end)
check(sl.value.text == "5.0", "slider shows value with step decimals (got " .. tostring(sl.value.text) .. ")")
sl.slider.scripts.OnValueChanged(sl.slider, 7.3)
check(state.v == 7.5, "slider rounds to step (got " .. tostring(state.v) .. ")")
_G.IsShiftKeyDown = function() return true end
sl.slider.scripts.OnMouseWheel(sl.slider, 1)
check(state.v == 8, "shift+wheel steps the slider")
sl.slider.scripts.OnMouseWheel(sl.slider, 10)
check(state.v == 10, "slider clamps to max")
_G.IsShiftKeyDown = function() return false end

local dd = NC:CreateDropdown(P, "Mode", function() return { { "a", "Alpha" }, { value = "b", text = "Beta" }, "c" } end,
  function() return state.mode end, function(v) state.mode = v end)
check(dd.button.nyteText.text == "Alpha", "dropdown shows current item text")
dd.button.scripts.OnClick(dd.button)
check(dd.list and dd.list.shown and #dd.list.items == 3, "dropdown opens list with 3 items")
dd.list.rows[2].scripts.OnClick(dd.list.rows[2])
check(state.mode == "b" and dd.button.nyteText.text == "Beta" and not dd.list.shown, "dropdown select sets value and closes")
dd.button.scripts.OnClick(dd.button)
dd.scripts.OnHide(dd)
check(not dd.list.shown, "dropdown list closes when its row hides")
local many = {}
for i = 1, 30 do many[i] = "item" .. i end
local dd2 = NC:CreateDropdown(P, "Many", function() return many end, function() return "item25" end, function() end)
dd2.button.scripts.OnClick(dd2.button)
check(#dd2.list.rows == 12 and dd2.list.offset > 0, "long dropdown caps at 12 rows and scrolls to current")

local eb = NC:CreateEditBox(P, "Name", function() return state.name end, function(v) state.name = v end)
check(eb.editBox.text == "x", "edit box shows value")
eb.editBox.scripts.OnEditFocusGained(eb.editBox)
eb.editBox.text = "hello"
eb.editBox.scripts.OnEnterPressed(eb.editBox)
check(state.name == "hello", "edit box Enter saves")
eb.editBox.scripts.OnEditFocusGained(eb.editBox)
eb.editBox.text = "nope"
eb.editBox.scripts.OnEscapePressed(eb.editBox)
check(state.name == "hello" and eb.editBox.text == "hello", "edit box Escape reverts")

local picked
_G.ColorPickerFrame = {
  SetupColorPickerAndShow = function(self, info) picked = info end,
  GetColorRGB = function() return 0, 1, 0 end,
  GetColorAlpha = function() return 0.5 end,
}
local cs = NC:CreateColorSwatch(P, "Col", function() return state.r, state.g, state.b, state.a end,
  function(r, g, b, a) state.r, state.g, state.b, state.a = r, g, b, a end)
check(cs.swatch.color.color[1] == 1, "swatch shows color")
cs.swatch.scripts.OnClick(cs.swatch)
check(picked and picked.hasOpacity == false, "picker opened without opacity")
picked.swatchFunc()
check(state.g == 1 and state.r == 0 and state.a == nil, "picker change applies live")
picked.cancelFunc()
check(state.r == 1 and state.g == 0, "picker cancel restores")
state.a = 0.8
cs.swatch.scripts.OnClick(cs.swatch)
check(picked.hasOpacity == true and picked.opacity == 0.8, "picker with opacity")
picked.opacityFunc()
check(state.a == 0.5, "opacity read back")

local btn = NC:CreateButton(P, "Go", function() state.clicked = true end)
btn.scripts.OnClick(btn)
check(state.clicked and btn.h == 22, "button click + height")
local hdr = NC:CreateHeader(P, "Head")
local y = NC:StackWidgets(P, { hdr, chk, sl }, 0, 0)
check(y == -(20 + 6 + 20 + 6 + 32 + 6), "StackWidgets uses heights (got " .. y .. ")")

---------------------------------------------------------------------------
-- Milestone 2: settings window
---------------------------------------------------------------------------
local built = 0
local okReg = NC:RegisterModule("one", { title = "One", order = 10, build = function(parent)
  built = built + 1
  local w = NC:CreateCheck(parent, "x", function() return state.on end, function(v) state.on = v end)
  w:SetPoint("TOPLEFT")
  return 200
end })
check(okReg == true, "RegisterModule ok")
check(select(1, NC:RegisterModule("bad", {})) == false, "RegisterModule rejects missing build")
check(select(1, NC:RegisterModule(nil, { build = function() end })) == false, "RegisterModule rejects bad id")

SlashCmdList.NYTECORE("")
local win = _G.NyteCoreSettings
check(win and win.shown, "/nyte opens the settings window")
check(built == 1 and NC.modules.one.page, "first tab built on open")
check(NC.modules.one.tab.nyteSelected, "first tab selected")

NC:RegisterModule("two", { title = "Two", order = 5, build = function()
  error("broken page")
end })
check(NC.modules.two.tab ~= nil, "module registered after build gets a tab")
NC:OpenSettings("two")
check(NC.modules.two.page and NC.errors[#NC.errors]:find("broken page"), "broken build caught and shown")
check(NC.modules.one.page.scroll.shown == false, "other page hidden")
NC:OpenSettings("one")
check(built == 1, "page built only once")
check(NC.modules.one.page.content.h == 200, "build return value sets content height")

ev.scripts.OnEvent(ev, "PLAYER_REGEN_DISABLED")
check(not win.shown, "window hides when combat starts")
inCombat = true
check(NC:OpenSettings() == false and not win.shown, "won't open in combat")
inCombat = false

NC.errors = {}
SlashCmdList.NYTECORE("demo")
check(NC.modules["nytecore-demo"] and NC.modules["nytecore-demo"].page, "demo module builds")
check(#NC.errors == 0, "demo built without errors: " .. tostring(NC.errors[1]))
---------------------------------------------------------------------------
-- Milestone 3: DB + profiles
---------------------------------------------------------------------------
_G.GetUnitName = function() return "Nyte" end
_G.GetRealmName = function() return "Forever" end
_G.time = function() return 1000 end
local timers = {}
_G.C_Timer = { After = function(_, fn) timers[#timers + 1] = fn end }
local function addonLoaded(name) ev.scripts.OnEvent(ev, "ADDON_LOADED", name) end
local KEY = "Nyte - Forever"

check(NC.db == nil and _G.NyteCoreDB == nil and #NC.dbOrder == 0, "NyteCore keeps no SavedVariables of its own")

local defaults = { size = 10, nested = { a = 1, b = 2 }, list = { "x" } }
local events = {}
local bags = NC:NewDB("NyteBags", defaults)
bags:RegisterCallback(function(_, e) events[#events + 1] = e end)
local readyRan
bags:OnReady(function() readyRan = true end)
check(not bags.ready and bags:SetProfile("X") == nil, "calls before load are refused")
addonLoaded("NyteBags")
check(bags.ready and readyRan and events[1] == "ready", "OnReady + ready callback")
check(bags.profile.size == 10 and bags.profile.nested.b == 2, "defaults filled")
check(bags.profile.nested ~= defaults.nested, "defaults are copied, not shared")
check(_G.NyteBagsDB.chars[KEY] == "Default" and _G.NyteBagsCharDB.profileName == "Default", "character remembers its profile")
check(NC:NewDB("NyteBags", {}) == bags, "NewDB twice returns the same db")

bags.profile.size = 20
local first = bags.profile
check(bags:SetProfile("  Alt  ") == true and bags.profileName == "Alt", "SetProfile trims and creates")
check(bags.profile.size == 10 and events[#events] == "switch", "new profile from defaults + switch event")
check(table.concat(bags:ListProfiles(), ",") == "Alt,Default", "ListProfiles sorted")
check(select(1, bags:SetProfile(string.rep("x", 40))) == nil, "long name refused")

bags:SetProfile("Default")
check(bags.profile == first and bags.profile.size == 20, "switch back keeps values")
local ref = bags.profile
check(bags:CopyProfile("Alt") and bags.profile == ref and ref.size == 10, "CopyProfile in place")
ref.size = 33
check(bags:ResetProfile() and bags.profile == ref and ref.size == 10, "ResetProfile in place")
check(select(1, bags:DeleteProfile("Default")) == nil, "can't delete the profile in use")
check(bags:RenameProfile("Default", "Main") == "Main" and bags.profileName == "Main"
  and _G.NyteBagsDB.chars[KEY] == "Main", "rename follows the character")
check(select(1, bags:RenameProfile("Main", "Alt")) == nil, "rename onto an existing name refused")
local n = bags:NewProfile("Copy", "Main")
check(n == "Copy" and _G.NyteBagsDB.profiles.Copy ~= bags.profile, "NewProfile copy is a new table")
check(bags:DeleteProfile("Copy") and _G.NyteBagsDB.profiles.Copy == nil, "delete other profile")

-- existing saved values survive; unknown keys are kept
_G.NyteBarsDB = { profiles = { Bars = { size = 99, custom = "keep", nested = { a = 5 } }, Other = { size = 1 } },
  chars = { [KEY] = "Bars" }, extra = "untouched" }
local bars = NC:NewDB("NyteBars", defaults, { schema = 2, migrations = { [2] = function(p) p.migrated = true end } })
addonLoaded("NyteBars")
local bp = bars.profile
check(bars.profileName == "Bars" and bp.size == 99 and bp.custom == "keep", "existing profile kept")
check(bp.nested.a == 5 and bp.nested.b == 2, "nested defaults filled without overwriting")
check(bp.migrated and bp._schema == 2, "migration ran")
check(_G.NyteBarsDB.extra == "untouched", "other saved keys untouched")
check(_G.NyteBarsDB.profiles.Other._schema == 1 and not _G.NyteBarsDB.profiles.Other.migrated, "unopened profile stamped old, not migrated yet")
bars:SetProfile("Other")
check(bars.profile.migrated, "unopened profile migrates when first used")

-- account file missing: restore from the character backup
_G.NyteRestoreDB = nil
_G.NyteRestoreCharDB = { profileName = "Main", backup = { size = 5 } }
printed = {}
local rest = NC:NewDB("NyteRestore", defaults)
addonLoaded("NyteRestore")
check(rest.restoredFromCharacter and rest.profileName == "Main" and rest.profile.size == 5, "restored from character backup")
check(printed[#printed] and printed[#printed]:find("restored"), "restore is announced")

-- logout writes backups
rest.profile.size = 6
ev.scripts.OnEvent(ev, "PLAYER_LOGOUT")
check(_G.NyteRestoreCharDB.backup.size == 6 and _G.NyteRestoreCharDB.backup ~= rest.profile
  and _G.NyteRestoreCharDB.savedAt == 1000, "logout backup")

-- addon that loaded before NyteCore
_G.C_AddOns = { IsAddOnLoaded = function(name) return name == "Early", name == "Early" end }
local early = NC:NewDB("Early", defaults)
check(early.ready, "already-loaded addon binds immediately")

-- profiles tab
NC.errors = {}
check(NC.modules.profiles ~= nil, "Profiles tab registered")
NC:OpenSettings("profiles")
check(NC.modules.profiles.page and #NC.errors == 0, "Profiles tab builds: " .. tostring(NC.errors[1]))

-- one profile for the whole suite
for _, name in ipairs(NC.dbOrder) do NC.dbs[name]:SetProfile("Default") end
check(NC:GetSuiteProfile() == "Default", "suite profile")
NC.dbs.NyteBars:SetProfile("Bars")
check(select(2, NC:GetSuiteProfile()) == true, "mixed profiles detected")
check(NC:SetProfileAll("Raid") == true, "SetProfileAll")
local allRaid = true
for _, name in ipairs(NC.dbOrder) do if NC.dbs[name].profileName ~= "Raid" then allRaid = false end end
check(allRaid and select(2, NC:GetSuiteProfile()) == false, "every db switched together")
local names = table.concat(NC:ListAllProfiles(), ",")
check(names:find("Raid") and names:find("Bars") and names:find("Main"), "ListAllProfiles is the union (" .. names .. ")")
NC:SetProfileAll("Default")

-- shared UI state lives in every db's global, one table
check(_G.NyteBagsDB.global.nyteCoreUI == NC.ui and _G.NyteBarsDB.global.nyteCoreUI == NC.ui, "UI state stored in each db")

---------------------------------------------------------------------------
-- Milestone 4: movers
---------------------------------------------------------------------------
UIParent.cx, UIParent.cy, UIParent.w, UIParent.h = 960, 540, 1920, 1080
local Snap = NC.Snap
local gx, gy = Snap.Compute(Snap.Rect(103, 50, 100, 40), {}, { grid = 16, snapGrid = true })
check(gx == 98 and gy == 52, "grid snap lines the bottom-left up with the grid (got " .. gx .. "," .. gy .. ")")
local ex, ey = Snap.Compute(Snap.Rect(103, 50, 100, 40), { Snap.Rect(200, 300, 100, 40) },
  { grid = 16, snapGrid = true, snapElements = true, threshold = 6 })
check(ex == 100 and ey == 52, "element snap (left edge to right edge... center) wins on x (got " .. ex .. "," .. ey .. ")")
local nx, ny = Snap.Compute(Snap.Rect(10.4, -3.6, 50, 50), {}, {})
check(nx == 10 and ny == -4, "no snapping just rounds")

local mf = CreateFrame("Frame", "NyteTestBag", UIParent)
mf:SetSize(100, 40)
local BAGS = NC.dbs.NyteBags
check(NC:RegisterMover(mf, "bags", { "BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -20, 20 }, "Bags", BAGS) == true, "RegisterMover ok")
local p1 = mf.points[1]
check(p1 and p1[1] == "BOTTOMRIGHT" and p1[2] == UIParent and p1[4] == -20, "default point applied")
check(select(1, NC:RegisterMover(nil, "x")) == false and select(1, NC:RegisterMover(mf, "")) == false, "bad args refused")

local scaled = CreateFrame("Frame", nil, UIParent)
scaled:SetSize(50, 50)
scaled.scale = 0.5
NC:RegisterMover(scaled, "small", { "CENTER", 0, 0 }, "Small", "NyteBags")
check(scaled.points[1][1] == "CENTER" and scaled.points[1][2] == UIParent and scaled.points[1][4] == 0, "short default form")

inCombat = true
check(NC:SetMoversUnlocked(true) == false and not NC.moversUnlocked, "can't unlock in combat")
inCombat = false
check(NC:SetMoversUnlocked(true) and NC.moversUnlocked, "unlocked")
local ov = NC.movers.bags.overlay
check(ov and ov.shown and _G.NyteCoreMoverPanel.shown, "overlay and panel shown")
check(ov.w == 100 and ov.h == 40, "overlay matches frame size")
check(NC.movers.small.overlay.w == 40 and NC.movers.small.overlay.h == 25, "overlay size in UIParent units, min width 40")
check(ov.text.text == "Bags", "overlay label")

-- drag and drop with grid snapping
NC.ui.moverOptions.showGrid = true
NC.ui.moverOptions.snap = false
ov.scripts.OnDragStart(ov)
ov.cx, ov.cy = 960 + 103, 540 + 50
ov.scripts.OnDragStop(ov)
local saved = BAGS.profile.nyteMovers.bags
check(saved and saved.x == 98 and saved.y == 52, "drop snaps and saves (got " .. tostring(saved and saved.x) .. "," .. tostring(saved and saved.y) .. ")")
local fp = mf.points[1]
check(#mf.points == 1 and fp[1] == "CENTER" and fp[2] == UIParent and fp[4] == 98 and fp[5] == 52, "frame moved to saved spot")

-- scale conversion
local sov = NC.movers.small.overlay
sov.cx, sov.cy = 960 + 100, 540
NC.ui.moverOptions.showGrid = false
sov.scripts.OnDragStop(sov)
check(scaled.points[1][4] == 200, "offset converted to the frame's own scale (got " .. tostring(scaled.points[1][4]) .. ")")

-- arrow nudge on the selected mover
ov.scripts.OnMouseDown(ov, "LeftButton")
ov.cx, ov.cy = 960 + 98, 540 + 52
ov.scripts.OnKeyDown(ov, "LEFT")
check(BAGS.profile.nyteMovers.bags.x == 97, "arrow key nudges 1px")
_G.IsShiftKeyDown = function() return true end
ov.cx = 960 + 97
ov.scripts.OnKeyDown(ov, "UP")
check(BAGS.profile.nyteMovers.bags.y == 62, "shift+arrow nudges 10px")
_G.IsShiftKeyDown = function() return false end

-- per profile
BAGS:SetProfile("Layout2")
check(mf.points[1][1] == "BOTTOMRIGHT", "new profile uses the default position")
BAGS:SetProfile("Default")
check(mf.points[1][1] == "CENTER" and mf.points[1][4] == 97, "position comes back with the profile")

-- right-click reset
ov.scripts.OnMouseDown(ov, "RightButton")
check(BAGS.profile.nyteMovers.bags == nil and mf.points[1][1] == "BOTTOMRIGHT", "right-click resets to default")

-- combat locks; protected frames wait for combat to end
ev.scripts.OnEvent(ev, "PLAYER_REGEN_DISABLED")
check(not NC.moversUnlocked and not ov.shown and not _G.NyteCoreMoverPanel.shown, "combat start locks")
local secure = CreateFrame("Button", nil, UIParent)
secure.protected = true
inCombat = true
NC:RegisterMover(secure, "secure", { "TOP", 0, -10 }, "Secure", false)
check(#secure.points == 0, "protected frame not moved in combat")
inCombat = false
ev.scripts.OnEvent(ev, "PLAYER_REGEN_ENABLED")
check(secure.points[1] and secure.points[1][1] == "TOP", "protected frame placed after combat")

-- disabled movers stay hidden; the tab builds
NC:SetMoverEnabled("small", false)
NC:SetMoversUnlocked(true)
check(not NC.movers.small.overlay.shown and NC.movers.bags.overlay.shown, "disabled mover hidden while unlocked")
NC:SetMoversUnlocked(false)
NC.errors = {}
NC:OpenSettings("movers")
check(NC.modules.movers.page and #NC.errors == 0, "Movers tab builds: " .. tostring(NC.errors[1]))
SlashCmdList.NYTECORE("unlock")
check(NC.moversUnlocked, "/nyte unlock")
SlashCmdList.NYTECORE("lock")
check(not NC.moversUnlocked, "/nyte lock")

-- 0.8.0 mover options -------------------------------------------------------
-- anchor: an old center-saved spot is converted once; resizing keeps the corner
local tl = CreateFrame("Frame", nil, UIParent)
tl:SetSize(100, 40)
BAGS.profile.nyteMovers = BAGS.profile.nyteMovers or {}
BAGS.profile.nyteMovers.tl = { x = 100, y = 0 }
local moved = {}
NC:RegisterMover(tl, "tl", { "CENTER", 0, 0 }, "TL", BAGS, {
  anchor = "TOPLEFT", onMove = function(id, x, y, point, dragging) moved = { id, x, y, point, dragging } end,
})
local tp = BAGS.profile.nyteMovers.tl
check(tp.point == "TOPLEFT" and tp.x == 50 and tp.y == 20, "center-saved spot converted to TOPLEFT (got "
  .. tostring(tp.x) .. "," .. tostring(tp.y) .. "," .. tostring(tp.point) .. ")")
check(tl.points[1][1] == "TOPLEFT" and tl.points[1][3] == "CENTER" and tl.points[1][4] == 50 and tl.points[1][5] == 20, "placed by its corner")
tl:SetSize(100, 80)
NC:ApplyMover("tl")
check(tl.points[1][1] == "TOPLEFT" and tl.points[1][4] == 50 and tl.points[1][5] == 20, "taller frame keeps its top-left")
local gx2, gy2, gp2 = NC:GetMoverPosition("tl")
check(gx2 == 50 and gy2 == 20 and gp2 == "TOPLEFT", "GetMoverPosition")
check(NC:SetMoverPosition("tl", 10, -10) and tp ~= BAGS.profile.nyteMovers.tl and BAGS.profile.nyteMovers.tl.x == 10
  and BAGS.profile.nyteMovers.tl.y == -10, "SetMoverPosition saves the anchor point")
check(moved[1] == "tl" and moved[2] == 10 and moved[3] == -10 and moved[4] == "TOPLEFT" and moved[5] == false, "onMove after a save")
tl.cx, tl.cy = 960 + 200, 540 + 100
check(NC:SaveMoverFromFrame("tl") and BAGS.profile.nyteMovers.tl.x == 150 and BAGS.profile.nyteMovers.tl.y == 140,
  "SaveMoverFromFrame (got " .. BAGS.profile.nyteMovers.tl.x .. "," .. BAGS.profile.nyteMovers.tl.y .. ")")

-- scale
local sc = CreateFrame("Frame", nil, UIParent)
sc:SetSize(60, 60)
NC:RegisterMover(sc, "sc", { "CENTER", 0, 0 }, "Scaled", BAGS, { scale = true })
check(NC:SetMoverScale("sc", 1.5) and sc.scale == 1.5 and BAGS.profile.nyteMovers.sc.scale == 1.5, "SetMoverScale saves and applies")
NC:SetMoverScale("sc", 3)
check(NC:GetMoverScale("sc") == 2, "scale clamped to maxScale")
NC:ResetMover("sc")
check(sc.scale == 1 and BAGS.profile.nyteMovers.sc == nil, "reset puts the scale back")

-- layout sets (e.g. per spec)
local sf = CreateFrame("Frame", nil, UIParent)
sf:SetSize(50, 50)
NC:RegisterMover(sf, "spec", { "CENTER", 0, 0 }, "Spec", BAGS, { sets = true })
NC:SetMoverPosition("spec", 30, 30)
check(BAGS.profile.nyteMovers.spec.x == 30, "no set: plain id")
NC:SetMoverSet(BAGS, "holy")
check(NC:GetMoverSet("NyteBags") == "holy" and sf.points[1][4] == 30, "a new set starts from the plain spot")
NC:SetMoverPosition("spec", -40, 0)
check(BAGS.profile.nyteMovers["spec@holy"].x == -40 and BAGS.profile.nyteMovers.spec.x == 30, "set saved under id@set")
NC:SetMoverSet(BAGS, nil)
check(sf.points[1][4] == 30, "back to the plain set")
NC:SetMoverSet(BAGS, "holy")
check(sf.points[1][4] == -40, "the set's spot comes back")
NC:SetMoverSet(BAGS, nil)
check(select(1, NC:RegisterMover(sf, "a@b")) == false, "'@' not allowed in ids")

-- resize: the addon sizes the frame, the anchor corner stays
local rz = CreateFrame("Frame", nil, UIParent)
rz:SetSize(100, 50)
local resized
NC:RegisterMover(rz, "rz", { "CENTER", 0, 0 }, "Resize", BAGS, {
  anchor = "TOPLEFT", resize = { minW = 60, minH = 20, maxW = 300,
    onResize = function(w, h) resized = { w, h } rz:SetSize(w, h) end },
})
NC:SetMoverPosition("rz", -100, 100)
NC:SetMoverSize("rz", 500, 10)
check(resized[1] == 300 and resized[2] == 20, "size clamped to the bounds")
check(BAGS.profile.nyteMovers.rz.x == -100 and BAGS.profile.nyteMovers.rz.y == 100, "resize keeps the top-left")

-- custom storage + live label + overlay controls
local mine = {}
local cs = CreateFrame("Frame", nil, UIParent)
cs:SetSize(40, 40)
NC:RegisterMover(cs, "cs", { "CENTER", 0, 0 }, "Custom", false, {
  get = function(id, key) return mine[key] end, set = function(id, pos, key) mine[key] = pos end,
  labelFn = function(id) return "Custom " .. (cs.w or 0) end, scale = true, noSnapTo = true,
})
NC:SetMoverPosition("cs", 5, 6)
check(mine.cs and mine.cs.x == 5 and (BAGS.profile.nyteMovers.cs == nil), "get/set storage used instead of the db")
NC.errors = {}
NC:SetMoversUnlocked(true)
check(NC.movers.cs.overlay.text.text == "Custom 40", "labelFn label")
check(NC.movers.rz.overlay.grip ~= nil and NC.movers.cs.overlay.scripts.OnMouseWheel ~= nil, "grip and wheel on the right overlays")
NC.movers.cs.overlay.scripts.OnMouseWheel(NC.movers.cs.overlay, 1)
check(NC:GetMoverScale("cs") == 1.05, "mouse wheel scales")
check(_G.NyteCoreMoverPanel.scale.shown and not _G.NyteCoreMoverPanel.w.shown, "panel shows scale for a scalable mover")
NC:SetMoversUnlocked(false)
check(#NC.errors == 0, "no errors from the new mover options: " .. tostring(NC.errors[1]))

---------------------------------------------------------------------------
-- Milestone 5: export / import (real LibSerialize + LibDeflate)
---------------------------------------------------------------------------
local sample = {
  size = 12, scale = 0.75, on = true, off = false, name = "Nyte's bags | 100%",
  nested = { list = { 1, 2, 3, "four" }, deep = { deeper = { x = -5.5 } } },
  ["key with spaces"] = "ünïcødé ✓", [42] = "numeric key",
}
local function same(a, b)
  if type(a) ~= type(b) then return false end
  if type(a) ~= "table" then return a == b end
  for k, v in pairs(a) do if not same(v, b[k]) then return false end end
  for k in pairs(b) do if a[k] == nil then return false end end
  return true
end

local str, xerr = NC:Export(sample, "NyteBags")
check(type(str) == "string", "Export returns a string: " .. tostring(xerr))
check(str:match("^NYTE1:%x%x%x%x%x%x%x%x:"), "version + checksum header")
check(not str:find("[|%s]"), "no pipes or spaces (safe in chat and edit boxes)")
local back, kind = NC:Import(str, "NyteBags")
check(same(back, sample) and kind == "NyteBags", "round trip is exact")
check(same(NC:Import(str), sample), "kind check is optional")

local spaced = str:sub(1, 30) .. "\n  " .. str:sub(31, 60) .. " \r\n" .. str:sub(61) .. "\n"
check(same(NC:Import(spaced), sample), "line breaks and spaces from pasting are ignored")

local function fails(s, kindArg, pattern, label)
  local ok, t, e = pcall(NC.Import, NC, s, kindArg)
  check(ok, label .. ": Import threw " .. tostring(t))
  check(ok and t == nil and type(e) == "string" and (not pattern or e:find(pattern)),
    label .. " (got " .. tostring(e) .. ")")
end
fails(str, "NyteBars", "for NyteBags", "wrong addon refused")
fails(nil, nil, "nothing", "nil")
fails(12, nil, "nothing", "number")
fails("", nil, "paste", "empty")
fails("   \n ", nil, "paste", "only whitespace")
fails("hello there", nil, "isn't a Nyte", "random text")
fails("NYTEFRAMES1:abcdef", nil, "another addon", "Nyte Frames string")
fails("NLPT:1:abc:def", nil, "isn't a Nyte", "Paladin Toolkit string")
fails(str:gsub("^NYTE1", "NYTE9"), nil, "newer version", "newer format")
fails(str:sub(1, #str - 20), nil, "damaged", "cut off")
fails(str:sub(1, 20), nil, nil, "only the header")
fails(str:gsub(":(%x+):", ":00000000:", 1), nil, "checksum", "wrong checksum")
fails("NYTE1:00000000:!!!!", nil, "damaged", "bad characters")
fails("NYTE1:00000000:" .. string.rep("a", 3 * 1024 * 1024), nil, "too long", "huge string")

-- fuzz: damage the string at random places; Import must never throw
math.randomseed(12345)
local alphabet = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789()"
local threw, wrongType = 0, 0
for _ = 1, 300 do
  local s = str
  local mode = math.random(3)
  local pos = math.random(#s)
  if mode == 1 then
    local c = math.random(#alphabet)
    s = s:sub(1, pos - 1) .. alphabet:sub(c, c) .. s:sub(pos + 1)
  elseif mode == 2 then
    s = s:sub(1, pos - 1) .. s:sub(pos + 1)
  else
    s = s:sub(1, pos)
  end
  local ok, t, e = pcall(NC.Import, NC, s)
  if not ok then threw = threw + 1
  elseif not ((type(t) == "table") or (t == nil and type(e) == "string")) then wrongType = wrongType + 1 end
end
check(threw == 0, "fuzz: Import never threw (" .. threw .. " of 300 did)")
check(wrongType == 0, "fuzz: always a table or nil + message")

local bad, berr = NC:Export({ fn = function() end })
check(bad == nil and type(berr) == "string", "Export of a function fails cleanly")
check(select(1, NC:Export("x")) == nil, "Export of a non-table fails cleanly")

-- profile export / import through a db
local bagsDb = NC.dbs.NyteBags
bagsDb.profile.size = 77
bagsDb.profile.nested.a = 9
local pstr = bagsDb:ExportProfile()
check(type(pstr) == "string", "ExportProfile")
local imported = bagsDb:ImportProfile(pstr, "From alt")
local ip = _G.NyteBagsDB.profiles["From alt"]
check(imported == "From alt" and ip.size == 77 and ip.nested.a == 9, "ImportProfile creates the profile")
check(ip ~= bagsDb.profile and bagsDb.profileName ~= "From alt", "ImportProfile is a new table and doesn't switch")
check(select(1, bagsDb:ImportProfile(pstr, "From alt")) == nil, "ImportProfile won't overwrite an existing name")
local barsDb = NC.dbs.NyteBars
local wrong, werr = barsDb:ImportProfile(pstr, "Nope")
check(wrong == nil and werr:find("NyteBags"), "another addon's profile string refused")
-- an older export missing new settings gets them from the defaults
local old = NC:Export({ size = 3, _schema = 1 }, "NyteBags")
bagsDb:ImportProfile(old, "Old")
check(_G.NyteBagsDB.profiles.Old.size == 3 and _G.NyteBagsDB.profiles.Old.nested.b == 2, "import fills missing defaults")

-- copy / paste window
local accepted
local w = NC:ShowTextWindow({ title = "T", text = "abc" })
check(w.shown and w.editBox.text == "abc" and not w.accept.shown, "copy window shows text, no button")
NC:ShowTextWindow({ title = "Paste", button = "Import", onAccept = function(t)
  accepted = t
  return false, "nope"
end })
check(w.accept.shown and w.editBox.text == "", "paste window")
w.editBox.text = "pasted"
w.accept.scripts.OnClick(w.accept)
check(accepted == "pasted" and w.shown and w.status.text == "nope", "failed import keeps the window open with the message")

-- 0.8.0: text window size + buttons, Hex, inf/NaN, db options -----------------
local steps = {}
NC:ShowTextWindow({ title = "Two", width = 720, height = 540, readOnly = true, text = "log", buttons = {
  { text = "Apply", onClick = function(t) steps[#steps + 1] = "apply" return true end },
  { text = "Check", onClick = function(t, win) steps[#steps + 1] = "check" win:SetNote("checked") return true, "3 changes", true end },
} })
check(w.w == 720 and w.h == 540, "text window size")
check(w.buttons[1].shown and w.buttons[2].shown and not w.buttons[3].shown, "two buttons shown")
w.buttons[2].scripts.OnClick(w.buttons[2])
check(steps[1] == "check" and w.shown and w.status.text == "3 changes" and w.note.text == "checked", "keepOpen keeps the window open")
w.buttons[1].scripts.OnClick(w.buttons[1])
check(steps[2] == "apply" and not w.shown, "ok closes it")
NC:ShowTextWindow({ title = "Boom", buttons = { { text = "X", onClick = function() error("boom") end } } })
NC.errors = {}
w.buttons[1].scripts.OnClick(w.buttons[1])
check(w.shown and #NC.errors == 1, "a failing button is reported, the window stays")
NC:ShowTextWindow({ title = "small", width = 10, height = 10 })
check(w.w == 320 and w.h == 200, "minimum size")
w:Hide()

check(NC:Hex("accent") == "ff8a7dff" and NC:Hex("warning") == "ffff9919", "Hex keeps the fixed values")
check(NC:Hex("bgAlt") == "ff1a1a1f" and NC:Hex({ 1, 0, 0 }) == "ffff0000", "Hex for any token or color (got " .. NC:Hex("bgAlt") .. ")")
check(NC:Color("hover", "x"):find("|cff47426", 1, true) ~= nil, "Color works for every token")

local inf, ierr = NC:Export({ a = { b = 1 / 0 } })
check(inf == nil and ierr:find("a.b", 1, true) and ierr:find("real number"), "Export refuses inf with its path")
check(NC:Export({ n = 0 / 0 }) == nil and NC:Export({ [1 / 0] = 1 }) == nil, "Export refuses NaN values and inf keys")

-- NewDB options
_G.NyteOptsDB = nil
local legacyHits = 0
local optsDb = NC:NewDB("NyteOpts", { size = 10, color = { r = 1 }, roles = {}, list = { "x" } }, {
  validate = function(prof) if type(prof.size) ~= "number" or prof.size > 100 then return nil, "size must be 1-100." end return prof end,
  legacyImport = function(str)
    legacyHits = legacyHits + 1
    local v = str:match("^OLD1:(%d+)$")
    if not v then return nil, "not an old string either." end
    return { size = tonumber(v) }
  end,
  keepOnReset = { "roles" },
  exportOmit = { "roles" },
  repairTypes = true,
})
optsDb:OnReady(function() end)
if not optsDb.ready then ev.scripts.OnEvent(ev, "ADDON_LOADED", "NyteOpts") end
check(optsDb.ready, "opts db ready")
optsDb.profile.roles.tank = "Nyte"
optsDb.profile.size = 42
optsDb.profile.color = 5 -- wrong type
optsDb:SetProfile("Default")
local estr = optsDb:ExportProfile()
local back = NC:Import(estr, "NyteOpts")
check(back and back.size == 42 and back.roles == nil, "exportOmit leaves roles out")
local estr2 = optsDb:ExportProfile(nil, { omit = { "size" } })
check(NC:Import(estr2, "NyteOpts").size == nil, "ExportProfile omit option")
check(optsDb:ImportProfile("OLD1:7", "Legacy") == "Legacy" and _G.NyteOptsDB.profiles.Legacy.size == 7, "legacyImport reads an old string")
local lname, lerr = optsDb:ImportProfile("garbage", "G")
check(lname == nil and lerr == "not an old string either.", "legacyImport's message when neither format reads")
local hits = legacyHits
check(optsDb:ImportProfile(NC:Export({ size = 500 }, "NyteOpts"), "Big") == nil and legacyHits == hits, "validate refuses; NYTE strings never go to legacyImport")
local changes, count = optsDb:PreviewImport(NC:Export({ size = 50 }, "NyteOpts"))
check(changes and count >= 1 and changes[1][1] ~= nil, "PreviewImport lists changes")
local sawSize
for _, c in ipairs(changes) do if c[1] == "size" and c[2] == 42 and c[3] == 50 then sawSize = true end end
check(sawSize, "PreviewImport: size 42 -> 50")
local events = {}
optsDb:RegisterCallback(function(_, e) events[#events + 1] = e end)
local prof = optsDb.profile
check(optsDb:ImportProfile(NC:Export({ size = 50 }, "NyteOpts"), nil, { into = "current" }) == "Default", "import into current")
check(optsDb.profile == prof and prof.size == 50 and prof.roles.tank == "Nyte" and events[#events] == "import", "into current keeps the table, keepOnReset values and fires 'import'")
optsDb:ResetProfile()
check(prof.size == 10 and prof.roles.tank == "Nyte", "reset keeps keepOnReset values")
prof.color = "red"
optsDb:CopyProfile("Legacy")
check(type(prof.color) == "table" and prof.color.r == 1, "repairTypes replaces a value of the wrong type")
local d, dn = NC:DiffTables({ a = 1, b = { c = 2 }, gone = true }, { a = 1, b = { c = 3 }, new = 4 })
check(dn == 3 and d[1][1] == "b.c" and d[2][1] == "gone" and d[3][1] == "new", "DiffTables")

-- Frames' findings: validate before repair, newer schema refused, overlay anchor
local wn, werr2 = optsDb:ImportProfile(NC:Export({ size = "big" }, "NyteOpts"), "Typo")
check(wn == nil and werr2 == "size must be 1-100.", "validate sees a wrong type before repairTypes fixes it")
local nn, nerr = optsDb:ImportProfile(NC:Export({ size = 5, _schema = 99 }, "NyteOpts"), "Future")
check(nn == nil and nerr:find("newer version", 1, true), "a string from a newer schema is refused")
check(optsDb:ImportProfile(NC:Export({ size = 5, color = "x" }, "NyteOpts"), "Fixed") == "Fixed"
  and type(_G.NyteOptsDB.profiles.Fixed.color) == "table", "repairTypes still runs after validate accepts")
NC:SetMoversUnlocked(true)
check(NC:SetMoverOverlayAnchor("cs", "TOPLEFT", "rz", "BOTTOMLEFT", 0, -4), "SetMoverOverlayAnchor")
local csp = NC.movers.cs.overlay.points[1]
check(#NC.movers.cs.overlay.points == 1 and csp[1] == "TOPLEFT" and csp[2] == NC.movers.rz.overlay and csp[3] == "BOTTOMLEFT" and csp[5] == -4, "overlay pinned to the other overlay")
NC:SetMoverOverlayAnchor("cs")
check(NC.movers.cs.overlay.points[1][2] == UIParent, "overlay back on its saved spot")
check(NC:SetMoverOverlayAnchor("cs", "TOP", "nope") == false, "unknown relative mover refused")
NC:SetMoversUnlocked(false)

-- Toolkit's findings --------------------------------------------------------
-- 1. list defaults are one value: removed entries don't come back
local filled = NC:FillDefaults({ list = { "x" }, map = { a = 1 } }, { list = { "x", "y" }, map = { a = 0, b = 2 } })
check(#filled.list == 1 and filled.map.b == 2, "lists aren't filled entry by entry; maps still are")
_G.NyteListDB = nil
local listDb = NC:NewDB("NyteList", { spells = { "a", "b", "c" } })
if not listDb.ready then ev.scripts.OnEvent(ev, "ADDON_LOADED", "NyteList") end
listDb.profile.spells = { "a" }
listDb:SetProfile("Other")
check(#listDb.profile.spells == 3, "a new profile still gets the whole default list")
listDb:SetProfile("Default")
check(#listDb.profile.spells == 1, "a trimmed list stays trimmed after a reload / switch")

-- 2. a saved scale is clamped when applied
BAGS.profile.nyteMovers.sc = { x = 0, y = 0, scale = 40 }
NC:ApplyMover("sc")
check(sc.scale == 2 and NC:GetMoverScale("sc") == 2, "saved 4000% scale applied as the max (2)")
BAGS.profile.nyteMovers.sc = { x = 0, y = 0, scale = 0 / 0 }
NC:ApplyMover("sc")
check(sc.scale == 1, "NaN scale falls back to the base scale")
NC:ResetMover("sc")

-- 3. handles above the overlay
local icon = CreateFrame("Button", nil, sc)
check(NC:AddMoverHandle("sc", icon) and NC:AddMoverHandle("sc", icon), "AddMoverHandle (twice is fine)")
check(NC:AddMoverHandle("nope", icon) == false, "unknown mover refused")
fire(icon, "OnDragStart")
check(not NC.movers.sc.overlay or not NC.movers.sc.overlay.moving, "locked: the handle does nothing")
NC.errors = {}
NC:SetMoversUnlocked(true)
check(icon.wheel == true, "handle takes the wheel while unlocked")
fire(icon, "OnMouseWheel", 1)
check(NC:GetMoverScale("sc") == 1.05, "wheel on the handle scales the mover")
fire(icon, "OnMouseDown", "LeftButton")
check(_G.NyteCoreMoverPanel.selected.text == "Scaled", "click on the handle selects the mover")
NC.movers.sc.overlay.cx, NC.movers.sc.overlay.cy = 960 + 30, 540 - 30
fire(icon, "OnDragStart")
fire(icon, "OnDragStop")
check(BAGS.profile.nyteMovers.sc.x == 30 and BAGS.profile.nyteMovers.sc.y == -30, "drag on the handle moves the mover")
fire(icon, "OnMouseDown", "RightButton")
check(BAGS.profile.nyteMovers.sc == nil, "right-click on the handle resets")
NC:SetMoversUnlocked(false)
check(icon.wheel == false and #NC.errors == 0, "wheel given back when locked: " .. tostring(NC.errors[1]))
local icon2 = CreateFrame("Button", nil, sc)
NC:AddMoverHandle("sc", icon2, { rightClick = false })
NC:SetMoversUnlocked(true)
NC:SetMoverPosition("sc", 11, 11)
fire(icon2, "OnMouseDown", "RightButton")
check(BAGS.profile.nyteMovers.sc and BAGS.profile.nyteMovers.sc.x == 11, "rightClick = false: right-click doesn't reset")
NC:SetMoversUnlocked(false)
NC:ResetMover("sc")

-- 4. a default spot and scale per set
local seal = CreateFrame("Frame", nil, UIParent)
seal:SetSize(80, 30)
NC:RegisterMover(seal, "seal", { "CENTER", 0, -100 }, "Seal", BAGS, {
  sets = true, scale = true, setDefaults = { holy = { point = { "CENTER", 120, -100 }, scale = 0.8 } },
})
NC:SetMoverPosition("seal", 0, -50)
NC:SetMoverSet(BAGS, "holy")
check(seal.points[1][4] == 120 and seal.scale == 0.8, "holy uses its own default spot and scale, not the plain saved spot")
NC:SetMoverPosition("seal", 200, -100)
check(seal.points[1][4] == 250 and BAGS.profile.nyteMovers["seal@holy"].x == 200, "holy saves its own spot (frame offset in its 0.8 scale)")
NC:ResetMover("seal")
check(seal.points[1][4] == 120 and seal.scale == 0.8, "reset goes back to the set's default")
NC:SetMoverSet(BAGS, "ret")
check(seal.points[1][5] == -50 and seal.scale == 1, "a set without setDefaults uses the plain saved spot")
NC:SetMoverSet(BAGS, nil)

-- 0.9.0: resizable windows ----------------------------------------------------
NC.errors = {}
NC:OpenSettings("one")
local page = NC.modules.one.page
local grip = win.nyteGrip
check(grip and win.w == 600 and win.h == 480, "settings window: grip, default size")
win.left, win.top = 300, 900
fire(grip, "OnMouseDown", "LeftButton")
check(win.sizing == "BOTTOMRIGHT" and win.bounds[1] == 600 and win.bounds[2] == 300
  and win.bounds[3] == 1920 and win.bounds[4] == 1080, "drag starts with the limits")
check(win.points[1][1] == "TOPLEFT" and win.points[1][4] == 300 and win.points[1][5] == 900, "top-left corner held")
win.w, win.h = 900, 700
fire(win, "OnSizeChanged", 900, 700)
check(page.content.w == 900 - NC.style.pad * 2 - 10, "page width follows while dragging")
check(NC.ui.settings.w == nil, "not saved until the drag ends")
fire(grip, "OnMouseUp", "LeftButton")
local us = NC.ui.settings
check(win.sizing == nil and us.w == 900 and us.h == 700 and us.x == 300 and us.y == 900, "size and spot saved when the drag ends")
check(_G.NyteBagsDB.global.nyteCoreUI.settings.w == 900, "saved in the addons' dbs")

-- closed mid-drag (combat): stops and keeps the size
fire(grip, "OnMouseDown", "LeftButton")
win.w, win.h = 700, 650
win.shown = false
fire(win, "OnHide")
check(win.sizing == nil and us.w == 700 and us.h == 650, "closing mid-drag ends it cleanly")
NC:OpenSettings("one")

-- limits, and a saved size that no longer fits the screen
win:NyteSetSize(100, 50)
check(win.w == 600 and win.h == 300, "never smaller than the minimum")
win:NyteSetSize(5000, 5000)
check(win.w == 1920 and win.h == 1080, "never larger than the screen")
win:NyteSetSize("x", 0 / 0)
check(win.w == 600 and win.h == 480, "a bad saved size falls back to the default")

-- tabs wrap by the window's width; pages start under the last row
for _, m in pairs(NC.modules) do if m.tab then m.tab.w = 150 end end
win:NyteSetSize(600, 480)
local function pageY() return page.scroll.points[1][5] end
local narrow = pageY()
win:NyteSetSize(1900, 480)
check(narrow < -72 and pageY() == -72, "wrapped tabs push the page down; one row in a wide window (" .. narrow .. ", " .. pageY() .. ")")

fire(grip, "OnMouseUp", "RightButton")
check(win.w == 600 and win.h == 480 and us.w == 600, "right-click: default size, saved")

-- text window
local tw2 = NC:ShowTextWindow({ title = "Big", width = 500, height = 400, text = "x" })
tw2:NyteSetSize(800, 600)
check(tw2.w == 800 and tw2.editBox.w == 800 - 2 * NC.style.pad - 10, "text window contents follow its size")
NC:ShowTextWindow({ title = "Next" })
check(tw2.w == 460 and tw2.h == 300, "the next text window opens at its own size")
fire(tw2.nyteGrip, "OnMouseUp", "RightButton")
check(tw2.w == 460, "text window right-click: that window's size")
tw2:Hide()
check(#NC.errors == 0, "no errors from resizing: " .. tostring(NC.errors[1]))

-- 0.10.0: themes ---------------------------------------------------------------
NC.errors = {}
local C = NC.style.colors
check(#NC:GetThemes() == 10 and NC:GetTheme() == "purple", "ten themes, purple by default")
local function same(c, r, g, b) return c[1] == r and c[2] == g and c[3] == b end
check(same(C.accent, 0.55, 0.49, 1) and NC.style.hex.accent == "ff8a7dff" and NC.PREFIX == "|cff8a7dffNyte UI|r: ",
  "default look unchanged")
NC.ui.theme = nil
NC.ApplySavedTheme()
check(same(C.accent, 0.55, 0.49, 1) and NC.style.hex.accent == "ff8a7dff" and NC.style.hex.warning == "ffff9919",
  "applying the default changes nothing")
NC:OpenSettings("themes")
check(NC.modules.themes.page and #NC.errors == 0, "Themes tab builds: " .. tostring(NC.errors[1]))
check(NC:SetTheme("nope") == false and NC.ui.theme == nil, "unknown theme refused")
local reloads = 0
_G.ReloadUI = function() reloads = reloads + 1 end
check(NC:SetTheme("orange") == true and _G.NyteBagsDB.global.nyteCoreUI.theme == "orange", "choice saved in the addons' dbs")
local now, picked = NC:GetTheme()
check(now == "purple" and picked == "orange" and same(C.accent, 0.55, 0.49, 1), "nothing repaints until the reload")
local accentTable = C.accent
NC.ApplySavedTheme()
check(NC:GetTheme() == "orange" and C.accent == accentTable and same(C.accent, 1, 0.54, 0.14), "applied into the same color tables")
check(NC:Hex("accent") == "ffff8a24" and NC.PREFIX:find("ffff8a24", 1, true), "chat colors follow")
NC.ui.theme = "redblack"
NC.ApplySavedTheme()
check(same(C.warning, 1, 0.6, 0.1) and NC.style.hex.warning == "ffff9919", "nothing left over from the previous theme")
check(not same(C.danger, 1, 0.27, 0.2) and NC.style.hex.danger == NC:Hex(C.danger), "red theme: danger differs from the accent")
check(same(C.text, 1, 1, 1) and same(C.ok, 0.61, 0.88, 0.44) and same(C.gold, 1, 0.82, 0.25), "meaning colors untouched")
-- every theme: readable, and status colors don't look like its accent
do
  local function lum(c)
    local function f(v) return v <= 0.03928 and v / 12.92 or ((v + 0.055) / 1.055) ^ 2.4 end
    return 0.2126 * f(c[1]) + 0.7152 * f(c[2]) + 0.0722 * f(c[3])
  end
  local function contrast(a, b)
    local x, y = lum(a), lum(b)
    if x < y then x, y = y, x end
    return (x + 0.05) / (y + 0.05)
  end
  local function apart(a, b) return math.sqrt((a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2 + (a[3] - b[3]) ^ 2) end
  local ids = {}
  for _, t in ipairs(NC:GetThemes()) do
    check(not ids[t.id], "unique theme id " .. t.id)
    ids[t.id] = true
    NC.ui.theme = t.id
    NC.ApplySavedTheme()
    check(NC:GetTheme() == t.id, t.id .. " applies")
    check(contrast(C.accent, C.bg) >= 4.5, t.id .. ": accent readable on the window " .. contrast(C.accent, C.bg))
    check(contrast(C.text, C.selected) >= 4.3, t.id .. ": text readable on a selected tab " .. contrast(C.text, C.selected))
    check(contrast(C.text, C.hover) >= 4.5, t.id .. ": text readable on hover " .. contrast(C.text, C.hover))
    for _, s in ipairs({ "ok", "warning", "danger" }) do
      check(apart(C[s], C.accent) >= 0.3, t.id .. ": " .. s .. " differs from the accent " .. apart(C[s], C.accent))
      for _, s2 in ipairs({ "ok", "warning", "danger" }) do
        if s ~= s2 then check(apart(C[s], C[s2]) >= 0.2, t.id .. ": " .. s .. " vs " .. s2 .. " " .. apart(C[s], C[s2])) end
      end
    end
  end
end
NC.ui.theme = "from-a-newer-build"
NC.ApplySavedTheme()
check(NC:GetTheme() == "purple" and same(C.accent, 0.55, 0.49, 1) and NC.ui.theme == "from-a-newer-build", "unknown saved theme: default look, choice kept")
NC.ui.theme = nil
NC.ApplySavedTheme()
NC:RefreshSettings()
check(#NC.errors == 0, "no errors from themes: " .. tostring(NC.errors[1]))

out(string.format("load_spec: %d checks, %d failed", checks, failures))
return failures
