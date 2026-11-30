-- Forever Notes - world map: a Forever Notes button on the map (left-click: place a note by
-- clicking the map; right-click: notes list), the placement overlay, and pins for notes with an
-- exact spot. Placing on a cave/city sub-map stores the spot on its parent zone.
local _, ns = ...

local L, Theme, W = ns.L, ns.Theme, ns.Widgets
local Notes, Location = ns.Notes, ns.Location

local WorldMap = {}
ns.WorldMap = WorldMap

local REF = "ForeverNotes"
local button, overlay, banner
local placing, onPicked -- onPicked(zone, x, y) or onPicked(nil) when cancelled
local selectedId          -- note picked in the list (double-click); its pin is highlighted
local reopenList          -- the list stepped aside for the map; bring it back when the map closes
local pool = ns.Pins.Pool()

local function HBDPins() return LibStub and LibStub("HereBeDragons-Pins-2.0", true) end

local ZONE = Location.MAPTYPE_ZONE

-- Placement ----------------------------------------------------------------------------------
local function setBanner(text, warn)
  banner.text:SetText(text)
  if warn then banner.text:SetTextColor(1, 0.55, 0.1) else banner.text:SetTextColor(1, 0.82, 0) end
end

function WorldMap.StopPlacing(cancelled)
  if not placing then return end
  placing = false
  if overlay then overlay:Hide() end
  if button then button.glow:Hide() end
  local cb = onPicked
  onPicked = nil
  if cancelled and cb then cb(nil) end
end

function WorldMap.IsPlacing() return placing end

local function updateHint()
  if not placing then return end
  local info = Location.GetMapInfo(WorldMapFrame:GetMapID())
  if info and info.mapType < ZONE then setBanner(L.MAP_ZOOM_IN, true)
  else setBanner(L.MAP_PLACE_HINT) end
end

function WorldMap.StartPlacing(callback)
  if not overlay then return false end
  placing, onPicked = true, callback
  overlay:Show()
  button.glow:Show()
  Theme.AppearAnim(banner, { slideY = -8, duration = 0.2 })
  updateHint()
  return true
end

local function place()
  local mapID = WorldMapFrame:GetMapID()
  local x, y = WorldMapFrame.ScrollContainer:GetNormalizedCursorPosition()
  local info = Location.GetMapInfo(mapID)
  if not (info and x and y and x >= 0 and x <= 1 and y >= 0 and y <= 1) then return end
  if info.mapType < ZONE then setBanner(L.MAP_ZOOM_IN, true); return end
  local zone = mapID
  if info.mapType ~= ZONE then -- cave / city floor / dungeon map: translate to the parent zone
    zone = Location.GetZoneForMap(mapID)
    if zone then x, y = Location.TranslateToMap(x, y, mapID, zone) end
    if not (zone and x and x >= 0 and x <= 1 and y >= 0 and y <= 1) then setBanner(L.MAP_CANT_PLACE, true); return end
  end
  local cb = onPicked
  onPicked = nil
  WorldMap.StopPlacing(false)
  if cb then cb(zone, x, y) else ns.Editor.Open(nil, { mapID = zone, x = x, y = y }) end
end

-- "Pick on map" from the editor: open the map (at mapID if given) and place.
function WorldMap.Pick(mapID, callback)
  if ns.Location.InCombat() then ns.Print(L.MAP_COMBAT); return false end
  if not WorldMapFrame then return false end
  if not WorldMapFrame:IsShown() then ToggleWorldMap() end
  if mapID and WorldMapFrame.SetMapID then WorldMapFrame:SetMapID(mapID) end
  return WorldMap.StartPlacing(callback)
end

-- Show a note on the map (double-click in the list): open its zone and highlight its pin.
-- fromList: the list steps aside (it could cover the map) and comes back when the map closes.
function WorldMap.ShowNote(note, fromList)
  if not note or not note.mapID then ns.Print(L.NO_ZONE_FOR_NOTE); return false end
  if ns.Location.InCombat() then ns.Print(L.MAP_COMBAT_SHOW); return false end
  if not WorldMapFrame then return false end
  if placing then WorldMap.StopPlacing(true) end
  if not WorldMapFrame:IsShown() then ToggleWorldMap() end
  if WorldMapFrame.SetMapID then WorldMapFrame:SetMapID(note.mapID) end
  selectedId = (note.x and not note.done) and note.id or nil
  WorldMap.RefreshPins()
  if fromList and ns.List.IsShown() then
    reopenList = true
    ns.List.Hide()
  end
  return true
end

function WorldMap.SelectedId() return selectedId end

-- Pins -----------------------------------------------------------------------------------------
function WorldMap.RefreshPins()
  local hbd = HBDPins()
  if not hbd then return end
  hbd:RemoveAllWorldMapIcons(REF)
  pool.Reset()
  if not ns.db.settings.worldPins then return end
  local size = 20 * (ns.db.settings.pinSize or 1)
  for _, c in ipairs(Notes.Clusters()) do
    local wx, wy, instance = Location.ZoneToWorld(c.mapID, c.x, c.y)
    if wx then
      local pin = pool.Get()
      local selected = false
      if selectedId then
        for _, n in ipairs(c.notes) do if n.id == selectedId then selected = true end end
      end
      ns.Pins.Fill(pin, c, size, selected)
      -- World coordinates (no map binding): the pin shows on the zone map and on any cave/city
      -- sub-map covering the spot.
      hbd:AddWorldMapIconWorld(REF, pin, instance, wx, wy, 0)
    end
  end
end

local pending = false
function WorldMap.RequestRefresh()
  if pending then return end
  pending = true
  C_Timer.After(0, function() pending = false; WorldMap.RefreshPins() end)
end

function WorldMap.PinCount() return pool.Count() end

-- Setup ------------------------------------------------------------------------------------------
local function setup()
  if button or not (WorldMapFrame and WorldMapFrame.ScrollContainer) then return end
  local sc = WorldMapFrame.ScrollContainer

  overlay = CreateFrame("Frame", nil, sc)
  overlay:SetAllPoints(sc)
  overlay:SetFrameLevel(sc:GetFrameLevel() + 500)
  overlay:EnableMouse(true)
  local tint = overlay:CreateTexture(nil, "BACKGROUND")
  tint:SetAllPoints()
  tint:SetColorTexture(1, 0.82, 0, 0.05)
  overlay:SetScript("OnMouseDown", function(_, mouse)
    if mouse == "RightButton" then WorldMap.StopPlacing(true) else place() end
  end)
  overlay:Hide()

  banner = CreateFrame("Frame", nil, overlay)
  banner:SetSize(420, 30)
  banner:SetPoint("TOP", 0, -12)
  local bg = banner:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  bg:SetColorTexture(0, 0, 0, 0.75)
  banner.text = banner:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  banner.text:SetPoint("CENTER")

  button = CreateFrame("Button", "ForeverNotesWorldMapButton", sc)
  button:SetSize(32, 32)
  button:SetPoint("BOTTOMLEFT", 10, 10)
  button:SetFrameLevel(sc:GetFrameLevel() + 510)
  button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  local ring = button:CreateTexture(nil, "BACKGROUND")
  ring:SetAllPoints()
  ring:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask")
  ring:SetVertexColor(1, 0.82, 0, 1)
  local icon = Theme.RoundIcon(button, 28)
  icon:SetPoint("CENTER")
  icon:SetTexture("Interface\\Icons\\INV_Misc_Note_01")
  button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight", "ADD")
  button.glow = button:CreateTexture(nil, "OVERLAY")
  button.glow:SetPoint("TOPLEFT", -6, 6); button.glow:SetPoint("BOTTOMRIGHT", 6, -6)
  button.glow:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask")
  button.glow:SetVertexColor(1, 0.82, 0, 0.45)
  button.glow:SetBlendMode("ADD")
  button.glow:Hide()
  button:SetScript("OnClick", function(_, mouse)
    if mouse == "RightButton" then ns.List.Toggle()
    elseif placing then WorldMap.StopPlacing(true)
    else WorldMap.StartPlacing(nil) end
  end)
  W.Tooltip(button, function(tt)
    tt:AddLine(L.ADDON_TITLE)
    tt:AddLine(L.TT_MAP_BUTTON, 1, 1, 1, true)
  end)

  WorldMapFrame:HookScript("OnHide", function()
    WorldMap.StopPlacing(true)
    if selectedId then selectedId = nil; WorldMap.RequestRefresh() end -- selection lasts while you look
    if reopenList then reopenList = false; ns.List.Show() end
  end)
  if WorldMapFrame.OnMapChanged then hooksecurefunc(WorldMapFrame, "OnMapChanged", updateHint) end
  WorldMap.RefreshPins()
end

ns.On("LOGIN", setup)
ns.RegisterEvent("ADDON_LOADED", function(_, name) if name == "Blizzard_WorldMap" then setup() end end)
for _, cb in ipairs({ "NOTE_ADDED", "NOTE_CHANGED", "NOTE_REMOVED", "NOTES_RESET" }) do
  ns.On(cb, WorldMap.RequestRefresh)
end
ns.On("SETTING_CHANGED", function(key) if key == "worldPins" or key == "pinSize" then WorldMap.RequestRefresh() end end)

