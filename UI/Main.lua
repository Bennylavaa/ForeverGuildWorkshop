local _, ns = ...
local GW = ns.GW
local Kit = GW.Kit
local C = Kit.C

local UI = { views = {}, viewOrder = {} }
GW.UI = UI

local HEADER_H, FOOTER_H, RAIL_W, RAIL_ROW = 58, 28, 214, 38
local DEFAULT_W, DEFAULT_H = 1000, 620

UI.state = { view = "guild", line = nil, query = "" }
UI.lastInTab = {}

function UI:RegisterView(id, def)
    if not self.views[id] then self.viewOrder[#self.viewOrder + 1] = id end
    def.tab = def.tab or id
    def.order = def.order or (50 + #self.viewOrder)
    self.views[id] = def
end

function UI:TabList()
    local groups, list = {}, {}
    for _, id in ipairs(self.viewOrder) do
        local def = self.views[id]
        local g = groups[def.tab]
        if not g then
            g = { def.tab, def.tabLabel or def.label, id, order = def.order }
            groups[def.tab] = g
            list[#list + 1] = g
        end
        g.order = math.min(g.order, def.order)
    end
    table.sort(list, function(a, b) return a.order < b.order end)
    return list
end

function UI:Siblings(id)
    local tab, out = self.views[id] and self.views[id].tab, {}
    for _, vid in ipairs(self.viewOrder) do
        if self.views[vid].tab == tab then out[#out + 1] = { vid, self.views[vid].label } end
    end
    return out
end

local function savePosition(f)
    local point, _, rel, x, y = f:GetPoint(1)
    GW.db.ui.point, GW.db.ui.rel, GW.db.ui.x, GW.db.ui.y = point, rel, x, y
    GW.db.ui.w, GW.db.ui.h = f:GetWidth(), f:GetHeight()
end

function UI:ResetPosition()
    if not self.frame then return end
    self.frame:ClearAllPoints()
    self.frame:SetPoint("CENTER")
    self.frame:SetSize(DEFAULT_W, DEFAULT_H)
end

function UI:Build()
    if self.frame then return self.frame end
    local f = CreateFrame("Frame", "ForeverGuildWorkshopFrame", UIParent)
    Kit.Scaled(f)
    self.frame = f
    f:Hide()
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:SetResizable(true)
    f:SetClampedToScreen(true)
    if f.SetResizeBounds then f:SetResizeBounds(820, 500, 1600, 1100)
    elseif f.SetMinResize then f:SetMinResize(820, 500) end
    local ui = GW.db.ui
    f:SetSize(ui.w or DEFAULT_W, ui.h or DEFAULT_H)
    if ui.point then f:SetPoint(ui.point, UIParent, ui.rel or ui.point, ui.x or 0, ui.y or 0)
    else f:SetPoint("CENTER") end
    tinsert(UISpecialFrames, "ForeverGuildWorkshopFrame")

    Kit.Shadow(f)
    f.bg = Kit.Tex(f, "BACKGROUND", C.bg)
    f.bg:SetAllPoints()
    Kit.Border(f, { 0, 0, 0, 1 })
    local inner = CreateFrame("Frame", nil, f)
    inner:SetPoint("TOPLEFT", 1, -1)
    inner:SetPoint("BOTTOMRIGHT", -1, 1)
    Kit.Border(inner, { 1, 1, 1, 0.05 })

    local header = CreateFrame("Frame", nil, f)
    header:SetPoint("TOPLEFT", 1, -1)
    header:SetPoint("TOPRIGHT", -1, -1)
    header:SetHeight(HEADER_H)
    header:EnableMouse(true)
    header:RegisterForDrag("LeftButton")
    header:SetScript("OnDragStart", function() f:StartMoving() end)
    header:SetScript("OnDragStop", function() f:StopMovingOrSizing(); savePosition(f) end)
    local hbg = header:CreateTexture(nil, "BACKGROUND")
    hbg:SetAllPoints()
    Kit.Gradient(hbg, "VERTICAL", { 0.06, 0.065, 0.08, 1 }, { 0.13, 0.12, 0.13, 1 })
    local glowL = header:CreateTexture(nil, "ARTWORK")
    glowL:SetHeight(1)
    glowL:SetPoint("BOTTOMLEFT")
    glowL:SetPoint("BOTTOMRIGHT", header, "BOTTOM", 0, 0)
    Kit.Gradient(glowL, "HORIZONTAL", { C.accent[1], C.accent[2], C.accent[3], 0 }, { C.accent[1], C.accent[2], C.accent[3], 0.7 })
    local glowR = header:CreateTexture(nil, "ARTWORK")
    glowR:SetHeight(1)
    glowR:SetPoint("BOTTOMLEFT", header, "BOTTOM", 0, 0)
    glowR:SetPoint("BOTTOMRIGHT")
    Kit.Gradient(glowR, "HORIZONTAL", { C.accent[1], C.accent[2], C.accent[3], 0.7 }, { C.accent[1], C.accent[2], C.accent[3], 0 })

    local logo = Kit.Icon(header, 36, { C.accent[1], C.accent[2], C.accent[3], 0.8 })
    logo:SetPoint("LEFT", 14, 0)
    logo:SetIcon("Interface\\Icons\\Trade_BlackSmithing")
    local title = Kit.Text(header, 17, C.text)
    title:SetPoint("TOPLEFT", logo, "TOPRIGHT", 12, -1)
    title:SetText("Guild |cff" .. Kit.Hex(C.accent) .. "Workshop|r")
    local subtitle = Kit.Text(header, 11, C.dim)
    subtitle:SetPoint("BOTTOMLEFT", logo, "BOTTOMRIGHT", 12, 1)
    self.subtitle = subtitle
    self.header, self.title = header, title

    local tabs, firstOf = {}, {}
    for _, g in ipairs(self:TabList()) do
        tabs[#tabs + 1] = { g[1], g[2] }
        firstOf[g[1]] = g[3]
    end
    local seg = Kit.Segmented(header, tabs, function(tab) UI:Show(UI.lastInTab[tab] or firstOf[tab]) end, 30)
    seg:SetPoint("LEFT", header, "LEFT", 232, 0)
    self.tabs = seg

    local close = CreateFrame("Button", nil, header)
    close:SetSize(28, 28)
    close:SetPoint("RIGHT", -12, 0)
    close.x = Kit.Text(close, 18, C.dim, { justify = "CENTER" })
    close.x:SetPoint("CENTER", 0, 1)
    close.x:SetText("×")
    close.bg = Kit.Tex(close, "BACKGROUND", C.bad, 0)
    close.bg:SetAllPoints()
    close:SetScript("OnEnter", function() Kit.Color(close.x, C.text); Kit.Color(close.bg, C.bad, 0.5) end)
    close:SetScript("OnLeave", function() Kit.Color(close.x, C.dim); Kit.Color(close.bg, C.bad, 0) end)
    close:SetScript("OnClick", function() f:Hide() end)

    local search = Kit.Search(header, 240, "Search recipes, items or members", function(text)
        UI.state.query = text
        UI:RefreshSoon()
    end)
    search:SetPoint("RIGHT", close, "LEFT", -12, 0)
    self.search = search

    local rail = Kit.Panel(f, C.panel, false)
    rail:SetPoint("TOPLEFT", 1, -(HEADER_H + 1))
    rail:SetPoint("BOTTOMLEFT", 1, FOOTER_H + 1)
    rail:SetWidth(RAIL_W)
    local railEdge = Kit.Tex(rail, "BORDER", { 0, 0, 0, 0.6 })
    railEdge:SetWidth(1)
    railEdge:SetPoint("TOPRIGHT")
    railEdge:SetPoint("BOTTOMRIGHT")
    local railHead = Kit.Heading(rail, "Professions")
    railHead:SetPoint("TOPLEFT", 16, -14)
    self.rail = rail
    self.railHead = railHead
    self.subTabs = {}
    for _, g in ipairs(self:TabList()) do
        local sib = self:Siblings(g[3])
        if #sib > 1 then
            local sub = Kit.Segmented(rail, sib, function(id) UI:Show(id) end, 24)
            sub:SetPoint("TOPLEFT", 12, -5)
            sub:Hide()
            self.subTabs[g[1]] = sub
        end
    end

    local filters = CreateFrame("Frame", nil, rail)
    filters:SetPoint("BOTTOMLEFT", 14, 10)
    filters:SetPoint("BOTTOMRIGHT", -14, 10)
    filters:SetHeight(56)
    local fr = Kit.Rule(filters)
    fr:SetPoint("TOPLEFT", -14, 6)
    fr:SetPoint("TOPRIGHT", 14, 6)
    local onlineOnly = Kit.Check(filters, "Online only", function(on)
        GW.settings.onlineOnly = on
        UI:Refresh()
    end)
    onlineOnly:SetPoint("TOPLEFT", 0, -6)
    onlineOnly:SetChecked(GW.settings.onlineOnly)
    local noData = Kit.Check(filters, "Members without data", function(on)
        GW.settings.showNoData = on
        UI:Refresh()
    end)
    noData:SetPoint("TOPLEFT", onlineOnly, "BOTTOMLEFT", 0, -6)
    noData:SetChecked(GW.settings.showNoData)
    self.noDataCheck = noData

    local railList = CreateFrame("Frame", nil, rail)
    railList:SetPoint("TOPLEFT", 8, -32)
    railList:SetPoint("BOTTOMRIGHT", filters, "TOPRIGHT", 6, 10)
    self.railList = railList

    local content = CreateFrame("Frame", nil, f)
    content:SetPoint("TOPLEFT", rail, "TOPRIGHT", 0, 0)
    content:SetPoint("BOTTOMRIGHT", -1, FOOTER_H + 1)
    self.content = content
    for _, id in ipairs(self.viewOrder) do
        local holder = CreateFrame("Frame", nil, content)
        holder:SetAllPoints()
        holder:Hide()
        local view = self.views[id].build(holder)
        self.views[id].holder, self.views[id].view = holder, view
    end

    local footer = CreateFrame("Frame", nil, f)
    footer:SetPoint("BOTTOMLEFT", 1, 1)
    footer:SetPoint("BOTTOMRIGHT", -1, 1)
    footer:SetHeight(FOOTER_H)
    footer.bg = Kit.Tex(footer, "BACKGROUND", { 0.035, 0.038, 0.048, 1 })
    footer.bg:SetAllPoints()
    local ftop = Kit.Tex(footer, "BORDER", { 0, 0, 0, 0.7 })
    ftop:SetHeight(1)
    ftop:SetPoint("TOPLEFT")
    ftop:SetPoint("TOPRIGHT")
    local dot = Kit.Dot(footer, 8)
    dot:SetPoint("LEFT", 14, 0)
    self.statusDot = dot
    local status = Kit.Text(footer, 11, C.dim)
    status:SetPoint("LEFT", dot, "RIGHT", 8, 0)
    status:SetPoint("RIGHT", footer, "RIGHT", -170, 0)
    self.status = status
    self.footer = footer

    local grip = CreateFrame("Button", nil, footer)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", -2, 2)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    grip:SetScript("OnMouseDown", function() f:StartSizing("BOTTOMRIGHT") end)
    grip:SetScript("OnMouseUp", function() f:StopMovingOrSizing(); savePosition(f) end)

    local sync = Kit.Button(footer, "Sync", 64, 20, "ghost")
    sync:SetPoint("RIGHT", grip, "LEFT", -8, 2)
    sync.tip = "Send your professions to the guild and ask everyone for theirs."
    sync:SetScript("OnClick", function()
        GW.API:Sync()
        GW.Print("sync sent to the guild.")
        C_Timer.After(1, function() UI:UpdateStatus() end)
    end)
    local scan = Kit.Button(footer, "Rescan", 70, 20, "flat")
    scan:SetPoint("RIGHT", sync, "LEFT", -6, 0)
    scan.tip = "Read your own professions again. Open a profession window to share its recipes."
    scan:SetScript("OnClick", function() GW.Scanner:Scan(true) end)

    f:SetScript("OnShow", function()
        GW.Roster:Request()
        UI:Refresh()
        if PlaySound and SOUNDKIT and SOUNDKIT.IG_CHARACTER_INFO_OPEN then PlaySound(SOUNDKIT.IG_CHARACTER_INFO_OPEN) end
    end)
    f:SetScript("OnHide", function()
        if PlaySound and SOUNDKIT and SOUNDKIT.IG_CHARACTER_INFO_CLOSE then PlaySound(SOUNDKIT.IG_CHARACTER_INFO_CLOSE) end
    end)
    f:SetScript("OnSizeChanged", function() UI:RefreshSoon() end)

    C_Timer.NewTicker(60, function() if f:IsShown() then UI:Refresh() end end)

    self:Show(self.state.view, true)
    return f
end

local function buildRailRow(b)
    b.bar = Kit.Tex(b, "ARTWORK", C.accent)
    b.bar:SetWidth(2)
    b.bar:SetPoint("TOPLEFT", 0, -2)
    b.bar:SetPoint("BOTTOMLEFT", 0, 2)
    b.icon = Kit.Icon(b, 24)
    b.icon:SetPoint("LEFT", 8, 0)
    b.name = Kit.Text(b, 12, C.text)
    b.name:SetPoint("TOPLEFT", b.icon, "TOPRIGHT", 9, 1)
    b.name:SetWidth(RAIL_W - 16 - 10 - 8 - 24 - 9 - 34)
    b.sub = Kit.Text(b, 10, C.faint)
    b.sub:SetPoint("BOTTOMLEFT", b.icon, "BOTTOMRIGHT", 9, -1)
    b.count = Kit.Text(b, 11, C.dim, { justify = "RIGHT", font = Kit.FONT_NUM })
    b.count:SetPoint("RIGHT", -6, 0)
end

local function updateRailRow(b, item)
    local line, n, on = item.line, item.n, item.on
    if line then
        b.icon:SetIcon(GW.Data.ProfIcon(line))
        b.name:SetText(GW.Data.ProfName(line))
    else
        b.icon:SetIcon("Interface\\Icons\\INV_Misc_Book_09")
        b.name:SetText("All professions")
    end
    b.count:SetText(n > 0 and tostring(n) or "")
    b.sub:SetText(n == 0 and "nobody yet" or (on > 0 and ("|cff" .. Kit.Hex(C.good) .. on .. " online|r") or "none online"))
    local active = UI.state.line == line
    b.bar:SetShown(active)
    Kit.Color(b.name, active and C.accent or (n > 0 and C.text or C.dim))
    b.icon.tex:SetDesaturated(n == 0)
end

function UI:RefreshRail()
    if not self.railScroll then
        local list = Kit.List(self.railList, RAIL_ROW, buildRailRow, updateRailRow)
        list:SetAllPoints()
        list.isSelected = function(item) return item.line == UI.state.line end
        list.onClick = function(item)
            UI.state.line = item.line
            UI:Refresh()
        end
        self.railScroll = list
    end
    local items = {}
    local function add(line)
        local n, on = GW.Data:LineCounts(line)
        items[#items + 1] = { line = line, n = n, on = on }
    end
    add(nil)
    for _, l in ipairs(GW.Data:Lines()) do add(l) end
    self.railScroll:SetData(items, true)
end

function UI:UpdateStatus()
    if not self.frame then return end
    local parts = {}
    local peers = GW.Comm and GW.Comm:PeerCount() or 0
    parts[#parts + 1] = string.format("%d guildmate%s syncing", peers, peers == 1 and "" or "s")
    local counts = GW.Data:SourceCounts()
    local known = 0
    for _, n in pairs(counts) do known = known + n end
    parts[#parts + 1] = string.format("%d member%s with data", known, known == 1 and "" or "s")
    parts[#parts + 1] = "last sync " .. GW.Ago(GW.Comm and GW.Comm.lastSync)
    self.status:SetText(table.concat(parts, "   ·   "))
    self.statusDot:SetOnline(GW:Store() ~= nil)

    local guild = GW.guildName or (IsInGuild() and GetGuildInfo("player")) or "No guild"
    self.subtitle:SetText(string.format("%s  ·  %d members  ·  |cff%s%d online|r", guild, GW.Roster.total,
        Kit.Hex(C.good), GW.Roster.online))
    self:LayoutHeader()
end

local TEXT_X, TAB_GAP, SEARCH_MIN, SEARCH_MAX, RIGHT_FIXED = 62, 24, 140, 240, 12 + 28 + 12
function UI:LayoutHeader()
    if not (self.header and self.tabs) then return end
    local hw = self.header:GetWidth() or DEFAULT_W
    local segW = self.tabs:GetWidth() or 260
    local function natural(fs)
        return math.ceil(fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth() or fs:GetStringWidth()) + 2
    end
    local maxText = hw - RIGHT_FIXED - SEARCH_MIN - 16 - segW - TAB_GAP - TEXT_X
    local subW = math.min(natural(self.subtitle), math.max(80, maxText))
    self.subtitle:SetWidth(subW)
    local textW = math.max(natural(self.title), subW)
    local x = TEXT_X + textW + TAB_GAP
    self.tabs:ClearAllPoints()
    self.tabs:SetPoint("LEFT", self.header, "LEFT", x, 0)
    self.search:SetWidth(math.max(SEARCH_MIN, math.min(SEARCH_MAX, hw - x - segW - 16 - RIGHT_FIXED)))
end

function UI:Show(id, silent)
    if not self.views[id] then id = self.viewOrder[1] end
    self.state.view = id
    for vid, def in pairs(self.views) do
        if def.holder then def.holder:SetShown(vid == id) end
    end
    local def = self.views[id]
    self.tabs:Select(def.tab)
    self.lastInTab[def.tab] = id
    local sub = self.subTabs[def.tab]
    for tab, s in pairs(self.subTabs) do s:SetShown(tab == def.tab) end
    if sub then sub:Select(id) end
    self.railHead:SetShown(not sub)
    self.noDataCheck:SetShown(id == "members")
    self.rail:SetShown(not def.wide)
    self.content:ClearAllPoints()
    if def.wide then self.content:SetPoint("TOPLEFT", self.frame, "TOPLEFT", 1, -(HEADER_H + 1))
    else self.content:SetPoint("TOPLEFT", self.rail, "TOPRIGHT", 0, 0) end
    self.content:SetPoint("BOTTOMRIGHT", self.frame, "BOTTOMRIGHT", -1, FOOTER_H + 1)
    if def.view and def.view.OnShow then def.view:OnShow() end
    if not silent then self:Refresh() end
end

function UI:Refresh()
    if not (self.frame and self.frame:IsShown()) then return end
    self:UpdateStatus()
    local def = self.views[self.state.view]
    if def and def.view then
        if not def.wide then self:RefreshRail() end
        self.state.onlineOnly = GW.settings.onlineOnly
        self.state.showNoData = GW.settings.showNoData
        def.view:Refresh(self.state)
    end
    self:UpdateSearch(def)
end

function UI:UpdateSearch(def)
    if not self.search then return end
    local v = def and def.view
    local hint
    if v and v.SearchHint then hint = v:SearchHint(self.state) end
    self.search:SetShown(hint ~= nil)
    if hint then self.search:SetPlaceholder(hint) end
end

UI.RefreshSoon = GW.Debounce(0.15, function() UI:Refresh() end)

function UI:Toggle()
    local f = self:Build()
    if f:IsShown() then f:Hide() else f:Show() end
end

function UI:Hide()
    if self.frame then self.frame:Hide() end
end

function UI:Open(view, arg)
    local f = self:Build()
    if view then self:Show(view, true) end
    f:Show()
    f:Raise()
    local def = self.views[self.state.view]
    if arg ~= nil and def.view and def.view.Focus then def.view:Focus(arg) end
    self:Refresh()
end

function UI:SetQuery(text)
    self:Build()
    self.search:SetText(text or "")
end

for _, event in ipairs({ "DATA_CHANGED", "ROSTER_UPDATED", "CATALOGS_CHANGED", "ACTIONS_CHANGED", "SOURCES_CHANGED",
                         "PROFILES_CHANGED", "NOTICES_CHANGED", "GUILD_CONFIG_CHANGED", "POLLS_CHANGED" }) do
    GW:On(event, "ui", function() UI:RefreshSoon() end)
end

local function tooltip(tt)
    tt:AddLine("Guild |cffffc24dWorkshop|r")
    local n = 0
    for _ in pairs(GW.Data.Members() or {}) do n = n + 1 end
    tt:AddLine(string.format("%d guildmates with professions known", n), 0.8, 0.8, 0.85)
    tt:AddLine(" ")
    tt:AddLine("|cffffffffLeft-click|r to open  ·  |cffffffffRight-click|r for members", 0.6, 0.6, 0.65)
    tt:AddLine("|cffffffffDrag|r to move", 0.6, 0.6, 0.65)
end

local function onClick(button)
    if button == "RightButton" then UI:Open("members") else UI:Toggle() end
end

function UI:CreateMinimap()
    if self.minimap or not Minimap then return end
    local b = CreateFrame("Button", "ForeverGuildWorkshopMinimapButton", Minimap)
    self.minimap = b
    b:SetSize(32, 32)
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(8)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:RegisterForDrag("LeftButton")
    local bg = b:CreateTexture(nil, "BACKGROUND")
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    bg:SetSize(20, 20)
    bg:SetPoint("CENTER")
    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetTexture("Interface\\Icons\\Trade_BlackSmithing")
    icon:SetSize(18, 18)
    icon:SetPoint("CENTER")
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local border = b:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetSize(52, 52)
    border:SetPoint("TOPLEFT")
    b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    local function place()
        local a = math.rad(GW.settings.minimap.angle or 205)
        local r = (Minimap:GetWidth() / 2) + 5
        b:ClearAllPoints()
        b:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * r, math.sin(a) * r)
    end
    b:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local cx, cy = GetCursorPosition()
            local s = Minimap:GetEffectiveScale()
            GW.settings.minimap.angle = math.deg(math.atan2(cy / s - my, cx / s - mx))
            place()
        end)
    end)
    b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    b:SetScript("OnClick", function(_, button) onClick(button) end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        tooltip(GameTooltip)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    place()
    self:UpdateMinimap()
end

function UI:UpdateMinimap()
    if self.minimap then self.minimap:SetShown(not GW.settings.minimap.hide) end
end

GW:On("LOGIN", "ui", function()
    local LDB = LibStub and LibStub("LibDataBroker-1.1", true)
    if LDB then
        LDB:NewDataObject("ForeverGuildWorkshop", {
            type = "launcher", label = "Guild Workshop", icon = "Interface\\Icons\\Trade_BlackSmithing",
            OnClick = function(_, button) onClick(button) end,
            OnTooltipShow = tooltip,
        })
    end
    UI:CreateMinimap()
end)

function UI.ScaleRow(parent)
    local row = CreateFrame("Frame", nil, parent)
    row:SetSize(360, 24)
    row.label = Kit.Text(row, 12, C.text)
    row.label:SetPoint("LEFT", 0, 0)
    row.label:SetText("Window size")
    row.seg = Kit.Segmented(row, Kit.SCALES, function(s) Kit.SetScale(s) end, 22)
    row.seg:SetPoint("LEFT", row.label, "RIGHT", 12, 0)
    row.seg:Select(Kit.Scale())
    function row:SetChecked() self.seg:Select(Kit.Scale()) end
    return row
end