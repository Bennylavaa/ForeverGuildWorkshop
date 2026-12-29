local _, ns = ...
local GW = ns.GW
local Bank = GW.Bank

local Config = {}
GW.GuildConfig = Config

Config.DEFAULTS = { officerRank = 1, fillers = "officers", perMember = 10, prices = "tsm-auc" }
Config.MAX_RANK = 9
Config.MAX_PER = 25
local FILLERS = { all = true, officers = true }
Config.PRICES = { "tsm-auc", "auc-tsm", "tsm", "auc" }
local PRICES = {}
for i, id in ipairs(Config.PRICES) do PRICES[id] = i end
local FUTURE = 300
local now = GW.Now

local function store() local s = GW:Store(); return s and s.config end

function Config:Get(k)
    local c = store()
    local v = c and c[k]
    if v == nil then v = self.DEFAULTS[k] end
    return v
end

function Config:SetAt() local c = store(); return c and c.at, c and c.by end

local function amGM() return IsGuildLeader and IsGuildLeader() and true or false end

function Config:IsOfficer(key)
    local m = GW.Roster:Get(key)
    if not m then return false end
    return tonumber(m.rankIndex) ~= nil and m.rankIndex <= self:Get("officerRank")
end

function Config:CanFill(key)
    return self:Get("fillers") == "all" or self:IsOfficer(key)
end

function Config:CanEdit(k)
    if k == "officerRank" then return amGM() end
    return amGM() or self:IsOfficer(GW.Roster:OwnKey())
end

local function int(v, lo, hi)
    v = tonumber(v)
    if not v or v % 1 ~= 0 or v < lo or v > hi then return nil end
    return v
end

function Config:Take(v, by)
    local s = GW:Store()
    if not (s and type(v) == "table") then return false end
    local rank, per = int(v.officerRank, 0, self.MAX_RANK), int(v.perMember, 1, self.MAX_PER)
    local at, rankAt = tonumber(v.at), tonumber(v.rankAt) or 0
    if not (rank and per and FILLERS[v.fillers] and at and at > 0) then return false end
    at, rankAt = math.min(at, now() + FUTURE), math.min(rankAt, now() + FUTURE)
    local prices = PRICES[v.prices] and v.prices or nil
    local pricesAt = prices and math.min(tonumber(v.pricesAt) or 0, now() + FUTURE) or 0
    local old = s.config or {}
    if (old.at or 0) >= at and rankAt <= (old.rankAt or 0) and pricesAt <= (old.pricesAt or 0) then return false end
    local c = {
        officerRank = old.officerRank or self.DEFAULTS.officerRank, rankAt = old.rankAt or 0,
        fillers = old.fillers or self.DEFAULTS.fillers, perMember = old.perMember or self.DEFAULTS.perMember,
        prices = old.prices, pricesAt = old.pricesAt or 0,
        at = old.at, by = old.by,
    }
    if at > (c.at or 0) then c.fillers, c.perMember, c.at, c.by = v.fillers, per, at, by end
    if rankAt > c.rankAt then c.officerRank, c.rankAt = rank, rankAt end
    if pricesAt > c.pricesAt then c.prices, c.pricesAt = prices, pricesAt end
    s.config = c
    GW:Fire("GUILD_CONFIG_CHANGED")
    if GW.BankRequests then GW.BankRequests:Changed() end
    return true
end

function Config:Publish()
    local c = store()
    if not (c and c.at) then return end
    Bank.Send(table.concat({ "B", "cfg", c.officerRank, c.fillers, c.perMember, Bank.b36(c.at),
        Bank.b36(c.rankAt or 0), c.by or "", self:Get("prices"), Bank.b36(c.pricesAt or 0) }, "^"))
end

function Config:Set(changes)
    for k in pairs(changes) do
        if self.DEFAULTS[k] == nil then return false, "Unknown setting." end
        if not self:CanEdit(k) then
            return false, k == "officerRank" and "Only the guild master decides who counts as an officer."
                or "Only officers change guild settings."
        end
    end
    local c = store() or {}
    local t = now()
    local v = {
        officerRank = changes.officerRank or self:Get("officerRank"),
        fillers = changes.fillers or self:Get("fillers"),
        perMember = changes.perMember or self:Get("perMember"),
        at = math.max(t, (c.at or 0) + 1),
        rankAt = changes.officerRank and math.max(t, (c.rankAt or 0) + 1) or (c.rankAt or 0),
        prices = changes.prices or self:Get("prices"),
        pricesAt = changes.prices and math.max(t, (c.pricesAt or 0) + 1) or (c.pricesAt or 0),
    }
    if not self:Take(v, GW.Roster:OwnKey()) then return false, "Those settings are not valid." end
    self:Publish()
    return true
end

local pending
function Config:OnMessage(by, f)
    local v = { officerRank = f[2], fillers = f[3], perMember = f[4], at = Bank.from36(f[5]),
                rankAt = Bank.from36(f[6]), prices = f[8], pricesAt = f[9] and Bank.from36(f[9]) or 0 }
    local c = store()
    if pending and v.at and c and v.at >= (c.at or 0) and (v.pricesAt or 0) >= (c.pricesAt or 0) then pending = nil end
    local who = (f[7] and f[7] ~= "") and GW.Roster:Resolve(f[7]) or by
    if not (who and self:IsOfficer(who)) then return end
    self:Take(v, who)
end

function Config:OnAsk()
    local c = store()
    local officer = self:IsOfficer(GW.Roster:OwnKey())
    if not (c and c.at and (officer or c.by)) then return end
    local token = {}
    pending = token
    C_Timer.After((officer and math.random(30, 100) or math.random(110, 180)) / 10, function()
        if pending == token then
            pending = nil
            self:Publish()
        end
    end)
end

function Config.RankNames()
    local out = {}
    local n = GuildControlGetNumRanks and tonumber(GuildControlGetNumRanks()) or 0
    if n > 0 and GuildControlGetRankName then
        for i = 1, n do out[i - 1] = GuildControlGetRankName(i) end
    else
        for _, key in ipairs(GW.Roster.keys or {}) do
            local m = GW.Roster:Get(key)
            if m and m.rankIndex and m.rank then out[m.rankIndex] = m.rank end
        end
    end
    return out
end
