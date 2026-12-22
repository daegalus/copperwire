local wow = dofile("tests/wow.lua")
local link = "|cff1eff00|Hitem:4576::::::12|h[Test of the Bear]|h|r"
local bonusLink = "|cff1eff00|Hitem:4576::::::::60::::1:1702|h[Test of the Bear]|h|r"
local craftedLink = "|cff1eff00|Hitem:4576::::::::60::::1:999|h[Test |A:Professions-ChatIcon-Quality-Tier3:17:17|a]|h|r"
local cageLink = "|cff0070dd|Hitem:82800:0:0:0:0:0:0:0:60|h[Pet Cage]|h|r"
local pet = "|cff0070dd|Hbattlepet:1234:1:3|h[Pet]|h|r"
local prices = {
    [2589] = 45, [100] = 0, [101] = 8, ["item:4576"] = 1200, [link] = 1200,
    [bonusLink] = 1200, [craftedLink] = 1200,
    [pet] = 600, ["battlepet:1234"] = 600, ["item:82800"] = 9999, [cageLink] = 9999,
}
local changed
AuctionMaster = { API = {
    GetLowestPrice = function(item) return prices[item] end,
    GetUsualPrice = function() error("median used as buyout") end,
    GetDataAge = function(item)
        if item == 101 then return nil end
        if prices[item] then return 600 end
    end,
    GetAvailableQuantity = function(item) return item == 2589 and 23 or nil end,
    AddDataChangeListener = function(fn)
        assert(not changed)
        changed = fn
        return true
    end,
} }
function C_Item.GetItemNameByID(item)
    if item == link or item == bonusLink then return "Test of the Bear" end
    if item == craftedLink then return "Test |A:Professions-ChatIcon-Quality-Tier3:17:17|a" end
    return "Test"
end

wow.load()
assert(SLASH_COPPERWIRE1 == "/copperwire" and SLASH_COPPERWIRE2 == nil)
for command in pairs(SlashCmdList) do assert(command == "COPPERWIRE") end
local manifest = assert(io.open("CopperWire/CopperWire.toc"))
local toc = manifest:read("*a")
manifest:close()
assert(toc:find("## Title: CopperWire", 1, true))
assert(toc:find([[## IconTexture: Interface\AddOns\CopperWire\Icon.tga]], 1, true))
local icon = assert(io.open("CopperWire/Icon.tga", "rb"))
local header = icon:read(18)
icon:close()
assert(header:byte(3) == 2 and header:byte(17) == 32, "Expected uncompressed 32-bit TGA")
assert(header:sub(13, 16) == string.char(128, 0, 128, 0), "Expected a 128 x 128 icon")
local a = Auctionator
local api, db = a.API.v1, a.Database
assert(a.IsCopperWire == true)
assert(not api.CreateShoppingList and not api.ConvertToSearchString and not api.MultiSearchAdvanced)
assert(not a.ShoppingLists and not AUC_SHOPPING_LISTS and not AUCTIONATOR_SHOPPING_LISTS)
assert(not a.State.Loaded and not a.State.CurrentRealm and not AUCTIONATOR_PRICE_DATABASE)
assert(api.GetAuctionPriceByItemID("Test", 2589) == 45)
assert(api.GetAuctionPriceByItemID("Test", 4576) == 1200)
assert(api.GetAuctionPriceByItemLink("Test", link) == 1200)
assert(not api.IsAuctionDataExactByItemLink("Test", link))
assert(not api.IsAuctionDataExactByItemLink("Test", bonusLink))
assert(api.IsAuctionDataExactByItemLink("Test", craftedLink))
assert(api.IsAuctionDataExactByItemID("Test", 4576))
-- Uncached suffix and bonus-ID links must not fail open as exact.
local cachedName = C_Item.GetItemNameByID
C_Item.GetItemNameByID = function() return nil end
assert(not api.IsAuctionDataExactByItemLink("Test", link))
assert(not api.IsAuctionDataExactByItemLink("Test", bonusLink))
assert(api.IsAuctionDataExactByItemLink("Test", "item:4576"))
C_Item.GetItemNameByID = cachedName
assert(api.GetAuctionPriceByItemID("Test", 82800) == nil)
assert(api.GetAuctionPriceByItemLink("Test", "item:82800") == nil)
assert(api.GetAuctionPriceByItemLink("Test", cageLink) == nil)
assert(api.GetAuctionPriceByItemLink("Test", pet) == 600)
assert(api.IsAuctionDataExactByItemLink("Test", pet))
assert(api.GetAuctionPriceByItemID("Test", 100) == nil)
assert(api.GetAuctionPriceByItemID("Test", 999) == nil)
assert(api.GetAuctionAgeByItemID("Test", 999) == nil)
assert(api.GetAuctionAgeByItemID("Test", 101) == nil)
assert(not api.IsAuctionDataExactByItemID("Test", 999))
assert(not pcall(api.GetAuctionPriceByItemID, "", 2589))
assert(not pcall(api.GetAuctionPriceByItemID, "Test", "2589"))
assert(not pcall(api.GetAuctionPriceByItemLink, "Test", 2589))
assert(not pcall(api.RegisterForDBUpdate, "Test", nil))

-- Cross Auctionator's scan-day boundary by five minutes in any timezone.
wow.now = a.Constants.SCAN_DAY_0 + 2200 * 86400 + 300
assert(api.GetAuctionAgeByItemID("Test", 2589) == 1)
assert(api.GetAuctionAgeByItemLink("Test", link) == 1)
assert(db:GetFirstPrice({ "gr:4576:12", "4576" }) == 1200)
assert(a.Utilities.BasicDBKeyFromLink(pet) == "p:1234")
assert(a.Utilities.BasicDBKeyFromLink("item:2589") == "2589")
a.Utilities.DBKeyFromLink(link, function(keys) assert(db:GetFirstPrice(keys) == 1200) end)
a.Utilities.DBKeyFromLink("bad link", function(keys) assert(#keys == 0) end)
assert(db:GetPrice("p:1234") == 600)
assert(db:GetPrice("g:4576:9") == nil)
assert(db:GetPriceAge("2589") == 1)
assert(#db:GetPriceHistory("999") == 0)
assert(#db:GetPriceHistory("101") == 0)
local history = db:GetPriceHistory("2589")
assert(#history == 1 and history[1].rawDay == 2199)
assert(history[1].date == date("%Y-%m-%d", wow.now - 600))
assert(history[1].minSeen == 45 and history[1].available == 23)

local updates, events, failures = 0, 0, 0
local processed = a.IncrementalScan.Events.PricesProcessed
local listener = { ReceiveEvent = function(_, event)
    assert(event == "incremental_prices_processed")
    events = events + 1
end }
-- Invalid EventBus arguments are ignored without throwing.
assert(a.EventBus:Register(nil, { processed }) == a.EventBus)
assert(a.EventBus:Register({}, { processed }) == a.EventBus)
assert(a.EventBus:Register(listener, nil) == a.EventBus)
assert(a.EventBus:Unregister(listener, nil) == a.EventBus)
assert(a.EventBus:Unregister(nil, { processed }) == a.EventBus)
-- Readers that register after the snapshot arrives must not record a new scan.
local earlyPrice
api.RegisterForDBUpdate("Early", function() earlyPrice = api.GetAuctionPriceByItemID("Early", 2589) end)
wow.fire("ADDON_LOADED", "AuctionMasterData_EU")
assert(earlyPrice == nil)
a.EventBus:Register(listener, { processed })
api.RegisterForDBUpdate("Test", function()
    updates = updates + 1
    assert(api.GetAuctionPriceByItemID("Test", 2589) == prices[2589])
end)
wow.login()
assert(earlyPrice == 45 and updates == 0 and events == 0)
assert(a.State.Loaded and a.State.CurrentRealm == "PvE Alliance")
assert(not a.State.FullScanFrameRef and not a.State.IncrementalScanFrameRef)
local rows = AUCTIONATOR_PRICE_DATABASE[a.State.CurrentRealm]
assert(rows == db.db and rows["2589"].m == 45)
assert(rows["2589"].h["2199"] == 45 and rows["2589"].a["2199"] == 23)
rows["2589"].m = 0
assert(rows["2589"].m == 45)
prices[2589] = 53
changed()
assert(events == 1 and updates == 1 and rows["2589"].m == 53)
-- Auctionator dispatches to everyone subscribed at the start of the event.
local mutualFired = 0
local peerA, peerB
peerA = { ReceiveEvent = function()
    mutualFired = mutualFired + 1
    a.EventBus:Unregister(peerB, { processed })
end }
peerB = { ReceiveEvent = function()
    mutualFired = mutualFired + 1
    a.EventBus:Unregister(peerA, { processed })
end }
a.EventBus:Register(peerA, { processed })
a.EventBus:Register(peerB, { processed })
a.EventBus:Unregister(listener, { processed })
function geterrorhandler()
    return function() failures = failures + 1 end
end
api.RegisterForDBUpdate("Broken", function() error("consumer failed") end)
prices[2589] = nil
changed()
assert(events == 1 and updates == 2 and failures == 1 and mutualFired == 2 and rows["2589"] == nil)
changed()
assert(mutualFired == 2)

local originalPrint, message = print
function print(...) message = table.concat({ ... }, " ") end
function GetMoneyString(price) return price .. "c" end
SlashCmdList.COPPERWIRE(" 4576 ")
assert(message:find("1200c each"))
assert(message:find(date("%Y-%m-%d %H:%M", time() - 600), 1, true))
SlashCmdList.COPPERWIRE("101")
assert(message:find("age unknown"))
SlashCmdList.COPPERWIRE(pet)
assert(message:find("600c each"))
SlashCmdList.COPPERWIRE("2589")
assert(message:find("no known buyout"))
SlashCmdList.COPPERWIRE("")
assert(message:find("/copperwire"))
SlashCmdList.COPPERWIRE(nil)
assert(message:find("/copperwire"))
print = originalPrint

function C_GameRules.IsGameRuleActive(rule)
    assert(rule ~= nil, "Must not query nil game rule")
    return rule <= 2
end
function UnitFactionGroup() return "Horde" end
assert(a.Variables.GetConnectedRealmRoot() == "RPPvP Horde")
local savedRules = Enum.GameRule
Enum.GameRule = {}
assert(a.Variables.GetConnectedRealmRoot() == "PvE Horde")
Enum.GameRule = savedRules
function RegionalUniqueNamesEnabled() return false end
local connected = { "West", "East" }
function GetAutoCompleteRealms() return connected end
assert(a.Variables.GetConnectedRealmRoot() == "East Horde")
assert(connected[1] == "West" and connected[2] == "East")
function GetAutoCompleteRealms() return nil end
function GetNormalizedRealmName() return "Fallback" end
assert(a.Variables.GetConnectedRealmRoot() == "Fallback Horde")

-- A pre-existing provider and its database must survive an attempted load.
Auctionator, AUCTIONATOR_PRICE_DATABASE = {}, {}
local existing, oldDB = Auctionator, AUCTIONATOR_PRICE_DATABASE
wow.load()
wow.login()
assert(Auctionator == existing and not existing.IsCopperWire and AUCTIONATOR_PRICE_DATABASE == oldDB)
print("Price, age, database, callback and conflict checks passed.")
