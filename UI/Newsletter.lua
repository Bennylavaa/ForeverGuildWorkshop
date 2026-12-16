local _, ns = ...
local GW = ns.GW
local Kit = GW.Kit
local C = Kit.C
local UI = GW.UI

local function shortDate(ts)
    if not ts or ts <= 0 then return "" end
    return date("%b %d, %Y", ts)
end

local function nameOf(key)
    local m = key and GW.Roster:Get(key)
    return m and m.name or (key and (key:match("^([^%-]+)") or key)) or "?"
end

local function scroller(parent)
    local sf = CreateFrame("ScrollFrame", nil, parent)
    local c = CreateFrame("Frame", nil, sf)
    c:SetSize(300, 10)
    sf:SetScrollChild(c)
    sf:SetScript("OnSizeChanged", function(_, w) c:SetWidth(w) end)
    sf:EnableMouseWheel(true)
    sf:SetScript("OnMouseWheel", function(self, delta)
        local max = math.max(0, c:GetHeight() - self:GetHeight())
        self:SetVerticalScroll(math.max(0, math.min(max, self:GetVerticalScroll() - delta * 40)))
    end)
    return sf, c
end

function UI.BuildNewsletter(parent, region)
    local News = GW.Newsletter
    local nl = { idx = 1 }

    local write = Kit.Button(parent, "Write new", 80, 20, "ghost")
    write:SetPoint("BOTTOMRIGHT", region, "TOPRIGHT", 0, 2)
    write.tip = "Write a new issue of the guild newsletter. Everyone with Guild Workshop gets it, also members who are offline now."
    local edit = Kit.Button(parent, "Edit", 50, 20, "ghost")
    edit:SetPoint("RIGHT", write, "LEFT", -6, 0)
    edit.tip = "Change this issue. Members get a popup that it was updated."

    local newer = Kit.Button(region, ">", 22, 20, "flat")
    newer:SetPoint("TOPRIGHT", -6, -6)
    newer.tip = "Newer issue"
    local older = Kit.Button(region, "<", 22, 20, "flat")
    older:SetPoint("RIGHT", newer, "LEFT", -2, 0)
    older.tip = "Older issue"
    local issueN = Kit.Text(region, 10, C.faint, { justify = "RIGHT" })
    issueN:SetPoint("RIGHT", older, "LEFT", -6, 0)

    local title = Kit.Text(region, 15, C.accent, { wrap = true })
    title:SetPoint("TOPLEFT", 12, -10)
    title:SetPoint("RIGHT", issueN, "LEFT", -10, 0)
    title:SetJustifyH("LEFT")
    local meta = Kit.Text(region, 10, C.faint, { wrap = true })
    meta:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
    meta:SetPoint("RIGHT", region, "RIGHT", -12, 0)
    local rule = Kit.Rule(region)
    rule:SetPoint("TOPLEFT", meta, "BOTTOMLEFT", 0, -8)
    rule:SetPoint("RIGHT", region, "RIGHT", -12, 0)

    local readSF, readC = scroller(region)
    readSF:SetPoint("TOPLEFT", rule, "BOTTOMLEFT", 0, -8)
    readSF:SetPoint("BOTTOMRIGHT", region, "BOTTOMRIGHT", -12, 8)
    local body = Kit.Text(readC, 12, C.text, { wrap = true })
    body:SetPoint("TOPLEFT", 0, 0)
    body:SetPoint("RIGHT", readC, "RIGHT", 0, 0)
    body:SetJustifyH("LEFT")
    body:SetJustifyV("TOP")
    if body.SetSpacing then body:SetSpacing(2) end

    local empty = Kit.Text(region, 12, C.faint, { wrap = true, justify = "CENTER" })
    empty:SetPoint("LEFT", 20, 0)
    empty:SetPoint("RIGHT", -20, 0)

    local tBox = Kit.Box(region, 200, 26, { max = News.MAX_TITLE, placeholder = "Title" })
    tBox:SetPoint("TOPLEFT", 8, -8)
    tBox:SetPoint("RIGHT", region, "RIGHT", -8, 0)
    local bPanel = Kit.Panel(region, C.bg, C.border)
    bPanel:SetPoint("TOPLEFT", tBox, "BOTTOMLEFT", 0, -6)
    bPanel:SetPoint("BOTTOMRIGHT", region, "BOTTOMRIGHT", -8, 40)
    local editSF = CreateFrame("ScrollFrame", nil, bPanel)
    editSF:SetPoint("TOPLEFT", 8, -6)
    editSF:SetPoint("BOTTOMRIGHT", -8, 6)
    local eb = CreateFrame("EditBox", nil, editSF)
    eb:SetMultiLine(true)
    eb:SetAutoFocus(false)
    eb:SetFont(Kit.FONT, 12, "")
    eb:SetTextColor(C.text[1], C.text[2], C.text[3])
    eb:SetMaxBytes(News.MAX_BODY + 1)
    eb:SetWidth(300)
    eb:SetHeight(20)
    editSF:SetScrollChild(eb)
    editSF:SetScript("OnSizeChanged", function(_, w) eb:SetWidth(w) end)
    editSF:EnableMouseWheel(true)
    editSF:SetScript("OnMouseWheel", function(self, delta)
        local max = math.max(0, eb:GetHeight() - self:GetHeight())
        self:SetVerticalScroll(math.max(0, math.min(max, self:GetVerticalScroll() - delta * 40)))
    end)
    eb:SetScript("OnCursorChanged", function(_, _, y, _, h)
        y = -y
        local top, hgt = editSF:GetVerticalScroll(), editSF:GetHeight()
        if y < top then editSF:SetVerticalScroll(y)
        elseif y + h > top + hgt then editSF:SetVerticalScroll(y + h - hgt) end
    end)
    eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    eb:SetScript("OnEditFocusGained", function() bPanel:SetBorderColor(C.accent, 0.8) end)
    eb:SetScript("OnEditFocusLost", function() bPanel:SetBorderColor(C.border) end)
    bPanel:EnableMouse(true)
    bPanel:SetScript("OnMouseDown", function() eb:SetFocus(); eb:SetCursorPosition(#(eb:GetText() or "")) end)
    local ph = Kit.Text(bPanel, 12, C.faint, { wrap = true })
    ph:SetPoint("TOPLEFT", 8, -6)
    ph:SetPoint("RIGHT", -8, 0)
    ph:SetText("What's new in the guild: raids coming up, events, changes, shout-outs... Press Enter for a new line.")
    local counter = Kit.Text(region, 10, C.faint)
    counter:SetPoint("BOTTOMLEFT", 10, 14)
    eb:SetScript("OnTextChanged", function(self)
        local n = #(self:GetText() or "")
        ph:SetShown(n == 0)
        counter:SetText(n .. " / " .. News.MAX_BODY)
    end)

    local publish = Kit.Button(region, "Publish", 80, 24, "primary")
    publish:SetPoint("BOTTOMRIGHT", -8, 8)
    local cancel = Kit.Button(region, "Cancel", 64, 24, "flat")
    cancel:SetPoint("RIGHT", publish, "LEFT", -6, 0)
    local delete = Kit.Button(region, "Delete", 64, 24, "ghost")
    delete:SetPoint("RIGHT", cancel, "LEFT", -10, 0)
    delete.tip = "Take this issue down for everyone."

    local readParts = { newer, older, issueN, title, meta, rule, readSF }
    local editParts = { tBox, bPanel, counter, publish, cancel }

    local function shown()
        local list = News:List()
        return list, list[nl.idx]
    end

    write:SetScript("OnClick", function()
        nl.editing, nl.confirmDelete = "new", nil
        tBox:SetText("")
        eb:SetText("")
        UI:Refresh()
        tBox.edit:SetFocus()
    end)
    edit:SetScript("OnClick", function()
        local _, e = shown()
        if not e then return end
        nl.editing, nl.confirmDelete = e.id, nil
        tBox:SetText(e.title)
        eb:SetText(e.body)
        editSF:SetVerticalScroll(0)
        UI:Refresh()
    end)
    cancel:SetScript("OnClick", function() nl.editing, nl.confirmDelete = nil, nil; UI:Refresh() end)
    publish:SetScript("OnClick", function()
        local ok, why = News:Publish(tBox:GetText(), eb:GetText(), nl.editing ~= "new" and nl.editing or nil)
        if not ok then GW.Print(why); return end
        nl.editing, nl.idx = nil, 1
        eb:ClearFocus()
        GW.Print("newsletter published. Guildmates with Guild Workshop get it now, and the rest when they log in.")
        UI:Refresh()
    end)
    delete:SetScript("OnClick", function()
        if not nl.confirmDelete then nl.confirmDelete = true; UI:Refresh(); return end
        News:Delete(nl.editing)
        nl.editing, nl.confirmDelete, nl.idx = nil, nil, 1
        UI:Refresh()
    end)
    newer:SetScript("OnClick", function() nl.idx = math.max(1, nl.idx - 1); readSF:SetVerticalScroll(0); UI:Refresh() end)
    older:SetScript("OnClick", function() nl.idx = nl.idx + 1; readSF:SetVerticalScroll(0); UI:Refresh() end)

    function nl:Refresh()
        local off = News:AmOfficer()
        if not off then self.editing = nil end
        local list = News:List()
        if self.idx > #list then self.idx = math.max(1, #list) end
        local e = list[self.idx]
        if self.editing and self.editing ~= "new" and not News:Get(self.editing) then self.editing = nil end
        local editing = self.editing ~= nil
        for _, f in ipairs(readParts) do f:SetShown(not editing and e ~= nil) end
        for _, f in ipairs(editParts) do f:SetShown(editing) end
        delete:SetShown(editing and self.editing ~= "new")
        delete:SetLabel(self.confirmDelete and "Sure?" or "Delete")
        write:SetShown(off and not editing)
        edit:SetShown(off and not editing and e ~= nil)
        empty:SetShown(not editing and e == nil)
        empty:SetText("No newsletter yet." .. (off and "\n\nWrite new starts the first issue. It reaches everyone with Guild Workshop, and pops up for them." or "\n\nOfficers write it; it pops up here when there is one."))
        if editing then
            publish:SetLabel(self.editing == "new" and "Publish" or "Update")
            counter:SetText(#(eb:GetText() or "") .. " / " .. News.MAX_BODY)
            return
        end
        if not e then return end
        title:SetText(e.title)
        local m = shortDate(e.at) .. "  ·  by " .. nameOf(e.by)
        if e.ed then m = m .. "  ·  updated " .. GW.Ago(e.ed) .. (e.edBy and e.edBy ~= e.by and (" by " .. nameOf(e.edBy)) or "") end
        meta:SetText(m)
        body:SetText(e.body)
        readC:SetHeight(math.max(10, (body:GetStringHeight() or 0) + 6))
        issueN:SetText(#list > 1 and (self.idx == 1 and "latest" or ("issue " .. (#list - self.idx + 1) .. " of " .. #list)) or "")
        newer:SetShown(self.idx > 1)
        older:SetShown(self.idx < #list)
        if self.idx == 1 and parent:IsVisible() then News:MarkSeen() end
    end

    function nl:Unread() return News:Unread() end

    GW:On("NEWSLETTER_CHANGED", "newsletter-view", function() UI:RefreshSoon() end)
    nl.region = region
    return nl
end
