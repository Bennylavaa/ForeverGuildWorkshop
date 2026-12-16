local _, ns = ...
local GW = ns.GW

local Reagents = {}
GW.Reagents = Reagents

local MAX_PAYLOAD = 230
local MAX_REAGENTS = 12
local now = GW.Now

local DIGITS = "0123456789abcdefghijklmnopqrstuvwxyz"
local function b36(n)
    n = math.floor(tonumber(n) or 0)
    if n <= 0 then return "0" end
    local s = ""
    while n > 0 do
        local d = n % 36
        s = DIGITS:sub(d + 1, d + 1) .. s
        n = (n - d) / 36
    end
    return s
end
local function num(s)
    local n = s and tonumber(s, 36)
    if n and n >= 0 and n < 2147483648 and n % 1 == 0 then return n end
end

local function shared()
    GW.db.shared = GW.db.shared or {}
    return GW.db.shared
end

local function holdings()
    local out = {}
    local function put(id, line, o, r)
        if not (line and Reagents.LINES[line]) then return end
        if not ((o and o > 0) or (r and #r > 0)) then return end
        out[line] = out[line] or {}
        if not out[line][id] then out[line][id] = { o = o or 0, r = r or {} } end
    end
    for id, m in pairs(GW.db.meta or {}) do put(id, m.l, m.o, m.r) end
    for id, s in pairs(shared()) do put(id, s.l, s.o, s.r) end
    return out
end

Reagents.LINES = {}
for line in pairs(GW.Data.PROFS) do Reagents.LINES[line] = true end

local function summary(h)
    local out = {}
    for line, ids in pairs(h) do
        local n, hash = 0, 0
        for id in pairs(ids) do
            n = n + 1
            hash = (hash + id * 2654435761) % 2147483647
        end
        out[line] = { n = n, h = hash }
    end
    return out
end

local lastCounts = 0

function Reagents:PublishCounts()
    local parts = {}
    for line, s in pairs(summary(holdings())) do
        parts[#parts + 1] = line .. ":" .. s.n .. ":" .. b36(s.h)
    end
    if #parts == 0 then return end
    table.sort(parts)
    lastCounts = now()
    GW.Comm:Send("X^n^" .. table.concat(parts, ";"))
end

Reagents.CountsSoon = GW.Debounce(60, function()
    if now() - lastCounts >= 300 then Reagents:PublishCounts()
    else C_Timer.After(300 - (now() - lastCounts), function() Reagents:PublishCounts() end) end
end)

local sending = {}

function Reagents:SendLine(line)
    local ids = holdings()[line]
    if not ids then return end
    local list = {}
    for id, e in pairs(ids) do list[#list + 1] = { id = id, e = e } end
    table.sort(list, function(a, b) return a.id < b.id end)
    local head = "X^d^" .. line .. "^"
    local cur, len = {}, #head
    local function flush()
        if #cur > 0 then GW.Comm:Send(head .. table.concat(cur, ";")) end
        cur, len = {}, #head
    end
    for _, it in ipairs(list) do
        local rg = {}
        for i = 1, math.min(#it.e.r, MAX_REAGENTS * 2) - 1, 2 do
            rg[#rg + 1] = b36(it.e.r[i]) .. ":" .. b36(it.e.r[i + 1] or 1)
        end
        local tok = b36(it.id) .. "." .. b36(it.e.o) .. "." .. table.concat(rg, ",")
        if len + #tok + 1 > MAX_PAYLOAD then flush() end
        cur[#cur + 1] = tok
        len = len + #tok + 1
    end
    flush()
end

local asked = {}
local grew = false

local function take(line, tok)
    local id, out, rest = tok:match("^(%w+)%.(%w+)%.(.*)$")
    id, out = num(id), num(out)
    if not (id and out) or id == 0 then return end
    local r, n = {}, 0
    for item, count in rest:gmatch("(%w+):(%w+)") do
        n = n + 1
        if n > MAX_REAGENTS then return end
        item, count = num(item), num(count)
        if not (item and count) or item == 0 or count == 0 or count > 1000 then return end
        r[#r + 1] = item
        r[#r + 1] = count
    end
    if out == 0 and #r == 0 then return end
    local m = GW.db.meta[id]
    if m and m.l and (m.o or m.r) then return end
    local s = shared()
    if s[id] then return end
    s[id] = { l = line, o = out > 0 and out or nil, r = #r > 0 and r or nil }
    grew = true
end

local changed = GW.Debounce(3, function()
    if not grew then return end
    grew = false
    if GW.Data.InvalidateItems then GW.Data:InvalidateItems() end
    GW:Fire("RECIPES_SHARED")
    Reagents.CountsSoon()
end)

function Reagents:OnMessage(by, body)
    local sub, rest = body:match("^(%a+)%^?(.*)$")
    if sub == "d" then
        local line, list = rest:match("^(%d+)%^(.*)$")
        line = tonumber(line)
        if not (line and Reagents.LINES[line]) then return end
        sending[line] = now()
        local n = 0
        for tok in list:gmatch("[^;]+") do
            n = n + 1
            if n > 40 then break end
            take(line, tok)
        end
        changed()
    elseif sub == "n" then
        local mine = summary(holdings())
        local want, n = nil, 0
        for line, count, hash in rest:gmatch("(%d+):(%d+):(%w+)") do
            n = n + 1
            if n > 20 then break end
            line, count = tonumber(line), tonumber(count)
            local m = mine[line] or { n = 0, h = 0 }
            if line and count and Reagents.LINES[line] and count > 0
                and (count > m.n or (count == m.n and num(hash) ~= m.h))
                and now() - (asked[line] or 0) > 1800 and now() - (sending[line] or 0) > 60 then
                want = want or {}
                want[#want + 1] = { line = line, n = m.n }
            end
        end
        for i, w in ipairs(want or {}) do
            asked[w.line] = now()
            C_Timer.After(math.random(20, 60) / 10 + i * 3, function()
                if now() - (sending[w.line] or 0) > 60 then GW.Comm:Send("X^ask^" .. w.line .. ":" .. w.n) end
            end)
        end
    elseif sub == "ask" then
        local line, theirs = rest:match("^(%d+):(%d+)$")
        line, theirs = tonumber(line), tonumber(theirs)
        if not (line and theirs and Reagents.LINES[line]) then return end
        local s = summary(holdings())[line]
        if not s or s.n < theirs then return end
        if now() - (sending[line] or 0) < 60 then return end
        C_Timer.After(math.random(5, 40) / 10, function()
            if now() - (sending[line] or 0) < 60 then return end
            sending[line] = now()
            Reagents:SendLine(line)
        end)
    end
end

GW:On("SELF_SCANNED", "reagents", function() Reagents.CountsSoon() end)
GW:On("LOGIN", "reagents", function()
    C_Timer.After(math.random(45, 75), function()
        if IsInGuild() then Reagents:PublishCounts() end
    end)
end)
