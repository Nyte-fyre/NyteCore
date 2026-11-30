-- Core.lua: the NyteCore namespace, event bus, AfterCombat queue, Print and
-- the /nyte slash command. Other Nyte addons check
--   NyteCore and NyteCore.version >= 1
-- before using anything here.
local copy = select(2, ...).NyteCoreCopy
copy.files[#copy.files + 1] = function(NC)
  ---------------------------------------------------------------------------
  -- Chat
  ---------------------------------------------------------------------------
  NC.PREFIX = "|cff8a7dffNyte UI|r: "

  function NC:Print(...)
    local parts = {}
    for i = 1, select("#", ...) do parts[#parts + 1] = tostring((select(i, ...))) end
    print(NC.PREFIX .. table.concat(parts, " "))
  end

  -- Errors NyteCore caught itself (pcall'd handlers). /nyte errors lists them.
  NC.errors = {}
  function NC:Error(where, err)
    if #NC.errors < 200 then
      NC.errors[#NC.errors + 1] = tostring(where) .. ": " .. tostring(err)
    end
  end

  ---------------------------------------------------------------------------
  -- Event bus. Each handler runs in pcall so one broken module can't stop
  -- the rest. NC:On returns false if the client doesn't know the event.
  ---------------------------------------------------------------------------
  local eventFrame = CreateFrame("Frame")
  local handlers = {}
  NC.eventFrame = eventFrame

  function NC:On(event, fn)
    local list = handlers[event]
    if not list then
      if not pcall(eventFrame.RegisterEvent, eventFrame, event) then return false end
      list = {}
      handlers[event] = list
    end
    list[#list + 1] = fn
    return true
  end

  function NC:Off(event, fn)
    local list = handlers[event]
    if not list then return end
    for i = #list, 1, -1 do
      if list[i] == fn then table.remove(list, i) end
    end
    if #list == 0 then
      handlers[event] = nil
      pcall(eventFrame.UnregisterEvent, eventFrame, event)
    end
  end

  eventFrame:SetScript("OnEvent", function(_, event, ...)
    local list = handlers[event]
    if not list then return end
    -- copy so a handler may unsubscribe itself while we iterate
    local copy = {}
    for i = 1, #list do copy[i] = list[i] end
    for i = 1, #copy do
      local ok, err = pcall(copy[i], event, ...)
      if not ok then NC:Error(event, err) end
    end
  end)

  ---------------------------------------------------------------------------
  -- AfterCombat(fn [, key]): run fn now when not in combat lockdown, else once
  -- after PLAYER_REGEN_ENABLED. With a key, a later call for the same key
  -- replaces the queued one (last write wins). Returns true if it ran now.
  ---------------------------------------------------------------------------
  local queue, order = {}, {}
  local anon = 0

  local function inLockdown()
    return InCombatLockdown and InCombatLockdown() and true or false
  end
  NC.InCombat = inLockdown

  local function run(fn, key)
    local ok, err = pcall(fn)
    if not ok then NC:Error("AfterCombat " .. tostring(key), err) end
  end

  function NC:AfterCombat(fn, key)
    if type(fn) ~= "function" then return false end
    if not inLockdown() then
      run(fn, key)
      return true
    end
    if key == nil then
      anon = anon + 1
      key = "anon:" .. anon
    end
    if not queue[key] then order[#order + 1] = key end
    queue[key] = fn
    return false
  end

  NC:On("PLAYER_REGEN_ENABLED", function()
    local keys = order
    order = {}
    for _, key in ipairs(keys) do
      local fn = queue[key]
      queue[key] = nil
      if fn then run(fn, key) end
    end
  end)

  ---------------------------------------------------------------------------
  -- Slash commands: /nyte <cmd>. Later files add commands with
  -- NC:RegisterCommand(name, fn, help).
  ---------------------------------------------------------------------------
  local commands, commandOrder = {}, {}

  function NC:RegisterCommand(name, fn, help)
    name = string.lower(name)
    if not commands[name] then commandOrder[#commandOrder + 1] = name end
    commands[name] = { fn = fn, help = help }
  end

  local function printHelp()
    NC:Print("v" .. NC.release .. " (API " .. NC.version .. "). Commands:")
    for _, name in ipairs(commandOrder) do
      local c = commands[name]
      if c.help then print("  /nyte " .. name .. "  |cff888888" .. c.help .. "|r") end
    end
  end

  NC:RegisterCommand("help", printHelp, "this list")
  NC:RegisterCommand("copies", function()
    local C = _G.NyteCoreCandidates or {}
    NC:Print("NyteCore copies this session (newest build runs):")
    for i, c in ipairs(C) do
      local mark = (c == C.winnerCopy) and "|cff9be070running|r" or "|cff888888inactive|r"
      print(string.format("  %d. build %s (v%s) in %s  %s", i, tostring(c.build), tostring(c.release),
        tostring(c.path), mark))
    end
  end, "list every NyteCore copy loaded and which one is running")
  NC:RegisterCommand("errors", function()
    if #NC.errors == 0 then
      NC:Print("no errors caught this session.")
      return
    end
    NC:Print(#NC.errors .. " error(s) this session:")
    for i, e in ipairs(NC.errors) do print("  " .. i .. ". " .. e) end
  end, "list errors NyteCore caught this session")

  -- With no argument /nyte runs the "default" command if one is registered
  -- (the settings window does this), otherwise it prints the help.
  SLASH_NYTECORE1 = "/nyte"
  SlashCmdList.NYTECORE = function(msg)
    msg = msg or ""
    local cmd, rest = msg:match("^%s*(%S*)%s*(.-)%s*$")
    cmd = string.lower(cmd or "")
    if cmd == "" then
      local d = commands.default
      if d then d.fn(rest) else printHelp() end
      return
    end
    local c = commands[cmd]
    if c then c.fn(rest) else printHelp() end
  end
end
