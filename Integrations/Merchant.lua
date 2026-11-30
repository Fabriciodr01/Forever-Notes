-- Forever Notes - merchant reminder: when you open a vendor, check your open "To Buy" notes
-- against what the vendor sells ("This vendor sells Coarse Thread — from your note ...").
-- Item names can arrive a moment after the window opens, so it checks again on the first
-- MERCHANT_UPDATE. One reminder per vendor visit.
local _, ns = ...

local L, Util, Types = ns.L, ns.Util, ns.Types
local Notes = ns.Notes

local Merchant = {}
ns.Merchant = Merchant

local shownThisVisit = false

-- Names of everything this vendor sells (modern API first, classic fallback).
function Merchant.ItemNames()
  local names = {}
  local count = GetMerchantNumItems and GetMerchantNumItems() or 0
  for i = 1, count do
    local name
    if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
      local info = C_MerchantFrame.GetItemInfo(i)
      name = info and info.name
    elseif GetMerchantItemInfo then
      name = GetMerchantItemInfo(i)
    end
    if name and not ns.Location.IsSecret(name) then names[#names + 1] = name end
  end
  return names
end

-- names: optional list of item names (used by /fndev merchant); default = the open vendor's.
function Merchant.Check(names)
  if shownThisVisit or not ns.db.settings.merchantMatch then return end
  local matches = Notes.MatchItems(names or Merchant.ItemNames())
  if #matches == 0 then return end
  shownThisVisit = true
  local lines = {}
  for i = 1, math.min(3, #matches) do
    local m = matches[i]
    lines[i] = ("|T%s:14|t |cffffffff%s|r — %s"):format(Types.IconFor(m.note), Util.EscapeText(m.item),
      Util.EscapeText(Util.Utf8Truncate(Util.Trim(m.note.text):match("^[^\n]*"), 40)))
  end
  if #matches > 3 then lines[#lines + 1] = L.MORE_NOTES:format(#matches - 3) end
  ns.Toast.Push({
    style = "info", key = "merchant", icon = Types.Get("tobuy").icon,
    title = L.MERCHANT_TITLE,
    body = #matches == 1 and L.MERCHANT_ONE or L.MERCHANT_MANY:format(#matches),
    lines = lines,
    onOpen = function() ns.Editor.Open(matches[1].note.id) end,
  })
  ns.Fire("MERCHANT_MATCH", #matches)
end

ns.RegisterEvent("MERCHANT_SHOW", function() shownThisVisit = false; Merchant.Check() end)
ns.RegisterEvent("MERCHANT_UPDATE", function() Merchant.Check() end)
function Merchant.ResetVisit() shownThisVisit = false end
ns.RegisterEvent("MERCHANT_CLOSED", function() shownThisVisit = false end)
