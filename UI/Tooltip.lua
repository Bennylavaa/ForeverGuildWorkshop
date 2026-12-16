local _, ns = ...
local GW = ns.GW
local Kit = GW.Kit

local MAX_NAMES = 4

local function itemIdOf(tooltip, data)
    if data and type(data.id) == "number" then return data.id end
    if tooltip.GetItem then
        local _, link = tooltip:GetItem()
        return link and tonumber(link:match("item:(%d+)"))
    end
end

local function addLines(tooltip, data)
    if not (GW.settings and GW.settings.tooltip and GW:Store()) then return end
    if tooltip.gwDone then return end
    local itemID = itemIdOf(tooltip, data)
    if not itemID then return end
    local keys = GW.Data:CraftersForItem(itemID)
    local held = GW.Bank and GW.Bank:CountOf(itemID) or 0
    if #keys == 0 and held == 0 then return end
    tooltip.gwDone = true
    tooltip:AddLine(" ")
    if #keys > 0 then
        local list = GW.Data:SortCrafters(keys)
        local parts = {}
        for i = 1, math.min(MAX_NAMES, #list) do
            local e = list[i]
            parts[i] = e.online and ("|cff" .. GW.ClassHex(e.class) .. e.name .. "|r") or ("|cff808080" .. e.name .. "|r")
        end
        local text = table.concat(parts, ", ")
        if #list > MAX_NAMES then text = text .. " |cffa0a0a0+" .. (#list - MAX_NAMES) .. "|r" end
        tooltip:AddLine("|cff" .. Kit.Hex(Kit.C.accent) .. "Guild crafters:|r " .. text, 1, 1, 1, true)
    end
    if held > 0 then
        tooltip:AddLine("|cff" .. Kit.Hex(Kit.C.accent) .. "Guild bank:|r " .. held, 1, 1, 1)
    end
    tooltip:Show()
end

local function clear(tooltip) tooltip.gwDone = nil end

GW:On("LOGIN", "tooltip", function()
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
            if tooltip == GameTooltip or tooltip == ItemRefTooltip then
                clear(tooltip)
                addLines(tooltip, data)
            end
        end)
    else
        for _, tt in ipairs({ GameTooltip, ItemRefTooltip }) do
            if tt then
                tt:HookScript("OnTooltipSetItem", function(self) addLines(self) end)
                tt:HookScript("OnTooltipCleared", clear)
            end
        end
    end
end)
