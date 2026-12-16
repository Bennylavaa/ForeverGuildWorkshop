local _, ns = ...
local GW = ns.GW

local Gear = {}
GW.Gear = Gear

local iface = select(4, GetBuildInfo()) or 0
local isRetail = WOW_PROJECT_MAINLINE ~= nil and WOW_PROJECT_ID == WOW_PROJECT_MAINLINE and iface >= 100000
Gear.SLOTS = isRetail and { 1, 3, 5, 7, 8, 11, 12, 16, 17 } or { 1, 3, 5, 7, 8, 9, 10, 15, 16, 17 }
Gear.SLOT_NAMES = { [1] = "Head", [3] = "Shoulder", [5] = "Chest", [7] = "Legs", [8] = "Feet", [9] = "Wrist",
    [10] = "Hands", [11] = "Ring", [12] = "Ring", [15] = "Back", [16] = "Main hand", [17] = "Off hand" }
local OFF_HAND = 17
local FUTURE = 300
local now = GW.Now

local DIGITS = "0123456789abcdefghijklmnopqrstuvwxyz"
local function b36(n)
    n = math.floor(tonumber(n) or 0)
    if n <= 0 then return "0" end
    local s = ""
    while n > 0 do
        local d = n % 36
        s = DIGITS:sub(d + 1, d + 1) .. s
        n = (n - d) / 36
    end
    return s
end

local function store()
    local s = GW:Store()
    if not s then return nil end
    s.gear = s.gear or {}
    return s
end

local function me() return GW.Roster:OwnKey() end

local function isWeapon(itemId)
    local info = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not info then return true end
    local _, _, _, _, _, classId = info(itemId)
    return classId == 2
end

function Gear.ReadMine()
    local out = {}
    for _, slot in ipairs(Gear.SLOTS) do
        local link = GetInventoryItemLink("player", slot)
        local id, ench
        if link then id, ench = link:match("item:(%d+):(%-?%d*)") end
        id, ench = tonumber(id), tonumber(ench) or 0
        if id and (slot ~= OFF_HAND or isWeapon(id)) then out[slot] = { i = id, e = ench } end
    end
    return out
end

local function encode(slots)
    local parts = {}
    for _, slot in ipairs(Gear.SLOTS) do
        local g = slots[slot]
        if g then parts[#parts + 1] = slot .. "." .. g.i .. "." .. g.e end
    end
    return table.concat(parts, ";")
end

local function take(key, at, text)
    local s = store()
    at = tonumber(at)
    if not (s and key and at and at > 0) then return false end
    at = math.min(at, now() + FUTURE)
    local old = s.gear[key]
    if old and (old.at or 0) >= at then return false end
    local slots, n = {}, 0
    for part in tostring(text or ""):gmatch("[^;]+") do
        local slot, id, ench = part:match("^(%d+)%.(%d+)%.(%d+)$")
        slot, id, ench = tonumber(slot), tonumber(id), tonumber(ench)
        n = n + 1
        if n > 20 then return false end
        if slot and id and Gear.SLOT_NAMES[slot] then slots[slot] = { i = id, e = ench } end
    end
    s.gear[key] = { at = at, slots = slots }
    GW:Fire("PROFILES_CHANGED", key)
    return true
end

function Gear:Missing(key)
    local s = store()
    local g = s and key and s.gear[key]
    if key and key == me() and not g then
        g = { slots = Gear.ReadMine() }
    end
    if not g then return nil end
    local missing = {}
    for _, slot in ipairs(Gear.SLOTS) do
        local e = g.slots[slot]
        if e and (e.e or 0) == 0 then missing[#missing + 1] = Gear.SLOT_NAMES[slot] end
    end
    return missing
end

function Gear:Slots(key)
    local s = store()
    local g = s and key and s.gear[key]
    if not g then return nil end
    local out = {}
    for _, slot in ipairs(Gear.SLOTS) do
        local e = g.slots[slot]
        if e then out[#out + 1] = { slot = slot, name = Gear.SLOT_NAMES[slot], item = "item:" .. e.i .. ":" .. e.e, ok = (e.e or 0) > 0 } end
    end
    return out, g.at
end

local lastSent, lastText = 0, nil

function Gear:PublishMine(force)
    local key = me()
    if not (key and IsInGuild()) then return end
    local text = encode(Gear.ReadMine())
    if not force and text == lastText then return end
    lastText, lastSent = text, now()
    local at = math.max(now(), (((store() or { gear = {} }).gear[key] or {}).at or 0) + 1)
    take(key, at, text)
    GW.Comm:Send("E^g^" .. b36(at) .. "^" .. text)
end

Gear.PublishSoon = GW.Debounce(20, function() Gear:PublishMine() end)

function Gear:Relay(from)
    local s = store()
    if not s then return end
    local m = me()
    for key, g in pairs(s.gear) do
        if key ~= m and (g.at or 0) > from and g.slots and GW.Roster:Get(key) and not GW.Comm:OnlineWithWorkshop(key) then
            GW.Comm:Send("E^d^" .. key .. "^" .. b36(g.at) .. "^" .. encode(g.slots))
        end
    end
end

local ownPending, relay = false, nil
function Gear:OnMessage(by, body)
    local sub, rest = body:match("^(%a+)%^?(.*)$")
    if sub == "g" then
        local at, text = rest:match("^(%w+)%^(.*)$")
        if at then take(by, tonumber(at, 36), text) end
    elseif sub == "d" then
        relay = nil
        local key, at, text = rest:match("^([^%^]+)%^(%w+)%^(.*)$")
        key = key and GW.Roster:Resolve(key)
        if key and key ~= me() then take(key, tonumber(at, 36), text) end
    elseif sub == "ask" then
        if not ownPending then
            ownPending = true
            C_Timer.After(math.random(50, 250) / 10, function()
                ownPending = false
                if now() - lastSent >= 20 then Gear:PublishMine(true) end
            end)
        end
        local from = rest ~= "" and tonumber(rest, 36) or nil
        if from then
            if relay then relay.since = math.min(relay.since, from)
            else
                local token = { since = from }
                relay = token
                C_Timer.After(math.random(60, 160) / 10, function()
                    if relay ~= token then return end
                    relay = nil
                    Gear:Relay(token.since)
                end)
            end
        end
    end
end

GW:RegisterEvent("PLAYER_EQUIPMENT_CHANGED", function() Gear.PublishSoon() end)

GW:On("LOGIN", "gear", function()
    C_Timer.After(math.random(25, 40), function()
        if not IsInGuild() then return end
        Gear:PublishMine(true)
        GW.Comm:Send("E^ask^" .. b36(GW.Comm:Since()))
    end)
end)
