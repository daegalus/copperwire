-- Minimal host for the files listed in the addon manifest.
local wow = { now = os.time({ year = 2026, month = 1, day = 15, hour = 0, min = 5 }) }
local frames = {}

function time(t) return t and os.time(t) or wow.now end
date = os.date
function geterrorhandler() return error end
function UnitFactionGroup() return "Alliance" end
function RegionalUniqueNamesEnabled() return true end
Enum = { GameRule = { PvPRuleset = 1, RPRuleset = 2, HardcoreRuleset = 3 } }
C_GameRules = { IsGameRuleActive = function() return false end }
C_Item = {}
SlashCmdList = {}

function CreateFrame()
    local frame = { events = {} }
    function frame:RegisterEvent(event) self.events[event] = true end
    function frame:UnregisterEvent(event) self.events[event] = nil end
    function frame:SetScript(name, fn) self[name] = fn end
    frames[#frames + 1] = frame
    return frame
end

function wow.fire(event, ...)
    for _, frame in ipairs(frames) do
        if frame.events[event] then frame:OnEvent(event, ...) end
    end
end

function wow.login() wow.fire("PLAYER_LOGIN") end

function wow.load()
    local name, ns = "CopperWire", {}
    for line in io.lines(name .. "/" .. name .. ".toc") do
        if line:find("^## SavedVariables") then
            assert(line == "## SavedVariables: CopperWireLoadAlias, CopperWireHistory")
        end
        local file = line:match("^(.-%.lua)%s*$")
        if file then assert(loadfile(name .. "/" .. file))(name, ns) end
    end
    wow.fire("ADDON_LOADED", name)
end

return wow
