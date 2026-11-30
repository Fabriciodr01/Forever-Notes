-- Forever Notes - UI building blocks shared by every window, in the addon's modern style.
-- Windows use Blizzard's portrait frame (ButtonFrameTemplate) when available, else a flat frame.
local _, ns = ...

local Theme = ns.Theme
local C = Theme.C

local W = {}
ns.Widgets = W

W.FIELD_BACKDROP = {
  bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
  edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
  tile = true, tileSize = 16, edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 },
}

-- Windows ------------------------------------------------------------------------------------
local function blizzardWindow(name)
  if not Theme.HasTemplate("ButtonFrameTemplate") then return nil end
  local ok, f = pcall(CreateFrame, "Frame", name, UIParent, "ButtonFrameTemplate")
  if not ok or not f then return nil end
  if ButtonFrameTemplate_HideButtonBar then pcall(ButtonFrameTemplate_HideButtonBar, f) end
  f.chrome = "blizzard"
  f.contentTop, f.contentLeft = -62, 4 -- below the portrait
  function f.SetWindowTitle(text)
    if f.SetTitle then f:SetTitle(text)
    elseif f.TitleContainer and f.TitleContainer.TitleText then f.TitleContainer.TitleText:SetText(text)
    elseif f.TitleText then f.TitleText:SetText(text) end
  end
  function f.SetWindowIcon(icon)
    if f.SetPortraitToAsset then f:SetPortraitToAsset(icon)
    elseif f.PortraitContainer and f.PortraitContainer.portrait then f.PortraitContainer.portrait:SetTexture(icon)
    elseif f.portrait then f.portrait:SetTexture(icon) end
  end
  if f.Inset then
    f.Inset:ClearAllPoints()
    f.Inset:SetPoint("TOPLEFT", 4, -60)
    f.Inset:SetPoint("BOTTOMRIGHT", -6, 26)
  end
  return f
end

local function flatWindow(name)
  local f = CreateFrame("Frame", name, UIParent)
  Theme.Fill(f, C.window)
  Theme.Border(f, { 1, 1, 1, 0.12 })
  local bar = f:CreateTexture(nil, "BORDER")
  bar:SetPoint("TOPLEFT", 1, -1); bar:SetPoint("TOPRIGHT", -1, -1); bar:SetHeight(26)
  Theme.Gradient(bar, { 1, 0.82, 0, 0.18 }, { 1, 0.82, 0, 0 })
  local icon = Theme.RoundIcon(f, 20)
  icon:SetPoint("TOPLEFT", 6, -4)
  local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  title:SetPoint("LEFT", icon, "RIGHT", 6, 0)
  local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", 2, 2)
  f.chrome = "flat"
  f.contentTop, f.contentLeft = -34, 4
  function f.SetWindowTitle(text) title:SetText(text) end
  function f.SetWindowIcon(tex) icon:SetTexture(tex) end
  return f
end

-- A movable window. opts: posKey/sizeKey (saved in ns.db.ui), resizable, minW, minH, strata,
-- icon, point/x/y (default position).
function W.Window(name, title, width, height, opts)
  opts = opts or {}
  local f = blizzardWindow(name) or flatWindow(name)
  f:Hide() -- new frames start shown; hide so the first Show() fires OnShow
  f:SetSize(width, height)
  f:SetFrameStrata(opts.strata or "HIGH")
  f:SetToplevel(true)
  f:SetClampedToScreen(true)
  f:SetMovable(true)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  if f.SetDontSavePosition then f:SetDontSavePosition(true) end -- we save it ourselves
  f.SetWindowTitle(title)
  f.SetWindowIcon(opts.icon or "Interface\\Icons\\INV_Misc_Note_01")

  local ui = ns.db.ui
  local function savePos()
    if not opts.posKey then return end
    local point, _, relPoint, x, y = f:GetPoint()
    ui[opts.posKey] = { point, relPoint, x, y }
  end
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing(); savePos() end)

  local pos = opts.posKey and ui[opts.posKey]
  if type(pos) == "table" and pos[1] then f:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
  else f:SetPoint(opts.point or "CENTER", UIParent, opts.point or "CENTER", opts.x or 0, opts.y or 0) end

  if opts.resizable then
    f:SetResizable(true)
    if f.SetResizeBounds then f:SetResizeBounds(opts.minW or 200, opts.minH or 150)
    elseif f.SetMinResize then f:SetMinResize(opts.minW or 200, opts.minH or 150) end
    local size = opts.sizeKey and ui[opts.sizeKey]
    if type(size) == "table" and size[1] then f:SetSize(math.max(size[1], opts.minW or 0), math.max(size[2], opts.minH or 0)) end
    local grip = CreateFrame("Button", nil, f)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", -4, 4)
    grip:SetFrameLevel(f:GetFrameLevel() + 10)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    grip:SetScript("OnMouseDown", function() f:StartSizing("BOTTOMRIGHT") end)
    grip:SetScript("OnMouseUp", function()
      f:StopMovingOrSizing()
      if opts.sizeKey then ui[opts.sizeKey] = { f:GetWidth(), f:GetHeight() } end
      savePos()
    end)
  end
  f:HookScript("OnShow", function(self) Theme.AppearAnim(self, { scale = 0.97, duration = 0.16 }) end)
  tinsert(UISpecialFrames, name) -- Esc closes it (edit boxes take Esc first while focused)
  return f
end

-- Close a window with a short fade.
function W.Close(f, onDone) Theme.Disappear(f, onDone) end

-- Buttons ------------------------------------------------------------------------------------
function W.Button(parent, text, width, onClick)
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetSize(width or 90, 22)
  b:SetText(text)
  if onClick then b:SetScript("OnClick", onClick) end
  return b
end

function W.IconButton(parent, texture, size, tooltip, onClick)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(size, size)
  b:SetNormalTexture(texture)
  b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
  if onClick then b:SetScript("OnClick", onClick) end
  if tooltip then W.Tooltip(b, function(tt) tt:AddLine(tooltip, 1, 1, 1) end) end
  return b
end

-- Small action icon (edit, delete, up/down): dim until hovered, then bright (or tinted).
-- spec: icon spec for Theme.SetIcon; opts: { hover = {r,g,b}, rotation = radians }.
function W.ActionIcon(parent, spec, size, tooltip, onClick, opts)
  opts = opts or {}
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(size, size)
  local t = b:CreateTexture(nil, "ARTWORK")
  t:SetAllPoints()
  Theme.SetIcon(t, spec)
  if opts.rotation then t:SetRotation(opts.rotation) end
  local function dim() t:SetVertexColor(0.72, 0.72, 0.72); t:SetAlpha(0.85) end
  dim()
  b:SetScript("OnEnter", function()
    local c = opts.hover or { 1, 1, 1 }
    t:SetVertexColor(c[1], c[2], c[3]); t:SetAlpha(1)
  end)
  b:SetScript("OnLeave", dim)
  b:SetScript("OnMouseDown", function() t:SetPoint("TOPLEFT", 1, -1); t:SetPoint("BOTTOMRIGHT", 1, -1) end)
  b:SetScript("OnMouseUp", function() t:ClearAllPoints(); t:SetAllPoints() end)
  if onClick then b:SetScript("OnClick", onClick) end
  if tooltip then W.Tooltip(b, function(tt) tt:AddLine(tooltip, 1, 1, 1) end) end
  return b
end

-- Small square button in the input style (e.g. the ▾ next to the zone box).
function W.SquareButton(parent, texture, size, tooltip, onClick)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(size, size)
  Theme.Fill(b, C.input)
  local border = Theme.Border(b, C.inputLine)
  local icon = b:CreateTexture(nil, "ARTWORK")
  icon:SetSize(size - 10, size - 10)
  icon:SetPoint("CENTER", 0, -1)
  icon:SetTexture(texture)
  b:SetScript("OnEnter", function() border(C.focus) end)
  b:SetScript("OnLeave", function() border(C.inputLine) end)
  if onClick then b:SetScript("OnClick", onClick) end
  if tooltip then W.Tooltip(b, function(tt) tt:AddLine(tooltip, 1, 1, 1) end) end
  return b
end

-- Inputs -------------------------------------------------------------------------------------
-- Flat edit box: dark field, thin border that turns gold while focused, optional placeholder.
-- Esc clears focus; Enter calls onEnter (if given).
function W.EditBox(parent, width, onEnter, placeholder)
  local e = CreateFrame("EditBox", nil, parent)
  e:SetSize(width, 24)
  e:SetAutoFocus(false)
  e:SetFontObject(ChatFontNormal)
  e:SetTextInsets(7, 7, 0, 0)
  Theme.Fill(e, C.input)
  local border = Theme.Border(e, C.inputLine)
  local ph
  if placeholder then
    ph = e:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    ph:SetPoint("LEFT", 8, 0)
    ph:SetText(placeholder)
  end
  local function updatePlaceholder() if ph then ph:SetShown(e:GetText() == "" and not e:HasFocus()) end end
  e:HookScript("OnEditFocusGained", function() border(C.focus); updatePlaceholder() end)
  e:HookScript("OnEditFocusLost", function(self) border(C.inputLine); self:HighlightText(0, 0); updatePlaceholder() end)
  e:HookScript("OnTextChanged", updatePlaceholder)
  e:SetScript("OnEscapePressed", e.ClearFocus)
  e:SetScript("OnEnterPressed", function(self) if onEnter then onEnter(self) else self:ClearFocus() end end)
  e.SetBorder = border
  return e
end

-- Modern checkbox (Settings-style atlases when present, flat box otherwise). No label.
function W.CheckBox(parent, size, onClick)
  local c = CreateFrame("CheckButton", nil, parent)
  c:SetSize(size, size)
  local box = c:CreateTexture(nil, "ARTWORK")
  box:SetAllPoints()
  local mark = c:CreateTexture(nil, "OVERLAY")
  if Theme.HasAtlas("checkbox-minimal") and Theme.HasAtlas("checkmark-minimal") then
    box:SetAtlas("checkbox-minimal")
    mark:SetAtlas("checkmark-minimal")
    mark:SetAllPoints()
  else
    Theme.Color(box, C.input)
    Theme.Border(c, { 1, 1, 1, 0.3 })
    mark:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    mark:SetPoint("TOPLEFT", -3, 3); mark:SetPoint("BOTTOMRIGHT", 3, -3)
  end
  c:SetCheckedTexture(mark)
  local hl = c:CreateTexture(nil, "HIGHLIGHT")
  hl:SetAllPoints()
  hl:SetColorTexture(1, 0.82, 0, 0.18)
  c:SetScript("OnClick", function(self)
    if self:GetChecked() then Theme.Pop(self, 1.3) end
    if onClick then onClick(self) end
  end)
  return c
end

function W.Check(parent, label, onClick)
  local c = W.CheckBox(parent, 18, onClick)
  c.label = c:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  c.label:SetPoint("LEFT", c, "RIGHT", 6, 0)
  c.label:SetText(label or "")
  return c
end

function W.Label(parent, text, font)
  local s = parent:CreateFontString(nil, "OVERLAY", font or "GameFontNormal")
  s:SetText(text or "")
  s:SetJustifyH("LEFT")
  return s
end

-- Small dim caption above a field ("ZONE", "NPC", ...).
function W.Caption(parent, text)
  local s = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  s:SetText(text or "")
  s:SetJustifyH("LEFT")
  Theme.TextColor(s, C.dim)
  return s
end

-- Add a tooltip to a frame without replacing its other OnEnter/OnLeave scripts.
-- fill(tooltip, frame) adds the lines.
function W.Tooltip(frame, fill)
  frame:HookScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    fill(GameTooltip, self)
    GameTooltip:Show()
  end)
  frame:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

-- Dropdown: Blizzard's modern WowStyle1 dropdown when available, else a button + menu.
-- build(rootDescription) adds the entries, getText() gives the label. Call .Refresh() after
-- the value changes.
function W.Dropdown(parent, width, build, getText)
  if Theme.HasTemplate("WowStyle1DropdownTemplate") then
    local ok, dd = pcall(CreateFrame, "DropdownButton", nil, parent, "WowStyle1DropdownTemplate")
    if ok and dd and dd.SetupMenu then
      dd:SetWidth(width)
      dd:SetupMenu(function(_, root) build(root) end)
      function dd.Refresh()
        local text = getText() or ""
        if dd.OverrideText then dd:OverrideText(text) elseif dd.Text then dd.Text:SetText(text) end
      end
      dd.Refresh()
      return dd
    end
  end
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetSize(width, 22)
  local arrow = b:CreateTexture(nil, "OVERLAY")
  arrow:SetTexture("Interface\\Buttons\\Arrow-Down-Up")
  arrow:SetSize(12, 12)
  arrow:SetPoint("RIGHT", -6, -2)
  local fs = b:GetFontString()
  if fs then
    fs:ClearAllPoints()
    fs:SetPoint("LEFT", 8, 0)
    fs:SetPoint("RIGHT", arrow, "LEFT", -2, 0)
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(false)
  end
  function b.Refresh() b:SetText(getText() or "") end
  b:SetScript("OnClick", function(self)
    MenuUtil.CreateContextMenu(self, function(_, root) build(root) end)
  end)
  b.Refresh()
  return b
end

-- Scrolling list. initRow(row, item) fills a row; call list.SetItems(items) to show items.
-- Uses Blizzard's ScrollBox when it works, otherwise a plain scroll frame with pooled rows.
local function scrollBoxList(container, rowHeight, initRow, made)
  local box = CreateFrame("Frame", nil, container, "WowScrollBoxList")
  made[#made + 1] = box
  local bar = CreateFrame("EventFrame", nil, container, "MinimalScrollBar")
  made[#made + 1] = bar
  box:SetPoint("TOPLEFT")
  box:SetPoint("BOTTOMRIGHT", -14, 0)
  bar:SetPoint("TOPLEFT", box, "TOPRIGHT", 4, 0)
  bar:SetPoint("BOTTOMLEFT", box, "BOTTOMRIGHT", 4, 0)
  local view = CreateScrollBoxListLinearView()
  view:SetElementExtent(rowHeight)
  view:SetElementInitializer("ForeverNotesRowTemplate", initRow)
  ScrollUtil.InitScrollBoxListWithScrollBar(box, bar, view)
  local retain = ScrollBoxConstants and ScrollBoxConstants.RetainScrollPosition
  box:SetDataProvider(CreateDataProvider({}), retain)
  return function(items) box:SetDataProvider(CreateDataProvider(items), retain) end
end

local function fallbackList(container, rowHeight, initRow)
  local sf = CreateFrame("ScrollFrame", nil, container, "UIPanelScrollFrameTemplate")
  sf:SetPoint("TOPLEFT")
  sf:SetPoint("BOTTOMRIGHT", -24, 0)
  local child = CreateFrame("Frame", nil, sf)
  child:SetSize(1, 1)
  sf:SetScrollChild(child)
  sf:SetScript("OnSizeChanged", function(_, w) child:SetWidth(w) end)
  local rows = {}
  return function(items)
    child:SetWidth(sf:GetWidth())
    for i, item in ipairs(items) do
      local row = rows[i]
      if not row then
        row = CreateFrame("Button", nil, child)
        row:SetHeight(rowHeight)
        row:SetPoint("TOPLEFT", 0, -(i - 1) * rowHeight)
        row:SetPoint("RIGHT", child, "RIGHT")
        rows[i] = row
      end
      row:Show()
      initRow(row, item)
    end
    for i = #items + 1, #rows do rows[i]:Hide() end
    child:SetHeight(math.max(1, #items * rowHeight))
  end
end

function W.List(parent, rowHeight, initRow)
  local container = CreateFrame("Frame", nil, parent)
  local made = {} -- frames created before a possible error, hidden again if ScrollBox fails
  local ok, setItems = pcall(scrollBoxList, container, rowHeight, initRow, made)
  if ok then
    ns.listImpl = "ScrollBox"
  else
    for _, fr in ipairs(made) do fr:Hide() end
    ns.listImpl = "fallback (" .. tostring(setItems) .. ")"
    ns.Debug("ScrollBox failed, using fallback list:", setItems)
    setItems = fallbackList(container, rowHeight, initRow)
  end
  return { frame = container, SetItems = setItems }
end
