-- Forever Notes - minimap button (LibDBIcon): left-click opens the list, right-click a small menu.
-- Hide/show it from that menu, with /fnote button, or in the settings. When the game has the
-- addon compartment (the addons menu by the minimap), Forever Notes is listed there too, so it
-- stays reachable while the button is hidden.
local _, ns = ...

local L, Util, Location, Notes = ns.L, ns.Util, ns.Location, ns.Notes

local MinimapButton = {}
ns.MinimapButton = MinimapButton

local NAME = "ForeverNotes"
local icon, dbIcon

local function openMenu(owner)
  MenuUtil.CreateContextMenu(owner, function(_, root)
    root:CreateTitle(L.ADDON_TITLE)
    root:CreateButton(L.MENU_OPEN_LIST, function() ns.List.Toggle() end)
    root:CreateButton(L.MENU_ZONE_PANEL, function() ns.ZonePanel.Toggle() end)
    root:CreateButton(L.MENU_SETTINGS, function() ns.Options.Open() end)
    root:CreateDivider()
    root:CreateButton(L.MENU_HIDE_BUTTON, function()
      ns.db.settings.minimapButton = false
      ns.Fire("SETTING_CHANGED", "minimapButton", false)
      ns.Print(L.BUTTON_HIDDEN:format(ns.Slash.primary))
    end)
  end)
end

local function tooltip(tt)
  tt:AddLine(L.ADDON_TITLE)
  local zone = ns.ZoneWatch and ns.ZoneWatch.CurrentZone()
  local open = Notes.Count()
  if zone then
    tt:AddDoubleLine(Util.EscapeText(Location.GetMapName(zone) or "?"), tostring(Notes.OpenCountInZone(zone)), 1, 1, 1, 1, 0.82, 0)
  end
  tt:AddDoubleLine(L.TT_ALL_OPEN, tostring(open), 1, 1, 1, 1, 0.82, 0)
  tt:AddLine(" ")
  tt:AddLine(L.TT_MINIMAP_BUTTON, 0.7, 0.7, 0.7, true)
end

function MinimapButton.Apply()
  if not dbIcon then return end
  ns.db.minimap.hide = not ns.db.settings.minimapButton
  if ns.db.settings.minimapButton then dbIcon:Show(NAME) else dbIcon:Hide(NAME) end
end

ns.On("LOGIN", function()
  local LDB = LibStub and LibStub("LibDataBroker-1.1", true)
  dbIcon = LibStub and LibStub("LibDBIcon-1.0", true)
  if not (LDB and dbIcon) then return end
  icon = LDB:NewDataObject(NAME, {
    type = "launcher",
    text = L.ADDON_TITLE,
    icon = "Interface\\Icons\\INV_Misc_Note_01",
    OnClick = function(self, button)
      if button == "RightButton" then openMenu(self) else ns.List.Toggle() end
    end,
    OnTooltipShow = tooltip,
  })
  ns.db.minimap.hide = not ns.db.settings.minimapButton
  dbIcon:Register(NAME, icon, ns.db.minimap)
  if dbIcon.AddButtonToCompartment and not (dbIcon.IsButtonInCompartment and dbIcon:IsButtonInCompartment(NAME)) then
    pcall(dbIcon.AddButtonToCompartment, dbIcon, NAME)
  end
end)

ns.On("SETTING_CHANGED", function(key) if key == "minimapButton" then MinimapButton.Apply() end end)

