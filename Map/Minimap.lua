-- Forever Notes - minimap pins for open notes with an exact spot (HereBeDragons-Pins handles
-- minimap rotation, zoom, indoor/outdoor scale and edge clamping). Settings: show/hide, float on
-- the minimap edge when far away, pin size.
local _, ns = ...

local Notes = ns.Notes

local MinimapPins = {}
ns.MinimapPins = MinimapPins

local REF = "ForeverNotesMinimap"
local pool = ns.Pins.Pool()

local function HBDPins() return LibStub and LibStub("HereBeDragons-Pins-2.0", true) end

function MinimapPins.Refresh()
  local hbd = HBDPins()
  if not hbd then return end
  hbd:RemoveAllMinimapIcons(REF)
  pool.Reset()
  local s = ns.db.settings
  if not s.minimapPins then return end
  local size = 16 * (s.pinSize or 1)
  for _, c in ipairs(Notes.Clusters()) do
    local pin = pool.Get()
    ns.Pins.Fill(pin, c, size, false)
    hbd:AddMinimapIconMap(REF, pin, c.mapID, c.x, c.y, false, s.edgePins)
  end
end

local pending = false
function MinimapPins.RequestRefresh()
  if pending then return end
  pending = true
  C_Timer.After(0, function() pending = false; MinimapPins.Refresh() end)
end

function MinimapPins.PinCount() return pool.Count() end

ns.On("LOGIN", MinimapPins.Refresh)
for _, cb in ipairs({ "NOTE_ADDED", "NOTE_CHANGED", "NOTE_REMOVED", "NOTES_RESET" }) do
  ns.On(cb, MinimapPins.RequestRefresh)
end
ns.On("SETTING_CHANGED", function(key)
  if key == "minimapPins" or key == "edgePins" or key == "pinSize" then MinimapPins.RequestRefresh() end
end)
