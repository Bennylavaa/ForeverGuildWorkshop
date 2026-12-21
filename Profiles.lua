local _, ns = ...
local GW = ns.GW

local P = {}
GW.Profiles = P

local FUTURE = 300
local DUMP_MAX = 230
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
local function from36(s) return s and tonumber(s, 36) end
local SRC_RANK = { log = 2, seen = 1 }

local function store()
    local s = GW:Store()
    if not s then return nil end
    s.profiles = s.profiles or {}
    s.joins = s.joins or {}
    s.versions = s.versions or {}
    s.joinSet = s.joinSet or {}
    return s
end

local function me() return GW.Roster:OwnKey() end

function P.Birthday(month, day)
    month, day = tonumber(month), tonumber(day)
    if not (month and day) or month % 1 ~= 0 or day % 1 ~= 0 then return nil end
    local days = { 31, 29, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 }
    if month < 1 or month > 12 or day < 1 or day > days[month] then return nil end
    return string.format("%02d%02d", month, day)
end

local MONTHS = { "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec" }
P.MONTHS = MONTHS
function P.BirthdayText(bd)
    local m, d = tostring(bd or ""):match("^(%d%d)(%d%d)$")
    m, d = tonumber(m), tonumber(d)
    if not (m and d and MONTHS[m]) then return nil end
    return MONTHS[m] .. " " .. d
end

function P.DaysUntil(bd)
    local m, d = tostring(bd or ""):match("^(%d%d)(%d%d)$")
    m, d = tonumber(m), tonumber(d)
    if not (m and d) then return nil end
    local t = date("*t", now())
    local today = time({ year = t.year, month = t.month, day = t.day, hour = 12 })
    local next = time({ year = t.year, month = m, day = d, hour = 12 })
    if next < today then next = time({ year = t.year + 1, month = m, day = d, hour = 12 }) end
    return math.floor((next - today) / 86400 + 0.5)
end

function P.Discord(s)
    s = strtrim(tostring(s or ""))
    if s == "" then return "" end
    if #s > 37 or not s:match("^[%w%._#]+$") then return nil end
    return s
end

function P:Get(key)
    local s = store()
    return s and key and s.profiles[key] or nil
end

function P:BirthdayOf(key) local p = self:Get(key); return p and p.bd ~= "" and p.bd or nil end
function P:DiscordOf(key) local p = self:Get(key); return p and p.dc ~= "" and p.dc or nil end

function P:JoinOf(key)
    local s = store()
    if not (s and key) then return nil end
    local o = s.joinSet[key]
    if o and (o.at or 0) > 0 then return o.at, "set", o.by end
    local j = s.joins[key]
    if j then return j.at, j.src end
end

function P.ParseDate(text)
    text = strtrim(tostring(text or ""))
    local y, m, d = text:match("^(%d%d%d%d)%-(%d%d?)%-(%d%d?)$")
    if not y then m, d, y = text:match("^(%d%d?)/(%d%d?)/(%d%d%d?%d?)$") end
    y, m, d = tonumber(y), tonumber(m), tonumber(d)
    if not (y and m and d) then return nil, "Write the date as 2026-03-15 or 3/15/2026." end
    if y < 100 then y = y + 2000 end
    if not P.Birthday(m, d) then return nil, "That is not a date." end
    local t = time({ year = y, month = m, day = d, hour = 12 })
    if not t or date("*t", t).day ~= d then return nil, "That is not a date." end
    if y < 2004 then return nil, "That is before the game came out." end
    if t > now() + 86400 then return nil, "That is in the future." end
    return t
end

local function takeJoinSet(key, at, edit, by)
    local s = store()
    at, edit = tonumber(at), tonumber(edit)
    if not (s and key and at and edit and edit > 0 and by and by ~= "") then return false end
    if at < 0 or at > now() + 86400 then return false end
    local old = s.joinSet[key]
    if old and (old.edit or 0) >= edit then return false end
    s.joinSet[key] = { at = at, edit = math.min(edit, now() + FUTURE), by = by }
    GW:Fire("PROFILES_CHANGED", key)
    return true
end

local function joinSetEntry(key, o) return key .. "|" .. b36(o.at) .. "|" .. b36(o.edit) .. "|" .. o.by end

function P:SetJoin(key, at)
    if not (GW.GuildConfig:IsOfficer(me()) or (IsGuildLeader and IsGuildLeader())) then
        return false, "Only officers set join dates."
    end
    local s = store()
    if not (s and key and GW.Roster:Get(key)) then return false, "That member is not on the roster." end
    local old = s.joinSet[key]
    local edit = math.max(now(), (old and old.edit or 0) + 1)
    takeJoinSet(key, at or 0, edit, me())
    GW.Comm:Send("P^js^" .. joinSetEntry(key, s.joinSet[key]))
    return true
end

function P:VersionOf(key)
    if key and key == me() then return GW.version, now() end
    local s = store()
    local v = s and key and s.versions[key]
    if v then return v.v, v.at end
end

function P.CompareVersions(a, b)
    local x, y = {}, {}
    for n in tostring(a or ""):gmatch("%d+") do x[#x + 1] = tonumber(n) end
    for n in tostring(b or ""):gmatch("%d+") do y[#y + 1] = tonumber(n) end
    for i = 1, math.max(#x, #y) do
        local p, q = x[i] or 0, y[i] or 0
        if p ~= q then return p < q and -1 or 1 end
    end
    return 0
end

local function versionStep(v)
    local a, b, c = tostring(v or ""):match("^(%d+)%.?(%d*)%.?(%d*)")
    return (tonumber(a) or 0) * 100 + (tonumber(b) or 0) * 10 + (tonumber(c) or 0)
end

function P.VersionsBehind(mine, theirs)
    return math.max(0, versionStep(theirs) - versionStep(mine))
end

local warned = false
local function checkBehind(v)
    if warned or P.VersionsBehind(GW.version, v) < 2 then return end
    warned = true
    C_Timer.After(8, function()
        GW.Print(string.format("you're on version %s, but guildmates are on %s. Please update Forever Guild Workshop on CurseForge so your requests and orders keep syncing.",
            tostring(GW.version), v))
        if RaidNotice_AddMessage and RaidWarningFrame and ChatTypeInfo and ChatTypeInfo.RAID_WARNING then
            RaidNotice_AddMessage(RaidWarningFrame, "Forever Guild Workshop is out of date: please update", ChatTypeInfo.RAID_WARNING)
        end
    end)
end

local function takeVersion(key, v, at)
    local s = store()
    at = tonumber(at)
    if not (s and key and at and at > 0) or key == me() then return false end
    v = tostring(v or "")
    if #v > 16 or not v:match("^%d[%w%.%-]*$") then return false end
    local old = s.versions[key]
    if old and (old.at or 0) >= at then return false end
    s.versions[key] = { v = v, at = math.min(at, now() + FUTURE) }
    if GW.Roster:Get(key) then checkBehind(v) end
    GW:Fire("PROFILES_CHANGED", key)
    return true
end

local function takeProfile(key, bd, dc, at)
    local s = store()
    if not (s and key) then return false end
    at = tonumber(at)
    if not at or at <= 0 then return false end
    at = math.min(at, now() + FUTURE)
    if bd ~= "" and not P.Birthday(tostring(bd):sub(1, 2), tostring(bd):sub(3, 4)) then return false end
    if P.Discord(dc) == nil then return false end
    local old = s.profiles[key]
    if old and (old.at or 0) >= at then return false end
    s.profiles[key] = { bd = bd, dc = dc, at = at }
    GW:Fire("PROFILES_CHANGED", key)
    return true
end

local function takeJoin(key, at, src)
    local s = store()
    at = tonumber(at)
    if not (s and key and at and at > 0 and SRC_RANK[src]) then return false end
    at = math.min(at, now() + FUTURE)
    local old = s.joins[key]
    if old then
        local ro, rn = SRC_RANK[old.src] or 0, SRC_RANK[src]
        if rn < ro then return false end
        if rn == ro then
            if src == "log" and at <= old.at + 3600 then return false end
            if src == "seen" and at >= old.at then return false end
        end
    end
    s.joins[key] = { at = at, src = src }
    GW:Fire("PROFILES_CHANGED", key)
    return true
end

function P:SetMine(bd, dc)
    local key = me()
    if not key then return false, "The guild roster has not loaded yet." end
    bd = bd or ""
    if bd ~= "" and not P.Birthday(bd:sub(1, 2), bd:sub(3, 4)) then return false, "That is not a date." end
    dc = P.Discord(dc)
    if dc == nil then return false, "A Discord name has only letters, digits, dots and underscores." end
    local old = self:Get(key)
    local at = math.max(now(), (old and old.at or 0) + 1)
    takeProfile(key, bd, dc, at)
    self:PublishMine()
    return true
end

function P:PublishMine()
    local p = self:Get(me())
    if not p then return end
    GW.Comm:Send(table.concat({ "P", "p", p.bd ~= "" and p.bd or "-", p.dc ~= "" and p.dc or "-", b36(p.at) }, "^"))
end

function P:TakeJoin(key, at, src) return takeJoin(key, at, src) end

function P:RecordJoin(key, at, src)
    if takeJoin(key, at, src) then
        GW.Comm:Send("P^j^" .. key .. "|" .. b36(at) .. "|" .. src)
    end
end

local pending

local function dump()
    local s = store()
    if not s then return end
    local keys = {}
    for key in pairs(s.profiles) do keys[key] = true end
    for key in pairs(s.joins) do keys[key] = true end
    local cur, len = {}, 0
    local function flush()
        if #cur > 0 then GW.Comm:Send("P^d^" .. table.concat(cur, ";")) end
        cur, len = {}, 0
    end
    for key in pairs(keys) do
        if GW.Roster:Get(key) then
            local p, j = s.profiles[key], s.joins[key]
            local e = table.concat({ key, p and p.bd ~= "" and p.bd or "-", p and p.dc ~= "" and p.dc or "-",
                b36(p and p.at or 0), b36(j and j.at or 0), j and j.src or "-" }, "|")
            if len + #e + 1 > DUMP_MAX then flush() end
            cur[#cur + 1] = e
            len = len + #e + 1
        end
    end
    flush()
    for key, v in pairs(s.versions) do
        if GW.Roster:Get(key) then
            local e = key .. "|" .. v.v .. "|" .. b36(v.at)
            if len + #e + 1 > DUMP_MAX then
                if #cur > 0 then GW.Comm:Send("P^vd^" .. table.concat(cur, ";")) end
                cur, len = {}, 0
            end
            cur[#cur + 1] = e
            len = len + #e + 1
        end
    end
    if #cur > 0 then GW.Comm:Send("P^vd^" .. table.concat(cur, ";")) end
    cur, len = {}, 0
    for key, o in pairs(s.joinSet) do
        if GW.Roster:Get(key) then
            local e = joinSetEntry(key, o)
            if len + #e + 1 > DUMP_MAX then
                if #cur > 0 then GW.Comm:Send("P^js^" .. table.concat(cur, ";")) end
                cur, len = {}, 0
            end
            cur[#cur + 1] = e
            len = len + #e + 1
        end
    end
    if #cur > 0 then GW.Comm:Send("P^js^" .. table.concat(cur, ";")) end
end
P.Dump = dump

local function field(v) return (v == "-" or v == nil) and "" or v end

function P:OnMessage(by, body)
    local sub, rest = body:match("^(%a+)%^?(.*)$")
    if sub == "p" then
        local bd, dc, at = rest:match("^([^%^]*)%^([^%^]*)%^(%w+)$")
        if at then takeProfile(by, field(bd), field(dc), from36(at)) end
    elseif sub == "j" then
        local key, at, src = rest:match("^([^|]+)|(%w+)|(%a+)$")
        key = key and GW.Roster:Resolve(key)
        if key then takeJoin(key, from36(at), src) end
    elseif sub == "d" then
        pending = nil
        local n = 0
        for e in rest:gmatch("[^;]+") do
            n = n + 1
            if n > 40 then break end
            local key, bd, dc, at, jn, js = e:match("^([^|]+)|([^|]*)|([^|]*)|(%w+)|(%w+)|(%a+)$")
            key = key and GW.Roster:Resolve(key)
            if key then
                if key ~= me() and (from36(at) or 0) > 0 then takeProfile(key, field(bd), field(dc), from36(at)) end
                if js ~= "-" and (from36(jn) or 0) > 0 then takeJoin(key, from36(jn), js) end
            end
        end
    elseif sub == "v" then
        takeVersion(by, rest, now())
    elseif sub == "js" then
        local n = 0
        for e in rest:gmatch("[^;]+") do
            n = n + 1
            if n > 40 then break end
            local key, at, edit, setBy = e:match("^([^|]+)|(%w+)|(%w+)|([^|]+)$")
            key, setBy = key and GW.Roster:Resolve(key), setBy and GW.Roster:Resolve(setBy)
            if key and setBy and GW.GuildConfig:IsOfficer(setBy) then
                takeJoinSet(key, from36(at), from36(edit), setBy)
            end
        end
    elseif sub == "vd" then
        local n = 0
        for e in rest:gmatch("[^;]+") do
            n = n + 1
            if n > 40 then break end
            local key, v, at = e:match("^([^|]+)|([^|]+)|(%w+)$")
            key = key and GW.Roster:Resolve(key)
            if key then takeVersion(key, v, from36(at)) end
        end
    elseif sub == "ask" then
        local s = store()
        if not (s and (next(s.profiles) or next(s.joins) or next(s.versions) or next(s.joinSet))) then return end
        local token = {}
        pending = token
        C_Timer.After(math.random(40, 140) / 10, function()
            if pending == token then pending = nil; dump() end
        end)
    end
end

GW:RegisterEvent("CHAT_MSG_SYSTEM", function(_, msg)
    if GW.IsSecret(msg) or not ERR_GUILD_JOIN_S then return end
    local a = GW.MatchFormat(msg, ERR_GUILD_JOIN_S)
    if a and a[1] then
        C_Timer.After(3, function()
            GW.Roster:Request()
            C_Timer.After(3, function()
                local key = GW.Roster:Resolve(a[1])
                if key then P:RecordJoin(key, now() - 6, "log") end
            end)
        end)
    end
end)

GW:RegisterEvent("GUILD_EVENT_LOG_UPDATE", function()
    local t = now()
    for _, ev in ipairs(GW.EventLog() or {}) do
        if ev.kind == "join" then
            local key = GW.Roster:Resolve(ev.p1)
            if key then takeJoin(key, t - ev.ago, "log") end
        end
    end
end)

GW:On("ROSTER_UPDATED", "profiles", function()
    local s = store()
    if not s then return end
    s.seenKeys = s.seenKeys or {}
    local seen, first = s.seenKeys, not s.seeded
    local here = {}
    for _, key in ipairs(GW.Roster.keys) do
        here[key] = true
        if not seen[key] then
            seen[key] = true
            if not first then P:RecordJoin(key, now(), "seen") end
        end
    end
    for key in pairs(seen) do if not here[key] then seen[key] = nil end end
    s.seeded = true
end)

GW:On("LOGIN", "profiles", function()
    C_Timer.After(math.random(20, 30), function()
        if not IsInGuild() then return end
        P:PublishMine()
        GW.Comm:Send("P^v^" .. tostring(GW.version))
        GW.Comm:Send("P^ask")
        GW.QueryEventLog()
    end)
    C_Timer.After(50, function()
        local s = store()
        for key, v in pairs(s and s.versions or {}) do
            if GW.Roster:Get(key) then checkBehind(v.v) end
        end
    end)
end)
