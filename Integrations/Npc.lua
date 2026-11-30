-- Forever Notes - NPC features:
--  * right-click an NPC's unit frame -> "Add Forever Note for <name>" (prefilled: NPC + your spot)
--  * "Forever Notes: N notes" line in that NPC's tooltip
--  * a toast when you target or mouse over an NPC that has open notes (once per NPC per 5 min)
-- Out of combat only, and never with secret (restricted) unit values.
local _, ns = ...

local L, Util, Types = ns.L, ns.Util, ns.Types
local Notes, Location = ns.Notes, ns.Location

local Npc = {}
ns.Npc = Npc

Npc.ALERT_COOLDOWN = 300
local lastAlert = {}

-- name, npcID of a unit if it's a readable NPC (not a player or a player's pet), else nil.
function Npc.Read(unit)
  if Location.InCombat() or not UnitExists(unit) or UnitIsPlayer(unit) or UnitPlayerControlled(unit) then return nil end
  local name, guid = UnitName(unit), UnitGUID(unit)
  if not name or Location.IsSecret(name) then return nil end
  if Location.IsSecret(guid) then guid = nil end
  return name, Util.NpcIDFromGUID(guid)
end

function Npc.AddNoteFor(unit)
  local name, npcID = Npc.Read(unit)
  if not name then return end
  local prefill = { npc = name, npcID = npcID, type = "npc" }
  local zone, x, y = Location.GetPlayerPosition() -- the NPC's own position isn't available
  if zone then prefill.mapID, prefill.x, prefill.y = zone, x, y end
  ns.Editor.Open(nil, prefill)
end

-- Unit right-click menu ------------------------------------------------------------------------
local MENU_TAGS = { "MENU_UNIT_TARGET", "MENU_UNIT_FOCUS", "MENU_UNIT_NPC", "MENU_UNIT_ENEMY_NPC", "MENU_UNIT_FRIENDLY_NPC" }
Npc.menuHooked = false
if Menu and Menu.ModifyMenu then
  for _, tag in ipairs(MENU_TAGS) do
    local ok = pcall(Menu.ModifyMenu, tag, function(_, root, contextData)
      local unit = contextData and contextData.unit
      if not unit then return end
      local name = Npc.Read(unit)
      if not name then return end
      root:CreateDivider()
      root:CreateButton(L.UNIT_MENU_ADD:format(Util.EscapeText(name)), function() Npc.AddNoteFor(unit) end)
    end)
    if ok then Npc.menuHooked = true end
  end
end

-- Tooltip line -----------------------------------------------------------------------------------
Npc.tooltipHooked = false
if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
  Npc.tooltipHooked = pcall(TooltipDataProcessor.AddTooltipPostCall, Enum.TooltipDataType.Unit, function(tooltip)
    if tooltip ~= GameTooltip or not ns.db then return end
    local ok, _, unit = pcall(tooltip.GetUnit, tooltip)
    if not ok or not unit or Location.IsSecret(unit) then return end
    local name, npcID = Npc.Read(unit)
    if not name then return end
    local n = #Notes.ForNpc(name, npcID)
    if n > 0 then
      tooltip:AddLine(("|cff%s%s|r %s"):format(ns.COLOR, L.ADDON_TITLE .. ":", n == 1 and L.NPC_ONE or L.NPC_MANY:format(n)))
    end
  end)
end

-- Alerts on target / mouseover -----------------------------------------------------------------
function Npc.Check(unit)
  if not ns.db.settings.npcAlerts then return end
  local name, npcID = Npc.Read(unit)
  if name then Npc.Alert(name, npcID) end
end

-- Toast for an NPC's open notes (force: ignore the cooldown; used by /fndev npc).
function Npc.Alert(name, npcID, force)
  local notes = Notes.ForNpc(name, npcID)
  if #notes == 0 then return end
  local key = npcID or Util.Fold(name)
  if not force and lastAlert[key] and GetTime() - lastAlert[key] < Npc.ALERT_COOLDOWN then return end
  lastAlert[key] = GetTime()
  ns.Toast.Push({
    style = "info", key = "npc:" .. tostring(key), icon = Types.IconFor(notes[1]),
    title = Util.EscapeText(name),
    body = #notes == 1 and L.NPC_ONE or L.NPC_MANY:format(#notes),
    lines = ns.Toast.NoteLines(notes),
    onOpen = function() ns.Editor.Open(notes[1].id) end,
  })
  ns.Fire("NPC_ALERT", name, #notes)
end

ns.RegisterEvent("PLAYER_TARGET_CHANGED", function() Npc.Check("target") end)
ns.RegisterEvent("UPDATE_MOUSEOVER_UNIT", function() Npc.Check("mouseover") end)
