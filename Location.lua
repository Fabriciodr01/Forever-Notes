-- Forever Notes - Location: player position, map hierarchy, world coords, instance/combat checks.
-- Never hard-codes map IDs: everything comes from C_Map at runtime.
-- GetPlayerPosition / IsInInstance / InCombat are always called through ns.Location, so the
-- dev addon's simulators can replace them while it is loaded.
local _, ns = ...

local Location = {}
ns.Location = Location

local MAPTYPE = (Enum and Enum.UIMapType) or {}
local ZONE = MAPTYPE.Zone or 3
local CONTINENT = MAPTYPE.Continent or 2
Location.MAPTYPE_ZONE, Location.MAPTYPE_CONTINENT = ZONE, CONTINENT

local function HBD() return LibStub and LibStub("HereBeDragons-2.0", true) end

-- Secret values (Midnight restrictions) can't be compared or stored; treat them as unknown.
function Location.IsSecret(v)
  return issecretvalue ~= nil and issecretvalue(v) == true
end

function Location.GetMapInfo(mapID)
  if type(mapID) ~= "number" then return nil end
  return C_Map.GetMapInfo(mapID)
end

function Location.GetMapName(mapID)
  local info = Location.GetMapInfo(mapID)
  return info and info.name or nil
end

function Location.IsZone(mapID)
  local info = Location.GetMapInfo(mapID)
  return info ~= nil and info.mapType == ZONE
end

-- Walk up the parent chain to the first map of `mapType`. Stops (nil) once above that level.
local function findAncestor(mapID, mapType)
  for _ = 1, 20 do -- guard against a malformed loop in map data
    local info = Location.GetMapInfo(mapID)
    if not info then return nil end
    if info.mapType == mapType then return mapID end
    if info.mapType < mapType then return nil end -- cosmic/world/continent are "above" zones
    mapID = info.parentMapID
    if not mapID or mapID == 0 then return nil end
  end
  return nil
end

-- Zone-level map for any map (a cave/micro/sub-floor map returns its parent zone).
function Location.GetZoneForMap(mapID) return findAncestor(mapID, ZONE) end
function Location.GetContinentForMap(mapID) return findAncestor(mapID, CONTINENT) end

-- Translate normalized coords from one map to another (e.g. cave -> parent zone).
function Location.TranslateToMap(x, y, fromMap, toMap)
  if fromMap == toMap then return x, y end
  local hbd = HBD()
  if hbd then
    local tx, ty = hbd:TranslateZoneCoordinates(x, y, fromMap, toMap, true)
    if tx then return tx, ty end
  end
  -- Fallback without HBD: go through world coordinates.
  if C_Map.GetWorldPosFromMapPos and C_Map.GetMapPosFromWorldPos and CreateVector2D then
    local continentID, worldPos = C_Map.GetWorldPosFromMapPos(fromMap, CreateVector2D(x, y))
    if continentID and worldPos then
      local _, mapPos = C_Map.GetMapPosFromWorldPos(continentID, worldPos, toMap)
      if mapPos then return mapPos:GetXY() end
    end
  end
  return nil
end

-- Raw position on the most detailed map the game reports. Returns mapID, x, y (x/y may be nil).
function Location.GetRawPlayerPosition()
  local mapID = C_Map.GetBestMapForUnit("player")
  if not mapID or Location.IsSecret(mapID) then return nil end
  local pos = C_Map.GetPlayerMapPosition(mapID, "player") -- nil inside instances
  if not pos then return mapID end
  local x, y = pos:GetXY()
  if Location.IsSecret(x) or Location.IsSecret(y) or not x or not y then return mapID end
  return mapID, x, y
end

-- Player position on the zone-level map. Returns zoneMapID, x, y (0..1), rawMapID; or nil.
function Location.GetPlayerPosition()
  local mapID, x, y = Location.GetRawPlayerPosition()
  if not (mapID and x and y) then return nil end
  local zone = Location.GetZoneForMap(mapID)
  if not zone then return nil end
  if zone ~= mapID then
    x, y = Location.TranslateToMap(x, y, mapID, zone)
    if not x then return nil end
  end
  return zone, x, y, mapID
end

-- World coordinates (yards) of a zone position, via HBD. Returns x, y, instanceID or nil.
function Location.ZoneToWorld(mapID, x, y)
  local hbd = HBD()
  if not (hbd and mapID and x and y) then return nil end
  return hbd:GetWorldCoordinatesFromZone(x, y, mapID)
end

-- Player world position, derived from GetPlayerPosition so the dev simulators apply here too.
function Location.GetPlayerWorldPosition()
  local zone, x, y = Location.GetPlayerPosition()
  if not zone then return nil end
  return Location.ZoneToWorld(zone, x, y)
end

function Location.IsInInstance()
  local inInstance, instanceType = IsInInstance()
  return inInstance == true and instanceType ~= "none"
end

function Location.InCombat()
  return InCombatLockdown() == true
end

-- Coordinates -----------------------------------------------------------------------------
-- Users type coords as 0-100. A comma inside a number is a decimal point (45,3 = 45.3) for
-- pt-BR/EU keyboards. Pure functions, shared by the editor fields and /fnote at.

-- "45", "45.3", "45,3", ".5", "45." -> number; anything else (incl. "1e2", "0x10", "-1") -> nil
function Location.ParseNumber(s)
  if type(s) ~= "string" then return nil end
  s = s:gsub(",", ".")
  if s:match("^%d+%.?%d*$") or s:match("^%.%d+$") then return tonumber(s) end
  return nil
end

local function inRange(v) return v >= 0 and v <= 100 end
local function join(a, b) if a == "" then return b elseif b == "" then return a end return a .. " " .. b end

-- Read "X Y [rest...]" from the start of a string. Accepted: "45.3 67.8", "45,3 67,8",
-- "45.3, 67.8", and one token with a dot AND a comma: "45.3,67.8".
-- Returns x, y, rest  or  nil, errorKey ("usage" | "ambiguous" | "range").
function Location.ParseCoordPair(s)
  s = type(s) == "string" and s or ""
  local t1, t2, rest = s:match("^%s*(%S+)%s*(%S*)%s*(.-)%s*$")
  if not t1 then return nil, "usage" end
  local n1 = Location.ParseNumber((t1:gsub(",$", ""))) -- "45.3," from "45.3, 67.8"
  local n2 = t2 ~= "" and Location.ParseNumber(t2) or nil
  local x, y
  if n1 and n2 then
    x, y = n1, n2
  else
    local a, b = t1:match("^([^,]+),([^,]+)$")
    if a and t1:find("%.") then -- "45.3,67.8": dot and comma, split at the comma
      x, y = Location.ParseNumber(a), Location.ParseNumber(b)
      if not (x and y) then return nil, "usage" end
      rest = join(t2, rest)
    elseif a and Location.ParseNumber(a) and Location.ParseNumber(b) then
      return nil, "ambiguous" -- "45,67": is it 45.67 or 45 and 67?
    else
      return nil, "usage"
    end
  end
  if not (inRange(x) and inRange(y)) then return nil, "range" end
  return x, y, rest
end

-- Zone list --------------------------------------------------------------------------------
-- Every zone-level map, grouped by continent and sorted by name, built from C_Map by walking
-- down from the top of the player's map tree. Cached after the first successful build.
-- Returns { { mapID, name, zones = { { mapID, name }, ... } }, ... }
local zoneListCache
function Location.GetZoneList()
  if zoneListCache then return zoneListCache end
  local top = C_Map.GetBestMapForUnit("player")
  local guard = 0
  while top and guard < 20 do
    local info = Location.GetMapInfo(top)
    if not info or not info.parentMapID or info.parentMapID == 0 then break end
    top = info.parentMapID
    guard = guard + 1
  end
  if not top or not C_Map.GetMapChildrenInfo then return {} end
  local byContinent, continents = {}, {}
  for _, m in ipairs(C_Map.GetMapChildrenInfo(top, nil, true) or {}) do
    if m.mapType == ZONE and m.name and m.name ~= "" then
      local cont = Location.GetContinentForMap(m.mapID) or 0
      local group = byContinent[cont]
      if not group then
        group = { mapID = cont, name = Location.GetMapName(cont) or "?", zones = {} }
        byContinent[cont] = group
        continents[#continents + 1] = group
      end
      group.zones[#group.zones + 1] = { mapID = m.mapID, name = m.name }
    end
  end
  table.sort(continents, function(a, b) return a.name < b.name end)
  for _, c in ipairs(continents) do table.sort(c.zones, function(a, b) return a.name < b.name end) end
  if #continents > 0 then zoneListCache = continents end
  return continents
end

-- The zone list flattened for searching: { { mapID, name, continent, folded, label }, ... }.
-- label adds the continent when two zones share a name.
local flatCache
function Location.GetZoneListFlat()
  if flatCache then return flatCache end
  local flat, count = {}, {}
  local continents = Location.GetZoneList()
  for _, c in ipairs(continents) do
    for _, z in ipairs(c.zones) do
      flat[#flat + 1] = { mapID = z.mapID, name = z.name, continent = c.name, folded = ns.Util.Fold(z.name) }
      count[z.name] = (count[z.name] or 0) + 1
    end
  end
  for _, z in ipairs(flat) do
    z.label = count[z.name] > 1 and (z.name .. " — " .. z.continent) or z.name
  end
  if #continents > 0 then flatCache = flat end
  return flat
end

-- Rank zones against what the user typed: exact > starts with > a word starts with > contains.
-- Pure (takes the flat list), so it is unit-tested. Returns up to `max` entries.
function Location.MatchZones(flat, query, max)
  local q = ns.Util.Fold(ns.Util.Trim(query))
  local out = {}
  if q == "" then return out end
  for _, z in ipairs(flat) do
    local f, score = z.folded, nil
    if f == q then score = 0
    elseif f:sub(1, #q) == q then score = 1
    elseif f:find(" " .. q, 1, true) then score = 2
    elseif f:find(q, 1, true) then score = 3 end
    if score then out[#out + 1] = { zone = z, score = score } end
  end
  table.sort(out, function(a, b)
    if a.score ~= b.score then return a.score < b.score end
    return a.zone.name < b.zone.name
  end)
  local result = {}
  for i = 1, math.min(max or 8, #out) do result[i] = out[i].zone end
  return result
end

-- mapID of the zone whose name is exactly `name` (accents/case ignored), or nil.
function Location.FindZoneByName(flat, name)
  local q = ns.Util.Fold(ns.Util.Trim(name))
  if q == "" then return nil end
  for _, z in ipairs(flat) do
    if z.folded == q or ns.Util.Fold(z.label) == q then return z.mapID end
  end
  return nil
end

-- "/fnote in <zone> <text>": split the zone from the text. Accepted:
--   "Stormwind City" upgrade alchemy   (quotes)       Stormwind City: upgrade alchemy (colon)
--   stormwind city upgrade alchemy     (longest exact zone name at the start)
--   stormwind upgrade alchemy          (first word starts exactly one zone's name)
-- Returns mapID, text  or  nil, err ("usage" | "unknown" | "ambiguous"), candidates.
function Location.ParseZoneText(flat, rest)
  local Util = ns.Util
  rest = Util.Trim(rest)
  if rest == "" then return nil, "usage" end
  local zonePart, text = rest:match('^"([^"]+)"%s*(.*)$')
  if not zonePart then zonePart, text = rest:match("^([^:]+):%s*(.*)$") end
  local function prefixMatches(q)
    q = Util.Fold(Util.Trim(q))
    local out = {}
    for _, z in ipairs(flat) do
      if z.folded:sub(1, #q) == q or z.folded:find(" " .. q, 1, true) then out[#out + 1] = z end
    end
    return out
  end
  if zonePart then
    text = Util.Trim(text)
    if text == "" then return nil, "usage" end
    local id = Location.FindZoneByName(flat, zonePart)
    if id then return id, text end
    local m = prefixMatches(zonePart)
    if #m == 1 then return m[1].mapID, text end
    return nil, #m > 1 and "ambiguous" or "unknown", m
  end
  local words = {}
  for w in rest:gmatch("%S+") do words[#words + 1] = w end
  if #words < 2 then return nil, "usage" end
  for k = #words - 1, 1, -1 do
    local id = Location.FindZoneByName(flat, table.concat(words, " ", 1, k))
    if id then return id, table.concat(words, " ", k + 1) end
  end
  local m = prefixMatches(words[1])
  if #m == 1 then return m[1].mapID, table.concat(words, " ", 2) end
  return nil, #m > 1 and "ambiguous" or "unknown", m
end

-- Is the zone position (x, y) within `yards` of a different zone? Samples 8 points around it on
-- the continent map. Returns the neighbouring zone's mapID, or nil. Returns nil too when the
-- map data disagrees with where we are (unreliable spot), so it never nags by mistake.
function Location.NearZoneEdge(zone, x, y, yards)
  local hbd = HBD()
  if not (hbd and zone and x and C_Map.GetMapInfoAtPosition) then return nil end
  local cont = Location.GetContinentForMap(zone)
  if not cont then return nil end
  local cx, cy = hbd:TranslateZoneCoordinates(x, y, zone, cont, true)
  local w, h = hbd:GetZoneSize(cont)
  if not (cx and w and w > 0 and h and h > 0) then return nil end
  local here = C_Map.GetMapInfoAtPosition(cont, cx, cy)
  if not here or Location.GetZoneForMap(here.mapID) ~= zone then return nil end
  for i = 0, 7 do
    local a = i * math.pi / 4
    local info = C_Map.GetMapInfoAtPosition(cont, cx + math.cos(a) * yards / w, cy + math.sin(a) * yards / h)
    if info then
      local other = Location.GetZoneForMap(info.mapID)
      if other and other ~= zone then return other end
    end
  end
  return nil
end

-- Distance in yards between the player and a zone position, or nil (other continent, no
-- position, instance...).
function Location.DistanceToPlayer(mapID, x, y)
  local hbd = HBD()
  local zone, px, py = Location.GetPlayerPosition()
  if not (hbd and zone and mapID and x and y) then return nil end
  return hbd:GetZoneDistance(zone, px, py, mapID, x, y)
end
