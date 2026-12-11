-- ============================================================================
-- Game/State.lua · 玩家数据、背包容量、状态效果、任务系统、事件总线（纯 Lua）
-- ============================================================================

local Config = require("Game/Config")
local Prefs = require("Game/Prefs")

local State = {}

local SAVE_VERSION = 2
State.SAVE_VERSION = SAVE_VERSION

local listeners_ = {}

function State.On(evt, fn)
    local l = listeners_[evt]
    if not l then
        l = {}
        listeners_[evt] = l
    end
    l[#l + 1] = fn
end

function State.Emit(evt, ...)
    local l = listeners_[evt]
    if not l then return end
    for i = 1, #l do l[i](...) end
end

local function DefaultTiles()
    local tiles = {}
    for gx = -1, 1 do
        for gy = -1, 1 do
            tiles[gx .. "," .. gy] = { gx = gx, gy = gy, hp = Config.Raft.tileMaxHp, maxHp = Config.Raft.tileMaxHp }
        end
    end
    return tiles
end

local function FreshData()
    return {
        saveVersion = SAVE_VERSION,
        savedAt = 0,
        saveSeq = 0,
        hp = Config.Survival.max,
        water = Config.Survival.max,
        food = Config.Survival.max,
        level = 1,
        xp = 0,
        quest = 1,
        questFinished = false,
        salvaged = 0,
        used = 0,
        dead = false,
        inv = {
            wood = 2,
            cup_empty = 1,
            hook = 1,
        },
        questStats = {
            built = {},
            crafted = {},
            fish = 0,
            planted = 0,
            gathered = 0,
            harvested = 0,
            repelShark = 0,
            orders = 0,
        },
        raft = {
            tiles = DefaultTiles(),
            facilities = {},
            vehicle = 1,
            anchored = false,
            fuel = 0,
        },
        blueprints = {
            foundation = true, chest = true, purifier = true, grill = true,
            planter = true, sail = true, workbench = true, net = true, anchor = true,
            bed = true, rain_catcher = true, lantern = true, shark_fence = true,
            smelter = true, loom = true, stew_pot = true, coop = true,
            beehive = true, greenhouse = true, sprinkler = true, hammock = true, parasol = true,
        },
        codex = { fish = {}, crops = {} },
        dayNight = { day = 1, time = 0.2, weather = "sunny" },
        cat = { name = Config.Cat.defaultName, mood = 10, affinity = 1, lastPetAt = 0, alert = false },
        island = { nodes = {}, resetAt = 0, discovered = { near_1 = true } },
        wrecks = { cooldowns = {} },
        merchant = { active = false, timer = 0, stock = {} },
        orders = { slots = {}, nextRefreshAt = 0 },
        buffs = { doubleSalvageUntil = 0, satiatedUntil = 0, xpBoostUntil = 0 },
        adLimits = { day = 1, revive = 0, doubleSalvage = 0, ripenCrop = 0, refreshShop = 0 },
        milestones = { raft = 0, fish = 0, voyage = 0, trade = 0 },
        guideDismissed = false,
        redeemedCodes = {},
        visitedChunks = {},
    }
end

State.data = FreshData()
State.playing = false
State.godMode = false
State.islandDist = 999

function State.Reset()
    State.data = FreshData()
    State.playing = false
    State.godMode = false
    State.islandDist = 999
    State.Emit("reset")
    State.Emit("stats")
    State.Emit("quest")
    State.Emit("inv")
    State.Emit("raft")
end

-- ---------------------------------------------------------------------------
-- 背包容量、计数与工具等级
-- ---------------------------------------------------------------------------
function State.Count(id)
    return State.data.inv[id] or 0
end

function State.TileCount()
    local n = 0
    for _ in pairs(State.data.raft.tiles) do n = n + 1 end
    return n
end

function State.FacilityCount(kind)
    local n = 0
    for _, f in pairs(State.data.raft.facilities) do
        if f.id == kind then n = n + 1 end
    end
    return n
end

function State.Capacity()
    return Config.Survival.baseSlots + State.FacilityCount("chest") * Config.Survival.chestSlots
end

function State.UsedSlots()
    local d = State.data.inv
    local used = 0
    for id, count in pairs(d) do
        if count and count > 0 and id ~= "coin" then
            local def = Config.Items[id]
            local st = (def and def.stack) or 99
            used = used + math.ceil(count / st)
        end
    end
    return used
end

function State.HookLevel()
    if State.Count("hook_3") > 0 then return 3 end
    if State.Count("hook_2") > 0 then return 2 end
    return 1
end

function State.RodLevel()
    if State.Count("rod_4") > 0 then return 4 end
    if State.Count("rod_3") > 0 then return 3 end
    if State.Count("rod_2") > 0 then return 2 end
    if State.Count("rod") > 0 then return 1 end
    return 0
end

function State.AddItem(id, n)
    n = n or 1
    local d = State.data.inv
    local prev = d[id] or 0
    if n > 0 and prev == 0 and id ~= "coin" then
        if State.UsedSlots() >= State.Capacity() then
            return 0, false
        end
    end
    local nextVal = math.max(0, prev + n)
    d[id] = nextVal
    State.Emit("inv", id, n, d[id])
    State.CheckQuest()
    return d[id], true
end

function State.HasCost(cost)
    if not cost then return true end
    for _, c in ipairs(cost) do
        if State.Count(c[1]) < c[2] then return false end
    end
    return true
end

function State.SpendCost(cost)
    if not State.HasCost(cost) then return false end
    for _, c in ipairs(cost) do
        State.AddItem(c[1], -c[2])
    end
    return true
end

-- ---------------------------------------------------------------------------
-- 使用食物/饮品
-- ---------------------------------------------------------------------------
function State.UseItem(id)
    local def = Config.Items[id]
    if not def or not def.use or State.Count(id) <= 0 then return false, "empty" end
    local d = State.data
    local mx = Config.Survival.max
    local u = def.use
    local canHeal = (u.hp or 0) > 0 and d.hp < mx
    local canWater = (u.water or 0) > 0 and d.water < mx
    local canFood = (u.food or 0) > 0 and d.food < mx
    if not canHeal and not canWater and not canFood and not u.satiated and not u.xpBoost then
        return false, "full"
    end
    d.inv[id] = d.inv[id] - 1
    d.water = math.min(mx, d.water + (u.water or 0))
    d.food = math.min(mx, d.food + (u.food or 0))
    d.hp = math.min(mx, d.hp + (u.hp or 0))
    if u.satiated then d.buffs.satiatedUntil = os.time() + u.satiated end
    if u.xpBoost then d.buffs.xpBoostUntil = os.time() + u.xpBoost end
    if id == "cup_freshwater" then
        d.inv.cup_empty = (d.inv.cup_empty or 0) + 1
    end
    State.Emit("inv", id, -1, d.inv[id])
    State.Emit("stats")
    local q = Config.Quests[d.quest]
    if q and q.type == "use" and q.item == id then
        d.used = d.used + 1
    end
    State.CheckQuest()
    return true
end

-- ---------------------------------------------------------------------------
-- 打捞结算与奖励（支持双倍打捞激励加成）
-- ---------------------------------------------------------------------------
function State.IsDoubleSalvage()
    return (State.data.buffs.doubleSalvageUntil or 0) > os.time()
end

function State.OnSalvaged(debrisType)
    local def = Config.DebrisTypes[debrisType]
    if not def then return {} end
    local d = State.data
    local q = Config.Quests[d.quest]
    if q and q.type == "salvage" then
        d.salvaged = d.salvaged + 1
    end
    State.AddXP(Config.Level.xpPerSalvage)
    local mult = State.IsDoubleSalvage() and 2 or 1
    local out = {}
    for _, l in ipairs(def.loot) do
        local qty = l[2] * mult
        State.AddItem(l[1], qty)
        out[#out + 1] = { l[1], qty }
    end
    if def.bpChance and math.random() < def.bpChance then
        for _, b in ipairs(Config.Builds) do
            if not d.blueprints[b.id] then
                d.blueprints[b.id] = true
                State.Emit("toast", "解锁图纸：" .. b.name)
                break
            end
        end
    end
    State.CheckQuest()
    return out
end

function State.XPNeed(level)
    local need = Config.Level.need
    return need[math.min(level, #need)]
end

function State.GetEffects()
    local d = State.data
    local eff = {}
    eff.thirsty = d.water < 20
    eff.hungry = d.food < 20
    eff.satiated = (d.water > 80 and d.food > 80) or ((d.buffs.satiatedUntil or 0) > os.time())
    eff.raining = d.dayNight.weather == "rain" or d.dayNight.weather == "storm"
    local t = d.dayNight.time or 0.2
    local isNight = t >= Config.DayNight.duskEnd and t < Config.DayNight.nightEnd
    eff.darkNight = isNight and State.FacilityCount("lantern") == 0
    eff.casual = Prefs.data.casualMode == true
    return eff
end

function State.AddXP(n)
    local d = State.data
    local eff = State.GetEffects()
    local mult = 1.0
    if eff.satiated then mult = mult + 0.1 end
    if (d.buffs.xpBoostUntil or 0) > os.time() then mult = mult + 0.2 end
    d.xp = d.xp + math.floor(n * mult + 0.5)
    local leveled = false
    while d.xp >= State.XPNeed(d.level) do
        d.xp = d.xp - State.XPNeed(d.level)
        d.level = d.level + 1
        leveled = true
    end
    if leveled then State.Emit("level", d.level) end
end

-- ---------------------------------------------------------------------------
-- 统计记录（建造 / 制作 / 钓鱼 / 种田 / 采集 / 鲨鱼 / 订单）
-- ---------------------------------------------------------------------------
function State.RecordStat(kind, key, delta)
    local st = State.data.questStats
    delta = delta or 1
    if kind == "build" then
        st.built[key] = (st.built[key] or 0) + delta
    elseif kind == "craft" then
        st.crafted[key] = (st.crafted[key] or 0) + delta
    elseif kind == "fish" then
        st.fish = (st.fish or 0) + delta
    elseif kind == "plant" then
        st.planted = (st.planted or 0) + delta
    elseif kind == "gather" then
        st.gathered = (st.gathered or 0) + delta
    elseif kind == "harvest" then
        st.harvested = (st.harvested or 0) + delta
    elseif kind == "repel_shark" then
        st.repelShark = (st.repelShark or 0) + delta
    elseif kind == "order" then
        st.orders = (st.orders or 0) + delta
    end
    State.CheckQuest()
end

-- ---------------------------------------------------------------------------
-- 任务进度与跳转
-- ---------------------------------------------------------------------------
function State.QuestProgress()
    local d = State.data
    local q = Config.Quests[d.quest]
    if not q then return 0, 0 end
    local st = d.questStats
    if q.type == "salvage" then return math.min(d.salvaged, q.count), q.count end
    if q.type == "item" then return math.min(State.Count(q.item), q.count), q.count end
    if q.type == "use" then return math.min(d.used, q.count), q.count end
    if q.type == "build" then
        local cur = math.max(st.built[q.target] or 0, State.FacilityCount(q.target))
        if q.target == "foundation" then cur = math.max(cur, State.TileCount() - 9) end
        return math.min(cur, q.count), q.count
    end
    if q.type == "craft" then return math.min(st.crafted[q.target] or 0, q.count), q.count end
    if q.type == "fish" then return math.min(st.fish or 0, q.count), q.count end
    if q.type == "plant" then return math.min(st.planted or 0, q.count), q.count end
    if q.type == "gather" then return math.min(st.gathered or 0, q.count), q.count end
    if q.type == "harvest" then return math.min(st.harvested or 0, q.count), q.count end
    if q.type == "repel_shark" then return math.min(st.repelShark or 0, q.count), q.count end
    if q.type == "raft_size" then return math.min(State.TileCount(), q.count), q.count end
    if q.type == "vehicle" then return math.min(d.raft.vehicle or 1, q.count), q.count end
    if q.type == "order" then return math.min(st.orders or 0, q.count), q.count end
    if q.type == "codex_fish" then return math.min(State.CodexFishCount(), q.count), q.count end
    if q.type == "comfort" then return math.min(State.GetComfort(), q.count), q.count end
    if q.type == "reach" then
        return (State.islandDist <= Config.World.reachDist) and 1 or 0, 1
    end
    return 0, 0
end

function State.GetComfort()
    local c = 0
    for _, f in pairs(State.data.raft.facilities) do
        for _, b in ipairs(Config.Builds) do
            if b.id == f.id then
                c = c + (b.comfort or 0)
                break
            end
        end
    end
    return c
end

function State.CodexFishCount()
    local n = 0
    for _, got in pairs(State.data.codex.fish or {}) do
        if got then n = n + 1 end
    end
    return n
end

local function MilestoneStatValue(stat)
    local d = State.data
    if stat == "raft_size" then return State.TileCount() end
    if stat == "codex_fish" then return State.CodexFishCount() end
    if stat == "vehicle" then return d.raft.vehicle or 1 end
    if stat == "order" then return (d.questStats and d.questStats.orders) or 0 end
    return 0
end

function State.MilestoneStatus(trackId)
    local tr
    for _, m in ipairs(Config.Milestones or {}) do
        if m.id == trackId then tr = m; break end
    end
    if not tr then return 0, nil, 0, false end
    local ms = State.data.milestones or {}
    local claimed = ms[trackId] or 0
    local nxt = tr.tiers[claimed + 1]
    local cur = MilestoneStatValue(tr.stat)
    local canClaim = nxt ~= nil and cur >= nxt.target
    return claimed, nxt, cur, canClaim
end

function State.ClaimMilestone(trackId)
    local claimed, nxt, _, canClaim = State.MilestoneStatus(trackId)
    if not canClaim or not nxt then return false end
    State.data.milestones = State.data.milestones or {}
    State.data.milestones[trackId] = claimed + 1
    if (nxt.coin or 0) > 0 then State.AddItem("coin", nxt.coin) end
    if (nxt.xp or 0) > 0 then State.AddXP(nxt.xp) end
    State.Emit("quest")
    return true, nxt
end

function State.QuestText()
    local q = Config.Quests[State.data.quest]
    if not q then return "" end
    if q.type == "none" then return q.desc end
    if q.type == "reach" then
        local m = math.max(0, math.floor(State.islandDist - Config.World.reachDist + 0.5))
        return string.format("%s (%dm)", q.desc, m)
    end
    local p, n = State.QuestProgress()
    return string.format("%s (%d/%d)", q.desc, p, n)
end

local function GrantQuestReward(q)
    if not q or not q.reward then return end
    if q.reward.xp then State.AddXP(q.reward.xp) end
    if q.reward.items then
        for _, it in ipairs(q.reward.items) do State.AddItem(it[1], it[2]) end
    end
    if q.reward.blueprints then
        for _, bp in ipairs(q.reward.blueprints) do
            State.data.blueprints[bp] = true
        end
    end
end

function State.CheckQuest()
    local d = State.data
    if d.questFinished then return end
    local q = Config.Quests[d.quest]
    if not q or q.type == "none" then return end
    local p, n = State.QuestProgress()
    State.Emit("quest", d.quest, q, p)
    if n > 0 and p >= n then
        d.questFinished = true
        GrantQuestReward(q)
        State.Emit("questDone", d.quest, q)
        if d.quest == 7 then
            State.Emit("stageClear", "新手引导")
        end
    end
end

function State.NextQuest()
    local d = State.data
    if d.quest < #Config.Quests then
        d.quest = d.quest + 1
        d.salvaged = 0
        d.used = 0
    end
    d.questFinished = false
    local q = Config.Quests[d.quest]
    local p = State.QuestProgress()
    State.Emit("quest", d.quest, q, p)
    State.CheckQuest()
end

-- ---------------------------------------------------------------------------
-- 生存属性衰减
-- ---------------------------------------------------------------------------
function State.Tick(dt)
    if not State.playing then return end
    local d = State.data
    if d.dead then return end
    if State.godMode then
        d.hp, d.water, d.food = Config.Survival.max, Config.Survival.max, Config.Survival.max
        State.Emit("stats")
        return
    end
    local S = Config.Survival
    local eff = State.GetEffects()
    local decayK = eff.casual and 0.5 or 1.0
    local waterK = eff.raining and (decayK * 0.5) or decayK
    d.water = math.max(0, d.water - S.waterDecay * waterK * dt)
    d.food = math.max(0, d.food - S.foodDecay * decayK * dt)
    if d.water <= 0 or d.food <= 0 then
        d.hp = math.max(0, d.hp - S.starveDamage * decayK * dt)
    elseif d.water > 60 and d.food > 60 then
        d.hp = math.min(S.max, d.hp + S.regen * dt)
    end
    State.Emit("stats")
    if d.hp <= 0 then
        d.dead = true
        State.Emit("dead")
    end
end

function State.Revive(full)
    local d = State.data
    local mx = Config.Survival.max
    if full then
        d.hp, d.water, d.food = mx, mx, mx
        d.buffs.satiatedUntil = os.time() + 600
    else
        d.hp, d.water, d.food = mx, mx * 0.6, mx * 0.6
    end
    d.dead = false
    State.Emit("stats")
end

function State.SetIslandDist(dist)
    local old = State.islandDist
    State.islandDist = dist
    local q = Config.Quests[State.data.quest]
    if q and q.type == "reach" and math.floor(old) ~= math.floor(dist) then
        State.CheckQuest()
    end
end

-- ---------------------------------------------------------------------------
-- 序列化 / 反序列化（用于双端存档）
-- ---------------------------------------------------------------------------
function State.Serialize()
    return State.data
end

function State.Deserialize(tbl)
    if type(tbl) ~= "table" then return false end
    local fresh = FreshData()
    local function Merge(dst, src)
        for k, v in pairs(src) do
            if type(v) == "table" and type(dst[k]) == "table" and v[1] == nil then
                Merge(dst[k], v)
            else
                dst[k] = v
            end
        end
    end
    Merge(fresh, tbl)
    -- 保证初始 3x3 地基至少有 1 格存活
    local count = 0
    for _ in pairs(fresh.raft.tiles) do count = count + 1 end
    if count == 0 then fresh.raft.tiles = DefaultTiles() end
    State.data = fresh
    State.Emit("reset")
    State.Emit("stats")
    State.Emit("quest")
    State.Emit("inv")
    State.Emit("raft")
    return true
end

return State
