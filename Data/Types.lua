-- Forever Notes - note types (with their game icons) and the curated pin icon list.
-- Adding a type is a one-line change in LIST. Icon paths are checked in game with /fndev icons.
local _, ns = ...

local L = ns.L
local Types = {}
ns.Types = Types

Types.DEFAULT = "general"

Types.LIST = {
  { key = "general",       label = L.TYPE_GENERAL,       icon = "Interface\\Icons\\INV_Misc_Note_01" },
  { key = "tobuy",         label = L.TYPE_TOBUY,         icon = "Interface\\Icons\\INV_Misc_Coin_01" },
  { key = "profession",    label = L.TYPE_PROFESSION,    icon = "Interface\\Icons\\Trade_BlackSmithing" },
  { key = "classtraining", label = L.TYPE_CLASSTRAINING, icon = "Interface\\Icons\\INV_Misc_Book_09" },
  { key = "quest",         label = L.TYPE_QUEST,         icon = "Interface\\GossipFrame\\AvailableQuestIcon" },
  { key = "npc",           label = L.TYPE_NPC,           icon = "Interface\\GossipFrame\\GossipGossipIcon" },
  { key = "rare",          label = L.TYPE_RARE,          icon = "Interface\\Icons\\INV_Misc_Head_Dragon_01" },
  { key = "gathering",     label = L.TYPE_GATHERING,     icon = "Interface\\Icons\\INV_Misc_Herb_01" },
}

Types.BY_KEY = {}
for _, t in ipairs(Types.LIST) do Types.BY_KEY[t.key] = t end

function Types.IsValid(key) return Types.BY_KEY[key] ~= nil end

-- Unknown keys (e.g. a type removed in a later version) fall back to General.
function Types.Get(key) return Types.BY_KEY[key] or Types.BY_KEY[Types.DEFAULT] end

-- The icon to show for a note: its own pin icon override, else its type's icon.
function Types.IconFor(note)
  return (note and note.icon) or Types.Get(note and note.type).icon
end

-- Pin icon choices for the editor grid (~16): the type icons plus a few extras.
Types.PIN_ICONS = {}
for _, t in ipairs(Types.LIST) do Types.PIN_ICONS[#Types.PIN_ICONS + 1] = t.icon end
for _, path in ipairs({
  "Interface\\Icons\\INV_Misc_Map_01",
  "Interface\\Icons\\INV_Pick_02",
  "Interface\\Icons\\INV_Misc_Bag_08",
  "Interface\\Icons\\INV_Misc_Key_03",
  "Interface\\Icons\\INV_Fishingpole_02",
  "Interface\\TargetingFrame\\UI-RaidTargetingIcon_1", -- star
  "Interface\\TargetingFrame\\UI-RaidTargetingIcon_2", -- circle
  "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8", -- skull
}) do Types.PIN_ICONS[#Types.PIN_ICONS + 1] = path end

-- Small UI icons. { atlas = modern Blizzard atlas (used when the client has it), file = fallback }.
-- All are checked in game by /fndev icons.
Types.UI_ICONS = {
  edit   = { file = "Interface\\FriendsFrame\\UI-FriendsFrame-Note" },
  delete = { atlas = "common-icon-redx", file = "Interface\\RaidFrame\\ReadyCheck-NotReady" },
  arrow  = { file = "Interface\\ChatFrame\\ChatFrameExpandArrow" }, -- points right; rotated for up/down
  plus   = { file = "Interface\\PaperDollInfoFrame\\Character-Plus" },
  map    = { file = "Interface\\Icons\\INV_Misc_Map_01" },
}
