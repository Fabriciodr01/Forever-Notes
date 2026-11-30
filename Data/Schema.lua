-- Forever Notes - SavedVariables schema: defaults, migrations, validation/repair.
-- Pure logic (no WoW API calls) so it is covered by the offline tests.
-- Rule: never error on bad saved data, never throw user text away if it can be kept.
local _, ns = ...

local Util = ns.Util
local Schema = {}
ns.Schema = Schema

Schema.VERSION = 3
-- Completed notes stay in history until the user clears them; this cap only guards against
-- runaway growth.
Schema.HISTORY_MAX = 1000
Schema.TEXT_MAX = 500 -- letters (UTF-8 characters), not bytes

Schema.DEFAULTS = {
  version = Schema.VERSION,
  nextId = 1,
  notes = {},
  history = {},
  settings = {
    toast = true, sound = true, chat = false, soundKit = "IG_QUEST_LIST_OPEN",
    zoneAnnounce = true,                      -- toast + button when entering a zone with notes
    leaveTaxi = true, leaveTeleport = true, leaveEdge = true, -- "you still have things to do" warnings
    npcAlerts = true, quietInCombat = true,
    worldPins = true, minimapPins = true, edgePins = true, pinSize = 1.0,
    animations = true,                        -- window/row/toast motion
    minimapButton = true, merchantMatch = true,
    debug = false,
  },
  ui = { collapsed = {}, showHistory = false, typeFilter = false }, -- window positions stay nil until moved
  minimap = { hide = false }, -- LibDBIcon storage
  -- Bookkeeping, used to verify that saved data really survives restarts (plan §5).
  meta = { sessions = 0 },
}

-- Migrations: MIGRATIONS[n] upgrades a db from version n to n+1. Add one per schema change.
Schema.MIGRATIONS = {
  -- v1 -> v2: the arrow/auto-track and spot-proximity features were dropped, and history now
  -- holds completed notes only (deleted notes are gone for good).
  [1] = function(db)
    local s = db.settings
    if type(s) == "table" then
      s.autoTrack, s.trackMode, s.radius, s.pulse = nil, nil, nil, nil
    end
    if type(db.history) == "table" then
      for i = #db.history, 1, -1 do
        local h = db.history[i]
        if type(h) == "table" and h.reason == "deleted" then table.remove(db.history, i) end
      end
    end
  end,
  -- v2 -> v3: tags removed (the note type is enough for filtering).
  [2] = function(db)
    for _, n in pairs(type(db.notes) == "table" and db.notes or {}) do
      if type(n) == "table" then n.tags = nil end
    end
    for _, h in ipairs(type(db.history) == "table" and db.history or {}) do
      if type(h) == "table" then h.tags = nil end
    end
  end,
}

function Schema.Migrate(db, report)
  local v = tonumber(db.version) or 1
  while v < Schema.VERSION do
    local step = Schema.MIGRATIONS[v]
    if step then step(db) end
    v = v + 1
    report[#report + 1] = ("migrated schema to v%d"):format(v)
  end
  db.version = math.max(v, Schema.VERSION)
end

local function isNum(v) return type(v) == "number" and v == v end -- v == v rejects NaN
local function inUnit(v) return isNum(v) and v >= 0 and v <= 1 end

-- Repair one note in place. Returns the note, or nil if it must be dropped.
function Schema.RepairNote(note, key, ctx, report)
  if type(note) ~= "table" then
    report[#report + 1] = ("note %s: not a table, dropped"):format(tostring(key))
    return nil
  end
  local text = Util.Trim(note.text)
  if text == "" then
    report[#report + 1] = ("note %s: empty text, dropped"):format(tostring(key))
    return nil
  end
  note.text = Util.Utf8Truncate(text, Schema.TEXT_MAX) -- limit is in letters, not bytes

  if type(note.type) ~= "string" or (ctx.isValidType and not ctx.isValidType(note.type)) then
    note.type = "general"
  end

  note.tags = nil -- tags were removed in v3 (the note type is the filter)

  if note.icon ~= nil and type(note.icon) ~= "string" and type(note.icon) ~= "number" then note.icon = nil end
  if note.npc ~= nil then
    note.npc = Util.Trim(note.npc)
    if note.npc == "" then note.npc = nil end
  end
  if note.npcID ~= nil and not isNum(note.npcID) then note.npcID = nil end

  -- Location: a zone (mapID) with an optional exact spot (x AND y in 0..1).
  -- Bad zone -> General (zone kept in lostMapID); bad spot -> zone kept, spot dropped.
  if note.mapID ~= nil and not isNum(note.mapID) then
    report[#report + 1] = ("note %s: bad zone, moved to General"):format(tostring(key))
    note.mapID = nil
  end
  if note.x ~= nil or note.y ~= nil then
    if not (note.mapID and inUnit(note.x) and inUnit(note.y)) then
      report[#report + 1] = ("note %s: bad spot, removed (zone kept)"):format(tostring(key))
      note.x, note.y = nil, nil
    end
  end

  note.done = note.done == true
  if not note.done then note.doneAt = nil elseif not isNum(note.doneAt) then note.doneAt = ctx.now end
  if not isNum(note.createdAt) then note.createdAt = ctx.now end
  if not isNum(note.updatedAt) then note.updatedAt = note.createdAt end
  if not isNum(note.order) then note.order = nil end
  return note
end

-- Structural validation, safe to run at ADDON_LOADED (needs no map data).
function Schema.Validate(db, ctx, report)
  -- notes: keyed by numeric id; the key wins over a mismatching note.id
  local notes, maxId, orphans = {}, 0, {}
  for key, note in pairs(type(db.notes) == "table" and db.notes or {}) do
    note = Schema.RepairNote(note, key, ctx, report)
    if note then
      local id = tonumber(key) or tonumber(note.id)
      if id and id >= 1 and id % 1 == 0 and not notes[id] then
        note.id = id
        notes[id] = note
        if id > maxId then maxId = id end
      else
        orphans[#orphans + 1] = note -- bad or duplicate id: keep the note, give it a new id below
      end
    end
  end
  table.sort(orphans, function(a, b) return a.createdAt < b.createdAt end)
  for _, note in ipairs(orphans) do
    maxId = maxId + 1
    note.id = maxId
    notes[maxId] = note
    report[#report + 1] = ("note given new id %d"):format(maxId)
  end
  db.notes = notes
  if not isNum(db.nextId) or db.nextId <= maxId then db.nextId = maxId + 1 end

  -- history: array of note copies, newest first, capped
  local history = {}
  if type(db.history) == "table" then
    for _, h in ipairs(db.history) do
      if type(h) == "table" and Util.Trim(h.text) ~= "" and #history < Schema.HISTORY_MAX then
        h.reason = "done"
        if not isNum(h.at) then h.at = ctx.now end
        if h.mapID ~= nil and not isNum(h.mapID) then h.mapID = nil end
        h.tags = nil
        if not (h.mapID and inUnit(h.x) and inUnit(h.y)) then h.x, h.y = nil, nil end
        history[#history + 1] = h
      end
    end
  end
  db.history = history
end

-- Map validation: run once map data is available (PLAYER_LOGIN). Notes on unknown maps keep
-- their text and move to General; the old mapID is kept in `lostMapID` so nothing is lost for good.
function Schema.ValidateMaps(db, isValidMap, report)
  for id, note in pairs(db.notes) do
    if note.mapID and not isValidMap(note.mapID) then
      report[#report + 1] = ("note %d: unknown mapID %s, moved to General"):format(id, tostring(note.mapID))
      note.lostMapID = note.mapID
      note.mapID, note.x, note.y = nil, nil, nil
    end
  end
  for _, h in ipairs(db.history) do
    if h.mapID and not isValidMap(h.mapID) then h.lostMapID, h.mapID, h.x, h.y = h.mapID, nil, nil, nil end
  end
end

-- Entry point: takes whatever was in the SavedVariable (may be nil or garbage).
-- ctx = { now = number, isValidType = function(key) -> bool (optional) }
-- Returns db, report (list of strings describing repairs).
function Schema.Init(saved, ctx)
  local report = {}
  local db = saved
  if type(db) ~= "table" then
    if db ~= nil then report[#report + 1] = "saved data was not a table, started fresh" end
    db = {}
  end
  local isNew = next(db) == nil
  Util.MergeDefaults(db, Schema.DEFAULTS)
  if not isNew then Schema.Migrate(db, report) end
  db.version = Schema.VERSION
  Schema.Validate(db, ctx, report)
  return db, report, isNew
end
