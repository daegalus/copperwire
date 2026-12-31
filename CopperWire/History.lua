local _, bridge = ...
if not bridge.addon then return end

local history = { enabled = false }
bridge.history = history
local source = AuctionMaster.API
local DAY = 86400
local pending, text, asOf, offsets, catalog

-- The companion sets a temporary global. AuctionMaster selects the player's
-- house after ADDON_LOADED, which fills in day0 and history on that table.
-- Older files already have a merged history at load time. Never use that.
function history.capture(name, data)
    if not history.enabled or type(data) ~= "table" or data.version ~= 2 then return end
    if type(data.region) ~= "string" or name ~= "AuctionMasterData_" .. data.region:upper() then return end
    local region = GetCurrentRegionName and GetCurrentRegionName()
    if region and region ~= "" and region:lower() ~= data.region then return end
    if data.history == nil and data.day0 == nil then pending = data end
end

-- Version 2 uses base-64 integers for both item ID differences and signed
-- percentages. A missing field is a gap, whereas zero is a valid observation.
local digits = {}
local alphabet = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz+/"
for i = 1, #alphabet do digits[alphabet:byte(i)] = i - 1 end

local function decode(field)
    local negative = field:sub(1, 1) == "-"
    local first = negative and 2 or 1
    if #field < first or #field > 8 then return nil end
    local value = 0
    for i = first, #field do
        local digit = digits[field:byte(i)]
        if not digit then return nil end
        value = value * 64 + digit
    end
    return negative and -value or value
end

-- Only index offsets, once, on first use. A bad delta invalidates every
-- subsequent ID, so discard the entire index if the format changes.
local function index()
    if not text then return end
    if time() - asOf > 14 * DAY then
        text, offsets, catalog = nil, nil, nil
        return
    end
    if offsets then return offsets end
    local entries, id, pos = {}, 0, 1
    while pos <= #text do
        local field, start = text:match("^([^,\n]+),()", pos)
        local step = field and decode(field)
        if not step or step <= 0 or id + step > 2147483647 then
            text = nil
            return
        end
        id = id + step
        entries[id] = start
        pos = (text:find("\n", start, true) or #text) + 1
    end
    offsets = entries
    return offsets
end

function history.earlier(id, item, cutoff)
    if type(id) ~= "number" then return end
    local entries = index()
    local pos = entries and entries[id]
    if not pos then return end
    local median = source.GetUsualPrice(item)
    if type(median) ~= "number" or not (median > 0 and median < math.huge) then return end

    -- One median of hourly lows per rolling day, newest first. Anchor to the
    -- midpoint like AuctionMaster. A real quote always owns its entire scan day.
    local line = text:match("^[^\n]*", pos)
    local points, known, days = {}, 0, 0
    for field in ("," .. line):gmatch(",([^,]*)") do
        days = days + 1
        if days > 30 then return end
        if field ~= "" then
            local percent = decode(field)
            if not percent then return end
            if percent > -100 then
                known = known + 1
                local stamp = asOf - days * DAY + DAY / 2
                local day = bridge.scanDay(stamp)
                if day < cutoff then
                    local price = math.max(1, math.floor(median * (100 + percent) / 100 + 0.5))
                    points[#points + 1] = {
                        rawDay = day, date = date("%Y-%m-%d", stamp),
                        minSeen = price, maxSeen = price, isMedian = true,
                    }
                end
            end
        end
    end
    if known >= 3 then return points end
end

-- Lua 5.1 pairs() walks real keys. List known IDs for item pickers without
-- requesting thousands of prices or populating the client's item cache.
local row = {
    __index = function(self, field)
        local key = self[1]
        if field == "m" then return bridge.addon.Database:GetPrice(key) end
        local current = bridge.rows[key]
        if current then return current[field] end
        if field == "h" or field == "l" or field == "a" then return {} end
    end,
    __newindex = function() end,
}

local function add(id)
    if id and id > 0 and id ~= 82800 then
        local key = tostring(id)
        if not rawget(catalog, key) then catalog[key] = setmetatable({ key }, row) end
    end
end

-- Only read item keys from the current house's scan. All prices, ages and
-- quantities still come from the public API, even for an already indexed ID.
local function addScans()
    local mode = C_GameRules and C_GameRules.GetCurrentGameModeRecordID
    local faction = UnitFactionGroup and UnitFactionGroup("player")
    local ruleset = mode and mode()
    local houses = type(AuctionMasterDB) == "table" and AuctionMasterDB.factions
    if not faction or type(ruleset) ~= "number" or ruleset == 0 or type(houses) ~= "table" then return end
    local house = houses[faction .. "-" .. ruleset]
    local items = type(house) == "table" and house.items
    if type(items) ~= "table" or items.version ~= 1 or type(items.data) ~= "table" then return end
    for key in pairs(items.data) do
        if type(key) == "string" then
            add(tonumber(key:match("^(%d+)$") or key:match("^(%d+):l%d+$")))
        end
    end
end

local function databaseField(_, key)
    if key ~= "db" then return end
    local entries = index()
    if not catalog then
        catalog = setmetatable({}, { __index = bridge.rows })
        if entries then
            for id in pairs(entries) do add(id) end
        end
        addScans()
    end
    return catalog
end

function history.invalidate()
    catalog = nil
end

function history.start()
    local data = pending
    pending = nil
    if not history.enabled then return end
    if data and type(data.day0) == "number" and type(data.history) == "string"
        and type(source.GetUsualPrice) == "function" then
        local age = time() - (data.day0 + DAY)
        if age >= 0 and age <= 14 * DAY then
            text, asOf = data.history, data.day0 + DAY
        end
    end
    local db = bridge.addon.Database
    db.db = nil
    setmetatable(db, { __index = databaseField })
end
