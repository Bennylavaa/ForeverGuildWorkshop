local _, ns = ...
local GW = ns.GW
local Kit = GW.Kit
local C = Kit.C
local UI = GW.UI
local Data = GW.Data

local ROW_H, DETAIL_W, CHIP_W, MAX_BLOCKS = 52, 340, 120, 6

local CHIP_GAP, NAME_X, NAME_MIN, MAX_EXTRA, ICON_SZ = 14, 56, 100, 5, 13

local function chipsThatFit(rowW)
    local room = rowW - NAME_X - NAME_MIN - 24
    if room < CHIP_W then return 0 end
    return math.min(2, math.floor((room + CHIP_GAP) / (CHIP_W + CHIP_GAP)))
end

local SOURCE_LABEL = { self = "you", sync = "Workshop sync", guildos = "older import", roster = "guild roster" }

local function sourceText(e)
    local label = SOURCE_LABEL[e.src] or e.src or "?"
    return label .. "  ·  " .. GW.Ago(e.ts)
end

local function rankText(e)
    if e.rank and e.max and e.max > 0 then return e.rank .. "/" .. e.max end
    if e.rank and e.rank > 0 then return tostring(e.rank) end
    return "—"
end

local function barColor(e)
    if not (e.rank and e.max and e.max > 0) then return C.faint end
    if e.rank >= e.max then return C.good end
    return C.accent
end

local function chip(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(CHIP_W, 32)
    f.icon = Kit.Icon(f, 18)
    f.icon:SetPoint("TOPLEFT", 0, -2)
    f.name = Kit.Text(f, 11, C.text)
    f.name:SetPoint("LEFT", f.icon, "RIGHT", 6, 0)
    f.name:SetWidth(CHIP_W - 18 - 6 - 44)
    f.rank = Kit.Text(f, 11, C.dim, { justify = "RIGHT", font = Kit.FONT_NUM })
    f.rank:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, -5)
    f.bar = Kit.Bar(f, 3)
    f.bar:SetPoint("TOPLEFT", f.icon, "BOTTOMLEFT", 0, -5)
    f.bar:SetPoint("RIGHT", f, "RIGHT", 0, 0)
    function f:Set(line, e)
        self.icon:SetIcon(Data.ProfIcon(line))
        self.name:SetText(Data.ProfName(line))
        self.rank:SetText(rankText(e))
        local c = barColor(e)
        Kit.Gradient(self.bar.fill, "HORIZONTAL", { c[1] * 0.7, c[2] * 0.6, c[3] * 0.5, 1 }, c)
        self.bar:SetValue(e.rank or 0, (e.max and e.max > 0) and e.max or nil)
        self:Show()
    end
    return f
end

local function build(parent)
    local view = { selected = nil }

    local toolbar = CreateFrame("Frame", nil, parent)
    toolbar:SetPoint("TOPLEFT")
    toolbar:SetPoint("TOPRIGHT", -DETAIL_W, 0)
    toolbar:SetHeight(48)
    local heading = Kit.Text(toolbar, 15, C.text)
    heading:SetPoint("LEFT", 18, 2)
    local count = Kit.Text(toolbar, 11, C.dim)
    count:SetPoint("LEFT", heading, "RIGHT", 10, -1)

    local cols = CreateFrame("Frame", nil, parent)
    cols:SetPoint("TOPLEFT", toolbar, "BOTTOMLEFT")
    cols:SetPoint("TOPRIGHT", toolbar, "BOTTOMRIGHT")
    cols:SetHeight(20)
    local cName = Kit.Heading(cols, "Member")
    cName:SetPoint("LEFT", 18, 0)
    local cProf = Kit.Heading(cols, "Professions")
    local rule = Kit.Rule(cols, { 1, 1, 1, 0.07 })
    rule:SetPoint("BOTTOMLEFT", 10, 0)
    rule:SetPoint("BOTTOMRIGHT", -10, 0)

    local list
    list = Kit.List(parent, ROW_H, function(row)
        row.class = Kit.ClassIcon(row, 32)
        row.class:SetPoint("LEFT", 14, 0)
        row.dot = Kit.Dot(row, 9)
        row.dot:SetPoint("BOTTOMRIGHT", row.class, "BOTTOMRIGHT", 1, -1)
        row.dotRing = row:CreateTexture(nil, "ARTWORK", nil, 7)
        row.dotRing:SetTexture(Kit.CIRCLE)
        row.dotRing:SetVertexColor(C.bg[1], C.bg[2], C.bg[3], 1)
        row.dotRing:SetSize(13, 13)
        row.dotRing:SetPoint("CENTER", row.dot, "CENTER")
        row.dot:SetDrawLayer("OVERLAY", 7)
        row.name = Kit.Text(row, 13, C.text)
        row.name:SetPoint("TOPLEFT", row.class, "TOPRIGHT", 10, -1)
        row.sub = Kit.Text(row, 10, C.faint)
        row.sub:SetPoint("BOTTOMLEFT", row.class, "BOTTOMRIGHT", 10, 1)
        row.chips = { chip(row), chip(row) }
        row.extra = {}
        for i = 1, MAX_EXTRA do
            local t = row:CreateTexture(nil, "ARTWORK")
            t:SetSize(13, 13)
            t:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            row.extra[i] = t
        end
        row.none = Kit.Text(row, 11, C.faint, { justify = "RIGHT" })
        row.none:SetPoint("RIGHT", row, "RIGHT", -16, 0)
        row.none:SetText("no profession data")
        row.sep = Kit.Tex(row, "BORDER", { 1, 1, 1, 0.035 })
        row.sep:SetHeight(1)
        row.sep:SetPoint("BOTTOMLEFT", 12, 0)
        row.sep:SetPoint("BOTTOMRIGHT", -4, 0)
    end, function(row, item)
        local m = item.m
        row.class:SetClass(m.class)
        row.class:SetDesaturated(not m.online)
        row.class:SetAlpha(m.online and 1 or 0.6)
        row.dot:SetOnline(m.online)
        local r, g, b = GW.ClassColor(m.class)
        if not m.online then r, g, b = r * 0.65 + 0.1, g * 0.65 + 0.1, b * 0.65 + 0.1 end
        row.name:SetTextColor(r, g, b)
        row.name:SetText(m.name)
        local sub = { "Level " .. (m.level or "?") }
        if m.rank then sub[#sub + 1] = m.rank end
        if m.online and m.zone and m.zone ~= "" then sub[#sub + 1] = m.zone end
        if item.key == GW.Roster:OwnKey() then sub[#sub + 1] = "|cff" .. Kit.Hex(C.accent) .. "you|r" end
        row.sub:SetText(table.concat(sub, "  ·  "))

        local w = row:GetWidth()
        if not w or w < 50 then w = (list:GetWidth() or 400) - 10 end
        local nChips = chipsThatFit(w)
        local main, rest = {}, {}
        for _, p in ipairs(item.profs) do
            local secondary = Data.PROFS[p.line] and Data.PROFS[p.line].secondary
            if not secondary and #main < nChips then main[#main + 1] = p else rest[#rest + 1] = p end
        end
        for i = 1, 2 do
            local c, p = row.chips[i], main[i]
            c:ClearAllPoints()
            if p then
                c:SetPoint("RIGHT", row, "RIGHT", -(14 + (#main - i) * (CHIP_W + CHIP_GAP)), 0)
                c:Set(p.line, p.e)
            else
                c:Hide()
            end
        end

        local nIcons = math.min(#rest, MAX_EXTRA)
        local chipsW = #main > 0 and (#main * CHIP_W + (#main - 1) * CHIP_GAP + 14 + 10) or 120
        local textW = math.max(40, w - NAME_X - chipsW)
        local nameW = math.max(40, textW - nIcons * (ICON_SZ + 3) - (nIcons > 0 and 6 or 0))
        row.name:SetWidth(nameW)
        row.sub:SetWidth(textW)
        local anchor
        for i, t in ipairs(row.extra) do
            local p = rest[i]
            if p and i <= nIcons then
                t:SetTexture(Data.ProfIcon(p.line))
                t:ClearAllPoints()
                if i == 1 then
                    t:SetPoint("LEFT", row.name, "LEFT", math.min(row.name:GetStringWidth(), nameW) + 6, 0)
                else
                    t:SetPoint("LEFT", anchor, "RIGHT", 3, 0)
                end
                anchor = t
                t:Show()
            else
                t:Hide()
            end
        end
        row.none:SetShown(#item.profs == 0)
    end)
    list:SetPoint("TOPLEFT", cols, "BOTTOMLEFT", 0, -2)
    list:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -DETAIL_W, 0)
    list.isSelected = function(item) return item.key == view.selected end
    list.onClick = function(item) view:Select(item.key) end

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
    glow:SetHeight(110)
    card.glow = glow

    local empty = CreateFrame("Frame", nil, card)
    empty:SetAllPoints()
    local emptyIcon = empty:CreateTexture(nil, "ARTWORK")
    emptyIcon:SetSize(64, 64)
    emptyIcon:SetPoint("CENTER", 0, 40)
    emptyIcon:SetTexture("Interface\\Icons\\INV_Misc_GroupNeedMore")
    emptyIcon:SetDesaturated(true)
    emptyIcon:SetAlpha(0.25)
    emptyIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local emptyText = Kit.Text(empty, 13, C.dim, { justify = "CENTER", wrap = true })
    emptyText:SetPoint("TOP", emptyIcon, "BOTTOM", 0, -14)
    emptyText:SetWidth(DETAIL_W - 60)
    emptyText:SetText("Pick a guildmate to see their professions and every recipe they know.")

    local body = CreateFrame("Frame", nil, card)
    body:SetAllPoints()
    local cIcon = Kit.ClassIcon(body, 48)
    cIcon:SetPoint("TOPLEFT", 18, -18)
    local mName = Kit.Text(body, 16, C.text)
    mName:SetPoint("TOPLEFT", cIcon, "TOPRIGHT", 12, -3)
    mName:SetWidth(DETAIL_W - 18 - 48 - 12 - 16)
    local mInfo = Kit.Text(body, 11, C.dim)
    mInfo:SetPoint("LEFT", cIcon, "RIGHT", 12, 0)
    mInfo:SetWidth(DETAIL_W - 18 - 48 - 12 - 16)
    local mDot = Kit.Dot(body, 7)
    mDot:SetPoint("BOTTOMLEFT", cIcon, "BOTTOMRIGHT", 12, 4)
    local mStatus = Kit.Text(body, 11, C.dim)
    mStatus:SetPoint("LEFT", mDot, "RIGHT", 6, 0)
    mStatus:SetWidth(DETAIL_W - 18 - 48 - 12 - 13 - 16)

    local profHead = Kit.Heading(body, "Professions")
    profHead:SetPoint("TOPLEFT", cIcon, "BOTTOMLEFT", 0, -20)
    local blocks = {}
    for i = 1, MAX_BLOCKS do
        local b = CreateFrame("Frame", nil, body)
        b:SetHeight(46)
        b:SetPoint("TOPLEFT", profHead, "BOTTOMLEFT", 0, -6 - (i - 1) * 50)
        b:SetPoint("RIGHT", body, "RIGHT", -16, 0)
        b.bg = Kit.Tex(b, "BACKGROUND", C.panel2, 0.7)
        b.bg:SetAllPoints()
        Kit.Border(b, { 1, 1, 1, 0.05 })
        b.icon = Kit.Icon(b, 26)
        b.icon:SetPoint("TOPLEFT", 8, -6)
        b.name = Kit.Text(b, 12, C.text)
        b.name:SetPoint("TOPLEFT", b.icon, "TOPRIGHT", 8, -1)
        b.name:SetWidth(DETAIL_W - 34 - 8 - 26 - 8 - 70)
        b.rank = Kit.Text(b, 12, C.text, { justify = "RIGHT", font = Kit.FONT_NUM })
        b.rank:SetPoint("TOPRIGHT", -10, -7)
        b.meta = Kit.Text(b, 10, C.faint)
        b.meta:SetPoint("BOTTOMLEFT", b.icon, "BOTTOMRIGHT", 8, 0)
        b.meta:SetWidth(DETAIL_W - 34 - 8 - 26 - 8 - 10)
        b.bar = Kit.Bar(b, 3)
        b.bar:SetPoint("BOTTOMLEFT", 8, 6)
        b.bar:SetPoint("BOTTOMRIGHT", -8, 6)
        b:EnableMouse(true)
        b:SetScript("OnEnter", function(self)
            if not self.e then return end
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            GameTooltip:AddLine(Data.ProfName(self.line), 1, 0.82, 0.3)
            GameTooltip:AddDoubleLine("Skill", rankText(self.e), 0.7, 0.7, 0.75, 1, 1, 1)
            local spec = Data.SpecName(self.e.spec)
            if spec then GameTooltip:AddDoubleLine("Specialization", spec, 0.7, 0.7, 0.75, 1, 1, 1) end
            GameTooltip:AddDoubleLine("Recipes", self.e.recipes and #self.e.recipes or "not shared", 0.7, 0.7, 0.75, 1, 1, 1)
            GameTooltip:AddDoubleLine("From", sourceText(self.e), 0.7, 0.7, 0.75, 0.8, 0.8, 0.85)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        blocks[i] = b
    end
    local noProf = Kit.Text(body, 11, C.faint, { wrap = true })
    noProf:SetPoint("TOPLEFT", profHead, "BOTTOMLEFT", 0, -8)
    noProf:SetWidth(DETAIL_W - 34)
    noProf:SetText("Nothing known yet. Their professions appear once they run Guild Workshop, or the guild roster lists them.")

    local recHead = Kit.Heading(body, "Recipes")
    local recList = Kit.List(body, 24, function(row)
        row.icon = Kit.Icon(row, 18)
        row.icon:SetPoint("LEFT", 6, 0)
        row.name = Kit.Text(row, 12, C.text)
        row.name:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
        row.name:SetPoint("RIGHT", -64, 0)
        row.cd = Kit.Text(row, 11, C.dim, { justify = "RIGHT", font = Kit.FONT_NUM })
        row.cd:SetPoint("RIGHT", -8, 0)
        row.group = Kit.Text(row, 10, C.accent)
        row.group:SetPoint("LEFT", 6, -2)
        row.groupRule = Kit.Rule(row, { C.accent[1], C.accent[2], C.accent[3], 0.25 })
        row.groupRule:SetPoint("LEFT", row.group, "RIGHT", 8, 0)
        row.groupRule:SetPoint("RIGHT", -6, -2)
        row.OnHover = function(self, on)
            if on and self.item and self.item.id then
                local info = Data:RecipeInfo(self.item.id)
                GameTooltip:SetOwner(self, "ANCHOR_LEFT")
                if info.out and GameTooltip.SetItemByID then GameTooltip:SetItemByID(info.out)
                elseif GameTooltip.SetSpellByID then GameTooltip:SetSpellByID(info.id) end
                GameTooltip:AddLine(" ")
                GameTooltip:AddLine("Click to see every crafter", 0.6, 0.6, 0.65)
                GameTooltip:Show()
            elseif not on then
                GameTooltip:Hide()
            end
        end
    end, function(row, item)
        if item.id and Data.IsCooldown(item.id) and view.selected then
            row.cd:SetText(Data.CooldownText(Data:CooldownOf(view.selected, item.id)))
            row.cd:Show()
        else
            row.cd:Hide()
        end
        if item.header then
            row.icon:Hide(); row.name:Hide()
            row.group:Show(); row.groupRule:Show()
            row.group:SetText(item.header:upper())
            row.hl:SetAlpha(0)
        elseif item.note then
            row.icon:Hide(); row.group:Hide(); row.groupRule:Hide()
            row.name:Show()
            row.name:SetText("|cff" .. Kit.Hex(C.faint) .. item.note .. "|r")
            row.hl:SetAlpha(0)
        else
            row.group:Hide(); row.groupRule:Hide()
            row.icon:Show(); row.name:Show()
            row.hl:SetAlpha(1)
            local info = Data:RecipeInfo(item.id)
            row.icon:SetIcon(info.icon)
            local q = Data.ItemQuality(info.out)
            row.icon:SetQuality(q)
            local c = q and q > 1 and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
            row.name:SetText(item.name)
            if c then row.name:SetTextColor(c.r, c.g, c.b) else Kit.Color(row.name, C.text) end
        end
    end)
    recList:SetPoint("TOPLEFT", recHead, "BOTTOMLEFT", -4, -6)
    recList:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", -10, 52)
    recList.onClick = function(item)
        if not item.id then return end
        if IsShiftKeyDown() then Kit.LinkRecipe(Data:RecipeInfo(item.id)) return end
        UI:Open("crafts", item.id)
    end

    local actionBar = CreateFrame("Frame", nil, body)
    actionBar:SetPoint("BOTTOMLEFT", 14, 14)
    actionBar:SetPoint("BOTTOMRIGHT", -14, 14)
    actionBar:SetHeight(26)
    local actionRule = Kit.Rule(body)
    actionRule:SetPoint("BOTTOMLEFT", actionBar, "TOPLEFT", -14, 10)
    actionRule:SetPoint("BOTTOMRIGHT", actionBar, "TOPRIGHT", 14, 10)
    local actionButtons = {}

    function view:Select(key)
        self.selected = key
        list:Refresh()
        self:Fill(true)
    end

    function view:Fill(reset)
        local key = self.selected
        local m = key and GW.Roster:Get(key)
        empty:SetShown(m == nil)
        body:SetShown(m ~= nil)
        if not m then return end
        local rec = Data:Get(key)

        cIcon:SetClass(m.class)
        local r, g, b = GW.ClassColor(m.class)
        Kit.Gradient(card.glow, "VERTICAL", { C.panel[1], C.panel[2], C.panel[3], 0 }, { r, g, b, 0.12 })
        mName:SetText(m.name)
        mName:SetTextColor(r, g, b)
        local className = m.class and LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[m.class] or m.class or ""
        mInfo:SetText(string.format("Level %s %s  ·  %s", m.level or "?", className, m.rank or ""))
        mDot:SetOnline(m.online)
        mStatus:SetText(m.online and ("Online" .. ((m.zone and m.zone ~= "") and ("  ·  " .. m.zone) or "")) or "Offline")

        local profs = {}
        for line, e in pairs(rec and rec.profs or {}) do profs[#profs + 1] = { line = line, e = e } end
        table.sort(profs, function(a, b2)
            local sa = Data.PROFS[a.line] and Data.PROFS[a.line].secondary or false
            local sb = Data.PROFS[b2.line] and Data.PROFS[b2.line].secondary or false
            if sa ~= sb then return not sa end
            return Data.ProfName(a.line) < Data.ProfName(b2.line)
        end)
        local shown = 0
        for i, blk in ipairs(blocks) do
            local p = profs[i]
            if p then
                shown = i
                blk.line, blk.e = p.line, p.e
                blk.icon:SetIcon(Data.ProfIcon(p.line))
                blk.name:SetText(Data.ProfName(p.line))
                blk.rank:SetText(rankText(p.e))
                local c = barColor(p.e)
                blk.rank:SetTextColor(c[1], c[2], c[3])
                Kit.Gradient(blk.bar.fill, "HORIZONTAL", { c[1] * 0.7, c[2] * 0.6, c[3] * 0.5, 1 }, c)
                blk.bar:SetValue(p.e.rank or 0, (p.e.max and p.e.max > 0) and p.e.max or nil)
                local meta = {}
                local spec = Data.SpecName(p.e.spec)
                if spec then meta[#meta + 1] = "|cff" .. Kit.Hex(C.accent) .. spec .. "|r" end
                if p.e.recipes then meta[#meta + 1] = #p.e.recipes .. " recipes"
                elseif Data.IsCraft(p.line) then meta[#meta + 1] = "recipes not shared" end
                meta[#meta + 1] = SOURCE_LABEL[p.e.src] or p.e.src
                blk.meta:SetText(table.concat(meta, "  ·  "))
                blk:Show()
            else
                blk:Hide()
            end
        end
        noProf:SetShown(shown == 0)
        recHead:ClearAllPoints()
        if shown > 0 then recHead:SetPoint("TOPLEFT", blocks[shown], "BOTTOMLEFT", 0, -16)
        else recHead:SetPoint("TOPLEFT", noProf, "BOTTOMLEFT", 0, -16) end

        local items, total = {}, 0
        local q = UI.state.query ~= "" and UI.state.query:lower() or nil
        for _, p in ipairs(profs) do
            if Data.IsCraft(p.line) then
                local group = {}
                for _, id in ipairs(p.e.recipes or {}) do
                    local name = Data.RecipeName(id)
                    if not q or name:lower():find(q, 1, true) or m.name:lower():find(q, 1, true) then
                        group[#group + 1] = { id = id, name = name }
                    end
                end
                table.sort(group, function(a, b2) return a.name < b2.name end)
                if #group > 0 or not p.e.recipes then
                    items[#items + 1] = { header = Data.ProfName(p.line) .. "  ·  " .. #group }
                    if not p.e.recipes then
                        items[#items + 1] = { note = "Not shared yet." }
                    end
                    for _, it in ipairs(group) do items[#items + 1] = it end
                    total = total + #group
                end
            end
        end
        recHead:SetText("RECIPES  ·  " .. total)
        recList:SetData(items, not reset)
        recList:SetEmptyText(q and "No recipe matches the search." or "No recipes to show.")

        for _, btn in ipairs(actionButtons) do btn:Hide() end
        local member = GW.API:GetMember(key)
        local x = 0
        for i, def in ipairs(GW.API:MemberActions(member)) do
            local btn = actionButtons[i]
            if not btn then
                btn = Kit.Button(actionBar, "", nil, 24, "ghost")
                actionButtons[i] = btn
            end
            btn:SetLabel(def.label)
            btn:SetWidth(math.max(60, math.ceil(btn.label:GetStringWidth()) + 22))
            btn.style = i == 1 and "primary" or "ghost"
            btn:Paint()
            btn.tip = def.tooltip
            btn:ClearAllPoints()
            btn:SetPoint("LEFT", x, 0)
            btn:SetScript("OnClick", function() GW.SafeCall(def.onClick, member) end)
            btn:Show()
            x = x + btn:GetWidth() + 6
        end
    end

    function view:SearchHint() return "Search members by name" end

    function view:Refresh(state)
        local rows = Data:MemberRows(state.line, state.query, state.onlineOnly, state.showNoData)
        list:SetData(rows, true)
        local n = chipsThatFit((list:GetWidth() or 400) - 10)
        cProf:ClearAllPoints()
        if n > 0 then
            cProf:SetPoint("LEFT", cols, "RIGHT", -(10 + 14 + n * CHIP_W + (n - 1) * CHIP_GAP), 0)
            cProf:Show()
        else
            cProf:Hide()
        end
        heading:SetText(state.line and (Data.ProfName(state.line) .. " members") or "Members")
        local withData = 0
        for _, r in ipairs(rows) do if r.has then withData = withData + 1 end end
        count:SetText(string.format("%d shown  ·  %d with professions", #rows, withData))
        if state.query ~= "" then
            list:SetEmptyText("Nobody matches \"" .. state.query .. "\".")
        elseif not IsInGuild() then
            list:SetEmptyText("You are not in a guild.")
        else
            list:SetEmptyText("Nobody here yet.", "The roster may still be loading.")
        end
        if self.selected and not GW.Roster:Get(self.selected) then self.selected = nil end
        self:Fill(false)
    end

    function view:Focus(name)
        local key = GW.Roster:Resolve(name)
        if not key then return end
        UI.state.line = nil
        self.selected = key
        C_Timer.After(0, function()
            for i, item in ipairs(list.data) do
                if item.key == key then list:ScrollTo(i) break end
            end
            view:Fill(true)
        end)
    end

    view.tour = { cols = cols, list = list, card = card }
    return view
end

UI:RegisterView("members", { label = "Members", tab = "crafting", order = 2, build = build })

GW.API:RegisterMemberAction("whisper", {
    label = "Whisper", order = 10,
    enabled = function(member) return member and member.online and member.key ~= GW.Roster:OwnKey() end,
    onClick = function(member) Kit.Whisper(member.key) end,
})
GW.API:RegisterMemberAction("invite", {
    label = "Invite", order = 20,
    enabled = function(member) return member and member.online and member.key ~= GW.Roster:OwnKey() end,
    onClick = function(member)
        local target = GW.Roster:WhisperTarget(member.key)
        if C_PartyInfo and C_PartyInfo.InviteUnit then C_PartyInfo.InviteUnit(target)
        elseif InviteUnit then InviteUnit(target) end
    end,
})
