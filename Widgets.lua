-- Widgets.lua: pre-styled controls built from plain frames (no Blizzard
-- option templates, no UIDropDownMenu), so nothing here can taint and
-- nothing breaks when Blizzard changes a template.
--
-- Every widget returns its frame. Value widgets take getFn / setFn and have
-- :Refresh() to re-read getFn (the settings window calls it on every
-- widget when a tab is shown). Heights, for stacking by hand:
--   button 22, check 20, slider 32, dropdown / edit box / color row 22.
local copy = select(2, ...).NyteCoreCopy
copy.files[#copy.files + 1] = function(NC)
  local FLAT = "Interface\\Buttons\\WHITE8X8"
  local LABEL_W = 120 -- label column of the label-left rows

  local function S() return NC.style end
  local function col(name) return NC.style.colors[name] end

  -- Mouse wheel over a control inside a scrolling page scrolls the page
  -- (frames that take the wheel would otherwise swallow it).
  local function forwardWheel(frame, delta)
    local p = frame:GetParent()
    while p do
      if p.nyteScrollBy then p.nyteScrollBy(delta) return end
      p = p.GetParent and p:GetParent()
    end
  end
  NC.ForwardWheel = function(_, frame, delta) forwardWheel(frame, delta) end

  ---------------------------------------------------------------------------
  -- Panel / header / text
  ---------------------------------------------------------------------------
  -- A styled container. parent defaults to UIParent; name is an optional
  -- global frame name.
  function NC:CreatePanel(parent, name)
    local f = CreateFrame("Frame", name, parent or UIParent)
    NC:StyleFrame(f)
    return f
  end

  ---------------------------------------------------------------------------
  -- AddResizeGrip(frame, opts): a corner grip (bottom right) that resizes a
  -- window; the top-left corner stays put. Right-click: back to the default
  -- size. For windows only (not protected frames). opts (all optional):
  --   minW, minH, maxW, maxH   limits (max defaults to the screen)
  --   defaultW, defaultH       right-click size (default: the size right now)
  --   onResize = fn(w, h)      live, while the size changes
  --   onDone   = fn(w, h)      once, when the drag ends or the size is reset
  -- Returns the grip. frame:NyteSetSize(w, h) sets a size within the limits
  -- (for restoring a saved one). Calling it again updates the options.
  ---------------------------------------------------------------------------
  function NC:AddResizeGrip(frame, opts)
    if type(frame) ~= "table" or not frame.SetSize then return nil end
    opts = opts or {}
    local grip = frame.nyteGrip
    local o = {
      minW = tonumber(opts.minW) or 200, minH = tonumber(opts.minH) or 120,
      maxW = tonumber(opts.maxW), maxH = tonumber(opts.maxH),
      onResize = opts.onResize, onDone = opts.onDone,
    }
    o.defaultW = tonumber(opts.defaultW) or frame:GetWidth() or o.minW
    o.defaultH = tonumber(opts.defaultH) or frame:GetHeight() or o.minH
    frame.nyteResize = o

    local function screen(axis)
      local v = axis == "w" and UIParent:GetWidth() or axis == "h" and UIParent:GetHeight()
      return type(v) == "number" and v > 0 and v or 10000
    end
    -- limits right now (the screen can change size); never below the minimum
    local function limits()
      local r = frame.nyteResize
      return math.max(r.minW, math.min(r.maxW or 10000, screen("w"))),
        math.max(r.minH, math.min(r.maxH or 10000, screen("h")))
    end
    local function clamp(w, h)
      local r = frame.nyteResize
      local maxW, maxH = limits()
      w = type(w) == "number" and w == w and w or r.defaultW
      h = type(h) == "number" and h == h and h or r.defaultH
      return math.floor(math.max(r.minW, math.min(maxW, w)) + 0.5),
        math.floor(math.max(r.minH, math.min(maxH, h)) + 0.5)
    end
    local function call(name, w, h)
      local fn = frame.nyteResize[name]
      if not fn then return end
      local ok, err = pcall(fn, w, h)
      if not ok then NC:Error("window " .. name, err) end
    end
    function frame:NyteSetSize(w, h)
      w, h = clamp(w, h)
      self:SetSize(w, h)
      call("onResize", w, h)
      return w, h
    end
    if grip then return grip end

    frame:SetResizable(true)
    -- hold the top-left corner, so only the dragged corner moves
    local function pin()
      local l, t = frame:GetLeft(), frame:GetTop()
      if type(l) == "number" and type(t) == "number" then
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", l, t)
      end
    end

    grip = CreateFrame("Button", nil, frame)
    grip:SetSize(14, 14)
    grip:SetPoint("BOTTOMRIGHT", -1, 1)
    grip:SetFrameLevel((frame.GetFrameLevel and frame:GetFrameLevel() or 0) + 10)
    grip:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    -- six small squares in a corner triangle
    grip.dots = {}
    for row = 0, 2 do
      for c = 0, 2 - row do
        local d = grip:CreateTexture(nil, "OVERLAY")
        d:SetTexture(FLAT)
        d:SetSize(2, 2)
        d:SetPoint("BOTTOMRIGHT", -2 - c * 4, 2 + row * 4)
        grip.dots[#grip.dots + 1] = d
      end
    end
    local function paint()
      local k = col((grip.over or grip.sizing) and "accentLight" or "textDim")
      for _, d in ipairs(grip.dots) do d:SetVertexColor(k[1], k[2], k[3], 1) end
    end
    paint()

    local function finish()
      if not grip.sizing then return end
      grip.sizing = false
      frame:StopMovingOrSizing()
      pin()
      paint()
      call("onDone", frame:NyteSetSize(frame:GetWidth(), frame:GetHeight()))
    end
    grip:SetScript("OnEnter", function() grip.over = true paint() end)
    grip:SetScript("OnLeave", function() grip.over = false paint() end)
    grip:SetScript("OnMouseDown", function(_, button)
      if button ~= "LeftButton" or grip.sizing then return end
      NC.CloseDropdowns()
      local r = frame.nyteResize
      local maxW, maxH = limits()
      if frame.SetResizeBounds then pcall(frame.SetResizeBounds, frame, r.minW, r.minH, maxW, maxH) end
      pin()
      grip.sizing = true
      paint()
      frame:StartSizing("BOTTOMRIGHT")
    end)
    grip:SetScript("OnMouseUp", function(_, button)
      if button == "RightButton" then
        if grip.sizing then return end
        pin()
        call("onDone", frame:NyteSetSize(frame.nyteResize.defaultW, frame.nyteResize.defaultH))
      else
        finish()
      end
    end)
    frame:HookScript("OnSizeChanged", function(_, w, h)
      if grip.sizing then call("onResize", w or frame:GetWidth(), h or frame:GetHeight()) end
    end)
    -- closed mid-drag (Escape, combat): stop, and keep the size reached
    frame:HookScript("OnHide", finish)
    frame.nyteGrip = grip
    return grip
  end

  -- Section header: accent text with a 1 px accent rule under it.
  function NC:CreateHeader(parent, text, width)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(width or 300, 20)
    f.text = NC:CreateText(f, text, "section", "accent")
    f.text:SetPoint("TOPLEFT")
    f.rule = f:CreateTexture(nil, "ARTWORK")
    f.rule:SetTexture(FLAT)
    local a = col("accent")
    f.rule:SetVertexColor(a[1], a[2], a[3], 0.35)
    f.rule:SetHeight(1)
    f.rule:SetPoint("BOTTOMLEFT")
    f.rule:SetPoint("BOTTOMRIGHT")
    return f
  end

  -- Places frames top to bottom from (x, y) on parent using each frame's
  -- height; returns the y under the last one.
  function NC:StackWidgets(parent, items, x, y, gap)
    gap = gap or S().gap
    for _, w in ipairs(items) do
      if w and (not w.IsShown or w:IsShown()) then
        w:ClearAllPoints()
        w:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
        y = y - (w:GetHeight() or 20) - gap
      end
    end
    return y
  end

  ---------------------------------------------------------------------------
  -- Button
  ---------------------------------------------------------------------------
  function NC:CreateButton(parent, text, onClick, width)
    local b = CreateFrame("Button", nil, parent)
    b:SetHeight(S().buttonHeight)
    NC:StyleFrame(b, { bg = "button" })
    b.nyteText = NC:CreateText(b, text)
    b.nyteText:SetPoint("CENTER")
    b.nyteText:SetJustifyH("CENTER")
    local tw = b.nyteText.GetStringWidth and b.nyteText:GetStringWidth()
    b:SetWidth(width or math.max(60, (type(tw) == "number" and tw or 40) + 20))
    b.SetLabel = function(self, t) self.nyteText:SetText(t) end
    NC:ApplyButtonStates(b)
    if onClick then b:SetScript("OnClick", onClick) end
    return b
  end

  ---------------------------------------------------------------------------
  -- Checkbox (whole row clickable)
  ---------------------------------------------------------------------------
  function NC:CreateCheck(parent, label, getFn, setFn, width)
    local c = CreateFrame("Button", nil, parent)
    c:SetSize(width or 240, S().rowHeight)
    c.box = CreateFrame("Frame", nil, c)
    c.box:SetSize(16, 16)
    c.box:SetPoint("LEFT")
    NC:StyleFrame(c.box, { bg = "bgAlt" })
    c.mark = c.box:CreateTexture(nil, "ARTWORK")
    c.mark:SetTexture(FLAT)
    c.mark:SetPoint("TOPLEFT", 3, -3)
    c.mark:SetPoint("BOTTOMRIGHT", -3, 3)
    c.mark:SetVertexColor(unpack(col("accent")))
    c.text = NC:CreateText(c, label)
    c.text:SetPoint("LEFT", c.box, "RIGHT", 6, 0)
    c:SetScript("OnEnter", function(self) NC:SetBorderColor(self.box, "accent") end)
    c:SetScript("OnLeave", function(self) NC:SetBorderColor(self.box, "border") end)
    c.Refresh = function(self) self.mark:SetShown(getFn() and true or false) end
    c:SetScript("OnClick", function(self)
      setFn(not getFn())
      self:Refresh()
    end)
    c:Refresh()
    return c
  end

  ---------------------------------------------------------------------------
  -- Slider: label above, value at the right. Shift + wheel steps the value;
  -- a plain wheel scrolls the page.
  ---------------------------------------------------------------------------
  local function decimals(step)
    local s = tostring(step)
    local d = s:match("%.(%d+)$")
    return d and #d or 0
  end

  function NC:CreateSlider(parent, label, min, max, step, getFn, setFn, width)
    step = step or 1
    local fmt = "%." .. decimals(step) .. "f"
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(width or 240, 32)
    f.label = NC:CreateText(f, label)
    f.label:SetPoint("TOPLEFT")

    local s = CreateFrame("Slider", nil, f)
    s:SetOrientation("HORIZONTAL")
    s:SetPoint("BOTTOMLEFT")
    s:SetPoint("BOTTOMRIGHT", -44, 0)
    s:SetHeight(12)
    s:SetMinMaxValues(min, max)
    s:SetValueStep(step)
    if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
    NC:StyleFrame(s, { bg = "bgAlt" })
    s:SetThumbTexture(FLAT)
    local thumb = s:GetThumbTexture()
    if thumb then
      thumb:SetSize(8, 16)
      thumb:SetVertexColor(unpack(col("accent")))
    end
    f.slider = s
    f.value = NC:CreateText(f, "")
    f.value:SetPoint("LEFT", s, "RIGHT", 8, 0)

    local function clamp(v)
      v = math.floor(v / step + 0.5) * step
      if v < min then v = min elseif v > max then v = max end
      return tonumber(fmt:format(v))
    end
    f.Refresh = function(self)
      local v = tonumber(getFn()) or min
      self.updating = true
      s:SetValue(v)
      self.value:SetText(fmt:format(v))
      self.updating = false
    end
    s:SetScript("OnValueChanged", function(_, v)
      if f.updating or v == nil then return end
      v = clamp(v)
      f.value:SetText(fmt:format(v))
      if v ~= tonumber(getFn()) then setFn(v) end
    end)
    s:EnableMouseWheel(true)
    s:SetScript("OnMouseWheel", function(self, delta)
      if IsShiftKeyDown and IsShiftKeyDown() then
        setFn(clamp((tonumber(getFn()) or min) + delta * step))
        f:Refresh()
      else
        forwardWheel(self, delta)
      end
    end)
    f:Refresh()
    return f
  end

  ---------------------------------------------------------------------------
  -- Label-left row shared by dropdown, edit box and color swatch
  ---------------------------------------------------------------------------
  local function row(parent, label, width)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(width or 300, S().buttonHeight)
    f.label = NC:CreateText(f, label)
    f.label:SetPoint("LEFT")
    f.label:SetWidth(LABEL_W - 6)
    if f.label.SetWordWrap then f.label:SetWordWrap(false) end
    return f
  end

  ---------------------------------------------------------------------------
  -- Dropdown. itemsFn() returns a list; each item is a string, { value, text }
  -- or { value = v, text = t }. Opens a styled list (max 12 rows, wheel scrolls).
  ---------------------------------------------------------------------------
  local openList
  local MAX_ROWS, ROW_H = 12, 20

  local function normalize(items)
    local out = {}
    for _, it in ipairs(type(items) == "table" and items or {}) do
      if type(it) == "table" then
        local v = it.value
        if v == nil then v = it[1] end
        local t = it.text or it[2]
        if t == nil then t = tostring(v) end
        out[#out + 1] = { value = v, text = tostring(t) }
      else
        out[#out + 1] = { value = it, text = tostring(it) }
      end
    end
    return out
  end

  local function closeList()
    if openList then
      local l = openList
      openList = nil
      l:Hide()
    end
  end
  NC.CloseDropdowns = closeList

  local function buildList(dd)
    local l = CreateFrame("Frame", nil, UIParent)
    l:SetFrameStrata("FULLSCREEN_DIALOG")
    l:SetClampedToScreen(true)
    l:EnableMouse(true)
    NC:StyleFrame(l, { bg = "bg", border = "accent", alpha = 1 })
    l.rows = {}
    l.offset = 0
    l:EnableMouseWheel(true)
    l:SetScript("OnMouseWheel", function(self, delta)
      local maxOff = math.max(0, #self.items - MAX_ROWS)
      self.offset = math.max(0, math.min(maxOff, self.offset - delta))
      self:Fill()
    end)
    function l:Fill()
      local cur = dd.getFn()
      for i = 1, math.min(MAX_ROWS, #self.items) do
        local r = self.rows[i]
        if not r then
          r = CreateFrame("Button", nil, self)
          r:SetHeight(ROW_H)
          r:SetPoint("TOPLEFT", 1, -1 - (i - 1) * ROW_H)
          r:SetPoint("TOPRIGHT", -1, -1 - (i - 1) * ROW_H)
          NC:StyleFrame(r, { bg = "bg", border = false, alpha = 1 })
          r.nyteText = NC:CreateText(r, "")
          r.nyteText:SetPoint("LEFT", 8, 0)
          r.nyteText:SetPoint("RIGHT", -8, 0)
          r:SetScript("OnEnter", function(b) NC:SetBackgroundColor(b, "hover") end)
          r:SetScript("OnLeave", function(b) NC:SetBackgroundColor(b, b.isCurrent and "selected" or "bg") end)
          r:SetScript("OnClick", function(b)
            closeList()
            dd.setFn(b.value)
            dd:Refresh()
          end)
          self.rows[i] = r
        end
        local it = self.items[i + self.offset]
        r.value = it.value
        r.isCurrent = (it.value == cur)
        r.nyteText:SetText(it.text)
        NC:SetBackgroundColor(r, r.isCurrent and "selected" or "bg")
        r:Show()
      end
      for i = #self.items + 1, #self.rows do self.rows[i]:Hide() end
    end
    return l
  end

  function NC:CreateDropdown(parent, label, itemsFn, getFn, setFn, width)
    local f = row(parent, label, width)
    f.getFn, f.setFn, f.itemsFn = getFn, setFn, itemsFn
    local b = NC:CreateButton(f, "", nil, (width or 300) - LABEL_W)
    b:SetPoint("LEFT", LABEL_W, 0)
    b.nyteText:ClearAllPoints()
    b.nyteText:SetPoint("LEFT", 8, 0)
    b.nyteText:SetPoint("RIGHT", -18, 0)
    b.nyteText:SetJustifyH("LEFT")
    b.arrow = NC:CreateText(b, "v", "small", "accent")
    b.arrow:SetPoint("RIGHT", -6, 0)
    f.button = b

    f.Refresh = function(self)
      local cur, text = getFn(), nil
      for _, it in ipairs(normalize(itemsFn())) do
        if it.value == cur then text = it.text end
      end
      self.button.nyteText:SetText(text or (cur ~= nil and tostring(cur)) or "")
    end
    b:SetScript("OnClick", function()
      if openList and openList == f.list then closeList() return end
      closeList()
      f.list = f.list or buildList(f)
      local l = f.list
      l.items = normalize(itemsFn())
      l.offset = 0
      for i, it in ipairs(l.items) do -- start scrolled to the current value
        if it.value == getFn() and i > MAX_ROWS then l.offset = math.min(i - 1, #l.items - MAX_ROWS) end
      end
      l:ClearAllPoints()
      l:SetPoint("TOPLEFT", b, "BOTTOMLEFT", 0, -2)
      l:SetSize(b:GetWidth() or 180, math.max(1, math.min(MAX_ROWS, #l.items)) * ROW_H + 2)
      l:Fill()
      l:Show()
      openList = l
    end)
    -- the list closes with the window that owns it
    f:SetScript("OnHide", function() if openList == f.list then closeList() end end)
    f:Refresh()
    return f
  end

  ---------------------------------------------------------------------------
  -- Edit box: Enter or leaving the box saves, Escape reverts.
  ---------------------------------------------------------------------------
  function NC:CreateEditBox(parent, label, getFn, setFn, width)
    local f = row(parent, label, width)
    local holder = CreateFrame("Frame", nil, f)
    holder:SetPoint("TOPLEFT", LABEL_W, 0)
    holder:SetPoint("BOTTOMRIGHT")
    NC:StyleFrame(holder, { bg = "bgAlt" })
    local e = CreateFrame("EditBox", nil, holder)
    e:SetPoint("TOPLEFT", 1, -1)
    e:SetPoint("BOTTOMRIGHT", -1, 1)
    e:SetAutoFocus(false)
    e:SetTextInsets(6, 6, 0, 0)
    NC:StyleFont(e)
    f.editBox = e

    f.Refresh = function(self)
      local v = getFn()
      self.editBox:SetText(v ~= nil and tostring(v) or "")
      if self.editBox.SetCursorPosition then self.editBox:SetCursorPosition(0) end
    end
    local function commit(self)
      local text = self:GetText() or ""
      if text ~= tostring(getFn() or "") then setFn(text) end
      f:Refresh()
    end
    e:SetScript("OnEnterPressed", function(self) commit(self) self:ClearFocus() end)
    e:SetScript("OnEscapePressed", function(self) f:Refresh() self.nyteReverted = true self:ClearFocus() end)
    e:SetScript("OnEditFocusGained", function(self) self.nyteReverted = false NC:SetBorderColor(holder, "accent") end)
    e:SetScript("OnEditFocusLost", function(self)
      NC:SetBorderColor(holder, "border")
      if not self.nyteReverted then commit(self) end
    end)
    f:Refresh()
    return f
  end

  ---------------------------------------------------------------------------
  -- Color swatch. getFn returns r, g, b[, a]; when it returns an alpha the
  -- picker shows opacity. setFn(r, g, b, a) runs live while picking and with
  -- the old color on cancel.
  ---------------------------------------------------------------------------
  local function pickerColor(cpf, hasAlpha)
    local r, g, b = cpf:GetColorRGB()
    local a
    if hasAlpha then
      if cpf.GetColorAlpha then
        a = cpf:GetColorAlpha()
      elseif OpacitySliderFrame then
        a = 1 - (OpacitySliderFrame:GetValue() or 0) -- old picker stores transparency
      end
    end
    return r, g, b, a
  end

  local function openPicker(r, g, b, a, onChange, onCancel)
    local cpf = ColorPickerFrame
    if not cpf then return false end
    local hasAlpha = a ~= nil
    local function changed() onChange(pickerColor(cpf, hasAlpha)) end
    if cpf.SetupColorPickerAndShow then
      cpf:SetupColorPickerAndShow({
        r = r, g = g, b = b, opacity = a, hasOpacity = hasAlpha,
        swatchFunc = changed, opacityFunc = changed, cancelFunc = onCancel,
      })
    else
      cpf.hasOpacity = hasAlpha
      cpf.opacity = hasAlpha and (1 - a) or nil
      cpf.previousValues = { r, g, b, a }
      cpf.func, cpf.opacityFunc, cpf.cancelFunc = changed, changed, onCancel
      cpf:SetColorRGB(r, g, b)
      cpf:Hide() -- re-show so it picks up the new values
      if ShowUIPanel then ShowUIPanel(cpf) else cpf:Show() end
    end
    return true
  end

  function NC:CreateColorSwatch(parent, label, getFn, setFn, width)
    local f = row(parent, label, width)
    local sw = CreateFrame("Button", nil, f)
    sw:SetSize(36, 18)
    sw:SetPoint("LEFT", LABEL_W, 0)
    NC:StyleFrame(sw, { bg = "bgAlt" })
    sw.color = sw:CreateTexture(nil, "ARTWORK")
    sw.color:SetTexture(FLAT)
    sw.color:SetPoint("TOPLEFT", 2, -2)
    sw.color:SetPoint("BOTTOMRIGHT", -2, 2)
    sw:SetScript("OnEnter", function(self) NC:SetBorderColor(self, "accent") end)
    sw:SetScript("OnLeave", function(self) NC:SetBorderColor(self, "border") end)
    f.swatch = sw

    f.Refresh = function(self)
      local r, g, b, a = getFn()
      self.swatch.color:SetVertexColor(r or 1, g or 1, b or 1, a or 1)
    end
    sw:SetScript("OnClick", function()
      local r, g, b, a = getFn()
      r, g, b = r or 1, g or 1, b or 1
      local ok = openPicker(r, g, b, a,
        function(nr, ng, nb, na) setFn(nr, ng, nb, na) f:Refresh() end,
        function() setFn(r, g, b, a) f:Refresh() end)
      if not ok then NC:Print("this client has no color picker.") end
    end)
    f:Refresh()
    return f
  end
end
