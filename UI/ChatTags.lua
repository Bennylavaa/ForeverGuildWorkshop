local _, ns = ...
local GW = ns.GW
local Kit = GW.Kit
local C = Kit.C
local Tags = GW.ChatTags

local W, PAD = 420, 20
local NAME = "ForeverGuildWorkshopChatTags"

local ROWS = {
    { "main", "Main's name", "On alts only, like (Gurky)." },
    { "role", "Role icon", "Tank, healer or damage, from the spec they set or their talents." },
    { "level", "Level", "Their level, like [60]." },
    { "new", "New member", "A murloc for their first 7 days. Not on older members' alts." },
    { "birthday", "Birthday cake", "From 3 days before to 3 days after, on all their characters." },
    { "craft", "You can make it", "A hammer after links to things your characters can craft." },
}

local dialog

local function guildOSTags()
    local other = rawget(_G, "GuildOS")
    local db = type(other) == "table" and rawget(other, "db")
    local cfg = type(db) == "table" and db.chatTweaks
    return type(cfg) == "table" and cfg.enabled == true
end

local function refresh()
    local cfg = Tags:Settings()
    for id, check in pairs(dialog.checks) do check:SetChecked(cfg[id]) end
    local tags = Tags.Compose({
        new = true, birthday = true, role = GW.Character.RoleIcon("d", 14), level = 60,
        main = "Gurky", mainClass = "PRIEST",
    }, cfg)
    dialog.preview:SetText("|cff40ff40[|r|cff" .. GW.ClassHex("WARLOCK") .. "Benny Lavaa|r|cff40ff40]: " .. (tags ~= "" and (tags .. " ") or "") .. "need a|r |cffffffff[Mooncloth]|r"
        .. (cfg.craft and Tags.HAMMER or ""))
    dialog.note:SetText(guildOSTags()
        and "GuildOS is adding its own chat tags too, so you may see some twice. Turn its tags off in GuildOS's settings."
        or "Only you see these. Nothing extra is sent to chat.")
end

local function build()
    local d = CreateFrame("Frame", NAME, UIParent)
    Kit.Scaled(d)
    d:SetSize(W, 196 + #ROWS * 38)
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
    title:SetText("Chat tags")
    local intro = Kit.Text(d, 11, C.dim, { wrap = true })
    intro:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)
    intro:SetWidth(W - 2 * PAD)
    intro:SetText("Shown before a guildmate's message in guild and officer chat.")

    local box = Kit.Panel(d, C.bg, C.border)
    box:SetPoint("TOPLEFT", PAD, -62)
    box:SetPoint("RIGHT", -PAD, 0)
    box:SetHeight(32)
    d.preview = Kit.Text(box, 12, C.text)
    d.preview:SetPoint("LEFT", 10, 0)
    d.preview:SetPoint("RIGHT", -10, 0)

    d.checks = {}
    local y = -108
    for _, row in ipairs(ROWS) do
        local id = row[1]
        local check = Kit.Check(d, row[2], function(on) Tags:Set(id, on); refresh() end)
        check:SetPoint("TOPLEFT", PAD, y)
        local desc = Kit.Text(d, 10, C.faint)
        desc:SetPoint("TOPLEFT", check, "BOTTOMLEFT", 21, 0)
        desc:SetWidth(W - 2 * PAD - 21)
        desc:SetText(row[3])
        d.checks[id] = check
        y = y - 38
    end

    d.note = Kit.Text(d, 10, C.dim, { wrap = true })
    d.note:SetPoint("BOTTOMLEFT", PAD, 50)
    d.note:SetWidth(W - 2 * PAD)
    local done = Kit.Button(d, "Close", 80, 24, "ghost")
    done:SetPoint("BOTTOMRIGHT", -PAD, 14)
    done:SetScript("OnClick", function() d:Hide() end)
    return d
end

function Tags:Open()
    dialog = dialog or build()
    if dialog:IsShown() then dialog:Hide(); return end
    refresh()
    dialog:Show()
    dialog:Raise()
end
