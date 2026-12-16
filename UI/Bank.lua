local _, ns = ...
local GW = ns.GW
local Kit = GW.Kit
local C = Kit.C
local UI = GW.UI
local Data = GW.Data
local Bank = GW.Bank
local Ledger = GW.BankLedger
local Req = GW.BankRequests
local Tax = GW.BankTax

local DETAIL_W = 340
local INNER_W = DETAIL_W - 34
local MAX_FACTS, MAX_TABROWS, MAX_USES, MAX_PEOPLE = 9, 8, 5, 6

local REQ_STATUS = {
    open      = { "Open",      C.accent },
    claimed   = { "Claimed",   { 0.45, 0.72, 1.00, 1 } },
    done      = { "Sent",      C.good },
    declined  = { "Declined",  C.bad },
    cancelled = { "Cancelled", C.faint },
}
local LEDGER_TEXT = {
    d = { "deposited", C.good }, w = { "withdrew", C.bad }, m = { "moved", C.dim },
    r = { "repaired for", C.warn }, b = { "bought a tab for", C.dim }, s = { "deposited", C.good },
}

local function money(c)
    c = tonumber(c) or 0
    if GetCoinTextureString then return GetCoinTextureString(math.floor(c)) end
    return Tax.Coins(c)
end

local function nameHex(key, fallback)
    local m = GW.Roster:Get(key)
    if key and key == GW.Roster:OwnKey() then return "|cff" .. Kit.Hex(C.accent) .. "you|r" end
    local n = (m and m.name) or fallback or key or "?"
    return "|cff" .. GW.ClassHex(m and m.class) .. n .. "|r"
end

local function nameOf(key) return GW.Orders.NameOf(key) end

local function itemName(id) return Data.ItemName(id) or ("Item " .. tostring(id)) end

local function qualityRGB(item)
    local q = Data.ItemQuality(item)
    local c = q and q > 1 and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
    if c then return c.r, c.g, c.b end
    return C.text[1], C.text[2], C.text[3]
end

local function tabName(tab)
    local t = (Bank.Store() or {}).tabs
    return (t and t[tab] and t[tab].name) or ("Tab " .. tab)
end

local function itemTooltip(frame, id, anchor)
    frame:EnableMouse(true)
    frame:SetScript("OnEnter", function(self)
        local item = id()
        if item and GameTooltip.SetItemByID then
            GameTooltip:SetOwner(self, anchor or "ANCHOR_RIGHT")
            GameTooltip:SetItemByID(item)
            GameTooltip:Show()
        end
    end)
    frame:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local Price = {}
local GOLD = "|TInterface\\MoneyFrame\\UI-GoldIcon:0:0:2:0|t"
local SILVER = "|TInterface\\MoneyFrame\\UI-SilverIcon:0:0:2:0|t"
local COPPER = "|TInterface\\MoneyFrame\\UI-CopperIcon:0:0:2:0|t"

function Price.Short(c)
    c = math.floor(tonumber(c) or 0)
    local g, s, k = math.floor(c / 10000), math.floor((c % 10000) / 100), c % 100
    if g > 0 then
        local gs = BreakUpLargeNumbers and BreakUpLargeNumbers(g) or tostring(g)
        return s > 0 and (gs .. GOLD .. " " .. s .. SILVER) or (gs .. GOLD)
    end
    if s > 0 then return k > 0 and (s .. SILVER .. " " .. k .. COPPER) or (s .. SILVER) end
    return k .. COPPER
end

function Price.Vendor(id)
    local info = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if not info then return nil end
    local sell = select(11, info(id))
    return (sell and sell > 0) and sell or nil
end

function Price.Auction(id)
    local api = rawget(_G, "TSM_API")
    if api and api.GetCustomPriceValue then
        local ok, v = pcall(api.GetCustomPriceValue, "dbmarket", "i:" .. id)
        if ok and type(v) == "number" and v > 0 then return v, "TSM market value" end
        ok, v = pcall(api.GetCustomPriceValue, "dbminbuyout", "i:" .. id)
        if ok and type(v) == "number" and v > 0 then return v, "TSM min buyout" end
    end
    local A = rawget(_G, "Auctionator")
    if A and A.API and A.API.v1 and A.API.v1.GetAuctionPriceByItemID then
        local ok, v = pcall(A.API.v1.GetAuctionPriceByItemID, "Guild Workshop", id)
        if ok and type(v) == "number" and v > 0 then return v, "Auctionator" end
    end
    return nil
end

function Price.HasAuctionSource()
    return rawget(_G, "TSM_API") ~= nil or rawget(_G, "Auctionator") ~= nil
end

local function build(parent)
    local view = { mode = "items", tab = 0, reqFilter = "open", ledgerFilter = "all", sel = {} }

    local toolbar = CreateFrame("Frame", nil, parent)
    toolbar:SetPoint("TOPLEFT")
    toolbar:SetPoint("TOPRIGHT", -DETAIL_W, 0)
    toolbar:SetHeight(48)
    local heading = Kit.Text(toolbar, 15, C.text)
    heading:SetPoint("LEFT", 18, 2)
    heading:SetText("Guild bank")
    local count = Kit.Text(toolbar, 11, C.dim)
    count:SetPoint("LEFT", heading, "RIGHT", 10, -1)
    local modes = Kit.Segmented(toolbar, { { "items", "Items" }, { "requests", "Requests" }, { "ledger", "Ledger" },
        { "settings", "Settings" } },
        function(id) view.mode = id; UI:Refresh() end, 24)
    modes:SetPoint("RIGHT", -14, 0)
    view.modes = modes
    modes:Select("items")
    count:SetPoint("RIGHT", modes, "LEFT", -10, 0)

    local sub = CreateFrame("Frame", nil, parent)
    sub:SetPoint("TOPLEFT", toolbar, "BOTTOMLEFT", 0, 0)
    sub:SetPoint("TOPRIGHT", toolbar, "BOTTOMRIGHT", 0, 0)
    sub:SetHeight(30)
    local rule = Kit.Rule(sub, { 1, 1, 1, 0.07 })
    rule:SetPoint("BOTTOMLEFT", 10, 0)
    rule:SetPoint("BOTTOMRIGHT", -10, 0)
    local tabPills, tabSig
    local reqPills = Kit.Segmented(sub, { { "open", "Running" }, { "mine", "Mine" }, { "all", "All" } },
        function(id) view.reqFilter = id; UI:Refresh() end, 22)
    reqPills:SetPoint("LEFT", 14, 2)
    reqPills:Select("open")
    local newReq = Kit.Button(sub, "How to ask", 90, 20, "flat")
    newReq:SetPoint("RIGHT", -12, 2)
    newReq.tip = "Pick an item in Items (or a recipe in Crafts) and press Request from bank."
    local ledgerPills = Kit.Segmented(sub, { { "all", "Everything" }, { "items", "Items" }, { "gold", "Gold" } },
        function(id) view.ledgerFilter = id; UI:Refresh() end, 22)
    ledgerPills:SetPoint("LEFT", 14, 2)
    ledgerPills:Select("all")
    local fresh = Kit.Text(sub, 10, C.faint, { justify = "RIGHT" })
    fresh:SetPoint("RIGHT", -14, 2)
    local layout = Kit.Segmented(sub, { { "grid", "Grid" }, { "list", "List" } }, function(id)
        GW.settings.bankLayout = id
        UI:Refresh()
    end, 22)
    layout:SetPoint("RIGHT", -12, 2)
    local function itemsLayout() return GW.settings.bankLayout == "list" and "list" or "grid" end

    local function makeTabPills()
        local tabs = Bank:Tabs()
        local parts = {}
        for _, t in ipairs(tabs) do parts[#parts + 1] = t.tab .. "=" .. t.name end
        local sig = table.concat(parts, "|")
        if sig == tabSig then return end
        tabSig = sig
        if tabPills then tabPills:Hide() end
        local items = { { 0, "All tabs" } }
        for _, t in ipairs(tabs) do items[#items + 1] = { t.tab, t.name } end
        tabPills = Kit.Segmented(sub, items, function(id) view.tab = id; UI:Refresh() end, 22)
        tabPills:SetPoint("LEFT", 14, 2)
        if not (Bank.Store() or { tabs = {} }).tabs[view.tab] then view.tab = 0 end
        tabPills:Select(view.tab)
    end

    local lists = {}
    local function placeList(list)
        list:SetPoint("TOPLEFT", sub, "BOTTOMLEFT", 0, -2)
        list:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -DETAIL_W, 0)
        list:Hide()
    end
    local function sep(row)
        row.sep = Kit.Tex(row, "BORDER", { 1, 1, 1, 0.035 })
        row.sep:SetHeight(1)
        row.sep:SetPoint("BOTTOMLEFT", 12, 0)
        row.sep:SetPoint("BOTTOMRIGHT", -4, 0)
    end

    lists.items = Kit.List(parent, 40, function(row)
        row.icon = Kit.Icon(row, 28)
        row.icon:SetPoint("LEFT", 14, 0)
        itemTooltip(row.icon, function() return row.item and row.item.id end)
        row.icon:SetScript("OnMouseUp", function() if row.item then view:Select(row.item) end end)
        row.name = Kit.Text(row, 13, C.text)
        row.name:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 10, 0)
        row.sub = Kit.Text(row, 10, C.faint)
        row.sub:SetPoint("BOTTOMLEFT", row.icon, "BOTTOMRIGHT", 10, 0)
        row.count = Kit.Text(row, 15, C.text, { justify = "RIGHT", font = Kit.FONT_NUM })
        row.count:SetPoint("RIGHT", -16, 0)
        row.count:SetWidth(56)
        row.ah = Kit.Text(row, 11, C.text, { justify = "RIGHT" })
        row.ah:SetPoint("RIGHT", row.count, "LEFT", -12, 0)
        row.ah:SetWidth(96)
        row.vendor = Kit.Text(row, 11, C.dim, { justify = "RIGHT" })
        row.vendor:SetPoint("RIGHT", row.ah, "LEFT", -12, 0)
        row.vendor:SetWidth(96)
        sep(row)
    end, function(row, e)
        local v, a = Price.Vendor(e.id), Price.Auction(e.id)
        row.vendor:SetText(v and Price.Short(v) or ("|cff" .. Kit.Hex(C.faint) .. "-|r"))
        row.ah:SetText(a and Price.Short(a) or ("|cff" .. Kit.Hex(C.faint) .. "-|r"))
        local w = row:GetWidth() or 400
        row.icon:SetIcon(Data.ItemIcon(e.id))
        row.icon:SetQuality(Data.ItemQuality(e.id))
        row.name:SetText(itemName(e.id))
        row.name:SetTextColor(qualityRGB(e.id))
        local n = view.tab > 0 and (e.tabs[view.tab] or 0) or e.total
        row.count:SetText(BreakUpLargeNumbers and BreakUpLargeNumbers(n) or tostring(n))
        local parts = {}
        local tabs = {}
        for tab in pairs(e.tabs) do tabs[#tabs + 1] = tab end
        table.sort(tabs)
        if view.tab == 0 then
            for _, tab in ipairs(tabs) do parts[#parts + 1] = tabName(tab) .. " " .. e.tabs[tab] end
        end
        local uses = Data:ReagentIndex().usedBy[e.id]
        if uses then parts[#parts + 1] = string.format("used in %d recipe%s", #uses, #uses == 1 and "" or "s") end
        row.sub:SetText(table.concat(parts, "  ·  "))
        row.name:SetWidth(math.max(60, w - 54 - 300))
        row.sub:SetWidth(math.max(60, w - 54 - 300))
    end)
    local hdr = CreateFrame("Frame", nil, parent)
    hdr:SetPoint("TOPLEFT", sub, "BOTTOMLEFT", 0, -2)
    hdr:SetPoint("TOPRIGHT", sub, "BOTTOMRIGHT", 0, -2)
    hdr:SetHeight(20)
    hdr:Hide()
    view.hdr = hdr
    local function sortState()
        local s = GW.settings.bankSort
        if type(s) ~= "table" or not s.key then s = { key = "name" } end
        return s
    end
    local hdrCols = {}
    local function hcol(key, label, right, w, justify, firstDesc, tip)
        local b = CreateFrame("Button", nil, hdr)
        b:SetHeight(20)
        b:SetWidth(w)
        if justify == "LEFT" then b:SetPoint("LEFT", right, 0) else b:SetPoint("RIGHT", right, 0) end
        b.text = Kit.Text(b, 10, C.faint, { justify = justify })
        b.text:SetAllPoints()
        b.label = label:upper()
        b.arrow = b:CreateTexture(nil, "ARTWORK")
        b.arrow:SetSize(12, 12)
        b:SetScript("OnClick", function()
            local s = sortState()
            if s.key == key then s.desc = not s.desc else s = { key = key, desc = firstDesc } end
            GW.settings.bankSort = s
            UI:Refresh()
        end)
        b:SetScript("OnEnter", function(self)
            Kit.Color(self.text, C.text)
            if tip then
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                GameTooltip:SetText(tip, 1, 1, 1, 1, true)
                GameTooltip:Show()
            end
        end)
        b:SetScript("OnLeave", function() hdr:Paint(); GameTooltip:Hide() end)
        b.key, b.justify = key, justify
        hdrCols[#hdrCols + 1] = b
        return b
    end
    hcol("name", "Item", 52, 200, "LEFT", false)
    hcol("count", "Count", -16, 56, "RIGHT", true)
    hcol("ah", "Auction", -84, 96, "RIGHT", true, "Price of one, from TradeSkillMaster's market value or Auctionator's last scan. Shows - when neither has seen it.")
    hcol("vendor", "Vendor", -192, 96, "RIGHT", true, "What one sells to a vendor for.")
    function hdr:Paint()
        local s = sortState()
        for _, b in ipairs(hdrCols) do
            local on = s.key == b.key
            b.text:SetText(b.label)
            Kit.Color(b.text, on and C.accent or C.faint)
            b.arrow:SetShown(on)
            if on then
                b.arrow:SetTexture(s.desc and "Interface\\Buttons\\Arrow-Down-Up" or "Interface\\Buttons\\Arrow-Up-Up")
                b.arrow:ClearAllPoints()
                local tw = math.ceil(b.text:GetStringWidth())
                if b.justify == "LEFT" then b.arrow:SetPoint("LEFT", b, "LEFT", tw + 2, s.desc and -2 or 2)
                else b.arrow:SetPoint("RIGHT", b, "RIGHT", -tw - 2, s.desc and -2 or 2) end
            end
        end
    end
    view.sortState = sortState

    lists.requests = Kit.List(parent, 46, function(row)
        row.icon = Kit.Icon(row, 30)
        row.icon:SetPoint("LEFT", 14, 0)
        itemTooltip(row.icon, function() return row.item and row.item.item end)
        row.icon:SetScript("OnMouseUp", function() if row.item then view:Select(row.item) end end)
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
        sep(row)
    end, function(row, r)
        local w = row:GetWidth() or 400
        local active = Req.ACTIVE[r.st] == true
        row.icon:SetIcon(Data.ItemIcon(r.item))
        row.icon:SetQuality(Data.ItemQuality(r.item))
        row.icon.tex:SetDesaturated(not active)
        row.name:SetText(itemName(r.item) .. "  |cff" .. Kit.Hex(C.dim) .. "×" .. r.n .. "|r")
        if active then row.name:SetTextColor(qualityRGB(r.item)) else Kit.Color(row.name, C.faint) end
        local parts = { "for " .. nameHex(r.who) }
        local held = Bank:CountOf(r.item)
        parts[#parts + 1] = held > 0 and ("bank has " .. held) or "|cffe85c52not in the bank|r"
        if r.note then parts[#parts + 1] = "\"" .. r.note .. "\"" end
        parts[#parts + 1] = GW.Ago(r.ts)
        if r.sys ~= "gw" then parts[#parts + 1] = Req:SystemLabel(r.sys) .. (r.stale and " (saved copy)" or "") end
        row.sub:SetText(table.concat(parts, "  ·  "))
        local s = REQ_STATUS[r.st] or REQ_STATUS.open
        local label = s[1]
        if r.st == "claimed" and r.by then label = nameOf(r.by) .. " sends it" end
        row.pill.text:SetText(label)
        row.pill.text:SetTextColor(s[2][1], s[2][2], s[2][3])
        Kit.Color(row.pill.bg, s[2], 0.14)
        local pw = math.min(150, math.ceil(row.pill.text:GetStringWidth()) + 18)
        row.pill:SetWidth(pw)
        row.name:SetWidth(math.max(60, w - 54 - pw - 24))
        row.sub:SetWidth(math.max(60, w - 54 - pw - 24))
    end)

    lists.ledger = Kit.List(parent, 30, function(row)
        row.icon = Kit.Icon(row, 20)
        row.icon:SetPoint("LEFT", 14, 0)
        itemTooltip(row.icon, function() return row.item and row.item.id end)
        row.text = Kit.Text(row, 11, C.text)
        row.text:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
        row.when = Kit.Text(row, 10, C.faint, { justify = "RIGHT" })
        row.when:SetPoint("RIGHT", -14, 0)
        row.when:SetWidth(70)
        sep(row)
    end, function(row, e)
        local w = row:GetWidth() or 400
        local how = LEDGER_TEXT[e.ty] or { e.ty, C.dim }
        local who = nameHex(GW.Roster:Resolve(e.n or ""), e.n or "Someone")
        local what
        if e.k == 0 then
            row.icon:SetIcon("Interface\\Icons\\INV_Misc_Coin_01")
            row.icon:SetQuality(nil)
            what = money(e.g)
        else
            row.icon:SetIcon(Data.ItemIcon(e.id))
            row.icon:SetQuality(Data.ItemQuality(e.id))
            what = (e.c or 1) .. " × " .. itemName(e.id)
            if e.ty == "m" and e.t2 then what = what .. " to " .. tabName(e.t2) end
            what = what .. "  |cff" .. Kit.Hex(C.faint) .. tabName(e.k) .. "|r"
        end
        local tax, pend = Tax:LineTax(e)
        if pend then what = what .. "  |cff" .. Kit.Hex(C.faint) .. "tax: price pending|r"
        elseif tax and tax > 0 then what = what .. "  |cff" .. Kit.Hex(C.warn) .. "tax " .. money(tax) .. "|r" end
        row.text:SetText(who .. " |cff" .. Kit.Hex(how[2]) .. how[1] .. "|r " .. what)
        row.text:SetWidth(math.max(60, w - 14 - 20 - 8 - 90))
        row.when:SetText(GW.Ago(e.t))
    end)
    local CELL, GAP, MAX_COLS = 40, 5, 30
    local gridCols, slotCell = 10, CELL
    lists.grid = Kit.List(parent, CELL + GAP, function(row)
        row.cells = {}
        for i = 1, MAX_COLS do
            local cell = Kit.Icon(row, CELL)
            cell:SetPoint("TOPLEFT", 14 + (i - 1) * (CELL + GAP), -math.floor(GAP / 2))
            cell.count = Kit.Text(cell, 11, C.text, { justify = "RIGHT", font = Kit.FONT_NUM })
            cell.count:SetPoint("BOTTOMRIGHT", -3, 3)
            cell.count:SetShadowOffset(1, -1)
            cell.count:SetShadowColor(0, 0, 0, 1)
            cell.sel = Kit.Tex(cell, "OVERLAY", C.accent, 0)
            cell.sel:SetPoint("TOPLEFT", -2, 2)
            cell.sel:SetPoint("BOTTOMRIGHT", 2, -2)
            cell.sel:SetDrawLayer("BACKGROUND", -1)
            cell.hover = Kit.Tex(cell, "OVERLAY", { 1, 1, 1, 1 }, 0)
            cell.hover:SetPoint("TOPLEFT", 1, -1)
            cell.hover:SetPoint("BOTTOMRIGHT", -1, 1)
            cell:EnableMouse(true)
            cell:SetScript("OnEnter", function(self)
                if not self.e then return end
                Kit.Color(self.hover, { 1, 1, 1, 1 }, 0.12)
                if GameTooltip.SetItemByID then
                    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                    GameTooltip:SetItemByID(self.e.id)
                    if view.tab == 0 and next(self.e.tabs, next(self.e.tabs)) then
                        GameTooltip:AddLine(" ")
                        for tab, n in pairs(self.e.tabs) do GameTooltip:AddDoubleLine(tabName(tab), n, 0.7, 0.7, 0.75, 1, 1, 1) end
                    end
                    GameTooltip:Show()
                end
            end)
            cell:SetScript("OnLeave", function(self) Kit.Color(self.hover, { 1, 1, 1, 1 }, 0); GameTooltip:Hide() end)
            cell:SetScript("OnMouseUp", function(self)
                if not self.e then return end
                if IsShiftKeyDown() then
                    local _, link = ((C_Item and C_Item.GetItemInfo) or GetItemInfo)(self.e.id)
                    if link and ChatEdit_InsertLink then ChatEdit_InsertLink(link) end
                    return
                end
                view:Select(self.e)
            end)
            row.cells[i] = cell
        end
        row:EnableMouse(false)
        row.box = CreateFrame("Frame", nil, row, BackdropTemplateMixin and "BackdropTemplate" or nil)
        row.box:SetFrameLevel(row:GetFrameLevel())
        if row.box.SetBackdrop then
            row.box:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8",
                edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12,
                insets = { left = 3, right = 3, top = 3, bottom = 3 } })
            row.box:SetBackdropColor(C.raised[1], C.raised[2], C.raised[3], 0.45)
            row.box:SetBackdropBorderColor(C.border[1], C.border[2], C.border[3], 1)
        end
        row.box:Hide()
        row.title = Kit.Text(row.box, 13, C.text)
        row.title:SetPoint("TOPLEFT", row, "TOPLEFT", 22, -18)
        row.note = Kit.Text(row.box, 11, C.dim)
        row.note:SetPoint("LEFT", row.title, "RIGHT", 10, 0)
    end, function(row, line, idx)
        local size = line.slots and slotCell or CELL
        local b = line.box
        row.title:SetText(b and b.k == 1 and b.title or "")
        row.note:SetText(b and b.k == 1 and b.note or "")
        if b and (b.k == 1 or idx == lists.grid.offset + 1) then
            local top = b.k == 1 and 10 or 0
            local cols = b.cols or Bank.COLS
            local w = cols * (size + GAP) - GAP + (b.slots and math.floor((cols - 1) / 2) * 6 or 0)
            row.box:ClearAllPoints()
            row.box:SetPoint("TOPLEFT", 6, -top)
            row.box:SetSize(w + 16, (b.n - b.k + 1) * (CELL + GAP) - top - 2)
            row.box:Show()
        else
            row.box:Hide()
        end
        for i, cell in ipairs(row.cells) do
            local x = 14 + (i - 1) * (size + GAP) + (line.slots and math.floor((i - 1) / 2) * 6 or 0)
            cell:SetSize(size, size)
            cell:ClearAllPoints()
            cell:SetPoint("TOPLEFT", x, -math.floor(GAP / 2))
            local d = i <= (line.slots and Bank.COLS or gridCols) and line[i]
            cell.e = d and d.e or nil
            if d and d.empty then
                cell.tex:SetTexture(nil)
                cell:SetQuality(nil)
                cell.count:SetText("")
                Kit.Color(cell.sel, C.accent, 0)
                cell:SetAlpha(0.45)
                cell:Show()
            elseif d then
                local e = d.e
                cell:SetIcon(Data.ItemIcon(e.id))
                cell:SetQuality(Data.ItemQuality(e.id))
                local n = d.n
                cell.count:SetText(n > 1 and (n >= 10000 and (math.floor(n / 1000) .. "k") or tostring(n)) or "")
                Kit.Color(cell.sel, C.accent, view.sel.items == e.id and 1 or 0)
                cell:SetAlpha(d.dim and 0.2 or 1)
                cell.tex:SetDesaturated(d.dim and true or false)
                cell:Show()
            else
                cell:Hide()
            end
        end
    end)
    lists.grid:HookScript("OnSizeChanged", function(self, w)
        local cols = math.max(1, math.min(MAX_COLS, math.floor(((w or 0) - 28 + GAP) / (CELL + GAP))))
        local fit = math.max(22, math.min(CELL, math.floor(((w or 0) - 28 - 36 - 13 * GAP) / 14)))
        if cols ~= gridCols or fit ~= slotCell then gridCols, slotCell = cols, fit; UI:RefreshSoon() end
    end)

    for _, list in pairs(lists) do placeList(list) end
    lists.items:ClearAllPoints()
    lists.items:SetPoint("TOPLEFT", view.hdr, "BOTTOMLEFT", 0, 0)
    lists.items:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -DETAIL_W, 0)

    local Config = GW.GuildConfig
    local settings = CreateFrame("Frame", nil, parent)
    settings:SetPoint("TOPLEFT", sub, "BOTTOMLEFT", 0, -2)
    settings:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -DETAIL_W, 0)
    settings:Hide()
    local setIntro = Kit.Text(settings, 11, C.dim, { wrap = true })
    setIntro:SetPoint("TOPLEFT", 18, -14)
    setIntro:SetPoint("RIGHT", -18, 0)
    setIntro:SetText("These rules are the same for the whole guild. Every guildmate's Guild Workshop follows them, and an officer online passes them on to anyone who logs in later.")

    local setRows = {}
    local function settingRow(i, label, who)
        local r = CreateFrame("Frame", nil, settings)
        r:SetHeight(52)
        r:SetPoint("TOPLEFT", setIntro, "BOTTOMLEFT", 0, -14 - (i - 1) * 58)
        r:SetPoint("RIGHT", settings, "RIGHT", -18, 0)
        r.bg = Kit.Tex(r, "BACKGROUND", C.raised, 0.5)
        r.bg:SetAllPoints()
        Kit.Border(r, C.border, 0.6)
        r.label = Kit.Text(r, 12, C.text)
        r.label:SetPoint("TOPLEFT", 12, -9)
        r.label:SetText(label)
        r.who = Kit.Text(r, 9, C.faint)
        r.who:SetPoint("LEFT", r.label, "RIGHT", 8, -1)
        r.who:SetText(who:upper())
        r.desc = Kit.Text(r, 10, C.dim)
        r.desc:SetPoint("BOTTOMLEFT", 12, 9)
        r.desc:SetPoint("RIGHT", -150, 0)
        setRows[i] = r
        return r
    end
    local function stepper(r, onStep)
        local plus = Kit.Button(r, "+", 24, 22, "ghost")
        plus:SetPoint("RIGHT", -10, 0)
        r.value = Kit.Text(r, 13, C.accent, { justify = "CENTER", font = Kit.FONT_NUM })
        r.value:SetPoint("RIGHT", plus, "LEFT", -4, 0)
        r.value:SetWidth(44)
        local minus = Kit.Button(r, "-", 24, 22, "ghost")
        minus:SetPoint("RIGHT", r.value, "LEFT", -4, 0)
        plus:SetScript("OnClick", function() onStep(1) end)
        minus:SetScript("OnClick", function() onStep(-1) end)
        r.plus, r.minus = plus, minus
        function r:SetEditable(on) plus:SetEnabled(on); minus:SetEnabled(on) end
    end
    local function applied(ok, why)
        if not ok then GW.Print(why) end
        UI:Refresh()
    end

    local rankRow = settingRow(1, "Officers", "guild master")
    stepper(rankRow, function(d)
        local n = math.max(0, math.min(Config.MAX_RANK, Config:Get("officerRank") + d))
        applied(Config:Set({ officerRank = n }))
    end)
    local fillRow = settingRow(2, "Who sends bank requests", "officers")
    local fillPills = Kit.Segmented(fillRow, { { "all", "Everyone" }, { "officers", "Officers" } }, function(id)
        if not Config:CanEdit("fillers") then fillRow.pills:Select(Config:Get("fillers")); return end
        applied(Config:Set({ fillers = id }))
    end, 22)
    fillPills:SetPoint("RIGHT", -10, 0)
    fillRow.pills = fillPills
    fillRow.desc:SetPoint("RIGHT", fillPills, "LEFT", -10, 0)
    local perRow = settingRow(3, "Open requests per member", "officers")
    stepper(perRow, function(d)
        local n = math.max(1, math.min(Config.MAX_PER, Config:Get("perMember") + d))
        applied(Config:Set({ perMember = n }))
    end)
    local taxRow = settingRow(4, "Bank tax", "guild master")
    stepper(taxRow, function(d)
        local n = math.max(0, math.min(Tax.MAX, Tax:Rate() + d))
        applied(Tax:Set(n))
    end)
    local setFoot = Kit.Text(settings, 10, C.faint, { wrap = true })
    setFoot:SetPoint("TOPLEFT", taxRow, "BOTTOMLEFT", 0, -12)
    setFoot:SetPoint("RIGHT", -18, 0)

    local function paintSettings()
        local names = Config.RankNames()
        local top = Config:Get("officerRank")
        local list = {}
        for i = 0, top do list[#list + 1] = names[i] or ("Rank " .. i) end
        rankRow.value:SetText("0-" .. top)
        rankRow.desc:SetText("Ranks " .. table.concat(list, ", ") .. ". They decline requests, change the rules below, make guild polls, and see the Recruit and Welcome tabs.")
        rankRow:SetEditable(Config:CanEdit("officerRank"))

        fillPills:Select(Config:Get("fillers"))
        fillRow.desc:SetText(Config:Get("fillers") == "all" and "Any member can take an item out and send it."
            or "Only officers take requested items out and send them.")

        perRow.value:SetText(tostring(Config:Get("perMember")))
        perRow.desc:SetText("How many requests one member may have waiting at once.")
        perRow:SetEditable(Config:CanEdit("perMember"))

        taxRow.value:SetText(Tax:Rate() .. "%")
        taxRow.desc:SetText(Tax:On() and "Withdrawals owe this share of the item's value, paid back in gold."
            or "Off: withdrawals are free.")
        taxRow:SetEditable(IsGuildLeader and IsGuildLeader() or false)

        local at, by = Config:SetAt()
        local me = GW.Roster:OwnKey()
        local you = (IsGuildLeader and IsGuildLeader()) and "You are the guild master: you can change all of these."
            or Config:IsOfficer(me) and "You are an officer: you can change who sends requests and how many each member may have."
            or "Only officers change these."
        setFoot:SetText(you .. "  " .. (at and ("Last changed " .. GW.Ago(at) .. (by and (" by " .. nameOf(by)) or "") .. ".")
            or "Nobody has changed them yet: these are the defaults."))
    end
    lists.items.isSelected = function(e) return view.mode == "items" and view.sel.items == e.id end
    lists.items.onClick = function(e) view:Select(e) end
    lists.requests.isSelected = function(r) return view.sel.requests == (r.sys .. ":" .. r.id) end
    lists.requests.onClick = function(r) view:Select(r) end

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
    Kit.Gradient(glow, "VERTICAL", { C.panel[1], C.panel[2], C.panel[3], 0 }, { C.accent[1], C.accent[2], C.accent[3], 0.07 })

    local empty = CreateFrame("Frame", nil, card)
    empty:SetAllPoints()
    local emptyIcon = empty:CreateTexture(nil, "ARTWORK")
    emptyIcon:SetSize(64, 64)
    emptyIcon:SetPoint("CENTER", 0, 40)
    emptyIcon:SetTexture("Interface\\Icons\\INV_Misc_Bag_10_Blue")
    emptyIcon:SetDesaturated(true)
    emptyIcon:SetAlpha(0.25)
    emptyIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local emptyText = Kit.Text(empty, 13, C.dim, { justify = "CENTER", wrap = true })
    emptyText:SetPoint("TOP", emptyIcon, "BOTTOM", 0, -14)
    emptyText:SetWidth(DETAIL_W - 60)

    local body = CreateFrame("Frame", nil, card)
    body:SetAllPoints()

    local bigIcon = Kit.Icon(body, 52)
    bigIcon:SetPoint("TOPLEFT", 18, -18)
    itemTooltip(bigIcon, function() return view.cardItem end, "ANCHOR_LEFT")
    local title = Kit.Text(body, 15, C.text, { wrap = true })
    title:SetPoint("TOPLEFT", bigIcon, "TOPRIGHT", 12, -2)
    title:SetWidth(DETAIL_W - 18 - 52 - 12 - 16)
    title:SetHeight(36)
    title:SetJustifyV("TOP")
    local subtitle = Kit.Text(body, 11, C.dim)
    subtitle:SetPoint("BOTTOMLEFT", bigIcon, "BOTTOMRIGHT", 12, 1)
    subtitle:SetWidth(DETAIL_W - 18 - 52 - 12 - 16)

    local facts = {}
    for i = 1, MAX_FACTS do
        local f = {}
        f.label = Kit.Text(body, 11, C.faint)
        f.label:SetWidth(100)
        f.label:SetJustifyV("TOP")
        f.value = Kit.Text(body, 11, C.text, { wrap = true })
        f.value:SetWidth(INNER_W - 104)
        f.value:SetJustifyV("TOP")
        f.value:SetPoint("TOPLEFT", f.label, "TOPLEFT", 104, 0)
        facts[i] = f
    end
    local heads = {}
    local function heading(i, text, anchor, gap)
        local h = heads[i]
        if not h then h = Kit.Heading(body, ""); heads[i] = h end
        h:SetText(text:upper())
        h:ClearAllPoints()
        h:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, gap or -16)
        h:Show()
        return h
    end
    local function fillFacts(rows, anchor, gap)
        for _, f in ipairs(facts) do f.label:Hide(); f.value:Hide() end
        for i, r in ipairs(rows) do
            local f = facts[i]
            if not f then break end
            f.label:ClearAllPoints()
            f.label:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, i == 1 and (gap or -14) or -6)
            f.label:SetText(r[1])
            f.value:SetText(r[2])
            f.label:SetHeight(math.max(14, f.value:GetStringHeight()))
            f.label:Show(); f.value:Show()
            anchor = f.label
        end
        return anchor
    end

    local lines = {}
    local function line(i)
        local l = lines[i]
        if l then return l end
        l = CreateFrame("Frame", nil, body)
        l:SetSize(INNER_W, 18)
        l.left = Kit.Text(l, 11, C.text)
        l.left:SetPoint("LEFT")
        l.left:SetWidth(INNER_W - 110)
        l.right = Kit.Text(l, 11, C.dim, { justify = "RIGHT" })
        l.right:SetPoint("RIGHT")
        l.right:SetWidth(106)
        lines[i] = l
        return l
    end
    local usedLines
    local function list(entries, anchor)
        for i, e in ipairs(entries) do
            usedLines = usedLines + 1
            local l = line(usedLines)
            l:ClearAllPoints()
            l:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, i == 1 and -6 or -2)
            l.left:SetText(e[1])
            l.right:SetText(e[2])
            l:Show()
            anchor = l
        end
        return anchor
    end

    local taxBox = CreateFrame("Frame", nil, body)
    taxBox:SetSize(INNER_W, 26)
    local taxLabel = Kit.Text(taxBox, 11, C.dim)
    taxLabel:SetPoint("LEFT")
    taxLabel:SetText("Set the tax")
    local taxEditFrame = CreateFrame("Frame", nil, taxBox)
    taxEditFrame:SetSize(50, 24)
    taxEditFrame:SetPoint("LEFT", 104, 0)
    taxEditFrame.bg = Kit.Tex(taxEditFrame, "BACKGROUND", C.bg)
    taxEditFrame.bg:SetAllPoints()
    Kit.Border(taxEditFrame, C.border)
    local taxEdit = CreateFrame("EditBox", nil, taxEditFrame)
    taxEdit:SetPoint("TOPLEFT", 6, 0)
    taxEdit:SetPoint("BOTTOMRIGHT", -6, 0)
    taxEdit:SetFont(Kit.FONT_NUM, 13, "")
    taxEdit:SetTextColor(C.text[1], C.text[2], C.text[3])
    taxEdit:SetAutoFocus(false)
    taxEdit:SetNumeric(true)
    taxEdit:SetMaxLetters(2)
    taxEdit:SetJustifyH("RIGHT")
    taxEdit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    local pct = Kit.Text(taxBox, 11, C.dim)
    pct:SetPoint("LEFT", taxEditFrame, "RIGHT", 4, 0)
    pct:SetText("%")
    local taxSet = Kit.Button(taxBox, "Set", 50, 22, "ghost")
    taxSet:SetPoint("LEFT", pct, "RIGHT", 8, 0)
    local function setTax()
        local ok, why = Tax:Set(tonumber(taxEdit:GetText()) or 0)
        taxEdit:ClearFocus()
        if ok then
            GW.Print(Tax:On() and string.format("bank tax set to %d%%.", Tax:Rate()) or "bank tax switched off.")
        else
            GW.Print(why)
        end
        UI:Refresh()
    end
    taxSet:SetScript("OnClick", setTax)
    taxEdit:SetScript("OnEnterPressed", setTax)

    local actionBar = CreateFrame("Frame", nil, body)
    actionBar:SetPoint("BOTTOMLEFT", 14, 14)
    actionBar:SetPoint("BOTTOMRIGHT", -14, 14)
    actionBar:SetHeight(56)
    local actionButtons = {}
    local function actions(list)
        for _, b in ipairs(actionButtons) do b:Hide() end
        local x, y = 0, 0
        for i, a in ipairs(list) do
            local btn = actionButtons[i]
            if not btn then
                btn = Kit.Button(actionBar, "", nil, 24, "ghost")
                actionButtons[i] = btn
            end
            btn:SetLabel(a[1])
            btn:SetWidth(math.max(60, math.ceil(btn.label:GetStringWidth()) + 22))
            btn.style = a[3] and "primary" or "ghost"
            btn:Paint()
            if x > 0 and x + btn:GetWidth() > INNER_W + 6 then x, y = 0, y + 30 end
            btn:ClearAllPoints()
            btn:SetPoint("BOTTOMLEFT", x, y)
            btn:SetScript("OnClick", a[2])
            btn:Show()
            x = x + btn:GetWidth() + 6
        end
    end

    local function reset()
        for _, h in ipairs(heads) do h:Hide() end
        for _, l in ipairs(lines) do l:Hide() end
        for _, f in ipairs(facts) do f.label:Hide(); f.value:Hide() end
        taxBox:Hide()
        usedLines = 0
        actions({})
    end

    local function itemCard(id)
        local e = Bank:Index().byId[id]
        view.cardItem = id
        bigIcon:Show()
        bigIcon:SetIcon(Data.ItemIcon(id))
        bigIcon:SetQuality(Data.ItemQuality(id))
        title:SetText(itemName(id))
        title:SetTextColor(qualityRGB(id))
        local total = e and e.total or 0
        subtitle:SetText(total > 0 and string.format("|cff%s%d in the guild bank|r", Kit.Hex(C.good), total)
            or "|cffe85c52not in the guild bank|r")
        local anchor = bigIcon
        if e then
            local h = heading(1, "Where", anchor, -18)
            local rows = {}
            local tabs = {}
            for tab in pairs(e.tabs) do tabs[#tabs + 1] = tab end
            table.sort(tabs)
            for i, tab in ipairs(tabs) do
                if i > MAX_TABROWS then break end
                rows[#rows + 1] = { tabName(tab), tostring(e.tabs[tab]) }
            end
            anchor = list(rows, h)
        end
        do
            local v, a, src = Price.Vendor(id), Price.Auction(id)
            local h = heading(5, src and ("Value each  ·  auction from " .. src) or "Value each", anchor)
            local faint = "|cff" .. Kit.Hex(C.faint)
            local function allOf(p) return (total > 1 and p) and ("  " .. faint .. "all " .. total .. ": " .. Price.Short(p * total) .. "|r") or "" end
            anchor = list({
                { "Auction" .. allOf(a), a and Price.Short(a) or (faint .. "no data|r") },
                { "Vendor" .. allOf(v), v and Price.Short(v) or (faint .. "can't sell|r") },
            }, h)
        end
        local uses = Data:ReagentIndex().usedBy[id]
        if uses and #uses > 0 then
            local h = heading(2, string.format("Used in %d recipe%s", #uses, #uses == 1 and "" or "s"), anchor)
            local rows = {}
            local sorted = {}
            for _, rid in ipairs(uses) do sorted[#sorted + 1] = { id = rid, n = #Data:CraftersOf(rid) } end
            table.sort(sorted, function(a, b) return a.n > b.n end)
            for i, s in ipairs(sorted) do
                if i > MAX_USES then break end
                local info = Data:RecipeInfo(s.id)
                rows[#rows + 1] = { info.name or ("Recipe " .. s.id),
                    s.n > 0 and string.format("%d crafter%s", s.n, s.n == 1 and "" or "s") or "|cff707784nobody|r" }
            end
            anchor = list(rows, h)
        end
        local taken = Ledger:Rows({ item = id })
        local outs = {}
        for _, l in ipairs(taken) do
            if l.ty == "w" then outs[#outs + 1] = l end
            if #outs >= 3 then break end
        end
        if #outs > 0 then
            local h = heading(3, "Taken lately", anchor)
            local rows = {}
            for _, l in ipairs(outs) do rows[#rows + 1] = { nameHex(GW.Roster:Resolve(l.n or ""), l.n) .. "  ×" .. (l.c or 1), GW.Ago(l.t) } end
            anchor = list(rows, h)
        end
        if Tax:On() or Tax:CustomPrice(id) then
            local h = heading(4, "Tax price", anchor)
            local price, from = Tax:PriceAt(id)
            local rows
            if not price then
                rows = { { "No officer price yet", "|cff707784pending|r" } }
            else
                local src = from.c and "Set by " or (from.s == "t" and "TSM price from " or "Auctionator price from ")
                rows = { { src .. nameOf(from.by) .. ", " .. date("%b %d", from.at), money(price) .. " each" } }
            end
            anchor = list(rows, h)
        end
        local buttons = {
            { "Request from bank", function() UI:RequestFromBank(id) end, true },
            { "Link in chat", function()
                local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
                local _, link = getInfo(id)
                if link and ChatEdit_InsertLink and not ChatEdit_InsertLink(link) and ChatFrame_OpenChat then ChatFrame_OpenChat(link) end
            end },
        }
        local Tools = GW.BankTools
        if Tools:CanUse() and e then
            local marked = Tools:IsMarked(id)
            buttons[#buttons + 1] = { marked and "Unmark cleanup" or "Mark for cleanup", function()
                Tools:Mark(id, not marked)
                UI:Refresh()
            end }
        end
        if Tools:IsMarked(id) then
            subtitle:SetText(subtitle:GetText() .. "  ·  |cfff9b84dmarked for cleanup|r")
        end
        if GW.BankRequests:IsOfficer(GW.Roster:OwnKey()) then
            buttons[#buttons + 1] = { "Set tax price", function() UI:SetTaxPrice(id) end }
            if Tax:CustomPrice(id) then
                buttons[#buttons + 1] = { "Remove tax price", function()
                    local ok, why = Tax:SetPrice(id, 0)
                    if not ok then GW.Print(why) end
                    UI:Refresh()
                end }
            end
        end
        actions(buttons)
    end

    local function requestCard(r)
        view.cardItem = r.item
        bigIcon:Show()
        bigIcon:SetIcon(Data.ItemIcon(r.item))
        bigIcon:SetQuality(Data.ItemQuality(r.item))
        title:SetText(itemName(r.item) .. "  ×" .. r.n)
        title:SetTextColor(qualityRGB(r.item))
        local s = REQ_STATUS[r.st] or REQ_STATUS.open
        subtitle:SetText("|cff" .. Kit.Hex(s[2]) .. s[1] .. "|r" .. (r.sys ~= "gw" and ("  ·  " .. Req:SystemLabel(r.sys)
            .. (r.stale and " (saved copy)" or "")) or ""))
        local rows = { { "Asked by", nameHex(r.who) } }
        if r.st == "claimed" and r.by then rows[#rows + 1] = { "Sent by", nameHex(r.by) }
        elseif r.by and not Req.ACTIVE[r.st] then rows[#rows + 1] = { "Closed by", nameHex(r.by) } end
        local held = Bank:CountOf(r.item)
        rows[#rows + 1] = { "The bank has", held > 0 and tostring(held) or "|cffe85c52none|r" }
        if r.note then rows[#rows + 1] = { "Note", r.note } end
        rows[#rows + 1] = { "Asked", GW.Ago(r.ts) }
        if r.st == "claimed" and r.by == GW.Roster:OwnKey() then
            rows[#rows + 1] = { "Next", "Take it out at the guild bank (the bar there does it), then mail or trade it." }
        end
        fillFacts(rows, bigIcon, -18)
        local list = {}
        for _, a in ipairs(Req:ActionsFor(r)) do
            local what = a[2]
            list[#list + 1] = { a[1], function()
                if what == "decline" or what == "cancel" then
                    StaticPopup_Show("FOREVERGUILDWORKSHOP_CONFIRM_REQ", what == "cancel" and "Cancel this request?" or "Decline this request?",
                        nil, { req = r, what = what })
                else
                    Req:Act(r, what)
                end
            end, a[3] }
        end
        local other = (r.who ~= GW.Roster:OwnKey() and r.who) or (r.by ~= GW.Roster:OwnKey() and r.by) or nil
        local m = other and GW.Roster:Get(other)
        if m and m.online then list[#list + 1] = { "Whisper " .. m.name, function() Kit.Whisper(other) end } end
        actions(list)
    end

    local function ledgerCard()
        view.cardItem = nil
        bigIcon:Show()
        bigIcon:SetIcon("Interface\\Icons\\INV_Misc_Coin_02")
        bigIcon:SetQuality(nil)
        local m, mts, mby = Bank:Money()
        title:SetText(m and money(m) or "Gold not read yet")
        Kit.Color(title, C.text)
        local week = m and Bank:MoneyAt(GW.Now() - 7 * 86400)
        local delta = week and (m - week)
        subtitle:SetText((delta and delta ~= 0) and string.format("|cff%s%s%s|r this week  ·  read %s",
            delta > 0 and "5cdb78" or "e85c52", delta > 0 and "+" or "-", money(math.abs(delta)), GW.Ago(mts))
            or (mts and ("read " .. GW.Ago(mts) .. (mby and (" by " .. nameOf(mby)) or "")) or ""))
        local anchor = bigIcon
        local h = heading(1, Tax:On() and string.format("Bank tax  ·  %d%% since %s", Tax:Rate(), date("%b %d", Tax:Since())) or "Bank tax  ·  off", anchor, -18)
        anchor = h
        if Tax:On() then
            local rows = { { "You owe", Tax:MyOwed() > 0 and ("|cfff9b84d" .. money(Tax:MyOwed()) .. "|r") or "|cff5cdb78nothing|r" } }
            local pend = 0
            for _, r in ipairs(Tax:Balances()) do pend = pend + (r.pending or 0) end
            if pend > 0 then
                rows[#rows + 1] = { "Price pending", string.format("%d withdrawal%s, counted once an officer shares a price", pend, pend == 1 and "" or "s") }
            end
            anchor = fillFacts(rows, h, -6)
            local owing = {}
            for _, r in ipairs(Tax:Balances()) do
                if r.owed > 0 and #owing < MAX_PEOPLE then owing[#owing + 1] = { nameHex(r.key, r.name), money(r.owed) } end
            end
            if #owing > 0 then anchor = list(owing, anchor) end
        else
            local note = facts[1]
            fillFacts({ { "", "Withdrawals are free. The guild master can set a share of each item's value to pay back in gold." } }, h, -6)
            anchor = note.label
        end
        if IsGuildLeader and IsGuildLeader() then
            taxBox:ClearAllPoints()
            taxBox:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -8)
            taxEdit:SetText(tostring(Tax:Rate()))
            taxBox:Show()
            anchor = taxBox
        end
        local top = {}
        for _, r in ipairs(Ledger:Contributions(30)) do
            if (r.dg > 0 or r.di > 0) and #top < MAX_PEOPLE then
                local parts = {}
                if r.dg > 0 then parts[#parts + 1] = money(r.dg) end
                if r.di > 0 then parts[#parts + 1] = r.di .. " items" end
                top[#top + 1] = { nameHex(GW.Roster:Resolve(r.n), r.n), table.concat(parts, " + ") }
            end
        end
        if #top > 0 then
            local hh = heading(2, "Gave the most  ·  30 days", anchor)
            list(top, hh)
        end
    end

    local function shownList(mode)
        if mode == "items" then return itemsLayout() == "grid" and "grid" or "items" end
        return lists[mode] and mode or nil
    end

    function view:Select(x)
        if self.mode == "items" then self.sel.items = x.id
        elseif self.mode == "requests" then self.sel.requests = x.sys .. ":" .. x.id end
        local id = shownList(self.mode)
        if id then lists[id]:Refresh() end
        self:Fill()
    end

    function view:Fill()
        reset()
        local ok = false
        if self.mode == "items" and self.sel.items then
            itemCard(self.sel.items)
            ok = true
        elseif self.mode == "requests" and self.sel.requests then
            for _, r in ipairs(Req:All()) do
                if r.sys .. ":" .. r.id == self.sel.requests then requestCard(r); ok = true break end
            end
        elseif self.mode == "ledger" then
            ledgerCard()
            ok = true
        end
        empty:SetShown(not ok)
        body:SetShown(ok)
        if not ok then
            emptyText:SetText(self.mode == "requests" and "Pick a request to see it and send it."
                or self.mode == "settings" and "Officers: guild ranks 0 up to the setting on the left.\n\nOnly the guild master decides who counts as an officer, so an officer cannot make more officers."
                or "Pick an item to see where it is, what uses it, and to ask the bank for some.\n\nShift-click an item in the grid to link it.")
        end
    end

    local HINTS = { items = "Search the bank's items", requests = "Search requests by item or name",
        ledger = "Search the ledger by item or name" }
    function view:SearchHint() return HINTS[self.mode] end

    function view:Refresh(state)
        local showing = shownList(self.mode)
        for id, l in pairs(lists) do l:SetShown(id == showing) end
        settings:SetShown(self.mode == "settings")
        layout:SetShown(self.mode == "items")
        layout:Select(itemsLayout())
        modes:Select(self.mode)
        if tabPills then tabPills:SetShown(self.mode == "items") end
        reqPills:SetShown(self.mode == "requests")
        newReq:SetShown(self.mode == "requests")
        ledgerPills:SetShown(self.mode == "ledger")
        self.hdr:SetShown(self.mode == "items" and itemsLayout() == "list")
        local q = state.query ~= "" and state.query:lower() or nil
        local ts, by = Bank:Newest()
        fresh:SetShown(self.mode == "items" or self.mode == "ledger")
        fresh:ClearAllPoints()
        if self.mode == "items" then fresh:SetPoint("RIGHT", layout, "LEFT", -10, 0) else fresh:SetPoint("RIGHT", -14, 2) end
        fresh:SetText(ts > 0 and ("read " .. GW.Ago(ts) .. (by and (" by " .. nameOf(by)) or "")) or "")
        local waiting = Req:WaitingCount()
        modes:SetLabel("requests", waiting > 0 and ("Requests (" .. waiting .. ")") or "Requests")

        if self.mode == "items" then
            makeTabPills()
            tabPills:SetShown(true)
            local lineSet = state.line and Data:ReagentIndex().lineItems[state.line]
            local rows = {}
            for _, e in ipairs(Bank:Index().list) do
                local take = (self.tab == 0 or e.tabs[self.tab])
                    and (not state.line or (lineSet and lineSet[e.id]) or Data.GatheredBy(state.line, e.id))
                if take and q then take = itemName(e.id):lower():find(q, 1, true) ~= nil end
                if take then rows[#rows + 1] = e end
            end
            local s = self.sortState()
            local listMode = itemsLayout() == "list"
            self.hdr:SetShown(listMode)
            if listMode then self.hdr:Paint() end
            local val = {}
            if listMode and s.key ~= "name" then
                for _, e in ipairs(rows) do
                    if s.key == "count" then val[e.id] = self.tab > 0 and (e.tabs[self.tab] or 0) or e.total
                    elseif s.key == "vendor" then val[e.id] = Price.Vendor(e.id)
                    else val[e.id] = Price.Auction(e.id) end
                end
            end
            table.sort(rows, function(a, b)
                if listMode and s.key ~= "name" then
                    local av, bv = val[a.id], val[b.id]
                    if (av == nil) ~= (bv == nil) then return av ~= nil end
                    if av and av ~= bv then
                        if s.desc then return av > bv end
                        return av < bv
                    end
                end
                local an, bn = itemName(a.id), itemName(b.id)
                if an ~= bn then
                    if listMode and s.key == "name" and s.desc then return an > bn end
                    return an < bn
                end
                return a.id < b.id
            end)
            lists.items:SetData(rows, true)
            local lines = {}
            local shown = {}
            for _, e in ipairs(rows) do shown[e.id] = true end
            local byId = Bank:Index().byId
            local function slotLines(slots, box)
                for r = 1, Bank.ROWS do
                    local l = { slots = true }
                    for c = 1, Bank.COLS do
                        local s = slots[(c - 1) * Bank.ROWS + r]
                        local e = s and byId[s[1]]
                        l[c] = e and { e = e, n = s[2], dim = not shown[s[1]] } or { empty = true }
                    end
                    if box then l.box = { k = r + 1, n = box.n, slots = true } end
                    lines[#lines + 1] = l
                end
            end
            local slots = self.tab > 0 and Bank:Slots(self.tab)
            if slots then
                slotLines(slots)
            elseif self.tab == 0 then
                for _, t in ipairs(Bank:Tabs()) do
                    local ts = Bank:Slots(t.tab)
                    local mine, stacks = {}, 0
                    for _, e in ipairs(rows) do
                        if e.tabs[t.tab] then mine[#mine + 1] = e end
                    end
                    if ts then for _ in pairs(ts) do stacks = stacks + 1 end end
                    local note = string.format("%d item%s", #mine, #mine == 1 and "" or "s")
                        .. (ts and string.format(" · %d of %d slots", stacks, Bank.SLOTS) or "")
                    if (q or lineSet) and #mine == 0 then
                    elseif ts then
                        local box = { n = Bank.ROWS + 1 }
                        lines[#lines + 1] = { box = { k = 1, n = box.n, slots = true, title = t.name, note = note } }
                        slotLines(ts, box)
                    elseif #mine > 0 then
                        local cols = math.min(gridCols, Bank.COLS)
                        local n = 1 + math.ceil(#mine / cols)
                        lines[#lines + 1] = { box = { k = 1, n = n, cols = cols, title = t.name, note = note } }
                        for i = 1, #mine, cols do
                            local l = { box = { k = 2 + (i - 1) / cols, n = n, cols = cols } }
                            for j = i, math.min(#mine, i + cols - 1) do
                                l[#l + 1] = { e = mine[j], n = mine[j].tabs[t.tab] or 0 }
                            end
                            lines[#lines + 1] = l
                        end
                    end
                end
            else
                for i = 1, #rows, gridCols do
                    local l = {}
                    for j = i, math.min(#rows, i + gridCols - 1) do
                        local e = rows[j]
                        l[#l + 1] = { e = e, n = self.tab > 0 and (e.tabs[self.tab] or 0) or e.total }
                    end
                    lines[#lines + 1] = l
                end
            end
            lists.grid:SetData(lines, true)
            local a, b
            if not Bank.Available() and not Bank:HasData() then
                a, b = "This realm has no guild bank.", "Guild banks are up to the server."
            elseif not Bank:HasData() then
                a, b = "Nobody has shared the guild bank yet.",
                    "Open it once at a guild banker with Guild Workshop; every guildmate gets a copy."
            elseif lineSet then
                a, b = "Nothing for " .. Data.ProfName(state.line) .. " in the bank.", "Pick All professions on the left to see everything."
            else
                a = "Nothing matches."
            end
            lists.items:SetEmptyText(a, b)
            lists.grid:SetEmptyText(a, b)
            count:SetText(string.format("%d item%s", #rows, #rows == 1 and "" or "s"))
            if state.line and not lineSet and not ({ [182] = 1, [186] = 1, [393] = 1, [356] = 1 })[state.line] then
                count:SetText(string.format("%d items  ·  |cff%sno %s recipes known yet: someone with it opens its window with Guild Workshop|r",
                    #rows, Kit.Hex(C.warn), Data.ProfName(state.line)))
            end
        elseif self.mode == "requests" then
            local rows = {}
            for _, r in ipairs(Req:Rows(self.reqFilter)) do
                local take = true
                if q then take = (itemName(r.item) .. " " .. nameOf(r.who)):lower():find(q, 1, true) ~= nil end
                if take then rows[#rows + 1] = r end
            end
            lists.requests:SetData(rows, true)
            lists.requests:SetEmptyText(self.reqFilter == "mine" and "You have not asked the bank for anything."
                or "No requests.", "Pick an item in Items and press Request from bank.")
            count:SetText(string.format("%d request%s", #rows, #rows == 1 and "" or "s"))
        elseif self.mode == "settings" then
            paintSettings()
            count:SetText("")
        else
            local opts = {}
            local rows = {}
            for _, e in ipairs(Ledger:Rows(opts)) do
                local take = self.ledgerFilter == "all" or (self.ledgerFilter == "gold" and e.k == 0)
                    or (self.ledgerFilter == "items" and e.k ~= 0)
                if take and q then
                    take = ((e.n or "") .. " " .. (e.id and itemName(e.id) or "")):lower():find(q, 1, true) ~= nil
                end
                if take then rows[#rows + 1] = e end
            end
            lists.ledger:SetData(rows, true)
            lists.ledger:SetEmptyText("No ledger yet.", "The ledger fills each time someone opens the guild bank with Guild Workshop.")
            count:SetText(string.format("%d line%s", #rows, #rows == 1 and "" or "s"))
        end
        self:Fill()
    end

    function view:Focus(arg)
        if type(arg) == "table" then
            self.mode = arg.mode or self.mode
            if arg.item then self.mode, self.sel.items = "items", arg.item end
            if arg.request then self.mode, self.sel.requests = "requests", arg.request end
        end
    end

    GW:On("BANK_CHANGED", "bank-view", function() if parent:IsVisible() then UI:RefreshSoon() end end)
    GW:On("BANK_REQUESTS_CHANGED", "bank-view", function() UI:RefreshSoon() end)
    GW:On("GUILD_CONFIG_CHANGED", "bank-view", function() if parent:IsVisible() then UI:RefreshSoon() end end)
    GW:On("BANK_TOOLS_CHANGED", "bank-view", function() if parent:IsVisible() then UI:RefreshSoon() end end)
    GW:RegisterEvent("GET_ITEM_INFO_RECEIVED", function() if parent:IsVisible() then UI:RefreshSoon() end end)
    view.tour = { modes = modes, sub = sub, card = card, settings = settings,
        list = function() local id = shownList(view.mode); return id and lists[id] end }
    return view
end

UI:RegisterView("bank", { label = "Bank", order = 4, build = build })

StaticPopupDialogs["FOREVERGUILDWORKSHOP_CONFIRM_REQ"] = {
    text = "%s", button1 = YES or "Yes", button2 = NO or "No",
    OnAccept = function(_, data) if data then Req:Act(data.req, data.what) end end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

StaticPopupDialogs["FOREVERGUILDWORKSHOP_BANK_REQUEST"] = {
    text = "How many %s do you want from the guild bank?",
    button1 = ACCEPT or "Ask", button2 = CANCEL or "Cancel",
    hasEditBox = true, maxLetters = 4,
    OnShow = function(self)
        local eb = self.editBox or self.EditBox or (self.GetEditBox and self:GetEditBox())
        if eb then eb:SetNumeric(true); eb:SetText("1"); eb:HighlightText(); eb:SetFocus() end
    end,
    OnAccept = function(self, data)
        local eb = self.editBox or self.EditBox or (self.GetEditBox and self:GetEditBox())
        local n = eb and tonumber(eb:GetText()) or 1
        local r, why = Req:Place(data.item, n)
        if r then
            GW.Print(string.format("asked the guild bank for %s x%d.", GW.Orders.ItemText(data.item), r.n))
            UI:Open("bank", { request = "gw:" .. r.id })
        else
            GW.Print(why)
        end
    end,
    EditBoxOnEnterPressed = function(self)
        local parentDialog = self:GetParent()
        StaticPopupDialogs.FOREVERGUILDWORKSHOP_BANK_REQUEST.OnAccept(parentDialog, parentDialog.data)
        parentDialog:Hide()
    end,
    EditBoxOnEscapePressed = function(self) self:GetParent():Hide() end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

local function parseMoney(s)
    s = strtrim(tostring(s or "")):lower()
    if s == "" then return nil end
    local plain = tonumber(s)
    if plain then return plain >= 0 and math.floor(plain * 10000 + 0.5) or nil end
    local total, any = 0, false
    for n, unit in s:gmatch("([%d%.]+)%s*([gsc])") do
        local v = tonumber(n)
        if not v then return nil end
        total, any = total + v * (unit == "g" and 10000 or unit == "s" and 100 or 1), true
    end
    return any and math.floor(total + 0.5) or nil
end

StaticPopupDialogs["FOREVERGUILDWORKSHOP_TAX_PRICE"] = {
    text = "Tax price for one %s (for example 4g 20s, or 4.2 for gold). It is used from now on, and for withdrawals still pending.",
    button1 = ACCEPT or "Set", button2 = CANCEL or "Cancel",
    hasEditBox = true, maxLetters = 20,
    OnShow = function(self)
        local eb = self.editBox or self.EditBox or (self.GetEditBox and self:GetEditBox())
        if eb then eb:SetText(""); eb:SetFocus() end
    end,
    OnAccept = function(self, data)
        local eb = self.editBox or self.EditBox or (self.GetEditBox and self:GetEditBox())
        local copper = parseMoney(eb and eb:GetText())
        if not copper or copper <= 0 then GW.Print("That isn't a price. Try 4g 20s, or 4.2 for gold.") return end
        local ok, why = GW.BankTax:SetPrice(data.item, copper)
        GW.Print(ok and ("tax price of " .. (Data.ItemName(data.item) or "the item") .. " set to " .. GW.BankTax.Coins(copper) .. ".") or why)
        UI:Refresh()
    end,
    EditBoxOnEnterPressed = function(self)
        local parentDialog = self:GetParent()
        StaticPopupDialogs.FOREVERGUILDWORKSHOP_TAX_PRICE.OnAccept(parentDialog, parentDialog.data)
        parentDialog:Hide()
    end,
    EditBoxOnEscapePressed = function(self) self:GetParent():Hide() end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

function UI:SetTaxPrice(itemID)
    itemID = tonumber(itemID)
    if not itemID then return end
    StaticPopup_Show("FOREVERGUILDWORKSHOP_TAX_PRICE", Data.ItemName(itemID) or ("item " .. itemID), nil, { item = itemID })
end

function UI:RequestFromBank(itemID)
    itemID = tonumber(itemID)
    if not itemID then return end
    StaticPopup_Show("FOREVERGUILDWORKSHOP_BANK_REQUEST", Data.ItemName(itemID) or ("item " .. itemID), nil, { item = itemID })
end

local shown
local function paintTab()
    if not UI.tabs then return end
    local n = Req:WaitingCount()
    if n == shown then return end
    shown = n
    UI.tabs:SetLabel("bank", n > 0 and ("Bank (" .. n .. ")") or "Bank")
    UI:LayoutHeader()
end
hooksecurefunc(UI, "Refresh", paintTab)
GW:On("BANK_REQUESTS_CHANGED", "bank-tab", paintTab)

GW.API:RegisterRecipeAction("bank-request", {
    label = "Request from bank", order = 7,
    enabled = function(recipe) return recipe and recipe.out ~= nil and Bank:CountOf(recipe.out) > 0 end,
    onClick = function(recipe) UI:RequestFromBank(recipe.out) end,
})
