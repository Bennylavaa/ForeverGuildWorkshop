local _, ns = ...
local GW = ns.GW
local Kit = GW.Kit
local Src = GW.Sources
local Pins = GW.MapPins

local SIZE, MAX_DOTS = 9, 200
local MOVE_EVERY, LOOK_EVERY = 0.03, 0.5

local holder
local dots, near, all = {}, {}, {}

local function wanted()
    return GW.settings and GW.settings.miniPins ~= false and Pins:Any()
        and C_Minimap ~= nil and C_Minimap.GetViewRadius ~= nil and UnitPosition ~= nil
end

local function locate(spot)
    if spot.located then return spot.north ~= nil end
    spot.located = true
    if not (C_Map and C_Map.GetWorldPosFromMapPos and CreateVector2D) then return false end
    local ok, continent, world = pcall(C_Map.GetWorldPosFromMapPos, spot.map, CreateVector2D(spot.x, spot.y))
    if not (ok and world) then return false end
    spot.continent, spot.north, spot.west = continent, world:GetXY()
    return spot.north ~= nil
end

local function dot(i)
    local d = dots[i]
    if d then return d end
    d = CreateFrame("Button", nil, holder)
    d:SetSize(SIZE, SIZE)
    d.back = d:CreateTexture(nil, "BACKGROUND")
    d.back:SetTexture(Kit.CIRCLE)
    d.back:SetVertexColor(0, 0, 0, 0.9)
    d.back:SetPoint("CENTER")
    d.back:SetSize(SIZE * 1.35, SIZE * 1.35)
    d.fill = d:CreateTexture(nil, "ARTWORK")
    d.fill:SetTexture(Kit.CIRCLE)
    d.fill:SetAllPoints()
    d:RegisterForClicks("LeftButtonUp")
    d:SetScript("OnEnter", function(self)
        local s = self.spot
        if not s then return end
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText(s.name, 1, 0.82, 0)
        if s.sub and s.sub ~= "" then GameTooltip:AddLine(s.sub, 0.85, 0.85, 0.85) end
        if s.entrance then GameTooltip:AddLine("Inside " .. s.entrance .. ". This is the way in.", 0.85, 0.85, 0.85) end
        if self.set.title and self.set.title ~= s.name then GameTooltip:AddLine("For " .. self.set.title, 1, 1, 1) end
        if self.yards then GameTooltip:AddLine(self.yards .. " yards away", 0.6, 0.6, 0.65) end
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Click: set a waypoint", 0.4, 0.8, 1)
        GameTooltip:AddLine("Shift-click: remove these pins", 0.4, 0.8, 1)
        GameTooltip:Show()
    end)
    d:SetScript("OnLeave", function() GameTooltip:Hide() end)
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

local function hideFrom(i)
    for n = i, #dots do
        if dots[n].spot then
            if GameTooltip:IsOwned(dots[n]) then GameTooltip:Hide() end
            dots[n].spot = nil
            dots[n]:Hide()
        end
    end
end

local function whereAmI()
    local north, west, _, continent = UnitPosition("player")
    if GW.IsSecret(north, west, continent) or type(north) ~= "number" or type(west) ~= "number" then return nil end
    return north, west, continent
end

local function viewRadius()
    local r = C_Minimap.GetViewRadius()
    if GW.IsSecret(r) or type(r) ~= "number" or r <= 0 then return nil end
    return r
end

local function look()
    near = {}
    local north, west, continent = whereAmI()
    local radius = north and viewRadius()
    if not radius then return end
    local reach = (radius * 1.5 + 60) ^ 2
    for _, e in ipairs(all) do
        local s = e.spot
        if locate(s) and s.continent == continent and (s.north - north) ^ 2 + (s.west - west) ^ 2 < reach then
            near[#near + 1] = e
            if #near >= MAX_DOTS then return end
        end
    end
end

local function move()
    local north, west = whereAmI()
    local radius = north and viewRadius()
    if not radius then hideFrom(1) return end
    local facing = 0
    if GetCVar("rotateMinimap") == "1" then
        facing = GetPlayerFacing and GetPlayerFacing()
        if GW.IsSecret(facing) or type(facing) ~= "number" then hideFrom(1) return end
    end
    local cos, sin = math.cos(facing), math.sin(facing)
    local square = GetMinimapShape and GetMinimapShape() == "SQUARE"
    local halfW, halfH = holder:GetWidth() / 2, holder:GetHeight() / 2
    local used = 0
    for _, e in ipairs(near) do
        local s = e.spot
        local up, left = s.north - north, s.west - west
        local x = (up * sin - left * cos) / radius
        local y = (up * cos + left * sin) / radius
        local far = square and math.max(math.abs(x), math.abs(y)) or math.sqrt(x * x + y * y)
        if far < 0.94 then
            used = used + 1
            local d = dot(used)
            if d.spot ~= s then
                d.spot, d.set = s, e.set
                local c = Pins.Color(s.name)
                d.fill:SetVertexColor(c[1], c[2], c[3])
                d:Show()
            end
            d.yards = math.floor(math.sqrt(up * up + left * left) + 0.5)
            d:SetPoint("CENTER", holder, "CENTER", x * halfW, y * halfH)
        end
    end
    hideFrom(used + 1)
end

local function build()
    holder = CreateFrame("Frame", nil, Minimap)
    holder:SetAllPoints(Minimap)
    holder:SetFrameLevel((Minimap:GetFrameLevel() or 1) + 5)
    holder:Hide()
    local tick, scan = 0, 0
    holder:SetScript("OnShow", function() tick, scan = 0, 0 end)
    holder:SetScript("OnUpdate", function(self, dt)
        tick, scan = tick - dt, scan - dt
        if scan <= 0 or self.fresh then
            scan, self.fresh = LOOK_EVERY, nil
            look()
        end
        if tick <= 0 then
            tick = MOVE_EVERY
            move()
        end
    end)
end

GW:On("MAP_PINS_CHANGED", "minimap-pins", function()
    if not wanted() then
        all, near = {}, {}
        if holder then hideFrom(1); holder:Hide() end
        return
    end
    if not Minimap then return end
    if not holder then build() end
    all = Pins:Spots()
    hideFrom(1)
    holder.fresh = true
    holder:Show()
end)
