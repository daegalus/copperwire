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
bridge.scanDay = scanDay

local function itemIDFromString(text)
    local core = text:match("|H([^|]+)|h") or text
    return tonumber(core:match("^item:(%d+)") or core:match("^(%d+)$"))
end

local function hasSuffixOrBonus(item)
    local body = item:match("item:%d+:([^|]*)")
    if not body then return false, false end
    -- Fields after the item ID, including empty enchant and gem slots.
    local count = 0
    for value in (body .. ":"):gmatch("([^:]*):") do
        count = count + 1
        if count == 6 and value ~= "" and value ~= "0" then
            return true, false
        elseif count == 12 then
            return false, (tonumber(value) or 0) > 0
        end
    end
    return false, false
end

-- AuctionMaster chooses the newer of the player's scan/search and the regional
-- snapshot by observation time, including changes within one scan day. Keep
-- the resolved item so age and quantity refer to the same listing.
local function lookup(item)
    if issecretvalue and issecretvalue(item) then return nil end
    if type(item) == "number" then
        if item <= 0 or item % 1 ~= 0 or item == 82800 then return nil end
    elseif type(item) == "string" then
        if itemIDFromString(item) == 82800 then return nil end
    else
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
    if type(item) ~= "string" then return true end
    local id = itemIDFromString(item)
    if not id then return true end

    -- AuctionMaster groups random suffixes. A base price is useful for gear,
    -- but it cannot certify a price for a particular "of the ..." variant.
    local hasSuffix, hasBonus = hasSuffixOrBonus(item)
    if hasSuffix then return false end
    local getName = C_Item and C_Item.GetItemNameByID
    local name = (getName and getName(item)) or item:match("|h%[(.-)%]|h")
    local base = getName and getName(id)
    if not name or not base then return not hasBonus end
    return name:gsub("%s*|A.-|a", "") == base:gsub("%s*|A.-|a", "")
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

local function observation(key)
    local id = itemForKey(key)
    local price, item = lookup(id)
    if not price then return nil end
    local seconds = source.GetDataAge(item)
    if not seconds then return price end
    local quantity = source.GetAvailableQuantity and source.GetAvailableQuantity(item)
    local seen = time() - seconds
    local earlier
    if bridge.history.enabled then
        earlier = bridge.history.earlier(id, item, scanDay(seen))
    end
    return price, seen, quantity, earlier
end

local function snapshot(key)
    local price, seen, quantity, earlier = observation(key)
    if not price then return nil end
    local row = { m = price, h = {}, l = {}, a = {} }
    if seen then
        local day = tostring(scanDay(seen))
        row.h[day] = price
        row.a[day] = quantity
        if earlier then
            for _, point in ipairs(earlier) do
                row.h[tostring(point.rawDay)] = point.maxSeen
            end
        end
    end
    return row
end

local database = {}
-- The realm view stays a live lookup even if an addon holds onto it across scans.
database.db = setmetatable({ version = 2, suffixes = true }, {
    __index = function(_, key) return snapshot(key) end,
})
bridge.rows = database.db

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
    local price, seen, quantity, earlier = observation(key)
    if not seen then return {} end
    local rows = earlier or {}
    table.insert(rows, 1, {
        rawDay = scanDay(seen), date = date("%Y-%m-%d", seen),
        minSeen = price, maxSeen = price, available = quantity,
    })
    return rows
end

bridge.addon = {
    IsCopperWire = true,
    API = { v1 = api },
    Database = database,
    Utilities = { BasicDBKeyFromLink = basicKey, DBKeyFromLink = keysFromLink },
    Constants = { SCAN_DAY_0 = epoch, IsForever = true },
}
