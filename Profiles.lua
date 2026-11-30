-- Profiles.lua: the built-in "Profiles" tab of the Nyte UI window. It
-- appears once any addon has called NewDB and manages every Nyte db:
-- switch, create, copy, rename, reset, delete. Destructive buttons need a
-- second click within 3 seconds.
local _, NC = ...
NC = NC or _G.NyteCore

local selected  -- addon name whose profiles are shown
local newName = ""
local nameBox
local copyFrom, deleteName
local status

local function db()
  if not selected or not NC.dbs[selected] then selected = NC.dbOrder[1] end
  return selected and NC.dbs[selected]
end

local function say(msg, isError)
  if status then
    status:SetText(msg or "")
    local c = NC.style.colors[isError and "danger" or "ok"]
    status:SetTextColor(c[1], c[2], c[3], 1)
  end
end

-- result of a db call: true / name, or nil + message
local function report(okMsg, ok, err)
  if ok then say(okMsg) else say(err or "that didn't work.", true) end
  NC:RefreshSettings()
  return ok
end

local function otherProfiles()
  local d = db()
  local out = {}
  if not d then return out end
  for _, n in ipairs(d:ListProfiles()) do
    if n ~= d:GetProfileName() then out[#out + 1] = n end
  end
  return out
end

-- Button that runs action only on a second click within 3 seconds.
local function confirmButton(parent, text, action, width)
  local b
  local function disarm()
    b.armed = false
    b:SetLabel(text)
  end
  b = NC:CreateButton(parent, text, function()
    if b.armed then
      disarm()
      action()
    else
      b.armed = true
      b:SetLabel("Click again")
      if C_Timer and C_Timer.After then C_Timer.After(3, function() if b.armed then disarm() end end) end
    end
  end, width)
  return b
end

local function build(parent)
  local W = 270
  local y = 0
  local function place(w, x, gap)
    w:SetPoint("TOPLEFT", parent, "TOPLEFT", x or 0, y)
    y = y - (w:GetHeight() or 20) - (gap or NC.style.gap)
    return w
  end

  place(NC:CreateHeader(parent, "Addon", 560))
  place(NC:CreateDropdown(parent, "Settings of", function() return NC.dbOrder end,
    function() return selected or NC.dbOrder[1] end,
    function(v) selected = v copyFrom, deleteName = nil, nil say("") end, W))
  local active = place(NC:CreateDropdown(parent, "Active profile",
    function() local d = db() return d and d:ListProfiles() or {} end,
    function() local d = db() return d and d:GetProfileName() end,
    function(v) local d = db() report("now using '" .. tostring(v) .. "'.", d:SetProfile(v)) end, W), 0, 14)

  place(NC:CreateHeader(parent, "New profile", 560))
  nameBox = NC:CreateEditBox(parent, "Name", function() return newName end, function(v) newName = v end, W)
  place(nameBox, 0, 8)
  local create = NC:CreateButton(parent, "Create from defaults", function()
    local d = db()
    newName = nameBox.editBox:GetText() or newName
    local n, err = d:NewProfile(newName)
    if n then
      newName = ""
      return report("created and switched to '" .. n .. "'.", d:SetProfile(n))
    end
    report(nil, nil, err)
  end)
  create:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y)
  local dup = NC:CreateButton(parent, "Copy of current", function()
    local d = db()
    newName = nameBox.editBox:GetText() or newName
    local n, err = d:NewProfile(newName, d:GetProfileName())
    if n then
      newName = ""
      return report("created and switched to '" .. n .. "'.", d:SetProfile(n))
    end
    report(nil, nil, err)
  end)
  dup:SetPoint("LEFT", create, "RIGHT", 6, 0)
  y = y - NC.style.buttonHeight - 14

  place(NC:CreateHeader(parent, "Current profile", 560))
  place(NC:CreateEditBox(parent, "Rename to",
    function() local d = db() return d and d:GetProfileName() end,
    function(v)
      local d = db()
      local n, err = d:RenameProfile(d:GetProfileName(), v)
      report(n and ("renamed to '" .. n .. "'.") or nil, n, err)
    end, W))
  place(NC:CreateDropdown(parent, "Copy from", otherProfiles,
    function() return copyFrom end, function(v) copyFrom = v end, W), 0, 8)
  local copyBtn = confirmButton(parent, "Copy into current", function()
    if not copyFrom then return say("pick a profile to copy from.", true) end
    local d = db()
    report("copied '" .. copyFrom .. "' into '" .. d:GetProfileName() .. "'.", d:CopyProfile(copyFrom))
  end, 140)
  copyBtn:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y)
  local resetBtn = confirmButton(parent, "Reset to defaults", function()
    local d = db()
    report("'" .. d:GetProfileName() .. "' is back to defaults.", d:ResetProfile())
  end, 140)
  resetBtn:SetPoint("LEFT", copyBtn, "RIGHT", 6, 0)
  local allBtn = NC:CreateButton(parent, "Use in every Nyte addon", function()
    local name = db():GetProfileName()
    local failed
    for _, addon in ipairs(NC.dbOrder) do
      local ok, err = NC.dbs[addon]:SetProfile(name)
      if not ok then failed = addon .. ": " .. tostring(err) end
    end
    if failed then report(nil, nil, failed) else report("every Nyte addon now uses '" .. name .. "'.", true) end
  end)
  allBtn:SetPoint("LEFT", resetBtn, "RIGHT", 6, 0)
  y = y - NC.style.buttonHeight - 14

  place(NC:CreateHeader(parent, "Share", 560))
  local exportBtn = NC:CreateButton(parent, "Export current", function()
    local d = db()
    local str, err = d:ExportProfile()
    if not str then return say(err, true) end
    NC:ShowTextWindow({
      title = "Export: " .. d.addon .. " / " .. d:GetProfileName(),
      note = "Press Ctrl+C to copy, then paste it on another character with Import.",
      text = str,
    })
  end, 140)
  exportBtn:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y)
  local importBtn = NC:CreateButton(parent, "Import as new profile", function()
    local d = db()
    local name = nameBox.editBox:GetText() or ""
    if name:gsub("%s", "") == "" then name = "Imported" end
    NC:ShowTextWindow({
      title = "Import into " .. d.addon,
      note = "Paste an export string (Ctrl+V). It becomes the profile '" .. name
        .. "' (type another name under New profile first to change it).",
      button = "Import",
      onAccept = function(text)
        local n, err = d:ImportProfile(text, name)
        if not n then return false, err end
        d:SetProfile(n)
        say("imported and switched to '" .. n .. "'.")
        NC:RefreshSettings()
        return true
      end,
    })
  end, 170)
  importBtn:SetPoint("LEFT", exportBtn, "RIGHT", 6, 0)
  y = y - NC.style.buttonHeight - 14

  place(NC:CreateHeader(parent, "Delete", 560))
  place(NC:CreateDropdown(parent, "Profile", otherProfiles,
    function() return deleteName end, function(v) deleteName = v end, W), 0, 8)
  local delBtn = confirmButton(parent, "Delete profile", function()
    if not deleteName then return say("pick a profile to delete.", true) end
    local d = db()
    local name = deleteName
    deleteName = nil
    report("deleted '" .. name .. "'.", d:DeleteProfile(name))
  end, 140)
  delBtn:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y)
  y = y - NC.style.buttonHeight - 14

  status = NC:CreateText(parent, "", "small")
  status:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y)
  status:SetWidth(560)
  local note = NC:CreateText(parent,
    "Profiles are shared by all your characters; each character remembers which one it uses. "
    .. "A copy of the active profile is also kept per character in case the settings file fails to load.",
    "small", "textDim")
  note:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y - 18)
  note:SetWidth(560)
  if active.Refresh then active:Refresh() end
  return -(y - 18) + 40
end

-- Called by NewDB: adds the tab the first time a db exists.
function NC.EnsureProfilesModule()
  if NC.modules and NC.modules.profiles then return end
  NC:RegisterModule("profiles", { title = "Profiles", order = 900, build = build })
end
if #NC.dbOrder > 0 then NC.EnsureProfilesModule() end
