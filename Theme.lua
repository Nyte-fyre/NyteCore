-- Theme.lua: color themes for the whole suite, and the "Themes" tab of the
-- Nyte UI window. A theme replaces some of NyteCore.style.colors; every addon
-- that styles through NyteCore (or reads those colors) follows it.
--
-- The choice is saved once for the account in the shared UI state
-- (global.nyteCoreUI.theme) and applied when the first addon's db loads,
-- before any addon draws. Picking another theme takes effect on reload:
-- frames already drawn keep their colors, so nothing is half repainted.
local copy = select(2, ...).NyteCoreCopy
copy.files[#copy.files + 1] = function(NC)
  local FLAT = "Interface\\Buttons\\WHITE8X8"
  local DEFAULT = "purple"

  -- Only what differs from Style.lua. Themes never touch text, textDim, ok,
  -- gold or unitBg. danger / warning move only where the theme's own accent
  -- would look the same.
  local THEMES = {
    { id = "purple", name = "Purple (default)", colors = {} },
    { id = "orange", name = "Orange", colors = {
      bg          = { 0.07, 0.055, 0.045, 0.96 },
      bgAlt       = { 0.12, 0.10, 0.09, 1 },
      button      = { 0.22, 0.18, 0.15, 1 },
      hover       = { 0.38, 0.26, 0.16, 1 },
      down        = { 0.75, 0.36, 0.08, 1 },
      selected    = { 0.75, 0.36, 0.08, 1 },
      disabled    = { 0.14, 0.12, 0.11, 1 },
      accent      = { 1, 0.54, 0.14, 1 },
      accentLight = { 1, 0.74, 0.46, 1 },
      mover       = { 0.75, 0.36, 0.08, 0.45 },
      warning     = { 1, 0.90, 0.30, 1 }, -- yellow: the normal one is this accent
    } },
    { id = "redblack", name = "Red & Black", colors = {
      bg          = { 0.02, 0.02, 0.02, 0.97 },
      bgAlt       = { 0.08, 0.07, 0.07, 1 },
      button      = { 0.15, 0.13, 0.13, 1 },
      hover       = { 0.32, 0.12, 0.13, 1 },
      down        = { 0.62, 0.07, 0.11, 1 },
      selected    = { 0.62, 0.07, 0.11, 1 },
      disabled    = { 0.09, 0.08, 0.08, 1 },
      accent      = { 0.92, 0.18, 0.23, 1 },
      accentLight = { 1, 0.50, 0.52, 1 },
      mover       = { 0.62, 0.07, 0.11, 0.45 },
      danger      = { 1, 0.62, 0.50, 1 }, -- lighter: the normal one is this accent
    } },
  }
  local byId = {}
  for _, t in ipairs(THEMES) do byId[t.id] = t end

  -- the untouched Style.lua values, so any theme starts from the same place
  local baseColors, baseHex = {}, {}
  for k, c in pairs(NC.style.colors) do baseColors[k] = { c[1], c[2], c[3], c[4] } end
  for k, h in pairs(NC.style.hex) do baseHex[k] = h end

  local active = DEFAULT -- what is on screen this session

  local function colorIn(theme, token) return theme.colors[token] or baseColors[token] end

  -- Writes into the existing color tables: addons may hold on to them.
  local function apply(id)
    local theme = byId[id] or byId[DEFAULT]
    active = theme.id
    for token in pairs(baseColors) do
      local from, to = colorIn(theme, token), NC.style.colors[token]
      to[1], to[2], to[3], to[4] = from[1], from[2], from[3], from[4]
    end
    for token, hex in pairs(baseHex) do
      NC.style.hex[token] = nil -- so Hex() computes it
      NC.style.hex[token] = theme.colors[token] and NC:Hex(token) or hex
    end
    NC.PREFIX = NC:Color("accent", "Nyte UI") .. ": "
  end

  -- Called when the shared UI state has been read (DB.lua). A theme this
  -- build doesn't know shows as the default; the saved name is kept.
  function NC.ApplySavedTheme() apply(NC.ui and NC.ui.theme) end

  -- { { id, name }, ... } in display order
  function NC:GetThemes()
    local out = {}
    for i, t in ipairs(THEMES) do out[i] = { id = t.id, name = t.name } end
    return out
  end

  -- active theme id, chosen theme id (they differ until the next reload)
  function NC:GetTheme()
    local picked = NC.ui and NC.ui.theme
    return active, byId[picked] and picked or DEFAULT
  end

  -- Saves the choice for every Nyte addon; shows after a reload.
  function NC:SetTheme(id)
    if not byId[id] then return false, "unknown theme '" .. tostring(id) .. "'" end
    NC.ui.theme = id
    NC:RefreshSettings()
    return true
  end

  ---------------------------------------------------------------------------
  -- The tab: one row per theme, drawn in that theme's own colors
  ---------------------------------------------------------------------------
  local ROW_W, ROW_H = 420, 44

  local function createRow(parent, theme)
    local row = CreateFrame("Button", nil, parent)
    row:SetSize(ROW_W, ROW_H)
    NC:StyleFrame(row, { bg = colorIn(theme, "bg") })
    row.name = NC:CreateText(row, theme.name, "section", colorIn(theme, "accent"))
    row.name:SetPoint("LEFT", 12, 0)
    row.note = NC:CreateText(row, "", "small", "textDim")
    row.note:SetPoint("LEFT", row.name, "RIGHT", 10, 0)
    local x = -12
    for _, token in ipairs({ "accentLight", "accent", "selected", "hover", "button" }) do
      local c = colorIn(theme, token)
      local sw = row:CreateTexture(nil, "ARTWORK")
      sw:SetTexture(FLAT)
      sw:SetVertexColor(c[1], c[2], c[3], 1)
      sw:SetSize(22, 22)
      sw:SetPoint("RIGHT", x, 0)
      x = x - 26
    end
    row.Refresh = function(self)
      local now, picked = NC:GetTheme()
      local on = picked == theme.id
      NC:SetBorderColor(self, (on or self.over) and colorIn(theme, on and "accent" or "hover") or "border")
      self.note:SetText(on and (now == picked and "in use" or "after reload") or (now == theme.id and "in use now" or ""))
    end
    row:SetScript("OnEnter", function(self) self.over = true self:Refresh() end)
    row:SetScript("OnLeave", function(self) self.over = false self:Refresh() end)
    row:SetScript("OnClick", function() NC:SetTheme(theme.id) end)
    row:Refresh()
    return row
  end

  local function build(parent)
    local y = 0
    local function place(w, gap)
      w:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y)
      y = y - (w:GetHeight() or 20) - (gap or NC.style.gap)
      return w
    end
    place(NC:CreateHeader(parent, "Theme for every Nyte addon", 560))
    for _, theme in ipairs(THEMES) do place(createRow(parent, theme)) end
    y = y - 6

    local reload = NC:CreateButton(parent, "Reload now", function() ReloadUI() end, 120)
    place(reload)
    local hint = NC:CreateText(parent, "", "small")
    hint:SetPoint("LEFT", reload, "RIGHT", 10, 0)
    reload.Refresh = function(self)
      local now, picked = NC:GetTheme()
      self:SetEnabled(now ~= picked)
      self:NyteRefresh()
      hint:SetText(now ~= picked and "Reload the game's interface to see the new theme." or "")
    end
    reload:Refresh()
    y = y - 6

    local note = NC:CreateText(parent,
      "The theme is shared by all your characters and every Nyte addon. Colors with a meaning of their own "
      .. "(health bars, classes, item quality) stay the same in every theme.", "small", "textDim")
    note:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y)
    note:SetWidth(560)
    return -y + 40
  end

  -- Called by NewDB, like the Profiles tab: without a db there is nowhere to
  -- save the choice.
  function NC.EnsureThemesModule()
    if NC.modules and NC.modules.themes then return end
    NC:RegisterModule("themes", { title = "Themes", order = 890, build = build })
  end
  if #NC.dbOrder > 0 then NC.EnsureThemesModule() end
end
