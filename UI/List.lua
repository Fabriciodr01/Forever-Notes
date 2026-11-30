-- Forever Notes - the notes list window: grouped by zone ("General" first, current zone next and
-- highlighted), collapsible headers, completion checkbox, edit/delete, tooltips, empty-state hint.
-- The History button shows completed notes grayed out in their zone, above the open ones.
-- Checking a note plays a short animation, then moves it to history (uncheck in time to undo).
local _, ns = ...

local L, Util, Types, W, Theme = ns.L, ns.Util, ns.Types, ns.Widgets, ns.Theme
local Notes, Location = ns.Notes, ns.Location
local C, UI_ICONS = Theme.C, Types.UI_ICONS

local List = {}
ns.List = List

local ROW_H = 26
local COMPLETE_DELAY = 0.9 -- seconds between checking a note and it moving to history
local frame, list, emptyText, footer, histButton, clearButton, typeFilter
local pending = {}   -- note id -> timer (completion in progress)
local flashId        -- id of a just-added note (flashes once)

-- The zone the player is in (parent zone in caves; nil if unknown).
function List.CurrentZone()
  local zone = Location.GetPlayerPosition()
  return zone or Location.GetZoneForMap(C_Map.GetBestMapForUnit("player"))
end

local function firstLine(text)
  local line = text:match("^[^\n]*")
  return line ~= text and (line .. " …") or line
end

local function shortText(text)
  local line = Util.Trim(text):match("^[^\n]*")
  if Util.Utf8Len(line) > 60 then line = Util.Utf8Truncate(line, 57) .. "..." end
  return Util.EscapeText(line)
end

StaticPopupDialogs.FOREVERNOTES_DELETE = {
  text = L.DELETE_CONFIRM, button1 = DELETE or L.DELETE, button2 = CANCEL or L.CANCEL,
  OnAccept = function(_, id) if Notes.Delete(id) then ns.Print(L.DELETED) end end,
  timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}
StaticPopupDialogs.FOREVERNOTES_CLEAR_HISTORY = {
  text = L.CLEAR_HISTORY_CONFIRM, button1 = YES, button2 = NO,
  OnAccept = function() Notes.ClearHistory() end,
  timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

-- Deleting is permanent (no undo), so always ask first.
function List.ConfirmDelete(id)
  local n = Notes.Get(id)
  if n then StaticPopup_Show("FOREVERNOTES_DELETE", shortText(n.text), nil, id) end
end

-- Completion with a grace period: the row animates, then the note moves to history.
-- Calling again (unchecking) before the delay cancels it.
function List.ToggleComplete(id)
  if pending[id] then
    pending[id]:Cancel()
    pending[id] = nil
    List.RequestRefresh()
    return false
  end
  pending[id] = C_Timer.NewTimer(COMPLETE_DELAY, function()
    pending[id] = nil
    Notes.Complete(id)
  end)
  return true
end
function List.IsCompleting(id) return pending[id] ~= nil end

function List.BuildItems()
  local items, ui = {}, ns.db.ui
  for _, g in ipairs(Notes.Groups(List.CurrentZone(), ui.showHistory, ui.typeFilter or nil)) do
    local key = tostring(g.key)
    local isCollapsed = ui.collapsed[key] == true
    items[#items + 1] = { kind = "header", group = g, key = key, collapsed = isCollapsed }
    if not isCollapsed then
      for _, h in ipairs(g.history) do items[#items + 1] = { kind = "history", entry = h.entry, index = h.index } end
      for i, n in ipairs(g.notes) do items[#items + 1] = { kind = "note", note = n, stripe = i % 2 == 0 } end
    end
  end
  return items
end

-- Tooltip ----------------------------------------------------------------------------------
function List.FillNoteTooltip(tt, n)
  local E = Util.EscapeText
  tt:AddLine(E(n.text), 1, 1, 1, true)
  local t = Types.Get(n.type)
  tt:AddDoubleLine(L.TT_TYPE, ("|T%s:14|t %s"):format(t.icon, t.label), 0.7, 0.7, 0.7, 1, 1, 1)
  if n.npc then tt:AddDoubleLine(L.TT_NPC, E(n.npc), 0.7, 0.7, 0.7, 1, 1, 1) end
  if n.mapID then
    tt:AddDoubleLine(L.TT_ZONE, E(Location.GetMapName(n.mapID) or ("Map " .. n.mapID)), 0.7, 0.7, 0.7, 1, 1, 1)
    if n.x then
      tt:AddDoubleLine(L.TT_COORDS, Notes.FormatCoords(n.x, n.y), 0.7, 0.7, 0.7, 1, 1, 1)
      if n.mapID == List.CurrentZone() then
        local d = Location.DistanceToPlayer(n.mapID, n.x, n.y)
        if d then tt:AddDoubleLine(L.TT_DISTANCE, L.YARDS:format(math.floor(d + 0.5)), 0.7, 0.7, 0.7, 1, 1, 1) end
      end
    end
  end
  if n.reason == "done" and n.at then
    tt:AddLine(L.TT_COMPLETED:format(date("%Y-%m-%d %H:%M", n.at)), 0.5, 0.9, 0.5)
  end
end

-- Rows -------------------------------------------------------------------------------------
local function setHoverParts(row, shown)
  local target = shown and 1 or 0
  if row.hoverTween then row.hoverTween:Cancel() end
  local from = row.edit:GetAlpha()
  row.hoverTween = Theme.Tween(0.12, function(p)
    local a = from + (target - from) * p
    for _, part in ipairs(row.hoverParts) do part:SetAlpha(a) end
  end)
end

local function strikeTo(row, full)
  local w, max = row.text:GetStringWidth(), row.text:GetWidth()
  if max > 0 and w > max then w = max end
  w = math.max(1, w)
  if full then row.strike:SetWidth(w); row.strike:Show(); return end
  row.strike:SetWidth(1); row.strike:Show()
  Theme.Tween(0.28, function(p) row.strike:SetWidth(math.max(1, w * p)) end)
end

local function buildRow(row)
  row.bg = row:CreateTexture(nil, "BACKGROUND")
  row.bg:SetAllPoints()
  row.hbg = row:CreateTexture(nil, "BACKGROUND") -- header gradient (kept separate: gradients stick)
  row.hbg:SetAllPoints()
  row.flash = row:CreateTexture(nil, "BACKGROUND", nil, 1)
  row.flash:SetAllPoints()
  row.flash:SetColorTexture(1, 0.82, 0, 1)
  row.flash:SetAlpha(0)
  local hl = row:CreateTexture(nil, "HIGHLIGHT")
  hl:SetAllPoints()
  Theme.Color(hl, C.hover)
  row.accent = row:CreateTexture(nil, "ARTWORK")
  row.accent:SetPoint("TOPLEFT"); row.accent:SetPoint("BOTTOMLEFT"); row.accent:SetWidth(2)
  row.accent:SetColorTexture(1, 0.82, 0, 0.9)
  row.accent:SetAlpha(0)

  -- header widgets
  row.chevron = row:CreateTexture(nil, "ARTWORK")
  row.chevron:SetSize(12, 12)
  row.chevron:SetPoint("LEFT", 8, 0)
  row.chevron:SetTexture("Interface\\ChatFrame\\ChatFrameExpandArrow")
  row.title = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  row.title:SetPoint("LEFT", row.chevron, "RIGHT", 6, 0)
  row.title:SetPoint("RIGHT", -60, 0)
  row.title:SetJustifyH("LEFT")
  row.title:SetWordWrap(false)
  row.pill = row:CreateTexture(nil, "ARTWORK")
  row.pill:SetSize(40, 16)
  row.pill:SetPoint("RIGHT", -10, 0)
  row.pill:SetColorTexture(0, 0, 0, 0.45)
  row.count = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  row.count:SetPoint("CENTER", row.pill, "CENTER")

  -- note widgets
  row.icon = Theme.RoundIcon(row, 18)
  row.icon:SetPoint("LEFT", 10, 0)
  row.check = W.CheckBox(row, 16, function(self)
    local d = row.data
    if d.kind == "history" then
      if not self:GetChecked() then Notes.Restore(d.index) else self:SetChecked(true) end
    else
      local completing = List.ToggleComplete(d.note.id)
      self:SetChecked(completing)
      if completing then
        strikeTo(row, false)
        Theme.Tween(0.3, function(p)
          local c = 1 - 0.55 * p
          row.text:SetTextColor(c, c, c)
        end)
        row.icon:SetDesaturated(true)
      end
    end
  end)
  row.check:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
  row.del = W.ActionIcon(row, UI_ICONS.delete, 14, L.TT_DELETE, function()
    local d = row.data
    if d.kind == "history" then Notes.DeleteHistory(d.index) else List.ConfirmDelete(d.note.id) end
  end, { hover = { 1, 0.35, 0.3 } })
  row.del:SetPoint("RIGHT", -8, 0)
  row.edit = W.ActionIcon(row, UI_ICONS.edit, 16, L.TT_EDIT, function() ns.Editor.Open(row.data.note.id) end,
    { hover = { 1, 0.82, 0 } })
  row.edit:SetPoint("RIGHT", row.del, "LEFT", -6, 0)
  row.down = W.ActionIcon(row, UI_ICONS.arrow, 12, L.TT_MOVE_DOWN, function() Notes.Move(row.data.note.id, 1) end,
    { rotation = -math.pi / 2 })
  row.down:SetPoint("RIGHT", row.edit, "LEFT", -6, 0)
  row.up = W.ActionIcon(row, UI_ICONS.arrow, 12, L.TT_MOVE_UP, function() Notes.Move(row.data.note.id, -1) end,
    { rotation = math.pi / 2 })
  row.up:SetPoint("RIGHT", row.down, "LEFT", -2, 0)
  row.hoverParts = { row.edit, row.del, row.up, row.down, row.accent }
  row.coords = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  row.coords:SetPoint("RIGHT", row.up, "LEFT", -8, 0)
  row.npc = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  row.npc:SetPoint("RIGHT", row.coords, "LEFT", -8, 0)
  row.npc:SetWordWrap(false)
  row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  row.text:SetPoint("LEFT", row.check, "RIGHT", 6, 0)
  row.text:SetPoint("RIGHT", row.npc, "LEFT", -8, 0)
  row.text:SetJustifyH("LEFT")
  row.text:SetWordWrap(false)
  row.strike = row:CreateTexture(nil, "OVERLAY")
  row.strike:SetColorTexture(0.75, 0.75, 0.75, 0.9)
  row.strike:SetHeight(1)
  row.strike:SetPoint("LEFT", row.text, "LEFT", 0, 0)

  row:SetScript("OnClick", function(self)
    local d = self.data
    if d.kind ~= "header" then return end
    local key, collapsing = d.key, not d.collapsed
    local from, to = collapsing and 0 or -math.pi / 2, collapsing and -math.pi / 2 or 0
    Theme.Tween(0.15, function(p) self.chevron:SetRotation(from + (to - from) * p) end, function()
      ns.db.ui.collapsed[key] = collapsing or nil
      List.Refresh()
    end)
  end)
  row:SetScript("OnDoubleClick", function(self)
    local d = self.data
    if d.kind == "header" or not ns.WorldMap then return end
    ns.WorldMap.ShowNote(d.note or d.entry, true)
  end)
  row:SetScript("OnEnter", function(self)
    local d = self.data
    if d.kind == "header" then return end
    setHoverParts(self, true)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    List.FillNoteTooltip(GameTooltip, d.note or d.entry)
    local n = d.note or d.entry
    if n.mapID then GameTooltip:AddLine(n.x and L.TT_DOUBLE_CLICK_PIN or L.TT_DOUBLE_CLICK_ZONE, 0.6, 0.6, 0.6) end
    GameTooltip:Show()
  end)
  row:SetScript("OnLeave", function(self)
    if self.data.kind ~= "header" then setHoverParts(self, false) end
    GameTooltip:Hide()
  end)
  -- keep edit/delete visible while hovering them too
  for _, b in ipairs({ row.edit, row.del, row.up, row.down }) do
    b:HookScript("OnEnter", function() setHoverParts(row, true) end)
    b:HookScript("OnLeave", function() if not row:IsMouseOver() then setHoverParts(row, false) end end)
  end
  row.built = true
end

local NOTE_PARTS = { "bg", "icon", "check", "del", "edit", "up", "down", "coords", "npc", "text", "strike", "accent" }
local HEADER_PARTS = { "hbg", "chevron", "title", "pill", "count" }

local function initRow(row, item)
  if not row.built then buildRow(row) end
  row.data = item
  local header = item.kind == "header"
  for _, k in ipairs(HEADER_PARTS) do row[k]:SetShown(header) end
  for _, k in ipairs(NOTE_PARTS) do row[k]:SetShown(not header) end
  row.flash:SetAlpha(0)

  if header then
    local g = item.group
    row.chevron:SetRotation(item.collapsed and 0 or -math.pi / 2)
    local name = Util.EscapeText(g.name)
    if g.current then name = name .. "  |cffbbbbbb" .. L.CURRENT_ZONE .. "|r" end
    row.title:SetText(name)
    row.count:SetText(("%d/%d"):format(g.open, g.total))
    if g.current then
      Theme.Gradient(row.hbg, C.header, { 1, 0.82, 0, 0 })
      row.title:SetTextColor(1, 0.82, 0)
      row.chevron:SetVertexColor(1, 0.82, 0)
    else
      Theme.Gradient(row.hbg, { 1, 1, 1, 0.08 }, { 1, 1, 1, 0 })
      Theme.TextColor(row.title, C.text)
      row.chevron:SetVertexColor(0.8, 0.8, 0.8)
    end
    return
  end

  local history = item.kind == "history"
  local n = history and item.entry or item.note
  local completing = not history and pending[n.id] ~= nil
  row.edit:SetShown(not history)
  row.up:SetShown(not history); row.down:SetShown(not history)
  for _, part in ipairs(row.hoverParts) do part:SetAlpha(0) end
  if history then Theme.Color(row.bg, { 0, 0, 0, 0.25 })
  elseif item.stripe then Theme.Color(row.bg, C.stripe)
  else Theme.Color(row.bg, { 0, 0, 0, 0 }) end
  row.icon:SetTexture(Types.IconFor(n))
  row.check:SetChecked(history or completing)
  row.text:SetText(Util.EscapeText(firstLine(n.text)))
  row.npc:SetText(n.npc and Util.EscapeText(n.npc) or "")
  row.npc:SetWidth(0)
  if row.npc:GetStringWidth() > 110 then row.npc:SetWidth(110) end
  if history then
    row.coords:SetText(date("%m-%d", n.at))
    Theme.TextColor(row.text, C.faint)
    row.icon:SetDesaturated(true)
    row.strike:Hide()
  elseif completing or n.done then
    row.coords:SetText(Notes.FormatCoords(n.x, n.y) or "")
    row.text:SetTextColor(0.45, 0.45, 0.45)
    row.icon:SetDesaturated(true)
    strikeTo(row, true)
  else
    row.coords:SetText(Notes.FormatCoords(n.x, n.y) or "")
    Theme.TextColor(row.text, C.text)
    row.icon:SetDesaturated(false)
    row.strike:Hide()
    if flashId == n.id then
      flashId = nil
      Theme.Flash(row.flash, 0.35, 1.2)
    end
  end
end

-- Window -----------------------------------------------------------------------------------
local function build()
  frame = W.Window("ForeverNotesListFrame", L.ADDON_TITLE, 560, 460,
    { posKey = "listPos", sizeKey = "listSize", resizable = true, minW = 520, minH = 260 })
  local top = frame.chrome == "blizzard" and -30 or -32
  local left = frame.chrome == "blizzard" and 62 or 12

  local new = W.Button(frame, L.NEW_NOTE, 110, function() ns.Editor.Open(nil) end)
  new:SetPoint("TOPLEFT", left, top)
  typeFilter = W.Dropdown(frame, 150, function(root)
    local function isSel(key) return (ns.db.ui.typeFilter or false) == key end
    local function set(key) ns.db.ui.typeFilter = key; typeFilter.Refresh(); List.Refresh() end
    root:CreateRadio(L.ALL_TYPES, isSel, set, false)
    for _, t in ipairs(Types.LIST) do root:CreateRadio(("|T%s:16|t %s"):format(t.icon, t.label), isSel, set, t.key) end
  end, function()
    local key = ns.db.ui.typeFilter
    if not key then return L.ALL_TYPES end
    local t = Types.Get(key)
    return ("|T%s:16|t %s"):format(t.icon, t.label)
  end)
  typeFilter:SetPoint("LEFT", new, "RIGHT", 8, 0)
  histButton = W.Button(frame, L.HISTORY, 100, function()
    ns.db.ui.showHistory = not ns.db.ui.showHistory
    List.Refresh()
  end)
  histButton:SetPoint("TOPRIGHT", -12, top)
  W.Tooltip(histButton, function(tt) tt:AddLine(L.TT_HISTORY, 1, 1, 1, true) end)
  clearButton = W.Button(frame, L.CLEAR_ALL, 80, function()
    if #ns.db.history > 0 then StaticPopup_Show("FOREVERNOTES_CLEAR_HISTORY") end
  end)
  clearButton:SetPoint("RIGHT", histButton, "LEFT", -6, 0)

  local area = frame.Inset or frame
  list = W.List(frame, ROW_H, initRow)
  if frame.Inset then
    list.frame:SetPoint("TOPLEFT", area, "TOPLEFT", 4, -4)
    list.frame:SetPoint("BOTTOMRIGHT", area, "BOTTOMRIGHT", -6, 4)
  else
    list.frame:SetPoint("TOPLEFT", 8, top - 30)
    list.frame:SetPoint("BOTTOMRIGHT", -10, 28)
  end

  emptyText = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  emptyText:SetPoint("TOPLEFT", list.frame, "TOPLEFT", 20, -30)
  emptyText:SetPoint("RIGHT", list.frame, "RIGHT", -20, 0)
  emptyText:SetJustifyH("LEFT")
  emptyText:SetSpacing(4)

  footer = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  footer:SetPoint("BOTTOMLEFT", 14, 8)
  footer:SetPoint("RIGHT", -24, 0)
  footer:SetJustifyH("LEFT")

  frame:SetScript("OnShow", function() List.Refresh() end)
  frame:SetScript("OnSizeChanged", function() List.RequestRefresh() end)
end

function List.Refresh()
  if not (frame and frame:IsShown()) then return end
  local items = List.BuildItems()
  list.SetItems(items)
  emptyText:SetShown(#items == 0)
  if #items == 0 then
    emptyText:SetText(ns.db.ui.typeFilter and L.EMPTY_FILTERED or L.EMPTY_HINT:format(ns.Slash.primary))
  end
  local showing = ns.db.ui.showHistory
  histButton:SetText(showing and L.HISTORY_ON or L.HISTORY)
  if showing then histButton:LockHighlight() else histButton:UnlockHighlight() end
  clearButton:SetShown(showing)
  clearButton:SetEnabled(#ns.db.history > 0)
  local open = Notes.Count()
  local text = L.FOOTER:format(open)
  if showing then text = text .. " · " .. L.FOOTER_HISTORY:format(#ns.db.history) end
  if ns.db.ui.typeFilter then text = text .. " · " .. L.FOOTER_FILTER:format(Types.Get(ns.db.ui.typeFilter).label) end
  footer:SetText(text)
end

-- Many changes can arrive at once (e.g. seeding 300 notes): refresh once, on the next frame.
local refreshPending = false
function List.RequestRefresh()
  if refreshPending or not (frame and frame:IsShown()) then return end
  refreshPending = true
  C_Timer.After(0, function() refreshPending = false; List.Refresh() end)
end

function List.Toggle()
  if not frame then build() end
  if frame:IsShown() then W.Close(frame) else frame:Show() end
end

function List.Show()
  if not frame then build() end
  frame:Show()
end

function List.IsShown() return frame ~= nil and frame:IsShown() end
function List.Hide() if frame and frame:IsShown() then W.Close(frame) end end

ns.On("NOTE_ADDED", function(note) flashId = note.id; List.RequestRefresh() end)
for _, cb in ipairs({ "NOTE_CHANGED", "NOTE_REMOVED", "NOTES_RESET", "HISTORY_CHANGED" }) do
  ns.On(cb, List.RequestRefresh)
end
for _, ev in ipairs({ "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED", "ZONE_CHANGED_INDOORS" }) do
  ns.RegisterEvent(ev, List.RequestRefresh)
end
