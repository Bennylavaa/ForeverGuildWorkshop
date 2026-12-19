local _, ns = ...
local GW = ns.GW

local Bank = {}
GW.Bank = Bank

local SLOTS, MAX_TABS = 98, 8
local MAX_ITEM_ID = 10000000
local QUERY_GAP, QUERY_TIMEOUT, READ_AFTER = 0.35, 1.5, 1.5
local FUTURE = 300
local PUBLISH_GAP = 60
local CHUNK = 180
local ANSWER_MIN, ANSWER_MAX = 2, 8
local ASK_DELAY = 25
local MONEY_KEEP, MONEY_EVERY = 120, 6 * 3600
local PET_CAGE = 82800

local now = GW.Now

local DIGITS = "0123456789abcdefghijklmnopqrstuvwxyz"
local function b36(n)
    n = math.floor(tonumber(n) or 0)
    if n <= 0 then return "0" end
    local s = ""
    while n > 0 do
        local r = n % 36
        s = DIGITS:sub(r + 1, r + 1) .. s
        n = (n - r) / 36
    end
    return s
end
local function from36(s)
    local n = type(s) == "string" and s ~= "" and tonumber(s, 36) or nil
    if n and n == n and n >= 0 and n < 2 ^ 53 then return n end
end
Bank.b36, Bank.from36 = b36, from36

local function split(s, sep)
    local out = {}
    for field in (s .. sep):gmatch("([^%" .. sep .. "]*)%" .. sep) do out[#out + 1] = field end
    return out
end
Bank.Split = split

local function clean(s, max)
    if type(s) ~= "string" then return nil end
    s = s:gsub("[%c|%^,;:]", "")
    s = s:match("^%s*(.-)%s*$")
    if #s > max then s = s:sub(1, max) end
    return s ~= "" and s or nil
end
Bank.CleanText = clean

local function send(msg)
    if GW.Comm and #msg <= 250 then GW.Comm:Send(msg, "GUILD") end
end
Bank.Send = send

local function store()
    local s = GW:Store()
    if not s then return nil end
    local b = s.bank
    if not b then
        b = {}
        s.bank = b
    end
    b.tabs = b.tabs or {}
    b.moneyHist = b.moneyHist or {}
    b.ledger = b.ledger or {}
    b.lastRead = b.lastRead or {}
    b.requests = b.requests or {}
    return b
end
Bank.Store = store

function Bank.Available()
    if not (GetNumGuildBankTabs and GetGuildBankItemInfo and QueryGuildBankTab) then return false end
    if C_GuildBank and C_GuildBank.IsGuildBankEnabled then
        local ok, on = pcall(C_GuildBank.IsGuildBankEnabled)
        if ok and on ~= nil then return on and true or false end
    end
    return true
end

function Bank:External()
    return self.external ~= nil and GW.SafeCall(self.external) == true
end

local index
local fireChanged = GW.Debounce(0.3, function() GW:Fire("BANK_CHANGED") end)
function Bank:Changed()
    index = nil
    fireChanged()
end

function Bank:Index()
    if index then return index end
    local byId, list = {}, {}
    for tab, t in pairs((store() or {}).tabs or {}) do
        for id, c in pairs(t.items or {}) do
            local e = byId[id]
            if not e then
                e = { id = id, total = 0, tabs = {} }
                byId[id] = e
                list[#list + 1] = e
            end
            e.total = e.total + c
            e.tabs[tab] = (e.tabs[tab] or 0) + c
        end
    end
    index = { byId = byId, list = list }
    return index
end

function Bank:CountOf(id)
    local e = self:Index().byId[tonumber(id) or 0]
    return e and e.total or 0
end

function Bank:HasData()
    local b = store()
    return b ~= nil and next(b.tabs) ~= nil
end

function Bank:Newest()
    local ts, by = 0, nil
    for _, t in pairs((store() or {}).tabs or {}) do
        if (t.ts or 0) > ts then ts, by = t.ts, t.by end
    end
    return ts, by
end

function Bank:Tabs()
    local out = {}
    for tab, t in pairs((store() or {}).tabs or {}) do
        local n = 0
        for _ in pairs(t.items or {}) do n = n + 1 end
        out[#out + 1] = { tab = tab, name = t.name or ("Tab " .. tab), icon = t.icon, ts = t.ts, by = t.by, n = n }
    end
    table.sort(out, function(a, b) return a.tab < b.tab end)
    return out
end

function Bank:SetTab(tab, data)
    local b = store()
    tab = tonumber(tab)
    if not (b and tab and tab >= 1 and tab <= MAX_TABS and type(data) == "table") then return false end
    local ts = tonumber(data.ts)
    if not ts or ts > now() + FUTURE then return false end
    local old = b.tabs[tab]
    if old and (old.ts or 0) >= ts then
        if old.ts == ts then
            old.name = old.name or data.name
            old.icon = old.icon or data.icon
        end
        return false
    end
    local items, slots = {}, nil
    local function ok(id, c) return id and c and id >= 1 and id < MAX_ITEM_ID and c >= 1 end
    if type(data.slots) == "table" then
        slots = {}
        for slot, s in pairs(data.slots) do
            slot = tonumber(slot)
            local id, c = type(s) == "table" and tonumber(s[1]), type(s) == "table" and tonumber(s[2])
            if slot and slot >= 1 and slot <= SLOTS and slot % 1 == 0 and ok(id, c) then
                slots[slot] = { id, math.floor(c) }
                items[id] = (items[id] or 0) + math.floor(c)
            end
        end
    else
        for id, c in pairs(data.items or {}) do
            id, c = tonumber(id), tonumber(c)
            if ok(id, c) then items[id] = math.floor(c) end
        end
    end
    b.tabs[tab] = { name = data.name or (old and old.name), icon = data.icon or (old and old.icon), ts = ts,
                    by = data.by, items = items, slots = slots }
    self:Changed()
    return true
end

function Bank:Money()
    local m = (store() or {}).money
    if m then return m.m, m.ts, m.by end
end

function Bank:SetMoney(copper, ts, by)
    local b = store()
    copper, ts = tonumber(copper), tonumber(ts)
    if not (b and copper and ts and copper >= 0) or ts > now() + FUTURE then return false end
    if b.money and (b.money.ts or 0) >= ts then return false end
    b.money = { m = copper, ts = ts, by = by }
    local hist, last = b.moneyHist, b.moneyHist[#b.moneyHist]
    if not last or (ts > last.t and (last.m ~= copper or ts - last.t >= MONEY_EVERY)) then
        hist[#hist + 1] = { t = ts, m = copper }
        table.sort(hist, function(a, c) return a.t < c.t end)
        while #hist > MONEY_KEEP do table.remove(hist, 1) end
    end
    self:Changed()
    return true
end

function Bank:MoneyAt(t)
    local best
    for _, r in ipairs((store() or {}).moneyHist or {}) do
        if r.t <= t then best = r.m else break end
    end
    return best
end

local lastSent = {}
local announce = {}

function Bank:PublishTab(tab)
    local t = (store() or {}).tabs[tab]
    if not t then return end
    local sent = lastSent[tab]
    if sent and sent.ts == t.ts and GetTime() - sent.at < PUBLISH_GAP then return end
    lastSent[tab] = { ts = t.ts, at = GetTime() }
    announce[tab] = nil
    local entries = {}
    if t.slots then
        for slot = 1, SLOTS do
            local s = t.slots[slot]
            if s then entries[#entries + 1] = b36(slot) .. ":" .. b36(s[1]) .. ":" .. b36(s[2]) end
        end
    else
        for id, c in pairs(t.items or {}) do entries[#entries + 1] = b36(id) .. ":" .. b36(c) end
        table.sort(entries)
    end
    local chunks, cur = {}, {}
    local len = 0
    for _, e in ipairs(entries) do
        if len + #e + 1 > CHUNK and #cur > 0 then
            chunks[#chunks + 1] = table.concat(cur, ",")
            cur, len = {}, 0
        end
        cur[#cur + 1] = e
        len = len + #e + 1
    end
    chunks[#chunks + 1] = table.concat(cur, ",")
    local name = clean(t.name, 30) or ""
    local icon = clean(tostring(t.icon or ""), 60) or ""
    for i, data in ipairs(chunks) do
        send(table.concat({ "B", "t", tab, b36(t.ts), i, #chunks, i == 1 and name or "", i == 1 and icon or "", data }, "^"))
    end
end

function Bank:Announce(tab)
    local t = (store() or {}).tabs[tab]
    if not t or announce[tab] == t.ts then return end
    local sent = lastSent[tab]
    if sent and sent.ts == t.ts and GetTime() - sent.at < PUBLISH_GAP then return end
    announce[tab] = t.ts
    local ts = t.ts
    C_Timer.After(math.random(ANSWER_MIN * 10, ANSWER_MAX * 10) / 10, function()
        if announce[tab] == ts then self:PublishTab(tab) end
    end)
end

local moneyAnnounce
function Bank:PublishMoney(jitter)
    local m, ts = self:Money()
    if not m then return end
    local function go()
        if moneyAnnounce == ts then
            moneyAnnounce = nil
            send(table.concat({ "B", "m", b36(m), b36(ts) }, "^"))
        end
    end
    moneyAnnounce = ts
    if jitter then C_Timer.After(math.random(ANSWER_MIN * 10, ANSWER_MAX * 10) / 10, go) else go() end
end

local parts = {}

function Bank:OnMessage(by, body)
    local f = split(body, "^")
    local kind = f[1]
    if kind == "t" then
        local tab, ts, part, total = tonumber(f[2]), from36(f[3]), tonumber(f[4]), tonumber(f[5])
        if not (tab and ts and part and total and part >= 1 and total >= 1 and part <= total and total <= 40) then return end
        if announce[tab] and ts >= announce[tab] then announce[tab] = nil end
        local mine = (store() or {}).tabs[tab]
        if mine and (mine.ts or 0) >= ts then return end
        local k = by .. "|" .. tab .. "|" .. ts
        local p = parts[k]
        if not p then
            p = { n = total, got = {}, have = 0, at = GetTime() }
            parts[k] = p
        end
        if part == 1 then p.name, p.icon = clean(f[6], 30), clean(f[7], 60) end
        if not p.got[part] then
            p.got[part] = f[8] or ""
            p.have = p.have + 1
        end
        if p.have == p.n then
            parts[k] = nil
            local items, slots = {}, nil
            for i = 1, p.n do
                for entry in (p.got[i] or ""):gmatch("[^,]+") do
                    local a, b2, c3 = entry:match("^(%w+):(%w+):?(%w*)$")
                    if c3 and c3 ~= "" then
                        local slot, id, c = from36(a), from36(b2), from36(c3)
                        if slot and id and c then slots = slots or {}; slots[slot] = { id, c } end
                    elseif a then
                        local id, c = from36(a), from36(b2)
                        if id and c then items[id] = (items[id] or 0) + c end
                    end
                end
            end
            local icon = p.icon and (tonumber(p.icon) or p.icon)
            if self:SetTab(tab, { name = p.name, icon = icon, ts = ts, by = by, items = items, slots = slots }) then
                GW:Fire("BANK_TAB_HEARD", tab)
            end
        end
        for key, q in pairs(parts) do
            if GetTime() - q.at > 60 then parts[key] = nil end
        end
    elseif kind == "m" then
        local m, ts = from36(f[2]), from36(f[3])
        if moneyAnnounce and ts and ts >= moneyAnnounce then moneyAnnounce = nil end
        if m and ts then self:SetMoney(m, ts, by) end
    elseif kind == "ask" then
        self:OnAsk(f[2] or "", from36(f[3]) or 0, from36(f[4]) or 0, f[5] and from36(f[5]) or nil)
    elseif (kind == "l" or kind == "lh") and GW.BankLedger then
        GW.BankLedger:OnMessage(by, kind, f)
    elseif (kind == "rn" or kind == "rs" or kind == "rh" or kind == "rask" or kind == "rfp") and GW.BankRequests then
        GW.BankRequests:OnMessage(by, kind, f)
    elseif kind == "tax" and GW.BankTax then
        GW.BankTax:OnMessage(by, f)
    elseif (kind == "pr" or kind == "prh") and GW.BankTax then
        GW.BankTax:OnPrices(by, kind, f)
    elseif kind == "cfg" and GW.GuildConfig then
        GW.GuildConfig:OnMessage(by, f)
    elseif kind == "cln" and GW.BankTools then
        GW.BankTools:OnMessage(by, f)
    end
end

function Bank:Ask()
    local b = store()
    if not b then return end
    local have = {}
    for tab, t in pairs(b.tabs) do have[#have + 1] = tab .. ":" .. b36(t.ts or 0) end
    local _, mts = self:Money()
    local lt = GW.BankLedger and GW.BankLedger:Newest() or 0
    local pt = GW.BankTax and GW.BankTax:NewestPrice() or 0
    send(table.concat({ "B", "ask", table.concat(have, ","), b36(mts or 0), b36(lt), b36(pt) }, "^"))
    if GW.BankRequests then GW.BankRequests.lastAsk = GW.Now() end
end

function Bank:OnAsk(have, mts, lt, pt)
    local b = store()
    if not b then return end
    local theirs = {}
    for tab, ts in have:gmatch("(%d+):([%w]+)") do theirs[tonumber(tab)] = from36(ts) or 0 end
    for tab, t in pairs(b.tabs) do
        if (t.ts or 0) > (theirs[tab] or 0) then self:Announce(tab) end
    end
    local _, myMts = self:Money()
    if myMts and myMts > mts then self:PublishMoney(true) end
    if GW.BankLedger then GW.BankLedger:OnAsk(lt) end
    if GW.BankRequests then GW.BankRequests:OnAsk() end
    if GW.BankTax then
        GW.BankTax:OnAsk()
        if pt then GW.BankTax:OnPriceAsk(pt) end
    end
    if GW.GuildConfig then GW.GuildConfig:OnAsk() end
    if GW.BankTools then GW.BankTools:OnAsk() end
end

local scan = { open = false, queue = {}, answered = {}, waiting = nil, openId = 0 }

local function myKey() return GW.Roster:OwnKey() or UnitName("player") end

local function idOfLink(link)
    if type(link) ~= "string" then return nil end
    if link:find("battlepet:", 1, true) then return PET_CAGE end
    return tonumber(link:match("item:(%d+)"))
end
Bank.IdOfLink = idOfLink

function Bank:IsOpen() return scan.open end

function Bank:TabCount()
    return math.min(GetNumGuildBankTabs and tonumber(GetNumGuildBankTabs()) or 0, MAX_TABS)
end

function Bank:ReadTab(tab)
    local items, slots = {}, {}
    for slot = 1, SLOTS do
        local texture, count = GetGuildBankItemInfo(tab, slot)
        if texture then
            local id = idOfLink(GetGuildBankItemLink and GetGuildBankItemLink(tab, slot))
            if id then
                local c = tonumber(count) or 1
                items[id] = (items[id] or 0) + c
                slots[slot] = { id, c }
            end
        end
    end
    return items, slots
end

function Bank:Slots(tab)
    local t = (store() or {}).tabs[tab]
    return t and t.slots
end
Bank.SLOTS, Bank.COLS, Bank.ROWS = SLOTS, 14, 7

function Bank:ReadTabs(publish)
    if not scan.open or self:External() then return end
    local b = store()
    if not b then return end
    local count, t = self:TabCount(), now()
    for tab = 1, count do
        local name, icon, viewable = GetGuildBankTabInfo(tab)
        local how = scan.answered[tab]
        if viewable and how then
            local items, slots = self:ReadTab(tab)
            local old = b.tabs[tab]
            local empty = next(items) == nil
            if not (empty and how ~= "event" and old and next(old.items or {}) ~= nil) then
                local before = old and old.slots
                local same = before ~= nil and (old.name == name)
                if same then
                    for slot = 1, SLOTS do
                        local x, y = slots[slot], before[slot]
                        if (x == nil) ~= (y == nil) or (x and (x[1] ~= y[1] or x[2] ~= y[2])) then same = false break end
                    end
                end
                if self:SetTab(tab, { name = name, icon = icon, ts = t, by = myKey(), items = items, slots = slots }) then
                    if publish or not same then self:PublishTab(tab) end
                end
            end
        elseif b.tabs[tab] and name then
            b.tabs[tab].name, b.tabs[tab].icon = name, icon or b.tabs[tab].icon
        end
    end
    if count > 0 then
        for tab = count + 1, MAX_TABS do
            if b.tabs[tab] then b.tabs[tab] = nil; self:Changed() end
        end
    end
    self:ReadMoney()
end

function Bank:ReadMoney()
    if not scan.open or not GetGuildBankMoney then return end
    local m = tonumber(GetGuildBankMoney())
    if not m then return end
    local old = self:Money()
    if self:SetMoney(m, now(), myKey()) and old ~= m then self:PublishMoney(false) end
end

function Bank:QueryAll()
    scan.queue = {}
    for tab = 1, self:TabCount() do
        local _, _, viewable = GetGuildBankTabInfo(tab)
        if viewable then scan.queue[#scan.queue + 1] = tab end
    end
    if not scan.waiting then self:QueryNext() end
end

function Bank:QueryNext()
    if not scan.open or scan.waiting then return end
    local tab = table.remove(scan.queue, 1)
    if not tab then
        if QueryGuildBankLog then QueryGuildBankLog((tonumber(MAX_GUILDBANK_TABS) or MAX_TABS) + 1) end
        C_Timer.After(READ_AFTER, function()
            if not scan.open then return end
            GW.SafeCall(Bank.ReadTabs, Bank, true)
            if GW.BankLedger then GW.SafeCall(GW.BankLedger.ReadLogs, GW.BankLedger) end
        end)
        return
    end
    scan.waiting = tab
    QueryGuildBankTab(tab)
    if QueryGuildBankLog then QueryGuildBankLog(tab) end
    local openId = scan.openId
    C_Timer.After(QUERY_TIMEOUT, function()
        if scan.openId == openId and scan.waiting == tab then
            scan.waiting = nil
            for slot = 1, SLOTS do
                if GetGuildBankItemInfo(tab, slot) then scan.answered[tab] = "items" break end
            end
            self:QueryNext()
        end
    end)
end

function Bank:OnOpen()
    if scan.open then return end
    scan.open = true
    scan.openId = scan.openId + 1
    scan.queue, scan.answered, scan.waiting = {}, {}, nil
    GW:Fire("BANK_OPENED")
    if not self:External() then self:QueryAll() end
end

function Bank:OnClose()
    if not scan.open then return end
    GW.SafeCall(self.ReadTabs, self, false)
    scan.open = false
    GW:Fire("BANK_CLOSED")
end

local function isBanker(kind)
    local want = Enum and Enum.PlayerInteractionType and Enum.PlayerInteractionType.GuildBanker
    return tonumber(kind) == (want or 10)
end

local reread = GW.Debounce(2, function() GW.SafeCall(Bank.ReadTabs, Bank, false) end)
local rereadLogs = GW.Debounce(1.5, function()
    if scan.open and GW.BankLedger and not Bank:External() then GW.SafeCall(GW.BankLedger.ReadLogs, GW.BankLedger) end
end)

GW:RegisterEvent("GUILDBANKFRAME_OPENED", function() Bank:OnOpen() end)
GW:RegisterEvent("GUILDBANKFRAME_CLOSED", function() Bank:OnClose() end)
GW:RegisterEvent("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", function(_, kind) if isBanker(kind) then Bank:OnOpen() end end)
GW:RegisterEvent("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", function(_, kind) if isBanker(kind) then Bank:OnClose() end end)
GW:RegisterEvent("GUILDBANKBAGSLOTS_CHANGED", function()
    if not scan.open then return end
    if scan.waiting then
        scan.answered[scan.waiting] = "event"
        scan.waiting = nil
        C_Timer.After(QUERY_GAP, function() Bank:QueryNext() end)
    elseif #scan.queue == 0 then
        reread()
    end
end)
GW:RegisterEvent("GUILDBANKLOG_UPDATE", function() if scan.open then rereadLogs() end end)
GW:RegisterEvent("GUILDBANK_UPDATE_MONEY", function() if scan.open and not Bank:External() then Bank:ReadMoney() end end)
GW:RegisterEvent("GUILDBANK_UPDATE_TABS", function() if scan.open and not Bank:External() then Bank:QueryAll() end end)

GW:On("LOGIN", "bank", function()
    C_Timer.After(ASK_DELAY + math.random(0, 10), function()
        if store() then GW.SafeCall(Bank.Ask, Bank) end
    end)
end)
