-- Test.lua: /nytetest shows a preview of every style token and helper so
-- the look can be checked in game. Plain (non-secure) frames only.
local copy = select(2, ...).NyteCoreCopy
copy.files[#copy.files + 1] = function(NC)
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
    frame:EnableMouse(true)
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

    local dim = NC:CreateText(frame, "Dim note text, 10 pt. /nyte unlock to move it, Esc to close.", "small", "textDim")
    dim:SetPoint("BOTTOMLEFT", pad, pad - 4)
    frame:Hide() -- new frames start shown; toggle() shows it
    -- /nyte unlock moves it; its position is saved per profile
    -- saved in the first Nyte addon's db (the session only if there is none)
    NC:RegisterMover(frame, "nytecore-test", { "CENTER", 0, 0 }, "Nyte UI style test", NC.dbOrder[1] or false)
  end

  local function toggle()
    if not frame then build() end
    frame:SetShown(not frame:IsShown())
  end
  NC.ToggleTestFrame = toggle

  ---------------------------------------------------------------------------
  -- /nyte demo: a dummy settings module that uses every widget. Its values
  -- are kept for this session only.
  ---------------------------------------------------------------------------
  local ANCHORS = { "TOPLEFT", "TOP", "TOPRIGHT", "LEFT", "CENTER", "RIGHT", "BOTTOMLEFT",
    "BOTTOM", "BOTTOMRIGHT", "Extra 1", "Extra 2", "Extra 3", "Extra 4", "Extra 5" }

  -- demo values live only for this session (NyteCore saves nothing itself)
  local demo = {
    enabled = true, compact = false, scale = 1, alpha = 0.8, spacing = 4,
    mode = "column", anchor = "TOPLEFT", name = "Nyte", note = "",
    color = { 0.55, 0.49, 1 }, glow = { 1, 0.82, 0.25, 0.6 },
  }

  local function buildDemo(parent)
    local function get(k) return function() return demo[k] end end
    local function set(k) return function(v) demo[k] = v end end
    local left = {
      NC:CreateHeader(parent, "Toggles", 260),
      NC:CreateCheck(parent, "Enabled", get("enabled"), set("enabled")),
      NC:CreateCheck(parent, "Compact layout", get("compact"), set("compact")),
      NC:CreateHeader(parent, "Sliders (Shift + wheel steps)", 260),
      NC:CreateSlider(parent, "Scale", 0.5, 2, 0.05, get("scale"), set("scale"), 250),
      NC:CreateSlider(parent, "Opacity", 0, 1, 0.1, get("alpha"), set("alpha"), 250),
      NC:CreateSlider(parent, "Spacing", 0, 20, 1, get("spacing"), set("spacing"), 250),
      NC:CreateHeader(parent, "Buttons", 260),
    }
    local y = NC:StackWidgets(parent, left, 0, 0)
    local b1 = NC:CreateButton(parent, "Print values", function()
      NC:Print(string.format("enabled=%s scale=%s mode=%s anchor=%s name=%s",
        tostring(demo.enabled), tostring(demo.scale), demo.mode, demo.anchor, demo.name))
    end)
    b1:SetPoint("TOPLEFT", 0, y)
    local b2 = NC:CreateButton(parent, "Disabled")
    b2:SetPoint("LEFT", b1, "RIGHT", 6, 0)
    b2:Disable()
    b2:NyteRefresh()

    local right = {
      NC:CreateHeader(parent, "Choices", 270),
      NC:CreateDropdown(parent, "Layout", function()
        return { { "column", "Column" }, { "row", "Row" }, { "grid", "Grid" } }
      end, get("mode"), set("mode"), 270),
      NC:CreateDropdown(parent, "Anchor (scrolls)", function() return ANCHORS end, get("anchor"), set("anchor"), 270),
      NC:CreateHeader(parent, "Text", 270),
      NC:CreateEditBox(parent, "Name", get("name"), set("name"), 270),
      NC:CreateEditBox(parent, "Note", get("note"), set("note"), 270),
      NC:CreateHeader(parent, "Colors", 270),
      NC:CreateColorSwatch(parent, "Accent",
        function() return demo.color[1], demo.color[2], demo.color[3] end,
        function(r, g, b) demo.color = { r, g, b } end, 270),
      NC:CreateColorSwatch(parent, "Glow (with alpha)",
        function() return demo.glow[1], demo.glow[2], demo.glow[3], demo.glow[4] end,
        function(r, g, b, a) demo.glow = { r, g, b, a } end, 270),
    }
    NC:StackWidgets(parent, right, 290, 0)

    -- tall filler so the page scrolls
    local tall = NC:CreateText(parent, "Bottom of the demo page: if you can read this by scrolling, scrolling works.", "small", "textDim")
    tall:SetPoint("TOPLEFT", 0, -620)
  end

  NC:RegisterCommand("demo", function()
    NC:RegisterModule("nytecore-demo", { title = "Widget demo", order = 999, build = buildDemo })
    NC:OpenSettings("nytecore-demo")
  end, "add the widget demo tab and open it")
  NC.BuildDemo = buildDemo

  SLASH_NYTECORETEST1 = "/nytetest"
  SlashCmdList.NYTECORETEST = toggle
  NC:RegisterCommand("test", toggle, "show the style test frame (/nytetest)")
end
