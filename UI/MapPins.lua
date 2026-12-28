local _, ns = ...
local GW = ns.GW
local Kit = GW.Kit
local UI = GW.UI
local Src = GW.Sources

local Pins = {}
GW.MapPins = Pins

local MAX_DRAWN = 1000
local COLORS = {
    { 1.00, 0.55, 0.15 }, { 0.30, 0.80, 1.00 }, { 0.45, 0.95, 0.40 }, { 1.00, 0.40, 0.65 }, { 1.00, 0.90, 0.30 },
    { 0.70, 0.55, 1.00 }, { 0.25, 0.95, 0.80 }, { 1.00, 0.35, 0.30 }, { 0.80, 0.85, 0.90 }, { 0.75, 0.60, 0.35 },
}
local ZONE = (Enum and Enum.UIMapType and Enum.UIMapType.Zone) or 3

local sets, order = {}, {}
local colorOf, colorsUsed = {}, 0
local layer, clearButton
local dots, drawn = {}, 0
local last = {}

local function keyOf(place, title)
    return table.concat({ title or "", place.kind or "", place.name or "", place.sub or "", place.zone or "" }, "|")
end

local function color(name)
    if not colorOf[name] then
        colorOf[name] = COLORS[colorsUsed % #COLORS + 1]
        colorsUsed = colorsUsed + 1
    end
    return colorOf[name]
end

local function canvasOf()
    local map = rawget(_G, "WorldMapFrame")
    local scroll = map and map.ScrollContainer
    return map, scroll, scroll and scroll.Child
end

local function stitched()
    local api = rawget(_G, "OpenMapAPI")
    if type(api) ~= "table" or type(api.IsStitched) ~= "function" then return nil end
    local ok, on = pcall(api.IsStitched)
    return ok and on and api or nil
end

local function place(spot, shown, open)
    if open then
        local ok, u, v = pcall(open.WorldFromMap, spot.map, spot.x, spot.y)
        if not ok or not u then return nil end
        local ok2, x, y = pcall(open.MapFromWorld, shown, u, v)
        if ok2 and type(x) == "number" and type(y) == "number" then return x, y end
        return nil
    end
    if spot.map == shown then return spot.x, spot.y end
    if not (C_Map.GetWorldPosFromMapPos and C_Map.GetMapPosFromWorldPos and CreateVector2D) then return nil end
    local ok, continent, world = pcall(C_Map.GetWorldPosFromMapPos, spot.map, CreateVector2D(spot.x, spot.y))
    if not (ok and world) then return nil end
    local ok2, _, pos = pcall(C_Map.GetMapPosFromWorldPos, continent, world, shown)
    if not (ok2 and pos) then return nil end
    local x, y = pos:GetXY()
    if GW.IsSecret(x, y) or type(x) ~= "number" or x < 0 or x > 1 or y < 0 or y > 1 then return nil end
    return x, y
end

local function resize()
    local _, scroll = canvasOf()
    if not scroll then return end
    local scale = scroll.GetCanvasScale and scroll:GetCanvasScale() or (scroll.Child and scroll.Child:GetScale()) or 1
    if type(scale) ~= "number" or scale <= 0 then scale = 1 end
    local px = drawn > 600 and 7 or drawn > 250 and 9 or 11
    for i = 1, drawn do
        local d = dots[i]
        local s = (d.many and 15 or px) * (d.big and 1.35 or 1) / scale
        d:SetSize(s, s)
        d.back:SetSize(s * 1.35, s * 1.35)
    end
end

local function hover(on)
    for i = 1, drawn do
        local d = dots[i]
        local same = not on or d.spot.name == on
        d:SetAlpha(same and 1 or 0.2)
        d.big = on ~= nil and same or nil
    end
    resize()
end

local function dot(i)
    local d = dots[i]
    if d then return d end
    d = CreateFrame("Button", nil, layer)
    d.back = d:CreateTexture(nil, "BACKGROUND")
    d.back:SetTexture(Kit.CIRCLE)
    d.back:SetVertexColor(0, 0, 0, 0.9)
    d.back:SetPoint("CENTER")
    d.fill = d:CreateTexture(nil, "ARTWORK")
    d.fill:SetTexture(Kit.CIRCLE)
    d.fill:SetAllPoints()
    d:RegisterForClicks("LeftButtonUp")
    d:SetScript("OnEnter", function(self)
        local s = self.spot
        if not s then return end
        hover(s.name)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(s.name, 1, 0.82, 0)
        if s.sub and s.sub ~= "" then GameTooltip:AddLine(s.sub, 0.85, 0.85, 0.85) end
        if s.entrance then GameTooltip:AddLine("Inside " .. s.entrance .. ". This is the way in.", 0.85, 0.85, 0.85) end
        if self.set and self.set.title and self.set.title ~= s.name then GameTooltip:AddLine("For " .. self.set.title, 1, 1, 1) end
        if self.many then
            GameTooltip:AddLine(self.many .. " spots in this zone. Open its map to see each one.", 0.6, 0.6, 0.65)
        else
            GameTooltip:AddLine(string.format("%.1f, %.1f", s.x * 100, s.y * 100), 0.6, 0.6, 0.65)
        end
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Click: set a waypoint", 0.4, 0.8, 1)
        GameTooltip:AddLine("Shift-click: remove these pins", 0.4, 0.8, 1)
        GameTooltip:Show()
    end)
    d:SetScript("OnLeave", function() GameTooltip:Hide(); hover(nil) end)
    d:SetScript("OnClick", function(self)
        if not self.spot then return end
        if IsShiftKeyDown() then
            GameTooltip:Hide()
            Pins:Remove(self.set.key)
        else
            Src:Waypoint(self.spot)
        end
    end)
    dots[i] = d
    return d
end

local function draw()
    local map, _, canvas = canvasOf()
    if not (layer and canvas) then return end
    local shown = map.GetMapID and map:GetMapID()
    local w, h = canvas:GetWidth() or 0, canvas:GetHeight() or 0
    local open = stitched()
    local top = open and open.ArtTopLevel and tonumber((select(2, pcall(open.ArtTopLevel)))) or 0
    layer:SetFrameLevel(math.max((canvas:GetFrameLevel() or 1) + 7, top + 2))
    local used = 0
    if type(shown) == "number" and w > 0 then
        local info = C_Map.GetMapInfo and C_Map.GetMapInfo(shown)
        local wide = info and info.mapType and info.mapType < ZONE
        local list = {}
        for _, key in ipairs(order) do
            local set, groups = sets[key], {}
            for _, s in ipairs(set.spots) do
                local x, y = place(s, shown, open)
                if x then
                    if wide then
                        local id = s.map .. "|" .. s.name
                        local g = groups[id]
                        if not g then g = { spot = s, set = set, x = 0, y = 0, n = 0 }; groups[id] = g; list[#list + 1] = g end
                        g.x, g.y, g.n = g.x + x, g.y + y, g.n + 1
                    else
                        list[#list + 1] = { spot = s, set = set, x = x, y = y, n = 1 }
                    end
                end
            end
        end
        local skip = math.max(1, #list / MAX_DRAWN)
        local at = 1
        while at <= #list do
            local e = list[math.floor(at)]
            used = used + 1
            local d = dot(used)
            d.spot, d.set, d.many, d.big = e.spot, e.set, e.n > 1 and e.n or nil, nil
            local c = color(e.spot.name)
            d.fill:SetVertexColor(c[1], c[2], c[3])
            d:SetAlpha(1)
            d:ClearAllPoints()
            d:SetPoint("CENTER", layer, "TOPLEFT", e.x / e.n * w, -e.y / e.n * h)
            d:Show()
            at = at + skip
        end
    end
    for i = used + 1, #dots do dots[i]:Hide(); dots[i].spot = nil end
    drawn = used
    resize()
    clearButton:SetShown(#order > 0)
end

local function ensureLayer()
    if layer then return true end
    local map, scroll, canvas = canvasOf()
    if not canvas then return false end
    layer = CreateFrame("Frame", nil, canvas)
    layer:SetAllPoints(canvas)
    local wait = 0
    layer:SetScript("OnUpdate", function(_, dt)
        wait = wait - dt
        if wait > 0 then return end
        wait = 0.05
        local id, width, open = map.GetMapID and map:GetMapID(), canvas:GetWidth(), stitched() ~= nil
        local scale = canvas:GetEffectiveScale()
        if last.dirty or last.id ~= id or last.width ~= width or last.open ~= open then
            last.dirty, last.id, last.width, last.open, last.scale = nil, id, width, open, scale
            draw()
        elseif last.scale ~= scale then
            last.scale = scale
            resize()
        end
    end)
    clearButton = Kit.Button(scroll, "Clear Workshop pins", 136, 22, "ghost")
    clearButton:SetPoint("BOTTOM", scroll, "BOTTOM", 0, 12)
    clearButton:SetFrameLevel((scroll:GetFrameLevel() or 1) + 500)
    clearButton:SetScript("OnClick", function() Pins:Clear() end)
    clearButton:Hide()
    return true
end

local function changed()
    last.dirty = true
    if clearButton then clearButton:SetShown(#order > 0) end
    GW:Fire("MAP_PINS_CHANGED")
end

Pins.Color = color
function Pins:Any() return #order > 0 end
function Pins:Spots()
    local out = {}
    for _, key in ipairs(order) do
        for _, s in ipairs(sets[key].spots) do out[#out + 1] = { spot = s, set = sets[key] } end
    end
    return out
end
function Pins:Has(p, title) return sets[keyOf(p, title)] ~= nil end

function Pins:Remove(key)
    if not sets[key] then return end
    sets[key] = nil
    for i, k in ipairs(order) do if k == key then table.remove(order, i) break end end
    if #order == 0 then colorOf, colorsUsed = {}, 0 end
    changed()
end

function Pins:Hide(p, title) self:Remove(keyOf(p, title)) end

function Pins:Clear()
    sets, order, colorOf, colorsUsed = {}, {}, {}, 0
    changed()
end

local function bestMap(places)
    local here = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    local count, best = {}, nil
    for _, p in ipairs(places) do
        for _, s in ipairs(sets[p] and sets[p].spots or {}) do
            if s.map == here then return here end
            count[s.map] = (count[s.map] or 0) + 1
            if not best or count[s.map] > count[best] then best = s.map end
        end
    end
    return best
end

local stepped, mapHooked = nil, false
local function stepAside(map)
    if not mapHooked then
        mapHooked = true
        map:HookScript("OnHide", function()
            local back = stepped
            stepped = nil
            for _, f in ipairs(back or {}) do f:Show() end
        end)
    end
    local away = stepped or {}
    for _, f in ipairs({ UI.frame, rawget(_G, "ForeverGuildWorkshopSources") }) do
        if f and f:IsShown() then
            away[#away + 1] = f
            f:Hide()
        end
    end
    stepped = away
end

local function openMap(id)
    if InCombatLockdown and InCombatLockdown() then
        GW.Print("the pins are on your map. Open it to see them.")
        return
    end
    if C_Map.OpenWorldMap then pcall(C_Map.OpenWorldMap, id)
    elseif OpenWorldMap then pcall(OpenWorldMap, id) end
    local function settle()
        local map = rawget(_G, "WorldMapFrame")
        if not (map and map:IsShown()) then return false end
        if map.GetMapID and map:GetMapID() ~= id and map.SetMapID then pcall(map.SetMapID, map, id) end
        stepAside(map)
        return true
    end
    if not settle() then C_Timer.After(0.1, settle) end
end

function Pins:Show(places, title)
    if not ensureLayer() then GW.Print("open your world map once, then try again.") return end
    local keys = {}
    for _, p in ipairs(places) do
        local key = keyOf(p, title)
        if not sets[key] then
            local spots = Src:Spots(p)
            if #spots > 0 then
                sets[key] = { key = key, title = title, spots = spots }
                order[#order + 1] = key
            end
        end
        if sets[key] then keys[#keys + 1] = key end
    end
    local id = bestMap(keys)
    if not id then GW.Print("there's no map for that place.") return end
    changed()
    openMap(id)
end
