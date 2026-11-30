-- Forever Notes - notes data: create/update/done/delete, history (completed notes) & reopen,
-- done-cleanup, grouping for the list. A note has an optional zone (mapID) and, inside that
-- zone, an optional exact spot (x, y in 0..1). Every change fires a callback on the bus so the UI (and later pins,
-- tracking and proximity) can refresh:
--   NOTE_ADDED(note)  NOTE_CHANGED(note)  NOTE_REMOVED(id, note)  NOTES_RESET  HISTORY_CHANGED
local _, ns = ...

local L = ns.L
local Util, Schema = ns.Util, ns.Schema
local Notes = {}
ns.Notes = Notes

local function db() return ns.db end
local function fire(...) if ns.Fire then ns.Fire(...) end end
local function isNum(v) return type(v) == "number" and v == v end

function Notes.Get(id) return db().notes[id] end

function Notes.Count()
  local open, done = 0, 0
  for _, n in pairs(db().notes) do if n.done then done = done + 1 else open = open + 1 end end
  return open, done
end

-- Validate and normalise the editable fields of a note. Returns a clean table, or nil, reason.
-- fields: text, type, icon, npc, npcID, mapID (zone), x, y (optional
-- spot, both or neither, 0..1; needs a zone)
function Notes.Clean(fields)
  local text = Util.Trim(fields.text)
  if text == "" then return nil, "empty" end
  text = Util.Utf8Truncate(text, Schema.TEXT_MAX)
  local out = {
    text = text,
    type = (ns.Types and ns.Types.IsValid(fields.type)) and fields.type or "general",
    icon = fields.icon,
    npc = Util.Trim(fields.npc) ~= "" and Util.Trim(fields.npc) or nil,
    npcID = isNum(fields.npcID) and fields.npcID or nil,
  }
  if fields.mapID ~= nil then
    if not isNum(fields.mapID) then return nil, "location" end
    out.mapID = fields.mapID
  end
  if fields.x ~= nil or fields.y ~= nil then
    if not (out.mapID and isNum(fields.x) and isNum(fields.y)
            and fields.x >= 0 and fields.x <= 1 and fields.y >= 0 and fields.y <= 1) then
      return nil, "location"
    end
    out.x, out.y = fields.x, fields.y
  end
  if out.npc == nil then out.npcID = nil end
  return out
end

local EDITABLE = { "text", "type", "icon", "npc", "npcID", "mapID", "x", "y" }

function Notes.Create(fields)
  local clean, err = Notes.Clean(fields)
  if not clean then return nil, err end
  local d, now = db(), Util.Now()
  local note = clean
  note.id = d.nextId
  d.nextId = d.nextId + 1
  note.order = note.id
  note.done = false
  note.createdAt, note.updatedAt = now, now
  if fields.dev then note.dev = true end -- fixture notes from the dev addon
  d.notes[note.id] = note
  fire("NOTE_ADDED", note)
  return note
end

function Notes.Update(id, fields)
  local note = Notes.Get(id)
  if not note then return nil, "missing" end
  local clean, err = Notes.Clean(fields)
  if not clean then return nil, err end
  for _, k in ipairs(EDITABLE) do note[k] = clean[k] end
  note.lostMapID = nil
  note.updatedAt = Util.Now()
  fire("NOTE_CHANGED", note)
  return note
end

-- Completing a note moves it straight into history (shown grayed out with the History toggle).
-- The list plays a short animation first, so a misclick can still be undone by unchecking.
function Notes.Complete(id)
  local note = Notes.Get(id)
  if not note then return nil end
  db().notes[id] = nil
  note.done, note.doneAt = true, Util.Now()
  Notes.PushHistory(note, "done", note.doneAt)
  fire("NOTE_REMOVED", id, note)
  fire("NOTE_COMPLETED", note)
  fire("HISTORY_CHANGED")
  return note
end

-- Kept for callers that toggle: done = true completes; false clears a legacy "done" flag.
function Notes.SetDone(id, done)
  if done then return Notes.Complete(id) end
  local note = Notes.Get(id)
  if not note then return nil end
  note.done, note.doneAt = false, nil
  note.updatedAt = Util.Now()
  fire("NOTE_CHANGED", note)
  return note
end

-- History ----------------------------------------------------------------------------------
function Notes.PushHistory(note, reason, at)
  local h = db().history
  local entry = Util.DeepCopy(note)
  entry.reason, entry.at = reason, at or Util.Now()
  table.insert(h, 1, entry)
  while #h > Schema.HISTORY_MAX do table.remove(h) end
end

-- Deleting removes a note for good (the UI asks first). Only completed notes go to history.
function Notes.Delete(id)
  local note = Notes.Get(id)
  if not note then return nil end
  db().notes[id] = nil
  fire("NOTE_REMOVED", id, note)
  return note
end

function Notes.DeleteHistory(index)
  local entry = table.remove(db().history, index)
  if entry then fire("HISTORY_CHANGED") end
  return entry
end

-- Move any leftover "done" notes (from versions before 0.4.0, where checked notes stayed in
-- the list until the next login) into history. Runs on a real login.
function Notes.CleanupDone()
  local done = {}
  for _, n in pairs(db().notes) do if n.done then done[#done + 1] = n end end
  if #done == 0 then return 0 end
  table.sort(done, function(a, b)
    if (a.doneAt or 0) ~= (b.doneAt or 0) then return (a.doneAt or 0) < (b.doneAt or 0) end
    return a.id < b.id
  end)
  for _, n in ipairs(done) do
    db().notes[n.id] = nil
    Notes.PushHistory(n, "done", n.doneAt)
  end
  fire("NOTES_RESET")
  fire("HISTORY_CHANGED")
  return #done
end

-- Reopen a completed note (history entry) as an open note, with its original zone/location. Keeps its old id
-- if that's free, otherwise gets a new one.
function Notes.Restore(index)
  local d = db()
  local entry = d.history[index]
  if not entry then return nil end
  table.remove(d.history, index)
  local note = Util.DeepCopy(entry)
  note.reason, note.at, note.done, note.doneAt = nil, nil, false, nil
  local id = note.id
  if not (isNum(id) and id >= 1 and id % 1 == 0) or d.notes[id] then id = d.nextId end
  if id >= d.nextId then d.nextId = id + 1 end
  note.id = id
  note.order = note.order or id
  note.updatedAt = Util.Now()
  d.notes[id] = note
  fire("NOTE_ADDED", note)
  fire("HISTORY_CHANGED")
  return note
end

function Notes.ClearHistory()
  Util.Wipe(db().history)
  fire("HISTORY_CHANGED")
end

function Notes.DeleteAll()
  Util.Wipe(db().notes)
  fire("NOTES_RESET")
end

-- Grouping & display helpers ---------------------------------------------------------------
local function byOrder(a, b)
  local oa, ob = a.order or a.id, b.order or b.id
  if oa ~= ob then return oa < ob end
  return a.id < b.id
end

-- Groups for the list: "General" first, then the current zone, then the other zones by name.
-- With showHistory, each group also lists its completed notes (history), newest first.
-- typeFilter (optional) keeps only notes of that type.
-- Returns { { key = "general"|mapID, mapID, name, notes = {...}, history = { {entry, index} },
--             open, total, current }, ... }   (open/total count current notes only)
function Notes.Groups(currentZone, showHistory, typeFilter)
  local byKey, list = {}, {}
  local function group(mapID)
    local key = mapID or "general"
    local g = byKey[key]
    if not g then
      local name = mapID and (ns.Location.GetMapName(mapID) or ("Map " .. mapID)) or L.GROUP_GENERAL
      g = { key = key, mapID = mapID, name = name, notes = {}, history = {}, open = 0, total = 0,
            current = (mapID ~= nil and mapID == currentZone) }
      byKey[key] = g
      list[#list + 1] = g
    end
    return g
  end
  local function wanted(n) return not typeFilter or ns.Types.Get(n.type).key == typeFilter end
  for _, n in pairs(db().notes) do
    if wanted(n) then
    local g = group(n.mapID)
    g.notes[#g.notes + 1] = n
    g.total = g.total + 1
    if not n.done then g.open = g.open + 1 end
    end
  end
  if showHistory then
    for i, e in ipairs(db().history) do -- already newest first
      if wanted(e) then
        local g = group(e.mapID)
        g.history[#g.history + 1] = { entry = e, index = i }
      end
    end
  end
  for _, g in ipairs(list) do table.sort(g.notes, byOrder) end
  local function rank(g) return g.key == "general" and 0 or (g.current and 1 or 2) end
  table.sort(list, function(a, b)
    if rank(a) ~= rank(b) then return rank(a) < rank(b) end
    return a.name < b.name
  end)
  return list
end

-- Notes of one zone (open first, then the ones checked this session), in list order.
function Notes.ForZone(mapID)
  local open, done = {}, {}
  if not mapID then return open, done end
  for _, n in pairs(db().notes) do
    if n.mapID == mapID then
      if n.done then done[#done + 1] = n else open[#open + 1] = n end
    end
  end
  table.sort(open, byOrder)
  table.sort(done, byOrder)
  return open, done
end

function Notes.OpenCountInZone(mapID)
  local n = 0
  if not mapID then return 0 end
  for _, note in pairs(db().notes) do if note.mapID == mapID and not note.done then n = n + 1 end end
  return n
end

function Notes.FormatCoords(x, y)
  if not (x and y) then return nil end
  return ("%.1f, %.1f"):format(x * 100, y * 100)
end

-- "Elwynn Forest 45.3, 67.8" / "Elwynn Forest" / "General", plus " — linked to <npc>".
-- Text is already escaped.
function Notes.Where(note)
  local s
  if note.mapID then
    s = ns.Location.GetMapName(note.mapID) or ("Map " .. note.mapID)
    if note.x then s = s .. " " .. Notes.FormatCoords(note.x, note.y) end
  else
    s = L.GROUP_GENERAL
  end
  if note.npc then s = s .. " — " .. L.LINKED_TO:format(note.npc) end
  return Util.EscapeText(s)
end

ns.On("ENTERING_WORLD", function(isInitialLogin)
  if isInitialLogin then
    local n = Notes.CleanupDone()
    if n > 0 then ns.Debug("moved", n, "done notes to history") end
  end
end)

-- Pins & NPCs (pure helpers) ---------------------------------------------------------------
-- Open notes that have an exact spot, grouped into clusters: notes in the same zone within
-- `eps` (map fraction, default 0.01 = 1% of the map) share one pin.
-- Returns { { mapID, x, y, notes = {...} }, ... } (x/y of the first note in the cluster).
function Notes.Clusters(eps)
  eps = eps or 0.01
  local spots = {}
  for _, n in pairs(db().notes) do
    if n.mapID and n.x and not n.done then spots[#spots + 1] = n end
  end
  table.sort(spots, byOrder)
  local clusters = {}
  for _, n in ipairs(spots) do
    local found
    for _, c in ipairs(clusters) do
      if c.mapID == n.mapID and math.abs(c.x - n.x) <= eps and math.abs(c.y - n.y) <= eps then found = c; break end
    end
    if found then found.notes[#found.notes + 1] = n
    else clusters[#clusters + 1] = { mapID = n.mapID, x = n.x, y = n.y, notes = { n } } end
  end
  return clusters
end

-- Open notes linked to an NPC: by npcID when both sides have one, otherwise by name
-- (case/accents/spaces ignored).
function Notes.ForNpc(name, npcID)
  local out = {}
  local function norm(s) return (Util.Fold(Util.Trim(s)):gsub("%s+", " ")) end
  local folded = name and norm(name) or nil
  for _, n in pairs(db().notes) do
    if n.npc and not n.done then
      local match
      if npcID and n.npcID then match = n.npcID == npcID
      else match = folded ~= nil and folded ~= "" and norm(n.npc) == folded end
      if match then out[#out + 1] = n end
    end
  end
  table.sort(out, byOrder)
  return out
end

-- Merchant reminder: which open "To Buy" notes mention an item this vendor sells?
-- An item matches when its name (3+ letters) appears in the note text (case/accents ignored).
-- Returns { { note = n, item = itemName }, ... } (one entry per note, first item found).
function Notes.MatchItems(itemNames)
  local out = {}
  local items = {}
  for _, name in ipairs(itemNames) do
    if type(name) == "string" and Util.Utf8Len(name) >= 3 then items[#items + 1] = { name, Util.Fold(name) } end
  end
  local notes = {}
  for _, n in pairs(db().notes) do if n.type == "tobuy" and not n.done then notes[#notes + 1] = n end end
  table.sort(notes, byOrder)
  for _, n in ipairs(notes) do
    local text = Util.Fold(n.text)
    for _, it in ipairs(items) do
      if text:find(it[2], 1, true) then out[#out + 1] = { note = n, item = it[1] }; break end
    end
  end
  return out
end

-- Reordering: move a note up (-1) or down (+1) among the open notes of its group.
function Notes.Move(id, dir)
  local note = Notes.Get(id)
  if not note or note.done then return false end
  local group = {}
  for _, n in pairs(db().notes) do
    if n.mapID == note.mapID and not n.done then group[#group + 1] = n end
  end
  table.sort(group, byOrder)
  for i, n in ipairs(group) do n.order = i end -- normalise to 1..n
  local pos
  for i, n in ipairs(group) do if n.id == id then pos = i end end
  local other = group[pos + dir]
  if not other then return false end
  note.order, other.order = other.order, note.order
  fire("NOTE_CHANGED", note)
  return true
end
