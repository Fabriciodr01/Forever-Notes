-- Forever Notes - settings. One spec drives both the Blizzard Settings panel (Options > AddOns >
-- Forever Notes) and a fallback window used if that API isn't usable on this client.
-- Every change fires SETTING_CHANGED(key, value) so modules update live.
local _, ns = ...

local L, W = ns.L, ns.Widgets

local Options = {}
ns.Options = Options

-- Sounds offered in the picker (only the ones this client has are shown).
Options.SOUNDS = {
  { "IG_QUEST_LIST_OPEN", L.SOUND_PAGE }, { "MAP_PING", L.SOUND_PING },
  { "TELL_MESSAGE", L.SOUND_WHISPER }, { "IG_MAINMENU_OPTION_CHECKBOX_ON", L.SOUND_CLICK },
}

Options.SPEC = {
  { section = L.OPT_SEC_ALERTS },
  { key = "zoneAnnounce", label = L.OPT_ZONE_ANNOUNCE, tip = L.OPT_ZONE_ANNOUNCE_TIP },
  { key = "toast", label = L.OPT_TOAST },
  { key = "sound", label = L.OPT_SOUND, tip = L.OPT_SOUND_TIP },
  { key = "soundKit", kind = "sound", label = L.OPT_SOUND_CHOICE },
  { kind = "button", label = L.OPT_SOUND_TEST, button = L.OPT_TEST, run = function() Options.TestSound() end },
  { key = "chat", label = L.OPT_CHAT },
  { key = "quietInCombat", label = L.OPT_COMBAT },
  { section = L.OPT_SEC_LEAVING },
  { key = "leaveTaxi", label = L.OPT_LEAVE_TAXI },
  { key = "leaveTeleport", label = L.OPT_LEAVE_TELEPORT },
  { key = "leaveEdge", label = L.OPT_LEAVE_EDGE },
  { section = L.OPT_SEC_NPC },
  { key = "npcAlerts", label = L.OPT_NPC_ALERTS },
  { key = "merchantMatch", label = L.OPT_MERCHANT, tip = L.OPT_MERCHANT_TIP },
  { section = L.OPT_SEC_PINS },
  { key = "worldPins", label = L.OPT_WORLD_PINS },
  { key = "minimapPins", label = L.OPT_MINIMAP_PINS },
  { key = "edgePins", label = L.OPT_EDGE_PINS },
  { key = "pinSize", kind = "slider", label = L.OPT_PIN_SIZE, min = 0.6, max = 1.6, step = 0.1 },
  { section = L.OPT_SEC_UI },
  { key = "animations", label = L.OPT_ANIMATIONS },
  { key = "minimapButton", label = L.OPT_MINIMAP_BUTTON },
  { kind = "button", label = L.OPT_RESET_POS, button = L.OPT_RESET, run = function() Options.ResetPositions() end },
  { kind = "button", label = L.OPT_DELETE_ALL, button = L.DELETE, run = function() StaticPopup_Show("FOREVERNOTES_DELETE_ALL") end },
}

StaticPopupDialogs.FOREVERNOTES_DELETE_ALL = {
  text = L.OPT_DELETE_ALL_CONFIRM, button1 = YES, button2 = NO,
  OnAccept = function() ns.Notes.DeleteAll(); ns.Notes.ClearHistory(); ns.Print(L.OPT_DELETED_ALL) end,
  timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

function Options.Set(key, value)
  ns.db.settings[key] = value
  ns.Fire("SETTING_CHANGED", key, value)
end

function Options.TestSound()
  local kit = SOUNDKIT and SOUNDKIT[ns.db.settings.soundKit or ""]
  if kit then PlaySound(kit, "SFX") end
end

function Options.AvailableSounds()
  local out = {}
  for _, s in ipairs(Options.SOUNDS) do if SOUNDKIT and SOUNDKIT[s[1]] then out[#out + 1] = s end end
  return out
end

function Options.ResetPositions()
  local ui = ns.db.ui
  for _, k in ipairs({ "listPos", "listSize", "editorPos", "panelPos", "zoneButtonPos", "toastPos" }) do ui[k] = nil end
  ns.Print(L.OPT_RESET_DONE)
end

-- Blizzard Settings panel --------------------------------------------------------------------
local category
local function buildBlizzard()
  local category_, layout = Settings.RegisterVerticalLayoutCategory(L.ADDON_TITLE)
  local s = ns.db.settings
  local function register(item)
    local default = ns.Schema.DEFAULTS.settings[item.key]
    local varType = type(default)
    if Settings.VarType then
      varType = (varType == "boolean" and Settings.VarType.Boolean) or (varType == "number" and Settings.VarType.Number)
        or Settings.VarType.String
    end
    local setting = Settings.RegisterAddOnSetting(category_, "FOREVERNOTES_" .. item.key, item.key, s, varType, item.label, default)
    local function changed(_, value) ns.Fire("SETTING_CHANGED", item.key, value) end
    if setting.SetValueChangedCallback then setting:SetValueChangedCallback(changed)
    elseif Settings.SetOnValueChangedCallback then Settings.SetOnValueChangedCallback("FOREVERNOTES_" .. item.key, changed) end
    return setting
  end
  local checkbox = Settings.CreateCheckbox or Settings.CreateCheckBox
  local dropdown = Settings.CreateDropdown or Settings.CreateDropDown
  for _, item in ipairs(Options.SPEC) do
    if item.section then
      layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(item.section))
    elseif item.kind == "button" then
      layout:AddInitializer(CreateSettingsButtonInitializer(item.label, item.button, item.run, item.tip, true))
    elseif item.kind == "slider" then
      local setting = register(item)
      local opts = Settings.CreateSliderOptions(item.min, item.max, item.step)
      opts:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, function(v) return ("%d%%"):format(v * 100 + 0.5) end)
      Settings.CreateSlider(category_, setting, opts, item.tip)
    elseif item.kind == "sound" then
      local setting = register(item)
      dropdown(category_, setting, function()
        local c = Settings.CreateControlTextContainer()
        for _, snd in ipairs(Options.AvailableSounds()) do c:Add(snd[1], snd[2]) end
        return c:GetData()
      end, item.tip)
    else
      checkbox(category_, register(item), item.tip)
    end
  end
  Settings.RegisterAddOnCategory(category_)
  return category_
end

-- Fallback window ----------------------------------------------------------------------------
local fallback
local function buildFallback()
  fallback = W.Window("ForeverNotesOptionsFrame", L.ADDON_TITLE .. " — " .. L.MENU_SETTINGS, 420, 640, { posKey = "optionsPos" })
  local y = (fallback.contentTop or -34) - 6
  local s = ns.db.settings
  local refreshers = {}
  for _, item in ipairs(Options.SPEC) do
    if item.section then
      local h = W.Label(fallback, item.section, "GameFontNormal")
      h:SetPoint("TOPLEFT", 16, y - 4)
      y = y - 24
    elseif item.kind == "button" then
      local b = W.Button(fallback, item.button, 90, item.run)
      b:SetPoint("TOPLEFT", 24, y)
      local l = W.Label(fallback, item.label, "GameFontHighlightSmall")
      l:SetPoint("LEFT", b, "RIGHT", 8, 0)
      y = y - 26
    elseif item.kind == "slider" or item.kind == "sound" then
      local value = W.Label(fallback, "", "GameFontHighlight")
      local function show()
        if item.kind == "slider" then value:SetText(("%s: %d%%"):format(item.label, s[item.key] * 100 + 0.5))
        else
          local label = s[item.key]
          for _, snd in ipairs(Options.AvailableSounds()) do if snd[1] == s[item.key] then label = snd[2] end end
          value:SetText(("%s: %s"):format(item.label, tostring(label)))
        end
      end
      local minus = W.Button(fallback, "<", 24, function()
        if item.kind == "slider" then Options.Set(item.key, math.max(item.min, math.floor((s[item.key] - item.step) * 10 + 0.5) / 10))
        else
          local list = Options.AvailableSounds()
          for i, snd in ipairs(list) do
            if snd[1] == s[item.key] then Options.Set(item.key, list[(i - 2) % #list + 1][1]); break end
          end
        end
        show()
      end)
      minus:SetPoint("TOPLEFT", 24, y)
      local plus = W.Button(fallback, ">", 24, function()
        if item.kind == "slider" then Options.Set(item.key, math.min(item.max, math.floor((s[item.key] + item.step) * 10 + 0.5) / 10))
        else
          local list = Options.AvailableSounds()
          local found = false
          for i, snd in ipairs(list) do
            if snd[1] == s[item.key] then Options.Set(item.key, list[i % #list + 1][1]); found = true; break end
          end
          if not found and list[1] then Options.Set(item.key, list[1][1]) end
        end
        show()
      end)
      plus:SetPoint("LEFT", minus, "RIGHT", 2, 0)
      value:SetPoint("LEFT", plus, "RIGHT", 8, 0)
      refreshers[#refreshers + 1] = show
      y = y - 26
    else
      local c = W.Check(fallback, item.label, function(self) Options.Set(item.key, self:GetChecked() and true or false) end)
      c:SetPoint("TOPLEFT", 24, y)
      refreshers[#refreshers + 1] = function() c:SetChecked(s[item.key]) end
      y = y - 24
    end
  end
  fallback:SetHeight(-y + 20)
  fallback:HookScript("OnShow", function() for _, r in ipairs(refreshers) do r() end end)
end

function Options.Open()
  if category and Settings and Settings.OpenToCategory then
    local ok = pcall(Settings.OpenToCategory, category.GetID and category:GetID() or category)
    if ok then return end
  end
  if not fallback then buildFallback() end
  fallback:Show()
end

function Options.Impl() return category and "Blizzard Settings" or "fallback window" end

ns.On("LOGIN", function()
  if not (Settings and Settings.RegisterVerticalLayoutCategory and Settings.RegisterAddOnSetting) then return end
  local ok, result = pcall(buildBlizzard)
  if ok then category = result else ns.Debug("Settings panel failed, using fallback:", result) end
end)
