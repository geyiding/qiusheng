-- ============================================================================
-- Game/Island.lua · M5+M6+M7 登岛探索、沉船潜水、海上商人、订单、载具与橘猫
-- ============================================================================

local Config = require("Game/Config")
local State = require("Game/State")

local Island = {}

Island.player = { x = 0, y = -4.5, face = math.pi * 0.5 }
Island.activeId = "near_1"

Island.dive = {
    active = false,
    wreckIdx = 1,
    timer = 20,
    spots = {},
}

local NODE_TEMPLATES = {
    { kind = "palm",  x = -2.4, y = 2.6,  loot = { { "coconut", 2 }, { "wood", 2 } } },
    { kind = "palm",  x = 1.6,  y = 3.4,  loot = { { "coconut", 2 }, { "leaf", 2 } } },
    { kind = "palm",  x = 3.6,  y = -0.4, loot = { { "coconut", 1 }, { "straw", 2 } } },
    { kind = "bush",  x = -2.2, y = -1.2, loot = { { "berry", 3 }, { "seed_tomato", 1 } } },
    { kind = "bush",  x = 2.1,  y = 1.1,  loot = { { "berry", 2 }, { "seed_carrot", 1 } } },
    { kind = "rock",  x = -4.0, y = 0.6,  loot = { { "stone", 3 }, { "clay", 2 } } },
    { kind = "sand",  x = 0.4,  y = -3.4, loot = { { "sand", 4 }, { "clay", 1 } } },
    { kind = "sand",  x = -3.2, y = -2.8, loot = { { "sand", 3 }, { "straw", 2 } } },
    { kind = "chest", x = 0.2,  y = 0.8,  loot = { { "coin", 15 }, { "chart_piece", 1 }, { "metal", 2 } }, isChest = true },
}

function Island.EnsureNodes()
    local now = os.time()
    local isl = State.data.island
    if not isl.nodes or #isl.nodes == 0 or (isl.resetAt or 0) <= now then
        isl.nodes = {}
        for i, t in ipairs(NODE_TEMPLATES) do
            isl.nodes[i] = {
                id = i,
                kind = t.kind,
                x = t.x,
                y = t.y,
                taken = false,
                isChest = t.isChest == true,
            }
        end
        isl.resetAt = now + 7200
    end
end

function Island.Enter(id)
    Island.EnsureNodes()
    Island.activeId = id or "near_1"
    State.data.island.discovered[Island.activeId] = true
    Island.player.x, Island.player.y = 0, -5.2
    Island.player.face = math.pi * 0.5
end

function Island.NearestNode()
    Island.EnsureNodes()
    local px, py = Island.player.x, Island.player.y
    local best, bestD = nil, 2.2 * 2.2
    for _, n in ipairs(State.data.island.nodes) do
        if not n.taken then
            local dx, dy = n.x - px, n.y - py
            local d2 = dx * dx + dy * dy
            if d2 < bestD then best, bestD = n, d2 end
        end
    end
    return best
end

function Island.GatherNearest()
    local n = Island.NearestNode()
    if not n then return false, "far" end
    n.taken = true
    local tpl = NODE_TEMPLATES[n.id]
    local loot = tpl and tpl.loot or { { "wood", 1 } }
    for _, it in ipairs(loot) do
        State.AddItem(it[1], it[2])
    end
    if n.isChest then
        for _, b in ipairs(Config.Builds) do
            if not State.data.blueprints[b.id] then
                State.data.blueprints[b.id] = true
                break
            end
        end
    end
    State.AddXP(18)
    State.RecordStat("gather", n.kind, 1)
    return true, loot
end

-- ---------------------------------------------------------------------------
-- 沉船潜水（20 秒气泡拾取）
-- ---------------------------------------------------------------------------
function Island.StartDive(wreckIdx)
    local now = os.time()
    local cd = State.data.wrecks.cooldowns[tostring(wreckIdx)] or 0
    if cd > now then return false, "cooldown" end
    Island.dive.active = true
    Island.dive.wreckIdx = wreckIdx
    Island.dive.timer = 20
    Island.dive.spots = {}
    local pool = { "metal", "scrap", "glass", "coin", "chart_piece", "seed_watermelon" }
    for i = 1, 6 do
        Island.dive.spots[i] = {
            id = i,
            item = pool[((i + wreckIdx) % #pool) + 1],
            qty = (i == 4) and 8 or 2,
            taken = false,
        }
    end
    return true
end

function Island.PickDiveSpot(idx)
    if not Island.dive.active then return false end
    local sp = Island.dive.spots[idx]
    if not sp or sp.taken then return false end
    sp.taken = true
    State.AddItem(sp.item, sp.qty)
    State.AddXP(15)
    local allTaken = true
    for _, s in ipairs(Island.dive.spots) do
        if not s.taken then allTaken = false; break end
    end
    if allTaken then Island.FinishDive() end
    return true, sp.item, sp.qty
end

function Island.FinishDive()
    if not Island.dive.active then return end
    State.data.wrecks.cooldowns[tostring(Island.dive.wreckIdx)] = os.time() + 1800
    Island.dive.active = false
end

function Island.UpdateDive(dt)
    if not Island.dive.active then return end
    Island.dive.timer = Island.dive.timer - dt
    if Island.dive.timer <= 0 then
        Island.FinishDive()
    end
end

-- ---------------------------------------------------------------------------
-- 海上商人 & 订单板 & 载具升级
-- ---------------------------------------------------------------------------
function Island.RefreshMerchantStock()
    local pool = Config.Merchant.pool
    local stock = {}
    for i = 1, 6 do
        local p = pool[((i + (State.data.dayNight.day or 1) + math.random(0, 3)) % #pool) + 1]
        stock[i] = { id = p.id, price = p.price, n = p.n, sold = false }
    end
    State.data.merchant.stock = stock
end

function Island.SpawnMerchant()
    local m = State.data.merchant
    m.active = true
    m.timer = Config.Merchant.staySec
    Island.RefreshMerchantStock()
end

function Island.BuyMerchant(idx)
    local m = State.data.merchant
    local s = m.stock and m.stock[idx]
    if not s or s.sold then return false, "sold" end
    if State.Count("coin") < s.price then return false, "coin" end
    State.AddItem("coin", -s.price)
    State.AddItem(s.id, s.n)
    s.sold = true
    return true
end

function Island.SellItem(id, qty)
    qty = qty or 1
    local def = Config.Items[id]
    if not def or (def.sell or 0) <= 0 or id == "coin" then return false, "unsellable" end
    if State.Count(id) < qty then return false, "lack" end
    State.AddItem(id, -qty)
    State.AddItem("coin", def.sell * qty)
    return true, def.sell * qty
end

function Island.EnsureOrders()
    local now = os.time()
    local ord = State.data.orders
    if not ord.slots or #ord.slots == 0 or (ord.nextRefreshAt or 0) <= now then
        ord.slots = {}
        local pool = Config.Orders
        for i = 1, 3 do
            local idx = ((i + math.floor(now / 60)) % #pool) + 1
            local tpl = pool[idx]
            ord.slots[i] = { tplIdx = idx, done = false }
        end
        ord.nextRefreshAt = now + 14400
    end
end

function Island.CompleteOrder(slotIdx)
    Island.EnsureOrders()
    local s = State.data.orders.slots[slotIdx]
    if not s or s.done then return false, "done" end
    local tpl = Config.Orders[s.tplIdx]
    if not tpl or not State.HasCost(tpl.req) then return false, "lack" end
    State.SpendCost(tpl.req)
    State.AddItem("coin", tpl.coin)
    State.AddXP(tpl.xp)
    s.done = true
    State.RecordStat("order", "order", 1)
    return true, tpl.coin
end

function Island.UpgradeVehicle()
    local cur = State.data.raft.vehicle or 1
    local nxt = Config.Vehicles[cur + 1]
    if not nxt then return false, "max" end
    if State.data.level < nxt.level then return false, "level" end
    if not State.HasCost(nxt.cost) then return false, "cost" end
    State.SpendCost(nxt.cost)
    State.data.raft.vehicle = cur + 1
    State.AddXP(80)
    State.Emit("raft")
    State.CheckQuest()
    return true, nxt
end

-- ---------------------------------------------------------------------------
-- 橘猫互动（摸摸 + 叼回小型漂流物）
-- ---------------------------------------------------------------------------
local catFetchTimer_ = Config.Cat.fetchInterval

function Island.PetCat()
    local now = os.time()
    local cat = State.data.cat
    if (now - (cat.lastPetAt or 0)) < Config.Cat.petCooldown then
        cat.mood = math.min(20, (cat.mood or 10) + 1)
        return true, "happy"
    end
    cat.lastPetAt = now
    cat.mood = math.min(20, (cat.mood or 10) + 3)
    cat.affinity = (cat.affinity or 1) + 1
    local gift = (math.random() < 0.5) and "wood" or "coin"
    State.AddItem(gift, 2)
    return true, gift
end

function Island.UpdateCatAndMerchant(dt)
    if State.data.level >= 3 then
        catFetchTimer_ = catFetchTimer_ - dt
        if catFetchTimer_ <= 0 then
            catFetchTimer_ = Config.Cat.fetchInterval
            local pick = (math.random() < 0.5) and "leaf" or "wood"
            State.AddItem(pick, 1)
            State.Emit("catFetch", pick)
        end
    end
    local m = State.data.merchant
    if m.active then
        m.timer = m.timer - dt
        if m.timer <= 0 then
            m.active = false
        end
    end
end

return Island
