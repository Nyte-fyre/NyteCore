-- Mover.lua: one unlock / drag / snap / reset system for every Nyte frame.
--
--   NyteCore:RegisterMover(frame, id, defaultPoint, label, ownerDb)
--   NyteCore:SetMoversUnlocked(true | false)
--   NyteCore:ResetMover(id)
--
-- defaultPoint is a SetPoint argument list:
--   { "TOPLEFT", UIParent, "TOPLEFT", 20, -20 }  (relativeTo may be a frame,
--   a global frame name or nil for UIParent)   or the short form { "CENTER", x, y }.
--
-- While unlocked every registered frame gets a plain (non-secure) overlay:
-- drag it, arrow keys nudge it (Shift = 10 px), right-click resets it. It
-- snaps to the grid and to other frames' edges and centers. Positions are
-- saved per profile of the owning addon (its db: profile.nyteMovers[id]) as CENTER offsets from
-- UIParent and applied to the real frame out of combat, so secure frames
-- are safe. Unlocking is refused in combat and combat start locks again.
--
-- Once registered, NyteCore owns the frame's position: the addon should not
-- SetPoint it again. After rebuilding a frame, call NyteCore:ApplyMover(id).
local copy = select(2, ...).NyteCoreCopy
copy.files[#copy.files + 1] = function(NC)
  local FLAT = "Interface\\Buttons\\WHITE8X8"
  local MIN_W, MIN_H = 40, 20

  local movers, moverOrder = {}, {}
  local selected, panel, grid
  local callbacks = {}
  NC.movers = movers
  NC.moversUnlocked = false

  local function round(v) return math.floor(v + 0.5) end

  -- A mover's position lives in the db of the addon that registered it
  -- (profile.nyteMovers[id]), so it follows that addon's profile. Movers
  -- registered without an owner keep their position for this session only.
  local sessionPositions = {}

  local function ownerDb(m)
    local o = m.owner
    if type(o) == "string" then o = NC.dbs[o] end
    if type(o) == "table" and o.ready and type(o.profile) == "table" then return o end
    return nil
  end

  -- Reads don't add anything to the owner's profile; only a save does.
  local function store(m, forWrite)
    local db = ownerDb(m)
    if not db then return sessionPositions end
    local p = db.profile
    if type(p.nyteMovers) ~= "table" then
      if not forWrite then return {} end
      p.nyteMovers = {}
    end
    return p.nyteMovers
  end

  local function options()
    local ui = NC.ui
    if not ui then return NC.UI_DEFAULTS.moverOptions end
    if type(ui.moverOptions) ~= "table" then ui.moverOptions = {} end
    return ui.moverOptions
  end

  ---------------------------------------------------------------------------
  -- Snap (pure Lua): rectangles are center offsets from the screen center.
  ---------------------------------------------------------------------------
  local Snap = {}
  NC.Snap = Snap

  function Snap.Rect(cx, cy, w, h)
    return { l = cx - w / 2, r = cx + w / 2, b = cy - h / 2, t = cy + h / 2, cx = cx, cy = cy, w = w, h = h }
  end

  local function bestShift(mine, theirs, threshold)
    local best
    for _, m in ipairs(mine) do
      for _, t in ipairs(theirs) do
        local d = t - m
        if math.abs(d) <= threshold and (not best or math.abs(d) < math.abs(best)) then best = d end
      end
    end
    return best
  end

  -- Returns the snapped center x, y (whole pixels). Element snap (edges and
  -- centers of others within threshold) wins over the grid on each axis.
  function Snap.Compute(rect, others, opts)
    opts = opts or {}
    local threshold = opts.threshold or 6
    local dx, dy
    if opts.snapElements then
      local xs, ys = {}, {}
      for _, o in ipairs(others or {}) do
        xs[#xs + 1] = o.l xs[#xs + 1] = o.r xs[#xs + 1] = o.cx
        ys[#ys + 1] = o.b ys[#ys + 1] = o.t ys[#ys + 1] = o.cy
      end
      dx = bestShift({ rect.l, rect.r, rect.cx }, xs, threshold)
      dy = bestShift({ rect.b, rect.t, rect.cy }, ys, threshold)
    end
    local g = opts.grid or 0
    if opts.snapGrid and g > 0 then
      if not dx then dx = round(rect.l / g) * g - rect.l end
      if not dy then dy = round(rect.b / g) * g - rect.b end
    end
    return round(rect.cx + (dx or 0)), round(rect.cy + (dy or 0))
  end

  ---------------------------------------------------------------------------
  -- Geometry
  ---------------------------------------------------------------------------
  local function scales(frame)
    local us = UIParent:GetEffectiveScale() or 1
    local fs = (frame.GetEffectiveScale and frame:GetEffectiveScale()) or us
    if type(us) ~= "number" or us <= 0 then us = 1 end
    if type(fs) ~= "number" or fs <= 0 then fs = us end
    return fs, us
  end

  -- frame size in UIParent units
  local function sizeOf(m)
    local f = m.frame
    local fs, us = scales(f)
    local w, h = f:GetWidth(), f:GetHeight()
    w = (type(w) == "number" and w or 0) * fs / us
    h = (type(h) == "number" and h or 0) * fs / us
    return math.max(MIN_W, w), math.max(MIN_H, h)
  end

  local function normalizeDefault(def)
    if type(def) ~= "table" then def = { "CENTER" } end
    local point = def[1] or "CENTER"
    if type(def[2]) == "number" then
      return { point, UIParent, point, def[2], def[3] or 0 }
    end
    local rel = def[2]
    if type(rel) == "string" then rel = _G[rel] end
    return { point, rel or UIParent, def[3] or point, def[4] or 0, def[5] or 0 }
  end

  local function placeFrame(m)
    local f = m.frame
    local pos = store(m)[m.id]
    NC:AfterCombat(function()
      f:ClearAllPoints()
      if type(pos) == "table" and type(pos.x) == "number" and type(pos.y) == "number" then
        local fs, us = scales(f)
        f:SetPoint("CENTER", UIParent, "CENTER", pos.x * us / fs, pos.y * us / fs)
      else
        local d = m.default
        f:SetPoint(d[1], d[2], d[3], d[4], d[5])
      end
    end, "mover:" .. m.id)
  end

  local function placeOverlay(m)
    local o = m.overlay
    if not o then return end
    local w, h = sizeOf(m)
    o:ClearAllPoints()
    o:SetSize(w, h)
    local pos = store(m)[m.id]
    if type(pos) == "table" and type(pos.x) == "number" then
      o:SetPoint("CENTER", UIParent, "CENTER", pos.x, pos.y)
    else
      o:SetPoint("CENTER", m.frame, "CENTER", 0, 0)
    end
  end

  -- overlay center as an offset from the screen center (UIParent units)
  local function overlayOffset(o)
    local cx, cy = o:GetCenter()
    local ux, uy = UIParent:GetCenter()
    if not (cx and ux) then return 0, 0 end
    return cx - ux, cy - uy
  end

  local function rectOf(o)
    local x, y = overlayOffset(o)
    return Snap.Rect(x, y, o:GetWidth() or MIN_W, o:GetHeight() or MIN_H)
  end

  ---------------------------------------------------------------------------
  -- Overlays
  ---------------------------------------------------------------------------
  local updatePanel

  local function paint(m)
    local o = m.overlay
    if not o then return end
    local edge = (m == selected) and "accentLight" or (o.hover and "accent" or "border")
    NC:SetBorderColor(o, edge)
  end

  local function selectMover(m)
    local prev = selected
    selected = m
    if prev and prev.overlay then
      paint(prev)
      pcall(prev.overlay.EnableKeyboard, prev.overlay, false)
    end
    if m and m.overlay then
      paint(m)
      pcall(m.overlay.EnableKeyboard, m.overlay, true)
      pcall(m.overlay.SetPropagateKeyboardInput, m.overlay, true)
    end
    if updatePanel then updatePanel() end
  end

  -- Saves center offset x, y for m and moves the frame there.
  local function commit(m, x, y)
    store(m, true)[m.id] = { x = round(x), y = round(y) }
    placeOverlay(m)
    placeFrame(m)
    if updatePanel then updatePanel() end
  end

  local function dropped(m)
    local o = m.overlay
    local others = {}
    for _, id in ipairs(moverOrder) do
      local other = movers[id]
      if other ~= m and other.overlay and other.overlay:IsShown() then others[#others + 1] = rectOf(other.overlay) end
    end
    local opt = options()
    local x, y = overlayOffset(o)
    local nx, ny = Snap.Compute(Snap.Rect(x, y, o:GetWidth() or MIN_W, o:GetHeight() or MIN_H), others, {
      threshold = 6, grid = opt.grid, snapGrid = opt.showGrid and opt.snapGrid, snapElements = opt.snap,
    })
    commit(m, nx, ny)
  end

  local function nudge(dx, dy)
    local m = selected
    if not m or not m.overlay then return end
    local x, y = overlayOffset(m.overlay)
    commit(m, x + dx, y + dy)
  end

  local ARROWS = { LEFT = { -1, 0 }, RIGHT = { 1, 0 }, UP = { 0, 1 }, DOWN = { 0, -1 } }

  local function createOverlay(m)
    local o = CreateFrame("Frame", nil, UIParent)
    o:SetFrameStrata("FULLSCREEN") -- above the frames it covers
    o:SetMovable(true)
    o:SetClampedToScreen(true)
    o:EnableMouse(true)
    o:RegisterForDrag("LeftButton")
    NC:StyleFrame(o, { bg = "mover", border = "border" })
    o.text = NC:CreateText(o, m.label, "small")
    o.text:SetPoint("CENTER")
    o.text:SetJustifyH("CENTER")
    o:SetScript("OnEnter", function(self) self.hover = true paint(m) end)
    o:SetScript("OnLeave", function(self) self.hover = false paint(m) end)
    o:SetScript("OnMouseDown", function(_, button)
      if button == "RightButton" then
        NC:ResetMover(m.id)
      else
        selectMover(m)
      end
    end)
    o:SetScript("OnDragStart", function(self)
      selectMover(m)
      self:StartMoving()
    end)
    o:SetScript("OnDragStop", function(self)
      self:StopMovingOrSizing()
      dropped(m)
    end)
    o:SetScript("OnKeyDown", function(self, key)
      local a = ARROWS[key]
      if a then
        pcall(self.SetPropagateKeyboardInput, self, false)
        local step = (IsShiftKeyDown and IsShiftKeyDown()) and 10 or 1
        nudge(a[1] * step, a[2] * step)
      else
        pcall(self.SetPropagateKeyboardInput, self, true)
      end
    end)
    o:Hide()
    m.overlay = o
    return o
  end

  ---------------------------------------------------------------------------
  -- Grid
  ---------------------------------------------------------------------------
  local function updateGrid()
    local opt = options()
    if not (NC.moversUnlocked and opt.showGrid) then
      if grid then grid:Hide() end
      return
    end
    if not grid then
      grid = CreateFrame("Frame", nil, UIParent)
      grid:SetAllPoints(UIParent)
      grid:SetFrameStrata("BACKGROUND")
      grid.lines = {}
    end
    for _, t in ipairs(grid.lines) do t:Hide() end
    local n = 0
    local a = NC.style.colors.accent
    local function line(vertical, offset, center)
      n = n + 1
      local t = grid.lines[n]
      if not t then
        t = grid:CreateTexture(nil, "BACKGROUND")
        t:SetTexture(FLAT)
        grid.lines[n] = t
      end
      t:ClearAllPoints()
      if vertical then
        t:SetPoint("TOP", grid, "TOP", offset, 0)
        t:SetPoint("BOTTOM", grid, "BOTTOM", offset, 0)
        t:SetWidth(1)
      else
        t:SetPoint("LEFT", grid, "LEFT", 0, offset)
        t:SetPoint("RIGHT", grid, "RIGHT", 0, offset)
        t:SetHeight(1)
      end
      if center then t:SetVertexColor(a[1], a[2], a[3], 0.6) else t:SetVertexColor(1, 1, 1, 0.1) end
      t:Show()
    end
    local g = math.max(4, opt.grid or 16)
    local hw, hh = (UIParent:GetWidth() or 0) / 2, (UIParent:GetHeight() or 0) / 2
    line(true, 0, true)
    line(false, 0, true)
    for off = g, hw, g do line(true, off) line(true, -off) end
    for off = g, hh, g do line(false, off) line(false, -off) end
    grid:Show()
  end

  ---------------------------------------------------------------------------
  -- Control panel (shown while unlocked)
  ---------------------------------------------------------------------------
  local function numberBox(parent, onSet)
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetSize(52, 20)
    NC:StyleFrame(holder, { bg = "bgAlt" })
    local e = CreateFrame("EditBox", nil, holder)
    e:SetPoint("TOPLEFT", 1, -1)
    e:SetPoint("BOTTOMRIGHT", -1, 1)
    e:SetAutoFocus(false)
    e:SetJustifyH("CENTER")
    NC:StyleFont(e)
    e:SetScript("OnEnterPressed", function(self)
      local v = tonumber(self:GetText())
      if v then onSet(round(v)) end
      self:ClearFocus()
    end)
    e:SetScript("OnEscapePressed", function(self) self:ClearFocus() if updatePanel then updatePanel() end end)
    holder.editBox = e
    return holder
  end

  local function buildPanel()
    local s = NC.style
    panel = NC:CreatePanel(UIParent, "NyteCoreMoverPanel")
    panel:SetSize(520, 92)
    panel:SetPoint("TOP", 0, -60)
    panel:SetFrameStrata("FULLSCREEN_DIALOG")
    panel:SetClampedToScreen(true)
    panel:EnableMouse(true)
    panel:SetMovable(true)
    panel:RegisterForDrag("LeftButton")
    panel:SetScript("OnDragStart", panel.StartMoving)
    panel:SetScript("OnDragStop", panel.StopMovingOrSizing)

    local title = NC:CreateText(panel, "Nyte UI unlocked  "
      .. NC:Color("textDim", "drag, arrows nudge (Shift = 10), right-click resets"))
    title:SetPoint("TOPLEFT", 10, -9)
    local lock = NC:CreateButton(panel, "Lock", function() NC:SetMoversUnlocked(false) end, 60)
    lock:SetPoint("TOPRIGHT", -8, -6)

    panel.grid = NC:CreateCheck(panel, "Grid",
      function() return options().showGrid end,
      function(v) options().showGrid = v updateGrid() end, 60)
    panel.grid:SetPoint("TOPLEFT", 10, -36)
    local minus = NC:CreateButton(panel, "-", function()
      options().grid = math.max(4, (options().grid or 16) - 4) updatePanel() updateGrid()
    end, 22)
    minus:SetPoint("TOPLEFT", 74, -35)
    panel.gridSize = NC:CreateText(panel, "")
    panel.gridSize:SetPoint("LEFT", minus, "RIGHT", 6, 0)
    local plus = NC:CreateButton(panel, "+", function()
      options().grid = math.min(64, (options().grid or 16) + 4) updatePanel() updateGrid()
    end, 22)
    plus:SetPoint("LEFT", minus, "RIGHT", 36, 0)
    panel.snapGrid = NC:CreateCheck(panel, "Snap to grid",
      function() return options().snapGrid end, function(v) options().snapGrid = v end, 110)
    panel.snapGrid:SetPoint("LEFT", plus, "RIGHT", 14, 0)
    panel.snap = NC:CreateCheck(panel, "Snap to frames",
      function() return options().snap end, function(v) options().snap = v end, 130)
    panel.snap:SetPoint("LEFT", panel.snapGrid, "RIGHT", 6, 0)

    panel.selected = NC:CreateText(panel, "", "small")
    panel.selected:SetPoint("TOPLEFT", 10, -66)
    panel.selected:SetWidth(120)
    if panel.selected.SetWordWrap then panel.selected:SetWordWrap(false) end
    panel.x = numberBox(panel, function(v)
      if selected and selected.overlay then local _, y = overlayOffset(selected.overlay) commit(selected, v, y) end
    end)
    panel.x:SetPoint("TOPLEFT", 136, -62)
    panel.y = numberBox(panel, function(v)
      if selected and selected.overlay then local x = overlayOffset(selected.overlay) commit(selected, x, v) end
    end)
    panel.y:SetPoint("LEFT", panel.x, "RIGHT", 6, 0)
    local prev = panel.y
    for _, a in ipairs({ { "<", -1, 0 }, { "^", 0, 1 }, { "v", 0, -1 }, { ">", 1, 0 } }) do
      local b = NC:CreateButton(panel, a[1], function()
        local step = (IsShiftKeyDown and IsShiftKeyDown()) and 10 or 1
        nudge(a[2] * step, a[3] * step)
      end, 22)
      b:SetPoint("LEFT", prev, "RIGHT", 4, 0)
      prev = b
    end
    local reset = NC:CreateButton(panel, "Reset", function()
      if selected then NC:ResetMover(selected.id) end
    end, 60)
    reset:SetPoint("LEFT", prev, "RIGHT", 8, 0)
    local resetAll
    resetAll = NC:CreateButton(panel, "Reset all", function()
      if not resetAll.armed then
        resetAll.armed = true
        resetAll:SetLabel("Click again")
        if C_Timer and C_Timer.After then
          C_Timer.After(3, function() resetAll.armed = false resetAll:SetLabel("Reset all") end)
        end
        return
      end
      resetAll.armed = false
      resetAll:SetLabel("Reset all")
      NC:ResetAllMovers()
    end, 90)
    resetAll:SetPoint("LEFT", reset, "RIGHT", 6, 0)
    panel:Hide()
  end

  updatePanel = function()
    if not panel then return end
    panel.gridSize:SetText(tostring(options().grid or 16))
    for _, w in ipairs({ panel.grid, panel.snapGrid, panel.snap }) do w:Refresh() end
    if selected and selected.overlay then
      local x, y = overlayOffset(selected.overlay)
      panel.selected:SetText(selected.label)
      panel.x.editBox:SetText(tostring(round(x)))
      panel.y.editBox:SetText(tostring(round(y)))
    else
      panel.selected:SetText(NC:Color("textDim", "click a frame"))
      panel.x.editBox:SetText("")
      panel.y.editBox:SetText("")
    end
  end

  ---------------------------------------------------------------------------
  -- Public API
  ---------------------------------------------------------------------------
  -- Registers frame under a unique id. Re-registering an id swaps the frame.
  -- Returns true, or false + message.
  -- owner: the db from NewDB (or its addon name) that stores the position.
  function NC:RegisterMover(frame, id, defaultPoint, label, owner)
    if type(frame) ~= "table" or not frame.SetPoint then return false, "RegisterMover: frame expected" end
    if type(id) ~= "string" or id == "" then return false, "RegisterMover: id must be a string" end
    local m = movers[id]
    if not m then
      m = { id = id }
      movers[id] = m
      moverOrder[#moverOrder + 1] = id
    end
    m.frame = frame
    m.owner = owner
    if owner == nil then -- pass false to mean "session only" on purpose
      NC:Error("RegisterMover " .. id, "no owner db given; the position is kept for this session only")
    end
    m.default = normalizeDefault(defaultPoint)
    m.label = tostring(label or id)
    if m.enabled == nil then m.enabled = true end
    if m.overlay then m.overlay.text:SetText(m.label) end
    placeFrame(m)
    if NC.moversUnlocked and m.enabled then
      if not m.overlay then createOverlay(m) end
      placeOverlay(m)
      m.overlay:Show()
    end
    return true
  end

  -- Re-applies the saved (or default) position, e.g. after an addon rebuilt
  -- its frame.
  function NC:ApplyMover(id)
    local m = movers[id]
    if not m then return false end
    placeFrame(m)
    placeOverlay(m)
    return true
  end

  -- Hides a mover from unlock mode (e.g. a feature that's turned off).
  function NC:SetMoverEnabled(id, enabled)
    local m = movers[id]
    if not m then return false end
    m.enabled = enabled and true or false
    if m.overlay then m.overlay:SetShown(NC.moversUnlocked and m.enabled) end
    if not m.enabled and selected == m then selectMover(nil) end
    return true
  end

  -- fn(unlocked) whenever movers are locked or unlocked.
  function NC:RegisterMoverCallback(fn)
    if type(fn) == "function" then callbacks[#callbacks + 1] = fn end
  end

  local function fireCallbacks()
    for _, fn in ipairs(callbacks) do
      local ok, err = pcall(fn, NC.moversUnlocked)
      if not ok then NC:Error("mover callback", err) end
    end
  end

  function NC:SetMoversUnlocked(unlocked)
    unlocked = unlocked and true or false
    if unlocked and NC.InCombat() then
      NC:Print("movers unlock after combat.")
      return false
    end
    if unlocked == NC.moversUnlocked then return true end
    NC.moversUnlocked = unlocked
    if unlocked then
      if not panel then buildPanel() end
      for _, id in ipairs(moverOrder) do
        local m = movers[id]
        if m.enabled then
          if not m.overlay then createOverlay(m) end
          placeOverlay(m)
          m.overlay:Show()
        end
      end
      panel:Show()
    else
      selectMover(nil)
      for _, id in ipairs(moverOrder) do
        local o = movers[id].overlay
        if o then o:Hide() end
      end
      if panel then panel:Hide() end
    end
    updateGrid()
    if updatePanel then updatePanel() end
    fireCallbacks()
    return true
  end

  function NC:ToggleMovers()
    return NC:SetMoversUnlocked(not NC.moversUnlocked)
  end

  function NC:ResetMover(id)
    local m = movers[id]
    if not m then return false end
    store(m)[id] = nil
    placeFrame(m)
    placeOverlay(m)
    if updatePanel then updatePanel() end
    return true
  end

  function NC:ResetAllMovers()
    for _, id in ipairs(moverOrder) do NC:ResetMover(id) end
  end

  -- Profile switch / copy / reset: every frame goes where the new profile says.
  -- An owner's profile changed (ready, switch, copy, reset): its frames go
  -- where the new profile says.
  function NC.OnProfileEvent(db)
    for _, id in ipairs(moverOrder) do
      local m = movers[id]
      if ownerDb(m) == db then
        placeFrame(m)
        placeOverlay(m)
      end
    end
    if updatePanel then updatePanel() end
  end

  local function reapplyAll()
    for _, id in ipairs(moverOrder) do
      placeFrame(movers[id])
      placeOverlay(movers[id])
    end
    updateGrid()
    if updatePanel then updatePanel() end
  end
  NC.ReapplyMovers = reapplyAll

  NC:On("PLAYER_REGEN_DISABLED", function()
    if NC.moversUnlocked then
      NC:SetMoversUnlocked(false)
      NC:Print("movers locked for combat.")
    end
  end)

  NC:RegisterCommand("unlock", function() NC:SetMoversUnlocked(true) end, "unlock every Nyte frame to drag it")
  NC:RegisterCommand("lock", function() NC:SetMoversUnlocked(false) end, "lock the frames again")
  NC:RegisterCommand("reset", function(id)
    if id and id ~= "" then
      if not NC:ResetMover(id) then NC:Print("no mover named '" .. id .. "'.") end
    else
      NC:Print("type /nyte reset <id>. Movers: " .. table.concat(moverOrder, ", "))
    end
  end, "reset one frame's position: /nyte reset <id>")

  ---------------------------------------------------------------------------
  -- "Movers" tab in the Nyte UI window: unlock, snap options, and a reset
  -- button per registered frame.
  ---------------------------------------------------------------------------
  local rows = {}

  local function refreshRows(parent, top)
    local y = top
    for i, id in ipairs(moverOrder) do
      local m = movers[id]
      local r = rows[i]
      if not r then
        r = CreateFrame("Frame", nil, parent)
        r:SetSize(400, NC.style.buttonHeight)
        r.label = NC:CreateText(r, "")
        r.label:SetPoint("LEFT")
        r.label:SetWidth(220)
        r.pos = NC:CreateText(r, "", "small", "textDim")
        r.pos:SetPoint("LEFT", 226, 0)
        r.reset = NC:CreateButton(r, "Reset", function() NC:ResetMover(r.id) refreshRows(parent, top) end, 60)
        r.reset:SetPoint("RIGHT")
        rows[i] = r
      end
      r.id = id
      local db = ownerDb(m)
      local who = db and db.addon or (type(m.owner) == "string" and m.owner) or "not saved"
      r.label:SetText(m.label .. NC:Color("textDim", "  " .. who .. (m.enabled and "" or ", off")))
      local pos = store(m)[id]
      r.pos:SetText(type(pos) == "table" and string.format("%d, %d", pos.x or 0, pos.y or 0) or "default")
      r:ClearAllPoints()
      r:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y)
      r:Show()
      y = y - NC.style.buttonHeight - 4
    end
    for i = #moverOrder + 1, #rows do rows[i]:Hide() end
    return y
  end

  local function buildTab(parent)
    local y = NC:StackWidgets(parent, {
      NC:CreateHeader(parent, "Unlock", 560),
    }, 0, 0)
    local toggle = NC:CreateButton(parent, "Unlock frames", function(self)
      NC:ToggleMovers()
      self:SetLabel(NC.moversUnlocked and "Lock frames" or "Unlock frames")
    end, 140)
    toggle.Refresh = function(self) self:SetLabel(NC.moversUnlocked and "Lock frames" or "Unlock frames") end
    toggle:SetPoint("TOPLEFT", 0, y)
    local note = NC:CreateText(parent, "or /nyte unlock. Unlocking here unlocks every Nyte addon's frames.", "small", "textDim")
    note:SetPoint("LEFT", toggle, "RIGHT", 10, 0)
    y = y - NC.style.buttonHeight - 12
    y = NC:StackWidgets(parent, {
      NC:CreateHeader(parent, "Snapping", 560),
      NC:CreateCheck(parent, "Show grid while unlocked", function() return options().showGrid end,
        function(v) options().showGrid = v updateGrid() end),
      NC:CreateCheck(parent, "Snap to the grid (when it's shown)", function() return options().snapGrid end,
        function(v) options().snapGrid = v end),
      NC:CreateCheck(parent, "Snap to other frames' edges and centers", function() return options().snap end,
        function(v) options().snap = v end, 300),
      NC:CreateSlider(parent, "Grid size", 4, 64, 4, function() return options().grid or 16 end,
        function(v) options().grid = v updateGrid() if updatePanel then updatePanel() end end, 250),
      NC:CreateHeader(parent, "Frames (positions are saved per profile)", 560),
    }, 0, y)
    parent.rowsTop = y
    local bottom = refreshRows(parent, y)
    local resetAll
    resetAll = NC:CreateButton(parent, "Reset all", function()
      if not resetAll.armed then
        resetAll.armed = true
        resetAll:SetLabel("Click again")
        if C_Timer and C_Timer.After then
          C_Timer.After(3, function() resetAll.armed = false resetAll:SetLabel("Reset all") end)
        end
        return
      end
      resetAll.armed = false
      resetAll:SetLabel("Reset all")
      NC:ResetAllMovers()
      refreshRows(parent, parent.rowsTop)
    end, 90)
    parent.resetAll = resetAll
    resetAll:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, bottom - 6)
  end

  NC:RegisterModule("movers", {
    title = "Movers", order = 850, build = buildTab,
    refresh = function(parent)
      local bottom = refreshRows(parent, parent.rowsTop)
      parent.resetAll:ClearAllPoints()
      parent.resetAll:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, bottom - 6)
    end,
  })
end
