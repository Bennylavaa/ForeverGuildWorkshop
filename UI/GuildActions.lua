local _, ns = ...
local GW = ns.GW
local Kit = GW.Kit
local C = Kit.C

local A = {}
GW.GuildActions = A

local iface = select(4, GetBuildInfo()) or 0
local isRetail = WOW_PROJECT_MAINLINE ~= nil and WOW_PROJECT_ID == WOW_PROJECT_MAINLINE and iface >= 100000
local isAnniversary = WOW_PROJECT_BURNING_CRUSADE_CLASSIC ~= nil and WOW_PROJECT_ID == WOW_PROJECT_BURNING_CRUSADE_CLASSIC
    and iface >= 20500 and iface < 30000
A.addonMayInvite = isRetail or isAnniversary
A.addonMayWriteNotes = isAnniversary

local function can(fn) local f = rawget(_G, fn); return f and f() and true or false end
function A.CanInvite() return can("CanGuildInvite") end
function A.CanPromote() return can("CanGuildPromote") end
function A.CanDemote() return can("CanGuildDemote") end
function A.CanRemove() return can("CanGuildRemove") end
function A.MyRankIndex() local _, _, r = GetGuildInfo("player"); return tonumber(r) end

function A.Outranks(m) local mine = A.MyRankIndex(); return mine and m and m.rankIndex and m.rankIndex > mine end

local copy
function A:CopyBox(title, text, hint)
    if not copy then
        copy = Kit.Panel(UIParent, C.panel, C.accent)
        copy:SetSize(380, 118)
        copy:SetPoint("CENTER", 0, 120)
        copy:SetFrameStrata("FULLSCREEN_DIALOG")
        copy:EnableMouse(true)
        copy:SetMovable(true)
        copy:RegisterForDrag("LeftButton")
        copy:SetScript("OnDragStart", copy.StartMoving)
        copy:SetScript("OnDragStop", copy.StopMovingOrSizing)
        Kit.Shadow(copy)
        copy.title = Kit.Text(copy, 13, C.accent)
        copy.title:SetPoint("TOPLEFT", 14, -12)
        copy.box = Kit.Box(copy, 352, 26, {})
        copy.box:SetPoint("TOPLEFT", copy.title, "BOTTOMLEFT", 0, -10)
        copy.box.edit:SetScript("OnEscapePressed", function() copy:Hide() end)
        copy.box.edit:SetScript("OnEnterPressed", function() copy:Hide() end)
        copy.box.edit:SetScript("OnEditFocusLost", function(self) self:HighlightText(0, 0) end)
        copy.box.edit:SetScript("OnTextChanged", function(self, user)
            if user and copy.text then self:SetText(copy.text); self:HighlightText() end
        end)
        copy.box.edit:SetScript("OnKeyDown", function(self, key)
            if key == "C" and IsControlKeyDown() then C_Timer.After(0.05, function() copy:Hide() end) end
        end)
        copy.hint = Kit.Text(copy, 10, C.dim, { wrap = true })
        copy.hint:SetPoint("TOPLEFT", copy.box, "BOTTOMLEFT", 0, -8)
        copy.hint:SetPoint("RIGHT", -14, 0)
        local close = Kit.Button(copy, "Close", 70, 22, "ghost")
        close:SetPoint("BOTTOMRIGHT", -10, 10)
        close:SetScript("OnClick", function() copy:Hide() end)
        tinsert(UISpecialFrames, "ForeverGuildWorkshopCopyBox")
        _G.ForeverGuildWorkshopCopyBox = copy
    end
    copy.text = text
    copy.title:SetText(title)
    copy.hint:SetText(hint or "Press Ctrl+C to copy it.")
    copy.box:SetText(text)
    copy:SetHeight(84 + math.max(14, copy.hint:GetStringHeight() or 14) + 24)
    copy:Show()
    copy.box.edit:SetFocus()
    copy.box.edit:HighlightText()
end

function A:GroupInvite(key)
    local name = key
    if C_PartyInfo and C_PartyInfo.InviteUnit then C_PartyInfo.InviteUnit(name)
    elseif InviteUnit then InviteUnit(name) end
end

function A:CopyName(key)
    self:CopyBox("Character name", key, "Press Ctrl+C to copy it.")
end

function A.CommandName(name)
    name = strtrim(tostring(name or ""))
    local m = GW.Roster:Get(GW.Roster:Resolve(name) or "")
    if m and m.name and m.name:find(" ", 1, true) then name = m.name
    elseif name:find(" ", 1, true) then name = name:match("^([^%-]+)") or name end
    name = strtrim(name)
    if name == "" or name:find("[;/\\|\r\n]") then return nil end
    if name:find("%s") and not name:match("^%S+ %S+$") then return nil end
    return name
end

function A:GuildInvite(name)
    name = self.CommandName(name)
    if not name then GW.Print("that is not a character name."); return end
    if not self.CanInvite() then GW.Print("your rank cannot invite to the guild."); return end
    if self.addonMayInvite then
        local invite = (C_GuildInfo and C_GuildInfo.Invite) or rawget(_G, "GuildInvite")
        if invite then invite(name); return end
    end
    local cmd = _G.SLASH_GUILD_INVITE1
    if type(cmd) ~= "string" or not cmd:match("^/%S+$") then cmd = "/ginvite" end
    self:CopyBox("Invite " .. name .. " to the guild", cmd .. " " .. name,
        "The game lets no addon send guild invites here. Press Ctrl+C, then Enter, Ctrl+V and Enter to send it yourself.")
end

local SLASH = { promote = { "SLASH_GUILD_PROMOTE1", "/gpromote" }, demote = { "SLASH_GUILD_DEMOTE1", "/gdemote" },
                remove = { "SLASH_GUILD_UNINVITE1", "/gremove" } }

local function keyDown()
    local get = (C_CVar and C_CVar.GetCVar) or GetCVar
    if not get then return nil end
    local ok, v = pcall(get, "ActionButtonUseKeyDown")
    if not ok or v == nil then return nil end
    return tostring(v) == "1"
end

local function acts(down)
    local opt = keyDown()
    if opt == nil then return not down end
    return (down and true or false) == opt
end

function A.RankLine(action, key)
    if action == "say" then
        local out = {}
        for line in tostring(key or ""):gmatch("[^\n]+") do
            line = line:gsub("\r", ""):gsub("|", "/")
            if not line:match("^/%S+ %S") then return nil end
            out[#out + 1] = line:sub(1, 255)
            if #out >= 4 then break end
        end
        return #out > 0 and table.concat(out, "\n") or nil
    end
    local s = SLASH[action]
    local name = s and A.CommandName(key)
    if not name then return nil end
    local cmd = _G[s[1]]
    if type(cmd) ~= "string" or not cmd:match("^/%S+$") then cmd = s[2] end
    return cmd .. " " .. name
end

local overlay
local function ensureOverlay()
    if overlay or InCombatLockdown() then return overlay end
    overlay = CreateFrame("Button", "ForeverGuildWorkshopRankButton", UIParent, "SecureActionButtonTemplate")
    overlay:Hide()

    if keyDown() ~= nil then overlay:RegisterForClicks("AnyUp", "AnyDown") else overlay:RegisterForClicks("AnyUp") end
    overlay:SetAttribute("type", "macro")
    overlay:SetAttribute("macrotext", "")
    overlay:SetScript("PreClick", function(self, button, down)

        if InCombatLockdown() then return end
        local fake = self.fake
        local line
        self.repeatClick = acts(down) and self.sentFrom == fake and GetTime() - (self.sentAt or 0) < 2
        if acts(down) and not self.repeatClick and fake and fake:IsVisible() and fake:IsEnabled() then line = A.RankLine(self.action, self.getKey()) end

        self:SetAttribute("macrotext", line or "")
        if acts(down) then self.lastLine = line end
    end)
    overlay:SetScript("PostClick", function(self, _, down)
        if InCombatLockdown() then return end
        self:SetAttribute("macrotext", "")
        if not acts(down) then return end
        local sent = self.lastLine
        self.lastLine = nil
        if not sent then
            if not self.repeatClick then GW.Print("nothing sent: that cannot go in a chat command.") end
            return
        end
        self.sentFrom, self.sentAt = self.fake, GetTime()
        if self.after then GW.SafeCall(self.after) end
    end)
    overlay:SetScript("OnEnter", function(self)
        if self.fake and self.fake.tip then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(self.fake.tip, 1, 1, 1, 1, true)
            GameTooltip:Show()
        end
    end)
    overlay:SetScript("OnLeave", function(self)
        GameTooltip:Hide()
        if not InCombatLockdown() then self:Hide(); self:ClearAllPoints() end
    end)
    local f = CreateFrame("Frame")
    f:RegisterEvent("PLAYER_REGEN_ENABLED")
    f:RegisterEvent("PLAYER_REGEN_DISABLED")
    f:SetScript("OnEvent", function(_, ev)
        if ev == "PLAYER_REGEN_DISABLED" then overlay:SetAttribute("macrotext", "") end
        if ev == "PLAYER_REGEN_ENABLED" and not overlay:IsMouseOver() then overlay:Hide() end
    end)
    return overlay
end

function A:AttachSecure(fake, action, getKey, after)
    local function why(text) if text:find("^error") then GW.Print(text) end end
    fake:HookScript("OnEnter", function(self) local ok, err = pcall(function()
        if InCombatLockdown() then return why("in combat: no secure button.") end
        if not self:IsEnabled() then return why("the button is disabled.") end
        local o = ensureOverlay()
        if not o then return why("the secure button could not be made.") end
        o.fake, o.action, o.getKey, o.after = self, action, getKey, after
        local l, b, w, h = self:GetLeft(), self:GetBottom(), self:GetWidth(), self:GetHeight()
        if not (l and b and w and h) then return why("the button has no position yet.") end
        local k = self:GetEffectiveScale() / UIParent:GetEffectiveScale()
        o:ClearAllPoints()
        o:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", l * k, b * k)
        o:SetSize(w * k, h * k)
        o:SetFrameStrata("FULLSCREEN_DIALOG")
        o:SetFrameLevel(50)
        o:Show()

    end) if not ok then why("error placing the secure button: " .. tostring(err)) end end)
end
function A:Menu(owner, key)
    local m = GW.Roster:Get(key)
    if not m then return end
    local me = key == GW.Roster:OwnKey()
    local entries = {}
    local function add(text, fn, title) entries[#entries + 1] = { text = text, fn = fn, title = title } end
    add(m.name, nil, true)
    if not me then
        add("Whisper", function() Kit.Whisper(key) end)
        add("Invite to group", function() A:GroupInvite(key) end)
    end
    add("Copy character name", function() A:CopyName(key) end)
    local discord = GW.Profiles and GW.Profiles:DiscordOf(key)
    if discord and discord ~= "" then
        add("Copy Discord name", function() A:CopyBox("Discord name", discord, "Press Ctrl+C to copy it.") end)
    end
    add("Show details", function() if A.onDetails then A.onDetails(key) end end)
    if GW.Data.Members and (GW.Data.Members() or {})[key] then
        add("Show their recipes", function() GW.UI:Open("members", key) end)
    end
    if GW.GuildMenu and GW.GuildMenu.OpenGame and (GW.CanEditPublicNote() or GW.CanEditOfficerNote()) then
        add("Edit notes (game's window)", function() GW.GuildMenu:OpenGame() end)
    end
    local Alts = GW.Alts
    if Alts then
        local main, others = Alts:Group(key)
        local shown = {}
        for _, k in ipairs(others) do if GW.Roster:Get(k) then shown[#shown + 1] = k end end
        if #shown > 0 then
            add(main ~= key and "Main and other alts" or "Alts", nil, true)
            for _, k in ipairs(shown) do
                local am = GW.Roster:Get(k)
                local r, g, b = GW.ClassColor(am.class)
                local hex = string.format("%02x%02x%02x", r * 255, g * 255, b * 255)
                add("|cff" .. hex .. (am.name or k) .. "|r" .. (k == main and "  |cffffc24dmain|r" or "")
                    .. "  |cff8a8f99" .. (am.level or "?") .. (am.online and ", online" or "") .. "|r",
                    function() if A.onDetails then A.onDetails(k) end end)
            end
        end
        local isAlt = main ~= key
        local officer = GW.Notices and GW.Notices:AmOfficer()
        local linkTools = {}
        if officer and not isAlt then linkTools[#linkTools + 1] = { "Set their main...", function() if A.askMain then A.askMain(key) end end } end
        if isAlt and Alts:CanEdit(key) then
            linkTools[#linkTools + 1] = { "Not an alt", function() local ok, why = Alts:Unlink(key); if not ok and why then GW.Print(why) end end }
        end
        if isAlt and Alts:CanEdit(key, main) then
            linkTools[#linkTools + 1] = { "Make this the main", function() local ok, why = Alts:MakeMain(key); if not ok and why then GW.Print(why) end end }
        elseif Alts:IsMine(key) and not isAlt and #others == 0 and #Alts:MyChars() > 1 then
            linkTools[#linkTools + 1] = { "Make this my main", function() Alts:SetMyMain(key) end }
        end
        if officer then linkTools[#linkTools + 1] = { "Set join date...", function() if A.askJoin then A.askJoin(key) end end } end
        if #linkTools > 0 then
            add(officer and "Officer" or "Your characters", nil, true)
            for _, t in ipairs(linkTools) do add(t[1], t[2]) end
        end
    end
    if MenuUtil and MenuUtil.CreateContextMenu then
        MenuUtil.CreateContextMenu(owner, function(_, root)
            for _, e in ipairs(entries) do
                if e.title then root:CreateTitle(e.text) else root:CreateButton(e.text, function() GW.SafeCall(e.fn) end) end
            end
        end)
        return
    end
    if not A.menu then
        local f = Kit.Panel(UIParent, C.panel, C.border)
        f:SetFrameStrata("FULLSCREEN_DIALOG")
        f:EnableMouse(true)
        Kit.Shadow(f)
        f.rows = {}
        f:SetScript("OnUpdate", function(self)
            if not self:IsMouseOver(8, -8, -8, 8) and (IsMouseButtonDown("LeftButton") or IsMouseButtonDown("RightButton")) then self:Hide() end
        end)
        A.menu = f
    end
    local f = A.menu
    for _, r in ipairs(f.rows) do r:Hide() end
    for i, e in ipairs(entries) do
        local r = f.rows[i]
        if not r then
            r = CreateFrame("Button", nil, f)
            r:SetHeight(20)
            r.hl = Kit.Tex(r, "BACKGROUND", C.hover, 0)
            r.hl:SetAllPoints()
            r.t = Kit.Text(r, 11, C.text)
            r.t:SetPoint("LEFT", 10, 0)
            r:SetScript("OnEnter", function(self) if not self.title then Kit.Color(self.hl, C.hover) end end)
            r:SetScript("OnLeave", function(self) Kit.Color(self.hl, C.hover, 0) end)
            f.rows[i] = r
        end
        r.title = e.title
        r:SetPoint("TOPLEFT", 4, -4 - (i - 1) * 20)
        r:SetPoint("RIGHT", -4, 0)
        r.t:SetText(e.text)
        Kit.Color(r.t, e.title and C.accent or C.text)
        r:SetScript("OnClick", function() if e.fn then f:Hide(); GW.SafeCall(e.fn) end end)
        r:Show()
    end
    f:SetSize(190, 8 + #entries * 20)
    local x, y = GetCursorPosition()
    local s = UIParent:GetEffectiveScale()
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / s, y / s)
    f:Show()
end

local inviteBox
function A:OpenInvite()
    if not inviteBox then
        local f = Kit.Panel(UIParent, C.panel, C.accent)
        f:SetSize(320, 112)
        f:SetPoint("CENTER", 0, 140)
        f:SetFrameStrata("DIALOG")
        f:EnableMouse(true)
        Kit.Shadow(f)
        local t = Kit.Text(f, 13, C.accent)
        t:SetPoint("TOP", 0, -12)
        t:SetText("Add Guild Member")
        f.box = Kit.Box(f, 260, 26, { max = 48, placeholder = "character name" })
        f.box:SetPoint("TOP", t, "BOTTOM", 0, -10)
        local ok = Kit.Button(f, "Accept", 110, 24, "primary")
        ok:SetPoint("BOTTOMRIGHT", f, "BOTTOM", -4, 12)
        local cancel = Kit.Button(f, "Cancel", 110, 24, "ghost")
        cancel:SetPoint("BOTTOMLEFT", f, "BOTTOM", 4, 12)
        cancel:SetScript("OnClick", function() f:Hide() end)
        f.box.edit:SetScript("OnEscapePressed", function() f:Hide() end)
        local function name() return f.box:GetText() end
        local function accept() local n = name(); f:Hide(); A:GuildInvite(n) end
        ok:SetScript("OnClick", accept)
        f.box.edit:SetScript("OnEnterPressed", accept)        tinsert(UISpecialFrames, "ForeverGuildWorkshopInvite")
        _G.ForeverGuildWorkshopInvite = f
        inviteBox = f
    end
    inviteBox.box:SetText("")
    inviteBox:Show()
    inviteBox.box.edit:SetFocus()
end

local watch
local function report(text) GW.Print("|cffffc24dinvite test:|r " .. text) end

local function startWatch()
    if not watch then
        watch = CreateFrame("Frame")
        watch:SetScript("OnEvent", function(_, ev, a1, a2)
            if not watch.until_ or GetTime() > watch.until_ then return end
            if ev == "CHAT_MSG_SYSTEM" then
                if GW.IsSecret(a1) then return end
                local fmt = ERR_GUILD_INVITE_S
                if fmt and GW.MatchFormat(a1, fmt) then
                    report("|cff40ff40it worked.|r The game sent the invite (" .. tostring(a1) .. ").")
                    watch.until_ = nil
                end
            elseif ev == "ADDON_ACTION_FORBIDDEN" or ev == "ADDON_ACTION_BLOCKED" then
                report("|cffff4040blocked|r (" .. ev .. ": " .. tostring(a1) .. " tried " .. tostring(a2) .. ").")
                watch.until_ = nil
            elseif ev == "MACRO_ACTION_BLOCKED" or ev == "MACRO_ACTION_FORBIDDEN" then
                report("|cffff4040blocked|r (" .. ev .. ": " .. tostring(a1) .. ").")
                watch.until_ = nil
            end
        end)
        for _, ev in ipairs({ "CHAT_MSG_SYSTEM", "ADDON_ACTION_FORBIDDEN", "ADDON_ACTION_BLOCKED",
                              "MACRO_ACTION_BLOCKED", "MACRO_ACTION_FORBIDDEN" }) do
            pcall(watch.RegisterEvent, watch, ev)
        end
    end
    watch.until_ = GetTime() + 15
end
A.Report = function(text) report(text) end
A.StartInviteWatch = function()
    startWatch()
    local token = {}
    watch.token = token
    C_Timer.After(15, function()
        if watch.token == token and watch.until_ then
            watch.until_ = nil
            report("no answer from the game in 15 seconds (or the button was not clicked).")
        end
    end)
end

local function inviteDialog()
    local names = { "ADD_GUILDMEMBER", "ADD_GUILD_MEMBER", "GUILD_INVITE" }
    local function find()
        if not StaticPopupDialogs then return nil end
        for _, n in ipairs(names) do if StaticPopupDialogs[n] then return n end end
        local want = {}
        for _, s in ipairs({ rawget(_G, "ADD_GUILDMEMBER_LABEL"), rawget(_G, "ADD_GUILDMEMBER"), "Add Guild Member:" }) do
            if type(s) == "string" then want[s:lower()] = true end
        end
        for n, d in pairs(StaticPopupDialogs) do
            if type(d) == "table" and type(d.text) == "string" and want[d.text:lower()] and d.hasEditBox then return n end
        end
    end
    local n = find()
    if n then return n end
    local load = (C_AddOns and C_AddOns.LoadAddOn) or rawget(_G, "LoadAddOn")
    if load then
        for _, ui in ipairs({ "Blizzard_Communities", "Blizzard_GuildUI" }) do pcall(load, ui) end
    end
    return find()
end

function A:TestGameInviteBox()
    if InCombatLockdown() then report("not during combat."); return end
    if not self.CanInvite() then report("your rank cannot invite, so the game would refuse anyway."); return end
    local which = inviteDialog()
    if not which then
        report("the game has no guild invite box this addon can find. Use the Invite Member button in the game's guild window instead.")
        return
    end
    startWatch()
    local clubId = C_Club and C_Club.GetGuildClubId and C_Club.GetGuildClubId()
    local shown = StaticPopup_Show(which, nil, nil, { clubId = clubId })
    if not shown then report("the game would not open its box (" .. which .. ")."); return end
    report("the game's box (" .. which .. ") is open: type a name and press Accept. The result shows here within 15 seconds.")
    C_Timer.After(15, function()
        if watch and watch.until_ and GetTime() >= watch.until_ - 0.1 then
            watch.until_ = nil
            report("no answer from the game in 15 seconds. If nobody was invited, it was refused quietly (or nothing was accepted).")
        end
    end)
end

local MENUS = { "MENU_UNIT_FRIEND", "MENU_UNIT_PLAYER", "MENU_UNIT_PARTY", "MENU_UNIT_RAID_PLAYER",
                "MENU_UNIT_COMMUNITIES_WOW_MEMBER" }

local function menuName(ctx)
    if type(ctx) ~= "table" then return nil end
    local name, realm
    if type(ctx.unit) == "string" and not GW.IsSecret(ctx.unit) and UnitExists(ctx.unit) then
        if not UnitIsPlayer(ctx.unit) then return nil end
        name, realm = UnitName(ctx.unit)
    end
    if not name then name, realm = ctx.name, ctx.server end
    if type(name) ~= "string" or name == "" or GW.IsSecret(name, realm) then return nil end
    if type(realm) == "string" and realm ~= "" and not name:find("-", 1, true)
       and realm:gsub("[%s%-']", ""):lower() ~= tostring(GetRealmName() or ""):gsub("[%s%-']", ""):lower() then
        name = name .. "-" .. realm
    end
    return name
end

local function hookMenus()
    if not A.addonMayInvite then return end
    local M = rawget(_G, "Menu")
    if type(M) ~= "table" or type(M.ModifyMenu) ~= "function" then return end
    local function modify(_, root, ctx)
        if not (IsInGuild() and A.CanInvite()) then return end
        local name = menuName(ctx)
        if not name or GW.Roster:Resolve(name) or GW.Norm(name) == GW.Norm(UnitName("player") or "") then return end
        root:CreateDivider()
        root:CreateButton("|cffffc24dInvite to guild|r", function() GW.SafeCall(function() A:GuildInvite(name) end) end)
    end
    for _, tag in ipairs(MENUS) do pcall(M.ModifyMenu, tag, modify) end
end

GW:On("LOGIN", "guild-actions", function() GW.SafeCall(hookMenus) end)
