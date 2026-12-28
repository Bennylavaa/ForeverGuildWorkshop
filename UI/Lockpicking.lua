local _, ns = ...
local GW = ns.GW
local Kit = GW.Kit

local MAX_NAMES = 4
local BOXES = {
    [4632] = 1, [4633] = 25, [4634] = 70, [4636] = 125, [4637] = 175, [4638] = 225,
    [5758] = 225, [5759] = 225, [5760] = 225,
    [16882] = 1, [16883] = 70, [16884] = 175, [16885] = 250,
}

local function plain(text)
    if type(text) ~= "string" or GW.IsSecret(text) then return nil end
    return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end

local function skillNeeded(data)
    local word = rawget(_G, "LOCKED")
    if type(word) ~= "string" or type(data) ~= "table" or type(data.lines) ~= "table" then return nil end
    local locked = false
    for _, line in ipairs(data.lines) do
        local text = plain(line.leftText)
        if locked then
            local n = text and tonumber(text:match("%((%d+)%)"))
            return n or BOXES[data.id]
        elseif text == word then
            locked = true
        end
    end
    return locked and BOXES[data.id] or nil
end

local function names(list)
    local parts = {}
    for i = 1, math.min(MAX_NAMES, #list) do
        local e = list[i]
        parts[i] = e.online and ("|cff" .. GW.ClassHex("ROGUE") .. e.name .. "|r") or ("|cff808080" .. e.name .. "|r")
    end
    if #list > MAX_NAMES then parts[#parts + 1] = "|cffa0a0a0+" .. (#list - MAX_NAMES) .. "|r" end
    return table.concat(parts, ", ")
end

local function rogues(need)
    local sure = {}
    for key, m in pairs(GW.Roster.byKey) do
        if m.class == "ROGUE" then
            local skill = GW.Character:LockOf(key)
            if skill and skill >= need then
                sure[#sure + 1] = { name = m.name or key, online = m.online or key == GW.Roster:OwnKey(), skill = skill }
            end
        end
    end
    local function order(a, b)
        if a.online ~= b.online then return a.online end
        if a.skill ~= b.skill then return a.skill > b.skill end
        return a.name < b.name
    end
    table.sort(sure, order)
    return sure
end

local function addRogues(tooltip, data)
    if GW.settings.lockpick == false or not GW:Store() then return end
    local need = skillNeeded(data)
    if not need then return end
    local sure = rogues(need)
    local head = "|cff" .. Kit.Hex(Kit.C.accent)
    tooltip:AddLine(" ")
    if #sure > 0 then
        tooltip:AddLine(head .. "Guild rogues who can open it:|r " .. names(sure), 1, 1, 1, true)
    else
        tooltip:AddLine(head .. "Guild rogues who can open it:|r |cff808080none|r", 1, 1, 1)
    end
    tooltip:Show()
end

GW:On("LOGIN", "lockpicking", function()
    if not (TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType) then return end
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
        if tooltip == GameTooltip or tooltip == ItemRefTooltip then GW.SafeCall(addRogues, tooltip, data) end
    end)
end)
