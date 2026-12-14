-- ============================================================================
-- Game/Island.lua · 大型多区域可探索海岛、海上商人、订单板、载具与橘猫
-- 空间布局（26m × 22m，中心 0,0，海岸半径 ~11.5m）：
--   · 南岸泊船木栈桥 (0, -7.8)：停靠玩家竹木筏，走回栈桥可「返航」
--   · 东侧椰林坡地 (x > +3.5)：椰子树与漂流木
--   · 西侧礁石采石滩 (x < -3.5)：岩石矿脉与沙黏土堆
--   · 北侧淡水池塘 & 浆果林 (-4..+4, y = +2..+6.8)：淡水塘 + 浆果/种子灌木
--   · 北端高地遗迹台 (+0.5..+3.5, y = +6.5..+8.5)：古代遗迹石台与双宝箱
-- ============================================================================

local Config = require("Game/Config")
local State = require("Game/State")

local Island = {}

Island.RADIUS = 11.5
Island.PIER = { x = 0, y = -8.4, w = 2.6, h = 2.4 }
Island.POND = { x = -2.4, y = 4.2, r = 1.65 }
Island.player = { x = 0, y = -6.8, face = math.pi * 0.5 }
Island.activeId = "near_1"

-- 保留兼容性空表字段（新潜水主逻辑已移至 Game/Dive.lua）
Island.dive = { active = false, wreckIdx = 1, timer = 0, spots = {} }

-- 14 个具真实空间分区与地形关联的资源点（含采集后残桩视觉保留）
local NODE_TEMPLATES = {
    -- 东侧椰林坡地（4 棵椰子树）
    { id = 1,  kind = "palm",  name = "东坡椰树", x = 5.4,  y = -4.2, zone = "palm",   loot = { { "coconut", 2 }, { "wood", 2 } } },
    { id = 2,  kind = "palm",  name = "高大椰树", x = 8.0,  y = -0.8, zone = "palm",   loot = { { "coconut", 2 }, { "leaf", 3 } } },
    { id = 3,  kind = "palm",  name = "海风椰林", x = 6.2,  y = 2.8,  zone = "palm",   loot = { { "coconut", 1 }, { "straw", 3 }, { "wood", 1 } } },
    { id = 4,  kind = "palm",  name = "北坡棕榈", x = 4.2,  y = 5.6,  zone = "palm",   loot = { { "leaf", 3 }, { "wood", 2 } } },
    -- 西侧礁石采石滩（3 块矿岩 + 2 处沙黏土堆）
    { id = 5,  kind = "rock",  name = "礁石矿脉", x = -6.4, y = -3.8, zone = "quarry", loot = { { "stone", 3 }, { "scrap", 1 } } },
    { id = 6,  kind = "rock",  name = "玄武岩块", x = -8.6, y = 0.2,  zone = "quarry", loot = { { "stone", 4 }, { "clay", 2 } } },
    { id = 7,  kind = "rock",  name = "铁矿露头", x = -6.8, y = 3.2,  zone = "quarry", loot = { { "stone", 2 }, { "scrap", 2 }, { "metal", 1 } } },
    { id = 8,  kind = "sand",  name = "潮汐沙堆", x = -4.6, y = -5.8, zone = "beach",  loot = { { "sand", 4 }, { "clay", 2 } } },
    { id = 9,  kind = "sand",  name = "白沙窝",   x = 3.8,  y = -6.2, zone = "beach",  loot = { { "sand", 3 }, { "straw", 2 } } },
    -- 北侧丛林与淡水池畔（3 丛浆果/种子灌木）
    { id = 10, kind = "bush",  name = "野果灌木", x = -5.2, y = 5.4,  zone = "grove",  loot = { { "berry", 3 }, { "seed_tomato", 1 } } },
    { id = 11, kind = "bush",  name = "翠绿浆果", x = 0.6,  y = 3.2,  zone = "grove",  loot = { { "berry", 2 }, { "seed_carrot", 1 }, { "seed_potato", 1 } } },
    { id = 12, kind = "bush",  name = "蜜果花丛", x = -0.8, y = 6.2,  zone = "grove",  loot = { { "berry", 3 }, { "leaf", 2 } } },
    -- 北端高地遗迹宝箱台（2 个探险宝箱）
    { id = 13, kind = "chest", name = "遗迹木箱", x = 0.8,  y = 8.0,  zone = "ruins",  loot = { { "coin", 18 }, { "metal", 2 }, { "deep_pearl", 1 } }, isChest = true },
    { id = 14, kind = "chest", name = "船长秘藏", x = 2.8,  y = 8.4,  zone = "ruins",  loot = { { "coin", 24 }, { "chart_piece", 1 }, { "steam_core", 1 } }, isChest = true },
}

-- 岛内实体碰撞障碍物（淡水池塘、陡岩、遗迹石柱）
local OBSTACLES = {
    { x = -2.4, y = 4.2, r = 1.55, kind = "pond" },
    { x = -8.4, y = 3.8, r = 1.15, kind = "boulder" },
    { x = 8.6,  y = 3.8, r = 1.10, kind = "boulder" },
    { x = -1.6, y = 8.4, r = 0.85, kind = "pillar" },
    { x = 4.4,  y = 8.0, r = 0.85, kind = "pillar" },
}

local function Hash01(a, b)
    local n = (a * 374761393 + b * 668265263) & 0xffffffff
    n = ((n ~ (n >> 13)) * 1274126177) & 0xffffffff
    return (n & 0xffff) / 65535
end

--- 计算各角度海岸安全半径（与 WorldRender 海岸轮廓基本吻合，南岸码头处向外延展）
function Island.CoastRadiusAt(x, y)
    local ang = math.atan(y, x)
    local south = math.sin(ang)
    local pierBoost = (south < -0.65 and math.abs(x) < 2.2) and 1.2 or 0
    local lobe = 0.88 + 0.14 * math.sin(ang * 3 + 0.6) + 0.08 * math.cos(ang * 5 - 0.4)
    return Island.RADIUS * lobe - 0.9 + pierBoost
end

function Island.ClampPlayer(x, y)
    -- 允许站上南岸泊船木栈桥
    if y >= -9.8 and y <= -5.8 and math.abs(x) <= 1.25 then
        return x, math.max(-9.4, y)
    end
    local d = math.sqrt(x * x + y * y)
    local maxR = Island.CoastRadiusAt(x, y)
    if d > maxR and d > 1e-5 then
        local k = maxR / d
        x, y = x * k, y * k
    end
    return x, y
end

function Island.GetObstacles()
    return OBSTACLES
end

function Island.NearDock()
    local p = Island.player
    return p.y <= -6.2 and math.abs(p.x) <= 2.6
end

function Island.EnsureNodes(id)
    local now = os.time()
    local iid = id or Island.activeId or "near_1"
    local isl = State.data.island
    isl.byId = isl.byId or {}
    -- 兼容旧档：将尚未按岛分桶的 nodes 迁移到近海椰林小岛
    if iid == "near_1" and not isl.byId[iid] and isl.nodes and #isl.nodes >= #NODE_TEMPLATES and (isl.resetAt or 0) > now then
        isl.byId[iid] = { nodes = isl.nodes, resetAt = isl.resetAt }
    end
    local bucket = isl.byId[iid]
    if not bucket or not bucket.nodes or #bucket.nodes < #NODE_TEMPLATES or (bucket.resetAt or 0) <= now then
        local nodes = {}
        for i, t in ipairs(NODE_TEMPLATES) do
            nodes[i] = {
                id = t.id or i,
                kind = t.kind,
                name = t.name,
                x = t.x,
                y = t.y,
                zone = t.zone,
                taken = false,
                isChest = t.isChest == true,
            }
        end
        bucket = { nodes = nodes, resetAt = now + 7200 }
        isl.byId[iid] = bucket
    end
    isl.nodes = bucket.nodes
    isl.resetAt = bucket.resetAt
end

function Island.Enter(id)
    Island.activeId = id or "near_1"
    Island.EnsureNodes(Island.activeId)
    State.data.island.discovered[Island.activeId] = true
    -- 总是出生在南岸泊船木栈桥上、面朝北面岛屿腹地，位置关系一目了然
    Island.player.x, Island.player.y = 0, -7.2
    Island.player.face = math.pi * 0.5
end

function Island.NearestNode(maxDist)
    Island.EnsureNodes()
    local px, py = Island.player.x, Island.player.y
    local r = maxDist or 2.2
    local best, bestD = nil, r * r
    for _, n in ipairs(State.data.island.nodes) do
        if not n.taken then
            local dx, dy = n.x - px, n.y - py
            local d2 = dx * dx + dy * dy
            if d2 < bestD then best, bestD = n, d2 end
        end
    end
    return best
end

function Island.FindNodeAt(wx, wy, radius)
    Island.EnsureNodes()
    local r = radius or 1.45
    local best, bestD = nil, r * r
    for _, n in ipairs(State.data.island.nodes) do
        if not n.taken then
            local dx, dy = n.x - wx, n.y - wy
            local d2 = dx * dx + dy * dy
            if d2 < bestD then best, bestD = n, d2 end
        end
    end
    return best
end

function Island.GatherNode(n)
    if not n or n.taken then return false, "taken" end
    n.taken = true
    local tpl = NODE_TEMPLATES[n.id]
    local loot = tpl and tpl.loot or { { "wood", 1 } }
    local bonus = (Island.activeId == "mid_1") and 2 or 1
    local granted = {}
    for _, it in ipairs(loot) do
        local rare = (it[1] == "chart_piece" or it[1] == "steam_core" or it[1] == "deep_pearl")
        local qty = rare and it[2] or (it[2] * bonus)
        State.AddItem(it[1], qty)
        granted[#granted + 1] = { it[1], qty }
    end
    if Island.activeId == "mid_1" and n.isChest then
        State.AddItem("coral_alloy", 1)
        granted[#granted + 1] = { "coral_alloy", 1 }
    end
    if n.isChest then
        for _, b in ipairs(Config.Builds) do
            if not State.data.blueprints[b.id] then
                State.data.blueprints[b.id] = true
                break
            end
        end
    end
    State.AddXP(n.isChest and 35 or 18)
    State.RecordStat("gather", n.kind, 1)
    return true, granted, n
end

function Island.GatherNearest()
    local n = Island.NearestNode()
    if not n then return false, "far" end
    return Island.GatherNode(n)
end

function Island.GetProgress()
    Island.EnsureNodes()
    local total = #State.data.island.nodes
    local left = 0
    for _, n in ipairs(State.data.island.nodes) do
        if not n.taken then left = left + 1 end
    end
    local islName = "椰林小岛"
    for _, I in ipairs(Config.World.islands or {}) do
        if I.id == Island.activeId then islName = I.name; break end
    end
    return total - left, total, islName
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

local function BuildDefName(id)
    for _, b in ipairs(Config.Builds) do
        if b.id == id then return b.name end
    end
    return id
end

function Island.CheckVehicleUpgrade(targetIdx)
    local cur = State.data.raft.vehicle or 1
    local v = Config.Vehicles[targetIdx]
    if not v then return false, "invalid", "未知载具" end

    local reqs = v.reqs or {}
    local tilesHave = State.TileCount()
    local tilesNeed = reqs.tiles or 0
    local comfortHave = State.GetComfort()
    local comfortNeed = reqs.comfort or 0
    local fishHave = State.CodexFishCount()
    local fishNeed = reqs.codexFish or 0
    local facs = {}
    local missingFac = nil
    for _, rf in ipairs(reqs.facs or {}) do
        local have = State.FacilityCount(rf[1])
        local need = rf[2]
        local bName = BuildDefName(rf[1])
        facs[#facs + 1] = { id = rf[1], name = bName, have = have, need = need }
        if (not missingFac) and have < need then
            missingFac = { name = bName, have = have, need = need }
        end
    end
    local info = {
        tilesHave = tilesHave, tilesNeed = tilesNeed,
        comfortHave = comfortHave, comfortNeed = comfortNeed,
        fishHave = fishHave, fishNeed = fishNeed,
        facs = facs,
    }

    if cur >= targetIdx then return false, "owned", "已拥有此船阶", info end
    if targetIdx ~= cur + 1 then return false, "order", "请先升级前序船体", info end
    if State.data.level < v.level then
        return false, "level", string.format(Config.Text.needLevel, v.level), info
    end
    if tilesNeed > 0 and tilesHave < tilesNeed then
        return false, "tiles", string.format("需扩建至%d格(%d/%d)", tilesNeed, tilesHave, tilesNeed), info
    end
    if comfortNeed > 0 and comfortHave < comfortNeed then
        return false, "comfort", string.format("需舒适度%d(%d/%d)", comfortNeed, comfortHave, comfortNeed), info
    end
    if fishNeed > 0 and fishHave < fishNeed then
        return false, "codex_fish", string.format("需解锁%d种鱼鉴", fishNeed), info
    end
    if missingFac then
        return false, "facility", string.format("需先建 %s %d/%d", missingFac.name, missingFac.have, missingFac.need), info
    end
    if not State.HasCost(v.cost) then
        return false, "cost", "缺少升阶稀缺材料", info
    end
    return true, "ok", "可融合升阶", info
end

function Island.UpgradeVehicle()
    local cur = State.data.raft.vehicle or 1
    local nxt = Config.Vehicles[cur + 1]
    if not nxt then return false, "max", "已达最高船阶" end
    local ok, reason, detail = Island.CheckVehicleUpgrade(cur + 1)
    if not ok then return false, reason, detail end
    State.SpendCost(nxt.cost)
    State.data.raft.vehicle = cur + 1
    State.EnsureVesselHullTiles(cur + 1)
    State.data.raft.activeDeck = nxt.decks or 1
    State.AddXP(80 + cur * 40)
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

_ = Hash01
return Island
