-- Style.lua: the shared Nyte look. Values come from docs/style-audit.md
-- (the Nyte Frames language). Every Nyte addon styles through these helpers,
-- so borders, fonts, padding and hover/pressed states match everywhere.
--
-- Nothing here touches a protected frame in combat: styling a protected
-- frame during lockdown is deferred with AfterCombat.
local copy = select(2, ...).NyteCoreCopy
copy.files[#copy.files + 1] = function(NC)
  local FLAT = "Interface\\Buttons\\WHITE8X8"

  NC.style = {
    colors = {
      bg          = { 0.05, 0.05, 0.07, 0.96 }, -- window / panel fill
      bgAlt       = { 0.10, 0.10, 0.12, 1 },    -- wells: checkbox box, slider track, edit box
      button      = { 0.18, 0.18, 0.22, 1 },    -- button face
      hover       = { 0.28, 0.26, 0.38, 1 },
      down        = { 0.42, 0.36, 0.75, 1 },    -- pressed
      selected    = { 0.42, 0.36, 0.75, 1 },    -- active tab / toggled button
      disabled    = { 0.12, 0.12, 0.14, 1 },
      accent      = { 0.55, 0.49, 1, 1 },       -- check mark, slider thumb, links
      accentLight = { 0.75, 0.68, 1, 1 },       -- selected mover edge
      border      = { 0, 0, 0, 1 },
      text        = { 1, 1, 1, 1 },
      textDim     = { 0.53, 0.53, 0.53, 1 },
      danger      = { 1, 0.27, 0.2, 1 },
      ok          = { 0.61, 0.88, 0.44, 1 },
      warning     = { 1, 0.6, 0.1, 1 },         -- there, but not as it should be (between ok and danger)
      gold        = { 1, 0.82, 0.25, 1 },       -- Paladin Toolkit accent, for flavour details
      unitBg      = { 0.06, 0.06, 0.07, 0.9 },  -- behind unit frame bars
      mover       = { 0.42, 0.36, 0.75, 0.45 }, -- unlocked mover fill
    },
    hex = {
      accent = "ff8a7dff", textDim = "ff888888", danger = "ffff4533",
      ok = "ff9be070", gold = "ffffd140", warning = "ffff9919",
    },
    font = "Friz Quadrata TT",   -- LibSharedMedia name; NyteCore:Font() resolves it
    fontSize = 11,
    fontSizeTitle = 14,
    fontSizeSection = 13,
    fontSizeSmall = 10,
    fontOutline = "",            -- shadow instead of outline (1, -1 black)
    barTexture = FLAT,
    borderSize = 1,              -- chrome; pixel-snapped so it never vanishes
    pad = 14,                    -- window inset
    gap = 6,                     -- space between controls
    buttonHeight = 22,
    rowHeight = 20,
    iconTrim = 0.08,             -- SetTexCoord(trim, 1 - trim, trim, 1 - trim)
    iconInset = 1,
  }

  ---------------------------------------------------------------------------
  -- Small helpers
  ---------------------------------------------------------------------------
  local function unpackColor(c, alpha)
    return c[1], c[2], c[3], alpha or c[4] or 1
  end

  local function colorOf(v, fallback)
    if type(v) == "string" then v = NC.style.colors[v] end
    if type(v) ~= "table" then v = fallback end
    return v
  end
  NC.ColorOf = function(_, v) return colorOf(v, NC.style.colors.text) end

  -- "ffrrggbb" for a style color name or {r,g,b}; any token works.
  function NC:Hex(name)
    if type(name) == "string" and NC.style.hex[name] then return NC.style.hex[name] end
    local c = colorOf(name, nil)
    if type(c) ~= "table" then return "ffffffff" end
    local function b(v) return math.max(0, math.min(255, math.floor((tonumber(v) or 1) * 255 + 0.5))) end
    return string.format("ff%02x%02x%02x", b(c[1]), b(c[2]), b(c[3]))
  end

  -- Wraps text in a style color: NC:Color("accent", "Nyte").
  function NC:Color(name, text)
    return "|c" .. NC:Hex(name) .. tostring(text) .. "|r"
  end

  -- Font path for a LibSharedMedia name (default: style.font); falls back to
  -- the client font when LSM or the font isn't available.
  function NC:Font(name)
    local LSM = LibStub and LibStub("LibSharedMedia-3.0", true)
    if LSM then
      local ok, path = pcall(LSM.Fetch, LSM, "font", name or NC.style.font, true)
      if ok and path then return path end
    end
    return STANDARD_TEXT_FONT
  end

  -- Status bar texture for a LibSharedMedia name (default: flat).
  function NC:BarTexture(name)
    local LSM = LibStub and LibStub("LibSharedMedia-3.0", true)
    if LSM and name then
      local ok, path = pcall(LSM.Fetch, LSM, "statusbar", name, true)
      if ok and path then return path end
    end
    return NC.style.barTexture
  end

  -- Applies the Nyte font to a FontString. size: number or "title" /
  -- "section" / "small"; color: style color name or {r,g,b,a}.
  local SIZES = { title = "fontSizeTitle", section = "fontSizeSection", small = "fontSizeSmall" }
  function NC:StyleFont(fs, size, color, outline)
    local s = NC.style
    if type(size) == "string" then size = s[SIZES[size]] end
    if not pcall(fs.SetFont, fs, NC:Font(), size or s.fontSize, outline or s.fontOutline) then
      pcall(fs.SetFont, fs, STANDARD_TEXT_FONT, size or s.fontSize, outline or s.fontOutline)
    end
    fs:SetShadowOffset(1, -1)
    fs:SetShadowColor(0, 0, 0, 1)
    fs:SetTextColor(unpackColor(colorOf(color, s.colors.text)))
    return fs
  end

  -- New styled FontString on a frame.
  function NC:CreateText(parent, text, size, color, layer)
    local fs = parent:CreateFontString(nil, layer or "OVERLAY")
    NC:StyleFont(fs, size, color)
    fs:SetJustifyH("LEFT")
    fs:SetText(text or "")
    return fs
  end

  ---------------------------------------------------------------------------
  -- Pixel-exact edges. A 1-unit line can be thinner than one screen pixel at
  -- small UI scales and the game then drops some sides; snapping each line
  -- to the nearest real pixel keeps all four visible (technique from the
  -- Paladin Toolkit's Theme.Edge).
  ---------------------------------------------------------------------------
  local styled = setmetatable({}, { __mode = "k" }) -- frame -> true

  local function pixelSize(frame, size)
    if PixelUtil and PixelUtil.GetNearestPixelSize and frame.GetEffectiveScale then
      local okScale, scale = pcall(frame.GetEffectiveScale, frame)
      if okScale and type(scale) == "number" and scale > 0 then
        local ok, v = pcall(PixelUtil.GetNearestPixelSize, size, scale, size)
        if ok and type(v) == "number" and v > 0 then return v end
      end
    end
    return size
  end

  local EDGE_SPEC = {
    { "TOPLEFT", "TOPRIGHT", true }, { "BOTTOMLEFT", "BOTTOMRIGHT", true },
    { "TOPLEFT", "BOTTOMLEFT", false }, { "TOPRIGHT", "BOTTOMRIGHT", false },
  }

  local function updateEdges(frame)
    local st = frame.nyteStyle
    if not st or not st.edges then return end
    local px = pixelSize(frame, st.borderSize)
    for _, t in ipairs(st.edges) do
      if t.nyteHorizontal then t:SetHeight(px) else t:SetWidth(px) end
    end
  end

  local function makeEdges(frame, layer)
    local edges = {}
    for i, s in ipairs(EDGE_SPEC) do
      local t = frame:CreateTexture(nil, layer or "OVERLAY", nil, 7)
      t:SetTexture(FLAT)
      if t.SetSnapToPixelGrid then
        pcall(t.SetSnapToPixelGrid, t, false)
        pcall(t.SetTexelSnappingBias, t, 0)
      end
      t:SetPoint(s[1])
      t:SetPoint(s[2])
      t.nyteHorizontal = s[3]
      edges[i] = t
    end
    return edges
  end

  ---------------------------------------------------------------------------
  -- StyleFrame(frame, opts): flat background + pixel border, no Blizzard
  -- textures. Calling it again restyles in place (no new textures).
  -- opts (all optional):
  --   bg          = color name or {r,g,b,a}   (default "bg"); false = no fill
  --   border      = color name or {r,g,b,a}   (default "border"); false = no border
  --   borderSize  = number                    (default style.borderSize)
  --   alpha       = number, overrides the bg alpha
  --   layer       = draw layer for the border (default "OVERLAY")
  -- Returns the frame.
  ---------------------------------------------------------------------------
  local function applyStyle(frame, opts)
    local s = NC.style
    local st = frame.nyteStyle
    if not st then
      st = {}
      frame.nyteStyle = st
    end
    st.opts = opts

    if opts.bg ~= false then
      if not st.bg then
        st.bg = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
        st.bg:SetTexture(FLAT)
        st.bg:SetAllPoints()
      end
      st.bg:SetVertexColor(unpackColor(colorOf(opts.bg, s.colors.bg), opts.alpha))
      st.bg:Show()
    elseif st.bg then
      st.bg:Hide()
    end

    st.borderSize = opts.borderSize or s.borderSize
    if opts.border ~= false then
      if not st.edges then
        st.edges = makeEdges(frame, opts.layer)
        if frame.HookScript and not st.hooked then
          st.hooked = true
          pcall(frame.HookScript, frame, "OnSizeChanged", updateEdges)
          pcall(frame.HookScript, frame, "OnShow", updateEdges)
        end
      end
      local r, g, b, a = unpackColor(colorOf(opts.border, s.colors.border))
      for _, t in ipairs(st.edges) do
        t:SetVertexColor(r, g, b, a)
        t:Show()
      end
      updateEdges(frame)
    elseif st.edges then
      for _, t in ipairs(st.edges) do t:Hide() end
    end

    styled[frame] = true
    return frame
  end

  local function isProtected(frame)
    if not frame.IsProtected then return false end
    local ok, p = pcall(frame.IsProtected, frame)
    return ok and p and true or false
  end

  function NC:StyleFrame(frame, opts)
    if not frame then return frame end
    opts = opts or {}
    if NC.InCombat() and isProtected(frame) then
      NC:AfterCombat(function() applyStyle(frame, opts) end, frame)
      return frame
    end
    return applyStyle(frame, opts)
  end

  -- Recolor just the border / background of a styled frame (cheap; no
  -- textures created). Colors: name or {r,g,b,a}, or r, g, b, a numbers.
  local function toColor(r, g, b, a)
    if type(r) == "number" then return { r, g, b, a or 1 } end
    return r
  end

  function NC:SetBorderColor(frame, r, g, b, a)
    local st = frame and frame.nyteStyle
    if not st or not st.edges then return end
    local cr, cg, cb, ca = unpackColor(colorOf(toColor(r, g, b, a), NC.style.colors.border))
    for _, t in ipairs(st.edges) do t:SetVertexColor(cr, cg, cb, ca) end
  end

  function NC:SetBackgroundColor(frame, r, g, b, a)
    local st = frame and frame.nyteStyle
    if not st or not st.bg then return end
    st.bg:SetVertexColor(unpackColor(colorOf(toColor(r, g, b, a), NC.style.colors.bg)))
  end

  -- Re-measure every border when the UI scale changes.
  local function remeasureAll()
    for frame in pairs(styled) do updateEdges(frame) end
  end
  NC:On("UI_SCALE_CHANGED", remeasureAll)
  NC:On("DISPLAY_SIZE_CHANGED", remeasureAll)

  ---------------------------------------------------------------------------
  -- Button states. ApplyButtonStates(button) gives a styled Button the shared
  -- normal / hover / pressed / selected / disabled colors. Set
  -- button.nyteSelected = true (then call button:NyteRefresh()) for tabs.
  ---------------------------------------------------------------------------
  local function refreshButton(b)
    local c = NC.style.colors
    local col
    if b.IsEnabled and not b:IsEnabled() then col = c.disabled
    elseif b.nyteDown then col = c.down
    elseif b.nyteSelected then col = c.selected
    elseif b.nyteOver then col = c.hover
    else col = c.button end
    NC:SetBackgroundColor(b, col)
    if b.nyteText then
      local tc = (b.IsEnabled and not b:IsEnabled()) and c.textDim or c.text
      b.nyteText:SetTextColor(unpackColor(tc))
    end
  end

  function NC:ApplyButtonStates(b)
    if not b.nyteStyle then NC:StyleFrame(b, { bg = "button" }) end
    b.NyteRefresh = refreshButton
    b:HookScript("OnEnter", function(self) self.nyteOver = true refreshButton(self) end)
    b:HookScript("OnLeave", function(self) self.nyteOver = false self.nyteDown = false refreshButton(self) end)
    b:HookScript("OnMouseDown", function(self) self.nyteDown = true refreshButton(self) end)
    b:HookScript("OnMouseUp", function(self) self.nyteDown = false refreshButton(self) end)
    pcall(b.HookScript, b, "OnEnable", refreshButton)
    pcall(b.HookScript, b, "OnDisable", refreshButton)
    refreshButton(b)
    return b
  end

  ---------------------------------------------------------------------------
  -- StyleIcon(texture, opts): standard trim + inset. The texture is placed
  -- inside a frame (default: its parent) that gets a black fill, so the inset
  -- shows as a 1 px border.
  -- opts: { inset = number (default style.iconInset), noInset = bool,
  --         frame = the frame to fill instead of the parent }
  -- An icon that must not cover its whole parent: use NC:CreateIcon, or pass
  -- noInset and position it yourself.
  ---------------------------------------------------------------------------
  function NC:StyleIcon(texture, opts)
    if not texture then return texture end
    opts = opts or {}
    local t = NC.style.iconTrim
    texture:SetTexCoord(t, 1 - t, t, 1 - t)
    if opts.noInset then return texture end
    local parent = opts.frame or (texture.GetParent and texture:GetParent())
    if not parent then return texture end
    local function apply()
      local inset = pixelSize(parent, opts.inset or NC.style.iconInset)
      texture:ClearAllPoints()
      texture:SetPoint("TOPLEFT", parent, "TOPLEFT", inset, -inset)
      texture:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -inset, inset)
      if not parent.nyteIconBg then
        parent.nyteIconBg = parent:CreateTexture(nil, "BACKGROUND", nil, -8)
        parent.nyteIconBg:SetTexture(FLAT)
        parent.nyteIconBg:SetAllPoints()
      end
      parent.nyteIconBg:SetVertexColor(unpackColor(NC.style.colors.border))
    end
    if NC.InCombat() and isProtected(parent) then
      NC:AfterCombat(apply, texture)
    else
      apply()
    end
    return texture
  end

  -- CreateIcon(parent, size, texturePath): a small holder frame with a styled
  -- icon texture inside (holder.icon). Position the holder like any frame;
  -- the icon never stretches over the parent.
  function NC:CreateIcon(parent, size, texturePath)
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetSize(size or 16, size or 16)
    holder.icon = holder:CreateTexture(nil, "ARTWORK")
    if texturePath then holder.icon:SetTexture(texturePath) end
    NC:StyleIcon(holder.icon)
    return holder
  end

  ---------------------------------------------------------------------------
  -- AddBorder(frame, color, opts): an extra pixel border on its own child
  -- frame, so one frame can show several (its StyleFrame edge plus, say, a
  -- red "missing" edge). Returns the border frame: :Show() / :Hide(), and
  -- recolor it with NC:SetBorderColor(border, ...).
  -- opts: { size = px (default style.borderSize), offset = px outward
  --         (negative = inward, default 0), key = name to reuse one border }
  -- Calling it again with the same key returns the same border, recolored.
  ---------------------------------------------------------------------------
  function NC:AddBorder(frame, color, opts)
    if not frame then return nil end
    opts = opts or {}
    frame.nyteBorders = frame.nyteBorders or {}
    local key = opts.key or (#frame.nyteBorders + 1)
    local b = frame.nyteBorders[key]
    if not b then
      b = CreateFrame("Frame", nil, frame)
      b:SetFrameLevel((frame.GetFrameLevel and frame:GetFrameLevel() or 0) + 2)
      local o = opts.offset or 0
      b:SetPoint("TOPLEFT", frame, "TOPLEFT", -o, o)
      b:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", o, -o)
      if b.EnableMouse then b:EnableMouse(false) end
      frame.nyteBorders[key] = b
    end
    applyStyle(b, { bg = false, border = color or "danger", borderSize = opts.size })
    b:Show()
    return b
  end

  ---------------------------------------------------------------------------
  -- Glow: ShowGlow(frame, opts) / HideGlow(frame). A soft pulsing edge around
  -- a frame for "ready" or "max stacks". Made of plain textures on a child
  -- frame: safe on secure buttons and in combat (no Blizzard glow code).
  -- opts: { color = name or {r,g,b,a} (default "accent"), size = px outward
  --         (default 3), pulse = false to hold steady }
  -- Calling ShowGlow again just updates the color and size.
  ---------------------------------------------------------------------------
  local function glowFrame(frame)
    local g = frame.nyteGlow
    if g then return g end
    g = CreateFrame("Frame", nil, frame)
    g:SetFrameLevel((frame.GetFrameLevel and frame:GetFrameLevel() or 0) + 3)
    if g.EnableMouse then g:EnableMouse(false) end
    g.outer = makeEdges(g, "OVERLAY") -- soft wide edge
    g.inner = makeEdges(g, "OVERLAY") -- bright 1 px edge
    for _, t in ipairs(g.outer) do pcall(t.SetBlendMode, t, "ADD") end
    if g.CreateAnimationGroup then
      local ok, ag = pcall(g.CreateAnimationGroup, g)
      if ok and ag then
        local a = ag:CreateAnimation("Alpha")
        a:SetFromAlpha(1)
        a:SetToAlpha(0.35)
        a:SetDuration(0.6)
        ag:SetLooping("BOUNCE")
        g.pulse = ag
      end
    end
    frame.nyteGlow = g
    return g
  end

  local function sizeEdges(edges, px)
    for _, t in ipairs(edges) do
      if t.nyteHorizontal then t:SetHeight(px) else t:SetWidth(px) end
    end
  end

  function NC:ShowGlow(frame, opts)
    if not frame then return nil end
    opts = opts or {}
    local g = glowFrame(frame)
    local size = opts.size or 3
    g:ClearAllPoints()
    g:SetPoint("TOPLEFT", frame, "TOPLEFT", -size, size)
    g:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", size, -size)
    local r, gg, b = unpackColor(colorOf(opts.color, NC.style.colors.accent))
    for _, t in ipairs(g.outer) do t:SetVertexColor(r, gg, b, 0.45) end
    for _, t in ipairs(g.inner) do t:SetVertexColor(r, gg, b, 1) end
    sizeEdges(g.outer, pixelSize(g, size))
    sizeEdges(g.inner, pixelSize(g, 1))
    g:Show()
    if g.pulse then
      if opts.pulse == false then
        g.pulse:Stop()
        if g.SetAlpha then g:SetAlpha(1) end
      elseif not g.pulse:IsPlaying() then
        g.pulse:Play()
      end
    end
    return g
  end

  function NC:HideGlow(frame)
    local g = frame and frame.nyteGlow
    if not g then return end
    if g.pulse then g.pulse:Stop() end
    g:Hide()
  end

  ---------------------------------------------------------------------------
  -- Colors
  ---------------------------------------------------------------------------
  local FALLBACK_CLASS = {
    WARRIOR = { 0.78, 0.61, 0.43 }, PALADIN = { 0.96, 0.55, 0.73 }, HUNTER = { 0.67, 0.83, 0.45 },
    ROGUE = { 1, 0.96, 0.41 }, PRIEST = { 1, 1, 1 }, DEATHKNIGHT = { 0.77, 0.12, 0.23 },
    SHAMAN = { 0, 0.44, 0.87 }, MAGE = { 0.25, 0.78, 0.92 }, WARLOCK = { 0.53, 0.53, 0.93 },
    MONK = { 0, 1, 0.6 }, DRUID = { 1, 0.49, 0.04 }, DEMONHUNTER = { 0.64, 0.19, 0.79 },
    EVOKER = { 0.2, 0.58, 0.5 },
  }

  local function classToken(unitOrClass)
    if type(unitOrClass) ~= "string" then return nil end
    local upper = string.upper(unitOrClass)
    if FALLBACK_CLASS[upper] or (RAID_CLASS_COLORS and RAID_CLASS_COLORS[upper]) then return upper end
    if UnitClass then
      local ok, _, token = pcall(UnitClass, unitOrClass)
      -- tokens are plain strings; a secret value fails type() == "string" use
      if ok and type(token) == "string" then
        local okUpper, t = pcall(string.upper, token)
        if okUpper then return t end
      end
    end
    return nil
  end

  -- r, g, b for a unit ("party1") or class token ("PALADIN"). Respects
  -- CUSTOM_CLASS_COLORS. Unknown: the dim text color.
  function NC:ClassColor(unitOrClass)
    local token = classToken(unitOrClass)
    local c = token and ((CUSTOM_CLASS_COLORS and CUSTOM_CLASS_COLORS[token])
      or (RAID_CLASS_COLORS and RAID_CLASS_COLORS[token]))
    if type(c) == "table" and c.r then return c.r, c.g, c.b end
    c = token and FALLBACK_CLASS[token]
    if c then return c[1], c[2], c[3] end
    local d = NC.style.colors.textDim
    return d[1], d[2], d[3]
  end

  local FALLBACK_QUALITY = {
    [0] = { 0.62, 0.62, 0.62 }, [1] = { 1, 1, 1 }, [2] = { 0.12, 1, 0 }, [3] = { 0, 0.44, 0.87 },
    [4] = { 0.64, 0.21, 0.93 }, [5] = { 1, 0.5, 0 }, [6] = { 0.9, 0.8, 0.5 }, [7] = { 0, 0.8, 1 },
    [8] = { 0, 0.8, 1 },
  }

  -- r, g, b for an item quality (0 poor ... 7 heirloom).
  function NC:QualityColor(quality)
    quality = tonumber(quality)
    if not quality then return 1, 1, 1 end
    local api = (C_Item and C_Item.GetItemQualityColor) or GetItemQualityColor
    if api then
      local ok, r, g, b = pcall(api, quality)
      if ok and type(r) == "number" then return r, g, b end
    end
    local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
    if type(c) == "table" and c.r then return c.r, c.g, c.b end
    c = FALLBACK_QUALITY[quality]
    if c then return c[1], c[2], c[3] end
    return 1, 1, 1
  end
end
