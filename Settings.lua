-- Settings.lua: the shared "Nyte UI" window. Each Nyte addon registers a
-- module and gets a tab (the last argument is the addon's db from NewDB):
--   NyteCore:RegisterModule("bags", { title = "Bags", order = 20,
--     build = function(parent) ... end,   -- called once, the first time the tab opens
--     refresh = function(parent) end }, db) -- optional, every time the tab is shown
-- build may return the content height; otherwise it is measured. Pages
-- scroll when taller than the window. Every widget's :Refresh() is called
-- when its tab is shown, so values stay current after a profile switch.
-- The window is resizable (corner grip; right-click the grip for the default
-- size). Pages are laid out for the default width, which is also the
-- minimum; content is as wide as the window, so a page can anchor to it.
--
-- Like the Nyte Frames window, it won't open in combat and closes when
-- combat starts (modules may touch secure frames from their settings).
local copy = select(2, ...).NyteCoreCopy
copy.files[#copy.files + 1] = function(NC)
  local WIDTH, HEIGHT = 600, 480 -- default size; WIDTH is also the minimum
  local MIN_HEIGHT = 300
  local TAB_Y = -40
  local pageTop = -72 -- moves down when the tabs need more than one row

  local modules, moduleOrder = {}, {}
  local window, current
  NC.modules = modules

  local function winWidth()
    local w = window and window:GetWidth()
    return type(w) == "number" and w > 0 and w or WIDTH
  end

  local function contentWidth() return winWidth() - NC.style.pad * 2 - 10 end

  local function placeScroll(page)
    local pad = NC.style.pad
    page.scroll:ClearAllPoints()
    page.scroll:SetPoint("TOPLEFT", window, "TOPLEFT", pad, pageTop)
    page.scroll:SetPoint("BOTTOMRIGHT", window, "BOTTOMRIGHT", -pad - 10, pad)
  end

  local function sortedModules()
    local list = {}
    for _, id in ipairs(moduleOrder) do list[#list + 1] = modules[id] end
    table.sort(list, function(a, b)
      if a.order ~= b.order then return a.order < b.order end
      return a.seq < b.seq
    end)
    return list
  end

  ---------------------------------------------------------------------------
  -- Pages
  ---------------------------------------------------------------------------
  -- calls :Refresh() on every widget under frame
  local function refreshTree(frame, depth)
    if depth > 12 or not frame.GetChildren then return end
    for _, child in ipairs({ frame:GetChildren() }) do
      if child.Refresh and child ~= frame then pcall(child.Refresh, child) end
      refreshTree(child, depth + 1)
    end
  end

  -- lowest bottom edge of anything placed on content, as a height
  local function measure(content)
    local top = content:GetTop()
    if type(top) ~= "number" then return nil end
    local low = top
    local function scan(...)
      for i = 1, select("#", ...) do
        local r = select(i, ...)
        if r and r.IsShown and r:IsShown() and r.GetBottom then
          local b = r:GetBottom()
          if type(b) == "number" and b < low then low = b end
        end
      end
    end
    scan(content:GetChildren())
    scan(content:GetRegions())
    return top - low + NC.style.pad
  end

  local function updateScroll(page)
    local viewH = page.scroll:GetHeight() or 0
    local h = page.fixedHeight or measure(page.content) or viewH
    page.content:SetHeight(math.max(h, 1))
    local range = math.max(0, h - viewH)
    page.range = range
    page.bar:SetMinMaxValues(0, range)
    page.bar:SetShown(range > 0)
    if (page.offset or 0) > range then page.offset = range end
    page.bar:SetValue(page.offset or 0)
    page.scroll:SetVerticalScroll(page.offset or 0)
  end

  local function buildPage(mod)
    local s = NC.style
    local page = {}
    local scroll = CreateFrame("ScrollFrame", nil, window)
    page.scroll = scroll
    placeScroll(page)

    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(contentWidth(), 1)
    scroll:SetScrollChild(content)
    page.content = content

    -- slim scroll bar (a Slider gives thumb dragging for free)
    local bar = CreateFrame("Slider", nil, window)
    bar:SetOrientation("VERTICAL")
    bar:SetWidth(6)
    bar:SetPoint("TOPLEFT", scroll, "TOPRIGHT", 4, 0)
    bar:SetPoint("BOTTOMLEFT", scroll, "BOTTOMRIGHT", 4, 0)
    NC:StyleFrame(bar, { bg = "bgAlt", border = false })
    bar:SetThumbTexture("Interface\\Buttons\\WHITE8X8")
    local thumb = bar:GetThumbTexture()
    if thumb then
      thumb:SetSize(6, 40)
      thumb:SetVertexColor(unpack(s.colors.accent))
    end
    bar:SetValueStep(1)
    bar:SetScript("OnValueChanged", function(_, v)
      page.offset = v or 0
      scroll:SetVerticalScroll(page.offset)
    end)
    page.bar = bar

    local function scrollBy(delta)
      local v = math.max(0, math.min(page.range or 0, (page.offset or 0) - delta * 40))
      page.offset = v
      bar:SetValue(v)
      scroll:SetVerticalScroll(v)
    end
    content.nyteScrollBy = scrollBy
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(_, delta) scrollBy(delta) end)

    local ok, h = pcall(mod.build, content)
    if not ok then
      NC:Error("settings " .. mod.id, h)
      local err = NC:CreateText(content, "This page failed to build:\n" .. tostring(h), nil, "danger")
      err:SetPoint("TOPLEFT")
      err:SetWidth(content:GetWidth() or 500)
    elseif type(h) == "number" then
      page.fixedHeight = h
    end
    return page
  end

  ---------------------------------------------------------------------------
  -- Window
  ---------------------------------------------------------------------------
  local function layoutTabs()
    local x, y = NC.style.pad, TAB_Y
    local right = winWidth() - NC.style.pad
    for _, mod in ipairs(sortedModules()) do
      if not mod.tab then
        mod.tab = NC:CreateButton(window, mod.title, function() NC:OpenSettings(mod.id) end)
      end
      local w = mod.tab:GetWidth() or 80
      if x + w > right and x > NC.style.pad then -- wrap: modules past the edge drop a row
        x, y = NC.style.pad, y - NC.style.buttonHeight - 4
      end
      mod.tab:ClearAllPoints()
      mod.tab:SetPoint("TOPLEFT", window, "TOPLEFT", x, y)
      x = x + w + 4
    end
    -- pages start under the last tab row
    pageTop = y - NC.style.buttonHeight - 10
    for _, mod in pairs(modules) do
      if mod.page then placeScroll(mod.page) end
    end
    window.empty:SetShown(#moduleOrder == 0)
  end

  -- The window changed size: tabs re-wrap, pages get the new width.
  local function relayout()
    layoutTabs()
    local w = contentWidth()
    for _, mod in pairs(modules) do
      if mod.page then mod.page.content:SetWidth(w) end
    end
    local mod = current and modules[current]
    if mod and mod.page then updateScroll(mod.page) end
  end

  local function build()
    window = NC:CreatePanel(UIParent, "NyteCoreSettings")
    window:SetSize(WIDTH, HEIGHT)
    -- last spot, from the shared UI state (kept in the Nyte addons' dbs)
    local st = NC.ui and NC.ui.settings
    if st and type(st.x) == "number" and type(st.y) == "number" then
      window:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", st.x, st.y)
    else
      window:SetPoint("TOP", UIParent, "TOP", 0, -120)
    end
    window:SetFrameStrata("DIALOG")
    window:SetClampedToScreen(true)
    window:SetMovable(true)
    window:EnableMouse(true)
    window:RegisterForDrag("LeftButton")
    window:SetScript("OnDragStart", window.StartMoving)
    window:SetScript("OnDragStop", function(self)
      self:StopMovingOrSizing()
      -- keep it pinned by the top-left corner (WoW re-anchors to its own pick)
      local l, t = self:GetLeft(), self:GetTop()
      if l and t then
        self:ClearAllPoints()
        self:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", l, t)
        if NC.ui then
          NC.ui.settings = NC.ui.settings or {}
          NC.ui.settings.x, NC.ui.settings.y = math.floor(l + 0.5), math.floor(t + 0.5)
        end
      end
    end)
    window:SetScript("OnHide", function() NC.CloseDropdowns() end)
    NC:AddResizeGrip(window, {
      minW = WIDTH, minH = MIN_HEIGHT, defaultW = WIDTH, defaultH = HEIGHT,
      onResize = relayout,
      onDone = function(w, h)
        if not NC.ui then return end
        NC.ui.settings = NC.ui.settings or {}
        local saved = NC.ui.settings
        saved.w, saved.h = w, h
        local l, t = window:GetLeft(), window:GetTop()
        if l and t then saved.x, saved.y = math.floor(l + 0.5), math.floor(t + 0.5) end
      end,
    })
    tinsert(UISpecialFrames, "NyteCoreSettings") -- Escape closes it

    local title = NC:CreateText(window, "Nyte UI  " .. NC:Color("textDim", "v" .. NC.release), "title")
    title:SetPoint("TOPLEFT", NC.style.pad, -12)
    local close = NC:CreateButton(window, "X", function() window:Hide() end, 22)
    close:SetPoint("TOPRIGHT", -8, -8)

    window.empty = NC:CreateText(window,
      "No Nyte addons have registered a settings page yet.\nType /nyte demo to see the widget demo.", nil, "textDim")
    window.empty:SetPoint("TOPLEFT", NC.style.pad, pageTop)
    -- last size (NyteSetSize keeps it on the screen and lays out the tabs)
    window:NyteSetSize(st and st.w or WIDTH, st and st.h or HEIGHT)
    window:Hide()
  end

  local function showPage(id)
    local mod = modules[id]
    if not mod then return end
    current = id
    if NC.ui then
      NC.ui.settings = NC.ui.settings or {}
      NC.ui.settings.tab = id
    end
    for _, m in ipairs(sortedModules()) do
      if m.page then
        m.page.scroll:SetShown(m.id == id)
        m.page.bar:SetShown(m.id == id and (m.page.range or 0) > 0)
      end
      if m.tab then
        m.tab.nyteSelected = (m.id == id)
        m.tab:NyteRefresh()
      end
    end
    if not mod.page then mod.page = buildPage(mod) end
    mod.page.scroll:Show()
    refreshTree(mod.page.content, 0)
    if mod.refresh then
      local ok, err = pcall(mod.refresh, mod.page.content)
      if not ok then NC:Error("settings refresh " .. id, err) end
    end
    updateScroll(mod.page)
  end

  -- Opens the window, on module id if given (else the last one shown, else
  -- the first). Refused in combat.
  function NC:OpenSettings(id)
    if NC.InCombat() then
      NC:Print("settings open after combat.")
      return false
    end
    if not window then build() end
    window:Show()
    if id and not modules[id] then id = nil end
    id = id or (current and modules[current] and current)
    local lastTab = NC.ui and NC.ui.settings and NC.ui.settings.tab
    if not id and lastTab and modules[lastTab] then id = lastTab end
    if not id then
      local first = sortedModules()[1]
      id = first and first.id
    end
    if id then showPage(id) end
    return true
  end

  function NC:CloseSettings()
    if window then window:Hide() end
  end

  function NC:ToggleSettings()
    if window and window:IsShown() then window:Hide() else NC:OpenSettings() end
  end

  -- Re-reads every widget on the open page (call after a profile switch).
  function NC:RefreshSettings()
    if window and window:IsShown() and current then showPage(current) end
  end

  ---------------------------------------------------------------------------
  -- RegisterModule(id, { title, build, refresh?, order? }, ownerDb) -> true | false, err
  -- ownerDb: the db from NewDB (or its addon name) of the addon the tab
  -- belongs to; module.db is where its page keeps anything it saves.
  ---------------------------------------------------------------------------
  local seq = 0
  function NC:RegisterModule(id, opts, owner)
    if type(id) ~= "string" or id == "" then return false, "module id must be a string" end
    if type(opts) ~= "table" or type(opts.build) ~= "function" then
      return false, "module '" .. id .. "' needs a build function"
    end
    local existing = modules[id]
    if existing then
      -- same addon reloading its definition before the page was built: take it
      if existing.page then return false, "module '" .. id .. "' is already registered" end
      existing.title = tostring(opts.title or id)
      existing.build, existing.refresh = opts.build, opts.refresh
      existing.order = tonumber(opts.order) or existing.order
      existing.owner = owner or opts.db or existing.owner
      if existing.tab then existing.tab:SetLabel(existing.title) end
      return true
    end
    seq = seq + 1
    modules[id] = {
      id = id, title = tostring(opts.title or id), build = opts.build, refresh = opts.refresh,
      order = tonumber(opts.order) or 100, seq = seq, owner = owner or opts.db,
    }
    moduleOrder[#moduleOrder + 1] = id
    if window then layoutTabs() end
    return true
  end

  NC:On("PLAYER_REGEN_DISABLED", function()
    if window and window:IsShown() then window:Hide() end
  end)

  NC:RegisterCommand("default", function() NC:ToggleSettings() end) -- plain /nyte
  NC:RegisterCommand("settings", function() NC:ToggleSettings() end, "open the Nyte UI settings window (same as /nyte)")
end
