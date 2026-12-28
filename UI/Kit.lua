local _, ns = ...
local GW = ns.GW

local Kit = {}
GW.Kit = Kit

Kit.C = {
    bg      = { 0.047, 0.051, 0.063, 0.97 },
    panel   = { 0.082, 0.090, 0.110, 1 },
    panel2  = { 0.110, 0.120, 0.150, 1 },
    raised  = { 0.140, 0.152, 0.188, 1 },
    border  = { 0.220, 0.235, 0.290, 1 },
    line    = { 1, 1, 1, 0.06 },
    accent  = { 1.00, 0.76, 0.30, 1 },
    accent2 = { 0.96, 0.55, 0.20, 1 },
    text    = { 0.93, 0.94, 0.96, 1 },
    dim     = { 0.62, 0.65, 0.72, 1 },
    faint   = { 0.40, 0.43, 0.50, 1 },
    good    = { 0.36, 0.86, 0.47, 1 },
    warn    = { 0.98, 0.72, 0.30, 1 },
    bad     = { 0.92, 0.36, 0.32, 1 },
    hover   = { 1, 1, 1, 0.045 },
    sel     = { 1.00, 0.76, 0.30, 0.10 },
}
local C = Kit.C

Kit.FONT = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
Kit.FONT_NUM = "Fonts\\ARIALN.TTF"
Kit.WHITE = "Interface\\Buttons\\WHITE8x8"
Kit.CIRCLE = "Interface\\CharacterFrame\\TempPortraitAlphaMask"

function Kit.Hex(c) return string.format("%02x%02x%02x", c[1] * 255, c[2] * 255, c[3] * 255) end

function Kit.Color(region, c, a)
    if region.SetColorTexture then region:SetColorTexture(c[1], c[2], c[3], a or c[4] or 1)
    else region:SetTextColor(c[1], c[2], c[3], a or c[4] or 1) end
end

function Kit.Tex(parent, layer, c, a, sub)
    local t = parent:CreateTexture(nil, layer or "BACKGROUND", nil, sub)
    t:SetColorTexture(c[1], c[2], c[3], a or c[4] or 1)
    return t
end

function Kit.Gradient(tex, orient, c1, c2)
    tex:SetTexture(Kit.WHITE)
    if CreateColor then
        local ok = pcall(tex.SetGradient, tex, orient, CreateColor(c1[1], c1[2], c1[3], c1[4] or 1),
            CreateColor(c2[1], c2[2], c2[3], c2[4] or 1))
        if ok then return end
    end
    if tex.SetGradientAlpha then
        pcall(tex.SetGradientAlpha, tex, orient, c1[1], c1[2], c1[3], c1[4] or 1, c2[1], c2[2], c2[3], c2[4] or 1)
    end
end

function Kit.Border(f, c, a)
    c = c or C.border
    local t = {}
    for i, spec in ipairs({ { "TOPLEFT", "TOPRIGHT", nil, 1 }, { "BOTTOMLEFT", "BOTTOMRIGHT", nil, 1 },
                            { "TOPLEFT", "BOTTOMLEFT", 1, nil }, { "TOPRIGHT", "BOTTOMRIGHT", 1, nil } }) do
        local e = f:CreateTexture(nil, "BORDER")
        e:SetColorTexture(c[1], c[2], c[3], a or c[4] or 1)
        e:SetPoint(spec[1])
        e:SetPoint(spec[2])
        if spec[3] then e:SetWidth(spec[3]) else e:SetHeight(spec[4]) end
        t[i] = e
    end
    f.borders = t
    function f:SetBorderColor(c2, a2)
        for _, e in ipairs(self.borders) do e:SetColorTexture(c2[1], c2[2], c2[3], a2 or c2[4] or 1) end
    end
    return t
end

Kit.SCALES = { { 0.8, "80%" }, { 0.9, "90%" }, { 1, "100%" }, { 1.1, "110%" }, { 1.25, "125%" } }
local scaled = {}

function Kit.Scale()
    local s = GW.settings and tonumber(GW.settings.uiScale)
    for _, x in ipairs(Kit.SCALES) do if x[1] == s then return s end end
    return 1
end

function Kit.Scaled(f)
    scaled[#scaled + 1] = f
    f:SetScale(Kit.Scale())
    return f
end

function Kit.SetScale(s)
    GW.settings.uiScale = s
    s = Kit.Scale()
    for _, f in ipairs(scaled) do f:SetScale(s) end
end

function Kit.Panel(parent, bg, border)
    local f = CreateFrame("Frame", nil, parent)
    f.bg = Kit.Tex(f, "BACKGROUND", bg or C.panel)
    f.bg:SetAllPoints()
    if border ~= false then Kit.Border(f, border or C.border) end
    if parent == UIParent then Kit.Scaled(f) end
    return f
end

function Kit.Shadow(f)
    for i, spec in ipairs({ { 2, 0.35 }, { 5, 0.18 }, { 10, 0.08 }, { 16, 0.04 } }) do
        local s = f:CreateTexture(nil, "BACKGROUND", nil, -8 + i)
        s:SetColorTexture(0, 0, 0, spec[2])
        s:SetPoint("TOPLEFT", -spec[1], spec[1])
        s:SetPoint("BOTTOMRIGHT", spec[1], -spec[1] - 2)
    end
end

function Kit.Text(parent, size, c, opts)
    opts = opts or {}
    local fs = parent:CreateFontString(nil, opts.layer or "OVERLAY")
    fs:SetFont(opts.font or Kit.FONT, size or 12, opts.flags or "")
    c = c or C.text
    fs:SetTextColor(c[1], c[2], c[3], c[4] or 1)
    fs:SetJustifyH(opts.justify or "LEFT")
    fs:SetJustifyV("MIDDLE")
    fs:SetWordWrap(opts.wrap and true or false)
    if opts.shadow ~= false then
        fs:SetShadowColor(0, 0, 0, 0.6)
        fs:SetShadowOffset(1, -1)
    end
    return fs
end

function Kit.Heading(parent, text)
    local fs = Kit.Text(parent, 10, C.faint)
    fs:SetText(text:upper())
    return fs
end

function Kit.Icon(parent, size, borderC)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(size, size)
    f.bg = Kit.Tex(f, "BACKGROUND", { 0, 0, 0, 0.6 })
    f.bg:SetAllPoints()
    f.tex = f:CreateTexture(nil, "ARTWORK")
    f.tex:SetPoint("TOPLEFT", 1, -1)
    f.tex:SetPoint("BOTTOMRIGHT", -1, 1)
    f.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    Kit.Border(f, borderC or { 0, 0, 0, 0.9 })
    function f:SetIcon(path) self.tex:SetTexture(path or "Interface\\Icons\\INV_Misc_QuestionMark") end
    function f:SetQuality(q)
        local c = q and q > 1 and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
        if c then self:SetBorderColor({ c.r, c.g, c.b, 0.95 }) else self:SetBorderColor({ 0, 0, 0, 0.9 }) end
    end
    return f
end

Kit.LOGO = "Interface\\AddOns\\ForeverGuildWorkshop\\Media\\logo"

function Kit.Logo(parent, size)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(size, size)
    f.tex = f:CreateTexture(nil, "ARTWORK")
    f.tex:SetAllPoints()
    f.tex:SetTexture(Kit.LOGO)
    return f
end

function Kit.Dot(parent, size, c)
    local t = parent:CreateTexture(nil, "OVERLAY")
    t:SetSize(size, size)
    t:SetTexture(Kit.CIRCLE)
    c = c or C.good
    t:SetVertexColor(c[1], c[2], c[3], c[4] or 1)
    function t:SetOnline(on)
        local cc = on and C.good or C.faint
        self:SetVertexColor(cc[1], cc[2], cc[3], on and 1 or 0.7)
    end
    return t
end

function Kit.ClassIcon(parent, size)
    local t = parent:CreateTexture(nil, "ARTWORK")
    t:SetSize(size, size)
    function t:SetClass(classFile)
        local coords = classFile and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[classFile]
        if coords then
            self:SetTexture("Interface\\TargetingFrame\\UI-Classes-Circles")
            self:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
        else
            self:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
            self:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        end
    end
    return t
end

function Kit.Bar(parent, h, c)
    local f = CreateFrame("Frame", nil, parent)
    f:SetHeight(h or 3)
    f.bg = Kit.Tex(f, "BACKGROUND", { 1, 1, 1, 0.08 })
    f.bg:SetAllPoints()
    f.fill = f:CreateTexture(nil, "ARTWORK")
    f.fill:SetPoint("TOPLEFT")
    f.fill:SetPoint("BOTTOMLEFT")
    c = c or C.accent
    Kit.Gradient(f.fill, "HORIZONTAL", { c[1] * 0.75, c[2] * 0.6, c[3] * 0.5, 1 }, c)
    f.value = 0
    function f:SetValue(v, max)
        self.value = (max and max > 0) and math.max(0, math.min(1, (v or 0) / max)) or 0
        self:Layout()
    end
    function f:Layout()
        local w = self:GetWidth() or 0
        if self.value <= 0 or w <= 0 then self.fill:Hide() return end
        self.fill:Show()
        self.fill:SetWidth(math.max(1, w * self.value))
    end
    f:SetScript("OnSizeChanged", function(self) self:Layout() end)
    return f
end

function Kit.Button(parent, label, w, h, style)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w or 80, h or 22)
    style = style or "ghost"
    b.style = style
    b.bg = Kit.Tex(b, "BACKGROUND", C.raised)
    b.bg:SetAllPoints()
    Kit.Border(b, C.border)
    b.label = Kit.Text(b, 11, C.text, { justify = "CENTER" })
    b.label:SetPoint("CENTER", 0, 0)
    b.label:SetText(label or "")
    if not w then b:SetWidth(math.max(40, math.ceil(b.label:GetStringWidth()) + 20)) end

    function b:Paint()
        local hover = self:IsMouseOver() and self:IsEnabled()
        if self.style == "primary" then
            local c = hover and { 1, 0.84, 0.45, 1 } or C.accent
            Kit.Color(self.bg, c, 0.95)
            self:SetBorderColor(C.accent2, 0.9)
            self.label:SetTextColor(0.12, 0.08, 0.02)
        elseif self.style == "flat" then
            Kit.Color(self.bg, C.hover, hover and 0.08 or 0)
            self:SetBorderColor(C.border, 0)
            Kit.Color(self.label, hover and C.text or C.dim)
        else
            Kit.Color(self.bg, hover and C.panel2 or C.raised, hover and 1 or 0.85)
            self:SetBorderColor(hover and C.accent or C.border, hover and 0.8 or 1)
            Kit.Color(self.label, self:IsEnabled() and C.text or C.faint)
        end
    end
    function b:SetLabel(text)
        self.label:SetText(text)
    end
    b:SetScript("OnEnter", function(self)
        self:Paint()
        if self.tip then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(self.tip, 1, 1, 1, 1, true)
            GameTooltip:Show()
        end
    end)
    b:SetScript("OnLeave", function(self) self:Paint(); GameTooltip:Hide() end)
    b:SetScript("OnEnable", function(self) self:Paint() end)
    b:SetScript("OnDisable", function(self) self:Paint() end)
    b:SetScript("OnMouseDown", function(self) if self:IsEnabled() then self.label:SetPoint("CENTER", 0, -1) end end)
    b:SetScript("OnMouseUp", function(self) self.label:SetPoint("CENTER", 0, 0) end)
    b:Paint()
    return b
end

function Kit.Segmented(parent, items, onSelect, h)
    local f = CreateFrame("Frame", nil, parent)
    h = h or 26
    f:SetHeight(h)
    f.bg = Kit.Tex(f, "BACKGROUND", C.bg, 0.9)
    f.bg:SetAllPoints()
    Kit.Border(f, C.border)
    f.buttons = {}
    local x = 3
    for _, it in ipairs(items) do
        local b = CreateFrame("Button", nil, f)
        b.id = it[1]
        b:SetHeight(h - 6)
        b:SetPoint("LEFT", x, 0)
        b.bg = Kit.Tex(b, "BACKGROUND", C.accent, 0)
        b.bg:SetAllPoints()
        b.label = Kit.Text(b, 11, C.dim, { justify = "CENTER" })
        b.label:SetPoint("CENTER")
        b.label:SetText(it[2])
        b:SetWidth(math.ceil(b.label:GetStringWidth()) + 26)
        b:SetScript("OnClick", function(self) f:Select(self.id, true) end)
        b:SetScript("OnEnter", function(self) if f.selected ~= self.id then Kit.Color(self.label, C.text) end end)
        b:SetScript("OnLeave", function() f:Paint() end)
        x = x + b:GetWidth() + 2
        f.buttons[#f.buttons + 1] = b
    end
    f:SetWidth(x + 1)
    function f:Paint()
        for _, b in ipairs(self.buttons) do
            local on = b.id == self.selected
            Kit.Color(b.bg, C.accent, on and 0.95 or 0)
            if on then b.label:SetTextColor(0.12, 0.08, 0.02) else Kit.Color(b.label, C.dim) end
        end
    end
    function f:Select(id, user)
        self.selected = id
        self:Paint()
        if user and onSelect then onSelect(id) end
    end
    function f:SetLabel(id, text)
        for _, b in ipairs(self.buttons) do
            if b.id == id then b.label:SetText(text) end
        end
        self:Reflow()
    end
    function f:Reflow()
        local xx = 3
        for _, b in ipairs(self.buttons) do
            if b:IsShown() then
                b:SetWidth(math.ceil(b.label:GetStringWidth()) + 26)
                b:ClearAllPoints()
                b:SetPoint("LEFT", xx, 0)
                xx = xx + b:GetWidth() + 2
            end
        end
        self:SetWidth(xx + 1)
    end
    function f:SetItemShown(id, shown)
        for _, b in ipairs(self.buttons) do
            if b.id == id and b:IsShown() ~= (shown and true or false) then
                b:SetShown(shown and true or false)
                self:Reflow()
            end
        end
    end
    return f
end

function Kit.Dropdown(parent, w, h, items, onPick)
    local b = Kit.Button(parent, "", w, h or 22, "ghost")
    b.items, b.value = items, items[1] and items[1][1]
    b.arrow = b:CreateTexture(nil, "OVERLAY")
    b.arrow:SetSize(14, 14)
    b.arrow:SetPoint("RIGHT", -4, 0)
    b.arrow:SetTexture("Interface\\Buttons\\UI-ScrollBar-ScrollDownButton-Up")
    b.arrow:SetTexCoord(0.2, 0.8, 0.25, 0.75)
    function b:SetValue(id)
        self.value = id
        for _, it in ipairs(self.items) do
            if it[1] == id then self:SetLabel(it[2]) end
        end
    end
    local function pick(id)
        b:SetValue(id)
        if onPick then onPick(id) end
    end
    b:SetScript("OnClick", function(self)
        local entries = {}
        for _, it in ipairs(self.items) do
            entries[#entries + 1] = { text = it[2], checked = self.value == it[1], fn = function() pick(it[1]) end }
        end
        Kit.Popup(entries, self)
    end)
    b:SetValue(b.value)
    return b
end

local popup
function Kit.Popup(entries, anchor)
    if not popup then
        popup = Kit.Panel(UIParent, C.panel, C.border)
        popup:SetFrameStrata("FULLSCREEN_DIALOG")
        popup:EnableMouse(true)
        popup:SetClampedToScreen(true)
        Kit.Shadow(popup)
        popup.rows = {}
        popup:SetScript("OnUpdate", function(self)
            if not self:IsMouseOver(8, -8, -8, 8) and (IsMouseButtonDown("LeftButton") or IsMouseButtonDown("RightButton")) then self:Hide() end
        end)
    end
    local f = popup
    for _, r in ipairs(f.rows) do r:Hide() end
    local w = 150
    for i, e in ipairs(entries) do
        local r = f.rows[i]
        if not r then
            r = CreateFrame("Button", nil, f)
            r:SetHeight(20)
            r.hl = Kit.Tex(r, "BACKGROUND", C.hover, 0)
            r.hl:SetAllPoints()
            r.t = Kit.Text(r, 11, C.text)
            r.t:SetPoint("LEFT", 10, 0)
            r.dot = Kit.Tex(r, "ARTWORK", C.accent)
            r.dot:SetSize(6, 6)
            r.dot:SetPoint("RIGHT", -8, 0)
            r:SetScript("OnEnter", function(self) if not self.title then Kit.Color(self.hl, C.hover) end end)
            r:SetScript("OnLeave", function(self) Kit.Color(self.hl, C.hover, 0) end)
            f.rows[i] = r
        end
        r.title = e.title
        r:SetPoint("TOPLEFT", 4, -4 - (i - 1) * 20)
        r:SetPoint("RIGHT", -4, 0)
        r.t:SetText(e.text)
        Kit.Color(r.t, e.title and C.accent or C.text)
        r.dot:SetShown(e.checked and true or false)
        r:SetScript("OnClick", function() if e.fn then f:Hide(); GW.SafeCall(e.fn) end end)
        r:Show()
        w = math.max(w, math.ceil(r.t:GetStringWidth()) + 36)
    end
    f:SetSize(math.min(w, 360), 8 + #entries * 20)
    f:ClearAllPoints()
    if anchor then
        f:SetScale(anchor:GetEffectiveScale() / UIParent:GetEffectiveScale())
        f:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
    else
        f:SetScale(1)
        local x, y = GetCursorPosition()
        local s = UIParent:GetEffectiveScale()
        f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / s, y / s)
    end
    f:Show()
    f:Raise()
end

function Kit.Check(parent, label, onChange)
    local b = CreateFrame("Button", nil, parent)
    b:SetHeight(18)
    b.box = CreateFrame("Frame", nil, b)
    b.box:SetSize(14, 14)
    b.box:SetPoint("LEFT")
    b.box.bg = Kit.Tex(b.box, "BACKGROUND", C.bg)
    b.box.bg:SetAllPoints()
    Kit.Border(b.box, C.border)
    b.tick = Kit.Tex(b.box, "ARTWORK", C.accent)
    b.tick:SetPoint("TOPLEFT", 3, -3)
    b.tick:SetPoint("BOTTOMRIGHT", -3, 3)
    b.label = Kit.Text(b, 11, C.dim)
    b.label:SetPoint("LEFT", b.box, "RIGHT", 7, 0)
    b.label:SetText(label)
    b:SetWidth(math.ceil(b.label:GetStringWidth()) + 24)
    function b:SetChecked(on)
        self.checked = on and true or false
        self.tick:SetShown(self.checked)
    end
    b:SetScript("OnClick", function(self)
        self:SetChecked(not self.checked)
        if onChange then onChange(self.checked) end
    end)
    b:SetScript("OnEnter", function(self) Kit.Color(self.label, C.text); self.box:SetBorderColor(C.accent, 0.8) end)
    b:SetScript("OnLeave", function(self) Kit.Color(self.label, C.dim); self.box:SetBorderColor(C.border) end)
    b:SetChecked(false)
    return b
end

function Kit.Search(parent, w, placeholder, onChange)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(w, 26)
    f.bg = Kit.Tex(f, "BACKGROUND", C.bg)
    f.bg:SetAllPoints()
    Kit.Border(f, C.border)
    local icon = f:CreateTexture(nil, "ARTWORK")
    icon:SetTexture("Interface\\Common\\UI-Searchbox-Icon")
    icon:SetSize(13, 13)
    icon:SetPoint("LEFT", 8, -1)
    icon:SetVertexColor(C.dim[1], C.dim[2], C.dim[3])
    local eb = CreateFrame("EditBox", nil, f)
    eb:SetPoint("TOPLEFT", 26, 0)
    eb:SetPoint("BOTTOMRIGHT", -24, 0)
    eb:SetFont(Kit.FONT, 12, "")
    eb:SetTextColor(C.text[1], C.text[2], C.text[3])
    eb:SetAutoFocus(false)
    eb:SetMaxLetters(60)
    local ph = Kit.Text(f, 12, C.faint)
    ph:SetPoint("LEFT", eb, "LEFT", 0, 0)
    ph:SetPoint("RIGHT", eb, "RIGHT", 0, 0)
    ph:SetWordWrap(false)
    ph:SetText(placeholder or "Search")
    local clear = CreateFrame("Button", nil, f)
    clear:SetSize(18, 18)
    clear:SetPoint("RIGHT", -4, 0)
    clear.x = Kit.Text(clear, 14, C.dim, { justify = "CENTER" })
    clear.x:SetPoint("CENTER", 0, 1)
    clear.x:SetText("×")
    clear:SetScript("OnEnter", function() Kit.Color(clear.x, C.text) end)
    clear:SetScript("OnLeave", function() Kit.Color(clear.x, C.dim) end)
    clear:SetScript("OnClick", function() eb:SetText(""); eb:ClearFocus() end)
    clear:Hide()
    eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    eb:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    eb:SetScript("OnEditFocusGained", function() f:SetBorderColor(C.accent, 0.8) end)
    eb:SetScript("OnEditFocusLost", function() f:SetBorderColor(C.border) end)
    eb:SetScript("OnTextChanged", function(self)
        local t = self:GetText() or ""
        ph:SetShown(t == "")
        clear:SetShown(t ~= "")
        if onChange then onChange(t) end
    end)
    f.edit = eb
    function f:GetText() return eb:GetText() or "" end
    function f:SetText(t) eb:SetText(t or "") end
    function f:SetPlaceholder(t) ph:SetText(t or "Search") end
    return f
end

function Kit.List(parent, rowH, build, update)
    local f = CreateFrame("Frame", nil, parent)
    f:SetClipsChildren(true)
    f.rowH, f.rows, f.data, f.offset = rowH, {}, {}, 0
    f:EnableMouseWheel(true)

    local track = CreateFrame("Frame", nil, f)
    track:SetWidth(4)
    track:SetPoint("TOPRIGHT", -2, -2)
    track:SetPoint("BOTTOMRIGHT", -2, 2)
    track.bg = Kit.Tex(track, "BACKGROUND", { 1, 1, 1, 0.04 })
    track.bg:SetAllPoints()
    local thumb = CreateFrame("Button", nil, track)
    thumb:SetWidth(4)
    thumb.t = Kit.Tex(thumb, "ARTWORK", C.border)
    thumb.t:SetAllPoints()
    thumb:SetScript("OnEnter", function() Kit.Color(thumb.t, C.accent, 0.8) end)
    thumb:SetScript("OnLeave", function() if not thumb.dragging then Kit.Color(thumb.t, C.border) end end)
    f.track, f.thumb = track, thumb

    local function visible() return math.max(1, math.floor((f:GetHeight() or rowH) / rowH)) end
    local function maxOffset() return math.max(0, #f.data - visible()) end

    function f:Layout()
        local need = math.ceil((self:GetHeight() or 0) / rowH) + 1
        for i = #self.rows + 1, need do
            local row = CreateFrame("Button", nil, self)
            row:SetHeight(rowH)
            row:SetPoint("TOPLEFT", 0, -(i - 1) * rowH)
            row:SetPoint("RIGHT", self, "RIGHT", -10, 0)
            row.hl = Kit.Tex(row, "BACKGROUND", C.hover, 0)
            row.hl:SetAllPoints()
            row:SetScript("OnEnter", function(r)
                if not r.selected then Kit.Color(r.hl, C.hover) end
                if r.OnHover then r:OnHover(true) end
            end)
            row:SetScript("OnLeave", function(r)
                if not r.selected then Kit.Color(r.hl, C.hover, 0) end
                if r.OnHover then r:OnHover(false) end
            end)
            row:SetScript("OnClick", function(r, button)
                if r.item and f.onClick then f.onClick(r.item, button, r) end
            end)
            row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            build(row)
            self.rows[i] = row
        end
        self:Refresh()
    end

    function f:Refresh()
        self.offset = math.max(0, math.min(self.offset, maxOffset()))
        for i, row in ipairs(self.rows) do
            local idx = self.offset + i
            local item = self.data[idx]
            row.item = item
            if item then
                row.selected = self.isSelected and self.isSelected(item) or false
                if row.selected then Kit.Color(row.hl, C.sel) else Kit.Color(row.hl, C.hover, row:IsMouseOver() and C.hover[4] or 0) end
                update(row, item, idx)
                row:Show()
            else
                row:Hide()
            end
        end
        local total, vis = #self.data, visible()
        if total <= vis then
            track:Hide()
        else
            track:Show()
            local th = track:GetHeight() or 1
            local h = math.max(24, th * vis / total)
            thumb:SetHeight(h)
            local y = (th - h) * (self.offset / maxOffset())
            thumb:ClearAllPoints()
            thumb:SetPoint("TOP", track, "TOP", 0, -y)
        end
        if self.empty then self.empty:SetShown(total == 0) end
    end

    function f:SetData(data, keepOffset)
        self.data = data or {}
        if not keepOffset then self.offset = 0 end
        if #self.rows == 0 then self:Layout() else self:Refresh() end
    end

    function f:ScrollTo(index)
        local vis = visible()
        if index <= self.offset then self.offset = index - 1
        elseif index > self.offset + vis then self.offset = index - vis end
        self:Refresh()
    end

    function f:SetEmptyText(text, sub)
        if not self.empty then
            self.empty = CreateFrame("Frame", nil, self)
            self.empty:SetPoint("TOPLEFT", 20, -40)
            self.empty:SetPoint("TOPRIGHT", -20, -40)
            self.empty:SetHeight(60)
            self.empty.t = Kit.Text(self.empty, 13, C.dim, { justify = "CENTER", wrap = true })
            self.empty.t:SetPoint("TOPLEFT")
            self.empty.t:SetPoint("TOPRIGHT")
            self.empty.s = Kit.Text(self.empty, 11, C.faint, { justify = "CENTER", wrap = true })
            self.empty.s:SetPoint("TOPLEFT", self.empty.t, "BOTTOMLEFT", 0, -6)
            self.empty.s:SetPoint("TOPRIGHT", self.empty.t, "BOTTOMRIGHT", 0, -6)
        end
        self.empty.t:SetText(text or "")
        self.empty.s:SetText(sub or "")
        self.empty:SetShown(#self.data == 0)
    end

    f:SetScript("OnMouseWheel", function(self, delta)
        self.offset = self.offset - delta * 3
        self:Refresh()
    end)
    f:SetScript("OnSizeChanged", function(self) self:Layout() end)

    thumb:SetScript("OnMouseDown", function(self)
        local _, y = GetCursorPosition()
        self.dragging = { y = y / self:GetEffectiveScale(), offset = f.offset }
        Kit.Color(self.t, C.accent, 0.9)
        self:SetScript("OnUpdate", function(th)
            if not th.dragging then return end
            local _, cy = GetCursorPosition()
            cy = cy / th:GetEffectiveScale()
            local span = (track:GetHeight() or 1) - th:GetHeight()
            if span <= 0 then return end
            local rows = (th.dragging.y - cy) / span * maxOffset()
            f.offset = math.floor(th.dragging.offset + rows + 0.5)
            f:Refresh()
        end)
    end)
    thumb:SetScript("OnMouseUp", function(self)
        self.dragging = nil
        self:SetScript("OnUpdate", nil)
        if not self:IsMouseOver() then Kit.Color(self.t, C.border) end
    end)
    return f
end

function Kit.Rule(parent, c)
    local t = Kit.Tex(parent, "ARTWORK", c or C.line)
    t:SetHeight(1)
    return t
end

local function openChat(text)
    if ChatFrameUtil and ChatFrameUtil.OpenChat then ChatFrameUtil.OpenChat(text)
    elseif ChatFrame_OpenChat then ChatFrame_OpenChat(text) end
end

function Kit.InsertLink(link)
    if type(link) ~= "string" or link == "" then return end
    local focus = GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()
    if focus and focus.takeLink then focus.takeLink(link) return end
    local wim = rawget(_G, "WIM")
    local box = type(wim) == "table" and wim.EditBoxInFocus
    if box and box == focus and box.Insert then box:Insert(link) return end
    local insert = (ChatFrameUtil and ChatFrameUtil.InsertLink) or ChatEdit_InsertLink
    if insert and insert(link) then return end
    local active = (ChatFrameUtil and ChatFrameUtil.GetActiveWindow) or ChatEdit_GetActiveWindow
    if insert and active and active() then return end
    openChat(link)
end

local function spellLink(id)
    local get = (C_Spell and C_Spell.GetSpellLink) or GetSpellLink
    return (get and get(id)) or ("[" .. GW.Data.RecipeName(id) .. "]")
end

function Kit.LinkItem(id, again)
    id = tonumber(id)
    if not id or id <= 0 then return end
    local ench = GW.Data.Enchant(id)
    if ench then Kit.InsertLink(spellLink(ench)) return end
    local _, link = ((C_Item and C_Item.GetItemInfo) or GetItemInfo)(id)
    if link then Kit.InsertLink(link) return end
    if again then return end
    if C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
    C_Timer.After(0.5, function() Kit.LinkItem(id, true) end)
end

function Kit.RecipeLink(info)
    local _, link
    if info.out and not GW.Data.IsTransmute(info.id) then _, link = ((C_Item and C_Item.GetItemInfo) or GetItemInfo)(info.out) end
    return link or spellLink(info.id)
end

function Kit.LinkRecipe(info)
    if info.out and not GW.Data.IsTransmute(info.id) then Kit.LinkItem(info.out) else Kit.InsertLink(spellLink(info.id)) end
end

function Kit.CanTryOn(id)
    id = tonumber(id)
    if GW.settings.tryOn == false or not id or id <= 0 or GW.Data.Enchant(id) then return false end
    if C_Item and C_Item.IsDressableItemByID then
        local ok, yes = pcall(C_Item.IsDressableItemByID, id)
        return ok and yes and true or false
    end
    local info = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    local class = info and select(6, info(id))
    return class == 2 or class == 4
end

function Kit.TryOn(id)
    if not (IsControlKeyDown() and Kit.CanTryOn(id)) then return false end
    local dress = DressUpItemLink or DressUpLink
    if not dress then return false end
    local _, link = ((C_Item and C_Item.GetItemInfo) or GetItemInfo)(id)
    GW.SafeCall(dress, link or ("item:" .. id))
    local room = rawget(_G, "DressUpFrame")
    if room and room:IsShown() then
        if not room.gwStrata then
            room:HookScript("OnHide", function(self) if self.gwBack then self:SetFrameStrata(self.gwBack); self.gwBack = nil end end)
            room.gwStrata = true
        end
        room.gwBack = room.gwBack or room:GetFrameStrata()
        room:SetFrameStrata("DIALOG")
        room:Raise()
    end
    return true
end

function Kit.TryLink(id)
    if not id then return false end
    if Kit.TryOn(id) then return true end
    if not IsShiftKeyDown() then return false end
    Kit.LinkItem(id)
    return true
end

function Kit.TryRecipe(info)
    if not info then return false end
    if Kit.TryOn(info.out) then return true end
    if not IsShiftKeyDown() then return false end
    Kit.LinkRecipe(info)
    return true
end

local banner
function Kit.Banner(text, c)
    if not banner then
        banner = CreateFrame("Frame", nil, UIParent)
        banner:SetFrameStrata("HIGH")
        banner:SetSize(700, 60)
        banner:SetPoint("TOP", 0, -190)
        banner.text = Kit.Text(banner, 20, C.accent, { justify = "CENTER", wrap = true })
        banner.text:SetPoint("TOP")
        banner.text:SetWidth(700)
        banner.text:SetShadowOffset(1, -1)
        banner.text:SetShadowColor(0, 0, 0, 1)
        banner:SetScript("OnUpdate", function(self, dt)
            self.left = self.left - dt
            if self.left <= 0 then self:Hide() else self:SetAlpha(math.min(1, self.left / 2)) end
        end)
    end
    banner.text:SetText(text)
    Kit.Color(banner.text, c or C.accent)
    banner.left = 8
    banner:SetAlpha(1)
    banner:Show()
end

function Kit.Whisper(key)
    local target = GW.Roster:WhisperTarget(key)
    openChat("/w " .. target .. " ")
end
