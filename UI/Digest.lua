local _, ns = ...
local GW = ns.GW
local Kit = GW.Kit
local C = Kit.C
local UI = GW.UI

local Digest = {}
GW.Digest = Digest

local W, MAX_NAMES = 380, 8

local function nameOf(n) return (tostring(n or ""):match("^([^%-]+)")) or n end
local function hex(c) return "|cff" .. Kit.Hex(c) end

local function names(list)
    if #list <= MAX_NAMES then
        if #list == 1 then return list[1] end
        return table.concat(list, ", ", 1, #list - 1) .. " and " .. list[#list]
    end
    return table.concat(list, ", ", 1, MAX_NAMES) .. " and " .. (#list - MAX_NAMES) .. " more"
end

function Digest:Build(since)
    local out = {}
    local s = GW:Store()

    if since and since > 0 then
        local joined, left, seen = {}, {}, {}
        local told = s and (function() s.digestTold = s.digestTold or {}; return s.digestTold end)() or {}
        local tNow = GW.Now()
        for k, at in pairs(told) do if tNow - at > 7 * 86400 then told[k] = nil end end
        for _, e in ipairs(GW.Notices and GW.Notices:Comings() or {}) do
            if (e.t or 0) >= since - 3600 and e.n and not e.live then
                local n = nameOf(e.n)
                local id = e.k .. n
                local once = id .. "@" .. math.floor((e.t or 0) / 60)
                if not seen[id] and not told[once] then
                    seen[id] = true
                    told[once] = tNow
                    if e.k == "join" then joined[#joined + 1] = n
                    elseif e.k == "leave" or e.k == "kick" then left[#left + 1] = n end
                end
            end
        end
        local function news() UI:Open("guild", { mode = "news" }) end
        if #joined > 0 then out[#out + 1] = { title = "Joined the guild", text = hex(C.good) .. names(joined) .. "|r", open = news } end
        if #left > 0 then out[#out + 1] = { title = "Left the guild", text = hex(C.dim) .. names(left) .. "|r", open = news } end
    end

    local motd = GetGuildRosterMOTD and GetGuildRosterMOTD() or ""
    if s then
        if s.digestMotd ~= nil and motd ~= "" and motd ~= s.digestMotd then
            out[#out + 1] = { title = "New message of the day", text = motd, open = function() UI:Open("guild", { mode = "news" }) end }
        end
    end

    local P = GW.Profiles
    if P then
        local bdays, seen = {}, {}
        for _, key in ipairs(GW.Roster.keys or {}) do
            local bd = P:BirthdayOf(key)
            if bd and P.DaysUntil(bd) == 0 then
                local main = (GW.Alts and GW.Alts:MainOf(key)) or key
                if not seen[main] then seen[main] = true; bdays[#bdays + 1] = nameOf(main) end
            end
        end
        if #bdays > 0 then
            out[#out + 1] = { title = #bdays == 1 and "Birthday today" or "Birthdays today", text = hex(C.accent) .. names(bdays) .. "|r",
                open = function() UI:Open("guild", { mode = "news" }) end }
        end
    end

    local polls = GW.Polls and GW.Polls:Waiting() or 0
    if polls > 0 then
        out[#out + 1] = { title = "Polls", text = polls .. (polls == 1 and " poll is" or " polls are") .. " waiting for your vote",
            open = function() UI:Open("guild", { mode = "news" }) end }
    end
    local orders = GW.Orders and GW.Orders:InboxCount() or 0
    if orders > 0 then
        out[#out + 1] = { title = "Craft orders", text = orders .. (orders == 1 and " order needs" or " orders need") .. " your attention",
            open = function() UI:Open("orders", { filter = "forme" }) end }
    end
    if since and since > 0 and GW.Wanted then
        local posts = {}
        if s then s.digestToldWanted = s.digestToldWanted or {} end
        for _, p in ipairs(GW.Wanted:NewSince(since - 3600)) do
            if not (s and s.digestToldWanted[p.id]) then
                posts[#posts + 1] = p
                if s then s.digestToldWanted[p.id] = true end
            end
        end
        if s then
            for id in pairs(s.digestToldWanted) do if not GW.Wanted:Get(id) then s.digestToldWanted[id] = nil end end
        end
        if #posts > 0 then
            local whoList, seen = {}, {}
            for _, p in ipairs(posts) do
                local n = nameOf(GW.Orders.NameOf(p.who))
                if not seen[n] then seen[n] = true; whoList[#whoList + 1] = n end
            end
            out[#out + 1] = { title = "Materials wanted",
                text = (#posts == 1 and (whoList[1] .. " is looking for " .. GW.Wanted.ItemsText(posts[1])))
                    or (names(whoList) .. " are looking for materials you could send"),
                open = function() UI:Open("orders", { filter = "forme" }) end }
        end
    end
    local reqs = GW.BankRequests and GW.BankRequests:WaitingCount() or 0
    if reqs > 0 then
        out[#out + 1] = { title = "Bank requests", text = reqs .. (reqs == 1 and " bank request you can fill" or " bank requests you can fill"),
            open = function() UI:Open("bank", { mode = "requests" }) end }
    end
    return out, motd
end

local frame

local function build()
    local d = CreateFrame("Frame", "ForeverGuildWorkshopDigest", UIParent)
    Kit.Scaled(d)
    d:SetWidth(W)
    d:SetPoint("TOP", 0, -140)
    d:SetFrameStrata("DIALOG")
    d:SetToplevel(true)
    d:EnableMouse(true)
    d:SetMovable(true)
    d:SetClampedToScreen(true)
    d:RegisterForDrag("LeftButton")
    d:SetScript("OnDragStart", d.StartMoving)
    d:SetScript("OnDragStop", d.StopMovingOrSizing)
    d:Hide()
    tinsert(UISpecialFrames, "ForeverGuildWorkshopDigest")
    Kit.Shadow(d)
    d.bg = Kit.Tex(d, "BACKGROUND", C.panel)
    d.bg:SetAllPoints()
    Kit.Border(d, { 0, 0, 0, 1 })
    local top = d:CreateTexture(nil, "BACKGROUND", nil, 1)
    top:SetPoint("TOPLEFT")
    top:SetPoint("TOPRIGHT")
    top:SetHeight(80)
    Kit.Gradient(top, "VERTICAL", { C.panel[1], C.panel[2], C.panel[3], 0 }, { C.accent[1], C.accent[2], C.accent[3], 0.09 })
    local accent = Kit.Tex(d, "ARTWORK", C.accent, 0.8)
    accent:SetHeight(2)
    accent:SetPoint("TOPLEFT", 1, -1)
    accent:SetPoint("TOPRIGHT", -1, -1)

    d.title = Kit.Heading(d, "Since you were last on")
    d.title:SetPoint("TOPLEFT", 18, -16)
    d.sub = Kit.Text(d, 11, C.faint)
    d.sub:SetPoint("TOPLEFT", d.title, "BOTTOMLEFT", 0, -4)
    local close = CreateFrame("Button", nil, d)
    close:SetSize(24, 24)
    close:SetPoint("TOPRIGHT", -8, -8)
    close.x = Kit.Text(close, 16, C.dim, { justify = "CENTER" })
    close.x:SetPoint("CENTER", 0, 1)
    close.x:SetText("×")
    close:SetScript("OnEnter", function() Kit.Color(close.x, C.text) end)
    close:SetScript("OnLeave", function() Kit.Color(close.x, C.dim) end)
    close:SetScript("OnClick", function() d:Hide() end)

    d.rows = {}
    d.ok = Kit.Button(d, "Got it", 90, 24)
    d.ok:SetPoint("BOTTOMRIGHT", -16, 14)
    d.ok:SetScript("OnClick", function() d:Hide() end)
    d.off = Kit.Check(d, "Don't show at login", function(on)
        GW.settings.digestOff = on or nil
        GW:Fire("PROFILES_CHANGED")
    end)
    d.off:SetPoint("BOTTOMLEFT", 14, 16)
    return d
end

local function row(d, i)
    local r = d.rows[i]
    if r then return r end
    r = CreateFrame("Button", nil, d)
    r.bg = Kit.Tex(r, "BACKGROUND", C.bg, 0.6)
    r.bg:SetAllPoints()
    r.title = Kit.Text(r, 11, C.dim)
    r.title:SetPoint("TOPLEFT", 10, -7)
    r.go = Kit.Text(r, 11, C.accent)
    r.go:SetPoint("TOPRIGHT", -10, -7)
    r.go:SetText("Open")
    r.text = Kit.Text(r, 12, C.text, { wrap = true })
    r.text:SetPoint("TOPLEFT", r.title, "BOTTOMLEFT", 0, -3)
    r.text:SetWidth(W - 32 - 20)
    r.text:SetJustifyH("LEFT")
    r:SetScript("OnEnter", function() Kit.Color(r.bg, C.accent, 0.12) end)
    r:SetScript("OnLeave", function() Kit.Color(r.bg, C.bg, 0.6) end)
    d.rows[i] = r
    return r
end

function Digest:Show(force)
    local since = GW.Comm and GW.Comm:LastOnline() or nil
    local items, motd = self:Build(since or 0)
    local s = GW:Store()
    if s and motd ~= "" then s.digestMotd = motd end
    if #items == 0 and not force then return end
    frame = frame or build()
    local d = frame
    d.sub:SetText(since and ("Last online " .. GW.Ago(since)) or "Nothing to compare with yet")
    local y = -56
    for i, it in ipairs(items) do
        local r = row(d, i)
        r.title:SetText(it.title)
        r.text:SetText(it.text)
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", 16, y)
        r:SetPoint("TOPRIGHT", -16, y)
        local h = 7 + 14 + 3 + math.max(14, math.ceil(r.text:GetStringHeight())) + 8
        r:SetHeight(h)
        r:SetScript("OnClick", function() d:Hide(); it.open() end)
        r:Show()
        y = y - h - 6
    end
    for i = #items + 1, #d.rows do d.rows[i]:Hide() end
    if #items == 0 then
        d.empty = d.empty or Kit.Text(d, 12, C.faint)
        d.empty:SetPoint("TOPLEFT", 18, y - 4)
        d.empty:SetText("Nothing new since you were last on.")
        d.empty:Show()
        y = y - 26
    elseif d.empty then d.empty:Hide() end
    d.off:SetChecked(GW.settings.digestOff and true or false)
    d:SetHeight(-y + 50)
    d:Show()
    d:Raise()
end

GW:On("LOGIN", "digest", function()
    C_Timer.After(60, function()
        if GW.settings.digestOff or not IsInGuild() then return end
        if not (GW.Comm and GW.Comm:LastOnline()) then
            local s = GW:Store()
            local motd = GetGuildRosterMOTD and GetGuildRosterMOTD() or ""
            if s and motd ~= "" then s.digestMotd = motd end
            return
        end
        local function go()
            local busy = InCombatLockdown() or (GW.Setup and GW.Setup:IsOpen()) or (GW.Tour and GW.Tour:IsRunning())
            if busy then C_Timer.After(5, go) else Digest:Show() end
        end
        go()
    end)
end)
