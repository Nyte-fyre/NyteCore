-- Mover.lua: one unlock / drag / snap / reset system for every Nyte frame.
--
--   NyteCore:RegisterMover(frame, id, defaultPoint, label, ownerDb [, opts])
--   NyteCore:SetMoversUnlocked(true | false)
--   NyteCore:ResetMover(id)
--
-- defaultPoint is a SetPoint argument list:
--   { "TOPLEFT", UIParent, "TOPLEFT", 20, -20 }  (relativeTo may be a frame,
--   a global frame name or nil for UIParent)   or the short form { "CENTER", x, y }.
-- A default relative to another frame (e.g. party under the player frame)
-- stays relative to it until the mover is first dragged; that's supported.
--
-- opts (all optional, build 8+):
--   anchor   = "TOPLEFT" | "TOP" | ... | "CENTER" (default): the point that is
--              saved and stays put when the frame changes size. Positions saved
--              by an older build (by the center) are converted once.
--   scale    = true: the mover also saves the frame's scale (mouse wheel on the
--              overlay, the Scale box, NyteCore:SetMoverScale). minScale /
--              maxScale (default 0.5 / 2).
--   sets     = true: positions are kept per "set" (e.g. per spec); the addon
--              picks the set with NyteCore:SetMoverSet(owner, name). A set with
--              nothing saved yet uses its setDefaults entry, else the mover's
--              normal position.
--   setDefaults = { [set] = { point = <defaultPoint>, scale = n } }: a
--              different default spot / scale per set (reset goes back to it).
-- Saved scales are clamped to minScale..maxScale whenever they're applied.
-- Widgets drawn above the overlay (clickable icons) can pass drags, clicks
-- and the wheel to the mover: NyteCore:AddMoverHandle(id, widget).
--   onMove   = fn(id, x, y, point, dragging): after every save, and live while
--              dragging (dragging = true, ~20 times a second).
--   labelFn  = fn(id) -> string: overlay label, re-read whenever it's placed.
--   noSnapTo = true (nothing snaps to this mover) or { id = true, ... } (this
--              mover doesn't snap to those).
--   resize   = { minW, minH, maxW, maxH, onResize = fn(w, h) }: a size grip
--              on the overlay plus W / H boxes. onResize gets the new size in
--              the frame's own units; the addon resizes the frame and saves the
--              size itself. The anchor corner stays put.
--   get / set = fn(id, key) -> pos / fn(id, pos, key): your own storage
--              instead of profile.nyteMovers. key is the id, or id.."@"..set.
--
-- While unlocked every registered frame gets a plain (non-secure) overlay:
-- drag it, arrow keys nudge it (Shift = 10 px), right-click resets it. It
-- snaps to the grid and to other frames' edges and centers. Positions are
-- saved per profile of the owning addon (its db: profile.nyteMovers[id]) as
-- { x, y [, point] [, scale] }: the offset of `point` (default CENTER) from
-- UIParent's center, in UIParent units. They are applied to the real frame
-- out of combat, so secure frames are safe. Unlocking is refused in combat
-- and combat start locks again.
--
-- Once registered, NyteCore owns the frame's position: the addon should not
-- SetPoint it again. After rebuilding a frame, call NyteCore:ApplyMover(id).
-- To move it from code, use NyteCore:SetMoverPosition / SaveMoverFromFrame;
-- never write profile.nyteMovers yourself.
local copy = select(2, ...).NyteCoreCopy
copy.files[#copy.files + 1] = function(NC)
  local FLAT = "Interface\\Buttons\\WHITE8X8"
  local MIN_W, MIN_H = 40, 20

  local movers, moverOrder = {}, {}
  local selected, panel, grid
  local callbacks = {}
  local moverSets = {} -- owner key -> current set name
  NC.movers = movers
  NC.moversUnlocked = false

  local function round(v) return math.floor(v + 0.5) end

  -- fraction of the width / height where each point sits (0 = left / bottom)
  local FRAC = {
    TOPLEFT = { 0, 1 }, TOP = { 0.5, 1 }, TOPRIGHT = { 1, 1 },
    LEFT = { 0, 0.5 }, CENTER = { 0.5, 0.5 }, RIGHT = { 1, 0.5 },
    BOTTOMLEFT = { 0, 0 }, BOTTOM = { 0.5, 0 }, BOTTOMRIGHT = { 1, 0 },
  }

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

  local function ownerKey(o)
    if type(o) == "table" then return o.addon or o end
    return o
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

  local function keyOf(m)
    if m.sets then
      local s = moverSets[ownerKey(m.owner)]
      if s then return m.id .. "@" .. s end
    end
    return m.id
  end

  local function rawRead(m, key)
    if m.get then
      local ok, pos = pcall(m.get, m.id, key)
      if not ok then NC:Error("mover get " .. m.id, pos) return nil end
      return pos
    end
    return store(m)[key]
  end

  local function rawWrite(m, key, pos)
    if m.set then
      local ok, err = pcall(m.set, m.id, pos, key)
      if not ok then NC:Error("mover set " .. m.id, err) end
      return
    end
    if pos == nil then
      local t = store(m)
      if t[key] ~= nil then t[key] = nil end
    else
      store(m, true)[key] = pos
    end
  end

  local function validPos(pos)
    return type(pos) == "table" and type(pos.x) == "number" and type(pos.y) == "number"
  end

  -- the set's own default ({ point = normalized, scale = n }) or nil
  local function setDefault(m)
    if not (m.sets and m.setDefaults) then return nil end
    local s = moverSets[ownerKey(m.owner)]
    return s and m.setDefaults[s] or nil
  end

  -- The saved position for the current set, or nil for "use the default".
  -- A set with nothing saved uses its setDefaults entry if it has one, else
  -- the plain id's saved spot.
  local function readPos(m)
    local key = keyOf(m)
    local pos = rawRead(m, key)
    if not validPos(pos) and key ~= m.id and not setDefault(m) then pos = rawRead(m, m.id) end
    return validPos(pos) and pos or nil
  end

  -- default SetPoint args and scale for the current set
  local function defaultFor(m)
    local d = setDefault(m)
    if d then return d.point or m.default, d.scale or m.baseScale end
    return m.default, m.baseScale
  end

  local function clampScale(m, s)
    if type(s) ~= "number" or s ~= s then return nil end
    return math.max(m.minScale, math.min(m.maxScale, s))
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

  -- frame size in UIParent units (raw = without the overlay's minimum)
  local function sizeOf(m, raw)
    local f = m.frame
    local fs, us = scales(f)
    local w, h = f:GetWidth(), f:GetHeight()
    w = (type(w) == "number" and w or 0) * fs / us
    h = (type(h) == "number" and h or 0) * fs / us
    if raw then return w, h end
    return math.max(MIN_W, w), math.max(MIN_H, h)
  end

  -- center of a frame whose `point` sits at x, y (w, h: its size)
  local function centerFrom(x, y, point, w, h)
    local f = FRAC[point or "CENTER"] or FRAC.CENTER
    return x - w * (f[1] - 0.5), y - h * (f[2] - 0.5)
  end

  -- where `point` sits for a frame centered at cx, cy
  local function pointFrom(cx, cy, point, w, h)
    local f = FRAC[point or "CENTER"] or FRAC.CENTER
    return cx + w * (f[1] - 0.5), cy + h * (f[2] - 0.5)
  end

  -- a position table for the mover's anchor, keeping any saved scale
  local function makePos(m, cx, cy, scale)
    local w, h = sizeOf(m, true)
    local point = m.anchor
    local x, y = pointFrom(cx, cy, point, w, h)
    local pos = { x = round(x), y = round(y) }
    if point and point ~= "CENTER" then pos.point = point end
    pos.scale = scale
    return pos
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

  -- A position saved by another anchor (older builds saved the center) is
  -- converted to this mover's anchor once, using the frame's current size.
  local function convertAnchor(m)
    local key = keyOf(m)
    local pos = rawRead(m, key)
    if not validPos(pos) then return end
    local want = m.anchor or "CENTER"
    local have = pos.point or "CENTER"
    if have == want then return end
    local w, h = sizeOf(m, true)
    local cx, cy = centerFrom(pos.x, pos.y, have, w, h)
    rawWrite(m, key, makePos(m, cx, cy, pos.scale))
  end

  local function placeFrame(m)
    local f = m.frame
    convertAnchor(m)
    local pos = readPos(m)
    local d, dScale = defaultFor(m)
    NC:AfterCombat(function()
      if m.scalable and f.SetScale then
        -- a saved scale is clamped, so a bad value never reaches the frame
        local s = (pos and clampScale(m, pos.scale)) or clampScale(m, dScale)
        if s then pcall(f.SetScale, f, s) end
      end
      f:ClearAllPoints()
      if pos then
        local fs, us = scales(f)
        local point = pos.point or "CENTER"
        f:SetPoint(point, UIParent, "CENTER", pos.x * us / fs, pos.y * us / fs)
      else
        f:SetPoint(d[1], d[2], d[3], d[4], d[5])
      end
    end, "mover:" .. m.id)
  end

  local function labelOf(m)
    if m.labelFn then
      local ok, s = pcall(m.labelFn, m.id)
      if ok and s ~= nil then return tostring(s) end
    end
    return m.label
  end

  local function placeOverlay(m)
    local o = m.overlay
    if not o then return end
    local w, h = sizeOf(m)
    o:ClearAllPoints()
    o:SetSize(w, h)
    o.text:SetText(labelOf(m))
    local pos = readPos(m)
    if pos then
      local rw, rh = sizeOf(m, true)
      local cx, cy = centerFrom(pos.x, pos.y, pos.point, rw, rh)
      o:SetPoint("CENTER", UIParent, "CENTER", cx, cy)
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

  local function fireMove(m, pos, dragging)
    if not m.onMove or not pos then return end
    local ok, err = pcall(m.onMove, m.id, pos.x, pos.y, pos.point or "CENTER", dragging and true or false)
    if not ok then NC:Error("mover onMove " .. m.id, err) end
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

  -- Saves the position for center cx, cy and moves the frame there.
  local function commit(m, cx, cy)
    local old = readPos(m)
    local pos = makePos(m, cx, cy, old and old.scale)
    rawWrite(m, keyOf(m), pos)
    placeOverlay(m)
    placeFrame(m)
    fireMove(m, pos)
    if updatePanel then updatePanel() end
  end

  local function snapTargets(m)
    local others = {}
    local skip = type(m.noSnapTo) == "table" and m.noSnapTo or nil
    for _, id in ipairs(moverOrder) do
      local other = movers[id]
      if other ~= m and other.overlay and other.overlay:IsShown()
        and other.noSnapTo ~= true and not (skip and skip[id]) then
        others[#others + 1] = rectOf(other.overlay)
      end
    end
    return others
  end

  local function dropped(m)
    local o = m.overlay
    local opt = options()
    local x, y = overlayOffset(o)
    local nx, ny = Snap.Compute(Snap.Rect(x, y, o:GetWidth() or MIN_W, o:GetHeight() or MIN_H), snapTargets(m), {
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

  -- Scale, clamped to the mover's range; keeps the anchor point in place.
  local function applyScale(m, s)
    if not m.scalable then return false end
    s = math.max(m.minScale, math.min(m.maxScale, s))
    s = math.floor(s * 100 + 0.5) / 100
    local pos = readPos(m)
    if not pos then
      -- nothing saved yet: save where the frame is now first
      local o = m.overlay
      local cx, cy
      if o and o:IsShown() then cx, cy = overlayOffset(o) end
      if not cx then
        local fx, fy = m.frame:GetCenter()
        local ux, uy = UIParent:GetCenter()
        if fx and ux then
          local fs, us = scales(m.frame)
          cx, cy = fx * fs / us - ux, fy * fs / us - uy
        else
          cx, cy = 0, 0
        end
      end
      pos = makePos(m, cx, cy)
    else
      pos = { x = pos.x, y = pos.y, point = pos.point }
    end
    pos.scale = s
    rawWrite(m, keyOf(m), pos)
    placeFrame(m)
    placeOverlay(m)
    fireMove(m, pos)
    if updatePanel then updatePanel() end
    return true
  end

  local function currentScale(m)
    local pos = readPos(m)
    local s = pos and clampScale(m, pos.scale)
    if s then return s end
    local _, dScale = defaultFor(m)
    return clampScale(m, dScale) or 1
  end

  -- New size in frame units: the addon resizes, the anchor corner stays.
  local function applySize(m, w, h)
    local r = m.resize
    if not r then return false end
    w = math.max(r.minW or 1, math.min(r.maxW or 10000, round(w)))
    h = math.max(r.minH or 1, math.min(r.maxH or 10000, round(h)))
    -- where the anchor sits now (UIParent units)
    local ow, oh = sizeOf(m, true)
    local cx, cy
    local pos = readPos(m)
    if pos then
      cx, cy = centerFrom(pos.x, pos.y, pos.point, ow, oh)
    elseif m.overlay then
      cx, cy = overlayOffset(m.overlay)
    else
      cx, cy = 0, 0
    end
    local ax, ay = pointFrom(cx, cy, m.anchor, ow, oh)
    if r.onResize then
      local ok, err = pcall(r.onResize, w, h)
      if not ok then NC:Error("mover onResize " .. m.id, err) end
    else
      m.frame:SetSize(w, h)
    end
    local nw, nh = sizeOf(m, true)
    commit(m, centerFrom(ax, ay, m.anchor, nw, nh))
    return true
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
    o.text = NC:CreateText(o, labelOf(m), "small")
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
    local elapsed = 0
    local function dragTick(self, dt)
      elapsed = elapsed + (dt or 0)
      if elapsed < 0.05 then return end
      elapsed = 0
      local x, y = overlayOffset(self)
      local old = readPos(m)
      fireMove(m, makePos(m, x, y, old and old.scale), true)
    end
    o:SetScript("OnDragStart", function(self)
      selectMover(m)
      self:StartMoving()
      if m.onMove then elapsed = 0 self:SetScript("OnUpdate", dragTick) end
    end)
    o:SetScript("OnDragStop", function(self)
      self:SetScript("OnUpdate", nil)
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
    if m.scalable then
      o:EnableMouseWheel(true)
      o:SetScript("OnMouseWheel", function(_, delta)
        selectMover(m)
        applyScale(m, currentScale(m) + (delta > 0 and 0.05 or -0.05))
      end)
    end
    if m.resize then
      o:SetResizable(true)
      local grip = CreateFrame("Button", nil, o)
      grip:SetSize(12, 12)
      grip:SetPoint("BOTTOMRIGHT", -1, 1)
      grip.tex = grip:CreateTexture(nil, "OVERLAY")
      grip.tex:SetTexture(FLAT)
      grip.tex:SetAllPoints()
      local a = NC.style.colors.accentLight
      grip.tex:SetVertexColor(a[1], a[2], a[3], 0.8)
      grip:SetScript("OnMouseDown", function()
        selectMover(m)
        -- size the overlay from its top-left corner while dragging
        local x, y = overlayOffset(o)
        local w, h = o:GetWidth() or MIN_W, o:GetHeight() or MIN_H
        o:ClearAllPoints()
        o:SetPoint("TOPLEFT", UIParent, "CENTER", x - w / 2, y + h / 2)
        o:StartSizing("BOTTOMRIGHT")
      end)
      grip:SetScript("OnMouseUp", function()
        o:StopMovingOrSizing()
        local fs, us = scales(m.frame)
        applySize(m, (o:GetWidth() or MIN_W) * us / fs, (o:GetHeight() or MIN_H) * us / fs)
      end)
      o.grip = grip
    end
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
  local function numberBox(parent, onSet, decimals)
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
      if v then onSet(decimals and v or round(v)) end
      self:ClearFocus()
    end)
    e:SetScript("OnEscapePressed", function(self) self:ClearFocus() if updatePanel then updatePanel() end end)
    holder.editBox = e
    return holder
  end

  local function buildPanel()
    panel = NC:CreatePanel(UIParent, "NyteCoreMoverPanel")
    panel:SetSize(520, 120)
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

    -- third row: scale and size, for movers that allow them
    panel.scaleLabel = NC:CreateText(panel, "Scale", "small", "textDim")
    panel.scaleLabel:SetPoint("TOPLEFT", 136, -96)
    panel.scale = numberBox(panel, function(v)
      if selected then applyScale(selected, v > 5 and v / 100 or v) end -- 120 or 1.2
    end, true)
    panel.scale:SetPoint("LEFT", panel.scaleLabel, "RIGHT", 6, 0)
    panel.wLabel = NC:CreateText(panel, "W", "small", "textDim")
    panel.wLabel:SetPoint("LEFT", panel.scale, "RIGHT", 14, 0)
    panel.w = numberBox(panel, function(v)
      if selected and selected.resize then applySize(selected, v, selected.frame:GetHeight() or v) end
    end)
    panel.w:SetPoint("LEFT", panel.wLabel, "RIGHT", 6, 0)
    panel.hLabel = NC:CreateText(panel, "H", "small", "textDim")
    panel.hLabel:SetPoint("LEFT", panel.w, "RIGHT", 10, 0)
    panel.h = numberBox(panel, function(v)
      if selected and selected.resize then applySize(selected, selected.frame:GetWidth() or v, v) end
    end)
    panel.h:SetPoint("LEFT", panel.hLabel, "RIGHT", 6, 0)
    panel:Hide()
  end

  updatePanel = function()
    if not panel then return end
    panel.gridSize:SetText(tostring(options().grid or 16))
    for _, w in ipairs({ panel.grid, panel.snapGrid, panel.snap }) do w:Refresh() end
    local m = selected
    if m and m.overlay then
      local x, y = overlayOffset(m.overlay)
      panel.selected:SetText(labelOf(m))
      panel.x.editBox:SetText(tostring(round(x)))
      panel.y.editBox:SetText(tostring(round(y)))
    else
      panel.selected:SetText(NC:Color("textDim", "click a frame"))
      panel.x.editBox:SetText("")
      panel.y.editBox:SetText("")
    end
    local scalable = m and m.scalable and true or false
    panel.scaleLabel:SetShown(scalable)
    panel.scale:SetShown(scalable)
    if scalable then panel.scale.editBox:SetText(string.format("%d%%", round(currentScale(m) * 100))) end
    local sized = m and m.resize and true or false
    for _, w in ipairs({ panel.wLabel, panel.w, panel.hLabel, panel.h }) do w:SetShown(sized) end
    if sized then
      panel.w.editBox:SetText(tostring(round(m.frame:GetWidth() or 0)))
      panel.h.editBox:SetText(tostring(round(m.frame:GetHeight() or 0)))
    end
  end

  ---------------------------------------------------------------------------
  -- Public API
  ---------------------------------------------------------------------------
  -- Registers frame under a unique id. Re-registering an id swaps the frame.
  -- Returns true, or false + message.
  -- owner: the db from NewDB (or its addon name) that stores the position.
  function NC:RegisterMover(frame, id, defaultPoint, label, owner, opts)
    if type(frame) ~= "table" or not frame.SetPoint then return false, "RegisterMover: frame expected" end
    if type(id) ~= "string" or id == "" then return false, "RegisterMover: id must be a string" end
    if id:find("@", 1, true) then return false, "RegisterMover: id can't contain '@'" end
    opts = type(opts) == "table" and opts or {}
    local m = movers[id]
    if not m then
      m = { id = id }
      movers[id] = m
      moverOrder[#moverOrder + 1] = id
    end
    m.frame = frame
    m.owner = owner
    if owner == nil and not opts.get then -- pass false to mean "session only" on purpose
      NC:Error("RegisterMover " .. id, "no owner db given; the position is kept for this session only")
    end
    m.default = normalizeDefault(defaultPoint)
    m.label = tostring(label or id)
    m.anchor = (opts.anchor and FRAC[opts.anchor]) and opts.anchor or nil
    if m.anchor == "CENTER" then m.anchor = nil end
    m.scalable = opts.scale and true or false
    m.minScale = tonumber(opts.minScale) or 0.5
    m.maxScale = tonumber(opts.maxScale) or 2
    if m.scalable and m.baseScale == nil then
      m.baseScale = (frame.GetScale and frame:GetScale()) or 1
    end
    m.sets = opts.sets and true or false
    m.setDefaults = nil
    if m.sets and type(opts.setDefaults) == "table" then
      m.setDefaults = {}
      for name, d in pairs(opts.setDefaults) do
        if type(d) == "table" then
          m.setDefaults[tostring(name)] = {
            point = d.point and normalizeDefault(d.point) or nil,
            scale = tonumber(d.scale),
          }
        end
      end
    end
    m.onMove = type(opts.onMove) == "function" and opts.onMove or nil
    m.labelFn = type(opts.labelFn) == "function" and opts.labelFn or nil
    m.noSnapTo = opts.noSnapTo
    m.resize = type(opts.resize) == "table" and opts.resize or nil
    m.get = type(opts.get) == "function" and opts.get or nil
    m.set = type(opts.set) == "function" and opts.set or nil
    if m.enabled == nil then m.enabled = true end
    if m.overlay and (m.overlay.scalable ~= m.scalable or (m.resize and not m.overlay.grip)) then
      -- options changed on re-register: rebuild the overlay
      m.overlay:Hide()
      m.overlay = nil
    end
    placeFrame(m)
    if NC.moversUnlocked and m.enabled then
      if not m.overlay then createOverlay(m) end
      m.overlay.scalable = m.scalable
      placeOverlay(m)
      m.overlay:Show()
    end
    return true
  end

  -- Re-applies the saved (or default) position, e.g. after an addon rebuilt
  -- or resized its frame.
  function NC:ApplyMover(id)
    local m = movers[id]
    if not m then return false end
    placeFrame(m)
    placeOverlay(m)
    return true
  end

  -- Saved position: x, y (offset of `point` from UIParent's center, UIParent
  -- units), point, scale. nil when the mover is at its default.
  function NC:GetMoverPosition(id)
    local m = movers[id]
    if not m then return nil end
    convertAnchor(m)
    local pos = readPos(m)
    if not pos then return nil end
    return pos.x, pos.y, pos.point or "CENTER", pos.scale
  end

  -- Moves and saves: x, y are the offset of `point` (default: the mover's
  -- anchor) from UIParent's center, in UIParent units.
  function NC:SetMoverPosition(id, x, y, point)
    local m = movers[id]
    if not m or type(x) ~= "number" or type(y) ~= "number" then return false end
    local w, h = sizeOf(m, true)
    commit(m, centerFrom(x, y, (point and FRAC[point]) and point or m.anchor, w, h))
    return true
  end

  -- Saves wherever the frame is right now (after the addon moved or resized
  -- it itself), in the mover's anchor.
  function NC:SaveMoverFromFrame(id)
    local m = movers[id]
    if not m then return false end
    local fx, fy = m.frame:GetCenter()
    local ux, uy = UIParent:GetCenter()
    if not (fx and ux) then return false end
    local fs, us = scales(m.frame)
    commit(m, fx * fs / us - ux, fy * fs / us - uy)
    return true
  end

  -- While unlocked: pins mover id's overlay to another mover's overlay (or
  -- UIParent when relId is nil), e.g. so a dependent group follows a frame
  -- being dragged (call it from that frame's onMove). Nothing is saved.
  -- NyteCore:SetMoverOverlayAnchor(id) puts the overlay back on its saved spot.
  function NC:SetMoverOverlayAnchor(id, point, relId, relPoint, x, y)
    local m = movers[id]
    if not m or not m.overlay then return false end
    if point == nil then
      placeOverlay(m)
      return true
    end
    local rel = UIParent
    if relId ~= nil then
      local r = movers[relId]
      if not (r and r.overlay) then return false end
      rel = r.overlay
    end
    m.overlay:ClearAllPoints()
    m.overlay:SetPoint(point, rel, relPoint or point, x or 0, y or 0)
    return true
  end

  -- Scale for a mover registered with opts.scale (e.g. 1.2 = 120%).
  function NC:SetMoverScale(id, scale)
    local m = movers[id]
    if not m or type(scale) ~= "number" then return false end
    return applyScale(m, scale)
  end

  function NC:GetMoverScale(id)
    local m = movers[id]
    return m and currentScale(m) or nil
  end

  -- Size for a mover registered with opts.resize, in the frame's units.
  function NC:SetMoverSize(id, w, h)
    local m = movers[id]
    if not m or type(w) ~= "number" or type(h) ~= "number" then return false end
    return applySize(m, w, h)
  end

  -- Layout sets (e.g. per spec) for movers registered with opts.sets.
  -- owner: the db or addon name the movers were registered with; name nil =
  -- back to the plain positions.
  function NC:SetMoverSet(owner, name)
    local k = ownerKey(owner)
    if k == nil then return false end
    if name ~= nil then name = tostring(name) end
    if moverSets[k] == name then return true end
    moverSets[k] = name
    for _, id in ipairs(moverOrder) do
      local m = movers[id]
      if m.sets and ownerKey(m.owner) == k then
        placeFrame(m)
        placeOverlay(m)
        local pos = readPos(m)
        if pos then fireMove(m, pos) end
      end
    end
    if updatePanel then updatePanel() end
    return true
  end

  function NC:GetMoverSet(owner)
    return moverSets[ownerKey(owner)]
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

  -- Handles: a widget that sits above the mover's overlay (clickable icons
  -- on a bar, say) passes input to the mover while unlocked: left-drag moves
  -- it, left-click selects it, right-click resets it, and the mouse wheel
  -- scales it (opts.scale movers). When locked the widget is untouched; its
  -- own scripts always run too (they're hooked, not replaced).
  local function setHandleWheel(m)
    if not (m.handles and m.scalable) then return end
    for w in pairs(m.handles) do
      pcall(w.EnableMouseWheel, w, NC.moversUnlocked and m.enabled)
    end
  end

  -- opts: { rightClick = false } leaves right-click to the widget (no reset).
  function NC:AddMoverHandle(id, widget, opts)
    local m = movers[id]
    if not m or type(widget) ~= "table" or not widget.HookScript then return false end
    m.handles = m.handles or {}
    local noRight = type(opts) == "table" and opts.rightClick == false
    if m.handles[widget] then
      m.handles[widget] = noRight and "noRight" or true
      return true
    end
    m.handles[widget] = noRight and "noRight" or true
    pcall(widget.RegisterForDrag, widget, "LeftButton")
    local function live()
      local o = m.overlay
      if NC.moversUnlocked and m.enabled and o and o:IsShown() then return o end
    end
    local function forward(script, ...)
      local o = live()
      local fn = o and o:GetScript(script)
      if fn then fn(o, ...) end
    end
    widget:HookScript("OnDragStart", function() forward("OnDragStart") end)
    widget:HookScript("OnDragStop", function() forward("OnDragStop") end)
    widget:HookScript("OnMouseDown", function(_, button)
      if button == "RightButton" and m.handles[widget] == "noRight" then return end
      forward("OnMouseDown", button)
    end)
    widget:HookScript("OnMouseWheel", function(_, delta) if m.scalable then forward("OnMouseWheel", delta) end end)
    setHandleWheel(m)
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
          m.overlay.scalable = m.scalable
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
    for _, id in ipairs(moverOrder) do setHandleWheel(movers[id]) end
    updateGrid()
    if updatePanel then updatePanel() end
    fireCallbacks()
    return true
  end

  function NC:ToggleMovers()
    return NC:SetMoversUnlocked(not NC.moversUnlocked)
  end

  -- Back to the default position (and scale) for the current set.
  function NC:ResetMover(id)
    local m = movers[id]
    if not m then return false end
    rawWrite(m, keyOf(m), nil)
    placeFrame(m)
    placeOverlay(m)
    if updatePanel then updatePanel() end
    return true
  end

  function NC:ResetAllMovers()
    for _, id in ipairs(moverOrder) do NC:ResetMover(id) end
  end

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
      local set = m.sets and moverSets[ownerKey(m.owner)]
      r.label:SetText(labelOf(m) .. NC:Color("textDim", "  " .. who .. (set and (", " .. set) or "")
        .. (m.enabled and "" or ", off")))
      local pos = readPos(m)
      local txt = "default"
      if pos then
        txt = string.format("%d, %d", pos.x, pos.y)
        if pos.point then txt = txt .. " " .. pos.point:lower() end
        if pos.scale then txt = txt .. string.format(" %d%%", round(pos.scale * 100)) end
      end
      r.pos:SetText(txt)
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
