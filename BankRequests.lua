local _, ns = ...
local GW = ns.GW
local Bank = GW.Bank

local Req = {}
GW.BankRequests = Req

Req.OPEN_PER = 10
Req.MAX_N = 1000
Req.NOTE_MAX = 50
Req.KEEP_DAYS = 14
Req.MAX = 100
Req.TAKEOVER = 60
local FUTURE = 300
local MAX_ITEM_ID = 10000000
local ACTIVE = { open = true, claimed = true }
Req.ACTIVE = ACTIVE
local STATES = { open = true, claimed = true, done = true, declined = true, cancelled = true }

local now = GW.Now
local b36, from36 = Bank.b36, Bank.from36
local function me() return GW.Roster:OwnKey() end
local function store() local b = Bank.Store(); return b and b.requests end
local function keyOf(name) return type(name) == "string" and name ~= "" and GW.Roster:Resolve(name) or nil end

local function int(v, lo, hi)
    v = tonumber(v)
    if not v or v ~= v or v % 1 ~= 0 or v < lo or v > hi then return nil end
    return v
end

function Req:IsOfficer(key) return GW.GuildConfig:IsOfficer(key) end

function Req:CanFill(key) return GW.GuildConfig:CanFill(key) end

local function perMember() return GW.GuildConfig:Get("perMember") or Req.OPEN_PER end

local function openCount(who)
    local n = 0
    for _, r in pairs(store() or {}) do
        if r.who == who and ACTIVE[r.st] then n = n + 1 end
    end
    return n
end

local function clean(v, who)
    if type(v) ~= "table" then return nil end
    local id = Bank.CleanText(v.id, 20)
    local item, n = int(v.item, 1, MAX_ITEM_ID - 1), int(v.n, 1, Req.MAX_N)
    who = who or keyOf(v.who)
    if not (id and item and n and who) then return nil end
    local t = now()
    local r = {
        id = id, who = who, item = item, n = n, note = Bank.CleanText(v.note, Req.NOTE_MAX),
        st = STATES[v.st] and v.st or "open", by = keyOf(v.by),
        ts = math.min(tonumber(v.ts) or t, t + FUTURE), at = math.min(tonumber(v.at) or t, t + FUTURE),
    }
    if r.st == "claimed" and not r.by then r.st = "open" end
    if r.st == "open" then r.by = nil end
    return r
end

function Req:Apply(act, data, by)
    local reqs = store()
    if not reqs or type(data) ~= "table" or not by then return nil end
    local t = now()
    if act == "new" then
        local r = clean(data, by)
        if not r or reqs[r.id] or openCount(by) >= perMember() then return nil end
        r.st, r.by, r.at = "open", nil, r.ts
        reqs[r.id] = r
        self:Prune()
        return r
    end
    local r = reqs[Bank.CleanText(data.id, 20) or ""]
    if not r then return nil end
    local at = math.min(tonumber(data.at) or t, t + FUTURE)
    if act == "clm" then
        if by == r.who or not self:CanFill(by) then return nil end
        if r.st == "open" then
            r.st, r.by, r.cat = "claimed", by, at
        elseif r.st == "claimed" and r.by ~= by and math.abs(at - (r.cat or at)) <= self.TAKEOVER
            and (at < (r.cat or 0) or (at == r.cat and by < r.by)) then
            r.by, r.cat = by, at
        else
            return nil
        end
    elseif act == "unc" then
        if r.st ~= "claimed" or r.by ~= by then return nil end
        r.st, r.by, r.cat = "open", nil, nil
    elseif act == "done" then
        if not ACTIVE[r.st] or not (by == r.by or by == r.who or self:IsOfficer(by)) then return nil end
        r.st, r.by = "done", by
    elseif act == "dec" then
        if not ACTIVE[r.st] or not self:IsOfficer(by) then return nil end
        r.st, r.by = "declined", by
    elseif act == "can" then
        if not ACTIVE[r.st] or by ~= r.who then return nil end
        r.st = "cancelled"
    else
        return nil
    end
    r.at = math.max(r.at or 0, at)
    return r
end

function Req:Prune()
    local reqs = store()
    if not reqs then return end
    local cutoff = now() - self.KEEP_DAYS * 86400
    local list = {}
    for id, r in pairs(reqs) do
        if not ACTIVE[r.st] and (r.at or 0) < cutoff then reqs[id] = nil else list[#list + 1] = r end
    end
    if #list > self.MAX then
        table.sort(list, function(a, b)
            if (ACTIVE[a.st] == true) ~= (ACTIVE[b.st] == true) then return not ACTIVE[a.st] end
            return (a.at or 0) < (b.at or 0)
        end)
        for i = 1, #list - self.MAX do reqs[list[i].id] = nil end
    end
end

local function send(fields) Bank.Send(table.concat(fields, "^")) end

local RANK = { open = 1, claimed = 2, done = 3, declined = 3, cancelled = 3 }

function Req:OnMessage(by, kind, f)
    if not by or by == me() then return end
    local changed
    if kind == "rn" then
        local r = self:Apply("new", { id = f[2], item = f[3], n = f[4], ts = from36(f[5]), note = f[6] }, by)
        if r then
            changed = true
            if self:IsOfficer(me()) and Bank:CountOf(r.item) > 0 and GW.Orders then
                GW.Print(string.format("%s asks the guild bank for %s x%d. /gw bank", GW.Orders.NameOf(by),
                    GW.Orders.ItemText(r.item), r.n))
            end
        end
    elseif kind == "rs" then
        local r = self:Apply(f[2], { id = f[3], at = from36(f[4]) }, by)
        if r then
            changed = true
            if r.who == me() and GW.Orders then
                local what = ({ clm = "will send you", done = "sent you", dec = "declined your request for",
                    unc = "gave back your request for" })[f[2]]
                if what then GW.Print(string.format("%s %s %s x%d.", GW.Orders.NameOf(by), what, GW.Orders.ItemText(r.item), r.n)) end
            end
        end
    elseif kind == "rh" then
        local r = clean({ id = f[2], item = f[3], n = f[4], st = f[5], by = f[6], ts = from36(f[7]), at = from36(f[8]),
            who = f[9], note = f[10] })
        if r then
            self.heardHave = self.heardHave or {}
            self.heardHave[r.id] = now()
            changed = self:Merge(r, by)
        end
    elseif kind == "rask" then
        self:OnAsk()
    elseif kind == "rfp" then
        self:OnFingerprint(tonumber(f[2]), tonumber(f[3]))
    end
    if changed then self:Changed() end
end

function Req:Merge(r, by)
    local reqs, m = store(), me()
    if not reqs then return false end
    local mine = reqs[r.id]
    if r.st == "declined" and not (r.by and self:IsOfficer(r.by)) then return false end
    if not mine then
        if GW.Roster:Get(by) and ACTIVE[r.st] and r.who ~= m and openCount(r.who) < perMember() then
            reqs[r.id] = r
            return true
        end
        return false
    end
    if mine.who ~= r.who then return false end
    if (mine.who == m or mine.by == m) and ACTIVE[r.st] then return false end
    if mine.who == m and r.st ~= "done" and r.st ~= "declined" then return false end
    if (r.at or 0) <= (mine.at or 0) or (RANK[r.st] or 0) <= (RANK[mine.st] or 0) then return false end
    mine.st, mine.by, mine.at = r.st, r.by, r.at
    return true
end

Req.FP_DAYS = 3

function Req:Fingerprint()
    local sum, n = 0, 0
    local since = now() - self.FP_DAYS * 86400
    local Hash, MOD = GW.Comm.Hash, GW.Comm.HASH_MOD
    for id, r in pairs(store() or {}) do
        if ACTIVE[r.st] or (r.at or 0) >= since then
            sum = (sum + Hash(id .. ":" .. (r.st or "") .. ":" .. math.floor(r.at or 0) .. ":" .. (r.by or ""))) % MOD
            n = n + 1
        end
    end
    return sum, n
end

function Req:OnFingerprint(h, n)
    self.lastAsk = now()
    if not (h and n and store()) or self.fpPending then return end
    local mh, mn = self:Fingerprint()
    if mh == h and mn == n then return end
    self.fpPending = true
    local heardAt = now()
    C_Timer.After(math.random(2, 8), function()
        self.fpPending = false
        if (self.askHeard or 0) >= heardAt then return end
        Bank.Send("B^rask")
        self:OnAsk()
    end)
end

function Req:OnAsk()
    self.lastAsk, self.askHeard = now(), now()
    if self.answerPending then return end
    self.answerPending = true
    local asked = now()
    local function answer(relay)
        local m, list = me(), {}
        local heard = self.heardHave or {}
        local since = now() - self.KEEP_DAYS * 86400
        for _, r in pairs(store() or {}) do
            local live = ACTIVE[r.st] or (r.at or 0) >= since
            local close = (r.who == m or r.by == m or (GW.Alts and GW.Alts:IsMine(r.who))) and true or false
            if live and close ~= relay and (not relay or (heard[r.id] or 0) < asked) then
                list[#list + 1] = r
            end
        end
        if #list == 0 then return end
        table.sort(list, function(a, b)
            if (ACTIVE[a.st] == true) ~= (ACTIVE[b.st] == true) then return ACTIVE[a.st] == true end
            return (a.at or 0) > (b.at or 0)
        end)
        for i = 1, math.min(#list, 30) do
            local r = list[i]
            send({ "B", "rh", r.id, r.item, r.n, r.st, r.by or "", b36(r.ts), b36(r.at), r.who, r.note or "" })
        end
    end
    C_Timer.After(math.random(2, 6), function() answer(false) end)
    C_Timer.After(math.random(9, 18), function()
        self.answerPending = false
        answer(true)
    end)
end

local systems, systemOrder = {}, {}

function Req:RegisterSystem(name, def)
    if not systems[name] then systemOrder[#systemOrder + 1] = name end
    systems[name] = def
    self:Changed()
end

function Req:SystemLabel(sys) return sys == "gw" and "Workshop" or (systems[sys] and systems[sys].label) or sys end

function Req:All()
    local out = {}
    for _, r in pairs(store() or {}) do
        out[#out + 1] = { sys = "gw", id = r.id, who = r.who, item = r.item, n = r.n, note = r.note, st = r.st,
                          by = r.by, ts = r.ts, at = r.at }
    end
    for _, name in ipairs(systemOrder) do
        local list = GW.SafeCall(systems[name].list)
        for _, r in ipairs(type(list) == "table" and list or {}) do
            r.sys = name
            out[#out + 1] = r
        end
    end
    return out
end

function Req:Rows(view)
    local m, rows = me(), {}
    for _, r in ipairs(self:All()) do
        local take = (view == "mine" and r.who == m) or (view == "open" and ACTIVE[r.st]) or view == "all" or view == nil
        if take then rows[#rows + 1] = r end
    end
    table.sort(rows, function(a, b)
        if (ACTIVE[a.st] == true) ~= (ACTIVE[b.st] == true) then return ACTIVE[a.st] == true end
        return (a.ts or 0) > (b.ts or 0)
    end)
    return rows
end

function Req:WaitingCount()
    local m, n = me(), 0
    for _, r in ipairs(self:All()) do
        if not r.stale and ((r.st == "claimed" and r.by == m)
            or (r.st == "open" and r.who ~= m and Bank:CountOf(r.item) > 0)) then
            n = n + 1
        end
    end
    return n
end

function Req:Get(id) return (store() or {})[id] end

local counter = 0
local function newId()
    counter = counter + 1
    return string.format("%X%03X%02X", now(), math.random(0, 0xFFF), counter % 256)
end

function Req:Place(item, n, note)
    item = int(item, 1, MAX_ITEM_ID - 1)
    n = math.max(1, math.min(self.MAX_N, math.floor(tonumber(n) or 1)))
    if not item then return nil, "That is not an item." end
    local m = me()
    if not (m and store()) then return nil, "Your guild is still loading. Try again in a moment." end
    if openCount(m) >= perMember() then return nil, string.format("You already have %d open bank requests.", openCount(m)) end
    local t = now()
    local r = self:Apply("new", { id = newId(), item = item, n = n, note = note, ts = t }, m)
    if not r then return nil, "The request could not be placed." end
    send({ "B", "rn", r.id, r.item, r.n, b36(r.ts), r.note or "" })
    self:Changed()
    return r
end

local ACTS = { claim = "clm", unclaim = "unc", done = "done", decline = "dec", cancel = "can" }

function Req:Act(req, what)
    if type(req) == "table" and req.sys and req.sys ~= "gw" then
        local sys = systems[req.sys]
        if sys and sys.act then GW.SafeCall(sys.act, req, what) end
        self:Changed()
        return true
    end
    local id = type(req) == "table" and req.id or req
    local act = ACTS[what] or what
    local at = now()
    if not self:Apply(act, { id = id, at = at }, me()) then return false end
    send({ "B", "rs", act, id, b36(at) })
    self:Changed()
    return true
end

function Req:ActionsFor(r)
    local m, out = me(), {}
    if r.stale then return out end
    local function add(label, what, primary) out[#out + 1] = { label, what, primary } end
    if r.sys == "gw" then
        if r.st == "open" and r.who ~= m and self:CanFill(m) then add("I'll send it", "claim", true) end
        if r.st == "claimed" and r.by == m then
            add("Mark sent", "done", true)
            add("Give back", "unclaim")
        end
        if ACTIVE[r.st] and r.who == m then
            add("Got it", "done", r.st == "claimed")
            add("Cancel", "cancel")
        end
        if ACTIVE[r.st] and r.who ~= m and r.by ~= m and self:IsOfficer(m) then add("Decline", "decline") end
    else
        if r.st == "open" and r.who == m then add("Cancel", "cancel") end
        if r.st == "open" and r.canOfficer then
            add("Mark sent", "done", true)
            add("Decline", "decline")
        end
    end
    return out
end

function Req:MyClaims()
    local m, out = me(), {}
    for _, r in pairs(store() or {}) do
        if r.st == "claimed" and r.by == m then out[#out + 1] = r end
    end
    table.sort(out, function(a, b) return (a.ts or 0) < (b.ts or 0) end)
    return out
end

function Req:OnTrade(partner, gaveIds)
    if not partner then return end
    for _, r in ipairs(self:MyClaims()) do
        if r.who == partner and gaveIds[r.item] then
            self:Act(r.id, "done")
            GW.Print(string.format("bank request for %s: sent.", GW.Orders and GW.Orders.ItemText(r.item) or r.item))
        end
    end
end

Req.Changed = GW.Debounce(0.2, function() GW:Fire("BANK_REQUESTS_CHANGED") end)

GW:On("LOGIN", "bank-requests", function()
    C_Timer.After(15, function() Req:Prune(); Req:Changed() end)
    C_Timer.NewTicker(60, function()
        if not (IsInGuild() and store() and Req.lastAsk) then return end
        Req.nextAsk = Req.nextAsk or (1800 + math.random(0, 300))
        if now() - Req.lastAsk >= Req.nextAsk then
            Req.lastAsk, Req.nextAsk = now(), nil
            local h, n = Req:Fingerprint()
            Bank.Send("B^rfp^" .. h .. "^" .. n)
        end
    end)
end)
