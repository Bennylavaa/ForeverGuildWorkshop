local _, ns = ...
local GW = ns.GW
local Kit = GW.Kit
local C = Kit.C
local Data = GW.Data
local Bank = GW.Bank
local Req = GW.BankRequests

local MAX_ROWS, SLOTS = 3, 98
local MOVE_GAP = 0.8
local Tools = GW.BankTools

local bar
local running = false

local function place(f)
    f:ClearAllPoints()
    local p = GW.settings.bankBarPos
    if type(p) == "table" and p[1] == "TOPLEFT" and p[2] == "BOTTOMLEFT" then
        f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", p[3] or 0, p[4] or 0)
    else
        f:SetPoint("TOPLEFT", UIParent, "TOP", -130, -120)
    end
end

local function stacksOf(item)
    local out = {}
    for tab = 1, Bank:TabCount() do
        local _, _, viewable = GetGuildBankTabInfo(tab)
        if viewable then
            for slot = 1, SLOTS do
                local texture, count = GetGuildBankItemInfo(tab, slot)
                if texture and Bank.IdOfLink(GetGuildBankItemLink and GetGuildBankItemLink(tab, slot)) == item then
                    out[#out + 1] = { tab = tab, slot = slot, count = tonumber(count) or 1 }
                end
            end
        end
    end
    table.sort(out, function(a, b) return a.count < b.count end)
    return out
end

local function emptyBagSlot()
    local D = GW.Delivery
    for _, bag in ipairs(D.BagIDs()) do
        for slot = 1, D.NumSlots(bag) do
            if not D.SlotInfo(bag, slot) then return bag, slot end
        end
    end
end

local pickupBag = (C_Container and C_Container.PickupContainerItem) or PickupContainerItem

local function takeOut(item, need, done)
    if running then return end
    running = true
    local moves, stuck, lastGot = 0, 0, nil
    local have0 = GW.Orders.ItemCount(item)
    local function finish(msg)
        running = false
        if Tools.CursorHas() then ClearCursor() end
        if msg then GW.Print(msg) end
        if done then done() end
    end
    local function step()
        if not Bank:IsOpen() then return finish("the guild bank closed.") end
        if InCombatLockdown and InCombatLockdown() then return finish("stopped: in combat.") end
        local got = GW.Orders.ItemCount(item) - have0
        local left = need - got
        if left <= 0 then return finish() end
        if moves > 0 and got <= (lastGot or -1) then stuck = stuck + 1 else stuck = 0 end
        lastGot = got
        if stuck >= 4 then return finish("stopped: the bank is not handing items over (bags full, or your rank's withdrawals are used up).") end
        local stacks = stacksOf(item)
        local s
        for i = #stacks, 1, -1 do
            if stacks[i].count <= left then s = stacks[i] break end
        end
        s = s or stacks[1]
        if not s then return finish(string.format("the bank has no more %s (%d still to go).", GW.Orders.ItemText(item), left)) end
        if SetCurrentGuildBankTab then SetCurrentGuildBankTab(s.tab) end
        moves = moves + 1
        if s.count <= left then
            AutoStoreGuildBankItem(s.tab, s.slot)
        else
            local bag, slot = emptyBagSlot()
            if not bag then return finish("your bags are full.") end
            SplitGuildBankItem(s.tab, s.slot, left)
            C_Timer.After(0.3, function()
                if Tools.CursorHas() then pickupBag(bag, slot) end
            end)
        end
        C_Timer.After(MOVE_GAP, step)
    end
    step()
end

local function rowsNow()
    local m, out = GW.Roster:OwnKey(), {}
    for _, r in ipairs(Req:MyClaims()) do out[#out + 1] = { r = r, claimed = true } end
    for _, r in ipairs(Req:CanFill(m) and Req:Rows("open") or {}) do
        if r.sys == "gw" and r.st == "open" and r.who ~= m and Bank:CountOf(r.item) > 0 then
            out[#out + 1] = { r = r, claimed = false }
        end
    end
    return out
end

local function fit(b, min)
    b:SetWidth(math.max(min or 0, math.ceil(b.label:GetStringWidth()) + 22))
end

local function build()
    local f = CreateFrame("Frame", "ForeverGuildWorkshopBankBar", UIParent)
    Kit.Scaled(f)
    f:SetFrameStrata("HIGH")
    f:Hide()
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        GW.settings.bankBarPos = { "TOPLEFT", "BOTTOMLEFT", self:GetLeft() or 0, self:GetTop() or 0 }
        place(self)
    end)
    Kit.Shadow(f)
    f.bg = Kit.Tex(f, "BACKGROUND", C.panel)
    f.bg:SetAllPoints()
    Kit.Border(f, { 0, 0, 0, 1 })
    local glow = f:CreateTexture(nil, "BACKGROUND", nil, 1)
    glow:SetPoint("TOPLEFT")
    glow:SetPoint("TOPRIGHT")
    glow:SetHeight(40)
    Kit.Gradient(glow, "VERTICAL", { C.panel[1], C.panel[2], C.panel[3], 0 }, { C.accent[1], C.accent[2], C.accent[3], 0.09 })
    local a = Kit.Tex(f, "ARTWORK", C.accent, 0.8)
    a:SetHeight(2)
    a:SetPoint("TOPLEFT", 1, -1)
    a:SetPoint("TOPRIGHT", -1, -1)

    f.title = Kit.Text(f, 13, C.text)
    f.title:SetPoint("TOPLEFT", 12, -11)
    f.title:SetText("Guild bank")
    f.brand = Kit.Text(f, 10, C.faint)
    f.brand:SetPoint("LEFT", f.title, "RIGHT", 8, -1)
    f.brand:SetText("Guild Workshop")
    local close = CreateFrame("Button", nil, f)
    close:SetSize(22, 22)
    close:SetPoint("TOPRIGHT", -4, -5)
    close.x = Kit.Text(close, 16, C.dim, { justify = "CENTER" })
    close.x:SetPoint("CENTER", 0, 1)
    close.x:SetText("×")
    close:SetScript("OnEnter", function(self)
        Kit.Color(self.x, C.text)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Hide until the bank is opened again")
        GameTooltip:AddLine("Drag the card anywhere: it stays where you put it.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    close:SetScript("OnLeave", function(self) Kit.Color(self.x, C.dim); GameTooltip:Hide() end)
    close:SetScript("OnClick", function() f.dismissed = true; f:Hide() end)

    f.toolsHead = Kit.Heading(f, "Officer tools")
    local tools = CreateFrame("Frame", nil, f)
    tools:SetHeight(22)
    f.tools = tools
    tools.tab = Kit.Button(tools, "Organize tab", 100, 22, "ghost")
    tools.tab:SetPoint("LEFT")
    tools.tab:SetScript("OnClick", function()
        Tools:Organize(GetCurrentGuildBankTab and GetCurrentGuildBankTab() or 1)
    end)
    tools.tab.tip = "Stacks partial stacks together, then sorts the tab you have open by kind, quality and name, one move at a time."
    tools.clean = Kit.Button(tools, "Cleanup", 100, 22, "ghost")
    tools.clean:SetPoint("LEFT", tools.tab, "RIGHT", 6, 0)
    tools.clean:SetScript("OnClick", function() Tools:TakeMarked() end)
    tools.clean.tip = "Takes every stack officers marked for cleanup out into your bags. Mark items on their card in the Bank tab. At a vendor, Guild Workshop's button sells only these."
    tools.gold = Kit.Button(tools, "Deposit cleanup gold", 150, 22, "primary")
    tools.gold:SetPoint("LEFT", tools.clean, "RIGHT", 6, 0)
    tools.gold:SetScript("OnClick", function() Tools:DepositGold() end)
    f.status = Kit.Text(f, 11, C.accent)
    f.stop = Kit.Button(f, "Stop", 56, 20, "ghost")
    f.stop:SetScript("OnClick", function() Tools:Stop() end)

    f.taxHead = Kit.Heading(f, "Bank tax")
    f.taxText = Kit.Text(f, 11, C.dim)
    f.pay = Kit.Button(f, "Pay tax", 120, 22, "primary")
    f.pay:SetScript("OnClick", function()
        if GW.BankTax then GW.BankTax:Pay() end
    end)

    f.reqHead = Kit.Heading(f, "Bank requests")
    f.rows = {}
    for i = 1, MAX_ROWS do
        local r = CreateFrame("Frame", nil, f)
        r:SetHeight(34)
        r.icon = Kit.Icon(r, 26)
        r.icon:SetPoint("LEFT")
        r.text = Kit.Text(r, 11, C.text, { wrap = true })
        r.text:SetPoint("LEFT", r.icon, "RIGHT", 8, 0)
        r.btn = Kit.Button(r, "Take out", 110, 22, "primary")
        r.btn:SetPoint("RIGHT")
        f.rows[i] = r
    end
    return f
end

local PAD, GAP = 12, 10

local function paint()
    local rows = rowsNow()
    local owed = GW.BankTax and GW.BankTax:MyOwed() or 0
    local officer = Tools:CanUse()
    if not Bank:IsOpen() or (#rows == 0 and owed <= 0 and not officer) then
        if bar then bar:Hide() end
        return
    end
    if not bar then
        bar = build()
        place(bar)
    end
    if bar.dismissed then return end
    local n = math.min(#rows, MAX_ROWS)
    local W = math.max(240, math.ceil(bar.title:GetStringWidth() + bar.brand:GetStringWidth()) + 60)
    local y = -36

    local t = bar.tools
    bar.toolsHead:SetShown(officer)
    t:SetShown(officer)
    local status = officer and (Tools:Status() or (Tools:Taking() and "Taking out cleanup…")) or nil
    bar.status:SetShown(status ~= nil)
    bar.stop:SetShown(officer and Tools:Running())
    if officer then
        local busy = Tools:Running() or Tools:Taking()
        local _, marked = Tools:Marked()
        local stacks = marked > 0 and #Tools:MarkedStacks() or 0
        t.tab:SetEnabled(not busy)
        t.clean:SetLabel(stacks > 0 and ("Cleanup (" .. stacks .. ")") or "Cleanup")
        fit(t.clean, 70)
        t.clean:SetEnabled(not busy and stacks > 0)
        fit(t.tab, 70)
        local gold = Tools:GoldToDeposit()
        t.gold:SetShown(gold > 0)
        local rowW = t.tab:GetWidth() + 6 + t.clean:GetWidth()
        if gold > 0 then
            t.gold:SetLabel("Deposit " .. GW.BankTax.Coins(gold))
            fit(t.gold)
            rowW = rowW + 6 + t.gold:GetWidth()
        end
        t:SetWidth(rowW)
        W = math.max(W, rowW + PAD * 2)
        bar.toolsHead:ClearAllPoints()
        bar.toolsHead:SetPoint("TOPLEFT", PAD, y)
        y = y - 16
        t:ClearAllPoints()
        t:SetPoint("TOPLEFT", PAD, y)
        y = y - 22
        if status or Tools:Running() then
            y = y - 6
            bar.stop:ClearAllPoints()
            bar.stop:SetPoint("TOPRIGHT", -PAD, y + 1)
            bar.status:ClearAllPoints()
            bar.status:SetPoint("TOPLEFT", PAD, y - 3)
            bar.status:SetPoint("RIGHT", bar.stop, "LEFT", -8, 0)
            bar.status:SetText(status or "")
            y = y - 20
        end
        y = y - GAP
    end

    bar.taxHead:SetShown(owed > 0)
    bar.taxText:SetShown(owed > 0)
    bar.pay:SetShown(owed > 0)
    if owed > 0 then
        bar.taxHead:ClearAllPoints()
        bar.taxHead:SetPoint("TOPLEFT", PAD, y)
        y = y - 16
        bar.pay:SetLabel("Pay " .. GW.BankTax.Coins(owed))
        fit(bar.pay)
        bar.taxText:SetText(string.format("You owe %d%% of what you took out.", GW.BankTax:Rate()))
        bar.pay:ClearAllPoints()
        bar.pay:SetPoint("TOPRIGHT", -PAD, y)
        bar.taxText:ClearAllPoints()
        bar.taxText:SetPoint("TOPLEFT", PAD, y - 5)
        W = math.max(W, math.ceil(bar.taxText:GetStringWidth()) + bar.pay:GetWidth() + PAD * 2 + 12)
        y = y - 22 - GAP
    end

    bar.reqHead:SetShown(n > 0)
    if n > 0 then
        W = math.max(W, 460)
        bar.reqHead:SetText(#rows > MAX_ROWS and string.format("BANK REQUESTS (%d)", #rows) or "BANK REQUESTS")
        bar.reqHead:ClearAllPoints()
        bar.reqHead:SetPoint("TOPLEFT", PAD, y)
        y = y - 16
    end
    for i, row in ipairs(bar.rows) do
        local x = rows[i]
        if x and i <= n then
            local r = x.r
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", PAD, y)
            row:SetPoint("RIGHT", bar, "RIGHT", -PAD, 0)
            y = y - 36
            row.icon:SetIcon(Data.ItemIcon(r.item))
            row.icon:SetQuality(Data.ItemQuality(r.item))
            local carry = GW.Orders.ItemCount(r.item)
            local ready = carry >= r.n
            row.btn:SetLabel(ready and "Ready to mail" or (x.claimed and "Take out" or "Claim & take out"))
            fit(row.btn, 90)
            row.text:SetWidth(W - PAD * 2 - 34 - row.btn:GetWidth() - 8)
            row.text:SetText(string.format("%s wants %s x%d%s  |cff%s· bank %d · you carry %d|r",
                GW.Orders.NameOf(r.who), GW.Orders.ItemText(r.item), r.n, r.note and ("  \"" .. r.note .. "\"") or "",
                Kit.Hex(C.dim), Bank:CountOf(r.item), carry))
            row.btn:SetEnabled(not ready and not running)
            row.btn:SetScript("OnClick", function()
                if not x.claimed and not Req:Act(r, "claim") then
                    GW.Print("someone else is already sending that.")
                    return
                end
                takeOut(r.item, r.n - carry, function()
                    paint()
                    if GW.Orders.ItemCount(r.item) >= r.n then
                        GW.Print(string.format("%s is in your bags: the mailbox bar will mail it to %s.",
                            GW.Orders.ItemText(r.item), GW.Orders.NameOf(r.who)))
                    end
                end)
                paint()
            end)
            row:Show()
        else
            row:Hide()
        end
    end
    if n > 0 then y = y + 2 - GAP end
    bar:SetWidth(W)
    bar:SetHeight(-y + 2)
    bar:Show()
end

GW:On("BANK_OPENED", "bank-bar", function() C_Timer.After(0.5, paint) end)
GW:On("BANK_CLOSED", "bank-bar", function() if bar then bar.dismissed = nil; bar:Hide() end end)
GW:On("BANK_REQUESTS_CHANGED", "bank-bar", function() if Bank:IsOpen() then paint() end end)
GW:On("BANK_CHANGED", "bank-bar", function() if Bank:IsOpen() then paint() end end)
GW:RegisterEvent("BAG_UPDATE_DELAYED", function() if Bank:IsOpen() and not running then paint() end end)
GW:On("BANK_TOOLS_CHANGED", "bank-bar", function() if Bank:IsOpen() then paint() end end)
GW:On("GUILD_CONFIG_CHANGED", "bank-bar", function() if Bank:IsOpen() then paint() end end)

local sellBtn
local function paintSell()
    local host = rawget(_G, "MerchantFrame")
    local list, value = Tools:ToSell()
    if not (host and host:IsShown() and next(list)) then
        if sellBtn then sellBtn:Hide() end
        return
    end
    if not sellBtn then
        sellBtn = Kit.Scaled(Kit.Button(UIParent, "", 220, 26, "primary"))
        sellBtn:SetFrameStrata("HIGH")
        sellBtn:SetScript("OnClick", function() Tools:Sell() end)
        sellBtn.tip = "Sells only what Guild Workshop's cleanup took out of the guild bank. The gold goes back in the next time you open the bank."
    end
    local n = 0
    for _ in pairs(list) do n = n + 1 end
    sellBtn:SetLabel(string.format("Sell guild bank cleanup (%d) · %s", n, GW.BankTax.Coins(value)))
    sellBtn:SetWidth(math.ceil(sellBtn.label:GetStringWidth()) + 24)
    sellBtn:ClearAllPoints()
    sellBtn:SetPoint("TOPLEFT", host, "BOTTOMLEFT", 0, -4)
    sellBtn:Show()
end
GW:RegisterEvent("MERCHANT_SHOW", function() C_Timer.After(0.2, paintSell) end)
GW:RegisterEvent("MERCHANT_CLOSED", function() if sellBtn then sellBtn:Hide() end end)
GW:On("BANK_TOOLS_CHANGED", "bank-sell", function() paintSell() end)

GW:On("BANK_OPENED", "bank-cleanup-gold", function()
    local g = Tools:GoldToDeposit()
    if g > 0 then GW.Print("you hold " .. GW.BankTax.Coins(g) .. " from the guild bank cleanup: Deposit cleanup gold on the bar puts it back.") end
end)
