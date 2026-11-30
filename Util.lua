-- Forever Notes - small pure helpers (no WoW API calls, so they run in the offline tests).
local _, ns = ...

local Util = {}
ns.Util = Util

-- Strip leading/trailing whitespace. Non-strings become "".
function Util.Trim(s)
  if type(s) ~= "string" then return "" end
  return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

-- Make user text safe to show in chat / FontStrings: "|" starts WoW escape codes
-- (colors, links, textures), so every "|" is doubled to display literally.
function Util.EscapeText(s)
  if type(s) ~= "string" then return "" end
  return (s:gsub("|", "||"))
end

function Util.DeepCopy(v, seen)
  if type(v) ~= "table" then return v end
  seen = seen or {}
  if seen[v] then return seen[v] end
  local copy = {}
  seen[v] = copy
  for k, val in pairs(v) do copy[Util.DeepCopy(k, seen)] = Util.DeepCopy(val, seen) end
  return copy
end

-- Fill missing keys in `target` from `defaults` (recursively for sub-tables).
-- Existing values are kept, even if their type differs from the default, except that a
-- non-table value where the default is a table gets replaced (it would break code otherwise).
function Util.MergeDefaults(target, defaults)
  if type(target) ~= "table" then target = {} end
  for k, def in pairs(defaults) do
    local cur = target[k]
    if type(def) == "table" then
      if type(cur) ~= "table" then cur = {} end
      target[k] = Util.MergeDefaults(cur, def)
    elseif cur == nil then
      target[k] = def
    end
  end
  return target
end

-- Empty a table in place (keeps references valid). Same as WoW's wipe(), but available offline.
function Util.Wipe(t)
  for k in pairs(t) do t[k] = nil end
  return t
end

function Util.CountKeys(t)
  local n = 0
  if type(t) == "table" then for _ in pairs(t) do n = n + 1 end end
  return n
end

-- Current Unix time. WoW has time(); plain Lua (offline tests) has os.time().
local clock = time or (os and os.time)
function Util.Now() return clock() end

-- Tags from "a, B ,a" or { "a", "B" } -> { "a", "b" }: trimmed, lower-cased, no duplicates, no empties.
function Util.NormalizeTags(input)
  local list = {}
  if type(input) == "string" then
    for part in input:gmatch("[^,]+") do list[#list + 1] = part end
  elseif type(input) == "table" then
    list = input
  end
  local out, seen = {}, {}
  for _, t in ipairs(list) do
    t = Util.Trim(t):lower()
    if t ~= "" and not seen[t] then seen[t] = true; out[#out + 1] = t end
  end
  return out
end

-- NPC id from a GUID like "Creature-0-1234-0-12-299-0000ABCDEF" -> 299. Players/items -> nil.
function Util.NpcIDFromGUID(guid)
  if type(guid) ~= "string" then return nil end
  local kind, id = guid:match("^(%a+)%-%d+%-%d+%-%d+%-%d+%-(%d+)%-")
  if kind == "Creature" or kind == "Vehicle" then return tonumber(id) end
  return nil
end

-- UTF-8 aware length / truncation (accented letters like "ç" or "ã" are 2 bytes but 1 letter).
-- Continuation bytes are 0x80-0xBF; every other byte starts a new character.
function Util.Utf8Len(s)
  local n = 0
  for i = 1, #s do
    local b = s:byte(i)
    if b < 0x80 or b > 0xBF then n = n + 1 end
  end
  return n
end

function Util.Utf8Truncate(s, maxChars)
  local count = 0
  for i = 1, #s do
    local b = s:byte(i)
    if b < 0x80 or b > 0xBF then
      count = count + 1
      if count > maxChars then return s:sub(1, i - 1) end
    end
  end
  return s
end

-- Fold text for searching: lower-case and strip accents from Latin letters (À-ÿ), so
-- "elwyn", "Élwynn" and "ELWYNN" all match "Elwynn Forest".
local FOLD_UPPER = "aaaaaaaceeeeiiiidnooooo*ouuuuyts" -- U+00C0 .. U+00DF
local FOLD_LOWER = "aaaaaaaceeeeiiiidnooooo/ouuuuyty" -- U+00E0 .. U+00FF
function Util.Fold(s)
  if type(s) ~= "string" then return "" end
  return (s:lower():gsub("\195([\128-\191])", function(c)
    local i = c:byte() - 127 -- 1..64
    if i <= 32 then return FOLD_UPPER:sub(i, i) end
    return FOLD_LOWER:sub(i - 32, i - 32)
  end))
end
