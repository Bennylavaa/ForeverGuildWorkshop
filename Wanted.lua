local _, ns = ...
local GW = ns.GW

local Wanted = {}
GW.Wanted = Wanted

Wanted.OPEN_PER  = 5
Wanted.MAX_ITEMS = 8
Wanted.MAX_N     = 10000
Wanted.NOTE_MAX  = 50
Wanted.OPEN_DAYS = 30
Wanted.KEEP_DAYS = 14
Wanted.MAX       = 100
Wanted.HAVE_MAX  = 20
Wanted.PLEDGE_MAX = 40
local FUTURE = 300
local MAX_ITEM_ID = 10000000
local ACTIVE = { open = true }
Wanted.ACTIVE = ACTIVE
local STATES = { open = true, done = true, cancelled = true }

local now = GW.Now
local function me() return GW.Roster:OwnKey() end
local function keyOf(name) return type(name) == "string" and name ~= "" and GW.Roster:Resolve(name) or nil end

local DIGITS = "0123456789abcdefghijklmnopqrstuvwxyz"
local function b36(n)
    n = math.floor(tonumber(n) or 0)
    if n <= 0 then return "0" end
    local s = ""
    while n > 0 do
        local d = n % 36
        s = DIGITS:sub(d + 1, d + 1) .. s
        n = math.floor(n / 36)
    end
    return s
end
local function from36(s) return type(s) == "string" and s ~= "" and tonumber(s, 36) or nil end

local function int(v, lo, hi)
    v = tonumber(v)
    if not v or v ~= v or v % 1 ~= 0 or v < lo or v > hi then return nil end
    return v
end

local function cleanText(v, max)
    if type(v) ~= "string" then return nil end
    v = v:gsub("[%c%^|]", ""):gsub("^%s+", ""):gsub("%s+$", "")
    if v == "" then return nil end
    if #v > max then
        v = v:sub(1, max)
        while #v > 0 and v:byte(#v) >= 128 and v:byte(#v) < 192 do v = v:sub(1, -2) end
        if #v > 0 and v:byte(#v) >= 192 then v = v:sub(1, -2) end
    end
    return v
end

local function store()
    local s = GW:Store()
    if not s then return nil end
    s.wanted = s.wanted or {}
    return s.wanted
end
Wanted.Store = store

local function isOfficer(key) return GW.GuildConfig and GW.GuildConfig:IsOfficer(key) or false end

local function itemsText(it)
    local parts = {}
    for i = 1, #it - 1, 2 do parts[#parts + 1] = it[i] .. ":" .. it[i + 1] end
    return table.concat(parts, ",")
end
local function cleanItems(v)
    local out, seen = {}, {}
    if type(v) == "string" then
        for id, n in v:gmatch("(%d+):(%d+)") do
            id, n = int(id, 1, MAX_ITEM_ID - 1), int(n, 1, Wanted.MAX_N)
            if id and n and not seen[id] and #out < Wanted.MAX_ITEMS * 2 then
                seen[id] = true
                out[#out + 1] = id
                out[#out + 1] = n
            end
        end
    elseif type(v) == "table" then
        for i = 1, #v - 1, 2 do
            local id, n = int(v[i], 1, MAX_ITEM_ID - 1), int(v[i + 1], 1, Wanted.MAX_N)
            if id and n and not seen[id] and #out < Wanted.MAX_ITEMS * 2 then
                seen[id] = true
                out[#out + 1] = id
                out[#out + 1] = n
            end
        end
    end
    return #out > 0 and out or nil
end

local function clean(v, who)
    if type(v) ~= "table" then return nil end
    local id = cleanText(v.id, 20)
    who = who or keyOf(v.who)
    local it = cleanItems(v.it)
    if not (id and who and it) then return nil end
    local t = now()
    return {
        id = id, who = who, it = it,
        fr = int(v.fr, 1, 2 * MAX_ITEM_ID - 1),
        note = cleanText(v.note, Wanted.NOTE_MAX),
        st = STATES[v.st] and v.st or "open",
        ts = math.min(tonumber(v.ts) or t, t + FUTURE),
        at = math.min(tonumber(v.at) or tonumber(v.ts) or t, t + FUTURE),
        c = {},
    }
end

function Wanted.StateOf(p, t)
    if p.st == "open" and ((t or now()) - (p.ts or 0)) > Wanted.OPEN_DAYS * 86400 then return "expired" end
    return p.st
end
function Wanted.IsActive(p, t) return Wanted.StateOf(p, t) == "open" end

local function openCount(who)
    local n, t = 0, now()
    for _, p in pairs(store() or {}) do
        if p.who == who and Wanted.IsActive(p, t) then n = n + 1 end
    end
    return n
end

local function needOf(p, item)
    for i = 1, #p.it - 1, 2 do if p.it[i] == item then return p.it[i + 1] end end
end

function Wanted:Apply(act, data, by)
    local posts = store()
    if not posts or type(data) ~= "table" or not by then return nil end
    local t = now()
    if act == "new" then
        local p = clean(data, by)
        if not p or posts[p.id] or openCount(by) >= self.OPEN_PER then return nil end
        p.st, p.at = "open", p.ts
        posts[p.id] = p
        self:Prune()
        return p
    end
    local p = posts[cleanText(data.id, 20) or ""]
    if not p then return nil end
    local at = math.min(tonumber(data.at) or t, t + FUTURE)
    if act == "c" then
        local item = int(data.item, 1, MAX_ITEM_ID - 1)
        local pl, sent = int(data.p, 0, self.MAX_N), int(data.s, 0, self.MAX_N)
        if not (item and pl and sent) or by == p.who or not Wanted.IsActive(p, t) or not needOf(p, item) then return nil end
        p.c = p.c or {}
        local mine = p.c[by] or {}
        local e = mine[item]
        if e and (e.at or 0) > at then return nil end
        if pl == 0 and sent == 0 then
            mine[item] = nil
        else
            mine[item] = { p = math.max(pl, sent), s = sent, at = at }
        end
        p.c[by] = next(mine) and mine or nil
        return p
    elseif act == "done" or act == "can" then
        if not Wanted.IsActive(p, t) or not (by == p.who or isOfficer(by)) then return nil end
        p.st = act == "done" and "done" or "cancelled"
        p.by = by
    else
        return nil
    end
    p.at = math.max(p.at or 0, at)
    return p
end

function Wanted:Prune()
    local posts = store()
    if not posts then return end
    local t = now()
    local cutoff = t - self.KEEP_DAYS * 86400
    local list = {}
    for id, p in pairs(posts) do
        if not Wanted.IsActive(p, t) and math.max(p.at or 0, (p.ts or 0) + self.OPEN_DAYS * 86400) < cutoff then
            posts[id] = nil
        else
            list[#list + 1] = p
        end
    end
    if #list > self.MAX then
        table.sort(list, function(a, b)
            local aa, ba = Wanted.IsActive(a, t), Wanted.IsActive(b, t)
            if aa ~= ba then return not aa end
            return (a.at or 0) < (b.at or 0)
        end)
        for i = 1, #list - self.MAX do posts[list[i].id] = nil end
    end
end

function Wanted:Items(p, key)
    key = key or me()
    local out = {}
    for i = 1, #p.it - 1, 2 do
        local id = p.it[i]
        local e = { itemID = id, need = p.it[i + 1], pledged = 0, sent = 0, mine = 0, mineSent = 0 }
        for k, list in pairs(p.c or {}) do
            local x = list[id]
            if x then
                e.pledged = e.pledged + (x.p or 0)
                e.sent = e.sent + (x.s or 0)
                if k == key then e.mine, e.mineSent = x.p or 0, x.s or 0 end
            end
        end
        out[#out + 1] = e
    end
    return out
end

function Wanted:Givers(p)
    local out = {}
    for k, list in pairs(p.c or {}) do
        local e = { key = k, list = {}, total = 0 }
        for id, x in pairs(list) do
            e.list[#e.list + 1] = { itemID = id, p = x.p or 0, s = x.s or 0 }
            e.total = e.total + (x.p or 0)
        end
        out[#out + 1] = e
    end
    table.sort(out, function(a, b) return a.total > b.total end)
    return out
end

function Wanted:Owed(p, key)
    key = key or me()
    local out = {}
    for _, e in ipairs(self:Items(p, key)) do
        if e.mine > e.mineSent then out[#out + 1] = { itemID = e.itemID, need = e.mine - e.mineSent } end
    end
    return out
end

local function myLines()
    local rec = GW.Data:Get(me() or "")
    return rec and rec.profs or {}
end
function Wanted:HowICanHelp(item)
    for line in pairs(myLines()) do
        if GW.Data.GatheredBy(line, item) then return "gather", line end
    end
    local m = me()
    for _, k in ipairs(GW.Data:CraftersForItem(item)) do
        if k == m then return "craft" end
    end
    if (GW.Orders and GW.Orders.ItemCount(item) or 0) > 0 then return "have" end
end

function Wanted:CanHelp(p)
    if p.who == me() or not Wanted.IsActive(p) then return false end
    for _, e in ipairs(self:Items(p)) do
        if e.pledged < e.need and self:HowICanHelp(e.itemID) then return true end
    end
    return false
end

function Wanted:Get(id) return (store() or {})[id] end

function Wanted:Rows(view)
    local m, t, rows = me(), now(), {}
    for _, p in pairs(store() or {}) do
        local active = Wanted.IsActive(p, t)
        local take
        if view == "mine" then take = p.who == m
        elseif view == "forme" then take = active and ((p.c and p.c[m]) or self:CanHelp(p))
        else take = active end
        if take then rows[#rows + 1] = p end
    end
    table.sort(rows, function(a, b)
        local aa, ba = Wanted.IsActive(a, t), Wanted.IsActive(b, t)
        if aa ~= ba then return aa end
        return (a.ts or 0) > (b.ts or 0)
    end)
    return rows
end

function Wanted:NewCount()
    local s = GW:Store()
    local seen = s and s.wantedSeen or {}
    local n, m = 0, me()
    for _, p in pairs(store() or {}) do
        if not seen[p.id] and not (p.c and p.c[m]) and self:CanHelp(p) then n = n + 1 end
    end
    return n
end
function Wanted:MarkSeen(id)
    local s = GW:Store()
    if not s or not id then return end
    s.wantedSeen = s.wantedSeen or {}
    if s.wantedSeen[id] then return end
    s.wantedSeen[id] = true
    local posts = store() or {}
    for k in pairs(s.wantedSeen) do if not posts[k] then s.wantedSeen[k] = nil end end
    self:Changed()
end

function Wanted:NewSince(since)
    local out = {}
    for _, p in pairs(store() or {}) do
        if (p.ts or 0) >= since and self:CanHelp(p) then out[#out + 1] = p end
    end
    return out
end

function Wanted.ItemsText(p, max)
    local parts = {}
    max = max or 3
    for i = 1, #p.it - 1, 2 do
        if #parts >= max then
            parts[#parts + 1] = "+" .. ((#p.it / 2) - max) .. " more"
            break
        end
        parts[#parts + 1] = (GW.Data.ItemName(p.it[i]) or ("item " .. p.it[i])) .. " x" .. p.it[i + 1]
    end
    return table.concat(parts, ", ")
end

local function send(fields)
    local msg = table.concat(fields, "^")
    if #msg > 250 then
        local note = fields[#fields] or ""
        fields[#fields] = cleanText(note, math.max(0, #note - (#msg - 250))) or ""
        msg = table.concat(fields, "^")
    end
    if GW.Comm and #msg <= 255 then GW.Comm:Send(msg, "GUILD") end
end

local function split(s)
    local out = {}
    for field in (s .. "^"):gmatch("([^%^]*)%^") do out[#out + 1] = field end
    return out
end

local RANK = { open = 1, done = 2, cancelled = 2 }

function Wanted:OnMessage(by, body)
    if not by or by == me() then return end
    local f = split(body or "")
    local kind = f[1]
    local changed
    if kind == "n" then
        local p = self:Apply("new", { id = f[2], ts = from36(f[3]), fr = f[4], it = f[5], note = f[6] }, by)
        if p then
            changed = true
            if self:CanHelp(p) and not (GW.settings and GW.settings.wantedQuiet) then
                GW.Print(string.format("%s is looking for %s. /gw wanted", GW.Orders.NameOf(by), Wanted.ItemsText(p)))
            end
        end
    elseif kind == "c" then
        local p = self:Apply("c", { id = f[2], item = f[3], p = f[4], s = f[5], at = from36(f[6]) }, by)
        if p then
            changed = true
            if p.who == me() then
                local item, pl = tonumber(f[3]), tonumber(f[4]) or 0
                if pl > 0 then
                    GW.Print(string.format("%s will send you %s x%d.", GW.Orders.NameOf(by), GW.Orders.ItemText(item), pl))
                end
            end
        end
    elseif kind == "s" then
        changed = self:Apply(f[2], { id = f[3], at = from36(f[4]) }, by) ~= nil
    elseif kind == "ask" then
        self:OnAsk()
    elseif kind == "fp" then
        self:OnFingerprint(tonumber(f[2]), tonumber(f[3]))
    elseif kind == "h" then
        local p = clean({ id = f[2], who = f[3], ts = from36(f[4]), at = from36(f[5]), st = f[6], fr = f[7], it = f[8], note = f[9] })
        if p then
            self.heardHave = self.heardHave or {}
            self.heardHave[p.id] = now()
            changed = self:Merge(p, by)
        end
    elseif kind == "hc" then
        local p = self:Get(f[2] or "")
        local key = keyOf(f[3])
        if p and key and GW.Roster:Get(by) and key ~= me() then
            changed = self:Apply("c", { id = f[2], item = f[4], p = f[5], s = f[6], at = from36(f[7]) }, key) ~= nil
        end
    end
    if changed then self:Changed() end
end

function Wanted:Merge(p, by)
    local posts, m = store(), me()
    if not posts then return false end
    local mine = posts[p.id]
    if not GW.Roster:Get(by) then return false end
    if not mine then
        if Wanted.IsActive(p) and p.who ~= m and openCount(p.who) < self.OPEN_PER then
            posts[p.id] = p
            return true
        end
        return false
    end
    if mine.who ~= p.who or (mine.who == m and not isOfficer(by)) then return false end
    if (RANK[p.st] or 0) <= (RANK[mine.st] or 0) or (p.at or 0) < (mine.at or 0) then return false end
    mine.st, mine.at = p.st, p.at
    return true
end

Wanted.FP_DAYS = 3

function Wanted:Fingerprint()
    local t, sum, n = now(), 0, 0
    local since = t - self.FP_DAYS * 86400
    local Hash, MOD = GW.Comm.Hash, GW.Comm.HASH_MOD
    for id, p in pairs(store() or {}) do
        if Wanted.IsActive(p, t) or (p.at or 0) >= since then
            sum = (sum + Hash(id .. ":" .. (p.st or "") .. ":" .. math.floor(p.at or 0))) % MOD
            n = n + 1
        end
    end
    return sum, n
end

function Wanted:OnFingerprint(h, n)
    self.lastAsk = now()
    if not (h and n and store()) or self.fpPending then return end
    local mh, mn = self:Fingerprint()
    if mh == h and mn == n then return end
    self.fpPending = true
    local heardAt = now()
    C_Timer.After(math.random(2, 8), function()
        self.fpPending = false
        if (self.askHeard or 0) >= heardAt then return end
        GW.Comm:Send("W^ask", "GUILD")
        self:OnAsk()
    end)
end

function Wanted:OnAsk()
    self.lastAsk, self.askHeard = now(), now()
    if self.answerPending then return end
    self.answerPending = true
    local asked = now()
    local function answer(relay)
        local m, t = me(), now()
        local A = GW.Alts
        local heard = self.heardHave or {}
        local posts, pledges = {}, {}
        local since = t - self.KEEP_DAYS * 86400
        for _, p in pairs(store() or {}) do
            local own = (p.who == m or (A and A:IsMine(p.who))) and true or false
            local active = Wanted.IsActive(p, t)
            local live = active or ((p.st == "done" or p.st == "cancelled") and (p.at or 0) >= since)
            local take = live and own ~= relay and (not relay or (heard[p.id] or 0) < asked)
            if take then posts[#posts + 1] = p end
            if active then
                for k, list in pairs(p.c or {}) do
                    local pledger = k == m or (A and A:IsMine(k))
                    if (relay and take) or (not relay and (own or pledger)) then
                        for id, x in pairs(list) do pledges[#pledges + 1] = { p, k, id, x } end
                    end
                end
            end
        end
        table.sort(posts, function(a, b)
            local aa, ba = Wanted.IsActive(a, t), Wanted.IsActive(b, t)
            if aa ~= ba then return aa end
            return (a.at or 0) > (b.at or 0)
        end)
        for i = 1, math.min(#posts, self.HAVE_MAX + 10) do
            local p = posts[i]
            send({ "W", "h", p.id, p.who, b36(p.ts), b36(p.at), p.st, p.fr or "", itemsText(p.it), p.note or "" })
        end
        for i = 1, math.min(#pledges, self.PLEDGE_MAX) do
            local p, k, id, x = unpack(pledges[i])
            send({ "W", "hc", p.id, k, id, x.p or 0, x.s or 0, b36(x.at) })
        end
    end
    C_Timer.After(math.random(3, 7), function() answer(false) end)
    C_Timer.After(math.random(10, 20), function()
        self.answerPending = false
        answer(true)
    end)
end

local counter = 0
local function newId()
    counter = counter + 1
    return string.format("%X%03X%02X", now(), math.random(0, 0xFFF), counter % 256)
end

function Wanted:Post(items, opts)
    opts = opts or {}
    local flat = {}
    for _, e in ipairs(items or {}) do
        flat[#flat + 1] = e.itemID or e[1]
        flat[#flat + 1] = math.max(1, math.min(self.MAX_N, math.floor(tonumber(e.n or e[2]) or 1)))
    end
    local it = cleanItems(flat)
    if not it then return nil, "Add at least one item." end
    local m = me()
    if not (m and store()) then return nil, "Your guild is still loading. Try again in a moment." end
    if openCount(m) >= self.OPEN_PER then
        return nil, string.format("You already have %d open posts. Close one first.", openCount(m))
    end
    local t = now()
    local p = self:Apply("new", { id = newId(), it = it, fr = opts.fr, note = opts.note, ts = t }, m)
    if not p then return nil, "The post could not be made." end
    send({ "W", "n", p.id, b36(p.ts), p.fr or "", itemsText(p.it), p.note or "" })
    self:Changed()
    return p
end

local function sendPledge(p, item)
    local x = p.c and p.c[me()] and p.c[me()][item]
    send({ "W", "c", p.id, item, x and x.p or 0, x and x.s or 0, b36(x and x.at or now()) })
end

function Wanted:Pledge(id, item, n)
    local p = self:Get(id)
    if not p then return false end
    local cur = p.c and p.c[me()] and p.c[me()][item]
    local sent = cur and cur.s or 0
    n = math.max(sent, math.floor(tonumber(n) or 0))
    if not self:Apply("c", { id = id, item = item, p = n, s = sent, at = now() }, me()) then return false end
    sendPledge(p, item)
    self:Changed()
    return true
end

function Wanted:MarkSent(id, list)
    local p = self:Get(id)
    if not p then return false end
    local any = false
    for _, e in ipairs(list or {}) do
        local item, n = e.itemID or e[1], tonumber(e.n or e.need or e[2]) or 0
        if n > 0 and needOf(p, item) then
            local cur = p.c and p.c[me()] and p.c[me()][item]
            local sent = (cur and cur.s or 0) + n
            local pl = math.max(cur and cur.p or 0, sent)
            if self:Apply("c", { id = id, item = item, p = pl, s = sent, at = now() }, me()) then
                sendPledge(p, item)
                any = true
            end
        end
    end
    if any then self:Changed() end
    return any
end

function Wanted:Close(id, how)
    local act = how == "done" and "done" or "can"
    local at = now()
    if not self:Apply(act, { id = id, at = at }, me()) then return false end
    send({ "W", "s", act, id, b36(at) })
    self:Changed()
    return true
end

function Wanted:OnTrade(partner, gave)
    if not partner then return end
    local t = now()
    for _, p in pairs(store() or {}) do
        if p.who == partner and Wanted.IsActive(p, t) then
            local list = {}
            for _, e in ipairs(self:Items(p)) do
                local n = gave[e.itemID] or 0
                local short = math.max(0, e.need - e.sent)
                n = math.min(n, short)
                if n > 0 then
                    list[#list + 1] = { itemID = e.itemID, n = n }
                    gave[e.itemID] = gave[e.itemID] - n
                end
            end
            if #list > 0 and self:MarkSent(p.id, list) then
                GW.Print(string.format("materials for %s: sent %s.", GW.Orders.NameOf(p.who), (function()
                    local parts = {}
                    for _, e in ipairs(list) do parts[#parts + 1] = GW.Orders.ItemText(e.itemID) .. " x" .. e.n end
                    return table.concat(parts, ", ")
                end)()))
            end
        end
    end
end

function Wanted:MyOwed(partner)
    local out, t = {}, now()
    for _, p in pairs(store() or {}) do
        if Wanted.IsActive(p, t) and (not partner or p.who == partner) then
            local owed = self:Owed(p)
            if #owed > 0 then out[#out + 1] = { p = p, owed = owed } end
        end
    end
    table.sort(out, function(a, b) return (a.p.ts or 0) < (b.p.ts or 0) end)
    return out
end

Wanted.Changed = GW.Debounce(0.2, function() GW:Fire("WANTED_CHANGED") end)

GW:On("LOGIN", "wanted", function()
    C_Timer.After(math.random(12, 22), function()
        Wanted:Prune()
        if GW.Comm and store() then GW.Comm:Send("W^ask", "GUILD") end
        Wanted.lastAsk = now()
        Wanted:Changed()
    end)
    C_Timer.NewTicker(60, function()
        if not (IsInGuild() and store() and Wanted.lastAsk) then return end
        Wanted.nextAsk = Wanted.nextAsk or (1800 + math.random(0, 300))
        if now() - Wanted.lastAsk >= Wanted.nextAsk then
            Wanted.lastAsk, Wanted.nextAsk = now(), nil
            local h, n = Wanted:Fingerprint()
            GW.Comm:Send("W^fp^" .. h .. "^" .. n, "GUILD")
        end
    end)
end)
