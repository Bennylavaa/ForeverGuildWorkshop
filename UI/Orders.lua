local _, ns = ...
local GW = ns.GW
local Kit = GW.Kit
local C = Kit.C
local UI = GW.UI
local Data = GW.Data
local Orders = GW.Orders

local ROW_H, DETAIL_W, MAX_NEEDS = 46, 340, 8
local INNER_W = DETAIL_W - 34

local STATUS = {
    open      = { "Open",                { 1.00, 0.76, 0.30, 1 } },
    accepted  = { "Accepted",            { 0.45, 0.72, 1.00, 1 } },
    mats      = { "Materials delivered", { 0.74, 0.56, 1.00, 1 } },
    done      = { "Done",                { 0.36, 0.86, 0.47, 1 } },
    cancelled = { "Cancelled",           { 0.45, 0.47, 0.53, 1 } },
    expired   = { "Expired",             { 0.45, 0.47, 0.53, 1 } },
}

local function money(copper)
    copper = tonumber(copper) or 0
    if copper <= 0 then return nil end
    if GetCoinTextureString then return GetCoinTextureString(copper) end
    if GetMoneyString then return GetMoneyString(copper) end
    return math.floor(copper / 10000) .. "g"
end

local function nameHex(key)
    local m = GW.Roster:Get(key)
    local n = Orders.NameOf(key)
    if key == GW.Roster:OwnKey() then return "|cff" .. Kit.Hex(C.accent) .. "you|r" end
    return "|cff" .. GW.ClassHex(m and m.class) .. n .. "|r"
end

local function statusText(o)
    local s = STATUS[o.st] or STATUS.open
    local label = s[1]
    if o.st == "open" and o.to then label = "Sent to " .. Orders.NameOf(o.to)
    elseif (o.st == "accepted" or o.st == "mats") and o.cr then
        label = (o.st == "accepted" and "Accepted by " or "Materials with ") .. Orders.NameOf(o.cr)
    end
    return label, s[2]
end

local function qualityRGB(item)
    local q = Data.ItemQuality(item)
    local c = q and q > 1 and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
    if c then return c.r, c.g, c.b end
    return C.text[1], C.text[2], C.text[3]
end

local function actionsFor(o)
    local out = {}
    local role = Orders:RoleOf(o)
    local st = o.st
    local function act(label, what, primary) out[#out + 1] = { label, what, primary } end
    if o.stale then
        role = nil
    elseif Orders:CanMove(o) then
        out[#out + 1] = { "Move to Workshop", function()
            local new = Orders:MoveToWorkshop(o)
            if new then UI:Open("orders", { filter = "mine", id = new.id, sys = "gw" }) end
        end, true }
    end
    if role == "can" or role == "target" then
        if st == "open" then act("Accept", "accept", true) end
        if role == "target" and st == "open" then act("Decline", "decline") end
    elseif role == "crafter" then
        if st == "accepted" or st == "mats" then act("Mark done", "done", true) end
        if st == "accepted" and o.mode == "mats" then act("Materials received", "mats") end
        if st == "accepted" or st == "mats" then act("Give back", "release") end
    elseif role == "author" then
        if st == "accepted" and o.mode == "mats" then act("Materials sent", "mats", true) end
        if st == "accepted" or st == "mats" then act("Received it", "done", st == "mats") end
        if Orders.ACTIVE[st] then act("Cancel order", "cancel") end
    end
    if out[1] and Orders:CanMove(o) then
        for i = 2, #out do out[i][3] = nil end
    end
    local other = (role == "author" and o.cr) or ((role == "crafter" or role == "can" or role == "target") and o.who) or nil
    if not other and role == nil then other = o.who end
    if other and other ~= GW.Roster:OwnKey() then
        local m = GW.Roster:Get(other)
        if m and m.online then
            out[#out + 1] = { "Whisper " .. Orders.NameOf(other), function() Kit.Whisper(other) end }
        end
    end
    return out
end

local function build(parent)
    local view = { selected = nil, sys = nil, filter = "forme" }

    local toolbar = CreateFrame("Frame", nil, parent)
    toolbar:SetPoint("TOPLEFT")
    toolbar:SetPoint("TOPRIGHT", -DETAIL_W, 0)
    toolbar:SetHeight(48)
    local heading = Kit.Text(toolbar, 15, C.text)
    heading:SetPoint("LEFT", 18, 2)
    heading:SetText("Orders")
    local count = Kit.Text(toolbar, 11, C.dim)
    count:SetPoint("LEFT", heading, "RIGHT", 10, -1)
    local askB = Kit.Button(toolbar, "Ask for materials", nil, 24, "ghost")
    askB:SetWidth(math.ceil(askB.label:GetStringWidth()) + 22)
    askB:SetPoint("RIGHT", -14, 0)
    askB:SetScript("OnClick", function() UI:OpenWantedDialog() end)
    local filters = Kit.Segmented(toolbar, { { "forme", "For me" }, { "mine", "Mine" }, { "all", "All orders" }, { "mats", "Materials" } },
        function(id) view.filter = id; view.selected = nil; UI:Refresh() end, 24)
    filters:SetPoint("RIGHT", askB, "LEFT", -10, 0)
    view.filters = filters
    filters:Select("forme")

    local cols = CreateFrame("Frame", nil, parent)
    cols:SetPoint("TOPLEFT", toolbar, "BOTTOMLEFT")
    cols:SetPoint("TOPRIGHT", toolbar, "BOTTOMRIGHT")
    cols:SetHeight(20)
    local cItem = Kit.Heading(cols, "Order")
    cItem:SetPoint("LEFT", 18, 0)
    local cSt = Kit.Heading(cols, "Status")
    cSt:SetPoint("RIGHT", -24, 0)
    local rule = Kit.Rule(cols, { 1, 1, 1, 0.07 })
    rule:SetPoint("BOTTOMLEFT", 10, 0)
    rule:SetPoint("BOTTOMRIGHT", -10, 0)

    local function linkOrder(o) return Kit.TryLink(o.post and UI.WantedPart.IconItem(o.post) or o.item) end
    local list
    list = Kit.List(parent, ROW_H, function(row)
        row.icon = Kit.Icon(row, 30)
        row.icon:SetPoint("LEFT", 14, 0)
        row.name = Kit.Text(row, 13, C.text)
        row.name:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 10, -1)
        row.sub = Kit.Text(row, 10, C.faint)
        row.sub:SetPoint("BOTTOMLEFT", row.icon, "BOTTOMRIGHT", 10, 1)
        row.pill = CreateFrame("Frame", nil, row)
        row.pill:SetHeight(20)
        row.pill:SetPoint("RIGHT", -12, 0)
        row.pill.bg = Kit.Tex(row.pill, "BACKGROUND", C.accent, 0.15)
        row.pill.bg:SetAllPoints()
        row.pill.text = Kit.Text(row.pill, 10, C.accent, { justify = "CENTER" })
        row.pill.text:SetPoint("CENTER")
        row.new = Kit.Dot(row, 7, C.accent)
        row.new:SetPoint("RIGHT", row.pill, "LEFT", -8, 0)
        row.new:Hide()
        row.sep = Kit.Tex(row, "BORDER", { 1, 1, 1, 0.035 })
        row.sep:SetHeight(1)
        row.sep:SetPoint("BOTTOMLEFT", 12, 0)
        row.sep:SetPoint("BOTTOMRIGHT", -4, 0)
        row.icon:EnableMouse(true)
        row.icon:SetScript("OnEnter", function(self)
            if row.item then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                Data.SetTooltip(GameTooltip, row.item.post and UI.WantedPart.IconItem(row.item.post) or row.item.item)
                GameTooltip:Show()
            end
        end)
        row.icon:SetScript("OnLeave", function() GameTooltip:Hide() end)
        row.icon:SetScript("OnMouseUp", function() if row.item and not linkOrder(row.item) then view:Select(row.item) end end)
    end, function(row, o)
        local w = row:GetWidth()
        if not w or w < 50 then w = (list:GetWidth() or 400) - 10 end
        if o.post then UI.WantedPart.PaintRow(row, o.post, w) return end
        row.new:Hide()
        row.icon:SetIcon(Data.ItemIcon(o.item))
        row.icon:SetQuality(Data.ItemQuality(o.item))
        local active = Orders.ACTIVE[o.st] == true
        row.icon.tex:SetDesaturated(not active)
        local name = Data.ItemName(o.item) or ("Item " .. o.item)
        row.name:SetText(name .. (o.n > 1 and ("  |cff" .. Kit.Hex(C.dim) .. "×" .. o.n .. "|r") or ""))
        local r, g, b = qualityRGB(o.item)
        if not active then r, g, b = C.faint[1], C.faint[2], C.faint[3] end
        row.name:SetTextColor(r, g, b)
        local sub = { "from " .. nameHex(o.who) }
        sub[#sub + 1] = o.mode == "own" and "crafter's materials" or "materials provided"
        local tip = money(o.tip)
        if tip then sub[#sub + 1] = "tip " .. tip end
        sub[#sub + 1] = GW.Ago(o.ts)
        if o.sys ~= "gw" then
            sub[#sub + 1] = "|cff" .. Kit.Hex(C.dim) .. Orders:SystemLabel(o.sys) .. (o.stale and " (saved copy)" or "") .. "|r"
        end
        row.sub:SetText(table.concat(sub, "  ·  "))

        local label, c = statusText(o)
        row.pill.text:SetText(label)
        row.pill.text:SetTextColor(c[1], c[2], c[3])
        Kit.Color(row.pill.bg, c, 0.14)
        local pw = math.min(150, math.ceil(row.pill.text:GetStringWidth()) + 18)
        row.pill:SetWidth(pw)
        local textW = math.max(60, w - 54 - pw - 24)
        row.name:SetWidth(textW)
        row.sub:SetWidth(textW)
    end)
    list:SetPoint("TOPLEFT", cols, "BOTTOMLEFT", 0, -2)
    list:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -DETAIL_W, 0)
    list.isSelected = function(o) return o.id == view.selected and o.sys == view.sys end
    list.onClick = function(o) if not linkOrder(o) then view:Select(o) end end

    local card = Kit.Panel(parent, C.panel, false)
    card:SetPoint("TOPRIGHT")
    card:SetPoint("BOTTOMRIGHT")
    card:SetWidth(DETAIL_W)
    local edge = Kit.Tex(card, "BORDER", { 0, 0, 0, 0.6 })
    edge:SetWidth(1)
    edge:SetPoint("TOPLEFT")
    edge:SetPoint("BOTTOMLEFT")
    local glow = card:CreateTexture(nil, "BACKGROUND", nil, 1)
    glow:SetPoint("TOPLEFT")
    glow:SetPoint("TOPRIGHT")
    glow:SetHeight(120)

    local empty = CreateFrame("Frame", nil, card)
    empty:SetAllPoints()
    local emptyIcon = empty:CreateTexture(nil, "ARTWORK")
    emptyIcon:SetSize(64, 64)
    emptyIcon:SetPoint("CENTER", 0, 40)
    emptyIcon:SetTexture("Interface\\Icons\\INV_Letter_15")
    emptyIcon:SetDesaturated(true)
    emptyIcon:SetAlpha(0.25)
    emptyIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local emptyText = Kit.Text(empty, 13, C.dim, { justify = "CENTER", wrap = true })
    emptyText:SetPoint("TOP", emptyIcon, "BOTTOM", 0, -14)
    emptyText:SetWidth(DETAIL_W - 60)
    emptyText:SetText("Pick an order or a post to see what it needs and move it along.")
    local emptyTip = Kit.Text(empty, 11, C.faint, { justify = "CENTER", wrap = true })
    emptyTip:SetPoint("TOP", emptyText, "BOTTOM", 0, -10)
    emptyTip:SetWidth(DETAIL_W - 60)
    emptyTip:SetText("Order a craft with Request craft on a recipe in Crafts. Ask the guild for materials with Ask for materials, or Request materials on a recipe.")

    local body = CreateFrame("Frame", nil, card)
    body:SetAllPoints()
    local postCard = UI.WantedPart.BuildCard(card, glow)

    local bigIcon = Kit.Icon(body, 52)
    bigIcon:SetPoint("TOPLEFT", 18, -18)
    bigIcon:EnableMouse(true)
    bigIcon:SetScript("OnEnter", function(self)
        if view.order then
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            Data.SetTooltip(GameTooltip, view.order.item)
            GameTooltip:Show()
        end
    end)
    bigIcon:SetScript("OnLeave", function() GameTooltip:Hide() end)
    bigIcon:SetScript("OnMouseUp", function() if view.order then Kit.TryLink(view.order.item) end end)
    local oName = Kit.Text(body, 15, C.text, { wrap = true })
    oName:SetPoint("TOPLEFT", bigIcon, "TOPRIGHT", 12, -2)
    oName:SetWidth(DETAIL_W - 18 - 52 - 12 - 16)
    oName:SetHeight(36)
    oName:SetJustifyV("TOP")
    local oSub = Kit.Text(body, 11, C.dim)
    oSub:SetPoint("BOTTOMLEFT", bigIcon, "BOTTOMRIGHT", 12, 1)
    oSub:SetWidth(DETAIL_W - 18 - 52 - 12 - 16)

    local steps = CreateFrame("Frame", nil, body)
    steps:SetPoint("TOPLEFT", bigIcon, "BOTTOMLEFT", 0, -18)
    steps:SetSize(INNER_W, 34)
    local stepLine = Kit.Tex(steps, "BACKGROUND", C.border)
    stepLine:SetHeight(2)
    stepLine:SetPoint("TOPLEFT", 10, -6)
    stepLine:SetPoint("TOPRIGHT", -10, -6)
    local stepFill = Kit.Tex(steps, "BORDER", C.accent)
    stepFill:SetHeight(2)
    stepFill:SetPoint("TOPLEFT", 10, -6)
    local STEP_NAMES = { "Requested", "Accepted", "Materials", "Done" }
    local dots = {}
    for i = 1, 4 do
        local x = 10 + (INNER_W - 20) * (i - 1) / 3
        local d = steps:CreateTexture(nil, "ARTWORK")
        d:SetTexture(Kit.CIRCLE)
        d:SetSize(12, 12)
        d:SetPoint("CENTER", steps, "TOPLEFT", x, -7)
        local t = Kit.Text(steps, 10, C.faint, { justify = "CENTER" })
        t:SetPoint("TOP", steps, "TOPLEFT", x, -16)
        t:SetText(STEP_NAMES[i])
        dots[i] = { dot = d, text = t, x = x }
    end

    local facts = {}
    local function fact(i)
        local f = facts[i]
        if f then return f end
        f = {}
        f.label = Kit.Text(body, 11, C.faint)
        f.label:SetWidth(96)
        f.value = Kit.Text(body, 11, C.text, { wrap = true })
        f.value:SetWidth(INNER_W - 100)
        f.value:SetJustifyV("TOP")
        f.label:SetJustifyV("TOP")
        facts[i] = f
        return f
    end

    local needHead = Kit.Heading(body, "Materials")
    local shop = Kit.Button(body, "Shopping list", 92, 20, "ghost")
    shop:SetPoint("RIGHT", needHead, "LEFT", INNER_W, 0)
    shop.tip = "Make an Auctionator shopping list with the materials you still need for this order. What's in your bags is taken off."
    shop:SetScript("OnClick", function()
        local o = view.order
        if not o then return end
        local items = {}
        for _, n in ipairs(Orders:Needs(o)) do
            if n.need > n.have then items[#items + 1] = { itemID = n.itemID, count = n.need - n.have } end
        end
        if #items == 0 then GW.Print("you already have everything for this order in your bags.") return end
        local name = (Data.ItemName(o.item) or ("Item " .. o.item)) .. (o.n > 1 and (" x" .. o.n) or "")
        UI.MakeShoppingList(name .. (o.role == "author" and " order" or (" for " .. Orders.NameOf(o.who))), items)
    end)
    local needRows = {}
    for i = 1, MAX_NEEDS do
        local r = CreateFrame("Frame", nil, body)
        r:SetSize(INNER_W, 22)
        r.icon = Kit.Icon(r, 20)
        r.icon:SetPoint("LEFT")
        r.name = Kit.Text(r, 12, C.text)
        r.name:SetPoint("LEFT", r.icon, "RIGHT", 8, 0)
        r.name:SetWidth(INNER_W - 28 - 80)
        r.count = Kit.Text(r, 12, C.dim, { justify = "RIGHT", font = Kit.FONT_NUM })
        r.count:SetPoint("RIGHT", -2, 0)
        r:EnableMouse(true)
        r:SetScript("OnEnter", function(self)
            if self.itemID and GameTooltip.SetItemByID then
                GameTooltip:SetOwner(self, "ANCHOR_LEFT")
                GameTooltip:SetItemByID(self.itemID)
                GameTooltip:Show()
            end
        end)
        r:SetScript("OnLeave", function() GameTooltip:Hide() end)
        r:SetScript("OnMouseUp", function(self) Kit.TryLink(self.itemID) end)
        needRows[i] = r
    end
    local needNote = Kit.Text(body, 11, C.faint, { wrap = true })
    needNote:SetWidth(INNER_W)

    local actionBar = CreateFrame("Frame", nil, body)
    actionBar:SetPoint("BOTTOMLEFT", 14, 14)
    actionBar:SetPoint("BOTTOMRIGHT", -14, 14)
    actionBar:SetHeight(56)
    local actionRule = Kit.Rule(body)
    actionRule:SetPoint("BOTTOMLEFT", actionBar, "TOPLEFT", -14, 10)
    actionRule:SetPoint("BOTTOMRIGHT", actionBar, "TOPRIGHT", 14, 10)
    local actionButtons = {}

    function view:Select(o)
        self.selected, self.sys = o.id, o.sys
        if o.post then GW.Wanted:MarkSeen(o.id) end
        list:Refresh()
        self:Fill()
    end

    local function find(id, sys)
        for _, o in ipairs(Orders:All()) do
            if o.id == id and o.sys == sys then return o end
        end
    end

    function view:Fill()
        if self.sys == "wanted" then
            local p = self.selected and GW.Wanted:Get(self.selected)
            self.order = nil
            body:Hide()
            empty:SetShown(p == nil)
            postCard:Fill(p)
            return
        end
        postCard:Fill(nil)
        local o = self.selected and find(self.selected, self.sys)
        self.order = o
        empty:SetShown(o == nil)
        body:SetShown(o ~= nil)
        if not o then return end
        o.role = Orders:RoleOf(o)

        bigIcon:SetIcon(Data.ItemIcon(o.item))
        bigIcon:SetQuality(Data.ItemQuality(o.item))
        local r, g, b = qualityRGB(o.item)
        oName:SetText((Data.ItemName(o.item) or ("Item " .. o.item)) .. (o.n > 1 and ("  ×" .. o.n) or ""))
        oName:SetTextColor(r, g, b)
        local label, sc = statusText(o)
        oSub:SetText("|cff" .. Kit.Hex(sc) .. label .. "|r" .. (o.sys ~= "gw" and ("  ·  " .. Orders:SystemLabel(o.sys)
            .. (o.stale and " (saved copy)" or "")) or ""))
        Kit.Gradient(glow, "VERTICAL", { C.panel[1], C.panel[2], C.panel[3], 0 }, { sc[1], sc[2], sc[3], 0.10 })

        local step = Orders.Step(o)
        local skipMats = o.mode == "own"
        for i, d in ipairs(dots) do
            local reached = step >= i or (i == 3 and skipMats and step >= 2)
            local c = reached and C.accent or C.border
            if i == 3 and skipMats then c = reached and C.dim or C.border end
            d.dot:SetVertexColor(c[1], c[2], c[3], 1)
            Kit.Color(d.text, reached and C.text or C.faint)
            if i == 3 then d.text:SetText(skipMats and "(own mats)" or "Materials") end
        end
        local fillTo = math.max(0, math.min(3, step - 1))
        if step == 0 then fillTo = 0 end
        stepFill:SetWidth(math.max(0.01, (INNER_W - 20) * fillTo / 3))
        stepFill:SetShown(fillTo > 0)
        if step == 0 then Kit.Color(stepFill, C.faint) else Kit.Color(stepFill, C.accent) end

        local rows = {
            { "Requested by", nameHex(o.who) },
            { "Crafter", o.cr and nameHex(o.cr) or (o.to and ("sent to " .. nameHex(o.to)) or "anyone who can craft it") },
            { "Materials", o.mode == "own" and "the crafter's own" or "the requester brings them" },
        }
        local tip = money(o.tip)
        if tip then rows[#rows + 1] = { "Tip", tip .. (o.paid and "  |cff5cdb78paid|r" or "") } end
        if o.note then rows[#rows + 1] = { "Note", "|cff" .. Kit.Hex(C.text) .. o.note .. "|r" } end
        rows[#rows + 1] = { "Placed", GW.Ago(o.ts) }
        local s = GW:Store()
        if Orders:CanMove(o) then
            rows[#rows + 1] = { Orders:SystemLabel(o.sys), "Only " .. Orders:SystemLabel(o.sys)
                .. " users see this order. Move it to the Workshop so every Workshop user does." }
        end
        local anchor = steps
        for i, f in ipairs(facts) do f.label:Hide(); f.value:Hide() end
        for i, rr in ipairs(rows) do
            local f = fact(i)
            f.label:ClearAllPoints()
            f.label:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, i == 1 and -14 or -6)
            f.value:ClearAllPoints()
            f.value:SetPoint("TOPLEFT", f.label, "TOPLEFT", 100, 0)
            f.label:SetText(rr[1])
            f.value:SetText(rr[2])
            f.label:SetHeight(math.max(14, f.value:GetStringHeight()))
            f.label:Show(); f.value:Show()
            anchor = f.label
        end

        needHead:ClearAllPoints()
        needHead:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -18)
        local crafts = Orders:Crafts(o)
        local needs = Orders:Needs(o)
        local iBring = (o.mode == "mats" and o.role == "author") or (o.mode == "own" and o.role ~= "author")
        shop:SetShown(iBring and o.role ~= nil and not o.stale and #needs > 0
            and (o.st == "open" or o.st == "accepted") and UI.CanMakeShoppingList())
        needHead:SetText(string.format("MATERIALS  ·  %d CRAFT%s", crafts, crafts == 1 and "" or "S"))
        for i, rr in ipairs(needRows) do
            local n = needs[i]
            if n then
                rr.itemID = n.itemID
                rr:ClearAllPoints()
                rr:SetPoint("TOPLEFT", needHead, "BOTTOMLEFT", 0, -6 - (i - 1) * 24)
                rr.icon:SetIcon(Data.ItemIcon(n.itemID))
                rr.icon:SetQuality(Data.ItemQuality(n.itemID))
                local held = GW.Bank and GW.Bank:CountOf(n.itemID) or 0
                rr.name:SetText((Data.ItemName(n.itemID) or "|cff707784loading…|r")
                    .. (held > 0 and ("  |cff" .. Kit.Hex(C.good) .. "bank " .. held .. "|r") or ""))
                if iBring then
                    local ok = n.have >= n.need
                    rr.count:SetText(string.format("|cff%s%d|r / %d", ok and "5cdb78" or "e85c52", n.have, n.need))
                else
                    rr.count:SetText("×" .. n.need)
                end
                rr:Show()
            else
                rr:Hide()
            end
        end
        needNote:ClearAllPoints()
        if #needs == 0 then
            needNote:SetPoint("TOPLEFT", needHead, "BOTTOMLEFT", 0, -8)
            needNote:SetText("Not known yet. The crafter's list arrives when they accept.")
            needNote:Show()
        elseif iBring then
            needNote:SetPoint("TOPLEFT", needRows[math.min(#needs, MAX_NEEDS)], "BOTTOMLEFT", 0, -6)
            needNote:SetText(o.role == "author" and "You bring these. Trade or mail them; the bar on those windows fills them in."
                or "These come from your bags.")
            needNote:Show()
        else
            needNote:Hide()
        end

        for _, btn in ipairs(actionButtons) do btn:Hide() end
        local x, y, lineW = 0, 0, INNER_W + 6
        for i, a in ipairs(actionsFor(o)) do
            local btn = actionButtons[i]
            if not btn then
                btn = Kit.Button(actionBar, "", nil, 24, "ghost")
                actionButtons[i] = btn
            end
            btn:SetLabel(a[1])
            btn:SetWidth(math.max(60, math.ceil(btn.label:GetStringWidth()) + 22))
            btn.style = a[3] and "primary" or "ghost"
            btn:Paint()
            if x > 0 and x + btn:GetWidth() > lineW then x, y = 0, y + 30 end
            btn:ClearAllPoints()
            btn:SetPoint("BOTTOMLEFT", x, y)
            local what = a[2]
            btn:SetScript("OnClick", function()
                if type(what) == "function" then what() return end
                if what == "cancel" or what == "release" then
                    StaticPopup_Show("FOREVERGUILDWORKSHOP_CONFIRM_ORDER", what == "cancel" and "Cancel this order?"
                        or "Give this order back to the guild?", nil, { order = o, what = what })
                else
                    Orders:Act(o, what)
                end
            end)
            btn:Show()
            x = x + btn:GetWidth() + 6
        end
    end

    function view:SearchHint() return "Search orders and posts by item or name" end

    function view:Refresh(state)
        local rows = self.filter == "mats" and {} or Orders:Rows(self.filter, state.line)
        local q = state.query ~= "" and state.query:lower() or nil
        if q then
            local kept = {}
            for _, o in ipairs(rows) do
                local hay = ((Data.ItemName(o.item) or "") .. " " .. Orders.NameOf(o.who) .. " "
                    .. (o.cr and Orders.NameOf(o.cr) or "")):lower()
                if hay:find(q, 1, true) then kept[#kept + 1] = o end
            end
            rows = kept
        end
        local running = 0
        for _, o in ipairs(rows) do if Orders.ACTIVE[o.st] then running = running + 1 end end
        if not state.line and self.filter ~= "all" then
            local Wanted = GW.Wanted
            for _, p in ipairs(Wanted:Rows(self.filter)) do
                if not q or UI.WantedPart.SearchText(p):find(q, 1, true) then
                    local active = Wanted.IsActive(p)
                    if active then running = running + 1 end
                    rows[#rows + 1] = { post = p, id = p.id, sys = "wanted", ts = p.ts, active = active }
                end
            end
            table.sort(rows, function(a, b)
                local aa = a.post and a.active or (not a.post and Orders.ACTIVE[a.st] == true)
                local ba = b.post and b.active or (not b.post and Orders.ACTIVE[b.st] == true)
                if aa ~= ba then return aa end
                return (a.ts or 0) > (b.ts or 0)
            end)
            if self.selected and self.sys == "wanted" and self.filter ~= "mine" then Wanted:MarkSeen(self.selected) end
        end
        list:SetData(rows, true)
        count:SetText(string.format("%d running  ·  %d shown", running, #rows))
        if self.filter == "forme" then
            list:SetEmptyText("Nothing waiting on you.", "Orders sent to you or that you can craft, and posts asking for what you gather, make or carry show here.")
        elseif self.filter == "mine" then
            list:SetEmptyText("You have no orders or posts.", "Press Request craft or Request materials on a recipe in Crafts, or Ask for materials above.")
        elseif self.filter == "mats" then
            list:SetEmptyText(state.line and "Materials posts are not tied to a profession." or "No one is asking for materials.",
                state.line and "Pick All professions to see them." or "Press Ask for materials above to post one.")
        else
            list:SetEmptyText("No orders running in the guild.")
        end
        local function tag(id, label, n) filters:SetLabel(id, label .. (n > 0 and (" (" .. n .. ")") or "")) end
        local Wanted = GW.Wanted
        local mine, mats = 0, #Wanted:Rows("mats")
        for _, o in ipairs(Orders:Rows("mine")) do if Orders.ACTIVE[o.st] then mine = mine + 1 end end
        for _, p in ipairs(Wanted:Rows("mine")) do if Wanted.IsActive(p) then mine = mine + 1 end end
        tag("forme", "For me", Orders:InboxCount() + Wanted:NewCount())
        tag("mine", "Mine", mine)
        tag("all", "All orders", #Orders:Rows("all"))
        tag("mats", "Materials", mats)
        self:Fill()
    end

    function view:Focus(arg)
        if type(arg) == "table" then
            self.filter = arg.filter or self.filter
            filters:Select(self.filter)
            if arg.id then self.selected, self.sys = arg.id, arg.sys or "gw" end
        end
    end

    GW:RegisterEvent("GET_ITEM_INFO_RECEIVED", function()
        if parent:IsVisible() then UI:RefreshSoon() end
    end)
    view.tour = { filters = filters, cols = cols, list = list, card = card, ask = askB }
    return view
end

UI:RegisterView("orders", { label = "Orders", order = 3, build = build })

StaticPopupDialogs["FOREVERGUILDWORKSHOP_CONFIRM_ORDER"] = {
    text = "%s", button1 = YES or "Yes", button2 = NO or "No",
    OnAccept = function(_, data) if data then Orders:Act(data.order, data.what) end end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

local shownCount
local function paintTab()
    if not UI.tabs then return end
    local n = Orders:InboxCount() + (GW.Wanted and GW.Wanted:NewCount() or 0)
    if n == shownCount then return end
    shownCount = n
    UI.tabs:SetLabel("orders", n > 0 and ("Orders (" .. n .. ")") or "Orders")
    UI:LayoutHeader()
end
hooksecurefunc(UI, "Refresh", paintTab)
GW:On("WANTED_CHANGED", "orders-tab-wanted", function() paintTab() end)
GW:On("ORDERS_CHANGED", "orders-tab", function()
    paintTab()
    UI:RefreshSoon()
end)

GW.API:RegisterRecipeAction("request", {
    label = "Request craft", short = "Craft", order = 5,
    enabled = function(recipe)
        return recipe and (recipe.out ~= nil or recipe.id ~= nil) and #(recipe.keys or {}) > 0
    end,
    onClick = function(recipe) UI:OpenOrderDialog(recipe.out or Orders.EnchantItem(recipe.id)) end,
})
