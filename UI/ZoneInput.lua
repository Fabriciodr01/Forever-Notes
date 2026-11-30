-- Forever Notes - zone input: type a zone name (suggestions appear under the box, accents and
-- case ignored) or click the ▾ button for the full continent > zone menu.
-- Keys while suggestions show: Up/Down to move, Enter or Tab to pick, Esc to close them.
local _, ns = ...

local L, Util, W, Location = ns.L, ns.Util, ns.Widgets, ns.Location

local ZoneInput = {}
ns.ZoneInput = ZoneInput

local MAX_SUGGESTIONS, ROW_H = 8, 20

-- opts: onChange(mapID) when the chosen zone changes; onEnter() when Enter is pressed with no
-- suggestion open (e.g. save the form).
function ZoneInput.Create(parent, width, opts)
  opts = opts or {}
  local obj = { mapID = nil }
  local updating = false

  local edit = W.EditBox(parent, width, nil, L.ZONE_PLACEHOLDER)
  if edit.SetAltArrowKeyMode then edit:SetAltArrowKeyMode(false) end
  obj.edit = edit

  local button = W.SquareButton(parent, "Interface\\Buttons\\Arrow-Down-Up", 24, L.TT_ZONE_MENU)
  button:SetPoint("LEFT", edit, "RIGHT", 4, 0)
  obj.button = button

  -- suggestion list
  local box = CreateFrame("Frame", nil, edit)
  ns.Theme.Fill(box, { 0.06, 0.06, 0.08, 0.98 })
  ns.Theme.Border(box, { 1, 0.82, 0, 0.5 })
  box:SetFrameStrata("FULLSCREEN_DIALOG")
  box:SetPoint("TOPLEFT", edit, "BOTTOMLEFT", 0, -2)
  box:SetWidth(width + 30)
  box:Hide()
  local rows, matches, sel = {}, {}, 1

  local function setChosen(mapID)
    obj.mapID = mapID
    if opts.onChange then opts.onChange(mapID) end
  end

  local function paint()
    for i, row in ipairs(rows) do
      local z = matches[i]
      row:SetShown(z ~= nil)
      if z then
        row.text:SetText(Util.EscapeText(z.label))
        row.sel:SetShown(i == sel)
      end
    end
    box:SetHeight(#matches * ROW_H + 8)
    local show = #matches > 0 and edit:HasFocus()
    if show and not box:IsShown() then box:Show(); ns.Theme.AppearAnim(box, { slideY = 6, duration = 0.12 }) end
    if not show then box:Hide() end
  end

  local function choose(i)
    local z = matches[i]
    if not z then return end
    updating = true
    edit:SetText(z.name)
    edit:SetCursorPosition(#z.name)
    updating = false
    matches = {}
    paint()
    setChosen(z.mapID)
  end

  for i = 1, MAX_SUGGESTIONS do
    local row = CreateFrame("Button", nil, box)
    row:SetHeight(ROW_H)
    row:SetPoint("TOPLEFT", 4, -4 - (i - 1) * ROW_H)
    row:SetPoint("RIGHT", -4, 0)
    row.sel = row:CreateTexture(nil, "BACKGROUND")
    row.sel:SetAllPoints()
    row.sel:SetColorTexture(1, 0.82, 0, 0.2)
    row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    row.text:SetPoint("LEFT", 6, 0)
    row.text:SetPoint("RIGHT", -6, 0)
    row.text:SetJustifyH("LEFT")
    row.text:SetWordWrap(false)
    row:SetScript("OnClick", function() choose(i) end)
    rows[i] = row
  end

  edit:SetScript("OnTextChanged", function(self, userInput)
    if updating or not userInput then return end
    local text = self:GetText()
    local flat = Location.GetZoneListFlat()
    matches = Location.MatchZones(flat, text, MAX_SUGGESTIONS)
    sel = 1
    paint()
    setChosen(Location.FindZoneByName(flat, text)) -- an exact name counts as chosen
  end)
  edit:SetScript("OnArrowPressed", function(_, key)
    if #matches == 0 then return end
    if key == "DOWN" then sel = sel % #matches + 1 elseif key == "UP" then sel = (sel - 2) % #matches + 1 end
    paint()
  end)
  edit:SetScript("OnEnterPressed", function(self)
    if box:IsShown() then choose(sel)
    elseif opts.onEnter then opts.onEnter() else self:ClearFocus() end
  end)
  edit:SetScript("OnTabPressed", function() if box:IsShown() then choose(sel) end end)
  edit:SetScript("OnEscapePressed", function(self)
    if box:IsShown() then matches = {}; paint() else self:ClearFocus() end
  end)
  edit:HookScript("OnEditFocusLost", function()
    -- wait a moment so a click on a suggestion still lands before the list hides
    C_Timer.After(0.2, function() if not edit:HasFocus() then box:Hide() end end)
  end)

  -- ▾ button: full menu, plus "Current zone" and "No zone"
  button:SetScript("OnClick", function(self)
    MenuUtil.CreateContextMenu(self, function(_, root)
      local function isSel(id) return obj.mapID == id end
      local function pick(id) obj:SetMapID(id); setChosen(id) end
      local here = ns.List.CurrentZone()
      if here then root:CreateRadio(L.CURRENT_ZONE_ITEM:format(Location.GetMapName(here) or "?"), isSel, pick, here) end
      root:CreateButton(L.NO_ZONE, function() obj:SetMapID(nil); setChosen(nil) end)
      root:CreateDivider()
      for _, cont in ipairs(Location.GetZoneList()) do
        local sub = root:CreateButton(cont.name)
        for _, z in ipairs(cont.zones) do sub:CreateRadio(z.name, isSel, pick, z.mapID) end
      end
    end)
  end)

  function obj:SetMapID(mapID)
    self.mapID = mapID
    updating = true
    edit:SetText(mapID and (Location.GetMapName(mapID) or ("Map " .. mapID)) or "")
    updating = false
    matches = {}
    paint()
  end

  -- The zone for saving: mapID, or nil for "no zone"; nil, "unknown" if the text matches nothing.
  function obj:Resolve()
    local text = Util.Trim(edit:GetText())
    if text == "" then return nil end
    if self.mapID then return self.mapID end
    local id = Location.FindZoneByName(Location.GetZoneListFlat(), text)
    if id then return id end
    return nil, "unknown"
  end

  return obj
end
