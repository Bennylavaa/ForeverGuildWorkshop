local _, ns = ...
local GW = ns.GW

local N = {}
GW.Notices = N

N.MAX_AD = 255
N.MAX_WELCOMES = 15
N.MAX_MINE = 30
N.MAX_LINE = 200
N.MIN_EVERY, N.MAX_EVERY = 5, 180
N.MAX_ADS = 10
N.DEFAULTS = { ad = "", ads = {}, channels = {}, every = 30, wOn = false, welcomes = {}, leave = "officers" }
N.PRESETS = { "Trade", "LookingForGroup", "General" }
local LEAVE = { off = true, officers = true, all = true }
local FS, LS = "\031", "\030"
local FUTURE, PART, MAX_PARTS = 300, 200, 24
local now = GW.Now
local function me() return GW.Roster:OwnKey() end
local function isOfficer(key) return GW.GuildConfig:IsOfficer(key) end
function N:AmOfficer() return (IsGuildLeader and IsGuildLeader()) or isOfficer(me()) end

local function store()
    local s = GW:Store()
    if not s then return nil end
    s.notices = s.notices or {}
    s.comings = s.comings or {}
    return s
end

function N:Get(k)
    local s = store()
    local c = s and s.notices
    local v = c and c[k]
    if v == nil then v = self.DEFAULTS[k] end
    return v
end

function N:SetAt() local s = store(); return s and s.notices.at, s and s.notices.by end

local function clean(s, max) return (GW.CleanText(s, max):gsub("[%^\030\031]", "")) end

local function valid(v)
    if type(v) ~= "table" then return nil end
    local out = {
        ad = clean(v.ad, N.MAX_AD),
        every = math.floor(tonumber(v.every) or 0),
        wOn = v.wOn and true or false,
        leave = v.leave,
        channels = {}, welcomes = {}, ads = {},
    }
    for _, a in ipairs(type(v.ads) == "table" and v.ads or {}) do
        a = clean(a, N.MAX_AD)
        if a ~= "" and #out.ads < N.MAX_ADS then out.ads[#out.ads + 1] = a end
    end
    if #out.ads == 0 and out.ad ~= "" then out.ads[1] = out.ad end
    out.ad = out.ads[1] or ""
    if out.every < N.MIN_EVERY or out.every > N.MAX_EVERY or not LEAVE[out.leave] then return nil end
    local seen = {}
    for _, c in ipairs(type(v.channels) == "table" and v.channels or {}) do
        c = clean(c, 40)
        if c ~= "" and not seen[c:lower()] and #out.channels < 10 then
            seen[c:lower()] = true
            out.channels[#out.channels + 1] = c
        end
    end
    for _, w in ipairs(type(v.welcomes) == "table" and v.welcomes or {}) do
        w = clean(w, N.MAX_LINE)
        if w ~= "" and #out.welcomes < N.MAX_WELCOMES then out.welcomes[#out.welcomes + 1] = w end
    end
    return out
end

local function take(v, at, by)
    local s = store()
    v = valid(v)
    at = tonumber(at)
    if not (s and v and at and at > 0) then return false end
    at = math.min(at, now() + FUTURE)
    if (s.notices.at or 0) >= at then return false end
    v.at, v.by = at, by
    s.notices = v
    GW:Fire("NOTICES_CHANGED")
    N:Schedule()
    return true
end

local function encode(c)
    return table.concat({ c.ad, table.concat(c.channels, LS), c.every, c.wOn and "1" or "0",
        table.concat(c.welcomes, LS), c.leave, table.concat(c.ads or {}, LS) }, FS)
end

local function split(s, sep)
    local out = {}
    for part in (s .. sep):gmatch("(.-)" .. sep) do out[#out + 1] = part end
    return out
end

local function decode(text)
    local f = split(text, FS)
    if #f ~= 6 and #f ~= 7 then return nil end
    local function list(s) local l = {}; for _, x in ipairs(split(s, LS)) do if x ~= "" then l[#l + 1] = x end end; return l end
    return { ad = f[1], channels = list(f[2]), every = tonumber(f[3]), wOn = f[4] == "1", welcomes = list(f[5]), leave = f[6],
        ads = f[7] and list(f[7]) or nil }
end

function N:Publish()
    local s = store()
    local c = s and s.notices
    if not (c and c.at) then return end
    local relay = not self:AmOfficer()
    if relay and not c.by then return end
    local text = encode(c)
    local parts = math.max(1, math.ceil(#text / PART))
    local at = string.format("%x", c.at)
    for i = 1, parts do
        local chunk = text:sub((i - 1) * PART + 1, i * PART)
        if relay then
            GW.Comm:Send(table.concat({ "N", "cb", at, c.by, i, parts, chunk }, "^"))
        else
            GW.Comm:Send(table.concat({ "N", "c", at, i, parts, chunk }, "^"))
        end
    end
end

function N:Set(changes)
    if not self:AmOfficer() then return false, "Only officers change the guild's recruitment and welcomes." end
    local v = {}
    for k, d in pairs(self.DEFAULTS) do
        if changes[k] ~= nil then v[k] = changes[k] else v[k] = self:Get(k) end
        if v[k] == nil then v[k] = d end
    end
    local s = store()
    if not s then return false, "Not in a guild." end
    local at = math.max(now(), (s.notices.at or 0) + 1)
    if not take(v, at, me()) then return false, "Those settings are not valid." end
    self:Publish()
    return true
end

local parts = {}
local pending

function N:OnMessage(by, body)
    local sub, rest = body:match("^(%a+)%^?(.*)$")
    if sub == "c" or sub == "cb" then
        local at, who, i, total, text
        if sub == "c" then
            at, i, total, text = rest:match("^(%x+)%^(%d+)%^(%d+)%^(.*)$")
            who = by
        else
            at, who, i, total, text = rest:match("^(%x+)%^([^%^]+)%^(%d+)%^(%d+)%^(.*)$")
            who = who and GW.Roster:Resolve(who)
        end
        at, i, total = tonumber(at or "", 16), tonumber(i), tonumber(total)
        if not (at and i and total) or total < 1 or total > MAX_PARTS or i > total then return end
        local s = store()
        if pending and s and at >= (s.notices.at or 0) then pending = nil end
        if not (who and isOfficer(who)) then return end
        local p = parts[by]
        if not p or p.at ~= at then p = { at = at, total = total, got = 0, parts = {} }; parts[by] = p end
        if not p.parts[i] then p.parts[i] = text; p.got = p.got + 1 end
        if p.got < p.total then return end
        parts[by] = nil
        local v = decode(table.concat(p.parts))
        if v then take(v, at, who) end
    elseif sub == "ask" then
        local s = store()
        if not (s and s.notices.at and (self:AmOfficer() or s.notices.by)) then return end
        local token = {}
        pending = token
        local wait = self:AmOfficer() and math.random(30, 100) or math.random(110, 180)
        C_Timer.After(wait / 10, function()
            if pending == token then pending = nil; N:Publish() end
        end)
    elseif sub == "wc" then
        N.claimed[GW.Norm(rest)] = now()
    end
end

function N.Joined()
    local out = {}
    if not GetChannelList then return out end
    local list = { GetChannelList() }
    local step = (type(list[3]) == "boolean") and 3 or 2
    for i = 1, #list, step do
        if type(list[i]) == "number" and type(list[i + 1]) == "string" then
            out[#out + 1] = { id = list[i], name = list[i + 1], off = (step == 3 and list[i + 2] == true) or nil }
        end
    end
    return out
end

function N.ChannelId(name)
    local want = tostring(name or ""):lower()
    if want == "" then return 0 end
    for _, ch in ipairs(N.Joined()) do
        local n = ch.name:lower()
        local base = n:match("^(.-)%s+%-%s+") or n
        if n == want or base == want then
            if ch.off then return 0 end
            return ch.id, ch.name
        end
    end
    local id = GetChannelName and GetChannelName(name)
    return tonumber(id) or 0
end

function N:GuildAds()
    local a = self:Get("ads")
    if type(a) == "table" and #a > 0 then return a end
    local one = self:Get("ad")
    return one ~= "" and { one } or {}
end

function N:MyAds()
    local out = {}
    for _, a in ipairs(type(GW.settings.myAds) == "table" and GW.settings.myAds or {}) do
        a = clean(a, N.MAX_AD)
        if a ~= "" and #out < N.MAX_MINE then out[#out + 1] = a end
    end
    return out
end

function N:SetMyAds(list)
    local out = {}
    for _, a in ipairs(list or {}) do
        a = clean(a, N.MAX_AD)
        if a ~= "" and #out < N.MAX_MINE then out[#out + 1] = a end
    end
    GW.settings.myAds = out
    GW:Fire("NOTICES_CHANGED")
end

function N:AdMode()
    local m = GW.settings.adMode
    return (m == "mine" or m == "both") and m or "guild"
end

function N:AdPool()
    local mode, pool = self:AdMode(), {}
    local mine = self:MyAds()
    if mode ~= "mine" or #mine == 0 then for _, a in ipairs(self:GuildAds()) do pool[#pool + 1] = a end end
    if mode ~= "guild" then for _, a in ipairs(mine) do pool[#pool + 1] = a end end
    return pool
end

function N:NextAd()
    local pool = self:AdPool()
    if #pool == 0 then return "" end
    local i = ((tonumber(GW.settings.adNext) or 1) - 1) % #pool + 1
    return pool[i], i
end

local lastPost = 0
local due = false

function N:AdLines()
    local ad = GW.CleanText(self:NextAd(), 240):gsub("|", "/")
    if ad == "" then return nil, {}, {} end
    local lines, posted, missing, seen = {}, {}, {}, {}
    for _, name in ipairs(self:Get("channels")) do
        local id, real = N.ChannelId(name)
        if id > 0 and not seen[id] and #lines < 4 then
            seen[id] = true
            lines[#lines + 1] = "/" .. id .. " " .. ad
            posted[#posted + 1] = real or name
        elseif id == 0 then
            missing[#missing + 1] = name
        end
    end
    return #lines > 0 and table.concat(lines, "\n") or nil, posted, missing
end

function N:AdPosted()
    local _, posted, missing = self:AdLines()
    GW.settings.lastAdAt = now()
    due = false
    local _, i = self:NextAd()
    GW.settings.adNext = (i or 0) + 1
    if #posted > 0 then GW.Print("recruitment ad posted in " .. table.concat(posted, ", ") .. ".") end
    if #missing > 0 then GW.Print("not in: " .. table.concat(missing, ", ") .. " (join those channels to post there).") end
    GW:Fire("NOTICES_CHANGED")
end

function N:PostAd()
    local ad, i = self:NextAd()
    if ad == "" then GW.Print("there is no recruitment ad to post yet."); return {}, {} end
    GW.settings.adNext = (i or 0) + 1
    if GW.ChatLocked() then GW.Print("chat is locked right now. Try again after the fight."); return {}, {} end
    if GetTime() - lastPost < 20 then GW.Print("you just posted the ad. Wait a few seconds."); return {}, {} end
    lastPost = GetTime()
    local posted, missing, seen = {}, {}, {}
    for _, name in ipairs(self:Get("channels")) do
        local id, real = N.ChannelId(name)
        if id > 0 and not seen[id] then
            seen[id] = true
            GW.SendChat(ad, "CHANNEL", id)
            posted[#posted + 1] = real or name
        elseif id == 0 then
            missing[#missing + 1] = name
        end
    end
    GW.settings.lastAdAt = now()
    due = false
    if #posted > 0 then GW.Print("recruitment ad posted in " .. table.concat(posted, ", ") .. ".") end
    if #missing > 0 then GW.Print("not in: " .. table.concat(missing, ", ") .. " (join those channels to post there).") end
    GW:Fire("NOTICES_CHANGED")
    return posted, missing
end

local popup
local function showPopup(title, text, button, onClick, sayLine)
    local Kit = GW.Kit
    local C = Kit.C
    if not popup then
        popup = Kit.Panel(UIParent, C.panel, C.accent)
        popup:SetSize(360, 128)
        popup:SetPoint("TOP", 0, -160)
        popup:SetFrameStrata("DIALOG")
        popup:EnableMouse(true)
        popup:SetMovable(true)
        popup:RegisterForDrag("LeftButton")
        popup:SetScript("OnDragStart", popup.StartMoving)
        popup:SetScript("OnDragStop", popup.StopMovingOrSizing)
        Kit.Shadow(popup)
        popup.title = Kit.Text(popup, 13, C.accent)
        popup.title:SetPoint("TOPLEFT", 14, -12)
        popup.text = Kit.Text(popup, 11, C.text, { wrap = true })
        popup.text:SetPoint("TOPLEFT", popup.title, "BOTTOMLEFT", 0, -8)
        popup.text:SetPoint("RIGHT", -14, 0)
        popup.text:SetJustifyV("TOP")
        popup.go = Kit.Button(popup, "Post", 110, 24, "primary")
        popup.go:SetPoint("BOTTOMRIGHT", -12, 12)
        popup.later = Kit.Button(popup, "Not now", 80, 24, "ghost")
        popup.later:SetPoint("RIGHT", popup.go, "LEFT", -8, 0)
        popup.later:SetScript("OnClick", function() popup:Hide() end)
        popup.say = Kit.Button(popup, "Post", 110, 24, "primary")
        popup.say:SetPoint("BOTTOMRIGHT", -12, 12)
        popup.say:Hide()
    end
    popup.title:SetText(title)
    popup.text:SetText(text)
    popup.go:SetLabel(button)
    popup.go:SetScript("OnClick", function() popup:Hide(); onClick() end)
    popup.sayLine = sayLine
    if sayLine and GW.GuildActions and not popup.sayAttached then
        popup.sayAttached = true
        GW.GuildActions:AttachSecure(popup.say, "say", function() return popup.sayLine end, function()
            popup:Hide()
            if popup.afterSay then GW.SafeCall(popup.afterSay) end
        end)
    end
    popup.afterSay = sayLine and onClick or nil
    popup.say:SetLabel(button)
    popup.say:SetShown(sayLine ~= nil and popup.sayAttached or false)
    popup.go:SetShown(not popup.say:IsShown())
    popup:SetHeight(math.max(110, 70 + (popup.text:GetStringHeight() or 20)))
    popup:Show()
    if PlaySound and SOUNDKIT and SOUNDKIT.TELL_MESSAGE then PlaySound(SOUNDKIT.TELL_MESSAGE) end
end
N.ShowPopup = showPopup

local ticker
function N:Schedule()
    if ticker then ticker:Cancel(); ticker = nil end
    if not GW.settings.recruitRemind then return end
    ticker = C_Timer.NewTicker(self:Get("every") * 60, function() N:Remind() end)
end

function N:Remind()
    due = false
    if not (GW.settings.recruitRemind and self:AmOfficer()) then return end
    if #self:AdPool() == 0 or #self:Get("channels") == 0 then return end
    local fight = InCombatLockdown()
    local afk = UnitIsAFK and UnitIsAFK("player")
    if GW.IsSecret(fight, afk) or fight or afk then due = true; return end
    local lines, posted = self:AdLines()
    if not lines then due = true; return end
    local names = table.concat(posted, ", ")
    showPopup("Recruitment", "Time to post the guild's ad in " .. names .. ".", "Post the ad", function() N:AdPosted() end, lines)
end

local recheck = GW.Debounce(4, function() if due then N:Remind() end end)
for _, ev in ipairs({ "CHANNEL_UI_UPDATE", "CHAT_MSG_CHANNEL_NOTICE", "ZONE_CHANGED_NEW_AREA", "PLAYER_REGEN_ENABLED", "PLAYER_FLAGS_CHANGED" }) do
    GW:RegisterEvent(ev, function() if due then recheck() end end)
end

N.claimed = {}

local function bare(name) return GW.Norm(tostring(name):match("^([^%-]+)") or name) end
local function isLeave(k) return k == "leave" or k == "kick" end

local function place(list, e)
    local pos = 1
    while list[pos] and (list[pos].t or 0) > e.t do pos = pos + 1 end
    table.insert(list, pos, e)
end

local function log(kind, name, by, at, away, live, since)
    local s = store()
    if not s or not name then return false end
    at = at or now()
    local n = bare(name)
    for i, e in ipairs(s.comings) do
        if bare(e.n) == n then
            local t = e.t or 0
            local same = e.k == kind or (isLeave(e.k) and isLeave(kind))
            if same and (math.abs(t - at) < 86400
                or (away and since and t >= since)
                or (e.away and not away and e.since and at >= e.since and at <= t)) then
                if e.away and not away then
                    e.k, e.by, e.t, e.away, e.since = kind, by, at, nil, nil
                    table.remove(s.comings, i)
                    place(s.comings, e)
                    GW:Fire("NOTICES_CHANGED")
                end
                if live then e.live = true end
                return false
            end
            if away and e.k == "join" then break end
        end
    end
    place(s.comings, { t = at, k = kind, n = name, by = by, away = away or nil, live = live or nil, since = away and since or nil })
    while #s.comings > 100 do table.remove(s.comings) end
    GW:Fire("NOTICES_CHANGED")
    return true
end

local function dropDoubles(list)
    local last, dropped = {}, false
    for i = #list, 1, -1 do
        local e = list[i]
        local n = bare(e.n)
        if e.away and isLeave(e.k) and isLeave(last[n]) then
            table.remove(list, i)
            dropped = true
        else
            last[n] = e.k
        end
    end
    if dropped then GW:Fire("NOTICES_CHANGED") end
end
function N:Comings() local s = store(); return s and s.comings or {} end

local function shortName(full)
    local key = GW.Roster:Resolve(full)
    local m = key and GW.Roster:Get(key)
    return m and m.name or (tostring(full):match("^([^%-]+)") or full)
end

function N.Fill(text, name)
    local guild = GW.guildName or (GetGuildInfo and GetGuildInfo("player")) or ""
    return (text:gsub("{(%a+)}", function(k)
        k = k:lower()
        if k == "name" then return name end
        if k == "guild" then return guild end
    end))
end

function N:MyWelcomes()
    local out = {}
    for _, w in ipairs(type(GW.settings.myWelcomes) == "table" and GW.settings.myWelcomes or {}) do
        w = clean(w, N.MAX_LINE)
        if w ~= "" and #out < N.MAX_MINE then out[#out + 1] = w end
    end
    return out
end

function N:SetMyWelcomes(list)
    local out = {}
    for _, w in ipairs(list or {}) do
        w = clean(w, N.MAX_LINE)
        if w ~= "" and #out < N.MAX_MINE then out[#out + 1] = w end
    end
    GW.settings.myWelcomes = out
    GW:Fire("NOTICES_CHANGED")
end

function N:WelcomeMode()
    local m = GW.settings.welcomeMode
    return (m == "mine" or m == "both") and m or "guild"
end

function N:HelpsWelcome()
    return self:AmOfficer() and GW.settings.welcomeHelp ~= false
end

function N:WelcomePool()
    local mode, pool = self:WelcomeMode(), {}
    local mine = self:MyWelcomes()
    if mode ~= "mine" or #mine == 0 then for _, w in ipairs(self:Get("welcomes")) do pool[#pool + 1] = w end end
    if mode ~= "guild" then for _, w in ipairs(mine) do pool[#pool + 1] = w end end
    if #pool == 0 then pool = { "Welcome to {guild}, {name}!" } end
    return pool
end

local function welcome(name)
    local lines = N:WelcomePool()
    local text = N.Fill(lines[math.random(#lines)], shortName(name))
    showPopup("New member", shortName(name) .. " just joined. Send this in guild chat?\n\n|cffffffff" .. text .. "|r",
        "Welcome them", function() end, "/g " .. text)
end

local function alert(text)
    GW.Print(text)
    GW.Kit.Banner(text, GW.Kit.C.good)
    if PlaySound and SOUNDKIT and SOUNDKIT.RAID_WARNING then PlaySound(SOUNDKIT.RAID_WARNING) end
end

local function hearsLeaves()
    local who = N:Get("leave")
    return who == "all" or (who == "officers" and N:AmOfficer())
end

local function othersText(name)
    if not GW.Alts then return "" end
    local key = GW.Roster:Resolve(name) or name
    local main, others = GW.Alts:Group(key)
    local here = {}
    for _, k in ipairs(others) do
        if GW.Roster:Get(k) then
            here[#here + 1] = (k:match("^([^%-]+)") or k) .. (k == main and " (main)" or "")
        end
    end
    if #here == 0 then return "" end
    return " Their other characters still here: |cffffffff" .. table.concat(here, ", ") .. "|r."
end

GW:RegisterEvent("CHAT_MSG_SYSTEM", function(_, msg)
    if GW.IsSecret(msg) or not IsInGuild() then return end
    local a = ERR_GUILD_JOIN_S and GW.MatchFormat(msg, ERR_GUILD_JOIN_S)
    if a and a[1] then
        log("join", a[1], nil, nil, nil, true)
        if N:Get("wOn") and N:HelpsWelcome() and GW.Norm(a[1]) ~= GW.Norm(UnitName("player")) then
            C_Timer.After(3, function() welcome(a[1]) end)
        end
        return
    end
    a = ERR_GUILD_LEAVE_S and GW.MatchFormat(msg, ERR_GUILD_LEAVE_S)
    if a and a[1] then
        log("leave", a[1], nil, nil, nil, true)
        if hearsLeaves() then alert("|cffff8040" .. a[1] .. " left the guild.|r" .. othersText(a[1])) end
        return
    end
    a = ERR_GUILD_REMOVE_SS and GW.MatchFormat(msg, ERR_GUILD_REMOVE_SS)
    if a and a[1] then
        log("kick", a[1], a[2], nil, nil, true)
        if hearsLeaves() then alert("|cffff8040" .. a[1] .. " was removed from the guild by " .. tostring(a[2]) .. ".|r" .. othersText(a[1])) end
    end
end)

local awayNews = {}
local loginAt = 0
local lastOnline

local function whileAway(at)
    return lastOnline ~= nil and at >= lastOnline - 3600 and at <= loginAt + 3600
end

local function tellAway()
    if #awayNews == 0 then return end
    local list = awayNews
    awayNews = {}
    if not hearsLeaves() then return end
    for _, e in ipairs(list) do
        GW.Print("|cffff8040while you were away:|r " .. e.text .. othersText(e.name))
    end
    alert(string.format("|cffff8040%d member%s left the guild while you were away.|r", #list, #list == 1 and "" or "s"))
end
local tellAwaySoon = GW.Debounce(5, tellAway)

local function agoSeconds(y, mo, d, h)
    return ((((y or 0) * 12 + (mo or 0)) * 30 + (d or 0)) * 24 + (h or 0)) * 3600
end

GW:RegisterEvent("GUILD_EVENT_LOG_UPDATE", function()
    local list = GW.EventLog()
    if not (list and store()) then return end
    local t = now()
    for _, ev in ipairs(list) do
        local kind, p1, p2 = ev.kind, ev.p1, ev.p2
        local at = t - ev.ago
        if kind == "quit" and p1 then
            if log("leave", p1, nil, at) and whileAway(at) then
                awayNews[#awayNews + 1] = { name = p1, text = p1 .. " left the guild." }
            end
        elseif kind == "remove" and p2 then
            if log("kick", p2, p1, at) and whileAway(at) then
                awayNews[#awayNews + 1] = { name = p2, text = p2 .. " was removed by " .. tostring(p1) .. "." }
            end
        elseif kind == "join" and p1 then
            log("join", p1, nil, at)
        end
    end
    tellAwaySoon()
end)

local rosterChecked = false
GW:On("ROSTER_UPDATED", "notices-away", function()
    local s = store()
    if not s or #GW.Roster.keys == 0 then return end
    local here = {}
    for _, key in ipairs(GW.Roster.keys) do here[key] = true end
    if not rosterChecked then dropDoubles(s.comings) end
    if not rosterChecked and s.lastKeys then
        rosterChecked = true
        local since = math.max(0, (s.lastKeysAt or 0) - 7200)
        local gone = {}
        for key in pairs(s.lastKeys) do if not here[key] then gone[#gone + 1] = key end end
        if #gone > 0 and #gone <= 15 then
            C_Timer.After(45, function()
                for _, key in ipairs(gone) do
                    if not GW.Roster:Get(key) and log("leave", key, nil, loginAt - 60, true, nil, since) then
                        awayNews[#awayNews + 1] = { name = key, text = key .. " is no longer in the guild." }
                    end
                end
                tellAwaySoon()
            end)
        end
    end
    rosterChecked = true
    s.lastKeys, s.lastKeysAt = here, now()
end)

GW:On("LOGIN", "notices", function()
    loginAt = now()
    C_Timer.After(15, function() lastOnline = GW.Comm:LastOnline() end)
    C_Timer.After(math.random(30, 40), function()
        if IsInGuild() then GW.QueryEventLog() end
    end)
    C_Timer.After(math.random(22, 34), function()
        if IsInGuild() then GW.Comm:Send("N^ask") end
    end)
    N:Schedule()
end)
