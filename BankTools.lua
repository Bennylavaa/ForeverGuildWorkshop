local _, ns = ...
local GW = ns.GW
local Bank = GW.Bank

local Tools = {}
GW.BankTools = Tools

local SLOTS, COLS, ROWS = Bank.SLOTS, Bank.COLS, Bank.ROWS
local PASS_MAX = 40
local SETTLE = 0.15
local SETTLE_MAX = 1.5
local STUCK_MAX = 5
local FAILS_MAX = 4
local NAMES_WAIT = 4
local TAKE_GAP = 0.6
local FUTURE = 300

local now = GW.Now
local function me() return GW.Roster:OwnKey() end
local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
local function cursorHas()
    if CursorHasItem and CursorHasItem() then return true end
    return GetCursorInfo ~= nil and GetCursorInfo() ~= nil
end
Tools.CursorHas = cursorHas

function Tools:CanUse()
    if IsGuildLeader and IsGuildLeader() then return true end
    return GW.GuildConfig:IsOfficer(me())
end

local function tabSlots(tab)
    local out, locked = {}, false
    for slot = 1, SLOTS do
        local texture, count, isLocked = GetGuildBankItemInfo(tab, slot)
        if isLocked then locked = true end
        if texture then
            local id = Bank.IdOfLink(GetGuildBankItemLink and GetGuildBankItemLink(tab, slot))
            out[slot] = { id = id or 0, c = tonumber(count) or 1, locked = isLocked }
        end
    end
    return out, locked
end

local ORDER = {}
for bracket = 1, COLS / 2 do
    for r = 1, ROWS do
        for side = 0, 1 do
            local c = (bracket - 1) * 2 + side + 1
            ORDER[#ORDER + 1] = (c - 1) * ROWS + r
        end
    end
end

local infoCache = {}

local COOKING = 185
local LINE_ORDER = { [171] = 1, [164] = 2, [165] = 3, [197] = 4, [202] = 5, [333] = 6, [755] = 7, [773] = 8, [129] = 9, [185] = 10 }
local function usage(id)
    local Data = GW.Data
    local idx = Data and Data.ReagentIndex and Data:ReagentIndex()
    if not idx then return nil, false, false end
    local counts, best, bestN = {}, nil, 0
    for _, rid in ipairs(idx.usedBy[id] or {}) do
        local line = Data:RecipeInfo(rid).line
        if line then
            counts[line] = (counts[line] or 0) + 1
            if counts[line] > bestN then best, bestN = line, counts[line] end
        end
    end
    local cookUse = (counts[COOKING] or 0) > 0
    local cookMade = not cookUse and idx.lineItems[COOKING] and idx.lineItems[COOKING][id] or false
    return best, cookUse, cookMade and true or false
end

local TRADE_ORDER = { [9] = 1, [10] = 2, [11] = 3, [5] = 4, [6] = 5, [7] = 6, [1] = 7, [12] = 8, [4] = 9, [16] = 10 }
local FISH = { "fish", "snapper", "salmon", "eel", "mackerel", "squid", "lobster", "yellowtail", "grouper", "sagefish",
    "catfish", "trout", "bass", "clam meat", "crawdad", "shrimp" }
local function isFish(name)
    local lo = name:lower()
    for _, w in ipairs(FISH) do if lo:find(w, 1, true) then return true end end
    return false
end

local function kindOf(id, name, class, sub)
    local line, cookUse, cookMade = usage(id)
    if class == 0 then
        if cookUse or name:find("%f[%a]Raw%f[%A]") then return 25, "cooking" end
        if sub == 5 then return 20, "food" end
        return 10, string.format("%02d", sub or 99)
    end
    if cookUse or name:find("%f[%a]Raw%f[%A]") or (class == 7 and sub == 8)
        or ((class == 7 or class == 12 or class == 15) and isFish(name)) then
        return 25, "cooking"
    end
    if class == 7 or class == 5 then
        return 40, string.format("%02d%02d", TRADE_ORDER[sub] or 50, line and LINE_ORDER[line] or 99)
    end
    if class == 3 then return 45, "" end
    if class == 1 then return 55, "" end
    if class == 9 then return 60, "" end
    if class == 2 then return 70, "" end
    if class == 4 then return 71, "" end
    if class == 12 then return 80, "" end
    if class == 15 then return 85, "" end
    return 90, tostring(class)
end

local function info(id)
    local i = infoCache[id]
    if i then return i end
    local name, _, quality, _, _, _, _, maxStack, _, _, _, classID, subclassID = getInfo(id)
    if not name then return nil end
    i = { name = name, q = quality or 1, max = tonumber(maxStack) or 1, class = classID or 99, sub = subclassID or 99 }
    i.grp, i.use = kindOf(id, name, i.class, i.sub)
    infoCache[id] = i
    return i
end

local function sortKey(a, b)
    local ia, ib = info(a.id), info(b.id)
    if ia and ib then
        if ia.grp ~= ib.grp then return ia.grp < ib.grp end
        if ia.use ~= ib.use then return ia.use < ib.use end
        if ia.class ~= ib.class then return ia.class < ib.class end
        if ia.sub ~= ib.sub then return ia.sub < ib.sub end
        if ia.q ~= ib.q then return ia.q > ib.q end
        if ia.name ~= ib.name then return ia.name < ib.name end
    elseif ia or ib then
        return ia ~= nil
    end
    if a.id ~= b.id then return a.id < b.id end
    return a.c > b.c
end

local function same(a, b)
    if a == nil or b == nil then return a == b end
    return a.id == b.id and a.c == b.c
end

local BRACKET = ROWS * 2
local function themeSub(s) local i = info(s.id); return i and (i.grp .. ":" .. i.use) or "?" end
local function themeClass(s) local i = info(s.id); return i and tostring(i.grp) or "?" end

local function place(list, o)
    local out, pos, i, budget, last = {}, 1, 1, o.budget, nil
    local function pad(k)
        if k <= 0 then return end
        if budget then
            if k > budget then return end
            budget = budget - k
        end
        pos = pos + k
    end
    while i <= #list do
        local id = list[i].id
        local j = i
        while j < #list and list[j + 1].id == id do j = j + 1 end
        local n = j - i + 1
        local theme = o.theme and o.theme(list[i])
        if theme and last and theme ~= last and (pos - 1) % BRACKET > 0 then
            local room = BRACKET - (pos - 1) % BRACKET
            if o.soft then
                local size, k = 0, i
                while k <= #list and o.theme(list[k]) == theme do size, k = size + 1, k + 1 end
                if size > room and size <= BRACKET then pad(room) end
            else
                pad(room)
            end
        end
        if o.align and n >= 2 and (pos - 1) % 2 == 1 then pad(1) end
        local off = (pos - 1) % BRACKET
        if o.noSplit and off > 0 and n > BRACKET - off then pad(BRACKET - off) end
        last = theme
        if pos + n - 1 > #ORDER then return nil end
        for k = i, j do
            out[ORDER[pos]] = list[k]
            pos = pos + 1
        end
        i = j + 1
    end
    return out
end

local LAYOUTS = {
    { theme = themeSub, noSplit = true, align = true },
    { theme = themeClass, noSplit = true, align = true },
    { theme = themeSub, noSplit = true },
    { theme = themeClass, noSplit = true },
    { theme = themeClass, soft = true, noSplit = true, align = true },
    { theme = themeClass, soft = true, noSplit = true },
    { noSplit = true, align = true },
    { noSplit = true },
}
function Tools.Layout(list)
    for _, o in ipairs(LAYOUTS) do
        local out = place(list, o)
        if out then return out end
    end
    return place(list, { noSplit = true, budget = #ORDER - #list })
end
function Tools.PlanPass(slots, max, sent)
    max = max or 40
    local moves, used = {}, {}
    local partials = {}
    for _, slot in ipairs(ORDER) do
        local s = slots[slot]
        local i = s and info(s.id)
        if i and i.max > 1 and s.c < i.max then
            partials[s.id] = partials[s.id] or {}
            table.insert(partials[s.id], { slot = slot, c = s.c })
        end
    end
    for _, list in pairs(partials) do
        if #list >= 2 then
            table.sort(list, function(a, b) return a.c < b.c end)
            local lo, hi = 1, #list
            while lo < hi and #moves < max do
                local a, b = list[lo], list[hi]
                local key = math.min(a.slot, b.slot) .. ":" .. math.max(a.slot, b.slot) .. ":" .. a.c .. ":" .. b.c
                if not (sent and sent[key]) then
                    if sent then sent[key] = true end
                    moves[#moves + 1] = { from = a.slot, to = b.slot }
                end
                lo, hi = lo + 1, hi - 1
            end
        end
    end
    if #moves > 0 then return moves end

    local list = {}
    for _, slot in ipairs(ORDER) do
        if slots[slot] then list[#list + 1] = { id = slots[slot].id, c = slots[slot].c } end
    end
    table.sort(list, sortKey)
    local wantAt = Tools.Layout(list)
    local function ok(slot) return same(slots[slot], wantAt[slot]) end
    for _, slot in ipairs(ORDER) do
        if #moves >= max then break end
        local w = wantAt[slot]
        if w and not used[slot] and not ok(slot) then
            local pick
            for _, src in ipairs(ORDER) do
                if src ~= slot and not used[src] and not ok(src) and same(slots[src], w) then
                    if same(slots[slot], wantAt[src]) then pick = src; break end
                    pick = pick or src
                end
            end
            if pick then
                moves[#moves + 1] = { from = pick, to = slot }
                used[pick], used[slot] = true, true
            end
        end
    end
    return moves
end

local run

function Tools:Running() return run ~= nil end
function Tools:Status() return run and run.status end

local function stop(reason)
    if not run then return end
    local r = run
    run = nil
    if cursorHas() then ClearCursor() end
    if reason then GW.Print(reason) end
    for _, rep in ipairs(r.report) do
        GW.Print(string.format("%s organized: %d move%s.", rep.name, rep.moves, rep.moves == 1 and "" or "s"))
    end
    GW:Fire("BANK_TOOLS_CHANGED")
    C_Timer.After(1, function() if Bank:IsOpen() then Bank:QueryAll() end end)
end
function Tools:Stop() stop("organizing stopped.") end

local function signature(slots)
    local t = {}
    for slot = 1, SLOTS do
        local s = slots[slot]
        t[slot] = s and (s.id .. ":" .. s.c) or "-"
    end
    return table.concat(t, ",")
end

local heard = CreateFrame("Frame")
heard:RegisterEvent("GUILDBANKBAGSLOTS_CHANGED")
heard:SetScript("OnEvent", function()
    if not run then return end
    run.heardAt = GetTime()
    run.events = (run.events or 0) + 1
end)

local pass
local function later(d)
    local this = run
    C_Timer.After(d or 0.05, function() if run == this then pass() end end)
end

local function nextTab()
    local tab = table.remove(run.queue, 1)
    if not tab then return stop() end
    local name = GetGuildBankTabInfo(tab)
    run.tab, run.moves, run.fails, run.slow = tab, 0, 0, false
    run.plan, run.flying, run.lockedSince = nil, nil, nil
    run.name = name or ("Tab " .. tab)
    run.started = GetTime()
    run.sent, run.sentAt, run.sig = {}, nil, nil
    if SetCurrentGuildBankTab then SetCurrentGuildBankTab(tab) end
    if QueryGuildBankTab then QueryGuildBankTab(tab) end
    run.status = "Organizing " .. run.name .. "…"
    GW:Fire("BANK_TOOLS_CHANGED")
    later(0.6)
end

local MOVE_WAIT = 2.5
local MOVE_GAP = 0.15
local SEND_EVERY = 1.0
local RETRY_GAP = 0.2
local BOUNCE_GAP = 0.6
local SILENT = 0.8
local RETRIES = 3
local function slotState(tab, slot)
    local texture, count, isLocked = GetGuildBankItemInfo(tab, slot)
    if not texture then return nil, isLocked end
    return { id = Bank.IdOfLink(GetGuildBankItemLink and GetGuildBankItemLink(tab, slot)) or 0, c = tonumber(count) or 1 }, isLocked
end

local function sendOne(tab, m)
    if cursorHas() then ClearCursor() end
    PickupGuildBankItem(tab, m.from)
    if cursorHas() then
        PickupGuildBankItem(tab, m.to)
        if cursorHas() then m.held = true; ClearCursor() end
        return
    end
    local tries = 0
    local this = m
    local function drop()
        tries = tries + 1
        if not run or run.flying ~= this then
            if cursorHas() then ClearCursor() end
            return
        end
        if cursorHas() then
            PickupGuildBankItem(tab, m.to)
            if cursorHas() then m.held = true; ClearCursor() end
        elseif tries < 20 then
            C_Timer.After(0.02, drop)
        end
    end
    C_Timer.After(0.02, drop)
end

pass = function()
    if not run then return end
    if not Bank:IsOpen() then return stop("organizing stopped: the bank closed.") end
    if InCombatLockdown and InCombatLockdown() then return stop("organizing stopped: you entered combat.") end
    local tab = run.tab
    if GetCurrentGuildBankTab and GetCurrentGuildBankTab() ~= tab and SetCurrentGuildBankTab then
        SetCurrentGuildBankTab(tab)
    end
    local t = GetTime()

    local m = run.flying
    if m then
        local a, la = slotState(tab, m.from)
        local b, lb = slotState(tab, m.to)
        local answered = run.heardAt and run.heardAt >= m.at
        local changed = not (same(a, m.wasFrom) and same(b, m.wasTo))
        local heardBack = (run.events or 0) - (m.ev0 or 0) >= 2
        if not changed and (m.retries or 0) < RETRIES
            and ((m.held and t - m.at >= 0.1) or (not heardBack and t - m.at >= SILENT)) then
            run.flying = nil
            if cursorHas() then ClearCursor() end
            m.retries, m.bounced, m.held = (m.retries or 0) + 1, m.held, nil
            run.plan = run.plan or {}
            table.insert(run.plan, 1, m)
            local gap = m.bounced and BOUNCE_GAP or RETRY_GAP
            m.bounced = nil
            run.nextAt = t + gap
            return later(gap)
        end
        if not changed and t - m.at < MOVE_WAIT then return later(0.02) end
        run.flying = nil
        if cursorHas() then ClearCursor() end
        if same(a, m.wasFrom) and same(b, m.wasTo) then
            run.fails = run.fails + 1
            if run.fails >= FAILS_MAX * 2 then
                return stop("organizing stopped: the bank refused the moves in " .. run.name
                    .. ". Your rank may lack the right to move items there, or have used its withdrawals for today.")
            end
        else
            run.fails = 0
            run.moves = run.moves + 1
            run.nextAt = t + MOVE_GAP
            run.status = string.format("Organizing %s: %d moves", run.name, run.moves)
            GW:Fire("BANK_TOOLS_CHANGED")
        end
    end

    if run.plan and #run.plan > 0 then
        local at = math.max(run.nextAt or 0, (run.lastSend or 0) + SEND_EVERY)
        if t < at then return later(at - t) end
    end
    while run.plan and #run.plan > 0 do
        local nx = table.remove(run.plan, 1)
        local a, la = slotState(tab, nx.from)
        local b, lb = slotState(tab, nx.to)
        if same(a, nx.wasFrom) and same(b, nx.wasTo) and not la and not lb then
            nx.at = GetTime()
            nx.ev0 = run.events or 0
            run.lastSend = nx.at
            run.flying = nx
            sendOne(tab, nx)
            return later(0.02)
        end
        run.plan = nil
    end

    local slots, locked = tabSlots(tab)
    if locked and t - (run.lockedSince or t) < MOVE_WAIT then
        run.lockedSince = run.lockedSince or t
        return later(0.05)
    end
    run.lockedSince = nil
    local missing = false
    for _, s in pairs(slots) do if not info(s.id) then missing = true end end
    if missing and t - run.started < NAMES_WAIT then return later(0.2) end

    local moves = Tools.PlanPass(slots, PASS_MAX, run.sent)
    if #moves == 0 then
        run.report[#run.report + 1] = { name = run.name, moves = run.moves }
        return nextTab()
    end
    for _, mv in ipairs(moves) do mv.wasFrom, mv.wasTo = slots[mv.from], slots[mv.to] end
    run.plan = moves
    later(0)
end
function Tools:Organize(tab)
    if run then return false end
    if not self:CanUse() then GW.Print("only officers organize the guild bank."); return false end
    if not Bank:IsOpen() then GW.Print("open the guild bank first."); return false end
    if InCombatLockdown and InCombatLockdown() then GW.Print("not in combat."); return false end
    local queue = {}
    local list = tab and { tab } or {}
    if not tab then for t = 1, Bank:TabCount() do list[#list + 1] = t end end
    local skipped = {}
    for _, t in ipairs(list) do
        local name, _, viewable, canDeposit, numWithdrawals = GetGuildBankTabInfo(t)
        local gm = IsGuildLeader and IsGuildLeader()
        if viewable and (gm or (canDeposit and tonumber(numWithdrawals) ~= 0)) then
            queue[#queue + 1] = t
        elseif viewable then
            skipped[#skipped + 1] = name or ("Tab " .. t)
        end
    end
    if #skipped > 0 then
        GW.Print("skipping " .. table.concat(skipped, ", ") .. ": your rank can't take items out of "
            .. (#skipped == 1 and "it" or "them") .. ", so it can't move them.")
    end
    if #queue == 0 then GW.Print("no tab here you may organize."); return false end
    run = { queue = queue, report = {} }
    nextTab()
    return true
end

local function marks()
    local b = Bank.Store()
    if not b then return nil end
    b.clean = b.clean or {}
    return b.clean
end

function Tools:IsMarked(id)
    local m = marks()
    local x = m and m[tonumber(id) or 0]
    return x ~= nil and x.on == true
end

function Tools:Marked()
    local out, n = {}, 0
    for id, x in pairs(marks() or {}) do
        if x.on then out[id] = true; n = n + 1 end
    end
    return out, n
end

local function takeMark(id, on, at, by)
    local m = marks()
    id, at = tonumber(id), tonumber(at)
    if not (m and id and id >= 1 and at) then return false end
    at = math.min(at, now() + FUTURE)
    local old = m[id]
    if old and (old.at or 0) >= at then return false end
    m[id] = { on = on and true or false, at = at, by = by }
    GW:Fire("BANK_TOOLS_CHANGED")
    return true
end

function Tools:Mark(id, on)
    if not self:CanUse() then GW.Print("only officers mark items for cleanup."); return false end
    local m = marks()
    local old = m and m[tonumber(id) or 0]
    local at = math.max(now(), ((old and old.at) or 0) + 1)
    if not takeMark(id, on, at, me()) then return false end
    Bank.Send(table.concat({ "B", "cln", Bank.b36(id), on and "1" or "0", Bank.b36(at) }, "^"))
    return true
end

function Tools:OnMessage(by, f)
    if not GW.GuildConfig:IsOfficer(by) then return end
    takeMark(Bank.from36(f[2]), f[3] == "1", Bank.from36(f[4]), by)
end

function Tools:OnAsk()
    if not self:CanUse() then return end
    local token = {}
    self.answer = token
    C_Timer.After(math.random(40, 120) / 10, function()
        if self.answer ~= token then return end
        self.answer = nil
        local t = now()
        for id, x in pairs(marks() or {}) do
            if x.on or t - (x.at or 0) < 14 * 86400 then
                Bank.Send(table.concat({ "B", "cln", Bank.b36(id), x.on and "1" or "0", Bank.b36(x.at) }, "^"))
            end
        end
    end)
end

local function mine()
    local s = GW:Store()
    if not s then return nil end
    local key = me() or "?"
    s.cleanOut = s.cleanOut or {}
    local m = s.cleanOut[key]
    if not m then
        m = { out = {}, gold = 0 }
        s.cleanOut[key] = m
    end
    return m
end

function Tools:MarkedStacks()
    local marked = self:Marked()
    local out = {}
    for tab = 1, Bank:TabCount() do
        local _, _, viewable = GetGuildBankTabInfo(tab)
        if viewable then
            for slot = 1, SLOTS do
                local texture, count = GetGuildBankItemInfo(tab, slot)
                if texture then
                    local id = Bank.IdOfLink(GetGuildBankItemLink and GetGuildBankItemLink(tab, slot))
                    if id and marked[id] then out[#out + 1] = { tab = tab, slot = slot, id = id, c = tonumber(count) or 1 } end
                end
            end
        end
    end
    return out
end

local taking
function Tools:Taking() return taking ~= nil end

function Tools:TakeMarked()
    if taking or run then return false end
    if not self:CanUse() then GW.Print("only officers take cleanup items out."); return false end
    local list = self:MarkedStacks()
    if #list == 0 then GW.Print("no marked items in the tabs loaded."); return false end
    local m = mine()
    taking = { list = list, i = 0, n = 0 }
    GW:Fire("BANK_TOOLS_CHANGED")
    local function nextStack()
        if not taking then return end
        if not Bank:IsOpen() then taking = nil; GW:Fire("BANK_TOOLS_CHANGED"); return end
        taking.i = taking.i + 1
        local s = taking.list[taking.i]
        if not s then
            GW.Print(string.format("took %d cleanup stack%s out. Sell them at a vendor: Guild Workshop's button there sells only these.",
                taking.n, taking.n == 1 and "" or "s"))
            taking = nil
            GW:Fire("BANK_TOOLS_CHANGED")
            return
        end
        local texture, count = GetGuildBankItemInfo(s.tab, s.slot)
        local id = texture and Bank.IdOfLink(GetGuildBankItemLink(s.tab, s.slot))
        if id == s.id then
            if SetCurrentGuildBankTab then SetCurrentGuildBankTab(s.tab) end
            local before = GW.Orders.ItemCount(id)
            AutoStoreGuildBankItem(s.tab, s.slot)
            C_Timer.After(TAKE_GAP, function()
                local got = GW.Orders.ItemCount(id) - before
                if got > 0 and m then
                    m.out[id] = (m.out[id] or 0) + got
                    taking.n = taking.n + 1
                else
                    taking.missed = (taking.missed or 0) + 1
                    if taking.missed >= 3 then
                        GW.Print("stopped taking cleanup items out: your bags may be full, or your rank may not withdraw.")
                        taking = nil
                        GW:Fire("BANK_TOOLS_CHANGED")
                        return
                    end
                end
                taking.status = string.format("Taking out cleanup: %d of %d", taking.i, #taking.list)
                GW:Fire("BANK_TOOLS_CHANGED")
                nextStack()
            end)
        else
            nextStack()
        end
    end
    nextStack()
    return true
end

function Tools:ToSell()
    local m = mine()
    local out, value = {}, 0
    for id, n in pairs(m and m.out or {}) do
        local have = math.min(n, GW.Orders.ItemCount(id))
        if have > 0 then
            out[id] = have
            local sell = select(11, getInfo(id))
            value = value + (tonumber(sell) or 0) * have
        end
    end
    return out, value
end

function Tools:GoldToDeposit() local m = mine(); return m and m.gold or 0 end

function Tools:Sell()
    local list = self:ToSell()
    local m = mine()
    if not (m and next(list)) then return end
    local D = GW.Delivery
    local use = (C_Container and C_Container.UseContainerItem) or UseContainerItem
    local queue = {}
    for _, bag in ipairs(D.BagIDs()) do
        for slot = 1, D.NumSlots(bag) do
            local s = D.SlotInfo(bag, slot)
            local id, c = s and s.itemID, s and (s.stackCount or 1)
            if id and list[id] and list[id] > 0 and c <= list[id] and not s.isLocked then
                queue[#queue + 1] = { bag = bag, slot = slot, id = id, c = c }
                list[id] = list[id] - c
            end
        end
    end
    local money0 = GetMoney()
    local i = 0
    local function nextSell()
        i = i + 1
        local q = queue[i]
        if not q or not (MerchantFrame and MerchantFrame:IsShown()) then
            local made = GetMoney() - money0
            if made > 0 then
                m.gold = (m.gold or 0) + made
                GW.Print(string.format("sold the cleanup for %s. It goes back into the guild bank the next time you open it.",
                    GW.BankTax.Coins(made)))
            end
            GW:Fire("BANK_TOOLS_CHANGED")
            return
        end
        use(q.bag, q.slot)
        m.out[q.id] = math.max(0, (m.out[q.id] or 0) - q.c)
        if m.out[q.id] == 0 then m.out[q.id] = nil end
        C_Timer.After(0.2, nextSell)
    end
    nextSell()
end

function Tools:DepositGold()
    local m = mine()
    local g = m and m.gold or 0
    if g <= 0 or not Bank:IsOpen() then return end
    g = math.min(g, GetMoney())
    if g <= 0 then return end
    DepositGuildBankMoney(g)
    m.gold = math.max(0, m.gold - g)
    GW.Print("put the cleanup's " .. GW.BankTax.Coins(g) .. " back into the guild bank.")
    GW:Fire("BANK_TOOLS_CHANGED")
end
