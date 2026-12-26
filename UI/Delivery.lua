local _, ns = ...
local GW = ns.GW
local Kit = GW.Kit
local C = Kit.C
local Data = GW.Data
local Orders = GW.Orders

local Delivery = {}
GW.Delivery = Delivery

local Cn = C_Container or {}
local function bagIDs()
    local out = {}
    for b = 0, (NUM_BAG_SLOTS or 4) do out[#out + 1] = b end
    if Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag then out[#out + 1] = Enum.BagIndex.ReagentBag end
    return out
end
local function numSlots(bag)
    local f = Cn.GetContainerNumSlots or GetContainerNumSlots
    return f and f(bag) or 0
end
local function slotInfo(bag, slot)
    if Cn.GetContainerItemInfo then return Cn.GetContainerItemInfo(bag, slot) end
    if GetContainerItemInfo then
        local icon, count, locked, _, _, _, _, _, _, id = GetContainerItemInfo(bag, slot)
        if icon then return { stackCount = count, isLocked = locked, itemID = id } end
    end
end
local pickup = Cn.PickupContainerItem or PickupContainerItem
local splitItem = Cn.SplitContainerItem or SplitContainerItem

local function putItems(wants, slots, drop)
    if CursorHasItem and CursorHasItem() then ClearCursor() end
    local missing, nextSlot, full = {}, 1, false
    for _, w in ipairs(wants) do
        local left = w.need
        for _, bag in ipairs(bagIDs()) do
            for slot = 1, numSlots(bag) do
                if left <= 0 then break end
                local info = slotInfo(bag, slot)
                if info and info.itemID == w.itemID and not info.isLocked then
                    local target = slots[nextSlot]
                    if not target then full = true break end
                    local count = tonumber(info.stackCount) or 1
                    if count <= left then
                        pickup(bag, slot)
                        left = left - count
                    else
                        splitItem(bag, slot, left)
                        left = 0
                    end
                    drop(target)
                    if CursorHasItem and CursorHasItem() then ClearCursor() end
                    nextSlot = nextSlot + 1
                end
            end
            if left <= 0 or full then break end
        end
        if left > 0 then missing[#missing + 1] = { itemID = w.itemID, left = left } end
    end
    return missing, full
end

local function missingText(missing, full)
    if full then return "Not enough free slots for everything." end
    if #missing == 0 then return nil end
    local parts = {}
    for _, m in ipairs(missing) do parts[#parts + 1] = m.left .. " " .. (Data.ItemName(m.itemID) or ("item " .. m.itemID)) end
    return "Missing from your bags: " .. table.concat(parts, ", ")
end

function Delivery:OrdersWith(partner)
    local out = {}
    local m = GW.Roster:OwnKey()
    if not (partner and m) then return out end
    for _, o in pairs(Orders.Store() or {}) do
        local st = Orders.StateOf(o)
        if st == "accepted" or st == "mats" then
            local role = (o.who == m and o.cr == partner and "author") or (o.cr == m and o.who == partner and "crafter")
            if role then out[#out + 1] = { o = o, role = role } end
        end
    end
    table.sort(out, function(a, b)
        if (a.o.ts or 0) ~= (b.o.ts or 0) then return (a.o.ts or 0) < (b.o.ts or 0) end
        return a.o.id < b.o.id
    end)
    for _, x in ipairs(GW.Wanted and GW.Wanted:MyOwed(partner) or {}) do
        out[#out + 1] = { o = Delivery.WantedRow(x), role = "giver" }
    end
    return out
end

function Delivery.WantedRow(x)
    local n = 0
    for _, e in ipairs(x.owed) do n = n + e.need end
    return { id = "w:" .. x.p.id, item = x.owed[1].itemID, n = n, who = x.p.who, ts = x.p.ts, wanted = x.p, owed = x.owed }
end
local function owedText(owed)
    local parts = {}
    for _, e in ipairs(owed) do parts[#parts + 1] = Orders.ItemText(e.itemID) .. " x" .. e.need end
    return table.concat(parts, ", ")
end

function Delivery:ToHand(o, role)
    if role == "giver" then return o.owed or {}, 0 end
    if role == "author" then
        local tip = ((o.tip or 0) > 0 and not o.paid) and o.tip or 0
        if o.mode == "mats" and o.st == "accepted" then
            local out, crafts = {}, Orders:Crafts(o)
            for _, r in ipairs(Orders:Reagents(o.item, o)) do out[#out + 1] = { itemID = r.itemID, need = r.count * crafts } end
            return out, tip
        end
        return {}, tip
    end
    if Orders.IsEnchant(o.item) then return {}, 0 end
    return { { itemID = o.item, need = o.n } }, 0
end

local function moneyText(c)
    if not c or c <= 0 then return nil end
    return (GetCoinTextureString and GetCoinTextureString(c)) or (math.floor(c / 10000) .. "g")
end

local function owesText(o, role)
    local wants, tip = Delivery:ToHand(o, role)
    local parts = {}
    if role == "giver" then
        return "You hand over what you pledged: " .. owedText(o.owed or {})
    elseif role == "crafter" and Orders.IsEnchant(o.item) then
        return "They put the item in \"Will not be traded\"; you cast " .. Orders.ItemText(o.item) .. " on it"
    elseif role == "author" and Orders.IsEnchant(o.item) and #wants == 0 and tip == 0 then
        return "Put the item to enchant in \"Will not be traded\""
    elseif role == "crafter" then
        parts[#parts + 1] = "the crafted " .. Orders.ItemText(o.item) .. (o.n > 1 and (" x" .. o.n) or "")
    elseif #wants > 0 then
        parts[#parts + 1] = "the materials"
    end
    if tip > 0 then parts[#parts + 1] = moneyText(tip) .. " tip" end
    if #parts == 0 then return nil end
    return "You hand over " .. table.concat(parts, " and ")
end

local function makeBar(name)
    local bar = CreateFrame("Frame", name, UIParent)
    bar:SetFrameStrata("HIGH")
    bar:Hide()
    Kit.Shadow(bar)
    bar.bg = Kit.Tex(bar, "BACKGROUND", C.panel)
    bar.bg:SetAllPoints()
    Kit.Border(bar, { 0, 0, 0, 1 })
    local a = Kit.Tex(bar, "ARTWORK", C.accent, 0.8)
    a:SetWidth(2)
    a:SetPoint("TOPLEFT", 1, -1)
    a:SetPoint("BOTTOMLEFT", 1, 1)
    bar.head = Kit.Heading(bar, "Guild Workshop · craft order")
    bar.head:SetPoint("TOPLEFT", 12, -8)
    return bar
end

local trade
local tradeBar

local function tradeOrder()
    local list = Delivery:OrdersWith(trade and trade.partner)
    for _, x in ipairs(list) do
        if x.o.id == (trade and trade.pick) then return x, list end
    end
    return list[1], list
end

local function buildTradeBar()
    local bar = makeBar("ForeverGuildWorkshopTradeBar")
    bar:SetHeight(78)
    bar.icon = Kit.Icon(bar, 34)
    bar.icon:SetPoint("TOPLEFT", 12, -26)
    bar.text = Kit.Text(bar, 12, C.text)
    bar.text:SetPoint("TOPLEFT", bar.icon, "TOPRIGHT", 10, -1)
    bar.sub = Kit.Text(bar, 11, C.dim, { wrap = true })
    bar.sub:SetPoint("TOPLEFT", bar.text, "BOTTOMLEFT", 0, -3)
    bar.put = Kit.Button(bar, "Put in trade", 110, 26, "primary")
    bar.put:SetPoint("RIGHT", -10, -8)
    bar.nextB = Kit.Button(bar, "Next order", 84, 22, "flat")
    bar.nextB:SetPoint("TOPRIGHT", -8, -4)
    bar.nextB:SetScript("OnClick", function()
        local cur, list = tradeOrder()
        for i, x in ipairs(list) do
            if cur and x.o.id == cur.o.id then
                trade.pick = list[i % #list + 1].o.id
                break
            end
        end
        Delivery:PaintTrade()
    end)
    bar.put:SetScript("OnClick", function()
        local x = tradeOrder()
        if not x then return end
        trade.pick = x.o.id
        local wants, tip = Delivery:ToHand(x.o, x.role)
        local slots = {}
        for i = 1, 6 do
            if not (GetTradePlayerItemLink and GetTradePlayerItemLink(i)) then slots[#slots + 1] = i end
        end
        local missing, full = putItems(wants, slots, function(slot) ClickTradeButton(slot) end)
        if tip > 0 then
            if TradePlayerInputMoneyFrame and MoneyInputFrame_SetCopper then
                MoneyInputFrame_SetCopper(TradePlayerInputMoneyFrame, tip)
            end
            if SetTradeMoney then pcall(SetTradeMoney, tip) end
            trade.tipPut = true
        end
        local warn = missingText(missing, full)
        bar.sub:SetText(warn and ("|cffe85c52" .. warn .. "|r") or "In the trade. Accept when you're both ready.")
    end)
    return bar
end

function Delivery:PaintTrade()
    local x, list = tradeOrder()
    if not (x and TradeFrame and TradeFrame:IsShown()) then
        if tradeBar then tradeBar:Hide() end
        return
    end
    tradeBar = tradeBar or buildTradeBar()
    local bar = tradeBar
    bar:ClearAllPoints()
    bar:SetPoint("TOPLEFT", TradeFrame, "BOTTOMLEFT", 0, -4)
    bar:SetPoint("TOPRIGHT", TradeFrame, "BOTTOMRIGHT", 0, -4)
    local w = TradeFrame:GetWidth() or 340
    bar.text:SetWidth(w - 180)
    bar.sub:SetWidth(w - 180)
    local o = x.o
    bar.icon:SetIcon(Data.ItemIcon(o.item))
    bar.icon:SetQuality(Data.ItemQuality(o.item))
    if x.role == "giver" then
        bar.text:SetText("Materials " .. Orders.NameOf(o.who) .. " is looking for")
    else
        bar.text:SetText((x.role == "author" and "Your order: " or "Order from " .. Orders.NameOf(o.who) .. ": ")
            .. Orders.ItemText(o.item) .. (o.n > 1 and (" x" .. o.n) or ""))
    end
    local owes = owesText(o, x.role)
    bar.sub:SetText(owes or "Nothing to hand over for this one.")
    local wants, tip = Delivery:ToHand(o, x.role)
    bar.put:SetShown(owes ~= nil and (#wants > 0 or tip > 0))
    bar.nextB:SetShown(#list > 1)
    bar.head:SetText(#list > 1 and string.format("GUILD WORKSHOP · %d ORDERS WITH THEM", #list) or "GUILD WORKSHOP · CRAFT ORDER")
    bar:Show()
end

local function enchantOn(link, info, slot)
    if not (link and link(slot)) then return false end
    if not info then return true end
    local v = { select(5, info(slot)) }
    for i = 1, 3 do
        if GW.IsSecret(v[i]) then return true end
        if type(v[i]) == "string" and v[i] ~= "" then return true end
    end
    return false
end

local function snapshotTrade()
    if not trade then return end
    trade.mine, trade.theirs, trade.gave = {}, {}, {}
    for i = 1, 6 do
        local a = GetTradePlayerItemLink and GetTradePlayerItemLink(i)
        local id = a and tonumber(a:match("item:(%d+)"))
        if id then
            local n = GetTradePlayerItemInfo and select(3, GetTradePlayerItemInfo(i))
            trade.gave[id] = (trade.gave[id] or 0) + (tonumber(n) or 1)
        end
        local b = GetTradeTargetItemLink and GetTradeTargetItemLink(i)
        if a then trade.mine[#trade.mine + 1] = a end
        if b then trade.theirs[#trade.theirs + 1] = b end
    end
    trade.money = GetPlayerTradeMoney and GetPlayerTradeMoney() or 0
    local slot = TRADE_ENCHANT_SLOT or 7
    trade.myEnchant = enchantOn(GetTradePlayerItemLink, GetTradePlayerItemInfo, slot)
    trade.theirEnchant = enchantOn(GetTradeTargetItemLink, GetTradeTargetItemInfo, slot)
    trade.theirSlot = (GetTradeTargetItemLink and GetTradeTargetItemLink(slot)) ~= nil
end

local function idOf(link) return type(link) == "string" and tonumber(link:match("item:(%d+)")) or nil end

local function tradeDone(t)
    if GW.BankRequests then
        local gave = {}
        for _, l in ipairs(t.mine or {}) do
            local id = idOf(l)
            if id then gave[id] = true end
        end
        GW.SafeCall(GW.BankRequests.OnTrade, GW.BankRequests, t.partner, gave)
    end
    if GW.Wanted and t.gave and next(t.gave) then
        local gave = {}
        for id, n in pairs(t.gave) do gave[id] = n end
        GW.SafeCall(GW.Wanted.OnTrade, GW.Wanted, t.partner, gave)
    end
    local list = Delivery:OrdersWith(t.partner)
    if #list == 0 then return end
    local cast, castFits = t.cast or {}, false
    for _, x in ipairs(list) do
        local ench = x.role == "crafter" and Data.Enchant(x.o.item)
        if ench and cast[ench] then castFits = true end
    end
    local function effect(o, role)
        if role == "giver" then return nil end
        local reagent = {}
        for _, r in ipairs(Orders:Reagents(o.item, o)) do reagent[r.itemID] = true end
        local gaveRg, gotRg, gaveItem, gotItem = false, false, false, false
        for _, l in ipairs(t.mine or {}) do
            local id = idOf(l)
            if id and reagent[id] then gaveRg = true end
            if id == o.item then gaveItem = true end
        end
        for _, l in ipairs(t.theirs or {}) do
            local id = idOf(l)
            if id and reagent[id] then gotRg = true end
            if id == o.item then gotItem = true end
        end
        local matsStep = o.st == "accepted" and o.mode == "mats"
        local ench = Data.Enchant(o.item)
        if ench then
            if role == "author" and t.myEnchant then return "done" end
            if role == "crafter" then
                if castFits then
                    if cast[ench] and t.theirSlot then return "done" end
                elseif t.theirEnchant then
                    return "done"
                end
            end
        end
        if role == "author" then
            if gotItem then return "done" end
            if gaveRg and matsStep then return "mats" end
        else
            if gaveItem then return "done" end
            if gotRg and matsStep then return "mats" end
        end
    end
    local chosen, act
    for _, x in ipairs(list) do
        if x.o.id == t.pick then chosen, act = x, effect(x.o, x.role) end
    end
    if not act then
        chosen = nil
        for _, x in ipairs(list) do
            local a = effect(x.o, x.role)
            if a then chosen, act = x, a break end
        end
    end
    local tipFor = t.pick or (#list == 1 and list[1].o.id) or (chosen and chosen.o.id)
    if (t.money or 0) > 0 then
        for _, x in ipairs(list) do
            if x.role == "author" and x.o.id == tipFor and (x.o.tip or 0) > 0 then Orders:MarkPaid(x.o.id) end
        end
    end
    if chosen and act then
        Orders:Act(chosen.o.id, act)
        GW.Print(string.format("order for %s: %s.", Orders.ItemText(chosen.o.item),
            act == "done" and "done" or "materials delivered"))
    end
end

local function isTradeComplete(a, b)
    local msg = ERR_TRADE_COMPLETE
    if msg and (a == msg or b == msg) then return true end
    return LE_GAME_ERR_TRADE_COMPLETE ~= nil and a == LE_GAME_ERR_TRADE_COMPLETE
end

GW:RegisterEvent("TRADE_SHOW", function()
    local name, extra = UnitName("NPC")
    if GW.IsSecret(name, extra) then name = nil end
    local partner = name and GW.Roster:Resolve(name)
    if name and not partner and type(extra) == "string" and extra ~= "" then partner = GW.Roster:Resolve(name .. " " .. extra) end
    trade = { partner = partner, mine = {}, theirs = {}, money = 0, cast = {} }
    C_Timer.After(0.1, function() Delivery:PaintTrade() end)
end)
GW:RegisterEvent("TRADE_CLOSED", function() if tradeBar then tradeBar:Hide() end end)
for _, ev in ipairs({ "TRADE_PLAYER_ITEM_CHANGED", "TRADE_TARGET_ITEM_CHANGED", "TRADE_ACCEPT_UPDATE", "TRADE_MONEY_CHANGED" }) do
    GW:RegisterEvent(ev, snapshotTrade)
end
GW:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED", function(_, unit, _, spell)
    if not trade or GW.IsSecret(unit, spell) or unit ~= "player" or not spell then return end
    if TradeFrame and TradeFrame:IsShown() then trade.cast[spell] = true end
end)
GW:RegisterEvent("UI_INFO_MESSAGE", function(_, a, b)
    if trade and isTradeComplete(a, b) then
        local t = trade
        trade = nil
        if t.partner then GW.SafeCall(tradeDone, t) end
    end
end)

local mailBar, mailPending, lastSend
local MAX_MAIL_ROWS = 3

function Delivery:MailRows()
    local m, rows = GW.Roster:OwnKey(), {}
    for _, o in pairs(Orders.Store() or {}) do
        local st = Orders.StateOf(o)
        if o.who == m and st == "accepted" and o.mode == "mats" then
            rows[#rows + 1] = { o = o, role = "author", act = "mats" }
        elseif o.who == m and st == "done" and (o.tip or 0) > 0 and not o.paid and o.cr then
            rows[#rows + 1] = { o = o, role = "author", act = "tip" }
        elseif o.cr == m and (st == "mats" or (st == "accepted" and o.mode == "own")) and not Orders.IsEnchant(o.item) then
            rows[#rows + 1] = { o = o, role = "crafter", act = "done" }
        end
    end
    for _, x in ipairs(GW.Wanted and GW.Wanted:MyOwed() or {}) do
        rows[#rows + 1] = { o = Delivery.WantedRow(x), role = "giver", act = "wanted" }
    end
    for _, r in ipairs(GW.BankRequests and GW.BankRequests:MyClaims() or {}) do
        if Orders.ItemCount(r.item) > 0 then rows[#rows + 1] = { o = r, role = "crafter", act = "bank" } end
    end
    table.sort(rows, function(a, b) return (a.o.ts or 0) < (b.o.ts or 0) end)
    return rows
end

local function mailName(key)
    local m = GW.Roster:Get(key)
    if not m then return key end
    if key:find(" ", 1, true) then return m.name end
    local realm = key:match("%-(.+)$")
    local mine = GetNormalizedRealmName and GetNormalizedRealmName() or (GetRealmName() or ""):gsub("[%s%-]", "")
    if not realm or realm == mine then return m.name end
    return key
end

function Delivery:FillMail(row)
    local o = row.o
    if MailFrameTab2 and MailFrameTab2.Click then MailFrameTab2:Click() end
    local to = mailName(row.role == "author" and o.cr or o.who)
    local subject = (row.act == "bank" and "Guild bank: " or row.act == "wanted" and "Materials: "
        or "Craft order: ") .. (Data.ItemName(o.item) or ("item " .. o.item))
    local wants, tip = {}, 0
    if row.act == "wanted" then wants = self:ToHand(o, "giver")
    elseif row.act == "mats" then wants, tip = self:ToHand(o, "author")
    elseif row.act == "tip" then tip = o.tip or 0
    else wants = self:ToHand(o, "crafter") end
    if SendMailNameEditBox then SendMailNameEditBox:SetText(to) end
    if SendMailSubjectEditBox then SendMailSubjectEditBox:SetText(subject) end
    if tip > 0 then
        if SendMailSendMoneyButton and SendMailSendMoneyButton.Click then SendMailSendMoneyButton:Click() end
        if SendMailMoney and MoneyInputFrame_SetCopper then MoneyInputFrame_SetCopper(SendMailMoney, tip) end
    end
    local slots = {}
    for i = 1, (ATTACHMENTS_MAX_SEND or 12) do
        if not (GetSendMailItem and GetSendMailItem(i)) then slots[#slots + 1] = i end
    end
    local missing, full = putItems(wants, slots, function(slot) ClickSendMailItemButton(slot) end)
    mailPending = { id = o.id, act = row.act, tip = tip > 0, to = to, subject = subject }
    if row.act == "wanted" then
        local short = {}
        for _, m in ipairs(missing) do short[m.itemID] = (short[m.itemID] or 0) + m.left end
        local sent = {}
        for _, w in ipairs(wants) do
            local n = w.need - (short[w.itemID] or 0)
            if n > 0 then sent[#sent + 1] = { itemID = w.itemID, n = n } end
        end
        mailPending.wid, mailPending.sent = o.wanted.id, sent
    end
    lastSend = nil
    local warn = missingText(missing, full)
    if warn then GW.Print(warn) end
    return warn
end

local function buildMailBar()
    local bar = makeBar("ForeverGuildWorkshopMailBar")
    bar.rows = {}
    for i = 1, MAX_MAIL_ROWS do
        local r = CreateFrame("Frame", nil, bar)
        r:SetHeight(34)
        r:SetPoint("TOPLEFT", 10, -24 - (i - 1) * 36)
        r:SetPoint("RIGHT", bar, "RIGHT", -10, 0)
        r.icon = Kit.Icon(r, 26)
        r.icon:SetPoint("LEFT")
        r.text = Kit.Text(r, 11, C.text, { wrap = true })
        r.text:SetPoint("LEFT", r.icon, "RIGHT", 8, 0)
        r.fill = Kit.Button(r, "Fill mail", 80, 22, "primary")
        r.fill:SetPoint("RIGHT")
        bar.rows[i] = r
    end
    return bar
end

function Delivery:PaintMail()
    local rows = self:MailRows()
    if #rows == 0 or not (MailFrame and MailFrame:IsShown()) then
        if mailBar then mailBar:Hide() end
        return
    end
    mailBar = mailBar or buildMailBar()
    local bar = mailBar
    bar:ClearAllPoints()
    bar:SetPoint("TOPLEFT", MailFrame, "BOTTOMLEFT", 0, -4)
    bar:SetPoint("TOPRIGHT", MailFrame, "BOTTOMRIGHT", 0, -4)
    local n = math.min(#rows, MAX_MAIL_ROWS)
    bar:SetHeight(30 + n * 36)
    local w = MailFrame:GetWidth() or 340
    bar.head:SetText(#rows > MAX_MAIL_ROWS and string.format("GUILD WORKSHOP · %d TO MAIL", #rows)
        or "GUILD WORKSHOP · TO MAIL")
    for i, r in ipairs(bar.rows) do
        local row = rows[i]
        if row and i <= n then
            local o = row.o
            r.icon:SetIcon(Data.ItemIcon(o.item))
            r.icon:SetQuality(Data.ItemQuality(o.item))
            r.text:SetWidth(w - 140)
            local other = Orders.NameOf(row.role == "author" and o.cr or o.who)
            if row.act == "wanted" then
                r.text:SetText("Pledged: " .. owedText(o.owed) .. "  →  " .. other)
            else
                local what = (row.act == "mats" and "Materials for ") or (row.act == "tip" and "Tip for ")
                    or (row.act == "bank" and "From the guild bank: ") or "Crafted "
                r.text:SetText(what .. Orders.ItemText(o.item) .. (o.n > 1 and (" x" .. o.n) or "") .. "  →  " .. other)
            end
            r.fill:SetScript("OnClick", function() Delivery:FillMail(row) end)
            r:Show()
        else
            r:Hide()
        end
    end
    bar:Show()
end

local function onMailSent()
    local p, sent = mailPending, lastSend
    lastSend = nil
    if not p or not sent then return end
    local subj = sent.subject or ""
    local same = subj ~= "" and (p.subject:sub(1, #subj) == subj or subj:sub(1, #p.subject) == p.subject)
    if GW.Norm(sent.to) ~= GW.Norm(p.to) or not same then return end
    mailPending = nil
    if p.act == "wanted" then
        if GW.Wanted and p.wid and GW.Wanted:MarkSent(p.wid, p.sent) then
            GW.Print("pledged materials mailed and counted.")
        end
        return
    end
    if p.act == "bank" then
        local r = GW.BankRequests and GW.BankRequests:Get(p.id)
        if r and GW.BankRequests:Act(p.id, "done") then
            GW.Print(string.format("bank request for %s: mailed, done.", Orders.ItemText(r.item)))
        end
        return
    end
    local o = Orders:Get(p.id)
    if not o then return end
    if p.tip then Orders:MarkPaid(p.id) end
    if p.act == "mats" or p.act == "done" then
        Orders:Act(p.id, p.act)
        GW.Print(string.format("order for %s: %s.", Orders.ItemText(o.item), p.act == "done" and "sent, done" or "materials sent"))
    end
end

local function hookSend(to, subject) lastSend = { to = type(to) == "string" and to or "", subject = type(subject) == "string" and subject or "" } end
if type(SendMail) == "function" then hooksecurefunc("SendMail", hookSend) end
if C_Mail and type(C_Mail.SendMail) == "function" then hooksecurefunc(C_Mail, "SendMail", hookSend) end

local function samePerson(a, b)
    if not (a and b) then return false end
    if a == b then return true end
    return GW.Alts ~= nil and GW.Alts:Group(a) == GW.Alts:Group(b)
end

local function waitingOn(o, sender)
    local m, st = GW.Roster:OwnKey(), Orders.StateOf(o)
    if o.cr == m and st == "accepted" and o.mode == "mats" and samePerson(o.who, sender) then
        return Orders:Needs(o), "mats"
    end
    if o.who == m and (st == "accepted" or st == "mats") and not Orders.IsEnchant(o.item) and samePerson(o.cr, sender) then
        return { { itemID = o.item, need = o.n } }, "done"
    end
end

local touched = {}
local settle = GW.Debounce(1.5, function()
    local list = touched
    touched = {}
    for id in pairs(list) do
        local o = Orders:Get(id)
        local needs, act
        if o then needs, act = waitingOn(o, list[id]) end
        if needs and #needs > 0 then
            local all = true
            for _, w in ipairs(needs) do
                if ((o.got or {})[w.itemID] or 0) < w.need then all = false end
            end
            local what = Orders.ItemText(o.item)
            if all then
                if Orders:Act(id, act) then
                    o.got = nil
                    GW.Print(string.format("order for %s: %s.", what, act == "done" and "arrived in the mail, done" or "materials arrived in the mail"))
                end
            else
                GW.Print(string.format("order for %s: part of %s arrived. It moves on when the rest does.", what,
                    act == "done" and "it" or "the materials"))
            end
        end
    end
end)

local function received(sender, itemID, n)
    local list = {}
    for _, o in pairs(Orders.Store() or {}) do list[#list + 1] = o end
    table.sort(list, function(a, b)
        if (a.ts or 0) ~= (b.ts or 0) then return (a.ts or 0) < (b.ts or 0) end
        return a.id < b.id
    end)
    for _, o in ipairs(list) do
        for _, w in ipairs(waitingOn(o, sender) or {}) do
            if w.itemID == itemID and n > 0 then
                o.got = o.got or {}
                local take = math.min(n, w.need - (o.got[itemID] or 0))
                if take > 0 then
                    o.got[itemID] = (o.got[itemID] or 0) + take
                    n = n - take
                    touched[o.id] = sender
                end
            end
        end
    end
    if next(touched) then settle() end
end

local function watchBags(sender, itemID, n, before, tries)
    C_Timer.After(0.7, function()
        if Orders.ItemCount(itemID) >= before + n then
            received(sender, itemID, n)
        elseif tries > 1 then
            watchBags(sender, itemID, n, before, tries - 1)
        end
    end)
end

local function onTake(index, slot)
    if not (GetInboxHeaderInfo and GetInboxItem) then return end
    local _, _, from, _, _, _, _, _, _, returned = GetInboxHeaderInfo(index)
    if GW.IsSecret(from, returned) or returned then return end
    local sender = GW.Roster:Resolve(from)
    if not sender then return end
    local got = {}
    for i = slot or 1, slot or (ATTACHMENTS_MAX_RECEIVE or 16) do
        local _, id, _, count = GetInboxItem(index, i)
        if id and not GW.IsSecret(id, count) then got[id] = (got[id] or 0) + (tonumber(count) or 1) end
    end
    for id, n in pairs(got) do
        for _, o in pairs(Orders.Store() or {}) do
            local wanted = false
            for _, w in ipairs(waitingOn(o, sender) or {}) do wanted = wanted or w.itemID == id end
            if wanted then
                watchBags(sender, id, n, Orders.ItemCount(id), 8)
                break
            end
        end
    end
end
if type(TakeInboxItem) == "function" then
    hooksecurefunc("TakeInboxItem", function(index, slot) GW.SafeCall(onTake, index, tonumber(slot) or 1) end)
end
if type(AutoLootMailItem) == "function" then
    hooksecurefunc("AutoLootMailItem", function(index) GW.SafeCall(onTake, index) end)
end

GW:RegisterEvent("MAIL_SHOW", function() C_Timer.After(0.1, function() Delivery:PaintMail() end) end)
GW:RegisterEvent("MAIL_CLOSED", function()
    mailPending = nil
    if mailBar then mailBar:Hide() end
end)
GW:RegisterEvent("MAIL_SEND_SUCCESS", function()
    GW.SafeCall(onMailSent)
    C_Timer.After(0.2, function() Delivery:PaintMail() end)
end)
GW:RegisterEvent("MAIL_FAILED", function() mailPending = nil end)

GW:On("ORDERS_CHANGED", "delivery", function()
    if TradeFrame and TradeFrame:IsShown() then Delivery:PaintTrade() end
    if MailFrame and MailFrame:IsShown() then Delivery:PaintMail() end
end)
GW:On("WANTED_CHANGED", "delivery", function()
    if TradeFrame and TradeFrame:IsShown() then Delivery:PaintTrade() end
    if MailFrame and MailFrame:IsShown() then Delivery:PaintMail() end
end)
GW:On("BANK_REQUESTS_CHANGED", "delivery", function()
    if MailFrame and MailFrame:IsShown() then Delivery:PaintMail() end
end)

Delivery.BagIDs, Delivery.NumSlots, Delivery.SlotInfo = bagIDs, numSlots, slotInfo
