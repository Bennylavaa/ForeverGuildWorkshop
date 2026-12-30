local _, ns = ...
local GW = ns.GW
local Kit = GW.Kit
local C = Kit.C
local A = GW.GuildActions

local Inv = {}
GW.Invites = Inv

Inv.DEFAULT_WORDS = "guild invite, guild inv, guild invited, guild join, guild add, ginvite, ginv, guildinvite, g invite, g inv"

local MAX_WAITING, ASK_AGAIN = 10, 120
local OPTIONS = "ForeverGuildWorkshopInviteOptions"
local waiting, lastAsk = {}, {}
local toast, options

local function wordSet(text)
    local set = {}
    for w in text:lower():gmatch("[^%s%p]+") do set[w] = true end
    return set
end

function Inv.Words()
    local s = GW.settings.inviteWords
    if type(s) ~= "string" or not s:find("[^%s%p]") then return Inv.DEFAULT_WORDS end
    return s
end

function Inv.Matches(text)
    local said = wordSet(text)
    for phrase in Inv.Words():gmatch("[^,]+") do
        local any, all = false, true
        for w in pairs(wordSet(phrase)) do
            any = true
            if not said[w] then all = false; break end
        end
        if any and all then return true end
    end
    return false
end

local function mayInvite() return IsInGuild() and A.CanInvite() end

local function candidate(name, extra)
    if GW.IsSecret(name, extra) then return nil end
    name = A.WholeName(name, extra)
    if not name or not A.CommandName(name) or GW.Roster:Resolve(name) then return nil end
    return name
end

local function words(s)
    local set = {}
    for w in s:gmatch("%S+") do set[w] = true end
    return set
end
local INVITE = words("invite inv ginvite ginv guildinvite g-invite g-inv add")
local ASKS = words("invite inv ginvite ginv guildinvite g-invite g-inv invited join")
local LEAD = words("to for my the a our his her their friend friends friend's buddy mate alt alts main char character toon brother sister wife husband"
    .. " son daughter cousin gf bf girlfriend boyfriend please pls plz guild named called name is player also new another")
local STOP = words("i im i'm id i'd ill i'll ive i've me us we you ya u ur your he he's she she's they they're him them it its it's this that these those"
    .. " an and or but so if when while as at on in into of off from with without by not no yes yeah yep hi hey heya hello yo btw"
    .. " am are was were be been being can could would will may do does did have has had get got give send let want wanted wants need needs"
    .. " ask asks asked asking says said wanna like able just still really too"
    .. " now today tonight tomorrow later soon asap again back thanks thank thx ty tyvm lol sir bro man dude question quick random"
    .. " someone somebody anyone everyone people person guy guys girl kid noob noobs members guildies here there who what where why how which"
    .. " level leveling lvl healer tank dps warrior warriors paladin paladins hunter hunters rogue rogues priest priests"
    .. " shaman shamans mage mages warlock warlocks druid druids join joining invited inviting link button sent pending declined accepted expired"
    .. " bank gold spam message works working failed invite inv ginvite ginv guildinvite g-invite g-inv add")
local OTHERS = words("friend friends buddy brother sister wife husband son daughter cousin gf bf girlfriend boyfriend alt alts")
local TAIL = words("please pls plz to into in ty tyvm thx thanks thank when asap now too also and or if")
local WANTS = words("is wants want needs need would wanted asked asks asking was says said wanna")
local ADVERB = words("also just still really")
local MAY = words("can could may let")
local MAY_DO = words("get join have come be")
local GIVE = words("give send get shoot toss throw hit")
local GIVE_WHAT = words("a an the another guild ginvite ginv inv invite")

local function pretty(w)
    return (w:gsub("^%l", string.upper):gsub("%-%l", string.upper))
end

local function split(text)
    local list = {}
    for raw in text:gmatch("%S+") do
        local w = raw:gsub("^%p+", ""):gsub("%p+$", "")
        list[#list + 1] = { w = w, low = w:lower(), ends = raw:find("[%.%?!;%)]$") ~= nil, comma = raw:find(",$") ~= nil }
    end
    return list
end

local function nameWord(x)
    return x ~= nil and not STOP[x.low] and not LEAD[x.low] and x.w:find("^[%a\128-\255][%a\128-\255'%-]+$") ~= nil
end
local function capital(x) return x.w:find("^%l") == nil end

local function nameAfter(list, at, follow)
    while list[at] and LEAD[list[at].low] and not list[at].ends do at = at + 1 end
    local run, closed = {}, false
    while nameWord(list[at]) and not closed do
        run[#run + 1] = list[at]
        closed = list[at].ends or list[at].comma
        at = at + 1
    end
    local a, b = run[1], run[2]
    if not a then return nil end
    local following = list[at]
    if follow then
        while following and (following.low == "please" or following.low == "pls" or following.low == "plz") do
            at = at + 1
            following = list[at]
        end
        if #run > 2 or not following or not follow[following.low] then return nil end
    elseif not capital(a) and (#run > 2 or not (closed or not following or TAIL[following.low])) then
        return nil
    end
    if b and not a.w:find("-", 1, true) and (#run == 2 or capital(b)) then return pretty(a.w) .. " " .. pretty(b.w) end
    return pretty(a.w)
end

local function nameBefore(list, at)
    while list[at] and ADVERB[list[at].low] do at = at - 1 end
    local b, a = list[at], list[at - 1]
    if not nameWord(b) or b.ends or b.comma then return nil end
    if nameWord(a) and not a.ends and not a.comma and not b.w:find("-", 1, true) and (capital(a) or not capital(b)) then
        return pretty(a.w) .. " " .. pretty(b.w)
    end
    return pretty(b.w)
end

function Inv.NameIn(text)
    local list = split(text)
    local lastAskAt = 0
    for i, e in ipairs(list) do if ASKS[e.low] or INVITE[e.low] then lastAskAt = i end end
    for i, e in ipairs(list) do
        if INVITE[e.low] and not e.ends and not e.comma then
            local name = nameAfter(list, i + 1)
            if name then return name end
        end
    end
    for i, e in ipairs(list) do
        local after = list[i + 1]
        if e.low == "named" or e.low == "called" or (e.low == "name" and after and after.low == "is") then
            local name = nameAfter(list, i + 1)
            if name then return name end
        end
    end
    for i, e in ipairs(list) do
        if i >= lastAskAt then break end
        local name = MAY[e.low] and nameAfter(list, i + 1, MAY_DO) or GIVE[e.low] and nameAfter(list, i + 1, GIVE_WHAT)
            or WANTS[e.low] and nameBefore(list, i - 1)
        if name then return name end
    end
    local a, b, c = list[1], list[2], list[3]
    if c and nameWord(a) and nameWord(b) and capital(a) and capital(b) and not a.ends and (c.low == "guild" or INVITE[c.low]) then
        return pretty(a.w) .. " " .. pretty(b.w)
    end
    return nil
end
local function current()
    while waiting[1] and waiting[1].name and GW.Roster:Resolve(waiting[1].name) do tremove(waiting, 1) end
    return waiting[1]
end

local function drop(entry)
    for i, e in ipairs(waiting) do
        if e == entry then tremove(waiting, i); break end
    end
    if toast then toast.box.edit:ClearFocus() end
    Inv:Paint()
end

local function buildToast()
    local f = Kit.Panel(UIParent, C.panel, C.accent)
    f:SetSize(330, 144)
    f:SetPoint("TOP", 0, -140)
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:Hide()
    Kit.Shadow(f)
    f.title = Kit.Text(f, 13, C.accent)
    f.title:SetPoint("TOPLEFT", 14, -12)
    f.title:SetPoint("RIGHT", -14, 0)
    f.title:SetWordWrap(false)
    f.said = Kit.Text(f, 11, C.dim, { wrap = true })
    f.said:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -6)
    f.said:SetPoint("RIGHT", -14, 0)
    f.said:SetHeight(28)
    f.said:SetJustifyV("TOP")
    f.box = Kit.Box(f, 302, 26, { max = 48, placeholder = "Who to invite" })
    f.box:SetPoint("BOTTOMLEFT", 14, 44)
    local function copyLine()
        local name = f.box:GetText()
        if not A.CommandName(A.WholeName(name)) then f.box.edit:SetFocus(); return end
        drop(f.entry)
        GW.SafeCall(function() A:GuildInvite(name) end)
    end
    f.box.edit:SetScript("OnEnterPressed", copyLine)
    f.copy = Kit.Button(f, "Copy invite", 110, 24, "primary")
    f.copy:SetPoint("BOTTOMLEFT", 14, 12)
    f.copy:SetScript("OnClick", copyLine)
    f.skip = Kit.Button(f, "Not now", 80, 24, "ghost")
    f.skip:SetPoint("LEFT", f.copy, "RIGHT", 8, 0)
    f.skip:SetScript("OnClick", function() drop(f.entry) end)
    f.more = Kit.Text(f, 10, C.faint, { justify = "RIGHT" })
    f.more:SetPoint("BOTTOMRIGHT", -14, 18)
    return f
end

function Inv:Paint()
    local e = current()
    if not e or (InCombatLockdown() and not (toast and toast:IsShown() and toast.entry == e)) then
        if toast then toast:Hide() end
        return
    end
    toast = toast or buildToast()
    if toast.entry ~= e then
        toast.entry = e
        toast.title:SetText(e.from .. (e.other and " asks you to invite someone" or " wants to join"))
        toast.said:SetText('"' .. e.text .. '"')
        toast.box:SetText(e.name or "")
    end
    toast.more:SetText(#waiting > 1 and ("+" .. (#waiting - 1) .. " waiting") or "")
    toast:Show()
end

function Inv:Ask(from, name, text, other)
    local id, now = GW.Norm(from) .. "/" .. GW.Norm(name or ""), GetTime()
    if lastAsk[id] and now - lastAsk[id] < ASK_AGAIN then return end
    for _, e in ipairs(waiting) do if e.id == id then return end end
    if #waiting >= MAX_WAITING then return end
    lastAsk[id] = now
    waiting[#waiting + 1] = { id = id, from = from, name = name, other = other, text = GW.CleanText(text, 120):gsub("|", "/") }
    if GW.settings.inviteSound and PlaySound and SOUNDKIT and SOUNDKIT.TELL_MESSAGE then PlaySound(SOUNDKIT.TELL_MESSAGE) end
    self:Paint()
end

function Inv:Hear(sender, text)
    local member = GW.Roster:Get(GW.Roster:Resolve(A.WholeName(sender)))
    local from = member and member.name or A.WholeName(sender)
    if not from then return end
    local said = Inv.NameIn(text)
    local named = said and candidate(said)
    if said and not named and member then return end
    if named then
        local n, f = named:lower(), from:lower()
        if n ~= f and f:sub(1, #n + 1) ~= n .. " " then self:Ask(from, named, text, true); return end
    end
    local set = wordSet(text)
    if set.add and set.bank and not (set.invite or set.inv or set.ginvite or set.ginv) then return end
    if member then
        if not (set.add and not set.join) or set.invite or set.inv then self:Ask(from, nil, text, true) end
        return
    end
    local name = candidate(sender)
    if not name then return end
    for w in pairs(set) do
        if OTHERS[w] then self:Ask(from, nil, text, true); return end
    end
    self:Ask(from, name, text)
end
GW:RegisterEvent("CHAT_MSG_WHISPER", function(_, text, sender)
    if not GW.settings.inviteAsk or GW.IsSecret(text, sender) then return end
    if type(text) ~= "string" or not Inv.Matches(text) or not mayInvite() then return end
    Inv:Hear(sender, text)
end)
GW:RegisterEvent("PLAYER_REGEN_ENABLED", function() if #waiting > 0 then Inv:Paint() end end)
GW:On("ROSTER_UPDATED", "guild-invites", function() if toast and toast:IsShown() then Inv:Paint() end end)

local function gamepadMenus()
    local input = rawget(_G, "InputUtil")
    if type(input) ~= "table" or type(input.IsGamepadUIEnabled) ~= "function" then return false end
    local ok, on = pcall(input.IsGamepadUIEnabled)
    return ok and on == true
end

local function hookChatMenu()
    local menu = rawget(_G, "Menu")
    if A.addonMayInvite or type(menu) ~= "table" or type(menu.ModifyMenu) ~= "function" then return end
    pcall(menu.ModifyMenu, "MENU_UNIT_FRIEND", function(_, root, ctx)
        if not GW.settings.inviteMenu or type(ctx) ~= "table" or gamepadMenus() or not mayInvite() then return end
        if GW.IsSecret(ctx.bnetIDAccount) or ctx.bnetIDAccount then return end
        local name = candidate(ctx.name, ctx.server)
        if name then root:CreateButton("Guild invite", function() GW.SafeCall(function() A:GuildInvite(name) end) end) end
    end)
end

GW:On("LOGIN", "guild-invites", function()
    GW.SafeCall(hookChatMenu)
end)

local ROWS = {
    { "inviteAsk", "Tell me when someone whispers for a guild invite", "For themselves or a friend. You check the name, then copy the /ginvite line." },
    { "inviteSound", "With a sound", "Plays the whisper sound when that window shows." },
    { "inviteMenu", "Guild invite when I right-click a name", "Adds it to the menu for names in chat." },
}

local function buildOptions()
    local d = Kit.Panel(UIParent, C.panel, C.accent)
    Kit.Scaled(d)
    d:SetSize(420, 304)
    d:SetPoint("CENTER", 0, 40)
    d:SetFrameStrata("DIALOG")
    d:SetToplevel(true)
    d:SetClampedToScreen(true)
    d:EnableMouse(true)
    d:SetMovable(true)
    d:RegisterForDrag("LeftButton")
    d:SetScript("OnDragStart", d.StartMoving)
    d:SetScript("OnDragStop", d.StopMovingOrSizing)
    d:Hide()
    _G[OPTIONS] = d
    tinsert(UISpecialFrames, OPTIONS)
    Kit.Shadow(d)
    local title = Kit.Text(d, 15, C.text)
    title:SetPoint("TOPLEFT", 20, -16)
    title:SetText("Guild invites")
    local intro = Kit.Text(d, 11, C.dim)
    intro:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)
    intro:SetText("For ranks that can invite. The game makes you send the line yourself.")

    d.checks = {}
    local y = -66
    for _, row in ipairs(ROWS) do
        local id = row[1]
        local check = Kit.Check(d, row[2], function(on) GW.settings[id] = on and true or false end)
        check:SetPoint("TOPLEFT", 20, y)
        local desc = Kit.Text(d, 10, C.faint)
        desc:SetPoint("TOPLEFT", check, "BOTTOMLEFT", 21, 0)
        desc:SetText(row[3])
        d.checks[id] = check
        y = y - 40
    end

    local words = Kit.Text(d, 12, C.text)
    words:SetPoint("TOPLEFT", 20, y - 4)
    words:SetText("Words to listen for")
    d.words = Kit.Box(d, 380, 26, { max = 240 })
    d.words:SetPoint("TOPLEFT", words, "BOTTOMLEFT", 0, -6)
    d.words.edit:HookScript("OnEditFocusLost", function()
        local typed = strtrim(d.words:GetText())
        GW.settings.inviteWords = typed ~= Inv.DEFAULT_WORDS and typed or nil
        d.words:SetText(Inv.Words())
    end)
    local hint = Kit.Text(d, 10, C.faint)
    hint:SetPoint("TOPLEFT", d.words, "BOTTOMLEFT", 0, -5)
    hint:SetText("Separate with commas. Every word in a phrase has to be in the whisper.")

    local try = Kit.Button(d, "Try it", 80, 24, "ghost")
    try:SetPoint("BOTTOMLEFT", 20, 14)
    try.tip = "Shows two examples with made-up names."
    try:SetScript("OnClick", function()
        wipe(lastAsk)
        Inv:Ask("Test Player", "Test Player", "hey, can I get a guild invite?")
        Inv:Ask("Guild Mate", "Bob Smith", "can you guild invite Bob Smith please?", true)
    end)
    local done = Kit.Button(d, "Close", 80, 24, "ghost")
    done:SetPoint("BOTTOMRIGHT", -20, 14)
    done:SetScript("OnClick", function() d.words.edit:ClearFocus(); d:Hide() end)
    return d
end

function Inv:Open()
    options = options or buildOptions()
    if options:IsShown() then options:Hide(); return end
    for id, check in pairs(options.checks) do check:SetChecked(GW.settings[id]) end
    options.words:SetText(Inv.Words())
    options:Show()
    options:Raise()
end
