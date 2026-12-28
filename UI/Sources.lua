local _, ns = ...
local GW = ns.GW
local Kit = GW.Kit
local C = Kit.C
local Data = GW.Data
local Src = GW.Sources

local W, H, PAD = 440, 460, 18
local NAME = "ForeverGuildWorkshopSources"
local KINDS = {
    vendor = { "Vendor", "Interface\\Icons\\INV_Misc_Coin_02" },
    trainer = { "Trainer", "Interface\\Icons\\INV_Misc_Book_09" },
    quest = { "Quest", "Interface\\Icons\\INV_Misc_Note_01" },
    gather = { "Gather", "Interface\\Icons\\Trade_Mining" },
    drop = { "Drops", "Interface\\Icons\\INV_Misc_Bag_10" },
    inside = { "Found in", "Interface\\Icons\\INV_Box_01" },
}
local DISENCHANT = 12

local win

local function faint(text) return "|cff" .. Kit.Hex(C.faint) .. text .. "|r" end

local function build()
    local d = CreateFrame("Frame", NAME, UIParent)
    Kit.Scaled(d)
    d:SetSize(W, H)
    d:SetPoint("CENTER", 0, 20)
    d:SetFrameStrata("DIALOG")
    d:SetToplevel(true)
    d:EnableMouse(true)
    d:SetMovable(true)
    d:SetClampedToScreen(true)
    d:RegisterForDrag("LeftButton")
    d:SetScript("OnDragStart", d.StartMoving)
    d:SetScript("OnDragStop", d.StopMovingOrSizing)
    d:Hide()
    tinsert(UISpecialFrames, NAME)
    Kit.Shadow(d)
    d.bg = Kit.Tex(d, "BACKGROUND", C.panel)
    d.bg:SetAllPoints()
    Kit.Border(d, { 0, 0, 0, 1 })
    local accent = Kit.Tex(d, "ARTWORK", C.accent, 0.8)
    accent:SetHeight(2)
    accent:SetPoint("TOPLEFT", 1, -1)
    accent:SetPoint("TOPRIGHT", -1, -1)

    d.title = Kit.Text(d, 11, C.dim)
    d.title:SetPoint("TOPLEFT", PAD, -14)
    d.icon = Kit.Icon(d, 32)
    d.icon:SetPoint("TOPLEFT", PAD, -34)
    d.icon:EnableMouse(true)
    d.icon:SetScript("OnEnter", function(self)
        if not d.item then return end
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        Data.SetTooltip(GameTooltip, d.item)
        GameTooltip:Show()
    end)
    d.icon:SetScript("OnLeave", function() GameTooltip:Hide() end)
    d.icon:SetScript("OnMouseUp", function() if d.item then Kit.TryLink(d.item) end end)
    d.name = Kit.Text(d, 14, C.text)
    d.name:SetPoint("TOPLEFT", d.icon, "TOPRIGHT", 10, -1)
    d.name:SetPoint("RIGHT", -PAD, 0)
    d.sub = Kit.Text(d, 11, C.dim)
    d.sub:SetPoint("BOTTOMLEFT", d.icon, "BOTTOMRIGHT", 10, 1)
    d.sub:SetPoint("RIGHT", -PAD, 0)
    d.note = Kit.Text(d, 11, C.dim, { wrap = true })
    d.note:SetPoint("TOPLEFT", PAD, -74)
    d.note:SetWidth(W - 2 * PAD)
    d.note:SetJustifyV("TOP")

    d.list = Kit.List(d, 36, function(row)
        row.icon = Kit.Icon(row, 24)
        row.icon:SetPoint("LEFT", 6, 0)
        row.name = Kit.Text(row, 12, C.text)
        row.name:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 8, 0)
        row.name:SetPoint("RIGHT", -64, 0)
        row.sub = Kit.Text(row, 10, C.faint)
        row.sub:SetPoint("BOTTOMLEFT", row.icon, "BOTTOMRIGHT", 8, 0)
        row.sub:SetPoint("RIGHT", -64, 0)
        row.map = Kit.Button(row, "Map", 48, 20, "ghost")
        row.map:SetPoint("RIGHT", -6, 0)
        row.map.tip = "Show or hide every spot on your world map."
        row.map:SetScript("OnClick", function()
            local p = row.item
            if not p then return end
            if GW.MapPins:Has(p, d.name:GetText()) then GW.MapPins:Hide(p, d.name:GetText())
            else GW.MapPins:Show({ p }, d.name:GetText()) end
        end)
    end, function(row, p)
        local kind = KINDS[p.kind] or KINDS.drop
        row.icon:SetIcon(kind[2])
        row.name:SetText(p.name .. (p.here and "  |cff" .. Kit.Hex(C.good) .. "in your zone|r" or ""))
        local parts = { kind[1] }
        if p.sub and p.sub ~= "" then parts[#parts + 1] = p.sub end
        if p.zone then parts[#parts + 1] = p.zone end
        if p.total then parts[#parts + 1] = p.total .. (p.total == 1 and " spot" or " spots") end
        if p.at then parts[#parts + 1] = p.at.entrance and "marks the entrance" or Src.Coords(p.at) end
        row.sub:SetText(table.concat(parts, "  ·  "))
        row.map:SetShown(p.at ~= nil)
        row.map:SetLabel(GW.MapPins:Has(p, d.name:GetText()) and "Hide" or "Map")
    end)

    d.foot = Kit.Text(d, 10, C.faint, { wrap = true })
    d.foot:SetPoint("BOTTOMLEFT", PAD, 18)
    d.foot:SetWidth(W - 2 * PAD - 270)
    local close = Kit.Button(d, "Close", 76, 24, "ghost")
    close:SetPoint("BOTTOMRIGHT", -PAD, 14)
    close:SetScript("OnClick", function() d:Hide() end)
    local settings = Kit.Button(d, "Settings", 76, 24, "flat")
    settings:SetPoint("RIGHT", close, "LEFT", -6, 0)
    d.all = Kit.Button(d, "Show all", 84, 24, "primary")
    d.all:SetPoint("RIGHT", settings, "LEFT", -6, 0)
    d.all.tip = "Show every place on your world map. Creatures are left out when it can be gathered or bought."
    d.all:SetScript("OnClick", function()
        if GW.MapPins:Any() then GW.MapPins:Clear() return end
        local pick, rest = {}, {}
        for _, p in ipairs(d.list.data) do
            if p.at then table.insert(p.kind == "drop" and rest or pick, p) end
        end
        GW.MapPins:Show(#pick > 0 and pick or rest, d.name:GetText())
    end)
    settings.tip = "Choose which crafting extras to show."
    settings:SetScript("OnClick", function() if GW.Extras then GW.Extras:Open() end end)
    return d
end

local function craftNote(item)
    local info = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    local class, sub
    if info then class, sub = select(6, info(item)) end
    if class == 7 and sub == DISENCHANT then return "Enchanters get this by disenchanting gear." end
    if #Data:RecipesForItem(item) == 0 then return nil end
    local n = #Data:CraftersForItem(item)
    if n == 0 then return "Players craft this. Nobody in the guild is known to make it yet." end
    return "Players craft this. " .. n .. (n == 1 and " guildmate can" or " guildmates can") .. " make it."
end

local function itemPlaces(item, notes)
    local places, droppers = Src:Places(item)
    if droppers > 40 then
        notes[#notes + 1] = droppers .. " different creatures can drop it, so the auction house may be quicker."
    end
    return places
end

local function fill()
    local d = win
    local notes, places, waiting = {}, {}, false
    local has = Src:HasPlaces()
    if d.mode == "learn" then
        local info = Data:RecipeInfo(d.recipe)
        local how = Src:Learn(d.recipe)
        d.title:SetText("WHERE TO LEARN IT")
        d.name:SetText(info.name)
        d.item = info.out
        d.icon:SetIcon(info.icon)
        local sub = {}
        if how.line then sub[#sub + 1] = Data.ProfName(how.line) .. (how.skill > 0 and (" " .. how.skill) or "") end
        if how.spec then sub[#sub + 1] = how.spec .. " only" end
        d.sub:SetText(table.concat(sub, "  ·  "))
        if how.how == "item" then
            d.item = how.item
            d.icon:SetIcon(Data.ItemIcon(how.item))
            notes[#notes + 1] = "Taught by " .. (Data.ItemName(how.item) or "a recipe item (loading its name...)") .. "."
            if has then
                places = itemPlaces(how.item, notes)
                if #places == 0 then notes[#notes + 1] = craftNote(how.item) or "Questie doesn't list where it comes from." end
            end
        elseif how.how == "trainer" then
            notes[#notes + 1] = "Taught by trainers. Not every trainer teaches every recipe, so check their window."
            if has then places, waiting = Src:Trainers(how.line, how.skill) end
            if waiting then notes[#notes + 1] = "Looking for trainers..." end
        else
            notes[#notes + 1] = "Comes with the profession, or from a specialization or quest."
        end
    else
        d.title:SetText("WHERE TO FIND IT")
        d.name:SetText(Data.ItemName(d.item) or "Loading...")
        d.icon:SetIcon(Data.ItemIcon(d.item))
        local held = GW.Bank and GW.Bank:CountOf(d.item) or 0
        d.sub:SetText(held > 0 and (held .. " in the guild bank") or "Not in the guild bank")
        if has then places = itemPlaces(d.item, notes) end
        notes[#notes + 1] = craftNote(d.item)
        if has and #places == 0 and #notes == 0 then notes[1] = "Questie doesn't list where it comes from." end
    end
    d.note:SetText(table.concat(notes, "\n"))
    local top = 74 + (#notes > 0 and math.ceil(d.note:GetStringHeight()) + 10 or 0)
    d.list:ClearAllPoints()
    d.list:SetPoint("TOPLEFT", PAD - 6, -top)
    d.list:SetPoint("BOTTOMRIGHT", -PAD + 6, 52)
    d.list:SetData(places, d.keep)
    d.keep = true
    d.all:SetShown(#places > 0 or GW.MapPins:Any())
    d.all:SetLabel(GW.MapPins:Any() and "Clear map" or "Show all")
    if has then
        d.list:SetEmptyText(waiting and "Looking..." or "No places to show.", "")
        d.foot:SetText("Places from Questie.")
    else
        d.list:SetEmptyText("Places need Questie.", "Install Questie to see trainers, vendors and drops here, with map markers.")
        d.foot:SetText("")
    end
end

local function open()
    win.keep = false
    win:Show()
    win:Raise()
    fill()
end

function Src:OpenLearn(recipe)
    if not self:Learn(recipe) then return end
    win = win or build()
    win.mode, win.recipe, win.item = "learn", recipe, nil
    open()
end

function Src:OpenItem(item)
    if not (item and self:CanFind()) then return end
    win = win or build()
    win.mode, win.recipe, win.item = "item", nil, item
    open()
end

local refill = GW.Debounce(0.3, function() if win and win:IsShown() then fill() end end)
GW:RegisterEvent("GET_ITEM_INFO_RECEIVED", function() if win and win:IsShown() then refill() end end)
GW:On("MAP_PINS_CHANGED", "sources-ui", function() if win and win:IsShown() then fill() end end)
GW:On("SOURCES_READY", "sources-ui", function() if win and win:IsShown() then fill() end end)
