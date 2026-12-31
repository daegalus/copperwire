-- Optional. Run against trusted installed copies of both profession addons.
-- The installed test ends with no current Linen Cloth listing.
local am, flush = dofile("tests/installed.lua")
local function loadModule(addon, name, ns)
    assert(loadfile(arg[1] .. "/" .. addon .. "/" .. name .. ".lua"))(addon, ns)
end
local function noop() end
local labels = setmetatable({}, { __index = function(_, key) return key end })
local fr = { L = labels, internal = {}, state = {}, FR = { page = {} } }
ForeverRecipesDB = {}
loadModule("ForeverRecipes", "Pricing/Crafting", fr)
loadModule("ForeverRecipes", "UI/Integrations", fr)
local hooks, crafting = fr.internal, fr.Crafting
hooks.QueueAuctionPriceRefresh = crafting.InvalidateMetrics
hooks.HookAuctionatorPrices()
hooks.HookAuctionMasterPrices()
hooks.HookAuctionatorCraftingInfo()
hooks.UpdateUnlearnedAuctionatorSearch({ IsShown = function() return true end }, 1, { {}, {}, { 2589, 1 } })

local cj = {
    L = labels, UI = {}, Data = {}, db = {}, MemPart = noop, ScanLog = noop,
    CurrentScan = noop, -- no CJ scan or community app data to fill missing days
    SafeRegister = function(frame, event) frame:RegisterEvent(event) end,
    RealmKey = function() return "gm15-Alliance" end,
    IsAuctionHouseOpen = function() return true end,
}
for _, name in ipairs({ "Scanner", "PriceHistory", "Invest", "InvestUI" }) do
    loadModule("CraftersJournal", name, cj)
end
local scanner, history = cj.Scanner, cj.PriceHistory
history.Watch()
assert(scanner.UsesAuctionator() and scanner.AuctionatorProblem() and not scanner.AuctionatorFrame())
assert(not history:Get(2589) and not crafting.AuctionPrice(2589))
local found = {}
for _, id in ipairs(cj.InvestCandidates()) do found[id] = true end
assert(found[2589], "Expected the regional item in Investments search")

local function update(price)
    am.ItemStore.UpdateItem("2589", price and { { count = 50, price = price * 50 } } or {})
    flush()
end
update(24)
local chart = history:Get(2589)
assert(chart.now.price == 24 and #chart.days > 1 and crafting.AuctionPrice(2589) == 24)
crafting.SetPriceSourcePreference("auctionmaster")
assert(crafting.AuctionPrice(2589) == 24)
update(25)
assert(history:Get(2589).now.price == 25 and crafting.AuctionPrice(2589) == 25)
update(nil)
assert(not history:Get(2589) and not crafting.AuctionPrice(2589))

-- Stop at the point where CJ starts reading the full scan. Never send a request.
local followed
function scanner:Begin(api, before, own) followed = api == "modern" and not own end
for _, ownMode in ipairs({ false, true }) do
    cj.db.noAuctionator, cj.db.lastFullScan, followed = ownMode, {}, false
    assert(history.Available() == not ownMode)
    scanner:OnForeignScan("modern", "AuctionMaster")
    assert(followed)
end
print("ForeverRecipes price hooks and Crafter's Journal picker, history and scan detection passed.")
