-- Forever Notes - Diagnostics: what the client supports, where the player is, whether saved
-- data survived. Printed by /fnote debug and shown in the dev addon's API check tab.
local _, ns = ...

local Diag = {}
ns.Diag = Diag
local Location = ns.Location

-- APIs the addon relies on (plan §9 Phase 0, §11). "path" is looked up from _G.
Diag.APIS = {
  "issecretvalue",
  "Menu.ModifyMenu",
  "MenuUtil.CreateContextMenu",
  "TooltipDataProcessor.AddTooltipPostCall",
  "Settings.RegisterVerticalLayoutCategory",
  "Settings.RegisterAddOnSetting",
  "Settings.RegisterAddOnCategory",
  "Settings.OpenToCategory",
  "C_Map.GetMapChildrenInfo",
  "C_Map.GetWorldPosFromMapPos",
  "C_Map.GetMapInfoAtPosition",
  "C_Spell.GetSpellName",
  "WorldMapFrame.AddOverlayFrame",
  "WorldMapFrame.ScrollContainer.GetNormalizedCursorPosition",
  "MapCanvasDataProviderMixin",
  "CreateScrollBoxListLinearView",
  "CreateDataProvider",
  "ScrollUtil.InitScrollBoxListWithScrollBar",
  "C_Timer.NewTicker",
  "C_AddOns.GetAddOnMetadata",
  "C_EventUtils.IsEventValid",
  "hash_SlashCmdList",
  "UISpecialFrames",
}

-- XML templates the UI uses (checked with C_XMLUtil.GetTemplateInfo).
Diag.TEMPLATES = {
  "WowScrollBoxList", "MinimalScrollBar", "UIPanelScrollFrameTemplate", "BasicFrameTemplateWithInset",
  "UIPanelButtonTemplate", "UICheckButtonTemplate", "InputBoxTemplate", "BackdropTemplate",
  "ForeverNotesRowTemplate",
}

-- Events the addon plans to use (plan §7).
Diag.EVENTS = {
  "ADDON_LOADED", "PLAYER_LOGIN", "PLAYER_LOGOUT", "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA",
  "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
  "PLAYER_TARGET_CHANGED", "UPDATE_MOUSEOVER_UNIT", "TAXIMAP_OPENED", "UNIT_SPELLCAST_START",
}

Diag.LIBS = {
  "LibStub", "CallbackHandler-1.0", "LibDataBroker-1.1", "LibDBIcon-1.0", "HereBeDragons-2.0", "HereBeDragons-Pins-2.0",
}

local function lookup(path)
  local t = _G
  for part in path:gmatch("[^%.]+") do
    if type(t) ~= "table" then return nil end
    t = t[part]
  end
  return t
end
Diag.Lookup = lookup

local function fmt(v)
  if v == nil then return "nil" end
  if Location.IsSecret(v) then return "<secret>" end
  if type(v) == "number" and v % 1 ~= 0 then return ("%.4f"):format(v) end
  return tostring(v)
end

-- Rows: { section, label, value, status } where status is "ok", "bad" or "info".
function Diag.Collect()
  local rows = {}
  local function add(section, label, value, status) rows[#rows + 1] = { section, label, fmt(value), status or "info" } end
  local function safe(section, label, fn)
    local ok, a = pcall(fn)
    if not ok then add(section, label, "error: " .. tostring(a), "bad") end
    return ok and a
  end

  -- Client
  local version, build, _, toc = GetBuildInfo()
  add("Client", "Interface (TOC)", toc, toc == 16001 and "ok" or "bad")
  add("Client", "Version / build", ("%s / %s"):format(tostring(version), tostring(build)))
  add("Client", "WOW_PROJECT_ID", WOW_PROJECT_ID)
  add("Client", "WOW_PROJECT_CAMELOT (Forever)", _G.WOW_PROJECT_CAMELOT,
    (_G.WOW_PROJECT_CAMELOT ~= nil and WOW_PROJECT_ID == _G.WOW_PROJECT_CAMELOT) and "ok" or "bad")
  add("Client", "Addon version", ns.version)

  -- APIs
  for _, path in ipairs(Diag.APIS) do
    local v = lookup(path)
    local note = v ~= nil and "yes" or "MISSING"
    if v == nil and path:find("^WorldMapFrame") and not _G.WorldMapFrame then note = "MISSING (world map not loaded yet: open the map once and re-check)" end
    add("API", path, note, v ~= nil and "ok" or "bad")
  end

  -- Templates
  local getTemplate = C_XMLUtil and C_XMLUtil.GetTemplateInfo
  if getTemplate then
    for _, name in ipairs(Diag.TEMPLATES) do
      local info = getTemplate(name)
      add("Templates", name, info and "yes" or "MISSING", info and "ok" or "bad")
    end
  end
  -- Theme: modern Blizzard pieces the visual style uses (each has a flat fallback)
  if ns.Theme then
    for _, name in ipairs(ns.Theme.TEMPLATES) do
      local ok = ns.Theme.HasTemplate(name)
      add("Theme", "template " .. name, ok and "yes" or "missing (flat fallback)", ok and "ok" or "info")
    end
    for _, name in ipairs(ns.Theme.ATLASES) do
      local ok = ns.Theme.HasAtlas(name)
      add("Theme", "atlas " .. name, ok and "yes" or "missing (flat fallback)", ok and "ok" or "info")
    end
    add("Theme", "animations", ns.db and ns.db.settings.animations ~= false and "on" or "off")
  end
  add("Templates", "List implementation", ns.listImpl or "(open the list once, then re-check)",
    ns.listImpl == "ScrollBox" and "ok" or (ns.listImpl and "bad" or "info"))

  -- Events
  local isValid = C_EventUtils and C_EventUtils.IsEventValid
  for _, ev in ipairs(Diag.EVENTS) do
    if isValid then
      local ok = isValid(ev)
      add("Events", ev, ok and "valid" or "UNKNOWN", ok and "ok" or "bad")
    end
  end
  for ev in pairs(ns.badEvents) do add("Events", ev, "failed to register", "bad") end

  -- Libraries
  for _, name in ipairs(Diag.LIBS) do
    if name == "LibStub" then
      add("Libs", name, LibStub and ("minor " .. tostring(LibStub.minor)) or "MISSING", LibStub and "ok" or "bad")
    else
      local lib, minor
      if LibStub then lib, minor = LibStub(name, true) end
      add("Libs", name, lib and ("minor " .. tostring(minor)) or "MISSING", lib and "ok" or "bad")
    end
  end

  -- Position
  safe("Position", "position", function()
    local raw, rx, ry = Location.GetRawPlayerPosition()
    local info = Location.GetMapInfo(raw)
    add("Position", "Best mapID", raw)
    add("Position", "Map name", info and info.name)
    add("Position", "Map type", info and info.mapType)
    add("Position", "Raw x, y (0-100)", rx and ("%.1f, %.1f"):format(rx * 100, ry * 100))
    local zone = Location.GetZoneForMap(raw)
    add("Position", "Parent zone", zone and ("%d (%s)"):format(zone, Location.GetMapName(zone) or "?"))
    local cont = Location.GetContinentForMap(raw)
    add("Position", "Continent", cont and ("%d (%s)"):format(cont, Location.GetMapName(cont) or "?"))
    local z, x, y = Location.GetPlayerPosition()
    add("Position", "Zone x, y (0-100)", z and ("%.1f, %.1f"):format(x * 100, y * 100) or nil)
    local wx, wy, inst = Location.GetPlayerWorldPosition()
    add("Position", "World x, y / instance", wx and ("%.1f, %.1f / %s"):format(wx, wy, tostring(inst)))
    add("Position", "In instance", Location.IsInInstance())
    add("Position", "In combat", Location.InCombat())
    if ns.ZoneWatch then
      add("Position", "Zone watch: current zone", ns.ZoneWatch.CurrentZone())
      local x0 = select(2, Location.GetPlayerPosition())
      if zone and x0 then
        local _, px, py = Location.GetPlayerPosition()
        add("Position", "Near another zone (50 yd)?", Location.NearZoneEdge(zone, px, py, 50) or "no")
      end
    end
  end)

  -- Target (are NPC names/GUIDs secret on Forever out of combat? plan §11)
  safe("Target", "target", function()
    if UnitExists("target") then
      local name, guid = UnitName("target"), UnitGUID("target")
      add("Target", "Is player", UnitIsPlayer("target"))
      add("Target", "UnitName secret?", Location.IsSecret(name), Location.IsSecret(name) and "bad" or "ok")
      add("Target", "UnitGUID secret?", Location.IsSecret(guid), Location.IsSecret(guid) and "bad" or "ok")
      add("Target", "Name", name)
    else
      add("Target", "(no target)", "target an NPC and re-run to test secret values")
    end
  end)

  -- Saved data
  local db, li = ns.db, ns.loadInfo or {}
  if db then
    add("Saved", "Found saved data at load", li.existed, "info")
    add("Saved", "Sessions loaded", db.meta.sessions)
    add("Saved", "Last logout saved at", db.meta.lastLogoutAt and date("%Y-%m-%d %H:%M:%S", db.meta.lastLogoutAt))
    local t = db.meta.saveTest
    add("Saved", "Save test", t and ("#%d written %s"):format(t.n, date("%Y-%m-%d %H:%M:%S", t.at)) or "not written yet")
    add("Saved", "Notes / history", ("%d / %d"):format(ns.Util.CountKeys(db.notes), #db.history))
    add("Saved", "Repairs at load", #(li.report or {}))
    add("Saved", "Debug messages", db.settings.debug)
  else
    add("Saved", "ns.db", "NOT LOADED", "bad")
  end

  add("Slash", "Primary command", ns.Slash and ns.Slash.primary)
  return rows
end

local STATUS_COLOR = { ok = "|cff33dd33", bad = "|cffff4444", info = "|cffcccccc" }
Diag.STATUS_COLOR = STATUS_COLOR

-- Colored text lines (chat or dev window).
function Diag.Lines(rows)
  rows = rows or Diag.Collect()
  local lines, section = {}, nil
  for _, r in ipairs(rows) do
    if r[1] ~= section then
      section = r[1]
      lines[#lines + 1] = "|cffffd100" .. section .. "|r"
    end
    lines[#lines + 1] = ("  %s: %s%s|r"):format(r[2], STATUS_COLOR[r[4]] or "", ns.Util.EscapeText(r[3]))
  end
  return lines
end

function Diag.Print()
  for _, line in ipairs(Diag.Lines()) do DEFAULT_CHAT_FRAME:AddMessage(line) end
end
