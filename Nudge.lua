local _, ns = ...
local GW = ns.GW

local Nudge = {}
GW.Nudge = Nudge

Nudge.TEXT = "Hi %s! Our guild has its own addon now, Forever Guild Workshop: who crafts what, craft orders, the guild bank and more. Grab it on CurseForge (search Forever Guild Workshop). Thanks!"

local function store()
    local s = GW:Store()
    if not s then return nil end
    s.nudged = s.nudged or {}
    return s
end

function Nudge:Allowed()
    if IsGuildLeader and IsGuildLeader() then return true end
    local key = GW.Roster:OwnKey()
    return key ~= nil and GW.GuildConfig:IsOfficer(key)
end

local function hasAddon(key)
    local P = GW.Profiles
    if P:VersionOf(key) then return true end
    local main, alts = GW.Alts:Group(key)
    if main ~= key and P:VersionOf(main) then return true end
    for _, k in ipairs(alts) do
        if P:VersionOf(k) then return true end
    end
    return false
end

function Nudge:Can(key)
    local m = GW.Roster:Get(key)
    return m ~= nil and m.online and key ~= GW.Roster:OwnKey() and self:Allowed() and not hasAddon(key)
end

function Nudge:Label(key)
    local s = store()
    local at = s and s.nudged[key]
    if not at then return "Ask to get the addon" end
    local days = math.floor((GW.Now() - at) / 86400)
    return "Ask to get the addon  |cff8a8f99(asked " .. (days < 1 and "today" or days == 1 and "yesterday" or days .. " days ago") .. ")|r"
end

function Nudge:Open(key)
    local m = GW.Roster:Get(key)
    if not m then return end
    local full = strtrim(((m.name or key):match("^([^%-]+)") or key))
    local first = full:match("^(%S+)") or full
    local A = GW.GuildActions
    local target = (A and A.CommandName(key)) or full
    local text = "/w " .. target .. " " .. string.format(self.TEXT, first)
    if ChatFrameUtil and ChatFrameUtil.OpenChat then ChatFrameUtil.OpenChat(text)
    elseif ChatFrame_OpenChat then ChatFrame_OpenChat(text) end
    local s = store()
    if s then s.nudged[key] = GW.Now() end
end
