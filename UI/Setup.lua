local _, ns = ...
local GW = ns.GW
local Kit = GW.Kit
local C = Kit.C
local UI = GW.UI

local Menu = {}
GW.GuildMenu = Menu
local bypass = false

local function gameFrames()
    return { rawget(_G, "CommunitiesFrame"), rawget(_G, "GuildFrame") }
end

function Menu:OpenGame()
    bypass = true
    if ToggleGuildFrame then ToggleGuildFrame() end
    bypass = false
end

BINDING_HEADER_FOREVERGUILDWORKSHOP = "Guild Workshop"
BINDING_NAME_FOREVERGUILDWORKSHOP_TOGGLE = "Open or close Guild Workshop"
BINDING_NAME_FOREVERGUILDWORKSHOP_GAMEGUILD = "Open the game's guild window"
function ForeverGuildWorkshop_Toggle()
    if UI.frame and UI.frame:IsShown() then UI:Hide() else UI:Open("guild") end
end
function ForeverGuildWorkshop_OpenGameGuild() Menu:OpenGame() end

local bindOwner = CreateFrame("Frame")
Menu.ctrlJ = "not set yet"
function Menu:BindCtrlJ()
    if not (SetOverrideBinding and GW.settings) then Menu.ctrlJ = "no settings yet"; return end
    if InCombatLockdown() then Menu.ctrlJ = "waiting for the end of combat"; return end
    ClearOverrideBindings(bindOwner)
    if not GW.settings.replaceGuild then Menu.ctrlJ = "off: Guild Workshop does not open on J"; return end
    local cur = GetBindingAction and GetBindingAction("CTRL-J", true) or ""
    if cur ~= "" and cur ~= "FOREVERGUILDWORKSHOP_GAMEGUILD" then
        Menu.ctrlJ = "taken: Ctrl+J runs " .. cur
        return
    end
    SetOverrideBinding(bindOwner, false, "CTRL-J", "FOREVERGUILDWORKSHOP_GAMEGUILD")
    Menu.ctrlJ = "bound"
end

function Menu:KeysReport()
    local function keys(cmd)
        local t = { GetBindingKey and GetBindingKey(cmd) }
        return #t > 0 and table.concat(t, ", ") or "none"
    end
    GW.Print("keys: Ctrl+J " .. tostring(Menu.ctrlJ) .. "; Ctrl+J now runs "
        .. tostring(GetBindingAction and GetBindingAction("CTRL-J", true) or "?")
        .. "; J runs " .. tostring(GetBindingAction and GetBindingAction("J", true) or "?")
        .. "; the game's guild window: " .. keys("FOREVERGUILDWORKSHOP_GAMEGUILD") .. ".")
end
bindOwner:RegisterEvent("PLAYER_LOGIN")
bindOwner:RegisterEvent("UPDATE_BINDINGS")
bindOwner:RegisterEvent("PLAYER_REGEN_ENABLED")
bindOwner:SetScript("OnEvent", function(self, event)
    if event == "UPDATE_BINDINGS" then
        if self.busy then return end
        self.busy = true; C_Timer.After(0, function() self.busy = nil end)
    end
    if GW.settings then Menu:BindCtrlJ() end
end)

local hooked = false
function Menu:Apply()
    Menu:BindCtrlJ()
    if hooked or not GW.settings.replaceGuild or not ToggleGuildFrame then return end
    hooked = true
    hooksecurefunc("ToggleGuildFrame", function()
        if bypass or not GW.settings.replaceGuild or IsControlKeyDown() or not IsInGuild() then return end
        for _, f in ipairs(gameFrames()) do
            if f and f:IsShown() then
                if HideUIPanel then HideUIPanel(f) else f:Hide() end
            end
        end
        if UI.frame and UI.frame:IsShown() and UI.state.view == "guild" then UI:Hide()
        else UI:Open("guild") end
    end)
end

local Setup = {}
GW.Setup = Setup

local function charKey()
    local name, realm = UnitFullName and UnitFullName("player")
    return (name or UnitName("player") or "?") .. "-" .. (realm or GetRealmName() or "")
end

local frame, steps, at

local function officer() return GW.Notices and GW.Notices:AmOfficer() end
local function gm() return IsGuildLeader and IsGuildLeader() end

local function accountDone()
    local me = charKey()
    for k in pairs(GW.db.setupDone or {}) do if k ~= me then return true end end
    return false
end

local function stepList(short)
    if short then return { "alt", "profs", "done" } end
    local out = { "start", "profile", "profs" }
    if officer() then out[#out + 1] = "officer" end
    if gm() then out[#out + 1] = "gm" end
    out[#out + 1] = "done"
    return out
end

local function build()
    local f = Kit.Panel(UIParent, C.panel, C.accent)
    f:SetSize(540, 390)
    f:SetPoint("CENTER", 0, 60)
    f:SetFrameStrata("DIALOG")
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetClampedToScreen(true)
    Kit.Shadow(f)
    tinsert(UISpecialFrames, "ForeverGuildWorkshopSetup")
    _G.ForeverGuildWorkshopSetup = f

    local icon = Kit.Icon(f, 34, { C.accent[1], C.accent[2], C.accent[3], 0.8 })
    icon:SetPoint("TOPLEFT", 16, -16)
    icon:SetIcon("Interface\\Icons\\Trade_BlackSmithing")
    f.title = Kit.Text(f, 16, C.text)
    f.title:SetPoint("TOPLEFT", icon, "TOPRIGHT", 12, -1)
    f.stepText = Kit.Text(f, 10, C.faint)
    f.stepText:SetPoint("BOTTOMLEFT", icon, "BOTTOMRIGHT", 12, 1)
    f.body = Kit.Text(f, 12, C.dim, { wrap = true })
    f.body:SetPoint("TOPLEFT", icon, "BOTTOMLEFT", 0, -16)
    f.body:SetPoint("RIGHT", -18, 0)
    f.body:SetJustifyV("TOP")
    f.body:SetSpacing(3)

    f.area = CreateFrame("Frame", nil, f)
    f.area:SetPoint("TOPLEFT", f.body, "BOTTOMLEFT", 0, -14)
    f.area:SetPoint("BOTTOMRIGHT", -18, 50)

    f.next = Kit.Button(f, "Next", 100, 26, "primary")
    f.next:SetPoint("BOTTOMRIGHT", -14, 14)
    f.back = Kit.Button(f, "Back", 80, 26, "ghost")
    f.back:SetPoint("RIGHT", f.next, "LEFT", -8, 0)
    f.skip = Kit.Button(f, "Skip the setup", 110, 26, "flat")
    f.skip:SetPoint("BOTTOMLEFT", 12, 14)
    f.skip:SetScript("OnClick", function() Setup:Finish() end)

    local w = {}
    f.w = w
    local A = f.area
    w.over = Kit.Check(A, "Open Guild Workshop instead of the guild window (J)", function(on)
        GW.settings.replaceGuild = on; Menu:Apply()
    end)
    w.over:SetPoint("TOPLEFT", 0, 0)
    w.tip = Kit.Check(A, "Show who can craft an item on its tooltip", function(on) GW.settings.tooltip = on end)
    w.tip:SetPoint("TOPLEFT", w.over, "BOTTOMLEFT", 0, -8)
    w.mm = Kit.Check(A, "Show the minimap button", function(on)
        GW.settings.minimap.hide = not on; if UI.UpdateMinimap then UI:UpdateMinimap() end
    end)
    w.mm:SetPoint("TOPLEFT", w.tip, "BOTTOMLEFT", 0, -8)
    w.men = Kit.Check(A, "Play a sound when someone mentions me in guild chat", function(on) GW.Chat.Mentions:Settings().sound = on end)
    w.men:SetPoint("TOPLEFT", w.mm, "BOTTOMLEFT", 0, -8)
    w.dig = Kit.Check(A, "Show what's new when I log in", function(on) GW.settings.digestOff = (not on) or nil end)
    w.dig:SetPoint("TOPLEFT", w.men, "BOTTOMLEFT", 0, -8)

    w.bdLabel = Kit.Text(A, 12, C.text); w.bdLabel:SetText("Birthday (month, day)")
    w.bdLabel:SetPoint("TOPLEFT", 0, 0)
    w.month = Kit.Box(A, 44, 24, { numeric = true, max = 2, placeholder = "MM" })
    w.month:SetPoint("TOPLEFT", w.bdLabel, "BOTTOMLEFT", 0, -6)
    w.day = Kit.Box(A, 44, 24, { numeric = true, max = 2, placeholder = "DD" })
    w.day:SetPoint("LEFT", w.month, "RIGHT", 6, 0)
    w.dcLabel = Kit.Text(A, 12, C.text); w.dcLabel:SetText("Discord name")
    w.dcLabel:SetPoint("TOPLEFT", w.month, "BOTTOMLEFT", 0, -14)
    w.discord = Kit.Box(A, 240, 24, { max = 37, placeholder = "your Discord username" })
    w.discord:SetPoint("TOPLEFT", w.dcLabel, "BOTTOMLEFT", 0, -6)
    local _, myClass = UnitClass("player")
    local Ch = GW.Character
    w.msLabel = Kit.Text(A, 12, C.text); w.msLabel:SetText("Main spec and role")
    w.msLabel:SetPoint("TOPLEFT", w.discord, "BOTTOMLEFT", 0, -14)
    w.ms = Kit.Dropdown(A, 190, 24, Ch.SpecChoices(myClass, { "-", "From talents" }), function(id) Ch:SetMyMain(id ~= "-" and id or nil) end)
    w.ms:SetPoint("TOPLEFT", w.msLabel, "BOTTOMLEFT", 0, -6)
    w.osLabel = Kit.Text(A, 12, C.text); w.osLabel:SetText("Off spec and role")
    w.osLabel:SetPoint("LEFT", w.msLabel, "LEFT", 210, 0)
    w.os = Kit.Dropdown(A, 190, 24, Ch.SpecChoices(myClass, { "-", "None" }), function(id) Ch:SetMyOff(id ~= "-" and id or nil) end)
    w.os:SetPoint("LEFT", w.ms, "RIGHT", 20, 0)
    w.err = Kit.Text(A, 11, C.bad)
    w.err:SetPoint("TOPLEFT", w.ms, "BOTTOMLEFT", 0, -8)
    w.tzLabel = Kit.Text(A, 12, C.text); w.tzLabel:SetText("Timezone")
    w.tzLabel:SetPoint("LEFT", w.bdLabel, "LEFT", 210, 0)
    w.tzDown = Kit.Button(A, "-", 24, 24, "ghost")
    w.tzDown:SetPoint("TOPLEFT", w.tzLabel, "BOTTOMLEFT", 0, -6)
    w.tzText = Kit.Text(A, 12, C.text, { justify = "CENTER" })
    w.tzText:SetPoint("LEFT", w.tzDown, "RIGHT", 4, 0)
    w.tzText:SetWidth(90)
    w.tzUp = Kit.Button(A, "+", 24, 24, "ghost")
    w.tzUp:SetPoint("LEFT", w.tzText, "RIGHT", 4, 0)
    w.tzAuto = Kit.Button(A, "From my clock", 100, 24, "flat")
    w.tzAuto:SetPoint("LEFT", w.tzUp, "RIGHT", 8, 0)
    w.tzHint = Kit.Text(A, 10, C.faint)
    w.tzHint:SetPoint("TOPLEFT", w.tzDown, "BOTTOMLEFT", 0, -16)
    local function tzPaint()
        local q = Ch.MyTz()
        w.tzText:SetText(Ch.TzText and Ch.TzText(q) or Ch.UtcText(q) or "")
        w.tzHint:SetText((GW.settings.tz and "Set by hand" or "From your clock") .. (Ch.LocalTimeText and (", " .. (Ch.LocalTimeText(q) or "")) or ""))
    end
    f.tzPaint = tzPaint
    local function tzStep(d)
        GW.settings.tz = math.max(-48, math.min(56, (Ch.MyTz() or 0) + d))
        Ch:PublishMine(); tzPaint()
    end
    w.tzDown:SetScript("OnClick", function() tzStep(-2) end)
    w.tzUp:SetScript("OnClick", function() tzStep(2) end)
    w.tzAuto:SetScript("OnClick", function() GW.settings.tz = nil; Ch:PublishMine(); tzPaint() end)

    w.profs = Kit.Text(A, 12, C.text, { wrap = true })
    w.profs:SetPoint("TOPLEFT", 0, 0)
    w.profs:SetPoint("RIGHT", 0, 0)
    w.profs:SetJustifyV("TOP")
    w.profs:SetSpacing(4)

    w.remind = Kit.Check(A, "Remind me to post the guild's recruitment ad", function(on)
        GW.settings.recruitRemind = on; GW.Notices:Schedule()
    end)
    w.remind:SetPoint("TOPLEFT", 0, 0)
    w.help = Kit.Check(A, "Show me a welcome popup when someone joins", function(on) GW.settings.welcomeHelp = on end)
    w.help:SetPoint("TOPLEFT", w.remind, "BOTTOMLEFT", 0, -8)
    w.openRec = Kit.Button(A, "Write the ad (Guild > Recruit)", 210, 24, "ghost")
    w.openRec:SetPoint("TOPLEFT", w.help, "BOTTOMLEFT", 0, -16)
    w.openRec:SetScript("OnClick", function() UI:Open("guild", { mode = "recruit" }) end)
    w.openWel = Kit.Button(A, "Write welcomes (Guild > Welcome)", 230, 24, "ghost")
    w.openWel:SetPoint("LEFT", w.openRec, "RIGHT", 8, 0)
    w.openWel:SetScript("OnClick", function() UI:Open("guild", { mode = "welcome" }) end)
    w.offCall = Kit.Check(A, "Ping me when guild chat asks for an officer", function(on) GW.Chat.Mentions:Settings().officerCall = on end)
    w.offCall:SetPoint("TOPLEFT", w.help, "BOTTOMLEFT", 0, -8)
    w.openRec:ClearAllPoints()
    w.openRec:SetPoint("TOPLEFT", w.offCall, "BOTTOMLEFT", 0, -16)

    w.rules = Kit.Text(A, 12, C.text, { wrap = true })
    w.rules:SetPoint("TOPLEFT", 0, 0)
    w.rules:SetPoint("RIGHT", 0, 0)
    w.rules:SetJustifyV("TOP")
    w.openSet = Kit.Button(A, "Open the guild's settings (Bank > Settings)", 280, 24, "ghost")
    w.openSet:SetPoint("TOPLEFT", w.rules, "BOTTOMLEFT", 0, -14)
    w.openSet:SetScript("OnClick", function() UI:Open("bank", { mode = "settings" }) end)

    w.openNow = Kit.Button(A, "Open Guild Workshop", 160, 24, "ghost")
    w.openNow:SetPoint("TOPLEFT", 0, 0)
    w.openNow:SetScript("OnClick", function() UI:Open("guild", { mode = "roster" }) end)
    w.tour = Kit.Button(A, "Show me around", 150, 24, "primary")
    w.tour:SetPoint("LEFT", w.openNow, "RIGHT", 8, 0)
    w.tour:SetScript("OnClick", function() Setup:Finish(); if GW.Tour then GW.Tour:Start() end end)

    local acc = 0
    f:SetScript("OnUpdate", function(_, el)
        acc = acc + el
        if acc < 1 then return end
        acc = 0
        if steps and steps[at] == "profs" then Setup:PaintProfs() end
    end)

    f.back:SetScript("OnClick", function() at = math.max(1, at - 1); Setup:Paint() end)
    f.next:SetScript("OnClick", function()
        local id = steps[at]
        if id == "profile" then
            local mm, dd = w.month:GetText(), w.day:GetText()
            local bd = ""
            if mm ~= "" or dd ~= "" then
                bd = GW.Profiles.Birthday(mm, dd)
                if not bd then w.err:SetText("That isn't a valid date."); return end
            end
            local old = GW.Profiles:Get(GW.Roster:OwnKey())
            if bd ~= "" or w.discord:GetText() ~= "" or old then
                local ok, why = GW.Profiles:SetMine(bd, w.discord:GetText())
                if not ok then w.err:SetText(why or ""); return end
            end
            w.err:SetText("")
        end
        if id == "alt" then w.err:SetText("") end
        if id == "done" then return Setup:Finish() end
        at = at + 1
        Setup:Paint()
    end)
    return f
end

local SHOW = {
    start = { "over", "tip", "mm", "men", "dig" },
    profile = { "bdLabel", "month", "day", "dcLabel", "discord", "msLabel", "ms", "osLabel", "os", "err",
        "tzLabel", "tzDown", "tzText", "tzUp", "tzAuto", "tzHint" },
    alt = { "msLabel", "ms", "osLabel", "os" },
    profs = { "profs" },
    officer = { "remind", "help", "offCall", "openRec", "openWel" },
    gm = { "rules", "openSet" },
    done = { "openNow", "tour" },
}

function Setup:PaintProfs()
    local w = frame and frame.w
    if not w then return end
    local lines = GW.Scanner and GW.Scanner:MyLines() or {}
    if #lines == 0 then
        w.profs:SetText("|cff" .. Kit.Hex(C.dim) .. "This character has no professions yet. When it learns one, open that profession's window once so the guild can see what you craft.|r")
        return
    end
    local out = {}
    for _, l in ipairs(lines) do
        local state
        if l.noWindow then state = "|cff" .. Kit.Hex(C.dim) .. "nothing to open|r"
        elseif l.read then state = "|cff" .. Kit.Hex(C.good) .. "recipes shared|r"
        else state = "|cff" .. Kit.Hex(C.warn) .. "open its window once|r" end
        out[#out + 1] = string.format("%s  |cff%s%d/%d|r   %s", l.name, Kit.Hex(C.faint), l.rank or 0, l.max or 0, state)
    end
    w.profs:SetText(table.concat(out, "\n"))
end

function Setup:Paint()
    local f = frame
    local id = steps[at]
    local on = {}
    for _, k in ipairs(SHOW[id] or {}) do on[k] = true end
    for k, wdg in pairs(f.w) do wdg:SetShown(on[k] or false) end
    f.stepText:SetText(string.format("Step %d of %d", at, #steps))
    f.back:SetShown(at > 1)
    f.next:SetLabel(id == "done" and "Finish" or "Next")
    local w = f.w
    if id == "start" then
        f.title:SetText("Welcome to Guild Workshop")
        f.body:SetText("See who in the guild crafts what, place craft orders, browse the guild bank, and keep up with the roster and guild chat, all synced with your guildmates. First, a few choices. You can change any of them later in Guild > Profile.")
        w.over:SetChecked(GW.settings.replaceGuild)
        w.tip:SetChecked(GW.settings.tooltip)
        w.mm:SetChecked(not GW.settings.minimap.hide)
        w.men:SetChecked(GW.Chat.Mentions:Settings().sound)
        w.dig:SetChecked(not GW.settings.digestOff)
    elseif id == "profile" then
        f.title:SetText("Your profile")
        f.body:SetText("If you like, share your birthday and Discord name with the guild. Only the month and day are kept, and you can leave both empty. Then tell the guild what you play: your main spec comes from your talents unless you choose one.")
        local p = GW.Profiles:Get(GW.Roster:OwnKey())
        local bd = p and p.bd or ""
        w.month:SetText(bd ~= "" and bd:sub(1, 2) or "")
        w.day:SetText(bd ~= "" and bd:sub(3, 4) or "")
        w.discord:SetText(p and p.dc or "")
        w.msLabel:ClearAllPoints(); w.msLabel:SetPoint("TOPLEFT", w.discord, "BOTTOMLEFT", 0, -14)
        w.ms:SetValue(GW.Character.MyMain() or "-")
        w.os:SetValue(GW.Character.MyOff() or "-")
        f.tzPaint()
    elseif id == "alt" then
        f.title:SetText("A new character")
        f.body:SetText("You've already set up Guild Workshop on another character, so your settings, birthday, Discord name and timezone carry over. Just tell the guild what this character plays: its main spec comes from its talents unless you choose one. It links to your main automatically.")
        w.msLabel:ClearAllPoints(); w.msLabel:SetPoint("TOPLEFT", 0, 0)
        w.ms:SetValue(GW.Character.MyMain() or "-")
        w.os:SetValue(GW.Character.MyOff() or "-")
    elseif id == "profs" then
        f.title:SetText("Your professions")
        f.body:SetText("Your guildmates can see what you craft once Workshop has read each profession. Open each profession's window once, from your spellbook or its button. This list updates as you go.")
        self:PaintProfs()
    elseif id == "officer" then
        f.title:SetText("For officers")
        f.body:SetText("Your rank counts as an officer in Guild Workshop. Officers share the guild's recruitment ads and welcome lines, and any officer can edit them. When someone joins, every officer online gets a popup to welcome them. The game only lets addons post to chat when you click, so ads and welcomes come as a small popup with a button.")
        w.remind:SetChecked(GW.settings.recruitRemind)
        w.help:SetChecked(GW.Notices:HelpsWelcome())
        w.offCall:SetChecked(GW.Chat.Mentions:Settings().officerCall)
    elseif id == "gm" then
        f.title:SetText("For the guild master")
        f.body:SetText("Some settings belong to you alone, and every guildmate's Workshop follows them.")
        local Config = GW.GuildConfig
        local names = Config.RankNames()
        local r = Config:Get("officerRank")
        w.rules:SetText(string.format("Officers: ranks 0 to %d (%s and up).\nBank tax: %s.\nOfficers decide who fills bank requests and how many a member may have open.",
            r, names[r] or ("rank " .. r), GW.BankTax and GW.BankTax:On() and (GW.BankTax:Rate() .. "%") or "off"))
    elseif id == "done" then
        f.title:SetText("All set")
        f.body:SetText("Open Guild Workshop any time with /gw" .. (GW.settings.replaceGuild and ", the guild key (J)," or "") .. " or the minimap button. You can run this setup again from Guild > Profile or with /gw setup.\n\nNew to Workshop? \"Show me around\" walks you through every part of the window. You can also start it with /gw tour.")
    end
end

function Setup:IsOpen() return frame and frame:IsShown() or false end

function Setup:Open(short)
    if InCombatLockdown() then GW.Print("the setup opens after combat."); return end
    frame = frame or build()
    steps = stepList(short)
    at = 1
    self:Paint()
    frame:Show()
end

function Setup:Finish()
    GW.db.setupDone = GW.db.setupDone or {}
    GW.db.setupDone[charKey()] = GW.version
    if frame then frame:Hide() end
end

GW:On("LOGIN", "setup", function()
    Menu:Apply()
    C_Timer.After(10, function()
        if not IsInGuild() then return end
        local done = GW.db.setupDone and GW.db.setupDone[charKey()]
        if done or InCombatLockdown() then return end
        if not GW.Roster:OwnKey() then GW.Roster:Request() end
        C_Timer.After(2, function() Setup:Open(accountDone()) end)
    end)
end)
