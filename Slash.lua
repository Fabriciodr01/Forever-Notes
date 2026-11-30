-- Forever Notes - slash commands. The main command is /fnote. /fnotes and /forevernotes always
-- work too; /fnote is added at login only if no other addon already owns it.
local _, ns = ...

local L = ns.L
local Util = ns.Util
local Slash = { PREFERRED = "/fnote", primary = "/fnotes", commands = {} }
ns.Slash = Slash

-- Register a subcommand: fn(rest) gets the text after the subcommand word.
function Slash.Register(name, fn) Slash.commands[name] = fn end

function Slash.Dispatch(msg)
  msg = Util.Trim(msg)
  local word, rest = msg:match("^(%S+)%s*(.-)$")
  word = word and word:lower() or ""
  local fn = Slash.commands[word]
  if fn then fn(rest or "") else Slash.commands.help() end
end

SLASH_FOREVERNOTES1 = "/fnotes"
SLASH_FOREVERNOTES2 = "/forevernotes"
SlashCmdList.FOREVERNOTES = function(msg) Slash.Dispatch(msg) end

-- Is `cmd` (e.g. "/fnote") registered by someone else? Checks the chat hash (if already built)
-- and every SLASH_<KEY><n> global of other SlashCmdList entries.
function Slash.IsTaken(cmd)
  cmd = cmd:lower()
  local hash = _G.hash_SlashCmdList
  if hash and hash[cmd:upper()] and hash[cmd:upper()] ~= SlashCmdList.FOREVERNOTES then return true end
  for key in pairs(SlashCmdList) do
    if key ~= "FOREVERNOTES" then
      for i = 1, 20 do
        local v = _G["SLASH_" .. key .. i]
        if v == nil then break end
        if type(v) == "string" and v:lower() == cmd then return true, key end
      end
    end
  end
  return false
end

ns.On("LOGIN", function()
  local cmd = Slash.PREFERRED
  if Slash.IsTaken(cmd) then
    ns.Print(L.SLASH_TAKEN:format(cmd, Slash.primary))
  else
    SLASH_FOREVERNOTES3 = cmd
    -- Normally the chat code imports commands lazily (on first use), so setting the global is
    -- enough. Only if our entry was already imported without it do we add it to the hash.
    local hash = _G.hash_SlashCmdList
    if hash and hash.FOREVERNOTES and not hash[cmd:upper()] then hash[cmd:upper()] = SlashCmdList.FOREVERNOTES end
    Slash.primary = cmd
  end
end)

-- Commands -----------------------------------------------------------------------------
local Location, Notes = ns.Location, ns.Notes

Slash.Register("", function() ns.List.Toggle() end)

local HELP = {
  { "", L.HELP_TOGGLE }, { "panel", L.HELP_PANEL }, { "add <text>", L.HELP_ADD },
  { "zone <text>", L.HELP_ZONE }, { "in <zone> <text>", L.HELP_IN }, { "here <text>", L.HELP_HERE },
  { "at <x> <y> <text>", L.HELP_AT }, { "button", L.HELP_BUTTON }, { "config", L.HELP_CONFIG }, { "debug", L.HELP_DEBUG }, { "debug save", L.HELP_SAVETEST },
  { "version", L.HELP_VERSION }, { "help", L.HELP_HELP },
}
Slash.Register("help", function()
  local p = Slash.primary
  ns.Print(L.HELP_HEADER)
  for _, h in ipairs(HELP) do
    DEFAULT_CHAT_FRAME:AddMessage(("  |cffffd100%s%s|r - %s"):format(p, h[1] ~= "" and (" " .. h[1]) or "", h[2]))
  end
  DEFAULT_CHAT_FRAME:AddMessage("  " .. L.HELP_EXAMPLES:format(p, p, p))
end)

-- One confirmation line per slash add, showing what was parsed.
local function added(note)
  ns.Print(L.ADDED:format(Util.EscapeText(note.text), Notes.Where(note)))
end

-- The NPC you have targeted (name, npcID), or nil. Out of combat only; secret values are skipped.
function Slash.TargetNPC()
  if Location.InCombat() or not UnitExists("target") or UnitIsPlayer("target") or UnitPlayerControlled("target") then return nil end
  local name, guid = UnitName("target"), UnitGUID("target")
  if not name or Location.IsSecret(name) then return nil end
  if Location.IsSecret(guid) then guid = nil end
  return name, Util.NpcIDFromGUID(guid)
end

Slash.Register("add", function(rest)
  local text = Util.Trim(rest)
  if text == "" then return Slash.commands.help() end
  local fields = { text = text }
  local npc, npcID = Slash.TargetNPC()
  if npc then
    fields.npc, fields.npcID, fields.type = npc, npcID, "npc"
    local zone, x, y = Location.GetPlayerPosition()
    if zone then fields.mapID, fields.x, fields.y = zone, x, y end
  end
  local note = Notes.Create(fields)
  if note then added(note) end
end)

Slash.Register("panel", function() ns.ZonePanel.Toggle() end)

Slash.Register("zone", function(rest)
  local text = Util.Trim(rest)
  if text == "" then return Slash.commands.help() end
  local zone = not Location.IsInInstance() and ns.List.CurrentZone()
  if not zone then ns.Print(L.NO_ZONE_HERE); return end
  local note = Notes.Create({ text = text, mapID = zone })
  if note then added(note) end
end)

Slash.Register("in", function(rest)
  local mapID, text, cands = Location.ParseZoneText(Location.GetZoneListFlat(), rest)
  if not mapID then
    if text == "ambiguous" then
      local names = {}
      for i = 1, math.min(5, #cands) do names[i] = Util.EscapeText(cands[i].label) end
      ns.Print(L.IN_AMBIGUOUS:format(table.concat(names, ", ")))
    elseif text == "unknown" then
      ns.Print(L.IN_UNKNOWN)
    else
      ns.Print(L.IN_USAGE:format(Slash.primary))
    end
    return
  end
  local note = Notes.Create({ text = text, mapID = mapID })
  if note then added(note) end
end)

Slash.Register("button", function()
  local s = ns.db.settings
  s.minimapButton = not s.minimapButton
  ns.Fire("SETTING_CHANGED", "minimapButton", s.minimapButton)
  ns.Print(s.minimapButton and L.BUTTON_SHOWN or L.BUTTON_HIDDEN:format(Slash.primary))
end)

Slash.Register("config", function() if ns.Options then ns.Options.Open() end end)
Slash.Register("options", function() if ns.Options then ns.Options.Open() end end)

Slash.Register("here", function(rest)
  local text = Util.Trim(rest)
  if text == "" then return Slash.commands.help() end
  local zone, x, y = Location.GetPlayerPosition()
  if not zone or Location.IsInInstance() then ns.Print(L.NO_POSITION); return end
  local note = Notes.Create({ text = text, mapID = zone, x = x, y = y })
  if note then added(note) end
end)

local AT_ERRORS = { ambiguous = L.AT_AMBIGUOUS, range = L.AT_RANGE }
Slash.Register("at", function(rest)
  local x, y, text = Location.ParseCoordPair(rest)
  if not x then ns.Print((AT_ERRORS[y] or L.AT_USAGE):format(Slash.primary)); return end
  text = Util.Trim(text)
  if text == "" then ns.Print(L.AT_USAGE:format(Slash.primary)); return end
  local zone = not Location.IsInInstance() and Location.GetZoneForMap(C_Map.GetBestMapForUnit("player"))
  if not zone then ns.Print(L.AT_NO_ZONE); return end
  local note = Notes.Create({ text = text, mapID = zone, x = x / 100, y = y / 100 })
  if note then added(note) end
end)

Slash.Register("version", function()
  ns.Print(L.VERSION:format(ns.version, tostring(select(4, GetBuildInfo()))))
end)

Slash.Register("debug", function(rest)
  if rest:lower() == "save" then
    local t = ns.db.meta.saveTest or { n = 0 }
    t.n = (tonumber(t.n) or 0) + 1
    t.at = time()
    ns.db.meta.saveTest = t
    ns.Print(L.SAVETEST_WRITTEN:format(t.n, date("%H:%M:%S", t.at), Slash.primary))
    return
  end
  local s = ns.db.settings
  s.debug = not s.debug
  ns.Diag.Print()
  ns.Print(s.debug and L.DEBUG_ON or L.DEBUG_OFF)
end)
