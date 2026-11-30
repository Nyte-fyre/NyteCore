-- Serialize.lua: shareable strings for settings.
--
--   local str = NyteCore:Export(tbl [, kind])
--   local tbl, err = NyteCore:Import(str [, expectedKind])
--
-- Format:  NYTE<format>:<adler32 hex>:<LibDeflate EncodeForPrint(CompressDeflate(LibSerialize(payload)))>
-- payload: { kind = <string or nil>, data = <tbl> }
--
-- LibSerialize never runs code from a string, and every step of Import is
-- guarded: a damaged, truncated, foreign or newer-format string returns
-- nil plus a readable message, never a Lua error. kind (e.g. the addon name)
-- lets an addon refuse a string meant for another addon. Checking the
-- values inside is the importing addon's job (see db:ImportProfile, which
-- fills defaults and runs migrations).
local copy = select(2, ...).NyteCoreCopy
copy.files[#copy.files + 1] = function(NC)
  NC.EXPORT_PREFIX = "NYTE"
  NC.EXPORT_FORMAT = 1
  local MAX_LEN = 2 * 1024 * 1024 -- longer than any settings string should be

  local function libs()
    local LS = LibStub and LibStub("LibSerialize", true)
    local LD = LibStub and LibStub("LibDeflate", true)
    return LS, LD
  end

  -- Export(tbl [, kind]) -> string, or nil + message
  function NC:Export(tbl, kind)
    if type(tbl) ~= "table" then return nil, "nothing to export (expected a table)." end
    local LS, LD = libs()
    if not (LS and LD) then return nil, "export libraries are missing." end
    local ok, result = pcall(function()
      local serialized = LS:Serialize({ kind = kind, data = tbl })
      local compressed = LD:CompressDeflate(serialized, { level = 9 })
      local encoded = LD:EncodeForPrint(compressed)
      return string.format("%s%d:%08x:%s", NC.EXPORT_PREFIX, NC.EXPORT_FORMAT, LD:Adler32(serialized), encoded)
    end)
    if not ok then return nil, "couldn't export: " .. tostring(result) end
    return result
  end

  local function decode(str, expectedKind)
    if type(str) ~= "string" then return nil, "nothing to import." end
    if #str > MAX_LEN then return nil, "that string is far too long to be Nyte settings." end
    -- pasting often adds spaces or line breaks; EncodeForPrint never uses them
    str = str:gsub("%s+", "")
    if str == "" then return nil, "paste a string first." end
    local format, sum, body = str:match("^" .. NC.EXPORT_PREFIX .. "(%d+):(%x+):(.+)$")
    if not format then
      if str:match("^[%u%d]+%d:") then
        return nil, "that string is from another addon, not a Nyte UI export."
      end
      return nil, "that isn't a Nyte UI export string."
    end
    format = tonumber(format)
    if format > NC.EXPORT_FORMAT then
      return nil, "that string was made by a newer version of Nyte UI; update NyteCore to import it."
    end
    local LS, LD = libs()
    if not (LS and LD) then return nil, "import libraries are missing." end
    local compressed = LD:DecodeForPrint(body)
    if not compressed then return nil, "the string is damaged (it may have been cut off while copying)." end
    local serialized = LD:DecompressDeflate(compressed)
    if not serialized then return nil, "the string is damaged (it may have been cut off while copying)." end
    if string.format("%08x", LD:Adler32(serialized)) ~= sum:lower() then
      return nil, "the string is damaged (checksum doesn't match)."
    end
    local okDes, payload = LS:Deserialize(serialized)
    if not okDes or type(payload) ~= "table" or type(payload.data) ~= "table" then
      return nil, "the string is damaged (its contents can't be read)."
    end
    if expectedKind ~= nil and payload.kind ~= expectedKind then
      if payload.kind then
        return nil, "that string is for " .. tostring(payload.kind) .. ", not " .. tostring(expectedKind) .. "."
      end
      return nil, "that string isn't for " .. tostring(expectedKind) .. "."
    end
    return payload.data, payload.kind
  end

  -- Import(str [, expectedKind]) -> tbl, kind   or   nil, message
  function NC:Import(str, expectedKind)
    local ok, data, extra = pcall(decode, str, expectedKind)
    if not ok then return nil, "the string is damaged (" .. tostring(data) .. ")." end
    return data, extra
  end

  ---------------------------------------------------------------------------
  -- ShowTextWindow{ title, text, note, button, onAccept(text) -> ok, msg }
  -- A copy / paste window. With text it opens selected for Ctrl+C; with
  -- button + onAccept it is a paste box (the window stays open on failure
  -- and shows the message).
  ---------------------------------------------------------------------------
  local tw

  local function buildTextWindow()
    local s = NC.style
    tw = NC:CreatePanel(UIParent, "NyteCoreTextWindow")
    tw:SetSize(460, 300)
    tw:SetPoint("CENTER")
    tw:SetFrameStrata("FULLSCREEN_DIALOG")
    tw:SetClampedToScreen(true)
    tw:EnableMouse(true)
    tw:SetMovable(true)
    tw:RegisterForDrag("LeftButton")
    tw:SetScript("OnDragStart", tw.StartMoving)
    tw:SetScript("OnDragStop", tw.StopMovingOrSizing)
    tinsert(UISpecialFrames, "NyteCoreTextWindow")
    tw.title = NC:CreateText(tw, "", "section", "accent")
    tw.title:SetPoint("TOPLEFT", s.pad, -12)
    local close = NC:CreateButton(tw, "X", function() tw:Hide() end, 22)
    close:SetPoint("TOPRIGHT", -8, -8)
    tw.note = NC:CreateText(tw, "", "small", "textDim")
    tw.note:SetPoint("TOPLEFT", s.pad, -34)
    tw.note:SetWidth(430)

    local well = CreateFrame("Frame", nil, tw)
    well:SetPoint("TOPLEFT", s.pad, -54)
    well:SetPoint("BOTTOMRIGHT", -s.pad, 44)
    NC:StyleFrame(well, { bg = "bgAlt" })
    local scroll = CreateFrame("ScrollFrame", nil, well)
    scroll:SetPoint("TOPLEFT", 4, -4)
    scroll:SetPoint("BOTTOMRIGHT", -4, 4)
    local e = CreateFrame("EditBox", nil, scroll)
    e:SetMultiLine(true)
    e:SetAutoFocus(false)
    e:SetWidth(420)
    NC:StyleFont(e, "small")
    e:SetScript("OnEscapePressed", function() tw:Hide() end)
    e:SetScript("OnCursorChanged", function(self, _, y, _, h)
      -- keep the cursor in view while typing / pasting
      local top, height = scroll:GetVerticalScroll() or 0, scroll:GetHeight() or 0
      y = -(y or 0)
      if y < top then scroll:SetVerticalScroll(y)
      elseif y + (h or 0) > top + height then scroll:SetVerticalScroll(y + (h or 0) - height) end
    end)
    scroll:SetScrollChild(e)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
      local range = self:GetVerticalScrollRange() or 0
      local v = math.max(0, math.min(range, (self:GetVerticalScroll() or 0) - delta * 30))
      self:SetVerticalScroll(v)
    end)
    well:EnableMouse(true)
    well:SetScript("OnMouseDown", function() e:SetFocus() end)
    tw.editBox = e

    tw.status = NC:CreateText(tw, "", "small")
    tw.status:SetPoint("BOTTOMLEFT", s.pad, 18)
    tw.status:SetWidth(300)
    tw.accept = NC:CreateButton(tw, "Import", function()
      if not tw.onAccept then return end
      local ok, msg = tw.onAccept(e:GetText() or "")
      local c = s.colors[ok and "ok" or "danger"]
      tw.status:SetText(msg or "")
      tw.status:SetTextColor(c[1], c[2], c[3], 1)
      if ok then tw:Hide() end
    end, 100)
    tw.accept:SetPoint("BOTTOMRIGHT", -s.pad, 12)
    tw:Hide()
  end

  function NC:ShowTextWindow(opts)
    opts = opts or {}
    if not tw then buildTextWindow() end
    tw.title:SetText(opts.title or "Nyte UI")
    tw.note:SetText(opts.note or "")
    tw.status:SetText("")
    tw.onAccept = opts.onAccept
    tw.accept:SetLabel(opts.button or "Import")
    tw.accept:SetShown(opts.onAccept ~= nil)
    tw.editBox:SetText(opts.text or "")
    tw:Show()
    tw.editBox:SetFocus()
    if opts.text and opts.text ~= "" then tw.editBox:HighlightText() end
    return tw
  end
end
