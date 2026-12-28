local _, ns = ...
local GW = ns.GW
local Kit = GW.Kit
local C = Kit.C
local UI = GW.UI
local Data = GW.Data
local Orders = GW.Orders
local Wanted = GW.Wanted

local ROW_H, DETAIL_W, MAX_ROWS = 46, 340, 8
local INNER_W = DETAIL_W - 34

local HOW = { gather = "you gather it", craft = "you can make it", have = "in your bags" }

local function nameHex(key)
    local m = GW.Roster:Get(key)
    if key == GW.Roster:OwnKey() then return "|cff" .. Kit.Hex(C.accent) .. "you|r" end
    return "|cff" .. GW.ClassHex(m and m.class) .. Orders.NameOf(key) .. "|r"
end

local function qualityRGB(item)
    local q = Data.ItemQuality(item)
    local c = q and q > 1 and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
    if c then return c.r, c.g, c.b end
    return C.text[1], C.text[2], C.text[3]
end

local function itemTip(owner, item, anchor)
    if not item then return end
    GameTooltip:SetOwner(owner, anchor or "ANCHOR_LEFT")
    Data.SetTooltip(GameTooltip, item)
    GameTooltip:Show()
end

local function progress(p)
    local need, sent, pledged = 0, 0, 0
    for _, e in ipairs(Wanted:Items(p)) do
        need = need + e.need
        sent = sent + math.min(e.need, e.sent)
        pledged = pledged + math.min(e.need, e.pledged)
    end
    return sent, pledged, need
end

local function statusOf(p)
    local st = Wanted.StateOf(p)
    if st == "done" then return "Closed", C.good end
    if st == "cancelled" then return "Cancelled", C.faint end
    if st == "expired" then return "Expired", C.faint end
    local sent, pledged, need = progress(p)
    if pledged >= need then return "All pledged", { 0.45, 0.72, 1.00, 1 } end
    return string.format("%d / %d pledged", pledged, need), { 1.00, 0.76, 0.30, 1 }
end

local function iconItem(p) return p.fr or p.it[1] end

StaticPopupDialogs["FOREVERGUILDWORKSHOP_WANTED_PLEDGE"] = {
    text = "%s", button1 = OKAY or "Okay", button2 = CANCEL or "Cancel",
    hasEditBox = true, maxLetters = 5,
    OnShow = function(self, data)
        local eb = self.editBox or self.EditBox
        if eb and data then eb:SetNumeric(true); eb:SetText(tostring(data.n or "")); eb:HighlightText() end
    end,
    OnAccept = function(self, data)
        local eb = self.editBox or self.EditBox
        local n = eb and tonumber(eb:GetText())
        if data and n then Wanted:Pledge(data.id, data.item, n) end
    end,
    EditBoxOnEnterPressed = function(self)
        local parent = self:GetParent()
        local data = parent.data
        local n = tonumber(self:GetText())
        if data and n then Wanted:Pledge(data.id, data.item, n) end
        parent:Hide()
    end,
    EditBoxOnEscapePressed = function(self) self:GetParent():Hide() end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}
StaticPopupDialogs["FOREVERGUILDWORKSHOP_WANTED_CLOSE"] = {
    text = "%s", button1 = YES or "Yes", button2 = NO or "No",
    OnAccept = function(_, data) if data then Wanted:Close(data.id, data.how) end end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

local function askPledge(p, e)
    local left = math.max(0, e.need - e.pledged + e.mine)
    local text = string.format("How many %s will you send %s?\n(%d wanted, %d pledged by others. 0 takes yours back.)",
        Orders.ItemText(e.itemID), Orders.NameOf(p.who), e.need, e.pledged - e.mine)
    StaticPopup_Show("FOREVERGUILDWORKSHOP_WANTED_PLEDGE", text, nil,
        { id = p.id, item = e.itemID, n = e.mine > 0 and e.mine or left })
end

local Part = {}
UI.WantedPart = Part
Part.IconItem = iconItem

function Part.PaintRow(row, p, w)
    local ic = iconItem(p)
    row.icon:SetIcon(Data.ItemIcon(ic))
    row.icon:SetQuality(Data.ItemQuality(ic))
    local active = Wanted.IsActive(p)
    row.icon.tex:SetDesaturated(not active)
    row.name:SetText(Wanted.ItemsText(p, 2))
    Kit.Color(row.name, active and C.text or C.faint)
    local sub = { "|cff" .. Kit.Hex(C.accent) .. "materials wanted|r", "by " .. nameHex(p.who) }
    if p.fr then sub[#sub + 1] = "for " .. (Data.ItemName(p.fr) or "…") end
    sub[#sub + 1] = GW.Ago(p.ts)
    row.sub:SetText(table.concat(sub, "  ·  "))
    local label, c = statusOf(p)
    row.pill.text:SetText(label)
    row.pill.text:SetTextColor(c[1], c[2], c[3])
    Kit.Color(row.pill.bg, c, 0.14)
    local pw = math.min(150, math.ceil(row.pill.text:GetStringWidth()) + 18)
    row.pill:SetWidth(pw)
    local s = GW:Store()
    local unseen = active and not (s and s.wantedSeen and s.wantedSeen[p.id]) and Wanted:CanHelp(p)
        and not (p.c and p.c[GW.Roster:OwnKey()])
    row.new:SetShown(unseen and true or false)
    local textW = math.max(60, w - 54 - pw - 40)
    row.name:SetWidth(textW)
    row.sub:SetWidth(textW)
end

function Part.SearchText(p)
    return (Wanted.ItemsText(p, 8) .. " " .. Orders.NameOf(p.who) .. " " .. (p.fr and Data.ItemName(p.fr) or "")):lower()
end

function Part.BuildCard(card, glow)
    local wc = {}
    local body = CreateFrame("Frame", nil, card)
    body:SetAllPoints()
    body:Hide()
    wc.body = body

    local bigIcon = Kit.Icon(body, 52)
    bigIcon:SetPoint("TOPLEFT", 18, -18)
    bigIcon:EnableMouse(true)
    bigIcon:SetScript("OnEnter", function(self) if wc.post then itemTip(self, iconItem(wc.post)) end end)
    bigIcon:SetScript("OnLeave", function() GameTooltip:Hide() end)
    bigIcon:SetScript("OnMouseUp", function() if wc.post then Kit.TryLink(iconItem(wc.post)) end end)
    local pName = Kit.Text(body, 15, C.text, { wrap = true })
    pName:SetPoint("TOPLEFT", bigIcon, "TOPRIGHT", 12, -2)
    pName:SetWidth(DETAIL_W - 18 - 52 - 12 - 16)
    pName:SetHeight(36)
    pName:SetJustifyV("TOP")
    local pSub = Kit.Text(body, 11, C.dim)
    pSub:SetPoint("BOTTOMLEFT", bigIcon, "BOTTOMRIGHT", 12, 1)
    pSub:SetWidth(DETAIL_W - 18 - 52 - 12 - 16)

    local facts = {}
    local function fact(i)
        local f = facts[i]
        if f then return f end
        f = {}
        f.label = Kit.Text(body, 11, C.faint)
        f.label:SetWidth(96)
        f.label:SetJustifyV("TOP")
        f.value = Kit.Text(body, 11, C.text, { wrap = true })
        f.value:SetWidth(INNER_W - 100)
        f.value:SetJustifyV("TOP")
        facts[i] = f
        return f
    end

    local itemHead = Kit.Heading(body, "Wanted")
    local itemRows = {}
    for i = 1, MAX_ROWS do
        local r = CreateFrame("Frame", nil, body)
        r:SetSize(INNER_W, 34)
        r.icon = Kit.Icon(r, 24)
        r.icon:SetPoint("LEFT")
        r.name = Kit.Text(r, 12, C.text)
        r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 8, 1)
        r.name:SetWidth(INNER_W - 32 - 70)
        r.sub = Kit.Text(r, 10, C.faint)
        r.sub:SetPoint("BOTTOMLEFT", r.icon, "BOTTOMRIGHT", 8, -1)
        r.sub:SetWidth(INNER_W - 32 - 70)
        r.pledge = Kit.Button(r, "Pledge", 64, 22, "ghost")
        r.pledge:SetPoint("RIGHT")
        r:EnableMouse(true)
        r:SetScript("OnEnter", function(self) itemTip(self, self.itemID) end)
        r:SetScript("OnLeave", function() GameTooltip:Hide() end)
        r:SetScript("OnMouseUp", function(self) Kit.TryLink(self.itemID) end)
        itemRows[i] = r
    end
    local giversHead = Kit.Heading(body, "Pledged by")
    local givers = Kit.Text(body, 11, C.text, { wrap = true })
    givers:SetWidth(INNER_W)
    givers:SetJustifyV("TOP")

    local actionBar = CreateFrame("Frame", nil, body)
    actionBar:SetPoint("BOTTOMLEFT", 14, 14)
    actionBar:SetPoint("BOTTOMRIGHT", -14, 14)
    actionBar:SetHeight(56)
    local actionRule = Kit.Rule(body)
    actionRule:SetPoint("BOTTOMLEFT", actionBar, "TOPLEFT", -14, 10)
    actionRule:SetPoint("BOTTOMRIGHT", actionBar, "TOPRIGHT", 14, 10)
    local actionButtons = {}

    local function actionsFor(p)
        local out, m = {}, GW.Roster:OwnKey()
        local active = Wanted.IsActive(p)
        if active and p.who == m then
            out[#out + 1] = { "Got everything", function()
                StaticPopup_Show("FOREVERGUILDWORKSHOP_WANTED_CLOSE", "Close this post? You have what you need.", nil, { id = p.id, how = "done" })
            end, true }
            out[#out + 1] = { "Cancel post", function()
                StaticPopup_Show("FOREVERGUILDWORKSHOP_WANTED_CLOSE", "Cancel this post?", nil, { id = p.id, how = "cancel" })
            end }
        elseif active and GW.GuildConfig and GW.GuildConfig:IsOfficer(m) then
            out[#out + 1] = { "Take down", function()
                StaticPopup_Show("FOREVERGUILDWORKSHOP_WANTED_CLOSE", "Take down " .. Orders.NameOf(p.who) .. "'s post?", nil,
                    { id = p.id, how = "cancel" })
            end }
        end
        if p.who ~= m then
            local mem = GW.Roster:Get(p.who)
            if mem and mem.online then
                out[#out + 1] = { "Whisper " .. Orders.NameOf(p.who), function() Kit.Whisper(p.who) end }
            end
        end
        return out
    end

    function wc:Fill(p)
        self.post = p
        body:SetShown(p ~= nil)
        if not p then return end
        local m = GW.Roster:OwnKey()
        local active = Wanted.IsActive(p)

        local ic = iconItem(p)
        bigIcon:SetIcon(Data.ItemIcon(ic))
        bigIcon:SetQuality(Data.ItemQuality(ic))
        if p.fr then
            pName:SetText("Materials for " .. (Data.ItemName(p.fr) or "…"))
            pName:SetTextColor(qualityRGB(p.fr))
        else
            pName:SetText("Materials wanted")
            Kit.Color(pName, C.text)
        end
        local label, sc = statusOf(p)
        pSub:SetText("|cff" .. Kit.Hex(sc) .. label .. "|r")
        Kit.Gradient(glow, "VERTICAL", { C.panel[1], C.panel[2], C.panel[3], 0 }, { sc[1], sc[2], sc[3], 0.10 })

        local rows = { { "Posted by", nameHex(p.who) }, { "Posted", GW.Ago(p.ts) } }
        if p.note then rows[#rows + 1] = { "Note", p.note } end
        if not active and p.by and p.by ~= p.who then rows[#rows + 1] = { "Taken down by", nameHex(p.by) } end
        local anchor = bigIcon
        for _, f in ipairs(facts) do f.label:Hide(); f.value:Hide() end
        for i, rr in ipairs(rows) do
            local f = fact(i)
            f.label:ClearAllPoints()
            f.label:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, i == 1 and -16 or -6)
            f.value:ClearAllPoints()
            f.value:SetPoint("TOPLEFT", f.label, "TOPLEFT", 100, 0)
            f.label:SetText(rr[1])
            f.value:SetText(rr[2])
            f.label:SetHeight(math.max(14, f.value:GetStringHeight()))
            f.label:Show(); f.value:Show()
            anchor = f.label
        end

        itemHead:ClearAllPoints()
        itemHead:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -18)
        local items = Wanted:Items(p)
        local last = itemHead
        for i, r in ipairs(itemRows) do
            local e = items[i]
            if e then
                r.itemID = e.itemID
                r:ClearAllPoints()
                r:SetPoint("TOPLEFT", itemHead, "BOTTOMLEFT", 0, -6 - (i - 1) * 36)
                r.icon:SetIcon(Data.ItemIcon(e.itemID))
                r.icon:SetQuality(Data.ItemQuality(e.itemID))
                r.name:SetText((Data.ItemName(e.itemID) or "|cff707784loading…|r") .. "  |cff" .. Kit.Hex(C.dim) .. "x" .. e.need .. "|r")
                r.name:SetTextColor(qualityRGB(e.itemID))
                local parts = {}
                local full = e.pledged >= e.need
                parts[#parts + 1] = string.format("|cff%s%d pledged|r", full and "5cdb78" or "f9b84d", math.min(e.pledged, 99999))
                if e.sent > 0 then parts[#parts + 1] = e.sent .. " sent" end
                if e.mine > 0 then parts[#parts + 1] = "|cff" .. Kit.Hex(C.accent) .. "yours " .. e.mine .. (e.mineSent > 0 and (" (" .. e.mineSent .. " sent)") or "") .. "|r" end
                if p.who ~= m then
                    local how = Wanted:HowICanHelp(e.itemID)
                    if how then parts[#parts + 1] = "|cff5cdb78" .. HOW[how] .. "|r" end
                end
                r.sub:SetText(table.concat(parts, "  ·  "))
                local canPledge = active and p.who ~= m
                r.pledge:SetShown(canPledge)
                if canPledge then
                    r.pledge:SetLabel(e.mine > 0 and "Change" or "Pledge")
                    r.pledge.style = (e.mine == 0 and not full and Wanted:HowICanHelp(e.itemID)) and "primary" or "ghost"
                    r.pledge:Paint()
                    r.pledge:SetScript("OnClick", function() askPledge(p, e) end)
                end
                r:Show()
                last = r
            else
                r:Hide()
            end
        end

        local gl = Wanted:Givers(p)
        giversHead:ClearAllPoints()
        giversHead:SetPoint("TOPLEFT", last, "BOTTOMLEFT", 0, -16)
        givers:ClearAllPoints()
        givers:SetPoint("TOPLEFT", giversHead, "BOTTOMLEFT", 0, -6)
        if #gl == 0 then
            givers:SetText("|cff" .. Kit.Hex(C.faint) .. (p.who == m and "Nobody yet. Guildmates who gather or make these see your post."
                or "Nobody yet.") .. "|r")
        else
            local lines = {}
            for _, g in ipairs(gl) do
                local parts = {}
                for _, x in ipairs(g.list) do
                    parts[#parts + 1] = (Data.ItemName(x.itemID) or "item") .. " " .. x.p .. (x.s > 0 and (x.s >= x.p and " (sent)" or (" (" .. x.s .. " sent)")) or "")
                end
                lines[#lines + 1] = nameHex(g.key) .. ": " .. table.concat(parts, ", ")
            end
            givers:SetText(table.concat(lines, "\n"))
        end
        local owed = active and p.who ~= m and Wanted:Owed(p) or {}
        if #owed > 0 then
            givers:SetText(givers:GetText() .. "\n\n|cff" .. Kit.Hex(C.faint)
                .. "Trade or mail them to " .. Orders.NameOf(p.who) .. "; the bar on those windows puts them in and counts them.|r")
        end

        for _, btn in ipairs(actionButtons) do btn:Hide() end
        local x, y, lineW = 0, 0, INNER_W + 6
        for i, a in ipairs(actionsFor(p)) do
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
            btn:SetScript("OnClick", a[2])
            btn:Show()
            x = x + btn:GetWidth() + 6
        end
    end

    return wc
end

GW:On("WANTED_CHANGED", "wanted-view", function() UI:RefreshSoon() end)

local DW = 400
local dialog

local function box(parent, w, numeric, maxLetters)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(w, 26)
    f.bg = Kit.Tex(f, "BACKGROUND", C.bg)
    f.bg:SetAllPoints()
    Kit.Border(f, C.border)
    local eb = CreateFrame("EditBox", nil, f)
    eb:SetPoint("TOPLEFT", 8, 0)
    eb:SetPoint("BOTTOMRIGHT", -8, 0)
    eb:SetFont(numeric and Kit.FONT_NUM or Kit.FONT, numeric and 13 or 12, "")
    eb:SetTextColor(C.text[1], C.text[2], C.text[3])
    eb:SetAutoFocus(false)
    if numeric then eb:SetNumeric(true); eb:SetJustifyH("RIGHT") end
    eb:SetMaxLetters(maxLetters or 60)
    eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    eb:SetScript("OnEditFocusGained", function() f:SetBorderColor(C.accent, 0.8) end)
    eb:SetScript("OnEditFocusLost", function() f:SetBorderColor(C.border) end)
    f.edit = eb
    return f
end

local function itemFrom(text)
    if type(text) ~= "string" then return nil end
    local id = tonumber(text:match("item:(%d+)")) or tonumber(text:match("^%s*(%d+)%s*$"))
    if id then return id end
    local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local name = text:gsub("^%s+", ""):gsub("%s+$", "")
    if name == "" then return nil end
    local _, link = getInfo(name)
    return link and tonumber(link:match("item:(%d+)")) or nil
end

local function buildDialog()
    local d = CreateFrame("Frame", "ForeverGuildWorkshopWantedDialog", UIParent)
    Kit.Scaled(d)
    d:SetSize(DW, 300)
    d:SetPoint("CENTER", 0, 40)
    d:SetFrameStrata("DIALOG")
    d:SetToplevel(true)
    d:EnableMouse(true)
    d:SetMovable(true)
    d:SetClampedToScreen(true)
    d:RegisterForDrag("LeftButton")
    d:SetScript("OnDragStart", d.StartMoving)
    d:SetScript("OnDragStop", d.StopMovingOrSizing)
    d:Hide()
    tinsert(UISpecialFrames, "ForeverGuildWorkshopWantedDialog")
    Kit.Shadow(d)
    d.bg = Kit.Tex(d, "BACKGROUND", C.panel)
    d.bg:SetAllPoints()
    Kit.Border(d, { 0, 0, 0, 1 })
    local top = d:CreateTexture(nil, "BACKGROUND", nil, 1)
    top:SetPoint("TOPLEFT")
    top:SetPoint("TOPRIGHT")
    top:SetHeight(110)
    Kit.Gradient(top, "VERTICAL", { C.panel[1], C.panel[2], C.panel[3], 0 }, { C.accent[1], C.accent[2], C.accent[3], 0.09 })
    local accent = Kit.Tex(d, "ARTWORK", C.accent, 0.8)
    accent:SetHeight(2)
    accent:SetPoint("TOPLEFT", 1, -1)
    accent:SetPoint("TOPRIGHT", -1, -1)

    local title = Kit.Heading(d, "Materials wanted")
    title:SetPoint("TOPLEFT", 20, -16)
    local close = CreateFrame("Button", nil, d)
    close:SetSize(24, 24)
    close:SetPoint("TOPRIGHT", -8, -8)
    close.x = Kit.Text(close, 16, C.dim, { justify = "CENTER" })
    close.x:SetPoint("CENTER", 0, 1)
    close.x:SetText("×")
    close:SetScript("OnClick", function() d:Hide() end)

    d.forIcon = Kit.Icon(d, 36)
    d.forIcon:SetPoint("TOPLEFT", 20, -40)
    d.forIcon:EnableMouse(true)
    d.forIcon:SetScript("OnEnter", function(self) itemTip(self, d.fr) end)
    d.forIcon:SetScript("OnLeave", function() GameTooltip:Hide() end)
    d.forName = Kit.Text(d, 14, C.text)
    d.forName:SetPoint("TOPLEFT", d.forIcon, "TOPRIGHT", 10, -2)
    d.forName:SetWidth(DW - 90)
    d.crafts = CreateFrame("Frame", nil, d)
    d.crafts:SetSize(200, 26)
    d.crafts:SetPoint("BOTTOMLEFT", d.forIcon, "BOTTOMRIGHT", 10, -6)
    local cl = Kit.Text(d.crafts, 11, C.dim)
    cl:SetPoint("LEFT")
    cl:SetText("Crafts")
    local minus = Kit.Button(d.crafts, "-", 22, 22, "ghost")
    minus:SetPoint("LEFT", cl, "RIGHT", 8, 0)
    d.craftN = Kit.Text(d.crafts, 13, C.text, { justify = "CENTER", font = Kit.FONT_NUM })
    d.craftN:SetPoint("LEFT", minus, "RIGHT", 2, 0)
    d.craftN:SetWidth(30)
    local plus = Kit.Button(d.crafts, "+", 22, 22, "ghost")
    plus:SetPoint("LEFT", d.craftN, "RIGHT", 2, 0)
    local function scale(n)
        n = math.max(1, math.min(50, n))
        if n == d.nCrafts then return end
        for _, e in ipairs(d.items) do
            if e.per then e.n = math.min(Wanted.MAX_N, e.per * n) end
        end
        d.nCrafts = n
        d:Update()
    end
    minus:SetScript("OnClick", function() scale(d.nCrafts - 1) end)
    plus:SetScript("OnClick", function() scale(d.nCrafts + 1) end)

    d.itemHead = Kit.Heading(d, "Items")
    d.rows = {}
    for i = 1, Wanted.MAX_ITEMS do
        local r = CreateFrame("Frame", nil, d)
        r:SetSize(DW - 40, 28)
        r.icon = Kit.Icon(r, 22)
        r.icon:SetPoint("LEFT")
        r.icon:EnableMouse(true)
        r.icon:SetScript("OnEnter", function(self) itemTip(self, r.itemID) end)
        r.icon:SetScript("OnLeave", function() GameTooltip:Hide() end)
        r.name = Kit.Text(r, 12, C.text)
        r.name:SetPoint("LEFT", r.icon, "RIGHT", 8, 0)
        r.name:SetWidth(DW - 40 - 30 - 70 - 30)
        r.del = Kit.Button(r, "×", 22, 22, "flat")
        r.del:SetPoint("RIGHT")
        r.n = box(r, 64, true, 5)
        r.n:SetPoint("RIGHT", r.del, "LEFT", -6, 0)
        r.n.edit:SetScript("OnTextChanged", function(self, user)
            if user and r.entry then
                r.entry.n = math.max(1, tonumber(self:GetText()) or 1)
                r.entry.per = nil
            end
        end)
        r.n.edit:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
        d.rows[i] = r
    end

    d.add = box(d, DW - 40 - 70, false, 120)
    d.addB = Kit.Button(d, "Add", 62, 26, "ghost")
    d.addB:SetPoint("LEFT", d.add, "RIGHT", 8, 0)
    d.addHint = Kit.Text(d, 10, C.faint, { wrap = true })
    d.addHint:SetWidth(DW - 40)
    d.addHint:SetPoint("TOPLEFT", d.add, "BOTTOMLEFT", 0, -4)
    d.addHint:SetText("Type a name and pick it from the list, shift-click an item, drag one here, or type its ID.")
    function d:AddItem(id, n)
        id = tonumber(id)
        if not id then return false end
        for _, e in ipairs(self.items) do
            if e.itemID == id then e.n = math.min(Wanted.MAX_N, e.n + (n or 1)); self:Update(); return true end
        end
        if #self.items >= Wanted.MAX_ITEMS then self.err:SetText("At most " .. Wanted.MAX_ITEMS .. " items in one post."); return false end
        self.items[#self.items + 1] = { itemID = id, n = n or 1 }
        self:Update()
        return true
    end
    local function addTyped()
        local id = itemFrom(d.add.edit:GetText())
        if id then
            d.add.edit:SetText("")
            d:AddItem(id, 1)
        else
            d.err:SetText("No item by that name. Try shift-clicking it, or its ID.")
        end
    end
    d.addB:SetScript("OnClick", addTyped)

    local MAX_SUGGEST = 8
    local sug = CreateFrame("Frame", nil, d)
    sug:SetFrameStrata("FULLSCREEN_DIALOG")
    sug:SetWidth(DW - 40 - 70)
    sug:Hide()
    sug.bg = Kit.Tex(sug, "BACKGROUND", C.bg)
    sug.bg:SetAllPoints()
    Kit.Border(sug, C.border)
    Kit.Shadow(sug)
    sug.rows, sug.list, sug.pick = {}, {}, 1
    for i = 1, MAX_SUGGEST do
        local b = CreateFrame("Button", nil, sug)
        b:SetHeight(22)
        b:SetPoint("TOPLEFT", 1, -1 - (i - 1) * 22)
        b:SetPoint("RIGHT", -1, 0)
        b.hl = Kit.Tex(b, "BACKGROUND", C.accent, 0.18)
        b.hl:SetAllPoints()
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetSize(16, 16)
        b.icon:SetPoint("LEFT", 6, 0)
        b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        b.text = Kit.Text(b, 12, C.text)
        b.text:SetPoint("LEFT", b.icon, "RIGHT", 6, 0)
        b.text:SetPoint("RIGHT", -6, 0)
        b:SetScript("OnEnter", function() sug.pick = i; sug:Paint() end)
        b:SetScript("OnClick", function() sug:Take(i) end)
        sug.rows[i] = b
    end
    function sug:Paint()
        for i, b in ipairs(self.rows) do
            local id = self.list[i]
            if id then
                b.icon:SetTexture(Data.ItemIcon(id))
                b.text:SetText(Data.ItemName(id) or ("item " .. id))
                b.text:SetTextColor(qualityRGB(id))
                b.hl:SetShown(i == self.pick)
                b:Show()
            else
                b:Hide()
            end
        end
        self:SetHeight(2 + #self.list * 22)
        self:SetShown(#self.list > 0)
    end
    function sug:Take(i)
        local id = self.list[i or self.pick]
        if not id then return false end
        d.add.edit:SetText("")
        self.list = {}
        self:Hide()
        d:AddItem(id, 1)
        return true
    end

    local pool, lname, waiting, lastQ
    local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    function d:Pool()
        if pool then return pool end
        pool, lname, waiting = {}, {}, {}
        local seen = {}
        local asked = 0
        local function add(id)
            id = tonumber(id)
            if not id or id <= 0 or id >= Data.ENCHANT or seen[id] then return end
            seen[id] = true
            local name = getInfo(id)
            if name then
                pool[#pool + 1] = id
                lname[id] = name:lower()
            elseif asked < 200 and C_Item and C_Item.RequestLoadItemDataByID then
                asked = asked + 1
                waiting[id] = true
                C_Item.RequestLoadItemDataByID(id)
            end
        end
        local ri = Data:ReagentIndex()
        for id in pairs(ri.usedBy or {}) do add(id) end
        for _, items in pairs(ri.lineItems or {}) do for id in pairs(items) do add(id) end end
        if GW.Bank then for id in pairs(GW.Bank:Index().byId) do add(id) end end
        local Cn = C_Container or {}
        local slotsOf = Cn.GetContainerNumSlots or GetContainerNumSlots
        local linkOf = Cn.GetContainerItemID or GetContainerItemID
        if slotsOf and linkOf then
            for bag = 0, (NUM_BAG_SLOTS or 4) do
                for slot = 1, (slotsOf(bag) or 0) do add(linkOf(bag, slot)) end
            end
        end
        return pool
    end
    function d:ResetPool() pool, lname, waiting, lastQ = nil, nil, nil, nil end

    local function suggest(force)
        local q = d.add.edit:GetText():lower():gsub("^%s+", ""):gsub("%s+$", "")
        if q == lastQ and force ~= true then return end
        lastQ = q
        sug.list, sug.pick = {}, 1
        if #q >= 2 and not q:find("|", 1, true) and not q:match("^%d+$") then
            d:Pool()
            local pre, mid = {}, {}
            for _, id in ipairs(pool) do
                local at = lname[id]:find(q, 1, true)
                if at == 1 then pre[#pre + 1] = id elseif at then mid[#mid + 1] = id end
            end
            local function byName(a, b)
                local na, nb = lname[a], lname[b]
                if #na ~= #nb then return #na < #nb end
                return na < nb
            end
            table.sort(pre, byName)
            if #pre < MAX_SUGGEST then table.sort(mid, byName) end
            for _, id in ipairs(pre) do if #sug.list < MAX_SUGGEST then sug.list[#sug.list + 1] = id end end
            for _, id in ipairs(mid) do if #sug.list < MAX_SUGGEST then sug.list[#sug.list + 1] = id end end
        end
        sug:ClearAllPoints()
        sug:SetPoint("TOPLEFT", d.add, "BOTTOMLEFT", 0, -2)
        sug:Paint()
    end
    d.Suggest = suggest
    d.add.edit:SetScript("OnTextChanged", function(_, user) if user then suggest() end end)
    d.add.edit:SetScript("OnEnterPressed", function()
        if not (sug:IsShown() and sug:Take()) then addTyped() end
    end)
    d.add.edit:SetScript("OnTabPressed", function()
        if #sug.list > 0 then sug.pick = sug.pick % #sug.list + 1; sug:Paint() end
    end)
    if d.add.edit.SetAltArrowKeyMode then d.add.edit:SetAltArrowKeyMode(false) end
    d.add.edit:SetScript("OnArrowPressed", function(_, key)
        if #sug.list == 0 then return end
        if key == "DOWN" then sug.pick = sug.pick % #sug.list + 1
        elseif key == "UP" then sug.pick = (sug.pick - 2) % #sug.list + 1 end
        sug:Paint()
    end)
    d.add.edit:SetScript("OnEscapePressed", function(self)
        if sug:IsShown() then sug:Hide() else self:ClearFocus() end
    end)
    d.add.edit:HookScript("OnEditFocusLost", function()
        C_Timer.After(0.2, function() if not d.add.edit:HasFocus() then sug:Hide() end end)
    end)
    d:HookScript("OnHide", function() sug:Hide() end)
    local suggestSoon = GW.Debounce(0.3, function() suggest(true) end)
    GW:RegisterEvent("GET_ITEM_INFO_RECEIVED", function(_, itemID)
        itemID = tonumber(itemID)
        if not (waiting and itemID and waiting[itemID]) then return end
        waiting[itemID] = nil
        local name = getInfo(itemID)
        if not name then return end
        pool[#pool + 1] = itemID
        lname[itemID] = name:lower()
        if d:IsShown() and lastQ and #lastQ >= 2 and lname[itemID]:find(lastQ, 1, true) then suggestSoon() end
    end)
    local function takeCursor()
        local kind, id = GetCursorInfo()
        if kind == "item" and id then
            ClearCursor()
            d:AddItem(id, 1)
        end
    end
    d:SetScript("OnReceiveDrag", takeCursor)
    d:SetScript("OnMouseUp", takeCursor)

    d.noteLabel = Kit.Text(d, 11, C.dim)
    d.noteLabel:SetText("Note (optional)")
    d.note = box(d, DW - 40 - 110, false, Wanted.NOTE_MAX)
    d.note:SetPoint("LEFT", d.noteLabel, "LEFT", 110, 0)
    d.note.edit:SetMaxBytes(Wanted.NOTE_MAX + 1)
    d.note.edit:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)

    local rule = Kit.Rule(d)
    rule:SetPoint("BOTTOMLEFT", 0, 58)
    rule:SetPoint("BOTTOMRIGHT", 0, 58)
    d.post = Kit.Button(d, "Post", 110, 30, "primary")
    d.post:SetPoint("BOTTOMRIGHT", -20, 16)
    local cancel = Kit.Button(d, "Cancel", 90, 30, "ghost")
    cancel:SetPoint("RIGHT", d.post, "LEFT", -8, 0)
    cancel:SetScript("OnClick", function() d:Hide() end)
    d.err = Kit.Text(d, 11, C.bad, { wrap = true })
    d.err:SetPoint("BOTTOMLEFT", 20, 22)
    d.err:SetWidth(DW - 250)

    d.post:SetScript("OnClick", function()
        local p, why = Wanted:Post(d.items, { fr = d.fr, note = d.note.edit:GetText() })
        if not p then d.err:SetText(why or "Could not post."); return end
        d:Hide()
        GW.Print("posted: looking for " .. Wanted.ItemsText(p, 8) .. ".")
        UI:Open("orders", { filter = "mine", id = p.id, sys = "wanted" })
    end)

    function d:Update()
        local y = -40
        if self.fr then
            self.forIcon:SetIcon(Data.ItemIcon(self.fr))
            self.forIcon:SetQuality(Data.ItemQuality(self.fr))
            self.forName:SetText("For " .. (Data.ItemName(self.fr) or "…"))
            self.forName:SetTextColor(qualityRGB(self.fr))
            self.craftN:SetText(tostring(self.nCrafts))
            self.forIcon:Show(); self.forName:Show(); self.crafts:Show()
            y = y - 54
        else
            self.forIcon:Hide(); self.forName:Hide(); self.crafts:Hide()
        end
        self.itemHead:ClearAllPoints()
        self.itemHead:SetPoint("TOPLEFT", 20, y)
        y = y - 18
        for i, r in ipairs(self.rows) do
            local e = self.items[i]
            if e then
                r.entry, r.itemID = e, e.itemID
                r:ClearAllPoints()
                r:SetPoint("TOPLEFT", 20, y)
                r.icon:SetIcon(Data.ItemIcon(e.itemID))
                r.icon:SetQuality(Data.ItemQuality(e.itemID))
                local held = GW.Bank and GW.Bank:CountOf(e.itemID) or 0
                r.name:SetText((Data.ItemName(e.itemID) or ("item " .. e.itemID))
                    .. (held > 0 and ("  |cff" .. Kit.Hex(C.good) .. "bank " .. held .. "|r") or ""))
                r.name:SetTextColor(qualityRGB(e.itemID))
                if not r.n.edit:HasFocus() then r.n.edit:SetText(tostring(e.n)) end
                r.del:SetScript("OnClick", function()
                    table.remove(self.items, i)
                    self:Update()
                end)
                r:Show()
                y = y - 30
            else
                r.entry = nil
                r:Hide()
            end
        end
        if #self.items == 0 then y = y - 4 end
        self.add:ClearAllPoints()
        self.add:SetPoint("TOPLEFT", 20, y - 4)
        self.add:SetShown(#self.items < Wanted.MAX_ITEMS)
        self.addB:SetShown(#self.items < Wanted.MAX_ITEMS)
        self.addHint:SetShown(#self.items < Wanted.MAX_ITEMS)
        y = y - 56
        self.noteLabel:ClearAllPoints()
        self.noteLabel:SetPoint("TOPLEFT", 20, y - 6)
        y = y - 34
        self:SetHeight(-y + 70)
        self.err:SetText("")
    end

    local function onLink(link)
        if d:IsShown() and d.add.edit:HasFocus() and type(link) == "string" then
            local id = tonumber(link:match("item:(%d+)"))
            if id then d:AddItem(id, 1) end
        end
    end
    d.add.edit.takeLink = onLink
    if type(ChatEdit_InsertLink) == "function" then hooksecurefunc("ChatEdit_InsertLink", onLink) end
    if ChatFrameUtil and type(ChatFrameUtil.InsertLink) == "function" then hooksecurefunc(ChatFrameUtil, "InsertLink", onLink) end
    return d
end

function UI:OpenWantedDialog(opts)
    opts = opts or {}
    dialog = dialog or buildDialog()
    local d = dialog
    d.fr = tonumber(opts.fr)
    d.nCrafts = math.max(1, tonumber(opts.crafts) or 1)
    d.items = {}
    for _, e in ipairs(opts.items or {}) do
        local id, n = tonumber(e.itemID or e[1]), tonumber(e.n or e[2]) or 1
        if id and #d.items < Wanted.MAX_ITEMS then
            d.items[#d.items + 1] = { itemID = id, n = n * d.nCrafts, per = opts.per and n or nil }
        end
    end
    d.add.edit:SetText("")
    d:ResetPool()
    d:Pool()
    d.note.edit:SetText("")
    d:Update()
    d:Show()
    d:Raise()
end

GW.API:RegisterRecipeAction("wanted", {
    label = "Request materials", short = "Materials", order = 6,
    enabled = function(recipe)
        if not recipe then return false end
        local info = recipe.id and Data:RecipeInfo(recipe.id)
        return info ~= nil and info.reagents ~= nil and #info.reagents > 0
    end,
    onClick = function(recipe)
        local info = Data:RecipeInfo(recipe.id)
        local items = {}
        for _, r in ipairs(info and info.reagents or {}) do items[#items + 1] = { itemID = r.itemID, n = r.count } end
        UI:OpenWantedDialog({ items = items, fr = recipe.out or Orders.EnchantItem(recipe.id), per = true })
    end,
})
