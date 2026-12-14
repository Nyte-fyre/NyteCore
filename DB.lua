-- DB.lua: SavedVariables wrapper with profiles and a defaults merge.
--
--   local db = NyteCore:NewDB("NyteBags", defaults [, opts])
--
-- Storage uses the same layout as Nyte Frames and the Paladin Toolkit, so
-- existing addons can move onto it without converting their files:
--   <Addon>DB      (account, the addon's ## SavedVariables)
--     { schema, profiles = { [name] = profile }, chars = { [charKey] = profileName }, global = {} }
--   <Addon>CharDB  (optional, the addon's ## SavedVariablesPerCharacter)
--     { profileName, backup = <copy of the active profile>, savedAt, data = {} }
--
-- The character file is a backup: WoW: Forever has a known bug where the
-- account file sometimes doesn't load. If it comes back empty, the active
-- profile is restored from the character backup. Declaring <Addon>CharDB in
-- the .toc is optional but recommended.
--
-- opts (all optional):
--   schema     = number, current profile schema (default 1)
--   migrations = { [n] = function(profile) end }, upgrades schema n-1 -> n
--   svName     = account variable name   (default addonName .. "DB")
--   charSvName = character variable name (default addonName .. "CharDB")
--   (build 8+)
--   validate     = function(profile, db) -> profile | nil, message. Runs on
--                  every import, after migrations and after missing values
--                  are filled, but before repairTypes, so it sees wrong
--                  values as they came in. Return a cleaned table, or nil +
--                  message to refuse the import. Strings from a newer schema
--                  are refused before validate runs.
--   legacyImport = function(str) -> table | nil, message. Reads an older
--                  string format (e.g. before the addon used NyteCore) when
--                  the string isn't a NYTE export.
--   keepOnReset  = { "key", "a.b" }: values a reset leaves alone.
--   exportOmit   = { "key", "a.b" }: values ExportProfile leaves out.
--   repairTypes  = true: when a saved value's type no longer matches its
--                  default (a number that became a table, ...), the default
--                  replaces it. Off by default: values are never replaced.
--
-- NyteCore itself exists only after PLAYER_LOGIN (see Version.lua), so
-- call NewDB inside NyteCoreReady(function(NC) ... end). The addon's
-- SavedVariables are loaded by then and the db binds at once (a
-- load-on-demand addon binds on its ADDON_LOADED; until then db.ready is
-- false and db.profile is a plain copy of the defaults). Use db:OnReady(fn),
-- and read db.profile when you need it instead of caching it (it is a new
-- table after SetProfile).
--
-- The db also carries NyteCore's own state for this addon: mover positions
-- (profile.nyteMovers) and the shared UI state (global.nyteCoreUI).
--
-- Saved values are never removed: the defaults merge only fills keys that
-- are missing, and unknown keys are left alone.
local copy = select(2, ...).NyteCoreCopy
copy.files[#copy.files + 1] = function(NC)
  NC.DEFAULT_PROFILE = "Default"
  NC.dbs, NC.dbOrder = {}, {}

  ---------------------------------------------------------------------------
  -- Table helpers
  ---------------------------------------------------------------------------
  local function deepCopy(v, seen)
    if type(v) ~= "table" then return v end
    seen = seen or {}
    if seen[v] then return seen[v] end
    local t = {}
    seen[v] = t
    for k, x in pairs(v) do t[deepCopy(k, seen)] = deepCopy(x, seen) end
    return t
  end
  NC.DeepCopy = function(_, v) return deepCopy(v) end

  -- A list default ({ "a", "b" }: keys 1..n only) is one value: once the
  -- saved table exists it is never filled entry by entry, so entries the
  -- player removed don't come back.
  local function isList(t)
    local n = #t
    if n == 0 then return false end
    local count = 0
    for k in pairs(t) do
      if type(k) ~= "number" or k < 1 or k > n or k % 1 ~= 0 then return false end
      count = count + 1
    end
    return count == n
  end

  -- Fills keys missing from dst with copies of src's values; recurses into
  -- tables both sides have (not into lists). Never overwrites or removes.
  local function fill(dst, src)
    for k, v in pairs(src) do
      if dst[k] == nil then
        dst[k] = deepCopy(v)
      elseif type(v) == "table" and type(dst[k]) == "table" and not isList(v) then
        fill(dst[k], v)
      end
    end
    return dst
  end
  NC.FillDefaults = function(_, dst, src) return fill(dst, src) end

  -- fill, but a value whose type differs from the default's is replaced.
  local function fillRepair(dst, src)
    for k, v in pairs(src) do
      local cur = dst[k]
      if cur == nil or type(cur) ~= type(v) then
        dst[k] = deepCopy(v)
      elseif type(v) == "table" and not isList(v) then
        fillRepair(cur, v)
      end
    end
    return dst
  end

  local function fillFor(db, p)
    if db.repairTypes then return fillRepair(p, db.defaults) end
    return fill(p, db.defaults)
  end

  -- "a.b.c" path helpers for keepOnReset / exportOmit
  local function splitPath(path)
    local parts = {}
    for part in tostring(path):gmatch("[^%.]+") do parts[#parts + 1] = part end
    return parts
  end

  local function getPath(t, path)
    local parts = splitPath(path)
    for i = 1, #parts - 1 do
      t = t[parts[i]]
      if type(t) ~= "table" then return nil end
    end
    return t[parts[#parts]]
  end

  local function setPath(t, path, v)
    local parts = splitPath(path)
    for i = 1, #parts - 1 do
      if type(t[parts[i]]) ~= "table" then
        if v == nil then return end
        t[parts[i]] = {}
      end
      t = t[parts[i]]
    end
    t[parts[#parts]] = v
  end

  -- Changes between two settings tables: { { path, old, new }, ... } (at
  -- most `max`, default 200), plus the total count. _schema is ignored.
  local function diff(a, b, path, out, max)
    for k, v in pairs(b) do
      if k ~= "_schema" then
        local p = path and (path .. "." .. tostring(k)) or tostring(k)
        local o = a[k]
        if type(v) == "table" and type(o) == "table" then
          diff(o, v, p, out, max)
        elseif o ~= v and not (type(v) == "table" and o == nil and next(v) == nil) then
          out.n = out.n + 1
          if #out < max then out[#out + 1] = { p, o, v } end
        end
      end
    end
    for k, o in pairs(a) do
      if k ~= "_schema" and b[k] == nil then
        out.n = out.n + 1
        if #out < max then out[#out + 1] = { path and (path .. "." .. tostring(k)) or tostring(k), o, nil } end
      end
    end
    return out
  end

  function NC:DiffTables(a, b, max)
    local out = diff(type(a) == "table" and a or {}, type(b) == "table" and b or {}, nil, { n = 0 }, max or 200)
    table.sort(out, function(x, y) return x[1] < y[1] end)
    return out, out.n
  end

  -- Replaces a table's contents in place, so references to it stay valid.
  local function replace(dst, src)
    for k in pairs(dst) do dst[k] = nil end
    for k, v in pairs(src) do dst[k] = v end
    return dst
  end

  local function call(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a = pcall(fn, ...)
    if ok then return a end
    return nil
  end

  local function nonEmpty(v)
    return type(v) == "string" and v ~= "" and v or nil
  end

  local function playerName()
    -- GetUnitName(u, true) is the full display name ("Nyte Lyte" on Forever)
    return nonEmpty(call(GetUnitName, "player", true)) or nonEmpty(call(UnitName, "player")) or "?"
  end

  -- Forever returns an empty GetRealmName(), so fall back to the realm's
  -- number (GetRealmID) or the server number in the player GUID
  -- ("Player-6924-0002B137" -> 6924). Characters on different realms must
  -- not share a key.
  local function realmPart()
    local r = nonEmpty(call(GetRealmName)) or nonEmpty(call(GetNormalizedRealmName))
    if r then return r end
    local id = call(GetRealmID)
    if type(id) == "number" and id > 0 then return "realm " .. id end
    local guid = call(UnitGUID, "player")
    local server = type(guid) == "string" and guid:match("^Player%-(%d+)%-")
    if server then return "server " .. server end
    return ""
  end

  local function charKey()
    return playerName() .. " - " .. realmPart()
  end
  NC.CharKey = function() return charKey() end

  -- The key Nyte Frames and NyteCore up to 0.6.0 wrote: "Name - <GetRealmName()>",
  -- which is "Name - " on Forever. Read once to carry a character's profile over.
  local function legacyCharKey()
    return playerName() .. " - " .. tostring(call(GetRealmName) or "")
  end

  ---------------------------------------------------------------------------
  -- Which addons have loaded (SavedVariables exist once ADDON_LOADED fired)
  ---------------------------------------------------------------------------
  local loaded, pending = {}, {}

  local function isLoaded(addonName)
    if loaded[addonName] then return true end
    local api = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
    if api then
      -- C_AddOns returns loadedOrLoading, loaded; only "loaded" means the
      -- SavedVariables are in place
      local ok, a, b = pcall(api, addonName)
      if ok then
        if b ~= nil then return b and true or false end
        return a and true or false
      end
    end
    return false
  end

  ---------------------------------------------------------------------------
  -- DB object
  ---------------------------------------------------------------------------
  local DBMethods = {}
  DBMethods.__index = DBMethods

  local function fire(db, event)
    for _, fn in ipairs(db.callbacks) do
      local ok, err = pcall(fn, db, event)
      if not ok then NC:Error(db.addon .. " db " .. event, err) end
    end
    if NC.OnProfileEvent then NC.OnProfileEvent(db, event) end
    if db.addon and NC.RefreshSettings then NC:RefreshSettings() end
  end

  local function migrate(db, profile)
    -- unstamped profiles are as old as the file they came from
    local v = tonumber(profile._schema) or db.fileSchema or db.schema
    while v < db.schema do
      v = v + 1
      local m = db.migrations[v]
      if m then
        local ok, err = pcall(m, profile)
        if not ok then NC:Error(db.addon .. " migration " .. v, err) end
      end
    end
    profile._schema = db.schema
    return profile
  end

  -- A profile name, trimmed, or nil + message.
  local function validName(db, name, allowExisting, allowSame)
    if type(name) ~= "string" then return nil, "type a profile name first." end
    name = name:gsub("^%s+", ""):gsub("%s+$", "")
    if name == "" then return nil, "type a profile name first." end
    if #name > 32 then return nil, "profile names are 32 characters at most." end
    if not allowExisting and db.acct.profiles[name] and name ~= allowSame then
      return nil, "a profile named '" .. name .. "' already exists."
    end
    return name
  end

  local function use(db, name)
    local acct = db.acct
    local p = acct.profiles[name]
    if type(p) ~= "table" then
      p = { _schema = db.schema }
      acct.profiles[name] = p
    end
    migrate(db, p)
    fillFor(db, p)
    acct.chars[db.charKey] = name
    db.charData.profileName = name
    db.profile, db.profileName = p, name
    return p
  end

  local function bind(db)
    if db.ready then return end
    local acct = _G[db.svName]
    local char = _G[db.charSvName]
    if type(char) ~= "table" then char = {} end
    db.existedAtLoad = type(acct) == "table" and type(acct.profiles) == "table"
    if not db.existedAtLoad then
      -- keep anything else the file held; only add the missing structure
      acct = type(acct) == "table" and acct or {}
      acct.profiles = {}
      if type(char.backup) == "table" and type(char.profileName) == "string" then
        acct.profiles[char.profileName] = deepCopy(char.backup)
        db.restoredFromCharacter = true
      end
    end
    db.fileSchema = tonumber(acct.schema) or (db.existedAtLoad and 1) or db.schema
    -- stamp profiles not opened this session with the file's schema before
    -- the file's number moves on, so they still migrate when first used
    for _, prof in pairs(acct.profiles) do
      if type(prof) == "table" and prof._schema == nil then prof._schema = db.fileSchema end
    end
    acct.schema = db.schema
    if type(acct.chars) ~= "table" then acct.chars = {} end
    if type(acct.global) ~= "table" then acct.global = {} end
    if type(char.data) ~= "table" then char.data = {} end
    _G[db.svName], _G[db.charSvName] = acct, char

    db.acct, db.charData, db.charKey = acct, char, charKey()
    db.global, db.char = acct.global, char.data
    NC.AttachUI(db)
    local name = acct.chars[db.charKey]
    if type(name) ~= "string" then
      -- first load with the realm-aware key: adopt the old entry (left in place)
      local legacy = legacyCharKey()
      if legacy ~= db.charKey and type(acct.chars[legacy]) == "string" then name = acct.chars[legacy] end
    end
    if type(name) ~= "string" then name = type(char.profileName) == "string" and char.profileName or NC.DEFAULT_PROFILE end
    use(db, name)
    db.ready = true
    if db.restoredFromCharacter then
      NC:Print(db.addon .. ": the settings file didn't load (Forever client bug), so they were restored from this character's backup.")
    end
    fire(db, "ready")
    local waiting = db.readyFns
    db.readyFns = {}
    for _, fn in ipairs(waiting) do
      local ok, err = pcall(fn, db)
      if not ok then NC:Error(db.addon .. " OnReady", err) end
    end
  end

  ---------------------------------------------------------------------------
  -- Public methods
  ---------------------------------------------------------------------------
  -- Active profile table and its name.
  function DBMethods:GetProfile() return self.profile, self.profileName end
  function DBMethods:GetProfileName() return self.profileName end

  -- Sorted profile names.
  function DBMethods:ListProfiles()
    local t = {}
    if self.ready then
      for name in pairs(self.acct.profiles) do t[#t + 1] = name end
    else
      t[1] = NC.DEFAULT_PROFILE
    end
    table.sort(t, function(a, b) return a:lower() < b:lower() end)
    return t
  end

  -- Switches this character to profile `name`, creating it from the defaults
  -- if it doesn't exist. Returns true, or nil + message.
  function DBMethods:SetProfile(name)
    if not self.ready then return nil, "settings aren't loaded yet." end
    local n, err = validName(self, name, true)
    if not n then return nil, err end
    if n == self.profileName then return true end
    use(self, n)
    fire(self, "switch")
    return true
  end

  -- New profile from the defaults, or a copy of sourceName. Doesn't switch.
  function DBMethods:NewProfile(name, sourceName)
    if not self.ready then return nil, "settings aren't loaded yet." end
    local n, err = validName(self, name)
    if not n then return nil, err end
    local p
    if sourceName ~= nil then
      local src = self.acct.profiles[sourceName]
      if type(src) ~= "table" then return nil, "no profile named '" .. tostring(sourceName) .. "'." end
      p = migrate(self, deepCopy(src))
    else
      p = { _schema = self.schema }
    end
    self.acct.profiles[n] = fillFor(self, p)
    return n
  end

  -- Copies another profile over the active one (same table, so references
  -- stay valid).
  function DBMethods:CopyProfile(fromName)
    if not self.ready then return nil, "settings aren't loaded yet." end
    local src = self.acct.profiles[fromName]
    if type(src) ~= "table" then return nil, "no profile named '" .. tostring(fromName) .. "'." end
    if src == self.profile then return true end
    replace(self.profile, migrate(self, deepCopy(src)))
    fillFor(self, self.profile)
    fire(self, "copy")
    return true
  end

  -- Back to the defaults (the active profile, or `name`).
  function DBMethods:ResetProfile(name)
    if not self.ready then return nil, "settings aren't loaded yet." end
    local p = self.acct.profiles[name or self.profileName]
    if type(p) ~= "table" then return nil, "no profile named '" .. tostring(name) .. "'." end
    local kept = {}
    for i, path in ipairs(self.keepOnReset) do kept[i] = deepCopy(getPath(p, path)) end
    replace(p, fill({ _schema = self.schema }, self.defaults))
    for i, path in ipairs(self.keepOnReset) do
      if kept[i] ~= nil then setPath(p, path, kept[i]) end
    end
    if p == self.profile then fire(self, "reset") end
    return true
  end

  function DBMethods:DeleteProfile(name)
    if not self.ready then return nil, "settings aren't loaded yet." end
    if name == self.profileName then return nil, "that's the profile in use; switch to another one first." end
    if type(self.acct.profiles[name]) ~= "table" then return nil, "no profile named '" .. tostring(name) .. "'." end
    self.acct.profiles[name] = nil
    -- characters that used it fall back to Default at their next login
    for char, pname in pairs(self.acct.chars) do
      if pname == name then self.acct.chars[char] = nil end
    end
    return true
  end

  function DBMethods:RenameProfile(old, new)
    if not self.ready then return nil, "settings aren't loaded yet." end
    if type(self.acct.profiles[old]) ~= "table" then return nil, "no profile named '" .. tostring(old) .. "'." end
    local n, err = validName(self, new, false, old)
    if not n then return nil, err end
    if n == old then return n end
    self.acct.profiles[n], self.acct.profiles[old] = self.acct.profiles[old], nil
    for char, pname in pairs(self.acct.chars) do
      if pname == old then self.acct.chars[char] = n end
    end
    if self.profileName == old then
      self.profileName = n
      self.charData.profileName = n
    end
    fire(self, "rename")
    return n
  end

  -- Shareable string of a profile (the active one by default).
  -- opts.omit = { "key", "a.b" } leaves values out (added to NewDB's exportOmit).
  function DBMethods:ExportProfile(name, opts)
    if not self.ready then return nil, "settings aren't loaded yet." end
    local p = self.acct.profiles[name or self.profileName]
    if type(p) ~= "table" then return nil, "no profile named '" .. tostring(name) .. "'." end
    local omit = {}
    for _, path in ipairs(self.exportOmit) do omit[#omit + 1] = path end
    if type(opts) == "table" and type(opts.omit) == "table" then
      for _, path in ipairs(opts.omit) do omit[#omit + 1] = path end
    end
    if #omit > 0 then
      p = deepCopy(p)
      for _, path in ipairs(omit) do setPath(p, path, nil) end
    end
    return NC:Export(p, self.addon)
  end

  -- A string -> a migrated, filled and validated profile table (nothing is
  -- stored). Returns the table, or nil + message.
  local function readImport(db, str)
    local data, ierr = NC:Import(str, db.addon)
    if not data and db.legacyImport and type(str) == "string"
      and not str:gsub("%s+", ""):match("^" .. NC.EXPORT_PREFIX .. "%d+:") then
      local ok, ldata, lerr = pcall(db.legacyImport, str)
      if not ok then
        NC:Error(db.addon .. " legacyImport", ldata)
        return nil, "that string couldn't be read."
      end
      if type(ldata) ~= "table" then return nil, lerr or ierr end
      data = ldata
    end
    if not data then return nil, ierr end
    local from = tonumber(data._schema)
    if from and from > db.schema then
      return nil, "that string is from a newer version of " .. db.addon .. "; update it to import this."
    end
    -- validate sees the values as imported (missing ones filled, nothing
    -- replaced); repairTypes only runs on what validate accepted
    local p = fill(migrate(db, deepCopy(data)), db.defaults)
    if db.validate then
      local ok, clean, verr = pcall(db.validate, p, db)
      if not ok then
        NC:Error(db.addon .. " validate", clean)
        return nil, "that string couldn't be checked."
      end
      if type(clean) ~= "table" then return nil, verr or "those settings aren't valid." end
      p = clean
    end
    if db.repairTypes then fillRepair(p, db.defaults) end
    return p
  end

  -- What an import would change in the active profile, without importing:
  -- returns changes ({ { path, old, new }, ... }), the total count, and the
  -- imported table; or nil + message.
  function DBMethods:PreviewImport(str)
    if not self.ready then return nil, "settings aren't loaded yet." end
    local p, err = readImport(self, str)
    if not p then return nil, err end
    local changes, n = NC:DiffTables(self.profile, p)
    return changes, n, p
  end

  -- Imports a string from ExportProfile (or the legacy format) as a new
  -- profile `name` (doesn't switch). Values are migrated, missing ones filled
  -- from the defaults and checked by validate. opts.into = "current"
  -- replaces the active profile instead (name is ignored; values listed in
  -- keepOnReset are kept). Returns the profile name, or nil + message.
  function DBMethods:ImportProfile(str, name, opts)
    if not self.ready then return nil, "settings aren't loaded yet." end
    local intoCurrent = type(opts) == "table" and opts.into == "current"
    local n, err
    if not intoCurrent then
      n, err = validName(self, name)
      if not n then return nil, err end
    end
    local p, ierr = readImport(self, str)
    if not p then return nil, ierr end
    if intoCurrent then
      for _, path in ipairs(self.keepOnReset) do
        local v = getPath(self.profile, path)
        if v ~= nil then setPath(p, path, deepCopy(v)) end
      end
      replace(self.profile, p)
      fire(self, "import")
      return self.profileName
    end
    self.acct.profiles[n] = p
    return n
  end

  -- fn(db, event) after the profile changes: "ready", "switch", "copy",
  -- "reset", "rename", "import" (ImportProfile into the current profile).
  function DBMethods:RegisterCallback(fn)
    if type(fn) == "function" then self.callbacks[#self.callbacks + 1] = fn end
  end

  -- fn(db) once the SavedVariables are bound (now, if they already are).
  function DBMethods:OnReady(fn)
    if type(fn) ~= "function" then return end
    if self.ready then
      local ok, err = pcall(fn, self)
      if not ok then NC:Error(self.addon .. " OnReady", err) end
    else
      self.readyFns[#self.readyFns + 1] = fn
    end
  end

  -- Writes the active profile to the character backup (done on logout).
  function DBMethods:Backup()
    if self.ready and self.profile then
      self.charData.backup = deepCopy(self.profile)
      self.charData.savedAt = time and time() or 0
    end
  end

  ---------------------------------------------------------------------------
  -- NewDB
  ---------------------------------------------------------------------------
  function NC:NewDB(addonName, defaults, opts)
    if type(addonName) ~= "string" or addonName == "" then error("NewDB: addonName must be a string", 2) end
    if NC.dbs[addonName] then return NC.dbs[addonName] end
    opts = opts or {}
    local db = setmetatable({
      addon = addonName,
      defaults = type(defaults) == "table" and defaults or {},
      schema = tonumber(opts.schema) or 1,
      migrations = type(opts.migrations) == "table" and opts.migrations or {},
      svName = opts.svName or (addonName .. "DB"),
      charSvName = opts.charSvName or (addonName .. "CharDB"),
      validate = type(opts.validate) == "function" and opts.validate or nil,
      legacyImport = type(opts.legacyImport) == "function" and opts.legacyImport or nil,
      keepOnReset = type(opts.keepOnReset) == "table" and opts.keepOnReset or {},
      exportOmit = type(opts.exportOmit) == "table" and opts.exportOmit or {},
      repairTypes = opts.repairTypes and true or false,
      callbacks = {}, readyFns = {},
      ready = false,
    }, DBMethods)
    db.profile = deepCopy(db.defaults)
    db.profileName = NC.DEFAULT_PROFILE
    NC.dbs[addonName] = db
    NC.dbOrder[#NC.dbOrder + 1] = addonName
    if isLoaded(addonName) then bind(db) else pending[addonName] = db end
    if NC.EnsureProfilesModule then NC.EnsureProfilesModule() end
    if NC.EnsureThemesModule then NC.EnsureThemesModule() end
    return db
  end

  NC:On("ADDON_LOADED", function(_, name)
    loaded[name] = true
    local db = pending[name]
    if db then
      pending[name] = nil
      bind(db)
    end
  end)

  NC:On("PLAYER_LOGOUT", function()
    for _, name in ipairs(NC.dbOrder) do NC.dbs[name]:Backup() end
  end)

  ---------------------------------------------------------------------------
  -- Shared UI state. NyteCore has no SavedVariables of its own (embedded
  -- copies can't share one), so state that belongs to the suite (snap and
  -- grid options, the settings window's spot and last tab) is kept in every
  -- bound db's global.nyteCoreUI. All dbs point at the same table, so each
  -- addon's file carries a copy; the first file that has one is read.
  ---------------------------------------------------------------------------
  NC.UI_DEFAULTS = {
    moverOptions = { grid = 16, showGrid = false, snapGrid = true, snap = true },
    settings = {}, -- { x, y, w, h, tab }
    -- theme = id from Theme.lua; unset = the default
  }
  NC.ui = deepCopy(NC.UI_DEFAULTS)

  function NC.AttachUI(db)
    local saved = db.global.nyteCoreUI
    if not NC.uiSource and type(saved) == "table" and saved ~= NC.ui then
      for k, v in pairs(saved) do NC.ui[k] = deepCopy(v) end
      fill(NC.ui, NC.UI_DEFAULTS)
      NC.uiSource = db.addon
      if NC.ApplySavedTheme then NC.ApplySavedTheme() end
    end
    db.global.nyteCoreUI = NC.ui
  end

  ---------------------------------------------------------------------------
  -- One profile for the whole suite: the Profiles tab switches every Nyte
  -- addon's db together.
  ---------------------------------------------------------------------------
  local function readyDbs()
    local out = {}
    for _, name in ipairs(NC.dbOrder) do
      if NC.dbs[name].ready then out[#out + 1] = NC.dbs[name] end
    end
    return out
  end
  NC.ReadyDBs = readyDbs

  -- Every profile name any Nyte addon has, sorted.
  function NC:ListAllProfiles()
    local seen, out = {}, {}
    for _, db in ipairs(readyDbs()) do
      for _, n in ipairs(db:ListProfiles()) do
        if not seen[n] then seen[n] = true out[#out + 1] = n end
      end
    end
    table.sort(out, function(a, b) return a:lower() < b:lower() end)
    return out
  end

  -- The suite's profile name (the first addon's), and whether any addon
  -- is on a different one.
  function NC:GetSuiteProfile()
    local name, mixed
    for _, db in ipairs(readyDbs()) do
      if name == nil then name = db.profileName
      elseif db.profileName ~= name then mixed = true end
    end
    return name or NC.DEFAULT_PROFILE, mixed and true or false
  end

  -- Calls method(db, ...) on every ready db; true, or nil + the errors.
  function NC:ForEachDB(method, ...)
    local errs = {}
    for _, db in ipairs(readyDbs()) do
      local ok, err = DBMethods[method](db, ...)
      if not ok then errs[#errs + 1] = db.addon .. ": " .. tostring(err) end
    end
    if #errs > 0 then return nil, table.concat(errs, "; ") end
    return true
  end

  -- Switches every Nyte addon to profile `name` (created from each addon's
  -- defaults where it doesn't exist yet).
  function NC:SetProfileAll(name)
    return NC:ForEachDB("SetProfile", name)
  end
end
