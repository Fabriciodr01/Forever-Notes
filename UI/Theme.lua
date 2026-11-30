-- Forever Notes - look & feel: one color palette, safe use of Blizzard atlases/templates (each is
-- checked first, with a flat fallback), and small animation helpers. All motion can be turned
-- off with settings.animations = false.
local _, ns = ...

local Theme = {}
ns.Theme = Theme

Theme.C = {
  window    = { 0.055, 0.055, 0.07, 0.97 },
  inset     = { 0, 0, 0, 0.35 },
  input     = { 0, 0, 0, 0.55 },
  inputLine = { 1, 1, 1, 0.14 },
  focus     = { 1, 0.82, 0, 0.9 },
  header    = { 1, 0.82, 0, 0.14 },   -- current-zone header tint
  headerDim = { 1, 1, 1, 0.05 },
  hover     = { 1, 1, 1, 0.07 },
  stripe    = { 1, 1, 1, 0.025 },
  gold      = { 1, 0.82, 0 },
  text      = { 0.93, 0.93, 0.93 },
  dim       = { 0.62, 0.62, 0.65 },
  faint     = { 0.45, 0.45, 0.48 },
  info      = { 0.35, 0.7, 1 },
  warn      = { 1, 0.55, 0.1 },
  good      = { 0.45, 0.85, 0.45 },
  danger    = { 0.9, 0.3, 0.25 },
}

-- Atlases/templates we would like to use. /fndev api lists which ones exist on Forever.
Theme.ATLASES = {
  "checkbox-minimal", "checkmark-minimal", "common-search-magnifyingglass",
  "Options_List_Hover", "Options_List_Active", "common-icon-checkmark", "common-icon-redx",
}
Theme.TEMPLATES = { "ButtonFrameTemplate", "PortraitFrameTemplate", "WowStyle1DropdownTemplate" }

function Theme.HasAtlas(name)
  return C_Texture ~= nil and C_Texture.GetAtlasInfo ~= nil and C_Texture.GetAtlasInfo(name) ~= nil
end

function Theme.HasTemplate(name)
  return C_XMLUtil ~= nil and C_XMLUtil.GetTemplateInfo ~= nil and C_XMLUtil.GetTemplateInfo(name) ~= nil
end

function Theme.Color(tex, c) tex:SetColorTexture(c[1], c[2], c[3], c[4] or 1) end
function Theme.TextColor(fs, c) fs:SetTextColor(c[1], c[2], c[3], c[4] or 1) end

-- A full-size color fill behind a frame's content.
function Theme.Fill(frame, c, layer)
  local t = frame:CreateTexture(nil, layer or "BACKGROUND")
  t:SetAllPoints()
  Theme.Color(t, c)
  return t
end

-- 1-pixel border made of four lines. Returns a setter: border(colorTable).
function Theme.Border(frame, c)
  local lines = {}
  for i, spec in ipairs({ { "TOPLEFT", "TOPRIGHT", nil, 1 }, { "BOTTOMLEFT", "BOTTOMRIGHT", nil, 1 },
                          { "TOPLEFT", "BOTTOMLEFT", 1, nil }, { "TOPRIGHT", "BOTTOMRIGHT", 1, nil } }) do
    local t = frame:CreateTexture(nil, "BORDER")
    t:SetPoint(spec[1]); t:SetPoint(spec[2])
    if spec[3] then t:SetWidth(1) else t:SetHeight(1) end
    lines[i] = t
  end
  local function set(col) for _, t in ipairs(lines) do Theme.Color(t, col) end end
  set(c)
  return set
end

-- Horizontal fade (left color -> right color), e.g. for headers.
function Theme.Gradient(tex, left, right)
  tex:SetColorTexture(1, 1, 1, 1)
  if tex.SetGradient and CreateColor then
    tex:SetGradient("HORIZONTAL", CreateColor(left[1], left[2], left[3], left[4] or 1),
      CreateColor(right[1], right[2], right[3], right[4] or 1))
  else
    Theme.Color(tex, left)
  end
end

-- Set an icon spec ({ atlas, file } or a plain path) on a texture: atlas when available.
function Theme.SetIcon(tex, spec)
  if type(spec) == "table" then
    if spec.atlas and Theme.HasAtlas(spec.atlas) then tex:SetAtlas(spec.atlas) else tex:SetTexture(spec.file) end
  else
    tex:SetTexture(spec)
  end
end

-- A round icon (masked to a circle).
function Theme.RoundIcon(frame, size, layer)
  local icon = frame:CreateTexture(nil, layer or "ARTWORK")
  icon:SetSize(size, size)
  local mask = frame:CreateMaskTexture()
  mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
  mask:SetAllPoints(icon)
  icon:AddMaskTexture(mask)
  return icon
end

-- Animation helpers --------------------------------------------------------------------------
function Theme.Motion() return not (ns.db and ns.db.settings.animations == false) end

-- Run fn(progress 0..1) every frame for `duration` seconds, then onDone(). Returns a handle with
-- :Cancel(). Uses one shared driver frame.
local driver, tweens = nil, {}
local function ease(t) return 1 - (1 - t) * (1 - t) end -- ease-out
function Theme.Tween(duration, fn, onDone)
  local tw = { d = duration, t = 0, fn = fn, done = onDone }
  function tw.Cancel() tw.dead = true end
  if not Theme.Motion() or duration <= 0 then
    fn(1)
    if onDone then onDone() end
    tw.dead = true
    return tw
  end
  if not driver then
    driver = CreateFrame("Frame")
    driver:SetScript("OnUpdate", function(_, dt)
      for i = #tweens, 1, -1 do
        local w = tweens[i]
        if w.dead then table.remove(tweens, i)
        else
          w.t = w.t + dt
          local p = math.min(1, w.t / w.d)
          w.fn(ease(p))
          if p >= 1 then
            w.dead = true
            table.remove(tweens, i)
            if w.done then w.done() end
          end
        end
      end
    end)
  end
  tweens[#tweens + 1] = tw
  return tw
end

-- Fade + slight scale (and optional slide) when a frame appears. Call from OnShow.
function Theme.AppearAnim(frame, opts)
  opts = opts or {}
  if not Theme.Motion() then frame:SetAlpha(1); return end
  local ag = frame.fnAppear
  if not ag then
    ag = frame:CreateAnimationGroup()
    local a = ag:CreateAnimation("Alpha")
    a:SetFromAlpha(0); a:SetToAlpha(1); a:SetDuration(opts.duration or 0.18); a:SetSmoothing("OUT")
    if opts.scale then
      local s = ag:CreateAnimation("Scale")
      s:SetScaleFrom(opts.scale, opts.scale); s:SetScaleTo(1, 1)
      s:SetDuration(opts.duration or 0.18); s:SetSmoothing("OUT")
    end
    if opts.slideX or opts.slideY then
      -- Translations don't move the real frame: jump to the offset instantly (order 1), then
      -- slide back by the same amount (order 2), ending exactly where the frame really is.
      local dx, dy = opts.slideX or 0, opts.slideY or 0
      local jump = ag:CreateAnimation("Translation")
      jump:SetOffset(dx, dy); jump:SetDuration(0); jump:SetOrder(1)
      local back = ag:CreateAnimation("Translation")
      back:SetOffset(-dx, -dy); back:SetDuration(opts.duration or 0.25); back:SetSmoothing("OUT"); back:SetOrder(2)
      for _, anim in ipairs({ ag:GetAnimations() }) do
        if anim:GetObjectType() ~= "Translation" then anim:SetOrder(2) end
      end
    end
    ag:SetToFinalAlpha(true)
    frame.fnAppear = ag
  end
  frame:SetAlpha(0)
  ag:Stop()
  ag:Play()
end

-- Fade a frame out, then hide it (and call onDone).
function Theme.Disappear(frame, onDone, duration)
  if not Theme.Motion() or not frame:IsShown() then
    frame:Hide()
    if onDone then onDone() end
    return
  end
  local from = frame:GetAlpha()
  Theme.Tween(duration or 0.15, function(p) frame:SetAlpha(from * (1 - p)) end, function()
    frame:Hide()
    frame:SetAlpha(1)
    if onDone then onDone() end
  end)
end

-- Quick scale "pop" (e.g. a badge whose number changed): 1 -> 1.25 -> 1.
function Theme.Pop(frame, amount)
  if not Theme.Motion() then return end
  local ag = frame.fnPop
  if not ag then
    ag = frame:CreateAnimationGroup()
    local up = ag:CreateAnimation("Scale")
    up:SetScaleFrom(1, 1); up:SetScaleTo(amount or 1.25, amount or 1.25); up:SetDuration(0.1); up:SetOrder(1)
    local down = ag:CreateAnimation("Scale")
    down:SetScaleFrom(amount or 1.25, amount or 1.25); down:SetScaleTo(1, 1); down:SetDuration(0.16); down:SetOrder(2)
    frame.fnPop = ag
  end
  ag:Stop()
  ag:Play()
end

-- Pulse a texture's alpha (glow) `times` times.
function Theme.Pulse(tex, times, peak)
  if not Theme.Motion() then return end
  local ag = tex.fnPulse
  if not ag then
    ag = tex:CreateAnimationGroup()
    local a = ag:CreateAnimation("Alpha")
    a:SetFromAlpha(0); a:SetToAlpha(peak or 0.9); a:SetDuration(0.45); a:SetSmoothing("IN_OUT")
    ag:SetLooping("BOUNCE")
    tex.fnPulse = ag
  end
  local loops = 0
  ag:SetScript("OnLoop", function(self)
    loops = loops + 1
    if loops >= (times or 3) * 2 then self:Stop(); tex:SetAlpha(0) end
  end)
  tex:Show()
  ag:Stop()
  ag:Play()
end

-- Flash a texture once (alpha up then fade), e.g. "new note" highlight.
function Theme.Flash(tex, peak, duration)
  if not Theme.Motion() then return end
  tex:Show()
  Theme.Tween(duration or 1.0, function(p)
    local a = p < 0.15 and (p / 0.15) or (1 - (p - 0.15) / 0.85)
    tex:SetAlpha((peak or 0.5) * a)
  end, function() tex:SetAlpha(0) end)
end
