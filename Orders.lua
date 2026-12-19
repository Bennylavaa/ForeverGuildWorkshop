local _, ns = ...
local GW = ns.GW

local Orders = {}
GW.Orders = Orders

Orders.OPEN_PER  = 5
Orders.MAX_N     = 20
Orders.NOTE_MAX  = 50
Orders.TIP_MAX   = 100000 * 10000
Orders.OPEN_DAYS = 7
Orders.KEEP_DAYS = 14
Orders.MAX       = 200
Orders.HAVE_MAX  = 30
Orders.MAX_RG    = 8
Orders.FUTURE    = 300
Orders.TAKEOVER  = 60
local MAX_ITEM_ID = 10000000

local STATES = { open = true, accepted = true, mats = true, done = true, cancelled = true }
local ACTIVE = { open = true, accepted = true, mats = true }
Orders.ACTIVE = ACTIVE

local now = GW.Now

local function store()
    local s = GW:Store()
    if not s then return nil end
    s.orders = s.orders or {}
    return s.orders
end
Orders.Store = store

local function me() return GW.Roster:OwnKey() end
Orders.Me = me

local function cutBytes(s, max)
    if #s <= max then return s end
    s = s:sub(1, max)
    local i = #s
    while i > 0 do
        local b = s:byte(i)
        if b < 0x80 then break end
        if b >= 0xC0 then
            local need = (b >= 0xF0 and 4) or (b >= 0xE0 and 3) or 2
            if #s - i + 1 < need then s = s:sub(1, i - 1) end
            break
        end
        i = i - 1
    end
    return s
end

local function cleanText(v, max)
    if type(v) ~= "string" then return nil end
    v = v:gsub("[%c|%^]", "")
    v = v:match("^%s*(.-)%s*$")
    v = cutBytes(v, max)
    if v == "" then return nil end
    return v
end
Orders.CleanText = cleanText

local function int(v, lo, hi)
    v = tonumber(v)
    if not v or v ~= v or v % 1 ~= 0 or v < lo or v > hi then return nil end
    return v
end

local function finite(v)
    v = tonumber(v)
    if v and v == v and v ~= math.huge and v ~= -math.huge then return v end
end

local function cleanRg(t)
    if type(t) == "string" then
        local flat = {}
        for id, n in t:gmatch("(%d+):(%d+)") do
            flat[#flat + 1] = tonumber(id)
            flat[#flat + 1] = tonumber(n)
        end
        t = flat
    end
    if type(t) ~= "table" then return nil end
    local out = {}
    for i = 1, math.min(#t, Orders.MAX_RG * 2) - 1, 2 do
        local id, n = int(t[i], 1, MAX_ITEM_ID - 1), int(t[i + 1], 1, 1000)
        if not (id and n) then return nil end
        out[#out + 1] = id
        out[#out + 1] = n
    end
    return #out > 0 and out or nil
end
Orders.CleanReagents = cleanRg

local function rgText(rg)
    local parts = {}
    for i = 1, #(rg or {}) - 1, 2 do parts[#parts + 1] = rg[i] .. ":" .. rg[i + 1] end
    return table.concat(parts, ",")
end

local function keyOf(name)
    name = cleanText(name, 60)
    return name and GW.Roster:Resolve(name) or nil
end

local function clean(v, who)
    if type(v) ~= "table" then return nil end
    local id = cleanText(v.id, 20)
    local item = int(v.item, 1, 2 * MAX_ITEM_ID - 1)
    local n = int(v.n, 1, Orders.MAX_N)
    who = who or keyOf(v.who)
    if not (id and item and n and who) then return nil end
    local tip = int(v.tip or 0, 0, Orders.TIP_MAX)
    if not tip then return nil end
    local t = now()
    local o = {
        id = id, who = who, item = item, n = n,
        mode = (v.mode == "own") and "own" or "mats",
        tip = tip,
        note = cleanText(v.note, Orders.NOTE_MAX),
        to = keyOf(v.to),
        rg = cleanRg(v.rg),
        y = int(v.y, 1, 1000),
        st = STATES[v.st] and v.st or "open",
        cr = keyOf(v.cr),
        ts = math.min(finite(v.ts) or t, t + Orders.FUTURE),
        at = math.min(finite(v.at) or t, t + Orders.FUTURE),
        acc = finite(v.acc),
    }
    if o.to == who then o.to = nil end
    if o.st == "open" then o.cr, o.acc = nil, nil end
    if (o.st == "accepted" or o.st == "mats") and not o.cr then o.st = "open" end
    if o.st == "mats" and o.mode ~= "mats" then o.st = "accepted" end
    return o
end
Orders.Clean = clean

function Orders.StateOf(o, t)
    if o.st == "open" and (t or now()) - (o.ts or 0) > Orders.OPEN_DAYS * 86400 then return "expired" end
    return o.st
end

function Orders.IsActive(o, t) return ACTIVE[Orders.StateOf(o, t)] == true end

local STEP = { open = 1, accepted = 2, mats = 3, done = 4 }
function Orders.Step(o, t) return STEP[Orders.StateOf(o, t)] or 0 end

local function openCount(who)
    local n, t = 0, now()
    for _, o in pairs(store() or {}) do
        if o.who == who and Orders.IsActive(o, t) then n = n + 1 end
    end
    return n
end

function Orders.Wins(at1, cr1, at2, cr2)
    at1, at2 = at1 or math.huge, at2 or math.huge
    if at1 ~= at2 then return at1 < at2 end
    return (cr1 or "") < (cr2 or "")
end

function Orders:Apply(act, data, by)
    local orders = store()
    if not orders or type(data) ~= "table" or not by then return nil end
    local t = now()
    local at = math.min(finite(data.at) or t, t + self.FUTURE)

    if act == "new" then
        local o = clean(data, by)
        if not o or orders[o.id] or openCount(by) >= self.OPEN_PER then return nil end
        o.st, o.cr, o.acc, o.at = "open", nil, nil, o.ts
        orders[o.id] = o
        self:Prune()
        return o
    end

    local o = orders[cleanText(data.id, 20) or ""]
    if not o then return nil end
    local st = Orders.StateOf(o, t)

    if act == "acc" then
        if by == o.who or (o.to and o.to ~= by) then return nil end
        if at < (o.ts or 0) then return nil end
        local function atOnce(other)
            return other and math.abs(at - other) <= self.TAKEOVER and t - at <= self.TAKEOVER
        end
        if at < (o.rel or 0) then
            if not (st == "open" and o.relBy and by ~= o.relBy and atOnce(o.relAcc)
                    and Orders.Wins(at, by, o.relAcc, o.relBy)) then
                return nil
            end
            o.st, o.cr, o.acc = "accepted", by, at
        elseif st == "open" then
            o.st, o.cr, o.acc = "accepted", by, at
        elseif st == "accepted" and o.cr ~= by and atOnce(o.acc) and Orders.Wins(at, by, o.acc, o.cr) then
            o.cr, o.acc = by, at
        else
            return nil
        end
        o.rg = cleanRg(data.rg) or o.rg
        o.y = int(data.y, 1, 1000) or o.y
    elseif act == "dec" then
        if st ~= "open" or o.to ~= by then return nil end
        o.to = nil
    elseif act == "rel" then
        if o.cr ~= by or not (st == "accepted" or st == "mats") then return nil end
        o.st, o.rel, o.relBy, o.relAcc = "open", math.max(at, o.acc or 0), o.cr, o.acc
        o.cr, o.acc = nil, nil
        if o.to == by then o.to = nil end
    elseif act == "mats" then
        if st ~= "accepted" or o.mode ~= "mats" or not (by == o.who or by == o.cr) then return nil end
        o.st = "mats"
    elseif act == "done" then
        if not (st == "accepted" or st == "mats") or not (by == o.cr or by == o.who) then return nil end
        o.st = "done"
    elseif act == "can" then
        if by ~= o.who or not ACTIVE[st] then return nil end
        o.st = "cancelled"
    else
        return nil
    end
    o.at = math.max(o.at or 0, at)
    return o
end

function Orders:Prune()
    local orders = store()
    if not orders then return end
    local t = now()
    local cutoff = t - self.KEEP_DAYS * 86400
    local list = {}
    for id, o in pairs(orders) do
        if not Orders.IsActive(o, t) and (o.at or 0) < cutoff then
            orders[id] = nil
        else
            list[#list + 1] = o
        end
    end
    if #list > self.MAX then
        table.sort(list, function(a, b)
            local aa, ba = Orders.IsActive(a, t), Orders.IsActive(b, t)
            if aa ~= ba then return not aa end
            return (a.at or 0) < (b.at or 0)
        end)
        for i = 1, #list - self.MAX do orders[list[i].id] = nil end
    end
end

function Orders.IsEnchant(item) return GW.Data.Enchant(item) ~= nil end
function Orders.EnchantItem(recipeID) return GW.Data.ENCHANT + recipeID end

function Orders:CanCraft(item, key)
    key = key or me()
    if not key then return false end
    local ench = GW.Data.Enchant(item)
    local list = ench and GW.Data:CraftersOf(ench) or GW.Data:CraftersForItem(item)
    for _, k in ipairs(list) do
        if k == key then return true end
    end
    return false
end

function Orders:RecipeFor(item, key)
    local ench = GW.Data.Enchant(item)
    if ench then return ench end
    local ids = GW.Data:RecipesForItem(item)
    if #ids <= 1 then return ids[1] end
    local best, bestN
    for _, id in ipairs(ids) do
        local who = GW.Data:CraftersOf(id)
        if key then
            for _, k in ipairs(who) do if k == key then return id end end
        end
        if not bestN or #who > bestN then best, bestN = id, #who end
    end
    return best
end

function Orders:Reagents(item, o, key)
    local out = {}
    if o and o.rg then
        for i = 1, #o.rg - 1, 2 do out[#out + 1] = { itemID = o.rg[i], count = o.rg[i + 1] } end
        return out
    end
    local id = self:RecipeFor(item, (o and (o.cr or o.to)) or key)
    local info = id and GW.Data:RecipeInfo(id)
    for _, r in ipairs(info and info.reagents or {}) do out[#out + 1] = { itemID = r.itemID, count = r.count } end
    return out
end

function Orders:ReagentsFlat(item, key)
    local flat = {}
    for _, r in ipairs(self:Reagents(item, nil, key)) do
        flat[#flat + 1] = r.itemID
        flat[#flat + 1] = r.count
    end
    return #flat > 0 and flat or nil
end

function Orders:KnownYield(item, key)
    if GW.Data.Enchant(item) then return 1 end
    local id = self:RecipeFor(item, key)
    local info = id and GW.Data:RecipeInfo(id)
    local n = info and tonumber(info.outCount)
    return (n and n >= 1) and math.floor(n) or nil
end

function Orders:Yield(o) return o.y or self:KnownYield(o.item, o.cr or o.to) or 1 end
function Orders:Crafts(o) return math.ceil(o.n / self:Yield(o)) end

local function itemCount(id)
    if C_Item and C_Item.GetItemCount then return C_Item.GetItemCount(id) or 0 end
    return GetItemCount and GetItemCount(id) or 0
end
Orders.ItemCount = itemCount

function Orders:Needs(o)
    local out, crafts = {}, self:Crafts(o)
    for _, r in ipairs(self:Reagents(o.item, o)) do
        out[#out + 1] = { itemID = r.itemID, need = r.count * crafts, have = itemCount(r.itemID) }
    end
    return out
end

local systems, systemOrder = {}, {}

function Orders:RegisterSystem(name, def)
    if not systems[name] then systemOrder[#systemOrder + 1] = name end
    systems[name] = def
    self:Changed()
end

function Orders:SystemLabel(sys) return sys == "gw" and "Workshop" or (systems[sys] and systems[sys].label) or sys end

function Orders:All()
    local out, t = {}, now()
    for _, o in pairs(store() or {}) do
        out[#out + 1] = {
            sys = "gw", id = o.id, who = o.who, item = o.item, n = o.n, mode = o.mode, tip = o.tip,
            note = o.note, to = o.to, cr = o.cr, st = Orders.StateOf(o, t), ts = o.ts, at = o.at,
            rg = o.rg, y = o.y, paid = o.paid, raw = o,
        }
    end
    for _, name in ipairs(systemOrder) do
        local list = GW.SafeCall(systems[name].list)
        for _, o in ipairs(type(list) == "table" and list or {}) do
            o.sys = name
            out[#out + 1] = o
        end
    end
    return out
end

function Orders:RoleOf(o)
    local m = me()
    if not m then return nil end
    if o.who == m then return "author" end
    if o.cr == m then return "crafter" end
    if o.st == "open" and o.to == m then return "target" end
    if o.st == "open" and not o.to and self:CanCraft(o.item) then return "can" end
    return nil
end

function Orders:Rows(view, line)
    local rows = {}
    for _, o in ipairs(self:All()) do
        local role = self:RoleOf(o)
        local take
        if view == "mine" then take = role == "author"
        elseif view == "forme" then take = role == "crafter" or role == "target" or role == "can"
        else take = ACTIVE[o.st] == true end
        if take and line then
            local rid = self:RecipeFor(o.item, o.cr or o.to)
            take = rid ~= nil and GW.Data:RecipeLine(rid) == line
        end
        if take then
            o.role = role
            rows[#rows + 1] = o
        end
    end
    table.sort(rows, function(a, b)
        local aa, ba = ACTIVE[a.st] == true, ACTIVE[b.st] == true
        if aa ~= ba then return aa end
        return (a.ts or 0) > (b.ts or 0)
    end)
    return rows
end

function Orders:InboxCount()
    local n = 0
    for _, o in ipairs(self:All()) do
        local role = self:RoleOf(o)
        if (role == "crafter" and (o.st == "accepted" or o.st == "mats")) or role == "target" or role == "can" then
            n = n + 1
        end
    end
    return n
end

function Orders:Get(id) return (store() or {})[id] end

local function split(s)
    local out = {}
    for field in (s .. "^"):gmatch("([^%^]*)%^") do out[#out + 1] = field end
    return out
end

local function send(fields)
    local msg = table.concat(fields, "^")
    if #msg > 250 and fields.rgAt then
        fields[fields.rgAt] = ""
        msg = table.concat(fields, "^")
    end
    if #msg > 250 and fields.noteAt then
        local over = #msg - 250
        fields[fields.noteAt] = cutBytes(fields[fields.noteAt], math.max(0, #fields[fields.noteAt] - over))
        msg = table.concat(fields, "^")
    end
    if GW.Comm then GW.Comm:Send(msg, "GUILD") end
end

local function wireOrder(kind, o, extra)
    local f = { "O", kind, o.id, o.item, o.n, o.mode, o.tip or 0, o.to or "", o.y or "", math.floor(o.ts or now()),
                rgText(o.rg) }
    f.rgAt = #f
    for _, v in ipairs(extra or {}) do f[#f + 1] = v end
    f[#f + 1] = o.note or ""
    f.noteAt = #f
    return f
end

function Orders:OnMessage(by, body)
    local f = split(body)
    local kind = f[1]
    if not by or by == me() then return end
    if kind == "new" then
        local o = self:Apply("new", { id = f[2], item = f[3], n = f[4], mode = f[5], tip = f[6], to = f[7],
            y = f[8], ts = f[9], rg = f[10], note = f[11] }, by)
        if o then self:Notify("new", o, by); self:Changed() end
    elseif kind == "act" then
        local what, id = f[2], f[3]
        local known = self:Get(id or "")
        local before = known and known.cr
        local o = self:Apply(what, { id = id, at = f[4], rg = f[5], y = f[6] }, by)
        if o then
            if what == "acc" and before == me() and o.cr ~= before then
                GW.Print(string.format("%s accepted the order for %s at the same moment, and keeps it.",
                    self.NameOf(by), self.ItemText(o.item)))
            end
            self:Notify(what, o, by)
            self:Changed()
        end
    elseif kind == "ask" then
        self:OnAsk()
    elseif kind == "fp" then
        self:OnFingerprint(tonumber(f[2]), tonumber(f[3]))
    elseif kind == "have" then
        local o = clean({ id = f[2], item = f[3], n = f[4], mode = f[5], tip = f[6], to = f[7], y = f[8], ts = f[9],
            rg = f[10], st = f[11], cr = f[12], acc = f[13], at = f[14], who = f[15], note = f[16] })
        if o then
            self.heardHave = self.heardHave or {}
            self.heardHave[o.id] = now()
            self:Merge(o, by)
        end
    end
end

local RANK = { open = 1, accepted = 2, mats = 3, done = 4 }
function Orders:Merge(o, by)
    local orders, t, m = store(), now(), me()
    if not orders then return end
    local mine = orders[o.id]
    local changed = false
    if not mine then
        local speaks = by == o.who or (o.to and by == o.to) or (o.cr and by == o.cr)
            or (not o.to and o.st == "open" and self:CanCraft(o.item, by))
        if speaks and Orders.IsActive(o, t) and o.who ~= m and o.cr ~= m and (o.to ~= m or by == o.who)
            and openCount(o.who) < self.OPEN_PER then
            orders[o.id] = o
            changed = true
        end
    elseif mine.who == o.who and o.to == mine.to and (o.at or 0) > (mine.at or 0)
        and (ACTIVE[o.st] and mine.who ~= m and mine.cr ~= m
            or o.st == "done" or o.st == "cancelled") then
        local speaks = by == mine.who or (o.cr ~= nil and by == o.cr and (mine.cr == nil or mine.cr == o.cr)
            and (not mine.to or mine.to == o.cr))
        local forward = speaks and RANK[o.st] and RANK[mine.st] and RANK[o.st] > RANK[mine.st]
            and o.cr ~= nil and (mine.cr == nil or mine.cr == o.cr)
        local cancel = o.st == "cancelled" and by == mine.who and ACTIVE[mine.st]
        if forward or cancel then
            mine.st, mine.at = o.st, o.at
            if forward then mine.cr, mine.acc = o.cr, mine.acc or o.acc end
            mine.rg, mine.y = mine.rg or o.rg, mine.y or o.y
            changed = true
        end
    end
    if changed then
        self:Prune()
        self:Changed()
    end
end

Orders.FP_DAYS = 3

function Orders:Fingerprint()
    local t, sum, n = now(), 0, 0
    local since = t - self.FP_DAYS * 86400
    local Hash, MOD = GW.Comm.Hash, GW.Comm.HASH_MOD
    for id, o in pairs(store() or {}) do
        if Orders.IsActive(o, t) or (o.at or 0) >= since then
            sum = (sum + Hash(id .. ":" .. (o.st or "") .. ":" .. math.floor(o.at or 0) .. ":" .. (o.cr or ""))) % MOD
            n = n + 1
        end
    end
    return sum, n
end

function Orders:OnFingerprint(h, n)
    self.lastAsk = now()
    if not (h and n and store()) or self.fpPending then return end
    local mh, mn = self:Fingerprint()
    if mh == h and mn == n then return end
    self.fpPending = true
    local heardAt = now()
    C_Timer.After(math.random(2, 8), function()
        self.fpPending = false
        if (self.askHeard or 0) >= heardAt then return end
        GW.Comm:Send("O^ask", "GUILD")
        self:OnAsk()
    end)
end

function Orders:OnAsk()
    self.lastAsk, self.askHeard = now(), now()
    if self.answerPending then return end
    self.answerPending = true
    local asked = now()
    C_Timer.After(math.random(2, 10), function()
        self.answerPending = false
        local t, m, list = now(), me(), {}
        local heard = self.heardHave or {}
        local since = t - self.KEEP_DAYS * 86400
        for _, o in pairs(store() or {}) do
            if Orders.IsActive(o, t) then
                if o.who == m or o.cr == m or o.to == m then
                    list[#list + 1] = o
                elseif not o.to and o.st == "open" and (heard[o.id] or 0) < asked and self:CanCraft(o.item, m) then
                    list[#list + 1] = o
                end
            elseif (o.st == "done" or o.st == "cancelled") and (o.who == m or o.cr == m) and (o.at or 0) >= since then
                list[#list + 1] = o
            end
        end
        if #list == 0 then return end
        table.sort(list, function(a, b)
            local aa, ba = Orders.IsActive(a, t), Orders.IsActive(b, t)
            if aa ~= ba then return aa end
            return (a.at or 0) > (b.at or 0)
        end)
        for i = 1, math.min(#list, self.HAVE_MAX) do
            local o = list[i]
            send(wireOrder("have", o, { o.st, o.cr or "", o.acc and math.floor(o.acc) or "", math.floor(o.at or t), o.who }))
        end
    end)
end

local counter = 0
local function newId()
    counter = counter + 1
    return string.format("%X%03X%02X", now(), math.random(0, 0xFFF), counter % 256)
end

function Orders.ItemText(item)
    local ench = GW.Data.Enchant(item)
    if ench then
        local link = (C_Spell and C_Spell.GetSpellLink and C_Spell.GetSpellLink(ench)) or (GetSpellLink and GetSpellLink(ench))
        return link or ("[" .. GW.Data.RecipeName(ench) .. "]")
    end
    local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local _, link = getInfo(item)
    return link or ("item:" .. tostring(item))
end

function Orders.NameOf(key)
    local m = GW.Roster:Get(key)
    return (m and m.name) or (key or "?")
end

function Orders:Place(item, opts)
    opts = opts or {}
    item = int(item, 1, 2 * MAX_ITEM_ID - 1)
    if not item then return nil, "That is not an item." end
    local m = me()
    if not (m and store()) then return nil, "Your guild is still loading. Try again in a moment." end
    if openCount(m) >= self.OPEN_PER then
        return nil, string.format("You already have %d open craft orders.", openCount(m))
    end
    local t = now()
    local data = {
        id = newId(), item = item,
        n = math.max(1, math.min(self.MAX_N, math.floor(tonumber(opts.n) or 1))),
        mode = opts.mode == "own" and "own" or "mats",
        tip = math.max(0, math.min(self.TIP_MAX, math.floor(tonumber(opts.tip) or 0))),
        note = cleanText(opts.note, self.NOTE_MAX),
        to = opts.to ~= m and opts.to or nil,
        rg = self:ReagentsFlat(item, opts.to), y = self:KnownYield(item, opts.to), ts = t, at = t,
    }
    local o = self:Apply("new", data, m)
    if not o then return nil, "The order could not be placed." end
    send(wireOrder("new", o))
    self:Changed()
    return o
end

local ACTS = { accept = "acc", decline = "dec", release = "rel", mats = "mats", done = "done", cancel = "can" }

function Orders:Act(order, what)
    if type(order) == "table" and order.sys and order.sys ~= "gw" then
        local sys = systems[order.sys]
        if sys and sys.act then GW.SafeCall(sys.act, order, what) end
        self:Changed()
        return true
    end
    local id = type(order) == "table" and order.id or order
    local act = ACTS[what] or what
    local data = { id = id, at = now() }
    local o = self:Get(id)
    if act == "acc" and o then
        data.rg, data.y = self:ReagentsFlat(o.item, me()), self:KnownYield(o.item, me())
    end
    if not self:Apply(act, data, me()) then return false end
    send({ "O", "act", act, id, math.floor(data.at), rgText(data.rg), data.y or "" })
    self:Changed()
    return true
end

function Orders:CanMove(o)
    return o.sys ~= nil and o.sys ~= "gw" and not o.stale and o.st == "open" and o.who == me()
end

function Orders:MoveToWorkshop(o)
    if not self:CanMove(o) then return nil end
    local new, why = self:Place(o.item, { n = o.n, mode = o.mode, tip = o.tip, note = o.note, to = o.to })
    if not new then
        GW.Print(why or "The order could not be moved.")
        return nil
    end
    self:Act(o, "cancel")
    GW.Print(string.format("moved your order for %s to Guild Workshop. Every Workshop user sees it now, with or without %s.",
        self.ItemText(o.item), self:SystemLabel(o.sys)))
    return new
end

function Orders:MarkPaid(id)
    local o = self:Get(id)
    if o then o.paid = true; self:Changed() end
end

local function sound()
    if PlaySound then pcall(PlaySound, (SOUNDKIT and SOUNDKIT.TELL_MESSAGE) or 3081) end
end

function Orders:Notify(act, o, by)
    local m = me()
    if by == m then return end
    local who, what = self.NameOf(by), self.ItemText(o.item) .. (o.n > 1 and (" x" .. o.n) or "")
    local msg
    if act == "new" then
        if o.to == m then
            msg = string.format("%s asks you to craft %s. /gw orders", who, what)
        elseif not o.to and self:CanCraft(o.item) then
            msg = string.format("%s asks the guild's crafters for %s. /gw orders", who, what)
        end
    elseif o.who == m then
        if act == "acc" and o.cr == by then msg = string.format("%s accepted your order for %s.", who, what)
        elseif act == "dec" then msg = string.format("%s declined your order for %s: it is open to every crafter now.", who, what)
        elseif act == "rel" then msg = string.format("%s gave your order for %s back: it is open again.", who, what)
        elseif act == "done" then msg = string.format("%s finished your order for %s.", who, what)
        elseif act == "mats" then msg = string.format("%s got your materials for %s.", who, what) end
    elseif o.cr == m then
        if act == "mats" then msg = string.format("%s's materials for %s arrived.", who, what)
        elseif act == "can" then msg = string.format("%s cancelled the order for %s.", who, what)
        elseif act == "done" then msg = string.format("%s got the %s you crafted.", who, what) end
    end
    if msg then
        GW.Print(msg)
        if act == "new" or (act == "acc" and o.who == m) then sound() end
    end
end

Orders.Changed = GW.Debounce(0.2, function() GW:Fire("ORDERS_CHANGED") end)

GW:On("LOGIN", "orders", function()
    C_Timer.After(math.random(10, 20), function()
        Orders:Prune()
        if GW.Comm and store() then GW.Comm:Send("O^ask", "GUILD") end
        Orders.lastAsk = now()
        Orders:Changed()
    end)
    C_Timer.NewTicker(60, function()
        if not (IsInGuild() and store() and Orders.lastAsk) then return end
        Orders.nextAsk = Orders.nextAsk or (1800 + math.random(0, 300))
        if now() - Orders.lastAsk >= Orders.nextAsk then
            Orders.lastAsk, Orders.nextAsk = now(), nil
            local h, n = Orders:Fingerprint()
            GW.Comm:Send("O^fp^" .. h .. "^" .. n, "GUILD")
        end
    end)
end)
GW:On("ROSTER_UPDATED", "orders", function() Orders:Changed() end)
