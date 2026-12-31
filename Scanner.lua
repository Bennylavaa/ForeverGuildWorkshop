local _, ns = ...
local GW = ns.GW

local Scanner = {}
GW.Scanner = Scanner

local Data = GW.Data
local MAX_META = 20000

local function isSecret(...)
    if not issecretvalue then return false end
    for i = 1, select("#", ...) do
        if issecretvalue((select(i, ...))) then return true end
    end
    return false
end

local function knows(id)
    if IsPlayerSpell then return IsPlayerSpell(id) and true or false end
    return nil
end

local enToLine
local function lineOfName(name)
    if not enToLine then
        enToLine = {}
        for line, p in pairs(Data.PROFS) do
            enToLine[p.en:lower()] = line
            enToLine[Data.ProfName(line):lower()] = line
        end
    end
    return name and enToLine[name:lower()]
end

local function readRanks()
    local out = {}
    if GetProfessions and GetProfessionInfo then
        local slots = { GetProfessions() }
        for i = 1, table.maxn(slots) do
            local index = slots[i]
            if type(index) == "number" then
                local name, _, rank, maxRank, _, _, line = GetProfessionInfo(index)
                if type(line) ~= "number" or line == 0 then line = lineOfName(name) end
                if line then out[line] = { rank = tonumber(rank) or 0, max = tonumber(maxRank) or 0 } end
            end
        end
    elseif GetNumSkillLines and GetSkillLineInfo then
        for i = 1, GetNumSkillLines() do
            local name, isHeader, _, rank, _, _, maxRank = GetSkillLineInfo(i)
            local line = not isHeader and lineOfName(name)
            if line then out[line] = { rank = tonumber(rank) or 0, max = tonumber(maxRank) or 0 } end
        end
    end
    return out
end

local function readSpec(line)
    if not IsPlayerSpell then return nil end
    local best
    for id, l in pairs(Data.SPECS) do
        if l == line and IsPlayerSpell(id) and (not best or id < best) then best = id end
    end
    return best
end

local lastSig

local function signature(profs)
    local lines = {}
    for line in pairs(profs) do lines[#lines + 1] = line end
    table.sort(lines)
    local parts = {}
    for _, line in ipairs(lines) do
        local e = profs[line]
        parts[#parts + 1] = table.concat({ line, e.rank or "", e.max or "", e.spec or "",
            e.recipes and GW.Hash(GW.IdList(e.recipes) or {}) or "-" }, ":")
    end
    return table.concat(parts, ";")
end

function Scanner:Scan(force)
    local store, key = GW:Store(), GW.Roster:OwnKey()
    if not (store and key) then
        if not self.retry then
            self.retry = true
            C_Timer.After(5, function() self.retry = false; self:Scan(force) end)
        end
        return false
    end
    local profs = {}
    for line, r in pairs(readRanks()) do
        local set, list, any = {}, {}, false
        local win = store.ownWindow[line]
        if win then
            any = true
            for _, id in ipairs(win) do
                if knows(id) ~= false and not set[id] then set[id] = true; list[#list + 1] = id end
            end
        end
        if IsPlayerSpell then
            for _, cat in GW.API:Catalogs() do
                local ids = cat.byLine and cat.byLine[line]
                if ids then
                    any = true
                    for _, id in ipairs(ids) do
                        if not set[id] and IsPlayerSpell(id) then set[id] = true; list[#list + 1] = id end
                    end
                end
            end
        end
        profs[line] = { rank = r.rank, max = r.max, spec = readSpec(line), recipes = any and list or nil }
    end
    local sig = signature(profs)
    if sig == lastSig and not force then return false end
    lastSig = sig
    Data:Submit("self", key, profs, { full = true })
    self:ReadCooldowns(true)
    GW:Fire("SELF_SCANNED")
    if GW.Comm then GW.Comm:ScheduleSummary() end
    return true
end

Scanner.ScheduleScan = GW.Debounce(2, function() Scanner:Scan() end)

local NO_WINDOW = { [182] = true, [393] = true, [356] = true }

function Scanner:MyLines()
    local s = GW:Store()
    local out = {}
    for line, r in pairs(readRanks()) do
        local read = s and s.ownWindow and s.ownWindow[line] ~= nil or false
        if not read and IsPlayerSpell then
            for _, cat in GW.API:Catalogs() do
                if cat.byLine and cat.byLine[line] then read = true end
            end
        end
        out[#out + 1] = { line = line, name = Data.ProfName(line) or tostring(line), rank = r.rank, max = r.max,
            read = read, noWindow = NO_WINDOW[line] or false }
    end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
end

local function countMeta()
    local n = 0
    for _ in pairs(GW.db.meta) do n = n + 1 end
    return n
end

local function storeMeta(id, line, icon, out, outCount, reagents)
    local m = GW.db.meta[id]
    if not m then
        if (Scanner.metaCount or 0) >= MAX_META then return end
        m = {}
        GW.db.meta[id] = m
        Scanner.metaCount = (Scanner.metaCount or 0) + 1
    end
    m.l = line or m.l
    m.i = icon or m.i
    if out and out > 0 then m.o, m.c = out, outCount end
    if reagents and #reagents > 0 then m.r = reagents end
    Data:InvalidateItems()
end

function Scanner:ReadSchematic(id, line, icon)
    local T = C_TradeSkillUI
    if not (T and T.GetRecipeSchematic) then return false end
    local ok, s = pcall(T.GetRecipeSchematic, id, false)
    if not ok or type(s) ~= "table" then return false end
    local reagents = {}
    for _, slot in ipairs(s.reagentSlotSchematics or {}) do
        local r = slot.reagents and slot.reagents[1]
        local basic = slot.required ~= false
            and (slot.reagentType == nil or not Enum or not Enum.CraftingReagentType
                 or slot.reagentType == Enum.CraftingReagentType.Basic)
        if basic and r and r.itemID and (slot.quantityRequired or 0) > 0 then
            reagents[#reagents + 1] = r.itemID
            reagents[#reagents + 1] = slot.quantityRequired
        end
    end
    local out = s.outputItemID
    if not (out or #reagents > 0 or line) then return false end
    storeMeta(id, line, icon, out, s.quantityMin, reagents)
    return true
end

local function readModernWindow()
    local T = C_TradeSkillUI
    if not (T and T.GetAllRecipeIDs and T.GetRecipeInfo and T.GetBaseProfessionInfo) then return nil end
    if T.IsDataSourceChanging and T.IsDataSourceChanging() then return nil end
    if (T.IsTradeSkillLinked and T.IsTradeSkillLinked()) or (T.IsTradeSkillGuild and T.IsTradeSkillGuild())
        or (T.IsTradeSkillGuildMember and T.IsTradeSkillGuildMember()) or (T.IsNPCCrafting and T.IsNPCCrafting()) then
        return nil
    end
    local base = T.GetBaseProfessionInfo()
    local line = base and base.professionID
    if not line or line == 0 then return nil end
    local learned = {}
    for _, id in ipairs(T.GetAllRecipeIDs() or {}) do
        local info = T.GetRecipeInfo(id)
        if info then
            if info.learned then learned[#learned + 1] = id end
            local m = GW.db.meta[id]
            if not (m and m.l and (m.o or m.r)) then
                if not Scanner:ReadSchematic(id, line, info.icon) then storeMeta(id, line, info.icon) end
            end
        end
    end
    return line, learned
end

local function readClassicWindow()
    if not (GetTradeSkillLine and GetNumTradeSkills and GetTradeSkillInfo) then return nil end
    local line = lineOfName((GetTradeSkillLine()))
    if not line then return nil end
    local learned = {}
    for i = 1, GetNumTradeSkills() do
        local _, kind = GetTradeSkillInfo(i)
        if kind and kind ~= "header" and kind ~= "subheader" then
            local link = GetTradeSkillRecipeLink and GetTradeSkillRecipeLink(i)
            local id = link and tonumber(link:match("enchant:(%d+)") or link:match("spell:(%d+)"))
            if id then
                learned[#learned + 1] = id
                local itemLink = GetTradeSkillItemLink and GetTradeSkillItemLink(i)
                local out = itemLink and tonumber(itemLink:match("item:(%d+)"))
                local reagents = {}
                for j = 1, (GetTradeSkillNumReagents and GetTradeSkillNumReagents(i) or 0) do
                    local rl = GetTradeSkillReagentItemLink(i, j)
                    local rid = rl and tonumber(rl:match("item:(%d+)"))
                    local count = select(3, GetTradeSkillReagentInfo(i, j))
                    if rid and count then
                        reagents[#reagents + 1] = rid
                        reagents[#reagents + 1] = count
                    end
                end
                storeMeta(id, line, GetTradeSkillIcon and GetTradeSkillIcon(i), out, 1, reagents)
            end
        end
    end
    return line, learned
end

function Scanner:ReadWindow()
    local store = GW:Store()
    if not store then return end
    local ok, line, learned = pcall(readModernWindow)
    if not (ok and line) then ok, line, learned = pcall(readClassicWindow) end
    if not (ok and line and learned) then return end
    self.windowLine = line
    if #learned == 0 and store.ownWindow[line] and #store.ownWindow[line] > 0 then return end
    store.ownWindow[line] = GW.IdList(learned) or {}
    pcall(Scanner.MarkWindowCooldowns)
    self:Scan()
    self:ReadCooldowns()
end

Scanner.ScheduleWindow = GW.Debounce(1, function() Scanner:ReadWindow() end)

local function secondsLeft(id)
    local start, duration
    if C_Spell and C_Spell.GetSpellCooldown then
        local ok, info = pcall(C_Spell.GetSpellCooldown, id)
        if not ok or type(info) ~= "table" then return nil end
        start, duration = info.startTime, info.duration
    elseif GetSpellCooldown then
        local ok, s, d = pcall(GetSpellCooldown, id)
        if not ok then return nil end
        start, duration = s, d
    else
        return nil
    end
    if isSecret(start, duration) or type(start) ~= "number" or type(duration) ~= "number" then return nil end
    if start == 0 or duration <= 2 then return 0 end
    local now = GetTime()
    while start > now do start = start - 4294967.296 end
    local left = start + duration - now
    if left > duration + 60 then return nil end
    return math.max(0, left)
end

local function windowSecondsLeft(id)
    local T = C_TradeSkillUI
    if not (T and T.GetRecipeCooldown) then return nil end
    local ok, cooldown, isDay, charges, maxCharges = pcall(T.GetRecipeCooldown, id)
    if not ok or isSecret(cooldown) then return nil end
    if type(cooldown) == "number" and cooldown > 0 then return cooldown end
    if type(maxCharges) == "number" and maxCharges > 0 then
        return (charges or 0) > 0 and 0 or nil
    end
    if cooldown == nil and not isDay then return nil end
    return 0
end

local lastCdSig
function Scanner:ReadCooldowns(force)
    if InCombatLockdown and InCombatLockdown() then return end
    local key = GW.Roster:OwnKey()
    local rec = key and Data:Get(key)
    if not rec then return end
    local map, parts, now = {}, {}, GW.Now()
    for line, e in pairs(rec.profs) do
        local windowOpen = Scanner.windowLine == line
        for _, id in ipairs(e.recipes or {}) do
            if Data.IsCooldown(id) then
                local left = (windowOpen and windowSecondsLeft(id)) or secondsLeft(id)
                if left then
                    map[id] = left > 0 and math.floor(now + left) or 0
                    parts[#parts + 1] = id .. ":" .. math.floor(map[id] / 60)
                end
            end
        end
    end
    table.sort(parts)
    local sig = table.concat(parts, ",")
    if sig == lastCdSig and not force then return end
    lastCdSig = sig
    Data:SetCooldowns(key, map)
    if GW.Comm then GW.Comm:ScheduleCooldowns() end
end

Scanner.ScheduleCooldowns = GW.Debounce(3, function() Scanner:ReadCooldowns() end)

function Scanner.MarkWindowCooldowns()
    local T = C_TradeSkillUI
    if not (T and T.GetAllRecipeIDs and T.GetRecipeCooldown) then return end
    for _, id in ipairs(T.GetAllRecipeIDs() or {}) do
        if not Data.IsCooldown(id) then
            local ok, cooldown = pcall(T.GetRecipeCooldown, id)
            if ok and not isSecret(cooldown) and type(cooldown) == "number" and cooldown > Data.LONG_COOLDOWN then
                Data.MarkCooldown(id)
            end
        end
    end
end

local clubAt = 0
function Scanner:ReadClub()
    if GW.Now() - clubAt < 60 then return end
    if not (C_Club and C_Club.GetGuildClubId and C_Club.GetClubMembers and C_Club.GetMemberInfo) then return end
    clubAt = GW.Now()
    local clubId = C_Club.GetGuildClubId()
    if not clubId or isSecret(clubId) then return end
    local ok, ids = pcall(C_Club.GetClubMembers, clubId)
    if not ok or type(ids) ~= "table" or isSecret(ids) then return end
    for _, memberId in ipairs(ids) do
        local okM, m = pcall(C_Club.GetMemberInfo, clubId, memberId)
        if okM and m and not isSecret(m.name, m.profession1ID, m.profession2ID) and type(m.name) == "string" then
            local key = GW.Roster:Resolve(m.name)
            if key and key ~= GW.Roster:OwnKey() then
                local profs = {}
                for _, line in ipairs({ m.profession1ID, m.profession2ID }) do
                    if type(line) == "number" and line > 0 then profs[line] = {} end
                end
                if next(profs) then Data:Submit("roster", key, profs, { full = true }) end
            end
        end
    end
end

GW:On("DB_READY", "scanner", function() Scanner.metaCount = countMeta() end)
GW:On("LOGIN", "scanner", function() C_Timer.After(4, function() Scanner:Scan() end) end)
GW:On("ROSTER_UPDATED", "scanner", function()
    if not lastSig then Scanner.ScheduleScan() end
    Scanner:ReadClub()
end)
GW:On("CATALOGS_CHANGED", "scanner", function() Scanner.ScheduleScan() end)

for _, event in ipairs({ "SKILL_LINES_CHANGED", "NEW_RECIPE_LEARNED", "LEARNED_SPELL_IN_SKILL_LINE",
                         "LEARNED_SPELL_IN_TAB", "CHAT_MSG_SKILL" }) do
    GW:RegisterEvent(event, function() Scanner.ScheduleScan() end)
end
GW:RegisterEvent("TRADE_SKILL_CLOSE", function() Scanner.windowLine = nil end)

for _, event in ipairs({ "SPELL_UPDATE_COOLDOWN", "UNIT_SPELLCAST_SUCCEEDED", "PLAYER_REGEN_ENABLED" }) do
    GW:RegisterEvent(event, function(_, unit)
        if event ~= "UNIT_SPELLCAST_SUCCEEDED" or unit == "player" then Scanner.ScheduleCooldowns() end
    end)
end
for _, event in ipairs({ "TRADE_SKILL_SHOW", "TRADE_SKILL_LIST_UPDATE", "TRADE_SKILL_DATA_SOURCE_CHANGED", "TRADE_SKILL_UPDATE" }) do
    GW:RegisterEvent(event, function() Scanner.ScheduleWindow() end)
end

local CD_TICK, CD_REPEAT = 20, 1800
local cdPending, cdSeen, cdLogin = {}, {}, false

local function cooldownWorth(id, priced)
    if not priced then
        return Data.COOLDOWNS[id] == true and (Data.SharesTransmute(id) or not Data.IsTransmute(id)), nil
    end
    local deal = GW.Price.Craft(id)
    local profit = deal and deal.profit
    return profit ~= nil and profit > 0, profit
end

local function eachCooldown(fn)
    local priced = GW.Price.HasAuctionSource()
    local keys, had, own = {}, {}, GW.Roster:OwnKey()
    if own then keys[1], had[own] = own, true end
    for _, key in ipairs(GW.Alts and GW.Alts:MyChars() or {}) do
        if not had[key] then keys[#keys + 1], had[key] = key, true end
    end
    for _, key in ipairs(keys) do
        local rec = Data:Get(key)
        local groups, order = {}, {}
        for id in pairs(rec and rec.cd or {}) do
            local ready = Data.IsCooldown(id) and Data:CooldownOf(key, id)
            if ready then
                local shared = Data.SharesTransmute(id)
                local group = shared and "Transmute" or Data.RecipeName(id)
                local worth, profit = cooldownWorth(id, priced)
                local best = groups[group]
                if not best then order[#order + 1] = group end
                if not best or (profit or -math.huge) > (best.profit or -math.huge) then
                    local text = profit and (Data.RecipeName(id) .. " " .. GW.Price.Signed(profit)) or group
                    groups[group] = { ready = ready == 0, worth = worth, profit = profit, text = text }
                elseif not profit and not best.profit and ready > 0 then
                    best.ready = false
                end
            end
        end
        table.sort(order)
        local m = GW.Roster:Get(key)
        local where = key ~= own and (" on " .. (m and m.name or key)) or ""
        for _, group in ipairs(order) do
            local g = groups[group]
            fn(key .. "|" .. group, g.ready, g.text .. where, g.worth)
        end
    end
end

function Scanner:CheckReady()
    if GW.settings.cdReady == false then
        cdPending, cdSeen, cdLogin = {}, {}, true
        return
    end
    local own = GW.Roster:OwnKey()
    if not (own and Data:Get(own)) then return end
    local lines, ids = {}, {}
    local function tell(id, text, worth)
        if worth then lines[#lines + 1], ids[#ids + 1] = text, id end
    end
    eachCooldown(function(id, ready, text, worth)
        if not ready then cdPending[id], cdSeen[id] = true, nil
        elseif not cdLogin then tell(id, text, worth)
        elseif cdPending[id] then
            if cdSeen[id] then
                cdPending[id], cdSeen[id] = nil, nil
                tell(id, text, worth)
            else cdSeen[id] = true end
        end
    end)
    local first = not cdLogin
    cdLogin = true
    if #lines == 0 then return end
    table.sort(ids)
    local sig, told, now = table.concat(ids, ","), GW.db.cdTold, GW.Now()
    if first and told and told.sig == sig and now - (told.at or 0) < CD_REPEAT then return end
    if first then GW.db.cdTold = { sig = sig, at = now } end
    GW.Print("ready to craft again: " .. table.concat(lines, ", ") .. ".")
end

GW:On("LOGIN", "cooldown-ready", function()
    C_Timer.After(15, function()
        GW.SafeCall(Scanner.CheckReady, Scanner)
        C_Timer.NewTicker(CD_TICK, function() GW.SafeCall(Scanner.CheckReady, Scanner) end)
    end)
end)
