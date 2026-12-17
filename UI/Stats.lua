local _, ns = ...
local GW = ns.GW
local Kit = GW.Kit
local C = Kit.C
local UI = GW.UI
local Data = GW.Data

local DAY, MONTH = 86400, 30 * 86400
local CLASS_ORDER = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "DEATHKNIGHT", "SHAMAN", "MAGE",
    "WARLOCK", "MONK", "DRUID", "DEMONHUNTER", "EVOKER" }
local RANGES = { { "1", "1 month" }, { "3", "3 months" }, { "6", "6 months" }, { "all", "All" } }
local MAX_TIP = 25

local function className(class)
    return (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class]) or (class and (class:sub(1, 1) .. class:sub(2):lower())) or "?"
end

local function classRGB(class)
    if GW.ClassColor then return GW.ClassColor(class) end
    return C.dim[1], C.dim[2], C.dim[3]
end

local function maxLevel()
    local L = GetMaxPlayerLevel and GetMaxPlayerLevel() or 60
    return (L and L > 0) and L or 60
end

local function tipMembers(owner, title, keys, extra)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:AddLine(title, 1, 1, 1)
    local list = {}
    for k in pairs(keys or {}) do list[#list + 1] = k end
    table.sort(list, function(a, b)
        local ea, eb = extra and extra[a], extra and extra[b]
        if ea and eb and ea ~= eb then return ea > eb end
        local ma, mb = GW.Roster:Get(a), GW.Roster:Get(b)
        return ((ma and ma.name) or a) < ((mb and mb.name) or b)
    end)
    if #list == 0 then
        GameTooltip:AddLine("Nobody", 0.6, 0.6, 0.6)
    else
        for i, k in ipairs(list) do
            if i > MAX_TIP then
                GameTooltip:AddLine("... and " .. (#list - MAX_TIP) .. " more", 0.6, 0.6, 0.6)
                break
            end
            local m = GW.Roster:Get(k)
            local r, g, b = classRGB(m and m.class)
            local right = extra and extra[k] and tostring(extra[k]) or (m and m.level and ("level " .. m.level)) or ""
            GameTooltip:AddDoubleLine((m and m.name) or k, right, r, g, b, 0.75, 0.75, 0.75)
        end
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Click to see them in the roster.", 1, 0.76, 0.3)
    end
    GameTooltip:Show()
end

local function size(set)
    local n = 0
    for _ in pairs(set or {}) do n = n + 1 end
    return n
end

function UI.BuildGuildStats(P, showInRoster)
    local S = {}
    GW.settings.statsRange = GW.settings.statsRange or "3"

    local function hot(b, title, label)
        b:EnableMouse(true)
        b:SetScript("OnEnter", function(self)
            if self.hl then Kit.Color(self.hl, C.hover, 0.08) end
            if self.keys then tipMembers(self, self.title or title or "", self.keys, self.extra) end
        end)
        b:SetScript("OnLeave", function(self)
            if self.hl then Kit.Color(self.hl, C.hover, 0) end
            GameTooltip:Hide()
        end)
        if b.RegisterForClicks then
            b:SetScript("OnClick", function(self)
                if self.keys and next(self.keys) and showInRoster then showInRoster(self.label or self.title or label or "", self.keys) end
            end)
        end
    end

    local bar = CreateFrame("Frame", nil, P)
    bar:SetPoint("TOPLEFT", 0, 0)
    bar:SetPoint("TOPRIGHT", 0, 0)
    bar:SetHeight(32)
    local rl = Kit.Text(bar, 11, C.dim)
    rl:SetPoint("LEFT", 18, 0)
    rl:SetText("Active in the last")
    local range = Kit.Segmented(bar, RANGES, function(id) GW.settings.statsRange = id; UI:Refresh() end, 24)
    range:SetPoint("LEFT", rl, "RIGHT", 10, 0)
    range:Select(GW.settings.statsRange)
    local note = Kit.Text(bar, 10, C.faint, { justify = "RIGHT" })
    note:SetPoint("RIGHT", -18, 0)
    note:SetText("Hover a bar to see who; click it to see them in the roster.")

    local sc = CreateFrame("ScrollFrame", nil, P)
    sc:SetPoint("TOPLEFT", 0, -36)
    sc:SetPoint("BOTTOMRIGHT", 0, 0)
    local body = CreateFrame("Frame", nil, sc)
    body:SetSize(400, 400)
    sc:SetScrollChild(body)
    local thumb = Kit.Tex(sc, "OVERLAY", { 1, 1, 1, 0.18 })
    thumb:SetWidth(3)
    thumb:Hide()
    local function showThumb()
        local vh, ch = sc:GetHeight() or 0, body:GetHeight() or 0
        if ch <= vh + 1 or vh <= 0 then thumb:Hide(); return end
        local th = math.max(20, vh * vh / ch)
        local off = (vh - th) * (sc:GetVerticalScroll() / (ch - vh))
        thumb:ClearAllPoints()
        thumb:SetPoint("TOPRIGHT", sc, "TOPRIGHT", -3, -off)
        thumb:SetHeight(th)
        thumb:Show()
    end
    sc:EnableMouseWheel(true)
    sc:SetScript("OnMouseWheel", function(self, delta)
        local max = math.max(0, body:GetHeight() - self:GetHeight())
        self:SetVerticalScroll(math.max(0, math.min(max, self:GetVerticalScroll() - delta * 40)))
        showThumb()
    end)

    local function card(title)
        local f = Kit.Panel(body, C.panel, C.border)
        f.title = Kit.Text(f, 12, C.accent)
        f.title:SetPoint("TOPLEFT", 12, -9)
        f.title:SetText(title)
        f.sub = Kit.Text(f, 10, C.faint)
        f.sub:SetPoint("LEFT", f.title, "RIGHT", 8, -1)
        f.right = Kit.Text(f, 10, C.faint, { justify = "RIGHT" })
        f.right:SetPoint("TOPRIGHT", -12, -10)
        return f
    end

    local function barRow(parent, nameW, numW)
        local b = CreateFrame("Button", nil, parent)
        b:RegisterForClicks("LeftButtonUp")
        b.hl = Kit.Tex(b, "BACKGROUND", C.hover, 0)
        b.hl:SetAllPoints()
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetSize(14, 14)
        b.icon:SetPoint("LEFT", 2, 0)
        b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        b.icon:Hide()
        b.name = Kit.Text(b, 11, C.text)
        b.name:SetPoint("LEFT", 4, 0)
        b.name:SetWidth(nameW)
        b.track = Kit.Tex(b, "BORDER", { 1, 1, 1, 0.06 })
        b.track:SetPoint("LEFT", b, "LEFT", nameW + 10, 0)
        b.track:SetPoint("RIGHT", b, "RIGHT", -(numW + 8), 0)
        b.track:SetHeight(9)
        b.fill = b:CreateTexture(nil, "ARTWORK")
        b.fill:SetTexture(Kit.WHITE)
        b.fill:SetPoint("LEFT", b.track, "LEFT")
        b.fill:SetHeight(9)
        b.num = Kit.Text(b, 11, C.text, { justify = "RIGHT", font = Kit.FONT_NUM })
        b.num:SetPoint("RIGHT", -4, 0)
        b.num:SetWidth(numW)
        function b:WithIcon(path)
            self.icon:SetTexture(path)
            self.icon:SetShown(path ~= nil)
            self.name:ClearAllPoints()
            self.name:SetPoint("LEFT", path and 22 or 4, 0)
        end
        function b:Set(frac, r, g, bl)
            local w = (self.track:GetWidth() or 0)
            if w <= 0 then w = math.max(10, (self:GetWidth() or 200) - (nameW + 10) - (numW + 8)) end
            frac = math.max(0, math.min(1, frac or 0))
            self.fill:SetWidth(math.max(0.01, w * frac))
            self.fill:SetShown(frac > 0)
            self.fill:SetVertexColor(r or C.accent[1], g or C.accent[2], bl or C.accent[3], 0.9)
        end
        hot(b)
        return b
    end

    local sum = card("Members")
    sum.big = Kit.Text(sum, 26, C.accent, { font = Kit.FONT_NUM })
    sum.big:SetPoint("TOPLEFT", 12, -30)
    sum.of = Kit.Text(sum, 10, C.dim)
    sum.of:SetPoint("TOPLEFT", sum.big, "BOTTOMLEFT", 0, -2)
    sum.lines = {}
    for i = 1, 6 do
        local b = CreateFrame("Button", nil, sum)
        b:RegisterForClicks("LeftButtonUp")
        b:SetHeight(16)
        b:SetPoint("TOPLEFT", sum.of, "BOTTOMLEFT", -2, -8 - (i - 1) * 17)
        b:SetPoint("RIGHT", sum, "RIGHT", -8, 0)
        b.hl = Kit.Tex(b, "BACKGROUND", C.hover, 0)
        b.hl:SetAllPoints()
        b.l = Kit.Text(b, 11, C.dim)
        b.l:SetPoint("LEFT", 2, 0)
        b.v = Kit.Text(b, 11, C.text, { justify = "RIGHT", font = Kit.FONT_NUM })
        b.v:SetPoint("RIGHT", -2, 0)
        hot(b)
        sum.lines[i] = b
    end

    local classes = card("Classes")
    classes.rows = {}

    local levels = card("Levels")
    levels.cols, levels.ticks = {}, {}
    levels.area = CreateFrame("Frame", nil, levels)
    levels.area:SetPoint("TOPLEFT", 12, -30)
    levels.area:SetPoint("BOTTOMRIGHT", -12, 20)
    levels.base = Kit.Tex(levels, "BORDER", { 1, 1, 1, 0.10 })
    levels.base:SetHeight(1)
    levels.base:SetPoint("TOPLEFT", levels.area, "BOTTOMLEFT", 0, 0)
    levels.base:SetPoint("TOPRIGHT", levels.area, "BOTTOMRIGHT", 0, 0)

    local profs = card("Professions")
    profs.sub:SetText("members who know it  ·  best skill")
    profs.rows = {}

    local seen = card("Last online")
    seen.sub:SetText("all members")
    seen.rows = {}

    local comings = card("Comings and goings")
    comings.sub:SetText("30 days")
    comings.list = Kit.List(comings, 18, function(row)
        row.sign = Kit.Text(row, 12, C.good, { justify = "CENTER" })
        row.sign:SetPoint("LEFT", 2, 0)
        row.sign:SetWidth(12)
        row.text = Kit.Text(row, 11, C.text)
        row.text:SetPoint("LEFT", row.sign, "RIGHT", 4, 0)
        row.ago = Kit.Text(row, 10, C.faint, { justify = "RIGHT" })
        row.ago:SetPoint("RIGHT", -4, 0)
        row.ago:SetWidth(70)
        row.text:SetPoint("RIGHT", row.ago, "LEFT", -6, 0)
    end, function(row, e)
        local joined = e.k == "join"
        row.sign:SetText(joined and "+" or "-")
        Kit.Color(row.sign, joined and C.good or C.bad)
        local key = GW.Roster:Resolve(e.n)
        local m = key and GW.Roster:Get(key)
        local name = (m and m.name) or (tostring(e.n):match("^([^%-]+)") or tostring(e.n))
        local hex = m and GW.ClassHex(m.class) or Kit.Hex(C.dim)
        local what = joined and "joined" or (e.k == "kick" and "was removed" or "left")
        row.text:SetText("|cff" .. hex .. name .. "|r  |cff" .. Kit.Hex(C.dim) .. what .. "|r")
        row.ago:SetText(GW.Ago(e.t))
    end)
    comings.list:SetPoint("TOPLEFT", 8, -28)
    comings.list:SetPoint("BOTTOMRIGHT", -4, 6)
    comings.list:SetEmptyText("Nobody came or went.", "The guild's event log fills this in a minute after login.")

    local grid = card("Class × level")
    grid.cells, grid.rowLabels, grid.colLabels = {}, {}, {}

    local PAD, GAP = 12, 8
    local function place(f, x, y, w, h)
        f:ClearAllPoints()
        f:SetPoint("TOPLEFT", body, "TOPLEFT", x, -y)
        f:SetSize(math.max(20, w), math.max(20, h))
    end
    function S:Layout()
        local W, H = P:GetWidth() or 0, P:GetHeight() or 0
        if W < 100 or H < 100 then return end
        local top = 0
        local avail = math.max(H - 36 - PAD - 2 * GAP, 200 + 100 + 180)
        local h1 = math.max(math.floor(avail * 0.40), 200)
        local h2 = math.max(math.floor(avail * 0.25), 100)
        local h3 = avail - h1 - h2
        if h3 < 180 then h2 = math.max(100, h2 - (180 - h3)) end
        h3 = math.max(180, avail - h1 - h2)
        body:SetSize(W, h1 + h2 + h3 + 2 * GAP + PAD)
        local max = math.max(0, body:GetHeight() - (sc:GetHeight() or 0))
        if sc:GetVerticalScroll() > max then sc:SetVerticalScroll(max) end
        showThumb()
        local inner = W - 2 * PAD
        local sw = 190
        local half = math.floor((inner - sw - 2 * GAP) / 2)
        place(sum, PAD, top, sw, h1)
        place(classes, PAD + sw + GAP, top, half, h1)
        place(levels, PAD + sw + GAP + half + GAP, top, inner - sw - half - 2 * GAP, h1)
        place(profs, PAD, top + h1 + GAP, inner, h2)
        local third = math.floor((inner - 2 * GAP) / 3)
        place(seen, PAD, top + h1 + h2 + 2 * GAP, third, h3)
        place(comings, PAD + third + GAP, top + h1 + h2 + 2 * GAP, third, h3)
        place(grid, PAD + 2 * (third + GAP), top + h1 + h2 + 2 * GAP, inner - 2 * (third + GAP), h3)
    end
    P:SetScript("OnSizeChanged", function() S:Layout(); if P:IsVisible() and S.last then S:Paint(S.last) end end)

    local function compute()
        local now = GW.Now()
        local rid = GW.settings.statsRange or "3"
        local within = rid ~= "all" and (tonumber(rid) or 3) * MONTH or nil
        local L = maxLevel()
        local d = {
            all = 0, active = {}, nActive = 0, online = {}, levelSum = 0, known = {},
            byClass = {}, classN = {}, byLevel = {}, levelClass = {}, cell = {}, cellN = {},
            prof = {}, profTop = {}, profRank = {}, seen = {}, L = L, rid = rid,
        }
        local present = {}
        for _, key in ipairs(GW.Roster.keys) do
            local m = GW.Roster:Get(key)
            if m then
                d.all = d.all + 1
                if m.class then present[m.class] = true end
                local b
                if m.online then b = 1
                elseif not m.offFor then b = nil
                elseif m.offFor < DAY then b = 2
                elseif m.offFor <= 7 * DAY then b = 3
                elseif m.offFor <= MONTH then b = 4
                elseif m.offFor <= 3 * MONTH then b = 5
                else b = 6 end
                if b then
                    d.seen[b] = d.seen[b] or {}
                    d.seen[b][key] = true
                end
                local active = m.online or within == nil or (m.offFor ~= nil and m.offFor <= within)
                if active then
                    d.active[key] = true
                    d.nActive = d.nActive + 1
                    if m.online then d.online[key] = true end
                    local lv = math.max(1, math.min(L, tonumber(m.level) or 1))
                    d.levelSum = d.levelSum + lv
                    local cl = m.class or "?"
                    d.byClass[cl] = d.byClass[cl] or {}
                    d.byClass[cl][key] = true
                    d.classN[cl] = (d.classN[cl] or 0) + 1
                    d.byLevel[lv] = d.byLevel[lv] or {}
                    d.byLevel[lv][key] = true
                    d.levelClass[lv] = d.levelClass[lv] or {}
                    d.levelClass[lv][cl] = (d.levelClass[lv][cl] or 0) + 1
                    local band = lv >= L and "cap" or math.floor(lv / 10)
                    local ck = cl .. ":" .. band
                    d.cell[ck] = d.cell[ck] or {}
                    d.cell[ck][key] = true
                    d.cellN[ck] = (d.cellN[ck] or 0) + 1
                    local rec = Data:Get(key)
                    if rec and rec.profs and next(rec.profs) then d.known[key] = true end
                    for line, e in pairs(rec and rec.profs or {}) do
                        d.prof[line] = d.prof[line] or {}
                        d.prof[line][key] = true
                        d.profRank[line] = d.profRank[line] or {}
                        d.profRank[line][key] = e.rank or 0
                        d.profTop[line] = math.max(d.profTop[line] or 0, e.rank or 0)
                    end
                end
            end
        end
        d.classes = {}
        local order = CLASS_SORT_ORDER or CLASS_ORDER
        local listed = {}
        for _, cl in ipairs(order) do
            if present[cl] then d.classes[#d.classes + 1] = cl; listed[cl] = true end
        end
        for cl in pairs(present) do if not listed[cl] then d.classes[#d.classes + 1] = cl end end
        d.comings, d.joins, d.leaves = {}, {}, {}
        for _, e in ipairs(GW.Notices and GW.Notices:Comings() or {}) do
            if (e.t or 0) >= now - 30 * DAY and e.n and (e.k == "join" or e.k == "leave" or e.k == "kick") then
                d.comings[#d.comings + 1] = e
                local key = GW.Roster:Resolve(e.n)
                if e.k == "join" then
                    d.joins[#d.joins + 1] = e
                    if key and GW.Roster:Get(key) then d.newKeys = d.newKeys or {}; d.newKeys[key] = true end
                else
                    d.leaves[#d.leaves + 1] = e
                end
            end
        end
        table.sort(d.comings, function(a, b) return (a.t or 0) > (b.t or 0) end)
        return d
    end

    local function hex(c) return "|cff" .. Kit.Hex(c) end
    local function rangeText(rid)
        if rid == "all" then return "all members" end
        return "active in the last " .. (rid == "1" and "month" or (rid .. " months"))
    end

    local function paintSummary(d)
        sum.big:SetText(tostring(d.nActive))
        sum.of:SetText(d.rid == "all" and ("of " .. d.all .. " members") or ("active of " .. d.all .. " members"))
        local avg = d.nActive > 0 and string.format("%.1f", d.levelSum / d.nActive) or "-"
        local lines = {
            { "Online now", hex(C.good) .. size(d.online) .. "|r", d.online, "Online now" },
            { "Average level", avg },
            { "New (30 days)", hex(C.good) .. size(d.newKeys) .. "|r", d.newKeys, "Joined in the last 30 days" },
            { "Left (30 days)", hex(C.bad) .. #d.leaves .. "|r" },
            { "Professions known", size(d.known) .. " / " .. d.nActive, d.known, "Professions known" },
            { "At level " .. d.L, tostring(size(d.byLevel[d.L])), d.byLevel[d.L], "Level " .. d.L },
        }
        for i, b in ipairs(sum.lines) do
            local l = lines[i]
            if l then
                b.l:SetText(l[1])
                b.v:SetText(l[2])
                b.keys, b.title, b.label, b.extra = l[3], l[4], l[4], nil
                b:Show()
            else
                b:Hide()
            end
        end
    end

    local function paintClasses(d)
        local n = #d.classes
        local h = classes:GetHeight() or 200
        local rowH = n > 0 and math.max(12, math.min(18, math.floor((h - 34) / n))) or 18
        local most = 1
        for _, cl in ipairs(d.classes) do most = math.max(most, d.classN[cl] or 0) end
        classes.right:SetText(rangeText(d.rid))
        for i = 1, math.max(n, #classes.rows) do
            local b = classes.rows[i]
            local cl = d.classes[i]
            if cl then
                if not b then b = barRow(classes, 84, 28); classes.rows[i] = b end
                b:ClearAllPoints()
                b:SetPoint("TOPLEFT", 8, -28 - (i - 1) * rowH)
                b:SetPoint("RIGHT", classes, "RIGHT", -8, 0)
                b:SetHeight(rowH)
                local r, g, bl = classRGB(cl)
                b.name:SetText(className(cl))
                b.name:SetTextColor(r, g, bl)
                b.num:SetText(tostring(d.classN[cl] or 0))
                b:Set((d.classN[cl] or 0) / most, r, g, bl)
                b.keys, b.title, b.label = d.byClass[cl] or {}, className(cl), className(cl)
                b:Show()
            elseif b then
                b:Hide()
            end
        end
    end

    local function paintLevels(d)
        local L = d.L
        local area = levels.area
        local aw, ah = area:GetWidth() or 0, area:GetHeight() or 0
        if aw <= 0 or ah <= 0 then return end
        local tallest = 1
        for lv = 1, L do tallest = math.max(tallest, size(d.byLevel[lv])) end
        levels.right:SetText("tallest: " .. tallest)
        local colW = aw / L
        for lv = 1, L do
            local col = levels.cols[lv]
            if not col then
                col = CreateFrame("Button", nil, area)
                col:RegisterForClicks("LeftButtonUp")
                col.hl = Kit.Tex(col, "BACKGROUND", C.hover, 0)
                col.hl:SetAllPoints()
                col.segs = {}
                hot(col)
                levels.cols[lv] = col
            end
            col:ClearAllPoints()
            col:SetPoint("BOTTOMLEFT", area, "BOTTOMLEFT", (lv - 1) * colW, 0)
            col:SetSize(math.max(1, colW), ah)
            local y = 0
            local si = 0
            local barW = math.max(1, colW - (colW >= 4 and 1 or 0))
            for _, cl in ipairs(d.classes) do
                local cnt = d.levelClass[lv] and d.levelClass[lv][cl] or 0
                if cnt > 0 then
                    si = si + 1
                    local seg = col.segs[si]
                    if not seg then
                        seg = col:CreateTexture(nil, "ARTWORK")
                        seg:SetTexture(Kit.WHITE)
                        col.segs[si] = seg
                    end
                    local hh = ah * cnt / tallest
                    seg:ClearAllPoints()
                    seg:SetPoint("BOTTOMLEFT", col, "BOTTOMLEFT", 0, y)
                    seg:SetSize(barW, math.max(1, hh))
                    local r, g, b = classRGB(cl)
                    seg:SetVertexColor(r, g, b, 0.9)
                    seg:Show()
                    y = y + hh
                end
            end
            for j = si + 1, #col.segs do col.segs[j]:Hide() end
            col.keys = d.byLevel[lv] or {}
            col.title = "Level " .. lv .. "  (" .. size(col.keys) .. ")"
            col.label = "Level " .. lv
            col:Show()
        end
        for lv = L + 1, #levels.cols do levels.cols[lv]:Hide() end
        local marks = { 1 }
        for v = 10, L, 10 do marks[#marks + 1] = v end
        if marks[#marks] ~= L then marks[#marks + 1] = L end
        for i, v in ipairs(marks) do
            local t = levels.ticks[i]
            if not t then
                t = Kit.Text(levels, 9, C.faint, { justify = "CENTER" })
                levels.ticks[i] = t
            end
            t:ClearAllPoints()
            t:SetPoint("TOP", area, "BOTTOMLEFT", (v - 0.5) * colW, -4)
            t:SetText(tostring(v))
            t:Show()
        end
        for i = #marks + 1, #levels.ticks do levels.ticks[i]:Hide() end
    end

    local function paintProfs(d)
        local lines = {}
        for line in pairs(d.prof) do if Data.PROFS[line] then lines[#lines + 1] = line end end
        table.sort(lines, function(a, b)
            local sa, sb = Data.PROFS[a].secondary and 1 or 0, Data.PROFS[b].secondary and 1 or 0
            if sa ~= sb then return sa < sb end
            return Data.ProfName(a) < Data.ProfName(b)
        end)
        profs.right:SetText(size(d.known) .. " of " .. d.nActive .. " known")
        local nCols = 3
        local perCol = math.max(1, math.ceil(#lines / nCols))
        local w = profs:GetWidth() or 600
        local colW = math.floor((w - 16 - (nCols - 1) * 16) / nCols)
        local rowH = math.max(14, math.min(18, math.floor(((profs:GetHeight() or 120) - 32) / perCol)))
        for i = 1, math.max(#lines, #profs.rows) do
            local b = profs.rows[i]
            local line = lines[i]
            if line then
                if not b then b = barRow(profs, 96, 64); profs.rows[i] = b end
                local c = math.floor((i - 1) / perCol)
                local r = (i - 1) % perCol
                b:ClearAllPoints()
                b:SetPoint("TOPLEFT", profs, "TOPLEFT", 8 + c * (colW + 16), -28 - r * rowH)
                b:SetSize(colW, rowH)
                b:WithIcon(Data.ProfIcon(line))
                b.name:SetWidth(96 - 18)
                b.name:SetText(Data.ProfName(line))
                Kit.Color(b.name, C.text)
                local n = size(d.prof[line])
                b.num:SetText(n .. hex(C.faint) .. "  ·  " .. (d.profTop[line] or 0) .. "|r")
                b:Set(d.nActive > 0 and n / d.nActive or 0)
                b.keys, b.extra = d.prof[line], d.profRank[line]
                b.title, b.label = Data.ProfName(line) .. "  (" .. n .. ")", Data.ProfName(line)
                b:Show()
            elseif b then
                b:Hide()
            end
        end
        if not profs.none then
            profs.none = Kit.Text(profs, 11, C.faint)
            profs.none:SetPoint("TOPLEFT", 12, -34)
            profs.none:SetText("No professions known yet. They come from members who use the Workshop or share their skills.")
        end
        profs.none:SetShown(#lines == 0)
    end

    local SEEN = { "Online now", "Today", "1-7 days", "8-30 days", "1-3 months", "Longer" }
    local SEEN_C = { C.good, C.good, { 0.55, 0.80, 0.45, 1 }, C.warn, { 0.90, 0.55, 0.30, 1 }, C.faint }
    local function paintSeen(d)
        local h = seen:GetHeight() or 160
        local rowH = math.max(14, math.min(24, math.floor((h - 32) / #SEEN)))
        for i, label in ipairs(SEEN) do
            local b = seen.rows[i]
            if not b then b = barRow(seen, 80, 34); seen.rows[i] = b end
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", 8, -28 - (i - 1) * rowH)
            b:SetPoint("RIGHT", seen, "RIGHT", -8, 0)
            b:SetHeight(rowH)
            b.name:SetText(label)
            Kit.Color(b.name, C.dim)
            local n = size(d.seen[i])
            b.num:SetText(tostring(n))
            local c = SEEN_C[i]
            b:Set(d.all > 0 and n / d.all or 0, c[1], c[2], c[3])
            b.keys, b.title, b.label = d.seen[i] or {}, "Last online: " .. label .. "  (" .. n .. ")", "Last online: " .. label
            b:Show()
        end
    end

    local function paintComings(d)
        comings.right:SetText(hex(C.good) .. "+" .. #d.joins .. "|r  " .. hex(C.bad) .. "-" .. #d.leaves .. "|r")
        comings.list:SetData(d.comings)
    end

    local function paintGrid(d)
        local L = d.L
        local bands = {}
        for b = 0, math.floor((L - 1) / 10) do
            local lo, hi = math.max(1, b * 10), math.min(L - 1, b * 10 + 9)
            if lo <= hi then bands[#bands + 1] = { id = b, text = lo .. "-" .. hi } end
        end
        bands[#bands + 1] = { id = "cap", text = tostring(L) }
        local w, h = grid:GetWidth() or 300, grid:GetHeight() or 160
        local labW = 70
        local nR = #d.classes
        local cellW = math.max(14, math.floor((w - 16 - labW) / #bands))
        local cellH = nR > 0 and math.max(10, math.min(18, math.floor((h - 50) / nR))) or 16
        local most = 1
        for _, n in pairs(d.cellN) do most = math.max(most, n) end
        for j, bd in ipairs(bands) do
            local t = grid.colLabels[j]
            if not t then t = Kit.Text(grid, 9, C.faint, { justify = "CENTER" }); grid.colLabels[j] = t end
            t:ClearAllPoints()
            t:SetPoint("TOP", grid, "TOPLEFT", 8 + labW + (j - 0.5) * cellW, -28)
            t:SetText(bd.text)
            t:Show()
        end
        for j = #bands + 1, #grid.colLabels do grid.colLabels[j]:Hide() end
        local used = 0
        for i, cl in ipairs(d.classes) do
            local lab = grid.rowLabels[i]
            if not lab then lab = Kit.Text(grid, 10, C.text); grid.rowLabels[i] = lab end
            lab:ClearAllPoints()
            lab:SetPoint("LEFT", grid, "TOPLEFT", 10, -42 - (i - 0.5) * cellH)
            lab:SetWidth(labW - 4)
            lab:SetText(className(cl))
            lab:SetTextColor(classRGB(cl))
            lab:Show()
            for j, bd in ipairs(bands) do
                used = used + 1
                local cell = grid.cells[used]
                if not cell then
                    cell = CreateFrame("Button", nil, grid)
                    cell:RegisterForClicks("LeftButtonUp")
                    cell.bg = Kit.Tex(cell, "BACKGROUND", C.bg)
                    cell.bg:SetPoint("TOPLEFT", 1, -1)
                    cell.bg:SetPoint("BOTTOMRIGHT", -1, 1)
                    cell.t = Kit.Text(cell, 10, C.text, { justify = "CENTER", font = Kit.FONT_NUM })
                    cell.t:SetPoint("CENTER")
                    hot(cell)
                    grid.cells[used] = cell
                end
                cell:ClearAllPoints()
                cell:SetPoint("TOPLEFT", grid, "TOPLEFT", 8 + labW + (j - 1) * cellW, -42 - (i - 1) * cellH)
                cell:SetSize(cellW, cellH)
                local ck = cl .. ":" .. bd.id
                local n = d.cellN[ck] or 0
                local r, g, b = classRGB(cl)
                if n > 0 then
                    cell.bg:SetColorTexture(r, g, b, 0.18 + 0.67 * n / most)
                    cell.t:SetText(tostring(n))
                else
                    cell.bg:SetColorTexture(1, 1, 1, 0.03)
                    cell.t:SetText("")
                end
                cell.keys = d.cell[ck]
                cell.title = className(cl) .. ", level " .. bd.text .. "  (" .. n .. ")"
                cell.label = className(cl) .. " " .. bd.text
                cell:Show()
            end
        end
        for i = nR + 1, #grid.rowLabels do grid.rowLabels[i]:Hide() end
        for k = used + 1, #grid.cells do grid.cells[k]:Hide() end
    end

    S.tour = { range = bar, sum = sum, classes = classes, levels = levels, profs = profs, seen = seen,
        comings = comings, grid = grid }

    function S:Paint(d)
        paintSummary(d)
        paintClasses(d)
        paintLevels(d)
        paintProfs(d)
        paintSeen(d)
        paintComings(d)
        paintGrid(d)
    end

    function S:Refresh()
        range:Select(GW.settings.statsRange or "3")
        self:Layout()
        local d = compute()
        self.last = d
        self:Paint(d)
        return string.format("%d %s  ·  %d members  ·  %d online", d.nActive, d.rid == "all" and "shown" or "active",
            d.all, size(d.online))
    end

    return S
end
