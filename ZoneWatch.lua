-- Forever Notes - zone watch: knows which zone you're in, announces "N things to do here" when you
-- arrive (and at login), and warns "Leaving <zone>?" when you're about to leave a zone that still
-- has open notes: opening a flight map, casting a hearthstone/teleport/portal, or walking near
-- the zone's edge. Everything is skipped in instances; toasts wait until combat ends.
local _, ns = ...

local L, Util, Types = ns.L, ns.Util, ns.Types
local Notes, Location = ns.Notes, ns.Location

local ZoneWatch = {}
ns.ZoneWatch = ZoneWatch

ZoneWatch.EDGE_YARDS = 50     -- how close to another zone counts as "near the edge"
ZoneWatch.EDGE_REARM = 10     -- seconds away from any edge before the edge warning can fire again
ZoneWatch.EDGE_GRACE = 20     -- no edge warning for this long after arriving in a zone
ZoneWatch.COOLDOWN = { taxi = 20, teleport = 10, edge = 120 } -- seconds between warnings per trigger

local current          -- current zone mapID (nil in instances / unknown)
local lastAnnounced    -- zone we last announced (kept through instances, so a dungeon run
                       -- doesn't re-announce the zone you were already told about)
local lastWarn = {}    -- trigger -> GetTime()
local edge = { armed = false, clearFor = 0, ticker = nil, last = nil, graceUntil = 0 }

function ZoneWatch.CurrentZone() return current end

local function settings() return ns.db.settings end

local function zoneIcon(open)
  return open[1] and Types.IconFor(open[1]) or Types.Get("general").icon
end

local function countText(n) return n == 1 and L.ZONE_TODO:format(1) or L.ZONE_TODO_PLURAL:format(n) end

function ZoneWatch.Announce(zone)
  local open = Notes.ForZone(zone)
  if #open == 0 or not settings().zoneAnnounce then return end
  lastAnnounced = zone
  ns.Toast.Push({
    style = "info", key = "zone:" .. zone, icon = zoneIcon(open),
    title = Util.EscapeText(Location.GetMapName(zone) or "?"),
    body = countText(#open),
    lines = ns.Toast.NoteLines(open),
    onOpen = ns.ZonePanel.Show,
  })
  ns.Fire("ZONE_ANNOUNCED", zone, #open)
end

local SETTING = { taxi = "leaveTaxi", teleport = "leaveTeleport", edge = "leaveEdge" }

-- trigger: "taxi" | "teleport" | "edge"
function ZoneWatch.WarnLeaving(trigger)
  local zone = current
  if not zone or not settings()[SETTING[trigger]] then return end
  local open = Notes.ForZone(zone)
  if #open == 0 then return end
  local now = GetTime()
  if lastWarn[trigger] and now - lastWarn[trigger] < ZoneWatch.COOLDOWN[trigger] then return end
  lastWarn[trigger] = now
  local what = #open == 1 and L.LEAVE_ONE or L.LEAVE_MANY:format(#open)
  ns.Toast.Push({
    style = "warn", key = "leave:" .. zone, icon = zoneIcon(open),
    title = L.LEAVE_TITLE:format(Util.EscapeText(Location.GetMapName(zone) or "?")),
    body = L.LEAVE_BODY:format(what),
    lines = ns.Toast.NoteLines(open),
    onOpen = ns.ZonePanel.Show,
  })
  ns.Fire("LEAVE_WARNING", trigger, zone, #open)
end

-- Edge check (1 s ticker, only while the zone has open notes) ------------------------------
local function edgeTick()
  if not current or Location.IsInInstance() then return end
  local zone, x, y = Location.GetPlayerPosition()
  if zone ~= current then return end
  local other = Location.NearZoneEdge(zone, x, y, ZoneWatch.EDGE_YARDS)
  edge.last = other
  if other then
    edge.clearFor = 0
    if edge.armed and GetTime() >= edge.graceUntil then
      edge.armed = false
      ZoneWatch.WarnLeaving("edge")
    end
  else
    edge.clearFor = edge.clearFor + 1
    if edge.clearFor >= ZoneWatch.EDGE_REARM then edge.armed = true end
  end
end

local function updateEdgeTicker()
  local want = current ~= nil and settings().leaveEdge and Notes.OpenCountInZone(current) > 0
  if want and not edge.ticker then
    edge.ticker = C_Timer.NewTicker(1, edgeTick)
  elseif not want and edge.ticker then
    edge.ticker:Cancel()
    edge.ticker = nil
  end
end

function ZoneWatch.EdgeState() return edge.ticker ~= nil, edge.armed, edge.last end
ZoneWatch.EdgeTick = edgeTick -- for tests / dev tools

-- Zone changes -----------------------------------------------------------------------------
-- announce: false = update silently (e.g. after /reload)
function ZoneWatch.Update(announce)
  local zone = nil
  if not Location.IsInInstance() then zone = ns.List.CurrentZone() end
  if zone ~= current then
    current = zone
    -- You arrive standing on the border you just crossed: the edge warning only arms once
    -- you've been away from every border for a while (and never in the first seconds).
    edge.armed, edge.clearFor, edge.graceUntil = false, 0, GetTime() + ZoneWatch.EDGE_GRACE
    ns.Fire("CURRENT_ZONE_CHANGED", zone)
    if zone and announce ~= false and zone ~= lastAnnounced then ZoneWatch.Announce(zone) end
    if zone and announce == false then lastAnnounced = zone end
  end
  updateEdgeTicker()
end

ns.On("ENTERING_WORLD", function(isInitialLogin, isReloadingUi)
  if isReloadingUi then
    ZoneWatch.Update(false) -- no toast spam on /reload
  elseif isInitialLogin then
    C_Timer.After(4, function() ZoneWatch.Update(true) end) -- let the UI settle first
  else
    ZoneWatch.Update(true) -- portals, boats, instances
  end
end)
for _, ev in ipairs({ "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED", "ZONE_CHANGED_INDOORS" }) do
  ns.RegisterEvent(ev, function() ZoneWatch.Update(true) end)
end
for _, cb in ipairs({ "NOTE_ADDED", "NOTE_CHANGED", "NOTE_REMOVED", "NOTES_RESET" }) do
  ns.On(cb, updateEdgeTicker)
end
ns.On("DEV_SIM_CHANGED", function() ZoneWatch.Update(true) end)

-- Leaving triggers ---------------------------------------------------------------------------
ns.RegisterEvent("TAXIMAP_OPENED", function() ZoneWatch.WarnLeaving("taxi") end)

-- Our own casts only (RegisterUnitEvent), and only values we're allowed to read.
local castFrame = CreateFrame("Frame")
local function spellName(id)
  if C_Spell and C_Spell.GetSpellName then return C_Spell.GetSpellName(id) end
  return nil
end
castFrame:SetScript("OnEvent", function(_, _, unit, _, spellID)
  if unit ~= "player" or not spellID or Location.IsSecret(spellID) then return end
  if ns.Teleports.IsTeleport(spellID, spellName(spellID)) then ZoneWatch.WarnLeaving("teleport") end
end)
if not pcall(castFrame.RegisterUnitEvent, castFrame, "UNIT_SPELLCAST_START", "player") then
  ns.badEvents.UNIT_SPELLCAST_START = true
end
