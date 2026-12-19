-- ============================================================================
-- Game/Dive.lua · 《潜水员戴夫》式 2D 横版水下捕鱼与沉船交互探宝
-- 机制：
--   1. 活体巡游鱼群（浅/中/深三层 9 条鱼）+ 带绳鱼叉瞄准射叉捕鱼与眩晕击退鲨鱼
--   2. 物理贴地交互物（零漂浮拾取）：岩壁开合读秒珍珠蚌 / 船舱需多次撬开的木箱与锁箱 / 海床沙埋漂流瓶
--   3. 风险-回报随身战利品袋：安全上浮 100% 入包；水下缺氧昏迷救援损失 50% 收获
-- ============================================================================

local Config = require("Game/Config")
local State = require("Game/State")

local Dive = {
    MIN_X = -11.5,
    MAX_X = 11.5,
    FLOOR_Y = -16.8,
    SURFACE_Y = 0,
    active = false,
    wreckIdx = 1,
    biome = "shallow",
    time = 0,
    ox = 100,
    oxMax = 100,
    oxDrain = 2.4,
    collectedCount = 0,
    totalCount = 7,
    fishCaught = 0,
    sharkHits = 0,
    diver = { x = 0, y = -1.7, vx = 0, vy = 0, face = 1, dashTimer = 0, dashCd = 0, invuln = 0, kickT = 0 },
    harpoon = { state = "idle", x = 0, y = 0, dx = 1, dy = 0, dist = 0, maxDist = 5.6, cd = 0, hitFish = nil },
    haul = {},
    treasures = {},
    fish = {},
    vents = {},
    hazards = {},
    bubbles = {},
}

-- 7 处真实附着岩壁、船舱或海床沙地的可交互物（彻底杜绝空中凭空漂浮宝箱）
local INTERACT_SPECS = {
    -- 左/右岩壁峭壁珍珠蚌：周期张合（开壳采珠，闭壳强采夹手扣氧）
    { x = -7.8, y = -11.2, kind = "clam",   mode = "timing", phase = 0.0, workNeed = 1, name = "左崖珍珠蚌",   loot = { { "coin", 12 }, { "glass", 1 }, { "deep_pearl", 1 } } },
    { x = 8.1,  y = -10.4, kind = "clam",   mode = "timing", phase = 2.7, workNeed = 1, name = "右壁夜光蚌",   loot = { { "coin", 14 }, { "seed_watermelon", 1 }, { "deep_pearl", 1 } } },
    -- 沉船底层破损货舱 & 海沙边：藤壶木箱（需撬动 3 次）
    { x = -2.6, y = -14.2, kind = "crate",  mode = "pry",    phase = 0,   workNeed = 3, name = "底舱藤壶货箱", loot = { { "metal", 2 }, { "scrap", 3 }, { "rope", 2 } } },
    { x = 4.9,  y = -16.1, kind = "crate",  mode = "pry",    phase = 0,   workNeed = 3, name = "船艏沙畔木箱", loot = { { "metal", 2 }, { "plank", 3 }, { "cloth", 2 } } },
    -- 沉船底层船舱深处 & 船尾海沙：船长铁锁箱（需撬锁 4 次）
    { x = 0.5,  y = -14.8, kind = "chest",  mode = "pry",    phase = 0,   workNeed = 4, name = "船长秘藏铁箱", loot = { { "coin", 24 }, { "chart_piece", 1 }, { "steam_core", 1 } } },
    { x = -5.6, y = -16.1, kind = "chest",  mode = "pry",    phase = 0,   workNeed = 4, name = "船尾沙掩宝箱", loot = { { "coin", 18 }, { "chart_piece", 1 }, { "deep_pearl", 1 } } },
    -- 海底细沙半埋：封印海图漂流瓶（需拨沙挖出 2 次）
    { x = 2.4,  y = -16.3, kind = "bottle", mode = "dig",    phase = 0,   workNeed = 2, name = "沙埋海图瓶",   loot = { { "chart_piece", 1 }, { "message_note", 1 }, { "coin", 8 } } },
}

-- 浅/中/深三层活体游动鱼群（可瞄准射叉捕捞）
local FISH_SPECS = {
    -- 浅海层（-3.5m ~ -6.2m，一叉捕获）
    { fishId = "fish_mackerel", sprite = "dive_fish_blue",    name = "青花鲭鱼",   hp = 1, y = -3.8,  minX = -7.8, maxX = 7.5,  x = -3.2, dir = 1,  spd = 1.65 },
    { fishId = "fish_sardine",  sprite = "dive_fish_blue",    name = "银鳞沙丁鱼", hp = 1, y = -5.0,  minX = -8.0, maxX = 8.0,  x = 4.5,  dir = -1, spd = 1.95 },
    { fishId = "fish_mackerel", sprite = "dive_fish_blue",    name = "条纹鲭鱼",   hp = 1, y = -6.2,  minX = -7.2, maxX = 6.8,  x = -0.8, dir = 1,  spd = 1.75 },
    -- 中层礁石/沉船甲板旁（-7.6m ~ -11.4m，高价值珊瑚鱼）
    { fishId = "fish_seabream", sprite = "dive_fish_gold",    name = "珊瑚金鲷",   hp = 1, y = -7.8,  minX = -8.2, maxX = 8.2,  x = 2.0,  dir = -1, spd = 1.80 },
    { fishId = "fish_grouper",  sprite = "dive_fish_gold",    name = "黄金石斑鱼", hp = 1, y = -9.6,  minX = -7.5, maxX = 7.5,  x = -4.0, dir = 1,  spd = 1.55 },
    { fishId = "fish_seabream", sprite = "dive_fish_gold",    name = "沉船红鲷",   hp = 1, y = -11.3, minX = -7.0, maxX = 7.8,  x = 1.2,  dir = 1,  spd = 1.85 },
    -- 深水层（-12.5m ~ -15.2m，大型金枪鱼需 2 叉、发光灯笼鱼）
    { fishId = "fish_tuna",     sprite = "dive_fish_tuna",    name = "蓝鳍金枪鱼", hp = 2, y = -12.6, minX = -8.4, maxX = 8.4,  x = -2.8, dir = 1,  spd = 2.45 },
    { fishId = "fish_lantern",  sprite = "dive_fish_lantern", name = "深海灯笼鱼", hp = 1, y = -13.8, minX = -8.0, maxX = 8.0,  x = 4.6,  dir = -1, spd = 1.50 },
    { fishId = "fish_tuna",     sprite = "dive_fish_tuna",    name = "大眼金枪鱼", hp = 2, y = -15.0, minX = -8.2, maxX = 8.2,  x = -1.2, dir = -1, spd = 2.55 },
}

local VENT_SPECS = {
    { x = -7.6, y = -16.6, h = 5.6, cd = 0 },
    { x = 0.5,  y = -16.6, h = 5.8, cd = 0 },
    { x = 7.8,  y = -16.6, h = 5.4, cd = 0 },
}

local HAZARD_SPECS = {
    { kind = "jelly", ax = -4.2, ay = -6.8,  rx = 1.6, ry = 1.2, spd = 1.1, phase = 0.2 },
    { kind = "jelly", ax = 4.0,  ay = -8.4,  rx = 1.8, ry = 1.4, spd = 0.9, phase = 1.8 },
    { kind = "jelly", ax = -6.2, ay = -12.6, rx = 1.5, ry = 1.6, spd = 1.2, phase = 3.1 },
    { kind = "shark", ax = 1.2,  ay = -14.2, rx = 5.4, ry = 0.6, spd = 0.72, phase = 0.7 },
}

local BUBBLE_POOL = 28
local bubbleNext_ = 1
for i = 1, BUBBLE_POOL do
    Dive.bubbles[i] = { on = false, x = 0, y = 0, vy = 1.5, r = 1, t = 0, life = 1.6 }
end

local function SpawnBubble(x, y, r)
    local b = Dive.bubbles[bubbleNext_]
    bubbleNext_ = (bubbleNext_ % BUBBLE_POOL) + 1
    b.on = true
    b.x = x + (math.random() - 0.5) * 0.25
    b.y = y
    b.vy = 1.4 + math.random() * 0.9
    b.r = r or 1
    b.t = 0
    b.life = 1.1 + math.random() * 0.9
end

local function AddToHaul(id, qty)
    qty = qty or 1
    if qty <= 0 then return end
    Dive.haul[id] = (Dive.haul[id] or 0) + qty
end

function Dive.TotalHaulCount()
    local total = 0
    for _, q in pairs(Dive.haul) do
        total = total + q
    end
    return total
end

function Dive.CanEnter(wreckIdx)
    local now = os.time()
    local cd = State.data.wrecks.cooldowns[tostring(wreckIdx or 1)] or 0
    return cd <= now
end

function Dive.Start(wreckIdx, force)
    wreckIdx = wreckIdx or 1
    if not force and not Dive.CanEnter(wreckIdx) then
        return false, "cooldown"
    end
    Dive.active = true
    Dive.wreckIdx = wreckIdx
    Dive.time = 0
    local eq = State.GetEquipBonuses and State.GetEquipBonuses() or {}
    Dive.oxMax = 100 + (eq.oxBonus or 0)
    Dive.ox = Dive.oxMax
    Dive.collectedCount = 0
    Dive.totalCount = #INTERACT_SPECS
    Dive.fishCaught = 0
    Dive.sharkHits = 0
    Dive.sharkMeatDrops = 0
    Dive.haul = {}

    local d = Dive.diver
    d.x, d.y = 0, -1.7
    d.vx, d.vy = 0, 0
    d.face = 1
    d.dashTimer = 0
    d.dashCd = 0
    d.invuln = 1.0
    d.kickT = 0

    local hp = Dive.harpoon
    hp.state = "idle"
    hp.x, hp.y = d.x, d.y
    hp.dx, hp.dy = 1, 0
    hp.dist = 0
    hp.cd = 0
    hp.hitFish = nil

    local wSpec = Config.World and Config.World.wrecks and Config.World.wrecks[wreckIdx]
    local wTier = (wSpec and wSpec.tier) or ((wreckIdx <= 3) and 1 or ((wreckIdx <= 6) and 2 or ((wreckIdx <= 9) and 3 or 4)))
    local dBiome = (wSpec and wSpec.diveBiome) or "shallow"
    Dive.biome = dBiome
    Dive.treasures = {}
    for i, t in ipairs(INTERACT_SPECS) do
        local lootList = {}
        local tName = t.name
        for _, it in ipairs(t.loot) do
            local lid, lqty = it[1], it[2]
            if wTier == 1 and (lid == "steam_core" or lid == "deep_pearl") then
                lid = (lid == "steam_core") and "metal" or "coin"
                lqty = (lid == "coin") and 8 or 2
            elseif wTier == 2 and lid == "steam_core" then
                lid = "glow_kelp"
                lqty = 2
            elseif wTier >= 3 and (lid == "coin" or lid == "metal") then
                lqty = math.floor(lqty * 1.4)
            end
            lootList[#lootList + 1] = { lid, lqty }
        end
        if dBiome == "kelp" and i == 5 then
            tName = "潜艇声纳箱"
            lootList[#lootList + 1] = { "glow_kelp", 2 }
        elseif dBiome == "volcano" and (i == 5 or i == 6) then
            tName = (i == 5) and "黑曜祭坛匣" or "热泉矿匣"
            lootList[#lootList + 1] = { "obsidian", 1 }
            lootList[#lootList + 1] = { "sulfur", 1 }
        elseif dBiome == "abyss" and (i == 5 or i == 6) then
            tName = (i == 5) and "幽灵船长箱" or "极渊圣匣"
            lootList[#lootList + 1] = { "abyssal_relic", 1 }
            lootList[#lootList + 1] = { "ice_crystal", 1 }
        end
        if (i == 5 or i == 6) and State.RollRelic and math.random() < 0.35 then
            local rid = State.RollRelic(dBiome == "abyss" or dBiome == "volcano")
            if rid then lootList[#lootList + 1] = { rid, 1 } end
        end
        Dive.treasures[i] = {
            id = i,
            x = t.x,
            y = t.y,
            kind = t.kind,
            mode = t.mode,
            phase = t.phase or 0,
            work = 0,
            workNeed = t.workNeed or 1,
            shake = 0,
            name = tName,
            loot = lootList,
            taken = false,
        }
    end

    local biomeFish = FISH_SPECS
    if dBiome == "volcano" then
        biomeFish = {}
        for idx, f in ipairs(FISH_SPECS) do
            local copy = {}
            for k, v in pairs(f) do copy[k] = v end
            if idx >= 4 and idx <= 6 then
                copy.fishId = "crab_lava"
                copy.name = "火山赤蟹"
            end
            biomeFish[idx] = copy
        end
    elseif dBiome == "abyss" then
        biomeFish = {}
        for idx, f in ipairs(FISH_SPECS) do
            local copy = {}
            for k, v in pairs(f) do copy[k] = v end
            if idx >= 7 then
                copy.fishId = (idx == 8) and "fish_angler" or "fish_ice_cod"
                copy.name = (idx == 8) and "深渊灯鱼" or "极地冰鳕"
            end
            biomeFish[idx] = copy
        end
    end
    Dive.fish = {}
    for i, f in ipairs(biomeFish) do
        Dive.fish[i] = {
            id = i,
            fishId = f.fishId,
            sprite = f.sprite,
            name = f.name,
            hp = f.hp,
            maxHp = f.hp,
            x = f.x,
            y = f.y,
            baseY = f.y,
            minX = f.minX,
            maxX = f.maxX,
            dir = f.dir,
            spd = f.spd,
            spook = 0,
            alive = true,
            hooked = false,
        }
    end

    Dive.vents = {}
    for i, v in ipairs(VENT_SPECS) do
        Dive.vents[i] = { x = v.x, y = v.y, h = v.h, cd = 0 }
    end

    Dive.hazards = {}
    for i, h in ipairs(HAZARD_SPECS) do
        Dive.hazards[i] = {
            kind = h.kind,
            ax = h.ax, ay = h.ay,
            rx = h.rx, ry = h.ry,
            spd = h.spd, phase = h.phase,
            x = h.ax, y = h.ay, dir = 1,
            stun = 0,
        }
    end

    for i = 1, BUBBLE_POOL do Dive.bubbles[i].on = false end
    return true
end

--- 珍珠蚌张合节律：周期 5.4s（0~2.4s 全张可采，2.4~3.1s 抖动预警将合，3.1~5.4s 紧闭防夹）
function Dive.GetClamState(t)
    if not t or t.kind ~= "clam" then return "open" end
    local cyc = (Dive.time + (t.phase or 0)) % 5.4
    if cyc < 2.4 then return "open" end
    if cyc < 3.1 then return "warn" end
    return "closed"
end

function Dive.IsClamOpen(t)
    local st = Dive.GetClamState(t)
    return st == "open" or st == "warn"
end

function Dive.NearestTreasure(maxDist)
    if not Dive.active then return nil end
    local d = Dive.diver
    local r = maxDist or 2.1
    local best, bestD = nil, r * r
    for _, t in ipairs(Dive.treasures) do
        if not t.taken then
            local dx, dy = t.x - d.x, t.y - d.y
            local d2 = dx * dx + dy * dy
            if d2 < bestD then best, bestD = t, d2 end
        end
    end
    return best
end

function Dive.FindTreasureAt(wx, wy, radius)
    if not Dive.active then return nil end
    local r = radius or 1.6
    local best, bestD = nil, r * r
    for _, t in ipairs(Dive.treasures) do
        if not t.taken then
            local dx, dy = t.x - wx, t.y - wy
            local d2 = dx * dx + dy * dy
            if d2 < bestD then best, bestD = t, d2 end
        end
    end
    return best
end

function Dive.FindAimFish(maxDist)
    if not Dive.active then return nil end
    local d = Dive.diver
    local r = maxDist or Dive.harpoon.maxDist
    local best, bestScore = nil, 1e9
    for _, f in ipairs(Dive.fish) do
        if f.alive and not f.hooked then
            local dx, dy = f.x - d.x, f.y - d.y
            local d2 = dx * dx + dy * dy
            if d2 <= r * r then
                -- 同方向目标优先加权，手感更贴近真实瞄准
                local inFront = (dx * d.face >= -0.4)
                local score = d2 * (inFront and 0.65 or 1.4)
                if score < bestScore then best, bestScore = f, score end
            end
        end
    end
    if not best then
        for _, h in ipairs(Dive.hazards) do
            if h.kind == "shark" and (h.stun or 0) <= 0 then
                local dx, dy = h.x - d.x, h.y - d.y
                local d2 = dx * dx + dy * dy
                if d2 <= r * r then
                    return h
                end
            end
        end
    end
    return best
end

function Dive.FireHarpoon(tx, ty)
    if not Dive.active then return false, "inactive" end
    local hp = Dive.harpoon
    if hp.state ~= "idle" or hp.cd > 0 then return false, "cd" end
    local d = Dive.diver
    local dx, dy
    if tx ~= nil and ty ~= nil then
        dx, dy = tx - d.x, ty - d.y
    else
        local aim = Dive.FindAimFish()
        if aim then
            dx, dy = aim.x - d.x, aim.y - d.y
        else
            dx, dy = d.face, 0
        end
    end
    local len = math.sqrt(dx * dx + dy * dy)
    if len < 1e-4 then dx, dy, len = d.face, 0, 1 end
    hp.dx, hp.dy = dx / len, dy / len
    if math.abs(hp.dx) > 0.1 then
        d.face = (hp.dx >= 0) and 1 or -1
    end
    hp.x, hp.y = d.x + hp.dx * 0.45, d.y + hp.dy * 0.45
    hp.dist = 0.45
    hp.hitFish = nil
    hp.state = "out"
    hp.cd = 0.55
    for _ = 1, 3 do SpawnBubble(hp.x, hp.y, 1.3) end
    return true
end

function Dive.InteractTarget(t)
    if not Dive.active or not t or t.taken then return false, "invalid" end
    if t.mode == "timing" then
        if not Dive.IsClamOpen(t) then
            -- 珍珠蚌紧闭时硬撬会被夹伤并消耗 10% 氧气
            local d = Dive.diver
            Dive.ox = math.max(0, Dive.ox - 10)
            d.invuln = 0.8
            local dx = (d.x >= t.x) and 1 or -1
            d.vx = dx * 3.8
            d.vy = 1.6
            t.shake = 0.25
            State.Emit("divePinch", t)
            return false, "closed"
        end
        t.taken = true
        Dive.collectedCount = Dive.collectedCount + 1
        for _, it in ipairs(t.loot) do AddToHaul(it[1], it[2]) end
        State.AddXP(18)
        for _ = 1, 4 do SpawnBubble(t.x, t.y, 1.6) end
        State.Emit("diveLoot", t, t.loot)
        return true, "collected", t.loot, t
    end

    -- 船舱货箱 / 锁箱 / 沙埋漂流瓶：分段撬开或拨沙挖掘
    t.work = (t.work or 0) + 1
    t.shake = 0.25
    for _ = 1, 3 do SpawnBubble(t.x, t.y + 0.2, 1.5) end
    if t.work < (t.workNeed or 1) then
        State.Emit("diveWork", t, t.work, t.workNeed)
        return false, "progress", t.work, t.workNeed, t
    end

    t.taken = true
    Dive.collectedCount = Dive.collectedCount + 1
    for _, it in ipairs(t.loot) do AddToHaul(it[1], it[2]) end
    State.AddXP(22)
    for _ = 1, 5 do SpawnBubble(t.x, t.y, 2.0) end
    State.Emit("diveLoot", t, t.loot)
    if Dive.collectedCount >= Dive.totalCount then
        State.Emit("toast", "沉船遗迹宝藏全部开启！")
    end
    return true, "collected", t.loot, t
end

function Dive.InteractNearest()
    local t = Dive.NearestTreasure()
    if not t then return false, "far" end
    return Dive.InteractTarget(t)
end

-- 兼容旧调用命名
Dive.CollectTreasure = Dive.InteractTarget
Dive.CollectNearest = Dive.InteractNearest

function Dive.Dash()
    if not Dive.active then return false end
    local d = Dive.diver
    if d.dashCd > 0 then return false, "cd" end
    d.dashTimer = 0.28
    d.dashCd = 0.85
    for _ = 1, 3 do SpawnBubble(d.x - d.face * 0.4, d.y, 2) end
    return true
end

function Dive.Finish(reason)
    if not Dive.active then return end
    Dive.active = false
    Dive.harpoon.state = "idle"
    Dive.harpoon.hitFish = nil
    reason = reason or "manual"

    local keptTotal, droppedTotal = 0, 0
    if reason == "suffocate" then
        -- 耗氧昏迷紧急上浮：按风险回报规则损失一半（向下取整）暂存战利品
        for id, qty in pairs(Dive.haul) do
            if qty > 0 then
                local keep = math.ceil(qty * 0.5)
                local drop = qty - keep
                keptTotal = keptTotal + keep
                droppedTotal = droppedTotal + drop
                if keep > 0 then State.AddItem(id, keep) end
            end
        end
        State.data.hp = math.max(10, State.data.hp - 12)
        State.Emit("stats")
    else
        -- 安全返航：100% 收获全额存入木筏背包
        for id, qty in pairs(Dive.haul) do
            if qty > 0 then
                keptTotal = keptTotal + qty
                State.AddItem(id, qty)
            end
        end
    end

    if (Dive.collectedCount + Dive.fishCaught) > 0 then
        State.data.wrecks.cooldowns[tostring(Dive.wreckIdx)] = os.time() + 1800
    end
    State.Emit("diveEnd", reason, keptTotal, droppedTotal)
end

local function UpdateHarpoon(dt)
    local hp = Dive.harpoon
    if hp.cd > 0 then hp.cd = math.max(0, hp.cd - dt) end
    if hp.state == "idle" then return end
    local d = Dive.diver
    if hp.state == "out" then
        local step = 15.0 * dt
        hp.dist = hp.dist + step
        hp.x = hp.x + hp.dx * step
        hp.y = hp.y + hp.dy * step

        -- 判定命中游动鱼群
        for _, f in ipairs(Dive.fish) do
            if f.alive and not f.hooked then
                local dx, dy = f.x - hp.x, f.y - hp.y
                if dx * dx + dy * dy <= 0.72 * 0.72 then
                    local dmg = (State.Count("harpoon_steel") > 0) and 2 or 1
                    f.hp = f.hp - dmg
                    f.spook = 1.6
                    for _ = 1, 4 do SpawnBubble(f.x, f.y, 1.8) end
                    if f.hp <= 0 then
                        f.hooked = true
                        hp.hitFish = f
                    end
                    hp.state = "reel"
                    return
                end
            end
        end

        -- 判定命中巡游深海鲨鱼（眩晕击退 4.5s + 每 2 叉掉一块鲨鱼肉）
        for _, h in ipairs(Dive.hazards) do
            if h.kind == "shark" and (h.stun or 0) <= 0.2 then
                local dx, dy = h.x - hp.x, h.y - hp.y
                if dx * dx + dy * dy <= 1.28 * 1.28 then
                    h.stun = 4.5
                    Dive.sharkHits = Dive.sharkHits + 1
                    local droppedMeat = (Dive.sharkHits % 2 == 0) and ((Dive.sharkMeatDrops or 0) < 2)
                    if droppedMeat then
                        Dive.sharkMeatDrops = (Dive.sharkMeatDrops or 0) + 1
                        AddToHaul("shark_meat", 1)
                    end
                    for _ = 1, 6 do SpawnBubble(h.x, h.y, 2.2) end
                    State.Emit("diveSharkHit", droppedMeat)
                    hp.state = "reel"
                    return
                end
            end
        end

        if hp.dist >= hp.maxDist or hp.x <= Dive.MIN_X - 0.5 or hp.x >= Dive.MAX_X + 0.5
            or hp.y <= Dive.FLOOR_Y + 0.2 or hp.y >= -0.2 then
            hp.state = "reel"
        end
    elseif hp.state == "reel" then
        local dx, dy = d.x - hp.x, d.y - hp.y
        local dist = math.sqrt(dx * dx + dy * dy)
        local rSpd = hp.hitFish and 11.5 or 17.5
        if dist <= rSpd * dt + 0.35 then
            if hp.hitFish then
                local f = hp.hitFish
                f.alive = false
                f.hooked = false
                Dive.fishCaught = Dive.fishCaught + 1
                AddToHaul(f.fishId, 1)
                State.data.codex.fish[f.fishId] = true
                State.RecordStat("fish", f.fishId, 1)
                State.AddXP(15)
                State.Emit("diveFish", f)
                hp.hitFish = nil
            end
            hp.state = "idle"
        else
            hp.x = hp.x + (dx / dist) * rSpd * dt
            hp.y = hp.y + (dy / dist) * rSpd * dt
            if hp.hitFish then
                hp.hitFish.x = hp.x
                hp.hitFish.y = hp.y
            end
        end
    end
end

function Dive.Update(dt, mx, my)
    if not Dive.active then return end
    Dive.time = Dive.time + dt
    local d = Dive.diver
    if d.invuln > 0 then d.invuln = math.max(0, d.invuln - dt) end
    if d.dashCd > 0 then d.dashCd = math.max(0, d.dashCd - dt) end
    if d.dashTimer > 0 then d.dashTimer = math.max(0, d.dashTimer - dt) end

    for _, t in ipairs(Dive.treasures) do
        if (t.shake or 0) > 0 then t.shake = math.max(0, t.shake - dt) end
    end

    mx, my = mx or 0, my or 0
    local len = math.sqrt(mx * mx + my * my)
    if len > 1 then mx, my = mx / len, my / len end
    if math.abs(mx) > 0.08 and Dive.harpoon.state == "idle" then
        d.face = (mx >= 0) and 1 or -1
    end

    local spd = (d.dashTimer > 0) and 7.6 or 4.5
    local accelK = math.min(1, 8.0 * dt)
    local tvx = mx * spd
    local tvy = my * spd + ((len < 0.05) and 0.16 or 0)
    d.vx = d.vx + (tvx - d.vx) * accelK
    d.vy = d.vy + (tvy - d.vy) * accelK
    d.x = math.max(Dive.MIN_X, math.min(Dive.MAX_X, d.x + d.vx * dt))
    d.y = math.max(Dive.FLOOR_Y, math.min(-0.5, d.y + d.vy * dt))
    d.kickT = d.kickT + dt * ((len > 0.1 or d.dashTimer > 0) and 9 or 3)

    if math.random() < dt * 3.5 then
        SpawnBubble(d.x + d.face * 0.25, d.y + 0.1, 1)
    end

    -- 活体鱼群游动更新
    for _, f in ipairs(Dive.fish) do
        if f.alive and not f.hooked then
            if f.spook > 0 then f.spook = math.max(0, f.spook - dt) end
            local mul = (f.spook > 0) and 1.9 or 1.0
            f.x = f.x + f.dir * f.spd * mul * dt
            if f.x >= f.maxX then
                f.x = f.maxX; f.dir = -1
            elseif f.x <= f.minX then
                f.x = f.minX; f.dir = 1
            end
            f.y = f.baseY + math.sin(Dive.time * 2.1 + f.id * 1.3) * 0.28
        end
    end

    UpdateHarpoon(dt)

    -- 海底气泡柱补氧
    for _, v in ipairs(Dive.vents) do
        if v.cd > 0 then v.cd = math.max(0, v.cd - dt) end
        if math.random() < dt * 4.5 then
            SpawnBubble(v.x, v.y + math.random() * 0.6, 2)
        end
        if math.abs(d.x - v.x) <= 1.25 and d.y >= v.y and d.y <= (v.y + v.h) then
            local before = Dive.ox
            Dive.ox = math.min(Dive.oxMax, Dive.ox + 34 * dt)
            if v.cd <= 0 and before < Dive.oxMax - 2 then
                v.cd = 1.6
                State.Emit("diveBreath")
            end
        end
    end

    for i = 1, BUBBLE_POOL do
        local b = Dive.bubbles[i]
        if b.on then
            b.t = b.t + dt
            b.y = b.y + b.vy * dt
            if b.t >= b.life or b.y >= -0.2 then b.on = false end
        end
    end

    -- 巡游生物危害（水母与深海鲨鱼，被鱼叉击晕后暂停伤害）
    for _, h in ipairs(Dive.hazards) do
        if (h.stun or 0) > 0 then
            h.stun = math.max(0, h.stun - dt)
        else
            local ang = Dive.time * h.spd + h.phase
            local prevX = h.x
            h.x = h.ax + math.sin(ang) * h.rx
            h.y = h.ay + math.cos(ang * 1.4) * h.ry
            if math.abs(h.x - prevX) > 1e-4 then
                h.dir = (h.x >= prevX) and 1 or -1
            end
            local hitR = (h.kind == "shark") and 1.25 or 0.9
            local dx, dy = d.x - h.x, d.y - h.y
            if d.invuln <= 0 and (dx * dx + dy * dy) <= hitR * hitR then
                Dive.ox = math.max(0, Dive.ox - 18)
                d.invuln = 1.4
                local dist = math.max(0.1, math.sqrt(dx * dx + dy * dy))
                d.vx = (dx / dist) * 5.2
                d.vy = (dy / dist) * 4.0 + 1.5
                State.Emit("diveHit", h.kind)
            end
        end
    end

    local depthK = 1 + math.abs(d.y) / math.abs(Dive.FLOOR_Y) * 0.25
    Dive.ox = math.max(0, Dive.ox - Dive.oxDrain * depthK * dt)

    if Dive.time > 1.5 and d.y >= -0.85 and math.abs(d.x) <= 3.0 and (my or 0) > 0.2 then
        Dive.Finish("surface")
        return "surface"
    end
    if Dive.ox <= 0 then
        Dive.Finish("suffocate")
        return "suffocate"
    end
    return nil
end

return Dive
