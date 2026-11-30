-- Forever Notes - toasts: small popups with a zone's notes ("3 things to do here", "Leaving
-- Elwynn Forest?"). Flat modern style: dark panel, colored accent bar, round icon, a thin timer
-- bar. One at a time; others wait in a short queue (max 5, oldest dropped, same key replaced).
-- Slides in, holds (paused while hovered), fades out. Drag to move.
local _, ns = ...

local L, Util, Types = ns.L, ns.Util, ns.Types

local Toast = {}
ns.Toast = Toast

local HOLD, FADE_IN, FADE_OUT, GAP = 6, 0.25, 0.6, 1.5
local MAX_QUEUE, MAX_LINES = 5, 3
local STYLES = {
  info = { accent = { 0.35, 0.7, 1 }, title = { 1, 0.82, 0 }, sound = "IG_QUEST_LIST_OPEN" },
  warn = { accent = { 1, 0.55, 0.1 }, title = { 1, 0.6, 0.2 }, sound = "ALARM_CLOCK_WARNING_3" },
}

local frame, queue, current = nil, {}, nil
local phase, elapsed, lastShown = nil, 0, -100

local function playSound(style)
  local s = ns.db.settings
  if not s.sound then return end
  local name = STYLES[style].sound
  if style == "info" and s.soundKit then name = s.soundKit end -- user's choice (settings, later)
  local kit = SOUNDKIT and SOUNDKIT[name]
  if kit then PlaySound(kit, "SFX") end -- respects the game's SFX volume / mute
end

local function build()
  frame = CreateFrame("Button", "ForeverNotesToast", UIParent)
  frame:SetSize(300, 72)
  frame:SetFrameStrata("HIGH")
  frame:SetClampedToScreen(true)
  frame:SetMovable(true)
  frame:RegisterForDrag("LeftButton")
  if frame.SetDontSavePosition then frame:SetDontSavePosition(true) end
  local pos = ns.db.ui.toastPos
  if type(pos) == "table" and pos[1] then frame:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
  else frame:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -230, -250) end
  frame:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  -- Shift+drag moves it, so a plain click can never turn into a tiny drag.
  frame:SetScript("OnDragStart", function(self) if IsShiftKeyDown() then self:StartMoving() end end)
  frame:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local p, _, rp, x, y = self:GetPoint()
    ns.db.ui.toastPos = { p, rp, x, y }
  end)

  local bg = frame:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  bg:SetColorTexture(0.04, 0.04, 0.06, 0.88)
  local edge = frame:CreateTexture(nil, "BORDER") -- thin top highlight line
  edge:SetPoint("TOPLEFT"); edge:SetPoint("TOPRIGHT"); edge:SetHeight(1)
  edge:SetColorTexture(1, 1, 1, 0.12)
  frame.accent = frame:CreateTexture(nil, "ARTWORK")
  frame.accent:SetPoint("TOPLEFT"); frame.accent:SetPoint("BOTTOMLEFT"); frame.accent:SetWidth(3)
  frame.timer = frame:CreateTexture(nil, "ARTWORK")
  frame.timer:SetPoint("BOTTOMLEFT", 3, 0)
  frame.timer:SetHeight(2)

  frame.icon = frame:CreateTexture(nil, "ARTWORK")
  frame.icon:SetSize(36, 36)
  frame.icon:SetPoint("TOPLEFT", 12, -10)
  local mask = frame:CreateMaskTexture()
  mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
  mask:SetAllPoints(frame.icon)
  frame.icon:AddMaskTexture(mask)

  frame.title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  frame.title:SetPoint("TOPLEFT", frame.icon, "TOPRIGHT", 10, 0)
  frame.title:SetPoint("RIGHT", -28, 0)
  frame.title:SetJustifyH("LEFT")
  frame.title:SetWordWrap(false)
  frame.body = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  frame.body:SetPoint("TOPLEFT", frame.title, "BOTTOMLEFT", 0, -3)
  frame.body:SetPoint("RIGHT", -12, 0)
  frame.body:SetJustifyH("LEFT")
  frame.lines = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  frame.lines:SetPoint("TOPLEFT", frame.body, "BOTTOMLEFT", 0, -4)
  frame.lines:SetPoint("RIGHT", -12, 0)
  frame.lines:SetJustifyH("LEFT")
  frame.lines:SetSpacing(2)

  frame.open = CreateFrame("Button", nil, frame)
  frame.open:SetSize(60, 18)
  frame.open:SetPoint("BOTTOMRIGHT", -8, 6)
  local obg = frame.open:CreateTexture(nil, "BACKGROUND")
  obg:SetAllPoints()
  obg:SetColorTexture(1, 0.82, 0, 0.18)
  frame.open:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
  local otext = frame.open:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  otext:SetPoint("CENTER")
  otext:SetText(L.OPEN)
  frame.open:SetScript("OnClick", function() frame:Click() end)

  local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
  close:SetSize(20, 20)
  close:SetPoint("TOPRIGHT", -2, -2)
  close:SetScript("OnClick", function() Toast.Dismiss() end)

  frame:SetScript("OnClick", function(_, mouse)
    local t = current
    Toast.Dismiss()
    if mouse == "RightButton" then return end -- right-click just dismisses
    if t and t.onOpen then
      ns.Debug("toast clicked:", t.key)
      t.onOpen()
    end
  end)
  frame:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:AddLine(L.TT_TOAST, 1, 1, 1, true)
    GameTooltip:Show()
  end)
  frame:SetScript("OnLeave", function() GameTooltip:Hide() end)
  frame:SetScript("OnUpdate", function(self, dt)
    if not phase then return end
    if phase == "hold" and self:IsMouseOver() then return end -- paused while hovered
    elapsed = elapsed + dt
    if phase == "in" then
      if elapsed >= FADE_IN then phase, elapsed = "hold", 0 end
    elseif phase == "hold" then
      self.timer:SetWidth(math.max(1, (self:GetWidth() - 3) * (1 - elapsed / HOLD)))
      if elapsed >= HOLD then phase, elapsed = "out", 0 end
    elseif phase == "out" then
      self:SetAlpha(math.max(0, 1 - elapsed / FADE_OUT))
      if elapsed >= FADE_OUT then Toast.Dismiss() end
    end
  end)
  frame:Hide()
end

local function blocked()
  if ns.db.settings.quietInCombat and ns.Location.InCombat() then return true end
  return not UIParent:IsVisible() -- game UI hidden (Alt+Z, cinematics)
end

local function showNext()
  if current or #queue == 0 then return end
  if blocked() or GetTime() - lastShown < GAP then
    C_Timer.After(1, showNext)
    return
  end
  if not frame then build() end
  current = table.remove(queue, 1)
  local st = STYLES[current.style] or STYLES.info
  frame.accent:SetColorTexture(st.accent[1], st.accent[2], st.accent[3], 1)
  frame.timer:SetColorTexture(st.accent[1], st.accent[2], st.accent[3], 0.7)
  frame.timer:SetWidth(frame:GetWidth() - 3)
  frame.title:SetTextColor(st.title[1], st.title[2], st.title[3])
  frame.icon:SetTexture(current.icon or Types.Get("general").icon)
  frame.title:SetText(current.title or "")
  frame.body:SetText(current.body or "")
  frame.lines:SetText(current.lines and table.concat(current.lines, "\n") or "")
  local h = 18 + frame.title:GetStringHeight() + frame.body:GetStringHeight()
  if current.lines and #current.lines > 0 then h = h + 4 + frame.lines:GetStringHeight() end
  frame.open:SetShown(current.onOpen ~= nil)
  frame:SetHeight(math.max(56, h + 10 + (current.onOpen and 18 or 0)))
  frame:Show()
  ns.Theme.AppearAnim(frame, { slideX = 40, duration = 0.3 })
  phase, elapsed, lastShown = "in", 0, GetTime()
  playSound(current.style)
  ns.Fire("TOAST_SHOWN", current.key)
end

function Toast.Dismiss()
  if frame then frame:Hide() end
  current, phase = nil, nil
  C_Timer.After(0.1, showNext)
end

-- t = { style = "info"|"warn", key, icon, title, body, lines = {...}, onOpen = function }
-- Text in title/body/lines must already be escaped (Util.EscapeText).
function Toast.Push(t)
  if not ns.db.settings.toast then
    if ns.db.settings.chat then ns.Print((t.title or "") .. " — " .. (t.body or "")) end
    return
  end
  for i = #queue, 1, -1 do if t.key and queue[i].key == t.key then table.remove(queue, i) end end
  queue[#queue + 1] = t
  while #queue > MAX_QUEUE do table.remove(queue, 1) end
  if ns.db.settings.chat then ns.Print((t.title or "") .. " — " .. (t.body or "")) end
  showNext()
end

function Toast.QueueLength() return #queue, current and current.key or nil end

-- Helper: up to MAX_LINES "icon text" lines for some notes, plus "+N more".
function Toast.NoteLines(notes)
  local lines = {}
  for i = 1, math.min(MAX_LINES, #notes) do
    local n = notes[i]
    local text = Util.Trim(n.text):match("^[^\n]*")
    if Util.Utf8Len(text) > 48 then text = Util.Utf8Truncate(text, 46) .. "..." end
    lines[i] = ("|T%s:14|t %s"):format(Types.IconFor(n), Util.EscapeText(text))
  end
  if #notes > MAX_LINES then lines[#lines + 1] = L.MORE_NOTES:format(#notes - MAX_LINES) end
  return lines
end

ns.RegisterEvent("PLAYER_REGEN_ENABLED", function() showNext() end)
