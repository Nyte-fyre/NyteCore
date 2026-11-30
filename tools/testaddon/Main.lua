-- Test consumer for NyteCore embedding (made by tools\make-test-addons.ps1).
-- Waits for the elected NyteCore, then makes a db, a settings tab and a
-- movable box. Not for release.
local addon = ...
NyteCoreReady(function(NC)
  if not NC or (NC.version or 0) < 1 then
    print(addon .. ": needs NyteCore API 1")
    return
  end
  local db = NC:NewDB(addon, { note = "", enabled = true, size = 10 })

  local box = CreateFrame("Frame", addon .. "Box", UIParent)
  box:SetSize(220, 40)
  NC:StyleFrame(box)
  box.text = NC:CreateText(box, "", "small")
  box.text:SetPoint("CENTER")
  box.text:SetJustifyH("CENTER")
  box.text:SetText(addon .. "\nusing NyteCore build " .. NC.BUILD .. " from " .. NC.ADDON)
  local x = (addon == "NyteCoreTestA") and -260 or 260
  NC:RegisterMover(box, addon .. ":box", { "CENTER", x, 220 }, addon .. " box", db)

  NC:RegisterModule(addon, {
    title = addon:gsub("NyteCoreTest", "Test "),
    build = function(parent)
      local p = function() return db.profile end
      NC:StackWidgets(parent, {
        NC:CreateHeader(parent, addon .. " (saved in " .. addon .. "DB, per profile)", 560),
        NC:CreateCheck(parent, "Enabled", function() return p().enabled end, function(v) p().enabled = v end),
        NC:CreateSlider(parent, "Size", 1, 20, 1, function() return p().size end, function(v) p().size = v end),
        NC:CreateEditBox(parent, "Note", function() return p().note end, function(v) p().note = v end),
      }, 0, 0)
    end,
  }, db)
end)
