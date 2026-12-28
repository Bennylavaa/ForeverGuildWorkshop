local _, ns = ...
local GW = ns.GW
local Data = GW.Data

local Src = {}
GW.Sources = Src

local CONTRACT = 6
local MAX_CREATURES = 1500
local SCAN_STEP = 400
local TRAINER_FLAG = 16

local lib, asked
local function questie()
    if lib or asked then return lib end
    local get = rawget(_G, "GetLibQuestieDB")
    if type(get) ~= "function" then return nil end
    asked = true
    local ok, got = pcall(get, CONTRACT, "ForeverGuildWorkshop")
    if ok and type(got) == "table" and got.Item and got.Npc and got.Object then lib = got end
    return lib
end

function Src:HasPlaces() return questie() ~= nil end

local function read(kind, id, field)
    local db = lib and lib[kind]
    if not db then return nil end
    local ok, v = pcall(db.Get, id, field)
    return ok and v or nil
end

local zones
local function decode(text)
    if type(text) == "table" then return text end
    if type(text) ~= "string" or not loadstring then return {} end
    local fn = loadstring(text)
    local ok, t = pcall(fn or error)
    return ok and type(t) == "table" and t or {}
end

local function zoneData()
    if zones then return zones end
    zones = { map = {}, parent = {}, dungeon = {} }
    local ok, z = pcall(lib.Support.Get, "ZoneDB")
    local p = ok and type(z) == "table" and z.private
    if type(p) ~= "table" then return zones end
    zones.map, zones.mapFix = decode(p.areaIdToUiMapId), decode(p.areaIdToUiMapIdOverride)
    zones.parent, zones.parentFix = decode(p.subZoneToParentZone), decode(p.subZoneToParentZoneOverride)
    for area, d in pairs(type(p.dungeons) == "table" and p.dungeons or {}) do
        local gate = type(d) == "table" and type(d[4]) == "table" and d[4][1]
        if gate then
            local entry = { name = d[1], area = gate[1], x = gate[2], y = gate[3] }
            zones.dungeon[area] = entry
            for _, other in ipairs(type(d[2]) == "table" and d[2] or {}) do zones.dungeon[other] = entry end
        end
    end
    return zones
end

local function dungeonOf(area)
    local z = zoneData()
    if z.dungeon[area] then return z.dungeon[area] end
    local up = (z.parentFix and z.parentFix[area]) or z.parent[area]
    return up and z.dungeon[up] or nil
end

local function mapOf(area)
    local z = zoneData()
    for _ = 1, 3 do
        if not area then return nil end
        local fix = z.mapFix and z.mapFix[area]
        local map = fix or z.map[area]
        if map and map > 0 then return map end
        area = (z.parentFix and z.parentFix[area]) or z.parent[area]
    end
end

local function areaName(area)
    local d = dungeonOf(area)
    local name = C_Map and C_Map.GetAreaInfo and C_Map.GetAreaInfo(area)
    return name or (d and d.name) or "Unknown place"
end

local function middle(points)
    local sx, sy, n = 0, 0, 0
    for _, p in ipairs(points) do
        if p[1] and p[2] and p[1] >= 0 then sx, sy, n = sx + p[1], sy + p[2], n + 1 end
    end
    if n == 0 then return nil end
    sx, sy = sx / n, sy / n
    local best, dist
    for _, p in ipairs(points) do
        if p[1] and p[2] and p[1] >= 0 then
            local d = (p[1] - sx) ^ 2 + (p[2] - sy) ^ 2
            if not dist or d < dist then best, dist = p, d end
        end
    end
    return best[1], best[2]
end

local function spot(area, points)
    local d = dungeonOf(area)
    if d then return { area = d.area, x = d.x, y = d.y, entrance = true } end
    local x, y = middle(points or {})
    if x then return { area = area, x = x, y = y } end
end

local function myMap()
    return C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player") or nil
end

local function mostSpawns(spawns)
    local best, count
    for area, points in pairs(type(spawns) == "table" and spawns or {}) do
        local n = type(points) == "table" and #points or 0
        if n > 0 and (not count or n > count or (n == count and area < best)) then best, count = area, n end
    end
    return best, count
end

local function onMySide(npc)
    local side = read("Npc", npc, "friendlyToFaction")
    if type(side) ~= "string" or side == "" then return true end
    local mine = UnitFactionGroup("player") == "Horde" and "H" or "A"
    return side:find(mine, 1, true) ~= nil
end

local function person(npc, kind)
    local name = read("Npc", npc, "name")
    if not name then return nil end
    local spawns = read("Npc", npc, "spawns")
    local area = mostSpawns(spawns)
    local raw = {}
    for where, points in pairs(type(spawns) == "table" and spawns or {}) do raw[#raw + 1] = { name, where, points } end
    return {
        raw = raw,
        kind = kind, npc = npc, name = name, sub = read("Npc", npc, "subName"),
        zone = area and areaName(area) or nil, at = area and spot(area, spawns[area]) or nil,
    }
end

local function byZone(ids, kind, limit)
    local found, seen = {}, 0
    for _, id in ipairs(ids) do
        seen = seen + 1
        if seen > limit then break end
        local name, spawns = read(kind, id, "name"), read(kind, id, "spawns")
        for area, points in pairs(name and type(spawns) == "table" and spawns or {}) do
            if type(points) == "table" and #points > 0 then
                local z = found[area]
                if not z then z = { area = area, points = {}, names = {}, raw = {}, total = 0 }; found[area] = z end
                z.names[name] = (z.names[name] or 0) + #points
                z.total = z.total + #points
                z.raw[#z.raw + 1] = { name, area, points }
                for _, p in ipairs(points) do z.points[#z.points + 1] = p end
            end
        end
    end
    local out = {}
    for area, z in pairs(found) do
        local names = {}
        for n, c in pairs(z.names) do names[#names + 1] = { n, c } end
        table.sort(names, function(a, b)
            if a[2] ~= b[2] then return a[2] > b[2] end
            return a[1] < b[1]
        end)
        local text = {}
        for i = 1, math.min(2, #names) do text[i] = names[i][1] end
        if #names > 2 then text[#text + 1] = "+" .. (#names - 2) end
        out[#out + 1] = {
            kind = kind == "Object" and "gather" or "drop", name = areaName(area), sub = table.concat(text, ", "),
            total = z.total, at = spot(area, z.points), raw = z.raw,
        }
    end
    return out
end

local function questGiver(quest)
    local by = read("Quest", quest, "startedBy")
    local npcs = type(by) == "table" and by[1]
    if type(npcs) ~= "table" or #npcs == 0 then return true, nil end
    for _, npc in ipairs(npcs) do
        if onMySide(npc) then return true, person(npc, "quest") end
    end
    return false
end

local ORDER = { vendor = 1, trainer = 1, quest = 2, gather = 3, drop = 4, inside = 5 }
local function sortPlaces(list)
    local here = myMap()
    for _, p in ipairs(list) do p.here = here ~= nil and p.at ~= nil and mapOf(p.at.area) == here end
    table.sort(list, function(a, b)
        if a.here ~= b.here then return a.here end
        local oa, ob = ORDER[a.kind] or 9, ORDER[b.kind] or 9
        if oa ~= ob then return oa < ob end
        if (a.total or 0) ~= (b.total or 0) then return (a.total or 0) > (b.total or 0) end
        if (a.zone or "") ~= (b.zone or "") then return (a.zone or "") < (b.zone or "") end
        return a.name < b.name
    end)
    return list
end

local known = {}
function Src:Places(item)
    if not (questie() and item and item > 0 and not Data.Enchant(item)) then return {}, 0 end
    if known[item] then return sortPlaces(known[item][1]), known[item][2] end
    local out = {}
    for _, npc in ipairs(read("Item", item, "vendors") or {}) do
        if onMySide(npc) then
            local p = person(npc, "vendor")
            if p then out[#out + 1] = p end
        end
    end
    for _, quest in ipairs(read("Item", item, "questRewards") or {}) do
        local name = read("Quest", quest, "name")
        local mine, giver = questGiver(quest)
        if name and mine then
            out[#out + 1] = { kind = "quest", name = name, sub = giver and giver.name, zone = giver and giver.zone, at = giver and giver.at, raw = giver and giver.raw }
        end
    end
    for _, p in ipairs(byZone(read("Item", item, "objectDrops") or {}, "Object", MAX_CREATURES)) do out[#out + 1] = p end
    local droppers = read("Item", item, "npcDrops") or {}
    for _, p in ipairs(byZone(droppers, "Npc", MAX_CREATURES)) do out[#out + 1] = p end
    for _, box in ipairs(read("Item", item, "itemDrops") or {}) do
        local name = read("Item", box, "name")
        if name then out[#out + 1] = { kind = "inside", name = name } end
    end
    known[item] = { out, #droppers }
    return sortPlaces(out), #droppers
end

local TITLES = {
    [129] = { "first aid", "physician", "trauma surgeon", "medic" },
    [164] = { "blacksmith", "armorsmith", "weaponsmith" },
    [165] = { "leatherworker", "leatherworking", "leathercrafter" },
    [171] = { "alchem" },
    [182] = { "herbal" },
    [185] = { "cook" },
    [186] = { "mining", "miner" },
    [197] = { "tailor" },
    [202] = { "engineer" },
    [333] = { "enchant" },
    [356] = { "fish" },
    [393] = { "skinn" },
}
local REACH = { { "^junior", 75 }, { "^journeyman", 150 }, { "^expert", 225 } }

local trainers, scanning
local function scanTrainers()
    if trainers or scanning then return end
    local npc = lib.Npc
    local ok, ids = pcall(npc.GetAllIds)
    if not ok or type(ids) ~= "table" then trainers = {}; return end
    scanning = true
    local found, at = {}, 0
    local function step()
        for _ = 1, SCAN_STEP do
            at = at + 1
            local id = ids[at]
            if not id then
                trainers, scanning = found, nil
                GW:Fire("SOURCES_READY")
                return
            end
            local okF, flags = pcall(npc.GetRaw, id, "npcFlags")
            if okF and type(flags) == "number" and flags % (TRAINER_FLAG * 2) >= TRAINER_FLAG then
                local okS, title = pcall(npc.GetRaw, id, "subName")
                if okS and type(title) == "string" and title ~= "" then found[#found + 1] = { id, title:lower() } end
            end
        end
        C_Timer.After(0, step)
    end
    step()
end

function Src:Trainers(line, skill)
    if not (questie() and TITLES[line]) then return {} end
    if not trainers then
        scanTrainers()
        if not trainers then return {}, true end
    end
    local out = {}
    for _, t in ipairs(trainers) do
        local fits = false
        for _, word in ipairs(TITLES[line]) do if t[2]:find(word, 1, true) then fits = true break end end
        for _, r in ipairs(REACH) do if t[2]:find(r[1]) and (skill or 0) > r[2] then fits = false end end
        if fits and onMySide(t[1]) then
            local p = person(t[1], "trainer")
            if p and p.at then out[#out + 1] = p end
        end
    end
    return sortPlaces(out)
end

function Src:Learn(recipe)
    local cat = GW.Catalog
    local r = cat and cat.recipes and cat.recipes[recipe]
    if not r then return nil end
    local F = cat.F
    local out = { line = r[F.line], skill = r[F.reqSkill] or 0 }
    local spec, src, item = r[F.spec], r[F.src], r[F.recipeItem]
    if spec and spec > 0 then out.spec = Data.SpecName(spec) end
    if item and item > 0 then out.how, out.item = "item", item
    elseif src == 1 then out.how = "trainer"
    else out.how = "start" end
    return out
end

function Src:CanLearn(recipe)
    return GW.settings.whereLearn ~= false and self:Learn(recipe) ~= nil
end

function Src:CanFind()
    return GW.settings.whereMats ~= false and self:HasPlaces()
end

function Src.Coords(at) return string.format("%.1f, %.1f", at.x, at.y) end

local WORDS = { vendor = "Vendor", trainer = "Trainer", quest = "Quest giver", gather = "Gather it here", drop = "Drops it" }
local CLOSE = 250

function Src:Spots(place)
    local out, seen = {}, {}
    if not questie() then return out end
    for _, r in ipairs(place.raw or {}) do
        local name, area, points = r[1], r[2], r[3]
        local sub = (place.kind == "vendor" or place.kind == "trainer") and place.sub or WORDS[place.kind]
        if place.kind == "quest" then sub = "Gives the quest " .. place.name end
        local d = dungeonOf(area)
        local map = mapOf(d and d.area or area)
        local function add(x, y)
            local id = name .. ":" .. map .. ":" .. math.floor(x * CLOSE) .. ":" .. math.floor(y * CLOSE)
            if seen[id] then return end
            seen[id] = true
            out[#out + 1] = { map = map, x = x, y = y, name = name, sub = sub, entrance = d and areaName(area) or nil }
        end
        if map and d then add(d.x / 100, d.y / 100)
        elseif map then
            for _, p in ipairs(type(points) == "table" and points or {}) do
                if p[1] and p[2] and p[1] >= 0 then add(p[1] / 100, p[2] / 100) end
            end
        end
    end
    return out
end

function Src:Waypoint(spot)
    local map, x, y, done = spot.map, spot.x, spot.y, false
    if C_Map and C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates
        and (not C_Map.CanSetUserWaypointOnMap or C_Map.CanSetUserWaypointOnMap(map)) then
        done = pcall(C_Map.SetUserWaypoint, UiMapPoint.CreateFromCoordinates(map, x, y))
        if done and C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
            pcall(C_SuperTrack.SetSuperTrackedUserWaypoint, true)
        end
    end
    local tom = rawget(_G, "TomTom")
    if not done and type(tom) == "table" and tom.AddWaypoint then
        done = pcall(tom.AddWaypoint, tom, map, x, y, { title = spot.name, from = "Forever Guild Workshop" })
    end
    if not done then GW.Print("the game doesn't allow a waypoint on that map.") end
end