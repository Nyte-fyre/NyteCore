-- Test.lua: /nytetest shows a preview of every style token and helper so
-- the look can be checked in game. Plain (non-secure) frames only.
local _, NC = ...
NC = NC or _G.NyteCore

local frame

local SWATCHES = { "bg", "bgAlt", "button", "hover", "down", "accent", "accentLight",
  "border", "text", "textDim", "danger", "ok", "gold", "mover" }

local function previewButton(parent, text, w)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(w, NC.style.buttonHeight)
  NC:StyleFrame(b, { bg = "button" })
  b.nyteText = NC:CreateText(b, text)
  b.nyteText:SetPoint("CENTER")
  NC:ApplyButtonStates(b)
  return b
end

local function build()
  local s = NC.style
  local pad, gap = s.pad, s.gap
  frame = CreateFrame("Frame", "NyteCoreTestFrame", UIParent)
  frame:SetSize(360, 300)
  frame:SetPoint("CENTER")
  frame:SetFrameStrata("DIALOG")
  frame:SetClampedToScreen(true)
  frame:SetMovable(true)
  frame:EnableMouse(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", frame.StartMoving)
  frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
  NC:StyleFrame(frame)
  tinsert(UISpecialFrames, "NyteCoreTestFrame") -- Escape closes it

  local title = NC:CreateText(frame, "Nyte UI style test  " .. NC:Color("textDim", "v" .. NC.release), "title")
  title:SetPoint("TOPLEFT", pad, -pad + 2)

  local close = previewButton(frame, "X", 22)
  close:SetPoint("TOPRIGHT", -8, -8)
  close:SetScript("OnClick", function() frame:Hide() end)

  -- color tokens
  local y = -40
  local section = NC:CreateText(frame, "Colors", "section", "accent")
  section:SetPoint("TOPLEFT", pad, y)
  y = y - 20
  local cols, size = 7, 16
  for i, name in ipairs(SWATCHES) do
    local col, row = (i - 1) % cols, math.floor((i - 1) / cols)
    local sw = CreateFrame("Frame", nil, frame)
    sw:SetSize(size, size)
    sw:SetPoint("TOPLEFT", pad + col * 47, y - row * 34)
    NC:StyleFrame(sw, { bg = name, border = "textDim" })
    local lbl = NC:CreateText(frame, name, 8, "textDim")
    lbl:SetPoint("TOP", sw, "BOTTOM", 0, -2)
  end
  y = y - 74

  -- buttons: hover and press them to see the states
  local sec2 = NC:CreateText(frame, "Buttons (hover / press)", "section", "accent")
  sec2:SetPoint("TOPLEFT", pad, y)
  y = y - 20
  local b1 = previewButton(frame, "Normal", 90)
  b1:SetPoint("TOPLEFT", pad, y)
  local b2 = previewButton(frame, "Selected", 90)
  b2:SetPoint("LEFT", b1, "RIGHT", gap, 0)
  b2.nyteSelected = true
  b2:NyteRefresh()
  b2:SetScript("OnClick", function(self) self.nyteSelected = not self.nyteSelected self:NyteRefresh() end)
  local b3 = previewButton(frame, "Disabled", 90)
  b3:SetPoint("LEFT", b2, "RIGHT", gap, 0)
  b3:Disable()
  b3:NyteRefresh()
  y = y - s.buttonHeight - 14

  -- icon + bar + text
  local sec3 = NC:CreateText(frame, "Icon, bar, text", "section", "accent")
  sec3:SetPoint("TOPLEFT", pad, y)
  y = y - 20
  local holder = CreateFrame("Frame", nil, frame)
  holder:SetSize(32, 32)
  holder:SetPoint("TOPLEFT", pad, y)
  local icon = holder:CreateTexture(nil, "ARTWORK")
  icon:SetTexture("Interface\\Icons\\Spell_Holy_HolyBolt")
  NC:StyleIcon(icon)

  local bar = CreateFrame("StatusBar", nil, frame)
  bar:SetSize(200, 18)
  bar:SetPoint("TOPLEFT", holder, "TOPRIGHT", 10, 0)
  bar:SetStatusBarTexture(NC:BarTexture())
  local r, g, b = NC:ClassColor("player")
  bar:SetStatusBarColor(r, g, b)
  bar:SetMinMaxValues(0, 100)
  bar:SetValue(72)
  NC:StyleFrame(bar, { bg = { r * 0.25, g * 0.25, b * 0.25, 1 } })
  local barText = NC:CreateText(bar, "Class color bar  72%", "small")
  barText:SetPoint("CENTER")

  local q = NC:CreateText(frame, "", "small")
  q:SetPoint("TOPLEFT", holder, "TOPRIGHT", 10, -22)
  local parts = {}
  for quality = 0, 5 do
    local qr, qg, qb = NC:QualityColor(quality)
    parts[#parts + 1] = string.format("|cff%02x%02x%02xQ%d|r", qr * 255, qg * 255, qb * 255, quality)
  end
  q:SetText("Quality: " .. table.concat(parts, " "))

  local dim = NC:CreateText(frame, "Dim note text, 10 pt. Drag to move, Esc to close.", "small", "textDim")
  dim:SetPoint("BOTTOMLEFT", pad, pad - 4)
  frame:Hide() -- new frames start shown; toggle() shows it
end

local function toggle()
  if not frame then build() end
  frame:SetShown(not frame:IsShown())
end
NC.ToggleTestFrame = toggle

SLASH_NYTECORETEST1 = "/nytetest"
SlashCmdList.NYTECORETEST = toggle
NC:RegisterCommand("test", toggle, "show the style test frame (/nytetest)")
