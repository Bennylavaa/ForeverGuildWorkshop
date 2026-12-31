local _, ns = ...
local GW = ns.GW
local Kit = GW.Kit
local C = Kit.C
local UI = GW.UI

local Tour = {}
GW.Tour = Tour

local NOTE_W = 340

local function viewOf(id) return UI.views[id] and UI.views[id].view end
local function seg(s, id)
    if not s then return nil end
    for _, b in ipairs(s.buttons or {}) do if b.id == id then return b end end
    return nil
end
local function officer() return GW.Notices and GW.Notices:AmOfficer() end

local function part(viewId, key)
    return function()
        local v = viewOf(viewId)
        local p = v and v.tour and v.tour[key]
        if type(p) == "function" then p = p() end
        return p
    end
end
local function call(viewId, key, ...)
    local v = viewOf(viewId)
    local fn = v and v.tour and v.tour[key]
    if type(fn) == "function" then fn(...) end
end
local function content() return UI.content end
local function roster() return { "guild", { mode = "roster" } } end

local STEPS = {
    { show = roster(), target = function() return UI.tabs end,
      title = "The tabs",
      text = "Guild Workshop has four tabs: Guild, Crafting, Orders and Bank. Each tab has its own sections, and we'll go through them in that order. A tab always reopens where you left it." },

    { show = roster(), target = part("guild", "modes"),
      title = "Guild",
      text = "The Guild tab has five sections: Roster, Stats, News, Chat and Profile. Officers also get Recruit and Welcome. Let's start with the Roster." },
    { show = roster(), target = part("guild", "rbar"),
      title = "Roster > Toolbar",
      text = "\"Online only\" hides members who are offline. The tabard icon opens the game's own guild window. Card lets you choose what member cards show, and Columns what the roster shows." },
    { show = roster(), target = part("guild", "cols"),
      title = "Roster > Columns",
      text = "Choose which columns to show and in what order: level, class, spec, role, rank, last seen, professions, zone, notes, birthday, Discord, timezone, join date, missing enchants, attunements and Workshop version. Your choice is saved for your whole account." },
    { show = roster(), target = part("guild", "head"),
      title = "Roster > Column headers",
      text = "Click a header to sort by that column, and click it again to reverse the order. Drag the edge between two headers to resize a column, or double-click the edge to reset its width." },
    { show = roster(), target = part("guild", "rosterList"),
      title = "Roster > Members",
      text = "Everyone in the guild. Click a member to open their card. The search box above understands names, classes, specs, roles (\"healer\", \"offtank\"), timezones, levels (\"60\" or \"55-60\") and \"ony\" for attuned members." },
    { show = roster(), before = function() call("guild", "selectMe") end, after = function() call("guild", "unselect") end,
      target = part("guild", "card"),
      title = "Roster > Member card",
      text = "This is your own card, showing what guildmates see: rank, spec and off spec, last online, attunements, professions, birthday, Discord, timezone, join date, notes and other characters. You can whisper someone, invite them to a group or copy their name. Officers can also promote, demote, remove, edit notes and link alts to a main. Hover the Onyxia icon to see the attunement, and use the Card button to hide anything you don't want to see." },
    { show = { "guild", { mode = "stats" } }, target = part("guild", "stats_range"),
      title = "Stats > Who counts",
      text = "Stats shows the guild in numbers and graphs. Choose whose: members active in the last month, 3 months, 6 months, or everyone." },
    { show = { "guild", { mode = "stats" } }, target = part("guild", "stats_graphs"),
      title = "Stats > The graphs",
      text = "Members at a glance, classes, a level graph split by class, professions (how many know each one and the best skill), when members were last online, who joined and left in the last 30 days, and a class by level grid. Hover any bar or cell to see who is behind it. Click it to see just those members in the Roster, where a gold chip shows the filter; click the chip to show everyone again." },
    { show = { "guild", { mode = "news" } }, target = part("guild", "motd"),
      title = "News > Message of the day",
      text = "The guild's message of the day and guild information. Officers can edit it here." },
    { show = { "guild", { mode = "news" } }, target = part("guild", "bdays"),
      title = "News > Birthdays",
      text = "Birthdays today and over the next month, for members who shared theirs. On the day, one click wishes them a happy birthday in guild chat." },
    { show = { "guild", { mode = "news" } }, target = part("guild", "newsletter"),
      title = "News > Guild newsletter",
      text = "A longer message from the officers: raids, events, changes in the guild. Officers write a new issue with Write new, or change the current one with Edit. Everyone with Guild Workshop gets it, also members who were offline, and a popup tells them when there is a new or updated issue. The arrows go back through older issues. (Who joined and left is now on the Stats page.)" },
    { show = { "guild", { mode = "news" } }, target = part("guild", "polls"),
      title = "News > Polls",
      text = "Anyone can start a poll with New poll. Select a poll to vote and to see the results and who voted. The person who made it, or any officer, can close or delete it. Polls reach everyone with Workshop, even members who were offline." },
    { show = { "guild", { mode = "chat" } }, target = part("guild", "chatKinds"),
      title = "Chat > Guild and Officers",
      text = "Switch between guild chat and officer chat. Officer chat appears only if your rank can read it." },
    { show = { "guild", { mode = "chat" } }, target = part("guild", "feed"),
      title = "Chat > Messages",
      text = "The conversation as it happens. Hover or click item links to see them, and lines that mention you stand out." },
    { show = { "guild", { mode = "chat" } }, target = part("guild", "mentions"),
      title = "Chat > Mentions",
      text = "Who mentioned you recently, and which words count as a mention. You can turn on a sound for mentions in Profile." },
    { show = { "guild", { mode = "chat" } }, target = part("guild", "input"),
      title = "Chat > Write a message",
      text = "Type here to chat with the guild, or with officers, without leaving the window." },
    { show = { "guild", { mode = "profile" } }, target = part("guild", "about"),
      title = "Profile > About you",
      text = "Your birthday, Discord name, timezone, and your main and off spec with their roles. These are shared with the guild as soon as you save or choose them." },
    { show = { "guild", { mode = "profile" } }, before = function() call("guild", "profPane", "card") end,
      target = part("guild", "myCard"),
      title = "Profile > Your card",
      text = "A preview of your card as the guild sees it, plus a list of your characters. Click a character to make it your main." },
    { show = { "guild", { mode = "profile" } }, before = function() call("guild", "profPane", "settings") end,
      target = part("guild", "settings"),
      title = "Profile > Your settings",
      text = "Settings for this account: opening Workshop with the guild key, item tooltips, the minimap button, linking alts, the mention sound, the login summary, chat tags, crafting extras and officer options. You can also rerun the setup or this walkthrough from here." },
    { show = { "guild", { mode = "recruit" } }, officer = true, target = part("guild", "ads"),
      title = "Recruit > Ads (officers)",
      text = "The guild's recruitment ads, plus any of your own. They're posted in turn, and the next one up is marked." },
    { show = { "guild", { mode = "recruit" } }, officer = true, target = part("guild", "posting"),
      title = "Recruit > Posting (officers)",
      text = "Choose which ads to use, which channels to post in and how often to be reminded. The button posts the next ad, and \"Save for the guild\" shares the setup with every officer." },
    { show = { "guild", { mode = "welcome" } }, officer = true, target = part("guild", "welLines"),
      title = "Welcome > Lines (officers)",
      text = "What to say when someone joins. {name} becomes the new member's name, and {guild} the guild's." },
    { show = { "guild", { mode = "welcome" } }, officer = true, target = part("guild", "welcomes"),
      title = "Welcome > Settings (officers)",
      text = "Turn welcomes on or off, choose whose lines to use, decide whether you get a popup when someone joins, and choose who is told when someone leaves." },

    { show = { "crafts" }, target = function() return UI.subTabs and UI.subTabs.crafting end,
      title = "Crafting",
      text = "The Crafting tab has two sections: Crafts, organized by recipe, and Members, organized by person." },
    { show = { "crafts" }, target = function() return UI.rail end,
      title = "Crafting > Professions",
      text = "Select a profession to see only its recipes and crafters, and select it again to see everything. \"Online only\" hides crafters who are offline." },
    { show = { "crafts" }, target = part("crafts", "modes"),
      title = "Crafts > Guild can make / Nobody makes",
      text = "\"Guild can make\" lists recipes someone in the guild knows. \"Nobody makes\" lists recipes no one has learned yet." },
    { show = { "crafts" }, target = part("crafts", "list"),
      title = "Crafts > Recipes",
      text = "Each recipe with its profession, who can craft it (online crafters first) and how many of them are online. Shift-click a recipe to link it in chat." },
    { show = { "crafts" }, target = part("crafts", "card"),
      title = "Crafts > Recipe details",
      text = "Select a recipe to see its materials and crafters. Request craft orders it from a crafter (enchants too: the crafter puts it on in the trade window). Request materials asks the guild for what it takes, scaled to how many crafts you want. Where to learn shows who teaches it, and Shopping list saves the materials as a list in Auctionator. With Questie you can also see where materials come from, and with TSM or Auctionator what a craft earns." },
    { show = { "members" }, target = part("members", "list"),
      title = "Members > Crafters",
      text = "Every member with professions, and their skill level in each." },
    { show = { "members" }, target = part("members", "card"),
      title = "Members > Crafter details",
      text = "Select a member to see all their recipes, whisper them or request a craft." },

    { show = { "orders", { filter = "forme" } }, target = part("orders", "filters"),
      title = "Orders > Filters",
      text = "Craft orders and materials posts share this list. \"For me\" shows orders you can craft or that were sent to you, and posts asking for something you gather, make or carry. \"Mine\" shows what you placed or posted. \"All orders\" shows every craft order still running in the guild, and \"Materials\" shows every open request for materials. The number on each tab is how many are in it." },
    { show = { "orders", { filter = "forme" } }, target = part("orders", "ask"),
      title = "Orders > Ask for materials",
      text = "Post the materials you're after, like Arcanite Bars for a Thunderfury. Type a name and pick it from the list, shift-click an item, or drag one in. Guildmates who gather (Mining, Herbalism, Skinning, Fishing), make or carry them are told." },
    { show = { "orders", { filter = "forme" } }, target = part("orders", "list"),
      title = "Orders > Order list",
      text = "Each order with its item, who asked for it, who is crafting it and where it stands. A materials post says \"materials wanted\" under its items, with how much is pledged; a gold dot marks a new one you could help with." },
    { show = { "orders", { filter = "forme" } }, target = part("orders", "card"),
      title = "Orders > Order details",
      text = "Select an order to see its progress (accepted, materials, done) and what needs to happen next, whether you're the crafter or the one who asked. Select a post to pledge some of what it needs; then the trade and mail windows put your pledge in and count it as sent." },

    { show = { "bank", { mode = "items" } }, target = part("bank", "modes"),
      title = "Bank",
      text = "The Bank tab has three sections: Items, Requests and Ledger. Officers also get Settings." },
    { show = { "bank", { mode = "items" } }, target = part("bank", "sub"),
      title = "Items > Tabs and layout",
      text = "Choose a bank tab, and view it as a grid like the real bank or as a list. Contents are as of the last time someone with Workshop opened the bank." },
    { show = { "bank", { mode = "items" } }, target = part("bank", "list"),
      title = "Items > Bank contents",
      text = "Everything in the guild bank. Select an item to see where it is and what uses it, and to request some. Shift-click an item to link it in chat." },
    { show = { "bank", { mode = "requests" } }, target = part("bank", "list"),
      title = "Requests",
      text = "Ask the bank for items. Whoever the guild allows sends them and marks the request done. The filters above show running requests, your own, or all of them." },
    { show = { "bank", { mode = "ledger" } }, target = part("bank", "list"),
      title = "Ledger",
      text = "Every item and amount of gold that went in or out of the bank (filter above), plus the bank tax if the guild uses one." },
    { show = { "bank", { mode = "settings" } }, officer = true, target = part("bank", "settings"),
      title = "Settings (officers)",
      text = "Which ranks count as officers, the bank tax, and the rules for bank requests. The guild master's choices apply to everyone." },

    { show = { "crafts" }, target = function() return UI.search end,
      title = "Search",
      text = "Searches the section you're in. The box shows what it searches, and it hides in sections with nothing to search." },
    { show = nil, target = function() return UI.footer end,
      title = "Sync",
      text = "How many guildmates are syncing with you, and when you last heard from them. Everything in Workshop is shared with them as it changes. That's the end of the tour!" },
}local list, at, frame, box, shown

local function build()
    box = CreateFrame("Frame", nil, UIParent)
    Kit.Scaled(box)
    box:SetFrameStrata("FULLSCREEN_DIALOG")
    Kit.Border(box, C.accent, 1)
    box.glow = Kit.Tex(box, "BACKGROUND", C.accent, 0.08)
    box.glow:SetAllPoints()
    box:Hide()

    local f = CreateFrame("Frame", "ForeverGuildWorkshopTour", UIParent)
    f:SetWidth(NOTE_W)
    f:SetFrameStrata("TOOLTIP")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    Kit.Shadow(f)
    f.bg = Kit.Tex(f, "BACKGROUND", C.panel)
    f.bg:SetAllPoints()
    Kit.Border(f, C.accent, 0.9)
    f.count = Kit.Text(f, 10, C.faint)
    f.count:SetPoint("TOPLEFT", 14, -12)
    f.title = Kit.Text(f, 14, C.text)
    f.title:SetPoint("TOPLEFT", f.count, "BOTTOMLEFT", 0, -4)
    f.text = Kit.Text(f, 12, C.dim, { wrap = true })
    f.text:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -6)
    f.text:SetWidth(NOTE_W - 28)
    f.text:SetJustifyH("LEFT")
    f.text:SetSpacing(2)
    local close = CreateFrame("Button", nil, f)
    close:SetSize(22, 22)
    close:SetPoint("TOPRIGHT", -6, -6)
    close.x = Kit.Text(close, 15, C.dim, { justify = "CENTER" })
    close.x:SetPoint("CENTER", 0, 1)
    close.x:SetText("×")
    close:SetScript("OnEnter", function() Kit.Color(close.x, C.text) end)
    close:SetScript("OnLeave", function() Kit.Color(close.x, C.dim) end)
    close:SetScript("OnClick", function() Tour:Stop() end)
    f.next = Kit.Button(f, "Next", 80, 24, "primary")
    f.next:SetPoint("BOTTOMRIGHT", -12, 12)
    f.next:SetScript("OnClick", function() if at >= #list then Tour:Stop() else at = at + 1; Tour:Paint() end end)
    f.back = Kit.Button(f, "Back", 70, 24, "ghost")
    f.back:SetPoint("RIGHT", f.next, "LEFT", -6, 0)
    f.back:SetScript("OnClick", function() at = math.max(1, at - 1); Tour:Paint() end)
    f:Hide()
    f:SetScript("OnHide", function()
        box:Hide()
        local s = shown
        shown = nil
        if s and s.after then s.after() end
    end)
    tinsert(UISpecialFrames, "ForeverGuildWorkshopTour")
    UI.frame:HookScript("OnHide", function() if Tour:IsRunning() then Tour:Stop() end end)
    return f
end

function Tour:IsRunning() return frame and frame:IsShown() or false end

function Tour:Paint()
    local step = list[at]
    if shown and shown ~= step and shown.after then shown.after() end
    shown = step
    if step.show then UI:Open(step.show[1], step.show[2]) end
    if step.before then step.before() end
    local f = frame
    f.count:SetText(string.format("%d of %d", at, #list))
    f.title:SetText(step.title)
    f.text:SetText(step.text)
    f.back:SetShown(at > 1)
    f.next:SetLabel(at >= #list and "Done" or "Next")
    f:SetHeight(12 + 12 + 4 + 16 + 6 + math.ceil(f.text:GetStringHeight()) + 14 + 24 + 12)

    C_Timer.After(0, function()
        if list[at] ~= step then return end
        local t = step.target and step.target()
        if not (t and t:IsVisible()) then t = UI.frame end
        box:ClearAllPoints()
        box:SetPoint("TOPLEFT", t, "TOPLEFT", -3, 3)
        box:SetPoint("BOTTOMRIGHT", t, "BOTTOMRIGHT", 3, -3)
        box:Show()
        f:ClearAllPoints()
        local h, top = t:GetHeight() or 0, t:GetTop() or 0
        local wdt, right, left = t:GetWidth() or 0, t:GetRight() or 0, t:GetLeft() or 0
        local screenW = UIParent:GetWidth() or 1024
        if h > 200 and wdt < 450 then
            if right + 12 + NOTE_W <= screenW then f:SetPoint("TOPLEFT", t, "TOPRIGHT", 12, 0)
            elseif left - 12 - NOTE_W >= 0 then f:SetPoint("TOPRIGHT", t, "TOPLEFT", -12, 0)
            else f:SetPoint("CENTER", t, "CENTER", 0, 0) end
        elseif h > 200 then
            f:SetPoint("BOTTOMRIGHT", t, "BOTTOMRIGHT", -16, 16)
        elseif top < (UIParent:GetHeight() or 768) * 0.35 then
            f:SetPoint("BOTTOM", t, "TOP", 0, 12)
        else
            f:SetPoint("TOP", t, "BOTTOM", 0, -12)
        end
        f:Show()
        f:Raise()
    end)
end

function Tour:Start()
    if InCombatLockdown() then GW.Print("the walkthrough starts after combat."); return end
    UI:Open("guild", { mode = "roster" })
    frame = frame or build()
    list = {}
    for _, s in ipairs(STEPS) do
        if not s.officer or officer() then list[#list + 1] = s end
    end
    at = 1
    self:Paint()
end

function Tour:Stop()
    if shown and shown.after then shown.after() end
    shown = nil
    if frame then frame:Hide() end
    if box then box:Hide() end
    GW.db.tourSeen = GW.version
end
