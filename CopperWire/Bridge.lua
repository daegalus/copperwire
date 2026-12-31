local addonName, bridge = ...
local addon = bridge.addon
if not addon or Auctionator ~= nil then return end

local api = addon.API.v1
local source = AuctionMaster.API
local history = bridge.history
local listeners = {}
local processed = "incremental_prices_processed"

-- As in Auctionator, registration changes take effect on the next event.
local function snapshotListeners()
    local pending = {}
    for _, callback in pairs(listeners) do
        pending[#pending + 1] = callback
    end
    return pending
end

local function pricesChanged(pending)
    if Auctionator ~= addon then return end
    history.invalidate()
    for _, callback in ipairs(pending or snapshotListeners()) do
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
        if type(listener) ~= "table" or type(listener.ReceiveEvent) ~= "function" or type(events) ~= "table" then
            return self
        end
        for _, name in ipairs(events) do
            if name == processed then
                listeners[listener] = function() listener:ReceiveEvent(processed) end
            end
        end
        return self
    end

    function addon.EventBus:Unregister(listener, events)
        if type(listener) ~= "table" or type(events) ~= "table" then return self end
        for _, name in ipairs(events) do
            if name == processed then listeners[listener] = nil end
        end
        return self
    end
end

-- Auctionator 360 indexes Forever prices by ruleset and faction on regional
-- realms, and by the first connected realm and faction otherwise.
local function ruleset()
    local rule = Enum and Enum.GameRule
    local active = C_GameRules and C_GameRules.IsGameRuleActive
    if not (rule and active) then return "PvE" end
    local pvp = rule.PvPRuleset and active(rule.PvPRuleset)
    local rp = rule.RPRuleset and active(rule.RPRuleset)
    if pvp and rp then return "RPPvP" end
    if pvp then return "PvP" end
    if rp then return "RP" end
    if rule.HardcoreRuleset and active(rule.HardcoreRuleset) then return "HC" end
    return "PvE"
end

local function realmKey()
    local realm
    if RegionalUniqueNamesEnabled and RegionalUniqueNamesEnabled() then
        realm = ruleset()
    else
        local realms = GetAutoCompleteRealms and GetAutoCompleteRealms()
        if type(realms) == "table" then
            for _, name in ipairs(realms) do
                if name ~= "" and (not realm or name < realm) then realm = name end
            end
        end
        if not realm and GetNormalizedRealmName then realm = GetNormalizedRealmName() end
    end
    local faction = UnitFactionGroup and UnitFactionGroup("player")
    if realm and realm ~= "" and faction and faction ~= "" then
        return realm .. " " .. faction
    end
end

addon.Variables = { GetConnectedRealmRoot = realmKey, GetRegionalRulesetName = ruleset }
addon.State = {}

-- A secure post-hook cannot change a return value. Only wrap the shared
-- load check on explicit opt-in, leaving the client's addon registry alone.
local aliasActive = false
local function enableLoadAlias()
    local original = C_AddOns and C_AddOns.IsAddOnLoaded
    if type(original) ~= "function" then return false end
    local function check(name, ...)
        if not (issecretvalue and issecretvalue(name))
            and type(name) == "string"
            and name:lower() == "auctionator"
            and Auctionator == addon
        then
            return original(addonName, ...)
        end
        return original(name, ...)
    end
    local ok = pcall(function() C_AddOns.IsAddOnLoaded = check end)
    return ok and C_AddOns.IsAddOnLoaded == check
end

local function stopEvents(self)
    self:UnregisterEvent("ADDON_LOADED")
    self:UnregisterEvent("PLAYER_LOGIN")
end

-- AuctionMaster indexes regional prices during PLAYER_LOGIN. Only refresh
-- readers subscribed before the snapshot arrived. Later readers can already
-- see it and may interpret a notification as a fresh auction scan.
local frame = CreateFrame("Frame")
local earlyReaders
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_LOGIN")
frame:SetScript("OnEvent", function(self, event, name)
    if Auctionator ~= addon then
        stopEvents(self)
        return
    end
    if event == "ADDON_LOADED" then
        if name == addonName then
            history.enabled = CopperWireHistory == true
            if CopperWireLoadAlias == true then
                aliasActive = enableLoadAlias()
                if not aliasActive then
                    CopperWireLoadAlias = false
                    print("CopperWire could not enable the load check. Price lookups still work.")
                end
            end
        elseif type(name) == "string" and name:match("^AuctionMasterData_%u%u$") then
            history.capture(name, AuctionMasterData)
            earlyReaders = snapshotListeners()
        end
        return
    end
    stopEvents(self)
    history.start()
    local realm = realmKey()
    addon.State.CurrentRealm = realm
    addon.State.Loaded = true
    if realm and AUCTIONATOR_PRICE_DATABASE == nil then
        AUCTIONATOR_PRICE_DATABASE = { __dbversion = 8, [realm] = bridge.rows }
    end
    if earlyReaders then pricesChanged(earlyReaders) end
    earlyReaders = nil
end)

Auctionator = addon

local function setting(name, active, requested)
    print("CopperWire " .. name .. " is " .. (active and "on." or "off."))
    if (requested == true) ~= active then
        print("Use /reload to turn it " .. (requested and "on." or "off."))
    end
end

SLASH_COPPERWIRE1 = "/copperwire"
SlashCmdList.COPPERWIRE = function(text)
    local item = (type(text) == "string" and text or ""):match("^%s*(.-)%s*$")
    local cmd = item:lower():gsub("%s+", " ")
    if cmd == "compat" or cmd == "compat on" or cmd == "compat off" then
        if cmd ~= "compat" then CopperWireLoadAlias = cmd == "compat on" end
        return setting("load check", aliasActive, CopperWireLoadAlias)
    elseif cmd == "history" or cmd == "history on" or cmd == "history off" then
        if cmd ~= "history" then CopperWireHistory = cmd == "history on" end
        return setting("history", history.enabled, CopperWireHistory)
    end
    local id = tonumber(item)
    if not id and not (item:find("item:%d+") or item:find("battlepet:%d+")) then
        print("Use /copperwire with an item ID or link, or /copperwire compat [on|off] or history [on|off].")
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
