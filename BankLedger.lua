local _, ns = ...
local GW = ns.GW
local Bank = GW.Bank

local Ledger = {}
GW.BankLedger = Ledger

local KEEP = 2000
local SAME_HOUR = 3600 + 120
local SAME_DAY = 86400 + 3720
local LINE_MAX = 200
local HIST_MAX = 300
local TYPES = { d = true, w = true, m = true, r = true, b = true, s = true }
local ITEM_TYPES = { deposit = "d", withdraw = "w", move = "m" }
local MONEY_TYPES = { deposit = "d", withdraw = "w", repair = "r", withdrawForTab = "w", buyTab = "b", depositSummary = "s" }

local now = GW.Now
local b36, from36 = Bank.b36, Bank.from36

local function lines() local b = Bank.Store(); return b and b.ledger end

local function body(e)
    return (e.k or 0) .. "|" .. (e.ty or "") .. "|" .. (e.id or 0) .. "|" .. (e.c or 0) .. "|" .. (e.g or 0) .. "|" .. (e.t2 or 0)
end
local function named(e) return type(e.n) == "string" and e.n ~= "" and e.n ~= "?" end
local function sameWho(a, b)
    if named(a) and named(b) then return a.n == b.n end
    return true
end

local function tolerance(e, t)
    return (t - (e.t or 0)) > 86400 and SAME_DAY or SAME_HOUR
end

function Ledger:Newest()
    local l = lines()
    local last = l and l[#l]
    return last and last.t or 0
end

function Ledger:Merge(list)
    local kept = lines()
    if not kept or type(list) ~= "table" or #list == 0 then return {} end
    local t = now()
    local bySig = {}
    for _, e in ipairs(kept) do
        local s = body(e)
        bySig[s] = bySig[s] or {}
        table.insert(bySig[s], e)
    end
    local taken, new, filled = {}, {}, 0
    local order = {}
    for i, e in ipairs(list) do order[i] = e end
    table.sort(order, function(a, b) return named(a) and not named(b) end)
    for _, e in ipairs(order) do
        local pick, pickD
        local tol = tolerance(e, t)
        for _, c in ipairs(bySig[body(e)] or {}) do
            local d = math.abs((c.t or 0) - (e.t or 0))
            if not taken[c] and d <= tol and sameWho(c, e) and (not pickD or d < pickD) then pick, pickD = c, d end
        end
        if pick then
            taken[pick] = true
            if not named(pick) and named(e) then pick.n = e.n; filled = filled + 1 end
        else
            new[#new + 1] = e
        end
    end
    for _, e in ipairs(new) do
        local line = { k = e.k, t = e.t, ty = e.ty, n = e.n, id = e.id, c = e.c, g = e.g, t2 = e.t2 }
        local pos = #kept + 1
        while pos > 1 and (kept[pos - 1].t or 0) > (line.t or 0) do pos = pos - 1 end
        table.insert(kept, pos, line)
        taken[line] = true
        local s = body(line)
        bySig[s] = bySig[s] or {}
        table.insert(bySig[s], line)
    end
    local excess = #kept - KEEP
    if excess > 0 then
        for _ = 1, excess do table.remove(kept, 1) end
    end
    if #new > 0 or filled > 0 then Bank:Changed() end
    return new
end

local function agoHours(y, mo, d, h)
    return (((tonumber(y) or 0) * 365 + (tonumber(mo) or 0) * 30 + (tonumber(d) or 0)) * 24) + (tonumber(h) or 0)
end

function Ledger:ReadLogs()
    if not Bank:IsOpen() or Bank:External() then return end
    local b = Bank.Store()
    if not b then return end
    local t = now()
    local all = {}
    local function take(k, raw, list)
        local key = table.concat(raw, "\n")
        if key == b.lastRead[k] then return end
        b.lastRead[k] = key
        for _, e in ipairs(list) do all[#all + 1] = e end
    end
    if GetNumGuildBankTransactions and GetGuildBankTransaction then
        for tab = 1, Bank:TabCount() do
            local _, _, viewable = GetGuildBankTabInfo(tab)
            if viewable then
                local raw, list = {}, {}
                for i = 1, tonumber(GetNumGuildBankTransactions(tab)) or 0 do
                    local kind, name, link, count, _, tab2, y, mo, d, h = GetGuildBankTransaction(tab, i)
                    local ty = ITEM_TYPES[kind]
                    local id = Bank.IdOfLink(link)
                    local ago = agoHours(y, mo, d, h)
                    raw[#raw + 1] = table.concat({ kind or "", id or 0, count or 0, tab2 or 0, ago }, "|")
                    if ty and id then
                        list[#list + 1] = { k = tab, t = t - ago * 3600, ty = ty, n = name, id = id,
                            c = tonumber(count) or 1, t2 = ty == "m" and tonumber(tab2) or nil }
                    end
                end
                take(tab, raw, list)
            end
        end
    end
    if GetNumGuildBankMoneyTransactions and GetGuildBankMoneyTransaction then
        local raw, list = {}, {}
        for i = 1, tonumber(GetNumGuildBankMoneyTransactions()) or 0 do
            local kind, name, amount, y, mo, d, h = GetGuildBankMoneyTransaction(i)
            local ty = MONEY_TYPES[kind]
            local ago = agoHours(y, mo, d, h)
            raw[#raw + 1] = table.concat({ kind or "", amount or 0, ago }, "|")
            if ty then list[#list + 1] = { k = 0, t = t - ago * 3600, ty = ty, n = name, g = tonumber(amount) or 0 } end
        end
        take(0, raw, list)
    end
    local new = self:Merge(all)
    if #new > 0 then self:Publish(new) end
end

local function encode(e)
    local n = Bank.CleanText(e.n, 40) or ""
    return table.concat({ e.k or 0, e.ty, n, b36(e.id or 0), b36(e.c or 0), b36(e.g or 0), b36(e.t or 0), e.t2 or "" }, ",")
end

local function decode(s)
    local f = Bank.Split(s, ",")
    local k, ty = tonumber(f[1]), f[2]
    local t = from36(f[7])
    if not (k and k >= 0 and k <= 8 and TYPES[ty] and t) or t > now() + 300 then return nil end
    local id, c, g = from36(f[4]) or 0, from36(f[5]) or 0, from36(f[6]) or 0
    if k > 0 and (id < 1 or id >= 10000000) then return nil end
    return { k = k, ty = ty, n = (f[3] ~= "" and f[3]) or nil, id = id > 0 and id or nil, c = c > 0 and c or nil,
             g = g > 0 and g or nil, t = t, t2 = tonumber(f[8]) }
end

local function sendLines(head, list)
    local cur, len = {}, 0
    local function flush()
        if #cur > 0 then Bank.Send("B^" .. head .. "^" .. table.concat(cur, ";")) end
        cur, len = {}, 0
    end
    for _, e in ipairs(list) do
        local s = encode(e)
        if len + #s + 1 > LINE_MAX then flush() end
        cur[#cur + 1] = s
        len = len + #s + 1
    end
    flush()
end

function Ledger:Publish(list) sendLines("l", list) end

local pendingSince
function Ledger:OnAsk(since)
    local kept = lines()
    if not kept or #kept == 0 or (kept[#kept].t or 0) <= since then return end
    pendingSince = since
    C_Timer.After(math.random(30, 90) / 10, function()
        if pendingSince ~= since then return end
        pendingSince = nil
        local out = {}
        for i = #kept, 1, -1 do
            local e = kept[i]
            if (e.t or 0) <= since or #out >= HIST_MAX then break end
            table.insert(out, 1, e)
        end
        sendLines("lh^" .. b36(since), out)
    end)
end

function Ledger:OnMessage(by, kind, f)
    local raw
    if kind == "lh" then
        local since = from36(f[2])
        if pendingSince and since and since <= pendingSince then pendingSince = nil end
        raw = f[3]
    else
        raw = f[2]
    end
    local list = {}
    for _, s in ipairs(Bank.Split(raw or "", ";")) do
        local e = s ~= "" and decode(s)
        if e then list[#list + 1] = e end
    end
    self:Merge(list)
end

function Ledger:Rows(opts)
    opts = opts or {}
    local since = opts.days and (now() - opts.days * 86400) or nil
    local out = {}
    local kept = lines() or {}
    for i = #kept, 1, -1 do
        local e = kept[i]
        if since and (e.t or 0) < since then break end
        if (not opts.k or e.k == opts.k) and (not opts.item or e.id == opts.item) and (not opts.who or e.n == opts.who) then
            out[#out + 1] = e
        end
    end
    return out
end

function Ledger:Contributions(days)
    local since = now() - (days or 30) * 86400
    local by, list = {}, {}
    for _, e in ipairs(lines() or {}) do
        if (e.t or 0) >= since and named(e) and (e.ty == "d" or e.ty == "w" or e.ty == "r") then
            local r = by[e.n]
            if not r then
                r = { n = e.n, di = 0, wi = 0, dg = 0, wg = 0, lines = 0 }
                by[e.n] = r
                list[#list + 1] = r
            end
            r.lines = r.lines + 1
            if e.ty == "d" then
                if e.k == 0 then r.dg = r.dg + (e.g or 0) else r.di = r.di + (e.c or 0) end
            else
                if e.k == 0 then r.wg = r.wg + (e.g or 0) else r.wi = r.wi + (e.c or 0) end
            end
        end
    end
    table.sort(list, function(a, b)
        if a.dg + a.di * 100 ~= b.dg + b.di * 100 then return a.dg + a.di * 100 > b.dg + b.di * 100 end
        return a.n < b.n
    end)
    return list
end
