-- ============================================================================
-- Game/Island.lua · 大型多区域可探索海岛、海上商人、订单板、载具与橘猫
-- 十二岛使用 PalmMap / PalmExpedition，以下 26m × 22m 为旧版布局与兼容数据。
--   · 南岸泊船木栈桥 (0, -7.8)：停靠玩家竹木筏，走回栈桥可「返航」
--   · 东侧椰林坡地 (x > +3.5)：椰子树与漂流木
--   · 西侧礁石采石滩 (x < -3.5)：岩石矿脉与沙黏土堆
--   · 北侧淡水池塘 & 浆果林 (-4..+4, y = +2..+6.8)：淡水塘 + 浆果/种子灌木
--   · 北端高地遗迹台 (+0.5..+3.5, y = +6.5..+8.5)：古代遗迹石台与双宝箱
-- ============================================================================

local Config = require("Game/Config")
local State = require("Game/State")
local Palm = require("Game/PalmExpedition")

local Island = {}

Island.RADIUS = 11.5
Island.PIER = { x = 0, y = -8.4, w = 2.6, h = 2.4 }
Island.POND = { x = -2.4, y = 4.2, r = 1.65 }
Island.player = { x = 0, y = -6.8, face = math.pi * 0.5 }
Island.activeId = "near_1"

Island.Supports3D=Palm.map.supports
function Island.IsPalm()
    return Palm.map.supports(Island.activeId)
end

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
    -- 潮塘式赶海挖沙线索点（隆起沙包 / 冒泡气孔 / 蟹洞礁缝）
    { id = 15, kind = "clue", clueType = "sand_mound",  name = "隆起沙包", x = -3.2, y = -6.8, zone = "beach" },
    { id = 16, kind = "clue", clueType = "bubble_vent", name = "冒泡气孔", x = 2.9,  y = -6.9, zone = "beach" },
    { id = 17, kind = "clue", clueType = "crab_hole",   name = "蟹洞礁缝", x = -7.0, y = -5.2, zone = "beach" },
    { id = 18, kind = "clue", clueType = "bubble_vent", name = "湿沙水眼", x = 7.2,  y = -3.4, zone = "beach" },
    { id = 19, kind = "clue", clueType = "sand_mound",  name = "退潮沙堆", x = -5.6, y = -6.2, zone = "beach" },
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
    if Island.IsPalm() then return Palm.map.blocks end
    return OBSTACLES
end

function Island.NearDock()
    local p = Island.player
    if Island.IsPalm() then return math.abs(p.x) <= 1.35 and p.y <= -65.5 end
    return p.y <= -6.2 and math.abs(p.x) <= 2.6
end

local function GetIslandDef(id)
    for _, I in ipairs(Config.World.islands or {}) do
        if I.id == id then return I end
    end
    return Config.World.islands and Config.World.islands[1]
end

local BIOME_VISUALS = {
    beach      = { bgKey = "scene_island_bg",          seaColor = { 28, 128, 174 }, pond = true },
    lighthouse = { bgKey = "scene_island_bg",          seaColor = { 28, 128, 174 }, pond = true },
    coral      = { bgKey = "scene_island_bg_coral",    seaColor = { 28, 128, 162 }, pond = true },
    mangrove   = { bgKey = "scene_island_bg_mangrove", seaColor = { 22, 92, 102 },  pond = false },
    meadow     = { bgKey = "scene_island_bg_meadow",   seaColor = { 28, 98, 164 },  pond = true },
    bazaar     = { bgKey = "scene_island_bg_bazaar",   seaColor = { 24, 86, 148 },  pond = false },
    volcano    = { bgKey = "scene_island_bg_volcano",  seaColor = { 58, 36, 48 },   pond = false },
    glacier    = { bgKey = "scene_island_bg_glacier",  seaColor = { 26, 62, 112 },  pond = false },
    ruins      = { bgKey = "scene_island_bg_ruins",    seaColor = { 34, 38, 72 },   pond = false },
}

local LANDMARK_SPECS = {
    lighthouse = {
        { id = "lm_lighthouse", kind = "lighthouse", icon = "prop_lighthouse", name = "守望老灯塔", cta = "点亮", x = 1.8, y = 7.6, r = 2.4 },
    },
    coral = {
        { id = "lm_coral_altar", kind = "coral_altar", icon = "prop_coral_altar", name = "潮汐珊瑚祭坛", cta = "祈福", x = 1.8, y = 7.8, r = 2.4 },
    },
    mangrove = {
        { id = "totem_1", kind = "totem", icon = "prop_totem", name = "西沼符文图腾", cta = "激活", x = -5.4, y = 2.2, r = 2.2 },
        { id = "totem_2", kind = "totem", icon = "prop_totem", name = "东苇符文图腾", cta = "激活", x = 5.4,  y = 2.6, r = 2.2 },
        { id = "totem_3", kind = "totem", icon = "prop_totem", name = "北坛符文图腾", cta = "激活", x = 0.8,  y = 6.8, r = 2.2 },
    },
    meadow = {
        { id = "lm_windmill", kind = "windmill", icon = "prop_windmill", name = "高地木风车磨坊", cta = "磨坊", x = 1.0, y = 7.2, r = 2.6 },
    },
    bazaar = {
        { id = "lm_bz_shop",    kind = "bazaar_shop",   icon = "prop_bazaar_npc", name = "黑市珍品商会", cta = "黑市", x = -4.6, y = 2.8, r = 2.5 },
        { id = "lm_bz_tavern",  kind = "bazaar_tavern", icon = "prop_bazaar_npc", name = "暖灯海员酒馆", cta = "热餐", x = 0.4,  y = 6.0, r = 2.5 },
        { id = "lm_bz_dock",    kind = "bazaar_dock",   icon = "prop_bazaar_npc", name = "远洋修船船坞", cta = "修船", x = 5.0,  y = 2.2, r = 2.5 },
    },
    volcano = {
        { id = "lm_hotspring",  kind = "hotspring",      icon = "prop_hotspring",      name = "碧蓝地热温泉", cta = "温泉", x = -4.8, y = 3.8, r = 2.6 },
        { id = "lm_forge",      kind = "obsidian_forge", icon = "prop_obsidian_forge", name = "黑曜炽阳锻炉", cta = "锻造", x = 1.6,  y = 7.8, r = 2.5 },
    },
    glacier = {
        { id = "lm_cryo",       kind = "cryo_tower", icon = "prop_cryo_tower", name = "极地供暖反应塔", cta = "供电", x = 1.8, y = 7.8, r = 2.5 },
    },
    ruins = {
        { id = "pillar_1", kind = "storm_pillar", icon = "prop_storm_pillar", name = "西坛风暴石柱", cta = "激活", x = -5.2, y = 3.4, r = 2.3 },
        { id = "pillar_2", kind = "storm_pillar", icon = "prop_storm_pillar", name = "东坛风暴石柱", cta = "激活", x = 4.8,  y = 1.6, r = 2.3 },
        { id = "pillar_3", kind = "storm_pillar", icon = "prop_storm_pillar", name = "神殿主石柱",   cta = "激活", x = 1.4,  y = 7.6, r = 2.4 },
    },
}

require("Game/Archipelago").landmarks=LANDMARK_SPECS
Island.lightningRing = { active = false, x = 0, y = 0, r = 2.2, t = 0 }

function Island.GetActiveProfile()
    local def = GetIslandDef(Island.activeId)
    local bType = (def and def.biomeType) or "beach"
    local vis = BIOME_VISUALS[bType] or BIOME_VISUALS.beach
    return {
        id = Island.activeId or "near_1",
        name = (def and def.name) or "椰林浅滩",
        biomeType = bType,
        bgKey = vis.bgKey,
        seaColor = vis.seaColor,
        pond = vis.pond,
    }
end

function Island.EnsureNodes(id)
    local now = os.time()
    local iid = id or Island.activeId or "near_1"
    local isl = State.data.island
    isl.byId = isl.byId or {}
    if Palm.map.supports(iid) then Palm.map.select(iid); return Palm.ensure(isl, now) end
    local def = GetIslandDef(iid)
    local bType = (def and def.biomeType) or "beach"
    local bucket = isl.byId[iid]
    if not bucket or not bucket.nodes or #bucket.nodes < #NODE_TEMPLATES or (bucket.resetAt or 0) <= now then
        local nodes = {}
        for i, t in ipairs(NODE_TEMPLATES) do
            nodes[i] = {
                id = t.id or i,
                kind = t.kind,
                clueType = t.clueType,
                name = t.name,
                x = t.x,
                y = t.y,
                zone = t.zone,
                taken = false,
                isChest = t.isChest == true,
            }
        end
        local lms = {}
        for _, ls in ipairs(LANDMARK_SPECS[bType] or {}) do
            lms[#lms + 1] = {
                id = ls.id, kind = ls.kind, icon = ls.icon, name = ls.name,
                cta = ls.cta, x = ls.x, y = ls.y, r = ls.r, done = false,
            }
        end
        bucket = { nodes = nodes, landmarks = lms, resetAt = now + 7200 }
        isl.byId[iid] = bucket
    elseif not bucket.landmarks then
        bucket.landmarks = {}
        for _, ls in ipairs(LANDMARK_SPECS[bType] or {}) do
            bucket.landmarks[#bucket.landmarks + 1] = {
                id = ls.id, kind = ls.kind, icon = ls.icon, name = ls.name,
                cta = ls.cta, x = ls.x, y = ls.y, r = ls.r, done = false,
            }
        end
    end
    isl.nodes = bucket.nodes
    isl.landmarks = bucket.landmarks
    isl.resetAt = bucket.resetAt
end

function Island.GetLandmarks()
    Island.EnsureNodes()
    return (State.data.island and State.data.island.landmarks) or {}
end

function Island.NearestLandmark(maxDist)
    local px, py = Island.player.x, Island.player.y
    local best, bestD = nil, 1e9
    for _, lm in ipairs(Island.GetLandmarks()) do
        local rad = maxDist or lm.r or 2.4
        local dx, dy = lm.x - px, lm.y - py
        local d2 = dx * dx + dy * dy
        if d2 <= rad * rad and d2 < bestD then
            best, bestD = lm, d2
        end
    end
    return best
end

function Island.Enter(id, resume)
    Island.activeId = id or "near_1"
    Island.EnsureNodes(Island.activeId)
    State.data.island.discovered[Island.activeId] = true
    if not resume then State.RecordStat("island_visit", Island.activeId, 1) end
    -- 总是出生在南岸泊船木栈桥上、面朝北面岛屿腹地，位置关系一目了然
    Island.player.x, Island.player.y = 0, -7.2
    Island.player.face = math.pi * 0.5
    if Island.IsPalm() then Palm.enter(Island.player, resume) end
    Island.lightningRing.active = false
    Island.lightningRing.t = 0
end

function Island.InteractLandmark(lm, forceFree)
    lm = lm or Island.NearestLandmark(3.0)
    if not lm then return false, "far" end
    local d = State.data
    d.world = d.world or {}
    d.world.puzzles = d.world.puzzles or {}
    d.world.lighthouses = d.world.lighthouses or {}

    if lm.kind == "lighthouse" then
        lm.done = true
        d.world.lighthouses["lh_calm"] = true
        if State.Count("telescope") <= 0 then
            State.AddItem("telescope", 1)
        end
        State.AddXP(80)
        State.RecordStat("lighthouse", "lh_calm", 1)
        State.Emit("lighthouseLit", { id = "lh_calm", name = "珊瑚浅滩灯塔" })
        return true, "lighthouse"
    elseif lm.kind == "coral_altar" then
        local first = not lm.done
        d.hp = Config.Survival.max
        d.water = Config.Survival.max
        d.world.coralBuffUntil = os.time() + 180
        lm.done = true
        if first then State.AddXP(65) end
        State.Emit("landmarkInteract", "coral_altar")
        return true, "coral_altar"
    elseif lm.kind == "totem" then
        if not lm.done then
            lm.done = true
            State.AddXP(35)
        end
        local allDone = true
        for _, o in ipairs(Island.GetLandmarks()) do
            if o.kind == "totem" and not o.done then allDone = false break end
        end
        if allDone and not d.world.puzzles.mangrove_vault then
            d.world.puzzles.mangrove_vault = true
            State.AddItem("glow_kelp", 4)
            State.AddItem("coral_alloy", 1)
            State.AddItem("herbal_tea", 2)
            State.RecordStat("puzzle", "mangrove", 1)
            State.Emit("landmarkInteract", "mangrove_vault")
            return true, "mangrove_vault"
        end
        State.Emit("landmarkInteract", "totem")
        return true, "totem"
    elseif lm.kind == "windmill" then
        if forceFree or State.Count("pumpkin") >= 1 then
            if not forceFree then State.AddItem("pumpkin", -1) end
            State.AddItem("dish_honey_cake", 1)
            State.AddXP(35)
            State.Emit("landmarkInteract", "windmill")
            return true, "windmill"
        elseif State.Count("potato") >= 1 then
            State.AddItem("potato", -1)
            State.AddItem("potato_baked", 2)
            State.AddXP(24)
            State.Emit("landmarkInteract", "windmill")
            return true, "windmill"
        else
            State.AddItem("berry", 2)
            State.Emit("landmarkInteract", "windmill_gift")
            return true, "windmill_gift"
        end
    elseif lm.kind == "bazaar_shop" then
        Island.SpawnMerchant()
        State.Emit("openBazaarShop")
        return true, "bazaar_shop"
    elseif lm.kind == "bazaar_tavern" then
        d.hp = Config.Survival.max
        d.water = Config.Survival.max
        d.food = Config.Survival.max
        d.temp = 24.5
        d.sickTimer = 0
        State.Emit("landmarkInteract", "bazaar_tavern")
        return true, "bazaar_tavern"
    elseif lm.kind == "bazaar_dock" then
        for _, t in pairs(d.raft.tiles) do t.hp = t.maxHp end
        for _, f in pairs(d.raft.facilities) do f.damaged = false end
        for _, I in ipairs(Config.World.islands or {}) do
            if not d.island.discovered[I.id] then
                d.island.discovered[I.id] = true
                break
            end
        end
        State.Emit("landmarkInteract", "bazaar_dock")
        return true, "bazaar_dock"
    elseif lm.kind == "hotspring" then
        d.hp = math.min(Config.Survival.max, d.hp + 40)
        d.temp = 24.5
        d.wet = 0
        d.sickTimer = 0
        State.Emit("landmarkInteract", "hotspring")
        return true, "hotspring"
    elseif lm.kind == "obsidian_forge" then
        if forceFree or State.Count("obsidian") >= 2 then
            if not forceFree then State.AddItem("obsidian", -2) end
            State.AddItem("sunstone", 1)
            if not d.world.puzzles.volcano_suit and State.Count("ice_crystal") >= 1 then
                d.world.puzzles.volcano_suit = true
                State.AddItem("ice_crystal", -1)
                State.AddItem("equip_thermal_suit", 1)
            end
            State.AddXP(65)
            State.Emit("landmarkInteract", "obsidian_forge")
            return true, "obsidian_forge"
        else
            State.AddItem("sulfur", 1)
            State.Emit("landmarkInteract", "forge_need")
            return false, "lack"
        end
    elseif lm.kind == "cryo_tower" then
        if not lm.done then
            if forceFree or State.Count("steam_core") >= 1 or State.Count("wood") >= 6 then
                if not forceFree then
                    if State.Count("steam_core") >= 1 then State.AddItem("steam_core", -1)
                    else State.AddItem("wood", -6) end
                end
                lm.done = true
                d.world.puzzles.glacier_tower = true
                State.AddItem("radio_beacon", 1)
                State.AddItem("ice_crystal", 4)
                State.AddItem("frost_berry", 3)
                State.AddXP(110)
                State.RecordStat("puzzle", "glacier", 1)
                State.Emit("landmarkInteract", "cryo_tower")
                return true, "cryo_tower"
            end
            return false, "lack"
        end
        d.temp = math.max(d.temp or 24, 24)
        State.Emit("landmarkInteract", "cryo_warm")
        return true, "cryo_warm"
    elseif lm.kind == "storm_pillar" then
        if not lm.done then
            lm.done = true
            State.AddXP(45)
        end
        local allDone = true
        for _, o in ipairs(Island.GetLandmarks()) do
            if o.kind == "storm_pillar" and not o.done then allDone = false break end
        end
        if allDone and not d.world.puzzles.ruins_vault then
            d.world.puzzles.ruins_vault = true
            State.AddItem("abyssal_relic", 2)
            State.AddItem("royal_compass", 1)
            State.AddItem("ghost_lantern", 1)
            State.RecordStat("puzzle", "ruins", 1)
            State.Emit("landmarkInteract", "ruins_vault")
            return true, "ruins_vault"
        end
        State.Emit("landmarkInteract", "storm_pillar")
        return true, "storm_pillar"
    end
    return false
end

function Island.Update(dt)
    if Island.IsPalm() then return Palm.update(dt) end
    local prof = Island.GetActiveProfile()
    if prof.biomeType ~= "ruins" or (State.data.world and State.data.world.puzzles and State.data.world.puzzles.ruins_vault) then
        Island.lightningRing.active = false
        return
    end
    local lr = Island.lightningRing
    lr.t = (lr.t or 0) + dt
    local cyc = lr.t % 4.5
    if cyc < 1.8 then
        if not lr.active then
            lr.active = true
            lr.x = math.max(-6, math.min(6, Island.player.x + (math.random() - 0.5) * 2.2))
            lr.y = math.max(-4, math.min(7, Island.player.y + (math.random() - 0.5) * 2.2))
        end
    elseif cyc >= 1.8 and cyc < 2.15 then
        if lr.active then
            lr.active = false
            local dx, dy = Island.player.x - lr.x, Island.player.y - lr.y
            if dx * dx + dy * dy <= (lr.r or 2.2) ^ 2 and not State.godMode then
                State.data.hp = math.max(20, State.data.hp - 12)
                State.Emit("stats")
                State.Emit("toast", "躲开地上雷电法阵！")
            end
        end
    else
        lr.active = false
    end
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
    if Island.IsPalm() then
        if not Palm.player or State.data.island.nodes[n.id] ~= n or Palm.map.dist(n, Island.player) > 2.6 then return false, "far" end
        if n.kind ~= "clue" then return Palm.use(n, Island.InteractLandmark) end
    end
    if not Island.IsPalm() then Palm.voyage.visit(Island.activeId) end
    n.taken = true
    -- 潮塘式赶海挖沙线索点：有几率挖出航海奇物遗珍、鲜活海产、金币或空沙坑
    if n.kind == "clue" then
        if n.buried then
            local it = n.buried
            if not State.CanStoreBatch({it}) then n.taken = false; return false, "背包和暂存箱已满" end
            n.buried = nil
            State.AddItem(it[1], it[2])
            State.AddXP(it[3])
            State.RecordStat("gather", "clue", 1)
            return true, { { it[1], it[2] } }, n
        end
        local hasShovel = State.Count("shovel") > 0
        local r = math.random()
        local emptyCut = hasShovel and 0.08 or 0.15
        local relicCut = emptyCut + (hasShovel and 0.34 or 0.22)
        local seafoodCut = relicCut + 0.35
        local granted = {}
        local relicId, isNewRelic = nil, false
        if r < emptyCut then
            State.AddXP(8)
            State.RecordStat("gather", "clue", 1)
            return true, granted, n, nil, false, true
        elseif r < relicCut then
            relicId = State.RollRelic and State.RollRelic(hasShovel) or "relic_glass_float"
            if relicId then
                State.AddItem(relicId, 1, true)
                isNewRelic = State.RecordRelic and State.RecordRelic(relicId) or false
                granted[#granted + 1] = { relicId, 1 }
            end
            State.AddItem("coin", 12, true)
            granted[#granted + 1] = { "coin", 12 }
            State.AddXP(28)
        elseif r < seafoodCut then
            local seaPool = { "fish_lobster", "crab_lava", "fish_seabream", "deep_pearl" }
            local pick = seaPool[math.random(1, #seaPool)]
            local qty = (pick == "deep_pearl") and 1 or (hasShovel and 2 or 1)
            if Island.IsPalm() and not State.CanAdd(pick, qty) then
                n.taken, n.buried = false, {pick, qty, 22}
                return false, "背包和暂存箱已满"
            end
            State.AddItem(pick, qty, not Island.IsPalm())
            granted[#granted + 1] = { pick, qty }
            State.AddXP(22)
        else
            local miscPool = { { "coin", 14 }, { "sand", 3 }, { "clay", 2 }, { "glass", 1 } }
            local pick = miscPool[math.random(1, #miscPool)]
            if Island.IsPalm() and not State.CanAdd(pick[1], pick[2]) then
                n.taken, n.buried = false, {pick[1], pick[2], 18}
                return false, "背包和暂存箱已满"
            end
            State.AddItem(pick[1], pick[2], not Island.IsPalm())
            granted[#granted + 1] = { pick[1], pick[2] }
            State.AddXP(18)
        end
        State.RecordStat("gather", "clue", 1)
        return true, granted, n, relicId, isNewRelic, false
    end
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
    if n.kind == "bush" then
        State.AddItem("herb", 1)
        granted[#granted + 1] = { "herb", 1 }
    end
    local rareBonus = (Island.activeId == "volcano_1" and "obsidian")
        or (Island.activeId == "glacier_1" and "ice_crystal")
        or (Island.activeId == "kelp_mangrove" and "glow_kelp")
        or (Island.activeId == "storm_1" and "abyssal_relic")
        or nil
    if rareBonus and (n.kind == "rock" or n.isChest) then
        State.AddItem(rareBonus, 1)
        granted[#granted + 1] = { rareBonus, 1 }
    elseif Island.activeId == "glacier_1" and n.kind == "bush" then
        State.AddItem("frost_berry", 2)
        granted[#granted + 1] = { "frost_berry", 2 }
    elseif Island.activeId == "volcano_1" and n.kind == "bush" then
        State.AddItem("sulfur", 1)
        granted[#granted + 1] = { "sulfur", 1 }
    elseif Island.activeId == "near_2" and n.kind == "rock" then
        State.AddItem("metal", 1)
        granted[#granted + 1] = { "metal", 1 }
    elseif Island.activeId == "mid_1" then
        if n.kind == "bush" then
            State.AddItem("pumpkin", 1)
            granted[#granted + 1] = { "pumpkin", 1 }
        elseif n.isChest then
            State.AddItem("coral_alloy", 1)
            State.AddItem("honey", 1)
            granted[#granted + 1] = { "coral_alloy", 1 }
            granted[#granted + 1] = { "honey", 1 }
        end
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
    local used = {}
    local start = ((State.data.dayNight.day or 1) + math.random(0, math.max(1, #pool - 1))) % #pool
    for i = 1, #pool do
        if #stock >= 6 then break end
        local p = pool[((start + i - 1) % #pool) + 1]
        if p and not used[p.id] then
            used[p.id] = true
            stock[#stock + 1] = { id = p.id, price = p.price, n = p.n, sold = false }
        end
    end
    State.data.merchant.stock = stock
end

function Island.SpawnMerchant()
    local m = State.data.merchant
    local wasActive = m.active == true
    local curDay = (State.data.dayNight and State.data.dayNight.day) or 1
    m.lastSpawnDay = curDay
    m.active = true
    m.timer = Config.Merchant.staySec
    Island.RefreshMerchantStock()
    if not wasActive then
        State.Emit("merchantSpawn")
    end
    return true
end

function Island.TryDailyMerchant()
    local m = State.data.merchant
    local curDay = (State.data.dayNight and State.data.dayNight.day) or 1
    if (m.lastSpawnDay or 0) == curDay then return false end
    return Island.SpawnMerchant()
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

local function IsOrderReachable(tpl)
    local lv = State.data.level or 1
    for _, rq in ipairs(tpl.req or {}) do
        local id = rq[1]
        if (id == "egg" or id == "honey" or id == "dish_fish_soup") and lv < 7 then return false end
        if id == "tomato" and lv < 5 then return false end
        if id == "carrot" and lv < 3 then return false end
    end
    return true
end

function Island.EnsureOrders(forceRefresh)
    local now = os.time()
    local ord = State.data.orders
    if forceRefresh or not ord.slots or #ord.slots == 0 or (ord.nextRefreshAt or 0) <= now then
        ord.slots = {}
        local valid = {}
        for idx, tpl in ipairs(Config.Orders) do
            if IsOrderReachable(tpl) then valid[#valid + 1] = idx end
        end
        if #valid == 0 then valid = { 1, 2 } end
        for i = 1, 3 do
            local idx = valid[((i + math.floor(now / 60) + (forceRefresh and i or 0)) % #valid) + 1]
            ord.slots[i] = { tplIdx = idx, done = false }
        end
        ord.nextRefreshAt = now + 14400
    end
end

function Island.RerollOrders()
    Island.EnsureOrders(true)
    return true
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
    State.Emit("vesselUp", nxt)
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
            m.anchorX = nil
            m.anchorY = nil
        end
    end
end

_ = Hash01
return Island
