local _, ns = ...
local GW = ns.GW

local Alts = {}
GW.Alts = Alts

local DUMP_MAX = 230
local FUTURE = 300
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

local function store()
    local s = GW:Store()
    if not s then return nil end
    s.alts = s.alts or {}
    s.myChars = s.myChars or {}
    return s
end

local function me() return GW.Roster:OwnKey() end
local function isOfficer(key)
    if not key then return false end
    if key == me() and IsGuildLeader and IsGuildLeader() then return true end
    return GW.GuildConfig:IsOfficer(key)
end

function Alts:MainOf(key)
    local s = store()
    if not (s and key) then return nil end
    local cur, seen = key, {}
    for _ = 1, 3 do
        local e = s.alts[cur]
        if not (e and e.m and e.m ~= "" and not seen[e.m]) then break end
        seen[cur] = true
        cur = e.m
    end
    return cur ~= key and cur or nil
end

function Alts:EntryOf(key)
    local s = store()
    return s and key and s.alts[key] or nil
end

function Alts:Group(key)
    local s = store()
    if not (s and key) then return key, {} end
    local main = self:MainOf(key) or key
    local out = {}
    if main ~= key then out[#out + 1] = main end
    for alt in pairs(s.alts) do
        if alt ~= key and alt ~= main and self:MainOf(alt) == main then out[#out + 1] = alt end
    end
    table.sort(out, function(a, b)
        if a == main then return true elseif b == main then return false end
        return a < b
    end)
    return main, out
end

function Alts:MyChars()
    local s = store()
    local out = {}
    for key in pairs(s and s.myChars or {}) do
        if GW.Roster:Get(key) then out[#out + 1] = key end
    end
    table.sort(out)
    return out
end

function Alts:IsMine(key)
    local s = store()
    return s and key and s.myChars[key] and true or false
end

function Alts:CanEdit(alt, main)
    if isOfficer(me()) then return true end
    return self:IsMine(alt) and (main == nil or self:IsMine(main))
end

local function take(alt, main, at, by, fromOfficer)
    local s = store()
    at = tonumber(at)
    if not (s and alt and at and at > 0 and by) then return false end
    if main == alt then return false end
    at = math.min(at, now() + FUTURE)
    local old = s.alts[alt]
    if old then
        if old.o and not fromOfficer then return false end
        if (old.at or 0) >= at and not (fromOfficer and not old.o) then return false end
    end
    s.alts[alt] = { m = main or "", at = at, by = by, o = fromOfficer or nil }
    GW:Fire("PROFILES_CHANGED", alt)
    return true
end

local function entry(alt, e)
    return alt .. "|" .. (e.m ~= "" and e.m or "-") .. "|" .. b36(e.at) .. "|" .. (e.by or "?")
end

local function write(alt, main)
    local s = store()
    if not s then return false end
    local old = s.alts[alt]
    local at = math.max(now(), (old and old.at or 0) + 1)
    local off = isOfficer(me())
    local by = (not off and Alts:IsMine(alt)) and alt or me()
    if not take(alt, main, at, by, off) then return false end
    GW.Comm:Send("K^l^" .. entry(alt, s.alts[alt]))
    return true
end

function Alts:Link(alt, main)
    if not (alt and main and GW.Roster:Get(alt) and GW.Roster:Get(main)) then return false, "Both must be on the roster." end
    main = self:MainOf(main) or main
    if main == alt then return false, "A character cannot be its own alt." end
    if not self:CanEdit(alt, main) then return false, "Only officers link other players' characters." end
    local _, others = self:Group(alt)
    if not self:MainOf(alt) then
        for _, a in ipairs(others) do if a ~= main then write(a, main) end end
    end
    return write(alt, main)
end

function Alts:Unlink(alt)
    if not self:MainOf(alt) then return false, "That character is no one's alt." end
    if not self:CanEdit(alt) then return false, "Only officers unlink other players' characters." end
    return write(alt, nil)
end

function Alts:MakeMain(key)
    local main, others = self:Group(key)
    if main == key then return true end
    if not self:CanEdit(key, main) then return false, "Only officers change other players' mains." end
    write(key, nil)
    for _, a in ipairs(others) do write(a, key) end
    return true
end

function Alts:SetMyMain(key)
    if not self:IsMine(key) then return false end
    write(key, nil)
    for _, c in ipairs(self:MyChars()) do if c ~= key then write(c, key) end end
    return true
end

function Alts:AutoMine()
    if GW.settings.autoAlts == false then return 0 end
    local s = store()
    local mine = self:MyChars()
    if not s or #mine < 2 then return 0 end
    local main
    for _, c in ipairs(mine) do
        local m = self:MainOf(c)
        if m and self:IsMine(m) then main = m; break end
    end
    local free = {}
    for _, c in ipairs(mine) do if not s.alts[c] and c ~= main then free[#free + 1] = c end end
    if not main then
        for _, c in ipairs(mine) do if s.alts[c] then return 0 end end
        table.sort(free, function(a, b)
            local ma, mb = GW.Roster:Get(a), GW.Roster:Get(b)
            if (ma.level or 0) ~= (mb.level or 0) then return (ma.level or 0) > (mb.level or 0) end
            return a < b
        end)
        main = table.remove(free, 1)
    end
    local n = 0
    for _, c in ipairs(free) do
        local _, others = self:Group(c)
        if #others == 0 and write(c, main) then n = n + 1 end
    end
    if n > 0 then
        GW.Print(string.format("linked %d of your characters as alts of %s. Change it on a member card: \"Make this the main\" or \"Not an alt\".",
            n, main:match("^([^%-]+)") or main))
    end
    return n
end

local lastHeard = 0

local function dump()
    local s = store()
    if not s then return end
    local cur, len = {}, 0
    local function flush()
        if #cur > 0 then GW.Comm:Send("K^l^" .. table.concat(cur, ";")) end
        cur, len = {}, 0
    end
    for alt, e in pairs(s.alts) do
        if GW.Roster:Get(alt) then
            local t = entry(alt, e)
            if len + #t + 1 > DUMP_MAX then flush() end
            cur[#cur + 1] = t
            len = len + #t + 1
        end
    end
    flush()
end
Alts.Dump = dump

function Alts:OnMessage(by, body)
    local sub, rest = body:match("^(%a+)%^?(.*)$")
    if sub == "l" then
        lastHeard = now()
        local n = 0
        for e in rest:gmatch("[^;]+") do
            n = n + 1
            if n > 40 then break end
            local alt, main, at, setBy = e:match("^([^|]+)|([^|]+)|(%w+)|([^|]+)$")
            alt = alt and GW.Roster:Resolve(alt)
            main = main and main ~= "-" and GW.Roster:Resolve(main) or nil
            local imported = setBy == "GuildOS" or setBy == "Nootropic"
            local who = imported and setBy or (setBy and GW.Roster:Resolve(setBy))
            if alt and who then
                if imported and not isOfficer(GW.Roster:Resolve(by) or by) then who = nil end
                local off = who ~= nil and (imported or isOfficer(who))
                local ok = who ~= nil and (off or who == alt or who == main)
                if imported and (store() or { alts = {} }).alts[alt] then ok = false end
                if ok then take(alt, main, tonumber(at, 36), who, off) end
            end
        end
    elseif sub == "ask" then
        local s = store()
        if not (s and next(s.alts)) then return end
        C_Timer.After(math.random(30, 150) / 10, function()
            if now() - lastHeard > 30 then lastHeard = now(); dump() end
        end)
    end
end

GW:On("LOGIN", "alts", function()
    C_Timer.After(math.random(28, 45), function()
        local s = store()
        local key = me()
        if s and key then s.myChars[key] = true end
        if IsInGuild() then GW.Comm:Send("K^ask") end
        C_Timer.After(25, function() if IsInGuild() then GW.SafeCall(Alts.AutoMine, Alts) end end)
    end)
end)
