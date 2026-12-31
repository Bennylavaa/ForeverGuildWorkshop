local _, ns = ...
local GW = ns.GW

local Data = {}
GW.Data = Data

Data.MAX_RECIPES = 2000

Data.PRIORITY = { self = 100, sync = 45, guildos = 40, plugin = 30, roster = 10 }
local function prio(src) return Data.PRIORITY[src] or Data.PRIORITY.plugin end

Data.PROFS = {
    [171] = { en = "Alchemy",        icon = "Interface\\Icons\\Trade_Alchemy",            craft = true },
    [164] = { en = "Blacksmithing",  icon = "Interface\\Icons\\Trade_BlackSmithing",      craft = true },
    [333] = { en = "Enchanting",     icon = "Interface\\Icons\\Trade_Engraving",          craft = true },
    [202] = { en = "Engineering",    icon = "Interface\\Icons\\Trade_Engineering",        craft = true },
    [165] = { en = "Leatherworking", icon = "Interface\\Icons\\Trade_LeatherWorking",     craft = true },
    [197] = { en = "Tailoring",      icon = "Interface\\Icons\\Trade_Tailoring",          craft = true },
    [755] = { en = "Jewelcrafting",  icon = "Interface\\Icons\\INV_Misc_Gem_01",          craft = true },
    [773] = { en = "Inscription",    icon = "Interface\\Icons\\INV_Inscription_Tradeskill01", craft = true },
    [182] = { en = "Herbalism",      icon = "Interface\\Icons\\Spell_Nature_NatureTouchGrow" },
    [186] = { en = "Mining",         icon = "Interface\\Icons\\Trade_Mining" },
    [393] = { en = "Skinning",       icon = "Interface\\Icons\\INV_Misc_Pelt_Wolf_01" },
    [185] = { en = "Cooking",        icon = "Interface\\Icons\\INV_Misc_Food_15",         craft = true, secondary = true },
    [129] = { en = "First Aid",      icon = "Interface\\Icons\\Spell_Holy_SealOfSacrifice", craft = true, secondary = true },
    [356] = { en = "Fishing",        icon = "Interface\\Icons\\Trade_Fishing",            secondary = true },
    [794] = { en = "Archaeology",    icon = "Interface\\Icons\\Trade_Archaeology",        secondary = true },
}

Data.SPECS = {
    [9787] = 164, [9788] = 164, [17039] = 164, [17040] = 164, [17041] = 164,
    [10656] = 165, [10658] = 165, [10660] = 165,
    [20219] = 202, [20222] = 202,
}

local profNames = {}
function Data.ProfName(line)
    if profNames[line] then return profNames[line] end
    local name
    if C_TradeSkillUI and C_TradeSkillUI.GetTradeSkillDisplayName then
        local ok, n = pcall(C_TradeSkillUI.GetTradeSkillDisplayName, line)
        if ok and type(n) == "string" and n ~= "" then name = n end
    end
    name = name or (Data.PROFS[line] and Data.PROFS[line].en) or ("Profession " .. tostring(line))
    profNames[line] = name
    return name
end

function Data.ProfIcon(line)
    return (Data.PROFS[line] and Data.PROFS[line].icon) or "Interface\\Icons\\INV_Misc_QuestionMark"
end

function Data.IsCraft(line) return not Data.PROFS[line] or Data.PROFS[line].craft == true end

function Data.SpecName(id)
    if not id then return nil end
    if C_Spell and C_Spell.GetSpellName then
        local n = C_Spell.GetSpellName(id)
        if n then return n end
    end
    if GetSpellInfo then return (GetSpellInfo(id)) end
end

local function members()
    local s = GW:Store()
    return s and s.members
end
Data.Members = members

function Data:Get(key)
    local m = members()
    return m and key and m[key]
end

local crafterIndex
local fireChanged = GW.Debounce(0.25, function() GW:Fire("DATA_CHANGED") end)

function Data:Changed(key)
    crafterIndex = nil
    if key then GW:Fire("MEMBER_CHANGED", key) end
    fireChanged()
end

local function sameEntry(a, b)
    return a and b and a.rank == b.rank and a.max == b.max and a.spec == b.spec
        and (a.h or 0) == (b.h or 0) and (a.recipes ~= nil) == (b.recipes ~= nil)
end

function Data:Submit(source, key, profs, opts)
    local all = members()
    if not (all and key and type(profs) == "table") then return {} end
    opts = opts or {}
    if key == GW.Roster:OwnKey() and source ~= "self" then return {} end

    local p, now = prio(source), opts.ts or GW.Now()
    local rec = all[key]
    if not rec then
        rec = { profs = {}, ts = 0 }
        all[key] = rec
    end
    local changed, need = false, {}

    for line, inc in pairs(profs) do
        if type(line) == "number" and type(inc) == "table" then
            local old = rec.profs[line]
            local oldP = old and prio(old.src) or -1
            local recipes = inc.recipes and GW.IdList(inc.recipes, Data.MAX_RECIPES) or nil
            local h = recipes and GW.Hash(recipes) or inc.h

            if not old or p > oldP or (p == oldP and now >= (old.ts or 0)) then
                local e = {
                    rank = inc.rank or (old and old.rank), max = inc.max or (old and old.max),
                    spec = inc.spec, src = source, ts = now, h = h,
                }
                if inc.spec == nil and old and p <= oldP then e.spec = old.spec end
                if recipes then
                    e.recipes, e.n = recipes, #recipes
                elseif old and old.recipes then
                    e.recipes, e.n = old.recipes, old.n
                    if h and old.h and h ~= old.h then e.pending = true end
                    if not h then e.h = old.h end
                else
                    e.n = inc.n
                    if h and (inc.n or 0) > 0 then e.pending = true end
                end
                if not sameEntry(e, old) or (old and old.pending ~= e.pending) then
                    rec.profs[line] = e
                    changed = true
                elseif old then
                    old.ts = now
                end
                if e.pending then need[#need + 1] = line end
            elseif old and not old.recipes and recipes then
                old.recipes, old.n, old.h = recipes, #recipes, h
                changed = true
            elseif old and old.rank == nil and inc.rank then
                old.rank, old.max = inc.rank, inc.max
                changed = true
            end
        end
    end

    if opts.full then
        for line, e in pairs(rec.profs) do
            local ep = prio(e.src)
            if not profs[line] and (p > ep or (p == ep and now >= (e.ts or 0))) then
                rec.profs[line] = nil
                changed = true
            end
        end
    end

    if next(rec.profs) == nil then
        all[key] = nil
        changed = true
    elseif changed then
        rec.ts = now
    end
    if changed then self:Changed(key) end
    table.sort(need)
    return need
end

function Data:SetRecipes(key, line, ids, h, source)
    local rec = self:Get(key)
    local e = rec and rec.profs[line]
    if not e then return false end
    local list = GW.IdList(ids, Data.MAX_RECIPES)
    if not list or GW.Hash(list) ~= h then return false end
    if e.h and e.h ~= h then return false end
    e.recipes, e.n, e.h, e.pending = list, #list, h, nil
    e.src = source or e.src
    self:Changed(key)
    return true
end

function Data:Forget(key)
    local all = members()
    if all and all[key] then
        all[key] = nil
        self:Changed(key)
    end
end

local nameCache = {}
function Data.RecipeName(id)
    local n = nameCache[id]
    if n then return n end
    if C_Spell and C_Spell.GetSpellName then n = C_Spell.GetSpellName(id)
    elseif GetSpellInfo then n = GetSpellInfo(id) end
    if n then nameCache[id] = n end
    return n or ("Recipe #" .. id)
end

local function spellIcon(id)
    if C_Spell and C_Spell.GetSpellTexture then return C_Spell.GetSpellTexture(id) end
    if GetSpellTexture then return GetSpellTexture(id) end
end

Data.ENCHANT = 10000000
function Data.Enchant(id)
    id = tonumber(id)
    return id and id >= Data.ENCHANT and id - Data.ENCHANT or nil
end

function Data.ItemIcon(itemID)
    if not itemID or itemID <= 0 then return nil end
    local ench = Data.Enchant(itemID)
    if ench then return spellIcon(ench) or "Interface\\Icons\\Trade_Engraving" end
    if C_Item and C_Item.GetItemIconByID then return C_Item.GetItemIconByID(itemID) end
    if GetItemIcon then return GetItemIcon(itemID) end
end

function Data.ItemQuality(itemID)
    if not itemID or itemID <= 0 then return nil end
    if Data.Enchant(itemID) then return 1 end
    if C_Item and C_Item.GetItemQualityByID then
        local q = C_Item.GetItemQualityByID(itemID)
        if q then return q end
    end
    local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    return getInfo and select(3, getInfo(itemID)) or nil
end

function Data.SetTooltip(tt, itemID)
    local ench = Data.Enchant(itemID)
    if ench then
        if tt.SetSpellByID then tt:SetSpellByID(ench) end
    elseif tt.SetItemByID then
        tt:SetItemByID(itemID)
    end
end

function Data.ItemName(itemID)
    local ench = Data.Enchant(itemID)
    if ench then return Data.RecipeName(ench) end
    local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    return getInfo and getInfo(itemID) or nil
end

local triedSchematic = {}
function Data:RecipeInfo(id)
    local m = GW.db.meta[id]
    local info = { id = id, name = Data.RecipeName(id) }
    if m then
        info.line, info.out, info.outCount, info.icon = m.l, m.o, m.c, m.i
        if m.r then
            info.reagents = {}
            for i = 1, #m.r - 1, 2 do info.reagents[#info.reagents + 1] = { itemID = m.r[i], count = m.r[i + 1] } end
        end
    end
    local sh = GW.db.shared and GW.db.shared[id]
    if sh then
        info.line = info.line or sh.l
        info.out = info.out or sh.o
        if not info.reagents and sh.r then
            info.reagents = {}
            for i = 1, #sh.r - 1, 2 do info.reagents[#info.reagents + 1] = { itemID = sh.r[i], count = sh.r[i + 1] } end
        end
    end
    if not (info.out and info.reagents) and GW.API then
        for _, cat in GW.API:Catalogs() do
            local c = cat.info and GW.SafeCall(cat.info, id)
            if type(c) == "table" then
                info.line = info.line or c.line
                info.out = info.out or c.out
                info.outCount = info.outCount or c.outCount
                if not info.reagents and type(c.reagents) == "table" then info.reagents = c.reagents end
            end
        end
    end
    if not (info.out or info.reagents) and not triedSchematic[id] then
        triedSchematic[id] = true
        local s = GW.Scanner and GW.Scanner:ReadSchematic(id)
        if s then return self:RecipeInfo(id) end
    end
    info.icon = (info.out and Data.ItemIcon(info.out)) or info.icon or spellIcon(id)
        or "Interface\\Icons\\INV_Misc_QuestionMark"
    return info
end

function Data:RecipeLine(id)
    local m = GW.db.meta[id]
    if m and m.l then return m.l end
    local info = self:RecipeInfo(id)
    return info.line
end

Data.COOLDOWNS = {
    [18560] = true,
    [17187] = true,
    [11479] = true, [11480] = true,
    [17559] = true, [17560] = true, [17561] = true, [17562] = true,
    [17563] = true, [17564] = true, [17565] = true, [17566] = true,
    [25146] = true,
    [1317279] = true,
}

local MOONCLOTH = 18560
local OWN_TIMER = { [11479] = true, [11480] = true }
function Data.IsTransmute(id) return id ~= MOONCLOTH and Data.COOLDOWNS[id] == true end
function Data.SharesTransmute(id) return Data.IsTransmute(id) and not OWN_TIMER[id] end

Data.LONG_COOLDOWN = 300
local MAX_COOLDOWN = 40 * 86400
function Data.IsCooldown(id)
    if not id then return false end
    if Data.COOLDOWNS[id] then return true end
    local seen = GW.db and GW.db.cooldowns
    return seen ~= nil and seen[id] == true
end

function Data.MarkCooldown(id)
    GW.db.cooldowns = GW.db.cooldowns or {}
    GW.db.cooldowns[id] = true
end

local function learnCooldown(id, ready)
    local left = (tonumber(ready) or 0) - GW.Now()
    if left > Data.LONG_COOLDOWN and left < MAX_COOLDOWN and not Data.IsCooldown(id) then Data.MarkCooldown(id) end
end

function Data:SetCooldowns(key, map)
    local all = members()
    local rec = all and key and all[key]
    if not rec or type(map) ~= "table" then return false end
    local changed = false
    local old = rec.cd or {}
    for id, ready in pairs(map) do
        learnCooldown(id, ready)
        if not old[id] or math.abs(old[id] - ready) > 60 then changed = true end
    end
    for id in pairs(old) do
        if map[id] == nil then changed = true end
    end
    rec.cd, rec.cdAt = map, GW.Now()
    if changed then
        GW:Fire("MEMBER_CHANGED", key)
        fireChanged()
    end
    return changed
end

function Data:CooldownOf(key, id)
    local rec = self:Get(key)
    local ready = rec and rec.cd and rec.cd[id]
    if ready == nil then return nil end
    if ready <= GW.Now() then return 0 end
    return ready
end

function Data.CooldownText(ready)
    if ready == nil then return "|cff707784?|r" end
    local left = GW.Until(ready)
    if not left then return "|cff5cdb78Ready|r" end
    return "|cfff9b84d" .. left .. "|r"
end

local function buildIndex()
    local index = {}
    for key, rec in pairs(members() or {}) do
        for _, e in pairs(rec.profs) do
            for _, id in ipairs(e.recipes or {}) do
                local list = index[id]
                if not list then list = {}; index[id] = list end
                if list[#list] ~= key then list[#list + 1] = key end
            end
        end
    end
    crafterIndex = index
end

function Data:CraftersOf(id)
    if not crafterIndex then buildIndex() end
    return crafterIndex[id] or {}
end

function Data:MemberLineFor(key, id)
    local rec = self:Get(key)
    if not rec then return nil end
    for line, e in pairs(rec.profs) do
        for _, x in ipairs(e.recipes or {}) do
            if x == id then return line, e end
        end
    end
end

local itemIndex, itemIndexDirty = nil, true
function Data:InvalidateItems() itemIndexDirty = true end

function Data:RecipesForItem(itemID)
    local ench = Data.Enchant(itemID)
    if ench then return { ench } end
    if itemIndexDirty or not itemIndex then
        itemIndex = {}
        for id, m in pairs(GW.db.meta) do
            if m.o and m.o > 0 then
                itemIndex[m.o] = itemIndex[m.o] or {}
                table.insert(itemIndex[m.o], id)
            end
        end
        for _, cat in GW.API:Catalogs() do
            if cat.byItem then
                local ok, map = pcall(cat.byItem)
                if ok and type(map) == "table" then
                    for item, ids in pairs(map) do
                        itemIndex[item] = itemIndex[item] or {}
                        for _, id in ipairs(ids) do table.insert(itemIndex[item], id) end
                    end
                end
            end
        end
        itemIndexDirty = false
    end
    return itemIndex[itemID] or {}
end

function Data:CraftersForItem(itemID)
    local out, seen = {}, {}
    for _, id in ipairs(self:RecipesForItem(itemID)) do
        for _, key in ipairs(self:CraftersOf(id)) do
            if not seen[key] then
                seen[key] = true
                out[#out + 1] = key
            end
        end
    end
    return out
end

function Data:SortCrafters(keys, line)
    local R = GW.Roster
    local list = {}
    for _, key in ipairs(keys) do
        local m = R:Get(key)
        local rec = self:Get(key)
        local e = rec and line and rec.profs[line]
        list[#list + 1] = {
            key = key, name = (m and m.name) or key, class = m and m.class, online = m and m.online or false,
            rank = e and e.rank, max = e and e.max, inGuild = m ~= nil,
        }
    end
    table.sort(list, function(a, b)
        if a.online ~= b.online then return a.online end
        if (a.rank or 0) ~= (b.rank or 0) then return (a.rank or 0) > (b.rank or 0) end
        return a.name < b.name
    end)
    return list
end

function Data:Lines()
    local have = {}
    for _, rec in pairs(members() or {}) do
        for line in pairs(rec.profs) do have[line] = true end
    end
    for line in pairs(Data.PROFS) do
        if not Data.PROFS[line].secondary or have[line] then have[line] = true end
    end
    for _, line in ipairs({ 755, 773, 794 }) do
        local anyone = false
        for _, rec in pairs(members() or {}) do if rec.profs[line] then anyone = true end end
        if not anyone then have[line] = nil end
    end
    local out = {}
    for line in pairs(have) do out[#out + 1] = line end
    table.sort(out, function(a, b)
        local ca, cb = Data.IsCraft(a), Data.IsCraft(b)
        if ca ~= cb then return ca end
        return Data.ProfName(a) < Data.ProfName(b)
    end)
    return out
end

function Data:LineCounts(line)
    local n, on = 0, 0
    for key, rec in pairs(members() or {}) do
        if (line == nil and next(rec.profs)) or (line and rec.profs[line]) then
            if GW.Roster:Get(key) then
                n = n + 1
                if GW.Roster:Get(key).online then on = on + 1 end
            end
        end
    end
    return n, on
end

function Data:RecipeRows(line, query, onlineOnly, mode)
    local q = query and query ~= "" and query:lower() or nil
    local rows, seen = {}, {}
    local R = GW.Roster
    local offline = 0

    local function add(id, rline, keys)
        if seen[id] then return end
        seen[id] = true
        local ready = 0
        if mode == "cooldown" then
            for _, key in ipairs(keys) do
                local at = self:CooldownOf(key, id)
                if at then learnCooldown(id, at) end
                if at == 0 then ready = ready + 1 end
            end
            if not Data.IsCooldown(id) then return end
        end
        local name = Data.RecipeName(id)
        if q and not name:lower():find(q, 1, true) then
            local out = self:RecipeInfo(id).out
            local iname = out and out > 0 and Data.ItemName(out)
            local hit = type(iname) == "string" and iname:lower():find(q, 1, true) ~= nil
            for _, key in ipairs(keys) do
                local m = R:Get(key)
                if ((m and m.name) or key):lower():find(q, 1, true) then hit = true break end
            end
            if not hit then return end
        end
        local online = 0
        for _, key in ipairs(keys) do
            local m = R:Get(key)
            if m and m.online then online = online + 1 end
        end
        if onlineOnly and mode ~= "missing" and online == 0 then offline = offline + 1; return end
        rows[#rows + 1] = { id = id, name = name, line = rline, keys = keys, online = online, ready = ready }
    end

    if mode == "missing" then
        for _, cat in GW.API:Catalogs() do
            local lines = line and { line } or self:Lines()
            for _, l in ipairs(lines) do
                local ids = cat.byLine and cat.byLine[l]
                for _, id in ipairs(ids or {}) do
                    if #self:CraftersOf(id) == 0 and not (cat.hidden and cat.hidden(id)) then add(id, l, {}) end
                end
            end
        end
    else
        for key, rec in pairs(members() or {}) do
            if R:Get(key) then
                for l, e in pairs(rec.profs) do
                    if not line or l == line then
                        for _, id in ipairs(e.recipes or {}) do
                            if not seen[id] then add(id, l, self:CraftersOf(id)) end
                        end
                    end
                end
            end
        end
    end
    table.sort(rows, function(a, b)
        if (a.ready > 0) ~= (b.ready > 0) then return a.ready > 0 end
        if a.name ~= b.name then return a.name < b.name end
        return a.id < b.id
    end)
    return rows, offline
end

function Data:MemberRows(line, query, onlineOnly, showNoData)
    local q = query and query ~= "" and query:lower() or nil
    local rows = {}
    for _, key in ipairs(GW.Roster.keys) do
        local m = GW.Roster:Get(key)
        local rec = self:Get(key)
        local has = (rec ~= nil and next(rec.profs) ~= nil)
        local keep = (not line and (has or showNoData)) or (line and rec and rec.profs[line])
        if keep and onlineOnly and not m.online then keep = false end
        if keep and q then
            local hay = (m.name or key):lower()
            if rec then
                for l in pairs(rec.profs) do hay = hay .. " " .. Data.ProfName(l):lower() end
            end
            if not hay:find(q, 1, true) then keep = false end
        end
        if keep then
            local profs = {}
            if rec then
                for l, e in pairs(rec.profs) do profs[#profs + 1] = { line = l, e = e } end
                table.sort(profs, function(a, b)
                    local ca, cb = Data.IsCraft(a.line), Data.IsCraft(b.line)
                    if ca ~= cb then return ca end
                    local sa = Data.PROFS[a.line] and Data.PROFS[a.line].secondary or false
                    local sb = Data.PROFS[b.line] and Data.PROFS[b.line].secondary or false
                    if sa ~= sb then return not sa end
                    return Data.ProfName(a.line) < Data.ProfName(b.line)
                end)
            end
            local sortRank = line and rec and rec.profs[line] and rec.profs[line].rank or 0
            rows[#rows + 1] = { key = key, m = m, rec = rec, profs = profs, has = has, sortRank = sortRank }
        end
    end
    table.sort(rows, function(a, b)
        if a.m.online ~= b.m.online then return a.m.online end
        if a.has ~= b.has then return a.has end
        if a.sortRank ~= b.sortRank then return a.sortRank > b.sortRank end
        return (a.m.name or a.key) < (b.m.name or b.key)
    end)
    return rows
end

local reagentIndex
function Data:ReagentIndex()
    if reagentIndex then return reagentIndex end
    local usedBy, lineItems, done = {}, {}, {}
    local function add(id, line, out, reagents)
        if done[id] then return end
        done[id] = true
        if line then lineItems[line] = lineItems[line] or {} end
        if out and line then lineItems[line][out] = true end
        for _, r in ipairs(reagents or {}) do
            local item = r.itemID or r[1]
            if item then
                usedBy[item] = usedBy[item] or {}
                table.insert(usedBy[item], id)
                if line then lineItems[line][item] = true end
            end
        end
    end
    for id, m in pairs(GW.db.meta) do
        if m.r and m.l then
            local rg = {}
            for i = 1, #m.r - 1, 2 do rg[#rg + 1] = { itemID = m.r[i], count = m.r[i + 1] } end
            add(id, m.l, m.o, rg)
        end
    end
    for id, s in pairs(GW.db.shared or {}) do
        if s.r or s.o then
            local rg = {}
            local r = s.r or {}
            for i = 1, #r - 1, 2 do rg[#rg + 1] = { itemID = r[i], count = r[i + 1] } end
            add(id, s.l, s.o, rg)
        end
    end
    for _, cat in GW.API:Catalogs() do
        if type(cat.byLine) == "table" and cat.info then
            for line, ids in pairs(cat.byLine) do
                for _, id in ipairs(ids) do
                    if not done[id] then
                        local c = GW.SafeCall(cat.info, id)
                        if type(c) == "table" then add(id, c.line or line, c.out, c.reagents) end
                    end
                end
            end
        end
    end
    reagentIndex = { usedBy = usedBy, lineItems = lineItems }
    return reagentIndex
end

local GATHER = { [182] = { [9] = true }, [186] = { [7] = true }, [393] = { [6] = true }, [356] = { [8] = true } }
function Data.GatheredBy(line, itemID)
    local kinds = GATHER[line]
    if not kinds then return false end
    local info = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not info then return false end
    local _, _, _, _, _, classID, subClassID = info(itemID)
    return classID == 7 and kinds[subClassID] or false
end
for _, ev in ipairs({ "CATALOGS_CHANGED", "SELF_SCANNED", "RECIPES_SHARED" }) do
    GW:On(ev, "reagent-index", function() reagentIndex = nil end)
end

function Data:SourceCounts()
    local out = {}
    for key, rec in pairs(members() or {}) do
        if GW.Roster:Get(key) then
            local best
            for _, e in pairs(rec.profs) do
                if not best or prio(e.src) > prio(best) then best = e.src end
            end
            if best then out[best] = (out[best] or 0) + 1 end
        end
    end
    return out
end
