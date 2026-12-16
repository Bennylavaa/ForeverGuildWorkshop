local _, ns = ...
local GW = ns.GW

local Chat = { officer = {} }
GW.Chat = Chat

Chat.MAX = 1000
local now = GW.Now

local function guildLog()
    local s = GW:Store()
    if not s then return {} end
    s.chatLog = s.chatLog or {}
    return s.chatLog
end

local function officerLog()
    local s = GW:Store()
    if not s or not Chat:CanOfficer() then return {} end
    s.officerLog = s.officerLog or {}
    return s.officerLog
end

local function classOf(guid)
    if not guid or GW.IsSecret(guid) or not GetPlayerInfoByGUID then return nil end
    local _, class = GetPlayerInfoByGUID(guid)
    if GW.IsSecret(class) then return nil end
    return class
end

local function coded(m) return type(m) == "string" and m:find("|K", 1, true) ~= nil end
Chat.Coded = coded
local sessionStart = now()

local function add(list, author, msg, guid)
    list[#list + 1] = {
        t = now(),
        n = (Ambiguate and Ambiguate(author, "guild")) or author,
        c = classOf(guid),
        m = (tostring(msg):gsub("%c", " ")),
    }
    while #list > Chat.MAX do table.remove(list, 1) end
    GW:Fire("CHAT_CHANGED")
end

GW:RegisterEvent("CHAT_MSG_GUILD", function(_, msg, author, ...)
    if GW.IsSecret(msg, author) or not msg or not author or author == "" then return end
    local guid = select(10, ...)
    add(guildLog(), author, msg, guid)
end)

GW:RegisterEvent("CHAT_MSG_OFFICER", function(_, msg, author, ...)
    if GW.IsSecret(msg, author) or not msg or not author or author == "" then return end
    local guid = select(10, ...)
    add(officerLog(), author, msg, guid)
end)

local function club()
    if not (C_Club and C_Club.GetGuildClubId and C_Club.GetStreams and C_Club.GetMessageRanges and C_Club.GetMessagesBefore) then return nil end
    local id = C_Club.GetGuildClubId()
    if not id or GW.IsSecret(id) then return nil end
    return id
end

local function stream(kind)
    local clubId = club()
    if not clubId or GW.ChatLocked() then return nil end
    local T = Enum and Enum.ClubStreamType or {}
    local want = kind == "officer" and (T.Officer or 2) or (T.Guild or 1)
    for _, s in ipairs(C_Club.GetStreams(clubId) or {}) do
        if not GW.IsSecret(s.streamType, s.streamId) and s.streamType == want then return clubId, s.streamId end
    end
end

local function rangeMessages(clubId, sid, max)
    local ranges = C_Club.GetMessageRanges(clubId, sid) or {}
    local all, seen = {}, {}
    for i = #ranges, 1, -1 do
        local r = ranges[i]
        local list
        if C_Club.GetMessagesInRange and r.oldestMessageId and r.newestMessageId then
            list = C_Club.GetMessagesInRange(clubId, sid, r.oldestMessageId, r.newestMessageId)
        elseif r.newestMessageId then
            list = C_Club.GetMessagesBefore(clubId, sid, r.newestMessageId, max)
        end
        for _, msg in ipairs(list or {}) do
            local id = msg.messageId
            local k = id and not GW.IsSecret(id.epoch, id.position) and (tostring(id.epoch) .. ":" .. tostring(id.position)) or nil
            if k and not seen[k] then seen[k] = true; all[#all + 1] = msg end
        end
        if #all >= max then break end
    end
    return all, #ranges
end
Chat.RangeMessages = rangeMessages

local function serverLines(kind, max)
    local clubId, sid = stream(kind)
    if not clubId then return nil end
    local out = {}
    for _, msg in ipairs((rangeMessages(clubId, sid, max))) do
        local a, id = msg.author, msg.messageId
        if a and id and not GW.IsSecret(msg.destroyed, id.epoch, msg.content, a.name, a.classID)
            and not msg.destroyed and type(msg.content) == "string" and type(a.name) == "string" and a.name ~= "" then
            out[#out + 1] = {
                t = math.floor(id.epoch / 1e6), n = a.name,
                c = a.classID and GetClassInfo and select(2, GetClassInfo(a.classID)) or nil,
                m = (msg.content:gsub("%c", " ")),
            }
        end
    end
    return #out > 0 and out or nil
end

function Chat.Readable(m)
    m = tostring(m or "")
    if m == "" then return false end
    if #m <= 24 and m:sub(1, 1) == "|" and not m:find("|h", 1, true) then return false end
    return true
end

function Chat:Lines(kind, max)
    if GW.ChatLocked() then return nil, "locked" end
    max = max or self.MAX
    local out, seen, said = {}, {}, {}
    local function who(l) return GW.Norm(tostring(l.n or ""):match("^([^%-]*)") or "") end
    local function put(l)
        local k = who(l) .. "\031" .. (l.m or "")
        local times = seen[k]
        if times then
            for _, t in ipairs(times) do if math.abs(t - (l.t or 0)) < 120 then return end end
        else times = {}; seen[k] = times end
        times[#times + 1] = l.t or 0
        local w = who(l)
        said[w] = said[w] or {}
        table.insert(said[w], l.t or 0)
        out[#out + 1] = l
    end
    for _, l in ipairs(kind == "officer" and officerLog() or guildLog()) do
        if (l.m or "") ~= "" and not (coded(l.m) and (l.t or 0) < sessionStart) then put(l) end
    end
    for _, l in ipairs(serverLines(kind, max) or {}) do
        local dup = false
        if not Chat.Readable(l.m) then
            for _, t in ipairs(said[who(l)] or {}) do
                if math.abs(t - (l.t or 0)) <= 5 then dup = true; break end
            end
        end
        if not dup and (l.m or "") ~= "" then put(l) end
    end
    table.sort(out, function(a, b) return (a.t or 0) < (b.t or 0) end)
    if #out > max then
        local cut = {}
        for i = #out - max + 1, #out do cut[#cut + 1] = out[i] end
        out = cut
    end
    return out
end

Chat.PAGE = 100
local function askHistory(clubId, sid)
    if not C_Club.RequestMoreMessagesBefore then return end
    local ranges = C_Club.GetMessageRanges(clubId, sid) or {}
    local r = ranges[#ranges]
    if r then pcall(C_Club.RequestMoreMessagesBefore, clubId, sid, r.oldestMessageId, Chat.PAGE)
    else pcall(C_Club.RequestMoreMessagesBefore, clubId, sid, nil, Chat.PAGE) end
end

local function held(clubId, sid)
    return #(rangeMessages(clubId, sid, Chat.MAX))
end

Chat.watching = nil
function Chat:Watch(kind, on)
    local clubId, sid = stream(kind)
    if not clubId then return end
    if on then
        self.watching = kind
        self.paging = (self.paging or 0) + 1
        local run = self.paging
        local other = kind == "officer" and "guild" or "officer"
        local oc, osid = stream(other)
        if oc and C_Club.UnfocusStream then pcall(C_Club.UnfocusStream, oc, osid) end
        if C_Club.SetClubPresenceSubscription then pcall(C_Club.SetClubPresenceSubscription, clubId) end
        if C_Club.FocusStream then
            local ok, focused = pcall(C_Club.FocusStream, clubId, sid)
            self.lastFocus = { kind = kind, ok = ok, focused = focused, at = now() }
        end
        askHistory(clubId, sid)
        local last, still = -1, 0
        local function step(n)
            if self.watching ~= kind or self.paging ~= run or n > 40 then return end
            local c, s = stream(kind)
            if not c then return end
            local have = held(c, s)
            GW:Fire("CHAT_CHANGED")
            if have >= self.MAX then return end
            if have == last then still = still + 1 else still = 0 end
            last = have
            if have > 0 and still >= 3 then return end
            if have == 0 and C_Club.FocusStream then pcall(C_Club.FocusStream, c, s) end
            askHistory(c, s)
            C_Timer.After(1, function() step(n + 1) end)
        end
        C_Timer.After(0.5, function() step(1) end)
    else
        if self.watching == kind then self.watching = nil end
        if C_Club.UnfocusStream then pcall(C_Club.UnfocusStream, clubId, sid) end
    end
end

function Chat:Debug()
    local P = function(s) GW.Print("|cffffc24dchatdebug|r " .. s) end
    P("locked " .. tostring(GW.ChatLocked()) .. ", can read officer " .. tostring(self:CanOfficer()) .. ", watching " .. tostring(self.watching))
    local f = self.lastFocus
    if f then P("last focus: " .. f.kind .. " ok " .. tostring(f.ok) .. " focused " .. tostring(f.focused) .. ", " .. (now() - f.at) .. "s ago") end
    for _, kind in ipairs({ "guild", "officer" }) do
        local c, s = stream(kind)
        if not c then
            P(kind .. ": no stream found")
        else
            local sub = C_Club.IsSubscribedToStream and C_Club.IsSubscribedToStream(c, s)
            local ranges = C_Club.GetMessageRanges(c, s) or {}
            local sizes = {}
            for i, r in ipairs(ranges) do
                local n = C_Club.GetMessagesInRange and #(C_Club.GetMessagesInRange(c, s, r.oldestMessageId, r.newestMessageId) or {})
                    or #(C_Club.GetMessagesBefore(c, s, r.newestMessageId, 1000) or {})
                sizes[#sizes + 1] = tostring(n)
            end
            local msgs = rangeMessages(c, s, self.MAX)
            local readable = 0
            for _, l in ipairs(serverLines(kind, self.MAX) or {}) do if Chat.Readable(l.m) then readable = readable + 1 end end
            local kept, keptCoded = 0, 0
            for _, l in ipairs(kind == "officer" and officerLog() or guildLog()) do
                kept = kept + 1
                if coded(l.m) then keptCoded = keptCoded + 1 end
            end
            P(string.format("%s: stream %s, subscribed %s, %d range(s) [%s], %d messages held, %d readable, kept %d (%d coded), shown %d",
                kind, tostring(s), tostring(sub), #ranges, table.concat(sizes, ","), #msgs, readable, kept, keptCoded, #(self:Lines(kind) or {})))
        end
    end
end

function Chat:LoadOlder(kind, count)
    local clubId, sid = stream(kind)
    if not clubId then return false end
    askHistory(clubId, sid)
    return true
end

function Chat:Kept(kind) return kind == "officer" and officerLog() or guildLog() end

GW:On("LOGIN", "chatundo", function()
    local s = GW:Store()
    if not s then return end
    local olog = s.officerLog
    while olog and #olog > Chat.MAX do table.remove(olog, 1) end
    local log = s.chatLog
    while log and #log > Chat.MAX do table.remove(log, 1) end
    for _, l in ipairs({ olog or {}, log or {} }) do
        for i = #l, 1, -1 do
            if coded(l[i].m) and (l[i].t or 0) < sessionStart then table.remove(l, i) end
        end
    end
end)

GW:RegisterEvent("CLUB_STREAM_SUBSCRIBED", function(_, clubId, streamId)
    local kind = Chat.watching
    if not kind then return end
    local c, s = stream(kind)
    if c and c == clubId and s == streamId then askHistory(c, s) end
end)

function Chat:Send(text, kind)
    text = GW.CleanText(text, 255)
    if text == "" then return false end
    return GW.SendChat(text, kind == "officer" and "OFFICER" or "GUILD")
end

function Chat:CanOfficer()
    if C_GuildInfo and C_GuildInfo.CanSpeakInOfficerChat then
        local ok, yes = pcall(C_GuildInfo.CanSpeakInOfficerChat)
        if ok then return yes and true or false end
    end
    if GW.CanViewOfficerNote() then return true end
    return GW.Notices and GW.Notices:AmOfficer() or false
end

local Mentions = {}
Chat.Mentions = Mentions
Mentions.MAX = 50
Mentions.unread = 0

function Mentions:Settings()
    local s = GW.settings
    s.mentions = s.mentions or {}
    local m = s.mentions
    if m.on == nil then m.on = true end
    if m.sound == nil then m.sound = true end
    if m.officerCall == nil then m.officerCall = true end
    m.words = m.words or {}
    return m
end

local function norm(s) return " " .. tostring(s or ""):lower():gsub("[%s%p%c]+", " ") .. " " end
local function hasWord(hay, word)
    local n = norm(word)
    if not n:find("[^ ]") then return false end
    return hay:find(n, 1, true) ~= nil
end

local function myFirstName()
    local key = GW.Roster:OwnKey() or UnitName("player") or ""
    return (key:match("^([^%s%-]+)")) or key
end

function Mentions:Match(msg, kind)
    local cfg = self:Settings()
    if not cfg.on or type(msg) ~= "string" then return nil end
    local hay = norm(msg:gsub("|H.-|h(.-)|h", "%1"):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
    local me = myFirstName()
    if me ~= "" and hasWord(hay, me) then return me end
    for _, w in ipairs(cfg.words) do if hasWord(hay, w) then return w end end
    if kind == "guild" and cfg.officerCall and GW.Notices and GW.Notices:AmOfficer() then
        if hasWord(hay, "officer") or hasWord(hay, "officers") then return "officer" end
    end
    return nil
end

function Mentions:Log()
    local s = GW:Store()
    if not s then return {} end
    s.mentions = s.mentions or {}
    local key = GW.Roster:OwnKey() or "?"
    s.mentions[key] = s.mentions[key] or {}
    return s.mentions[key]
end

function Mentions:Shown()
    local oldest = {}
    for _, kind in ipairs({ "guild", "officer" }) do
        local lines = Chat:Lines(kind)
        oldest[kind] = lines and lines[1] and (lines[1].t or 0) - 120 or nil
    end
    local out = {}
    for _, e in ipairs(self:Log()) do
        local cut = oldest[e.k == "officer" and "officer" or "guild"]
        if not cut or (e.t or 0) >= cut then out[#out + 1] = e end
    end
    return out
end

function Mentions:Remove(entry)
    local log = self:Log()
    for i = #log, 1, -1 do
        if log[i] == entry then table.remove(log, i); GW:Fire("CHAT_CHANGED"); return end
    end
end

function Mentions:Clear()
    local log = self:Log()
    for i = #log, 1, -1 do log[i] = nil end
    self.unread = 0
    GW:Fire("CHAT_CHANGED")
end

function Mentions:Read() if self.unread > 0 then self.unread = 0; GW:Fire("CHAT_CHANGED") end end

local cooldown = {}
local function heard(kind, msg, author)
    local key = GW.Roster:Resolve(author)
    if key and key == GW.Roster:OwnKey() then return end
    local term = Mentions:Match(msg, kind)
    if not term then return end
    local who = (Ambiguate and Ambiguate(author, "guild")) or author
    local log = Mentions:Log()
    table.insert(log, 1, { t = now(), n = who, m = (tostring(msg):gsub("%c", " ")), w = term, k = kind })
    while #log > Mentions.MAX do table.remove(log) end
    Mentions.unread = Mentions.unread + 1
    GW:Fire("CHAT_CHANGED")
    local tag = who .. "|" .. term
    if cooldown[tag] and now() - cooldown[tag] < 5 then return end
    cooldown[tag] = now()
    local cfg = Mentions:Settings()
    GW.Print(string.format("|cffffd100mention|r (%s) %s: %s", kind == "officer" and "officers" or "guild", who:match("^([^%-]+)") or who, msg))
    if cfg.sound and PlaySound then PlaySound(SOUNDKIT and SOUNDKIT.TELL_MESSAGE or 3081) end
end

GW:RegisterEvent("CHAT_MSG_GUILD", function(_, msg, author)
    if GW.IsSecret(msg, author) or not msg or not author then return end
    heard("guild", msg, author)
end)
GW:RegisterEvent("CHAT_MSG_OFFICER", function(_, msg, author)
    if GW.IsSecret(msg, author) or not msg or not author then return end
    heard("officer", msg, author)
end)

for _, e in ipairs({ "CLUB_MESSAGE_ADDED", "CLUB_MESSAGE_HISTORY_RECEIVED", "CLUB_STREAMS_LOADED", "CLUB_STREAM_SUBSCRIBED" }) do
    GW:RegisterEvent(e, function() GW:Fire("CHAT_CHANGED") end)
end
