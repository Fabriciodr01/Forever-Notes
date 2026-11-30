-- Forever Notes - spells that take you out of the zone (for the "you still have things to do
-- here" warning). Matched by spell ID, plus English name patterns as a fallback for the many
-- hearthstone toys. Add IDs here if a Forever-specific teleport is missing.
local _, ns = ...

local Teleports = {}
ns.Teleports = Teleports

Teleports.IDS = {
  [8690] = true,   -- Hearthstone
  [556] = true,    -- Astral Recall (shaman)
  [18960] = true,  -- Teleport: Moonglade (druid)
  -- Mage teleports
  [3561] = true, [3562] = true, [3563] = true, [3565] = true, [3566] = true, [3567] = true,
  [32271] = true, [32272] = true, [33690] = true, [35715] = true, [49358] = true, [49359] = true,
  [53140] = true,
  -- Mage portals
  [10059] = true, [11416] = true, [11417] = true, [11418] = true, [11419] = true, [11420] = true,
  [32266] = true, [32267] = true, [33691] = true, [35717] = true, [49360] = true, [49361] = true,
  [53142] = true,
  -- Hearthstone-like items/toys
  [110560] = true, -- Garrison Hearthstone
  [140192] = true, -- Dalaran Hearthstone
}

-- English names only (other client languages rely on the IDs above).
Teleports.NAME_PATTERNS = { "hearthstone", "^teleport", "^portal", "astral recall", "^recall" }

-- Pure: is this cast a way out of the zone?
function Teleports.IsTeleport(spellID, name)
  if spellID and Teleports.IDS[spellID] then return true end
  if type(name) == "string" then
    local n = name:lower()
    for _, p in ipairs(Teleports.NAME_PATTERNS) do if n:find(p) then return true end end
  end
  return false
end
