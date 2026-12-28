local _, ns = ...
local GW = ns.GW

local Char = {}
GW.Character = Char

local FUTURE = 300
local TREE_GAP = 1200
local now = GW.Now

local SPEC_NAMES = {
    WARRIOR = { "Arms", "Fury", "Protection" },
    PALADIN = { "Holy", "Protection", "Retribution" },
    HUNTER  = { "Beast Mastery", "Marksmanship", "Survival" },
    ROGUE   = { "Assassination", "Combat", "Subtlety" },
    PRIEST  = { "Discipline", "Holy", "Shadow" },
    SHAMAN  = { "Elemental", "Enhancement", "Restoration" },
    MAGE    = { "Arcane", "Fire", "Frost" },
    WARLOCK = { "Affliction", "Demonology", "Destruction" },
    DRUID   = { "Balance", "Feral", "Restoration" },
}
Char.SPEC_NAMES = SPEC_NAMES

local ROLES = {
    WARRIOR = { "d", "d", "t" }, PALADIN = { "h", "t", "d" }, HUNTER = { "d", "d", "d" },
    ROGUE = { "d", "d", "d" }, PRIEST = { "h", "h", "d" }, SHAMAN = { "d", "d", "h" },
    MAGE = { "d", "d", "d" }, WARLOCK = { "d", "d", "d" }, DRUID = { "d", "td", "h" },
}
Char.ROLES = ROLES
Char.ROLE_NAMES = { t = "Tank", h = "Healer", d = "Damage" }

function Char.RolesOf(class, tree)
    local r = ROLES[class] and ROLES[class][tree]
    if not r then return {} end
    local out = {}
    for c in r:gmatch(".") do out[#out + 1] = c end
    return out
end

Char.ROLE_TEXTURES = {
    t = "Interface\\AddOns\\ForeverGuildWorkshop\\Media\\role-tank",
    h = "Interface\\AddOns\\ForeverGuildWorkshop\\Media\\role-healer",
    d = "Interface\\AddOns\\ForeverGuildWorkshop\\Media\\role-damage",
}
function Char.RoleIcon(role, size)
    local path = role and Char.ROLE_TEXTURES[role]
    if not path then return "" end
    size = size or 14
    return "|T" .. path .. ":" .. size .. ":" .. size .. "|t"
end

Char.ROLE_WORDS = { t = "tank", h = "healer heal", d = "dps damage" }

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
    s.chars = s.chars or {}
    return s
end

local function me() return GW.Roster:OwnKey() end

local function parseOff(text)
    local tree, role = tostring(text or ""):match("^([123])([thd])$")
    if not tree then return nil end
    return tree .. role
end
local function parseFr(text) return (text == "t" or text == "d") and text or nil end

local function tabPoints()
    if not (GetNumTalentTabs and GetNumTalents and GetTalentInfo) then return nil end
    local ok, n = pcall(GetNumTalentTabs)
    if not ok or not n or n < 3 then return nil end
    local out = {}
    for tab = 1, 3 do
        local total = 0
        for i = 1, GetNumTalents(tab) or 0 do
            local _, _, _, _, rank = GetTalentInfo(tab, i)
            total = total + (tonumber(rank) or 0)
        end
        out[tab] = total
    end
    return out
end

function Char.ColumnPoints(nodes)
    local sorted = {}
    for i, n in ipairs(nodes) do sorted[i] = n end
    table.sort(sorted, function(a, b) return a.x < b.x end)
    local groups = {}
    for _, n in ipairs(sorted) do
        local g = groups[#groups]
        if not g or n.x - g.hi > TREE_GAP then
            g = { lo = n.x, hi = n.x, count = 0, points = 0 }
            groups[#groups + 1] = g
        end
        g.hi, g.count, g.points = n.x, g.count + 1, g.points + n.points
    end
    if #groups < 3 then return nil end
    local bySize = {}
    for i, g in ipairs(groups) do bySize[i] = g end
    table.sort(bySize, function(a, b) return a.count > b.count end)
    for i = 1, 3 do bySize[i].tree = true end
    local trees = {}
    for _, g in ipairs(groups) do if g.tree then trees[#trees + 1] = g end end
    for _, g in ipairs(groups) do
        if not g.tree then
            local nearest, best
            for _, t in ipairs(trees) do
                local d = math.max(t.lo - g.hi, g.lo - t.hi)
                if not best or d < best then nearest, best = t, d end
            end
            nearest.points = nearest.points + g.points
        end
    end
    return { trees[1].points, trees[2].points, trees[3].points }
end

local function traitPoints()
    if not (C_ClassTalents and C_ClassTalents.GetActiveConfigID and C_Traits and C_Traits.GetConfigInfo
            and C_Traits.GetTreeNodes and C_Traits.GetNodeInfo) then
        return nil
    end
    local configID = C_ClassTalents.GetActiveConfigID()
    local config = configID and C_Traits.GetConfigInfo(configID)
    local treeID = config and config.treeIDs and config.treeIDs[1]
    if not treeID then return nil end
    local nodes = {}
    for _, nodeID in ipairs(C_Traits.GetTreeNodes(treeID) or {}) do
        local info = C_Traits.GetNodeInfo(configID, nodeID)
        if info and info.posX then
            nodes[#nodes + 1] = { x = info.posX, points = tonumber(info.ranksPurchased) or 0 }
        end
    end
    return Char.ColumnPoints(nodes)
end

function Char.ReadMySpec()
    local ok, p = pcall(tabPoints)
    if not (ok and p) then ok, p = pcall(traitPoints) end
    if not (ok and p) or (p[1] + p[2] + p[3]) == 0 then return nil end
    return p
end

local REAL_TZ = { -48, -44, -40, -38, -36, -32, -28, -24, -20, -16, -14, -12, -10, -8, -4, 0, 4, 8, 12, 14, 16, 18, 20,
    22, 23, 24, 26, 28, 32, 35, 36, 38, 40, 42, 44, 48, 51, 52, 55, 56 }
local isReal = {}
for _, q in ipairs(REAL_TZ) do isReal[q] = true end

function Char.StepTz(q, up)
    q = tonumber(q) or 0
    if up then
        for _, v in ipairs(REAL_TZ) do if v > q then return v end end
        return REAL_TZ[#REAL_TZ]
    end
    for i = #REAL_TZ, 1, -1 do if REAL_TZ[i] < q then return REAL_TZ[i] end end
    return REAL_TZ[1]
end

function Char.MyTz()
    local set = tonumber(GW.settings.tz)
    if set and isReal[set] then return set end
    GW.settings.tz = nil
    local t = time()
    local loc, utc = date("*t", t), date("!*t", t)
    utc.isdst = loc.isdst
    local diff = time(loc) - time(utc)
    return math.floor(diff / 900 + 0.5)
end

function Char.UtcText(q)
    q = tonumber(q)
    if not q then return nil end
    local sign = q < 0 and "-" or "+"
    local m = math.abs(q) * 15
    local h, mm = math.floor(m / 60), m % 60
    return "UTC" .. sign .. h .. (mm > 0 and string.format(":%02d", mm) or "")
end

local function sunday(year, month, n)
    local first = date("!*t", time({ year = year, month = month, day = 1, hour = 12 }))
    local day = 1 + (8 - first.wday) % 7
    if n > 0 then return day + (n - 1) * 7 end
    local last = date("!*t", time({ year = month == 12 and year + 1 or year, month = month % 12 + 1, day = 1, hour = 12 }) - 86400).day
    while day + 7 <= last do day = day + 7 end
    return day
end
local function between(t, m1, d1, m2, d2)
    local v, a, b = t.month * 100 + t.day, m1 * 100 + d1, m2 * 100 + d2
    return v >= a and v < b
end
local dstCache = {}
local function dst()
    local t = date("!*t")
    local k = t.year * 1000 + t.yday
    if dstCache.k ~= k then
        dstCache.k = k
        dstCache.us = between(t, 3, sunday(t.year, 3, 2), 11, sunday(t.year, 11, 1))
        dstCache.eu = between(t, 3, sunday(t.year, 3, -1), 10, sunday(t.year, 10, -1))
        dstCache.south = not between(t, 4, sunday(t.year, 4, 1), 10, sunday(t.year, 10, 1))
    end
    return dstCache
end

local US_SUMMER = { [-12] = "ADT", [-16] = "EDT", [-20] = "CDT", [-24] = "MDT", [-28] = "PDT", [-32] = "AKDT", [-40] = "HST" }
local US_WINTER = { [-16] = "AST", [-20] = "EST", [-24] = "CST", [-28] = "MST", [-32] = "PST", [-36] = "AKST", [-40] = "HST" }
local EU_SUMMER = { [4] = "BST", [8] = "CEST", [12] = "EEST" }
local EU_WINTER = { [0] = "GMT", [4] = "CET", [8] = "EET" }
local SOUTH_SUMMER = { [44] = "AEDT", [42] = "ACDT", [52] = "NZDT" }
local SOUTH_WINTER = { [40] = "AEST", [38] = "ACST", [48] = "NZST" }
local ALWAYS = { [-12] = "BRT", [12] = "MSK", [22] = "IST", [28] = "ICT", [32] = "AWST", [36] = "JST" }
function Char.TzName(q)
    q = tonumber(q)
    if not q then return nil end
    local d = dst()
    return (d.us and US_SUMMER or US_WINTER)[q] or (d.eu and EU_SUMMER or EU_WINTER)[q]
        or (d.south and SOUTH_SUMMER or SOUTH_WINTER)[q] or ALWAYS[q]
end

function Char.TzText(q)
    local utc = Char.UtcText(q)
    if not utc then return nil end
    local name = Char.TzName(q)
    return name and (name .. " (" .. utc .. ")") or utc
end

function Char.LocalTimeText(q)
    q = tonumber(q)
    if not q then return nil end
    local t = date("!*t", time() + q * 900)
    local h = t.hour % 12
    return string.format("%d:%02d %s", h == 0 and 12 or h, t.min, t.hour < 12 and "am" or "pm")
end

function Char:SpecOf(key)
    local s = store()
    local e = s and key and s.chars[key]
    local p = e and e.sp
    local main = e and e.main
    if key and key == me() then p = Char.ReadMySpec() or p; main = Char.MyMain() end
    main = parseOff(main)
    local m = GW.Roster:Get(key)
    local names = m and SPEC_NAMES[m.class] or {}
    if main then
        local tree, role = tonumber(main:sub(1, 1)), main:sub(2, 2)
        return { tree = tree, name = names[tree] or ("Tree " .. tree), points = p, role = role,
            roles = Char.RolesOf(m and m.class, tree), picked = true }
    end
    if not p then return nil end
    local best = 1
    for i = 2, 3 do if p[i] > p[best] then best = i end end
    local roles = Char.RolesOf(m and m.class, best)
    local role = roles[1]
    if #roles > 1 then
        local fr = (key == me()) and Char.MyFeral() or (e and e.fr)
        role = fr
    end
    return { tree = best, name = names[best] or ("Tree " .. best), points = p, role = role, roles = roles }
end

function Char:OffOf(key)
    local off
    if key and key == me() then off = Char.MyOff()
    else
        local s = store()
        local e = s and key and s.chars[key]
        off = e and e.off
    end
    off = parseOff(off)
    if not off then return nil end
    local tree, role = tonumber(off:sub(1, 1)), off:sub(2, 2)
    local m = GW.Roster:Get(key)
    local names = m and SPEC_NAMES[m.class] or {}
    return { tree = tree, name = names[tree] or ("Tree " .. tree), role = role }
end

function Char.SpecIcons(sp, size)
    if not sp then return "" end
    if sp.role then return Char.RoleIcon(sp.role, size) end
    local out = ""
    for _, r in ipairs(sp.roles or {}) do out = out .. Char.RoleIcon(r, size) end
    return out
end

function Char:SpecText(key)
    local sp = self:SpecOf(key)
    if not sp then return nil end
    local role = sp.role and Char.ROLE_NAMES[sp.role] or (#(sp.roles or {}) > 1 and "Tank or Damage") or nil
    return Char.SpecIcons(sp) .. " " .. sp.name .. (role and (", " .. role) or "")
        .. (sp.points and (" (" .. table.concat(sp.points, "/") .. ")") or "")
end

function Char:OffText(key)
    local o = self:OffOf(key)
    if not o then return nil end
    return Char.RoleIcon(o.role) .. " " .. o.name .. ", " .. (Char.ROLE_NAMES[o.role] or "")
end

function Char:TzOf(key)
    if key and key == me() then return Char.MyTz() end
    local s = store()
    local e = s and key and s.chars[key]
    return e and e.tz
end

local function mergeAtt(a, b)
    local set, out = {}, {}
    for ch in ((a or "") .. (b or "")):gmatch("[a-z]") do
        if not set[ch] then set[ch] = true; out[#out + 1] = ch end
    end
    table.sort(out)
    return #out > 0 and table.concat(out) or nil
end
local function parseAtt(text)
    text = tostring(text or "")
    return text:match("^[a-z]+$") and #text <= 8 and mergeAtt(text) or nil
end

local LOCKPICKING, LOCK_STEP = 633, 5
local function parseLock(text)
    local n = tonumber(text)
    return n and n % 1 == 0 and n >= 1 and n <= 450 and n or nil
end

function Char.MyLock()
    local _, class = UnitClass("player")
    if class ~= "ROGUE" or not (C_SkillInfo and C_SkillInfo.GetSkillLineInfoByID) then return nil end
    local ok, info = pcall(C_SkillInfo.GetSkillLineInfoByID, LOCKPICKING)
    local rank = ok and type(info) == "table" and info.rank
    if GW.IsSecret(rank) or type(rank) ~= "number" or rank < 1 then return nil end
    return parseLock(math.max(1, math.floor(rank / LOCK_STEP) * LOCK_STEP))
end

local function take(key, at, tz, sp, off, fr, main, att, lock)
    local s = store()
    at = tonumber(at)
    if not (s and key and at and at > 0) then return false end
    at = math.min(at, now() + FUTURE)
    local old = s.chars[key]
    if old and (old.at or 0) >= at then
        if lock and not old.lock then old.lock = lock end
        local merged = mergeAtt(old.att, att)
        if merged ~= old.att then old.att = merged; GW:Fire("PROFILES_CHANGED", key); return true end
        return false
    end
    s.chars[key] = { at = at, tz = tz, sp = sp, off = off, fr = fr, main = main, att = mergeAtt(old and old.att, att), lock = lock or (old and old.lock) }
    GW:Fire("PROFILES_CHANGED", key)
    return true
end

local function parse(tzText, spText)
    local tz = tonumber(tzText)
    if tz and (tz < -48 or tz > 56 or tz % 1 ~= 0) then tz = nil end
    local a, b, c = tostring(spText or ""):match("^(%d+)%.(%d+)%.(%d+)$")
    a, b, c = tonumber(a), tonumber(b), tonumber(c)
    local sp = (a and b and c and a + b + c <= 120) and { a, b, c } or nil
    return tz, sp
end

function Char.MyOff()
    local key = me()
    local t = type(GW.settings.offSpec) == "table" and GW.settings.offSpec
    return key and t and parseOff(t[key]) or nil
end
function Char.MyFeral()
    local key = me()
    local t = type(GW.settings.feralRole) == "table" and GW.settings.feralRole
    return key and t and parseFr(t[key]) or nil
end
function Char.MyMain()
    local key = me()
    local t = type(GW.settings.mainSpec) == "table" and GW.settings.mainSpec
    return key and t and parseOff(t[key]) or nil
end
function Char:SetMyMain(v)
    local key = me()
    if not key then return end
    GW.settings.mainSpec = type(GW.settings.mainSpec) == "table" and GW.settings.mainSpec or {}
    GW.settings.mainSpec[key] = parseOff(v)
    self:PublishMine()
end

function Char.SpecChoices(class, first)
    local out = { first }
    for tree, name in ipairs(SPEC_NAMES[class] or {}) do
        local roles = Char.RolesOf(class, tree)
        for _, r in ipairs(roles) do
            local label = #roles > 1 and ((r == "t" and "Bear") or (r == "d" and "Cat") or (name .. " " .. Char.ROLE_NAMES[r])) or name
            out[#out + 1] = { tree .. r, Char.RoleIcon(r, 12) .. " " .. label }
        end
    end
    return out
end

function Char:SetMyOff(v)
    local key = me()
    if not key then return end
    GW.settings.offSpec = type(GW.settings.offSpec) == "table" and GW.settings.offSpec or {}
    GW.settings.offSpec[key] = parseOff(v)
    self:PublishMine()
end
function Char:SetMyFeral(v)
    local key = me()
    if not key then return end
    GW.settings.feralRole = type(GW.settings.feralRole) == "table" and GW.settings.feralRole or {}
    GW.settings.feralRole[key] = parseFr(v)
    self:PublishMine()
end

Char.ATTUNES = {
    { id = "o", name = "Onyxia", long = "Onyxia's Lair", quests = { 6502, 6602 },
      icon = "Interface\\Icons\\INV_Misc_Head_Dragon_01" },
    { id = "u", name = "UBRS key", long = "Upper Blackrock Spire key (Seal of Ascension)", quests = { 4743 }, have = "Has the key", missing = "No key yet",
      icon = "Interface\\Icons\\INV_Jewelry_Ring_01" },
}
local function questDone(q)
    if C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted then return C_QuestLog.IsQuestFlaggedCompleted(q) end
    if IsQuestFlaggedCompleted then return IsQuestFlaggedCompleted(q) end
    return false
end

function Char.MyAtt()
    local key = me()
    local t = type(GW.settings.attuned) == "table" and GW.settings.attuned
    return key and t and parseAtt(t[key]) or nil
end

function Char:CheckMyAttunes()
    local key = me()
    if not key then return false end
    local have = Char.MyAtt()
    local found = have
    for _, a in ipairs(Char.ATTUNES) do
        if not (have and have:find(a.id, 1, true)) then
            for _, q in ipairs(a.quests) do
                if questDone(q) then found = mergeAtt(found, a.id); break end
            end
        end
    end
    if found == have then return false end
    GW.settings.attuned = type(GW.settings.attuned) == "table" and GW.settings.attuned or {}
    GW.settings.attuned[key] = found
    return true
end

function Char:AttOf(key)
    if key and key == me() then
        local s = store()
        local e = s and s.chars[key]
        return mergeAtt(Char.MyAtt(), e and e.att)
    end
    local s = store()
    local e = s and key and s.chars[key]
    return e and e.att
end
function Char:IsAttuned(key, id) local a = self:AttOf(key); return a and a:find(id, 1, true) ~= nil or false end

function Char:AttuneList(key)
    local out = {}
    for _, a in ipairs(Char.ATTUNES) do if self:IsAttuned(key, a.id) then out[#out + 1] = a end end
    return out
end

function Char:AttuneKnown(key)
    local s = store()
    return (s and key and s.chars[key] or key == me()) and true or false
end

function Char:AttuneAll(key)
    local out = {}
    if not self:AttuneKnown(key) then return out end
    for _, a in ipairs(Char.ATTUNES) do out[#out + 1] = { a = a, has = self:IsAttuned(key, a.id) } end
    return out
end

function Char.MissingText(a) return a.missing or "Not attuned" end

function Char:AttuneIcons(key)
    if not self:AttuneKnown(key) then return nil end
    local parts = {}
    for _, x in ipairs(self:AttuneAll(key)) do
        parts[#parts + 1] = "|T" .. x.a.icon .. ":16:16:0:0:64:64:5:59:5:59" .. (x.has and "" or ":90:90:90") .. "|t"
    end
    return #parts > 0 and table.concat(parts, " ") or nil
end

function Char:LockOf(key)
    if key and key == me() then return Char.MyLock() end
    local s = store()
    local e = s and key and s.chars[key]
    return e and e.lock
end

local lastSent, lastText = 0, nil

function Char:PublishMine(force)
    local key = me()
    if not (key and IsInGuild()) then return end
    local sp = Char.ReadMySpec()
    local old = (store() or { chars = {} }).chars[key]
    sp = sp or (old and old.sp)
    local tz = Char.MyTz()
    local off, fr, main = Char.MyOff(), Char.MyFeral(), Char.MyMain()
    local att, lock = Char.MyAtt(), Char.MyLock()
    local text = (tz and tostring(tz) or "-") .. "^" .. (sp and table.concat(sp, ".") or "-")
        .. "^" .. (off or "-") .. "^" .. (fr or "-") .. "^" .. (main or "-") .. "^" .. (att or "-")
        .. "^" .. (lock or "-")
    if not force and text == lastText then return end
    lastText, lastSent = text, now()
    local at = math.max(now(), (old and old.at or 0) + 1)
    take(key, at, tz, sp, off, fr, main, att, lock)
    GW.Comm:Send("T^m^" .. b36(at) .. "^" .. text)
end

Char.PublishSoon = GW.Debounce(15, function() Char:PublishMine() end)

function Char:Relay(from)
    local s = store()
    if not s then return end
    local m = me()
    for key, c in pairs(s.chars) do
        if key ~= m and (c.at or 0) > from and GW.Roster:Get(key) and not GW.Comm:OnlineWithWorkshop(key) then
            GW.Comm:Send(table.concat({ "T", "d", key, b36(c.at), c.tz and tostring(c.tz) or "-",
                c.sp and table.concat(c.sp, ".") or "-", c.off or "-", c.fr or "-", c.main or "-", c.att or "-", c.lock or "-" }, "^"))
        end
    end
end

local ownPending, relay = false, nil
function Char:OnMessage(by, body)
    local sub, rest = body:match("^(%a+)%^?(.*)$")
    if sub == "m" or sub == "d" then
        local key = by
        if sub == "d" then
            relay = nil
            local k, r = rest:match("^([^%^]+)%^(.*)$")
            key, rest = k and GW.Roster:Resolve(k), r or ""
            if not key or key == me() then return end
        end
        local at, tz, sp, more = rest:match("^(%w+)%^([^%^]*)%^([^%^]*)(.*)$")
        if at then
            local t, s = parse(tz, sp)
            local off, fr, main, att, lock = more:match("^%^([^%^]*)%^?([^%^]*)%^?([^%^]*)%^?([^%^]*)%^?([^%^]*)")
            take(key, tonumber(at, 36), t, s, parseOff(off), parseFr(fr), parseOff(main), parseAtt(att), parseLock(lock))
        end
    elseif sub == "ask" then
        if not ownPending then
            ownPending = true
            C_Timer.After(math.random(50, 250) / 10, function()
                ownPending = false
                if now() - lastSent >= 20 then Char:PublishMine(true) end
            end)
        end
        local from = rest ~= "" and tonumber(rest, 36) or nil
        if from then
            if relay then relay.since = math.min(relay.since, from)
            else
                local token = { since = from }
                relay = token
                C_Timer.After(math.random(60, 160) / 10, function()
                    if relay ~= token then return end
                    relay = nil
                    Char:Relay(token.since)
                end)
            end
        end
    end
end

for _, e in ipairs({ "CHARACTER_POINTS_CHANGED", "PLAYER_TALENT_UPDATE", "TRAIT_CONFIG_UPDATED", "ACTIVE_TALENT_GROUP_CHANGED", "SKILL_LINES_CHANGED" }) do
    GW:RegisterEvent(e, function() Char.PublishSoon() end)
end

GW:RegisterEvent("QUEST_TURNED_IN", function()
    C_Timer.After(2, function() if Char:CheckMyAttunes() then GW:Fire("PROFILES_CHANGED", me()); Char:PublishMine() end end)
end)

GW:On("LOGIN", "character", function()
    C_Timer.After(5, function() if Char:CheckMyAttunes() then GW:Fire("PROFILES_CHANGED", me()) end end)
    C_Timer.After(math.random(26, 42), function()
        if not IsInGuild() then return end
        Char:CheckMyAttunes()
        Char:PublishMine(true)
        GW.Comm:Send("T^ask^" .. b36(GW.Comm:Since()))
    end)
end)
