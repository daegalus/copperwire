-- Model a UI reload with the bridge installed under its own name.
AuctionMaster = { API = {
    GetLowestPrice = function() return 42 end,
    GetDataAge = function() return 30 end,
} }
local loaded = false
local originalPrint, message = print
function print(text) message = text end
local function native(name, ...)
    if name == "CopperWire" then return true, loaded end
    if name == "Auctionator" then return false, false end
    return name, ...
end
local function exists(name) return name == "CopperWire" end
local function reload(addons, legacy)
    local wow = dofile("tests/wow.lua")
    C_AddOns = addons or { IsAddOnLoaded = native, DoesAddOnExist = exists }
    IsAddOnLoaded = legacy
    Auctionator, AUCTIONATOR_PRICE_DATABASE = nil, nil
    loaded = false
    wow.load()
    loaded = true
    wow.login()
end

reload()
assert(C_AddOns.IsAddOnLoaded == native and IsAddOnLoaded == nil)
assert(not C_AddOns.IsAddOnLoaded("Auctionator"))
assert(Auctionator.API.v1.GetAuctionPriceByItemID("Reader", 2589) == 42)
local cached = C_AddOns.IsAddOnLoaded
SlashCmdList.COPPERWIRE("COMPAT   ON")
assert(message:find("/reload to turn it on"))
assert(CopperWireLoadAlias and C_AddOns.IsAddOnLoaded == native)

reload()
local loading, ready = C_AddOns.IsAddOnLoaded("Auctionator")
assert(loading and ready and IsAddOnLoaded == nil)
local lowerLoading, lowerReady = C_AddOns.IsAddOnLoaded("auctionator")
assert(lowerLoading and lowerReady)
SlashCmdList.COPPERWIRE("compat")
assert(message:find("load check is on"))
assert(not cached("Auctionator"))
assert(C_AddOns.DoesAddOnExist == exists and not C_AddOns.DoesAddOnExist("Auctionator"))
local id, second, third = C_AddOns.IsAddOnLoaded(7, nil, "retained")
assert(id == 7 and second == nil and third == "retained")
assert(C_AddOns.IsAddOnLoaded("AuctionatorPlus") == "AuctionatorPlus")
Auctionator = {}
assert(not C_AddOns.IsAddOnLoaded("Auctionator"))

local function legacy(name) return name == "CopperWire", "legacy" end
reload(nil, legacy)
assert(C_AddOns.IsAddOnLoaded("AUCTIONATOR"))
assert(IsAddOnLoaded == legacy)
local ok, origin = IsAddOnLoaded("Auctionator")
assert(not ok and origin == "legacy")
SlashCmdList.COPPERWIRE("compat  off")
assert(message:find("/reload to turn it off"))
reload()
assert(C_AddOns.IsAddOnLoaded == native and IsAddOnLoaded == nil)

-- A client that prohibits replacing an API still gets the price provider.
CopperWireLoadAlias = true
reload(setmetatable({}, {
    __index = { IsAddOnLoaded = native },
    __newindex = function() error("read-only API") end,
}))
assert(C_AddOns.IsAddOnLoaded == native and IsAddOnLoaded == nil)
assert(not CopperWireLoadAlias and Auctionator.Database:GetPrice("2589") == 42)
assert(message:find("could not enable"))

-- A loaded Auctionator wins even if its own global is not ready yet.
CopperWireLoadAlias = true
local function real(name) return name == "Auctionator", true end
reload({ IsAddOnLoaded = real })
assert(Auctionator == nil and AUCTIONATOR_PRICE_DATABASE == nil)
assert(C_AddOns.IsAddOnLoaded == real and SlashCmdList.COPPERWIRE == nil)
print = originalPrint
print("Runtime discovery, opt-in, passthrough, reload and conflict checks passed.")
