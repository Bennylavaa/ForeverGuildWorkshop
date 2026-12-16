local _, ns = ...
local GW = ns.GW

local API = { version = 1 }
GW.API = API
_G.ForeverGuildWorkshopAPI = API

local sources, sourceOrder = {}, {}
local catalogs, catalogOrder = {}, {}
local recipeActions, memberActions = {}, {}

local function ordered(map, order)
    local i = 0
    return function()
        i = i + 1
        local name = order[i]
        if name then return name, map[name] end
    end
end

function API:GetMember(name)
    local key = GW.Roster:Resolve(name) or name
    local m = GW.Roster:Get(key)
    local rec = GW.Data:Get(key)
    if not (m or rec) then return nil end
    local out = {
        key = key, name = m and m.name or key, class = m and m.class, level = m and m.level,
        rank = m and m.rank, online = m and m.online or false, professions = {},
    }
    for line, e in pairs(rec and rec.profs or {}) do
        out.professions[line] = {
            name = GW.Data.ProfName(line), rank = e.rank, max = e.max, spec = e.spec,
            specName = GW.Data.SpecName(e.spec), recipes = GW.CopyList(e.recipes),
            source = e.src, updated = e.ts,
        }
    end
    return out
end

function API:IterateMembers()
    local keys = {}
    for key in pairs(GW.Data.Members() or {}) do keys[#keys + 1] = key end
    table.sort(keys)
    local i = 0
    return function()
        i = i + 1
        if keys[i] then return keys[i], self:GetMember(keys[i]) end
    end
end

function API:GetCrafters(recipeID)
    local line = GW.Data:RecipeLine(recipeID)
    return GW.Data:SortCrafters(GW.Data:CraftersOf(recipeID), line)
end

function API:GetCraftersForItem(itemID)
    return GW.Data:SortCrafters(GW.Data:CraftersForItem(itemID))
end

function API:GetRecipeInfo(recipeID) return GW.Data:RecipeInfo(recipeID) end
function API:GetProfessionLines() return GW.Data:Lines() end
function API:GetProfessionName(line) return GW.Data.ProfName(line) end
function API:GetProfessionIcon(line) return GW.Data.ProfIcon(line) end
function API:GetOwnKey() return GW.Roster:OwnKey() end

function API:RegisterSource(name, def)
    assert(type(name) == "string" and type(def) == "table", "RegisterSource(name, def)")
    if not sources[name] then sourceOrder[#sourceOrder + 1] = name end
    sources[name] = def
    if def.priority and not GW.Data.PRIORITY[name] then GW.Data.PRIORITY[name] = def.priority end
    GW:Fire("SOURCES_CHANGED")
end

function API:Sources() return ordered(sources, sourceOrder) end

function API:SubmitMember(source, name, professions, opts)
    if type(source) ~= "string" or type(professions) ~= "table" then return false end
    local key = GW.Roster:Resolve(name)
    if not key then return false end
    GW.Data:Submit(source, key, professions, opts)
    return true
end

function API:RegisterCatalog(name, def)
    assert(type(name) == "string" and type(def) == "table", "RegisterCatalog(name, def)")
    if not catalogs[name] then catalogOrder[#catalogOrder + 1] = name end
    catalogs[name] = def
    GW.Data:InvalidateItems()
    GW:Fire("CATALOGS_CHANGED")
end

function API:Catalogs() return ordered(catalogs, catalogOrder) end
function API:HasCatalog() return #catalogOrder > 0 end

function API:RegisterRecipeAction(name, def)
    assert(type(name) == "string" and type(def) == "table" and type(def.onClick) == "function", "RegisterRecipeAction(name, def)")
    def.name = name
    recipeActions[name] = def
    GW:Fire("ACTIONS_CHANGED")
end

function API:RegisterMemberAction(name, def)
    assert(type(name) == "string" and type(def) == "table" and type(def.onClick) == "function", "RegisterMemberAction(name, def)")
    def.name = name
    memberActions[name] = def
    GW:Fire("ACTIONS_CHANGED")
end

local function sortedActions(map, arg)
    local out = {}
    for _, def in pairs(map) do
        local ok = true
        if def.enabled then ok = GW.SafeCall(def.enabled, arg) and true or false end
        if ok then out[#out + 1] = def end
    end
    table.sort(out, function(a, b)
        if (a.order or 50) ~= (b.order or 50) then return (a.order or 50) < (b.order or 50) end
        return a.label < b.label
    end)
    return out
end

function API:RecipeActions(recipe) return sortedActions(recipeActions, recipe) end
function API:MemberActions(member) return sortedActions(memberActions, member) end

local PUBLIC = { MEMBER_CHANGED = true, DATA_CHANGED = true, ROSTER_UPDATED = true, SELF_SCANNED = true,
                 ORDERS_CHANGED = true, BANK_CHANGED = true, BANK_REQUESTS_CHANGED = true }

function API:RegisterCallback(owner, event, fn)
    assert(PUBLIC[event], "unknown Guild Workshop event: " .. tostring(event))
    GW:On(event, "api:" .. tostring(owner), fn)
end

function API:UnregisterCallback(owner, event)
    GW:Off(event, "api:" .. tostring(owner))
end

function API:Open(view, arg)
    if GW.UI then GW.UI:Open(view, arg) end
end

function API:Sync()
    if GW.Comm then GW.Comm:Refresh(true) end
    for _, def in self:Sources() do
        if def.collect then GW.SafeCall(def.collect, self) end
    end
end

function API:PlaceOrder(itemID, opts)
    opts = opts or {}
    local to = opts.to and GW.Roster:Resolve(opts.to) or nil
    return GW.Orders:Place(itemID, { n = opts.n, mode = opts.mode, tip = opts.tip, note = opts.note, to = to })
end

function API:GetOrders(view)
    if view then return GW.Orders:Rows(view) end
    return GW.Orders:All()
end

function API:OrderAction(order, what) return GW.Orders:Act(order, what) end

function API:RegisterOrderSystem(name, def)
    assert(type(name) == "string" and name ~= "gw", "RegisterOrderSystem: a name is needed")
    assert(type(def) == "table" and type(def.list) == "function", "RegisterOrderSystem: def.list is needed")
    GW.Orders:RegisterSystem(name, def)
end

function API:GetBankCount(itemID) return GW.Bank:CountOf(itemID) end

function API:GetBankItems() return GW.Bank:Index().byId, GW.Bank:Newest() end

function API:GetBankMoney() return GW.Bank:Money() end

function API:GetBankLedger(opts) return GW.BankLedger:Rows(opts) end

function API:RequestFromBank(itemID, n, note) return GW.BankRequests:Place(itemID, n, note) end

function API:GetBankRequests(view) return GW.BankRequests:Rows(view or "all") end

function API:GetBankTax() return GW.BankTax:Rate(), GW.BankTax:Since(), GW.BankTax:Balances() end

function API:OpenOrderDialog(itemID, opts)
    if GW.UI and GW.UI.OpenOrderDialog then GW.UI:OpenOrderDialog(itemID, opts) end
end
