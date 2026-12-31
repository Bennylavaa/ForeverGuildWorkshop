local _, ns = ...
local GW = ns.GW
local Kit = GW.Kit
local C = Kit.C

local Extras = {}
GW.Extras = Extras

local W, PAD, STEP = 440, 20, 40
local NAME = "ForeverGuildWorkshopExtras"
local ROWS = {
    { "whereLearn", "Where to learn recipes", "Adds a button to recipes. Places and map markers need Questie." },
    { "whereMats", "Where to find materials", "Right-click a reagent, or click its map icon. Needs Questie." },
    { "miniPins", "Map pins on the minimap too", "Shows nearby spots on the minimap while you have pins on your map." },
    { "craftProfit", "Craft profit", "Material cost, sale price and profit. Needs TSM or Auctionator." },
    { "lockpick", "Lockpicking on lockboxes", "Shows which guild rogues can open a locked box, on its tooltip." },
    { "tryOn", "Ctrl-click to try gear on", "Opens the dressing room from recipes, orders and the bank." },
    { "cdReady", "Cooldown reminder", "A chat line when your Mooncloth or transmute is ready, on your alts too." },
}

local dialog

local function refresh()
    for id, check in pairs(dialog.checks) do check:SetChecked(GW.settings[id] ~= false) end
    dialog.source:SetText(GW.Price.ORDER_NAMES[GW.Price.Order()])
    local yes, no = "|cff" .. Kit.Hex(C.good) .. "found|r", "|cff" .. Kit.Hex(C.faint) .. "not found|r"
    dialog.note:SetText("Questie: " .. (GW.Sources:HasPlaces() and yes or no)
        .. "     TSM: " .. (rawget(_G, "TSM_API") and yes or no)
        .. "     Auctionator: " .. (rawget(_G, "Auctionator") and yes or no))
end

local function build()
    local d = CreateFrame("Frame", NAME, UIParent)
    Kit.Scaled(d)
    d:SetSize(W, 138 + (#ROWS + 1) * STEP)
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
    tinsert(UISpecialFrames, NAME)
    Kit.Shadow(d)
    d.bg = Kit.Tex(d, "BACKGROUND", C.panel)
    d.bg:SetAllPoints()
    Kit.Border(d, { 0, 0, 0, 1 })
    local accent = Kit.Tex(d, "ARTWORK", C.accent, 0.8)
    accent:SetHeight(2)
    accent:SetPoint("TOPLEFT", 1, -1)
    accent:SetPoint("TOPRIGHT", -1, -1)

    local title = Kit.Text(d, 15, C.text)
    title:SetPoint("TOPLEFT", PAD, -16)
    title:SetText("Crafting extras")
    local intro = Kit.Text(d, 11, C.dim)
    intro:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)
    intro:SetText("Untick anything you don't want to see.")

    d.checks = {}
    local y = -66
    for _, row in ipairs(ROWS) do
        local id = row[1]
        local check = Kit.Check(d, row[2], function(on)
            GW.settings[id] = on and true or false
            refresh()
            if id == "miniPins" then GW:Fire("MAP_PINS_CHANGED") end
            if GW.UI and GW.UI.Refresh then GW.UI:Refresh() end
        end)
        check:SetPoint("TOPLEFT", PAD, y)
        local desc = Kit.Text(d, 10, C.faint)
        desc:SetPoint("TOPLEFT", check, "BOTTOMLEFT", 21, 0)
        desc:SetWidth(W - 2 * PAD - 21)
        desc:SetText(row[3])
        d.checks[id] = check
        y = y - STEP
    end

    local label = Kit.Text(d, 12, C.text)
    label:SetPoint("TOPLEFT", PAD + 21, y - 4)
    label:SetText("Auction prices from")
    local about = Kit.Text(d, 10, C.faint)
    about:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 0, -4)
    about:SetText("Your craft profit and bank list.")
    local function step(by)
        GW.Price.StepOrder(by)
        refresh()
        if GW.UI and GW.UI.Refresh then GW.UI:Refresh() end
    end
    local after = Kit.Button(d, ">", 24, 22, "ghost")
    after:SetPoint("TOPRIGHT", -PAD, y - 4)
    after:SetScript("OnClick", function() step(1) end)
    d.source = Kit.Text(d, 11, C.accent, { justify = "CENTER" })
    d.source:SetPoint("RIGHT", after, "LEFT", -4, 0)
    d.source:SetWidth(112)
    local before = Kit.Button(d, "<", 24, 22, "ghost")
    before:SetPoint("RIGHT", d.source, "LEFT", -4, 0)
    before:SetScript("OnClick", function() step(-1) end)
    about:SetWidth(W - 2 * PAD - 21 - 178)

    d.note = Kit.Text(d, 10, C.dim)
    d.note:SetPoint("BOTTOMLEFT", PAD, 20)
    local done = Kit.Button(d, "Close", 80, 24, "ghost")
    done:SetPoint("BOTTOMRIGHT", -PAD, 14)
    done:SetScript("OnClick", function() d:Hide() end)
    return d
end

function Extras:Open()
    dialog = dialog or build()
    if dialog:IsShown() then dialog:Hide(); return end
    refresh()
    dialog:Show()
    dialog:Raise()
end
