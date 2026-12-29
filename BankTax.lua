local _, ns = ...
local GW = ns.GW
local Bank = GW.Bank

local Tax = {}
GW.BankTax = Tax

Tax.MAX = 50
local FUTURE = 300
local now = GW.Now
local b36, from36 = Bank.b36, Bank.from36

local function store() local b = Bank.Store(); return b end
local function setting() local b = store(); return b and b.tax end

function Tax:Rate()
    local t = setting()
    local pct = t and tonumber(t.pct) or 0
    return (pct > 0 and pct <= self.MAX) and pct or 0
end
function Tax:Since() local t = setting(); return t and tonumber(t.since) or nil end
function Tax:On() return self:Rate() > 0 and self:Since() ~= nil end

local function sane(pct) return type(pct) == "number" and pct == math.floor(pct) and pct >= 0 and pct <= Tax.MAX end

function Tax:Take(pct, since, at)
    local b = store()
    pct, since, at = tonumber(pct), tonumber(since), tonumber(at)
    if not (b and sane(pct) and at and at > 0) then return false end
    if pct > 0 and not (since and since > 0) then return false end
    at = math.min(at, now() + FUTURE)
    local held = b.tax
    if held and (at < (held.at or 0) or (at == held.at and pct >= self:Rate())) then return false end
    b.tax = { pct = pct > 0 and pct or nil, since = pct > 0 and math.floor(since) or nil, at = at }
    self.noted = nil
    Bank:Changed()
    self:NoteSoon()
    return true
end

function Tax:Publish()
    local t = setting()
    if not (t and t.at) then return end
    Bank.Send(table.concat({ "B", "tax", self:Rate(), b36(t.since or 0), b36(t.at), t.by or "" }, "^"))
end

function Tax:Set(pct)
    pct = tonumber(pct)
    if not sane(pct) then return false, "The tax is a whole percent from 0 to " .. self.MAX .. "." end
    if not (IsGuildLeader and IsGuildLeader()) then return false, "Only the guild master sets the bank tax." end
    local held = setting()
    local at = math.max(now(), ((held and held.at) or 0) + 1)
    local since = (self:On() and self:Since()) or now()
    if not self:Take(pct, since, at) then return false, "The tax could not be set." end
    setting().by = GW.Roster:OwnKey()
    self:Publish()
    return true
end

local pendingAt
function Tax:OnMessage(by, f)
    local pct, since, at = tonumber(f[2]), from36(f[3]), from36(f[4])
    if pendingAt and at and at >= pendingAt then pendingAt = nil end
    local who = (f[5] and f[5] ~= "") and GW.Roster:Resolve(f[5]) or by
    if not (who and GW.BankRequests and GW.BankRequests:IsOfficer(who)) then return end
    if self:Take(pct, since ~= 0 and since or nil, at) then setting().by = who end
end

function Tax:OnAsk()
    local t = setting()
    local officer = GW.BankRequests and GW.BankRequests:IsOfficer(GW.Roster:OwnKey())
    if not (t and t.at and (officer or t.by)) then return end
    pendingAt = t.at
    C_Timer.After((officer and math.random(30, 100) or math.random(110, 180)) / 10, function()
        if pendingAt == t.at then
            pendingAt = nil
            self:Publish()
        end
    end)
end

Tax.FRESH_DAYS = 1
Tax.TSM_FRESH = 86400
local KEEP_PER_ITEM = 6
local REFRESH = 86400
local PRICE_MAX = 200
local HIST_MAX = 150

local function book()
    local b = store()
    if not b then return nil end
    b.prices = b.prices or {}
    return b.prices
end
local function isOfficer(key) return key and GW.BankRequests and GW.BankRequests:IsOfficer(key) or false end

local function keepPrice(id, p, at, by, custom, src)
    local pb = book()
    id, p, at = tonumber(id), tonumber(p), tonumber(at)
    if not (pb and id and id > 0 and id < 10000000 and p and p >= 0 and p < 1e11 and at and at > 0 and by) then return false end
    if not custom and p <= 0 then return false end
    p, at = math.floor(p), math.min(math.floor(at), now() + FUTURE)
    local list = pb[id] or {}
    for _, x in ipairs(list) do
        if x.at == at and x.by == by and (x.c and true or false) == (custom and true or false) then return false end
    end
    list[#list + 1] = { p = p, at = at, by = by, c = custom and true or nil, s = (not custom and src == "t") and "t" or nil }
    table.sort(list, function(a, b) return a.at < b.at end)
    local n = 0
    for i = #list, 1, -1 do
        if (list[i].c and true or false) == (custom and true or false) then
            n = n + 1
            if n > KEEP_PER_ITEM then table.remove(list, i) end
        end
    end
    pb[id] = list
    return true
end

function Tax:PriceAt(id, t)
    local list = id and (book() or {})[id]
    if not list then return nil end
    t = t or now()
    local custom, market, after
    for _, x in ipairs(list) do
        if x.at <= t then
            if x.c then custom = x else market = x end
        elseif not after and x.p > 0 then
            after = x
        end
    end
    if custom and custom.p > 0 then return custom.p, custom end
    if market then return market.p, market end
    if after then return after.p, after end
end

function Tax:CustomPrice(id)
    local list = id and (book() or {})[id]
    local custom
    for _, x in ipairs(list or {}) do if x.c and x.at <= now() + FUTURE then custom = x end end
    return custom and custom.p > 0 and custom or nil
end

function Tax.FreshAuctionPrice(id)
    local A = rawget(_G, "Auctionator")
    local api = type(A) == "table" and A.API and A.API.v1
    if not (api and api.GetAuctionPriceByItemID and api.GetAuctionAgeByItemID) then return nil end
    local ok, age = pcall(api.GetAuctionAgeByItemID, "ForeverGuildWorkshop", id)
    if not ok or type(age) ~= "number" or age > Tax.FRESH_DAYS then return nil end
    local ok2, p = pcall(api.GetAuctionPriceByItemID, "ForeverGuildWorkshop", id)
    if ok2 and tonumber(p) and p > 0 then return math.floor(p) end
end

local LOADER, MARKET = "TSM_APPHELPER_LOAD_DATA", "AUCTIONDB_NON_COMMODITY_SCAN_STAT"
local tsmTimes, listening = {}, false

local function listenToTSM()
    if listening or type(rawget(_G, LOADER)) ~= "function" then return end
    listening = true
    hooksecurefunc(LOADER, function(tag, realm, data)
        if tag ~= MARKET or type(realm) ~= "string" or type(data) ~= "string" then return end
        tsmTimes[realm] = tonumber(data:sub(1, 80):match("downloadTime=(%d+)"))
    end)
end
listenToTSM()
GW:RegisterEvent("ADDON_LOADED", function(_, name)
    if name == "TradeSkillMaster" then listenToTSM() end
end)

function Tax.TSMAge()
    local side = UnitFactionGroup("player")
    local mine = ((GetRealmName and GetRealmName() or "") .. "-" .. (side or "")):lower()
    local oldest
    for realm, at in pairs(tsmTimes) do
        if realm:lower() == mine then return math.max(0, now() - at) end
        if side and realm:sub(-#side) == side and (not oldest or at < oldest) then oldest = at end
    end
    return oldest and math.max(0, now() - oldest) or nil
end

function Tax.TSMPrice(id)
    local age = Tax.TSMAge()
    if not age or age > Tax.TSM_FRESH then return nil end
    local T = rawget(_G, "TSM_API")
    if not (type(T) == "table" and T.GetCustomPriceValue) then return nil end
    local ok, p = pcall(T.GetCustomPriceValue, "dbmarket", "i:" .. id)
    if ok and tonumber(p) and p > 0 then return math.floor(p) end
end

function Tax.MarketPrice(id)
    for kind in GW.GuildConfig:Get("prices"):gmatch("%a+") do
        local p
        if kind == "tsm" then p = Tax.TSMPrice(id) else p = Tax.FreshAuctionPrice(id) end
        if p then return p, kind == "tsm" and "t" or "a" end
    end
end

function Tax.FirstSource() return GW.GuildConfig:Get("prices"):sub(1, 3) == "tsm" and "t" or "a" end

local function encode(id, x)
    local kind = x.c and "c" or (x.s == "t" and "t" or "m")
    return table.concat({ b36(id), b36(x.p), b36(x.at), kind, Bank.CleanText(x.by, 40) or "" }, ",")
end

local function sendPrices(head, list)
    local cur, len = {}, 0
    local function flush()
        if #cur > 0 then Bank.Send("B^" .. head .. "^" .. table.concat(cur, ";")) end
        cur, len = {}, 0
    end
    for _, it in ipairs(list) do
        local s = encode(it[1], it[2])
        if len + #s + 1 > PRICE_MAX then flush() end
        cur[#cur + 1] = s
        len = len + #s + 1
    end
    flush()
end

function Tax:SetPrice(id, copper)
    local me = GW.Roster:OwnKey()
    if not isOfficer(me) then return false, "Only officers set tax prices." end
    id, copper = tonumber(id), math.floor(tonumber(copper) or 0)
    if not id or copper < 0 then return false, "That isn't a price." end
    local at = now()
    for _, x in ipairs((book() or {})[id] or {}) do if x.c and x.at >= at then at = x.at + 1 end end
    if not keepPrice(id, copper, at, me, true) then return false, "The price could not be set." end
    sendPrices("pr", { { id, { p = copper, at = at, by = me, c = true } } })
    Bank:Changed()
    return true
end

function Tax:ShareMarket()
    if not self:On() then return end
    local me = GW.Roster:OwnKey()
    if not isOfficer(me) then return end
    local since, pb, out, seen = self:Since(), book() or {}, {}, {}
    local ledger = (store() or {}).ledger or {}
    for i = #ledger, 1, -1 do
        local e = ledger[i]
        if (e.t or 0) < since or #out >= 40 then break end
        if e.ty == "w" and e.k ~= 0 and e.id and not seen[e.id] then
            seen[e.id] = true
            local newest, kind = 0, nil
            for _, x in ipairs(pb[e.id] or {}) do
                if not x.c and x.at > newest then newest, kind = x.at, x.s == "t" and "t" or "a" end
            end
            local old, first = now() - newest >= REFRESH, Tax.FirstSource()
            if old or kind ~= first then
                local p, src = Tax.MarketPrice(e.id)
                local at = now()
                if p and (old or src == first) and keepPrice(e.id, p, at, me, false, src) then out[#out + 1] = { e.id, { p = p, at = at, by = me, s = src } } end
            end
        end
    end
    if #out > 0 then
        sendPrices("pr", out)
        Bank:Changed()
    end
end
Tax.ShareSoon = GW.Debounce(5, function() GW.SafeCall(Tax.ShareMarket, Tax) end)

GW:On("GUILD_CONFIG_CHANGED", "bank-tax", function() if Tax:On() then Tax:ShareSoon() end end)

function Tax:NewestPrice()
    local n = 0
    for _, list in pairs(book() or {}) do
        for _, x in ipairs(list) do if x.at > n then n = x.at end end
    end
    return n
end

local pendingPrices
function Tax:OnPriceAsk(since)
    if not isOfficer(GW.Roster:OwnKey()) then return end
    since = since or 0
    local out = {}
    for id, list in pairs(book() or {}) do
        for _, x in ipairs(list) do if x.at > since then out[#out + 1] = { id, x } end end
    end
    if #out == 0 then return end
    table.sort(out, function(a, b) return a[2].at > b[2].at end)
    while #out > HIST_MAX do table.remove(out) end
    pendingPrices = since
    C_Timer.After(math.random(30, 90) / 10, function()
        if pendingPrices ~= since then return end
        pendingPrices = nil
        sendPrices("prh^" .. b36(since), out)
    end)
end

function Tax:OnPrices(by, kind, f)
    local raw = f[2]
    if kind == "prh" then
        local since = from36(f[2])
        if pendingPrices and since and since <= pendingPrices then pendingPrices = nil end
        raw = f[3]
    end
    if not isOfficer(GW.Roster:Resolve(by) or by) then return end
    local any = false
    for _, s in ipairs(Bank.Split(raw or "", ";")) do
        local p = Bank.Split(s, ",")
        local who = p[5] and p[5] ~= "" and (GW.Roster:Resolve(p[5]) or p[5]) or nil
        if who and isOfficer(who) and (p[4] == "c" or p[4] == "m" or p[4] == "t") then
            if keepPrice(from36(p[1]), from36(p[2]), from36(p[3]), who, p[4] == "c", p[4] == "t" and "t" or nil) then any = true end
        end
    end
    if any then Bank:Changed() end
end

function Tax:LineValue(e)
    if not (e and e.id and (e.c or 0) > 0) then return nil end
    local unit = self:PriceAt(e.id, e.t or 0)
    return unit and math.floor(unit * e.c) or nil
end

function Tax:LineTax(e, pct, since)
    pct, since = pct or self:Rate(), since or self:Since()
    if pct <= 0 or not since or not e or e.ty ~= "w" or e.k == 0 or (e.t or 0) < since then return nil end
    local v = self:LineValue(e)
    if not v then return 0, true end
    return math.floor(v * pct / 100), false
end
local function named(e) return type(e.n) == "string" and e.n ~= "" and e.n ~= "?" end

function Tax:Balances()
    local rows, by = {}, {}
    local pct, since = self:Rate(), self:Since()
    if pct <= 0 or not since then return rows end
    for _, e in ipairs((store() or {}).ledger or {}) do
        if named(e) and (e.t or 0) >= since then
            local tax, pend = self:LineTax(e, pct, since)
            local paid = (e.k == 0 and e.ty == "d") and (e.g or 0) or 0
            if tax or paid > 0 then
                local r = by[e.n]
                if not r then
                    r = { name = e.n, key = GW.Roster:Resolve(e.n), tax = 0, paid = 0, lines = 0, pending = 0 }
                    by[e.n] = r
                    rows[#rows + 1] = r
                end
                r.tax, r.paid, r.lines = r.tax + (tax or 0), r.paid + paid, r.lines + (tax and 1 or 0)
                if pend then r.pending = r.pending + 1 end
            end
        end
    end
    for _, r in ipairs(rows) do r.owed = math.max(0, r.tax - r.paid) end
    table.sort(rows, function(a, b)
        if a.owed ~= b.owed then return a.owed > b.owed end
        return a.name < b.name
    end)
    return rows
end

function Tax:MyOwed()
    if not self:On() then return 0 end
    local me = GW.Roster:OwnKey()
    for _, r in ipairs(self:Balances()) do
        if r.key and r.key == me then return r.owed end
    end
    return 0
end

function Tax.Coins(copper)
    copper = math.floor(tonumber(copper) or 0)
    local g, s, c = math.floor(copper / 10000), math.floor((copper % 10000) / 100), copper % 100
    if g > 0 then return string.format("%dg %ds", g, s) end
    if s > 0 then return string.format("%ds %dc", s, c) end
    return string.format("%dc", c)
end

function Tax:Note()
    local owed = self:MyOwed()
    if owed <= 0 then self.noted = nil return end
    if self.noted and owed <= self.noted then return end
    self.noted = owed
    GW.Print(string.format("you owe the guild %s (bank tax %d%%). A gold deposit to the guild bank pays it.",
        Tax.Coins(owed), self:Rate()))
end
Tax.NoteSoon = GW.Debounce(3, function() GW.SafeCall(Tax.Note, Tax) end)

function Tax:Pay()
    local owed = self:MyOwed()
    if owed <= 0 or not Bank:IsOpen() or not DepositGuildBankMoney then return false end
    if (GetMoney and GetMoney() or 0) < owed then
        GW.Print("you do not carry enough gold to pay " .. Tax.Coins(owed) .. ".")
        return false
    end
    DepositGuildBankMoney(owed)
    GW.Print("paid " .. Tax.Coins(owed) .. " of bank tax.")
    return true
end

GW:On("BANK_CHANGED", "bank-tax", function()
    if Tax:On() then Tax:NoteSoon(); Tax:ShareSoon() end
end)

GW:RegisterEvent("AUCTION_HOUSE_CLOSED", function() C_Timer.After(2, function() Tax:ShareSoon() end) end)
GW:On("LOGIN", "bank-tax-prices", function()
    local b = store()
    if b then b.taxValue = nil end
    C_Timer.After(30, function() Tax:ShareSoon() end)
end)
