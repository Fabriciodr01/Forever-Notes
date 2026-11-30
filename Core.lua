-- Forever Notes - Core: shared addon table, event dispatch, internal callback bus,
-- SavedVariables init, chat output.
local ADDON, ns = ...

local L = ns.L

ns.ADDON = ADDON
ns.COLOR = "88ccff"
ns.version = (C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(ADDON, "Version")) or "?"

-- Chat output ---------------------------------------------------------------------------
function ns.Print(msg)
  DEFAULT_CHAT_FRAME:AddMessage(("|cff%sForever Notes:|r %s"):format(ns.COLOR, tostring(msg)))
end

function ns.Debug(...)
  if not (ns.db and ns.db.settings.debug) then return end
  local parts = {}
  for i = 1, select("#", ...) do parts[i] = tostring((select(i, ...))) end
  DEFAULT_CHAT_FRAME:AddMessage("|cff888888[FN debug]|r " .. table.concat(parts, " "))
end

-- Internal callback bus -----------------------------------------------------------------
-- Modules talk through named callbacks (NOTE_ADDED, NOTE_CHANGED, NOTE_REMOVED, NOTES_RESET,
-- DB_READY, LOGIN, ...). ns.Fire is looked up through ns each time, so the dev addon can wrap it.
local listeners = {}
ns.listeners = listeners

function ns.On(name, fn)
  local list = listeners[name]
  if not list then list = {}; listeners[name] = list end
  list[#list + 1] = fn
end

-- securecallfunction (Blizzard) calls fn and reports errors without stopping the loop,
-- so one broken listener can't block the others.
local call = securecallfunction or function(fn, ...) local ok, err = pcall(fn, ...); if not ok then geterrorhandler()(err) end end

function ns.Fire(name, ...)
  local list = listeners[name]
  if not list then return end
  for i = 1, #list do call(list[i], ...) end
end

-- WoW events ----------------------------------------------------------------------------
-- Several modules can listen to the same event. Registering an event name the client
-- doesn't know is caught and recorded (shown by /fnote debug) instead of erroring.
local frame = CreateFrame("Frame")
ns.eventFrame = frame
local handlers = {}
ns.eventHandlers = handlers
ns.badEvents = {}

function ns.RegisterEvent(event, fn)
  local list = handlers[event]
  if not list then
    local ok = pcall(frame.RegisterEvent, frame, event)
    if not ok then ns.badEvents[event] = true; return false end
    list = {}
    handlers[event] = list
  end
  list[#list + 1] = fn
  return true
end

frame:SetScript("OnEvent", function(_, event, ...)
  local list = handlers[event]
  if not list then return end
  for i = 1, #list do call(list[i], event, ...) end
end)

-- SavedVariables ------------------------------------------------------------------------
local function isValidType(key)
  -- Types.lua arrives in Phase 1; until then accept any key.
  return not (ns.Types and ns.Types.IsValid) or ns.Types.IsValid(key)
end

ns.RegisterEvent("ADDON_LOADED", function(_, name)
  if name ~= ADDON then return end
  local existed = type(ForeverNotesDB) == "table"
  local db, report, isNew = ns.Schema.Init(ForeverNotesDB, { now = time(), isValidType = isValidType })
  ForeverNotesDB = db
  ns.db = db
  db.meta.sessions = (tonumber(db.meta.sessions) or 0) + 1
  db.meta.lastLoadAt = time()
  ns.loadInfo = { existed = existed, isNew = isNew, report = report }
  for _, line in ipairs(report) do ns.Debug("load:", line) end
  ns.Fire("DB_READY", db)
end)

-- Check note mapIDs once map data is clearly working (never at ADDON_LOADED, where a
-- not-yet-ready C_Map could wrongly move every note to General). Runs once per session.
local mapsChecked = false
local function validateMaps()
  if mapsChecked then return end
  local probe = C_Map.GetBestMapForUnit("player")
  if not (probe and C_Map.GetMapInfo(probe)) then return end
  mapsChecked = true
  local report = {}
  ns.Schema.ValidateMaps(ns.db, function(id) return C_Map.GetMapInfo(id) ~= nil end, report)
  for _, line in ipairs(report) do ns.Debug("maps:", line) end
end

ns.RegisterEvent("PLAYER_LOGIN", function()
  validateMaps()
  ns.Fire("LOGIN")
  ns.Print(L.LOADED:format(ns.version, ns.Slash and ns.Slash.primary or "/fnotes"))
end)

ns.RegisterEvent("PLAYER_ENTERING_WORLD", function(_, isInitialLogin, isReloadingUi)
  validateMaps()
  ns.Fire("ENTERING_WORLD", isInitialLogin == true, isReloadingUi == true)
end)

ns.RegisterEvent("PLAYER_LOGOUT", function()
  if ns.db then ns.db.meta.lastLogoutAt = time() end
end)
