local _, bridge = ...
-- OptionalDeps lets an enabled Auctionator claim its own name first. Also
-- respect another provider that has already published the Lua API.
if Auctionator ~= nil or (C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("Auctionator")) then
    return
end
local source = AuctionMaster and AuctionMaster.API
if not (source and source.GetLowestPrice and source.GetDataAge) then
    print("CopperWire requires an update to AuctionMaster.")
    return
end

local DAY = 86400
local epoch = time({ year = 2020, month = 1, day = 1, hour = 0 })
local function scanDay(timestamp)
    return math.floor((timestamp - epoch) / DAY)
end

-- AuctionMaster chooses the newer of the player's scan/search and the regional
-- snapshot by observation time, including changes within one scan day. Keep
-- the resolved item so age and quantity refer to the same listing.
local function lookup(item)
    if issecretvalue and issecretvalue(item) then return nil end
    if type(item) == "number" then
        if item <= 0 or item % 1 ~= 0 or item == 82800 then return nil end
    elseif type(item) ~= "string" then
        return nil
    end

    local price = source.GetLowestPrice(item)
    if not price and type(item) == "number" then
        -- Gear needs a level even on Forever. Let the client resolve the base
        -- item's level. A pet cage ID alone can never identify its species.
        item = "item:" .. item
        price = source.GetLowestPrice(item)
    end
    if type(price) == "number" and price > 0 and price < math.huge then
        return price, item
    end
    return nil
end
bridge.lookup = lookup

local function priceFor(item)
    return (lookup(item))
end

local function ageFor(item)
    local _, resolved = lookup(item)
    local seconds = resolved and source.GetDataAge(resolved)
    if not seconds then return nil end
    -- Auctionator counts day boundaries, even when less than 24h elapsed.
    local now = time()
    return scanDay(now) - scanDay(now - seconds)
end

local function exactFor(item)
    if not priceFor(item) then return false end
    -- AuctionMaster groups random suffixes. A base price is useful for gear,
    -- but it cannot certify a price for a particular "of the ..." variant.
    if type(item) == "string" then
        local id = item:match("item:(%d+)")
        if id and C_Item.GetItemNameByID then
            local name = C_Item.GetItemNameByID(item)
            local base = C_Item.GetItemNameByID(tonumber(id))
            if name and base and name ~= base then return false end
        end
    end
    return true
end

local function reader(kind, get)
    return function(caller, item)
        assert(type(caller) == "string" and caller ~= "", "Expected addon name")
        assert(type(item) == kind, kind == "number" and "Expected numeric item ID" or "Expected item link")
        return get(item)
    end
end

local api = {
    GetAuctionPriceByItemID = reader("number", priceFor),
    GetAuctionPriceByItemLink = reader("string", priceFor),
    GetAuctionAgeByItemID = reader("number", ageFor),
    GetAuctionAgeByItemLink = reader("string", ageFor),
    IsAuctionDataExactByItemID = reader("number", exactFor),
    IsAuctionDataExactByItemLink = reader("string", exactFor),
}

-- Direct database readers use decimal string IDs or p:<species>. A suffix
-- key has no exact match, so GetFirstPrice can continue to the base key.
local function basicKey(link)
    if type(link) ~= "string" or (issecretvalue and issecretvalue(link)) then return nil end
    local item = link:match("|H([^|]+)|h") or link
    local species = item:match("^battlepet:(%d+)")
    if species then return "p:" .. species end
    return item:match("^item:(%d+)")
end

local function keysFromLink(link, callback)
    local key = basicKey(link)
    callback({ key })
end

local function itemForKey(key)
    if type(key) == "number" then return key end
    if type(key) ~= "string" then return nil end
    if key:match("^%d+$") then return tonumber(key) end
    local species = key:match("^p:(%d+)$")
    if species then return "battlepet:" .. species end
    return nil
end

local function snapshot(key)
    local price, item = lookup(itemForKey(key))
    if not price then return nil end
    local row = { m = price, h = {}, l = {}, a = {} }
    local seconds = source.GetDataAge(item)
    if seconds then
        local day = tostring(scanDay(time() - seconds))
        row.h[day] = price
        if source.GetAvailableQuantity then
            row.a[day] = source.GetAvailableQuantity(item)
        end
    end
    return row
end

local database = {}
-- No cache or SavedVariables. Each indexed read is a detached snapshot.
database.db = setmetatable({ version = 2, suffixes = true }, {
    __index = function(_, key) return snapshot(key) end,
})

function database:GetPrice(key)
    return priceFor(itemForKey(key))
end

function database:GetFirstPrice(keys)
    for _, key in ipairs(keys) do
        local price = self:GetPrice(key)
        if price then return price end
    end
    return nil
end

function database:GetPriceAge(key)
    return ageFor(itemForKey(key))
end

function database:GetPriceHistory(key)
    local row = snapshot(key)
    local day = row and next(row.h)
    if not day then return {} end
    local rawDay = tonumber(day)
    return { {
        rawDay = rawDay, date = date("%Y-%m-%d", epoch + rawDay * DAY),
        minSeen = row.m, maxSeen = row.m, available = row.a[day],
    } }
end

bridge.addon = {
    API = { v1 = api },
    Database = database,
    Utilities = { BasicDBKeyFromLink = basicKey, DBKeyFromLink = keysFromLink },
    Constants = { SCAN_DAY_0 = epoch, IsForever = true },
}
