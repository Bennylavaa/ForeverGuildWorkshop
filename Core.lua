local ADDON, ns = ...

local GW = {}
_G.ForeverGuildWorkshop = GW
ns.GW = GW

local function meta(field)
    if C_AddOns and C_AddOns.GetAddOnMetadata then return C_AddOns.GetAddOnMetadata(ADDON, field) end
    if GetAddOnMetadata then return GetAddOnMetadata(ADDON, field) end
end
GW.name = ADDON
GW.version = meta("Version") or "1.0.0"

function GW.Norm(s)
    if type(s) ~= "string" then return "" end
    return (s:gsub("[%s%-'%.]", "")):lower()
end

function GW.Now() return (GetServerTime and GetServerTime()) or time() end

function GW.Print(...)
    local msg = strjoin(" ", tostringall(...))
    DEFAULT_CHAT_FRAME:AddMessage("|cffffc24dForever Guild Workshop|r: " .. msg)
end

function GW.Debounce(delay, fn)
    local token = 0
    return function()
        token = token + 1
        local mine = token
        C_Timer.After(delay, function()
            if mine == token then fn() end
        end)
    end
end

function GW.SafeCall(fn, ...)
    local ok, a, b, c, d = pcall(fn, ...)
    if not ok then
        local handler = geterrorhandler and geterrorhandler()
        if handler then handler(a) end
        return nil
    end
    return a, b, c, d
end

function GW.CopyList(t)
    local out = {}
    for i = 1, #(t or {}) do out[i] = t[i] end
    return out
end

function GW.IdList(t, cap)
    if type(t) ~= "table" then return nil end
    local out, seen = {}, {}
    for _, v in ipairs(t) do
        if type(v) == "number" and v > 0 and v < 2147483647 and v % 1 == 0 and not seen[v] then
            seen[v] = true
            out[#out + 1] = v
        end
    end
    if cap and #out > cap then return nil end
    table.sort(out)
    return out
end

function GW.Hash(ids)
    local h = 5381
    for i = 1, #ids do
        h = (h * 33 + ids[i]) % 2147483629
    end
    return (h + #ids) % 2147483629
end

function GW.ClassColor(classFile)
    local c = classFile and ((C_ClassColor and C_ClassColor.GetClassColor and C_ClassColor.GetClassColor(classFile))
        or (RAID_CLASS_COLORS and RAID_CLASS_COLORS[classFile]))
    if c then return c.r, c.g, c.b end
    return 0.75, 0.75, 0.78
end

function GW.ClassHex(classFile)
    local r, g, b = GW.ClassColor(classFile)
    return string.format("%02x%02x%02x", r * 255, g * 255, b * 255)
end

function GW.Until(ts)
    local d = (ts or 0) - GW.Now()
    if d <= 0 then return nil end
    if d < 3600 then return math.max(1, math.ceil(d / 60)) .. "m" end
    if d < 86400 then return math.floor(d / 3600) .. "h " .. math.floor((d % 3600) / 60) .. "m" end
    return math.floor(d / 86400) .. "d " .. math.floor((d % 86400) / 3600) .. "h"
end

function GW.Ago(ts)
    if not ts or ts == 0 then return "never" end
    local d = math.max(0, GW.Now() - ts)
    if d < 60 then return "just now" end
    if d < 3600 then return math.floor(d / 60) .. "m ago" end
    if d < 86400 then return math.floor(d / 3600) .. "h ago" end
    return math.floor(d / 86400) .. "d ago"
end

function GW.MatchFormat(msg, fmt)
    if type(msg) ~= "string" or type(fmt) ~= "string" or fmt == "" then return nil end
    local order, pat = {}, "^"
    local i, n = 1, 0
    while i <= #fmt do
        local num, conv, j = fmt:match("^%%(%d)%$([sd])()", i)
        if not conv then conv, j = fmt:match("^%%([sd])()", i) end
        if conv then
            n = n + 1
            order[#order + 1] = tonumber(num) or n
            pat = pat .. (conv == "d" and "(%d+)" or "(.-)")
            i = j
        else
            local c = fmt:sub(i, i)
            pat = pat .. (c:match("[%^%$%(%)%%%.%[%]%*%+%-%?]") and ("%" .. c) or c)
            i = i + 1
        end
    end
    local caps = { msg:match(pat .. "$") }
    if caps[1] == nil then return nil end
    local out = {}
    for k, idx in ipairs(order) do out[idx] = caps[k] end
    return out
end

function GW.CleanText(s, max)
    s = tostring(s or ""):gsub("[%c]", " ")
    s = s:gsub("|T.-|t", ""):gsub("|A.-|a", "")
    s = strtrim(s)
    if max and #s > max then s = s:sub(1, max) end
    return s
end

function GW.ChatLocked()
    return C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() and true or false
end

local function guildPerm(name)
    local f = (C_GuildInfo and C_GuildInfo[name]) or _G[name]
    if not f then return false end
    local ok, v = pcall(f)
    return ok and v and true or false
end
function GW.CanViewOfficerNote() return guildPerm("CanViewOfficerNote") end
function GW.CanEditOfficerNote() return guildPerm("CanEditOfficerNote") end
function GW.CanEditPublicNote() return guildPerm("CanEditPublicNote") end
local function eventFn(name)
    local f = C_GuildInfo and C_GuildInfo[name]
    if type(f) == "function" then return f end
    f = _G[name]
    return type(f) == "function" and f or nil
end
function GW.QueryEventLog()
    local q = eventFn("QueryGuildEventLog")
    return q ~= nil and pcall(q) or false
end
function GW.EventLog()
    local numFn, infoFn = eventFn("GetNumGuildEvents"), eventFn("GetGuildEventInfo")
    if not (numFn and infoFn) then return nil end
    local ok, n = pcall(numFn)
    if not ok or GW.IsSecret(n) then return nil end
    local out = {}
    for i = 1, tonumber(n) or 0 do
        local okI, kind, p1, p2, _, y, mo, d, h = pcall(infoFn, i)
        if okI and type(kind) == "string" and type(p1) == "string" and p1 ~= "" and not GW.IsSecret(kind, p1, p2) then
            out[#out + 1] = { kind = kind, p1 = p1, p2 = (type(p2) == "string" and p2 ~= "") and p2 or nil,
                ago = ((((tonumber(y) or 0) * 365 + (tonumber(mo) or 0) * 30 + (tonumber(d) or 0)) * 24) + (tonumber(h) or 0)) * 3600 }
        end
    end
    return out
end

function GW.SendChat(text, chatType, target)
    if GW.IsSecret(text) then return false, "that text cannot be read." end
    if GW.ChatLocked() then return false, "chat is locked right now. Try again after the fight." end
    text = tostring(text or ""):gsub("[\r\n]", " "):gsub("|", "/")
    text = strtrim(text):sub(1, 255)
    if text == "" then return false, "nothing to send." end
    local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
    if not send then return false, "this client cannot send chat." end
    local ok, err = pcall(send, text, chatType, nil, target)
    if not ok then return false, tostring(err) end
    return true
end
function GW.IsSecret(...)
    if not issecretvalue then return false end
    for i = 1, select("#", ...) do
        if issecretvalue((select(i, ...))) then return true end
    end
    return false
end

local listeners = {}

function GW:On(event, owner, fn)
    listeners[event] = listeners[event] or {}
    listeners[event][owner] = fn
end

function GW:Off(event, owner)
    if listeners[event] then listeners[event][owner] = nil end
end

function GW:Fire(event, ...)
    local set = listeners[event]
    if not set then return end
    for _, fn in pairs(set) do GW.SafeCall(fn, event, ...) end
end

local DEFAULTS = {
    tooltip = true,
    whereLearn = true,
    whereMats = true,
    miniPins = true,
    craftProfit = true,
    priceOrder = "tsm-auc",
    lockpick = true,
    tryOn = true,
    cdReady = true,
    inviteAsk = true,
    inviteSound = true,
    inviteMenu = true,
    minimap = { hide = false, angle = 205 },
    showNoData = true,
    onlineOnly = false,
}

local function applyDefaults(t, d)
    for k, v in pairs(d) do
        if t[k] == nil then
            if type(v) == "table" then
                t[k] = {}
                applyDefaults(t[k], v)
            else
                t[k] = v
            end
        elseif type(v) == "table" and type(t[k]) == "table" then
            applyDefaults(t[k], v)
        end
    end
end

function GW:InitDB()
    local fresh = type(ForeverGuildWorkshopDB) ~= "table"
    ForeverGuildWorkshopDB = type(ForeverGuildWorkshopDB) == "table" and ForeverGuildWorkshopDB or {}
    local db = ForeverGuildWorkshopDB
    if fresh then db.oldCheck = true end
    db.schema = 1
    db.sortDebug, db.sortDebugOn = nil, nil
    db.guilds = db.guilds or {}
    db.meta = db.meta or {}
    db.settings = db.settings or {}
    db.ui = db.ui or {}
    applyDefaults(db.settings, DEFAULTS)
    self.db = db
    self.settings = db.settings
end

function GW:Store()
    if self.store then return self.store end
    if not IsInGuild() then return nil end
    local guild = GetGuildInfo("player")
    if not guild or guild == "" then return nil end
    local s = self.db.guilds[guild]
    if not s then
        s = { members = {}, ownWindow = {} }
        self.db.guilds[guild] = s
    end
    s.members = s.members or {}
    s.ownWindow = s.ownWindow or {}
    self.store, self.guildName = s, guild
    self:Fire("STORE_READY")
    return s
end

local Roster = { byKey = {}, byNorm = {}, keys = {}, online = 0, total = 0 }
GW.Roster = Roster

local function displayName(full)
    if full:find(" ", 1, true) then return (full:match("^([^-]+)") or full) end
    return full:match("^([^-]+)") or full
end

function Roster:Refresh()
    local byKey, byNorm, keys = {}, {}, {}
    local online, myGuid = 0, UnitGUID("player")
    local n = GetNumGuildMembers and GetNumGuildMembers() or 0
    for i = 1, n do
        local full, rankName, rankIndex, level, _, zone, note, onote, isOnline, status, classFile, ap, _, isMobile, _, _, guid = GetGuildRosterInfo(i)
        if type(full) == "string" and full ~= "" then
            local m = {
                key = full, name = displayName(full), rank = rankName, rankIndex = rankIndex,
                level = level, zone = zone, online = isOnline and true or false, class = classFile, guid = guid,
                note = note, onote = onote, status = tonumber(status) or 0, ap = ap, mobile = isMobile and true or false,
            }
            if not m.online and GetGuildRosterLastOnline then
                local y, mo, d, h = GetGuildRosterLastOnline(i)
                if y then m.offFor = ((((y or 0) * 12 + (mo or 0)) * 30 + (d or 0)) * 24 + (h or 0)) * 3600 end
            end
            byKey[full] = m
            keys[#keys + 1] = full
            if m.online then online = online + 1 end
            if guid and guid == myGuid then self.ownKey = full end
            for _, form in ipairs({ full, m.name }) do
                local k = GW.Norm(form)
                if byNorm[k] == nil then byNorm[k] = full
                elseif byNorm[k] ~= full then byNorm[k] = false end
            end
        end
    end
    if #keys == 0 and self.total > 0 then return end
    self.byKey, self.byNorm, self.keys, self.online, self.total = byKey, byNorm, keys, online, #keys
    if not self.ownKey then
        local me = UnitName("player")
        local k = me and byNorm[GW.Norm(me)]
        if k then self.ownKey = k end
    end
    GW:Fire("ROSTER_UPDATED")
end

function Roster:Resolve(name)
    if type(name) ~= "string" or name == "" then return nil end
    if self.byKey[name] then return name end
    local n = name
    while n do
        local k = self.byNorm[GW.Norm(n)]
        if k then return k end
        n = n:match("^(.+)%-[^%-]*$")
    end
    return nil
end

function Roster:Get(key) return key and self.byKey[key] end
function Roster:OwnKey() return self.ownKey end

function Roster:WhisperTarget(key)
    return (key or ""):gsub(" ", "-")
end

function Roster:Request()
    if C_GuildInfo and C_GuildInfo.GuildRoster then C_GuildInfo.GuildRoster()
    elseif GuildRoster then GuildRoster() end
end

local frame = CreateFrame("Frame")
GW.eventFrame = frame
local handlers = {}

function GW:RegisterEvent(event, fn)
    handlers[event] = handlers[event] or {}
    table.insert(handlers[event], fn)
    pcall(frame.RegisterEvent, frame, event)
end

frame:SetScript("OnEvent", function(_, event, ...)
    for _, fn in ipairs(handlers[event] or {}) do GW.SafeCall(fn, event, ...) end
end)

local rosterChanged = GW.Debounce(1, function() Roster:Refresh() end)

GW:RegisterEvent("ADDON_LOADED", function(_, name)
    if name ~= ADDON then return end
    GW:InitDB()
    GW:Fire("DB_READY")
end)

GW:RegisterEvent("PLAYER_LOGIN", function()
    Roster:Request()
    local tries = 0
    local ticker
    ticker = C_Timer.NewTicker(2, function()
        tries = tries + 1
        if GW:Store() or tries > 30 or not IsInGuild() then ticker:Cancel() end
    end)
    GW:Store()
    GW:Fire("LOGIN")
end)

GW:RegisterEvent("GUILD_ROSTER_UPDATE", function() rosterChanged() end)
GW:RegisterEvent("PLAYER_GUILD_UPDATE", function()
    GW.store = nil
    GW:Store()
    Roster:Request()
end)

local OLD = "GuildWorkshop"
local function addonMeta(name, field)
    local f = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    return f and f(name, field)
end
local function addonLoaded(name)
    local f = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
    return f and f(name)
end
local function oldIsOurs()
    local notes = addonMeta(OLD, "Notes")
    return type(notes) == "string" and notes:find("Who in your guild crafts what", 1, true) ~= nil
end

StaticPopupDialogs["FOREVERGUILDWORKSHOP_MOVED"] = {
    text = "%s", button1 = "Reload now", button2 = "Later",
    OnAccept = function() ReloadUI() end,
    timeout = 0, whileDead = true, hideOnEscape = true,
}

GW:RegisterEvent("PLAYER_LOGIN", function()
    local db = GW.db
    if not db then return end
    if not (addonLoaded(OLD) and oldIsOurs()) then db.oldCheck = nil; return end
    local old = rawget(_G, "GuildWorkshopDB")
    local moved = false
    if db.oldCheck and type(old) == "table" and type(old.guilds) == "table" then
        for k in pairs(db) do db[k] = nil end
        for k, v in pairs(old) do db[k] = v end
        db.movedFrom = OLD
        moved = true
    end
    db.oldCheck = nil
    local disable = (C_AddOns and C_AddOns.DisableAddOn) or DisableAddOn
    if disable then disable(OLD) end
    C_Timer.After(3, function()
        StaticPopup_Show("FOREVERGUILDWORKSHOP_MOVED", moved
            and "Guild Workshop is now Forever Guild Workshop.\n\nYour data has been copied over and the old version is turned off. Reload to finish. After that you can delete the old GuildWorkshop folder from AddOns."
            or "The old Guild Workshop is still installed next to Forever Guild Workshop. It's turned off now. Reload to finish, then delete the old GuildWorkshop folder from AddOns.")
    end)
end)

SLASH_FOREVERGUILDWORKSHOP1 = "/gw"
SLASH_FOREVERGUILDWORKSHOP2 = "/workshop"
SLASH_FOREVERGUILDWORKSHOP3 = "/fgw"
SlashCmdList.FOREVERGUILDWORKSHOP = function(msg)
    msg = strtrim((msg or ""):lower())
    if msg == "sync" then
        if GW.Comm and GW.Comm:Refresh(true) then
            GW.Print("asked the guild to catch you up on everything: recipes, orders, wanted, bank, notices, polls, profiles and alts.")
        else
            GW.Print("already synced in the last minute. Try again shortly.")
        end
    elseif msg == "peers" then
        local peers = GW.Comm and GW.Comm:Peers() or {}
        if #peers == 0 then
            GW.Print("no other Guild Workshop users heard from yet. Try /gw sync, then /gw peers again in a few seconds.")
        else
            GW.Print(#peers .. " guildmate" .. (#peers == 1 and "" or "s") .. " running Guild Workshop:")
            for _, p in ipairs(peers) do
                local rec = GW.Data:Get(p.key)
                local n = 0
                for _, e in pairs(rec and rec.profs or {}) do n = n + #(e.recipes or {}) end
                GW.Print("  |cff" .. GW.ClassHex(GW.Roster:Get(p.key) and GW.Roster:Get(p.key).class) .. p.name
                    .. "|r  ·  " .. n .. " recipes  ·  heard " .. GW.Ago(p.at))
            end
        end

    elseif msg == "scan" then
        if GW.Scanner then GW.Scanner:Scan(true) end
        GW.Print("rescanned your professions.")
    elseif msg == "minimap" then
        GW.settings.minimap.hide = not GW.settings.minimap.hide
        if GW.UI and GW.UI.UpdateMinimap then GW.UI:UpdateMinimap() end
        GW.Print("minimap button " .. (GW.settings.minimap.hide and "hidden." or "shown."))
    elseif msg == "tooltip" then
        GW.settings.tooltip = not GW.settings.tooltip
        GW.Print("tooltip crafters " .. (GW.settings.tooltip and "on." or "off."))
    elseif msg == "reset" then
        GW.db.ui = {}
        if GW.UI and GW.UI.ResetPosition then GW.UI:ResetPosition() end
        GW.Print("window position reset.")
    elseif msg == "members" or msg == "crafts" then
        if GW.UI then GW.UI:Open(msg) end
    elseif msg == "orders" then
        if GW.UI then GW.UI:Open("orders", { filter = "forme" }) end
    elseif msg == "wanted" or msg == "mats" then
        if GW.UI then GW.UI:Open("orders", { filter = "forme" }) end
    elseif msg == "bank" or msg == "ledger" or msg == "requests" then
        if GW.UI then GW.UI:Open("bank", { mode = msg == "bank" and "items" or msg }) end
    elseif msg == "tax" or msg:match("^tax%s") then
        local pct = tonumber(msg:match("^tax%s+(%d+)"))
        if not pct then
            GW.Print(GW.BankTax:On() and string.format("bank tax is %d%%; you owe %s.", GW.BankTax:Rate(),
                GW.BankTax.Coins(GW.BankTax:MyOwed())) or "bank tax is off. The guild master sets it: /gw tax 5")
        else
            local ok, why = GW.BankTax:Set(pct)
            GW.Print(ok and (pct > 0 and string.format("bank tax set to %d%%.", pct) or "bank tax switched off.") or why)
        end
    elseif msg:match("^officerrank") then
        local Config = GW.GuildConfig
        local n = tonumber(msg:match("^officerrank%s+(%d+)"))
        if n then
            local ok, why = Config:Set({ officerRank = n })
            if not ok then GW.Print(why) end
        end
        GW.Print(string.format("guild ranks 0 to %d count as officers (0 is the guild master). The guild master changes it here or in Bank > Settings.",
            Config:Get("officerRank")))
    elseif msg == "settings" then
        if GW.UI then GW.UI:Open("bank", { mode = "settings" }) end
    elseif msg == "digest" then
        if GW.Digest then GW.Digest:Show(true) end
    elseif msg == "guild" or msg == "roster" or msg == "stats" or msg == "chat" or msg == "profile" or msg == "recruit" or msg == "welcome" then
        if GW.UI then GW.UI:Open("guild", { mode = msg == "guild" and "roster" or msg }) end
    elseif msg == "events" or msg:match("^events ") then
        local want = GW.Norm(msg:match("^events%s+(.+)$") or "")
        local f = CreateFrame("Frame")
        f:RegisterEvent("GUILD_EVENT_LOG_UPDATE")
        f:SetScript("OnEvent", function(self)
            self:UnregisterAllEvents()
            local list = GW.EventLog()
            if not list then GW.Print("this client has no guild event log."); return end
            table.sort(list, function(a, b) return a.ago < b.ago end)
            GW.Print(#list .. " entries in the guild's event log. " .. (want ~= "" and "Matching:" or "Newest leaves and removals:"))
            local n = 0
            for _, e in ipairs(list) do
                local who = e.kind == "remove" and e.p2 or e.p1
                local fits = want ~= "" and (GW.Norm(e.p1):find(want, 1, true) or GW.Norm(e.p2):find(want, 1, true))
                    or (want == "" and (e.kind == "quit" or e.kind == "remove"))
                if fits then
                    n = n + 1
                    if n <= 10 then
                        GW.Print(string.format("  %s %s%s, %dh ago", e.kind, tostring(who),
                            e.kind == "remove" and (" by " .. e.p1) or (e.p2 and (" (" .. e.p2 .. ")") or ""), math.floor(e.ago / 3600)))
                    end
                end
            end
            if n == 0 then GW.Print("  none.") end
            local c = GW.Notices and GW.Notices:Comings() or {}
            GW.Print("Comings and goings holds " .. #c .. " entries.")
        end)
        if not GW.QueryEventLog() then GW.Print("this client has no guild event log."); f:UnregisterAllEvents() end
    elseif msg == "keys" then
        if GW.GuildMenu then GW.GuildMenu:BindCtrlJ(); GW.GuildMenu:KeysReport() end
    elseif msg == "testinvite" then
        if GW.GuildActions then GW.GuildActions:TestGameInviteBox() end
    elseif msg == "setup" then
        if GW.Setup then GW.Setup:Open() end
    elseif msg == "chatdebug" then
        if GW.Chat then GW.Chat:Debug() end
    elseif msg == "tags" then
        if GW.ChatTags then GW.ChatTags:Open() end
    elseif msg == "extras" then
        if GW.Extras then GW.Extras:Open() end
    elseif msg == "invites" then
        if GW.Invites then GW.Invites:Open() end
    elseif msg == "tour" then
        if GW.Tour then GW.Tour:Start() end
    elseif msg == "post" then
        GW.Print("post the recruitment ad from Guild > Recruit, or the reminder popup: the game only allows it from a click.")
    elseif msg == "help" then
        GW.Print("/gw - open or close  |  /gw crafts  |  /gw members  |  /gw orders  |  /gw wanted  |  /gw bank  |  /gw ledger  |  /gw settings  |  /gw roster  |  /gw stats  |  /gw chat  |  /gw tags  |  /gw extras  |  /gw invites  |  /gw profile  |  /gw recruit  |  /gw welcome  |  /gw setup  |  /gw tour  |  /gw digest  |  /gw tax [percent]  |  /gw officerrank [n]  |  /gw sync  |  /gw peers  |  /gw scan  |  /gw tooltip  |  /gw minimap  |  /gw reset")
    else
        if GW.UI then GW.UI:Toggle() end
    end
end
