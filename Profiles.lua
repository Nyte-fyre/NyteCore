-- Profiles.lua: the built-in "Profiles" tab of the Nyte UI window. It
-- appears once any addon has called NewDB. Profiles are suite-wide: switch,
-- create, rename, copy, reset and delete act on every Nyte addon's db at
-- once (each addon keeps its own settings under that profile name). Export
-- and import stay per addon. Destructive buttons need a second click
-- within 3 seconds.
local copy = select(2, ...).NyteCoreCopy
copy.files[#copy.files + 1] = function(NC)
  local shareAddon -- addon picked in the Share section
  local newName = ""
  local nameBox
  local copyFrom, deleteName
  local status

  -- Result line under "Active profile" (always on screen) plus a chat line.
  local function say(msg, isError)
    if status then
      status:SetText(msg or "")
      local c = NC.style.colors[isError and "danger" or "ok"]
      status:SetTextColor(c[1], c[2], c[3], 1)
    end
    if msg and msg ~= "" then
      NC:Print(isError and NC:Color("danger", msg) or msg)
    end
  end

  -- result of a call: true / name, or nil + message
  local function report(okMsg, ok, err)
    if ok then say(okMsg) else say(err or "that didn't work.", true) end
    NC:RefreshSettings()
    return ok
  end

  local function current() return (NC:GetSuiteProfile()) end

  local function otherProfiles()
    local out, cur = {}, current()
    for _, n in ipairs(NC:ListAllProfiles()) do
      if n ~= cur then out[#out + 1] = n end
    end
    return out
  end

  local function shareDb()
    if not shareAddon or not NC.dbs[shareAddon] then shareAddon = NC.dbOrder[1] end
    return shareAddon and NC.dbs[shareAddon]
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

  -- Creates `name` in every addon (from defaults, or as a copy of each
  -- addon's own `source` profile), then switches everything to it.
  local function createAll(name, source)
    if type(name) ~= "string" or name:gsub("%s", "") == "" then return say("type a profile name first.", true) end
    local made
    for _, db in ipairs(NC.ReadyDBs()) do
      local n, err = db:NewProfile(name, source and db.acct.profiles[source] and source or nil)
      if not n then return say(db.addon .. ": " .. tostring(err), true) end
      made = n
    end
    newName = ""
    return report("created and switched to '" .. tostring(made) .. "'.", NC:SetProfileAll(made))
  end

  -- Runs fn(db) for every addon that has profile `name`; one status line.
  local function eachWith(name, fn, okMsg)
    local errs = {}
    for _, db in ipairs(NC.ReadyDBs()) do
      if db.acct.profiles[name] then
        local ok, err = fn(db)
        if not ok then errs[#errs + 1] = db.addon .. ": " .. tostring(err) end
      end
    end
    if #errs > 0 then return report(nil, nil, table.concat(errs, "; ")) end
    return report(okMsg, true)
  end

  local function build(parent)
    local W = 270
    local y = 0
    local function place(w, x, gap)
      w:SetPoint("TOPLEFT", parent, "TOPLEFT", x or 0, y)
      y = y - (w:GetHeight() or 20) - (gap or NC.style.gap)
      return w
    end

    place(NC:CreateHeader(parent, "Profile for every Nyte addon", 560))
    local active = place(NC:CreateDropdown(parent, "Active profile",
      function() return NC:ListAllProfiles() end,
      current,
      function(v) report("every Nyte addon now uses '" .. tostring(v) .. "'.", NC:SetProfileAll(v)) end, W))
    local mixedNote = CreateFrame("Frame", nil, parent)
    mixedNote:SetSize(280, 20)
    mixedNote:SetPoint("LEFT", active, "RIGHT", 10, 0)
    mixedNote.text = NC:CreateText(mixedNote, "", "small", "danger")
    mixedNote.text:SetPoint("LEFT")
    mixedNote.text:SetWidth(280)
    mixedNote.Refresh = function(self)
      local _, mixed = NC:GetSuiteProfile()
      self.text:SetText(mixed and "addons are on different profiles; pick one to line them up" or "")
    end
    status = NC:CreateText(parent, "", "small")
    status:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y)
    status:SetWidth(560)
    y = y - 16

    place(NC:CreateHeader(parent, "New profile", 560))
    nameBox = NC:CreateEditBox(parent, "Name", function() return newName end, function(v) newName = v end, W)
    place(nameBox, 0, 8)
    local create = NC:CreateButton(parent, "Create from defaults", function()
      newName = nameBox.editBox:GetText() or newName
      createAll(newName, nil)
    end)
    create:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y)
    local dup = NC:CreateButton(parent, "Copy of current", function()
      newName = nameBox.editBox:GetText() or newName
      createAll(newName, current())
    end)
    dup:SetPoint("LEFT", create, "RIGHT", 6, 0)
    y = y - NC.style.buttonHeight - 14

    place(NC:CreateHeader(parent, "Current profile", 560))
    place(NC:CreateEditBox(parent, "Rename to", current, function(v)
      local old = current()
      local ok, err = NC:ForEachDB("RenameProfile", old, v)
      report(ok and ("renamed to '" .. tostring(v) .. "'.") or nil, ok, err)
    end, W))
    place(NC:CreateDropdown(parent, "Copy from", otherProfiles,
      function() return copyFrom end, function(v) copyFrom = v end, W), 0, 8)
    local copyBtn = confirmButton(parent, "Copy into current", function()
      if not copyFrom then return say("pick a profile to copy from.", true) end
      -- addons that don't have the source profile keep their settings
      eachWith(copyFrom, function(db) return db:CopyProfile(copyFrom) end,
        "copied '" .. copyFrom .. "' into '" .. current() .. "'.")
    end, 140)
    copyBtn:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y)
    local resetBtn = confirmButton(parent, "Reset to defaults", function()
      report("'" .. current() .. "' is back to defaults in every Nyte addon.", NC:ForEachDB("ResetProfile"))
    end, 140)
    resetBtn:SetPoint("LEFT", copyBtn, "RIGHT", 6, 0)
    y = y - NC.style.buttonHeight - 14

    place(NC:CreateHeader(parent, "Share (one addon at a time)", 560))
    place(NC:CreateDropdown(parent, "Addon", function() return NC.dbOrder end,
      function() local d = shareDb() return d and d.addon end,
      function(v) shareAddon = v end, W), 0, 8)
    local exportBtn = NC:CreateButton(parent, "Export current", function()
      local d = shareDb()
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
      local d = shareDb()
      local name = nameBox.editBox:GetText() or ""
      if name:gsub("%s", "") == "" then name = "Imported" end
      NC:ShowTextWindow({
        title = "Import into " .. d.addon,
        note = "Paste an export string (Ctrl+V). It becomes " .. d.addon .. "'s profile '" .. name
          .. "' (type another name under New profile first to change it). Pick it as the active profile to use it.",
        buttons = {
          { text = "Import", onClick = function(text)
            local n, err = d:ImportProfile(text, name)
            if not n then return false, err end
            say("imported '" .. n .. "' into " .. d.addon .. ". Pick it as the active profile to use it.")
            NC:RefreshSettings()
            return true
          end },
          { text = "Check", onClick = function(text)
            local changes, count = d:PreviewImport(text)
            if not changes then return false, count end
            if count == 0 then return true, "readable; same as your current profile.", true end
            local names = {}
            for i = 1, math.min(3, #changes) do names[i] = changes[i][1] end
            return true, string.format("readable; %d difference%s from your current profile (%s%s).",
              count, count == 1 and "" or "s", table.concat(names, ", "), count > 3 and ", ..." or ""), true
          end },
        },
      })
    end, 170)
    importBtn:SetPoint("LEFT", exportBtn, "RIGHT", 6, 0)
    y = y - NC.style.buttonHeight - 14

    place(NC:CreateHeader(parent, "Delete", 560))
    place(NC:CreateDropdown(parent, "Profile", otherProfiles,
      function() return deleteName end, function(v) deleteName = v end, W), 0, 8)
    local delBtn = confirmButton(parent, "Delete profile", function()
      if not deleteName then return say("pick a profile to delete.", true) end
      local name = deleteName
      deleteName = nil
      eachWith(name, function(db) return db:DeleteProfile(name) end, "deleted '" .. name .. "' from every Nyte addon.")
    end, 140)
    delBtn:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y)
    y = y - NC.style.buttonHeight - 14

    local note = NC:CreateText(parent,
      "Profiles are shared by all your characters; each character remembers which one it uses. "
      .. "Each Nyte addon keeps its own settings (and frame positions) under the profile name. "
      .. "A copy of the active profile is also kept per character in case a settings file fails to load.",
      "small", "textDim")
    note:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y)
    note:SetWidth(560)
    return -y + 52
  end

  -- Called by NewDB: adds the tab the first time a db exists.
  function NC.EnsureProfilesModule()
    if NC.modules and NC.modules.profiles then return end
    NC:RegisterModule("profiles", { title = "Profiles", order = 900, build = build })
  end
  if #NC.dbOrder > 0 then NC.EnsureProfilesModule() end
end
