-- Forever Notes - pin frames shared by the world map and the minimap: a round note icon with a
-- silver ring (gold + glow when it's the selected note), and a count badge when several notes
-- share a spot. Hover: the notes; click: edit
-- (or pick which note when there are several).
local _, ns = ...

local L, Util, Types, Theme = ns.L, ns.Util, ns.Types, ns.Theme

local Pins = {}
ns.Pins = Pins

local function onEnter(self)
  local c = self.cluster
  if not c then return end
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  if #c.notes == 1 then
    ns.List.FillNoteTooltip(GameTooltip, c.notes[1])
  else
    GameTooltip:AddLine(L.PIN_MANY:format(#c.notes))
    for _, n in ipairs(c.notes) do
      GameTooltip:AddLine(("|T%s:14|t %s"):format(Types.IconFor(n), Util.EscapeText(Util.Trim(n.text):match("^[^\n]*"))), 1, 1, 1, true)
    end
    GameTooltip:AddLine(L.PIN_CLICK_CHOOSE, 0.7, 0.7, 0.7)
  end
  GameTooltip:Show()
end

local function onClick(self)
  local c = self.cluster
  if not c then return end
  if #c.notes == 1 then ns.Editor.Open(c.notes[1].id); return end
  MenuUtil.CreateContextMenu(self, function(_, root)
    root:CreateTitle(L.PIN_MANY:format(#c.notes))
    for _, n in ipairs(c.notes) do
      local text = Util.Trim(n.text):match("^[^\n]*")
      if Util.Utf8Len(text) > 40 then text = Util.Utf8Truncate(text, 38) .. "..." end
      root:CreateButton(("|T%s:14|t %s"):format(Types.IconFor(n), Util.EscapeText(text)), function() ns.Editor.Open(n.id) end)
    end
  end)
end

function Pins.Create(name)
  local b = CreateFrame("Button", name, UIParent)
  b:Hide()
  b.glow = b:CreateTexture(nil, "BACKGROUND", nil, -2)
  b.glow:SetPoint("TOPLEFT", -9, 9); b.glow:SetPoint("BOTTOMRIGHT", 9, -9)
  b.glow:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask")
  b.glow:SetVertexColor(1, 0.82, 0, 1)
  b.glow:SetBlendMode("ADD")
  b.glow:SetAlpha(0)
  b.selRing = b:CreateTexture(nil, "BACKGROUND", nil, -1) -- thick gold border when selected
  b.selRing:SetPoint("TOPLEFT", -3, 3); b.selRing:SetPoint("BOTTOMRIGHT", 3, -3)
  b.selRing:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask")
  b.selRing:SetVertexColor(1, 0.82, 0, 1)
  b.selRing:Hide()
  local ring = b:CreateTexture(nil, "BACKGROUND")
  ring:SetAllPoints()
  ring:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask")
  b.ring = ring
  local inner = b:CreateTexture(nil, "BACKGROUND", nil, 1)
  inner:SetPoint("TOPLEFT", 1.5, -1.5); inner:SetPoint("BOTTOMRIGHT", -1.5, 1.5)
  inner:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask")
  inner:SetVertexColor(0, 0, 0, 1)
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetPoint("TOPLEFT", 2.5, -2.5); b.icon:SetPoint("BOTTOMRIGHT", -2.5, 2.5)
  local mask = b:CreateMaskTexture()
  mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
  mask:SetAllPoints(b.icon)
  b.icon:AddMaskTexture(mask)
  b.badge = b:CreateTexture(nil, "OVERLAY")
  b.badge:SetSize(12, 12)
  b.badge:SetPoint("BOTTOMRIGHT", 4, -4)
  b.badge:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask")
  b.badge:SetVertexColor(0.85, 0.15, 0.1, 1)
  b.count = b:CreateFontString(nil, "OVERLAY", "SystemFont_Tiny")
  b.count:SetPoint("CENTER", b.badge, "CENTER", 0, 0)
  b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight", "ADD")
  b:SetScript("OnEnter", onEnter)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  b:SetScript("OnClick", onClick)
  return b
end

-- selected: this pin holds the note picked in the list (double-click) -> gold border + glow.
function Pins.Fill(pin, cluster, size, selected)
  pin.cluster = cluster
  if selected then
    pin:SetSize(size * 1.3, size * 1.3)
    pin.ring:SetVertexColor(1, 0.82, 0, 1)
    pin.selRing:Show()
    if not pin.wasSelected then Theme.Pulse(pin.glow, 4, 0.8) end
  else
    pin:SetSize(size, size)
    pin.ring:SetVertexColor(0.78, 0.78, 0.8, 1) -- silver
    pin.selRing:Hide()
    pin.glow:SetAlpha(0)
  end
  pin.wasSelected = selected or nil
  pin.icon:SetTexture(Types.IconFor(cluster.notes[1]))
  local many = #cluster.notes > 1
  pin.badge:SetShown(many)
  pin.count:SetShown(many)
  pin.count:SetText(#cluster.notes > 9 and "9+" or tostring(#cluster.notes))
end

-- A simple frame pool per consumer (world map / minimap pins can't share frames).
function Pins.Pool(prefix)
  local pool, used = {}, 0
  local obj = {}
  function obj.Reset() used = 0; for _, p in ipairs(pool) do p.cluster = nil end end
  function obj.Get()
    used = used + 1
    local p = pool[used]
    if not p then p = Pins.Create(prefix and (prefix .. used) or nil); pool[used] = p end
    return p
  end
  function obj.Count() return used end
  return obj
end

