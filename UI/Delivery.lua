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

local function samePerson(a, b)
    if not (a and b) then return false end
    if a == b then return true end
    return GW.Alts ~= nil and GW.Alts:Group(a) == GW.Alts:Group(b)
end

function Delivery:OrdersWith(partner)
    local out = {}
    local m = GW.Roster:OwnKey()
    if not (partner and m) then return out end
    for _, o in pairs(Orders.Store() or {}) do
        local st = Orders.StateOf(o)
        if st == "accepted" or st == "mats" then
            local role = (o.who == m and samePerson(o.cr, partner) and "author") or (o.cr == m and samePerson(o.who, partner) and "crafter")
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

local function titleOf(o)
    if not Data.ItemName(o.item) then return "|cff" .. Kit.Hex(C.dim) .. "Loading item...|r" end
    return Orders.ItemText(o.item) .. ((o.n or 1) > 1 and (" x" .. o.n) or "")
end

local function owesText(o, role)
    local wants, tip = Delivery:ToHand(o, role)
    local ench = role ~= "giver" and Orders.IsEnchant(o.item)
    if role == "giver" then return "Hand over what you pledged" end
    if role == "crafter" then
        return ench and "Cast it on the item in their bottom slot" or "Hand over the finished item"
    end
    local parts = {}
    if #wants > 0 then parts[#parts + 1] = "the materials" end
    if tip > 0 then parts[#parts + 1] = moneyText(tip) .. " tip" end
    if #parts > 0 then return "Hand over " .. table.concat(parts, " and ") end
    return ench and "Put your item in the bottom slot" or "Nothing to hand over"
end

local function barSpots()
    if type(GW.settings.barSpots) ~= "table" then GW.settings.barSpots = {} end
    return GW.settings.barSpots
end

local function offScreen(frame)
    local left, top = frame:GetLeft(), frame:GetTop()
    if not (left and top) then return false end
    local s = (frame:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
    return left * s > UIParent:GetWidth() + 50 or top * s > UIParent:GetHeight() * 2
end

local function tsmWindow()
    for _, name in ipairs(UISpecialFrames or {}) do
        local f = _G[name]
        if type(f) == "table" and f.resizeBtn and f.resizeIcon and f.IsVisible and f:IsVisible() then return f end
    end
end

local function tabDrop(bar, frame)
    local drop, bottom = 0, frame:GetBottom()
    if frame ~= MailFrame or not bottom then return drop end
    local mine = bar:GetEffectiveScale() or 1
    bottom = bottom * (frame:GetEffectiveScale() or 1)
    for _, tab in ipairs({ MailFrameTab1 or false, MailFrameTab2 or false }) do
        local low = tab and tab:IsVisible() and tab:GetBottom()
        if low then drop = math.max(drop, (bottom - low * (tab:GetEffectiveScale() or 1)) / mine) end
    end
    return math.min(drop, 80)
end

local function placeBar(bar, frame)
    if offScreen(frame) then frame = tsmWindow() or frame end
    bar.frame = frame
    local ratio = (frame:GetEffectiveScale() or 1) / (bar:GetEffectiveScale() or 1)
    local w = math.max(340, math.min(460, (frame:GetWidth() or 340) * ratio))
    if bar.moving then return w end
    bar:SetWidth(w)
    bar:ClearAllPoints()
    local spot = barSpots()[bar.spot]
    if type(spot) == "table" and tonumber(spot.x) and tonumber(spot.y) then
        bar:SetClampedToScreen(true)
        bar:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", spot.x, spot.y)
        return w
    end
    if offScreen(frame) then
        bar:SetClampedToScreen(true)
        bar:SetPoint("TOP", UIParent, "TOP", 0, -20)
        return w
    end
    bar:SetClampedToScreen(false)
    local gap = tabDrop(bar, frame) + 6
    if (frame:GetBottom() or 1000) * ratio < bar:GetHeight() + gap + 4 then
        bar:SetPoint("BOTTOMLEFT", frame, "TOPLEFT", 0, 4)
    else
        bar:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 0, -gap)
    end
    return w
end

local function stopBar(bar)
    if not bar.moving then return end
    bar.moving = nil
    bar:StopMovingOrSizing()
    bar:SetUserPlaced(false)
    local x, y = bar:GetLeft(), bar:GetTop()
    if x and y then barSpots()[bar.spot] = { x = x, y = y } end
end

local function makeBar(name, spot)
    local bar = CreateFrame("Frame", name, UIParent)
    bar.spot = spot
    bar:SetMovable(true)
    bar:EnableMouse(true)
    bar:RegisterForDrag("LeftButton")
    bar:SetScript("OnDragStart", function(self)
        GameTooltip:Hide()
        self.moving = true
        self:SetClampedToScreen(true)
        self:StartMoving()
    end)
    bar:SetScript("OnDragStop", stopBar)
    bar:SetScript("OnHide", stopBar)
    bar:SetScript("OnMouseUp", function(self, button)
        if button ~= "RightButton" or self.moving then return end
        barSpots()[self.spot] = nil
        if self.frame then placeBar(self, self.frame) end
    end)
    bar:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine("Drag to move", 1, 1, 1)
        GameTooltip:AddLine("Right-click to put it back.", 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    bar:SetScript("OnLeave", function() GameTooltip:Hide() end)
    bar:SetFrameStrata("HIGH")
    bar:Hide()
    bar.bg = Kit.Tex(bar, "BACKGROUND", C.panel)
    bar.bg:SetAllPoints()
    Kit.Border(bar, C.border)
    bar.top = Kit.Tex(bar, "BORDER", C.bg, 1)
    bar.top:SetPoint("TOPLEFT", 1, -1)
    bar.top:SetPoint("TOPRIGHT", -1, -1)
    bar.top:SetHeight(26)
    local rule = Kit.Tex(bar, "ARTWORK", C.accent, 0.5)
    rule:SetHeight(1)
    rule:SetPoint("TOPLEFT", bar.top, "BOTTOMLEFT", 0, 0)
    rule:SetPoint("TOPRIGHT", bar.top, "BOTTOMRIGHT", 0, 0)
    bar.logo = Kit.Logo(bar, 18)
    bar.logo:SetPoint("LEFT", bar.top, "LEFT", 8, 0)
    bar.head = Kit.Text(bar, 12, C.text)
    bar.head:SetPoint("LEFT", bar.logo, "RIGHT", 7, 0)
    bar.close = Kit.Button(bar, "x", 22, 20, "flat")
    bar.close:SetPoint("RIGHT", bar.top, "RIGHT", -4, 0)
    bar.close:SetScript("OnClick", function() bar.dismissed = true; bar:Hide() end)
    return bar
end

local trade
local tradeBar
local fitTrade

local function tradeOrder()
    local list = Delivery:OrdersWith(trade and trade.partner)
    for _, x in ipairs(list) do
        if x.o.id == (trade and trade.pick) then return x, list end
    end
    return list[1], list
end

local function buildTradeBar()
    local bar = makeBar("ForeverGuildWorkshopTradeBar", "trade")
    bar:SetHeight(82)
    bar.icon = Kit.Icon(bar, 30)
    bar.icon:SetPoint("TOPLEFT", 11, -36)
    bar.text = Kit.Text(bar, 12, C.text)
    bar.text:SetPoint("TOPLEFT", bar.icon, "TOPRIGHT", 10, -1)
    bar.sub = Kit.Text(bar, 11, C.dim, { wrap = true })
    bar.sub:SetPoint("TOPLEFT", bar.text, "BOTTOMLEFT", 0, -3)
    bar.put = Kit.Button(bar, "Put in trade", 110, 26, "primary")
    bar.put:SetPoint("TOPRIGHT", -10, -38)
    bar.owe = Kit.Text(bar, 11, C.dim)
    bar.oweLine = Kit.Tex(bar, "ARTWORK", C.line)
    bar.oweLine:SetHeight(1)
    bar.nextB = Kit.Button(bar, "Next", 64, 20, "ghost")
    bar.nextB.tip = "Show the next order with this person."
    bar.nextB:SetPoint("RIGHT", bar.close, "LEFT", -2, 0)
    bar.head:SetPoint("RIGHT", bar.nextB, "LEFT", -6, 0)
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
        trade.note = { id = x.o.id, text = warn and ("|cffe85c52" .. warn .. "|r") or "In the trade. Accept when you're both ready." }
        Delivery:PaintTrade()
    end)
    return bar
end

local function chipFor(bar, i)
    bar.chips = bar.chips or {}
    local c = bar.chips[i]
    if c then return c end
    c = CreateFrame("Frame", nil, bar)
    c:SetSize(20, 20)
    c.icon = Kit.Icon(c, 20)
    c.icon:SetPoint("LEFT")
    c.count = Kit.Text(c, 11, C.dim)
    c.count:SetPoint("LEFT", c.icon, "RIGHT", 5, 0)
    c:EnableMouse(true)
    c:SetScript("OnEnter", function(self)
        if not self.itemID then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        Data.SetTooltip(GameTooltip, self.itemID)
        GameTooltip:Show()
    end)
    c:SetScript("OnLeave", function() GameTooltip:Hide() end)
    bar.chips[i] = c
    return c
end

function fitTrade(bar)
    local right = bar.put:IsShown() and 130 or 12
    local full = bar:GetWidth() or 340
    local w = math.max(120, full - 52 - right)
    bar.text:SetWidth(w)
    bar.sub:SetWidth(w)
    local h = math.max(75, 36 + 15 + 3 + math.ceil(bar.sub:GetStringHeight() or 12) + 9)
    local mats = bar.mats or {}
    bar.owe:SetShown(#mats > 0)
    bar.oweLine:SetShown(#mats > 0)
    if #mats > 0 then
        bar.oweLine:ClearAllPoints()
        bar.oweLine:SetPoint("TOPLEFT", 10, -h)
        bar.oweLine:SetPoint("TOPRIGHT", -10, -h)
        bar.owe:ClearAllPoints()
        bar.owe:SetPoint("TOPLEFT", 11, -h - 11)
        local start = 11 + math.ceil(bar.owe:GetStringWidth()) + 10
        local x, y = start, h + 7
        for i, m in ipairs(mats) do
            local c = chipFor(bar, i)
            c.itemID = m.itemID
            c.icon:SetIcon(Data.ItemIcon(m.itemID))
            c.icon:SetQuality(Data.ItemQuality(m.itemID))
            c.count:SetText(m.have .. "/" .. m.need)
            Kit.Color(c.count, m.have >= m.need and C.good or m.have > 0 and C.warn or C.dim)
            local cw = 25 + math.ceil(c.count:GetStringWidth()) + 2
            if x > start and x + cw > full - 10 then x, y = start, y + 25 end
            c:SetWidth(cw)
            c:ClearAllPoints()
            c:SetPoint("TOPLEFT", x, -y)
            c:Show()
            x = x + cw + 10
        end
        h = y + 20 + 8
    end
    for i = #mats + 1, #(bar.chips or {}) do bar.chips[i]:Hide() end
    bar:SetHeight(h)
end

local function tradeMats(o, role)
    local out = {}
    if role == "giver" or o.mode ~= "mats" or o.st ~= "accepted" then return out end
    local inTrade = (role == "author" and trade.gave or trade.got) or {}
    local crafts = Orders:Crafts(o)
    for _, r in ipairs(Orders:Reagents(o.item, o)) do
        local need = r.count * crafts
        out[#out + 1] = { itemID = r.itemID, need = need, have = math.min(inTrade[r.itemID] or 0, need) }
    end
    return out
end

function Delivery:PaintTrade()
    local x, list = tradeOrder()
    if not (x and TradeFrame and TradeFrame:IsShown()) then
        if tradeBar then tradeBar:Hide() end
        return
    end
    tradeBar = tradeBar or buildTradeBar()
    local bar, o = tradeBar, x.o
    bar.icon:SetIcon(Data.ItemIcon(o.item))
    bar.icon:SetQuality(Data.ItemQuality(o.item))
    if x.role == "giver" then
        bar.text:SetText(owedText(o.owed))
    else
        bar.text:SetText(titleOf(o))
    end
    local wants, tip = Delivery:ToHand(o, x.role)
    local have, need = 0, 0
    for _, w in ipairs(wants) do
        need = need + w.need
        have = have + math.min(Orders.ItemCount(w.itemID), w.need)
    end
    bar.mats = tradeMats(o, x.role)
    local waiting = false
    for _, m in ipairs(bar.mats) do waiting = waiting or m.have < m.need end
    local sub = owesText(o, x.role)
    if trade.note and trade.note.id == o.id then sub = trade.note.text
    elseif x.role == "crafter" and #bar.mats > 0 and not Orders.IsEnchant(o.item) then
        sub = waiting and "Waiting for their materials" or "All materials are in the trade"
    elseif have < need and (waiting or #bar.mats == 0) then
        sub = "|cff" .. Kit.Hex(C.bad) .. have .. "/" .. need .. " in bags|r  -  " .. sub
    end
    bar.sub:SetText(sub)
    bar.owe:SetText(x.role == "author" and "You owe" or "They owe you")
    bar.put:SetShown((#wants > 0 or tip > 0) and not (x.role == "crafter" and #bar.mats > 0))
    local at = 1
    for i, e in ipairs(list) do if e.o.id == o.id then at = i end end
    bar.nextB:SetShown(#list > 1)
    bar.nextB:SetLabel(at .. " of " .. #list .. "  >")
    bar.head:SetText((x.role == "giver" and "Pledged to " or x.role == "author" and "Your order: " or "Order from ")
        .. Orders.NameOf(trade.partner))
    placeBar(bar, TradeFrame)
    fitTrade(bar)
    placeBar(bar, TradeFrame)
    bar:SetShown(not bar.dismissed)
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
    trade.mine, trade.theirs, trade.gave, trade.got = {}, {}, {}, {}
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
        local bid = b and tonumber(b:match("item:(%d+)"))
        if bid then
            local n = GetTradeTargetItemInfo and select(3, GetTradeTargetItemInfo(i))
            trade.got[bid] = (trade.got[bid] or 0) + ((not GW.IsSecret(n) and tonumber(n)) or 1)
        end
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
    local matsDue = {}
    for _, x in ipairs(list) do
        if x.role ~= "giver" and x.o.st == "accepted" and x.o.mode == "mats" then matsDue[x.o.id] = true end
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
    local pools = { author = {}, crafter = {} }
    for id, n in pairs(t.gave or {}) do pools.author[id] = n end
    for id, n in pairs(t.got or {}) do pools.crafter[id] = n end
    local function draw(x, must)
        local pool, crafts = pools[x.role], Orders:Crafts(x.o)
        local rg = Orders:Reagents(x.o.item, x.o)
        if must then
            if #rg == 0 then return false end
            for _, r in ipairs(rg) do if (pool[r.itemID] or 0) < r.count * crafts then return false end end
        end
        for _, r in ipairs(rg) do pool[r.itemID] = math.max(0, (pool[r.itemID] or 0) - r.count * crafts) end
        return true
    end
    if chosen and act and matsDue[chosen.o.id] then draw(chosen) end
    for _, x in ipairs(list) do
        if x ~= chosen and matsDue[x.o.id] and draw(x, true) then
            Orders:Act(x.o.id, "mats")
            GW.Print(string.format("order for %s: materials delivered.", Orders.ItemText(x.o.item)))
        end
    end
end

local function isTradeComplete(a, b)
    local msg = ERR_TRADE_COMPLETE
    if msg and (a == msg or b == msg) then return true end
    return LE_GAME_ERR_TRADE_COMPLETE ~= nil and a == LE_GAME_ERR_TRADE_COMPLETE
end

local function tradePartner()
    local tries = {}
    local function add(v) if not GW.IsSecret(v) and type(v) == "string" and v ~= "" then tries[#tries + 1] = v end end
    local name, extra = UnitName("NPC")
    if not GW.IsSecret(name, extra) and type(name) == "string" then
        if type(extra) == "string" and extra ~= "" then add(name .. " " .. extra) end
        add(name)
    end
    if GetUnitName then add((GetUnitName("NPC", true))) end
    if TradeFrameRecipientNameText then add((TradeFrameRecipientNameText:GetText())) end
    for _, n in ipairs(tries) do
        local key = GW.Roster:Resolve(n)
        if key then return key end
    end
end

GW:RegisterEvent("TRADE_SHOW", function()
    if tradeBar then tradeBar.dismissed = nil end
    local mine = { partner = tradePartner(), mine = {}, theirs = {}, money = 0, cast = {} }
    trade = mine
    for _, wait in ipairs({ 0.1, 0.5, 1.5 }) do
        C_Timer.After(wait, function()
            if trade ~= mine then return end
            mine.partner = mine.partner or tradePartner()
            Delivery:PaintTrade()
        end)
    end
end)
GW:RegisterEvent("TRADE_CLOSED", function() if tradeBar then tradeBar:Hide() end end)
for _, ev in ipairs({ "TRADE_PLAYER_ITEM_CHANGED", "TRADE_TARGET_ITEM_CHANGED", "TRADE_ACCEPT_UPDATE", "TRADE_MONEY_CHANGED" }) do
    GW:RegisterEvent(ev, function()
        snapshotTrade()
        if ev ~= "TRADE_MONEY_CHANGED" and TradeFrame and TradeFrame:IsShown() then Delivery:PaintTrade() end
    end)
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
local atMailbox = false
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

function Delivery:MailContents(row)
    local o = row.o
    if row.act == "wanted" then return self:ToHand(o, "giver") end
    if row.act == "mats" then return self:ToHand(o, "author") end
    if row.act == "tip" then return {}, o.tip or 0 end
    return self:ToHand(o, "crafter")
end

local function addressOf(row)
    local o = row.o
    local subject = (row.act == "bank" and "Guild bank: " or row.act == "wanted" and "Materials: "
        or "Craft order: ") .. (Data.ItemName(o.item) or ("item " .. o.item))
    return mailName(row.role == "author" and o.cr or o.who), subject
end

local function setPending(row, to, subject, wants, missing, tip)
    local o = row.o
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
end

function Delivery:FillMail(row)
    if MailFrameTab2 and MailFrameTab2.Click then MailFrameTab2:Click() end
    local to, subject = addressOf(row)
    local wants, tip = self:MailContents(row)
    tip = tip or 0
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
    setPending(row, to, subject, wants, missing, tip)
    local warn = missingText(missing, full)
    if warn then GW.Print(warn) end
    return warn
end

local function tsmMail()
    if not (TSM_API and TSM_API.IsUIVisible) then return false end
    local ok, on = pcall(TSM_API.IsUIVisible, "MAILING")
    return ok and on == true
end
local function mailAway() return tsmMail() or offScreen(MailFrame) end

local function allAttached(wants, missing)
    local expect = {}
    for _, w in ipairs(wants) do expect[w.itemID] = (expect[w.itemID] or 0) + w.need end
    for _, m in ipairs(missing) do expect[m.itemID] = (expect[m.itemID] or 0) - m.left end
    for i = 1, (ATTACHMENTS_MAX_SEND or 12) do
        local link = GetSendMailItemLink(i)
        local id = link and tonumber(link:match("item:(%d+)"))
        if id then
            local count = select(4, GetSendMailItem(i))
            expect[id] = (expect[id] or 0) - (tonumber(count) or 1)
        end
    end
    for _, n in pairs(expect) do if n ~= 0 then return false end end
    return true
end

local function holdAttachEvents()
    local held = {}
    if tsmMail() and GetFramesRegisteredForEvent then
        for _, f in ipairs({ GetFramesRegisteredForEvent("MAIL_SEND_INFO_UPDATE") }) do
            local ok, name = pcall(f.GetName, f)
            if ok and not name and pcall(f.UnregisterEvent, f, "MAIL_SEND_INFO_UPDATE") then held[#held + 1] = f end
        end
    end
    return function()
        for _, f in ipairs(held) do pcall(f.RegisterEvent, f, "MAIL_SEND_INFO_UPDATE") end
    end
end

local function sendNow(row)
    local to, subject = addressOf(row)
    local wants, tip = Delivery:MailContents(row)
    tip = tip or 0
    ClearSendMail()
    local slots = {}
    for i = 1, (ATTACHMENTS_MAX_SEND or 12) do slots[i] = i end
    local missing, full = putItems(wants, slots, function(slot) ClickSendMailItemButton(slot) end)
    if full or (#missing > 0 and row.act ~= "wanted") then
        ClearSendMail()
        GW.Print("not sent.", missingText(missing, full) or "")
        return
    end
    if not allAttached(wants, missing) then
        ClearSendMail()
        GW.Print("not sent, the items didn't attach. Try again, or press WoW UI in TSM and use Fill mail there.")
        return
    end
    SetSendMailCOD(0)
    SetSendMailMoney(tip)
    setPending(row, to, subject, wants, missing, tip)
    mailPending.direct = true
    SendMail(to, subject, "")
end

function Delivery:SendDirect(row)
    if mailPending and mailPending.direct then return end
    if not (SendMail and ClearSendMail and SetSendMailMoney and SetSendMailCOD and GetSendMailItem and GetSendMailItemLink) then
        GW.Print("this can't be sent from here. Press WoW UI in TSM and use Fill mail there.")
        return
    end
    local release = holdAttachEvents()
    GW.SafeCall(sendNow, row)
    C_Timer.After(0.3, release)
end

local MAIL_ROW = 44
local function buildMailBar()
    local bar = makeBar("ForeverGuildWorkshopMailBar", "mail")
    bar.rows = {}
    for i = 1, MAX_MAIL_ROWS do
        local r = CreateFrame("Frame", nil, bar)
        r:SetHeight(MAIL_ROW)
        r:SetPoint("TOPLEFT", 1, -29 - (i - 1) * MAIL_ROW)
        r:SetPoint("RIGHT", bar, "RIGHT", -1, 0)
        if i > 1 then
            local line = Kit.Tex(r, "ARTWORK", C.line)
            line:SetHeight(1)
            line:SetPoint("TOPLEFT", 10, 0)
            line:SetPoint("TOPRIGHT", -10, 0)
        end
        r.icon = Kit.Icon(r, 30)
        r.icon:SetPoint("LEFT", 10, 0)
        r.fill = Kit.Button(r, "Fill mail", 78, 24, "primary")
        r.fill:SetPoint("RIGHT", -10, 0)
        r.text = Kit.Text(r, 12, C.text)
        r.text:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 10, -1)
        r.text:SetPoint("RIGHT", r.fill, "LEFT", -10, 0)
        r.sub = Kit.Text(r, 11, C.dim)
        r.sub:SetPoint("BOTTOMLEFT", r.icon, "BOTTOMRIGHT", 10, 1)
        r.sub:SetPoint("RIGHT", r.fill, "LEFT", -10, 0)
        r:EnableMouse(true)
        r:RegisterForDrag("LeftButton")
        r:SetScript("OnDragStart", function() bar:GetScript("OnDragStart")(bar) end)
        r:SetScript("OnDragStop", function() stopBar(bar) end)
        r:SetScript("OnMouseUp", function(_, button) bar:GetScript("OnMouseUp")(bar, button) end)
        r:SetScript("OnEnter", function(self)
            local row = self.row
            if not row then return end
            local wants, tip = Delivery:MailContents(row)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine("Mail to " .. Orders.NameOf(row.role == "author" and row.o.cr or row.o.who), 1, 1, 1)
            for _, w in ipairs(wants) do
                local have = Orders.ItemCount(w.itemID)
                local ok = have >= w.need
                GameTooltip:AddDoubleLine(Data.ItemName(w.itemID) or ("item " .. w.itemID), math.min(have, w.need) .. " / " .. w.need,
                    0.85, 0.85, 0.9, ok and 0.4 or 0.92, ok and 0.85 or 0.36, ok and 0.4 or 0.32)
            end
            if (tip or 0) > 0 then GameTooltip:AddDoubleLine("Tip", moneyText(tip), 0.85, 0.85, 0.9, 1, 1, 1) end
            GameTooltip:AddLine("Drag to move, right-click to put it back.", 0.5, 0.5, 0.55)
            GameTooltip:Show()
        end)
        r:SetScript("OnLeave", function() GameTooltip:Hide() end)
        bar.rows[i] = r
    end
    return bar
end

local MAIL_WHAT = { mats = "Materials", tip = "Tip", bank = "From the guild bank", wanted = "Pledged", done = "Finished order" }

local function paintMailRow(r, row, away)
    local o = row.o
    r.row = row
    r.icon:SetIcon(Data.ItemIcon(o.item))
    r.icon:SetQuality(Data.ItemQuality(o.item))
    local wants, tip = Delivery:MailContents(row)
    tip = tip or 0
    local have, need = 0, 0
    for _, w in ipairs(wants) do
        need = need + w.need
        have = have + math.min(Orders.ItemCount(w.itemID), w.need)
    end
    r.text:SetText(row.act == "wanted" and owedText(o.owed) or titleOf(o))
    local to = Orders.NameOf(row.role == "author" and o.cr or o.who)
    local sub = (MAIL_WHAT[row.act] or "Mail") .. " to " .. to
    if have < need then sub = "|cff" .. Kit.Hex(C.bad) .. have .. "/" .. need .. " in bags|r  -  to " .. to
    elseif tip > 0 then sub = moneyText(tip) .. "  -  " .. sub end
    r.sub:SetText(sub)
    local ready = true
    if away then
        if row.act == "wanted" then ready = have > 0 else ready = have >= need and (need > 0 or tip > 0) end
        if mailPending and mailPending.direct then ready = false end
    end
    local sure = away and mailBar.sure == o.id
    r.fill:SetLabel(not away and "Fill mail" or sure and "Confirm" or "Send mail")
    r.fill.tip = away and (sure and "Click again to send it." or "Attaches everything and sends it. Asks you to confirm first.") or nil
    r.fill.style = ready and "primary" or "ghost"
    r.fill:SetEnabled(ready)
    r.fill:Paint()
    r.fill:SetScript("OnClick", function()
        if not mailAway() then Delivery:FillMail(row) return end
        if mailBar.sure == o.id then
            mailBar.sure = nil
            Delivery:SendDirect(row)
        else
            mailBar.sure = o.id
            local token = {}
            mailBar.sureToken = token
            C_Timer.After(5, function()
                if mailBar.sureToken == token and mailBar.sure then mailBar.sure = nil; Delivery:PaintMail() end
            end)
        end
        Delivery:PaintMail()
    end)
    r:Show()
end

function Delivery:PaintMail()
    local rows = self:MailRows()
    if #rows == 0 or not atMailbox or not (MailFrame and MailFrame:IsVisible()) or (TradeFrame and TradeFrame:IsShown())
        or (mailBar and mailBar.dismissed) then
        if mailBar then mailBar:Hide() end
        return
    end
    if not mailBar then
        mailBar = buildMailBar()
        hooksecurefunc(MailFrame, "SetPoint", GW.Debounce(0.1, function() Delivery:PaintMail() end))
        MailFrame:HookScript("OnHide", function() mailBar:Hide() end)
        MailFrame:HookScript("OnShow", function() C_Timer.After(0.1, function() Delivery:PaintMail() end) end)
    end
    local bar = mailBar
    local n = math.min(#rows, MAX_MAIL_ROWS)
    local away = mailAway()
    bar:SetHeight(31 + n * MAIL_ROW)
    bar:SetFrameStrata(away and "DIALOG" or "HIGH")
    placeBar(bar, MailFrame)
    bar.head:SetText("To mail" .. (#rows > 1 and ("  |cff" .. Kit.Hex(C.dim) .. #rows .. "|r") or ""))
    for i, r in ipairs(bar.rows) do
        if i <= n then paintMailRow(r, rows[i], away) else r.row = nil; r:Hide() end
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

GW:RegisterEvent("TRADE_SHOW", function() if mailBar then mailBar:Hide() end end)
GW:RegisterEvent("TRADE_CLOSED", function() C_Timer.After(0.2, function() Delivery:PaintMail() end) end)
GW:RegisterEvent("MAIL_SHOW", function()
    atMailbox = true
    if mailBar then mailBar.dismissed, mailBar.sure = nil, nil end
    C_Timer.After(0.1, function() Delivery:PaintMail() end)
end)
local function leftMailbox()
    atMailbox = false
    mailPending = nil
    if mailBar then mailBar:Hide() end
end
GW:RegisterEvent("MAIL_CLOSED", leftMailbox)
GW:RegisterEvent("PLAYER_ENTERING_WORLD", leftMailbox)
GW:RegisterEvent("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", function(_, kind)
    if Enum and Enum.PlayerInteractionType and kind == Enum.PlayerInteractionType.MailInfo then leftMailbox() end
end)
GW:RegisterEvent("MAIL_SEND_SUCCESS", function()
    GW.SafeCall(onMailSent)
    C_Timer.After(0.2, function() Delivery:PaintMail() end)
end)
GW:RegisterEvent("MAIL_FAILED", function()
    local direct = mailPending and mailPending.direct
    mailPending = nil
    if direct then
        ClearSendMail()
        GW.Print("the mail did not go through. Nothing was marked as sent.")
        Delivery:PaintMail()
    end
end)
local bagsMoved = GW.Debounce(0.3, function() Delivery:PaintMail() end)
GW:RegisterEvent("BAG_UPDATE_DELAYED", function() if mailBar and mailBar:IsShown() then bagsMoved() end end)

local namesIn = GW.Debounce(0.2, function()
    if TradeFrame and TradeFrame:IsShown() then Delivery:PaintTrade() end
    if mailBar and mailBar:IsShown() then Delivery:PaintMail() end
end)
GW:RegisterEvent("GET_ITEM_INFO_RECEIVED", function()
    if (tradeBar and tradeBar:IsShown()) or (mailBar and mailBar:IsShown()) then namesIn() end
end)
GW:On("LOGIN", "delivery", function()
    C_Timer.After(6, function()
        local m = GW.Roster:OwnKey()
        for _, o in pairs(Orders.Store() or {}) do
            if m and (o.who == m or o.cr == m) and Orders.IsActive(o) then
                Data.ItemName(o.item)
                for _, r in ipairs(Orders:Reagents(o.item, o)) do Data.ItemName(r.itemID) end
            end
        end
    end)
end)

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
