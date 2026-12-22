local addonName, bridge = ...
local addon = bridge.addon
if not addon or Auctionator ~= nil then return end

local api = addon.API.v1
local source = AuctionMaster.API
local listeners = {}
local processed = "incremental_prices_processed"

local function pricesChanged()
    if Auctionator ~= addon then return end
    -- Snapshot registrations so a callback can subscribe or unsubscribe safely.
    local pending = {}
    for _, callback in pairs(listeners) do
        pending[#pending + 1] = callback
    end
    for _, callback in ipairs(pending) do
        xpcall(callback, geterrorhandler())
    end
end

-- Use one AuctionMaster listener for every consumer. Some addons (including
-- ForeverProfessions) subscribe to PricesProcessed instead of the public API.
if source.AddDataChangeListener and source.AddDataChangeListener(pricesChanged) then
    function api.RegisterForDBUpdate(caller, callback)
        assert(type(caller) == "string" and caller ~= "", "Expected addon name")
        assert(type(callback) == "function", "Expected update callback")
        listeners[callback] = callback
    end

    addon.IncrementalScan = { Events = { PricesProcessed = processed } }
    addon.EventBus = {}
    function addon.EventBus:Register(listener, events)
        for _, name in ipairs(events) do
            if name == processed then
                listeners[listener] = function() listener:ReceiveEvent(processed) end
            end
        end
        return self
    end

    function addon.EventBus:Unregister(listener, events)
        for _, name in ipairs(events) do
            if name == processed then listeners[listener] = nil end
        end
        return self
    end
end

-- Auctionator 360 indexes Forever prices by ruleset and faction on regional
-- realms, and by the first connected realm and faction otherwise.
local function ruleset()
    local active, rule = C_GameRules.IsGameRuleActive, Enum.GameRule
    local pvp, rp = active(rule.PvPRuleset), active(rule.RPRuleset)
    if pvp and rp then return "RPPvP" end
    if pvp then return "PvP" end
    if rp then return "RP" end
    if active(rule.HardcoreRuleset) then return "HC" end
    return "PvE"
end

local function realmKey()
    local realm
    if RegionalUniqueNamesEnabled and RegionalUniqueNamesEnabled() then
        realm = ruleset()
    else
        local realms = GetAutoCompleteRealms()
        table.sort(realms)
        realm = realms[1] or GetNormalizedRealmName()
    end
    local faction = UnitFactionGroup("player")
    if realm and faction then return realm .. " " .. faction end
end

addon.Variables = { GetConnectedRealmRoot = realmKey, GetRegionalRulesetName = ruleset }
addon.State = {}

-- A secure post-hook cannot change a return value. Only wrap the shared
-- load check on explicit opt-in, leaving the client's addon registry alone.
local function aliasLoadCheck(original)
    return function(name, ...)
        if not (issecretvalue and issecretvalue(name)) and name == "Auctionator" and Auctionator == addon then
            return original(addonName, ...)
        end
        return original(name, ...)
    end
end

local aliasActive = false
local function enableLoadAlias()
    local original = C_AddOns and C_AddOns.IsAddOnLoaded
    if type(original) ~= "function" then return false end
    local check = aliasLoadCheck(original)
    local ok = pcall(function() C_AddOns.IsAddOnLoaded = check end)
    if not ok or C_AddOns.IsAddOnLoaded ~= check then return false end

    -- Older consumers may use the global form, absent on Forever.
    if type(IsAddOnLoaded) == "function" then
        IsAddOnLoaded = aliasLoadCheck(IsAddOnLoaded)
    elseif IsAddOnLoaded == nil then
        IsAddOnLoaded = check
    end
    return true
end

-- AuctionMaster loads the regional addon inside its own PLAYER_LOGIN handler.
-- ADDON_LOADED fires before it has indexed those prices. Wait for our login
-- handler (registered after AuctionMaster's) to refresh early subscribers.
local frame = CreateFrame("Frame")
local companionLoaded = false
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_LOGIN")
frame:SetScript("OnEvent", function(self, event, name)
    if Auctionator ~= addon then return end
    if event == "ADDON_LOADED" then
        if name == addonName and CopperWireLoadAlias == true then
            aliasActive = enableLoadAlias()
            if not aliasActive then
                CopperWireLoadAlias = false
                print("CopperWire could not enable the load check. Price lookups still work.")
            end
        elseif name:match("^AuctionMasterData_%u%u$") then
            companionLoaded = true
        end
        return
    end
    self:UnregisterEvent("ADDON_LOADED")
    self:UnregisterEvent("PLAYER_LOGIN")
    local realm = realmKey()
    addon.State.CurrentRealm = realm
    addon.State.Loaded = true
    if realm and AUCTIONATOR_PRICE_DATABASE == nil then
        AUCTIONATOR_PRICE_DATABASE = { __dbversion = 8, [realm] = addon.Database.db }
    end
    if companionLoaded then pricesChanged() end
end)

Auctionator = addon

SLASH_COPPERWIRE1 = "/copperwire"
SlashCmdList.COPPERWIRE = function(text)
    local item = text:match("^%s*(.-)%s*$")
    if item == "compat" or item == "compat on" or item == "compat off" then
        if item ~= "compat" then CopperWireLoadAlias = item == "compat on" end
        print("CopperWire load check is " .. (aliasActive and "on." or "off."))
        if (CopperWireLoadAlias == true) ~= aliasActive then
            print("Use /reload to turn it " .. (CopperWireLoadAlias and "on." or "off."))
        end
        return
    end
    local id = tonumber(item)
    if not id and not (item:find("item:%d+") or item:find("battlepet:%d+")) then
        print("Use /copperwire with an item ID or link, or /copperwire compat [on|off].")
        return
    end
    local price, resolved = bridge.lookup(id or item)
    if not price then
        print("CopperWire", item, "has no known buyout.")
        return
    end
    -- Preserve sub-day freshness here even though Auctionator reports whole days.
    local age = source.GetDataAge(resolved)
    local seen = age and date("%Y-%m-%d %H:%M", time() - age)
    print("CopperWire", item, GetMoneyString(price), "each",
        seen and ("(seen " .. seen .. ")") or "(age unknown)")
end
