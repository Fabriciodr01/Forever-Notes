-- Forever Notes - the note editor (one dialog used everywhere): text, type, pin icon, tags, NPC,
-- zone (optional: type it or pick it) and an optional exact spot (X/Y in 0-100).
local _, ns = ...

local L, Util, Types, W, Theme = ns.L, ns.Util, ns.Types, ns.Widgets, ns.Theme
local Notes, Location = ns.Notes, ns.Location
local UI_ICONS = Types.UI_ICONS

local Editor = {}
ns.Editor = Editor

local f              -- the dialog, built on first open
local state = {}     -- id, type, icon, npcID, npcName, dirty
local updating = false -- true while we fill fields ourselves (don't mark dirty / re-parse)

StaticPopupDialogs.FOREVERNOTES_DISCARD = {
  text = L.DISCARD_CHANGES, button1 = YES, button2 = NO,
  OnAccept = function(_, data) if data then data() end end,
  timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

local function markDirty() if not updating then state.dirty = true end end
local function setHint(msg) f.hint:SetText(msg or "") end
local function fmtCoord(v) return ("%.1f"):format(v) end

-- Live check of the optional spot. Returns ok, x, y (0-100; nil, nil when both fields are empty).
local function checkSpot()
  local xs, ys = Util.Trim(f.x:GetText()), Util.Trim(f.y:GetText())
  if xs == "" and ys == "" then setHint(nil); return true end
  local x, y = Location.ParseNumber(xs), Location.ParseNumber(ys)
  if (xs ~= "" and not (x and x <= 100)) or (ys ~= "" and not (y and y <= 100)) then
    setHint(L.BAD_COORDS); return false
  end
  setHint(nil)
  if not (x and y) then return false end -- one of the two is still empty
  return true, x, y
end

local function refreshIcon()
  local icon = state.icon or Types.Get(state.type).icon
  f.pin:SetNormalTexture(icon)
  f.SetWindowIcon(icon) -- the portrait follows the note's icon
end

function Editor.UseMyPosition()
  local zone, x, y = Location.GetPlayerPosition()
  if not zone then setHint(L.NO_POSITION); return end
  f.zone:SetMapID(zone)
  updating = true
  f.x:SetText(fmtCoord(x * 100))
  f.y:SetText(fmtCoord(y * 100))
  updating = false
  checkSpot()
  markDirty()
end

function Editor.UseCurrentZone()
  local zone = ns.List.CurrentZone()
  if not zone then setHint(L.NO_POSITION); return end
  f.zone:SetMapID(zone)
  markDirty()
end

-- Pasting "45.3 67.8", "45.3, 67.8" or "45,3 67,8" into X fills both fields.
local function onXChanged(self, userInput)
  if updating or not userInput then return end
  markDirty()
  local text = self:GetText()
  if text:find("%d[%s,]+%d") then
    local x, y, rest = Location.ParseCoordPair(text)
    if x and rest == "" and (text:find("%s") or (text:find("%.") and text:find(","))) then
      updating = true
      self:SetText(fmtCoord(x))
      f.y:SetText(fmtCoord(y))
      updating = false
    end
  end
  checkSpot()
end

function Editor.Save()
  local fields = {
    text = f.text:GetText(), type = state.type, tags = f.tags:GetText(), icon = state.icon,
    npc = f.npc:GetText(),
  }
  -- keep the NPC id only while the name is unchanged (a renamed link no longer matches the id)
  if state.npcID and Util.Trim(fields.npc) == state.npcName then fields.npcID = state.npcID end
  if Util.Trim(fields.text) == "" then setHint(L.TEXT_REQUIRED); return end
  local mapID, zoneErr = f.zone:Resolve()
  if zoneErr then setHint(L.UNKNOWN_ZONE); return end
  local ok, x, y = checkSpot()
  if not ok then setHint(L.BAD_COORDS); return end
  if x and not mapID then setHint(L.SPOT_NEEDS_ZONE); return end
  fields.mapID = mapID
  if x then fields.x, fields.y = x / 100, y / 100 end
  local note, err
  if state.id then note, err = Notes.Update(state.id, fields) else note, err = Notes.Create(fields) end
  if not note then setHint(err == "empty" and L.TEXT_REQUIRED or L.BAD_COORDS); return end
  state.dirty = false
  W.Close(f)
end

-- Menus ------------------------------------------------------------------------------------
local function typeMenu(root)
  for _, t in ipairs(Types.LIST) do
    root:CreateRadio(("|T%s:16|t %s"):format(t.icon, t.label),
      function(key) return state.type == key end,
      function(key) state.type = key; f.type.Refresh(); refreshIcon(); markDirty() end,
      t.key)
  end
end

local function tagsMenu(root)
  local tags = Notes.AllTags()
  if #tags == 0 then root:CreateTitle(L.NO_TAGS_YET); return end
  for _, t in ipairs(tags) do
    root:CreateButton(t, function()
      local cur = Util.NormalizeTags(f.tags:GetText())
      cur[#cur + 1] = t
      f.tags:SetText(table.concat(Util.NormalizeTags(cur), ", "))
      markDirty()
    end)
  end
end

-- Pin icon grid ----------------------------------------------------------------------------
local function buildIconGrid()
  local g = CreateFrame("Frame", nil, f, "BackdropTemplate")
  g:SetBackdrop(W.FIELD_BACKDROP)
  g:SetBackdropColor(0, 0, 0, 0.95)
  g:SetFrameLevel(f:GetFrameLevel() + 20)
  local cols, size, pad = 4, 30, 6
  local rows = math.ceil(#Types.PIN_ICONS / cols)
  g:SetSize(cols * (size + pad) + pad + 4, rows * (size + pad) + pad + 34)
  g:SetPoint("TOPLEFT", f.pin, "BOTTOMLEFT", 0, -4)
  for i, path in ipairs(Types.PIN_ICONS) do
    local b = W.IconButton(g, path, size, nil, function()
      state.icon = path; refreshIcon(); markDirty(); g:Hide()
    end)
    local c, r = (i - 1) % cols, math.floor((i - 1) / cols)
    b:SetPoint("TOPLEFT", pad + 2 + c * (size + pad), -(pad + 2 + r * (size + pad)))
  end
  local def = W.Button(g, L.ICON_DEFAULT, cols * (size + pad) - pad, function()
    state.icon = nil; refreshIcon(); markDirty(); g:Hide()
  end)
  def:SetPoint("BOTTOMLEFT", pad + 2, 8)
  g:Hide()
  return g
end

-- Dialog -----------------------------------------------------------------------------------
local function label(text, anchor, x, y)
  local s = W.Caption(f, text)
  if anchor then s:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", x or 0, y)
  else s:SetPoint("TOPLEFT", f, "TOPLEFT", 16, y) end
  return s
end

local function changed(_, userInput) if userInput then markDirty() end end

local function build()
  f = W.Window("ForeverNotesEditorFrame", L.NEW_NOTE, 440, 470, { strata = "DIALOG", posKey = "editorPos" })
  if f.chrome == "blizzard" then f:SetHeight(500) end
  if f.Inset then f.Inset:SetPoint("BOTTOMRIGHT", -6, 42) end

  -- Text (multi-line, max 500 letters) with a live counter
  local textLabel = label(L.FIELD_TEXT, nil, 0, f.contentTop - 6)
  local box = CreateFrame("Frame", nil, f)
  Theme.Fill(box, Theme.C.input)
  local boxBorder = Theme.Border(box, Theme.C.inputLine)
  box:SetPoint("TOPLEFT", textLabel, "BOTTOMLEFT", 0, -4)
  box:SetSize(408, 96)
  local sf = CreateFrame("ScrollFrame", nil, box, "UIPanelScrollFrameTemplate")
  sf:SetPoint("TOPLEFT", 6, -6)
  sf:SetPoint("BOTTOMRIGHT", -26, 6)
  f.text = CreateFrame("EditBox", nil, sf)
  f.text:SetMultiLine(true)
  f.text:SetAutoFocus(false)
  f.text:SetFontObject(ChatFontNormal)
  f.text:SetWidth(370)
  f.text:SetHeight(84)
  f.text:SetMaxLetters(ns.Schema.TEXT_MAX)
  f.text:SetScript("OnEscapePressed", f.text.ClearFocus)
  f.text:SetScript("OnEditFocusGained", function() boxBorder(Theme.C.focus) end)
  f.text:SetScript("OnEditFocusLost", function() boxBorder(Theme.C.inputLine) end)
  f.text:SetScript("OnTextChanged", function(self, userInput)
    f.counter:SetText(("%d/%d"):format(Util.Utf8Len(self:GetText()), ns.Schema.TEXT_MAX))
    if userInput then markDirty(); setHint(nil) end
  end)
  -- keep the cursor visible while typing past the bottom (Blizzard helpers, if present)
  if ScrollingEdit_OnCursorChanged then f.text:SetScript("OnCursorChanged", ScrollingEdit_OnCursorChanged) end
  if ScrollingEdit_OnUpdate then f.text:SetScript("OnUpdate", ScrollingEdit_OnUpdate) end
  sf:SetScrollChild(f.text)
  box:EnableMouse(true)
  box:SetScript("OnMouseDown", function() f.text:SetFocus() end)
  f.counter = W.Label(f, "0/500", "GameFontDisableSmall")
  f.counter:SetPoint("TOPRIGHT", box, "BOTTOMRIGHT", 0, -2)

  -- Type + pin icon
  local typeLabel = label(L.FIELD_TYPE, box, 0, -16)
  f.type = W.Dropdown(f, 200, typeMenu, function()
    local t = Types.Get(state.type)
    return ("|T%s:16|t %s"):format(t.icon, t.label)
  end)
  f.type:SetPoint("TOPLEFT", typeLabel, "BOTTOMLEFT", 0, -2)
  local pinLabel = W.Caption(f, L.FIELD_ICON)
  pinLabel:SetPoint("LEFT", typeLabel, "LEFT", 230, 0)
  f.pin = W.IconButton(f, Types.Get("general").icon, 24, L.TT_PICK_ICON, function() f.grid:SetShown(not f.grid:IsShown()) end)
  f.pin:SetPoint("TOPLEFT", pinLabel, "BOTTOMLEFT", 0, -2)

  -- Zone (type or pick) + quick buttons
  local zoneLabel = label(L.FIELD_ZONE, f.type, 0, -10)
  f.zone = ns.ZoneInput.Create(f, 220, { onChange = function() markDirty(); setHint(nil) end, onEnter = Editor.Save })
  f.zone.edit:SetPoint("TOPLEFT", zoneLabel, "BOTTOMLEFT", 0, -4)
  local here = W.Button(f, L.CURRENT_ZONE_BUTTON, 120, Editor.UseCurrentZone)
  here:SetPoint("LEFT", f.zone.button, "RIGHT", 8, 0)

  -- Optional exact spot
  local spotLabel = label(L.FIELD_SPOT, f.zone.edit, 0, -10)
  local xl = W.Caption(f, "X")
  xl:SetPoint("TOPLEFT", spotLabel, "BOTTOMLEFT", 0, -10)
  f.x = W.EditBox(f, 50, Editor.Save)
  f.x:SetPoint("LEFT", xl, "RIGHT", 8, 0)
  f.x:SetScript("OnTextChanged", onXChanged)
  local yl = W.Caption(f, "Y")
  yl:SetPoint("LEFT", f.x, "RIGHT", 10, 0)
  f.y = W.EditBox(f, 50, Editor.Save)
  f.y:SetPoint("LEFT", yl, "RIGHT", 8, 0)
  f.y:SetScript("OnTextChanged", function(_, userInput) if userInput and not updating then markDirty(); checkSpot() end end)
  local useMine = W.Button(f, L.USE_MY_POSITION, 130, Editor.UseMyPosition)
  useMine:SetPoint("LEFT", f.y, "RIGHT", 14, 0)

  -- Tags (+ suggestions) and NPC
  local tagsLabel = label(L.FIELD_TAGS, xl, 0, -16)
  f.tags = W.EditBox(f, 360, Editor.Save)
  f.tags:SetPoint("TOPLEFT", tagsLabel, "BOTTOMLEFT", 0, -4)
  f.tags:SetScript("OnTextChanged", changed)
  local sugg = W.IconButton(f, UI_ICONS.tags, 18, L.TT_TAG_SUGGESTIONS, function(self)
    MenuUtil.CreateContextMenu(self, function(_, root) tagsMenu(root) end)
  end)
  sugg:SetPoint("LEFT", f.tags, "RIGHT", 6, 0)
  local npcLabel = label(L.FIELD_NPC, f.tags, 0, -10)
  f.npc = W.EditBox(f, 360, Editor.Save)
  f.npc:SetPoint("TOPLEFT", npcLabel, "BOTTOMLEFT", 0, -4)
  f.npc:SetScript("OnTextChanged", changed)

  f.hint = W.Label(f, "", "GameFontRedSmall")
  f.hint:SetPoint("BOTTOMLEFT", 16, 48)
  f.hint:SetPoint("RIGHT", -16, 0)

  -- Buttons
  local save = W.Button(f, L.SAVE, 90, Editor.Save)
  save:SetPoint("BOTTOMRIGHT", -14, 12)
  local cancel = W.Button(f, L.CANCEL, 90, function() W.Close(f) end)
  cancel:SetPoint("RIGHT", save, "LEFT", -6, 0)
  f.delete = W.Button(f, L.DELETE, 90, function()
    if state.id then ns.List.ConfirmDelete(state.id) end
  end)
  f.delete:SetPoint("BOTTOMLEFT", 14, 12)

  f.grid = buildIconGrid()
  f:SetScript("OnHide", function() state.dirty = false; f.grid:Hide() end)
end

-- Open ---------------------------------------------------------------------------------------
-- id: existing note id, or nil for a new note. prefill (new notes): text, type, npc, npcID,
-- mapID, x, y.
local function load(id, prefill)
  local n = id and Notes.Get(id) or prefill or {}
  state = {
    id = id and n.id or nil,
    type = (n.type and Types.IsValid(n.type)) and n.type or (n.npc and "npc" or "general"),
    icon = n.icon, npcID = n.npcID, npcName = n.npc and Util.Trim(n.npc) or nil,
  }
  updating = true
  f.SetWindowTitle(state.id and L.EDIT_NOTE or L.NEW_NOTE)
  f.text:SetText(n.text or "")
  f.tags:SetText(table.concat(Util.NormalizeTags(n.tags), ", "))
  f.npc:SetText(n.npc or "")
  f.x:SetText(n.x and fmtCoord(n.x * 100) or "")
  f.y:SetText(n.y and fmtCoord(n.y * 100) or "")
  updating = false
  f.zone:SetMapID(n.mapID)
  f.delete:SetShown(state.id ~= nil)
  f.type.Refresh()
  refreshIcon()
  setHint(nil)
  state.dirty = false
end

local function open(id, prefill)
  if not f then build() end
  load(id, prefill)
  f:Show()
  f:Raise()
  if not state.id then f.text:SetFocus() end
end

function Editor.Open(id, prefill)
  if f and f:IsShown() and state.dirty then
    StaticPopup_Show("FOREVERNOTES_DISCARD", nil, nil, function() open(id, prefill) end)
    return
  end
  open(id, prefill)
end

function Editor.IsShown() return f ~= nil and f:IsShown() end
function Editor.EditingId() return f and f:IsShown() and state.id or nil end

-- If the note being edited is deleted elsewhere, close the editor.
ns.On("NOTE_REMOVED", function(id) if Editor.EditingId() == id then state.dirty = false; f:Hide() end end)
