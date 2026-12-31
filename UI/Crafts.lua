local _, ns = ...
local GW = ns.GW
local Kit = GW.Kit
local C = Kit.C
local UI = GW.UI
local Data = GW.Data

local ROW_H, DETAIL_W, MAX_REAGENTS = 42, 330, 10

local function qualityColor(q)
    local c = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
    if c and q > 1 then return { c.r, c.g, c.b, 1 } end
    return C.text
end

local function crafterSummary(keys, max)
    if #keys == 0 then return "|cff" .. Kit.Hex(C.faint) .. "nobody in the guild|r" end
    local list = Data:SortCrafters(keys)
    local parts = {}
    for i = 1, math.min(max or 3, #list) do
        local e = list[i]
        if e.online then parts[i] = "|cff" .. GW.ClassHex(e.class) .. e.name .. "|r"
        else parts[i] = "|cff" .. Kit.Hex(C.faint) .. e.name .. "|r" end
    end
    local text = table.concat(parts, ", ")
    if #list > (max or 3) then text = text .. "  |cff" .. Kit.Hex(C.dim) .. "+" .. (#list - (max or 3)) .. "|r" end
    return text
end


local function showRecipeTooltip(owner, info, anchor)
    GameTooltip:SetOwner(owner, anchor or "ANCHOR_RIGHT")
    if info.out and GameTooltip.SetItemByID then GameTooltip:SetItemByID(info.out)
    elseif GameTooltip.SetSpellByID then GameTooltip:SetSpellByID(info.id)
    else GameTooltip:SetText(info.name) end
    if Kit.CanTryOn(info.out) then GameTooltip:AddLine("Ctrl-click: try it on", 0.6, 0.6, 0.65) end
    GameTooltip:Show()
end

local function shoppingApi()
    local A = rawget(_G, "Auctionator")
    local v1 = A and A.API and A.API.v1
    return v1 and v1.CreateShoppingList and v1.ConvertToSearchString and v1 or nil
end

local function auctionOpen()
    return (AuctionHouseFrame and AuctionHouseFrame:IsShown()) or (AuctionFrame and AuctionFrame:IsShown()) or false
end

UI.CanMakeShoppingList = function() return shoppingApi() ~= nil end

function UI.MakeShoppingList(name, items)
    local api = shoppingApi()
    if not (api and name and items) then return end
    local terms, skipped = {}, {}
    for _, e in ipairs(items) do
        local item = Data.ItemName(e.itemID)
        if not item then GW.Print("some item names are still loading. Try again in a second.") return end
        local _, from = GW.Price.Buy(e.itemID)
        if from == "vendor" then skipped[#skipped + 1] = item
        else terms[#terms + 1] = { searchString = item, isExact = true, categoryKey = "", quantity = e.count or 1 } end
    end
    if #terms == 0 then GW.Print("a vendor sells everything this needs, so there's nothing to put on a list.") return end
    local open = auctionOpen()
    local title = name .. " (Workshop)"
    local ok = pcall(function()
        local list = {}
        for i, t in ipairs(terms) do list[i] = api.ConvertToSearchString("Guild Workshop", t) end
        if open and AuctionatorTabs_Shopping then AuctionatorTabs_Shopping:Click() end
        api.CreateShoppingList("Guild Workshop", title, list)
    end)
    if not ok then GW.Print("Auctionator couldn't make the shopping list.") return end
    GW.Print("saved the shopping list \"" .. title .. "\" in Auctionator" .. (open and "." or ". It's in the Shopping tab at the auction house."))
    if #skipped > 0 then GW.Print("left out, a vendor sells it for less: " .. table.concat(skipped, ", ") .. ".") end
end

local function build(parent)
    local view = { selected = nil, mode = "known" }

    local toolbar = CreateFrame("Frame", nil, parent)
    toolbar:SetPoint("TOPLEFT", 0, 0)
    toolbar:SetPoint("TOPRIGHT", -DETAIL_W, 0)
    toolbar:SetHeight(48)
    local heading = Kit.Text(toolbar, 15, C.text)
    heading:SetPoint("LEFT", 18, 2)
    local count = Kit.Text(toolbar, 11, C.dim)
    count:SetPoint("LEFT", heading, "RIGHT", 10, -1)
    local modes = Kit.Segmented(toolbar, { { "known", "Guild can make" }, { "cooldown", "Cooldowns" }, { "missing", "Nobody makes" } },
        function(id) view.mode = id; view.selected = nil; UI:Refresh() end, 24)
    modes:SetPoint("RIGHT", -14, 0)
    count:SetPoint("RIGHT", modes, "LEFT", -8, 1)
    view.modes = modes
    modes:Select("known")

    local cols = CreateFrame("Frame", nil, parent)
    cols:SetPoint("TOPLEFT", toolbar, "BOTTOMLEFT", 0, 0)
    cols:SetPoint("TOPRIGHT", toolbar, "BOTTOMRIGHT", 0, 0)
    cols:SetHeight(20)
    local cRecipe = Kit.Heading(cols, "Recipe")
    cRecipe:SetPoint("LEFT", 18, 0)
    local cWho = Kit.Heading(cols, "Crafters")
    cWho:SetPoint("RIGHT", -84, 0)
    cWho:SetWidth(200)
    local cOn = Kit.Heading(cols, "Online")
    cOn:SetPoint("RIGHT", -22, 0)
    local sorter = Kit.Button(cols, "Sort: name", 88, 18, "flat")
    sorter:SetPoint("LEFT", cRecipe, "RIGHT", 10, 0)
    sorter.tip = "Click to sort by name or by craft profit."
    sorter:SetScript("OnClick", function()
        GW.settings.craftSort = GW.settings.craftSort ~= "profit" and "profit" or nil
        UI:Refresh()
    end)
    local rule = Kit.Rule(cols, { 1, 1, 1, 0.07 })
    rule:SetPoint("BOTTOMLEFT", 10, 0)
    rule:SetPoint("BOTTOMRIGHT", -10, 0)

    local list = Kit.List(parent, ROW_H, function(row)
        row.icon = Kit.Icon(row, 30)
        row.icon:SetPoint("LEFT", 14, 0)
        row.name = Kit.Text(row, 13, C.text)
        row.name:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 10, -1)
        row.name:SetPoint("TOPRIGHT", row, "TOPRIGHT", -300, -7)
        row.sub = Kit.Text(row, 10, C.faint)
        row.sub:SetPoint("BOTTOMLEFT", row.icon, "BOTTOMRIGHT", 10, 1)
        row.sub:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -300, 7)
        row.who = Kit.Text(row, 11, C.dim)
        row.who:SetPoint("RIGHT", row, "RIGHT", -74, 0)
        row.who:SetWidth(210)
        row.onDot = Kit.Dot(row, 7)
        row.onDot:SetPoint("RIGHT", row, "RIGHT", -44, 0)
        row.onText = Kit.Text(row, 12, C.good, { font = Kit.FONT_NUM })
        row.onText:SetPoint("LEFT", row.onDot, "RIGHT", 5, 0)
        row.sep = Kit.Tex(row, "BORDER", { 1, 1, 1, 0.035 })
        row.sep:SetHeight(1)
        row.sep:SetPoint("BOTTOMLEFT", 12, 0)
        row.sep:SetPoint("BOTTOMRIGHT", -4, 0)
        row.icon:EnableMouse(true)
        row.icon:SetScript("OnEnter", function(self)
            if row.info then showRecipeTooltip(self, row.info) end
        end)
        row.icon:SetScript("OnLeave", function() GameTooltip:Hide() end)
        row.icon:SetScript("OnMouseUp", function()
            if row.item then
                if not Kit.TryRecipe(row.info) then view:Select(row.item.id) end
            end
        end)
    end, function(row, item)
        local info = Data:RecipeInfo(item.id)
        row.info = info
        row.icon:SetIcon(info.icon)
        local q = Data.ItemQuality(info.out)
        row.icon:SetQuality(q)
        local qc = qualityColor(q)
        row.name:SetText(item.name)
        row.name:SetTextColor(qc[1], qc[2], qc[3])
        local sub = {}
        if not UI.state.line and item.line then sub[#sub + 1] = Data.ProfName(item.line) end
        if info.outCount and info.outCount > 1 then sub[#sub + 1] = "makes " .. info.outCount end
        if info.reagents and #info.reagents > 0 then sub[#sub + 1] = #info.reagents .. " reagent" .. (#info.reagents > 1 and "s" or "") end
        if Data.IsCooldown(item.id) then
            local ready = 0
            for _, key in ipairs(item.keys) do
                if Data:CooldownOf(key, item.id) == 0 then ready = ready + 1 end
            end
            sub[#sub + 1] = "|cfff9b84dcooldown|r" .. (ready > 0 and ("  ·  |cff5cdb78" .. ready .. " ready|r") or "")
        end
        local deal = GW.settings.craftProfit ~= false and GW.Price.Craft(item.id)
        if deal and deal.profit then sub[#sub + 1] = GW.Price.Signed(deal.profit) end
        row.sub:SetText(table.concat(sub, "  ·  "))
        row.who:SetText(crafterSummary(item.keys))
        local on = item.online or 0
        row.onDot:SetOnline(on > 0)
        row.onText:SetText(on > 0 and tostring(on) or "")
    end)
    list:SetPoint("TOPLEFT", cols, "BOTTOMLEFT", 0, -2)
    list:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -DETAIL_W, 0)
    list.isSelected = function(item) return item.id == view.selected end
    list.onClick = function(item, button, row)
        if Kit.TryRecipe(row.info) then return end
        view:Select(item.id)
    end

    local card = Kit.Panel(parent, C.panel, false)
    card:SetPoint("TOPRIGHT", 0, 0)
    card:SetPoint("BOTTOMRIGHT", 0, 0)
    card:SetWidth(DETAIL_W)
    local edge = Kit.Tex(card, "BORDER", { 0, 0, 0, 0.6 })
    edge:SetWidth(1)
    edge:SetPoint("TOPLEFT")
    edge:SetPoint("BOTTOMLEFT")
    local glow = card:CreateTexture(nil, "BACKGROUND", nil, 1)
    glow:SetPoint("TOPLEFT")
    glow:SetPoint("TOPRIGHT")
    glow:SetHeight(120)
    Kit.Gradient(glow, "VERTICAL", { C.panel[1], C.panel[2], C.panel[3], 0 }, { C.accent[1], C.accent[2], C.accent[3], 0.07 })

    local empty = CreateFrame("Frame", nil, card)
    empty:SetAllPoints()
    local emptyIcon = empty:CreateTexture(nil, "ARTWORK")
    emptyIcon:SetSize(64, 64)
    emptyIcon:SetPoint("CENTER", 0, 40)
    emptyIcon:SetTexture("Interface\\Icons\\Trade_BlackSmithing")
    emptyIcon:SetDesaturated(true)
    emptyIcon:SetAlpha(0.25)
    emptyIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local emptyText = Kit.Text(empty, 13, C.dim, { justify = "CENTER", wrap = true })
    emptyText:SetPoint("TOP", emptyIcon, "BOTTOM", 0, -14)
    emptyText:SetWidth(DETAIL_W - 60)
    emptyText:SetText("Pick a recipe to see what it needs and who in the guild can craft it.")
    local emptyTip = Kit.Text(empty, 11, C.faint, { justify = "CENTER", wrap = true })
    emptyTip:SetPoint("TOP", emptyText, "BOTTOM", 0, -10)
    emptyTip:SetWidth(DETAIL_W - 60)
    emptyTip:SetText("Shift-click a recipe or reagent to link it in chat. Ctrl-click gear to try it on.")

    local body = CreateFrame("Frame", nil, card)
    body:SetAllPoints()

    local bigIcon = Kit.Icon(body, 52)
    bigIcon:SetPoint("TOPLEFT", 18, -18)
    bigIcon:EnableMouse(true)
    bigIcon:SetScript("OnEnter", function(self) if view.info then showRecipeTooltip(self, view.info, "ANCHOR_LEFT") end end)
    bigIcon:SetScript("OnLeave", function() GameTooltip:Hide() end)
    bigIcon:SetScript("OnMouseUp", function() Kit.TryRecipe(view.info) end)
    local rName = Kit.Text(body, 15, C.text, { wrap = true })
    rName:SetPoint("TOPLEFT", bigIcon, "TOPRIGHT", 12, -2)
    rName:SetWidth(DETAIL_W - 18 - 52 - 12 - 16)
    rName:SetJustifyV("TOP")
    rName:SetHeight(36)
    local profIcon = body:CreateTexture(nil, "ARTWORK")
    profIcon:SetSize(14, 14)
    profIcon:SetPoint("BOTTOMLEFT", bigIcon, "BOTTOMRIGHT", 12, 1)
    profIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local profText = Kit.Text(body, 11, C.dim)
    profText:SetPoint("LEFT", profIcon, "RIGHT", 6, 0)
    profText:SetWidth(DETAIL_W - 18 - 52 - 12 - 20 - 16)

    local reagHead = Kit.Heading(body, "Reagents")
    reagHead:SetPoint("TOPLEFT", bigIcon, "BOTTOMLEFT", 0, -20)
    local learn = Kit.Button(body, "Where to learn", 104, 20, "ghost")
    learn:SetPoint("RIGHT", body, "RIGHT", -16, 0)
    learn:SetPoint("TOP", bigIcon, "BOTTOM", 0, -14)
    learn.tip = "See who teaches this recipe or where its scroll comes from."
    learn:SetScript("OnClick", function() if view.selected then GW.Sources:OpenLearn(view.selected) end end)
    local shop = Kit.Button(body, "Shopping list", 92, 20, "ghost")
    shop.tip = "Make an Auctionator shopping list with the materials for one craft."
    shop:SetScript("OnClick", function() if view.info then UI.MakeShoppingList(view.info.name, view.info.reagents) end end)
    local reagRows = {}
    for i = 1, MAX_REAGENTS do
        local r = CreateFrame("Frame", nil, body)
        r:SetHeight(22)
        r:SetPoint("TOPLEFT", reagHead, "BOTTOMLEFT", 0, -6 - (i - 1) * 24)
        r:SetPoint("RIGHT", body, "RIGHT", -16, 0)
        r.icon = Kit.Icon(r, 20)
        r.icon:SetPoint("LEFT")
        r.name = Kit.Text(r, 12, C.text)
        r.name:SetPoint("LEFT", r.icon, "RIGHT", 8, 0)
        r.name:SetPoint("RIGHT", -104, 0)
        r.count = Kit.Text(r, 12, C.accent, { justify = "RIGHT", font = Kit.FONT_NUM })
        r.count:SetPoint("RIGHT", -2, 0)
        r.bank = Kit.Text(r, 10, C.faint, { justify = "RIGHT" })
        r.bank:SetPoint("RIGHT", -40, 0)
        r.bank:SetWidth(62)
        r.find = CreateFrame("Button", nil, r)
        r.find:SetSize(16, 16)
        r.find:SetPoint("RIGHT", 0, 0)
        local pin = r.find:CreateTexture(nil, "ARTWORK")
        pin:SetAllPoints()
        pin:SetTexture("Interface\\Icons\\INV_Misc_Map_01")
        pin:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        pin:SetAlpha(0.7)
        r.find:SetScript("OnEnter", function(self)
            pin:SetAlpha(1)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText("Where to find it", 1, 1, 1)
            GameTooltip:Show()
        end)
        r.find:SetScript("OnLeave", function() pin:SetAlpha(0.7); GameTooltip:Hide() end)
        r.find:SetScript("OnClick", function() GW.Sources:OpenItem(r.itemID) end)
        r:EnableMouse(true)
        r:SetScript("OnEnter", function(self)
            if self.itemID and GameTooltip.SetItemByID then
                GameTooltip:SetOwner(self, "ANCHOR_LEFT")
                GameTooltip:SetItemByID(self.itemID)
                if GW.Bank and GW.Bank:CountOf(self.itemID) > 0 then
                    GameTooltip:AddLine("Click: see it in the guild bank", 0.6, 0.6, 0.65)
                end
                if GW.Sources:CanFind() then GameTooltip:AddLine("Right-click: where to find it", 0.6, 0.6, 0.65) end
                GameTooltip:Show()
            end
        end)
        r:SetScript("OnMouseUp", function(self, button)
            if button == "RightButton" then GW.Sources:OpenItem(self.itemID) return end
            if Kit.TryLink(self.itemID) then return end
            if self.itemID and GW.Bank and GW.Bank:CountOf(self.itemID) > 0 then UI:Open("bank", { item = self.itemID }) end
        end)
        r:SetScript("OnLeave", function() GameTooltip:Hide() end)
        reagRows[i] = r
    end
    local noReag = Kit.Text(body, 11, C.faint, { wrap = true })
    noReag:SetPoint("TOPLEFT", reagHead, "BOTTOMLEFT", 0, -8)
    noReag:SetWidth(DETAIL_W - 34)

    local money = CreateFrame("Frame", nil, body)
    money:SetSize(DETAIL_W - 34, 32)
    money:EnableMouse(true)
    money.top = Kit.Text(money, 11, C.dim)
    money.top:SetPoint("TOPLEFT")
    money.top:SetPoint("RIGHT")
    money.low = Kit.Text(money, 11, C.dim)
    money.low:SetPoint("TOPLEFT", 0, -16)
    money.low:SetPoint("RIGHT")
    money:SetScript("OnEnter", function(self)
        local deal = self.deal
        if not deal then return end
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("Craft profit", 1, 1, 1)
        for _, p in ipairs(deal.parts) do
            GameTooltip:AddDoubleLine((Data.ItemName(p.id) or "...") .. " x" .. p.n,
                p.total and (GW.Price.Short(p.total) .. (p.from == "vendor" and "  (vendor)" or "")) or "no price", 0.8, 0.8, 0.82, 1, 1, 1)
        end
        GameTooltip:AddLine(" ")
        if deal.source then GameTooltip:AddLine("Sale price: " .. deal.source, 0.6, 0.6, 0.65) end
        GameTooltip:AddLine("Profit is after the auction house's 5% cut. The deposit isn't counted.", 0.6, 0.6, 0.65, true)
        GameTooltip:Show()
    end)
    money:SetScript("OnLeave", function() GameTooltip:Hide() end)

    local function fillMoney(id)
        local deal = GW.settings.craftProfit ~= false and GW.Price.Craft(id) or nil
        money.deal = deal
        money:SetShown(deal ~= nil)
        if not deal then return false end
        local priced = deal.missing < #deal.parts
        money.top:SetText("Materials " .. (priced and GW.Price.Short(deal.cost) or "no prices")
            .. (deal.sell and ("   ·   Sells for " .. GW.Price.Short(deal.sell)) or ""))
        if deal.profit then money.low:SetText("Profit " .. GW.Price.Signed(deal.profit))
        elseif deal.missing > 0 then money.low:SetText(deal.missing .. (deal.missing == 1 and " material has" or " materials have") .. " no price yet")
        else money.low:SetText("No auction price for the result") end
        return true
    end

    local craftHead = Kit.Heading(body, "Crafters")
    local craftList = Kit.List(body, 28, function(row)
        row.dot = Kit.Dot(row, 7)
        row.dot:SetPoint("LEFT", 4, 0)
        row.class = Kit.ClassIcon(row, 16)
        row.class:SetPoint("LEFT", row.dot, "RIGHT", 7, 0)
        row.name = Kit.Text(row, 12, C.text)
        row.name:SetPoint("LEFT", row.class, "RIGHT", 7, 0)
        row.name:SetPoint("RIGHT", -110, 0)
        row.rank = Kit.Text(row, 11, C.dim, { justify = "RIGHT", font = Kit.FONT_NUM })
        row.rank:SetPoint("RIGHT", -76, 0)
        row.whisper = Kit.Button(row, "Whisper", 64, 20, "ghost")
        row.whisper:SetPoint("RIGHT", -6, 0)
        row.whisper:SetScript("OnClick", function() if row.item then Kit.Whisper(row.item.key) end end)
    end, function(row, item)
        row.dot:SetOnline(item.online)
        row.class:SetClass(item.class)
        row.class:SetDesaturated(not item.online)
        local r, g, b = GW.ClassColor(item.class)
        if item.online then row.name:SetTextColor(r, g, b) else Kit.Color(row.name, C.faint) end
        row.name:SetText(item.name)
        local skill = item.rank and item.max and (item.rank .. "/" .. item.max) or (item.rank and tostring(item.rank) or "")
        if view.selected and Data.IsCooldown(view.selected) then
            row.rank:SetText(Data.CooldownText(Data:CooldownOf(item.key, view.selected)))
        else
            row.rank:SetText(skill)
        end
        row.whisper:SetShown(item.online and item.key ~= GW.Roster:OwnKey())
    end)
    craftList:SetPoint("TOPLEFT", craftHead, "BOTTOMLEFT", -4, -6)
    craftList:SetPoint("RIGHT", body, "RIGHT", -10, 0)
    craftList.onClick = function(item, button)
        if button == "RightButton" or IsShiftKeyDown() then UI:Open("members", item.key) end
    end

    local actionBar = CreateFrame("Frame", nil, body)
    actionBar:SetPoint("BOTTOMLEFT", 14, 14)
    actionBar:SetPoint("BOTTOMRIGHT", -14, 14)
    actionBar:SetHeight(26)
    local actionRule = Kit.Rule(body)
    actionRule:SetPoint("BOTTOMLEFT", actionBar, "TOPLEFT", -14, 10)
    actionRule:SetPoint("BOTTOMRIGHT", actionBar, "TOPRIGHT", 14, 10)
    craftList:SetPoint("BOTTOM", actionRule, "TOP", 0, 2)
    local actionButtons = {}

    function view:Select(id)
        self.selected = id
        list:Refresh()
        self:Fill()
    end

    function view:Fill()
        local id = self.selected
        empty:SetShown(id == nil)
        body:SetShown(id ~= nil)
        if not id then self.info = nil return end
        local info = Data:RecipeInfo(id)
        info.keys = Data:CraftersOf(id)
        self.info = info
        bigIcon:SetIcon(info.icon)
        local q = Data.ItemQuality(info.out)
        bigIcon:SetQuality(q)
        local qc = qualityColor(q)
        rName:SetText(info.name)
        rName:SetTextColor(qc[1], qc[2], qc[3])
        local line = info.line or Data:RecipeLine(id)
        if not line and info.keys[1] then line = Data:MemberLineFor(info.keys[1], id) end
        profIcon:SetTexture(line and Data.ProfIcon(line) or nil)
        local ptext = line and Data.ProfName(line) or "Profession unknown"
        if info.outCount and info.outCount > 1 then ptext = ptext .. "  ·  makes " .. info.outCount end
        profText:SetText(ptext)

        local reags = info.reagents or {}
        for i, r in ipairs(reagRows) do
            local e = reags[i]
            if e then
                r.itemID = e.itemID
                r.icon:SetIcon(Data.ItemIcon(e.itemID))
                r.icon:SetQuality(Data.ItemQuality(e.itemID))
                local name = Data.ItemName(e.itemID)
                r.name:SetText(name or "|cff" .. Kit.Hex(C.faint) .. "loading…|r")
                if name then
                    local c = qualityColor(Data.ItemQuality(e.itemID))
                    r.name:SetTextColor(c[1], c[2], c[3])
                end
                local find = GW.Sources:CanFind()
                local shift = find and -20 or 0
                r.find:SetShown(find)
                r.count:SetPoint("RIGHT", -2 + shift, 0)
                r.bank:SetPoint("RIGHT", -40 + shift, 0)
                r.name:SetPoint("RIGHT", -104 + shift, 0)
                r.count:SetText("×" .. (e.count or 1))
                local held = GW.Bank and GW.Bank:CountOf(e.itemID) or 0
                r.bank:SetText(held > 0 and ("|cff" .. Kit.Hex(C.good) .. "bank " .. held .. "|r") or "")
                r:Show()
            else
                r:Hide()
            end
        end
        local shownReag = math.min(#reags, MAX_REAGENTS)
        if #reags == 0 then
            noReag:SetText("Not known yet. A crafter who opens this profession's window shares it.")
            noReag:Show()
        else
            noReag:Hide()
        end
        craftHead:ClearAllPoints()
        if fillMoney(id) then
            money:ClearAllPoints()
            money:SetPoint("TOPLEFT", reagRows[math.max(1, shownReag)], "BOTTOMLEFT", 0, -10)
            craftHead:SetPoint("TOPLEFT", money, "BOTTOMLEFT", 0, -12)
        elseif shownReag > 0 then
            craftHead:SetPoint("TOPLEFT", reagRows[shownReag], "BOTTOMLEFT", 0, -18)
        else
            craftHead:SetPoint("TOPLEFT", noReag, "BOTTOMLEFT", 0, -18)
        end

        local crafters = Data:SortCrafters(info.keys, line)
        local on = 0
        for _, c in ipairs(crafters) do if c.online then on = on + 1 end end
        local head = string.format("CRAFTERS  ·  %d  ·  |cff%s%d ONLINE|r", #crafters, Kit.Hex(C.good), on)
        if Data.IsCooldown(id) then
            local function when(c)
                local r = Data:CooldownOf(c.key, id)
                if r == nil then return math.huge end
                return r
            end
            table.sort(crafters, function(a, b)
                if a.online ~= b.online then return a.online end
                local wa, wb = when(a), when(b)
                if wa ~= wb then return wa < wb end
                return a.name < b.name
            end)
            local ready = 0
            for _, c in ipairs(crafters) do if Data:CooldownOf(c.key, id) == 0 then ready = ready + 1 end end
            head = head .. string.format("  ·  |cff5cdb78%d READY|r", ready)
            ptext = ptext .. "  ·  |cfff9b84dcooldown|r"
            profText:SetText(ptext)
        end
        craftHead:SetText(head)
        craftList:SetData(crafters)
        craftList:SetEmptyText("Nobody in the guild knows this yet.", "It may be a good one to learn.")

        local canLearn = GW.Sources:CanLearn(id)
        learn:SetShown(canLearn)
        shop:ClearAllPoints()
        if canLearn then shop:SetPoint("RIGHT", learn, "LEFT", -6, 0)
        else shop:SetPoint("RIGHT", learn, "RIGHT", 0, 0) end
        shop:SetShown(#reags > 0 and shoppingApi() ~= nil)

        for _, b in ipairs(actionButtons) do b:Hide() end
        local gap, defs = 6, GW.API:RecipeActions(info)
        local lineW = actionBar:GetWidth()
        if not lineW or lineW < 50 then lineW = (body:GetWidth() or 360) - 28 end
        local function measure(short)
            local total, widest = gap * (#defs - 1), 0
            for i, def in ipairs(defs) do
                local b = actionButtons[i]
                b:SetLabel(short and def.short or def.label)
                b.need = math.max(40, math.ceil(b.label:GetStringWidth()) + 16)
                b.tip = def.tooltip or (short and def.short and def.label) or nil
                total, widest = total + b.need, math.max(widest, b.need)
            end
            return total, widest
        end
        for i = #actionButtons + 1, #defs do actionButtons[i] = Kit.Button(actionBar, "", nil, 26, "ghost") end
        local total, widest = measure(false)
        if total > lineW then total, widest = measure(true) end
        local each = #defs > 0 and (lineW - gap * (#defs - 1)) / #defs or 0
        local spare = #defs > 0 and math.max(0, lineW - total) / #defs or 0
        local x, y = 0, 0
        for i, def in ipairs(defs) do
            local b = actionButtons[i]
            b:SetWidth(widest <= each and each or math.min(lineW, b.need + spare))
            b.style = i == 1 and "primary" or "ghost"
            b:Paint()
            if x > 0 and x + b:GetWidth() > lineW + 1 then x, y = 0, y + 30 end
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", x, -y)
            b:SetScript("OnClick", function() GW.SafeCall(def.onClick, info, crafters[1] and crafters[1].key) end)
            b:Show()
            x = x + b:GetWidth() + gap
        end
        actionBar:SetHeight(y + 26)
    end

    function view:SearchHint() return "Search recipes, items or crafters" end

    function view:Refresh(state)
        local hasCat = GW.API:HasCatalog()
        modes:SetShown(hasCat)
        if not hasCat then self.mode = "known" end
        local rows, offline = Data:RecipeRows(state.line, state.query, state.onlineOnly, self.mode)
        offline = offline or 0
        local canSort = GW.settings.craftProfit ~= false and GW.Price.HasAuctionSource()
        local byProfit = canSort and GW.settings.craftSort == "profit"
        sorter:SetShown(canSort)
        sorter:SetLabel(byProfit and "Sort: profit" or "Sort: name")
        if byProfit then
            local worth = {}
            for _, r in ipairs(rows) do
                local deal = GW.Price.Craft(r.id)
                worth[r.id] = deal and deal.profit or -math.huge
            end
            table.sort(rows, function(x, y)
                if worth[x.id] ~= worth[y.id] then return worth[x.id] > worth[y.id] end
                if x.name ~= y.name then return x.name < y.name end
                return x.id < y.id
            end)
        end
        list:SetData(rows, true)
        if #rows == 0 and offline > 0 then
            list:SetEmptyText(offline .. (offline == 1 and " recipe matches" or " recipes match") .. ", but no crafter is online.",
                "Untick Online only to see them.")
        elseif self.mode == "missing" then
            list:SetEmptyText("Every recipe here has a crafter in the guild.", "Nice work.")
        elseif state.line and not Data.IsCraft(state.line) then
            list:SetEmptyText(Data.ProfName(state.line) .. " is a gathering profession.", "See who has it in the Members view.")
        elseif self.mode == "cooldown" and state.query == "" then
            list:SetEmptyText("No cooldown recipes here.", "Transmutes, Mooncloth and the like show up once a guildmate who knows them syncs.")
        elseif state.query ~= "" then
            list:SetEmptyText("Nothing matches \"" .. state.query .. "\".", "Try part of the name, or a crafter's name.")
        else
            list:SetEmptyText("No recipes known yet.",
                "Recipes appear as guildmates with Guild Workshop sync. Open your own profession window to share yours.")
        end
        heading:SetText(state.line and Data.ProfName(state.line) or "All crafts")
        local ctext = string.format("%d recipe%s", #rows, #rows == 1 and "" or "s")
        if offline > 0 then ctext = ctext .. string.format("  ·  |cff%s%d hidden, crafters offline|r", Kit.Hex(C.faint), offline) end
        count:SetText(ctext)
        self:Fill()
    end

    function view:Focus(id)
        id = tonumber(id)
        if not id then return end
        UI.state.line = nil
        self.mode = "known"
        modes:Select("known")
        self.selected = id
        C_Timer.After(0, function()
            for i, item in ipairs(list.data) do
                if item.id == id then list:ScrollTo(i) break end
            end
        end)
    end

    local itemsArrived = GW.Debounce(0.3, function()
        if parent:IsVisible() then list:Refresh(); view:Fill() end
    end)
    GW:RegisterEvent("GET_ITEM_INFO_RECEIVED", function() if parent:IsVisible() then itemsArrived() end end)

    view.tour = { modes = modes, cols = cols, list = list, card = card }
    return view
end

UI:RegisterView("crafts", { label = "Crafts", tab = "crafting", tabLabel = "Crafting", order = 2, build = build })

GW.API:RegisterRecipeAction("ask-guild", {
    label = "Ask guild", order = 20,
    enabled = function(recipe) return recipe and #(recipe.keys or {}) == 0 end,
    onClick = function(recipe)
        local link = Kit.RecipeLink(recipe)
        local text = "/g Can anyone craft " .. link .. "? "
        if ChatFrameUtil and ChatFrameUtil.OpenChat then ChatFrameUtil.OpenChat(text)
        elseif ChatFrame_OpenChat then ChatFrame_OpenChat(text) end
    end,
})
