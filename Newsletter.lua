local _, ns = ...
local GW = ns.GW

local News = {}
GW.Newsletter = News

News.MAX_TITLE, News.MAX_BODY = 80, 2400
local KEEP = 180 * 86400
local MAX_ISSUES = 20
local FUTURE = 300
local PART = 140
local MAX_PARTS = 20
local RS, NL = "\030", "\031"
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
function News:AmOfficer() return (IsGuildLeader and IsGuildLeader()) or isOfficer(me()) end

local function store()
    local s = GW:Store()
    if not s then return nil end
    s.newsletters = s.newsletters or {}
    return s
end

local function changed() GW:Fire("NEWSLETTER_CHANGED") end

local function cleanTitle(t)
    t = tostring(t or ""):gsub("[%c]", " "):gsub("|", "/")
    t = strtrim(t)
    if #t > News.MAX_TITLE then t = t:sub(1, News.MAX_TITLE) end
    return t
end

local function cleanBody(t)
    t = tostring(t or ""):gsub("\r\n?", "\n"):gsub("|", "/"):gsub("[%z\001-\009\011-\031\127]", " ")
    t = t:gsub("[ \t]+\n", "\n"):gsub("\n\n\n+", "\n\n")
    t = strtrim(t)
    if #t > News.MAX_BODY then t = t:sub(1, News.MAX_BODY) end
    return t
end

local function validId(id) return type(id) == "string" and id:match("^[%w%.]+$") and #id <= 20 end

function News.Version(e) return e and math.max(e.del or 0, e.ed or 0, e.at or 0) or 0 end

function News:Get(id) local s = store(); return s and s.newsletters[id] end

function News:List()
    local s = store()
    local out = {}
    if not s then return out end
    for _, e in pairs(s.newsletters) do
        if not e.del and e.title then out[#out + 1] = e end
    end
    table.sort(out, function(a, b)
        if (a.at or 0) ~= (b.at or 0) then return (a.at or 0) > (b.at or 0) end
        return a.id > b.id
    end)
    return out
end

function News:Latest() return self:List()[1] end

local function newest()
    local s = store()
    local v = 0
    for _, e in pairs(s and s.newsletters or {}) do v = math.max(v, News.Version(e)) end
    return v
end

function News:Unread()
    local s = store()
    local e = self:Latest()
    if not (s and e) then return false end
    if (e.edBy or e.by) == me() then return false end
    return News.Version(e) > (tonumber(s.newsSeen) or 0)
end

function News:MarkSeen()
    local s = store()
    local e = self:Latest()
    if not (s and e) then return end
    local v = News.Version(e)
    if v > (tonumber(s.newsSeen) or 0) then s.newsSeen = v; changed() end
end

local function prune()
    local s = store()
    if not s then return end
    local list = {}
    for id, e in pairs(s.newsletters) do
        if e.del and now() - e.del > KEEP then
            s.newsletters[id] = nil
        else
            list[#list + 1] = e
        end
    end
    if #list > MAX_ISSUES then
        table.sort(list, function(a, b) return News.Version(a) > News.Version(b) end)
        for i = MAX_ISSUES + 1, #list do s.newsletters[list[i].id] = nil end
    end
end

local live = false
local popupDue

local function take(id, by, at, ed, edBy, text)
    local s = store()
    if not (s and validId(id) and by and at and at > 0) then return false end
    local author = (edBy and ed and ed > 0) and edBy or by
    if not isOfficer(author) then return false end
    at = math.min(at, now() + FUTURE)
    ed = (ed and ed > 0) and math.min(ed, now() + FUTURE) or nil
    local old = s.newsletters[id]
    local v = math.max(at, ed or 0)
    if old and News.Version(old) >= v then return false end
    local title, body = text:match("^(.-)" .. RS .. "(.*)$")
    title = cleanTitle(title or text)
    body = cleanBody((body or ""):gsub(NL, "\n"))
    if title == "" and body == "" then return false end
    s.newsletters[id] = { id = id, by = by, at = at, ed = ed, edBy = ed and edBy or nil, title = title, body = body }
    prune()
    changed()
    if live and author ~= me() then News.Announce(s.newsletters[id], old ~= nil) end
    return true
end

local function takeDelete(id, at, who)
    local s = store()
    if not (s and validId(id) and at and who and isOfficer(who)) then return false end
    at = math.min(at, now() + FUTURE)
    local old = s.newsletters[id]
    if old and News.Version(old) >= at then return false end
    s.newsletters[id] = { id = id, del = at, delBy = who }
    prune()
    changed()
    return true
end

local function encode(e) return e.title .. RS .. e.body:gsub("\n", NL) end

local function sendIssue(e)
    if e.del then
        GW.Comm:Send("H^d^" .. e.id .. "^" .. b36(e.del) .. "^" .. (e.delBy or ""))
        return
    end
    local text = encode(e)
    local parts = math.min(MAX_PARTS, math.max(1, math.ceil(#text / PART)))
    for i = 1, parts do
        GW.Comm:Send(table.concat({ "H", "i", e.id, e.by, b36(e.at), b36(e.ed or 0), e.edBy or "-",
            i, parts, text:sub((i - 1) * PART + 1, i * PART) }, "^"))
    end
end

function News:Publish(title, body, id)
    if not self:AmOfficer() then return false, "Only officers and the guild master write the newsletter." end
    local key = me()
    if not key then return false, "The roster has not loaded yet." end
    title, body = cleanTitle(title), cleanBody(body)
    if title == "" then return false, "Give it a title." end
    if body == "" then return false, "Write something in it." end
    local s = store()
    if not s then return false, "Not in a guild." end
    local t = now()
    local e
    if id and s.newsletters[id] and not s.newsletters[id].del then
        local old = s.newsletters[id]
        e = { id = id, by = old.by, at = old.at, ed = math.max(t, News.Version(old) + 1), edBy = key, title = title, body = body }
    else
        e = { id = b36(t) .. "." .. b36(math.random(36 * 36, 36 * 36 * 36 - 1)), by = key, at = t, title = title, body = body }
    end
    s.newsletters[e.id] = e
    s.newsSeen = math.max(tonumber(s.newsSeen) or 0, News.Version(e))
    prune()
    changed()
    sendIssue(e)
    return true, e.id
end

function News:Delete(id)
    local s = store()
    local e = s and s.newsletters[id]
    if not (e and not e.del and self:AmOfficer()) then return false end
    local at = math.max(now(), News.Version(e) + 1)
    s.newsletters[id] = { id = id, del = at, delBy = me() }
    changed()
    sendIssue(s.newsletters[id])
    return true
end

local parts = {}
local pending

function News:OnMessage(by, body)
    local sub, rest = body:match("^(%a+)%^?(.*)$")
    if sub == "i" then
        local id, creator, at, ed, edBy, i, total, text = rest:match("^([^%^]+)%^([^%^]+)%^(%w+)%^(%w+)%^([^%^]+)%^(%d+)%^(%d+)%^(.*)$")
        i, total = tonumber(i), tonumber(total)
        if not (id and i and total) or total < 1 or total > MAX_PARTS or i > total then return end
        pending = nil
        local key = id .. "@" .. ed
        local p = parts[key]
        if not p or p.total ~= total then p = { total = total, got = 0, parts = {}, t = now() }; parts[key] = p end
        if not p.parts[i] then p.parts[i] = text; p.got = p.got + 1 end
        if p.got < p.total then return end
        parts[key] = nil
        take(id, creator, tonumber(at, 36), tonumber(ed, 36), edBy ~= "-" and edBy or nil, table.concat(p.parts))
    elseif sub == "d" then
        local id, at, who = rest:match("^([^%^]+)%^(%w+)%^?([^%^]*)$")
        if who == "" then who = by end
        pending = nil
        if id then takeDelete(id, tonumber(at, 36), who) end
    elseif sub == "ask" then
        local since = tonumber(rest, 36) or 0
        if newest() <= since then return end
        local token = {}
        pending = token
        local wait = self:AmOfficer() and math.random(20, 80) or math.random(90, 160)
        C_Timer.After(wait / 10, function()
            if pending ~= token then return end
            pending = nil
            News:PassOn(since)
        end)
    end
end

function News:PassOn(since)
    local s = store()
    if not s then return end
    prune()
    for _, e in pairs(s.newsletters) do
        if News.Version(e) > (since or 0) then sendIssue(e) end
    end
end

local popup
local function showPopup(title, text)
    local Kit = GW.Kit
    local C = Kit.C
    if not popup then
        popup = Kit.Panel(UIParent, C.panel, C.accent)
        popup:SetSize(380, 150)
        popup:SetPoint("TOP", 0, -120)
        popup:SetFrameStrata("DIALOG")
        popup:EnableMouse(true)
        popup:SetMovable(true)
        popup:SetClampedToScreen(true)
        popup:RegisterForDrag("LeftButton")
        popup:SetScript("OnDragStart", popup.StartMoving)
        popup:SetScript("OnDragStop", popup.StopMovingOrSizing)
        Kit.Shadow(popup)
        popup.kicker = Kit.Text(popup, 10, C.faint)
        popup.kicker:SetPoint("TOPLEFT", 14, -12)
        popup.title = Kit.Text(popup, 14, C.accent, { wrap = true })
        popup.title:SetPoint("TOPLEFT", popup.kicker, "BOTTOMLEFT", 0, -4)
        popup.title:SetPoint("RIGHT", -14, 0)
        popup.text = Kit.Text(popup, 11, C.dim, { wrap = true })
        popup.text:SetPoint("TOPLEFT", popup.title, "BOTTOMLEFT", 0, -8)
        popup.text:SetPoint("RIGHT", -14, 0)
        popup.text:SetJustifyV("TOP")
        if popup.text.SetMaxLines then popup.text:SetMaxLines(4) end
        popup.go = Kit.Button(popup, "Read it", 100, 24, "primary")
        popup.go:SetPoint("BOTTOMRIGHT", -12, 12)
        popup.go:SetScript("OnClick", function()
            popup:Hide()
            if GW.UI and GW.UI.Open then GW.UI:Open("guild", { mode = "news" }) end
        end)
        popup.later = Kit.Button(popup, "Later", 70, 24, "ghost")
        popup.later:SetPoint("RIGHT", popup.go, "LEFT", -8, 0)
        popup.later:SetScript("OnClick", function() popup:Hide() end)
    end
    popup.kicker:SetText(title)
    local e = News:Latest()
    popup.title:SetText(e and e.title or "")
    popup.text:SetText(text)
    popup:SetHeight(math.max(130, 12 + 14 + 4 + (popup.title:GetStringHeight() or 16) + 8 + (popup.text:GetStringHeight() or 14) + 48))
    popup:Show()
    popup:Raise()
    if PlaySound and SOUNDKIT and SOUNDKIT.TELL_MESSAGE then PlaySound(SOUNDKIT.TELL_MESSAGE) end
end

local function preview(e)
    local b = (e.body or ""):gsub("\n+", "  ")
    if #b > 220 then b = b:sub(1, 217) .. "..." end
    local m = GW.Roster:Get(e.edBy or e.by)
    local who = m and m.name or ((e.edBy or e.by or ""):match("^([^%-]+)")) or "an officer"
    return b .. "\n\n|cff8a8f9a" .. (e.ed and "Updated by " or "From ") .. who .. "|r"
end

local function tryPopup()
    if not popupDue then return end
    if InCombatLockdown() then return end
    if (GW.Setup and GW.Setup:IsOpen()) or (GW.Tour and GW.Tour:IsRunning()) then
        C_Timer.After(5, tryPopup)
        return
    end
    local kind = popupDue
    popupDue = nil
    if not News:Unread() then return end
    local e = News:Latest()
    local head = kind == "login" and "THE GUILD NEWSLETTER WAS UPDATED SINCE YOU WERE LAST ON"
        or (kind == "edit" and "THE GUILD NEWSLETTER WAS UPDATED" or "NEW GUILD NEWSLETTER")
    showPopup(head, preview(e))
    GW.Print("guild newsletter: |cffffc24d" .. e.title .. "|r  (Guild > News)")
end

function News.Announce(e, edited)
    if e ~= News:Latest() then return end
    popupDue = edited and "edit" or "new"
    C_Timer.After(1, tryPopup)
end

GW:RegisterEvent("PLAYER_REGEN_ENABLED", function() if popupDue then C_Timer.After(2, tryPopup) end end)

GW:On("LOGIN", "newsletter", function()
    C_Timer.After(math.random(18, 28), function()
        if not IsInGuild() then return end
        prune()
        GW.Comm:Send("H^ask^" .. b36(newest()))
        C_Timer.After(30, function()
            live = true
            if News:Unread() then popupDue = "login"; tryPopup() end
        end)
    end)
end)
