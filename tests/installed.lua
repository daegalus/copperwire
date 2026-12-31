-- Optional integration check. Run from the project root and point at a trusted
-- AddOns directory. Only an in-memory test account is used.
local root = assert(arg[1], "Pass the path to _forever_/Interface/AddOns") .. "/"
local wow = dofile("tests/wow.lua")
local function noop() end
local function no() return false end
local unpackList = table.unpack or unpack
function strsplit(delimiter, text)
    local parts = {}
    for field in (text .. delimiter):gmatch("([^" .. delimiter .. "]*)" .. delimiter) do
        parts[#parts + 1] = field
    end
    return unpackList(parts)
end
function wipe(t) for k in pairs(t) do t[k] = nil end end
function GetCurrentRegionName() return "EU" end
function C_GameRules.GetCurrentGameModeRecordID() return 15 end
function GetTime() return wow.now end
debugprofilestop = GetTime
Enum.ItemClass = { Weapon = 2, Armor = 4 }
function C_Item.GetItemInfoInstant(id)
    return id, nil, nil, nil, nil, id == 4576 and 2 or 7
end
function C_Item.GetDetailedItemLevelInfo() return 74 end
local pending = {}
C_Timer = { After = function(_, fn) pending[#pending + 1] = fn end }
local function flush()
    local batch = pending
    pending = {}
    for _, fn in ipairs(batch) do fn() end
end
local snapshotTime
C_AddOns = { LoadAddOn = function(name)
    assert(name == "AuctionMasterData_EU")
    dofile(root .. name .. "/Data.lua")
    wow.now = AuctionMasterData.built + 60
    wow.fire("ADDON_LOADED", name)
    return true
end }
local am = {
    Client = { IsForever = function() return true end },
    Settings = { Define = noop },
    DebugLog = { IsEnabled = no, Log = noop },
    AuctionHouse = { IsNeutral = no },
}
for _, file in ipairs({
    "core/Database", "core/Events", "scan/ItemDbKey", "scan/ItemStore",
    "scan/Scan", "scan/MarketData", "api/API",
}) do
    assert(loadfile(root .. "AuctionMaster/src/" .. file .. ".lua"))("AuctionMaster", am)
end
am.Database.Init()
CopperWireHistory = true
wow.load()
local api = Auctionator.API.v1
local function price() return api.GetAuctionPriceByItemID("Test", 2589) end
assert(price() == nil)
local earlyPrice, loginPrice
local loginUpdates = 0
api.RegisterForDBUpdate("Early", function() earlyPrice = price() end)
local lateSubscriber = CreateFrame("Frame")
lateSubscriber:RegisterEvent("PLAYER_LOGIN")
lateSubscriber:SetScript("OnEvent", function()
    loginPrice = price()
    api.RegisterForDBUpdate("LateLogin", function() loginUpdates = loginUpdates + 1 end)
end)
wow.login()
flush()
local linen = am.MarketData.Get("2589")
local regional = assert(linen.price)
snapshotTime = linen.time
wow.now = snapshotTime + 60
assert(earlyPrice == regional and loginPrice == regional)
assert(loginUpdates == 0, "Loading a snapshot must not look like a new scan to login subscribers")
assert(price() == regional and api.GetAuctionPriceByItemLink("Test", "item:2589") == regional)
assert(api.GetAuctionPriceByItemLink("Test", "item:82800") == nil)
local db = Auctionator.Database
local live = AUCTIONATOR_PRICE_DATABASE[Auctionator.State.CurrentRealm]
local rows = db:GetPriceHistory("2589")
assert(rows[1].available == linen.count and rows[1].minSeen == regional)
assert(rawget(db.db, "2589") and db.db["2589"].m == regional)
local native = assert(am.MarketData.GetHistory("2589"))
local count = 1
for i = #native.days, 1, -1 do
    local point = native.days[i]
    local day = math.floor((point.time - Auctionator.Constants.SCAN_DAY_0) / 86400)
    if point.price and day < rows[1].rawDay then
        count = count + 1
        local row = rows[count]
        assert(row and row.rawDay == day and row.minSeen == point.price and row.isMedian)
        assert(row.maxSeen == point.price and row.available == nil)
    end
end
assert(count == #rows and count > 1)
print("EU history matches AuctionMaster for Linen Cloth, historical days", count - 1)
print("EU companion only, Linen Cloth per unit (copper)", regional)

-- A user with automatic updates disabled can have an installed but old
-- companion. AuctionMaster expires its current listings after two days.
wow.now = snapshotTime + 2 * 86400 + 1
assert(price() == nil and api.GetAuctionAgeByItemID("Test", 2589) == nil)
assert(#db:GetPriceHistory("2589") == 0)

local updates = 0
api.RegisterForDBUpdate("Test", function() updates = updates + 1 end)
local function scan(at, rows)
    wow.now = at
    am.ItemStore.Replace(rows)
    -- Scan.lua records the successful scan's start after storing its rows.
    am.Database.GetFactionObject("scan").lastSuccess = at
    wow.now = math.max(at, snapshotTime + 60)
    flush()
end

local unit = regional + 1
scan(snapshotTime - 300, { { itemDbKey = "2589", count = 10, price = 10 * unit } })
assert(price() == regional and updates == 1 and loginUpdates == 1)
assert(am.API.GetDataAge(2589) == 60)

-- A search can outrank the snapshot even when the last full scan predates
-- it. Both an exact tie and a more expensive fresh result favor local data.
wow.now = snapshotTime
am.ItemStore.UpdateItem("2589", { { count = 1, price = unit } })
flush()
assert(price() == unit and updates == 2)
wow.now = snapshotTime + 60
am.ItemStore.UpdateItem("2589", { { count = 2, price = 2 * (unit + 1) } })
flush()
assert(price() == unit + 1 and updates == 3)
assert(Auctionator.Database.db["2589"].m == unit + 1)
assert(Auctionator.Database:GetPriceHistory("2589")[1].available == 2)

-- The full scan succeeded but did not list this item. An older regional
-- auction must not reappear simply because the local row is now absent.
scan(snapshotTime + 900, { { itemDbKey = "4576:l74", count = 1, price = 5000 } })
assert(price() == nil and updates == 4)
assert(live["2589"] == nil and not db.db["2589"].m)
assert(#db:GetPriceHistory("2589") == 0)

scan(snapshotTime + 1800, {
    { itemDbKey = "2589", count = 10, price = 10 * unit },
    { itemDbKey = "2589", count = 4, price = 8 * unit },
    { itemDbKey = "4576:l74", count = 1, price = 5000 },
})
assert(price() == unit and updates == 5)
assert(am.API.GetDataAge(2589) == 0)
assert(Auctionator.Database:GetPriceHistory("2589")[1].available == 14)
assert(api.GetAuctionPriceByItemID("Test", 4576) == 5000)
assert(api.GetAuctionPriceByItemLink("Test", "item:4576") == 5000)
am.ItemStore.UpdateItem("2589", { { count = 2, price = 60 } })
am.ItemStore.UpdateItem("2589", { { count = 2, price = 70 } })
flush()
assert(price() == 35 and updates == 6)
wow.now = wow.now + 3 * 86400
assert(price() == 35 and api.GetAuctionAgeByItemID("Test", 2589) == 3)
assert(#db:GetPriceHistory("2589") > 1)
am.ItemStore.UpdateItem("2589", {})
flush()
assert(price() == nil and updates == 7)
print("AuctionMaster scan, search, companion precedence and expiry checks passed.")
return am, flush
