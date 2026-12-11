-- ============================================================================
-- Game/State.lua · 玩家数据 + 任务 + 事件总线（纯 Lua，无引擎调用，可单测）
-- UI 只订阅事件做展示；World 只上报“打捞到什么”。
-- 事件：
--   "inv"      (id, delta, total)       物品变化
--   "stats"    ()                       生存属性变化（HUD 自行比对缓存再刷新）
--   "level"    (level)                  升级
--   "quest"    (index, quest, progress) 任务切换或进度变化
--   "questDone"(index, quest)           任务完成
--   "dead"     ()                       体力耗尽
-- ============================================================================

local Config = require("Game/Config")

local State = {}

local listeners_ = {}

function State.On(evt, fn)
    local list = listeners_[evt]
    if not list then
        list = {}
        listeners_[evt] = list
    end
    list[#list + 1] = fn
end

function State.Emit(evt, ...)
    local list = listeners_[evt]
    if not list then return end
    for i = 1, #list do
        list[i](...)
    end
end

-- 存档版本号：后续接入双端存档时随结构变化递增（见策划方案 §9.4）
State.SAVE_VERSION = 1

local function NewData()
    local inv = {}
    for _, id in ipairs(Config.ItemOrder) do inv[id] = 0 end
    return {
        version  = State.SAVE_VERSION,
        hp       = Config.Survival.max,
        water    = Config.Survival.max,
        food     = Config.Survival.max,
        level    = 1,
        xp       = 0,
        inv      = inv,
        quest    = 1,
        salvaged = 0,     -- 当前任务内的打捞计数
        used     = 0,     -- 当前任务内的使用计数
        questFinished = false,  -- 当前任务已完成、等待 HUD 播完动效后 NextQuest
        dead     = false,
    }
end

State.data = NewData()
State.playing = false
State.islandDist = 999

function State.Reset()
    State.data = NewData()
end

-- ---------------------------------------------------------------------------
-- 物品
-- ---------------------------------------------------------------------------
function State.Count(id)
    return State.data.inv[id] or 0
end

function State.AddItem(id, n)
    local inv = State.data.inv
    inv[id] = (inv[id] or 0) + n
    State.Emit("inv", id, n, inv[id])
    State.CheckQuest()
end

function State.HasCost(cost)
    for _, c in ipairs(cost) do
        if State.Count(c[1]) < c[2] then return false end
    end
    return true
end

--- 使用物品（目前只有椰子）。返回 ok, reason
function State.UseItem(id)
    local def = Config.Items[id]
    if not def or not def.use then return false, "unusable" end
    if State.Count(id) <= 0 then return false, "empty" end
    local d = State.data
    local max = Config.Survival.max
    if d.water >= max and d.food >= max then return false, "full" end
    d.inv[id] = d.inv[id] - 1
    d.water = math.min(max, d.water + (def.use.water or 0))
    d.food = math.min(max, d.food + (def.use.food or 0))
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
-- 打捞结算：World 在钩子收回后调用；返回掉落列表 { {id, n}, ... }
-- ---------------------------------------------------------------------------
function State.OnSalvaged(debrisType)
    local def = Config.DebrisTypes[debrisType]
    if not def then return {} end
    local d = State.data
    local q = Config.Quests[d.quest]
    if q and q.type == "salvage" then
        d.salvaged = d.salvaged + 1
    end
    State.AddXP(Config.Level.xpPerSalvage)
    for _, l in ipairs(def.loot) do
        State.AddItem(l[1], l[2])
    end
    State.CheckQuest()
    return def.loot
end

function State.XPNeed(level)
    local need = Config.Level.need
    return need[math.min(level, #need)]
end

function State.AddXP(n)
    local d = State.data
    d.xp = d.xp + n
    local leveled = false
    while d.xp >= State.XPNeed(d.level) do
        d.xp = d.xp - State.XPNeed(d.level)
        d.level = d.level + 1
        leveled = true
    end
    if leveled then State.Emit("level", d.level) end
end

-- ---------------------------------------------------------------------------
-- 任务
-- ---------------------------------------------------------------------------
function State.QuestProgress()
    local d = State.data
    local q = Config.Quests[d.quest]
    if not q then return 0, 0 end
    if q.type == "salvage" then return math.min(d.salvaged, q.count), q.count end
    if q.type == "item" then return math.min(State.Count(q.item), q.count), q.count end
    if q.type == "use" then return math.min(d.used, q.count), q.count end
    if q.type == "reach" then
        return (State.islandDist <= Config.World.reachDist) and 1 or 0, 1
    end
    return 0, 0
end

--- 任务描述文本，例如 “打捞漂流物 (0/1)” / “驶向小岛 (86m)”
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

function State.CheckQuest()
    local d = State.data
    if d.questFinished then return end
    local q = Config.Quests[d.quest]
    if not q or q.type == "none" then return end
    local p, n = State.QuestProgress()
    State.Emit("quest", d.quest, q, p)
    if n > 0 and p >= n then
        d.questFinished = true
        State.Emit("questDone", d.quest, q)
    end
end

--- HUD 播放完“完成”动效后调用，进入下一个任务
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
    State.CheckQuest()   -- 例如“收集木材”在切换时可能已满足
end

-- ---------------------------------------------------------------------------
-- 生存属性衰减（dt 已在 main 中钳制）
-- ---------------------------------------------------------------------------
function State.Tick(dt)
    if not State.playing then return end
    local d = State.data
    if d.dead then return end
    local S = Config.Survival
    d.water = math.max(0, d.water - S.waterDecay * dt)
    d.food = math.max(0, d.food - S.foodDecay * dt)
    if d.water <= 0 or d.food <= 0 then
        d.hp = math.max(0, d.hp - S.starveDamage * dt)
    elseif d.water > 60 and d.food > 60 then
        d.hp = math.min(S.max, d.hp + S.regen * dt)
    end
    State.Emit("stats")
    if d.hp <= 0 then
        d.dead = true
        State.Emit("dead")
    end
end

function State.Revive()
    local d = State.data
    d.hp, d.water, d.food = Config.Survival.max, Config.Survival.max * 0.6, Config.Survival.max * 0.6
    d.dead = false
    State.Emit("stats")
end

--- 岛屿距离由 World 每帧写入；“抵达”任务据此判定
function State.SetIslandDist(dist)
    local old = State.islandDist
    State.islandDist = dist
    local q = Config.Quests[State.data.quest]
    if q and q.type == "reach" and math.floor(old) ~= math.floor(dist) then
        State.CheckQuest()
    end
end

return State
