local _, ns = ...
local GW = ns.GW
local Kit = GW.Kit
local C = Kit.C
local UI = GW.UI
local Data = GW.Data

local ROW_H = 26
local function P() return GW.Profiles end
local function N() return GW.Notices end
local function amOfficer() return GW.Notices and GW.Notices:AmOfficer() end

local function box(parent, w, h, opts)
    opts = opts or {}
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(w or 120, h or 24)
    f.bg = Kit.Tex(f, "BACKGROUND", C.bg)
    f.bg:SetAllPoints()
    Kit.Border(f, C.border)
    local eb = CreateFrame("EditBox", nil, f)
    eb:SetPoint("TOPLEFT", 7, opts.multi and -6 or 0)
    eb:SetPoint("BOTTOMRIGHT", -7, opts.multi and 6 or 0)
    eb:SetFont(Kit.FONT, 12, "")
    eb:SetTextColor(C.text[1], C.text[2], C.text[3])
    eb:SetAutoFocus(false)
    eb:SetMultiLine(opts.multi and true or false)
    if opts.max then eb:SetMaxBytes(opts.max + 1) end
    if opts.numeric then eb:SetNumeric(true) end
    eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    if not opts.multi then eb:SetScript("OnEnterPressed", function(self) self:ClearFocus() end) end
    eb:SetScript("OnEditFocusGained", function() f:SetBorderColor(C.accent, 0.8) end)
    eb:SetScript("OnEditFocusLost", function() f:SetBorderColor(C.border) end)
    f:EnableMouse(true)
    f:SetScript("OnMouseDown", function() if eb:IsEnabled() then eb:SetFocus() end end)
    if opts.placeholder then
        local ph = Kit.Text(f, 12, C.faint)
        ph:SetPoint("TOPLEFT", eb, "TOPLEFT", 0, opts.multi and 0 or -5)
        ph:SetPoint("RIGHT", eb, "RIGHT", 0, 0)
        if not opts.multi then ph:SetWordWrap(false) end
        ph:SetText(opts.placeholder)
        f.ph = ph
        eb:HookScript("OnTextChanged", function(self) ph:SetShown((self:GetText() or "") == "") end)
    end
    f.edit = eb
    function f:GetText() return eb:GetText() or "" end
    function f:SetText(t) eb:SetText(t or "") end
    function f:SetReadOnly(ro)
        eb:EnableMouse(not ro)
        if ro then eb:ClearFocus() end
        eb:SetTextColor((ro and C.dim or C.text)[1], (ro and C.dim or C.text)[2], (ro and C.dim or C.text)[3])
    end
    return f
end

Kit.Box = box

local function label(parent, text, size, c)
    local fs = Kit.Text(parent, size or 12, c or C.text)
    fs:SetText(text)
    return fs
end

local function shortDate(ts)
    if not ts or ts <= 0 then return "" end
    return date("%b %d, %Y", ts)
end

local function profList(key, all)
    local rec = Data:Get(key)
    local list = {}
    for line, e in pairs(rec and rec.profs or {}) do
        local p = Data.PROFS[line]
        local sec = p and p.secondary or false
        if all or not sec then
            list[#list + 1] = { line = line, name = Data.ProfName(line), rank = e.rank or 0, secondary = sec }
        end
    end
    local SEC_ORDER = { [185] = 1, [129] = 2, [356] = 3, [794] = 4 }
    local function craft(e) local p = Data.PROFS[e.line]; return p and p.craft and true or false end
    table.sort(list, function(a, b)
        if a.secondary ~= b.secondary then return not a.secondary end
        if a.secondary then return (SEC_ORDER[a.line] or 9) < (SEC_ORDER[b.line] or 9) end
        if craft(a) ~= craft(b) then return craft(a) end
        return a.name < b.name
    end)
    local mainN = 0
    for _, e in ipairs(list) do
        if e.secondary then e.slot = 2 + (SEC_ORDER[e.line] or 4)
        else mainN = mainN + 1; e.slot = mainN end
    end
    return list
end

local function profText(key)
    local list = profList(key)
    if #list == 0 then return "", 0 end
    local parts, top = {}, 0
    for i, e in ipairs(list) do
        if i > 2 then break end
        parts[#parts + 1] = e.name .. (e.rank > 0 and (" " .. e.rank) or "")
        top = math.max(top, e.rank)
    end
    return table.concat(parts, " / "), top
end

local function offText(m)
    if m.online then return "|cff" .. Kit.Hex(C.good) .. "Now|r" end
    if not m.offFor then return "—" end
    local d = m.offFor
    if d < 3600 then return "< 1h" end
    if d < 86400 then return math.floor(d / 3600) .. "h" end
    if d < 86400 * 60 then return math.floor(d / 86400) .. "d" end
    return math.floor(d / (86400 * 30)) .. "mo"
end

local STATUS = { [1] = "AFK", [2] = "DND" }

local COLS = {
    { key = "level", head = "Lvl", w = 40, align = "CENTER", text = function(i) return i.m.level or "" end,
      sort = function(i) return i.m.level or 0 end, name = "Level" },
    { key = "class", head = "Class", w = 80, text = function(i)
        return (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[i.m.class]) or i.m.class or "" end,
      sort = function(i) return i.m.class or "" end, name = "Class" },
    { key = "spec", head = "Spec", w = 100, text = function(i)
        local sp = GW.Character and GW.Character:SpecOf(i.key)
        return sp and sp.name or "" end,
      sort = function(i)
        local sp = GW.Character and GW.Character:SpecOf(i.key)
        return sp and ((i.m.class or "") .. sp.name) or "~" end, name = "Spec (talents)" },
    { key = "role", head = "Role", w = 66, align = "CENTER", text = function(i)
        local Ch = GW.Character
        local sp = Ch and Ch:SpecOf(i.key)
        local off = Ch and Ch:OffOf(i.key)
        if not (sp or off) then return "" end
        return (sp and Ch.SpecIcons(sp, 14) or "") .. (off and (" |cff" .. Kit.Hex(C.faint) .. "/|r " .. Ch.RoleIcon(off.role, 12)) or "") end,
      roles = function(i)
        local Ch = GW.Character
        local sp = Ch and Ch:SpecOf(i.key)
        local off = Ch and Ch:OffOf(i.key)
        local out = {}
        if sp then
            if sp.role then out[1] = { role = sp.role }
            else for _, r in ipairs(sp.roles or {}) do out[#out + 1] = { role = r } end end
        end
        if off and off.role then out[#out + 1] = { role = off.role, off = true } end
        return out end,
      sort = function(i)
        local sp = GW.Character and GW.Character:SpecOf(i.key)
        local order = { t = 1, h = 2, d = 3 }
        return sp and (order[sp.role or "t"] or 4) or 9 end, name = "Role (main / off spec)" },
    { key = "rank", head = "Rank", w = 96, text = function(i) return i.m.rank or "" end,
      sort = function(i) return i.m.rankIndex or 99 end, name = "Rank" },
    { key = "lastSeen", head = "Last seen", w = 70, align = "RIGHT", text = function(i) return offText(i.m) end,
      sort = function(i) return i.m.online and -1 or (i.m.offFor or 1e12) end, name = "Last seen" },
    { key = "professions", head = "Professions", w = 120, icons = function(i) return profList(i.key, true) end,
      text = function(i) return (profText(i.key)) end,
      sort = function(i) return -select(2, profText(i.key)) end, name = "Professions" },
    { key = "zone", head = "Zone", w = 130, text = function(i) return i.m.online and (i.m.zone or "") or "" end,
      sort = function(i) return i.m.online and (i.m.zone or "") or "~" end, name = "Zone" },
    { key = "note", head = "Note", w = 140, text = function(i) return i.m.note or "" end,
      sort = function(i) return (i.m.note or "") == "" and "~" or i.m.note:lower() end, name = "Public note" },
    { key = "officerNote", head = "Officer note", w = 140, text = function(i) return i.m.onote or "" end,
      sort = function(i) return (i.m.onote or "") == "" and "~" or i.m.onote:lower() end, name = "Officer note",
      offered = function() return GW.CanViewOfficerNote() end },
    { key = "birthday", head = "Birthday", w = 74, align = "CENTER", text = function(i)
        local bd = P():BirthdayOf(i.key)
        local t = bd and P().BirthdayText(bd) or ""
        local soon = bd and P().DaysUntil(bd)
        if soon and soon <= 7 then t = "|cff" .. Kit.Hex(C.accent) .. t .. "|r" end
        return t end,
      sort = function(i) local bd = P():BirthdayOf(i.key); return bd and P().DaysUntil(bd) or 999 end, name = "Birthday" },
    { key = "discord", head = "Discord", w = 120, text = function(i) return P():DiscordOf(i.key) or "" end,
      sort = function(i) return (P():DiscordOf(i.key) or "~"):lower() end, name = "Discord name" },
    { key = "tz", head = "Timezone", w = 74, align = "CENTER", text = function(i)
        local q = GW.Character and GW.Character:TzOf(i.key)
        if not q then return "" end
        return GW.Character.TzName(q) or GW.Character.UtcText(q) end,
      sort = function(i) return (GW.Character and GW.Character:TzOf(i.key)) or 999 end, name = "Timezone" },
    { key = "joined", head = "Joined", w = 90, align = "RIGHT", text = function(i)
        local at, src = P():JoinOf(i.key)
        if not at then return "" end
        local t = date("%b %d %y", at)
        return src == "seen" and ("|cff" .. Kit.Hex(C.dim) .. "by " .. t .. "|r") or t end,
      sort = function(i) return P():JoinOf(i.key) or 1e12 end, name = "Joined the guild" },
    { key = "enchants", head = "Enchants", w = 70, align = "CENTER", text = function(i)
        local missing = GW.Gear and GW.Gear:Missing(i.key)
        if not missing then return "" end
        return "|cff" .. Kit.Hex(#missing > 0 and C.bad or C.good) .. (#missing > 0 and #missing or "all") .. "|r" end,
      sort = function(i)
        local missing = GW.Gear and GW.Gear:Missing(i.key)
        return missing and -#missing or 1 end,
      name = "Missing enchants" },
    { key = "attune", head = "Attuned", w = 64, align = "CENTER", centerIcons = true, text = function(i)
        local t = GW.Character and GW.Character:AttuneIcons(i.key)
        return t or "" end,
      icons = function(i)
        local out, Ch = {}, GW.Character
        for _, x in ipairs(Ch and Ch:AttuneAll(i.key) or {}) do
            out[#out + 1] = { icon = x.a.icon, name = x.a.long, rank = 0, dim = not x.has,
                sub = x.has and (x.a.have or "Attuned") or Ch.MissingText(x.a) }
        end
        return out end,
      sort = function(i)
        local Ch = GW.Character
        if not (Ch and Ch:AttuneKnown(i.key)) then return 100 end
        return 50 - #Ch:AttuneList(i.key) end,
      name = "Attunements" },
    { key = "workshop", head = "Workshop", w = 70, align = "CENTER", text = function(i)
        local v = P():VersionOf(i.key)
        if not v then
            return GW.Comm.peers[i.key] and ("|cff" .. Kit.Hex(C.dim) .. "?|r") or ""
        end
        local cmp = P().CompareVersions(v, GW.version)
        return "|cff" .. Kit.Hex(cmp < 0 and C.warn or C.good) .. v .. "|r" end,
      sort = function(i)
        local v = P():VersionOf(i.key)
        if not v then return GW.Comm.peers[i.key] and "~0" or "~~" end
        local parts = {}
        for n in v:gmatch("%d+") do parts[#parts + 1] = string.format("%04d", 9999 - tonumber(n)) end
        return table.concat(parts, ".") end,
      name = "Guild Workshop version" },
}
local COL = {}
for _, c in ipairs(COLS) do COL[c.key] = c end
local DEFAULT_COLS = { "level", "class", "rank", "lastSeen", "professions", "zone", "note" }

local CARD_FIELDS = {
    { "Zone" }, { "Rank" }, { "Spec" }, { "Off spec" }, { "Last online" }, { "Attuned", "Attunements" },
    { "Professions" }, { "Birthday" }, { "Discord" }, { "Timezone" }, { "Joined", "Joined the guild" },
    { "Workshop", "Guild Workshop version" }, { "Enchants", "Missing enchants" },
    { "Alts", "Other characters" }, { "Note", "Public note" }, { "Officer note", "Officer note", officer = true },
}
local function cardHidden() return type(GW.settings.cardHide) == "table" and GW.settings.cardHide or {} end

local function offered(c) return not c.offered or c.offered() end

local function shownCols()
    local list = type(GW.settings.rosterCols) == "table" and GW.settings.rosterCols or DEFAULT_COLS
    local out, seen = {}, {}
    for _, k in ipairs(list) do
        local c = COL[k]
        if c and not seen[k] and offered(c) then seen[k] = true; out[#out + 1] = c end
    end
    return out
end

local function colList()
    local list = type(GW.settings.rosterCols) == "table" and GW.settings.rosterCols or DEFAULT_COLS
    local out = {}
    for _, k in ipairs(list) do if COL[k] then out[#out + 1] = k end end
    return out
end

local function setShown(key, on)
    local list = colList()
    local at
    for i, k in ipairs(list) do if k == key then at = i end end
    if on and not at then list[#list + 1] = key elseif not on and at then table.remove(list, at) end
    GW.settings.rosterCols = list
end

local function move(key, delta)
    local list = colList()
    for i, k in ipairs(list) do
        if k == key then
            local j = i + delta
            if list[j] then list[i], list[j] = list[j], list[i] end
            break
        end
    end
    GW.settings.rosterCols = list
end

local MODES = { { "roster", "Roster" }, { "stats", "Stats" }, { "news", "News" }, { "chat", "Chat" }, { "profile", "Profile" }, { "recruit", "Recruit" }, { "welcome", "Welcome" } }

local function specTooltip(owner, key)
    local Ch = GW.Character
    local m = GW.Roster:Get(key)
    if not (Ch and m) then return end
    local sp, main, off = Ch:SpecOf(key), Ch:SpecText(key), Ch:OffText(key)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    local r, g, b = GW.ClassColor(m.class)
    GameTooltip:AddLine(m.name, r, g, b)
    GameTooltip:AddDoubleLine("Main spec", main or "not shared", 0.6, 0.6, 0.65, 1, 1, 1)
    GameTooltip:AddDoubleLine("Off spec", off or "none", 0.6, 0.6, 0.65, 1, 1, 1)
    if sp then
        GameTooltip:AddLine(sp.picked and "They chose their main spec." or "Main spec is read from their talents.", 0.5, 0.5, 0.55)
    end
    GameTooltip:Show()
end

local function roleBadge(parent, onClick)
    local f = CreateFrame("Frame", nil, parent)
    f:EnableMouse(true)
    f:SetScript("OnEnter", function(self) if parent.item then specTooltip(self, parent.item.key) end end)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f:SetScript("OnMouseUp", function(_, button) if parent.item then onClick(parent.item, button, parent) end end)
    f.tex = f:CreateTexture(nil, "ARTWORK")
    f.tex:SetAllPoints()
    function f:SetRole(role, size, dim)
        local path = GW.Character and GW.Character.ROLE_TEXTURES[role]
        if not path then self:Hide(); return end
        self:SetSize(size, size)
        self.tex:SetTexture(path)
        self:SetAlpha(dim and 0.55 or 1)
        self:Show()
    end
    return f
end

local function altIcon(row, onClick)
    local f = CreateFrame("Frame", nil, row)
    f:SetSize(11, 11)
    f:EnableMouse(true)
    f.tex = f:CreateTexture(nil, "ARTWORK")
    f.tex:SetAllPoints()
    f.tex:SetTexture("Interface\\Icons\\Ability_Rogue_Disguise")
    if not f.tex:GetTexture() then f.tex:SetTexture("Interface\\Icons\\INV_Misc_GroupLooking") end
    f.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    f:SetScript("OnEnter", function(self)
        local main = row.item and GW.Alts:MainOf(row.item.key)
        if not main then return end
        local m = GW.Roster:Get(main)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if m then
            local r, g, b = GW.ClassColor(m.class)
            GameTooltip:AddLine(m.name, r, g, b)
        else
            GameTooltip:AddLine(main:match("^([^%-]+)") or main, 1, 1, 1)
        end
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f:SetScript("OnMouseUp", function(_, button) if row.item then onClick(row.item, button, row) end end)
    function f:Place(name, room)
        local w = name.GetUnboundedStringWidth and name:GetUnboundedStringWidth() or name:GetStringWidth()
        if GW.IsSecret(w) then w = room end
        self:ClearAllPoints()
        self:SetPoint("LEFT", name, "LEFT", math.min(math.ceil(w), room - 16) + 5, 0)
        name:SetWidth(room - 16)
    end
    return f
end

local function build(parent)
    local view = { mode = "roster", sort = "rank", asc = true, chatKind = "guild" }
    do
        local saved = GW.settings.rosterSort
        if type(saved) == "table" then
            local ok = saved.key == "name"
            for _, c in ipairs(shownCols()) do ok = ok or c.key == saved.key end
            if ok then view.sort, view.asc = saved.key, saved.asc and true or false end
        end
    end
    view.tour = {}
    local panels = {}

    local toolbar = CreateFrame("Frame", nil, parent)
    toolbar:SetPoint("TOPLEFT")
    toolbar:SetPoint("TOPRIGHT")
    toolbar:SetHeight(48)
    local heading = Kit.Text(toolbar, 15, C.text)
    heading:SetPoint("LEFT", 18, 2)
    local count = Kit.Text(toolbar, 11, C.dim)
    count:SetPoint("LEFT", heading, "RIGHT", 10, -1)
    local modes = Kit.Segmented(toolbar, MODES, function(id) view.mode = id; UI:Refresh() end, 26)
    modes:SetPoint("RIGHT", -16, 0)
    modes:Select("roster")
    view.modes, view.tour.modes = modes, modes

    local function panel(id)
        local f = CreateFrame("Frame", nil, parent)
        f:SetPoint("TOPLEFT", toolbar, "BOTTOMLEFT", 0, 0)
        f:SetPoint("BOTTOMRIGHT")
        f:Hide()
        panels[id] = f
        return f
    end

    local roster = panel("roster")
    local rbar = CreateFrame("Frame", nil, roster)
    rbar:SetPoint("TOPLEFT", 0, 0)
    rbar:SetPoint("TOPRIGHT", 0, 0)
    rbar:SetHeight(28)
    local online = Kit.Check(rbar, "Online only", function(on) GW.settings.rosterOnline = on; UI:Refresh() end)
    online:SetPoint("LEFT", 18, 0)
    online:SetChecked(GW.settings.rosterOnline)
    local colsBtn = Kit.Button(rbar, "Columns", 84, 22, "ghost")
    colsBtn:SetPoint("RIGHT", -16, 0)
    colsBtn.tip = "Pick the columns and their order. Saved for every character on this account."
    local gameBtn = CreateFrame("Button", nil, rbar)
    gameBtn:SetSize(24, 24)
    gameBtn:SetPoint("RIGHT", colsBtn, "LEFT", -8, 0)
    gameBtn.icon = gameBtn:CreateTexture(nil, "ARTWORK")
    gameBtn.icon:SetPoint("TOPLEFT", 2, -2)
    gameBtn.icon:SetPoint("BOTTOMRIGHT", -2, 2)
    gameBtn.icon:SetTexture("Interface\\Icons\\INV_Shirt_GuildTabard_01")
    if not gameBtn.icon:GetTexture() then gameBtn.icon:SetTexture("Interface\\Icons\\INV_Misc_TabardPVP_01") end
    gameBtn.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    gameBtn.bg = Kit.Tex(gameBtn, "BACKGROUND", C.bg)
    gameBtn.bg:SetAllPoints()
    Kit.Border(gameBtn, C.border)
    gameBtn.glow = Kit.Tex(gameBtn, "OVERLAY", C.accent, 0)
    gameBtn.glow:SetAllPoints()
    gameBtn:SetScript("OnEnter", function(self)
        Kit.Color(self.glow, C.accent, 0.18)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
        GameTooltip:AddLine("Game's guild window", 1, 1, 1)
        GameTooltip:AddLine("Opens the game's own guild window. Ctrl + J does too when Guild Workshop opens on J.", 0.75, 0.75, 0.75, true)
        GameTooltip:Show()
    end)
    gameBtn:SetScript("OnLeave", function(self) Kit.Color(self.glow, C.accent, 0); GameTooltip:Hide() end)
    gameBtn:SetScript("OnMouseDown", function(self) self.icon:SetPoint("TOPLEFT", 3, -3) end)
    gameBtn:SetScript("OnMouseUp", function(self) self.icon:SetPoint("TOPLEFT", 2, -2) end)
    gameBtn:SetScript("OnClick", function() GW.GuildMenu:OpenGame() end)
    local inviteBtn = Kit.Button(rbar, "Invite Member", nil, 22, "ghost")
    inviteBtn:SetPoint("RIGHT", gameBtn, "LEFT", -8, 0)
    inviteBtn.tip = "Invite someone to the guild by name."
    inviteBtn:SetScript("OnClick", function() GW.GuildActions:OpenInvite() end)
    local hidden = Kit.Text(rbar, 10, C.faint, { justify = "RIGHT" })
    hidden:SetPoint("RIGHT", inviteBtn, "LEFT", -10, 0)
    local onlyChip = Kit.Button(rbar, "", nil, 20, "ghost")
    onlyChip:SetPoint("LEFT", online, "RIGHT", 12, 0)
    onlyChip:Hide()
    onlyChip.tip = "Showing only these members, from Stats. Click to show everyone."
    onlyChip:SetScript("OnClick", function() view.only = nil; UI:Refresh() end)

    local head = CreateFrame("Frame", nil, roster)
    head:SetPoint("TOPLEFT", rbar, "BOTTOMLEFT", 0, -2)
    head:SetPoint("TOPRIGHT", rbar, "BOTTOMRIGHT", 0, -2)
    head:SetHeight(20)
    local hrule = Kit.Rule(head, { 1, 1, 1, 0.07 })
    hrule:SetPoint("BOTTOMLEFT", 10, 0)
    hrule:SetPoint("BOTTOMRIGHT", -10, 0)
    head.buttons = {}

    local layout = { cols = {}, nameW = 180 }

    local MIN_W, MAX_W, NAME_MIN = 36, 420, 120
    local function colW(c)
        local saved = type(GW.settings.rosterColW) == "table" and GW.settings.rosterColW[c.key]
        return math.max(MIN_W, math.min(MAX_W, tonumber(saved) or c.w))
    end
    local function savedNameW()
        local saved = type(GW.settings.rosterColW) == "table" and tonumber(GW.settings.rosterColW.name)
        return saved and math.max(NAME_MIN, math.min(600, saved)) or nil
    end
    local function setW(key, w)
        if type(GW.settings.rosterColW) ~= "table" then GW.settings.rosterColW = {} end
        GW.settings.rosterColW[key] = w and math.floor(w + 0.5) or nil
    end

    local function headButton(i)
        local b = head.buttons[i]
        if b then return b end
        b = CreateFrame("Button", nil, head)
        b:SetHeight(20)
        b.t = Kit.Text(b, 10, C.faint)
        b.t:SetAllPoints()
        b:SetScript("OnClick", function(self)
            if self.dragged then self.dragged = nil; return end
            if view.sort == self.key then view.asc = not view.asc else view.sort, view.asc = self.key, true end
            GW.settings.rosterSort = { key = view.sort, asc = view.asc }
            UI:Refresh()
        end)
        b:SetScript("OnMouseDown", function(self, button)
            if button ~= "LeftButton" or self.key == "name" then return end
            local sx = GetCursorPosition() / self:GetEffectiveScale()
            self:SetScript("OnUpdate", function(s)
                local cx = GetCursorPosition() / s:GetEffectiveScale()
                if not s.moving and math.abs(cx - sx) > 8 then s.moving = true end
                if s.moving then
                    local at, x = view.dropAt(cx)
                    view.marker:ClearAllPoints()
                    view.marker:SetPoint("TOPLEFT", head, "TOPLEFT", x - 1, 0)
                    view.marker:Show()
                    s.dropIndex = at
                    Kit.Color(s.t, C.accent)
                end
            end)
        end)
        b:SetScript("OnMouseUp", function(self)
            self:SetScript("OnUpdate", nil)
            view.marker:Hide()
            if self.moving then
                self.moving = nil
                self.dragged = true
                view.moveTo(self.key, self.dropIndex)
                C_Timer.After(0, function() self.dragged = nil end)
            end
        end)
        b:SetScript("OnEnter", function(self) Kit.Color(self.t, C.text) end)
        b:SetScript("OnLeave", function(self) Kit.Color(self.t, view.sort == self.key and C.accent or C.faint) end)
        local grip = CreateFrame("Button", nil, head)
        grip:SetSize(10, 20)
        grip:SetPoint("CENTER", b, "RIGHT", 4, 0)
        grip:SetFrameLevel(b:GetFrameLevel() + 2)
        grip.line = Kit.Tex(grip, "OVERLAY", { 1, 1, 1, 0.10 })
        grip.line:SetWidth(1)
        grip.line:SetPoint("TOP", 0, -3)
        grip.line:SetPoint("BOTTOM", 0, 3)
        grip:SetScript("OnEnter", function(self)
            Kit.Color(self.line, C.accent, 0.9)
            if SetCursor then SetCursor("Interface\\CURSOR\\UI-Cursor-SizeRight") end
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText("Drag to resize  ·  double-click to reset", 1, 1, 1)
            GameTooltip:Show()
        end)
        grip:SetScript("OnLeave", function(self)
            if not self.drag then Kit.Color(self.line, { 1, 1, 1 }, 0.10) end
            if SetCursor then SetCursor(nil) end
            GameTooltip:Hide()
        end)
        grip:SetScript("OnMouseDown", function(self, button)
            if button ~= "LeftButton" then return end
            GameTooltip:Hide()
            local x = GetCursorPosition() / self:GetEffectiveScale()
            self.drag = { x = x, w = b.colWidth or 100, key = b.key, max = view.roomFor(b.key, b.colWidth or 100) }
            self:SetScript("OnUpdate", function(g)
                local cx = GetCursorPosition() / g:GetEffectiveScale()
                local d = g.drag
                if not d then return end
                if not d.live and math.abs(cx - d.x) < 3 then return end
                d.live = true
                local nw = d.w + (cx - d.x)
                if d.key == "name" then nw = math.max(NAME_MIN, math.min(600, nw))
                else nw = math.max(MIN_W, math.min(MAX_W, nw)) end
                nw = math.min(nw, d.max)
                if math.abs(nw - (g.lastW or 0)) >= 1 then
                    g.lastW = nw
                    setW(d.key, nw)
                    view.layoutHeads()
                    if GetTime() - (g.rowsAt or 0) > 0.12 and view.refreshRows then g.rowsAt = GetTime(); view.refreshRows() end
                end
            end)
        end)
        grip:SetScript("OnMouseUp", function(self)
            local moved = self.drag and self.drag.live
            self.drag, self.lastW, self.rowsAt = nil, nil, nil
            self:SetScript("OnUpdate", nil)
            if moved and view.relayout then view.relayout() end
            if not self:IsMouseOver() then Kit.Color(self.line, { 1, 1, 1 }, 0.10) end
        end)
        grip:SetScript("OnDoubleClick", function()
            setW(b.key, nil)
            if view.relayout then view.relayout() end
        end)
        b.grip = grip
        head.buttons[i] = b
        return b
    end

    local list
    local function rowIcon(row)
        local b = CreateFrame("Button", nil, row)
        b:SetSize(16, 16)
        b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        b.tex = b:CreateTexture(nil, "ARTWORK")
        b.tex:SetAllPoints()
        b.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        b.rank = Kit.Text(b, 11, C.text)
        b.rank:SetPoint("LEFT", b, "RIGHT", 3, 0)
        b:SetScript("OnEnter", function(self)
            if not self.e then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(self.e.name, 1, 1, 1)
            if self.e.sub then
                if self.e.dim then GameTooltip:AddLine(self.e.sub, 0.6, 0.6, 0.6) else GameTooltip:AddLine(self.e.sub, 0.4, 0.85, 0.4) end
            end
            if (self.e.rank or 0) > 0 then GameTooltip:AddLine("Skill " .. self.e.rank, 0.8, 0.8, 0.8) end
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        b:SetScript("OnClick", function(self, button)
            local r = self.row
            if r and r.item and list.onClick then list.onClick(r.item, button, r) end
        end)
        return b
    end
    list = Kit.List(roster, ROW_H, function(row)
        row.class = Kit.ClassIcon(row, 18)
        row.class:SetPoint("LEFT", 16, 0)
        row.dot = Kit.Dot(row, 7)
        row.dot:SetPoint("LEFT", row.class, "RIGHT", 4, 0)
        row.name = Kit.Text(row, 12, C.text)
        row.name:SetPoint("LEFT", row.dot, "RIGHT", 6, 0)
        row.cells = {}
        row.sep = Kit.Tex(row, "BORDER", { 1, 1, 1, 0.03 })
        row.sep:SetHeight(1)
        row.sep:SetPoint("BOTTOMLEFT", 12, 0)
        row.sep:SetPoint("BOTTOMRIGHT", -4, 0)
        function row:OnHover(on)
            if not on or not self.item then GameTooltip:Hide(); return end
            local i, m = self.item, self.item.m
            GameTooltip:SetOwner(self, "ANCHOR_CURSOR_RIGHT")
            local r, g, b = GW.ClassColor(m.class)
            GameTooltip:AddLine(m.name, r, g, b)
            GameTooltip:AddDoubleLine("Level " .. (m.level or "?"), m.rank or "", 0.8, 0.8, 0.85, 0.8, 0.8, 0.85)
            if m.online and m.zone then GameTooltip:AddLine(m.zone, 0.6, 0.85, 0.6) end
            local function line(k, v) if v and v ~= "" then GameTooltip:AddDoubleLine(k, v, 0.6, 0.6, 0.65, 1, 1, 1) end end
            line("Main spec", GW.Character and GW.Character:SpecText(i.key))
            line("Off spec", GW.Character and GW.Character:OffText(i.key))
            line("Professions", (profText(i.key)))
            local tMain, tOthers = GW.Alts:Group(i.key)
            if tMain ~= i.key then line("Alt of", tMain:match("^([^%-]+)") or tMain)
            elseif #tOthers > 0 then
                local names = {}
                for _, k in ipairs(tOthers) do names[#names + 1] = k:match("^([^%-]+)") or k end
                line("Alts", table.concat(names, ", "))
            end
            line("Note", m.note)
            if GW.CanViewOfficerNote() then line("Officer note", m.onote) end
            local bd = P():BirthdayOf(i.key)
            line("Birthday", bd and P().BirthdayText(bd))
            line("Discord", P():DiscordOf(i.key))
            local at, src = P():JoinOf(i.key)
            line("Joined", at and ((src == "seen" and "by " or "") .. shortDate(at)))
            local missing = GW.Gear:Missing(i.key)
            if missing then line("Enchants", #missing == 0 and "all done" or ("missing: " .. table.concat(missing, ", "))) end
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine("Click for details  ·  right-click for options", 0.5, 0.5, 0.55)
            GameTooltip:Show()
        end
    end, function(row, item)
        local m = item.m
        row.class:SetClass(m.class)
        row.class:SetDesaturated(not m.online)
        row.dot:SetOnline(m.online)
        local r, g, b = GW.ClassColor(m.class)
        if not m.online then r, g, b = r * 0.65 + 0.1, g * 0.65 + 0.1, b * 0.65 + 0.1 end
        row.name:SetTextColor(r, g, b)
        row.name:SetText(m.name .. (item.key == GW.Roster:OwnKey() and ("  |cff" .. Kit.Hex(C.accent) .. "you|r") or ""))
        row.name:SetWidth(layout.nameW - 46)
        if GW.Alts:MainOf(item.key) then
            if not row.alt then row.alt = altIcon(row, function(...) list.onClick(...) end) end
            row.alt:Place(row.name, layout.nameW - 46)
            row.alt.tex:SetDesaturated(not m.online)
            row.alt:SetAlpha(m.online and 1 or 0.6)
            row.alt:Show()
        elseif row.alt then row.alt:Hide() end
        local x = 16 + layout.nameW
        row.iconSets = row.iconSets or {}
        for i, c in ipairs(layout.cols) do
            local fs = row.cells[i]
            if not fs then
                fs = Kit.Text(row, 11, C.dim)
                row.cells[i] = fs
            end
            fs:ClearAllPoints()
            fs:SetPoint("LEFT", row, "LEFT", x, 0)
            fs:SetWidth(colW(c) - 8)
            fs:SetJustifyH(c.align or "LEFT")
            local set = row.iconSets[i] or {}
            row.iconSets[i] = set
            local icons = c.icons and c.icons(item)
            local roles = c.roles and c.roles(item)
            local shown = 0
            row.roleSets = row.roleSets or {}
            local rs = row.roleSets[i] or {}
            row.roleSets[i] = rs
            local nRoles = 0
            if roles then
                fs:SetText("")
                local total = 0
                for k, e in ipairs(roles) do total = total + (e.off and 14 or 18) + (k > 1 and (e.off and 5 or 2) or 0) end
                local px = x + math.floor((colW(c) - 8 - total) / 2)
                for k, e in ipairs(roles) do
                    local b = rs[k] or roleBadge(row, function(...) list.onClick(...) end)
                    rs[k] = b
                    if k > 1 then px = px + (e.off and 5 or 2) end
                    local size = e.off and 14 or 18
                    b:ClearAllPoints()
                    b:SetPoint("LEFT", row, "LEFT", px, 0)
                    b:SetRole(e.role, size, e.off or not m.online)
                    px = px + size
                    nRoles = k
                end
            elseif icons then
                fs:SetText("")
                local px, right = x, x + colW(c) - 8
                if c.centerIcons then px = x + math.max(0, math.floor((colW(c) - 8 - (#icons * 22 - 6)) / 2)) end
                for _, e in ipairs(icons) do
                    if e.slot then px = x + (e.slot - 1) * 22 end
                    local b = set[shown + 1] or rowIcon(row)
                    set[shown + 1] = b
                    b.rank:SetText("")
                    local w = 16
                    if px + 16 > right then break end
                    shown = shown + 1
                    b:ClearAllPoints()
                    b:SetPoint("LEFT", row, "LEFT", px, 0)
                    b.tex:SetTexture(e.icon or Data.ProfIcon(e.line))
                    b.tex:SetDesaturated(e.dim or not m.online)
                    b.tex:SetAlpha(e.dim and 0.35 or 1)
                    Kit.Color(b.rank, m.online and C.text or C.dim)
                    b.e, b.row = e, row
                    b:Show()
                    px = px + w + 6
                end
            else
                fs:SetText(tostring(c.text(item) or ""))
            end
            for j = shown + 1, #set do set[j]:Hide() end
            for j = nRoles + 1, #rs do rs[j]:Hide() end
            Kit.Color(fs, m.online and C.text or C.dim)
            fs:Show()
            x = x + colW(c)
        end
        for i = #layout.cols + 1, #row.cells do
            row.cells[i]:Hide()
            for _, b in ipairs(row.iconSets[i] or {}) do b:Hide() end
            for _, b in ipairs((row.roleSets or {})[i] or {}) do b:Hide() end
        end
    end)
    list:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -2)
    list:SetPoint("BOTTOMRIGHT", roster, "BOTTOMRIGHT", 0, 4)
    view.tour.rbar, view.tour.head, view.tour.cols, view.tour.online, view.tour.rosterList = rbar, head, colsBtn, online, list
    list.isSelected = function(item) return item.key == view.selected end
    list.onClick = function(item, button, row)
        if button == "RightButton" then
            GameTooltip:Hide()
            GW.GuildActions:Menu(row, item.key)
        else
            view.selected = view.selected ~= item.key and item.key or nil
            UI:Refresh()
        end
    end
    list:SetEmptyText("Nobody matches.", "Clear the search or turn off Online only.")
    GW.GuildActions.onDetails = function(key) view.selected = key; UI:Refresh() end

    local A = GW.GuildActions
    local det = Kit.Panel(roster, C.panel, C.border)
    det:SetPoint("TOPRIGHT", rbar, "BOTTOMRIGHT", -12, -2)
    det:SetPoint("BOTTOMRIGHT", roster, "BOTTOMRIGHT", -12, 8)
    det:SetWidth(258)
    det:Hide()
    view.tour.card = det
    view.tour.selectMe = function() view.selected = GW.Roster:OwnKey(); view.confirmRemove = nil; UI:Refresh() end
    view.tour.unselect = function() view.selected = nil; UI:Refresh() end
    local dClose = CreateFrame("Button", nil, det)
    dClose:SetSize(22, 22)
    dClose:SetPoint("TOPRIGHT", -4, -4)
    dClose.x = Kit.Text(dClose, 16, C.dim, { justify = "CENTER" })
    dClose.x:SetAllPoints()
    dClose.x:SetText("×")
    dClose:SetScript("OnClick", function() view.selected = nil; UI:Refresh() end)
    local dName = Kit.Text(det, 14, C.text)
    dName:SetPoint("TOPLEFT", 12, -12)
    dName:SetPoint("RIGHT", dClose, "LEFT", -4, 0)
    local dSub = Kit.Text(det, 11, C.dim)
    dSub:SetPoint("TOPLEFT", dName, "BOTTOMLEFT", 0, -3)
    local dScroll = CreateFrame("ScrollFrame", nil, det)
    dScroll:SetPoint("TOPLEFT", det, "TOPLEFT", 0, -48)
    dScroll:SetPoint("BOTTOMRIGHT", det, "BOTTOMRIGHT", -2, 136)
    dScroll:SetClipsChildren(true)
    local body = CreateFrame("Frame", nil, dScroll)
    body:SetSize(256, 10)
    dScroll:SetScrollChild(body)
    dScroll:EnableMouseWheel(true)
    dScroll:SetScript("OnMouseWheel", function(self, delta)
        local max = self:GetVerticalScrollRange() or 0
        self:SetVerticalScroll(math.max(0, math.min(max, self:GetVerticalScroll() - delta * 40)))
    end)
    local dMore = Kit.Text(det, 10, C.faint, { justify = "CENTER" })
    dMore:SetPoint("BOTTOM", dScroll, "BOTTOM", 0, 2)
    dMore:SetText("scroll for more")
    dMore:Hide()
    dScroll:SetScript("OnVerticalScroll", function(self, off)
        dMore:SetShown((self:GetVerticalScrollRange() or 0) - off > 4)
    end)
    local dInfo = Kit.Text(body, 11, C.text, { wrap = true })
    dInfo:SetPoint("TOPLEFT", body, "TOPLEFT", 12, -2)
    dInfo:SetPoint("RIGHT", -12, 0)
    dInfo:SetJustifyV("TOP")
    dInfo:SetSpacing(4)
    local dAtt = CreateFrame("Frame", nil, body)
    dAtt:SetHeight(20)
    dAtt:SetPoint("TOPLEFT", dInfo, "BOTTOMLEFT", 0, -4)
    dAtt:SetPoint("RIGHT", -12, 0)
    dAtt.label = Kit.Text(dAtt, 11, C.faint)
    dAtt.label:SetPoint("LEFT", 0, 0)
    dAtt.label:SetText("Attuned:")
    dAtt.none = Kit.Text(dAtt, 11, C.faint)
    dAtt.none:SetPoint("LEFT", dAtt.label, "RIGHT", 8, 0)
    dAtt.none:SetText("not yet")
    dAtt.icons = {}
    local function attIcon(i)
        local b = dAtt.icons[i]
        if b then return b end
        b = CreateFrame("Frame", nil, dAtt)
        b:SetSize(20, 20)
        b.tex = b:CreateTexture(nil, "ARTWORK")
        b.tex:SetAllPoints()
        b.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        Kit.Border(b, C.border)
        b:SetPoint("LEFT", i == 1 and dAtt.label or dAtt.icons[i - 1], "RIGHT", i == 1 and 8 or 6, 0)
        b:EnableMouse(true)
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(self.name or "", 1, 1, 1)
            if self.missing then GameTooltip:AddLine(self.have or "Not attuned", 0.6, 0.6, 0.6)
            else GameTooltip:AddLine(self.have or "Attuned", 0.4, 0.85, 0.4) end
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        dAtt.icons[i] = b
        return b
    end
    local dProf = CreateFrame("Frame", nil, body)
    dProf:SetHeight(20)
    dProf:SetPoint("TOPLEFT", dAtt, "BOTTOMLEFT", 0, -4)
    dProf:SetPoint("RIGHT", -12, 0)
    dProf.label = Kit.Text(dProf, 11, C.faint)
    dProf.label:SetPoint("LEFT", 0, 0)
    dProf.label:SetText("Professions:")
    dProf.icons = {}
    local function profIcon(i)
        local b = dProf.icons[i]
        if b then return b end
        b = CreateFrame("Button", nil, dProf)
        b:SetSize(20, 20)
        b.tex = b:CreateTexture(nil, "ARTWORK")
        b.tex:SetAllPoints()
        b.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        Kit.Border(b, C.border)
        b:SetPoint("LEFT", i == 1 and dProf.label or dProf.icons[i - 1], "RIGHT", i == 1 and 8 or 6, 0)
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(self.name, 1, 1, 1)
            if self.rank and self.rank > 0 then GameTooltip:AddLine("Skill " .. self.rank, 0.8, 0.8, 0.8) end
            GameTooltip:AddLine("Click to see their recipes.", 0.6, 0.6, 0.6)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        b:SetScript("OnClick", function(self) if self.key then UI:Open("members", self.key) end end)
        dProf.icons[i] = b
        return b
    end
    local dInfo2 = Kit.Text(body, 11, C.text, { wrap = true })
    dInfo2:SetPoint("TOPLEFT", dProf, "BOTTOMLEFT", 0, -4)
    dInfo2:SetPoint("RIGHT", -12, 0)
    dInfo2:SetJustifyV("TOP")
    dInfo2:SetSpacing(4)

    local dAlts = CreateFrame("Frame", nil, body)
    dAlts:SetPoint("TOPLEFT", dInfo2, "BOTTOMLEFT", 0, -10)
    dAlts:SetPoint("RIGHT", -12, 0)
    dAlts:SetHeight(0.1)
    dAlts.label = Kit.Text(dAlts, 10, C.faint)
    dAlts.label:SetPoint("TOPLEFT", 0, 0)
    dAlts.rows = {}
    local function altRow(i)
        local r = dAlts.rows[i]
        if r then return r end
        r = CreateFrame("Button", nil, dAlts)
        r:SetHeight(22)
        r:SetPoint("LEFT", 0, 0)
        r:SetPoint("RIGHT", 0, 0)
        r.bg = Kit.Tex(r, "BACKGROUND", C.bg, 0.7)
        r.bg:SetAllPoints()
        r.hl = Kit.Tex(r, "BORDER", C.accent, 0)
        r.hl:SetAllPoints()
        r.class = Kit.ClassIcon(r, 16)
        r.class:SetPoint("LEFT", 5, 0)
        r.dot = Kit.Dot(r, 6)
        r.dot:SetPoint("LEFT", r.class, "RIGHT", 4, 0)
        r.name = Kit.Text(r, 11, C.text)
        r.name:SetPoint("LEFT", r.dot, "RIGHT", 5, 0)
        r.tag = Kit.Text(r, 9, C.accent)
        r.tag:SetPoint("LEFT", r.name, "RIGHT", 5, 0)
        r.info = Kit.Text(r, 10, C.dim, { justify = "RIGHT" })
        r.info:SetPoint("RIGHT", -6, 0)
        r.name:SetPoint("RIGHT", r.info, "LEFT", -40, 0)
        r.name:SetWordWrap(false)
        r:SetScript("OnEnter", function(self) Kit.Color(self.hl, C.accent, 0.10) end)
        r:SetScript("OnLeave", function(self) Kit.Color(self.hl, C.accent, 0) end)
        r:SetScript("OnClick", function(self) if self.key then view.selected = self.key; view.confirmRemove = nil; UI:Refresh() end end)
        dAlts.rows[i] = r
        return r
    end

    local function noteBox(title)
        local l = Kit.Text(body, 10, C.faint)
        l:SetText(title)
        local f = CreateFrame("Frame", nil, body)
        f:SetHeight(40)
        f.bg = Kit.Tex(f, "BACKGROUND", C.bg)
        f.bg:SetAllPoints()
        Kit.Border(f, C.border)
        f.t = Kit.Text(f, 11, C.text, { wrap = true })
        f.t:SetPoint("TOPLEFT", 6, -5)
        f.t:SetPoint("BOTTOMRIGHT", -6, 4)
        f.t:SetJustifyV("TOP")
        f.label = l
        return f
    end
    local dNote = noteBox("NOTE")
    dNote.label:SetPoint("TOPLEFT", dAlts, "BOTTOMLEFT", 0, -10)
    dNote:SetPoint("TOPLEFT", dNote.label, "BOTTOMLEFT", 0, -3)
    dNote:SetPoint("RIGHT", -12, 0)
    local dONote = noteBox("OFFICER NOTE")
    dONote.label:SetPoint("TOPLEFT", dNote, "BOTTOMLEFT", 0, -8)
    dONote:SetPoint("TOPLEFT", dONote.label, "BOTTOMLEFT", 0, -3)
    dONote:SetPoint("RIGHT", -12, 0)
    local editNotes = Kit.Button(det, "Edit notes", 113, 20, "ghost")
    editNotes.tip = "Opens the game's guild window: the game lets no addon write guild notes itself."
    editNotes:SetScript("OnClick", function() GW.GuildMenu:OpenGame() end)
    local setJoin = Kit.Button(det, "Set join date", 113, 20, "ghost")
    setJoin.tip = "Set when they joined, for everyone running Guild Workshop. Leave the box empty to take a set date away."
    setJoin:SetScript("OnClick", function() if view.selected then view.askJoin(view.selected) end end)
    local askAddon = Kit.Button(det, "Ask to get addon", 113, 20, "ghost")
    askAddon:SetScript("OnClick", function() if view.selected then GW.Nudge:Open(view.selected); UI:RefreshSoon() end end)
    local altLink = Kit.Button(det, "Set their main", 113, 20, "ghost")
    altLink.tip = "Mark this character as an alt of another one. Shared with everyone running Guild Workshop."
    altLink:SetScript("OnClick", function() if view.selected then view.askMain(view.selected) end end)
    local altUnlink = Kit.Button(det, "Not an alt", 113, 20, "ghost")
    altUnlink.tip = "Take this character off its main's alts."
    altUnlink:SetScript("OnClick", function()
        local ok, why = GW.Alts:Unlink(view.selected)
        if not ok and why then GW.Print(why) end
    end)
    local altMakeMain = Kit.Button(det, "Make main", 113, 20, "ghost")
    altMakeMain.tip = "This character becomes the main; the old main and the other alts become its alts."
    altMakeMain:SetScript("OnClick", function()
        local key = view.selected
        local ok, why
        if GW.Alts:IsMine(key) and not GW.Alts:MainOf(key) and #GW.Alts:MyChars() > 1 then ok, why = GW.Alts:SetMyMain(key)
        else ok, why = GW.Alts:MakeMain(key) end
        if not ok and why then GW.Print(why) end
    end)

    local function selKey() return view.selected end
    local bW = 113
    local dWhisper = Kit.Button(det, "Whisper", bW, 24, "ghost")
    local dGroup = Kit.Button(det, "Group Invite", bW, 24, "ghost")
    local dCopy = Kit.Button(det, "Copy name", bW, 24, "ghost")
    local dPromote = Kit.Button(det, "Promote", bW, 24, "ghost")
    local dDemote = Kit.Button(det, "Demote", bW, 24, "ghost")
    local dRemove = Kit.Button(det, "Remove", bW, 24, "ghost")
    dWhisper:SetScript("OnClick", function() Kit.Whisper(selKey()) end)
    dGroup:SetScript("OnClick", function() A:GroupInvite(selKey()) end)
    dCopy:SetScript("OnClick", function() A:CopyName(selKey()) end)
    local function afterRank() C_Timer.After(1, function() GW.Roster:Request() end) end
    A:AttachSecure(dPromote, "promote", selKey, afterRank)
    A:AttachSecure(dDemote, "demote", selKey, afterRank)
    dPromote.tip, dDemote.tip = "Up one rank.", "Down one rank."
    local dConfirm = Kit.Button(det, "Yes, remove", bW, 24, "primary")
    local dCancel = Kit.Button(det, "Keep", bW, 24, "ghost")
    dConfirm.tip = "Remove them from the guild. This cannot be undone from here."
    A:AttachSecure(dConfirm, "remove", selKey, function() view.confirmRemove = nil; afterRank(); UI:RefreshSoon() end)
    dRemove:SetScript("OnClick", function() view.confirmRemove = selKey(); UI:Refresh() end)
    dCancel:SetScript("OnClick", function() view.confirmRemove = nil; UI:Refresh() end)
    dWhisper:SetPoint("BOTTOMLEFT", det, "BOTTOMLEFT", 12, 72)
    dGroup:SetPoint("LEFT", dWhisper, "RIGHT", 8, 0)
    dCopy:SetPoint("TOPLEFT", dWhisper, "BOTTOMLEFT", 0, -6)
    dPromote:SetPoint("LEFT", dCopy, "RIGHT", 8, 0)
    dDemote:SetPoint("TOPLEFT", dCopy, "BOTTOMLEFT", 0, -6)
    dRemove:SetPoint("LEFT", dDemote, "RIGHT", 8, 0)
    dConfirm:SetPoint("TOPLEFT", dCopy, "BOTTOMLEFT", 0, -6)
    dCancel:SetPoint("LEFT", dConfirm, "RIGHT", 8, 0)
    local dWhy = Kit.Text(det, 10, C.warn, { wrap = true })
    dWhy:SetPoint("BOTTOMLEFT", dWhisper, "TOPLEFT", 0, 8)
    dWhy:SetPoint("RIGHT", -12, 0)

    local function refreshDetail()
        local key = view.selected
        local m = key and GW.Roster:Get(key)
        if not m then view.selected = nil end
        det:SetShown(m ~= nil)
        list:ClearAllPoints()
        list:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -2)
        head:ClearAllPoints()
        head:SetPoint("TOPLEFT", rbar, "BOTTOMLEFT", 0, -2)
        if m then
            list:SetPoint("BOTTOMRIGHT", det, "BOTTOMLEFT", -6, -4)
            head:SetPoint("RIGHT", det, "LEFT", -6, 0)
        else
            list:SetPoint("BOTTOMRIGHT", roster, "BOTTOMRIGHT", 0, 4)
            head:SetPoint("TOPRIGHT", rbar, "BOTTOMRIGHT", 0, -2)
        end
        head:SetHeight(20)
        if not m then return end
        if view.detShown ~= key then view.detShown = key; dScroll:SetVerticalScroll(0) end
        body:SetWidth(det:GetWidth() - 2)
        local r, g, b = GW.ClassColor(m.class)
        dName:SetTextColor(r, g, b)
        dName:SetText(key)
        local cls = (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[m.class]) or m.class or ""
        dSub:SetText("Level " .. (m.level or "?") .. " " .. cls)
        local lines = {}
        local hide = cardHidden()
        local function add(k, v) if v and v ~= "" and not hide[k] then lines[#lines + 1] = "|cff" .. Kit.Hex(C.faint) .. k .. ":|r  " .. v end end
        add("Zone", m.online and m.zone or nil)
        add("Rank", m.rank)
        local specT = GW.Character and GW.Character:SpecText(key)
        add("Spec", specT)
        add("Off spec", GW.Character and GW.Character:OffText(key))
        add("Last online", m.online and ("|cff" .. Kit.Hex(C.good) .. "Online|r") or offText(m))
        do
            local _, others = GW.Alts:Group(key)
            local any = false
            for _, k in ipairs(others) do if GW.Roster:Get(k) then any = true; break end end
            if not any then
                local e = GW.Alts:EntryOf(key)
                local faint = "|cff" .. Kit.Hex(C.faint)
                if e and (e.m or "") == "" and e.by then
                    local by = e.by:match("^([^%-]+)") or e.by
                    add("Alts", "marked not an alt " .. faint .. "(by " .. by .. ((e.at or 0) > 1 and (", " .. shortDate(e.at)) or "") .. ")|r")
                else
                    add("Alts", faint .. "none linked|r")
                end
            end
        end
        dInfo:SetText(table.concat(lines, "\n"))
        do
            local Ch = GW.Character
            local atts = Ch and Ch:AttuneAll(key) or {}
            for _, b in ipairs(dAtt.icons) do b:Hide() end
            for i, x in ipairs(atts) do
                local b = attIcon(i)
                b.tex:SetTexture(x.a.icon)
                b.tex:SetDesaturated(not x.has)
                b.tex:SetAlpha(x.has and 1 or 0.35)
                b.name = x.a.long
                b.have = x.has and (x.a.have or "Attuned") or Ch.MissingText(x.a)
                b.missing = not x.has
                b:Show()
            end
            dAtt.none:SetShown(false)
            local show = #atts > 0 and not hide["Attuned"]
            dAtt:SetShown(show and true or false)
            dAtt:SetHeight(show and 20 or 0.1)
        end
        local altMain, altOthers = GW.Alts:Group(key)
        local group = {}
        for _, k in ipairs(altOthers) do if GW.Roster:Get(k) then group[#group + 1] = k end end
        table.sort(group, function(a, b)
            if a == altMain then return true elseif b == altMain then return false end
            local ma, mb = GW.Roster:Get(a), GW.Roster:Get(b)
            if (ma.level or 0) ~= (mb.level or 0) then return (ma.level or 0) > (mb.level or 0) end
            return a < b
        end)
        for _, r in ipairs(dAlts.rows) do r:Hide() end
        dAlts:ClearAllPoints()
        dAlts:SetPoint("RIGHT", -12, 0)
        if #group > 0 and not hide["Alts"] then
            dAlts.label:SetText(altMain ~= key and "MAIN AND OTHER ALTS" or "ALTS")
            for i, k in ipairs(group) do
                local am = GW.Roster:Get(k)
                local r = altRow(i)
                r.key = k
                r:ClearAllPoints()
                r:SetPoint("TOPLEFT", dAlts, "TOPLEFT", 0, -14 - (i - 1) * 24)
                r:SetPoint("RIGHT", 0, 0)
                r.class:SetClass(am.class)
                r.class:SetDesaturated(not am.online)
                r.dot:SetOnline(am.online)
                local cr, cg, cb = GW.ClassColor(am.class)
                r.name:SetTextColor(cr, cg, cb, am.online and 1 or 0.75)
                r.name:SetText(am.name or (k:match("^([^%-]+)") or k))
                r.tag:SetText(k == altMain and "MAIN" or "")
                local cls = (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[am.class]) or am.class or ""
                r.info:SetText((am.level or "?") .. " " .. cls)
                r:Show()
            end
            dAlts:SetPoint("TOPLEFT", dInfo2, "BOTTOMLEFT", 0, -10)
            dAlts:SetHeight(14 + #group * 24)
            dAlts:Show()
        else
            dAlts:SetPoint("TOPLEFT", dInfo2, "BOTTOMLEFT", 0, 0)
            dAlts:SetHeight(0.1)
            dAlts:Hide()
        end
        local profs = profList(key, true)
        for i, b in ipairs(dProf.icons) do b:Hide() end
        for i, e in ipairs(profs) do
            local b = profIcon(i)
            if i > 1 then
                b:ClearAllPoints()
                b:SetPoint("LEFT", dProf.icons[i - 1], "RIGHT", (e.secondary and not profs[i - 1].secondary) and 14 or 6, 0)
            end
            b.tex:SetTexture(Data.ProfIcon(e.line))
            b.name, b.rank, b.key = e.name, e.rank, key
            b:Show()
        end
        local showProfs = #profs > 0 and not hide["Professions"]
        dProf:SetHeight(showProfs and 20 or 0.1)
        dProf:SetShown(showProfs)
        lines = {}
        local bd = P():BirthdayOf(key)
        add("Birthday", bd and P().BirthdayText(bd))
        add("Discord", P():DiscordOf(key))
        local tzq = GW.Character and GW.Character:TzOf(key)
        if tzq then
            add("Timezone", GW.Character.TzName(tzq) or GW.Character.UtcText(tzq))
        end
        local at, src, setBy = P():JoinOf(key)
        add("Joined", at and ((src == "seen" and "by " or "") .. shortDate(at)))
        add("Workshop", (P():VersionOf(key)))
        local missing = GW.Gear:Missing(key)
        if missing then
            add("Enchants", #missing == 0 and ("|cff" .. Kit.Hex(C.good) .. "all done|r")
                or ("|cff" .. Kit.Hex(C.bad) .. "missing " .. table.concat(missing, ", ") .. "|r"))
        end
        dInfo2:SetText(table.concat(lines, "\n"))
        dNote.t:SetText((m.note or "") ~= "" and m.note or "|cff" .. Kit.Hex(C.faint) .. "none|r")
        local canO = GW.CanViewOfficerNote() and not hide["Officer note"]
        local showNote = not hide["Note"]
        dNote:SetShown(showNote); dNote.label:SetShown(showNote)
        dNote:SetHeight(showNote and 40 or 0.1)
        dONote:SetShown(canO); dONote.label:SetShown(canO)
        dONote.label:ClearAllPoints()
        if showNote then dONote.label:SetPoint("TOPLEFT", dNote, "BOTTOMLEFT", 0, -8)
        else dONote.label:SetPoint("TOPLEFT", dAlts, "BOTTOMLEFT", 0, -10) end
        dONote.t:SetText((m.onote or "") ~= "" and m.onote or "|cff" .. Kit.Hex(C.faint) .. "none|r")

        local editable = GW.CanEditPublicNote() or GW.CanEditOfficerNote()
        editNotes:SetShown(editable and true or false)
        setJoin:SetShown(GW.Notices:AmOfficer() and true or false)
        local isOff = GW.Notices:AmOfficer() and true or false
        local mine = GW.Alts:IsMine(key)
        local aMain, aOthers = GW.Alts:Group(key)
        local isAlt = aMain ~= key
        altLink:SetShown(isOff and not isAlt)
        altUnlink:SetShown(isAlt and GW.Alts:CanEdit(key))
        altMakeMain:SetShown((isAlt and GW.Alts:CanEdit(key, aMain))
            or (mine and not isAlt and #aOthers == 0 and #GW.Alts:MyChars() > 1))
        local canAsk = GW.Nudge:Can(key)
        askAddon:SetShown(canAsk)
        if canAsk then
            local said = GW.Nudge:Label(key):match("%((asked [^)]+)%)")
            askAddon.tip = "Opens chat with a friendly whisper asking them to get Forever Guild Workshop. Press Enter to send it."
                .. (said and ("\n\nYou " .. said .. ".") or "")
        end
        local tools = {}
        for _, b in ipairs({ askAddon, editNotes, setJoin, altLink, altUnlink, altMakeMain }) do
            b:ClearAllPoints()
            if b:IsShown() then tools[#tools + 1] = b end
        end
        local rowsT = math.ceil(#tools / 2)
        for i, b in ipairs(tools) do
            local row = math.floor((i - 1) / 2)
            local col = (i - 1) % 2
            local fromBottom = (rowsT - 1 - row) * 24
            b:SetPoint("BOTTOMLEFT", dWhisper, "TOPLEFT", col * (113 + 8), 10 + fromBottom)
        end
        local toolsTop = 96 + (rowsT > 0 and (10 + rowsT * 24) or 0)
        dWhy:ClearAllPoints()
        dWhy:SetPoint("BOTTOMLEFT", det, "BOTTOMLEFT", 12, toolsTop + 4)
        dWhy:SetPoint("RIGHT", -12, 0)
        view.toolsTop = toolsTop

        local above = canO and dONote or (showNote and dNote) or dAlts

        local me = key == GW.Roster:OwnKey()
        dWhisper:SetEnabled(not me and m.online)
        dGroup:SetEnabled(not me and m.online)
        local over = A.Outranks(m) and not me
        local confirming = view.confirmRemove == key
        dPromote:SetShown(A.CanPromote())
        dPromote:SetEnabled(over and m.rankIndex > (A.MyRankIndex() or 0) + 1)
        dDemote:SetShown(A.CanDemote() and not confirming)
        dDemote:SetEnabled(over and m.rankIndex < (GuildControlGetNumRanks and GuildControlGetNumRanks() - 1 or 99))
        dRemove:SetShown(A.CanRemove() and not confirming)
        dRemove:SetEnabled(over)
        dConfirm:SetShown(confirming); dCancel:SetShown(confirming)
        local why = ""
        if confirming then why = "Remove " .. m.name .. " from the guild?"
        elseif InCombatLockdown() and (A.CanPromote() or A.CanRemove()) then why = "Rank changes wait until combat ends."
        elseif (A.CanPromote() or A.CanDemote() or A.CanRemove()) and not over and not me then why = "Their rank is not below yours." end
        dWhy:SetText(why)
        dScroll:SetPoint("BOTTOMRIGHT", det, "BOTTOMRIGHT", -2, (view.toolsTop or 96) + (why ~= "" and 30 or 0) + 8)
        local last = above
        C_Timer.After(0, function()
            local top, bottom = body:GetTop(), last and last:GetBottom()
            if top and bottom then body:SetHeight(math.max(10, top - bottom + 10)) end
            local range = dScroll:GetVerticalScrollRange() or 0
            if dScroll:GetVerticalScroll() > range then dScroll:SetVerticalScroll(range) end
            dMore:SetShown(range - dScroll:GetVerticalScroll() > 4)
        end)
    end

    local function layoutColumns()
        local w = (list:GetWidth() or 800) - 16 - 14
        local cols, used = {}, 0
        local shown = shownCols()
        local fixedName = savedNameW()
        local nameNeed = fixedName or 160
        for _, c in ipairs(shown) do
            local cw = colW(c)
            if used + cw + nameNeed <= w then cols[#cols + 1] = c; used = used + cw end
        end
        layout.cols = cols
        layout.nameW = fixedName or math.max(160, w - used)
        hidden:SetText(#cols < #shown and string.format("%d column%s hidden for room: widen the window or narrow a column", #shown - #cols,
            #shown - #cols == 1 and "" or "s") or "")
        local b = headButton(1)
        b.key = "name"
        b:ClearAllPoints()
        b:SetPoint("LEFT", head, "LEFT", 16, 0)
        b:SetWidth(layout.nameW - 8)
        b.colWidth = layout.nameW
        b.t:SetJustifyH("LEFT")
        local x = 16 + layout.nameW
        for i, c in ipairs(cols) do
            local hb = headButton(i + 1)
            hb.key = c.key
            hb:ClearAllPoints()
            hb:SetPoint("LEFT", head, "LEFT", x, 0)
            local cw = colW(c)
            hb:SetWidth(cw - 8)
            hb.colWidth = cw
            hb.t:SetJustifyH(c.align or "LEFT")
            hb.t:SetText(c.head:upper() .. (view.sort == c.key and (view.asc and " ^" or " v") or ""))
            hb:Show()
            hb.grip:Show()
            x = x + cw
        end
        b.t:SetText("MEMBER" .. (view.sort == "name" and (view.asc and " ^" or " v") or ""))
        for i, hb in ipairs(head.buttons) do
            if i > #cols + 1 then hb:Hide(); hb.grip:Hide() end
            Kit.Color(hb.t, view.sort == hb.key and C.accent or C.faint)
        end
    end
    list:HookScript("OnSizeChanged", function() UI:RefreshSoon() end)
    view.relayout = function() layoutColumns(); list:Refresh() end
    view.layoutHeads = layoutColumns
    view.refreshRows = function() list:Refresh() end
    view.roomFor = function(key, current)
        local w = (list:GetWidth() or 800) - 16 - 14
        local used = savedNameW() or 160
        if key == "name" then used = 0 end
        for _, c in ipairs(layout.cols) do used = used + colW(c) end
        if key == "name" then return math.max(current, w - used) end
        return math.max(current, w - used + current)
    end

    StaticPopupDialogs["FOREVERGUILDWORKSHOP_SETJOIN"] = {
        text = "When did %s join the guild?\n(2026-03-15 or 3/15/2026; empty takes a set date away)",
        button1 = ACCEPT or "Accept", button2 = CANCEL or "Cancel",
        hasEditBox = true, maxLetters = 12, timeout = 0, whileDead = true, hideOnEscape = true,
        OnShow = function(self, data)
            local eb = self.editBox or self.EditBox or (self.GetEditBox and self:GetEditBox())
            local at, src = P():JoinOf(data)
            if eb then eb:SetText(at and date("%Y-%m-%d", at) or ""); eb:HighlightText(); eb:SetFocus() end
        end,
        OnAccept = function(self, data)
            local eb = self.editBox or self.EditBox or (self.GetEditBox and self:GetEditBox())
            local text = eb and strtrim(eb:GetText() or "") or ""
            local at, why = 0, nil
            if text ~= "" then at, why = P().ParseDate(text) end
            if not at then GW.Print(why); return end
            local ok, err = P():SetJoin(data, at)
            if not ok then GW.Print(err) end
        end,
        EditBoxOnEnterPressed = function(self)
            local p = self:GetParent()
            local d = p.data
            StaticPopupDialogs["FOREVERGUILDWORKSHOP_SETJOIN"].OnAccept(p, d)
            p:Hide()
        end,
        EditBoxOnEscapePressed = function(self) self:GetParent():Hide() end,
    }
    view.askJoin = function(key)
        StaticPopup_Show("FOREVERGUILDWORKSHOP_SETJOIN", key, nil, key)
    end

    StaticPopupDialogs["FOREVERGUILDWORKSHOP_SETMAIN"] = {
        text = "Whose alt is %s? Type the main's name.",
        button1 = ACCEPT or "Accept", button2 = CANCEL or "Cancel",
        hasEditBox = true, maxLetters = 48, timeout = 0, whileDead = true, hideOnEscape = true,
        OnShow = function(self)
            local eb = self.editBox or self.EditBox or (self.GetEditBox and self:GetEditBox())
            if eb then eb:SetText(""); eb:SetFocus() end
        end,
        OnAccept = function(self, data)
            local eb = self.editBox or self.EditBox or (self.GetEditBox and self:GetEditBox())
            local text = eb and strtrim(eb:GetText() or "") or ""
            local main = text ~= "" and GW.Roster:Resolve(text)
            if not main then
                local found
                for _, k in ipairs(GW.Roster.keys) do
                    if k:lower():find("^" .. text:lower():gsub("%p", "%%%0")) then
                        if found then found = false; break end
                        found = k
                    end
                end
                main = found or nil
            end
            if not main then GW.Print("no one (or more than one) on the roster is called " .. text .. "."); return end
            local ok, why = GW.Alts:Link(data, main)
            if not ok and why then GW.Print(why) end
        end,
        EditBoxOnEnterPressed = function(self)
            local p = self:GetParent()
            StaticPopupDialogs["FOREVERGUILDWORKSHOP_SETMAIN"].OnAccept(p, p.data)
            p:Hide()
        end,
        EditBoxOnEscapePressed = function(self) self:GetParent():Hide() end,
    }
    view.askMain = function(key)
        StaticPopup_Show("FOREVERGUILDWORKSHOP_SETMAIN", key, nil, key)
    end
    GW.GuildActions.askJoin = view.askJoin
    GW.GuildActions.askMain = view.askMain

    view.marker = Kit.Tex(head, "OVERLAY", C.accent)
    view.marker:SetSize(2, 20)
    view.marker:Hide()
    view.dropAt = function(cursorX)
        local x = cursorX - (head:GetLeft() or 0) * (head:GetEffectiveScale() / head:GetEffectiveScale())
        local left = 16 + layout.nameW
        local at, gapX = 1, left
        for i, c in ipairs(layout.cols) do
            local w = colW(c)
            if x > left + w / 2 then at, gapX = i + 1, left + w end
            left = left + w
        end
        return at, gapX
    end
    view.moveTo = function(key, at)
        if not at then return end
        local shown = {}
        for _, c in ipairs(layout.cols) do shown[#shown + 1] = c.key end
        local from
        for i, k in ipairs(shown) do if k == key then from = i end end
        if not from then return end
        table.remove(shown, from)
        if at > from then at = at - 1 end
        table.insert(shown, math.max(1, math.min(at, #shown + 1)), key)
        local seen, out = {}, {}
        for _, k in ipairs(shown) do out[#out + 1] = k; seen[k] = true end
        for _, k in ipairs(colList()) do if not seen[k] then out[#out + 1] = k end end
        GW.settings.rosterCols = out
        UI:Refresh()
    end

    local function refreshRoster(state)
        refreshDetail()
        inviteBtn:SetShown(GW.GuildActions.addonMayInvite and GW.GuildActions.CanInvite())
        layoutColumns()
        local q = state.query ~= "" and state.query:lower() or nil
        local words = {}
        for w in (q or ""):gmatch("%S+") do words[#words + 1] = w end
        local CAP = (GetMaxPlayerLevel and GetMaxPlayerLevel()) or 60
        local function wordMatches(w, m, hay)
            local lo, hi = w:match("^(%d+)%-(%d+)$")
            if lo then return (m.level or 0) >= tonumber(lo) and (m.level or 0) <= tonumber(hi) end
            local n = tonumber(w)
            if n and w:match("^%d+$") and n <= CAP then return m.level == n end
            return hay:find(w, 1, true) ~= nil
        end
        local items = {}
        for _, key in ipairs(GW.Roster.keys) do
            local m = GW.Roster:Get(key)
            local take = m and (not GW.settings.rosterOnline or m.online) and (not view.only or view.only.set[key])
            if take and q then
                local cls = (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[m.class]) or ""
                local Ch = GW.Character
                local extra = {}
                local sp = Ch and Ch:SpecOf(key)
                if sp then
                    extra[#extra + 1] = sp.name
                    for _, r in ipairs(sp.role and { sp.role } or sp.roles or {}) do extra[#extra + 1] = Ch.ROLE_WORDS[r] end
                end
                local off = Ch and Ch:OffOf(key)
                if off then
                    extra[#extra + 1] = "off " .. off.name
                    for w in (Ch.ROLE_WORDS[off.role] or ""):gmatch("%S+") do extra[#extra + 1] = "off" .. w end
                end
                if Ch and Ch:IsAttuned(key, "o") then extra[#extra + 1] = "ony onyxia attuned" end
                if Ch and Ch:IsAttuned(key, "u") then extra[#extra + 1] = "ubrs key seal ascension" end
                local tzq = Ch and Ch:TzOf(key)
                if tzq then extra[#extra + 1] = Ch.TzName(tzq) or Ch.UtcText(tzq) end
                local hay = table.concat({ key, m.note or "", m.zone or "", m.rank or "", cls, m.class or "",
                    P():DiscordOf(key) or "", (profText(key)), table.concat(extra, " ") }, " "):lower()
                for _, w in ipairs(words) do
                    if not wordMatches(w, m, hay) then take = false; break end
                end
            end
            if take then items[#items + 1] = { key = key, m = m } end
        end
        local c = COL[view.sort]
        local function sv(i)
            if not c then return (i.m.name or ""):lower() end
            local v = c.sort(i)
            return v
        end
        for _, i in ipairs(items) do i.sv = sv(i) end
        table.sort(items, function(a, b)
            local x, y = a.sv, b.sv
            if type(x) ~= type(y) then x, y = tostring(x), tostring(y) end
            if x ~= y then
                if view.asc then return x < y end
                return x > y
            end
            if a.m.online ~= b.m.online then return a.m.online end
            return (a.m.name or "") < (b.m.name or "")
        end)
        list:SetData(items, true)
        heading:SetText("Roster")
        if view.only then
            onlyChip:SetLabel(view.only.label .. "   ×")
            onlyChip:SetWidth(math.ceil(onlyChip.label:GetStringWidth()) + 20)
            onlyChip.style = "primary"
            onlyChip:Paint()
            onlyChip:Show()
        else
            onlyChip:Hide()
        end
        count:SetText(string.format("%d of %d  ·  %d online", #items, GW.Roster.total, GW.Roster.online))
    end

    local picker
    local function openPicker()
        if not picker then
            picker = Kit.Panel(UIParent, C.panel, C.border)
            picker:SetFrameStrata("DIALOG")
            picker:SetWidth(290)
            picker:EnableMouse(true)
            Kit.Shadow(picker)
            local t = Kit.Text(picker, 14, C.accent)
            t:SetPoint("TOPLEFT", 14, -12)
            t:SetText("Columns")
            local s = Kit.Text(picker, 10, C.dim)
            s:SetPoint("TOPLEFT", t, "BOTTOMLEFT", 0, -4)
            s:SetText("Saved for every character on this account.")
            local x = Kit.Button(picker, "Done", 60, 22, "primary")
            x:SetPoint("BOTTOMRIGHT", -12, 12)
            x:SetScript("OnClick", function() picker:Hide() end)
            local reset = Kit.Button(picker, "Reset", 60, 22, "ghost")
            reset:SetPoint("RIGHT", x, "LEFT", -8, 0)
            reset:SetScript("OnClick", function() GW.settings.rosterCols = nil; GW.settings.rosterColW = nil; picker:Paint(); UI:Refresh() end)
            local always = Kit.Text(picker, 11, C.faint)
            always:SetPoint("TOPLEFT", 16, -52)
            always:SetText("Member  (always first)")
            picker.rows = {}
            for i = 1, #COLS do
                local r = CreateFrame("Frame", nil, picker)
                r:SetSize(262, 24)
                r:SetPoint("TOPLEFT", 14, -52 - i * 26)
                r.check = Kit.Check(r, "", function(on) setShown(r.key, on); picker:Paint(); UI:Refresh() end)
                r.check:SetPoint("LEFT")
                r.check:SetWidth(200)
                local function arrow(tex, dx, delta)
                    local a = CreateFrame("Button", nil, r)
                    a:SetSize(20, 20)
                    a:SetPoint("RIGHT", dx, 0)
                    a:SetNormalTexture(tex .. "-Up")
                    a:SetPushedTexture(tex .. "-Down")
                    a:SetDisabledTexture(tex .. "-Disabled")
                    a:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
                    a:SetScript("OnClick", function() move(r.key, delta); picker:Paint(); UI:Refresh() end)
                    return a
                end
                r.up = arrow("Interface\\ChatFrame\\UI-ChatIcon-ScrollUp", -24, -1)
                r.down = arrow("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown", 0, 1)
                picker.rows[i] = r
            end
            function picker:Paint()
                local order, on = {}, {}
                for _, k in ipairs(colList()) do if COL[k] and offered(COL[k]) then order[#order + 1] = k; on[k] = true end end
                local nShown = #order
                for _, c in ipairs(COLS) do if not on[c.key] and offered(c) then order[#order + 1] = c.key end end
                self:SetHeight(52 + #order * 26 + 24 + 16 + 22 + 12)
                for i, r in ipairs(self.rows) do
                    local k = order[i]
                    if k then
                        r.key = k
                        r.check.label:SetText(COL[k].name)
                        r.check:SetChecked(on[k])
                        r.up:SetShown(on[k]); r.down:SetShown(on[k])
                        r.up:SetEnabled(i > 1)
                        r.down:SetEnabled(i < nShown)
                        r:Show()
                    else
                        r:Hide()
                    end
                end
            end
        end
        picker:ClearAllPoints()
        picker:SetPoint("TOPRIGHT", colsBtn, "BOTTOMRIGHT", 0, -4)
        picker:Paint()
        picker:Show()
    end
    colsBtn:SetScript("OnClick", function()
        if view.cardPicker then view.cardPicker:Hide() end
        if picker and picker:IsShown() then picker:Hide() else openPicker() end
    end)

    do
        local cardBtn = Kit.Button(rbar, "Card", 60, 22, "ghost")
        cardBtn:SetPoint("RIGHT", colsBtn, "LEFT", -6, 0)
        cardBtn.tip = "Choose what member cards show. Saved for every character on this account."
        gameBtn:ClearAllPoints()
        gameBtn:SetPoint("RIGHT", cardBtn, "LEFT", -8, 0)
        view.tour.cardBtn = cardBtn
        local cp
        local function build()
            cp = Kit.Panel(UIParent, C.panel, C.border)
            cp:SetFrameStrata("DIALOG")
            cp:SetWidth(250)
            cp:EnableMouse(true)
            Kit.Shadow(cp)
            local t = Kit.Text(cp, 14, C.accent)
            t:SetPoint("TOPLEFT", 14, -12)
            t:SetText("Member card")
            local s = Kit.Text(cp, 10, C.dim)
            s:SetPoint("TOPLEFT", t, "BOTTOMLEFT", 0, -4)
            s:SetText("Choose what cards show. Saved for every character on this account.")
            s:SetWidth(222)
            s:SetJustifyH("LEFT")
            local done = Kit.Button(cp, "Done", 60, 22, "primary")
            done:SetPoint("BOTTOMRIGHT", -12, 12)
            done:SetScript("OnClick", function() cp:Hide() end)
            local all = Kit.Button(cp, "Show all", 70, 22, "ghost")
            all:SetPoint("RIGHT", done, "LEFT", -8, 0)
            all:SetScript("OnClick", function() GW.settings.cardHide = nil; cp:Paint(); UI:Refresh() end)
            cp.rows = {}
            for i, f in ipairs(CARD_FIELDS) do
                local c = Kit.Check(cp, f[2] or f[1], function(on)
                    local h = type(GW.settings.cardHide) == "table" and GW.settings.cardHide or {}
                    h[f[1]] = (not on) or nil
                    GW.settings.cardHide = next(h) and h or nil
                    UI:Refresh()
                end)
                c.field = f
                cp.rows[i] = c
            end
            function cp:Paint()
                local hide, y = cardHidden(), -64
                for _, c in ipairs(self.rows) do
                    local show = not c.field.officer or GW.CanViewOfficerNote()
                    c:SetShown(show and true or false)
                    if show then
                        c:ClearAllPoints()
                        c:SetPoint("TOPLEFT", 14, y)
                        c:SetChecked(not hide[c.field[1]])
                        y = y - 24
                    end
                end
                self:SetHeight(-y + 12 + 22 + 12)
            end
            cp:Hide()
            view.cardPicker = cp
        end
        cardBtn:SetScript("OnClick", function()
            if picker then picker:Hide() end
            if not cp then build() end
            if cp:IsShown() then cp:Hide(); return end
            cp:ClearAllPoints()
            cp:SetPoint("TOPRIGHT", cardBtn, "BOTTOMRIGHT", 0, -4)
            cp:Paint()
            cp:Show()
        end)
        parent:HookScript("OnHide", function() if cp then cp:Hide() end end)
    end
    parent:HookScript("OnHide", function() if picker then picker:Hide() end end)

    local chat = panel("chat")
    local kinds = Kit.Segmented(chat, { { "guild", "Guild" }, { "officer", "Officers" } }, function(id)
        GW.Chat:Watch(view.chatKind, false)
        view.chatKind = id
        view.chatSig = nil
        view.jump = nil
        GW.Chat:Watch(id, true)
        UI:Refresh()
    end, 22)
    kinds:SetPoint("TOPLEFT", 18, -2)
    kinds:Select("guild")
    local MW = 290
    local menBg, refreshMentions = Kit.Panel(chat, C.panel, C.border), nil
    menBg:SetPoint("TOPRIGHT", -14, -32)
    menBg:SetPoint("BOTTOMRIGHT", -14, 46)
    menBg:SetWidth(MW)
    do
    local Men = GW.Chat.Mentions
    local head = Kit.Text(menBg, 14, C.text)
    head:SetPoint("TOPLEFT", 14, -12)
    head:SetText("Mentions")
    local badge = Kit.Text(menBg, 11, C.accent)
    badge:SetPoint("LEFT", head, "RIGHT", 8, 0)
    local clear = Kit.Button(menBg, "Clear", 56, 20, "flat")
    clear:SetPoint("TOPRIGHT", -10, -9)
    clear.tip = "Empties this list. The chat itself is not touched."
    clear:SetScript("OnClick", function() Men:Clear() end)
    local sub = Kit.Text(menBg, 10, C.faint)
    sub:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -3)
    sub:SetText("Lines that name you. Only you see these.")

    local set = Kit.Panel(menBg, C.bg, C.border)
    set:SetPoint("BOTTOMLEFT", 8, 8)
    set:SetPoint("BOTTOMRIGHT", -8, 8)
    local setHead = Kit.Text(set, 10, C.faint)
    setHead:SetPoint("TOPLEFT", 10, -8)
    setHead:SetText("NOTIFY ME")
    local on = Kit.Check(set, "When someone mentions me", function(v) Men:Settings().on = v end)
    on:SetPoint("TOPLEFT", setHead, "BOTTOMLEFT", -2, -6)
    local sound = Kit.Check(set, "With a sound", function(v) Men:Settings().sound = v end)
    sound:SetPoint("TOPLEFT", on, "BOTTOMLEFT", 0, -4)
    local officer = Kit.Check(set, "When guild chat asks for an officer", function(v) Men:Settings().officerCall = v end)
    officer.tip = "Officers only: a guild chat line that says \"officer\" or \"officers\" counts as a mention."
    local wordsLabel = Kit.Text(set, 10, C.faint)
    wordsLabel:SetText("ALSO WATCH FOR (3+ letters, commas between)")
    local words = box(set, MW - 36, 24, { max = 200, placeholder = "e.g. raid, enchant, tank" })
    local function saveWords()
        local list, seen = {}, {}
        for w in tostring(words:GetText() or ""):gmatch("[^,]+") do
            w = strtrim(w):lower()
            if #w >= 3 and not seen[w] and #list < 20 then seen[w] = true; list[#list + 1] = w end
        end
        Men:Settings().words = list
        words:SetText(table.concat(list, ", "))
        words.edit:ClearFocus()
    end
    words.edit:SetScript("OnEnterPressed", saveWords)
    words.edit:SetScript("OnEditFocusLost", saveWords)
    local hint = Kit.Text(set, 10, C.faint)
    hint:SetText("Your first name always counts.")

    local function ago(t)
        local d = GW.Now() - (t or 0)
        if d < 60 then return "just now" elseif d < 3600 then return math.floor(d / 60) .. "m ago"
        elseif d < 86400 then return math.floor(d / 3600) .. "h ago" else return math.floor(d / 86400) .. "d ago" end
    end
    local function marked(msg, term)
        msg = GW.CleanText(msg or "", 200)
        if not term or term == "" then return msg end
        local lo, out, pos = msg:lower(), {}, 1
        term = term:lower()
        while true do
            local a, b = lo:find(term, pos, true)
            if not a then break end
            out[#out + 1] = msg:sub(pos, a - 1)
            out[#out + 1] = "|cff" .. Kit.Hex(C.accent) .. msg:sub(a, b) .. "|r"
            pos = b + 1
        end
        out[#out + 1] = msg:sub(pos)
        return table.concat(out)
    end

    local list = Kit.List(menBg, 58, function(r)
        r.card = Kit.Tex(r, "BACKGROUND", C.bg, 0.8)
        r.card:SetPoint("TOPLEFT", 0, -2)
        r.card:SetPoint("BOTTOMRIGHT", 0, 2)
        r.stripe = Kit.Tex(r, "BORDER", C.accent, 0.8)
        r.stripe:SetWidth(2)
        r.stripe:SetPoint("TOPLEFT", r.card, "TOPLEFT")
        r.stripe:SetPoint("BOTTOMLEFT", r.card, "BOTTOMLEFT")
        r.class = Kit.ClassIcon(r, 14)
        r.class:SetPoint("TOPLEFT", 10, -8)
        r.name = Kit.Text(r, 12, C.text)
        r.name:SetPoint("LEFT", r.class, "RIGHT", 6, 0)
        r.tag = Kit.Text(r, 9, C.warn)
        r.tag:SetPoint("LEFT", r.name, "RIGHT", 6, 0)
        r.del = Kit.Button(r, "x", 18, 18, "flat")
        r.del:SetPoint("TOPRIGHT", -4, -5)
        r.del.tip = "Remove this mention"
        r.del:SetScript("OnClick", function(b) if b:GetParent().entry then Men:Remove(b:GetParent().entry) end end)
        r.when = Kit.Text(r, 10, C.faint, { justify = "RIGHT" })
        r.when:SetPoint("RIGHT", r.del, "LEFT", -2, 0)
        r.msg = Kit.Text(r, 11, C.dim, { wrap = true })
        r.msg:SetPoint("TOPLEFT", r.class, "BOTTOMLEFT", 0, -4)
        r.msg:SetPoint("RIGHT", -8, 0)
        r.msg:SetHeight(28)
        r.msg:SetJustifyV("TOP")
        if r.msg.SetMaxLines then r.msg:SetMaxLines(2) end
        r.tip = "Click to show it in the chat."
    end, function(r, e)
        r.entry = e
        local key = GW.Roster:Resolve(e.n or "")
        local m = key and GW.Roster:Get(key)
        r.class:SetClass(m and m.class)
        local cr, cg, cb = GW.ClassColor(m and m.class)
        r.name:SetTextColor(cr, cg, cb)
        r.name:SetText(tostring(e.n or "?"):match("^([^%-]+)") or e.n)
        r.tag:SetText(e.k == "officer" and "OFFICERS" or "")
        r.when:SetText(ago(e.t))
        r.msg:SetText(marked(e.m, e.w))
        Kit.Color(r.stripe, e.k == "officer" and C.warn or C.accent, 0.8)
    end)
    list:SetPoint("TOPLEFT", sub, "BOTTOMLEFT", -8, -10)
    list:SetPoint("BOTTOMRIGHT", set, "TOPRIGHT", 2, 8)
    list:SetEmptyText("Nobody has mentioned you yet.", "When someone says your name in guild chat, it shows up here.")
    list.onClick = function(e) if view.jumpToMention then view.jumpToMention(e) end end

    refreshMentions = function()
        local cfg = Men:Settings()
        on:SetChecked(cfg.on); sound:SetChecked(cfg.sound); officer:SetChecked(cfg.officerCall)
        local isO = GW.Notices:AmOfficer() and true or false
        officer:SetShown(isO)
        officer:ClearAllPoints()
        officer:SetPoint("TOPLEFT", sound, "BOTTOMLEFT", 0, -4)
        wordsLabel:ClearAllPoints()
        wordsLabel:SetPoint("TOPLEFT", isO and officer or sound, "BOTTOMLEFT", 2, -10)
        words:ClearAllPoints()
        words:SetPoint("TOPLEFT", wordsLabel, "BOTTOMLEFT", 0, -4)
        words:SetPoint("RIGHT", set, "RIGHT", -10, 0)
        hint:ClearAllPoints()
        hint:SetPoint("TOPLEFT", words, "BOTTOMLEFT", 0, -4)
        set:SetHeight(isO and 182 or 156)
        if not words.edit:HasFocus() then words:SetText(table.concat(cfg.words, ", ")) end
        local log = Men:Shown()
        badge:SetText(#log > 0 and tostring(#log) or "")
        clear:SetShown(#log > 0)
        list:SetData(log, true)
        Men:Read()
    end
    end
    local feedBg = Kit.Panel(chat, C.panel, C.border)
    feedBg:SetPoint("TOPLEFT", 14, -32)
    feedBg:SetPoint("BOTTOMRIGHT", menBg, "BOTTOMLEFT", -8, 0)
    local feed = CreateFrame("ScrollingMessageFrame", nil, feedBg)
    feed:SetPoint("TOPLEFT", 10, -8)
    feed:SetPoint("BOTTOMRIGHT", -10, 8)
    feed:SetFont(Kit.FONT, 12, "")
    feed:SetShadowColor(0, 0, 0, 0.6)
    feed:SetShadowOffset(1, -1)
    feed:SetJustifyH("LEFT")
    feed:SetFading(false)
    feed:SetMaxLines(1200)
    feed:SetHyperlinksEnabled(true)
    feed:EnableMouseWheel(true)
    feed:SetScript("OnMouseWheel", function(self, delta)
        if delta > 0 then
            if IsShiftKeyDown() then self:ScrollToTop() else for _ = 1, 3 do self:ScrollUp() end end
        else
            if IsShiftKeyDown() then self:ScrollToBottom() else for _ = 1, 3 do self:ScrollDown() end end
        end
    end)
    feed:SetScript("OnHyperlinkClick", function(_, link, text, button)
        if SetItemRef then SetItemRef(link, text, button) end
    end)
    feed:SetScript("OnHyperlinkEnter", function(self, link)
        if tostring(link):match("^item:") then
            GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
            GameTooltip:SetHyperlink(link)
            GameTooltip:Show()
        end
    end)
    feed:SetScript("OnHyperlinkLeave", function() GameTooltip:Hide() end)
    local locked = Kit.Text(feedBg, 12, C.dim, { justify = "CENTER" })
    locked:SetPoint("CENTER")
    local input = box(chat, 400, 28, { max = 255, placeholder = "Write to the guild" })
    input:SetPoint("BOTTOMLEFT", 14, 10)
    local sendBtn = Kit.Button(chat, "Send", 76, 28, "primary")
    sendBtn:SetPoint("BOTTOMRIGHT", feedBg, "BOTTOMRIGHT", 0, -36)
    input:SetPoint("RIGHT", sendBtn, "LEFT", -10, 0)
    view.tour.chatKinds, view.tour.feed, view.tour.mentions, view.tour.input = kinds, feedBg, menBg, input
    local function send()
        local ok, why = GW.Chat:Send(input:GetText(), view.chatKind)
        if ok then input:SetText("") elseif why then GW.Print(why) end
    end
    input.edit:SetScript("OnEnterPressed", function() send() end)
    sendBtn:SetScript("OnClick", send)

    local function fmtLine(l, target)
        local hex = l.c and GW.ClassHex(l.c) or "c0c0c8"
        if target then
            local name = tostring(l.n or "?")
            local short = name:match("^([^%-]+)") or name
            return string.format("|cffff8040>>|r |cff6a6f7a%s|r  |cff%s|Hplayer:%s|h%s|h|r: |cffffffff%s|r  |cffff8040<<|r",
                date(l.old and "%b %d %H:%M" or "%H:%M", l.t or 0), hex, name, short, l.m or "")
        end
        local name = tostring(l.n or "?")
        local short = name:match("^([^%-]+)") or name
        local text = l.m or ""
        local me = GW.Roster:OwnKey()
        if name ~= me and GW.Roster:Resolve(name) ~= me and GW.Chat.Mentions:Match(text, view.chatKind) then
            return string.format("|cffffd100>|r |cff6a6f7a%s|r  |cff%s|Hplayer:%s|h%s|h|r: |cffffe08a%s|r", date("%H:%M", l.t or 0), hex, name, short, text)
        end
        return string.format("|cff6a6f7a%s|r  |cff%s|Hplayer:%s|h%s|h|r: %s", date("%H:%M", l.t or 0), hex, name, short, text)
    end

    local function refreshChat()
        local canO = GW.Chat:CanOfficer()
        kinds:SetShown(canO)
        if not canO and view.chatKind == "officer" then view.chatKind = "guild"; kinds:Select("guild") end
        refreshMentions()
        local jumping = view.jump and view.jump.k == view.chatKind
        local lines, why = GW.Chat:Lines(view.chatKind, jumping and 1000 or nil)
        if why == "locked" then
            locked:SetText("Chat is locked during this fight.")
            locked:Show()
            count:SetText("")
            return
        end
        locked:SetShown(#lines == 0)
        heading:SetText(view.chatKind == "officer" and "Officer chat" or "Guild chat")
        input.ph:SetText(view.chatKind == "officer" and "Write to the officers" or "Write to the guild")
        locked:SetText(#lines == 0 and (view.chatKind == "officer"
            and "No officer chat yet. From now on, officer chat is saved here like guild chat."
            or "Nothing said yet. What is said in guild chat shows here.") or "")
        local last = lines[#lines]
        local jump, at = view.jump, nil
        local function find(list)
            local best, idx
            local jn, jm = GW.Norm(tostring(jump.n or ""):match("^([^%-]+)") or ""), GW.Norm(jump.m or "")
            for i, l in ipairs(list) do
                if GW.Norm(l.m or "") == jm and GW.Norm(tostring(l.n or ""):match("^([^%-]+)") or "") == jn then
                    local d = math.abs((l.t or 0) - (jump.t or 0))
                    if not best or d < best then best, idx = d, i end
                end
            end
            return idx
        end
        if jumping then
            at = find(lines)
            if not at then
                local kept = GW.Chat:Kept(view.chatKind)
                local k = kept and find(kept)
                if k then lines, at = kept, k end
            end
            if not at and jump.m then
                local km = GW.Roster:Get(GW.Roster:Resolve(jump.n or "") or "")
                local old = { t = jump.t, n = jump.n, m = jump.m, c = km and km.class, old = true }
                local copy, put = {}, false
                for _, l in ipairs(lines) do
                    if not put and (l.t or 0) > (jump.t or 0) then
                        copy[#copy + 1] = old
                        at, put = #copy, true
                    end
                    copy[#copy + 1] = l
                end
                if not put then copy[#copy + 1] = old; at = #copy end
                lines = copy
            end
        end
        local sig = view.chatKind .. #lines .. ":" .. (last and (last.t .. (last.m or "")) or "") .. ":" .. tostring(at)
        count:SetText(string.format("%d line%s", #lines, #lines == 1 and "" or "s"))
        if sig == view.chatSig then return end
        view.chatSig = sig
        feed:Clear()
        for i, l in ipairs(lines) do feed:AddMessage(fmtLine(l, i == at), C.text[1], C.text[2], C.text[3]) end
        feed:ScrollToBottom()
        if at then
            feed:SetScrollOffset(math.max(0, #lines - at - 4))
            jump.found = true
        end
    end

    view.jumpToMention = function(e)
        local kind = e.k == "officer" and "officer" or "guild"
        if kind == "officer" and not GW.Chat:CanOfficer() then kind = "guild" end
        view.jump = { k = kind, n = e.n, m = e.m, t = e.t, asked = GetTime() }
        if view.chatKind ~= kind then
            GW.Chat:Watch(view.chatKind, false)
            view.chatKind = kind
            kinds:Select(kind)
            GW.Chat:Watch(kind, true)
        end
        view.chatSig = nil
        UI:Refresh()
        if view.jump.found then return end
        local this = view.jump
        GW.Chat:LoadOlder(kind, 500)
        for _, d in ipairs({ 1, 2.5, 5 }) do
            C_Timer.After(d, function()
                if view.jump ~= this or this.found then return end
                if d == 2.5 then GW.Chat:LoadOlder(kind, 500) end
                view.chatSig = nil
                if view.mode == "chat" then UI:Refresh() end
                if d == 5 and not this.found then
                    view.jump = nil
                    GW.Print("couldn't find that line: it's older than the chat history the server keeps.")
                end
            end)
        end
    end
    GW:On("CHAT_CHANGED", "guildview", function() if view.mode == "chat" then UI:RefreshSoon() end end)

    local refreshProfile
    do
    local prof = panel("profile")
    local GAP = 16
    local aHead = Kit.Heading(prof, "About you")
    local aBox = Kit.Panel(prof, C.panel, C.border)
    local bHead = Kit.Heading(prof, "Your card, as the guild sees it")
    local bBox = Kit.Panel(prof, C.panel, C.border)
    local cHead = Kit.Heading(prof, "Your settings (this account)")
    local cBox = Kit.Panel(prof, C.panel, C.border)
    view.tour.about, view.tour.myCard, view.tour.settings = aBox, bBox, cBox
    view.tour.profPane = function(id) view.profPane = id; UI:Refresh() end
    view.profPane = view.profPane or "card"
    local paneSwitch = Kit.Segmented(prof, { { "card", "Your card" }, { "settings", "Your settings" } }, function(id)
        view.profPane = id; UI:Refresh()
    end, 20)
    local function profLayout()
        local W = prof:GetWidth() or 0
        local avail = W - 36 - 2 * GAP
        local wide = avail >= 980
        local aw = wide and math.floor(avail * 0.31) or math.max(280, math.floor((W - 36 - GAP) * 0.46))
        local rx = 18 + aw + GAP
        for _, r in ipairs({ aHead, aBox, bHead, bBox, cHead, cBox }) do r:ClearAllPoints() end
        aHead:SetPoint("TOPLEFT", prof, "TOPLEFT", 18, -6)
        aBox:SetPoint("TOPLEFT", aHead, "BOTTOMLEFT", 0, -6)
        aBox:SetPoint("BOTTOMRIGHT", prof, "BOTTOMLEFT", 18 + aw, 8)
        if wide then
            local cw = math.floor(avail * 0.35)
            bHead:SetPoint("TOPLEFT", prof, "TOPLEFT", rx, -6)
            bBox:SetPoint("TOPLEFT", bHead, "BOTTOMLEFT", 0, -6)
            bBox:SetPoint("BOTTOMRIGHT", prof, "BOTTOMRIGHT", -(18 + cw + GAP), 8)
            cHead:SetPoint("TOPLEFT", prof, "TOPRIGHT", -(18 + cw), -6)
            cBox:SetPoint("TOPLEFT", cHead, "BOTTOMLEFT", 0, -6)
            cBox:SetPoint("BOTTOMRIGHT", prof, "BOTTOMRIGHT", -18, 8)
            paneSwitch:Hide()
            for _, r in ipairs({ bHead, bBox, cHead, cBox }) do r:Show() end
        else
            paneSwitch:ClearAllPoints()
            paneSwitch:SetPoint("TOPLEFT", prof, "TOPLEFT", rx, -2)
            paneSwitch:Select(view.profPane)
            paneSwitch:Show()
            bHead:SetPoint("TOPLEFT", prof, "TOPLEFT", rx, -6)
            cHead:SetPoint("TOPLEFT", prof, "TOPLEFT", rx, -6)
            bHead:Hide(); cHead:Hide()
            for _, bx in ipairs({ bBox, cBox }) do
                bx:SetPoint("TOPLEFT", aBox, "TOPRIGHT", GAP, 0)
                bx:SetPoint("BOTTOMRIGHT", prof, "BOTTOMRIGHT", -18, 8)
            end
            bBox:SetShown(view.profPane == "card")
            cBox:SetShown(view.profPane == "settings")
        end
    end
    prof:SetScript("OnSizeChanged", profLayout)
    local pIntro = Kit.Text(aBox, 10, C.faint, { wrap = true })
    pIntro:SetPoint("TOPLEFT", 12, -10)
    pIntro:SetPoint("RIGHT", -12, 0)
    pIntro:SetText("Shared with the guild. Leave a box empty to keep it to yourself; only the month and day of a birthday are kept.")
    local bdLabel = label(aBox, "Birthday", 12)
    bdLabel:SetPoint("TOPLEFT", pIntro, "BOTTOMLEFT", 0, -12)
    local month = box(aBox, 44, 24, { numeric = true, max = 2, placeholder = "MM" })
    month:SetPoint("TOPLEFT", bdLabel, "BOTTOMLEFT", 0, -5)
    local day = box(aBox, 44, 24, { numeric = true, max = 2, placeholder = "DD" })
    day:SetPoint("LEFT", month, "RIGHT", 6, 0)
    local bdHint = Kit.Text(aBox, 10, C.faint)
    bdHint:SetPoint("LEFT", day, "RIGHT", 10, 0)
    bdHint:SetText("like 03 14")
    local dcLabel = label(aBox, "Discord name", 12)
    dcLabel:SetPoint("TOPLEFT", month, "BOTTOMLEFT", 0, -12)
    local discord = box(aBox, 200, 24, { max = 37, placeholder = "your Discord username" })
    discord:SetPoint("TOPLEFT", dcLabel, "BOTTOMLEFT", 0, -5)
    local save = Kit.Button(aBox, "Save", 70, 24, "primary")
    save:SetPoint("LEFT", discord, "RIGHT", 8, 0)
    local saved = Kit.Text(aBox, 10, C.dim)
    saved:SetPoint("TOPLEFT", discord, "BOTTOMLEFT", 0, -4)
    save:SetScript("OnClick", function()
        local mm, dd = month:GetText(), day:GetText()
        local bd = ""
        if mm ~= "" or dd ~= "" then
            bd = P().Birthday(mm, dd)
            if not bd then saved:SetText("|cff" .. Kit.Hex(C.bad) .. "That is not a date.|r"); return end
        end
        local ok, why = P():SetMine(bd, discord:GetText())
        saved:SetText(ok and "Saved and shared." or ("|cff" .. Kit.Hex(C.bad) .. tostring(why) .. "|r"))
        month.edit:ClearFocus(); day.edit:ClearFocus(); discord.edit:ClearFocus()
    end)
    local tzLabel = label(aBox, "Timezone", 12)
    tzLabel:SetPoint("TOPLEFT", discord, "BOTTOMLEFT", 0, -24)
    local tzDown = Kit.Button(aBox, "-", 24, 24, "ghost")
    tzDown:SetPoint("TOPLEFT", tzLabel, "BOTTOMLEFT", 0, -5)
    local tzText = Kit.Text(aBox, 12, C.text, { justify = "CENTER" })
    tzText:SetPoint("LEFT", tzDown, "RIGHT", 4, 0)
    tzText:SetWidth(110)
    local tzUp = Kit.Button(aBox, "+", 24, 24, "ghost")
    tzUp:SetPoint("LEFT", tzText, "RIGHT", 4, 0)
    local tzAuto = Kit.Button(aBox, "From my clock", 100, 24, "flat")
    tzAuto:SetPoint("LEFT", tzUp, "RIGHT", 8, 0)
    tzAuto.tip = "Use your computer's clock (it follows daylight saving by itself)."
    local tzHint = Kit.Text(aBox, 10, C.faint)
    tzHint:SetPoint("TOPLEFT", tzDown, "BOTTOMLEFT", 0, -4)
    local function tzStep(up)
        GW.settings.tz = GW.Character.StepTz(GW.Character.MyTz(), up)
        GW.Character:PublishMine()
        UI:Refresh()
    end
    tzDown:SetScript("OnClick", function() tzStep(false) end)
    tzUp:SetScript("OnClick", function() tzStep(true) end)
    tzAuto:SetScript("OnClick", function() GW.settings.tz = nil; GW.Character:PublishMine(); UI:Refresh() end)
    tzDown.tip, tzUp.tip = "The next timezone to the west.", "The next timezone to the east."
    local _, myClass = UnitClass("player")
    local Ch = GW.Character
    local msLabel = label(aBox, "Main spec and role", 12)
    msLabel:SetPoint("TOPLEFT", tzHint, "BOTTOMLEFT", 0, -14)
    local msPick = Kit.Dropdown(aBox, 220, 24, Ch.SpecChoices(myClass, { "-", "From talents" }),
        function(id) Ch:SetMyMain(id ~= "-" and id or nil); UI:Refresh() end)
    msPick:SetPoint("TOPLEFT", msLabel, "BOTTOMLEFT", 0, -5)
    local osLabel = label(aBox, "Off spec and role", 12)
    osLabel:SetPoint("TOPLEFT", msPick, "BOTTOMLEFT", 0, -12)
    local osPick = Kit.Dropdown(aBox, 220, 24, Ch.SpecChoices(myClass, { "-", "None" }),
        function(id) Ch:SetMyOff(id ~= "-" and id or nil); UI:Refresh() end)
    osPick:SetPoint("TOPLEFT", osLabel, "BOTTOMLEFT", 0, -5)

    local overGuild = Kit.Check(cBox, "Open Workshop instead of the guild window (J)", function(on)
        GW.settings.replaceGuild = on
        if GW.GuildMenu then GW.GuildMenu:Apply() end
    end)
    local tipCheck = Kit.Check(cBox, "Show crafters on item tooltips", function(on) GW.settings.tooltip = on end)
    local mapCheck = Kit.Check(cBox, "Show the minimap button", function(on)
        GW.settings.minimap.hide = not on
        if GW.UI and GW.UI.UpdateMinimap then GW.UI:UpdateMinimap() end
    end)
    local autoAlts = Kit.Check(cBox, "Link my characters as alts by themselves", function(on)
        GW.settings.autoAlts = on
        if on and GW.Alts then GW.Alts:AutoMine() end
    end)
    autoAlts.tip = "Your characters nobody has linked yet join your main (or your highest level character). Changes you make by hand stay."
    local menSoundP = Kit.Check(cBox, "Play a sound when someone mentions me", function(on) GW.Chat.Mentions:Settings().sound = on end)
    local digestCheck = Kit.Check(cBox, "Show what's new when I log in", function(on) GW.settings.digestOff = (not on) or nil end)
    local remind = Kit.Check(cBox, "Remind me to post the recruitment ad", function(on)
        GW.settings.recruitRemind = on
        N():Schedule()
    end)
    local helpWelcome = Kit.Check(cBox, "Show me the welcome popup for new members", function(on) GW.settings.welcomeHelp = on end)
    local menOfficerP = Kit.Check(cBox, "Ping me when guild chat asks for an officer", function(on) GW.Chat.Mentions:Settings().officerCall = on end)
    local offHead = Kit.Text(cBox, 10, C.faint)
    offHead:SetText("OFFICERS")
    view.scaleRow = UI.ScaleRow(cBox)
    view.tagButton = Kit.Button(cBox, "Chat tags...", 100, 22, "ghost")
    view.tagButton.tip = "Choose what to show before guildmates' messages in guild and officer chat."
    view.tagButton:SetScript("OnClick", function() GW.ChatTags:Open() end)
    view.extraButton = Kit.Button(cBox, "Crafting extras...", 130, 22, "ghost")
    view.extraButton:SetPoint("LEFT", view.tagButton, "RIGHT", 8, 0)
    view.extraButton.tip = "Show or hide where to learn recipes, where to find materials, craft profit, lockpicking and trying gear on."
    view.extraButton:SetScript("OnClick", function() GW.Extras:Open() end)
    view.inviteSet = Kit.Button(cBox, "Invites...", 74, 22, "ghost")
    view.inviteSet:SetPoint("LEFT", view.extraButton, "RIGHT", 8, 0)
    view.inviteSet.tip = "Get told when someone whispers for a guild invite, and add Guild invite to right-click menus."
    view.inviteSet:SetScript("OnClick", function() GW.Invites:Open() end)
    local rerun = Kit.Button(cBox, "Run the setup again", 150, 24, "ghost")
    rerun:SetPoint("BOTTOMLEFT", cBox, "BOTTOMLEFT", 12, 12)
    rerun:SetScript("OnClick", function() if GW.Setup then GW.Setup:Open() end end)
    do
        local tourBtn = Kit.Button(cBox, "Show me around", 130, 24, "ghost")
        tourBtn:SetPoint("LEFT", rerun, "RIGHT", 8, 0)
        tourBtn:SetScript("OnClick", function() if GW.Tour then GW.Tour:Start() end end)
    end

    local pvName = Kit.Text(bBox, 14, C.text)
    pvName:SetPoint("TOPLEFT", 12, -10)
    local pvSub = Kit.Text(bBox, 11, C.dim)
    pvSub:SetPoint("TOPLEFT", pvName, "BOTTOMLEFT", 0, -3)
    local pvInfo = Kit.Text(bBox, 11, C.text, { wrap = true })
    pvInfo:SetPoint("TOPLEFT", pvSub, "BOTTOMLEFT", 0, -8)
    pvInfo:SetPoint("RIGHT", -12, 0)
    pvInfo:SetJustifyV("TOP")
    pvInfo:SetSpacing(3)
    local mcHead = label(bBox, "My characters", 12)
    mcHead:SetPoint("TOPLEFT", pvInfo, "BOTTOMLEFT", 0, -16)
    local mcHint = Kit.Text(bBox, 10, C.faint, { wrap = true })
    mcHint:SetPoint("TOPLEFT", mcHead, "BOTTOMLEFT", 0, -3)
    mcHint:SetPoint("RIGHT", -12, 0)
    mcHint:SetText("Click one to make it your main; the others become its alts. A character shows up here once you log in on it.")
    local mcList = Kit.List(bBox, 24, function(r)
        r.radio = r:CreateTexture(nil, "ARTWORK")
        r.radio:SetSize(10, 10)
        r.radio:SetTexture(Kit.CIRCLE)
        r.radio:SetPoint("LEFT", 6, 0)
        r.class = Kit.ClassIcon(r, 16)
        r.class:SetPoint("LEFT", r.radio, "RIGHT", 6, 0)
        r.name = Kit.Text(r, 11, C.text)
        r.name:SetPoint("LEFT", r.class, "RIGHT", 6, 0)
        r.tag = Kit.Text(r, 9, C.accent)
        r.tag:SetPoint("LEFT", r.name, "RIGHT", 6, 0)
        r.info = Kit.Text(r, 10, C.dim, { justify = "RIGHT" })
        r.info:SetPoint("RIGHT", -8, 0)
    end, function(r, item)
        local cm = item.m
        local rc = item.main and C.accent or C.faint
        r.radio:SetVertexColor(rc[1], rc[2], rc[3], item.main and 1 or 0.5)
        r.class:SetClass(cm.class)
        local cr, cg, cb = GW.ClassColor(cm.class)
        r.name:SetTextColor(cr, cg, cb)
        r.name:SetText((cm.name or item.key) .. (item.me and "  |cff" .. Kit.Hex(C.faint) .. "(this one)|r" or ""))
        r.tag:SetText(item.main and "MAIN" or "")
        local cls = (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[cm.class]) or cm.class or ""
        r.info:SetText((cm.level or "?") .. " " .. cls)
    end)
    mcList:SetPoint("TOPLEFT", mcHint, "BOTTOMLEFT", -6, -6)
    mcList:SetPoint("BOTTOMRIGHT", bBox, "BOTTOMRIGHT", -6, 6)
    mcList:SetEmptyText("Only this character so far.", "Log in on your others once.")
    mcList.onClick = function(item)
        if item.key and GW.Alts then
            local ok, why = GW.Alts:SetMyMain(item.key)
            if not ok and why then GW.Print(why) end
            UI:Refresh()
        end
    end

    function refreshProfile()
        heading:SetText("Your profile")
        profLayout()
        local key = GW.Roster:OwnKey()
        local p = key and P():Get(key)
        count:SetText(p and ("shared " .. GW.Ago(p.at)) or "not shared yet")
        if not (month.edit:HasFocus() or day.edit:HasFocus() or discord.edit:HasFocus()) then
            local bd = p and p.bd or ""
            month:SetText(bd ~= "" and bd:sub(1, 2) or "")
            day:SetText(bd ~= "" and bd:sub(3, 4) or "")
            discord:SetText(p and p.dc or "")
        end
        local off = amOfficer()
        overGuild:SetChecked(GW.settings.replaceGuild)
        tipCheck:SetChecked(GW.settings.tooltip)
        mapCheck:SetChecked(not GW.settings.minimap.hide)
        autoAlts:SetChecked(GW.settings.autoAlts ~= false)
        local mcfg = GW.Chat.Mentions:Settings()
        menSoundP:SetChecked(mcfg.sound)
        digestCheck:SetChecked(not GW.settings.digestOff)
        remind:SetChecked(GW.settings.recruitRemind)
        helpWelcome:SetChecked(N():HelpsWelcome())
        menOfficerP:SetChecked(mcfg.officerCall)
        view.scaleRow:SetChecked()
        local y = -12
        for _, w in ipairs({ view.scaleRow, overGuild, tipCheck, mapCheck, autoAlts, menSoundP, digestCheck }) do
            w:ClearAllPoints(); w:SetPoint("TOPLEFT", cBox, "TOPLEFT", 12, y); y = y - 26
        end
        view.tagButton:ClearAllPoints(); view.tagButton:SetPoint("TOPLEFT", cBox, "TOPLEFT", 12, y); y = y - 26
        view.inviteSet:SetShown(GW.GuildActions.CanInvite())
        offHead:SetShown(off)
        for _, w in ipairs({ remind, helpWelcome, menOfficerP }) do w:SetShown(off) end
        if off then
            y = y - 10
            offHead:ClearAllPoints(); offHead:SetPoint("TOPLEFT", cBox, "TOPLEFT", 12, y); y = y - 18
            for _, w in ipairs({ remind, helpWelcome, menOfficerP }) do
                w:ClearAllPoints(); w:SetPoint("TOPLEFT", cBox, "TOPLEFT", 12, y); y = y - 26
            end
        end
        local q = Ch.MyTz()
        tzText:SetText(Ch.TzText(q) or "?")
        tzHint:SetText((GW.settings.tz and "Set by hand" or "From your clock") .. ", " .. (Ch.LocalTimeText(q) or ""))
        tzAuto:SetShown(GW.settings.tz ~= nil)
        msPick:SetValue(Ch.MyMain() or "-")
        osPick:SetValue(Ch.MyOff() or "-")
        local m = key and GW.Roster:Get(key)
        if m then
            local r, g, b = GW.ClassColor(m.class)
            pvName:SetTextColor(r, g, b)
            pvName:SetText(m.name or key)
            local cls = (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[m.class]) or m.class or ""
            pvSub:SetText("Level " .. (m.level or "?") .. " " .. cls .. "  ·  " .. (m.rank or ""))
            local pl = {}
            local function pAdd(k, v) if v and v ~= "" then pl[#pl + 1] = "|cff" .. Kit.Hex(C.faint) .. k .. ":|r  " .. v end end
            pAdd("Spec", Ch:SpecText(key) or ("|cff" .. Kit.Hex(C.faint) .. "spend a talent point to show it|r"))
            pAdd("Off spec", Ch:OffText(key) or ("|cff" .. Kit.Hex(C.faint) .. "none|r"))
            pAdd("Attuned", Ch:AttuneIcons(key) or ("|cff" .. Kit.Hex(C.faint) .. "not yet|r"))
            pAdd("Professions", (profText(key)))
            local bd = p and p.bd ~= "" and p.bd
            pAdd("Birthday", bd and P().BirthdayText(bd) or ("|cff" .. Kit.Hex(C.faint) .. "not shared|r"))
            pAdd("Discord", (p and p.dc ~= "" and p.dc) or ("|cff" .. Kit.Hex(C.faint) .. "not shared|r"))
            pAdd("Timezone", Ch.TzName(q) or Ch.UtcText(q))
            local aMain, aOthers = GW.Alts:Group(key)
            if aMain ~= key then pAdd("Alt of", aMain:match("^([^%-]+)") or aMain)
            elseif #aOthers > 0 then
                local names = {}
                for _, k in ipairs(aOthers) do names[#names + 1] = k:match("^([^%-]+)") or k end
                pAdd("Alts", table.concat(names, ", "))
            end
            pvInfo:SetText(table.concat(pl, "\n"))
        else
            pvName:SetText(""); pvSub:SetText("")
            pvInfo:SetText("|cff" .. Kit.Hex(C.faint) .. "The roster has not loaded yet.|r")
        end
        local chars = GW.Alts:MyChars()
        local myMain
        for _, c in ipairs(chars) do
            local mm = GW.Alts:MainOf(c)
            if mm and GW.Alts:IsMine(mm) then myMain = mm; break end
        end
        local items = {}
        if #chars >= 2 then
            for _, c in ipairs(chars) do
                local cm = GW.Roster:Get(c)
                if cm then items[#items + 1] = { key = c, m = cm, main = c == myMain, me = c == key } end
            end
        end
        mcList:SetData(items, true)
    end
    end
    local refreshNews
    do
    local news = panel("news")
    local nLeft = CreateFrame("Frame", nil, news)
    nLeft:SetPoint("TOPLEFT", 18, -4)
    nLeft:SetPoint("BOTTOMRIGHT", news, "BOTTOM", -12, 8)
    local nRight = CreateFrame("Frame", nil, news)
    nRight:SetPoint("TOPLEFT", news, "TOP", 12, -4)
    nRight:SetPoint("BOTTOMRIGHT", -18, 8)

    local function region(head, h)
        local hd = Kit.Heading(nLeft, head)
        local r = Kit.Panel(nLeft, C.bg, C.border)
        r:SetPoint("TOPLEFT", hd, "BOTTOMLEFT", 0, -6)
        r:SetPoint("RIGHT", nLeft, "RIGHT", 0, 0)
        if h then r:SetHeight(h) end
        return hd, r
    end

    local motdHead, motdR = region("Message of the day", 104)
    motdHead:SetPoint("TOPLEFT", 0, -4)
    local motdEdit = Kit.Button(nLeft, "Edit", 60, 20, "ghost")
    motdEdit:SetPoint("BOTTOMRIGHT", motdR, "TOPRIGHT", 0, 2)
    motdEdit.tip = "Change the guild's message of the day."
    local motdText = Kit.Text(motdR, 12, C.text, { wrap = true })
    motdText:SetPoint("TOPLEFT", 10, -8)
    motdText:SetPoint("RIGHT", -10, 0)
    motdText:SetJustifyV("TOP")
    if motdText.SetMaxLines then motdText:SetMaxLines(3) end
    local motdBox = box(motdR, 300, 24, { max = 127, placeholder = "the new message of the day" })
    motdBox:SetPoint("TOPLEFT", 8, -8)
    local motdPost = Kit.Button(motdR, "Set", 50, 24, "primary")
    motdPost:SetPoint("TOPRIGHT", motdR, "TOPRIGHT", -66, -8)
    local motdCancel = Kit.Button(motdR, "Cancel", 54, 24, "flat")
    motdCancel:SetPoint("LEFT", motdPost, "RIGHT", 4, 0)
    motdBox:SetPoint("RIGHT", motdPost, "LEFT", -6, 0)
    local infoText = Kit.Text(motdR, 11, C.dim, { wrap = true })
    infoText:SetPoint("TOPLEFT", 10, -54)
    infoText:SetPoint("BOTTOMRIGHT", -10, 6)
    infoText:SetJustifyV("TOP")
    motdEdit:SetScript("OnClick", function()
        view.motdEditing = not view.motdEditing
        if view.motdEditing then motdBox:SetText(GetGuildRosterMOTD and GetGuildRosterMOTD() or ""); motdBox.edit:SetFocus() end
        UI:Refresh()
    end)
    motdCancel:SetScript("OnClick", function() view.motdEditing = nil; UI:Refresh() end)
    GW.GuildActions:AttachSecure(motdPost, "say", function()
        local text = strtrim(motdBox:GetText() or "")
        if text == "" then return nil end
        local cmd = rawget(_G, "SLASH_GUILD_MOTD1")
        if type(cmd) ~= "string" or not cmd:match("^/%S+$") then cmd = "/gmotd" end
        return cmd .. " " .. text
    end, function()
        view.motdEditing = nil
        if GuildRoster then pcall(GuildRoster) elseif C_GuildInfo and C_GuildInfo.GuildRoster then pcall(C_GuildInfo.GuildRoster) end
        C_Timer.After(1, function() UI:Refresh() end)
    end)
    GW:RegisterEvent("GUILD_MOTD", function() UI:RefreshSoon() end)

    local bdHead, bdR = region("Birthdays", 22 * 5 + 4)
    bdHead:SetPoint("BOTTOMLEFT", nLeft, "BOTTOMLEFT", 0, 22 * 5 + 4 + 6)
    local bdWish = Kit.Button(nLeft, "Wish happy birthday", 140, 20, "ghost")
    bdWish:SetPoint("BOTTOMRIGHT", bdR, "TOPRIGHT", 0, 2)
    bdWish.tip = "Posts a happy birthday to today's in guild chat."
    local bdList = Kit.List(bdR, 22, function(row)
        row.when = Kit.Text(row, 10, C.faint, { justify = "RIGHT" })
        row.when:SetPoint("RIGHT", -8, 0)
        row.when:SetWidth(70)
        row.text = Kit.Text(row, 11, C.text)
        row.text:SetPoint("LEFT", 8, 0)
        row.text:SetPoint("RIGHT", row.when, "LEFT", -6, 0)
    end, function(row, e)
        row.text:SetText("|cff" .. GW.ClassHex(e.m and e.m.class) .. (e.m and e.m.name or e.k) .. "|r  |cff" .. Kit.Hex(C.dim) .. P().BirthdayText(e.bd) .. "|r")
        row.when:SetText(e.d == 0 and ("|cff" .. Kit.Hex(C.accent) .. "today!|r") or ("in " .. e.d .. "d"))
    end)
    bdList:SetPoint("TOPLEFT", 2, -2)
    bdList:SetPoint("BOTTOMRIGHT", -2, 2)
    bdList:SetEmptyText("No birthdays in the next 30 days.", "Members add theirs in Profile.")
    local todayNames = {}
    GW.GuildActions:AttachSecure(bdWish, "say", function()
        if #todayNames == 0 then return nil end
        local who = #todayNames == 1 and todayNames[1]
            or (table.concat(todayNames, ", ", 1, #todayNames - 1) .. " and " .. todayNames[#todayNames])
        return "/g Happy birthday, " .. who .. "!"
    end)

    local nlHead, nlR = region("Guild newsletter")
    nlHead:SetPoint("TOPLEFT", motdR, "BOTTOMLEFT", 0, -14)
    nlR:SetPoint("BOTTOMLEFT", bdHead, "TOPLEFT", 0, 14)
    local newsletter = UI.BuildNewsletter(nLeft, nlR)
    local Pl = GW.Polls
    local plHead = Kit.Heading(nRight, "Polls")
    plHead:SetPoint("TOPLEFT", 0, -4)
    local plNew = Kit.Button(nRight, "New poll", 80, 20, "ghost")
    plNew:SetPoint("TOPRIGHT", 0, 0)
    plNew:SetScript("OnClick", function() view.pollNew = true; UI:Refresh() end)
    local plR = Kit.Panel(nRight, C.bg, C.border)
    plR:SetPoint("TOPLEFT", plHead, "BOTTOMLEFT", 0, -6)
    plR:SetPoint("RIGHT", nRight, "RIGHT", 0, 0)
    plR:SetHeight(26 * 4 + 4)
    view.tour.motd, view.tour.bdays, view.tour.newsletter, view.tour.polls = motdR, bdR, nlR, nRight
    local plList = Kit.List(plR, 26, function(row)
        row.state = Kit.Text(row, 10, C.faint, { justify = "RIGHT" })
        row.state:SetPoint("RIGHT", -8, 0)
        row.state:SetWidth(120)
        row.text = Kit.Text(row, 12, C.text)
        row.text:SetPoint("LEFT", 8, 0)
        row.text:SetPoint("RIGHT", row.state, "LEFT", -8, 0)
        row.text:SetWordWrap(false)
    end, function(row, p)
        local open = Pl:IsOpen(p)
        local mine = Pl:MyVote(p)
        row.text:SetText((open and not mine and ("|cff" .. Kit.Hex(C.accent) .. "• |r") or "") .. p.q)
        local _, total = Pl:Results(p)
        row.state:SetText((open and (mine and "answered" or "|cff" .. Kit.Hex(C.accent) .. "open|r") or "closed") .. "  ·  " .. total)
    end)
    plList:SetPoint("TOPLEFT", 2, -2)
    plList:SetPoint("BOTTOMRIGHT", -2, 2)
    plList:SetEmptyText("No polls yet.", "Officers and the guild master can make one.")
    plList.isSelected = function(p) return p.id == view.pollId end
    plList.onClick = function(p) view.pollId = p.id; view.pollNew = nil; view.pollPick = {}; UI:Refresh() end

    local function scrollArea(top)
        local sf = CreateFrame("ScrollFrame", nil, nRight)
        sf:SetPoint("TOPLEFT", top, "BOTTOMLEFT", 0, -10)
        sf:SetPoint("BOTTOMRIGHT", nRight, "BOTTOMRIGHT", 0, 0)
        local c = CreateFrame("Frame", nil, sf)
        c:SetSize(400, 400)
        sf:SetScrollChild(c)
        sf:SetScript("OnSizeChanged", function(_, w) c:SetWidth(w) end)
        sf:EnableMouseWheel(true)
        sf:SetScript("OnMouseWheel", function(self, delta)
            local max = math.max(0, c:GetHeight() - self:GetHeight())
            self:SetVerticalScroll(math.max(0, math.min(max, self:GetVerticalScroll() - delta * 40)))
        end)
        return sf, c
    end
    local pdScroll, pd = scrollArea(plR)
    local pdQ = Kit.Text(pd, 14, C.text, { wrap = true })
    pdQ:SetPoint("TOPLEFT", 0, 0)
    pdQ:SetPoint("RIGHT", 0, 0)
    pdQ:SetJustifyV("TOP")
    local pdMeta = Kit.Text(pd, 10, C.faint, { wrap = true })
    pdMeta:SetPoint("TOPLEFT", pdQ, "BOTTOMLEFT", 0, -4)
    pdMeta:SetPoint("RIGHT", 0, 0)
    local pdRows = {}
    for i = 1, Pl.MAX_OPTS do
        local r = CreateFrame("Button", nil, pd)
        r:SetHeight(26)
        r:SetPoint("TOPLEFT", pdMeta, "BOTTOMLEFT", 0, -8 - (i - 1) * 28)
        r:SetPoint("RIGHT", pd, "RIGHT", 0, 0)
        r.bg = Kit.Tex(r, "BACKGROUND", C.bg, 0.8)
        r.bg:SetAllPoints()
        r.bar = r:CreateTexture(nil, "BORDER")
        r.bar:SetPoint("TOPLEFT")
        r.bar:SetPoint("BOTTOMLEFT")
        r.bar:SetColorTexture(C.accent[1], C.accent[2], C.accent[3], 0.22)
        r.box = CreateFrame("Frame", nil, r)
        r.box:SetSize(12, 12)
        r.box:SetPoint("LEFT", 8, 0)
        Kit.Border(r.box, C.border)
        r.tick = Kit.Tex(r.box, "ARTWORK", C.accent)
        r.tick:SetPoint("TOPLEFT", 3, -3)
        r.tick:SetPoint("BOTTOMRIGHT", -3, 3)
        r.count = Kit.Text(r, 11, C.dim, { justify = "RIGHT" })
        r.count:SetPoint("RIGHT", -8, 0)
        r.count:SetWidth(80)
        r.text = Kit.Text(r, 12, C.text)
        r.text:SetPoint("LEFT", r.box, "RIGHT", 8, 0)
        r.text:SetPoint("RIGHT", r.count, "LEFT", -6, 0)
        r.text:SetWordWrap(false)
        r:SetScript("OnClick", function(self)
            if not self.pickable then return end
            local p = Pl:Get(view.pollId)
            view.pollPick = view.pollPick or {}
            if p and p.multi then view.pollPick[self.i] = not view.pollPick[self.i] or nil
            else view.pollPick = { [self.i] = true } end
            UI:Refresh()
        end)
        r.i = i
        pdRows[i] = r
    end
    local pdSend = Kit.Button(pd, "Send my answer", 130, 24, "primary")
    local pdClose = Kit.Button(pd, "Close the poll", 110, 24, "ghost")
    local pdDelete = Kit.Button(pd, "Delete", 70, 24, "flat")
    local pdWhoHead = Kit.Text(pd, 10, C.faint)
    local pdWhoR = Kit.Panel(pd, C.bg, C.border)
    pdWhoR:SetPoint("TOPLEFT", pdWhoHead, "BOTTOMLEFT", 0, -4)
    pdWhoR:SetPoint("RIGHT", pd, "RIGHT", 0, 0)
    pdWhoR:SetHeight(20 * 6 + 4)
    local pdWho = Kit.List(pdWhoR, 20, function(row)
        row.text = Kit.Text(row, 11, C.text)
        row.text:SetPoint("LEFT", 8, 0)
        row.text:SetPoint("RIGHT", -8, 0)
        row.text:SetWordWrap(false)
    end, function(row, e) row.text:SetText(e.text) end)
    pdWho:SetPoint("TOPLEFT", 2, -2)
    pdWho:SetPoint("BOTTOMRIGHT", -2, 2)
    pdSend:SetScript("OnClick", function()
        local list = {}
        for i in pairs(view.pollPick or {}) do list[#list + 1] = i end
        local ok, why = Pl:Vote(view.pollId, list)
        if not ok then GW.Print(why) end
        view.pollPick = {}
        UI:Refresh()
    end)
    pdClose:SetScript("OnClick", function() Pl:Close(view.pollId); UI:Refresh() end)
    pdDelete:SetScript("OnClick", function()
        if view.pollDeleteSure ~= view.pollId then
            view.pollDeleteSure = view.pollId
            pdDelete:SetLabel("Sure? Click again")
            pdDelete:SetWidth(130)
            return
        end
        Pl:Delete(view.pollId)
        view.pollId, view.pollDeleteSure = nil, nil
        UI:Refresh()
    end)

    local pfScroll, pf = scrollArea(plHead)
    pf:SetHeight(340)
    local pfQLabel = label(pf, "Question", 12)
    pfQLabel:SetPoint("TOPLEFT", 0, 0)
    local pfQ = box(pf, 300, 24, { max = Pl.MAX_Q, placeholder = "Which night should we raid?" })
    pfQ:SetPoint("TOPLEFT", pfQLabel, "BOTTOMLEFT", 0, -6)
    pfQ:SetPoint("RIGHT", pf, "RIGHT", 0, 0)
    local pfALabel = label(pf, "Answers (at least two)", 12)
    pfALabel:SetPoint("TOPLEFT", pfQ, "BOTTOMLEFT", 0, -10)
    local pfA = {}
    for i = 1, Pl.MAX_OPTS do
        local b = box(pf, 150, 22, { max = Pl.MAX_OPT, placeholder = "answer " .. i })
        local col, rowN = (i - 1) % 2, math.floor((i - 1) / 2)
        if col == 0 then
            b:SetPoint("TOPLEFT", pfALabel, "BOTTOMLEFT", 0, -6 - rowN * 26)
            b:SetPoint("RIGHT", pf, "CENTER", -4, 0)
        else
            b:SetPoint("TOPLEFT", pfA[i - 1], "TOPRIGHT", 8, 0)
            b:SetPoint("RIGHT", pf, "RIGHT", 0, 0)
        end
        pfA[i] = b
    end
    local pfMulti = Kit.Check(pf, "Members may pick several answers", function() end)
    pfMulti:SetPoint("TOPLEFT", pfA[Pl.MAX_OPTS - 1], "BOTTOMLEFT", 0, -10)
    local pfAnon = Kit.Check(pf, "Hide who answered what", function() end)
    pfAnon:SetPoint("TOPLEFT", pfMulti, "BOTTOMLEFT", 0, -6)
    local pfDaysLabel = label(pf, "Closes after", 12)
    pfDaysLabel:SetPoint("TOPLEFT", pfAnon, "BOTTOMLEFT", 0, -12)
    view.pollDays = view.pollDays or "3"
    local pfDays = Kit.Segmented(pf, { { "1", "1 day" }, { "3", "3 days" }, { "7", "1 week" }, { "14", "2 weeks" }, { "0", "Never" } },
        function(id) view.pollDays = id end, 22)
    pfDays:SetPoint("LEFT", pfDaysLabel, "RIGHT", 10, 0)
    local pfMake = Kit.Button(pf, "Make the poll", 120, 24, "primary")
    pfMake:SetPoint("TOPLEFT", pfDaysLabel, "BOTTOMLEFT", 0, -14)
    local pfCancel = Kit.Button(pf, "Cancel", 70, 24, "ghost")
    pfCancel:SetPoint("LEFT", pfMake, "RIGHT", 8, 0)
    local pfErr = Kit.Text(pf, 11, C.bad)
    pfErr:SetPoint("LEFT", pfCancel, "RIGHT", 10, 0)
    local function clearForm()
        pfQ:SetText(""); for _, b in ipairs(pfA) do b:SetText("") end
        pfMulti:SetChecked(false); pfAnon:SetChecked(false); pfErr:SetText("")
    end
    pfCancel:SetScript("OnClick", function() view.pollNew = nil; clearForm(); UI:Refresh() end)
    pfMake:SetScript("OnClick", function()
        local answers = {}
        for _, b in ipairs(pfA) do answers[#answers + 1] = b:GetText() end
        local ok, res = Pl:Create(pfQ:GetText(), answers, { multi = pfMulti.checked, anon = pfAnon.checked, days = tonumber(view.pollDays) })
        if not ok then pfErr:SetText(res or ""); return end
        clearForm()
        view.pollNew, view.pollId = nil, res
        UI:Refresh()
    end)

    local function daysLeft(t)
        local s = t - GW.Now()
        if s <= 0 then return "now" end
        if s < 3600 then return math.ceil(s / 60) .. " min" end
        if s < 86400 then return math.floor(s / 3600) .. " h" end
        return math.floor(s / 86400) .. " d"
    end

    local function refreshPoll()
        local p = view.pollId and Pl:Get(view.pollId)
        if not (p and p.q) then pdScroll:Hide(); return end
        pdScroll:Show()
        if view.pollShownId ~= p.id then view.pollShownId = p.id; pdScroll:SetVerticalScroll(0) end
        local off = Pl:AmOfficer()
        local open, mine = Pl:IsOpen(p), Pl:MyVote(p)
        local showRes = Pl:CanSeeResults(p)
        local counts, total = Pl:Results(p)
        pdQ:SetText(p.q)
        local by = GW.Roster:Get(p.by)
        local meta = { "by " .. (by and by.name or p.by) .. ", " .. GW.Ago(p.at) }
        if p.closed then meta[#meta + 1] = "closed"
        elseif p.closes then meta[#meta + 1] = open and ("closes in " .. daysLeft(p.closes)) or "closed" end
        if p.multi then meta[#meta + 1] = "several answers allowed" end
        if p.anon then meta[#meta + 1] = "who answered what is hidden" end
        meta[#meta + 1] = total .. (total == 1 and " answer" or " answers")
        pdMeta:SetText(table.concat(meta, "  ·  "))
        local mineSet = {}
        for _, i in ipairs(mine or {}) do mineSet[i] = true end
        local pickable = open and not mine
        local w = pd:GetWidth() or 300
        local last
        for i, r in ipairs(pdRows) do
            local o = p.opts[i]
            if o then
                r:Show()
                r.pickable = pickable
                r.text:SetText(o)
                local picked = (pickable and view.pollPick and view.pollPick[i]) or mineSet[i]
                r.tick:SetShown(picked and true or false)
                r.box:SetShown(pickable or mine ~= nil)
                if showRes then
                    local n = counts[i] or 0
                    local pct = total > 0 and math.floor(n * 100 / total + 0.5) or 0
                    r.count:SetText(n .. "  (" .. pct .. "%)")
                    r.bar:SetShown(n > 0)
                    r.bar:SetWidth(math.max(1, w * (total > 0 and n / total or 0)))
                else
                    r.count:SetText(""); r.bar:Hide()
                end
                last = r
            else
                r:Hide()
            end
        end
        pdSend:ClearAllPoints()
        pdSend:SetPoint("TOPLEFT", last, "BOTTOMLEFT", 0, -10)
        pdSend:SetShown(pickable)
        local any = false
        for _ in pairs(view.pollPick or {}) do any = true end
        pdSend:SetEnabled(any)
        pdClose:ClearAllPoints()
        pdClose:SetPoint("TOPLEFT", last, "BOTTOMLEFT", pickable and 138 or 0, -10)
        pdClose:SetShown(off and open)
        pdDelete:ClearAllPoints()
        pdDelete:SetPoint("LEFT", (off and open) and pdClose or (pickable and pdSend or pdClose), "RIGHT", 8, 0)
        if not ((off and open) or pickable) then pdDelete:ClearAllPoints(); pdDelete:SetPoint("TOPLEFT", last, "BOTTOMLEFT", 0, -10) end
        pdDelete:SetShown(off)
        if view.pollDeleteSure ~= p.id then pdDelete:SetLabel("Delete"); pdDelete:SetWidth(70) end
        local rows = {}
        local showPicks = (not p.anon) or off
        if showRes then
            local list = {}
            for _, v in pairs(Pl:Counted(p)) do list[#list + 1] = v end
            table.sort(list, function(a, b) return (a.voter or "") < (b.voter or "") end)
            for _, v in ipairs(list) do
                local m = GW.Roster:Get(v.voter)
                local n = m and ("|cff" .. GW.ClassHex(m.class) .. m.name .. "|r") or v.voter
                if showPicks then
                    local picks = {}
                    for _, i in ipairs(v.c) do picks[#picks + 1] = p.opts[i] or ("#" .. i) end
                    n = n .. "  |cff" .. Kit.Hex(C.dim) .. table.concat(picks, ", ") .. "|r"
                end
                rows[#rows + 1] = { text = n }
            end
        end
        local whoHead
        if not showRes then whoHead = "Results show once you answer."
        elseif #rows == 0 then whoHead = "Nobody has answered yet."
        else
            whoHead = "Who answered (" .. #rows .. ")"
            if p.anon and off then whoHead = whoHead .. "  ·  answers hidden from members, shown to poll makers"
            elseif p.anon then whoHead = whoHead .. "  ·  what each picked is hidden" end
        end
        pdWhoHead:ClearAllPoints()
        pdWhoHead:SetPoint("TOPLEFT", last, "BOTTOMLEFT", 0, -44)
        pdWhoHead:SetText(whoHead)
        pdWhoR:SetShown(#rows > 0)
        pdWho:SetData(rows, true)
        C_Timer.After(0, function()
            local top = pd:GetTop()
            if not top then return end
            local lowest = pdWhoR:IsShown() and pdWhoR or pdWhoHead
            pd:SetHeight(math.max(60, top - (lowest:GetBottom() or top) + 8))
        end)
    end

    function refreshNews()
        heading:SetText("News")
        local waiting = Pl:Waiting()
        count:SetText(waiting > 0 and ("|cff" .. Kit.Hex(C.accent) .. waiting .. (waiting == 1 and " poll waits" or " polls wait") .. " for your answer|r") or "")
        local motd = GetGuildRosterMOTD and GetGuildRosterMOTD() or ""
        local canMotd = CanEditMOTD and CanEditMOTD()
        if not canMotd then view.motdEditing = nil end
        motdEdit:SetShown(canMotd and not view.motdEditing)
        motdBox:SetShown(view.motdEditing and true or false)
        motdPost:SetShown(view.motdEditing and true or false)
        motdCancel:SetShown(view.motdEditing and true or false)
        motdText:SetShown(not view.motdEditing)
        motdText:SetText(motd ~= "" and motd or ("|cff" .. Kit.Hex(C.faint) .. "No message of the day.|r"))
        local info = GetGuildInfoText and GetGuildInfoText() or ""
        infoText:ClearAllPoints()
        infoText:SetPoint("TOPLEFT", motdR, "TOPLEFT", 10, view.motdEditing and -40 or -(14 + math.min(3, math.ceil((motdText:GetStringHeight() or 14) / 14)) * 14))
        infoText:SetPoint("BOTTOMRIGHT", motdR, "BOTTOMRIGHT", -10, 6)
        infoText:SetText(info)
        infoText:SetShown(info ~= "")
        wipe(todayNames)
        local bds = {}
        for _, k in ipairs(GW.Roster.keys) do
            local bd = P():BirthdayOf(k)
            local d = bd and P().DaysUntil(bd)
            if d and d <= 30 then
                local m = GW.Roster:Get(k)
                bds[#bds + 1] = { k = k, d = d, bd = bd, m = m }
                if d == 0 then todayNames[#todayNames + 1] = m and m.name or k end
            end
        end
        table.sort(bds, function(a, b) if a.d ~= b.d then return a.d < b.d end return (a.k or "") < (b.k or "") end)
        bdWish:SetShown(#todayNames > 0)
        bdList:SetData(bds, true)
        newsletter:Refresh()
        local list = Pl:List()
        if not view.pollId and list[1] then view.pollId = list[1].id end
        plList:SetData(list, true)
        plNew:SetShown(Pl:AmOfficer() and not view.pollNew)
        if view.pollNew and not Pl:AmOfficer() then view.pollNew = nil end
        pfScroll:SetShown(view.pollNew and true or false)
        plR:SetShown(not view.pollNew)
        if view.pollNew then
            pdScroll:Hide()
            pfDays:Select(view.pollDays)
        else
            refreshPoll()
        end
        local badge = waiting + (newsletter:Unread() and 1 or 0)
        modes:SetLabel("news", badge > 0 and ("News (" .. badge .. ")") or "News")
    end
    end
    local refreshRecruit, refreshWelcome
    do
    local SIDE_W = 360
    local function boxes(p, leftTitle, rightTitle)
        local lh = Kit.Heading(p, leftTitle)
        lh:SetPoint("TOPLEFT", p, "TOPLEFT", 18, -6)
        local rh = Kit.Heading(p, rightTitle)
        rh:SetPoint("TOPLEFT", p, "TOPRIGHT", -(18 + SIDE_W), -6)
        local L = Kit.Panel(p, C.panel, C.border)
        L:SetPoint("TOPLEFT", lh, "BOTTOMLEFT", 0, -6)
        L:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -(18 + SIDE_W + 16), 8)
        local R = Kit.Panel(p, C.panel, C.border)
        R:SetPoint("TOPLEFT", rh, "BOTTOMLEFT", 0, -6)
        R:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -18, 8)
        return L, R
    end
    local function lineList(p, getLines, canEdit, setLines, editKey, decorate)
        local list = Kit.List(p, 24, function(row)
            row.text = Kit.Text(row, 11, C.text)
            row.text:SetPoint("LEFT", 8, 0)
            row.text:SetPoint("RIGHT", -30, 0)
            row.text:SetWordWrap(false)
            row.del = CreateFrame("Button", nil, row)
            row.del:SetSize(20, 20)
            row.del:SetPoint("RIGHT", -6, 0)
            row.del.t = Kit.Text(row.del, 14, C.dim, { justify = "CENTER" })
            row.del.t:SetAllPoints()
            row.del.t:SetText("×")
            row.del:SetScript("OnEnter", function(self) Kit.Color(self.t, C.bad) end)
            row.del:SetScript("OnLeave", function(self) Kit.Color(self.t, C.dim) end)
            row.del:SetScript("OnClick", function(self)
                local l = GW.CopyList(getLines())
                table.remove(l, self.idx)
                view[editKey] = nil
                setLines(l)
            end)
        end, function(row, item)
            row.text:SetText((decorate and decorate(item) or "") .. item.text)
            Kit.Color(row.text, view[editKey] == item.i and C.accent or C.text)
            row.del.idx = item.i
            row.del:SetShown(canEdit())
            row.tip = item.text
        end)
        return list
    end

    local draft
    local function d() return draft or { ad = N():Get("ad"), ads = GW.CopyList(N():GuildAds()), channels = GW.CopyList(N():Get("channels")), every = N():Get("every"),
        wOn = N():Get("wOn"), welcomes = GW.CopyList(N():Get("welcomes")), leave = N():Get("leave") } end
    local function edit(fn) draft = d(); fn(draft); UI:Refresh() end
    local function saveDraft()
        if not draft then return end
        local ok, why = N():Set(draft)
        if ok then draft = nil else GW.Print(why) end
        UI:Refresh()
    end
    local function status(parts)
        local at, by = N():SetAt()
        if at then parts[#parts + 1] = "Last saved " .. GW.Ago(at) .. (by and (" by " .. (GW.Roster:Get(by) and GW.Roster:Get(by).name or by)) or "") .. "." end
        return table.concat(parts, "  ")
    end

    local rec = panel("recruit")
    local rL, rR = boxes(rec, "Recruitment ads", "Posting")
    view.tour.ads, view.tour.posting = rL, rR
    view.rList = view.rList or "guild"
    local rWhich = Kit.Segmented(rL, { { "guild", "Guild's ads" }, { "mine", "My ads" } }, function(id)
        view.rList = id; view.rEdit = nil; UI:Refresh()
    end, 22)
    rWhich:SetPoint("TOPLEFT", 12, -10)
    local rHint = Kit.Text(rL, 10, C.faint, { wrap = true })
    rHint:SetPoint("TOPLEFT", rWhich, "BOTTOMLEFT", 0, -6)
    rHint:SetPoint("RIGHT", -12, 0)
    rHint:SetText("The guild's ads are kept by officers and shared with everyone; yours are only yours. Each post takes the next ad in turn. Click an ad to change it.")
    local function rLines() return view.rList == "mine" and N():MyAds() or d().ads end
    local function rCanEdit() return view.rList == "mine" or amOfficer() end
    local function rSetLines(l)
        if view.rList == "mine" then N():SetMyAds(l); UI:Refresh()
        else edit(function(v) v.ads = l; v.ad = l[1] or "" end) end
    end
    local adList = lineList(rL, rLines, rCanEdit, rSetLines, "rEdit", function(item)
        return item.text == N():NextAd() and ("|cff" .. Kit.Hex(C.accent) .. "next ›|r  ") or ""
    end)
    adList:SetPoint("TOPLEFT", rHint, "BOTTOMLEFT", -6, -6)
    adList:SetPoint("BOTTOMRIGHT", rL, "BOTTOMRIGHT", -6, 58)
    adList:SetEmptyText("No ads yet.", "Write one below.")
    local adBox = box(rL, 300, 24, { max = 255, placeholder = "<This Is Fine> is recruiting! Raids Tue/Thu..." })
    local adAdd = Kit.Button(rL, "Add", 74, 24, "ghost")
    adAdd:SetPoint("BOTTOMRIGHT", rL, "BOTTOMRIGHT", -12, 26)
    adBox:SetPoint("BOTTOMLEFT", rL, "BOTTOMLEFT", 12, 26)
    adBox:SetPoint("RIGHT", adAdd, "LEFT", -6, 0)
    local adLen = Kit.Text(rL, 10, C.faint)
    adLen:SetPoint("TOPRIGHT", adBox, "BOTTOMRIGHT", 0, -3)
    adBox.edit:HookScript("OnTextChanged", function(self) adLen:SetText(#(self:GetText() or "") .. " / 255") end)
    adList.onClick = function(item)
        if not rCanEdit() then return end
        view.rEdit = item.i
        adBox:SetText(item.text)
        adBox.edit:SetFocus()
        UI:Refresh()
    end
    local function commitAd()
        local text = strtrim(adBox:GetText())
        if text == "" then return end
        local l = GW.CopyList(rLines())
        if view.rEdit and l[view.rEdit] then l[view.rEdit] = text
        else
            local max = view.rList == "mine" and GW.Notices.MAX_MINE or GW.Notices.MAX_ADS
            if #l >= max then GW.Print("that list is full (" .. max .. " ads)."); return end
            l[#l + 1] = text
        end
        view.rEdit = nil
        adBox:SetText("")
        adBox.edit:ClearFocus()
        rSetLines(l)
    end
    adAdd:SetScript("OnClick", commitAd)
    adBox.edit:SetScript("OnEnterPressed", commitAd)
    adBox.edit:HookScript("OnEscapePressed", function() view.rEdit = nil; adBox:SetText(""); UI:Refresh() end)

    local rUseLabel = label(rR, "When I post, use", 12)
    rUseLabel:SetPoint("TOPLEFT", 12, -12)
    local rUse = Kit.Segmented(rR, { { "guild", "Guild's" }, { "mine", "Mine" }, { "both", "Both" } }, function(id)
        GW.settings.adMode = id; GW.settings.adNext = 1; UI:Refresh()
    end, 22)
    rUse:SetPoint("TOPLEFT", rUseLabel, "BOTTOMLEFT", 0, -6)
    local chLabel = label(rR, "Channels", 12)
    chLabel:SetPoint("TOPLEFT", rUse, "BOTTOMLEFT", 0, -16)
    local chips = CreateFrame("Frame", nil, rR)
    chips:SetPoint("TOPLEFT", chLabel, "BOTTOMLEFT", 0, -6)
    chips:SetPoint("RIGHT", rR, "RIGHT", -12, 0)
    chips:SetHeight(24)
    chips.buttons = {}
    local chBox = box(rR, 170, 24, { max = 40, placeholder = "add a channel by name" })
    chBox:SetPoint("TOPLEFT", chips, "BOTTOMLEFT", 0, -8)
    local chAdd = Kit.Button(rR, "Add", 50, 24, "ghost")
    chAdd:SetPoint("LEFT", chBox, "RIGHT", 6, 0)
    local function addChannel(name)
        name = strtrim(name or "")
        if name == "" then return end
        edit(function(v)
            for _, c in ipairs(v.channels) do if c:lower() == name:lower() then return end end
            v.channels[#v.channels + 1] = name
        end)
    end
    chAdd:SetScript("OnClick", function() addChannel(chBox:GetText()); chBox:SetText("") end)
    chBox.edit:SetScript("OnEnterPressed", function(self) addChannel(chBox:GetText()); chBox:SetText(""); self:ClearFocus() end)
    local presets = {}
    for i, name in ipairs(GW.Notices.PRESETS) do
        local b = Kit.Button(rR, "+ " .. name, nil, 22, "flat")
        if i == 1 then b:SetPoint("TOPLEFT", chBox, "BOTTOMLEFT", 0, -6)
        else b:SetPoint("LEFT", presets[i - 1], "RIGHT", 6, 0) end
        b:SetScript("OnClick", function() addChannel(name) end)
        presets[i] = b
    end
    local joinedText = Kit.Text(rR, 10, C.faint, { wrap = true })
    joinedText:SetPoint("TOPLEFT", presets[1] or chBox, "BOTTOMLEFT", 0, -6)
    joinedText:SetPoint("RIGHT", rR, "RIGHT", -12, 0)
    local evLabel = label(rR, "Remind every", 12)
    evLabel:SetPoint("TOPLEFT", joinedText, "BOTTOMLEFT", 0, -16)
    local minus = Kit.Button(rR, "-", 24, 22, "ghost")
    minus:SetPoint("LEFT", evLabel, "RIGHT", 12, 0)
    local evVal = Kit.Text(rR, 12, C.text, { justify = "CENTER" })
    evVal:SetPoint("LEFT", minus, "RIGHT", 4, 0)
    evVal:SetWidth(64)
    local plus = Kit.Button(rR, "+", 24, 22, "ghost")
    plus:SetPoint("LEFT", evVal, "RIGHT", 4, 0)
    minus:SetScript("OnClick", function() edit(function(v) v.every = math.max(GW.Notices.MIN_EVERY, v.every - 5) end) end)
    plus:SetScript("OnClick", function() edit(function(v) v.every = math.min(GW.Notices.MAX_EVERY, v.every + 5) end) end)
    local postNow = Kit.Button(rR, "Post the ad now", 150, 26, "ghost")
    postNow:SetPoint("TOPLEFT", evLabel, "BOTTOMLEFT", 0, -16)
    local lastPost = Kit.Text(rR, 10, C.faint)
    lastPost:SetPoint("LEFT", postNow, "RIGHT", 10, 0)
    GW.GuildActions:AttachSecure(postNow, "say", function() return (N():AdLines()) end, function() N():AdPosted() end)
    local rStatus = Kit.Text(rR, 10, C.dim, { wrap = true })
    rStatus:SetPoint("BOTTOMLEFT", rR, "BOTTOMLEFT", 12, 10)
    rStatus:SetPoint("RIGHT", rR, "RIGHT", -12, 0)
    local rSave = Kit.Button(rR, "Save for the guild", 140, 26, "primary")
    rSave:SetPoint("BOTTOMLEFT", rStatus, "TOPLEFT", 0, 8)
    local rUndo = Kit.Button(rR, "Undo changes", 110, 26, "ghost")
    rUndo:SetPoint("LEFT", rSave, "RIGHT", 8, 0)
    rSave:SetScript("OnClick", saveDraft)
    rUndo:SetScript("OnClick", function() draft = nil; UI:Refresh() end)

    function refreshRecruit()
        heading:SetText("Recruitment")
        local v, off = d(), amOfficer()
        count:SetText(off and "" or "officers set this up")
        rWhich:Select(view.rList)
        rWhich:SetLabel("guild", "Guild's ads (" .. #v.ads .. ")")
        rWhich:SetLabel("mine", "My ads (" .. #N():MyAds() .. ")")
        rUse:Select(N():AdMode())
        local items = {}
        for i, text in ipairs(rLines()) do items[#items + 1] = { i = i, text = text } end
        adList:SetData(items, true)
        local canAd = rCanEdit()
        adBox:SetShown(canAd); adAdd:SetShown(canAd); adLen:SetShown(canAd)
        adAdd:SetLabel(view.rEdit and "Update" or "Add")
        for _, b in ipairs(chips.buttons) do b:Hide() end
        local x = 0
        for i, name in ipairs(v.channels) do
            local b = chips.buttons[i]
            if not b then
                b = Kit.Button(chips, "", nil, 22, "ghost")
                chips.buttons[i] = b
            end
            local id = GW.Notices.ChannelId(name)
            b:SetLabel(name .. (id > 0 and "" or "  (not joined)") .. (off and "   ×" or ""))
            b:SetWidth(math.ceil(b.label:GetStringWidth()) + 20)
            b:ClearAllPoints()
            b:SetPoint("LEFT", x, 0)
            b.tip = off and "Click to take this channel off the list." or nil
            b:SetScript("OnClick", function()
                if not off then return end
                edit(function(dv) table.remove(dv.channels, i) end)
            end)
            b:Show()
            x = x + b:GetWidth() + 6
        end
        if #v.channels == 0 then
            chips.empty = chips.empty or Kit.Text(chips, 11, C.faint)
            chips.empty:SetPoint("LEFT")
            chips.empty:SetText("No channels yet.")
            chips.empty:Show()
        elseif chips.empty then chips.empty:Hide() end
        for _, w in ipairs({ chBox, chAdd, minus, plus, rSave, rUndo }) do w:SetShown(off) end
        for _, b in ipairs(presets) do b:SetShown(off) end
        local joined = {}
        for _, ch in ipairs(GW.Notices.Joined()) do joined[#joined + 1] = ch.id .. ". " .. ch.name end
        joinedText:SetText("You are in: " .. (#joined > 0 and table.concat(joined, ",  ") or "no channels"))
        evVal:SetText(v.every .. " min")
        rSave:SetEnabled(draft ~= nil)
        rUndo:SetEnabled(draft ~= nil)
        postNow:SetEnabled(#N():AdPool() > 0)
        lastPost:SetText(GW.settings.lastAdAt and ("you posted " .. GW.Ago(GW.settings.lastAdAt)) or "")
        local parts = {}
        if draft then parts[#parts + 1] = "|cff" .. Kit.Hex(C.warn) .. "Unsaved changes.|r" end
        if off and not GW.settings.recruitRemind then parts[#parts + 1] = "Reminders are off for you (Profile)." end
        rStatus:SetText(status(parts))
    end

    local wel = panel("welcome")
    local wL, wR = boxes(wel, "Welcome lines", "Welcomes")
    view.tour.welLines, view.tour.welcomes = wL, wR
    view.wList = view.wList or "guild"
    local which = Kit.Segmented(wL, { { "guild", "Guild's lines" }, { "mine", "My lines" } }, function(id)
        view.wList = id; view.wEdit = nil; UI:Refresh()
    end, 22)
    which:SetPoint("TOPLEFT", 12, -10)
    local wLHint = Kit.Text(wL, 10, C.faint, { wrap = true })
    wLHint:SetPoint("TOPLEFT", which, "BOTTOMLEFT", 0, -6)
    wLHint:SetPoint("RIGHT", -12, 0)
    wLHint:SetText("A line is picked at random for each welcome; {name} and {guild} are filled in. Click a line to change it.")
    local function wLines()
        if view.wList == "mine" then return N():MyWelcomes() end
        return d().welcomes
    end
    local function canEdit() return view.wList == "mine" or amOfficer() end
    local function setLines(l)
        if view.wList == "mine" then N():SetMyWelcomes(l); UI:Refresh()
        else edit(function(v) v.welcomes = l end) end
    end
    local lines = lineList(wL, wLines, canEdit, setLines, "wEdit")
    lines:SetPoint("TOPLEFT", wLHint, "BOTTOMLEFT", -6, -6)
    lines:SetPoint("BOTTOMRIGHT", wL, "BOTTOMRIGHT", -6, 46)
    lines:SetEmptyText("No lines yet.", "Write one below.")
    local lineBox = box(wL, 300, 24, { max = GW.Notices.MAX_LINE, placeholder = "Welcome to {guild}, {name}! Ask in /g if you need anything." })
    local addLine = Kit.Button(wL, "Add", 74, 24, "ghost")
    addLine:SetPoint("BOTTOMRIGHT", wL, "BOTTOMRIGHT", -12, 14)
    lineBox:SetPoint("BOTTOMLEFT", wL, "BOTTOMLEFT", 12, 14)
    lineBox:SetPoint("RIGHT", addLine, "LEFT", -6, 0)
    lines.onClick = function(item)
        if not canEdit() then return end
        view.wEdit = item.i
        lineBox:SetText(item.text)
        lineBox.edit:SetFocus()
        UI:Refresh()
    end
    local function commitLine()
        local text = strtrim(lineBox:GetText())
        if text == "" then return end
        local l = GW.CopyList(wLines())
        if view.wEdit and l[view.wEdit] then l[view.wEdit] = text
        else
            local max = view.wList == "mine" and GW.Notices.MAX_MINE or GW.Notices.MAX_WELCOMES
            if #l >= max then GW.Print("that list is full (" .. max .. " lines)."); return end
            l[#l + 1] = text
        end
        view.wEdit = nil
        lineBox:SetText("")
        lineBox.edit:ClearFocus()
        setLines(l)
    end
    addLine:SetScript("OnClick", commitLine)
    lineBox.edit:SetScript("OnEnterPressed", commitLine)
    lineBox.edit:HookScript("OnEscapePressed", function() view.wEdit = nil; lineBox:SetText(""); UI:Refresh() end)

    local wOn = Kit.Check(wR, "Welcome new members (the guild's switch)", function(on) edit(function(v) v.wOn = on end) end)
    wOn:SetPoint("TOPLEFT", 12, -12)
    local wHint = Kit.Text(wR, 10, C.faint, { wrap = true })
    wHint:SetPoint("TOPLEFT", wOn, "BOTTOMLEFT", 0, -4)
    wHint:SetPoint("RIGHT", wR, "RIGHT", -12, 0)
    wHint:SetText("When someone joins, officers online get a popup with a welcome to send (the game needs the click).")
    local useLabel = label(wR, "When I welcome, use", 12)
    useLabel:SetPoint("TOPLEFT", wHint, "BOTTOMLEFT", 0, -16)
    local useMode = Kit.Segmented(wR, { { "guild", "The guild's" }, { "mine", "Mine" }, { "both", "Both" } }, function(id)
        GW.settings.welcomeMode = id; UI:Refresh()
    end, 22)
    useMode:SetPoint("TOPLEFT", useLabel, "BOTTOMLEFT", 0, -6)
    local helps = Kit.Check(wR, "Show me the welcome popup (officers)", function(on) GW.settings.welcomeHelp = on end)
    helps:SetPoint("TOPLEFT", useMode, "BOTTOMLEFT", 0, -14)
    local lvLabel = label(wR, "Who hears when someone leaves", 12)
    lvLabel:SetPoint("TOPLEFT", helps, "BOTTOMLEFT", 0, -16)
    local leave = Kit.Segmented(wR, { { "off", "Nobody" }, { "officers", "Officers" }, { "all", "Everyone" } }, function(id)
        edit(function(v) v.leave = id end)
    end, 22)
    leave:SetPoint("TOPLEFT", lvLabel, "BOTTOMLEFT", 0, -6)
    local wStatus = Kit.Text(wR, 10, C.dim, { wrap = true })
    wStatus:SetPoint("BOTTOMLEFT", wR, "BOTTOMLEFT", 12, 10)
    wStatus:SetPoint("RIGHT", wR, "RIGHT", -12, 0)
    local wSave = Kit.Button(wR, "Save for the guild", 140, 26, "primary")
    wSave:SetPoint("BOTTOMLEFT", wStatus, "TOPLEFT", 0, 8)
    local wUndo = Kit.Button(wR, "Undo changes", 110, 26, "ghost")
    wUndo:SetPoint("LEFT", wSave, "RIGHT", 8, 0)
    wSave:SetScript("OnClick", saveDraft)
    wUndo:SetScript("OnClick", function() draft = nil; view.wEdit = nil; UI:Refresh() end)

    function refreshWelcome()
        heading:SetText("Welcomes")
        local v, off = d(), amOfficer()
        count:SetText(off and "" or "officers set up the guild's lines")
        wOn:SetChecked(v.wOn)
        wOn:EnableMouse(off)
        which:Select(view.wList)
        which:SetLabel("guild", "Guild's lines (" .. #v.welcomes .. ")")
        which:SetLabel("mine", "My lines (" .. #N():MyWelcomes() .. ")")
        local items = {}
        for i, text in ipairs(wLines()) do items[#items + 1] = { i = i, text = text } end
        lines:SetData(items, true)
        local editable = canEdit()
        lineBox:SetShown(editable); addLine:SetShown(editable)
        addLine:SetLabel(view.wEdit and "Update" or "Add")
        useMode:Select(N():WelcomeMode())
        helps:SetChecked(N():HelpsWelcome())
        helps:SetShown(off)
        leave:Select(v.leave)
        for _, b in ipairs(leave.buttons) do b:EnableMouse(off) end
        wSave:SetShown(off); wUndo:SetShown(off)
        wSave:SetEnabled(draft ~= nil); wUndo:SetEnabled(draft ~= nil)
        local parts = {}
        if draft then parts[#parts + 1] = "|cff" .. Kit.Hex(C.warn) .. "Unsaved changes.|r" end
        if not v.wOn then parts[#parts + 1] = "Welcomes are off for the guild." end
        if N():WelcomeMode() == "mine" and #N():MyWelcomes() == 0 then parts[#parts + 1] = "You have no lines: the guild's are used." end
        wStatus:SetText(status(parts))
    end
    end
    local OFFICER_MODES = { recruit = true, welcome = true }
    function view:SearchHint()
        if self.mode == "roster" then return "Search the roster: name, class, spec, level..." end
    end
    local statsPanel = panel("stats")
    local stats = UI.BuildGuildStats and UI.BuildGuildStats(statsPanel, function(label, set)
        view.only = { label = label, set = set }
        view.mode = "roster"
        UI:Refresh()
    end)
    if stats and stats.tour then
        for k, f in pairs(stats.tour) do view.tour["stats_" .. k] = f end
        view.tour.stats_graphs = function()
            local t = stats.tour
            if not t.box then
                t.box = CreateFrame("Frame", nil, statsPanel)
                t.box:SetPoint("TOPLEFT", t.sum, "TOPLEFT")
                t.box:SetPoint("BOTTOMRIGHT", t.grid, "BOTTOMRIGHT")
            end
            return t.box
        end
    end

    function view:Refresh(state)
        local off = amOfficer() and true or false
        for id in pairs(OFFICER_MODES) do modes:SetItemShown(id, off) end
        if OFFICER_MODES[self.mode] and not off then self.mode = "roster" end
        modes:Select(self.mode)
        for id, f in pairs(panels) do f:SetShown(id == self.mode) end
        if self.mode == "roster" then refreshRoster(state)
        elseif self.mode == "stats" then
            heading:SetText("Stats")
            count:SetText(stats and stats:Refresh() or "")
        elseif self.mode == "news" then refreshNews()
        elseif self.mode == "chat" then refreshChat()
        elseif self.mode == "profile" then refreshProfile()
        elseif self.mode == "recruit" then refreshRecruit()
        elseif self.mode == "welcome" then refreshWelcome() end
    end

    function view:Focus(arg)
        if type(arg) == "table" and arg.mode then
            self.mode = arg.mode
            if arg.mode == "chat" then GW.Chat:Watch(self.chatKind, true) end
        end
    end

    function view:OnShow()
        if self.mode == "chat" then GW.Chat:Watch(self.chatKind, true) end
    end
    local oldSelect = modes.Select
    function modes:Select(id, user)
        if user and id == "chat" then GW.Chat:Watch(view.chatKind, true) end
        oldSelect(self, id, user)
    end
    return view
end

UI:RegisterView("guild", { label = "Guild", order = 1, build = build, wide = true })
