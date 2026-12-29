local _, ns = ...
local GW = ns.GW

local Price = {}
GW.Price = Price

local GOLD = "|TInterface\\MoneyFrame\\UI-GoldIcon:0:0:2:0|t"
local SILVER = "|TInterface\\MoneyFrame\\UI-SilverIcon:0:0:2:0|t"
local COPPER = "|TInterface\\MoneyFrame\\UI-CopperIcon:0:0:2:0|t"
local KEEP = 120

Price.CUT = 0.05
Price.ORDERS = { "tsm-auc", "auc-tsm", "tsm", "auc" }
Price.ORDER_NAMES = { ["tsm-auc"] = "TSM first", ["auc-tsm"] = "Auctionator first", tsm = "TSM only", auc = "Auctionator only" }

function Price.Order()
    local id = GW.settings and GW.settings.priceOrder
    return Price.ORDER_NAMES[id] and id or Price.ORDERS[1]
end

function Price.Short(c)
    c = math.floor(tonumber(c) or 0)
    local g, s, k = math.floor(c / 10000), math.floor((c % 10000) / 100), c % 100
    if g > 0 then
        local gs = BreakUpLargeNumbers and BreakUpLargeNumbers(g) or tostring(g)
        return s > 0 and (gs .. GOLD .. " " .. s .. SILVER) or (gs .. GOLD)
    end
    if s > 0 then return k > 0 and (s .. SILVER .. " " .. k .. COPPER) or (s .. SILVER) end
    return k .. COPPER
end

function Price.Signed(c)
    c = tonumber(c) or 0
    if c < 0 then return "|cffe0604c-" .. Price.Short(-c) .. "|r" end
    return "|cff5cdb78+" .. Price.Short(c) .. "|r"
end

function Price.Vendor(id)
    local info = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if not info then return nil end
    local sell = select(11, info(id))
    return (sell and sell > 0) and sell or nil
end

local function tsm(source, id)
    local api = rawget(_G, "TSM_API")
    if not (api and api.GetCustomPriceValue) then return nil end
    local ok, v = pcall(api.GetCustomPriceValue, source, "i:" .. id)
    return ok and type(v) == "number" and v > 0 and v or nil
end

local function auctionator(name, id)
    local A = rawget(_G, "Auctionator")
    local fn = A and A.API and A.API.v1 and A.API.v1[name]
    if not fn then return nil end
    local ok, v = pcall(fn, "Guild Workshop", id)
    return ok and type(v) == "number" and v > 0 and v or nil
end

function Price.Auction(id)
    for kind in Price.Order():gmatch("%a+") do
        if kind == "tsm" then
            local v = tsm("dbmarket", id)
            if v then return v, "TSM market value" end
            v = tsm("dbminbuyout", id)
            if v then return v, "TSM min buyout" end
        else
            local v = auctionator("GetAuctionPriceByItemID", id)
            if v then return v, "Auctionator" end
        end
    end
    return nil
end

function Price.FromVendor(id)
    return tsm("vendorbuy", id) or auctionator("GetVendorPriceByItemID", id)
end

function Price.HasAuctionSource()
    local order = Price.Order()
    return (order:find("tsm") and rawget(_G, "TSM_API") ~= nil)
        or (order:find("auc") and rawget(_G, "Auctionator") ~= nil) or false
end

local buyCache, craftCache, cachedAt = {}, {}, 0
local function fresh()
    local t = GetTime()
    if t - cachedAt > KEEP then
        buyCache, craftCache, cachedAt = {}, {}, t
    end
end

function Price.StepOrder(by)
    local at, n = 1, #Price.ORDERS
    for i, id in ipairs(Price.ORDERS) do if id == Price.Order() then at = i end end
    GW.settings.priceOrder = Price.ORDERS[(at - 1 + by) % n + 1]
    buyCache, craftCache = {}, {}
end

function Price.Buy(id)
    fresh()
    local hit = buyCache[id]
    if hit == nil then
        local shop, ah = Price.FromVendor(id), Price.Auction(id)
        if shop and (not ah or shop <= ah) then hit = { shop, "vendor" }
        elseif ah then hit = { ah, "auction" }
        else hit = false end
        buyCache[id] = hit
    end
    if hit then return hit[1], hit[2] end
end

function Price.Craft(recipe)
    if not Price.HasAuctionSource() then return nil end
    fresh()
    local hit = craftCache[recipe]
    if hit ~= nil then return hit or nil end
    local info = GW.Data:RecipeInfo(recipe)
    if not (info.reagents and #info.reagents > 0) then return nil end
    local out = { cost = 0, missing = 0, parts = {} }
    for _, r in ipairs(info.reagents) do
        local each, from = Price.Buy(r.itemID)
        local n = r.count or 1
        out.parts[#out.parts + 1] = { id = r.itemID, n = n, total = each and each * n, from = from }
        if each then out.cost = out.cost + each * n else out.missing = out.missing + 1 end
    end
    if info.out and info.out > 0 and not GW.Data.Enchant(info.out) then
        local each, src = Price.Auction(info.out)
        if each then
            out.sell, out.source = each * (info.outCount or 1), src
            if out.missing == 0 then out.profit = math.floor(out.sell * (1 - Price.CUT)) - out.cost end
        end
    end
    craftCache[recipe] = out
    return out
end
