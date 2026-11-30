-- Forever Notes - the zone to-do panel (compact, quest-tracker style: just this zone's notes with
-- checkboxes) and the small floating zone button (icon + count) that opens it.
-- The button shows only while the current zone has open notes. Both can be dragged.
local _, ns = ...

local L, Util, Types, W, Theme = ns.L, ns.Util, ns.Types, ns.Widgets, ns.Theme
local Notes, Location = ns.Notes, ns.Location

local ZonePanel = {}
ns.ZonePanel = ZonePanel

local WIDTH, MAX_ROWS = 270, 12
local panel, button
local rows = {}

local function zone() return ns.ZoneWatch and ns.ZoneWatch.CurrentZone() end

local function savePos(frame, key)
  local p, _, rp, x, y = frame:GetPoint()
  ns.db.ui[key] = { p, rp, x, y }
end

local function placeAt(frame, key, default)
  local pos = ns.db.ui[key]
  frame:ClearAllPoints()
  if type(pos) == "table" and pos[1] then frame:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
  else default(frame) end
end

local function makeDraggable(frame, key)
  frame:SetMovable(true)
  frame:SetClampedToScreen(true)
  frame:RegisterForDrag("LeftButton")
  if frame.SetDontSavePosition then frame:SetDontSavePosition(true) end
  frame:SetScript("OnDragStart", frame.StartMoving)
  frame:SetScript("OnDragStop", function(self) self:StopMovingOrSizing(); savePos(self, key) end)
end

-- Panel rows -------------------------------------------------------------------------------
local function getRow(i)
  local row = rows[i]
  if row then return row end
  row = CreateFrame("Button", nil, panel)
  row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
  row.check = W.CheckBox(row, 14, function(self)
    local completing = ns.List.ToggleComplete(row.note.id)
    self:SetChecked(completing)
    local from = completing and 1 or 0.45
    local to = completing and 0.45 or 0.95
    Theme.Tween(0.3, function(p) local c = from + (to - from) * p; row.text:SetTextColor(c, c, c) end)
    row.icon:SetDesaturated(completing)
  end)
  row.check:SetPoint("TOPLEFT", 4, -1)
  row.icon = Theme.RoundIcon(row, 14)
  row.icon:SetPoint("TOPLEFT", row.check, "TOPRIGHT", 5, 0)
  row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  row.text:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 5, 0)
  row.text:SetPoint("RIGHT", row, "RIGHT", -4, 0)
  row.text:SetJustifyH("LEFT")
  row.text:SetMaxLines(2)
  row:SetScript("OnClick", function(self) ns.Editor.Open(self.note.id) end)
  row:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    ns.List.FillNoteTooltip(GameTooltip, self.note)
    GameTooltip:Show()
  end)
  row:SetScript("OnLeave", function() GameTooltip:Hide() end)
  rows[i] = row
  return row
end

local function build()
  panel = CreateFrame("Frame", "ForeverNotesZonePanel", UIParent)
  panel:SetWidth(WIDTH)
  panel:SetFrameStrata("HIGH") -- above the quest tracker, which sits in the same screen area
  panel:SetToplevel(true)
  panel:EnableMouse(true)
  makeDraggable(panel, "panelPos")
  placeAt(panel, "panelPos", function(f) f:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -90, -310) end)

  local bg = panel:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  Theme.Gradient(bg, { 0, 0, 0, 0.72 }, { 0, 0, 0, 0.35 })
  local head = panel:CreateTexture(nil, "BORDER")
  head:SetPoint("TOPLEFT"); head:SetPoint("TOPRIGHT"); head:SetHeight(40)
  Theme.Gradient(head, { 1, 0.82, 0, 0.16 }, { 1, 0.82, 0, 0 })
  panel.flash = panel:CreateTexture(nil, "OVERLAY")
  panel.flash:SetAllPoints()
  panel.flash:SetColorTexture(1, 0.82, 0, 1)
  panel.flash:SetAlpha(0)
  local bar = panel:CreateTexture(nil, "ARTWORK")
  bar:SetPoint("TOPLEFT"); bar:SetPoint("TOPRIGHT"); bar:SetHeight(2)
  Theme.Gradient(bar, { 1, 0.82, 0, 0.95 }, { 1, 0.82, 0, 0.1 })
  panel:SetScript("OnShow", function(self)
    Theme.AppearAnim(self, { slideX = 24, duration = 0.22 })
    ZonePanel.Refresh(true)
  end)

  panel.title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  panel.title:SetPoint("TOPLEFT", 10, -9)
  panel.title:SetPoint("RIGHT", -60, 0)
  panel.title:SetJustifyH("LEFT")
  panel.title:SetWordWrap(false)
  panel.count = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  panel.count:SetPoint("TOPLEFT", panel.title, "BOTTOMLEFT", 0, -2)

  local close = CreateFrame("Button", nil, panel, "UIPanelCloseButton")
  close:SetSize(22, 22)
  close:SetPoint("TOPRIGHT", -2, -2)
  close:SetScript("OnClick", function() ZonePanel.SetOpen(false) end)
  local add = W.IconButton(panel, "Interface\\PaperDollInfoFrame\\Character-Plus", 16, L.PANEL_ADD, function()
    ns.Editor.Open(nil, { mapID = zone() })
  end)
  add:SetPoint("RIGHT", close, "LEFT", -4, 0)

  panel.empty = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  panel.empty:SetPoint("TOPLEFT", panel.count, "BOTTOMLEFT", 0, -8)
  panel.empty:SetPoint("RIGHT", -10, 0)
  panel.empty:SetJustifyH("LEFT")
  panel.empty:SetText(L.PANEL_EMPTY)

  panel.more = CreateFrame("Button", nil, panel)
  panel.more:SetSize(WIDTH - 20, 16)
  panel.more.text = panel.more:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  panel.more.text:SetPoint("LEFT")
  panel.more:SetScript("OnClick", function() ns.List.Show() end)
  panel:Hide()
end

-- stagger = fade the rows in one after another (when the panel opens)
function ZonePanel.Refresh(stagger)
  if not panel or not panel:IsShown() then return end
  local z = zone()
  local open, done = Notes.ForZone(z)
  panel.title:SetText(z and Util.EscapeText(Location.GetMapName(z) or "?") or L.NO_ZONE_HERE)
  panel.count:SetText(#open == 1 and L.ZONE_TODO:format(1) or L.ZONE_TODO_PLURAL:format(#open))
  local all = {}
  for _, n in ipairs(open) do all[#all + 1] = n end
  for _, n in ipairs(done) do all[#all + 1] = n end
  local y = -44
  for i, n in ipairs(all) do
    if i > MAX_ROWS then break end
    local row = getRow(i)
    row.note = n
    local completing = ns.List.IsCompleting(n.id) or n.done
    row.check:SetChecked(completing)
    row.icon:SetTexture(Types.IconFor(n))
    row.icon:SetDesaturated(completing)
    row.text:SetText(Util.EscapeText(Util.Trim(n.text)))
    if completing then row.text:SetTextColor(0.45, 0.45, 0.45) else row.text:SetTextColor(0.95, 0.95, 0.95) end
    if stagger and Theme.Motion() then
      row:SetAlpha(0)
      C_Timer.After(0.05 * i, function() Theme.Tween(0.2, function(p) row:SetAlpha(p) end) end)
    else
      row:SetAlpha(1)
    end
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", 6, y)
    row:SetWidth(WIDTH - 12)
    local h = math.max(18, row.text:GetStringHeight() + 4)
    row:SetHeight(h)
    row:Show()
    y = y - h - 2
  end
  for i = math.min(#all, MAX_ROWS) + 1, #rows do rows[i]:Hide() end
  panel.more:SetShown(#all > MAX_ROWS)
  if #all > MAX_ROWS then
    panel.more:SetPoint("TOPLEFT", 12, y - 2)
    panel.more.text:SetText(L.MORE_NOTES:format(#all - MAX_ROWS))
    y = y - 20
  end
  panel.empty:SetShown(#all == 0)
  if #all == 0 then y = y - 24 end
  panel:SetHeight(-y + 8)
end

-- open = the user wants the panel; it still only shows while the zone has notes.
function ZonePanel.SetOpen(open)
  ns.db.ui.panelOpen = open and true or false
  ZonePanel.Update()
end

function ZonePanel.Toggle()
  if panel and panel:IsShown() then
    ns.db.ui.panelOpen = false
    Theme.Disappear(panel)
  else
    ZonePanel.SetOpen(true)
  end
end
-- From a toast or the menu: open the zone panel and make it noticeable. If this zone has
-- nothing to show, open the full notes list instead, so a click always opens something.
function ZonePanel.Show()
  ZonePanel.SetOpen(true)
  if panel and panel:IsShown() then
    panel:Raise()
    Theme.Flash(panel.flash, 0.25, 0.8)
  else
    ns.List.Show()
  end
end
function ZonePanel.IsShown() return panel ~= nil and panel:IsShown() end

-- Zone button ------------------------------------------------------------------------------
local function buildButton()
  button = CreateFrame("Button", "ForeverNotesZoneButton", UIParent)
  button:SetSize(34, 34)
  button:SetFrameStrata("MEDIUM")
  makeDraggable(button, "zoneButtonPos")
  placeAt(button, "zoneButtonPos", function(f)
    if Minimap then f:SetPoint("TOPRIGHT", Minimap, "BOTTOMLEFT", -4, -6)
    else f:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -200, -220) end
  end)
  local glow = button:CreateTexture(nil, "BACKGROUND", nil, -1)
  glow:SetPoint("TOPLEFT", -8, 8); glow:SetPoint("BOTTOMRIGHT", 8, -8)
  glow:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask")
  glow:SetVertexColor(1, 0.82, 0, 1)
  glow:SetBlendMode("ADD")
  glow:SetAlpha(0)
  button.glow = glow
  local ring = button:CreateTexture(nil, "BACKGROUND")
  ring:SetAllPoints()
  ring:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask")
  ring:SetVertexColor(1, 0.82, 0, 0.9)
  local inner = button:CreateTexture(nil, "BACKGROUND", nil, 1)
  inner:SetPoint("TOPLEFT", 2, -2); inner:SetPoint("BOTTOMRIGHT", -2, 2)
  inner:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask")
  inner:SetVertexColor(0, 0, 0, 1)
  button.icon = button:CreateTexture(nil, "ARTWORK")
  button.icon:SetPoint("TOPLEFT", 4, -4)
  button.icon:SetPoint("BOTTOMRIGHT", -4, 4)
  button.icon:SetTexture(Types.Get("general").icon)
  local mask = button:CreateMaskTexture()
  mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
  mask:SetAllPoints(button.icon)
  button.icon:AddMaskTexture(mask)
  button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight", "ADD")
  local badgeFrame = CreateFrame("Frame", nil, button)
  badgeFrame:SetSize(18, 18)
  badgeFrame:SetPoint("TOPRIGHT", 5, 5)
  button.badge = badgeFrame
  local badge = badgeFrame:CreateTexture(nil, "OVERLAY")
  badge:SetSize(18, 18)
  badge:SetPoint("TOPRIGHT", 5, 5)
  badge:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask")
  badge:SetVertexColor(0.85, 0.15, 0.1, 1)
  button.count = badgeFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  button.count:SetPoint("CENTER", badge, "CENTER", 0, 0)
  button:SetScript("OnClick", function() ZonePanel.Toggle() end)
  button:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    local z = zone()
    GameTooltip:AddLine(z and Util.EscapeText(Location.GetMapName(z) or "?") or L.ADDON_TITLE)
    local n = Notes.OpenCountInZone(z)
    GameTooltip:AddLine(n == 1 and L.ZONE_TODO:format(1) or L.ZONE_TODO_PLURAL:format(n), 1, 1, 1)
    GameTooltip:AddLine(L.TT_ZONE_BUTTON, 0.7, 0.7, 0.7, true)
    GameTooltip:Show()
  end)
  button:SetScript("OnLeave", function() GameTooltip:Hide() end)
  button:Hide()
end

-- Show/hide the button and the panel for the current zone and refresh them.
function ZonePanel.Update()
  local z = zone()
  local open, done = Notes.ForZone(z)
  local any = z ~= nil and (#open + #done) > 0
  if not button then buildButton() end
  local wantButton = z ~= nil and #open > 0
  if wantButton and not button:IsShown() then
    button:Show()
    Theme.AppearAnim(button, { scale = 0.4, duration = 0.25 })
  elseif not wantButton and button:IsShown() then
    Theme.Disappear(button)
  end
  local text = #open > 9 and "9+" or tostring(#open)
  if button.count:GetText() ~= text then
    button.count:SetText(text)
    if wantButton then Theme.Pop(button.badge, 1.35) end
  end
  local wantPanel = ns.db.ui.panelOpen and any
  if wantPanel and not panel then build() end
  if panel then
    panel:SetShown(wantPanel)
    ZonePanel.Refresh()
  end
end

-- Refresh on any note change (on the next frame, once).
local pending = false
local function request()
  if pending then return end
  pending = true
  C_Timer.After(0, function() pending = false; ZonePanel.Update() end)
end
for _, cb in ipairs({ "NOTE_ADDED", "NOTE_CHANGED", "NOTE_REMOVED", "NOTES_RESET", "CURRENT_ZONE_CHANGED" }) do
  ns.On(cb, request)
end
-- Arriving in a zone with notes: the button glows a few times.
ns.On("ZONE_ANNOUNCED", function()
  C_Timer.After(0.3, function() if button and button:IsShown() then Theme.Pulse(button.glow, 3, 0.7) end end)
end)
