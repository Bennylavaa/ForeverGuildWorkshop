local _, ns = ...
local GW = ns.GW

local Polls = {}
GW.Polls = Polls

Polls.MAX_Q, Polls.MAX_OPT, Polls.MAX_OPTS = 200, 60, 8
local KEEP = 60 * 86400
local MAX_POLLS = 30
local FUTURE = 300
local PART = 180
local RS = "\030"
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

local function me() return GW.Roster:OwnKey() end
local function isOfficer(key) return key and GW.GuildConfig:IsOfficer(key) end
function Polls:AmOfficer() return (IsGuildLeader and IsGuildLeader()) or isOfficer(me()) end

local function store()
    local s = GW:Store()
    if not s then return nil end
    s.polls = s.polls or {}
    return s
end

local function changed() GW:Fire("POLLS_CHANGED") end

local function clean(text, max)
    return (GW.CleanText(text, max):gsub("[%^\030\031=]", ""))
end

local function person(key)
    local m = GW.Alts and GW.Alts:MainOf(key)
    return m or key
end

function Polls:Get(id) local s = store(); return s and s.polls[id] end

function Polls:IsOpen(p)
    if not p or p.closed then return false end
    return not (p.closes and p.closes > 0 and now() >= p.closes)
end

function Polls:List()
    local s = store()
    local out = {}
    if not s then return out end
    for _, p in pairs(s.polls) do
        if not p.deleted and p.q then out[#out + 1] = p end
    end
    table.sort(out, function(a, b)
        local oa, ob = self:IsOpen(a), self:IsOpen(b)
        if oa ~= ob then return oa end
        return (a.at or 0) > (b.at or 0)
    end)
    return out
end

function Polls:Counted(p)
    local out = {}
    for voter, v in pairs(p and p.votes or {}) do
        local who = person(voter)
        local cur = out[who]
        if not cur or (v.at or 0) < (cur.at or 0) or ((v.at or 0) == (cur.at or 0) and voter < cur.voter) then
            out[who] = { voter = voter, c = v.c, at = v.at }
        end
    end
    return out
end

function Polls:Results(p)
    local counts, total = {}, 0
    for i = 1, #(p.opts or {}) do counts[i] = 0 end
    for _, v in pairs(self:Counted(p)) do
        total = total + 1
        for _, i in ipairs(v.c) do if counts[i] then counts[i] = counts[i] + 1 end end
    end
    return counts, total
end

function Polls:MyVote(p)
    local mine = self:Counted(p)[person(me() or "")]
    return mine and mine.c or nil
end

function Polls:CanSeeResults(p)
    return self:MyVote(p) ~= nil or not self:IsOpen(p) or self:AmOfficer()
end

function Polls:Waiting()
    local n = 0
    for _, p in ipairs(self:List()) do
        if self:IsOpen(p) and not self:MyVote(p) then n = n + 1 end
    end
    return n
end

local function prune()
    local s = store()
    if not s then return end
    local list = {}
    for id, p in pairs(s.polls) do
        local ended = p.closed or ((p.closes or 0) > 0 and p.closes) or nil
        if (ended and now() - ended > KEEP) or (p.deleted and now() - (p.deleted or 0) > KEEP) then
            s.polls[id] = nil
        else
            list[#list + 1] = p
        end
    end
    if #list > MAX_POLLS then
        table.sort(list, function(a, b) return (a.at or 0) > (b.at or 0) end)
        for i = MAX_POLLS + 1, #list do s.polls[list[i].id] = nil end
    end
end

local function validId(id) return type(id) == "string" and id:match("^[%w%.]+$") and #id <= 20 end

local function choices(text, n)
    local out, seen = {}, {}
    for d in tostring(text or ""):gmatch("[^%.]+") do
        local i = tonumber(d)
        if not i or i < 1 or i > n or i % 1 ~= 0 or seen[i] then return nil end
        seen[i] = true
        out[#out + 1] = i
    end
    table.sort(out)
    return #out > 0 and out or nil
end

local function takePoll(id, by, at, closes, flags, text)
    local s = store()
    if not (s and validId(id) and by and at and at > 0) then return end
    if not isOfficer(by) then return end
    local old = s.polls[id]
    if old and (old.deleted or old.q) then return end
    local f = {}
    for x in (text .. RS):gmatch("(.-)" .. RS) do f[#f + 1] = x end
    local q = clean(f[1] or "", Polls.MAX_Q)
    local opts = {}
    for i = 2, #f do
        local o = clean(f[i], Polls.MAX_OPT)
        if o ~= "" and #opts < Polls.MAX_OPTS then opts[#opts + 1] = o end
    end
    if q == "" or #opts < 2 then return end
    local p = old or { votes = {} }
    p.id, p.by, p.at, p.q, p.opts = id, by, math.min(at, now() + FUTURE), q, opts
    p.closes = (closes and closes > 0) and closes or nil
    p.multi = flags:find("m", 1, true) ~= nil
    p.anon = flags:find("a", 1, true) ~= nil
    s.polls[id] = p
    for voter, v in pairs(p.votes) do
        local c = choices(v.raw, #opts)
        if not c or (#c > 1 and not p.multi) then p.votes[voter] = nil else v.c, v.raw = c, nil end
    end
    prune()
    changed()
    if Polls:IsOpen(p) and by ~= me() then Polls.Announce(p) end
end

local function takeVote(id, voter, choiceText, at)
    local s = store()
    if not (s and validId(id) and voter and at) then return false end
    local p = s.polls[id]
    if p and p.deleted then return false end
    if not p then
        p = { id = id, votes = {} }
        s.polls[id] = p
    end
    local old = p.votes[voter]
    at = math.min(at, now() + FUTURE)
    if old and (old.at or 0) <= at then return false end
    if p.q then
        local c = choices(choiceText, #p.opts)
        if not c or (#c > 1 and not p.multi) then return false end
        if p.closed and at > p.closed then return false end
        if p.closes and at > p.closes then return false end
        p.votes[voter] = { c = c, at = at }
    else
        p.votes[voter] = { raw = choiceText, at = at }
    end
    changed()
    return true
end

local function encodePoll(p) return p.q .. RS .. table.concat(p.opts, RS) end

local function sendPoll(p)
    local text = encodePoll(p)
    local parts = math.max(1, math.ceil(#text / PART))
    local flags = (p.multi and "m" or "") .. (p.anon and "a" or "")
    for i = 1, parts do
        GW.Comm:Send(table.concat({ "V", "p", p.id, p.by, b36(p.at), b36(p.closes or 0), flags ~= "" and flags or "-",
            i, parts, text:sub((i - 1) * PART + 1, i * PART) }, "^"))
    end
    if p.closed then GW.Comm:Send("V^x^" .. p.id .. "^" .. b36(p.closed) .. "^" .. (p.closedBy or p.by)) end
end

local function voteText(v) return table.concat(v.c, ".") end

local function sendVotes(p)
    local chunk, len = {}, 0
    local head = "V^t^" .. p.id .. "^"
    local function flush()
        if #chunk > 0 then GW.Comm:Send(head .. table.concat(chunk, RS)) end
        chunk, len = {}, 0
    end
    for voter, v in pairs(p.votes or {}) do
        if v.c then
            local e = voter .. "=" .. voteText(v) .. "=" .. b36(v.at)
            if len + #e + 1 > 255 - #head then flush() end
            chunk[#chunk + 1] = e
            len = len + #e + 1
        end
    end
    flush()
end

function Polls:Create(question, answers, opts)
    if not self:AmOfficer() then return false, "Only officers and the guild master make polls." end
    local key = me()
    if not key then return false, "The roster has not loaded yet." end
    local q = clean(question, self.MAX_Q)
    local list = {}
    for _, a in ipairs(answers or {}) do
        a = clean(a, self.MAX_OPT)
        if a ~= "" and #list < self.MAX_OPTS then list[#list + 1] = a end
    end
    if q == "" then return false, "Write the question." end
    if #list < 2 then return false, "Give at least two answers." end
    opts = opts or {}
    local at = now()
    local id = b36(at) .. "." .. b36(math.random(36 * 36, 36 * 36 * 36 - 1))
    local days = tonumber(opts.days) or 0
    local flags = (opts.multi and "m" or "") .. (opts.anon and "a" or "")
    takePoll(id, key, at, days > 0 and (at + days * 86400) or 0, flags, encodePoll({ q = q, opts = list }))
    local p = self:Get(id)
    if not p then return false, "That poll could not be made." end
    sendPoll(p)
    return true, id
end

function Polls:Vote(id, list)
    local p = self:Get(id)
    if not (p and p.q) then return false, "That poll is gone." end
    if not self:IsOpen(p) then return false, "That poll is closed." end
    if self:MyVote(p) then return false, "You already answered this poll." end
    local key = me()
    if not key then return false, "The roster has not loaded yet." end
    table.sort(list)
    local text = table.concat(list, ".")
    if not takeVote(id, key, text, now()) then return false, "Pick an answer." end
    GW.Comm:Send("V^v^" .. id .. "^" .. text .. "^" .. b36(now()))
    return true
end

function Polls:Close(id)
    local p = self:Get(id)
    if not (p and self:AmOfficer()) then return end
    p.closed, p.closedBy = now(), me()
    changed()
    GW.Comm:Send("V^x^" .. id .. "^" .. b36(p.closed) .. "^" .. (p.closedBy or ""))
end

function Polls:Delete(id)
    local s = store()
    if not (s and s.polls[id] and self:AmOfficer()) then return end
    s.polls[id] = { id = id, deleted = now(), deletedBy = me(), votes = {} }
    changed()
    GW.Comm:Send("V^d^" .. id .. "^" .. (me() or ""))
end

local parts = {}
local pending
local heard

function Polls:OnMessage(by, body)
    local sub, rest = body:match("^(%a+)%^?(.*)$")
    if sub == "p" then
        local id, creator, at, closes, flags, i, total, text = rest:match("^([^%^]+)%^([^%^]+)%^(%w+)%^(%w+)%^([^%^]+)%^(%d+)%^(%d+)%^(.*)$")
        i, total = tonumber(i), tonumber(total)
        if not (id and i and total) or total < 1 or total > 8 or i > total then return end
        pending = nil
        local p = parts[id]
        if not p or p.total ~= total then p = { total = total, got = 0, parts = {} }; parts[id] = p end
        if not p.parts[i] then p.parts[i] = text; p.got = p.got + 1 end
        if p.got < p.total then return end
        parts[id] = nil
        if heard then heard["p" .. id] = true end
        takePoll(id, creator, tonumber(at, 36), tonumber(closes, 36), flags, table.concat(p.parts))
    elseif sub == "x" then
        local id, at, who = rest:match("^([^%^]+)%^(%w+)%^?([^%^]*)$")
        if who == "" then who = by end
        if id and heard then heard["x" .. id] = true end
        local p = id and self:Get(id)
        if p and who and isOfficer(who) and not p.closed then
            p.closed, p.closedBy = math.min(tonumber(at, 36) or now(), now() + FUTURE), who
            changed()
        end
    elseif sub == "d" then
        local id, who = rest:match("^([^%^]+)%^?([^%^]*)$")
        if who == "" then who = by end
        local s = store()
        if id and heard then heard["d" .. id] = true end
        if s and validId(id) and who and isOfficer(who) and not (s.polls[id] and s.polls[id].deleted) then
            s.polls[id] = { id = id, deleted = now(), deletedBy = who, votes = {} }
            changed()
        end
    elseif sub == "v" then
        local id, c, at = rest:match("^([^%^]+)%^([%d%.]+)%^(%w+)$")
        if id and heard then heard["v" .. id .. "=" .. by] = true end
        if id then takeVote(id, by, c, tonumber(at, 36)) end
    elseif sub == "t" then
        local id, list = rest:match("^([^%^]+)%^(.*)$")
        if not id then return end
        local n = 0
        for e in (list .. RS):gmatch("(.-)" .. RS) do
            local voter, c, at = e:match("^([^=]+)=([%d%.]+)=(%w+)$")
            if voter and heard then heard["v" .. id .. "=" .. voter] = true end
            if voter and GW.Roster:Get(voter) then takeVote(id, voter, c, tonumber(at, 36)) end
            n = n + 1
            if n > 40 then break end
        end
    elseif sub == "ask" then
        local token = {}
        pending = token
        C_Timer.After(math.random(30, 120) / 10, function()
            if pending ~= token then return end
            pending = nil
            Polls:PassOn()
        end)
    end
end

function Polls:PassOn()
    local s = store()
    if not s then return end
    prune()
    for id, p in pairs(s.polls) do
        if p.deleted then GW.Comm:Send("V^d^" .. id .. "^" .. (p.deletedBy or ""))
        elseif p.q then sendPoll(p); sendVotes(p) end
    end
end

function Polls:ShareMissed()
    local s = store()
    local h = heard
    heard = nil
    if not (s and h) then return end
    prune()
    for id, p in pairs(s.polls) do
        if p.deleted then
            if not h["d" .. id] then GW.Comm:Send("V^d^" .. id .. "^" .. (p.deletedBy or "")) end
        elseif p.q then
            if not h["p" .. id] then sendPoll(p); sendVotes(p)
            else
                if p.closed and not h["x" .. id] then
                    GW.Comm:Send("V^x^" .. id .. "^" .. b36(p.closed) .. "^" .. (p.closedBy or p.by))
                end
                local miss = {}
                for voter, v in pairs(p.votes or {}) do
                    if v.c and not h["v" .. id .. "=" .. voter] then miss[voter] = v end
                end
                if next(miss) then sendVotes({ id = id, votes = miss }) end
            end
        end
    end
end

local told = {}
function Polls.Announce(p)
    if told[p.id] or Polls:MyVote(p) then return end
    told[p.id] = true
    local m = GW.Roster:Get(p.by)
    GW.Print("new guild poll from " .. (m and m.name or p.by) .. ": \"" .. p.q .. "\"  Answer it in Guild > News.")
    if PlaySound and SOUNDKIT and SOUNDKIT.TELL_MESSAGE then PlaySound(SOUNDKIT.TELL_MESSAGE) end
end

GW:On("LOGIN", "polls", function()
    C_Timer.After(math.random(20, 32), function()
        if not IsInGuild() then return end
        prune()
        heard = {}
        GW.Comm:Send("V^ask")
        C_Timer.After(18, function() Polls:ShareMissed() end)
        C_Timer.After(20, function()
            local n = Polls:Waiting()
            if n > 0 then GW.Print(n == 1 and "a guild poll is waiting for your answer (Guild > News)."
                or (n .. " guild polls are waiting for your answer (Guild > News).")) end
        end)
    end)
end)
