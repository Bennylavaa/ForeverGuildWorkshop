local _, ns = ...
local GW = ns.GW

local Tags = {}
GW.ChatTags = Tags

local NEW_DAYS = 7
local BIRTHDAY_DAYS = 3
local KEEP = 300
local MEDIA = "Interface\\AddOns\\ForeverGuildWorkshop\\Media\\"
local now = GW.Now

Tags.CAKE = "|T" .. MEDIA .. "tag-cake:14:14|t"
Tags.MURLOC = "|A:newplayerchat-chaticon-newcomer:16:16|a"
Tags.HAMMER = "|T" .. MEDIA .. "tag-hammer:14:14|t"

function Tags:Settings()
    local s = GW.settings
    s.chatTags = s.chatTags or {}
    return s.chatTags
end

function Tags:Set(id, on)
    self:Settings()[id] = on and true or false
    self:Clear()
end

local cache = {}
function Tags:Clear() cache = {} end

local function firstName(key) return key:match("^([^%s%-]+)") or key end

local function isNew(key, others)
    local after = now() - NEW_DAYS * 86400
    local at = GW.Profiles:JoinOf(key)
    if not at or at < after then return false end
    for _, k in ipairs(others) do
        local other = GW.Profiles:JoinOf(k)
        if not other or other < after then return false end
    end
    return true
end

local function nearBirthday(bd)
    local m, d = tostring(bd or ""):match("^(%d%d)(%d%d)$")
    m, d = tonumber(m), tonumber(d)
    if not (m and d) then return false end
    local t = date("*t", now())
    local today = time({ year = t.year, month = t.month, day = t.day, hour = 12 })
    for y = t.year - 1, t.year + 1 do
        local days = math.floor(math.abs(time({ year = y, month = m, day = d, hour = 12 }) - today) / 86400 + 0.5)
        if days <= BIRTHDAY_DAYS then return true end
    end
    return false
end

local function birthdayOf(key, others)
    local bd = GW.Profiles:BirthdayOf(key)
    if bd then return bd end
    for _, k in ipairs(others) do
        bd = GW.Profiles:BirthdayOf(k)
        if bd then return bd end
    end
end

function Tags.Compose(info, cfg)
    local parts = {}
    if cfg.new and info.new then parts[#parts + 1] = Tags.MURLOC end
    if cfg.birthday and info.birthday then parts[#parts + 1] = Tags.CAKE end
    if cfg.role and info.role and info.role ~= "" then parts[#parts + 1] = info.role end
    if cfg.level and info.level and info.level > 0 then parts[#parts + 1] = "|cffa0a0a8[" .. info.level .. "]|r" end
    if cfg.main and info.main then
        parts[#parts + 1] = "|cffa0a0a8(|r|cff" .. GW.ClassHex(info.mainClass) .. info.main .. "|r|cffa0a0a8)|r"
    end
    return table.concat(parts, " ")
end

local function prefixOf(key)
    local m = GW.Roster:Get(key)
    if not m then return "" end
    local main, others = GW.Alts:Group(key)
    local mm = main ~= key and GW.Roster:Get(main) or nil
    return Tags.Compose({
        new = isNew(key, others),
        birthday = nearBirthday(birthdayOf(key, others)),
        role = GW.Character.SpecIcons(GW.Character:SpecOf(key), 14),
        level = tonumber(m.level),
        main = main ~= key and firstName(main) or nil,
        mainClass = mm and mm.class,
    }, Tags:Settings())
end

local function prefix(key)
    local c = cache[key]
    if not c or now() - c.at > KEEP then
        c = { at = now(), text = prefixOf(key) }
        cache[key] = c
    end
    return c.text
end

local function mine(keys)
    local me = GW.Roster:OwnKey()
    for _, key in ipairs(keys) do
        if key == me or GW.Alts:IsMine(key) then return true end
    end
    return false
end

local function canMake(kind, id)
    if kind == "item" then return mine(GW.Data:CraftersForItem(id)) end
    if kind == "enchant" or kind == "spell" then return mine(GW.Data:CraftersOf(id)) end
    return false
end

local function markLinks(msg)
    if not msg:find("|H", 1, true) then return msg end
    return (msg:gsub("(|H(%a+):(%d+)[^|]*|h.-|h)(|?)(r?)", function(link, kind, id, bar, r)
        if not canMake(kind, tonumber(id)) then return nil end
        if bar == "|" and r == "r" then return link .. "|r" .. Tags.HAMMER end
        return link .. Tags.HAMMER .. bar .. r
    end))
end

local function tagged(msg, author)
    local cfg = Tags:Settings()
    local key = GW.Roster:Resolve(author)
    if not key then return nil end
    local out = msg
    if cfg.craft and key ~= GW.Roster:OwnKey() then out = markLinks(out) end
    if cfg.new or cfg.birthday or cfg.role or cfg.level or cfg.main then
        local p = prefix(key)
        if p ~= "" then out = p .. " " .. out end
    end
    return out ~= msg and out or nil
end

local function filter(_, _, msg, author, ...)
    if GW.IsSecret(msg, author) or type(msg) ~= "string" or type(author) ~= "string" then return false end
    if not (GW.settings and GW.settings.chatTags and GW:Store()) then return false end
    local out = GW.SafeCall(tagged, msg, author)
    if not out then return false end
    return false, out, author, ...
end

local addFilter = (ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter) or ChatFrame_AddMessageEventFilter
if addFilter then
    addFilter("CHAT_MSG_GUILD", filter)
    addFilter("CHAT_MSG_OFFICER", filter)
end

GW:On("ROSTER_UPDATED", "chattags", function() Tags:Clear() end)
GW:On("PROFILES_CHANGED", "chattags", function() Tags:Clear() end)
