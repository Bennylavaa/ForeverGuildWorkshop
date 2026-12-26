local _, ns = ...
local GW = ns.GW

local Comm = {}
GW.Comm = Comm

local PREFIX = "GWorkshop"
local PROTO = "1"
local MAX_PAYLOAD = 200
local SUMMARY_EVERY = 900
local REASK_AFTER = 120
local AGGREGATE = 3

Comm.peers = {}
Comm.lastSync = 0

local queue, ticker = {}, nil
local gone, whispered = {}, {}

local function personOf(name) return GW.Norm(GW.Roster:Resolve(name) or name) end

local function reachable(target)
    if gone[personOf(target)] then return false end
    local key = GW.Roster:Resolve(target)
    local m = key and GW.Roster:Get(key)
    if m and not m.online and GW.Now() - (Comm.peers[key] or 0) > 60 then return false end
    return true
end

local function rawSend(msg, channel, target)
    if channel == "WHISPER" then
        if not target or not reachable(target) then return end
        whispered[personOf(target)] = GetTime()
    end
    if ChatThrottleLib and ChatThrottleLib.SendAddonMessage then
        ChatThrottleLib:SendAddonMessage("NORMAL", PREFIX, msg, channel, target)
    elseif C_ChatInfo and C_ChatInfo.SendAddonMessage then
        C_ChatInfo.SendAddonMessage(PREFIX, msg, channel, target)
    elseif SendAddonMessage then
        SendAddonMessage(PREFIX, msg, channel, target)
    end
end

local function send(msg, channel, target)
    if not IsInGuild() then return end
    if ChatThrottleLib and channel ~= "WHISPER" then return rawSend(msg, channel, target) end
    queue[#queue + 1] = { msg, channel, target }
    if not ticker then
        ticker = C_Timer.NewTicker(0.2, function()
            local item = table.remove(queue, 1)
            if item then rawSend(item[1], item[2], item[3]) end
            if #queue == 0 then ticker:Cancel(); ticker = nil end
        end)
    end
end

function Comm:Send(msg, channel, target)
    if type(msg) == "string" and #msg <= 255 then send(msg, channel or "GUILD", target) end
end

local DIGITS = "0123456789abcdefghijklmnopqrstuvwxyz"
local function b36(n)
    if n == 0 then return "0" end
    local s = ""
    while n > 0 do
        local d = n % 36
        s = DIGITS:sub(d + 1, d + 1) .. s
        n = (n - d) / 36
    end
    return s
end

local function encodeIds(ids)
    local out, prev = {}, 0
    for i = 1, #ids do
        out[i] = b36(ids[i] - prev)
        prev = ids[i]
    end
    return out
end

local function decodeIds(text)
    local ids, prev = {}, 0
    for tok in text:gmatch("[^,]+") do
        local d = tonumber(tok, 36)
        if not d then return nil end
        prev = prev + d
        ids[#ids + 1] = prev
    end
    return ids
end

Comm.HASH_MOD = 4294967291
function Comm.Hash(s)
    local h = 5381
    for i = 1, #s do h = (h * 33 + s:byte(i)) % Comm.HASH_MOD end
    return h
end

local function num(s)
    local n = tonumber(s)
    if n and n == n and n >= 0 and n < 4294967296 and n % 1 == 0 then return n end
end

local function ownRecord()
    local key = GW.Roster:OwnKey()
    return key and GW.Data:Get(key)
end

function Comm:PublishSummary()
    local rec = ownRecord()
    if not rec then return end
    local parts = {}
    for line, e in pairs(rec.profs) do
        parts[#parts + 1] = table.concat({ line, e.rank or 0, e.max or 0, e.spec or 0,
            e.recipes and e.h or 0, e.recipes and #e.recipes or 0 }, ":")
    end
    table.sort(parts)
    send("S^" .. PROTO .. "^" .. table.concat(parts, ";"), "GUILD")
    self:PublishCooldowns()
end

function Comm:PublishCooldowns()
    local rec = ownRecord()
    if not (rec and rec.cd) then return end
    local parts = {}
    for id, ready in pairs(rec.cd) do parts[#parts + 1] = id .. ":" .. math.floor(ready) end
    if #parts == 0 then return end
    table.sort(parts)
    while #parts > 12 do table.remove(parts) end
    send("C^" .. table.concat(parts, ","), "GUILD")
end

Comm.ScheduleCooldowns = GW.Debounce(5, function() Comm:PublishCooldowns() end)

function Comm:OnCooldowns(key, body)
    local map, n = {}, 0
    for id, ready in body:gmatch("(%d+):(%d+)") do
        n = n + 1
        if n > 30 then return end
        id, ready = num(id), num(ready)
        if id and ready then map[id] = ready end
    end
    GW.Data:SetCooldowns(key, map)
end

Comm.ScheduleSummary = GW.Debounce(10, function() Comm:PublishSummary() end)

function Comm:Refresh(manual)
    if manual and GW.Now() - (self.lastManual or 0) < 60 then return false end
    if manual then self.lastManual = GW.Now() end
    self:PublishSummary()
    send("A", "GUILD")
    self.lastSync = GW.Now()
    if manual then
        local asks = { "O^ask", "W^ask", "N^ask", "V^ask", "P^ask", "K^ask" }
        for i, a in ipairs(asks) do
            C_Timer.After(i * 2, function() send(a, "GUILD") end)
        end
        C_Timer.After(#asks * 2 + 2, function() if GW.Bank then GW.SafeCall(GW.Bank.Ask, GW.Bank) end end)
    end
    return true
end

local asked = {}

function Comm:OnSummary(key, sender, body)
    local version, list = body:match("^([^%^]*)%^(.*)$")
    if version ~= PROTO then return end
    local profs, count = {}, 0
    for chunk in list:gmatch("[^;]+") do
        local line, rank, max, spec, h, n = chunk:match("^(%d+):(%d+):(%d+):(%d+):(%d+):(%d+)$")
        line, rank, max, spec, h, n = num(line), num(rank), num(max), num(spec), num(h), num(n)
        if not (line and rank and max and spec and h and n) or line == 0 then return end
        count = count + 1
        if count > 8 then return end
        profs[line] = { rank = rank, max = max, spec = spec > 0 and spec or nil,
                        h = h > 0 and h or nil, n = n }
    end
    local need = GW.Data:Submit("sync", key, profs, { full = true })
    if #need == 0 then return end
    local now, ask = GW.Now(), {}
    for _, line in ipairs(need) do
        local tag = sender .. ":" .. line
        local a = asked[tag]
        local h = profs[line] and profs[line].h
        if h and (not a or a.h ~= h or now - a.at > REASK_AFTER) then
            asked[tag] = { h = h, at = now }
            ask[#ask + 1] = line
        end
    end
    if #ask == 0 then return end
    C_Timer.After(math.random(1, 4), function()
        local still, rec = {}, GW.Data:Get(key)
        for _, line in ipairs(ask) do
            local e = rec and rec.profs[line]
            if e and e.pending then still[#still + 1] = line end
        end
        if #still > 0 then send("R^" .. table.concat(still, ","), "WHISPER", sender) end
    end)
end

local outgoing = {}

function Comm:SendList(line, target)
    local rec = ownRecord()
    local e = rec and rec.profs[line]
    if not (e and e.recipes) then return end
    local toks = encodeIds(e.recipes)
    local chunks, cur, len = {}, {}, 0
    for _, t in ipairs(toks) do
        if len + #t + 1 > MAX_PAYLOAD and #cur > 0 then
            chunks[#chunks + 1] = table.concat(cur, ",")
            cur, len = {}, 0
        end
        cur[#cur + 1] = t
        len = len + #t + 1
    end
    chunks[#chunks + 1] = table.concat(cur, ",")
    local channel = target and "WHISPER" or "GUILD"
    for i, payload in ipairs(chunks) do
        send(table.concat({ "L", line, e.h, i, #chunks, payload }, "^"), channel, target)
    end
end

function Comm:OnRequest(sender, body)
    local rec = ownRecord()
    if not rec then return end
    local n = 0
    for tok in body:gmatch("[^,]+") do
        n = n + 1
        if n > 8 then return end
        local line = num(tok)
        if line and rec.profs[line] and rec.profs[line].recipes then
            local waiting = outgoing[line]
            if not waiting then
                waiting = {}
                outgoing[line] = waiting
                C_Timer.After(AGGREGATE, function()
                    local who = outgoing[line]
                    outgoing[line] = nil
                    local only, count = nil, 0
                    for name in pairs(who or {}) do only, count = name, count + 1 end
                    if count > 0 then Comm:SendList(line, count == 1 and only or nil) end
                end)
            end
            waiting[sender] = true
        end
    end
end

local partial = {}

function Comm:OnList(key, body)
    local line, h, part, total, payload = body:match("^(%d+)%^(%d+)%^(%d+)%^(%d+)%^(.*)$")
    line, h, part, total = num(line), num(h), num(part), num(total)
    if not (line and h and part and total) or total < 1 or total > 60 or part < 1 or part > total then return end
    local tag = key .. ":" .. line .. ":" .. h
    local p = partial[tag]
    if not p or GW.Now() - p.at > 60 then
        p = { parts = {}, got = 0, total = total, at = GW.Now() }
        partial[tag] = p
    end
    if p.total ~= total then return end
    if not p.parts[part] then
        p.parts[part] = payload
        p.got = p.got + 1
    end
    if p.got < p.total then return end
    partial[tag] = nil
    local ids = decodeIds(table.concat(p.parts, ","))
    if ids then GW.Data:SetRecipes(key, line, ids, h, "sync") end
end

local lastSeen
local function markOnline()
    local s = GW:Store()
    if s then s.lastOnline = GW.Now() end
end
local function capture()
    if lastSeen ~= nil then return true end
    local s = GW:Store()
    if not s then return false end
    lastSeen = tonumber(s.lastOnline) or false
    markOnline()
    C_Timer.NewTicker(60, markOnline)
    return true
end
function Comm:LastOnline() capture(); return lastSeen or nil end

function Comm:Since()
    capture()
    return lastSeen and math.max(0, math.floor(lastSeen) - 3600) or 0
end

function Comm:OnlineWithWorkshop(key)
    local m = GW.Roster:Get(key)
    local at = self.peers[key]
    return (m and m.online and at and GW.Now() - at < 3 * SUMMARY_EVERY) and true or false
end

local RELAY_PAYLOAD = 170
local relayAsk

local function parseProfs(list)
    local profs, count = {}, 0
    for chunk in list:gmatch("[^;]+") do
        local line, rank, max, spec, h, n = chunk:match("^(%d+):(%d+):(%d+):(%d+):(%d+):(%d+)$")
        line, rank, max, spec, h, n = num(line), num(rank), num(max), num(spec), num(h), num(n)
        if not (line and rank and max and spec and h and n) or line == 0 then return nil end
        count = count + 1
        if count > 8 then return nil end
        profs[line] = { rank = rank, max = max, spec = spec > 0 and spec or nil, h = h > 0 and h or nil, n = n }
    end
    return count > 0 and profs or nil
end

function Comm:RelayAll(from)
    local all, own = GW.Data.Members(), GW.Roster:OwnKey()
    if not all then return end
    for key, rec in pairs(all) do
        if key ~= own and GW.Roster:Get(key) and not self:OnlineWithWorkshop(key) then
            local parts, ts = {}, 0
            for line, e in pairs(rec.profs or {}) do
                if e.src == "sync" and (e.ts or 0) > from then
                    parts[#parts + 1] = table.concat({ line, e.rank or 0, e.max or 0, e.spec or 0,
                        e.recipes and e.h or 0, e.recipes and #e.recipes or (e.n or 0) }, ":")
                    ts = math.max(ts, math.floor(e.ts or 0))
                end
            end
            if #parts > 0 then
                local head = "Y^s^" .. key .. "^" .. b36(ts) .. "^"
                local cur, len = {}, #head
                for _, p in ipairs(parts) do
                    if len + #p + 1 > 250 and #cur > 0 then
                        send(head .. table.concat(cur, ";"), "GUILD")
                        cur, len = {}, #head
                    end
                    cur[#cur + 1] = p
                    len = len + #p + 1
                end
                if #cur > 0 then send(head .. table.concat(cur, ";"), "GUILD") end
            end
        end
    end
end

function Comm:OnRelaySummary(sender, body)
    local key, ts, list = body:match("^([^%^]+)%^(%w+)%^(.*)$")
    key, ts = key and GW.Roster:Resolve(key), ts and tonumber(ts, 36)
    if not (key and ts and ts > 0) or key == GW.Roster:OwnKey() or self:OnlineWithWorkshop(key) then return end
    local profs = parseProfs(list)
    if not profs then return end
    local need = GW.Data:Submit("sync", key, profs, { ts = math.min(ts, GW.Now() + 300) })
    if #need == 0 then return end
    local t, ask = GW.Now(), {}
    for _, line in ipairs(need) do
        local tag = key .. ":" .. line
        local h = profs[line] and profs[line].h
        local a = asked[tag]
        if h and (not a or a.h ~= h or t - a.at > REASK_AFTER) then
            asked[tag] = { h = h, at = t }
            ask[#ask + 1] = line
        end
    end
    if #ask > 0 then send("Y^r^" .. key .. "^" .. table.concat(ask, ","), "WHISPER", sender) end
end

function Comm:OnRelayRequest(sender, body)
    local key, lines = body:match("^([^%^]+)%^(.*)$")
    key = key and GW.Roster:Resolve(key)
    local rec = key and GW.Data:Get(key)
    if not rec then return end
    local n = 0
    for tok in lines:gmatch("[^,]+") do
        n = n + 1
        if n > 8 then return end
        local line = num(tok)
        local e = line and rec.profs[line]
        if e and e.recipes and e.h and e.src == "sync" then
            local chunks, cur, len = {}, {}, 0
            for _, t in ipairs(encodeIds(e.recipes)) do
                if len + #t + 1 > RELAY_PAYLOAD and #cur > 0 then
                    chunks[#chunks + 1] = table.concat(cur, ",")
                    cur, len = {}, 0
                end
                cur[#cur + 1] = t
                len = len + #t + 1
            end
            chunks[#chunks + 1] = table.concat(cur, ",")
            for i, payload in ipairs(chunks) do
                send(table.concat({ "Y", "l", key, line, e.h, i, #chunks, payload }, "^"), "WHISPER", sender)
            end
        end
    end
end

function Comm:OnRelay(sender, channel, body)
    local sub, rest = body:match("^(%a+)%^?(.*)$")
    if sub == "ask" then
        local from = tonumber(rest, 36) or 0
        if relayAsk then relayAsk.since = math.min(relayAsk.since, from); return end
        local token = { since = from }
        relayAsk = token
        C_Timer.After(math.random(40, 140) / 10, function()
            if relayAsk ~= token then return end
            relayAsk = nil
            Comm:RelayAll(token.since)
        end)
    elseif sub == "s" then
        relayAsk = nil
        self:OnRelaySummary(sender, rest)
    elseif sub == "r" and channel == "WHISPER" then
        self:OnRelayRequest(sender, rest)
    elseif sub == "l" then
        local key, more = rest:match("^([^%^]+)%^(.*)$")
        key = key and GW.Roster:Resolve(key)
        if key and key ~= GW.Roster:OwnKey() then self:OnList(key, more) end
    end
end

local function isMe(sender)
    local key = GW.Roster:Resolve(sender)
    return key ~= nil and key == GW.Roster:OwnKey()
end

local askPending = false
function Comm:OnMessage(msg, channel, sender)
    if type(msg) ~= "string" or isMe(sender) then return end
    local key = GW.Roster:Resolve(sender)
    if not key then return end
    self.peers[key] = GW.Now()
    gone[personOf(key)] = nil
    local kind, body = msg:match("^(%u)%^?(.*)$")
    if kind == "S" then
        self:OnSummary(key, sender, body)
    elseif kind == "A" then
        if not askPending then
            askPending = true
            C_Timer.After(math.random(1, 8), function()
                askPending = false
                Comm:PublishSummary()
            end)
        end
    elseif kind == "R" and channel == "WHISPER" then
        self:OnRequest(sender, body)
    elseif kind == "L" then
        self:OnList(key, body)
    elseif kind == "C" then
        self:OnCooldowns(key, body)
    elseif kind == "O" and GW.Orders then
        GW.Orders:OnMessage(key, body)
    elseif kind == "B" and GW.Bank then
        GW.Bank:OnMessage(key, body)
    elseif kind == "W" and GW.Wanted then
        GW.Wanted:OnMessage(key, body)

    elseif kind == "P" and GW.Profiles then
        GW.Profiles:OnMessage(key, body)
    elseif kind == "N" and GW.Notices then
        GW.Notices:OnMessage(key, body)
    elseif kind == "E" and GW.Gear then
        GW.Gear:OnMessage(key, body)
    elseif kind == "X" and GW.Reagents then
        GW.Reagents:OnMessage(key, body)
    elseif kind == "K" and GW.Alts then
        GW.Alts:OnMessage(key, body)
    elseif kind == "T" and GW.Character then
        GW.Character:OnMessage(key, body)
    elseif kind == "V" and GW.Polls then
        GW.Polls:OnMessage(key, body)
    elseif kind == "H" and GW.Newsletter then
        GW.Newsletter:OnMessage(key, body)
    elseif kind == "Y" then
        self:OnRelay(sender, channel, body)
    end
end

function Comm:Peers()
    local out, now = {}, GW.Now()
    for key, at in pairs(self.peers) do
        if now - at < 3 * SUMMARY_EVERY then
            local m = GW.Roster:Get(key)
            out[#out + 1] = { key = key, name = m and m.name or key, at = at, online = m and m.online or false }
        end
    end
    table.sort(out, function(a, b) return a.at > b.at end)
    return out
end

function Comm:PeerCount()
    local n, now = 0, GW.Now()
    for _, at in pairs(self.peers) do
        if now - at < 3 * SUMMARY_EVERY then n = n + 1 end
    end
    return n
end

if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
    C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
elseif RegisterAddonMessagePrefix then
    RegisterAddonMessagePrefix(PREFIX)
end

GW:RegisterEvent("CHAT_MSG_SYSTEM", function(_, msg)
    if GW.IsSecret(msg) or not ERR_FRIEND_OFFLINE_S then return end
    local a = GW.MatchFormat(msg, ERR_FRIEND_OFFLINE_S)
    if a and a[1] then gone[personOf(a[1])] = true end
end)

local function hideOwnMiss(_, _, msg)
    if GW.IsSecret(msg) or type(msg) ~= "string" or not ERR_CHAT_PLAYER_NOT_FOUND_S then return false end
    local a = GW.MatchFormat(msg, ERR_CHAT_PLAYER_NOT_FOUND_S)
    local at = a and a[1] and whispered[personOf(a[1])]
    return (at and GetTime() - at < 10) and true or false
end
local addFilter = (ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter) or ChatFrame_AddMessageEventFilter
if addFilter then addFilter("CHAT_MSG_SYSTEM", hideOwnMiss) end

GW:RegisterEvent("CHAT_MSG_ADDON", function(_, prefix, msg, channel, sender)
    if prefix == PREFIX then Comm:OnMessage(msg, channel, sender) end
end)

GW:On("LOGIN", "comm", function()
    if not capture() then
        local tries = 0
        local t
        t = C_Timer.NewTicker(1, function()
            tries = tries + 1
            if capture() or tries > 60 then t:Cancel() end
        end)
    end
    C_Timer.After(math.random(8, 15), function()
        Comm:Refresh()
        send("Y^ask^" .. b36(Comm:Since()), "GUILD")
    end)
    C_Timer.NewTicker(SUMMARY_EVERY, function()
        Comm:PublishSummary()
        if IsInGuild() then send("P^v^" .. tostring(GW.version), "GUILD") end
    end)
end)
GW:RegisterEvent("PLAYER_LOGOUT", function() if lastSeen ~= nil then markOnline() end end)
