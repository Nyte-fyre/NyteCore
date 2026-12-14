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

  -- Only what differs from Style.lua. Themes never touch text, textDim, gold
  -- or unitBg. ok / warning / danger move only where the theme's own accent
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
      danger      = { 1, 0.25, 0.32, 1 }, -- a little pinker: further from this accent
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
    { id = "blue", name = "Blue", colors = {
      bg          = { 0.04, 0.055, 0.08, 0.96 },
      bgAlt       = { 0.08, 0.1, 0.13, 1 },
      button      = { 0.14, 0.18, 0.24, 1 },
      hover       = { 0.18, 0.28, 0.42, 1 },
      down        = { 0.14, 0.38, 0.74, 1 },
      selected    = { 0.14, 0.38, 0.74, 1 },
      disabled    = { 0.1, 0.12, 0.15, 1 },
      accent      = { 0.36, 0.66, 1, 1 },
      accentLight = { 0.64, 0.82, 1, 1 },
      mover       = { 0.14, 0.38, 0.74, 0.45 },
    } },
    { id = "teal", name = "Teal", colors = {
      bg          = { 0.035, 0.065, 0.07, 0.96 },
      bgAlt       = { 0.07, 0.11, 0.115, 1 },
      button      = { 0.13, 0.19, 0.2, 1 },
      hover       = { 0.14, 0.32, 0.33, 1 },
      down        = { 0.05, 0.46, 0.46, 1 },
      selected    = { 0.05, 0.46, 0.46, 1 },
      disabled    = { 0.09, 0.125, 0.13, 1 },
      accent      = { 0.2, 0.84, 0.82, 1 },
      accentLight = { 0.58, 0.95, 0.93, 1 },
      mover       = { 0.05, 0.46, 0.46, 0.45 },
    } },
    { id = "green", name = "Green", colors = {
      bg          = { 0.04, 0.06, 0.045, 0.96 },
      bgAlt       = { 0.08, 0.11, 0.085, 1 },
      button      = { 0.14, 0.19, 0.15, 1 },
      hover       = { 0.17, 0.32, 0.2, 1 },
      down        = { 0.12, 0.47, 0.22, 1 },
      selected    = { 0.12, 0.47, 0.22, 1 },
      disabled    = { 0.1, 0.125, 0.105, 1 },
      accent      = { 0.27, 0.82, 0.42, 1 },
      accentLight = { 0.58, 0.94, 0.66, 1 },
      mover       = { 0.12, 0.47, 0.22, 0.45 },
      ok          = { 0.80, 1, 0.45, 1 }, -- lime: the normal one is close to this accent
    } },
    { id = "pink", name = "Pink", colors = {
      bg          = { 0.07, 0.045, 0.06, 0.96 },
      bgAlt       = { 0.12, 0.09, 0.11, 1 },
      button      = { 0.21, 0.15, 0.19, 1 },
      hover       = { 0.37, 0.2, 0.31, 1 },
      down        = { 0.74, 0.22, 0.52, 1 },
      selected    = { 0.74, 0.22, 0.52, 1 },
      disabled    = { 0.14, 0.11, 0.13, 1 },
      accent      = { 1, 0.46, 0.76, 1 },
      accentLight = { 1, 0.72, 0.88, 1 },
      mover       = { 0.74, 0.22, 0.52, 0.45 },
    } },
    { id = "gold", name = "Gold", colors = {
      bg          = { 0.06, 0.055, 0.04, 0.96 },
      bgAlt       = { 0.11, 0.1, 0.08, 1 },
      button      = { 0.2, 0.18, 0.14, 1 },
      hover       = { 0.34, 0.28, 0.14, 1 },
      down        = { 0.56, 0.41, 0.06, 1 },
      selected    = { 0.56, 0.41, 0.06, 1 },
      disabled    = { 0.13, 0.12, 0.1, 1 },
      accent      = { 1, 0.82, 0.25, 1 },
      accentLight = { 1, 0.91, 0.6, 1 },
      mover       = { 0.56, 0.41, 0.06, 0.45 },
      warning     = { 1, 0.50, 0.12, 1 }, -- deeper orange: further from this accent
    } },
    { id = "ice", name = "Ice", colors = {
      bg          = { 0.05, 0.06, 0.075, 0.96 },
      bgAlt       = { 0.1, 0.115, 0.135, 1 },
      button      = { 0.18, 0.205, 0.24, 1 },
      hover       = { 0.27, 0.33, 0.39, 1 },
      down        = { 0.27, 0.44, 0.56, 1 },
      selected    = { 0.27, 0.44, 0.56, 1 },
      disabled    = { 0.12, 0.135, 0.15, 1 },
      accent      = { 0.7, 0.9, 1, 1 },
      accentLight = { 0.88, 0.97, 1, 1 },
      mover       = { 0.27, 0.44, 0.56, 0.45 },
    } },
    { id = "gray", name = "Gray", colors = {
      bg          = { 0.05, 0.05, 0.05, 0.96 },
      bgAlt       = { 0.1, 0.1, 0.1, 1 },
      button      = { 0.18, 0.18, 0.18, 1 },
      hover       = { 0.28, 0.28, 0.28, 1 },
      down        = { 0.42, 0.42, 0.42, 1 },
      selected    = { 0.42, 0.42, 0.42, 1 },
      disabled    = { 0.12, 0.12, 0.12, 1 },
      accent      = { 0.78, 0.78, 0.78, 1 },
      accentLight = { 0.95, 0.95, 0.95, 1 },
      mover       = { 0.42, 0.42, 0.42, 0.45 },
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
  -- The tab: one box per theme, drawn in that theme's own colors, two across
  ---------------------------------------------------------------------------
  local ROW_W, ROW_H, ROW_GAP = 276, 42, 8

  local function createRow(parent, theme)
    local row = CreateFrame("Button", nil, parent)
    row:SetSize(ROW_W, ROW_H)
    NC:StyleFrame(row, { bg = colorIn(theme, "bg") })
    row.name = NC:CreateText(row, theme.name, "section", colorIn(theme, "accent"))
    row.name:SetPoint("LEFT", 12, 6)
    row.note = NC:CreateText(row, "", "small", "textDim")
    row.note:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -2)
    local x = -12
    for _, token in ipairs({ "accentLight", "accent", "selected", "hover", "button" }) do
      local c = colorIn(theme, token)
      local sw = row:CreateTexture(nil, "ARTWORK")
      sw:SetTexture(FLAT)
      sw:SetVertexColor(c[1], c[2], c[3], 1)
      sw:SetSize(18, 18)
      sw:SetPoint("RIGHT", x, 0)
      x = x - 21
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
    for i, theme in ipairs(THEMES) do
      local row = createRow(parent, theme)
      local right = i % 2 == 0
      row:SetPoint("TOPLEFT", parent, "TOPLEFT", right and (ROW_W + ROW_GAP) or 0, y)
      if right or i == #THEMES then y = y - ROW_H - ROW_GAP end
    end
    y = y - 4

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
