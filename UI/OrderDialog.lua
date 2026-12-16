local _, ns = ...
local GW = ns.GW
local Kit = GW.Kit
local C = Kit.C
local UI = GW.UI
local Data = GW.Data
local Orders = GW.Orders

local W, H = 380, 470

local function numberBox(parent, w, maxLetters)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(w, 26)
    f.bg = Kit.Tex(f, "BACKGROUND", C.bg)
    f.bg:SetAllPoints()
    Kit.Border(f, C.border)
    local eb = CreateFrame("EditBox", nil, f)
    eb:SetPoint("TOPLEFT", 8, 0)
    eb:SetPoint("BOTTOMRIGHT", -8, 0)
    eb:SetFont(Kit.FONT_NUM, 13, "")
    eb:SetTextColor(C.text[1], C.text[2], C.text[3])
    eb:SetAutoFocus(false)
    eb:SetNumeric(true)
    eb:SetMaxLetters(maxLetters or 6)
    eb:SetJustifyH("RIGHT")
    eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    eb:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    eb:SetScript("OnEditFocusGained", function() f:SetBorderColor(C.accent, 0.8) end)
    eb:SetScript("OnEditFocusLost", function() f:SetBorderColor(C.border) end)
    f.edit = eb
    return f
end

local function label(parent, text)
    local fs = Kit.Text(parent, 11, C.dim)
    fs:SetText(text)
    return fs
end

local dialog

local function build()
    local d = CreateFrame("Frame", "ForeverGuildWorkshopOrderDialog", UIParent)
    Kit.Scaled(d)
    d:SetSize(W, H)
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
    tinsert(UISpecialFrames, "ForeverGuildWorkshopOrderDialog")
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

    local title = Kit.Heading(d, "Request a craft")
    title:SetPoint("TOPLEFT", 20, -16)
    local close = CreateFrame("Button", nil, d)
    close:SetSize(24, 24)
    close:SetPoint("TOPRIGHT", -8, -8)
    close.x = Kit.Text(close, 16, C.dim, { justify = "CENTER" })
    close.x:SetPoint("CENTER", 0, 1)
    close.x:SetText("×")
    close:SetScript("OnEnter", function() Kit.Color(close.x, C.text) end)
    close:SetScript("OnLeave", function() Kit.Color(close.x, C.dim) end)
    close:SetScript("OnClick", function() d:Hide() end)

    d.icon = Kit.Icon(d, 46)
    d.icon:SetPoint("TOPLEFT", 20, -40)
    d.icon:EnableMouse(true)
    d.icon:SetScript("OnEnter", function(self)
        if d.item then
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            Data.SetTooltip(GameTooltip, d.item)
            GameTooltip:Show()
        end
    end)
    d.icon:SetScript("OnLeave", function() GameTooltip:Hide() end)
    d.name = Kit.Text(d, 15, C.text)
    d.name:SetPoint("TOPLEFT", d.icon, "TOPRIGHT", 12, -3)
    d.name:SetWidth(W - 100)
    d.who = Kit.Text(d, 11, C.dim)
    d.who:SetPoint("BOTTOMLEFT", d.icon, "BOTTOMRIGHT", 12, 3)
    d.who:SetWidth(W - 100)

    local y = -104
    local function row(text)
        local l = label(d, text)
        l:SetPoint("TOPLEFT", 20, y)
        l:SetWidth(110)
        return l
    end

    local lN = row("How many")
    local minus = Kit.Button(d, "-", 26, 26, "ghost")
    minus:SetPoint("LEFT", lN, "RIGHT", 8, 0)
    d.count = Kit.Text(d, 14, C.text, { justify = "CENTER", font = Kit.FONT_NUM })
    d.count:SetPoint("LEFT", minus, "RIGHT", 4, 0)
    d.count:SetWidth(40)
    local plus = Kit.Button(d, "+", 26, 26, "ghost")
    plus:SetPoint("LEFT", d.count, "RIGHT", 4, 0)
    d.yield = Kit.Text(d, 10, C.faint)
    d.yield:SetPoint("LEFT", plus, "RIGHT", 10, 0)
    d.yield:SetWidth(110)
    minus:SetScript("OnClick", function() d.n = math.max(1, d.n - 1); d:Update() end)
    plus:SetScript("OnClick", function() d.n = math.min(Orders.MAX_N, d.n + 1); d:Update() end)

    y = y - 40
    local lM = row("Materials")
    d.mode = Kit.Segmented(d, { { "mats", "I bring them" }, { "own", "Crafter's own" } },
        function(id) d.modeValue = id; d:Update() end, 26)
    d.mode:SetPoint("LEFT", lM, "RIGHT", 8, 0)
    y = y - 32
    d.mats = Kit.Text(d, 10, C.faint, { wrap = true })
    d.mats:SetPoint("TOPLEFT", 138, y)
    d.mats:SetWidth(W - 158)
    d.mats:SetJustifyV("TOP")
    d.mats:SetHeight(28)

    y = y - 40
    local lT = row("Tip (optional)")
    d.gold = numberBox(d, 70, 6)
    d.gold:SetPoint("LEFT", lT, "RIGHT", 8, 0)
    local g = Kit.Text(d, 11, { 1, 0.82, 0.2, 1 })
    g:SetPoint("LEFT", d.gold, "RIGHT", 4, 0)
    g:SetText("g")
    d.silver = numberBox(d, 44, 2)
    d.silver:SetPoint("LEFT", g, "RIGHT", 10, 0)
    local s = Kit.Text(d, 11, { 0.78, 0.78, 0.82, 1 })
    s:SetPoint("LEFT", d.silver, "RIGHT", 4, 0)
    s:SetText("s")

    y = y - 40
    local lC = row("Crafter")
    local prev = Kit.Button(d, "<", 26, 26, "ghost")
    prev:SetPoint("LEFT", lC, "RIGHT", 8, 0)
    local pick = CreateFrame("Frame", nil, d)
    pick:SetSize(W - 138 - 20 - 26 * 2 - 8, 26)
    pick:SetPoint("LEFT", prev, "RIGHT", 4, 0)
    pick.bg = Kit.Tex(pick, "BACKGROUND", C.bg)
    pick.bg:SetAllPoints()
    Kit.Border(pick, C.border)
    d.pickDot = Kit.Dot(pick, 7)
    d.pickDot:SetPoint("LEFT", 8, 0)
    d.pick = Kit.Text(pick, 12, C.text)
    d.pick:SetPoint("LEFT", d.pickDot, "RIGHT", 6, 0)
    d.pick:SetWidth(pick:GetWidth() - 24)
    local nextB = Kit.Button(d, ">", 26, 26, "ghost")
    nextB:SetPoint("LEFT", pick, "RIGHT", 4, 0)
    prev:SetScript("OnClick", function() d.pickIndex = (d.pickIndex - 2) % (#d.crafters + 1) + 1; d:Update() end)
    nextB:SetScript("OnClick", function() d.pickIndex = d.pickIndex % (#d.crafters + 1) + 1; d:Update() end)
    y = y - 30
    d.pickHint = Kit.Text(d, 10, C.faint, { wrap = true })
    d.pickHint:SetPoint("TOPLEFT", 138, y)
    d.pickHint:SetWidth(W - 158)

    y = y - 32
    local lNote = row("Note (optional)")
    local noteBox = CreateFrame("Frame", nil, d)
    noteBox:SetSize(W - 158, 26)
    noteBox:SetPoint("LEFT", lNote, "RIGHT", 8, 0)
    noteBox.bg = Kit.Tex(noteBox, "BACKGROUND", C.bg)
    noteBox.bg:SetAllPoints()
    Kit.Border(noteBox, C.border)
    local note = CreateFrame("EditBox", nil, noteBox)
    note:SetPoint("TOPLEFT", 8, 0)
    note:SetPoint("BOTTOMRIGHT", -8, 0)
    note:SetFont(Kit.FONT, 12, "")
    note:SetTextColor(C.text[1], C.text[2], C.text[3])
    note:SetAutoFocus(false)
    note:SetMaxBytes(Orders.NOTE_MAX + 1)
    note:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    note:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    note:SetScript("OnEditFocusGained", function() noteBox:SetBorderColor(C.accent, 0.8) end)
    note:SetScript("OnEditFocusLost", function() noteBox:SetBorderColor(C.border) end)
    d.note = note

    local rule = Kit.Rule(d)
    rule:SetPoint("BOTTOMLEFT", 0, 58)
    rule:SetPoint("BOTTOMRIGHT", 0, 58)
    d.place = Kit.Button(d, "Place order", 130, 30, "primary")
    d.place:SetPoint("BOTTOMRIGHT", -20, 16)
    local cancel = Kit.Button(d, "Cancel", 90, 30, "ghost")
    cancel:SetPoint("RIGHT", d.place, "LEFT", -8, 0)
    cancel:SetScript("OnClick", function() d:Hide() end)
    d.err = Kit.Text(d, 11, C.bad, { wrap = true })
    d.err:SetPoint("BOTTOMLEFT", 20, 22)
    d.err:SetWidth(W - 270)

    d.place:SetScript("OnClick", function()
        local tip = (tonumber(d.gold.edit:GetText()) or 0) * 10000 + math.min(99, tonumber(d.silver.edit:GetText()) or 0) * 100
        local to = d.pickIndex > 1 and d.crafters[d.pickIndex - 1].key or nil
        local o, why = Orders:Place(d.item, { n = d.n, mode = d.modeValue, tip = tip, note = d.note:GetText(), to = to })
        if not o then
            d.err:SetText(why or "Could not place the order.")
            return
        end
        d:Hide()
        GW.Print("order placed for " .. Orders.ItemText(d.item) .. (d.n > 1 and (" x" .. d.n) or "") .. ".")
        UI:Open("orders", { filter = "mine", id = o.id, sys = "gw" })
    end)

    function d:Update()
        self.count:SetText(tostring(self.n))
        local y1 = Orders:KnownYield(self.item, self.pickIndex > 1 and self.crafters[self.pickIndex - 1].key or nil) or 1
        local crafts = math.ceil(self.n / y1)
        self.yield:SetText(y1 > 1 and string.format("%d craft%s (makes %d each)", crafts, crafts == 1 and "" or "s", y1) or "")
        self.mode:Select(self.modeValue)
        local parts = {}
        local to = self.pickIndex > 1 and self.crafters[self.pickIndex - 1].key or nil
        for _, r in ipairs(Orders:Reagents(self.item, nil, to)) do
            local need = r.count * crafts
            local have = Orders.ItemCount(r.itemID)
            local nm = Data.ItemName(r.itemID) or ("item " .. r.itemID)
            if self.modeValue == "mats" then
                local held = GW.Bank and GW.Bank:CountOf(r.itemID) or 0
                parts[#parts + 1] = string.format("|cff%s%d/%d|r %s%s", have >= need and "5cdb78" or "e85c52", have, need, nm,
                    held > 0 and (" (bank " .. held .. ")") or "")
            else
                parts[#parts + 1] = need .. " " .. nm
            end
        end
        if #parts == 0 then
            self.mats:SetText("The crafter's recipe will say what it takes.")
        elseif self.modeValue == "mats" then
            self.mats:SetText("You bring: " .. table.concat(parts, ", "))
        else
            self.mats:SetText("The crafter uses their own: " .. table.concat(parts, ", ") .. ". A tip is customary.")
        end
        if self.pickIndex == 1 then
            self.pick:SetText("Anyone who can craft it")
            Kit.Color(self.pick, C.text)
            self.pickDot:SetOnline(false)
            self.pickDot:Hide()
            self.pick:SetPoint("LEFT", self.pickDot, "LEFT", 0, 0)
            self.pickHint:SetText("Every crafter of it sees the order; the first to accept takes it.")
        else
            local c = self.crafters[self.pickIndex - 1]
            local r, g2, b = GW.ClassColor(c.class)
            self.pickDot:Show()
            self.pickDot:SetOnline(c.online)
            self.pick:SetPoint("LEFT", self.pickDot, "RIGHT", 6, 0)
            self.pick:SetText(c.name)
            self.pick:SetTextColor(r, g2, b)
            self.pickHint:SetText(string.format("Only %s sees it at first. If they decline, it opens to everyone.", c.name))
        end
        self.err:SetText("")
    end
    return d
end

function UI:OpenOrderDialog(itemID, opts)
    itemID = tonumber(itemID)
    if not itemID then return end
    opts = opts or {}
    dialog = dialog or build()
    local d = dialog
    d.item, d.n, d.modeValue = itemID, math.max(1, tonumber(opts.n) or 1), opts.mode or "mats"
    d.icon:SetIcon(Data.ItemIcon(itemID))
    d.icon:SetQuality(Data.ItemQuality(itemID))
    d.name:SetText(Data.ItemName(itemID) or ("Item " .. itemID))
    local q = Data.ItemQuality(itemID)
    local c = q and q > 1 and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
    if c then d.name:SetTextColor(c.r, c.g, c.b) else Kit.Color(d.name, C.text) end
    d.crafters = {}
    for _, e in ipairs(Data:SortCrafters(Data:CraftersForItem(itemID))) do
        if e.key ~= GW.Roster:OwnKey() and e.inGuild then d.crafters[#d.crafters + 1] = e end
    end
    local on = 0
    for _, e in ipairs(d.crafters) do if e.online then on = on + 1 end end
    d.who:SetText(string.format("%d crafter%s in the guild  ·  |cff5cdb78%d online|r", #d.crafters,
        #d.crafters == 1 and "" or "s", on))
    d.pickIndex = 1
    if opts.to then
        for i, e in ipairs(d.crafters) do if e.key == opts.to then d.pickIndex = i + 1 end end
    end
    d.gold.edit:SetText("")
    d.silver.edit:SetText("")
    d.note:SetText("")
    d:Update()
    d:Show()
    d:Raise()
end
