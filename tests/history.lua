local DAY = 86400
local prices = { [10] = 125, ["item:15"] = 300, [20] = 12, [22] = 80, ["battlepet:42"] = 3 }
local age, calls, changed = 60, 0
AuctionMaster = { API = {
    GetLowestPrice = function(item) return prices[item] end,
    GetDataAge = function() return age end,
    GetAvailableQuantity = function() return 7 end,
    GetUsualPrice = function(item)
        calls = calls + 1
        if item == 10 then return 100 end
        if item == "item:15" then return 200 end
    end,
    AddDataChangeListener = function(fn) changed = fn return true end,
} }
local items = { ["22"] = {}, ["51:l74"] = {}, ["82800:p42"] = {}, ["99:unknown"] = {} }
AuctionMasterDB = { factions = {
    ["Alliance-15"] = { items = { version = 1, data = items } },
    ["Horde-15"] = { items = { version = 1, data = { ["88"] = {} } } },
    ["Alliance-14"] = { items = { version = 1, data = { ["89"] = {} } } },
} }

-- IDs 10, 15, 20. First day's midpoint is in the current scan day.
local fixture = "A,0,-A,,A,0\n5,1,2,3\n5,0,0,0"
local function login(data, encoded, offset)
    local wow = dofile("tests/wow.lua")
    C_GameRules.GetCurrentGameModeRecordID = function() return 15 end
    Auctionator, AUCTIONATOR_PRICE_DATABASE = nil, nil
    wow.load()
    wow.now = Auctionator.Constants.SCAN_DAY_0 + 2400 * DAY + 18 * 3600
    if data then
        AuctionMasterData = data
        wow.fire("ADDON_LOADED", "AuctionMasterData_EU")
        AuctionMasterData = nil
        -- Only AuctionMaster chooses a house, after the load event returns.
        data.day0 = wow.now - DAY - (offset or 0)
        data.history = encoded
    end
    wow.login()
    return wow, Auctionator.Database
end

local wow, db = login({ version = 2, region = "eu" }, fixture)
assert(#db:GetPriceHistory("10") == 1 and not rawget(db.db, "10"))
local originalPrint, message = print
function print(text) message = text end
SlashCmdList.COPPERWIRE(" HISTORY   ON ")
assert(CopperWireHistory and not CopperWireLoadAlias and message:find("/reload"))
assert(#db:GetPriceHistory("10") == 1 and calls == 0)

wow, db = login({ version = 2, region = "eu" }, fixture)
SlashCmdList.COPPERWIRE("history")
assert(message:find("history is on"))
local keys = {}
for key in pairs(db.db) do keys[key] = true end
assert(keys["10"] and keys["15"] and keys["20"] and keys["22"] and keys["51"])
assert(not keys["82800"] and not keys["88"] and not keys["89"] and not keys["99"])
assert(calls == 0 and db.db["10"].m == 125 and calls == 0)
local rows = db:GetPriceHistory("10")
assert(#rows == 4 and rows[1].rawDay == 2400 and rows[1].available == 7)
assert(rows[1].minSeen == 125 and not rows[1].isMedian)
assert(rows[2].rawDay == 2399 and rows[2].minSeen == 90 and rows[2].maxSeen == 90)
assert(rows[2].isMedian and rows[2].available == nil)
assert(rows[3].rawDay == 2397 and rows[3].minSeen == 110 and rows[4].minSeen == 100)
assert(rows[3].date == date("%Y-%m-%d", wow.now - 3.5 * DAY))
assert(db:GetPriceHistory(15)[2].minSeen == 204)
assert(#db:GetPriceHistory(20) == 1 and #db:GetPriceHistory("p:42") == 1)
assert(#db:GetPriceHistory("82800") == 0 and #db:GetPriceHistory("g:10:1") == 0)
local realm = AUCTIONATOR_PRICE_DATABASE[Auctionator.State.CurrentRealm]
assert(realm["10"].h["2399"] == 90 and db.db["10"].a["2399"] == nil)
local held = db.db["10"]
held.m, held.h["2399"], rows[2].minSeen = 1, 2, 3
assert(held.m == 125 and held.h["2399"] == 90 and db:GetPriceHistory("10")[2].minSeen == 90)

age = 3 * DAY
rows = db:GetPriceHistory("10")
assert(#rows == 2 and rows[1].rawDay == 2397 and rows[2].rawDay == 2396)
age = nil
assert(#db:GetPriceHistory("10") == 0 and next(held.h) == nil)
age = 0
prices[10] = nil
items["23"], items["22"] = {}, nil
changed()
assert(not rawget(db.db, "22") and rawget(db.db, "23"))
assert(not held.m and not next(held.h) and not realm["10"] and #db:GetPriceHistory(10) == 0)
prices[10] = 130
changed()
assert(held.m == 130 and #db:GetPriceHistory(10) == 4)
wow.now = wow.now + 14 * DAY + 1
assert(#db:GetPriceHistory(10) == 1 and not rawget(db.db, "10") and rawget(db.db, "23"))

local function fallback(data, encoded, offset)
    local _, database = login(data, encoded, offset)
    assert(database:GetPrice(10) == 130 and #database:GetPriceHistory(10) == 1)
end
fallback(nil)
fallback({ version = 3, region = "eu" }, fixture)
fallback({ version = 2, region = "us" }, fixture)
fallback({ version = 2, region = "eu", history = "merged" }, fixture)
fallback({ version = 2, region = "eu" }, fixture, 15 * DAY)
fallback({ version = 2, region = "eu" }, fixture, -DAY)
for _, bad in ipairs({ "", "A,1,2", "A,1,2,3,!", "A,0,0,0\n!,1", "A" .. string.rep(",0", 31) }) do
    fallback({ version = 2, region = "eu" }, bad)
end
AuctionMaster.API.GetUsualPrice = nil
fallback({ version = 2, region = "eu" }, fixture)
SlashCmdList.COPPERWIRE("history off")
assert(CopperWireHistory == false and message:find("/reload"))
fallback({ version = 2, region = "eu" }, fixture)
assert(not rawget(Auctionator.Database.db, "23"))
print = originalPrint
print("History, catalog, expiry, live price priority and opt-in checks passed.")
